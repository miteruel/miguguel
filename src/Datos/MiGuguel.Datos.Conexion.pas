// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Conexion;

interface

uses
  System.SyncObjs,
  System.SysUtils,
  FireDAC.Comp.Client,
  FireDAC.Phys.SQLite,
  MiGuguel.Datos.Bloqueos;

type
  /// <summary>Error de la capa de datos (driver no inicializado, esquema incompatible, etc.).</summary>
  EDatosError = class(Exception);

  /// <summary>
  /// Una lectura no ha conseguido una conexión de lectura dentro del plazo (clave LecturaPlazoSeg): todas estaban ocupadas.
  /// El mensaje dice cuántas lecturas hay en curso y cuál es la más antigua. No es un fallo del programa: se puede reintentar.
  /// </summary>
  EBaseOcupada = class(EDatosError);

  /// <summary>
  /// Acceso a SQLite con una única conexión FireDAC para todo el proceso. Varias conexiones abiertas
  /// a la misma base (hilos de indexado, peticiones web) chocaban entre sí con SQLITE_BUSY/LOCKED,
  /// así que todas las operaciones van por una conexión compartida protegida con un lock recursivo.
  /// Todo acceso a Conexion debe ir entre Bloquear y Desbloquear (los repositorios ya lo hacen).
  /// Las consultas que solo leen pueden ir entre BloquearLectura y DesbloquearLectura: usan una conexión de solo
  /// lectura. Con WAL, esa conexión lee lo último confirmado aunque el indexador esté escribiendo, así que una búsqueda
  /// no espera a que termine el archivo que se está guardando.
  /// Las conexiones de lectura forman un grupo de ConfigurarLectura(lectores) ranuras (una por defecto, como siempre fue):
  /// cada sección de lectura toma una ranura libre para ella sola y la devuelve al salir. Con varias, una lectura lenta
  /// ocupa su ranura y las demás siguen; con una, todas las lecturas van en fila. Una ranura solo se pide cuando el hilo
  /// no tiene ningún cerrojo (si ya tiene el compartido, lee por él), así que el grupo no añade ningún orden de espera
  /// nuevo: lectura y después compartido, nunca al revés.
  /// El driver usa la sqlite3.dll de MiGuguel.ini (VendorLib): la de Delphi 13 no tiene FTS5 ni trigram.
  /// </summary>
  TFabricaConexiones = class sealed
  strict private
    class var FDriver: TFDPhysSQLiteDriverLink;
    class var FRutaBaseDatos: string;
    class var FCerrojo: TCriticalSection;
    class var FConexionUnica: TFDConnection;
    const MaxLectores = 8;
    /// <summary>Una conexión de solo lectura por ranura; se abre la primera vez que se usa la ranura.</summary>
    class var FConexionesLectura: array[0..MaxLectores - 1] of TFDConnection;
    class var FRanuraOcupada: array[0..MaxLectores - 1] of Boolean;
    /// <summary>Protege FRanuraOcupada. Se tiene solo el instante de elegir o soltar una ranura.</summary>
    class var FCerrojoRanuras: TCriticalSection;
    /// <summary>Las conexiones de lectura se abren de una en una.</summary>
    class var FCerrojoApertura: TCriticalSection;
    /// <summary>Un permiso por ranura en uso: quien lee toma uno. Siempre con MaxLectores de máximo, para no rehacerlo al cambiar.</summary>
    class var FSemaforoLectura: TSemaphore;
    /// <summary>Ranuras en servicio (permisos que hay en total). De 1 a MaxLectores.</summary>
    class var FLectores: Integer;
    /// <summary>Lo que espera una lectura por una ranura antes de rendirse. 0: sin plazo.</summary>
    class var FPlazoLecturaMs: Cardinal;
    /// <summary>La conexión de lectura no se pudo abrir: las lecturas usan la compartida.</summary>
    class var FLecturaNoDisponible: Boolean;
    class var FErrorLectura: string;
    class var FAntesDeLiberar: TProc;
    class var FVecDisponible: Boolean;
    class function AbrirConexion(const ARutaBD: string; AConVec: Boolean): TFDConnection; static;
    /// <summary>Abre la conexión de lectura de la ranura si hace falta. Llamar con la ranura ya tomada.</summary>
    class function PrepararLectura(ARanura: Integer): Boolean; static;
    /// <summary>Devuelve la ranura (si es válida) y su permiso.</summary>
    class procedure SoltarRanura(ARanura: Integer); static;
    /// <summary>
    /// Espera a que no quede ninguna lectura en curso y se queda con todos los permisos, para cerrar las conexiones de
    /// lectura. Devuelve cuántos tomó: los que hay que devolver con ReadmitirLectores. Si el hilo está dentro de una
    /// sección de lectura con ranura propia, esa ya la tiene y no la espera.
    /// </summary>
    class function ExcluirLectores: Integer; static;
    class procedure ReadmitirLectores(ACuantos: Integer); static;
    /// <summary>Cierra todas las conexiones de lectura. Llamar sin lectores dentro (ExcluirLectores).</summary>
    class procedure CerrarConexionesLectura; static;
  public
    const NombreExtensionVec = 'vec0';
    class constructor Create;
    class destructor Destroy;
    /// <summary>Fija la DLL de SQLite y la base de datos. Si cambia la base, se cierra la conexión anterior.</summary>
    class procedure Inicializar(const ARutaSQLite, ARutaBaseDatos: string);
    /// <summary>Crea una conexión nueva y configurada, aparte de la compartida. La libera quien la pide.</summary>
    class function CrearConexion(const ARutaBD: string): TFDConnection;
    /// <summary>Conexión compartida a la base de Inicializar. Usar siempre entre Bloquear y Desbloquear.</summary>
    class function Conexion: TFDConnection;
    /// <summary>Entra en la sección que usa la conexión compartida (recursiva).</summary>
    class procedure Bloquear;
    /// <summary>
    /// Como Bloquear, pero se rinde si en AMaxMs milisegundos no consigue el cerrojo: devuelve False y no lo tiene. Para
    /// hilos de fondo que no deben quedarse colgados para siempre esperándolo (el escritor de la auditoría del MCP al
    /// cerrar el programa, por ejemplo). Si devuelve True, hay que llamar a Desbloquear.
    /// </summary>
    class function IntentarBloquear(AMaxMs: Integer): Boolean;
    class procedure Desbloquear;
    /// <summary>
    /// Entra en una sección que solo lee. Mientras dure, Conexion devuelve la conexión de solo lectura (con
    /// PRAGMA query_only: cualquier escritura falla). Si el hilo ya tiene el cerrojo compartido, o la base es
    /// :memory:, o la conexión de lectura no se puede abrir, equivale a Bloquear: así el hilo ve sus propios
    /// cambios sin confirmar y nunca espera a la vez por los dos cerrojos en orden contrario. Dentro se puede llamar
    /// a Bloquear (por ejemplo, para registrar un error): mientras se tenga, Conexion vuelve a ser la compartida.
    /// </summary>
    class procedure BloquearLectura;
    class procedure DesbloquearLectura;
    /// <summary>
    /// Cuántas lecturas pueden ir a la vez (de 1 a 8; 1 es el comportamiento de siempre) y cuántos segundos espera una
    /// lectura por una conexión libre antes de fallar con EBaseOcupada (0: espera sin plazo, como siempre). Se llama al
    /// arrancar, fuera de una sección de lectura; al bajar el número espera a que terminen las lecturas que sobran.
    /// </summary>
    class procedure ConfigurarLectura(ALectores, APlazoSeg: Integer);
    /// <summary>Lecturas simultáneas configuradas.</summary>
    class function Lectores: Integer;
    /// <summary>Por qué no se pudo abrir la conexión de lectura (vacío si se abrió o aún no se intentó).</summary>
    class function ErrorLectura: string;
    /// <summary>
    /// Conexión con la que leer dentro de una sección de BloquearLectura, para los repositorios que reciben la conexión
    /// como parámetro: si es la compartida, la de lectura (si la sección la tiene); si es otra (pruebas, :memory:), esa.
    /// </summary>
    class function ParaLeer(AConexion: TFDConnection): TFDConnection;
    /// <summary>Cierra la conexión compartida y el driver.</summary>
    /// <summary>Acción que se ejecuta antes de liberar las conexiones (la auditoría escribe ahí lo pendiente).</summary>
    /// <summary>Ruta de la base de la conexiÃ³n compartida (la que dio Inicializar).</summary>
    class function RutaBaseDatos: string;
    class procedure EnAntesDeLiberar(AAccion: TProc);
    class procedure Liberar;
    class procedure LiberarReal;
    /// <summary>Comprueba que SQLite tiene FTS5 y el tokenizador trigram. Devuelve un mensaje descriptivo.</summary>
    class function ComprobarFTS5ConTrigram(out AMensaje: string): Boolean;
    /// <summary>
    /// True si la última conexión abierta cargó la extensión sqlite-vec (vec0.dll junto al ejecutable).
    /// Sin ella, la búsqueda semántica usa el cálculo en Pascal.
    /// </summary>
    class function VecDisponible: Boolean;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.Math,
  System.StrUtils,
  FireDAC.Stan.Intf,
  FireDAC.Stan.Option,
  FireDAC.Stan.Error,
  FireDAC.Stan.Def,
  FireDAC.Stan.Async,
  FireDAC.DApt,
  MiGuguel.Datos.CentinelaSql,
  MiGuguel.Nucleo.Registro;

