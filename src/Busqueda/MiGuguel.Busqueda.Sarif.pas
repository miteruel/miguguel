unit MiGuguel.Busqueda.Sarif;

// Copyright: Antonio Alcazar Ruiz 2026
// Importa los avisos de un analizador externo en formato SARIF 2.1.0 (StaticCodeAnalyser con --report-sarif, Atlas con
// --check --format sarif y cualquier otro que lo exporte) como hallazgos del trabajo. No ejecuta nada: solo lee el
// archivo. Cada herramienta tiene su familia («sarif:atlas»), así que sus avisos no se mezclan con los propios, se
// filtran aparte y una importación nueva solo cierra los de esa misma herramienta.

interface

uses
  System.SysUtils;

type
  /// <summary>Lo que hizo (o haría, en vista previa) una importación.</summary>
  TResumenSarif = record
    /// <summary>Herramientas del archivo con su versión («Atlas 2.1.0»), separadas por coma.</summary>
    Herramientas: string;
    /// <summary>Familias de hallazgos en que van, separadas por coma.</summary>
    Familias: string;
    /// <summary>Resultados del archivo, todos.</summary>
    Resultados: Integer;
    /// <summary>De ellos, los de nivel menor que el mínimo pedido.</summary>
    PorDebajo: Integer;
    /// <summary>Los que no dicen archivo.</summary>
    SinUbicacion: Integer;
    /// <summary>Los de archivos que no están en el índice del trabajo (otro proyecto, una ruta que ya no existe).</summary>
    FueraDelIndice: Integer;
    /// <summary>Hasta cinco rutas de las que estaban fuera del índice, para ver por qué.</summary>
    EjemplosFuera: TArray<string>;
    /// <summary>Archivos con hallazgos y hallazgos que se guardan.</summary>
    Archivos: Integer;
    Hallazgos: Integer;
    Graves: Integer;
    Avisos: Integer;
    Infos: Integer;
    /// <summary>Archivos que tenían hallazgos vigentes de esa familia y ya no salen: pasan a no vigentes.</summary>
    Cerrados: Integer;
    /// <summary>False en vista previa: no se ha escrito nada.</summary>
    Guardado: Boolean;
  end;

  TImportadorSarif = class sealed
  public const
    /// <summary>Tamaño máximo del archivo: la revisión de Atlas de todo MiGuguel con notas son 5 MB.</summary>
    MaxBytes = 64 * 1024 * 1024;
    /// <summary>Nivel mínimo por defecto: sin las notas (en Atlas, 7610 de sus 9567 resultados son estilo).</summary>
    NivelPorDefecto = 'warning';
  public
    /// <summary>Carpeta de entrega de los SARIF: «sarif» junto a la base de datos. El cliente da el nombre, nunca la ruta.</summary>
    class function Carpeta: string; static;
    /// <summary>Nombres de los .sarif y .json de ACarpeta, por orden. Vacío si no existe.</summary>
    class function ArchivosDe(const ACarpeta: string): TArray<string>; static;
    /// <summary>
    /// Ruta de un archivo de ACarpeta a partir de su nombre. False con el motivo si el nombre trae carpetas, no es .sarif ni
    /// .json, no existe o pasa de MaxBytes.
    /// </summary>
    class function RutaDeNombre(const ACarpeta, ANombre: string; out ARuta, AError: string): Boolean; static;
    /// <summary>Familia de hallazgos de una herramienta: «sarif:» y su nombre en minúsculas, cifras, punto, guion y guion bajo.</summary>
    class function FamiliaDe(const AHerramienta: string): string; static;
    /// <summary>Tipo de hallazgo de una regla: en minúsculas, con «_» en lugar de lo que no sea letra o cifra; 60 como mucho.</summary>
    class function TipoDe(const ARegla: string): string; static;
    /// <summary>error → grave, warning → aviso, note y none → info.</summary>
    class function SeveridadDe(const ANivel: string): string; static;
    /// <summary>Orden de los niveles de SARIF: error 3, warning 2, note 1, none 0; -1 si no es un nivel.</summary>
    class function RangoNivel(const ANivel: string): Integer; static;
    /// <summary>
    /// Ruta local de una URI de SARIF: «file:///E:/x/a.pas» tal cual, o relativa a ABase (la ruta local de su uriBaseId, o
    /// la raíz del trabajo). Decodifica los %XX y normaliza las barras y los «..». Vacío si no es un archivo local.
    /// </summary>
    class function RutaDeUri(const AUri, ABase: string): string; static;
    /// <summary>
    /// Importa el SARIF AJson en el trabajo: los resultados de nivel ANivelMinimo o más, de archivos del índice, como
    /// hallazgos de la familia de su herramienta. Los ya existentes conservan su triaje; los que ya no salen pasan a no
    /// vigentes. Con AGuardar = False solo cuenta. Lanza EArgumentException si el texto no es SARIF.
    /// </summary>
    class function Importar(ATrabajoId: Integer; const ARaiz, AJson, ANivelMinimo: string;
      AGuardar: Boolean): TResumenSarif; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.Generics.Collections,
  System.IOUtils,
  System.JSON,
  System.StrUtils,
  FireDAC.Comp.Client,
  MiGuguel.Nucleo.Entorno,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Hallazgos,
  MiGuguel.Busqueda.HallazgosEstaticos;

