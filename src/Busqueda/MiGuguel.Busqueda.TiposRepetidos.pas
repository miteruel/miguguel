// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.TiposRepetidos;

// Tipos (clases, records, interfaces, type) con el mismo nombre en varias unidades del trabajo, y opcionalmente con el mismo
// código. Sale del índice (simbolos). El código se compara leyendo las líneas del archivo, sin sangría ni líneas vacías, así
// que dos copias con distinta indentación cuentan como iguales. Solo lee.

interface

type
  /// <summary>Qué buscar. Los valores vacíos o 0 significan «sin filtro» (ApariccionesMinimas 0 se toma como 2).</summary>
  TCriteriosRepetidos = record
    /// <summary>Tipos de símbolo: clase, record, interfaz, type. Vacío = todos.</summary>
    Tipos: TArray<string>;
    /// <summary>Longitud mínima del nombre (0 = sin mínimo).</summary>
    LongitudMinima: Integer;
    /// <summary>Longitud máxima del nombre (0 = sin máximo).</summary>
    LongitudMaxima: Integer;
    /// <summary>Número mínimo de apariciones. Por debajo de 2 no hay repetición.</summary>
    ApariccionesMinimas: Integer;
    /// <summary>Número máximo de apariciones (0 = sin máximo). Sirve para quitar los nombres demasiado comunes.</summary>
    ApariccionesMaximas: Integer;
    /// <summary>Solo cuentan los grupos cuyas apariciones están en al menos dos unidades distintas.</summary>
    SoloUnidadesDistintas: Boolean;
    /// <summary>Solo cuentan las apariciones con el mismo código (se lee el archivo para compararlo).</summary>
    SoloCuerpoIgual: Boolean;
  end;

  /// <summary>Una aparición de un tipo: archivo y líneas. Hash: huella del código, vacía si no se ha comparado.</summary>
  TSimboloRepetido = record
    Nombre: string;
    Tipo: string;
    Ruta: string;
    Linea: Integer;
    LineaFin: Integer;
    Hash: string;
  end;

  /// <summary>Un nombre repetido (o un código repetido) con todas sus apariciones.</summary>
  TGrupoRepetido = record
    Nombre: string;
    Tipo: string;
    Apariciones: TArray<TSimboloRepetido>;
  end;

  TTiposRepetidos = class sealed
  public
    /// <summary>Los tipos que se pueden buscar, en el orden de la página.</summary>
    class function TiposPermitidos: TArray<string>; static;
    /// <summary>Rellena los valores por defecto: todos los tipos y como mínimo 2 apariciones.</summary>
    class function Normalizar(const ACriterios: TCriteriosRepetidos): TCriteriosRepetidos; static;
    /// <summary>Grupos de tipos con el mismo nombre en el trabajo. ATotal: cuántos hay antes de limitar.</summary>
    class function Buscar(ATrabajoId: Integer; const ACriterios: TCriteriosRepetidos; ALimite: Integer;
      out ATotal: Integer): TArray<TGrupoRepetido>; static;
    /// <summary>Agrupa por tipo y nombre (sin mayúsculas) y aplica los filtros de longitud, apariciones y unidades. Sin leer archivos.</summary>
    class function Agrupar(const ASimbolos: TArray<TSimboloRepetido>; const ACriterios: TCriteriosRepetidos): TArray<TGrupoRepetido>; static;
    /// <summary>
    /// Líneas de un archivo: UTF-8 si lo es, y si no ANSI (los archivos antiguos de Delphi). Sin excepciones por la codificación.
    /// </summary>
    class function LeerLineas(const ARuta: string): TArray<string>; static;
    /// <summary>Texto del código de las líneas AInicio..AFin, sin sangría ni líneas vacías, para comparar copias.</summary>
    class function NormalizarCuerpo(const ALineas: TArray<string>; AInicio, AFin: Integer): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Hash,
  System.IOUtils,
  System.Math,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Ambito,
  MiGuguel.Datos.Conexion;

const
  TiposDefecto: array[0..3] of string = ('clase', 'record', 'interfaz', 'type');

class function TTiposRepetidos.TiposPermitidos: TArray<string>;
begin
  Result := TArray<string>.Create('clase', 'record', 'interfaz', 'type');
end;

class function TTiposRepetidos.Normalizar(const ACriterios: TCriteriosRepetidos): TCriteriosRepetidos;
var
  LTipo: string;
  LLista: TList<string>;
  I: Integer;