const
  /// <summary>
  /// Caracteres como mucho de una cadena leída sin tipo declarado (FormatOptions.MaxStringSize). 16 millones: más que
  /// cualquier línea de un archivo que el indexador acepte.
  /// </summary>
  TamanoMaximoCadena = 16 * 1024 * 1024;

threadvar
  // Secciones de lectura anidadas del hilo, si la exterior se resolvió con el cerrojo compartido y, si no, qué ranura tiene.
  GProfundidadLectura: Integer;
  GLecturaCompartida: Boolean;
  GRanuraLectura: Integer;

class constructor TFabricaConexiones.Create;
begin
  FCerrojo := TCriticalSection.Create;
  FCerrojoRanuras := TCriticalSection.Create;
  FCerrojoApertura := TCriticalSection.Create;
  FLectores := 1;
  FSemaforoLectura := TSemaphore.Create(nil, FLectores, MaxLectores, '');
end;

class destructor TFabricaConexiones.Destroy;
begin
  Liberar;
  FSemaforoLectura.Free;
  FCerrojoApertura.Free;
  FCerrojoRanuras.Free;
  FCerrojo.Free;
end;

class function TFabricaConexiones.Lectores: Integer;
begin
  Result := FLectores;
end;

class procedure TFabricaConexiones.ConfigurarLectura(ALectores, APlazoSeg: Integer);
var
  LNuevo, I: Integer;
