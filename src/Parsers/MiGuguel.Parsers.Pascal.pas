// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Parsers.Pascal;

interface

uses
  MiGuguel.Parsers.Interfaz;

type
  /// <summary>
  /// Analizador de archivos Object Pascal (.pas): líneas, símbolos y fragmentos por rutina.
  /// </summary>
  TAnalizadorPascal = class(TInterfacedObject, IAnalizadorArchivo)
  public
    function Extensiones: TArray<string>;
    function Analizar(const ATexto: string): TResultadoAnalisis;
  end;

implementation

uses
  System.Generics.Collections,
  System.Math,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Parsers.Pascal.Lexer,
  MiGuguel.Parsers.Pascal.Tipos;

type
  TBloque = record
    Nombre: string;
    IndiceSimbolo: Integer;
  end;

  /// <summary>
  /// Recorre los tokens significativos. Los cuerpos de rutina se consumen con
  /// AnalizarRutina/AnalizarCuerpo, y los bloques de tipo (class/record/interface) se
  /// siguen con una pila para asignar el padre a sus métodos y propiedades.
  /// </summary>
  TParserPascal = class
  strict private
    FTokens: TArray<TToken>;
    FLineas: TArray<string>;
    FSimbolos: TList<TSimboloAnalizado>;
    FFragmentos: TList<TFragmentoAnalizado>;
    FBloques: TList<TBloque>;
    FEnImplementacion: Boolean;
    FModoTipo: Boolean;
    FModoConst: Boolean;
    FIndiceUnidad: Integer;

    function Total: Integer;
    function Texto(I: Integer): string;
    function Linea(I: Integer): Integer;
    function EsPal(I: Integer; const APalabra: string): Boolean;
    function EsSim(I: Integer; const ASimbolo: string): Boolean;
    function EsIdent(I: Integer): Boolean;
    function EsInicioRutina(I: Integer): Boolean;
    function EsAperturaBloque(I: Integer): Boolean;
    function EsDirectivaRutina(I: Integer): Boolean;
    function BuscarFinBloque(AInicio: Integer): Integer;
    function PadreActual: string;
    function AgregarSimbolo(const ATipo, ANombre, APadre, AFirma: string;
      ALineaInicio, ALineaFin: Integer): Integer;
    procedure FijarLineaFin(AIndice, ALinea: Integer);
    function AgregarTexto(const AAcumulado, ATexto: string): string;
    function TextoLineas(AInicio, AFin: Integer): string;
    function AnalizarRutina(AInicio: Integer): Integer;
    function AnalizarCuerpo(AInicio: Integer; out ALineaFin: Integer): Integer;
    procedure AnalizarPrincipal;
    procedure AgregarFragmentosDeSeccion;
  public
    constructor Create(const ALineas: TArray<string>; const ATokens: TArray<TToken>);
    destructor Destroy; override;
    function Ejecutar: TResultadoAnalisis;
  end;

{ TAnalizadorPascal }

function TAnalizadorPascal.Extensiones: TArray<string>;
begin
  Result := ['pas'];
end;

/// <summary>
/// Unidades de las cláusulas uses, con la sección en la que están. «uses A, B.C in 'x.pas';» da A y B.C.
/// Solo se lee lo que hay entre «uses» y el siguiente punto y coma.
/// </summary>
function ExtraerDependencias(const ATokens: TArray<TToken>): TArray<TDependenciaAnalizada>;
var
  LLista: TList<TDependenciaAnalizada>;
  LDependencia: TDependenciaAnalizada;
  LSeccion, LNombre: string;
  I, N: Integer;

  function EsPal(AIndice: Integer; const APalabra: string): Boolean;
  begin
    Result := (AIndice >= 0) and (AIndice < N) and (ATokens[AIndice].Tipo = ttPalabraReservada) and
      SameText(ATokens[AIndice].Texto, APalabra);
  end;

  function EsSim(AIndice: Integer; const ASimbolo: string): Boolean;
  begin
    Result := (AIndice >= 0) and (AIndice < N) and (ATokens[AIndice].Tipo = ttSimbolo) and
      (ATokens[AIndice].Texto = ASimbolo);
  end;