const
  MaxEjemplosFuera = 5;

type
  TArchivoIndice = record
    Ruta: string;
    Hash: string;
  end;

  TReglaSarif = record
    Nivel: string;
    Descripcion: string;
    Confianza: string;
  end;

class function TImportadorSarif.Carpeta: string;
begin
  Result := TPath.Combine(ExtractFilePath(TEntorno.Configuracion.RutaBaseDatos), 'sarif');
end;

function EsExtensionSarif(const ANombre: string): Boolean;
begin
  Result := SameText(ExtractFileExt(ANombre), '.sarif') or SameText(ExtractFileExt(ANombre), '.json');
end;

class function TImportadorSarif.ArchivosDe(const ACarpeta: string): TArray<string>;
var
  LLista: TList<string>;
  LRuta: string;
begin
  LLista := TList<string>.Create;
  try
    if TDirectory.Exists(ACarpeta) then
      for LRuta in TDirectory.GetFiles(ACarpeta) do
        if EsExtensionSarif(LRuta) then
          LLista.Add(ExtractFileName(LRuta));
    LLista.Sort;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TImportadorSarif.RutaDeNombre(const ACarpeta, ANombre: string; out ARuta, AError: string): Boolean;
var
  LNombre: string;
begin
  Result := False;
  ARuta := '';
  LNombre := Trim(ANombre);
  if (LNombre = '') or (LastDelimiter('\/:', LNombre) > 0) or LNombre.Contains('..') then
  begin
    AError := TrF('Da solo el nombre del archivo (sin carpetas), de los que hay en %s.', [ACarpeta]);
    Exit;
  end;
  if not EsExtensionSarif(LNombre) then
  begin
    AError := Tr('El archivo debe ser .sarif o .json.');
    Exit;
  end;
  ARuta := TPath.Combine(ACarpeta, LNombre);
  if not TFile.Exists(ARuta) then
  begin
    AError := TrF('No hay ningún «%s» en %s.', [LNombre, ACarpeta]);
    Exit;
  end;
  if TFile.GetSize(ARuta) > MaxBytes then
  begin
    AError := TrF('«%s» pasa de %d MB.', [LNombre, MaxBytes div (1024 * 1024)]);
    Exit;
  end;
  Result := True;
end;

class function TImportadorSarif.FamiliaDe(const AHerramienta: string): string;
var
  LCaracter: Char;
  LNombre: string;
