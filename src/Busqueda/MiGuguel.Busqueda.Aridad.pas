// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Aridad;

interface

type
  /// <summary>Una llamada con distinto número de argumentos que los parámetros que declara la rutina.</summary>
  TLlamadaDescuadrada = record
    Ruta: string;
    Linea: Integer;
    Nombre: string;
    Esperados: Integer;
    Recibidos: Integer;
  end;

  /// <summary>
  /// Llamadas a rutinas con distinto número de argumentos que su firma actual: señal de un cambio de firma que no se
  /// propagó. Solo mira nombres cuyas declaraciones del trabajo piden todas los mismos parámetros: la declaración de la
  /// interface y la definición de la implementation son la misma rutina y cuentan una vez, pero en las sobrecargas con
  /// distinto número de parámetros no se sabe a cuál va la llamada. Un nombre que solo es de métodos cuenta donde la llamada
  /// sin objeto delante puede llegar a él: en los archivos que declaran su clase o una que hereda de ella.
  /// </summary>
  TAridad = class sealed
  public const
    MaxResultados = 60;
    MaxReferencias = 200000;
  public
    /// <summary>Parámetros de una firma: «(A, B: Integer; C: string)» tiene 3. Sin paréntesis, 0.</summary>
    class function NumeroParametros(const AFirma: string): Integer; static;
    /// <summary>Parámetros que no tienen valor por defecto: los que una llamada tiene que dar sí o sí.</summary>
    class function NumeroParametrosObligatorios(const AFirma: string): Integer; static;
    /// <summary>True si la línea es la declaración o definición de una rutina, no una llamada.</summary>
    class function EsDeclaracion(const ALinea: string): Boolean; static;
    /// <summary>Argumentos de la primera llamada a ANombre en la línea. -1 si no hay llamada con paréntesis.</summary>
    class function NumeroArgumentos(const ALinea, ANombre: string): Integer; static;
    /// <summary>
    /// True si la primera llamada a ANombre en la línea va calificada («Objeto.Nombre(...)»): entonces no se sabe de qué
    /// clase es el método, y puede ser uno de la RTL con el mismo nombre que una rutina del proyecto.
    /// </summary>
    class function EsLlamadaCalificada(const ALinea, ANombre: string): Boolean; static;
    /// <summary>ALimite 0: el tope de siempre (MaxResultados), pensado para mostrar. Un número mayor lo sube (para el índice).</summary>
    /// <summary>
    /// Nombres del RTL o de System que se llaman sin declararse en el trabajo (High, Length, Inc...). Una función del
    /// trabajo con el mismo nombre no decide sobre ellos: la llamada va a la del RTL.
    /// </summary>
    class function EsIncorporada(const ANombre: string): Boolean; static;
    class function Descuadradas(ATrabajoId: Integer; ALimite: Integer = 0): TArray<TLlamadaDescuadrada>; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Busqueda.ArbolClases,
  MiGuguel.Datos.Ambito,
  MiGuguel.Datos.Conexion;

const
  RutinasSql = '(''procedure'', ''function'', ''constructor'', ''destructor'')';

/// <summary>Posición del paréntesis que cierra el que está en APosicion (1 a N), o 0 si no se cierra en el texto.</summary>
type
  /// <summary>Una llamada candidata a revisar, copiada fuera del cerrojo para leer después el archivo.</summary>
  TCandidataAridad = record
    Nombre: string;
    Firma: string;
    Ruta: string;
    Linea: Integer;
  end;

function CierreParentesis(const ATexto: string; APosicion: Integer): Integer;
var
  I, LProfundidad: Integer;
begin
  Result := 0;
  LProfundidad := 0;
  for I := APosicion to Length(ATexto) do
  begin
    if ATexto[I] = '(' then
      Inc(LProfundidad)
    else if ATexto[I] = ')' then
    begin
      Dec(LProfundidad);
      if LProfundidad = 0 then
        Exit(I);
    end;
  end;