begin
  LLista := TList<TDependenciaAnalizada>.Create;
  try
    N := Integer(Length(ATokens));
    LSeccion := 'programa';
    I := 0;
    while I < N do
    begin
      if EsPal(I, 'interface') and not EsSim(I - 1, '=') then
        LSeccion := 'interface'
      else if EsPal(I, 'implementation') then
        LSeccion := 'implementation'
      else if EsPal(I, 'uses') then
      begin
        Inc(I);
        while (I < N) and not EsSim(I, ';') do
        begin
          if ATokens[I].Tipo = ttIdentificador then
          begin
            LNombre := ATokens[I].Texto;
            while EsSim(I + 1, '.') and (I + 2 < N) and (ATokens[I + 2].Tipo = ttIdentificador) do
            begin
              LNombre := LNombre + '.' + ATokens[I + 2].Texto;
              Inc(I, 2);
            end;
            LDependencia.Nombre := LNombre;
            LDependencia.Seccion := LSeccion;
            LLista.Add(LDependencia);
          end
          else if EsPal(I, 'in') then
            // «in 'ruta.pas'»: se salta la cadena que sigue.
            Inc(I);
          Inc(I);
        end;
      end;
      Inc(I);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

function TAnalizadorPascal.Analizar(const ATexto: string): TResultadoAnalisis;
var
  LLineas: TArray<string>;
  LSignificativos: TList<TToken>;
  LTokens: TArray<TToken>;
  LToken: TToken;
  LParser: TParserPascal;
  LReferencias: TList<TReferenciaAnalizada>;
  LVistas: THashSet<string>;
  LReferencia: TReferenciaAnalizada;
  LClave: string;
  LTipos: TArray<string>;
  LCampos: TArray<TCampoAnalizado>;
  I: Integer;
begin
  LLineas := TLineas.Dividir(ATexto);
  LSignificativos := TList<TToken>.Create;
  LReferencias := TList<TReferenciaAnalizada>.Create;
  LVistas := THashSet<string>.Create;
  try
    for LToken in TLexerPascal.Tokenizar(ATexto) do
      if not (LToken.Tipo in [ttComentario, ttDirectiva]) then
        LSignificativos.Add(LToken);
    LTokens := LSignificativos.ToArray;
    // El tipo de lo que va delante del punto en cada «Q.Nombre», si se sabe: separa métodos homónimos al contar usos.
    // En la misma pasada, los campos de las clases con su tipo (la composición de /relaciones).
    LTipos := TTiposCalificador.Resolver(LTokens, LCampos);
    // Cada identificador se guarda una vez por línea y tipo (referencias cruzadas): «TA.Leer; TB.Leer» son dos.
    for I := 0 to Integer(High(LTokens)) do
      if (LTokens[I].Tipo = ttIdentificador) and (Length(LTokens[I].Texto) >= 2) then
      begin
        LClave := LowerCase(LTokens[I].Texto) + '|' + IntToStr(LTokens[I].Linea) + '|' + LTipos[I];
        if LVistas.Add(LClave) then
        begin
          LReferencia.Nombre := LowerCase(LTokens[I].Texto);
          LReferencia.Linea := LTokens[I].Linea;
          LReferencia.Tipo := LTipos[I];
          LReferencias.Add(LReferencia);
        end;
      end;

    LParser := TParserPascal.Create(LLineas, LTokens);
    try
      Result := LParser.Ejecutar;
    finally
      LParser.Free;
    end;
    Result.Referencias := LReferencias.ToArray;
    Result.Dependencias := ExtraerDependencias(LTokens);
    Result.Campos := LCampos;
  finally
    LVistas.Free;
    LReferencias.Free;
    LSignificativos.Free;
  end;
  Result.Lineas := TLineas.Construir(LLineas);
end;

{ TParserPascal }

constructor TParserPascal.Create(const ALineas: TArray<string>; const ATokens: TArray<TToken>);
begin
  inherited Create;
  FLineas := ALineas;
  FTokens := ATokens;
  FSimbolos := TList<TSimboloAnalizado>.Create;
  FFragmentos := TList<TFragmentoAnalizado>.Create;
  FBloques := TList<TBloque>.Create;
  FIndiceUnidad := -1;