begin
  if APlazoSeg > 0 then
    FPlazoLecturaMs := Cardinal(APlazoSeg) * 1000
  else
    FPlazoLecturaMs := 0;
  LNuevo := ALectores;
  if LNuevo < 1 then
    LNuevo := 1;
  if LNuevo > MaxLectores then
    LNuevo := MaxLectores;
  // El semáforo no se rehace (podría haber hilos esperándolo): se le dan o se le quitan permisos.
  if LNuevo > FLectores then
    FSemaforoLectura.Release(LNuevo - FLectores)
  else
    for I := 1 to FLectores - LNuevo do
      FSemaforoLectura.Acquire;
  FLectores := LNuevo;
end;

class function TFabricaConexiones.ExcluirLectores: Integer;
var
  I: Integer;
begin
  Result := FLectores;
  if (GProfundidadLectura > 0) and not GLecturaCompartida then
    Dec(Result);
  for I := 1 to Result do
    FSemaforoLectura.Acquire;
end;

class procedure TFabricaConexiones.ReadmitirLectores(ACuantos: Integer);
begin
  if ACuantos > 0 then
    FSemaforoLectura.Release(ACuantos);
end;

class procedure TFabricaConexiones.CerrarConexionesLectura;
var
  I: Integer;
begin
  for I := 0 to MaxLectores - 1 do
    FreeAndNil(FConexionesLectura[I]);
  FLecturaNoDisponible := False;
end;

class procedure TFabricaConexiones.SoltarRanura(ARanura: Integer);
begin
  if ARanura >= 0 then
  begin
    FCerrojoRanuras.Enter;
    try
      FRanuraOcupada[ARanura] := False;
    finally
      FCerrojoRanuras.Leave;
    end;
  end;
  FSemaforoLectura.Release;
end;

class procedure TFabricaConexiones.Inicializar(const ARutaSQLite, ARutaBaseDatos: string);
var
  LTomados: Integer;
  LCambiaBase: Boolean;
