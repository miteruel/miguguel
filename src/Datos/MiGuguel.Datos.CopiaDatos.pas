// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.CopiaDatos;

interface

uses
  System.SysUtils;

type
  /// <summary>Un zip de la carpeta de la copia diaria. La fecha y la base salen de su nombre.</summary>
  TCopiaDatos = record
    Nombre: string;
    Ruta: string;
    Base: string;
    Fecha: TDateTime;
    Tamano: Int64;
  end;

  TFilasTabla = record
    Tabla: string;
    Filas: Int64;
  end;

  /// <summary>
  /// Copia pequeña con lo que no se puede rehacer indexando (encargos, bitácora, decisiones, notas, recetas...). Dentro del
  /// zip hay una base de MiGuguel entera con el índice vacío: para recuperarla basta con usarla y reindexar. Lee la base por
  /// una conexión propia y en una sola transacción, así que no toma el cerrojo ni hace esperar a nadie. No va cifrada.
  /// </summary>
  TCopiaDeDatos = class sealed
  public const
    /// <summary>De los meses pasados se conserva una copia por mes, hasta este número.</summary>
    MesesConservados = 12;
    /// <summary>Lo que se copia, con sus ids. Una tabla nueva va aquí o en Excluidas: lo exige una prueba.</summary>
    Copiadas: array[0..43] of string = ('trabajos', 'ramas_excluidas', 'tipos_manuales', 'fotos', 'cambios_historial',
      'decisiones', 'notas', 'encargos', 'encargo_fotos', 'encargo_archivos', 'encargo_commits', 'encargo_tokens', 'acciones_agente',
      'gugu_capturados', 'gugu_sesiones', 'gugu_sobres', 'gugu_auditoria', 'gugu_eventos', 'recetas', 'recetas_informes',
      'recetas_pasos', 'recetas_dia', 'mis_reglas', 'hallazgos', 'hallazgos_analisis', 'tipos_hallazgo_descartados', 'pureza_rutinas',
      'evaluaciones', 'evaluaciones_resultados', 'evaluaciones_hallazgos', 'buzon', 'sesiones', 'suscripciones', 'reclamos',
      'parejas', 'parejas_conexion', 'avisos_recibidos', 'tareas_gugu', 'mcp_auditoria', 'uso_mcp', 'uso_otros_origenes', 'ajustes_internos',
      'errores', 'pruebas_fallos');
    /// <summary>
    /// El índice y lo que cuelga de él: se rehace reindexando (los resúmenes y los vectores, volviendo a pasar por el modelo).
    /// instantaneas_rutinas no se rehace, pero ocupa gigas y solo sirve para ver cómo crecieron las rutinas.
    /// </summary>
    Excluidas: array[0..26] of string = ('archivos', 'carpetas', 'simbolos', 'fragmentos', 'embeddings',
      'embeddings_carpetas', 'referencias', 'dependencias', 'campos_clase', 'proyecto_miembros', 'instantaneas_rutinas',
      'resumenes', 'resumenes_pasos', 'resumenes_carpetas', 'resumenes_carpetas_historial', 'entidades',
      'entidades_archivos', 'entidades_relaciones', 'estructuras', 'parcelas_archivos', 'parcelas_carpetas', 'clics',
      'ignorados', 'cambios', 'trabajo_fases', 'tareas_perfil', 'suscripciones_carpeta');
  public
    /// <summary>Nombre de la base sin ruta ni extensión, apto para el nombre del zip.</summary>
    class function NombreBase(const ARutaBaseDatos: string): string; static;
    /// <summary>True si es datos-BASE-AAAAMMDD-HHNNSS.zip, con su base y su fecha.</summary>
    class function LeerNombre(const ANombre: string; out ABase: string; out AFecha: TDateTime): Boolean; static;
    /// <summary>Las copias de esa base, la más reciente primero. Sin la carpeta, ninguna.</summary>
    class function Listar(const ACarpeta, ABase: string): TArray<TCopiaDatos>; static;
    class function Buscar(const ACarpeta, ABase, ANombre: string; out ACopia: TCopiaDatos): Boolean; static;
    /// <summary>
    /// Las que sobran de una lista ordenada como la de Listar. Se quedan todas las de hoy, la última de cada uno de los
    /// últimos ADias días con copia y la última de cada mes, hasta MesesConservados.
    /// </summary>
    class function Sobrantes(const ACopias: TArray<TCopiaDatos>; AHoy: TDateTime; ADias: Integer): TArray<TCopiaDatos>; static;
    /// <summary>Hace la copia, la vuelve a leer del disco para comprobarla y solo entonces borra las que sobran.</summary>
    class function Crear(const ARutaBaseDatos, ACarpeta: string; ADias: Integer): TCopiaDatos; static;
    /// <summary>Filas de cada tabla copiada que trae el zip, y su versión de esquema.</summary>
    class function Contenido(const ARutaZip: string; out AEsquema: Integer): TArray<TFilasTabla>; static;
    /// <summary>Lo mismo, de la base en uso.</summary>
    class function ContenidoActual: TArray<TFilasTabla>; static;
    /// <summary>Deja el contenido del zip en una base nueva, al día de esquema. Falla si ARutaNueva ya existe.</summary>
    class procedure Recuperar(const ARutaZip, ARutaNueva: string); static;
    /// <summary>True si se sabe que las dos rutas están en el mismo disco físico, aunque sean unidades distintas.</summary>
    class function MismoDisco(const ARuta, AOtra: string): Boolean; static;
  end;