end;

destructor TParserPascal.Destroy;
begin
  FBloques.Free;
  FFragmentos.Free;
  FSimbolos.Free;
  inherited;
end;

function TParserPascal.Total: Integer;
begin
  Result := Integer(Length(FTokens));
end;

function TParserPascal.Texto(I: Integer): string;
begin
  if (I >= 0) and (I < Total) then
    Result := FTokens[I].Texto
  else
    Result := '';
end;

function TParserPascal.Linea(I: Integer): Integer;
begin
  if Total = 0 then
    Exit(1);
  if I < 0 then
    I := 0
  else if I >= Total then
    I := Total - 1;
  Result := FTokens[I].Linea;
end;

function TParserPascal.EsPal(I: Integer; const APalabra: string): Boolean;
begin
  Result := (I >= 0) and (I < Total) and
    (FTokens[I].Tipo in [ttPalabraReservada, ttIdentificador]) and
    SameText(FTokens[I].Texto, APalabra);
end;

function TParserPascal.EsSim(I: Integer; const ASimbolo: string): Boolean;
begin
  Result := (I >= 0) and (I < Total) and (FTokens[I].Tipo = ttSimbolo) and (FTokens[I].Texto = ASimbolo);
end;

function TParserPascal.EsIdent(I: Integer): Boolean;
begin
  Result := (I >= 0) and (I < Total) and (FTokens[I].Tipo = ttIdentificador);
end;

function TParserPascal.EsInicioRutina(I: Integer): Boolean;
begin
  Result := (EsPal(I, 'procedure') or EsPal(I, 'function') or
    EsPal(I, 'constructor') or EsPal(I, 'destructor')) and
    // Un tipo procedural (TEvento = procedure...) o un parámetro (A: procedure) no es una rutina.
    not (EsSim(I - 1, '=') or EsSim(I - 1, ':') or EsSim(I - 1, '(') or EsSim(I - 1, ',') or
      EsPal(I - 1, 'to') or EsPal(I - 1, 'of'));
end;

function TParserPascal.EsAperturaBloque(I: Integer): Boolean;
begin
  if EsPal(I, 'begin') or EsPal(I, 'asm') or EsPal(I, 'case') or EsPal(I, 'try') or EsPal(I, 'record') then
    Exit(True);
  // 'class' abre bloque solo como tipo ('class(TBase)', 'class'), no en 'class procedure' o 'class var'.
  if EsPal(I, 'class') then
    Exit(not (EsPal(I + 1, 'procedure') or EsPal(I + 1, 'function') or EsPal(I + 1, 'constructor') or
      EsPal(I + 1, 'destructor') or EsPal(I + 1, 'var') or EsPal(I + 1, 'property') or
      EsPal(I + 1, 'of') or EsSim(I + 1, ';')));
  if EsPal(I, 'interface') then
    Exit(not EsSim(I + 1, ';'));
  Result := False;
end;

function TParserPascal.EsDirectivaRutina(I: Integer): Boolean;
begin
  Result := EsIdent(I) and MatchText(Texto(I), [
    'virtual', 'override', 'overload', 'reintroduce', 'abstract', 'inline', 'forward',
    'external', 'stdcall', 'cdecl', 'register', 'safecall', 'static', 'dynamic',
    'message', 'deprecated', 'final', 'platform', 'experimental', 'assembler',
    'varargs', 'export', 'pascal', 'far', 'near']);
end;

function TParserPascal.BuscarFinBloque(AInicio: Integer): Integer;
var
  LProfundidad, M: Integer;
begin
  LProfundidad := 0;
  for M := AInicio to Total - 1 do
  begin
    if EsAperturaBloque(M) then
      Inc(LProfundidad)
    else if EsPal(M, 'end') then
    begin
      Dec(LProfundidad);
      if LProfundidad = 0 then
        Exit(M);
    end;
  end;
  Result := Total - 1;
end;

function TParserPascal.PadreActual: string;
begin
  if FBloques.Count > 0 then
    Result := FBloques[FBloques.Count - 1].Nombre
  else
    Result := '';
end;

function TParserPascal.AgregarSimbolo(const ATipo, ANombre, APadre, AFirma: string;
  ALineaInicio, ALineaFin: Integer): Integer;