begin
  // Orden de los cerrojos: primero la lectura y luego el compartido, como en una sección de lectura que
  // escribe un error. Al revés podrían bloquearse el uno al otro.
  // Si cambia la base, los lectores quedan fuera hasta que la ruta nueva está puesta: si entraran antes, abrirían
  // su conexión de lectura contra la base anterior y se quedarían leyendo de ella.
  LCambiaBase := FRutaBaseDatos <> ARutaBaseDatos;
  LTomados := 0;
  if LCambiaBase then
  begin
    LTomados := ExcluirLectores;
    CerrarConexionesLectura;
  end;
  try
    FCerrojo.Enter;
    try
      if FRutaBaseDatos <> ARutaBaseDatos then
        FreeAndNil(FConexionUnica);
      if FDriver = nil then
      begin
        FDriver := TFDPhysSQLiteDriverLink.Create(nil);
        FDriver.VendorLib := ARutaSQLite;
      end;
      FRutaBaseDatos := ARutaBaseDatos;
    finally
      FCerrojo.Leave;
    end;
  finally
    ReadmitirLectores(LTomados);
  end;
end;

class function TFabricaConexiones.CrearConexion(const ARutaBD: string): TFDConnection;
begin
  if FDriver = nil then
    raise EDatosError.Create(Tr('La fábrica de conexiones no está inicializada.'));
  if ARutaBD <> ':memory:' then
    ForceDirectories(ExtractFilePath(ARutaBD));

  // Primero con sqlite-vec. Si vec0.dll no está o no carga, se abre sin extensión.
  try
    Result := AbrirConexion(ARutaBD, True);
    FVecDisponible := True;
  except
    on E: Exception do
    begin
      // Si también falla sin extensión, el error de esta segunda apertura es el que sale.
      Result := AbrirConexion(ARutaBD, False);
      FVecDisponible := False;
    end;
  end;
end;

class function TFabricaConexiones.AbrirConexion(const ARutaBD: string; AConVec: Boolean): TFDConnection;
var
  LRegla: TFDMapRule;
begin
  Result := TFDConnection.Create(nil);
  try
    Result.DriverName := 'SQLite';
    Result.LoginPrompt := False;
    // FireDAC trae una columna INTEGER de SQLite como entero de 32 bits, aunque SQLite guarde 64: un tamaño de 3 GB
    // llegaba como -1294967296 (por AsString y por AsLargeInt). Todos los enteros se leen en 64 bits; AsInteger sigue
    // valiendo para los que caben.
    Result.FormatOptions.OwnMapRules := True;
    LRegla := Result.FormatOptions.MapRules.Add;
    LRegla.SourceDataType := dtInt32;
    LRegla.TargetDataType := dtInt64;
    // Las columnas sin tipo declarado (las de las tablas FTS5, como lineas_fts.texto) FireDAC las acota a MaxStringSize
    // caracteres, 32767 por defecto: una línea más larga (un recurso o un JSON incrustado en una sola línea) hacía fallar
    // /buscar y search_code con «Variable length column [texto] overflow». Es un tope, no un tamaño reservado por fila.
    Result.FormatOptions.MaxStringSize := TamanoMaximoCadena;
    Result.Params.Database := ARutaBD;
    // FireDAC abre SQLite con caché compartida por defecto. Con ella, un lector y un escritor de la misma tabla se
    // bloquean con «table is locked» (SQLITE_LOCKED, que ni siquiera espera el busy_timeout) en lugar de usar WAL,
    // y la conexión de lectura no serviría de nada mientras el indexador escribe.
    Result.Params.Values['SharedCache'] := 'False';
    // Y con bloqueo exclusivo (el valor por defecto de FireDAC) la primera conexión retiene el fichero entero y
    // ninguna otra puede abrirlo, ni siquiera para leer. En modo normal y con WAL, un escritor y varios lectores conviven.
    Result.Params.Values['LockingMode'] := 'Normal';
    // FireDAC aplica JournalMode=Delete al conectar: sobre una base en WAL eso pide acceso exclusivo (esperaba al
    // escritor hasta el busy_timeout) y la devolvería al modo antiguo. Se pide WAL, que no cambia nada si ya lo está.
    Result.Params.Values['JournalMode'] := 'WAL';
    if AConVec then
      // Nombre sin ruta: la DLL se busca junto al ejecutable. La ruta completa no funcionó con FireDAC.
      Result.Params.Values['Extensions'] := NombreExtensionVec;
    Result.Connected := True;
    Result.ExecSQL('PRAGMA busy_timeout = 30000');
    Result.ExecSQL('PRAGMA foreign_keys = ON');
    // Con WAL, NORMAL no sincroniza el disco en cada confirmación, solo en los puntos de control. La base no se
    // corrompe; ante un corte de luz se pueden perder las últimas confirmaciones, que la siguiente indexación rehace.
    Result.ExecSQL('PRAGMA synchronous = NORMAL');
    // Cada sentencia de más de TCentinelaSql.UmbralMs queda anotada (/perfil y registro), en todas las conexiones.
    TCentinelaSql.Vigilar(Result);
  except
    Result.Free;
    raise;
  end;