begin
  Result := ACriterios;
  // Solo se aceptan los tipos de la lista blanca: el valor acaba en SQL.
  LLista := TList<string>.Create;
  try
    for I := 0 to Integer(Length(ACriterios.Tipos)) - 1 do
      for LTipo in TiposDefecto do
        if SameText(Trim(ACriterios.Tipos[I]), LTipo) and (LLista.IndexOf(LTipo) < 0) then
          LLista.Add(LTipo);
    if LLista.Count = 0 then
      for LTipo in TiposDefecto do
        LLista.Add(LTipo);
    Result.Tipos := LLista.ToArray;
  finally
    LLista.Free;
  end;
  if Result.ApariccionesMinimas < 2 then
    Result.ApariccionesMinimas := 2;
  if Result.LongitudMinima < 0 then
    Result.LongitudMinima := 0;
  if Result.LongitudMaxima < 0 then
    Result.LongitudMaxima := 0;
end;

function ContarRutasDistintas(const AApariciones: TArray<TSimboloRepetido>): Integer;
var
  LVistas: TDictionary<string, Boolean>;
  LAparicion: TSimboloRepetido;
begin
  LVistas := TDictionary<string, Boolean>.Create;
  try
    for LAparicion in AApariciones do
      if not LVistas.ContainsKey(LowerCase(LAparicion.Ruta)) then
        LVistas.Add(LowerCase(LAparicion.Ruta), True);
    Result := Integer(LVistas.Count);
  finally
    LVistas.Free;
  end;
end;

/// <summary>True si el grupo pasa los filtros de cantidad y de unidades.</summary>
function CumpleGrupo(const AApariciones: TArray<TSimboloRepetido>; const ACriterios: TCriteriosRepetidos): Boolean;
begin
  Result := (Integer(Length(AApariciones)) >= ACriterios.ApariccionesMinimas) and
    ((ACriterios.ApariccionesMaximas <= 0) or (Integer(Length(AApariciones)) <= ACriterios.ApariccionesMaximas));
  if Result and ACriterios.SoloUnidadesDistintas then
    Result := ContarRutasDistintas(AApariciones) >= 2;
end;

class function TTiposRepetidos.Agrupar(const ASimbolos: TArray<TSimboloRepetido>;
  const ACriterios: TCriteriosRepetidos): TArray<TGrupoRepetido>;
var
  LGrupos: TObjectDictionary<string, TList<TSimboloRepetido>>;
  LSimbolo: TSimboloRepetido;
  LClave: string;
  LLista: TList<TSimboloRepetido>;
  LSalida: TList<TGrupoRepetido>;
  LGrupo: TGrupoRepetido;
  LArray: TArray<TSimboloRepetido>;
  LPar: TPair<string, TList<TSimboloRepetido>>;
  LCriterios: TCriteriosRepetidos;
begin
  LCriterios := Normalizar(ACriterios);
  LGrupos := TObjectDictionary<string, TList<TSimboloRepetido>>.Create([doOwnsValues]);
  LSalida := TList<TGrupoRepetido>.Create;
  try
    for LSimbolo in ASimbolos do
    begin
      // La longitud se mide en caracteres del nombre, sin el nombre de la unidad.
      if (LCriterios.LongitudMinima > 0) and (Length(LSimbolo.Nombre) < LCriterios.LongitudMinima) then
        Continue;
      if (LCriterios.LongitudMaxima > 0) and (Length(LSimbolo.Nombre) > LCriterios.LongitudMaxima) then
        Continue;
      LClave := LowerCase(LSimbolo.Tipo) + '|' + LowerCase(LSimbolo.Nombre);
      if not LGrupos.TryGetValue(LClave, LLista) then
      begin
        LLista := TList<TSimboloRepetido>.Create;
        LGrupos.Add(LClave, LLista);
      end;
      LLista.Add(LSimbolo);
    end;

    for LPar in LGrupos do
    begin
      LArray := LPar.Value.ToArray;
      if not CumpleGrupo(LArray, LCriterios) then
        Continue;
      LGrupo.Nombre := LArray[0].Nombre;
      LGrupo.Tipo := LArray[0].Tipo;
      LGrupo.Apariciones := LArray;
      LSalida.Add(LGrupo);
    end;

    // Los más repetidos primero; a igualdad, por nombre.
    LSalida.Sort(TComparer<TGrupoRepetido>.Construct(
      function(const A, B: TGrupoRepetido): Integer
      begin
        Result := Integer(Length(B.Apariciones)) - Integer(Length(A.Apariciones));
        if Result = 0 then
          Result := CompareText(A.Nombre, B.Nombre);
      end));
    Result := LSalida.ToArray;
  finally
    LSalida.Free;
    LGrupos.Free;
  end;