var
  LSimbolo: TSimboloAnalizado;
begin
  LSimbolo.Nombre := ANombre;
  LSimbolo.Tipo := ATipo;
  LSimbolo.Padre := APadre;
  LSimbolo.Firma := AFirma;
  LSimbolo.Publico := not FEnImplementacion;
  LSimbolo.LineaInicio := ALineaInicio;
  LSimbolo.LineaFin := ALineaFin;
  FSimbolos.Add(LSimbolo);
  Result := Integer(FSimbolos.Count) - 1;
end;

procedure TParserPascal.FijarLineaFin(AIndice, ALinea: Integer);
var
  LSimbolo: TSimboloAnalizado;
begin
  if (AIndice < 0) or (AIndice >= FSimbolos.Count) then
    Exit;
  LSimbolo := FSimbolos[AIndice];
  LSimbolo.LineaFin := ALinea;
  FSimbolos[AIndice] := LSimbolo;
end;

function TParserPascal.AgregarTexto(const AAcumulado, ATexto: string): string;
begin
  if AAcumulado = '' then
    Result := ATexto
  else if MatchText(ATexto, [')', ',', ';', '.', ']', ':', '(', '[']) or
    MatchText(Copy(AAcumulado, Length(AAcumulado), 1), ['(', '.', '[']) then
    Result := AAcumulado + ATexto
  else
    Result := AAcumulado + ' ' + ATexto;
end;

function TParserPascal.TextoLineas(AInicio, AFin: Integer): string;
var
  I: Integer;
  LSalida: TStringBuilder;
begin
  LSalida := TStringBuilder.Create;
  try
    for I := Max(AInicio, 1) to Min(AFin, Integer(Length(FLineas))) do
      LSalida.AppendLine(FLineas[I - 1]);
    Result := LSalida.ToString.TrimRight;
  finally
    LSalida.Free;
  end;
end;

function TParserPascal.AnalizarRutina(AInicio: Integer): Integer;
var
  LTipo, LNombre, LPadre, LFirma: string;
  I, J, LParentesis, LIndice, LLineaInicio, LLineaFin: Integer;
  LConCuerpo: Boolean;
  LSimbolo: TSimboloAnalizado;
  LFragmento: TFragmentoAnalizado;
begin
  LTipo := LowerCase(Texto(AInicio));
  LLineaInicio := Linea(AInicio);
  I := AInicio + 1;
  if not EsIdent(I) then
    Exit(AInicio + 1); // Rutina anónima: no es un símbolo.

  // Nombre, posiblemente calificado: TClase.Metodo o TClase.Interno.Metodo.
  LNombre := Texto(I);
  LPadre := '';
  Inc(I);
  while EsSim(I, '.') and EsIdent(I + 1) do
  begin
    if LPadre = '' then
      LPadre := LNombre
    else
      LPadre := LPadre + '.' + LNombre;
    LNombre := Texto(I + 1);
    Inc(I, 2);
  end;
  if LPadre = '' then
    LPadre := PadreActual;

  // Firma: desde el nombre hasta el ';' que cierra la cabecera (fuera de paréntesis).
  LFirma := LNombre;
  LParentesis := 0;
  J := I;
  while (J < Total) and not ((LParentesis = 0) and EsSim(J, ';')) do
  begin
    if EsSim(J, '(') or EsSim(J, '[') then
      Inc(LParentesis)
    else if EsSim(J, ')') or EsSim(J, ']') then
      Dec(LParentesis);
    LFirma := AgregarTexto(LFirma, Texto(J));
    Inc(J);
  end;
  LLineaFin := Linea(J);
  LIndice := AgregarSimbolo(LTipo, LNombre, LPadre, LFirma, LLineaInicio, LLineaFin);
  I := J + 1;

  // Fuera de la implementación (interface o clases) solo hay declaración, sin cuerpo. Lo mismo dentro de un bloque
  // de tipo (una clase declarada en la implementación): su cabecera no tiene begin propio, y buscarlo tomaría el de otra rutina.
  if (not FEnImplementacion) or (FBloques.Count > 0) then
    Exit(I);

  LConCuerpo := True;
  while EsDirectivaRutina(I) do
  begin
    if EsPal(I, 'forward') or EsPal(I, 'external') then
      LConCuerpo := False;
    while (I < Total) and not EsSim(I, ';') do
      Inc(I);
    Inc(I);
  end;
  if not LConCuerpo then
    Exit(I);

  Result := AnalizarCuerpo(I, LLineaFin);

  LSimbolo := FSimbolos[LIndice];
  LSimbolo.LineaFin := LLineaFin;
  FSimbolos[LIndice] := LSimbolo;

  LFragmento.SimboloIndice := LIndice;
  LFragmento.LineaInicio := LLineaInicio;
  LFragmento.LineaFin := LLineaFin;
  LFragmento.Texto := TextoLineas(LLineaInicio, LLineaFin);
  FFragmentos.Add(LFragmento);