implementation

uses
  System.Classes,
  System.DateUtils,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Hash,
  System.IOUtils,
  System.StrUtils,
  System.SyncObjs,
  System.Zip,
  FireDAC.Comp.Client,
  Winapi.Windows,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Copias,
  MiGuguel.Datos.Esquema,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Registro;

const
  Prefijo = 'datos-';
  Extension = '.zip';
  LargoFecha = 15; // AAAAMMDD-HHNNSS
  CarpetaTemporal = 'copia-en-curso';

var
  /// De una en una: comparten la carpeta temporal.
  GCerrojo: TCriticalSection;

/// <summary>Carpeta vacía junto a la base en uso. Lo que quede de una copia cortada a medias se borra aquí.</summary>
function PrepararTemporal(const ACarpetaBase: string): string;
begin
  Result := TPath.Combine(ACarpetaBase, CarpetaTemporal);
  if TDirectory.Exists(Result) then
    TDirectory.Delete(Result, True);
  TDirectory.CreateDirectory(Result);
end;

procedure QuitarTemporal(const ACarpeta: string);
begin
  try
    if TDirectory.Exists(ACarpeta) then
      TDirectory.Delete(ACarpeta, True);
  except
    on E: Exception do
      TRegistro.Aviso('No se pudo borrar la carpeta temporal de la copia: ' + E.Message);
  end;
end;

/// <summary>Saca la base del zip a ADestino. El nombre que traiga dentro no se usa como ruta.</summary>
procedure ExtraerBase(const AZip, ADestino: string);
var
  LZip: TZipFile;
  LFlujo: TStream;
  LCabecera: TZipHeader;
  LSalida: TFileStream;
begin
  LZip := TZipFile.Create;
  try
    LZip.Open(AZip, zmRead);
    if (LZip.FileCount <> 1) or not EndsText('.db', LZip.FileName[0]) then
      raise ECopiaError.Create(Tr('El zip no es una copia de datos de MiGuguel.'));
    LZip.Read(0, LFlujo, LCabecera);
    try
      LSalida := TFileStream.Create(ADestino, fmCreate);
      try
        LSalida.CopyFrom(LFlujo, LCabecera.UncompressedSize);
      finally
        LSalida.Free;
      end;
    finally
      LFlujo.Free;
    end;
  finally
    LZip.Free;
  end;