end;

/// <summary>Cuenta los parámetros de una firma; con ASoloObligatorios, ignora los que llevan «= valor».</summary>
function ContarParametros(const AFirma: string; ASoloObligatorios: Boolean): Integer;
var
  LAbre, LCierra, I: Integer;
  LContenido, LGrupo, LNombres: string;
  LGrupos: TArray<string>;
begin
  Result := 0;
  LAbre := Pos('(', AFirma);
  if LAbre = 0 then
    Exit;
  LCierra := CierreParentesis(AFirma, LAbre);
  if LCierra = 0 then
    Exit;
  LContenido := Trim(Copy(AFirma, LAbre + 1, LCierra - LAbre - 1));
  if LContenido = '' then
    Exit;
  LGrupos := LContenido.Split([';']);
  for I := 0 to Integer(High(LGrupos)) do
  begin
    LGrupo := Trim(LGrupos[I]);
    // Los modificadores (var, const, out) no son nombres de parámetro.
    if StartsText('var ', LGrupo) then
      LGrupo := Trim(Copy(LGrupo, 5, MaxInt))
    else if StartsText('const ', LGrupo) then
      LGrupo := Trim(Copy(LGrupo, 7, MaxInt))
    else if StartsText('out ', LGrupo) then
      LGrupo := Trim(Copy(LGrupo, 5, MaxInt));
    LNombres := LGrupo;
    if Pos(':', LNombres) > 0 then
      LNombres := Copy(LNombres, 1, Pos(':', LNombres) - 1);
    LNombres := Trim(LNombres);
    if ASoloObligatorios and (Pos('=', LGrupo) > 0) then
      Continue;
    if LNombres <> '' then
      Inc(Result, Length(LNombres.Split([','])));
  end;
end;

class function TAridad.NumeroParametros(const AFirma: string): Integer;
begin
  Result := ContarParametros(AFirma, False);
end;

class function TAridad.NumeroParametrosObligatorios(const AFirma: string): Integer;
begin
  Result := ContarParametros(AFirma, True);
end;

class function TAridad.EsDeclaracion(const ALinea: string): Boolean;
var
  LLinea: string;
begin
  LLinea := LowerCase(Trim(ALinea));
  if StartsText('class ', LLinea) then
    LLinea := Trim(Copy(LLinea, 7, MaxInt));
  Result := StartsText('function ', LLinea) or StartsText('procedure ', LLinea) or
    StartsText('constructor ', LLinea) or StartsText('destructor ', LLinea) or StartsText('operator ', LLinea);
end;

class function TAridad.NumeroArgumentos(const ALinea, ANombre: string): Integer;
var
  LLinea, LNombre: string;
  I, J, LPos, LProfundidad, LCorchetes, LAngulos: Integer;
  LAntes, LDespues: Char;
  LTieneArgumento, LEnCadena: Boolean;