end;

function TParserPascal.AnalizarCuerpo(AInicio: Integer; out ALineaFin: Integer): Integer;
var
  K, LFin: Integer;
begin
  K := AInicio;
  while K < Total do
  begin
    // Las rutinas anidadas se analizan recursivamente; su 'end' cierra su propio cuerpo.
    if EsInicioRutina(K) then
    begin
      K := AnalizarRutina(K);
      Continue;
    end;
    if EsPal(K, 'begin') or EsPal(K, 'asm') then
    begin
      LFin := BuscarFinBloque(K);
      ALineaFin := Linea(LFin);
      Exit(LFin + 1);
    end;
    Inc(K);
  end;
  ALineaFin := Linea(Total - 1);
  Result := Total;
end;

procedure TParserPascal.AnalizarPrincipal;
var
  I, J, K, LIndice: Integer;
  LBloque: TBloque;
  LTipo, LNombreUnidad, LFirma: string;
begin
  I := 0;
  while I < Total do
  begin
    if EsPal(I, 'unit') and (FIndiceUnidad < 0) and EsIdent(I + 1) then
    begin
      // El nombre puede llevar puntos (MiGuguel.Datos.Conexion): se toma completo.
      LNombreUnidad := Texto(I + 1);
      K := I + 2;
      while EsSim(K, '.') and EsIdent(K + 1) do
      begin
        LNombreUnidad := LNombreUnidad + '.' + Texto(K + 1);
        Inc(K, 2);
      end;
      // La firma marca la versión del analizador: el motor reanaliza los .pas indexados con una versión anterior.
      // v4: las referencias llevan el tipo del calificador. Un .pas con otra marca se vuelve a analizar una vez.
      FIndiceUnidad := AgregarSimbolo('unit', LNombreUnidad, '', 'unidad Pascal v5', Linea(I), Linea(I));
      I := K;
      Continue;
    end;

    if (EsPal(I, 'interface') or EsPal(I, 'implementation')) and (FBloques.Count = 0) and
      not EsSim(I - 1, '=') and not EsSim(I + 1, ';') then
    begin
      FEnImplementacion := EsPal(I, 'implementation');
      FModoTipo := False;
      FModoConst := False;
      Inc(I);
      Continue;
    end;

    if EsPal(I, 'type') then
    begin
      FModoTipo := True;
      FModoConst := False;
      Inc(I);
      Continue;
    end;

    if EsPal(I, 'const') then
    begin
      FModoConst := True;
      FModoTipo := False;
      Inc(I);
      Continue;
    end;

    if EsPal(I, 'var') or EsPal(I, 'threadvar') or EsPal(I, 'resourcestring') or EsPal(I, 'label') then
    begin
      FModoTipo := False;
      FModoConst := False;
      Inc(I);
      Continue;
    end;

    // 'end.' cierra la unidad.
    if EsPal(I, 'end') and EsSim(I + 1, '.') then
    begin
      FijarLineaFin(FIndiceUnidad, Linea(I));
      Break;
    end;

    // 'end' cierra el bloque de tipo más reciente (clase, record o interface).
    if EsPal(I, 'end') then
    begin
      if FBloques.Count > 0 then
      begin
        LBloque := FBloques[FBloques.Count - 1];
        FBloques.Delete(FBloques.Count - 1);
        FijarLineaFin(LBloque.IndiceSimbolo, Linea(I));
      end;
      Inc(I);
      Continue;
    end;

    // Propiedad dentro de una clase o registro.
    if EsPal(I, 'property') and (FBloques.Count > 0) and EsIdent(I + 1) then
    begin
      AgregarSimbolo('property', Texto(I + 1), PadreActual, '', Linea(I), Linea(I));
      Inc(I, 2);
      Continue;
    end;

    if EsInicioRutina(I) then
    begin
      I := AnalizarRutina(I);
      Continue;
    end;

    // Declaración de tipo o constante: Nombre = ... al inicio de una declaración.
    if EsIdent(I) and EsSim(I + 1, '=') and (FModoTipo or FModoConst) and
      ((I = 0) or EsSim(I - 1, ';') or EsPal(I - 1, 'type') or EsPal(I - 1, 'const')) then
    begin
      K := I + 2;
      if EsPal(K, 'packed') then
        Inc(K);
      if FModoTipo and (EsPal(K, 'class') or EsPal(K, 'record') or EsPal(K, 'interface')) and
        not EsPal(K + 1, 'of') then
      begin
        if EsPal(K, 'record') then
          LTipo := 'record'
        else if EsPal(K, 'interface') then
          LTipo := 'interfaz'
        else
          LTipo := 'clase';
        // El padre de una clase (class(TPadre)) va en firma: así el índice conoce la herencia.
        LFirma := '';
        if (LTipo = 'clase') and EsSim(K + 1, '(') then
        begin
          J := K + 2;
          while (J < Total) and not EsSim(J, ')') do
          begin
            LFirma := LFirma + Texto(J);
            Inc(J);
          end;
        end;
        LIndice := AgregarSimbolo(LTipo, Texto(I), '', LFirma, Linea(I), Linea(I));
        // 'TFoo = class;' es una declaración adelantada: no abre bloque.
        if not EsSim(K + 1, ';') then
        begin
          LBloque.Nombre := Texto(I);
          LBloque.IndiceSimbolo := LIndice;
          FBloques.Add(LBloque);
        end;
        I := K + 1;
        Continue;
      end;
      if FModoTipo then
        AgregarSimbolo('type', Texto(I), '', '', Linea(I), Linea(I))
      else
        AgregarSimbolo('const', Texto(I), '', '', Linea(I), Linea(I));
      I := I + 2;
      Continue;
    end;

    Inc(I);
  end;