end;

function Entero(AConexion: TFDConnection; const ASql: string): Int64;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := AConexion;
    LConsulta.Open(ASql);
    Result := LConsulta.Fields[0].AsLargeInt;
  finally
    LConsulta.Free;
  end;
end;

function Textos(AConexion: TFDConnection; const ASql: string): TArray<string>;
var
  LConsulta: TFDQuery;
begin
  Result := nil;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := AConexion;
    LConsulta.Open(ASql);
    while not LConsulta.Eof do
    begin
      Result := Result + [LConsulta.Fields[0].AsString];
      LConsulta.Next;
    end;
  finally
    LConsulta.Free;
  end;
end;

function Contar(AConexion: TFDConnection): TArray<TFilasTabla>;
var
  LTabla: string;
  LExisten: TArray<string>;
  LUna: TFilasTabla;
begin
  Result := nil;
  LExisten := Textos(AConexion, 'SELECT name FROM sqlite_master WHERE type = ''table''');
  for LTabla in TCopiaDeDatos.Copiadas do
    if MatchText(LTabla, LExisten) then
    begin
      LUna.Tabla := LTabla;
      LUna.Filas := Entero(AConexion, 'SELECT COUNT(*) FROM ' + LTabla);
      Result := Result + [LUna];
    end;
end;

/// <summary>Deja el archivo suelto, sin -wal ni -shm, y cierra la conexión.</summary>
procedure CerrarSuelta(AConexion: TFDConnection);
begin
  AConexion.ExecSQL('PRAGMA journal_mode = DELETE');
  AConexion.Close;
end;

/// <summary>Crea en ADestino una base con el esquema de hoy y solo las tablas de Copiadas llenas.</summary>
procedure VolcarDatos(const AOrigen, ADestino: string);
var
  LConexion: TFDConnection;
  LTabla, LColumnas: string;