begin
  LNombre := '';
  for LCaracter in LowerCase(Trim(AHerramienta)) do
    if CharInSet(LCaracter, ['a'..'z', '0'..'9', '.', '-', '_']) then
      LNombre := LNombre + LCaracter;
  if LNombre = '' then
    LNombre := 'desconocida';
  Result := THallazgos.PrefijoFamiliaSarif + Copy(LNombre, 1, 40);
end;

class function TImportadorSarif.TipoDe(const ARegla: string): string;
var
  LCaracter: Char;
begin
  Result := '';
  for LCaracter in LowerCase(Trim(ARegla)) do
    if CharInSet(LCaracter, ['a'..'z', '0'..'9']) then
      Result := Result + LCaracter
    else if (Result <> '') and not Result.EndsWith('_') then
      Result := Result + '_';
  while Result.EndsWith('_') do
    Delete(Result, Length(Result), 1);
  Result := Copy(Result, 1, 60);
  if Result = '' then
    Result := 'sin_regla';
end;

class function TImportadorSarif.SeveridadDe(const ANivel: string): string;
begin
  case RangoNivel(ANivel) of
    3: Result := THallazgos.SeveridadGrave;
    2: Result := THallazgos.SeveridadAviso;
  else
    Result := THallazgos.SeveridadInfo;
  end;
end;

class function TImportadorSarif.RangoNivel(const ANivel: string): Integer;
begin
  Result := IndexText(Trim(ANivel), ['none', 'note', 'warning', 'error']);
end;

/// <summary>Decodifica los %XX de una URI como bytes UTF-8 (TNetEncoding cambiaría también los «+» por espacios).</summary>
function DecodificarPorcientos(const ATexto: string): string;
var
  LBytes: TBytes;
  LSalida: TList<Byte>;
  I, LValor: Integer;
begin
  LBytes := TEncoding.UTF8.GetBytes(ATexto);
  LSalida := TList<Byte>.Create;
  try
    I := 0;
    while I < Length(LBytes) do
    begin
      if (LBytes[I] = Ord('%')) and (I + 2 < Length(LBytes)) and
        TryStrToInt('$' + Char(LBytes[I + 1]) + Char(LBytes[I + 2]), LValor) then
      begin
        LSalida.Add(Byte(LValor));
        Inc(I, 3);
      end
      else
      begin
        LSalida.Add(LBytes[I]);
        Inc(I);
      end;
    end;
    Result := TEncoding.UTF8.GetString(LSalida.ToArray);
  finally
    LSalida.Free;
  end;
end;

class function TImportadorSarif.RutaDeUri(const AUri, ABase: string): string;
var
  LUri: string;