begin
  Result := -1;
  LLinea := LowerCase(ALinea);
  LNombre := LowerCase(ANombre);
  LPos := Pos(LNombre, LLinea);
  while LPos > 0 do
  begin
    I := LPos + Length(LNombre);
    // Solo cuenta si el nombre está completo (no es parte de otro identificador).
    LAntes := ' ';
    if LPos > 1 then
      LAntes := LLinea[LPos - 1];
    LDespues := ' ';
    if I <= Length(LLinea) then
      LDespues := LLinea[I];
    if not (CharInSet(LAntes, ['a'..'z', '0'..'9', '_']) or CharInSet(LDespues, ['a'..'z', '0'..'9', '_'])) then
    begin
      while (I <= Length(LLinea)) and (LLinea[I] = ' ') do
        Inc(I);
      if (I <= Length(LLinea)) and (LLinea[I] = '(') then
      begin
        // Cuenta las comas del nivel de paréntesis de la llamada.
        Result := 0;
        LTieneArgumento := False;
        LProfundidad := 0;
        LCorchetes := 0;
        LAngulos := 0;
        LEnCadena := False;
        J := I;
        while J <= Length(LLinea) do
        begin
          // Las comas de una cadena, de un literal de array «[a, b]» o de un genérico «TPair<string, string>» no separan argumentos.
          if LEnCadena then
          begin
            if LLinea[J] = '''' then
              LEnCadena := False;
          end
          else if LLinea[J] = '''' then
          begin
            LEnCadena := True;
            LTieneArgumento := True;
          end
          else if LLinea[J] = '[' then
          begin
            Inc(LCorchetes);
            LTieneArgumento := True;
          end
          else if (LLinea[J] = ']') and (LCorchetes > 0) then
            Dec(LCorchetes)
          else if (LLinea[J] = '<') and (J > 1) and CharInSet(LLinea[J - 1], ['a'..'z', '0'..'9', '_']) then
            Inc(LAngulos)
          else if (LLinea[J] = '>') and (LAngulos > 0) then
            Dec(LAngulos)
          else if LLinea[J] = '(' then
          begin
            Inc(LProfundidad);
            if LProfundidad > 1 then
              LTieneArgumento := True;
          end
          else if LLinea[J] = ')' then
          begin
            Dec(LProfundidad);
            if LProfundidad = 0 then
            begin
              if LTieneArgumento then
                Inc(Result);
              Exit;
            end;
          end
          else if (LLinea[J] = ',') and (LProfundidad = 1) and (LCorchetes = 0) and (LAngulos = 0) then
          begin
            Inc(Result);
            LTieneArgumento := True;
          end
          else if (LProfundidad >= 1) and (LLinea[J] <> ' ') then
            LTieneArgumento := True;
          Inc(J);
        end;
        // El paréntesis no se cierra en esta línea: no se puede contar con seguridad.
        Result := -1;
        Exit;
      end;
    end;
    LPos := PosEx(LNombre, LLinea, LPos + 1);
  end;
end;

/// <summary>
/// La línea con el contenido de las cadenas sustituido por espacios (las comillas se quedan): un texto como 'Usa (' no es
/// una llamada a Usa.
/// </summary>
function SinContenidoDeCadenas(const ALinea: string): string;
var
  I: Integer;
  LEnCadena: Boolean;