begin
  LConexion := TFabricaConexiones.CrearConexion(ADestino);
  try
    TMigraciones.Aplicar(LConexion);
    // Las tablas se llenan en cualquier orden; las relaciones ya se cumplían en el origen.
    LConexion.ExecSQL('PRAGMA foreign_keys = OFF');
    LConexion.ExecSQL('ATTACH DATABASE ? AS origen', [AOrigen]);
    // Una transacción: todas las tablas se leen en el mismo instante, aunque se esté escribiendo en la base.
    LConexion.StartTransaction;
    try
      for LTabla in TCopiaDeDatos.Copiadas do
      begin
        LColumnas := '"' + string.Join('", "', Textos(LConexion, 'SELECT name FROM pragma_table_info(''' + LTabla + ''')')) + '"';
        LConexion.ExecSQL('DELETE FROM main.' + LTabla);
        LConexion.ExecSQL('INSERT INTO main.' + LTabla + ' (' + LColumnas + ') SELECT ' + LColumnas + ' FROM origen.' + LTabla);
      end;
      // El índice va vacío: ningún trabajo está indexado ni a medias.
      LConexion.ExecSQL('UPDATE main.trabajos SET estado = ''inactivo'', fase = '''', progreso = 0, archivos_totales = 0, ' +
        'archivos_procesados = 0, embeddings_totales = 0, embeddings_procesados = 0, fecha_inicio = NULL, fecha_fin = NULL, ' +
        'ultimo_error = NULL');
      LConexion.Commit;
    except
      LConexion.Rollback;
      raise;
    end;
    LConexion.ExecSQL('DETACH DATABASE origen');
    CerrarSuelta(LConexion);
  finally
    LConexion.Free;
  end;
end;

class function TCopiaDeDatos.NombreBase(const ARutaBaseDatos: string): string;
var
  I: Integer;
begin
  Result := Copy(TPath.GetFileNameWithoutExtension(ARutaBaseDatos), 1, 40);
  for I := 1 to Length(Result) do
    if not CharInSet(Result[I], ['a' .. 'z', 'A' .. 'Z', '0' .. '9', '-', '_']) then
      Result[I] := '_';
end;

class function TCopiaDeDatos.LeerNombre(const ANombre: string; out ABase: string; out AFecha: TDateTime): Boolean;
var
  LMedio, LFecha: string;
  I: Integer;

  function Trozo(ADesde, ALargo: Integer): Word;
  begin
    Result := Word(StrToInt(Copy(LFecha, ADesde, ALargo)));
  end;

begin
  ABase := '';
  AFecha := 0;
  Result := False;
  if not (StartsText(Prefijo, ANombre) and EndsText(Extension, ANombre)) then
    Exit;
  LMedio := Copy(ANombre, Length(Prefijo) + 1, Length(ANombre) - Length(Prefijo) - Length(Extension));
  if Length(LMedio) < LargoFecha + 2 then
    Exit;
  LFecha := RightStr(LMedio, LargoFecha);
  ABase := Copy(LMedio, 1, Length(LMedio) - LargoFecha - 1);
  if (LMedio[Length(ABase) + 1] <> '-') or (NombreBase(ABase + '.db') <> ABase) then
    Exit;
  for I := 1 to LargoFecha do
    if (I = 9) <> (LFecha[I] = '-') then
      Exit
    else if (I <> 9) and not CharInSet(LFecha[I], ['0' .. '9']) then
      Exit;
  Result := TryEncodeDateTime(Trozo(1, 4), Trozo(5, 2), Trozo(7, 2), Trozo(10, 2), Trozo(12, 2), Trozo(14, 2), 0, AFecha);
end;

class function TCopiaDeDatos.Listar(const ACarpeta, ABase: string): TArray<TCopiaDatos>;
var
  LRuta: string;
  LCopia: TCopiaDatos;
begin
  Result := nil;
  if (ACarpeta = '') or not TDirectory.Exists(ACarpeta) then
    Exit;
  for LRuta in TDirectory.GetFiles(ACarpeta, Prefijo + '*' + Extension) do
  begin
    LCopia.Nombre := TPath.GetFileName(LRuta);
    LCopia.Ruta := LRuta;
    if not LeerNombre(LCopia.Nombre, LCopia.Base, LCopia.Fecha) or not SameText(LCopia.Base, ABase) then
      Continue;
    LCopia.Tamano := TFile.GetSize(LRuta);
    Result := Result + [LCopia];
  end;
  TArray.Sort<TCopiaDatos>(Result, TComparer<TCopiaDatos>.Construct(
    function(const AUna, AOtra: TCopiaDatos): Integer
    begin
      Result := CompareDateTime(AOtra.Fecha, AUna.Fecha);
    end));
end;

class function TCopiaDeDatos.Buscar(const ACarpeta, ABase, ANombre: string; out ACopia: TCopiaDatos): Boolean;
var
  LCopia: TCopiaDatos;
begin
  for LCopia in Listar(ACarpeta, ABase) do
    if LCopia.Nombre = ANombre then
    begin
      ACopia := LCopia;
      Exit(True);
    end;
  Result := False;
end;

class function TCopiaDeDatos.Sobrantes(const ACopias: TArray<TCopiaDatos>; AHoy: TDateTime;
  ADias: Integer): TArray<TCopiaDatos>;
var
  LCopia: TCopiaDatos;
  LDia, LMes, LUltimoDia, LUltimoMes, LDias, LMeses: Integer;
  LGuardar: Boolean;
begin
  Result := nil;
  LUltimoDia := -1;
  LUltimoMes := -1;
  LDias := 0;
  LMeses := 0;
  for LCopia in ACopias do
  begin
    LDia := Integer(Trunc(LCopia.Fecha));
    LMes := YearOf(LCopia.Fecha) * 12 + MonthOf(LCopia.Fecha);
    LGuardar := LDia >= Trunc(AHoy);
    if LDia <> LUltimoDia then
    begin
      LUltimoDia := LDia;
      Inc(LDias);
      LGuardar := LGuardar or (LDias <= ADias);
    end;
    if LMes <> LUltimoMes then
    begin
      LUltimoMes := LMes;
      Inc(LMeses);
      LGuardar := LGuardar or (LMeses <= MesesConservados);
    end;
    if not LGuardar then
      Result := Result + [LCopia];
  end;
end;

class function TCopiaDeDatos.Crear(const ARutaBaseDatos, ACarpeta: string; ADias: Integer): TCopiaDatos;
var
  LTemporal, LBase, LParcial, LLeida, LError: string;
  LMomento: TDateTime;
  LZip: TZipFile;
  LVieja: TCopiaDatos;
begin
  GCerrojo.Enter;
  try
    if not ForceDirectories(ACarpeta) then
      raise ECopiaError.Create(TrF('No se puede crear la carpeta de las copias: %s', [ACarpeta]));
    LTemporal := PrepararTemporal(ExtractFilePath(ARutaBaseDatos));
    LParcial := '';
    try
      LBase := TPath.Combine(LTemporal, 'miguguel.db');
      VolcarDatos(ARutaBaseDatos, LBase);
      if TGestorCopias.EspacioLibre(ACarpeta) < TFile.GetSize(LBase) then
        raise ECopiaEspacio.Create(TrF('No queda espacio para la copia en %s.', [ACarpeta]));

      Result.Base := NombreBase(ARutaBaseDatos);
      LMomento := Now;
      repeat
        Result.Nombre := Prefijo + Result.Base + '-' + FormatDateTime('yyyymmdd-hhnnss', LMomento, TFormatSettings.Invariant) +
          Extension;
        Result.Ruta := TPath.Combine(ACarpeta, Result.Nombre);
        LMomento := IncSecond(LMomento);
      until not TFile.Exists(Result.Ruta);
      // Con otro nombre hasta que esté comprobado: un corte a la mitad no deja nada que parezca una copia.
      LParcial := Result.Ruta + '.parcial';
      LZip := TZipFile.Create;
      try
        LZip.Open(LParcial, zmWrite);
        LZip.Add(LBase, 'miguguel.db');
        LZip.Close;
      finally
        LZip.Free;
      end;

      LLeida := TPath.Combine(LTemporal, 'leida.db');
      ExtraerBase(LParcial, LLeida);
      if THashSHA2.GetHashStringFromFile(LLeida) <> THashSHA2.GetHashStringFromFile(LBase) then
        raise ECopiaError.Create(Tr('Lo que se lee del zip no es lo que se guardó.'));
      LError := TGestorCopias.Comprobar(LLeida);
      if LError <> '' then
        raise ECopiaError.Create(TrF('La copia no supera la comprobación de integridad y se ha borrado: %s', [LError]));
      TFile.Move(LParcial, Result.Ruta);
      LParcial := '';
    finally
      if (LParcial <> '') and TFile.Exists(LParcial) then
        System.SysUtils.DeleteFile(LParcial);
      QuitarTemporal(LTemporal);
    end;
    LeerNombre(Result.Nombre, Result.Base, Result.Fecha);
    Result.Tamano := TFile.GetSize(Result.Ruta);

    for LVieja in Sobrantes(Listar(ACarpeta, Result.Base), Now, ADias) do
      if not System.SysUtils.DeleteFile(LVieja.Ruta) then
        TRegistro.Aviso('No se pudo borrar la copia antigua ' + LVieja.Ruta);
  finally
    GCerrojo.Leave;
  end;
end;

class function TCopiaDeDatos.Contenido(const ARutaZip: string; out AEsquema: Integer): TArray<TFilasTabla>;
var
  LTemporal, LBase: string;
  LConexion: TFDConnection;
begin
  GCerrojo.Enter;
  try
    LTemporal := PrepararTemporal(ExtractFilePath(TFabricaConexiones.RutaBaseDatos));
    try
      LBase := TPath.Combine(LTemporal, 'ver.db');
      ExtraerBase(ARutaZip, LBase);
      LConexion := TFabricaConexiones.CrearConexion(LBase);
      try
        AEsquema := Integer(Entero(LConexion, 'PRAGMA user_version'));
        Result := Contar(LConexion);
        LConexion.Close;
      finally
        LConexion.Free;
      end;
    finally
      QuitarTemporal(LTemporal);
    end;
  finally
    GCerrojo.Leave;
  end;
end;

class function TCopiaDeDatos.ContenidoActual: TArray<TFilasTabla>;
begin
  TFabricaConexiones.BloquearLectura;
  try
    Result := Contar(TFabricaConexiones.ParaLeer(TFabricaConexiones.Conexion));
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class procedure TCopiaDeDatos.Recuperar(const ARutaZip, ARutaNueva: string);
var
  LTemporal, LBase, LError: string;
  LConexion: TFDConnection;
begin
  if TFile.Exists(ARutaNueva) then
    raise ECopiaError.Create(Tr('Ya existe una base con ese nombre.'));
  ForceDirectories(ExtractFilePath(ARutaNueva));
  GCerrojo.Enter;
  try
    LTemporal := PrepararTemporal(ExtractFilePath(ARutaNueva));
    try
      LBase := TPath.Combine(LTemporal, 'recuperada.db');
      ExtraerBase(ARutaZip, LBase);
      LError := TGestorCopias.Comprobar(LBase);
      if LError <> '' then
        raise ECopiaError.Create(TrF('La copia está dañada: %s', [LError]));
      LConexion := TFabricaConexiones.CrearConexion(LBase);
      try
        // Una copia de una versión anterior se pone al día; una posterior se rechaza aquí.
        TMigraciones.Aplicar(LConexion);
        CerrarSuelta(LConexion);
      finally
        LConexion.Free;
      end;
      TFile.Move(LBase, ARutaNueva);
    finally
      QuitarTemporal(LTemporal);
    end;
  finally
    GCerrojo.Leave;
  end;
end;

/// <summary>Número del disco físico de una ruta con letra de unidad, o -1 si no se sabe (red, varios discos...).</summary>
function DiscoDe(const ARuta: string): Integer;
type
  TNumeroDispositivo = record
    Tipo, Numero, Particion: DWORD;
  end;
const
  PedirNumero = $002D1080; // IOCTL_STORAGE_GET_DEVICE_NUMBER
var
  LUnidad: string;
  LMango: THandle;
  LNumero: TNumeroDispositivo;
  LLeidos: DWORD;
begin
  Result := -1;
  LUnidad := ExtractFileDrive(ARuta);
  if (Length(LUnidad) <> 2) or (LUnidad[2] <> ':') then
    Exit;
  LMango := CreateFile(PChar('\\.\' + LUnidad), 0, FILE_SHARE_READ or FILE_SHARE_WRITE, nil, OPEN_EXISTING, 0, 0);
  if LMango = INVALID_HANDLE_VALUE then
    Exit;
  try
    if DeviceIoControl(LMango, PedirNumero, nil, 0, @LNumero, SizeOf(LNumero), LLeidos, nil) then
      Result := Integer(LNumero.Numero);
  finally
    CloseHandle(LMango);
  end;
end;

class function TCopiaDeDatos.MismoDisco(const ARuta, AOtra: string): Boolean;
var
  LDisco: Integer;
begin
  if SameText(ExtractFileDrive(ARuta), ExtractFileDrive(AOtra)) then
    Exit(True);
  LDisco := DiscoDe(ARuta);
  Result := (LDisco >= 0) and (LDisco = DiscoDe(AOtra));
end;

initialization
  GCerrojo := TCriticalSection.Create;

finalization
  GCerrojo.Free;

end.