end;

class function TFabricaConexiones.VecDisponible: Boolean;
begin
  Result := FVecDisponible;
end;

class function TFabricaConexiones.Conexion: TFDConnection;
begin
  // En una sección de lectura con su ranura, y sin el compartido tomado, toca la conexión de lectura de esa ranura.
  // PrepararLectura ya la abrió al entrar.
  if (GProfundidadLectura > 0) and not GLecturaCompartida and not TBloqueos.RetenidoPorEsteHilo then
    Exit(FConexionesLectura[GRanuraLectura]);
  // Con la conexión ya creada no hace falta el cerrojo: es un puntero que se fija una vez. Tomarlo aquí hacía que
  // un lector, solo por evaluar Conexion como argumento, esperara a que el escritor soltara el cerrojo.
  if FConexionUnica <> nil then
    Exit(FConexionUnica);
  FCerrojo.Enter;
  try
    if FConexionUnica = nil then
      FConexionUnica := CrearConexion(FRutaBaseDatos);
    Result := FConexionUnica;
  finally
    FCerrojo.Leave;
  end;
end;

class function TFabricaConexiones.PrepararLectura(ARanura: Integer): Boolean;
var
  LConexion: TFDConnection;
begin
  if FLecturaNoDisponible then
    Exit(False);
  // La ranura es de este hilo: nadie más toca su conexión. Solo la apertura va de una en una.
  if FConexionesLectura[ARanura] = nil then
  begin
    FCerrojoApertura.Enter;
    try
      LConexion := nil;
      try
        LConexion := CrearConexion(FRutaBaseDatos);
        LConexion.ExecSQL('PRAGMA query_only = 1');
        FConexionesLectura[ARanura] := LConexion;
      except
        on E: Exception do
        begin
          LConexion.Free;
          FLecturaNoDisponible := True;
          FErrorLectura := E.Message;
          TRegistro.Aviso('conexión de solo lectura no disponible, las lecturas usan la compartida: ' + E.Message);
          Exit(False);
        end;
      end;
    finally
      FCerrojoApertura.Leave;
    end;
  end;
  Result := True;
end;

class procedure TFabricaConexiones.BloquearLectura;
var
  LPropia: Boolean;
  LRanura, I, LEnCurso, LSegundos: Integer;
  LEspera: TWaitResult;
  LEtiqueta: string;
begin
  if GProfundidadLectura > 0 then
  begin
    Inc(GProfundidadLectura);
    Exit;
  end;
  LPropia := False;
  if not TBloqueos.RetenidoPorEsteHilo and (FRutaBaseDatos <> '') and (FRutaBaseDatos <> ':memory:') then
  begin
    TBloqueos.EsperandoLectura;
    if FPlazoLecturaMs = 0 then
      LEspera := FSemaforoLectura.WaitFor
    else
      LEspera := FSemaforoLectura.WaitFor(FPlazoLecturaMs);
    if LEspera <> wrSignaled then
    begin
      // Sin ranura y sin haber cambiado nada del hilo: quien llama no ha entrado en la sección y no debe salir de ella.
      TBloqueos.EsperaLecturaAbandonada;
      LEnCurso := TBloqueos.LecturasEnCurso(LEtiqueta, LSegundos);
      // Dos frases enteras, con y sin la lectura más antigua. Las dos contienen «base de datos está ocupada»: es la marca
      // por la que TErroresMcp da el código «ocupado».
      if LEtiqueta <> '' then
        raise EBaseOcupada.Create(TrF('La base de datos está ocupada: %d lectura(s) en curso y ninguna ha terminado en ' +
          '%d s; la más antigua es «%s», desde hace %d s. Vuelve a intentarlo en unos segundos (claves LecturaPlazoSeg y ' +
          'LectoresParalelos).', [LEnCurso, FPlazoLecturaMs div 1000, LEtiqueta, LSegundos]));
      raise EBaseOcupada.Create(TrF('La base de datos está ocupada: %d lectura(s) en curso y ninguna ha terminado en %d s. ' +
        'Vuelve a intentarlo en unos segundos (claves LecturaPlazoSeg y LectoresParalelos).',
        [LEnCurso, FPlazoLecturaMs div 1000]));
    end;
    LRanura := -1;
    FCerrojoRanuras.Enter;
    try
      for I := 0 to MaxLectores - 1 do
        if not FRanuraOcupada[I] then
        begin
          FRanuraOcupada[I] := True;
          LRanura := I;
          Break;
        end;
    finally
      FCerrojoRanuras.Leave;
    end;
    TBloqueos.AdquiridoLectura;
    LPropia := (LRanura >= 0) and PrepararLectura(LRanura);
    if LPropia then
      GRanuraLectura := LRanura
    else
    begin
      TBloqueos.LiberandoLectura;
      SoltarRanura(LRanura);
    end;
  end;
  if not LPropia then
    Bloquear;
  GLecturaCompartida := not LPropia;
  GProfundidadLectura := 1;