begin
  Result := '';
  LUri := Trim(AUri);
  if LUri = '' then
    Exit;
  if StartsText('file:', LUri) then
  begin
    Delete(LUri, 1, 5);
    // file:///E:/x (local) o file://servidor/x (red): las dos barras de la autoridad sobran en el primer caso.
    if StartsText('///', LUri) then
      Delete(LUri, 1, 3)
    else if StartsText('//', LUri) then
      LUri := '\\' + Copy(LUri, 3, MaxInt);
    LUri := DecodificarPorcientos(LUri).Replace('/', '\');
  end
  else if LUri.Contains('://') then
    Exit
  else
  begin
    LUri := DecodificarPorcientos(LUri).Replace('/', '\');
    if not TPath.IsPathRooted(LUri) then
    begin
      if ABase = '' then
        Exit;
      LUri := TPath.Combine(ABase, LUri);
    end;
  end;
  try
    Result := TPath.GetFullPath(LUri);
  except
    on E: Exception do
      Result := '';
  end;
end;

function Texto(AValor: TJSONValue; const ARuta: string): string;
var
  LValor: TJSONValue;
begin
  Result := '';
  if AValor = nil then
    Exit;
  LValor := AValor.FindValue(ARuta);
  if (LValor <> nil) and not (LValor is TJSONObject) and not (LValor is TJSONArray) then
    Result := LValor.Value;
end;

function Entero(AValor: TJSONValue; const ARuta: string): Integer;
begin
  Result := StrToIntDef(Texto(AValor, ARuta), 0);
end;

/// <summary>confidence (Atlas, StaticCodeAnalyser) o precision (la propiedad de SARIF para reglas) → baja, media o alta.</summary>
function ConfianzaDe(const AValor: string): string;
begin
  case IndexText(Trim(AValor), ['low', 'medium', 'high', 'very-high']) of
    0: Result := 'baja';
    2, 3: Result := 'alta';
  else
    Result := 'media';
  end;
end;

/// <summary>Archivos del índice del trabajo, por ruta en minúsculas.</summary>
function ArchivosDelTrabajo(ATrabajoId: Integer): TDictionary<string, TArchivoIndice>;
var
  LConsulta: TFDQuery;
  LArchivo: TArchivoIndice;
begin
  Result := TDictionary<string, TArchivoIndice>.Create;
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT ruta, COALESCE(hash, '''') FROM archivos WHERE trabajo_id = ?', [ATrabajoId]);
      while not LConsulta.Eof do
      begin
        LArchivo.Ruta := LConsulta.Fields[0].AsString;
        LArchivo.Hash := LConsulta.Fields[1].AsString;
        Result.AddOrSetValue(LowerCase(LArchivo.Ruta), LArchivo);
        LConsulta.Next;
      end;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

/// <summary>Rutas con hallazgos vigentes de una familia en el trabajo.</summary>
function RutasVigentes(ATrabajoId: Integer; const AFamilia: string): TArray<string>;
var
  LConsulta: TFDQuery;
  LLista: TList<string>;
begin
  LLista := TList<string>.Create;
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LConsulta.Open('SELECT DISTINCT ruta FROM hallazgos WHERE trabajo_id = ? AND familia = ? AND vigente = 1',
          [ATrabajoId, AFamilia]);
        while not LConsulta.Eof do
        begin
          LLista.Add(LConsulta.Fields[0].AsString);
          LConsulta.Next;
        end;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

function Agregar(const ALista, AValor: string): string;
begin
  if ALista = '' then
    Result := AValor
  else if ContainsText(', ' + ALista + ',', ', ' + AValor + ',') then
    Result := ALista
  else
    Result := ALista + ', ' + AValor;
end;

class function TImportadorSarif.Importar(ATrabajoId: Integer; const ARaiz, AJson, ANivelMinimo: string;
  AGuardar: Boolean): TResumenSarif;
var
  LRaizJson, LRegla, LResultado, LBase: TJSONValue;
  LRuns, LReglas, LResultados: TJSONArray;
  LBases: TJSONObject;
  LPar: TJSONPair;
  LArchivos: TDictionary<string, TArchivoIndice>;
  LReglasSarif: TDictionary<string, TReglaSarif>;
  LRutasBase: TDictionary<string, string>;
  LPorArchivo: TObjectDictionary<string, TList<THallazgoNuevo>>;
  LLineas: TDictionary<string, TArray<string>>;
  LGrupo: TList<THallazgoNuevo>;
  LDatosRegla: TReglaSarif;
  LArchivo: TArchivoIndice;
  LNuevo: THallazgoNuevo;
  LRun: TJSONValue;
  LMinimo, LIndiceRun: Integer;
  LHerramienta, LVersion, LFamilia, LNivel, LIdRegla, LUri, LRuta, LTextoMensaje, LDescripcion, LModelo: string;
  LDelArchivo: TArray<string>;
  LRutaVigente: string;
begin
  Result := Default(TResumenSarif);
  LMinimo := RangoNivel(ANivelMinimo);
  if LMinimo < 0 then
    raise EArgumentException.Create(Tr('nivel_minimo debe ser error, warning, note o none.'));
  LRaizJson := TJSONObject.ParseJSONValue(AJson);
  if not (LRaizJson is TJSONObject) then
  begin
    LRaizJson.Free;
    raise EArgumentException.Create(Tr('El archivo no es JSON: no es un informe SARIF.'));
  end;
  LArchivos := nil;
  LReglasSarif := TDictionary<string, TReglaSarif>.Create;
  LRutasBase := TDictionary<string, string>.Create;
  LLineas := TDictionary<string, TArray<string>>.Create;
  try
    if not TJSONObject(LRaizJson).TryGetValue<TJSONArray>('runs', LRuns) then
      raise EArgumentException.Create(Tr('No es un informe SARIF: falta la lista «runs».'));
    LArchivos := ArchivosDelTrabajo(ATrabajoId);
    for LIndiceRun := 0 to LRuns.Count - 1 do
    begin
      LRun := LRuns.Items[LIndiceRun];
      LHerramienta := Texto(LRun, 'tool.driver.name');
      LVersion := Texto(LRun, 'tool.driver.version');
      LFamilia := FamiliaDe(LHerramienta);
      LModelo := Trim(LHerramienta + ' ' + LVersion);
      Result.Herramientas := Agregar(Result.Herramientas, LModelo);
      Result.Familias := Agregar(Result.Familias, LFamilia);

      // Reglas: nivel por defecto, descripción corta (por si el resultado no trae mensaje) y precisión.
      LReglasSarif.Clear;
      if (LRun.FindValue('tool.driver.rules') is TJSONArray) then
      begin
        LReglas := TJSONArray(LRun.FindValue('tool.driver.rules'));
        for LRegla in LReglas do
        begin
          LDatosRegla.Nivel := Texto(LRegla, 'defaultConfiguration.level');
          LDatosRegla.Descripcion := Texto(LRegla, 'shortDescription.text');
          LDatosRegla.Confianza := Texto(LRegla, 'properties.precision');
          LReglasSarif.AddOrSetValue(Texto(LRegla, 'id'), LDatosRegla);
        end;
      end;
      // Bases de las rutas relativas: %SRCROOT% de Atlas, por ejemplo.
      LRutasBase.Clear;
      if LRun.FindValue('originalUriBaseIds') is TJSONObject then
      begin
        LBases := TJSONObject(LRun.FindValue('originalUriBaseIds'));
        for LPar in LBases do
        begin
          LBase := LPar.JsonValue;
          LRutasBase.AddOrSetValue(LPar.JsonString.Value, RutaDeUri(Texto(LBase, 'uri'), ''));
        end;
      end;

      LPorArchivo := TObjectDictionary<string, TList<THallazgoNuevo>>.Create([doOwnsValues]);
      try
        if LRun.FindValue('results') is TJSONArray then
        begin
          LResultados := TJSONArray(LRun.FindValue('results'));
          for LResultado in LResultados do
          begin
            Inc(Result.Resultados);
            LIdRegla := Texto(LResultado, 'ruleId');
            if not LReglasSarif.TryGetValue(LIdRegla, LDatosRegla) then
              LDatosRegla := Default(TReglaSarif);
            // Sin nivel en el resultado manda el de la regla, y sin él «warning» (lo que dice SARIF).
            LNivel := Texto(LResultado, 'level');
            if LNivel = '' then
              LNivel := LDatosRegla.Nivel;
            if RangoNivel(LNivel) < 0 then
              LNivel := 'warning';
            if RangoNivel(LNivel) < LMinimo then
            begin
              Inc(Result.PorDebajo);
              Continue;
            end;
            LUri := Texto(LResultado, 'locations[0].physicalLocation.artifactLocation.uri');
            if LUri = '' then
            begin
              Inc(Result.SinUbicacion);
              Continue;
            end;
            if not LRutasBase.TryGetValue(Texto(LResultado, 'locations[0].physicalLocation.artifactLocation.uriBaseId'),
              LRuta) then
              LRuta := ARaiz;
            LRuta := RutaDeUri(LUri, LRuta);
            if (LRuta = '') or not LArchivos.TryGetValue(LowerCase(LRuta), LArchivo) then
            begin
              Inc(Result.FueraDelIndice);
              if Length(Result.EjemplosFuera) < MaxEjemplosFuera then
                Result.EjemplosFuera := Result.EjemplosFuera + [IfThen(LRuta <> '', LRuta, LUri)];
              Continue;
            end;

            LNuevo := Default(THallazgoNuevo);
            LNuevo.Fuente := LFamilia;
            LNuevo.Tipo := TipoDe(LIdRegla);
            LNuevo.Severidad := SeveridadDe(LNivel);
            LDescripcion := Texto(LResultado, 'properties.confidence');
            if LDescripcion = '' then
              LDescripcion := LDatosRegla.Confianza;
            LNuevo.Confianza := ConfianzaDe(LDescripcion);
            LNuevo.Linea := Entero(LResultado, 'locations[0].physicalLocation.region.startLine');
            LTextoMensaje := Texto(LResultado, 'message.text');
            if LTextoMensaje = '' then
              LTextoMensaje := LDatosRegla.Descripcion;
            if LTextoMensaje = '' then
              LTextoMensaje := LIdRegla;
            LNuevo.Texto := LTextoMensaje;
            // La cita es la línea tal como está ahora en el disco: con ella se reconoce el hallazgo aunque se mueva.
            if not LLineas.TryGetValue(LArchivo.Ruta, LDelArchivo) then
            begin
              try
                LDelArchivo := THallazgosEstaticos.LeerLineas(LArchivo.Ruta);
              except
                on E: Exception do
                  LDelArchivo := nil;
              end;
              LLineas.Add(LArchivo.Ruta, LDelArchivo);
            end;
            if (LNuevo.Linea >= 1) and (LNuevo.Linea <= Length(LDelArchivo)) then
              LNuevo.Cita := Copy(Trim(LDelArchivo[LNuevo.Linea - 1]), 1, THallazgos.MaxCita);

            if not LPorArchivo.TryGetValue(LArchivo.Ruta, LGrupo) then
            begin
              LGrupo := TList<THallazgoNuevo>.Create;
              LPorArchivo.Add(LArchivo.Ruta, LGrupo);
            end;
            LGrupo.Add(LNuevo);
            Inc(Result.Hallazgos);
            case RangoNivel(LNivel) of
              3: Inc(Result.Graves);
              2: Inc(Result.Avisos);
            else
              Inc(Result.Infos);
            end;
          end;
        end;
        Inc(Result.Archivos, LPorArchivo.Count);

        if AGuardar then
          for LRuta in LPorArchivo.Keys do
          begin
            LArchivos.TryGetValue(LowerCase(LRuta), LArchivo);
            THallazgos.GuardarAnalisis(ATrabajoId, LRuta, LFamilia, LArchivo.Hash, LModelo, '', LPorArchivo[LRuta].ToArray);
          end;
        // Lo que esa herramienta tenía abierto en archivos que esta vez no salen: ya no se detecta.
        for LRutaVigente in RutasVigentes(ATrabajoId, LFamilia) do
          if not LPorArchivo.ContainsKey(LRutaVigente) then
          begin
            Inc(Result.Cerrados);
            if AGuardar then
            begin
              if not LArchivos.TryGetValue(LowerCase(LRutaVigente), LArchivo) then
                LArchivo := Default(TArchivoIndice);
              THallazgos.GuardarAnalisis(ATrabajoId, LRutaVigente, LFamilia, LArchivo.Hash, LModelo, '', nil);
            end;
          end;
      finally
        LPorArchivo.Free;
      end;
    end;
    Result.Guardado := AGuardar;
  finally
    LLineas.Free;
    LRutasBase.Free;
    LReglasSarif.Free;
    LArchivos.Free;
    LRaizJson.Free;
  end;
end;

end.
