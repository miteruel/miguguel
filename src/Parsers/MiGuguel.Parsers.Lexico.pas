// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Parsers.Lexico;

// Utilidades compartidas por los analizadores heurísticos de Python, JavaScript/TypeScript y C#.
// No es un parser: limpia comentarios y cadenas línea a línea y lleva la cuenta de llaves.

interface

uses
  System.Generics.Collections,
  MiGuguel.Parsers.Interfaz;

type
  /// <summary>Qué sintaxis de comentarios y cadenas tiene un lenguaje.</summary>
  TOpcionesLexicas = record
    /// <summary>Comentario de línea: '#' o '//'. Vacío si el lenguaje no tiene.</summary>
    ComentarioLinea: string;
    /// <summary>Comentarios /* ... */ que pueden abarcar varias líneas.</summary>
    ComentarioBloque: Boolean;
    /// <summary>Plantillas con acento grave (JavaScript), multilínea.</summary>
    Plantillas: Boolean;
    /// <summary>Cadenas de tres comillas (Python, C# en bruto), multilínea.</summary>
    TriplesComillas: Boolean;
    /// <summary>Cadenas @"..." de C#: multilínea, sin escape con barra, «""» es una comilla.</summary>
    Verbatim: Boolean;
    /// <summary>Literales regex de JavaScript (heurística, solo en una línea).</summary>
    Regex: Boolean;
  end;

  /// <summary>Utilidades de texto de código fuente.</summary>
  TLexicoCodigo = class sealed
  public
    /// <summary>
    /// Devuelve las líneas con comentarios y cadenas sustituidos por espacios. Conserva la longitud de cada
    /// línea, así que las columnas coinciden con el original.
    /// </summary>
    class function Limpiar(const ALineas: TArray<string>; const AOpciones: TOpcionesLexicas): TArray<string>; static;
    /// <summary>Identificadores de una línea ya limpia (sin números).</summary>
    class function Identificadores(const ALinea: string): TArray<string>; static;
    /// <summary>Columna del primer carácter no blanco (los tabuladores avanzan a múltiplos de 8).</summary>
    class function Sangria(const ALinea: string): Integer; static;
    /// <summary>Balance de paréntesis, corchetes y llaves de una línea (+1 por apertura, -1 por cierre).</summary>
    class function SaldoParentesis(const ALinea: string): Integer; static;
    /// <summary>Texto de la declaración de la línea original, hasta donde termina el código (sin comentario).</summary>
    class function Firma(const AOriginal, ALimpia: string): string; static;
    /// <summary>Identificadores de la línea que no son palabras reservadas (minúsculas, de dos o más letras).</summary>
    class procedure AgregarReferencias(const ALimpia: string; ANumero: Integer; AReservadas, AVistas: THashSet<string>;
      AReferencias: TList<TReferenciaAnalizada>); static;
    /// <summary>
    /// Como AgregarReferencias, y en «Q.Nombre» la referencia lleva el tipo de Q (en minúsculas): AClaseActual si Q es «this»,
    /// el de ATipos si Q está declarado ahí con un solo tipo, el propio Q si AMayusculaEsTipo y empieza por mayúscula (un
    /// nombre de clase), y vacío si no se sabe. Solo el calificador inmediato: el final de una cadena A.B.C queda sin tipo.
    /// Una por nombre, línea y tipo. Así el recuento de usos distingue métodos homónimos de clases distintas.
    /// </summary>
    class procedure AgregarReferenciasConTipo(const ALimpia: string; ANumero: Integer; AReservadas, AVistas: THashSet<string>;
      AReferencias: TList<TReferenciaAnalizada>; const AClaseActual: string; ATipos: TDictionary<string, string>;
      AMayusculaEsTipo: Boolean); static;
    /// <summary>
    /// Anota en ATipos que ANombre es de tipo ATipo (en minúsculas). Si ya estaba con otro tipo (el mismo nombre en dos rutinas),
    /// queda vacío: un tipo dudoso no se usa.
    /// </summary>
    class procedure AgregarTipo(ATipos: TDictionary<string, string>; const ANombre, ATipo: string); static;
    /// <summary>Conjunto en minúsculas con las palabras dadas.</summary>
    class function Conjunto(const APalabras: array of string): THashSet<string>; static;
    /// <summary>
    /// Un fragmento por rutina (función, procedimiento, constructor, destructor, propiedad) y un fragmento de
    /// sección por cada tramo de texto no blanco que quede fuera de ellas.
    /// </summary>
    class function Fragmentos(const ALineas: TArray<string>; const ASimbolos: TArray<TSimboloAnalizado>):
      TArray<TFragmentoAnalizado>; static;
  end;

  /// <summary>Un bloque abierto con llave: el símbolo al que pertenece y la profundidad antes de su «{».</summary>
  TBloqueLlaves = record
    Simbolo: Integer;
    ProfundidadAbre: Integer;
  end;

  /// <summary>
  /// Sigue las llaves y los paréntesis línea a línea. Un símbolo declarado con Declarar se cierra en la llave
  /// que abre su cuerpo (la primera fuera de paréntesis) o en el ';' que lo termina si no tiene cuerpo.
  /// Ignora llaves dentro de cadenas y comentarios porque el texto llega ya limpio.
  /// </summary>
  TEscanerLlaves = class sealed
  strict private
    FSimbolos: TList<TSimboloAnalizado>;
    FPila: TList<TBloqueLlaves>;
    FPendiente: Integer;
    FProfundidad: Integer;
    FParentesis: Integer;
    procedure CerrarPendiente(ALinea: Integer);
    procedure CerrarTope(ALinea: Integer);
  public
    /// <summary>ASimbolos pertenece al llamador; el escáner solo modifica LineaFin.</summary>
    constructor Create(ASimbolos: TList<TSimboloAnalizado>);
    destructor Destroy; override;
    /// <summary>Declara un símbolo con cuerpo: se cierra con la llave que abre su bloque (o con un ';' si no hay).</summary>
    procedure Declarar(AIndice, ALinea: Integer);
    /// <summary>Declara un símbolo sin cuerpo: su rango es la línea.</summary>
    procedure DeclararSinCuerpo(AIndice, ALinea: Integer);
    /// <summary>Índice del símbolo de clase (clase, record, interfaz) cuyo cuerpo es el ámbito actual, o -1.</summary>
    function AmbitoClase: Integer;
    /// <summary>
    /// La clase, el record o la interfaz que contiene la posición actual a cualquier profundidad (dentro de un método
    /// también), o -1. Es el tipo de «this». AmbitoClase, en cambio, solo la da en el nivel de sus miembros.
    /// </summary>
    function ClaseEnvolvente: Integer;
    /// <summary>Procesa una línea limpia (sin comentarios ni cadenas).</summary>
    procedure ProcesarLinea(ALinea: Integer; const ATexto: string);
    /// <summary>Cierra lo que quede abierto al final del archivo.</summary>
    procedure Finalizar(ALinea: Integer);
    property Profundidad: Integer read FProfundidad;
    property Parentesis: Integer read FParentesis;
  end;