end;

class function TTiposRepetidos.LeerLineas(const ARuta: string): TArray<string>;
var
  LBytes, LRecodificado: TBytes;
  LTexto: string;
  I: Integer;
  LCoincide: Boolean;
begin
  LBytes := TFile.ReadAllBytes(ARuta);
  LTexto := '';
  try
    LTexto := TEncoding.UTF8.GetString(LBytes);
    // Es UTF-8 válido solo si al volver a codificarlo sale lo mismo.
    LRecodificado := TEncoding.UTF8.GetBytes(LTexto);
    LCoincide := Length(LRecodificado) = Length(LBytes);
    if LCoincide and (Length(LBytes) > 0) then
      for I := 0 to Integer(High(LBytes)) do
        if LRecodificado[I] <> LBytes[I] then
        begin
          LCoincide := False;
          Break;
        end;
    if not LCoincide then
      LTexto := '';
  except
    on Exception do
      LTexto := '';
  end;
  if (LTexto = '') and (Length(LBytes) > 0) then
    LTexto := TEncoding.ANSI.GetString(LBytes);
  // Un solo separador de línea: así cada línea conserva su número.
  LTexto := LTexto.Replace(#13#10, #10).Replace(#13, #10);
  Result := LTexto.Split([#10]);
end;

class function TTiposRepetidos.NormalizarCuerpo(const ALineas: TArray<string>; AInicio, AFin: Integer): string;
var
  I: Integer;
  LLinea: string;
  LTexto: TStringBuilder;
begin
  LTexto := TStringBuilder.Create;
  try
    for I := Max(AInicio, 1) to Min(AFin, Integer(Length(ALineas))) do
    begin
      LLinea := Trim(ALineas[I - 1]);
      if LLinea <> '' then
        LTexto.Append(LLinea).Append(#10);
    end;
    Result := LTexto.ToString;
  finally
    LTexto.Free;
  end;
end;

/// <summary>Parte un grupo por el código: cada subgrupo tiene apariciones con el mismo código. Lee cada archivo una vez.</summary>
function PartirPorCuerpo(const AGrupo: TGrupoRepetido; const ACriterios: TCriteriosRepetidos;
  ALineas: TDictionary<string, TArray<string>>): TArray<TGrupoRepetido>;
var
  LPorHash: TObjectDictionary<string, TList<TSimboloRepetido>>;
  LAparicion: TSimboloRepetido;
  LLineas: TArray<string>;
  LHash: string;
  LLista: TList<TSimboloRepetido>;
  LSalida: TList<TGrupoRepetido>;
  LGrupo: TGrupoRepetido;
  LPar: TPair<string, TList<TSimboloRepetido>>;
  LArray: TArray<TSimboloRepetido>;
  I: Integer;
begin
  LPorHash := TObjectDictionary<string, TList<TSimboloRepetido>>.Create([doOwnsValues]);
  LSalida := TList<TGrupoRepetido>.Create;
  try
    for I := 0 to Integer(High(AGrupo.Apariciones)) do
    begin
      LAparicion := AGrupo.Apariciones[I];
      if not ALineas.TryGetValue(LowerCase(LAparicion.Ruta), LLineas) then
      begin
        // Un archivo indexado que ya no está en disco (el índice va por detrás) no tiene código que comparar.
        LLineas := nil;
        if TFile.Exists(LAparicion.Ruta) then
        try
          LLineas := TTiposRepetidos.LeerLineas(LAparicion.Ruta);
        except
          on Exception do
            LLineas := nil;
        end;
        ALineas.Add(LowerCase(LAparicion.Ruta), LLineas);
      end;
      LHash := '';
      if Length(LLineas) > 0 then
        LHash := THashSHA2.GetHashString(TTiposRepetidos.NormalizarCuerpo(LLineas, LAparicion.Linea, LAparicion.LineaFin));
      LAparicion.Hash := LHash;
      if not LPorHash.TryGetValue(LHash, LLista) then
      begin
        LLista := TList<TSimboloRepetido>.Create;
        LPorHash.Add(LHash, LLista);
      end;
      LLista.Add(LAparicion);
    end;

    for LPar in LPorHash do
    begin
      LArray := LPar.Value.ToArray;
      // Sin hash (archivo ilegible) no hay código que comparar: no cuenta como repetido.
      if (LPar.Key = '') or not CumpleGrupo(LArray, ACriterios) then
        Continue;
      LGrupo.Nombre := AGrupo.Nombre;
      LGrupo.Tipo := AGrupo.Tipo;
      LGrupo.Apariciones := LArray;
      LSalida.Add(LGrupo);
    end;
    Result := LSalida.ToArray;
  finally
    LSalida.Free;
    LPorHash.Free;
  end;
end;

class function TTiposRepetidos.Buscar(ATrabajoId: Integer; const ACriterios: TCriteriosRepetidos; ALimite: Integer;
  out ATotal: Integer): TArray<TGrupoRepetido>;
var
  LCriterios: TCriteriosRepetidos;
  LSimbolos: TList<TSimboloRepetido>;
  LSimbolo: TSimboloRepetido;
  LConsulta: TFDQuery;
  LTipos: string;
  LTipo: string;
  LGrupos: TArray<TGrupoRepetido>;
  LGrupo: TGrupoRepetido;
  LLineas: TDictionary<string, TArray<string>>;
  LSalida: TList<TGrupoRepetido>;
  LPartes: TArray<TGrupoRepetido>;
  I: Integer;
begin
  LCriterios := Normalizar(ACriterios);
  LTipos := '';
  for LTipo in LCriterios.Tipos do
  begin
    if LTipos <> '' then
      LTipos := LTipos + ', ';
    LTipos := LTipos + '''' + LTipo + '''';
  end;

  LSimbolos := TList<TSimboloRepetido>.Create;
  LSalida := TList<TGrupoRepetido>.Create;
  LLineas := TDictionary<string, TArray<string>>.Create;
  try
    // Solo lee: por la conexión de lectura. Las declaraciones adelantadas («TX = class;») se descartan.
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LConsulta.Open('SELECT s.nombre, s.tipo, a.ruta, s.linea_inicio, s.linea_fin FROM simbolos s ' +
          'JOIN archivos a ON a.id = s.archivo_id WHERE a.trabajo_id = ? AND s.tipo IN (' + LTipos + ')' +
          ' AND NOT EXISTS (SELECT 1 FROM simbolos t WHERE t.archivo_id = s.archivo_id AND t.tipo = s.tipo ' +
          'AND t.nombre_minusculas = s.nombre_minusculas AND t.linea_inicio > s.linea_inicio)' +
          TAmbito.SqlSinVendor('a') + ' ORDER BY s.nombre_minusculas, a.ruta_minusculas', [ATrabajoId]);
        while not LConsulta.Eof do
        begin
          LSimbolo.Nombre := LConsulta.Fields[0].AsString;
          LSimbolo.Tipo := LConsulta.Fields[1].AsString;
          LSimbolo.Ruta := LConsulta.Fields[2].AsString;
          LSimbolo.Linea := Integer(LConsulta.Fields[3].AsInteger);
          LSimbolo.LineaFin := Integer(LConsulta.Fields[4].AsInteger);
          LSimbolo.Hash := '';
          LSimbolos.Add(LSimbolo);
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;

    LGrupos := Agrupar(LSimbolos.ToArray, LCriterios);
    // Leer archivos (fuera del cerrojo): solo para los grupos que llegan aquí.
    for LGrupo in LGrupos do
    begin
      if LCriterios.SoloCuerpoIgual then
      begin
        LPartes := PartirPorCuerpo(LGrupo, LCriterios, LLineas);
        for I := 0 to Integer(Length(LPartes)) - 1 do
          LSalida.Add(LPartes[I]);
      end
      else
        LSalida.Add(LGrupo);
    end;

    ATotal := Integer(LSalida.Count);
    if (ALimite > 0) and (LSalida.Count > ALimite) then
      LSalida.Count := ALimite;
    Result := LSalida.ToArray;
  finally
    LLineas.Free;
    LSalida.Free;
    LSimbolos.Free;
  end;
end;

end.