end;

class function TFabricaConexiones.ErrorLectura: string;
begin
  Result := FErrorLectura;
end;

class function TFabricaConexiones.ParaLeer(AConexion: TFDConnection): TFDConnection;
begin
  if (AConexion <> nil) and (AConexion = FConexionUnica) then
    Result := Conexion
  else
    Result := AConexion;
end;

class procedure TFabricaConexiones.DesbloquearLectura;
begin
  // Sin sección abierta no hay nada que soltar (por ejemplo, si BloquearLectura lanzó EBaseOcupada).
  if GProfundidadLectura <= 0 then
    Exit;
  Dec(GProfundidadLectura);
  if GProfundidadLectura > 0 then
    Exit;
  if GLecturaCompartida then
    Desbloquear
  else
  begin
    TBloqueos.LiberandoLectura;
    SoltarRanura(GRanuraLectura);
  end;
  GLecturaCompartida := False;
end;

class procedure TFabricaConexiones.Bloquear;
begin
  TBloqueos.Esperando;
  FCerrojo.Enter;
  TBloqueos.Adquirido;
end;

class function TFabricaConexiones.IntentarBloquear(AMaxMs: Integer): Boolean;
var
  LLimite: UInt64;
begin
  LLimite := TThread.GetTickCount64 + UInt64(Max(0, AMaxMs));
  repeat
    if FCerrojo.TryEnter then
    begin
      // Para el vigilante es una entrada normal (sin la espera de los intentos).
      TBloqueos.Esperando;
      TBloqueos.Adquirido;
      Exit(True);
    end;
    if TThread.GetTickCount64 >= LLimite then
      Exit(False);
    TThread.Sleep(5);
  until False;
end;

class procedure TFabricaConexiones.Desbloquear;
begin
  TBloqueos.Liberando;
  FCerrojo.Leave;
end;

class function TFabricaConexiones.RutaBaseDatos: string;
begin
  Result := FRutaBaseDatos;
end;

class procedure TFabricaConexiones.EnAntesDeLiberar(AAccion: TProc);
begin
  FAntesDeLiberar := AAccion;
end;

class procedure TFabricaConexiones.Liberar;
begin
  if Assigned(FAntesDeLiberar) then
    FAntesDeLiberar();
  LiberarReal;
end;

class procedure TFabricaConexiones.LiberarReal;
var
  LTomados: Integer;
begin
  if FCerrojo = nil then
    Exit;
  LTomados := ExcluirLectores;
  try
    CerrarConexionesLectura;
  finally
    ReadmitirLectores(LTomados);
  end;
  FCerrojo.Enter;
  try
    FreeAndNil(FConexionUnica);
  finally
    FCerrojo.Leave;
  end;
  FreeAndNil(FDriver);
end;

class function TFabricaConexiones.ComprobarFTS5ConTrigram(out AMensaje: string): Boolean;
var
  LConexion: TFDConnection;
  LConsulta: TFDQuery;
begin
  Result := False;
  LConexion := nil;
  try
    LConexion := CrearConexion(':memory:');
    LConexion.ExecSQL('CREATE VIRTUAL TABLE comprobacion_fts5 USING fts5(texto, tokenize = ''unicode61 remove_diacritics 2'')');
    LConexion.ExecSQL('CREATE VIRTUAL TABLE comprobacion_trigram USING fts5(nombre, tokenize = ''trigram'')');
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := LConexion;
      LConsulta.Open('SELECT sqlite_version()');
      AMensaje := TrF('SQLite %s con FTS5 y tokenizador trigram: correcto.', [LConsulta.Fields[0].AsString]);
    finally
      LConsulta.Close;
      LConsulta.Free;
    end;
    Result := True;
  except
    on E: Exception do
      AMensaje := TrF('SQLite no permite FTS5 y/o el tokenizador trigram: %s', [E.Message]);
  end;
  LConexion.Free;
end;

end.