implementation

uses
  System.Character,
  System.Math,
  System.SysUtils;

type
  TEstadoLexico = (elCodigo, elBloque, elCadena, elTriple, elVerbatim, elPlantilla);

function EsInicioIdentificador(C: Char): Boolean;
begin
  Result := C.IsLetter or (C = '_') or (C = '$');
end;

function EsCaracterIdentificador(C: Char): Boolean;
begin
  Result := C.IsLetterOrDigit or (C = '_') or (C = '$');
end;

function EsPrefijoCadena(C: Char): Boolean;
begin
  Result := CharInSet(C, ['f', 'F', 'r', 'R', 'b', 'B', 'u', 'U']);
end;

function EsTipoRutina(const ATipo: string): Boolean;
begin
  Result := (ATipo = 'function') or (ATipo = 'procedure') or (ATipo = 'constructor') or (ATipo = 'destructor') or
    (ATipo = 'property');
end;

/// <summary>Índice de la «/» que cierra un literal regex que empieza en AInicio, o 0 si no cierra en la línea.</summary>
function BuscarCierreRegex(const ALinea: string; AInicio: Integer): Integer;
var
  K: Integer;
  EnClase: Boolean;
begin
  Result := 0;
  EnClase := False;
  K := AInicio;
  while K <= Length(ALinea) do
  begin
    if ALinea[K] = '\' then
      Inc(K, 2)
    else
    begin
      if ALinea[K] = '[' then
        EnClase := True
      else if ALinea[K] = ']' then
        EnClase := False
      else if (ALinea[K] = '/') and not EnClase then
        Exit(K);
      Inc(K);
    end;
  end;