begin
  Result := ALinea;
  LEnCadena := False;
  for I := 1 to Length(Result) do
    if Result[I] = '''' then
      LEnCadena := not LEnCadena
    else if LEnCadena then
      Result[I] := ' ';
end;

class function TAridad.EsLlamadaCalificada(const ALinea, ANombre: string): Boolean;
var
  LLinea, LNombre: string;
  I, LPos: Integer;
begin
  Result := False;
  LLinea := LowerCase(ALinea);
  LNombre := LowerCase(ANombre);
  LPos := Pos(LNombre, LLinea);
  while LPos > 0 do
  begin
    I := LPos + Length(LNombre);
    if not ((LPos > 1) and CharInSet(LLinea[LPos - 1], ['a'..'z', '0'..'9', '_'])) and
      not ((I <= Length(LLinea)) and CharInSet(LLinea[I], ['a'..'z', '0'..'9', '_'])) then
    begin
      while (I <= Length(LLinea)) and (LLinea[I] = ' ') do
        Inc(I);
      if (I <= Length(LLinea)) and (LLinea[I] = '(') then
      begin
        // Mira lo que hay antes del nombre, saltando espacios: un punto lo hace una llamada calificada.
        I := LPos - 1;
        while (I >= 1) and (LLinea[I] = ' ') do
          Dec(I);
        Exit((I >= 1) and (LLinea[I] = '.'));
      end;
    end;
    LPos := PosEx(LNombre, LLinea, LPos + 1);
  end;
end;

const
  Incorporadas: array[0..35] of string = ('high', 'low', 'length', 'setlength', 'inc', 'dec', 'assigned', 'ord', 'chr',
    'format', 'copy', 'pos', 'delete', 'insert', 'exit', 'abs', 'sqr', 'sqrt', 'round', 'trunc', 'odd', 'succ', 'pred',
    'int', 'frac', 'ptr', 'addr', 'assert', 'write', 'writeln', 'read', 'readln', 'freeandnil', 'sizeof', 'halt',
    'default');

class function TAridad.EsIncorporada(const ANombre: string): Boolean;
var
  LNombre: string;
begin
  Result := False;
  for LNombre in Incorporadas do
    if SameText(LNombre, ANombre) then
      Exit(True);
end;

type
  /// <summary>
  /// Desde qué archivos se puede llamar a un método por su nombre, sin objeto delante. Así FileExists(Ruta), la de la RTL,
  /// no se confunde con un método FileExists de una clase de otra unidad.
  /// </summary>
  TAlcanceMetodos = class
  strict private
    FSueltas: THashSet<string>;
    /// <summary>Nombre de rutina -> clases que declaran un método con ese nombre.</summary>
    FClasesDe: TObjectDictionary<string, THashSet<string>>;
    /// <summary>Archivo -> clases que declara y sus antecesoras.</summary>
    FVisibles: TObjectDictionary<string, THashSet<string>>;
    class procedure Anadir(ADiccionario: TObjectDictionary<string, THashSet<string>>; const AClave, AValor: string); static;
  public
    constructor Create;
    destructor Destroy; override;
    procedure AnadirRutina(const ANombre, AClase, ARuta: string);
    procedure AnadirClases(const AClases: TArray<TClaseIndice>);
    function Llega(const ANombre, ARuta: string): Boolean;
  end;

constructor TAlcanceMetodos.Create;
begin
  inherited Create;
  FSueltas := THashSet<string>.Create;
  FClasesDe := TObjectDictionary<string, THashSet<string>>.Create([doOwnsValues]);
  FVisibles := TObjectDictionary<string, THashSet<string>>.Create([doOwnsValues]);
end;

destructor TAlcanceMetodos.Destroy;
begin
  FVisibles.Free;
  FClasesDe.Free;
  FSueltas.Free;
  inherited;
end;

class procedure TAlcanceMetodos.Anadir(ADiccionario: TObjectDictionary<string, THashSet<string>>;
  const AClave, AValor: string);
var
  LConjunto: THashSet<string>;
begin
  if not ADiccionario.TryGetValue(AClave, LConjunto) then
  begin
    LConjunto := THashSet<string>.Create;
    ADiccionario.Add(AClave, LConjunto);
  end;
  LConjunto.Add(AValor);
end;

procedure TAlcanceMetodos.AnadirRutina(const ANombre, AClase, ARuta: string);
begin
  if AClase = '' then
    FSueltas.Add(ANombre)
  else
  begin
    Anadir(FClasesDe, ANombre, LowerCase(AClase));
    Anadir(FVisibles, ARuta, LowerCase(AClase));
  end;
end;

procedure TAlcanceMetodos.AnadirClases(const AClases: TArray<TClaseIndice>);
var
  LPadres: TDictionary<string, string>;
  LClase: TClaseIndice;
  LNombre: string;
  I: Integer;
begin
  LPadres := TDictionary<string, string>.Create;
  try
    for LClase in AClases do
      LPadres.TryAdd(LowerCase(LClase.Nombre), LowerCase(LClase.Padre));
    for LClase in AClases do
    begin
      Anadir(FVisibles, LClase.Ruta, LowerCase(LClase.Nombre));
      LNombre := LowerCase(LClase.Padre);
      // El tope corta una herencia circular, que puede salir de clases homónimas en unidades distintas.
      for I := 1 to 50 do
      begin
        if LNombre = '' then
          Break;
        Anadir(FVisibles, LClase.Ruta, LNombre);
        if not LPadres.TryGetValue(LNombre, LNombre) then
          Break;
      end;
    end;
  finally
    LPadres.Free;
  end;
end;

function TAlcanceMetodos.Llega(const ANombre, ARuta: string): Boolean;
var
  LClases, LVisibles: THashSet<string>;
  LClase: string;
begin
  if FSueltas.Contains(ANombre) then
    Exit(True);
  Result := False;
  if FClasesDe.TryGetValue(ANombre, LClases) and FVisibles.TryGetValue(ARuta, LVisibles) then
    for LClase in LClases do
      if LVisibles.Contains(LClase) then
        Exit(True);
end;

class function TAridad.Descuadradas(ATrabajoId: Integer; ALimite: Integer): TArray<TLlamadaDescuadrada>;
var
  LAlcance: TAlcanceMetodos;
  LConsulta: TFDQuery;
  LAridades: TDictionary<string, string>;
  LAmbiguas: THashSet<string>;
  LFirmas: TDictionary<string, string>;
  LCache: TDictionary<string, TArray<string>>;
  LLineas: TArray<string>;
  LLista: TList<TLlamadaDescuadrada>;
  LRegistro: TLlamadaDescuadrada;
  LNombre, LFirma, LRuta, LClave, LAnterior, LTexto: string;
  LRecibidos, LEsperados, LObligatorios: Integer;
  LRango, LRangoNuevo: TArray<string>;
  LLinea: Integer;
  LCandidatas: TArray<TCandidataAridad>;
  LCandidata: TCandidataAridad;
  LIndice: Integer;
  LConsulta2: TFDQuery;
begin
  LAlcance := TAlcanceMetodos.Create;
  LAridades := TDictionary<string, string>.Create;
  LAmbiguas := THashSet<string>.Create;
  LFirmas := TDictionary<string, string>.Create;
  LCache := TDictionary<string, TArray<string>>.Create;
  LLista := TList<TLlamadaDescuadrada>.Create;
  LConsulta := TFDQuery.Create(nil);
  LConsulta2 := TFDQuery.Create(nil);
  try
    LAlcance.AnadirClases(TArbolClases.Clases(ATrabajoId));
    TFabricaConexiones.Bloquear;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT s.nombre_minusculas, COALESCE(s.firma, ''''), COALESCE(s.padre, ''''), a.ruta ' +
        'FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
        'WHERE a.trabajo_id = ? AND s.tipo IN ' + RutinasSql, [ATrabajoId]);
      while not LConsulta.Eof do
      begin
        LNombre := LConsulta.Fields[0].AsString;
        LFirma := LConsulta.Fields[1].AsString;
        LAlcance.AnadirRutina(LNombre, LConsulta.Fields[2].AsString, LConsulta.Fields[3].AsString);
        // Cada declaración aporta cuántos parámetros pide y cuántos son obligatorios. Si todas coinciden, el nombre
        // vale; si dos difieren (sobrecargas) o alguna no tiene firma, no se sabe a cuál va la llamada.
        if LFirma = '' then
          LAmbiguas.Add(LNombre)
        else
        begin
          LClave := IntToStr(NumeroParametros(LFirma)) + '/' + IntToStr(NumeroParametrosObligatorios(LFirma));
          if not LAridades.TryGetValue(LNombre, LAnterior) then
            LAridades.Add(LNombre, LClave)
          else if LAnterior <> LClave then
          begin
            // La implementación repite la firma sin los valores por defecto de la interfaz: misma cantidad de parámetros
            // y distinto número de obligatorios vale el rango (el menor de los obligatorios). Otra cantidad es una sobrecarga.
            LRango := LAnterior.Split(['/']);
            LRangoNuevo := LClave.Split(['/']);
            if LRango[0] = LRangoNuevo[0] then
            begin
              if StrToIntDef(LRangoNuevo[1], 0) < StrToIntDef(LRango[1], 0) then
                LAridades[LNombre] := LRango[0] + '/' + LRangoNuevo[1];
            end
            else
              LAmbiguas.Add(LNombre);
          end;
          LFirmas.AddOrSetValue(LNombre, LFirma);
        end;
        LConsulta.Next;
      end;
      LConsulta.Close;

      // Otra consulta con otros parámetros: va en su propio TFDQuery (reutilizar el mismo falla al abrirla).
      LConsulta2.Connection := TFabricaConexiones.Conexion;
      LConsulta2.Open('SELECT r.nombre, a.ruta, r.linea FROM referencias r JOIN archivos a ON a.id = r.archivo_id ' +
        'WHERE a.trabajo_id = ? AND LOWER(a.extension) = ''pas'''  + TAmbito.SqlSinVendor('a') + ' LIMIT ?', [ATrabajoId, TAridad.MaxReferencias]);
      while not LConsulta2.Eof do
      begin
        LNombre := LConsulta2.Fields[0].AsString;
        if LAridades.ContainsKey(LNombre) and not LAmbiguas.Contains(LNombre) and not EsIncorporada(LNombre) and
          LAlcance.Llega(LNombre, LConsulta2.Fields[1].AsString) then
        begin
          LCandidata.Nombre := LNombre;
          LCandidata.Firma := LFirmas[LNombre];
          LCandidata.Ruta := LConsulta2.Fields[1].AsString;
          LCandidata.Linea := LConsulta2.Fields[2].AsInteger;
          SetLength(LCandidatas, Length(LCandidatas) + 1);
          LCandidatas[High(LCandidatas)] := LCandidata;
        end;
        LConsulta2.Next;
      end;
      LConsulta2.Close;
    finally
      TFabricaConexiones.Desbloquear;
    end;

    // Los archivos se leen fuera del cerrojo: el disco puede ser lento y no debe frenar a la base.
    for LIndice := 0 to Integer(High(LCandidatas)) do
    begin
      LCandidata := LCandidatas[LIndice];
      LNombre := LCandidata.Nombre;
      LRuta := LCandidata.Ruta;
      LLinea := LCandidata.Linea;
      if not LCache.TryGetValue(LRuta, LLineas) then
      begin
        if TFile.Exists(LRuta) then
          try
            LLineas := TFile.ReadAllLines(LRuta);
          except
            LLineas := nil;
          end
        else
          LLineas := nil;
        LCache.Add(LRuta, LLineas);
      end;
      if (LLinea >= 1) and (LLinea <= Integer(Length(LLineas))) then
      begin
        // La línea de la propia declaración no es una llamada; y una llamada puede omitir los parámetros con valor por defecto.
        LTexto := SinContenidoDeCadenas(LLineas[LLinea - 1]);
        if EsDeclaracion(LTexto) then
          Continue;
        // «Objeto.Nombre(...)»: puede ser un método de otra clase (o de la RTL) que se llama igual.
        if EsLlamadaCalificada(LTexto, LNombre) then
          Continue;
        LRecibidos := NumeroArgumentos(LTexto, LNombre);
        // El rango sale de la tabla, que reúne todas las declaraciones de la rutina (ver arriba).
        LRango := LAridades[LNombre].Split(['/']);
        LEsperados := StrToIntDef(LRango[0], 0);
        LObligatorios := StrToIntDef(LRango[1], 0);
        if (LRecibidos >= 0) and ((LRecibidos < LObligatorios) or (LRecibidos > LEsperados)) then
        begin
          LRegistro.Ruta := LRuta;
          LRegistro.Linea := LLinea;
          LRegistro.Nombre := LNombre;
          LRegistro.Esperados := LEsperados;
          LRegistro.Recibidos := LRecibidos;
          LLista.Add(LRegistro);
          if (LLista.Count >= MaxResultados) and (ALimite <= 0) or ((ALimite > 0) and (LLista.Count >= ALimite)) then
            Break;
        end;
      end;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta2.Free;
    LConsulta.Free;
    LLista.Free;
    LCache.Free;
    LFirmas.Free;
    LAmbiguas.Free;
    LAridades.Free;
    LAlcance.Free;
  end;
end;

end.