end;

procedure TParserPascal.AgregarFragmentosDeSeccion;
var
  LCubierto: TArray<Boolean>;
  LFragmento: TFragmentoAnalizado;
  LFragmentoRutina: TFragmentoAnalizado;
  N, LLinea, LInicio, K: Integer;
  LHayTexto: Boolean;
begin
  N := Integer(Length(FLineas));
  if N = 0 then
    Exit;
  SetLength(LCubierto, N + 1);
  for LFragmentoRutina in FFragmentos do
    for K := Max(LFragmentoRutina.LineaInicio, 1) to Min(LFragmentoRutina.LineaFin, N) do
      LCubierto[K] := True;

  // El código fuera de las rutinas se agrupa en fragmentos de sección (interface, uses...).
  LLinea := 1;
  while LLinea <= N do
  begin
    if LCubierto[LLinea] then
    begin
      Inc(LLinea);
      Continue;
    end;
    LInicio := LLinea;
    LHayTexto := False;
    while (LLinea <= N) and not LCubierto[LLinea] do
    begin
      if Trim(FLineas[LLinea - 1]) <> '' then
        LHayTexto := True;
      Inc(LLinea);
    end;
    if LHayTexto then
    begin
      LFragmento.SimboloIndice := -1;
      LFragmento.LineaInicio := LInicio;
      LFragmento.LineaFin := LLinea - 1;
      LFragmento.Texto := TextoLineas(LInicio, LLinea - 1);
      FFragmentos.Add(LFragmento);
    end;
  end;
end;

function TParserPascal.Ejecutar: TResultadoAnalisis;
begin
  AnalizarPrincipal;
  AgregarFragmentosDeSeccion;
  Result.Simbolos := FSimbolos.ToArray;
  Result.Fragmentos := FFragmentos.ToArray;
end;

end.