end;

/// <summary>Un '/' inicia un literal regex si va detrás de un operador o de un signo de puntuación.</summary>
function EsInicioExpresion(ALast: Char): Boolean;
begin
  Result := (ALast = #0) or CharInSet(ALast, ['(', ',', '=', ':', '[', '!', '&', '|', '?', '{', '}', ';', '+', '-',
    '*', '%', '<', '>', '~', '^']);
end;

class function TLexicoCodigo.Limpiar(const ALineas: TArray<string>; const AOpciones: TOpcionesLexicas): TArray<string>;
var
  LEstado: TEstadoLexico;
  LCuota: Char;
  I, J, N, K, M, LLargo: Integer;
  L, S: string;
  C, Sig, LUltimo: Char;
  LCierra: Boolean;
begin
  SetLength(Result, Length(ALineas));
  LEstado := elCodigo;
  LCuota := #0;
  LLargo := Length(AOpciones.ComentarioLinea);
  for I := 0 to Integer(Length(ALineas)) - 1 do
  begin
    L := ALineas[I];
    N := Length(L);
    // La salida es el mismo texto con espacios donde hay comentarios o cadenas.
    S := StringOfChar(' ', N);
    LUltimo := #0;
    J := 1;
    while J <= N do
    begin
      C := L[J];
      if J < N then
        Sig := L[J + 1]
      else
        Sig := #0;
      case LEstado of
        elCodigo:
          if AOpciones.ComentarioBloque and (C = '/') and (Sig = '*') then
          begin
            LEstado := elBloque;
            Inc(J, 2);
          end
          else if (LLargo > 0) and (Copy(L, J, LLargo) = AOpciones.ComentarioLinea) then
            J := N + 1
          else if (C = '"') or (C = '''') or ((C = '`') and AOpciones.Plantillas) then
          begin
            // Prefijos de cadena (f"", r'', b"") que no son identificadores: no cuentan como código.
            K := J - 1;
            while (K >= 1) and (J - K <= 2) and EsPrefijoCadena(L[K]) do
              Dec(K);
            if (K < J - 1) and ((K < 1) or not EsCaracterIdentificador(L[K])) then
              for M := K + 1 to J - 1 do
                S[M] := ' ';
            if AOpciones.TriplesComillas and (C <> '`') and (Sig = C) and (J + 2 <= N) and (L[J + 2] = C) then
            begin
              LEstado := elTriple;
              LCuota := C;
              Inc(J, 3);
            end
            else if (C = '"') and AOpciones.Verbatim and (J > 1) and (L[J - 1] = '@') then
            begin
              LEstado := elVerbatim;
              Inc(J);
            end
            else if C = '`' then
            begin
              LEstado := elPlantilla;
              Inc(J);
            end
            else
            begin
              LEstado := elCadena;
              LCuota := C;
              Inc(J);
            end;
            LUltimo := #0;
          end
          else if AOpciones.Regex and (C = '/') and (Sig <> '/') and (Sig <> '*') and EsInicioExpresion(LUltimo) then
          begin
            K := BuscarCierreRegex(L, J + 1);
            if K > 0 then
            begin
              J := K + 1;
              LUltimo := 'a';
            end
            else
            begin
              S[J] := C;
              LUltimo := C;
              Inc(J);
            end;
          end
          else
          begin
            S[J] := C;
            if C <> ' ' then
              LUltimo := C;
            Inc(J);
          end;
        elBloque:
          if (C = '*') and (Sig = '/') then
          begin
            LEstado := elCodigo;
            Inc(J, 2);
          end
          else
            Inc(J);
        elCadena:
          if C = '\' then
            Inc(J, 2)
          else
          begin
            if C = LCuota then
              LEstado := elCodigo;
            Inc(J);
          end;
        elTriple:
          if C = '\' then
            Inc(J, 2)
          else
          begin
            LCierra := (C = LCuota) and (Sig = LCuota) and (J + 2 <= N) and (L[J + 2] = LCuota);
            if LCierra then
            begin
              LEstado := elCodigo;
              Inc(J, 3);
            end
            else
              Inc(J);
          end;
        elVerbatim:
          if (C = '"') and (Sig = '"') then
            Inc(J, 2)
          else
          begin
            if C = '"' then
              LEstado := elCodigo;
            Inc(J);
          end;
        elPlantilla:
          if C = '\' then
            Inc(J, 2)
          else
          begin
            if C = '`' then
              LEstado := elCodigo;
            Inc(J);
          end;
      end;
    end;
    // Las cadenas normales no pasan de la línea; las de bloque, plantilla o triple sí.
    if LEstado = elCadena then
      LEstado := elCodigo;
    Result[I] := S;
  end;
end;

class function TLexicoCodigo.Identificadores(const ALinea: string): TArray<string>;
var
  LLista: TArray<string>;
  LCuenta, I, J, N: Integer;
begin
  LLista := nil;
  LCuenta := 0;
  N := Length(ALinea);
  I := 1;
  while I <= N do
  begin
    if EsInicioIdentificador(ALinea[I]) then
    begin
      J := I;
      while (J <= N) and EsCaracterIdentificador(ALinea[J]) do
        Inc(J);
      if LCuenta >= Length(LLista) then
        SetLength(LLista, Length(LLista) * 2 + 8);
      LLista[LCuenta] := Copy(ALinea, I, J - I);
      Inc(LCuenta);
      I := J;
    end
    else if ALinea[I].IsDigit then
    begin
      // Números (0x1F, 1_000, 3.5e2): se saltan enteros, no son identificadores.
      while (I <= N) and EsCaracterIdentificador(ALinea[I]) do
        Inc(I);
    end
    else
      Inc(I);
  end;
  SetLength(LLista, LCuenta);
  Result := LLista;
end;

class function TLexicoCodigo.Sangria(const ALinea: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to Length(ALinea) do
  begin
    if ALinea[I] = ' ' then
      Inc(Result)
    else if ALinea[I] = #9 then
      Result := (Result div 8 + 1) * 8
    else
      Exit;
  end;
end;

class function TLexicoCodigo.SaldoParentesis(const ALinea: string): Integer;
var
  C: Char;
begin
  Result := 0;
  for C in ALinea do
    if CharInSet(C, ['(', '[', '{']) then
      Inc(Result)
    else if CharInSet(C, [')', ']', '}']) then
      Dec(Result);
end;

class function TLexicoCodigo.Firma(const AOriginal, ALimpia: string): string;
var
  I: Integer;
begin
  // Último carácter de código de la línea limpia (la longitud coincide con el original).
  I := Length(ALimpia);
  while (I >= 1) and ((ALimpia[I] = ' ') or (ALimpia[I] = #9)) do
    Dec(I);
  if I > Length(AOriginal) then
    I := Length(AOriginal);
  Result := Trim(Copy(AOriginal, 1, I));
  // Fuera la llave o los dos puntos de apertura del cuerpo (Python, C#, JavaScript).
  while (Result <> '') and CharInSet(Result[Length(Result)], ['{', ':', ' ']) do
    Delete(Result, Length(Result), 1);
  Result := Trim(Result);
end;

class procedure TLexicoCodigo.AgregarReferencias(const ALimpia: string; ANumero: Integer;
  AReservadas, AVistas: THashSet<string>; AReferencias: TList<TReferenciaAnalizada>);
var
  LReferencia: TReferenciaAnalizada;
  LIdentificador, LMinusculas: string;
begin
  for LIdentificador in Identificadores(ALimpia) do
  begin
    if Length(LIdentificador) < 2 then
      Continue;
    LMinusculas := LowerCase(LIdentificador);
    if AReservadas.Contains(LMinusculas) then
      Continue;
    if AVistas.Add(LMinusculas + '|' + IntToStr(ANumero)) then
    begin
      LReferencia.Nombre := LMinusculas;
      LReferencia.Linea := ANumero;
      AReferencias.Add(LReferencia);
    end;
  end;
end;

class procedure TLexicoCodigo.AgregarTipo(ATipos: TDictionary<string, string>; const ANombre, ATipo: string);
var
  LPrevio: string;
begin
  if (ANombre = '') or (ATipo = '') then
    Exit;
  if ATipos.TryGetValue(ANombre, LPrevio) then
  begin
    if LPrevio <> LowerCase(ATipo) then
      ATipos[ANombre] := '';
  end
  else
    ATipos.Add(ANombre, LowerCase(ATipo));
end;

class procedure TLexicoCodigo.AgregarReferenciasConTipo(const ALimpia: string; ANumero: Integer;
  AReservadas, AVistas: THashSet<string>; AReferencias: TList<TReferenciaAnalizada>; const AClaseActual: string;
  ATipos: TDictionary<string, string>; AMayusculaEsTipo: Boolean);
var
  I, J, K, N, LFinCalificador, LInicioCalificador: Integer;
  LIdentificador, LMinusculas, LCalificador, LTipo: string;
  LReferencia: TReferenciaAnalizada;
begin
  N := Length(ALimpia);
  I := 1;
  while I <= N do
  begin
    if EsInicioIdentificador(ALimpia[I]) then
    begin
      J := I;
      while (J <= N) and EsCaracterIdentificador(ALimpia[J]) do
        Inc(J);
      LIdentificador := Copy(ALimpia, I, J - I);
      LMinusculas := LowerCase(LIdentificador);
      if (Length(LIdentificador) >= 2) and not AReservadas.Contains(LMinusculas) then
      begin
        // ¿Va detrás de «Q.»? Se mira hacia atrás saltando espacios.
        LTipo := '';
        K := I - 1;
        while (K >= 1) and (ALimpia[K] = ' ') do
          Dec(K);
        if (K >= 1) and (ALimpia[K] = '.') then
        begin
          Dec(K);
          while (K >= 1) and (ALimpia[K] = ' ') do
            Dec(K);
          LFinCalificador := K;
          while (K >= 1) and EsCaracterIdentificador(ALimpia[K]) do
            Dec(K);
          LInicioCalificador := K + 1;
          // Un calificador que es a su vez el final de una cadena («a.b.Nombre») no se resuelve.
          while (K >= 1) and (ALimpia[K] = ' ') do
            Dec(K);
          if (LFinCalificador >= LInicioCalificador) and EsInicioIdentificador(ALimpia[LInicioCalificador]) and
            not ((K >= 1) and (ALimpia[K] = '.')) then
          begin
            LCalificador := Copy(ALimpia, LInicioCalificador, LFinCalificador - LInicioCalificador + 1);
            // Declarado con dos tipos distintos, ATipos lo tiene vacío: no se resuelve.
            if LCalificador = 'this' then
              LTipo := LowerCase(AClaseActual)
            else if (ATipos = nil) or not ATipos.TryGetValue(LCalificador, LTipo) then
            begin
              if AMayusculaEsTipo and LCalificador[1].IsUpper then
                LTipo := LowerCase(LCalificador)
              else
                LTipo := '';
            end;
          end;
        end;
        if AVistas.Add(LMinusculas + '|' + IntToStr(ANumero) + '|' + LTipo) then
        begin
          LReferencia.Nombre := LMinusculas;
          LReferencia.Linea := ANumero;
          LReferencia.Tipo := LTipo;
          AReferencias.Add(LReferencia);
        end;
      end;
      I := J;
    end
    else if ALimpia[I].IsDigit then
    begin
      while (I <= N) and EsCaracterIdentificador(ALimpia[I]) do
        Inc(I);
    end
    else
      Inc(I);
  end;
end;

class function TLexicoCodigo.Conjunto(const APalabras: array of string): THashSet<string>;
var
  LPalabra: string;
begin
  Result := THashSet<string>.Create;
  for LPalabra in APalabras do
    Result.Add(LowerCase(LPalabra));
end;

class function TLexicoCodigo.Fragmentos(const ALineas: TArray<string>; const ASimbolos: TArray<TSimboloAnalizado>):
  TArray<TFragmentoAnalizado>;
var
  LLista: TList<TFragmentoAnalizado>;
  LCubierto: TArray<Boolean>;
  LFragmento: TFragmentoAnalizado;
  LSimbolo: TSimboloAnalizado;
  LTexto: TStringBuilder;
  N, I, K, LLinea, LInicio: Integer;
  LHayTexto: Boolean;

  function TextoEntre(ADesde, AHasta: Integer): string;
  var
    M: Integer;
  begin
    LTexto.Clear;
    for M := ADesde to AHasta do
    begin
      if M > ADesde then
        LTexto.Append(sLineBreak);
      LTexto.Append(ALineas[M - 1]);
    end;
    Result := LTexto.ToString;
  end;

begin
  Result := nil;
  N := Integer(Length(ALineas));
  if N = 0 then
    Exit;
  LLista := TList<TFragmentoAnalizado>.Create;
  LTexto := TStringBuilder.Create;
  try
    SetLength(LCubierto, N + 2);
    for I := 0 to Integer(Length(ASimbolos)) - 1 do
    begin
      LSimbolo := ASimbolos[I];
      if not EsTipoRutina(LSimbolo.Tipo) then
        Continue;
      if (LSimbolo.LineaInicio < 1) or (LSimbolo.LineaFin < LSimbolo.LineaInicio) or (LSimbolo.LineaInicio > N) then
        Continue;
      LFragmento.SimboloIndice := I;
      LFragmento.LineaInicio := LSimbolo.LineaInicio;
      LFragmento.LineaFin := Min(LSimbolo.LineaFin, N);
      LFragmento.Texto := TextoEntre(LFragmento.LineaInicio, LFragmento.LineaFin);
      LLista.Add(LFragmento);
      for K := LFragmento.LineaInicio to LFragmento.LineaFin do
        LCubierto[K] := True;
    end;

    // El código fuera de las rutinas se agrupa en fragmentos de sección.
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
        if Trim(ALineas[LLinea - 1]) <> '' then
          LHayTexto := True;
        Inc(LLinea);
      end;
      if LHayTexto then
      begin
        LFragmento.SimboloIndice := -1;
        LFragmento.LineaInicio := LInicio;
        LFragmento.LineaFin := LLinea - 1;
        LFragmento.Texto := TextoEntre(LInicio, LLinea - 1);
        LLista.Add(LFragmento);
      end;
    end;
    Result := LLista.ToArray;
  finally
    LTexto.Free;
    LLista.Free;
  end;
end;

{ TEscanerLlaves }

constructor TEscanerLlaves.Create(ASimbolos: TList<TSimboloAnalizado>);
begin
  inherited Create;
  FSimbolos := ASimbolos;
  FPila := TList<TBloqueLlaves>.Create;
  FPendiente := -1;
end;

destructor TEscanerLlaves.Destroy;
begin
  FPila.Free;
  inherited;
end;

procedure TEscanerLlaves.CerrarPendiente(ALinea: Integer);
var
  LSimbolo: TSimboloAnalizado;
begin
  if FPendiente < 0 then
    Exit;
  LSimbolo := FSimbolos[FPendiente];
  LSimbolo.LineaFin := Max(LSimbolo.LineaInicio, ALinea);
  FSimbolos[FPendiente] := LSimbolo;
  FPendiente := -1;
end;

procedure TEscanerLlaves.CerrarTope(ALinea: Integer);
var
  LSimbolo: TSimboloAnalizado;
  LBloque: TBloqueLlaves;
begin
  LBloque := FPila[FPila.Count - 1];
  FPila.Delete(FPila.Count - 1);
  LSimbolo := FSimbolos[LBloque.Simbolo];
  LSimbolo.LineaFin := Max(LSimbolo.LineaInicio, ALinea);
  FSimbolos[LBloque.Simbolo] := LSimbolo;
end;

procedure TEscanerLlaves.Declarar(AIndice, ALinea: Integer);
begin
  // Un símbolo anterior que aún espera su cuerpo termina donde empieza este.
  CerrarPendiente(ALinea - 1);
  FPendiente := AIndice;
end;

procedure TEscanerLlaves.DeclararSinCuerpo(AIndice, ALinea: Integer);
var
  LSimbolo: TSimboloAnalizado;
begin
  CerrarPendiente(ALinea - 1);
  LSimbolo := FSimbolos[AIndice];
  LSimbolo.LineaFin := ALinea;
  FSimbolos[AIndice] := LSimbolo;
end;

function TEscanerLlaves.AmbitoClase: Integer;
var
  LTipo: string;
begin
  Result := -1;
  if FPila.Count = 0 then
    Exit;
  if FPila[FPila.Count - 1].ProfundidadAbre + 1 <> FProfundidad then
    Exit;
  Result := FPila[FPila.Count - 1].Simbolo;
  LTipo := FSimbolos[Result].Tipo;
  if not ((LTipo = 'clase') or (LTipo = 'record') or (LTipo = 'interfaz')) then
    Result := -1;
end;

function TEscanerLlaves.ClaseEnvolvente: Integer;
var
  I: Integer;
  LTipo: string;
begin
  for I := Integer(FPila.Count) - 1 downto 0 do
  begin
    LTipo := FSimbolos[FPila[I].Simbolo].Tipo;
    if (LTipo = 'clase') or (LTipo = 'record') or (LTipo = 'interfaz') then
      Exit(FPila[I].Simbolo);
  end;
  Result := -1;
end;

procedure TEscanerLlaves.ProcesarLinea(ALinea: Integer; const ATexto: string);
var
  I: Integer;
  C: Char;
  LBloque: TBloqueLlaves;
begin
  for I := 1 to Length(ATexto) do
  begin
    C := ATexto[I];
    case C of
      '(':
        Inc(FParentesis);
      ')':
        if FParentesis > 0 then
          Dec(FParentesis);
      '{':
        begin
          Inc(FProfundidad);
          // Solo una llave fuera de paréntesis abre el cuerpo (no la de un valor por defecto de parámetro).
          if (FPendiente >= 0) and (FParentesis = 0) then
          begin
            LBloque.Simbolo := FPendiente;
            LBloque.ProfundidadAbre := FProfundidad - 1;
            FPila.Add(LBloque);
            FPendiente := -1;
          end;
        end;
      '}':
        begin
          if (FPendiente >= 0) and (FParentesis = 0) then
            CerrarPendiente(ALinea);
          if FProfundidad > 0 then
            Dec(FProfundidad);
          if (FPila.Count > 0) and (FPila[FPila.Count - 1].ProfundidadAbre = FProfundidad) then
            CerrarTope(ALinea);
        end;
      ';':
        if (FPendiente >= 0) and (FParentesis = 0) then
          CerrarPendiente(ALinea);
    end;
  end;
end;

procedure TEscanerLlaves.Finalizar(ALinea: Integer);
begin
  CerrarPendiente(ALinea);
  while FPila.Count > 0 do
    CerrarTope(ALinea);
end;

end.
