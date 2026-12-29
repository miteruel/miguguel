// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Comprobaciones;

// Lanza la comprobación completa de un proyecto (tools\comprobar-todo.ps1) en segundo plano, la sigue y deja el
// resultado consultable. Lo usan las herramientas MCP comprobar_proyecto, estado_comprobacion y cancelar_comprobacion
// y la página /comprobaciones.
//
// Garantías: el comando es siempre el mismo (PowerShell con el script del proyecto, dentro de su raíz); nada de lo que
// llega de un cliente forma parte de la línea de comandos salvo el nombre del trabajo, y de ahí la raíz sale de la
// base. Una comprobación a la vez, con tiempo máximo (se mata todo el árbol de procesos) y un enfriamiento entre
// lanzamientos del mismo trabajo. La salida se guarda en un log; si crece demasiado, se corta la comprobación.
//
// Seguimiento: el proceso recibe en la variable MIGUGUEL_PROGRESO la ruta de un archivo donde puede dejar lo que está
// haciendo (comprobar-todo.ps1, el subpaso; el ejecutable de pruebas, la prueba en curso). Además se ven los procesos del
// job que siguen vivos, cuándo hubo actividad por última vez (salida nueva, progreso o CPU) y, con las duraciones de la
// última corrida que pasó, cuánto falta. Cada corrida deja junto a su log una ficha <id>.json para verla tras reiniciar.

interface

uses
  System.SysUtils,
  Winapi.Windows;

type
  /// <summary>ecAnterior: leída del disco, de una sesión anterior del servidor, sin estado final conocido.</summary>
  TEstadoComprobacion = (ecEnMarcha, ecOk, ecFallo, ecCancelada, ecAgotada, ecError, ecAnterior);

  /// <summary>Un proceso vivo dentro del job de una comprobación.</summary>
  TProcesoCorrida = record
    Pid: Cardinal;
    /// <summary>Nombre del ejecutable (MiGuguel.Tests.exe).</summary>
    Nombre: string;
    Ruta: string;
    /// <summary>Segundos desde que arrancó.</summary>
    Segundos: Integer;
    /// <summary>Segundos de CPU que lleva gastados.</summary>
    CpuSeg: Double;
  end;

  /// <summary>Lo que se sabe de una comprobación, en marcha o terminada.</summary>
  TInfoComprobacion = record
    Id: string;
    Trabajo: string;
    Raiz: string;
    /// <summary>Quién la pidió (nombre de sesión del buzón, o «web»).</summary>
    Agente: string;
    /// <summary>Nombre del script de la lista cerrada (generar_libro...), o vacío si es la comprobación completa.</summary>
    Script: string;
    /// <summary>Ruta completa del intérprete con que se lanzó (powershell.exe, python.exe).</summary>
    Interprete: string;
    Inicio: TDateTime;
    Fin: TDateTime;
    Estado: TEstadoComprobacion;
    /// <summary>Minutos máximos antes de matarla.</summary>
    MinutosMax: Integer;
    /// <summary>Paso en el que va (1 a PasosTotales); 0 si aún no ha escrito ninguno.</summary>
    Paso: Integer;
    PasosTotales: Integer;
    /// <summary>El paso tal como lo escribe el script, con subpaso: «4b».</summary>
    PasoClave: string;
    /// <summary>Lo que hace ese paso: «OpenAPI al día (comprobar-swagger.ps1)».</summary>
    PasoTexto: string;
    /// <summary>Cuándo se vio empezar el paso actual; 0 si no se sabe.</summary>
    PasoDesde: TDateTime;
    /// <summary>Código de salida del script; -1 si no ha terminado o no se pudo lanzar.</summary>
    CodigoSalida: Integer;
    /// <summary>Resumen de las pruebas (DUnitX), o -1 si el script no llegó a darlo.</summary>
    PruebasEncontradas: Integer;
    PruebasPasadas: Integer;
    PruebasFalladas: Integer;
    /// <summary>Líneas bajo «Fallos:» al final del script.</summary>
    Fallos: TArray<string>;
    /// <summary>Últimas líneas de la salida.</summary>
    Cola: string;
    RutaLog: string;
    /// <summary>Motivo si el estado es ecError.</summary>
    Detalle: string;
    /// <summary>Lo último que el proceso dijo que estaba haciendo (archivo MIGUGUEL_PROGRESO): «pruebas 640/985 ...».</summary>
    Ahora: string;
    /// <summary>Cuándo se escribió Ahora; 0 si no hay.</summary>
    AhoraDesde: TDateTime;
    /// <summary>Última vez que hubo salida nueva, progreso o uso de CPU; solo en marcha.</summary>
    UltimaActividad: TDateTime;
    /// <summary>Procesos vivos del job; solo en marcha.</summary>
    Procesos: TArray<TProcesoCorrida>;
    /// <summary>Lo que tardó la última corrida que pasó del mismo trabajo y script, en segundos; -1 si no se sabe.</summary>
    TipicaSeg: Integer;
    /// <summary>Segundos que faltan según esa corrida; -1 si no se sabe.</summary>
    FaltanSeg: Integer;
    function DuracionSeg: Integer;
    /// <summary>Segundos sin actividad (ni salida, ni progreso, ni CPU); 0 si no está en marcha.</summary>
    function SinActividadSeg: Integer;
  end;

  TComprobaciones = class sealed
  public const
    /// <summary>Corrida más reciente que se conserva en memoria; las anteriores solo quedan en sus logs.</summary>
    MaximoHistorial = 30;
    /// <summary>Si el log pasa de este tamaño, la comprobación se corta (bytes).</summary>
    MaximoLog = 20 * 1024 * 1024;
    /// <summary>Se lee como mucho esta parte final del log al interpretarlo (bytes).</summary>
    MaximoLectura = 2 * 1024 * 1024;
    NombreBloqueo = 'comprobando.lock';
    /// <summary>Variable de entorno con la ruta del archivo de progreso que el proceso puede escribir.</summary>
    VariableProgreso = 'MIGUGUEL_PROGRESO';
    /// <summary>A partir de estos segundos sin actividad, la página avisa de que puede estar colgada.</summary>
    AvisoSinActividadSeg = 120;
  public
    /// <summary>Ruta del script respecto a la raíz del trabajo. Solo las pruebas lo cambian.</summary>
    class var RutaScript: string;
    /// <summary>Argumentos fijos que siguen a -Raiz. Solo las pruebas lo cambian.</summary>
    class var ArgumentosFijos: string;
    /// <summary>Segundos que vale un «minuto» del tiempo máximo (60). Solo las pruebas lo bajan para no esperar.</summary>
    class var SegundosPorMinuto: Integer;
    /// <summary>
    /// Lanza la comprobación del trabajo ATrabajo, cuya raíz es ARaiz (sale de la base, no del cliente). Devuelve False
    /// con el motivo si no puede: ya hay una en marcha, el enfriamiento no ha pasado, el script no existe en la raíz,
    /// hay un bloqueo de otra compilación, etc. ACarpetaLogs se crea si falta.
    /// </summary>
    class function Iniciar(const ATrabajo, ARaiz, ACarpetaLogs, AAgente: string; AMinutosMax, AEnfriamientoSeg: Integer;
      out AId, AMotivo: string): Boolean; static;
    /// <summary>
    /// Lanza un script de la lista cerrada de MiGuguel.Nucleo.ScriptsProyecto con las mismas garantías: una cosa a la vez,
    /// tiempo máximo, enfriamiento, salida a un log y todo el árbol de procesos en un job. ARutaScript es relativa a la raíz
    /// y tiene que estar dentro de ella; AInterprete es «powershell» o «python»; AArgumentos son los argumentos ya
    /// validados. Con AConRaiz el script recibe -Raiz (solo PowerShell). Con AInterprete «ejecutable», ARutaScript es el propio
    /// programa y corre en su carpeta: así se lanzan las pruebas ya compiladas de un proyecto que no tiene los scripts de MiGuguel.
    /// </summary>
    class function IniciarScript(const ATrabajo, ARaiz, ACarpetaLogs, AAgente, ANombre, ARutaScript, AInterprete,
      AArgumentos: string; AConRaiz: Boolean; AMinutosMax, AEnfriamientoSeg: Integer; out AId, AMotivo: string): Boolean; static;
    /// <summary>
    /// Ruta completa del intérprete que se usaría: para «python», APythonConfigurado (clave PythonExe) si no está vacía, y
    /// si no, el python.exe que encuentra el servidor (carpeta del programa, sistema y PATH del proceso, que puede no ser
    /// el de una consola abierta después). False con el motivo si no existe o no se encuentra.
    /// </summary>
    class function ResolverInterprete(const AInterprete, APythonConfigurado: string; out ARuta, AMotivo: string): Boolean; static;
    /// <summary>
    /// Una línea para las vistas previas: «Intérprete: ruta», con un aviso si es el Python de la Microsoft Store, o por qué
    /// no se podría lanzar.
    /// </summary>
    class function DescribirInterprete(const AInterprete: string): string; static;
    /// <summary>ResolverInterprete con la clave PythonExe de la configuración en uso.</summary>
    class function InterpreteEnUso(const AInterprete: string; out ARuta, AMotivo: string): Boolean; static;
    /// <summary>La comprobación con ese id (la información se interpreta del log en este momento).</summary>
    class function Estado(const AId: string; out AInfo: TInfoComprobacion): Boolean; static;
    /// <summary>
    /// Una comprobación que ya no está en memoria (de una sesión anterior), leída de su ficha y su log en ACarpeta. False
    /// si el id no tiene la forma de un id o no hay nada suyo en la carpeta.
    /// </summary>
    class function DelDisco(const ACarpeta, AId: string; out AInfo: TInfoComprobacion): Boolean; static;
    /// <summary>Las de ACarpeta que no están en memoria, de la más reciente a la más antigua, sin leer sus logs.</summary>
    class function Anteriores(const ACarpeta: string; AMaximo: Integer): TArray<TInfoComprobacion>; static;
    /// <summary>True si AId tiene la forma de un id de comprobación (aaaammdd-hhnnss-XXXX).</summary>
    class function IdValido(const AId: string): Boolean; static;
    /// <summary>La más reciente de un trabajo, si hay alguna.</summary>
    class function UltimaDe(const ATrabajo: string; out AInfo: TInfoComprobacion): Boolean; static;
    /// <summary>Las comprobaciones conocidas, de la más reciente a la más antigua.</summary>
    class function Historial: TArray<TInfoComprobacion>; static;
    /// <summary>Pide parar la comprobación y mata sus procesos. False si no existe o ya había terminado.</summary>
    class function Cancelar(const AId: string): Boolean; static;
    /// <summary>True si hay alguna en marcha.</summary>
    class function HayEnMarcha: Boolean; static;
    /// <summary>Espera a que termine (para pruebas y para cerrar). True si terminó antes del plazo.</summary>
    class function Esperar(const AId: string; AMilisegundos: Cardinal): Boolean; static;
    /// <summary>Al cerrar la aplicación: cancela lo que siga en marcha y espera un poco a que acabe.</summary>
    class procedure DetenerTodo; static;
    /// <summary>Texto del estado, para mensajes.</summary>
    class function NombreEstado(AEstado: TEstadoComprobacion): string; static;
    /// <summary>Segundos como texto corto: «45 s», «3 min 20 s», «1 h 05 min».</summary>
    class function TextoDuracion(ASegundos: Integer): string; static;
    /// <summary>
    /// Líneas de texto llano sobre el avance: paso actual, cuánto lleva y cuánto falta, qué está haciendo ahora, procesos
    /// vivos e intérprete. Las usan la página y la herramienta MCP; quien las pinta en HTML las escapa.
    /// </summary>
    class function Seguimiento(const AInfo: TInfoComprobacion): TArray<string>; static;
    /// <summary>Aviso si una en marcha lleva AvisoSinActividadSeg o más sin actividad; vacío si no.</summary>
    class function AvisoInactividad(const AInfo: TInfoComprobacion): string; static;
    /// <summary>Interpreta un log (texto ya decodificado) y rellena paso, pruebas, fallos y cola de AInfo.</summary>
    class procedure Interpretar(const ATexto: string; var AInfo: TInfoComprobacion); static;
  end;

/// <summary>
/// Lanza ALinea en ADirectorio dentro de un job object (al cerrar el job mueren todos sus procesos), con ARutaLog como
/// salida. La entrada estándar es NUL: un proceso que lea de la entrada verá el fin de fichero. Devuelve el proceso y el
/// job, que el llamador cierra para parar el árbol entero. AVariables («NOMBRE=valor») se añaden al entorno.
/// </summary>
function LanzarProceso(const ALinea, ADirectorio, ARutaLog: string; out AProceso, AJob: THandle;
  out AMotivo: string): Boolean; overload;
function LanzarProceso(const ALinea, ADirectorio, ARutaLog: string; const AVariables: TArray<string>; out AProceso,
  AJob: THandle; out AMotivo: string): Boolean; overload;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.DateUtils,
  System.Generics.Collections,
  System.IOUtils,
  System.JSON,
  System.Math,
  System.RegularExpressions,
  System.StrUtils,
  System.SyncObjs,
  MiGuguel.Nucleo.Entorno,
  MiGuguel.Nucleo.LanzarProceso;

const
  ProcesoConsultaLimitada = $1000; // PROCESS_QUERY_LIMITED_INFORMATION
  CodigosEstado: array[TEstadoComprobacion] of string = ('en_marcha', 'ok', 'fallo', 'cancelada', 'agotada', 'error',
    'anterior');

type
  TContabilidadJob = record
    TotalUserTime: Int64;
    TotalKernelTime: Int64;
    ThisPeriodTotalUserTime: Int64;
    ThisPeriodTotalKernelTime: Int64;
    TotalPageFaultCount: DWORD;
    TotalProcesses: DWORD;
    ActiveProcesses: DWORD;
    TotalTerminatedProcesses: DWORD;
  end;

  TListaProcesosJob = record
    NumberOfAssignedProcesses: DWORD;
    NumberOfProcessIdsInList: DWORD;
    ProcessIdList: array[0..127] of ULONG_PTR;
  end;

  /// <summary>Un paso visto en el log y cuándo se vio empezar.</summary>
  TPasoVisto = record
    Clave: string;
    Desde: TDateTime;
  end;

  /// <summary>Una comprobación con su estado vivo. El hilo que la vigila es el único que cambia Estado y Fin.</summary>
  TCorrida = class
  public
    Info: TInfoComprobacion;
    Cancelar: Boolean;
    Terminada: TEvent;
    Proceso: THandle;
    Trabajo: THandle;
    FinalizadoEn: TDateTime;
    Pasos: TList<TPasoVisto>;
    UltimaActividad: TDateTime;
    constructor Create;
    destructor Destroy; override;
  end;

var
  GCerrojo: TCriticalSection;
  GCorridas: TObjectList<TCorrida>;

function QueryFullProcessImageNameW(hProcess: THandle; dwFlags: DWORD; lpExeName: PWideChar;
  var lpdwSize: DWORD): BOOL; stdcall; external kernel32 name 'QueryFullProcessImageNameW';

function TInfoComprobacion.DuracionSeg: Integer;
var
  LFin: TDateTime;
begin
  if Estado = ecEnMarcha then
    LFin := Now
  else
    LFin := Fin;
  if (LFin = 0) or (Inicio = 0) then
    Exit(0);
  Result := Integer(SecondsBetween(LFin, Inicio));
end;

function TInfoComprobacion.SinActividadSeg: Integer;
begin
  if (Estado <> ecEnMarcha) or (UltimaActividad = 0) then
    Exit(0);
  Result := Integer(SecondsBetween(Now, UltimaActividad));
end;

constructor TCorrida.Create;
begin
  inherited Create;
  Terminada := TEvent.Create(nil, True, False, '');
  Pasos := TList<TPasoVisto>.Create;
  Info.PasosTotales := 6;
  Info.CodigoSalida := -1;
  Info.PruebasEncontradas := -1;
  Info.PruebasPasadas := -1;
  Info.PruebasFalladas := -1;
  Info.TipicaSeg := -1;
  Info.FaltanSeg := -1;
end;

destructor TCorrida.Destroy;
begin
  Pasos.Free;
  Terminada.Free;
  inherited;
end;

class function TComprobaciones.NombreEstado(AEstado: TEstadoComprobacion): string;
begin
  case AEstado of
    ecEnMarcha: Result := Tr('en marcha');
    ecOk: Result := Tr('PASA');
    ecFallo: Result := Tr('NO PASA');
    ecCancelada: Result := Tr('cancelada');
    ecAgotada: Result := Tr('agotada (superó el tiempo máximo)');
    ecAnterior: Result := Tr('de una sesión anterior');
    else Result := Tr('error');
  end;
end;

class function TComprobaciones.TextoDuracion(ASegundos: Integer): string;
begin
  if ASegundos < 0 then
    Exit('?');
  if ASegundos < 60 then
    Exit(IntToStr(ASegundos) + ' s');
  if ASegundos < 3600 then
  begin
    if ASegundos mod 60 = 0 then
      Exit(IntToStr(ASegundos div 60) + ' min');
    Exit(IntToStr(ASegundos div 60) + ' min ' + IntToStr(ASegundos mod 60) + ' s');
  end;
  Result := IntToStr(ASegundos div 3600) + ' h ' + FormatFloat('00', (ASegundos mod 3600) div 60) + ' min';
end;

class function TComprobaciones.Seguimiento(const AInfo: TInfoComprobacion): TArray<string>;
var
  LLineas: TList<string>;
  LTexto: string;
  LProceso: TProcesoCorrida;
  LEnMarcha: Boolean;
begin
  LEnMarcha := AInfo.Estado = ecEnMarcha;
  LLineas := TList<string>.Create;
  try
    if AInfo.PasoClave <> '' then
    begin
      if AInfo.PasoTexto <> '' then
        LTexto := TrF('Paso %s de %d: %s', [AInfo.PasoClave, AInfo.PasosTotales, AInfo.PasoTexto])
      else
        LTexto := TrF('Paso %s de %d', [AInfo.PasoClave, AInfo.PasosTotales]);
      if LEnMarcha and (AInfo.PasoDesde > 0) then
        LTexto := TrF('%s, desde hace %s', [LTexto, TextoDuracion(Integer(SecondsBetween(Now, AInfo.PasoDesde)))]);
      LLineas.Add(LTexto + '.');
    end;
    if LEnMarcha then
    begin
      LTexto := TrF('Lleva %s', [TextoDuracion(AInfo.DuracionSeg)]);
      if AInfo.MinutosMax > 0 then
        LTexto := TrF('%s (se mata a los %d min)', [LTexto, AInfo.MinutosMax]);
      if AInfo.TipicaSeg < 0 then
        LTexto := TrF('%s. No se sabe cuánto falta: todavía no ha pasado ninguna igual en este trabajo.', [LTexto])
      else if AInfo.FaltanSeg > 0 then
        LTexto := TrF('%s; la última que pasó tardó %s: faltan unos %s.', [LTexto, TextoDuracion(AInfo.TipicaSeg),
          TextoDuracion(AInfo.FaltanSeg)])
      else
        LTexto := TrF('%s; ya pasa de lo que tardó la última que pasó (%s).', [LTexto, TextoDuracion(AInfo.TipicaSeg)]);
      LLineas.Add(LTexto);
    end
    else if AInfo.TipicaSeg >= 0 then
      LLineas.Add(TrF('La última que pasó en este trabajo tardó %s.', [TextoDuracion(AInfo.TipicaSeg)]));
    if AInfo.Ahora <> '' then
    begin
      if LEnMarcha then
        LTexto := TrF('Ahora: %s', [AInfo.Ahora])
      else
        LTexto := TrF('Lo último que dijo que hacía: %s', [AInfo.Ahora]);
      if LEnMarcha and (AInfo.AhoraDesde > 0) then
        LTexto := TrF('%s (hace %s)', [LTexto, TextoDuracion(Max(0, Integer(SecondsBetween(Now, AInfo.AhoraDesde))))]);
      LLineas.Add(LTexto);
    end;
    if LEnMarcha and (Length(AInfo.Procesos) > 0) then
    begin
      LTexto := '';
      for LProceso in AInfo.Procesos do
      begin
        if LTexto <> '' then
          LTexto := LTexto + '; ';
        LTexto := LTexto + TrF('%s (pid %d, lleva %s, CPU %s s)', [LProceso.Nombre, LProceso.Pid,
          TextoDuracion(LProceso.Segundos), FormatFloat('0.0', LProceso.CpuSeg)]);
      end;
      LLineas.Add(TrF('Procesos vivos: %s.', [LTexto]));
    end;
    if AInfo.Interprete <> '' then
      LLineas.Add(TrF('Intérprete: %s', [AInfo.Interprete]));
    Result := LLineas.ToArray;
  finally
    LLineas.Free;
  end;
end;

class function TComprobaciones.AvisoInactividad(const AInfo: TInfoComprobacion): string;
begin
  Result := '';
  if AInfo.SinActividadSeg >= AvisoSinActividadSeg then
    Result := TrF('Sin actividad desde hace %s: ni salida nueva, ni progreso, ni uso de CPU. Puede estar colgada: mira ' +
      '«Ahora» y los procesos vivos, y si no avanza, cancélala.', [TextoDuracion(AInfo.SinActividadSeg)]);
end;

/// <summary>Lee un entero tras «Etiqueta : N» en una línea; -1 si la línea no es de esa etiqueta.</summary>
function ValorTras(const ALinea, AEtiqueta: string): Integer;
var
  P: Integer;
begin
  Result := -1;
  if not StartsText(AEtiqueta, Trim(ALinea)) then
    Exit;
  P := Pos(':', ALinea);
  if P > 0 then
    Result := StrToIntDef(Trim(Copy(ALinea, P + 1, MaxInt)), -1);
end;

class procedure TComprobaciones.Interpretar(const ATexto: string; var AInfo: TInfoComprobacion);
var
  LLineas: TArray<string>;
  LLinea, LRecortada: string;
  LFallos: TList<string>;
  LEnFallos: Boolean;
  I, V: Integer;
  LCola: TStringBuilder;
  LPaso: TMatch;
begin
  LLineas := ATexto.Replace(#13, '').Split([#10]);
  LFallos := TList<string>.Create;
  LCola := TStringBuilder.Create;
  try
    LEnFallos := False;
    for LLinea in LLineas do
    begin
      LRecortada := Trim(LLinea);
      if LRecortada = '' then
        Continue;
      // «3/7 BOM de los .pas...» o «4b/7 OpenAPI al día...»: el paso en el que va.
      LPaso := TRegEx.Match(LRecortada, '^(\d{1,2})([a-z]?)/(\d{1,2})(?:\s+(.*))?$');
      if LPaso.Success then
      begin
        V := StrToIntDef(LPaso.Groups[1].Value, 0);
        I := StrToIntDef(LPaso.Groups[3].Value, 0);
        if (V > 0) and (I > 0) and (V <= I) then
        begin
          AInfo.Paso := V;
          AInfo.PasosTotales := I;
          AInfo.PasoClave := LPaso.Groups[1].Value + LPaso.Groups[2].Value;
          if LPaso.Groups.Count > 4 then
            AInfo.PasoTexto := Trim(LPaso.Groups[4].Value)
          else
            AInfo.PasoTexto := '';
          while AInfo.PasoTexto.EndsWith('.') do
            AInfo.PasoTexto := Copy(AInfo.PasoTexto, 1, Length(AInfo.PasoTexto) - 1);
        end;
      end;
      V := ValorTras(LRecortada, 'Tests Found');
      if V >= 0 then
        AInfo.PruebasEncontradas := V;
      V := ValorTras(LRecortada, 'Tests Passed');
      if V >= 0 then
        AInfo.PruebasPasadas := V;
      V := ValorTras(LRecortada, 'Tests Failed');
      if V >= 0 then
        AInfo.PruebasFalladas := V;
      if SameText(LRecortada, 'Fallos:') then
      begin
        LEnFallos := True;
        LFallos.Clear;
      end
      else if LEnFallos then
        LFallos.Add(LRecortada);
    end;
    // Cola: las últimas 15 líneas no vacías.
    I := Integer(Length(LLineas)) - 1;
    V := 0;
    while (I >= 0) and (V < 15) do
    begin
      if Trim(LLineas[I]) <> '' then
        Inc(V);
      Dec(I);
    end;
    for I := I + 1 to Integer(Length(LLineas)) - 1 do
      if Trim(LLineas[I]) <> '' then
        LCola.AppendLine(LLineas[I].TrimRight);
    AInfo.Fallos := LFallos.ToArray;
    AInfo.Cola := LCola.ToString.TrimRight;
  finally
    LCola.Free;
    LFallos.Free;
  end;
end;

/// <summary>Contenido del log, como mucho su parte final, decodificado con la página OEM de la consola.</summary>
function LeerLog(const ARuta: string): string;
var
  LFlujo: TFileStream;
  LCodificacion: TEncoding;
  LBytes: TBytes;
  LDesde: Int64;
  LCuenta: Integer;
begin
  Result := '';
  if not TFile.Exists(ARuta) then
    Exit;
  try
    LFlujo := TFileStream.Create(ARuta, fmOpenRead or fmShareDenyNone);
    try
      LDesde := 0;
      if LFlujo.Size > TComprobaciones.MaximoLectura then
        LDesde := LFlujo.Size - TComprobaciones.MaximoLectura;
      LFlujo.Position := LDesde;
      LCuenta := Integer(LFlujo.Size - LDesde);
      SetLength(LBytes, LCuenta);
      if LCuenta > 0 then
        LFlujo.ReadBuffer(LBytes[0], LCuenta);
    finally
      LFlujo.Free;
    end;
    LCodificacion := TEncoding.GetEncoding(Integer(GetOEMCP));
    try
      Result := LCodificacion.GetString(LBytes);
    finally
      LCodificacion.Free;
    end;
  except
    on E: Exception do
      Result := '';
  end;
end;

function RutaProgreso(const ARutaLog: string): string;
begin
  Result := ChangeFileExt(ARutaLog, '.progreso');
end;

function RutaFicha(const ARutaLog: string): string;
begin
  Result := ChangeFileExt(ARutaLog, '.json');
end;

/// <summary>La primera línea del archivo de progreso (como mucho 300 caracteres) y su fecha. Vacío si no hay.</summary>
procedure LeerProgreso(const ARutaLog: string; var AInfo: TInfoComprobacion);
var
  LRuta, LTexto: string;
  P: Integer;
begin
  AInfo.Ahora := '';
  AInfo.AhoraDesde := 0;
  LRuta := RutaProgreso(ARutaLog);
  try
    if not TFile.Exists(LRuta) then
      Exit;
    // UTF-8, con BOM o sin él (PowerShell y el ejecutable de pruebas lo escriben de las dos formas).
    LTexto := TFile.ReadAllText(LRuta, TEncoding.UTF8).Replace(#13, '');
    if LTexto.StartsWith(#$FEFF) then
      Delete(LTexto, 1, 1);
    P := Pos(#10, LTexto);
    if P > 0 then
      LTexto := Copy(LTexto, 1, P - 1);
    AInfo.Ahora := Copy(Trim(LTexto), 1, 300);
    AInfo.AhoraDesde := TFile.GetLastWriteTime(LRuta);
  except
    on E: Exception do
      AInfo.Ahora := '';
  end;
end;

/// <summary>Nombre de archivo seguro: letras, dígitos, guion y guion bajo.</summary>
function NombreSeguro(const ATexto: string): string;
var
  C: Char;
begin
  Result := '';
  for C in LowerCase(ATexto) do
    if CharInSet(C, ['a'..'z', '0'..'9', '-', '_']) then
      Result := Result + C
    else
      Result := Result + '_';
  if Result = '' then
    Result := '_';
end;

/// <summary>Archivo con las duraciones de la última corrida que pasó del mismo trabajo y script.</summary>
function RutaDuraciones(const ACarpeta, ATrabajo, AScript: string): string;
var
  LClave: string;
begin
  LClave := AScript;
  if LClave = '' then
    LClave := 'comprobacion';
  Result := TPath.Combine(ACarpeta, 'duraciones-' + NombreSeguro(ATrabajo) + '-' + NombreSeguro(LClave) + '.txt');
end;

/// <summary>Guarda «total=N» y una línea «clave=segundos» por paso, en el orden en que se vieron.</summary>
procedure GuardarDuraciones(ACorrida: TCorrida);
var
  LLineas: TStringList;
  I, LSegundos: Integer;
  LHasta: TDateTime;
begin
  LLineas := TStringList.Create;
  try
    LLineas.Add('total=' + IntToStr(ACorrida.Info.DuracionSeg));
    for I := 0 to Integer(ACorrida.Pasos.Count) - 1 do
    begin
      if I < Integer(ACorrida.Pasos.Count) - 1 then
        LHasta := ACorrida.Pasos[I + 1].Desde
      else
        LHasta := ACorrida.Info.Fin;
      LSegundos := Max(0, Integer(SecondsBetween(LHasta, ACorrida.Pasos[I].Desde)));
      LLineas.Add(ACorrida.Pasos[I].Clave + '=' + IntToStr(LSegundos));
    end;
    LLineas.SaveToFile(RutaDuraciones(ExtractFilePath(ACorrida.Info.RutaLog), ACorrida.Info.Trabajo, ACorrida.Info.Script),
      TEncoding.UTF8);
  finally
    LLineas.Free;
  end;
end;

/// <summary>Rellena TipicaSeg y FaltanSeg de una corrida en marcha con las duraciones guardadas.</summary>
procedure EstimarFalta(var AInfo: TInfoComprobacion);
var
  LLineas: TStringList;
  I, LIndice, LFalta, LEnPaso: Integer;
  LRuta: string;
begin
  AInfo.TipicaSeg := -1;
  AInfo.FaltanSeg := -1;
  LRuta := RutaDuraciones(ExtractFilePath(AInfo.RutaLog), AInfo.Trabajo, AInfo.Script);
  if not TFile.Exists(LRuta) then
    Exit;
  LLineas := TStringList.Create;
  try
    try
      LLineas.LoadFromFile(LRuta, TEncoding.UTF8);
    except
      on E: Exception do
        Exit;
    end;
    AInfo.TipicaSeg := StrToIntDef(LLineas.Values['total'], -1);
    if AInfo.Estado <> ecEnMarcha then
      Exit;
    LIndice := -1;
    if AInfo.PasoClave <> '' then
      for I := 1 to LLineas.Count - 1 do
        if SameText(LLineas.Names[I], AInfo.PasoClave) then
          LIndice := I;
    if (LIndice > 0) and (AInfo.PasoDesde > 0) then
    begin
      LEnPaso := Integer(SecondsBetween(Now, AInfo.PasoDesde));
      LFalta := Max(0, StrToIntDef(LLineas.ValueFromIndex[LIndice], 0) - LEnPaso);
      for I := LIndice + 1 to LLineas.Count - 1 do
        Inc(LFalta, StrToIntDef(LLineas.ValueFromIndex[I], 0));
      AInfo.FaltanSeg := LFalta;
    end
    else if AInfo.TipicaSeg >= 0 then
      AInfo.FaltanSeg := Max(0, AInfo.TipicaSeg - AInfo.DuracionSeg);
  finally
    LLineas.Free;
  end;
end;

function FechaIso(AFecha: TDateTime): string;
begin
  if AFecha = 0 then
    Exit('');
  Result := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', AFecha);
end;

function FechaDeIso(const ATexto: string): TDateTime;
var
  LFormato: TFormatSettings;
begin
  Result := 0;
  if Length(ATexto) < 19 then
    Exit;
  LFormato := TFormatSettings.Invariant;
  LFormato.DateSeparator := '-';
  LFormato.ShortDateFormat := 'yyyy-mm-dd';
  LFormato.TimeSeparator := ':';
  Result := StrToDateTimeDef(ATexto.Replace('T', ' '), 0, LFormato);
end;

/// <summary>Deja junto al log una ficha con los datos de la corrida, para verla después de reiniciar el servidor.</summary>
procedure GuardarFicha(const AInfo: TInfoComprobacion);
var
  LFicha: TJSONObject;
begin
  LFicha := TJSONObject.Create;
  try
    LFicha.AddPair('id', AInfo.Id);
    LFicha.AddPair('trabajo', AInfo.Trabajo);
    LFicha.AddPair('script', AInfo.Script);
    LFicha.AddPair('agente', AInfo.Agente);
    LFicha.AddPair('interprete', AInfo.Interprete);
    LFicha.AddPair('inicio', FechaIso(AInfo.Inicio));
    LFicha.AddPair('fin', FechaIso(AInfo.Fin));
    LFicha.AddPair('estado', CodigosEstado[AInfo.Estado]);
    LFicha.AddPair('codigo', TJSONNumber.Create(AInfo.CodigoSalida));
    LFicha.AddPair('minutos_max', TJSONNumber.Create(AInfo.MinutosMax));
    LFicha.AddPair('detalle', AInfo.Detalle);
    try
      TFile.WriteAllText(RutaFicha(AInfo.RutaLog), LFicha.ToJSON, TEncoding.UTF8);
    except
      on E: Exception do
        ;
    end;
  finally
    LFicha.Free;
  end;
end;

/// <summary>Copia del entorno sin variables que parezcan secretos, con AExtras («NOMBRE=valor») añadidas.</summary>
function EntornoLimpio(const AExtras: TArray<string>): string;
var
  LBloque, LPuntero: PChar;
  LVariable, LNombre, LExtra: string;
  LConstruido: TStringBuilder;
  LPisada: Boolean;
  P: Integer;
begin
  LConstruido := TStringBuilder.Create;
  try
    LBloque := GetEnvironmentStrings;
    try
      LPuntero := LBloque;
      while LPuntero^ <> #0 do
      begin
        LVariable := LPuntero;
        Inc(LPuntero, Length(LVariable) + 1);
        P := Pos('=', LVariable);
        if P <= 1 then
          Continue;
        LNombre := UpperCase(Copy(LVariable, 1, P - 1));
        if ContainsText(LNombre, 'KEY') or ContainsText(LNombre, 'TOKEN') or ContainsText(LNombre, 'SECRET') or
          ContainsText(LNombre, 'PASSWORD') or ContainsText(LNombre, 'PASSWD') then
          Continue;
        LPisada := False;
        for LExtra in AExtras do
          if StartsText(LNombre + '=', LExtra) then
            LPisada := True;
        if LPisada then
          Continue;
        LConstruido.Append(LVariable).Append(#0);
      end;
    finally
      FreeEnvironmentStrings(LBloque);
    end;
    for LExtra in AExtras do
      LConstruido.Append(LExtra).Append(#0);
    LConstruido.Append(#0);
    Result := LConstruido.ToString;
  finally
    LConstruido.Free;
  end;
end;

function LanzarProceso(const ALinea, ADirectorio, ARutaLog: string; out AProceso, AJob: THandle;
  out AMotivo: string): Boolean;
begin
  Result := LanzarProceso(ALinea, ADirectorio, ARutaLog, nil, AProceso, AJob, AMotivo);
end;

/// <summary>Lanza el proceso con la salida en el log y dentro de un job que mata todo el árbol. False con el motivo si falla.</summary>
function LanzarProceso(const ALinea, ADirectorio, ARutaLog: string; const AVariables: TArray<string>; out AProceso,
  AJob: THandle; out AMotivo: string): Boolean;
var
  LInicio: TStartupInfo;
  LInfo: TProcessInformation;
  LSeguridad: TSecurityAttributes;
  LSalida, LEntrada: THandle;
  LLimites: JOBOBJECT_EXTENDED_LIMIT_INFORMATION;
  LEntorno: string;
  LComando: string;
begin
  Result := False;
  AProceso := 0;
  AJob := 0;
  LSeguridad.nLength := SizeOf(LSeguridad);
  LSeguridad.lpSecurityDescriptor := nil;
  LSeguridad.bInheritHandle := True;
  LSalida := CreateFile(PChar(ARutaLog), GENERIC_WRITE, FILE_SHARE_READ, @LSeguridad, CREATE_ALWAYS,
    FILE_ATTRIBUTE_NORMAL, 0);
  if LSalida = INVALID_HANDLE_VALUE then
  begin
    AMotivo := TrF('No se pudo crear el log: %s', [SysErrorMessage(GetLastError)]);
    Exit;
  end;
  LEntrada := CreateFile('NUL', GENERIC_READ, FILE_SHARE_READ or FILE_SHARE_WRITE, @LSeguridad, OPEN_EXISTING,
    FILE_ATTRIBUTE_NORMAL, 0);
  try
    AJob := CreateJobObject(nil, nil);
    if AJob = 0 then
    begin
      AMotivo := TrF('No se pudo crear el job: %s', [SysErrorMessage(GetLastError)]);
      Exit;
    end;
    FillChar(LLimites, SizeOf(LLimites), 0);
    LLimites.BasicLimitInformation.LimitFlags := JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
    if not SetInformationJobObject(AJob, JobObjectExtendedLimitInformation, @LLimites, SizeOf(LLimites)) then
    begin
      AMotivo := TrF('No se pudo configurar el job: %s', [SysErrorMessage(GetLastError)]);
      CloseHandle(AJob);
      AJob := 0;
      Exit;
    end;

    FillChar(LInicio, SizeOf(LInicio), 0);
    LInicio.cb := SizeOf(LInicio);
    LInicio.dwFlags := STARTF_USESTDHANDLES;
    LInicio.hStdInput := LEntrada;
    LInicio.hStdOutput := LSalida;
    LInicio.hStdError := LSalida;
    LEntorno := EntornoLimpio(AVariables);
    LComando := ALinea;
    UniqueString(LComando);
    // Suspendido hasta estar dentro del job, para que ningún hijo se escape de él.
    // Solo hereda su log y la entrada nula, no los handles que otros hilos tengan abiertos en ese momento.
    if not TLanzarProceso.Crear(LComando,
      CREATE_SUSPENDED or CREATE_NO_WINDOW or CREATE_UNICODE_ENVIRONMENT or BELOW_NORMAL_PRIORITY_CLASS,
      PChar(LEntorno), ADirectorio, LInicio, [LEntrada, LSalida], LInfo) then
    begin
      AMotivo := TrF('No se pudo lanzar el proceso: %s', [SysErrorMessage(GetLastError)]);
      CloseHandle(AJob);
      AJob := 0;
      Exit;
    end;
    if not AssignProcessToJobObject(AJob, LInfo.hProcess) then
    begin
      AMotivo := TrF('No se pudo meter el proceso en el job: %s', [SysErrorMessage(GetLastError)]);
      TerminateProcess(LInfo.hProcess, 1);
      CloseHandle(LInfo.hThread);
      CloseHandle(LInfo.hProcess);
      CloseHandle(AJob);
      AJob := 0;
      Exit;
    end;
    ResumeThread(LInfo.hThread);
    CloseHandle(LInfo.hThread);
    AProceso := LInfo.hProcess;
    Result := True;
  finally
    if LEntrada <> INVALID_HANDLE_VALUE then
      CloseHandle(LEntrada);
    CloseHandle(LSalida);
  end;
end;

function EnteroDeTiempo(const ATiempo: TFileTime): Int64;
begin
  Result := Int64(ATiempo.dwLowDateTime) or (Int64(ATiempo.dwHighDateTime) shl 32);
end;

/// <summary>CPU total gastada por todos los procesos que han pasado por el job, en unidades de 100 ns; -1 si no se sabe.</summary>
function CpuDelJob(AJob: THandle): Int64;
var
  LContabilidad: TContabilidadJob;
begin
  Result := -1;
  if AJob = 0 then
    Exit;
  FillChar(LContabilidad, SizeOf(LContabilidad), 0);
  if QueryInformationJobObject(AJob, JobObjectBasicAccountingInformation, @LContabilidad, SizeOf(LContabilidad), nil) then
    Result := LContabilidad.TotalUserTime + LContabilidad.TotalKernelTime;
end;

/// <summary>Los procesos vivos del job, con su ejecutable, cuánto llevan y su CPU. Llamar con GCerrojo tomado.</summary>
function ProcesosDelJob(AJob: THandle): TArray<TProcesoCorrida>;
var
  LLista: TListaProcesosJob;
  LProceso: THandle;
  LRuta: array[0..MAX_PATH * 2] of Char;
  LLongitud: DWORD;
  LCreacion, LSalida, LNucleo, LUsuario, LAhora: TFileTime;
  LDato: TProcesoCorrida;
  LResultado: TList<TProcesoCorrida>;
  I: Integer;
begin
  Result := nil;
  if AJob = 0 then
    Exit;
  FillChar(LLista, SizeOf(LLista), 0);
  // Con más de 128 procesos devuelve ERROR_MORE_DATA y la lista llena hasta donde cabe: basta para enseñarlos.
  if not QueryInformationJobObject(AJob, JobObjectBasicProcessIdList, @LLista, SizeOf(LLista), nil) and
    (GetLastError <> ERROR_MORE_DATA) then
    Exit;
  GetSystemTimeAsFileTime(LAhora);
  LResultado := TList<TProcesoCorrida>.Create;
  try
    for I := 0 to Integer(Min(LLista.NumberOfProcessIdsInList, Length(LLista.ProcessIdList))) - 1 do
    begin
      LDato := Default(TProcesoCorrida);
      LDato.Pid := Cardinal(LLista.ProcessIdList[I]);
      LProceso := OpenProcess(ProcesoConsultaLimitada, False, LDato.Pid);
      if LProceso = 0 then
      begin
        LDato.Nombre := '(pid ' + IntToStr(LDato.Pid) + ')';
        LResultado.Add(LDato);
        Continue;
      end;
      try
        LLongitud := Length(LRuta);
        if QueryFullProcessImageNameW(LProceso, 0, LRuta, LLongitud) then
        begin
          SetString(LDato.Ruta, LRuta, LLongitud);
          LDato.Nombre := ExtractFileName(LDato.Ruta);
        end
        else
          LDato.Nombre := '(pid ' + IntToStr(LDato.Pid) + ')';
        if GetProcessTimes(LProceso, LCreacion, LSalida, LNucleo, LUsuario) then
        begin
          LDato.Segundos := Integer(Max(0, (EnteroDeTiempo(LAhora) - EnteroDeTiempo(LCreacion)) div 10000000));
          LDato.CpuSeg := (EnteroDeTiempo(LNucleo) + EnteroDeTiempo(LUsuario)) / 10000000;
        end;
      finally
        CloseHandle(LProceso);
      end;
      LResultado.Add(LDato);
    end;
    Result := LResultado.ToArray;
  finally
    LResultado.Free;
  end;
end;

/// <summary>
/// Mira si ha habido actividad desde la última vez (log que crece, progreso nuevo o CPU gastada) y anota cuándo empieza
/// cada paso. La llama solo el hilo que vigila la corrida.
/// </summary>
procedure Observar(ACorrida: TCorrida; ATamano: Int64; var AUltimoTamano, AUltimaCpu: Int64;
  var AUltimoProgreso: TDateTime);
var
  LActividad: Boolean;
  LLeido: TInfoComprobacion;
  LCpu: Int64;
  LFecha: TDateTime;
  LPaso: TPasoVisto;
  LRutaProgreso: string;
begin
  LActividad := False;
  if ATamano <> AUltimoTamano then
  begin
    AUltimoTamano := ATamano;
    LActividad := True;
    LLeido := Default(TInfoComprobacion);
    TComprobaciones.Interpretar(LeerLog(ACorrida.Info.RutaLog), LLeido);
    if LLeido.PasoClave <> '' then
    begin
      GCerrojo.Enter;
      try
        if (ACorrida.Pasos.Count = 0) or not SameText(ACorrida.Pasos.Last.Clave, LLeido.PasoClave) then
        begin
          LPaso.Clave := LLeido.PasoClave;
          LPaso.Desde := Now;
          ACorrida.Pasos.Add(LPaso);
        end;
      finally
        GCerrojo.Leave;
      end;
    end;
  end;
  LCpu := CpuDelJob(ACorrida.Trabajo);
  if LCpu > AUltimaCpu then
  begin
    AUltimaCpu := LCpu;
    LActividad := True;
  end;
  LRutaProgreso := RutaProgreso(ACorrida.Info.RutaLog);
  try
    if TFile.Exists(LRutaProgreso) then
    begin
      LFecha := TFile.GetLastWriteTime(LRutaProgreso);
      if LFecha > AUltimoProgreso then
      begin
        AUltimoProgreso := LFecha;
        LActividad := True;
      end;
    end;
  except
    on E: Exception do
      ;
  end;
  if LActividad then
  begin
    GCerrojo.Enter;
    try
      ACorrida.UltimaActividad := Now;
    finally
      GCerrojo.Leave;
    end;
  end;
end;

/// <summary>Vigila el proceso: espera su fin, aplica el tiempo máximo y la cancelación, y cierra el estado.</summary>
procedure Vigilar(ACorrida: TCorrida; const ARutaBloqueo: string);
var
  LLimite: TDateTime;
  LEspera: Cardinal;
  LCodigo: Cardinal;
  LAgotada, LDemasiado: Boolean;
  LTamano, LUltimoTamano, LUltimaCpu: Int64;
  LUltimoProgreso: TDateTime;
  LVuelta: Integer;
  LProceso, LJob: THandle;
begin
  LLimite := IncSecond(Now, ACorrida.Info.MinutosMax * TComprobaciones.SegundosPorMinuto);
  LAgotada := False;
  LDemasiado := False;
  LUltimoTamano := -1;
  LUltimaCpu := -1;
  LUltimoProgreso := 0;
  LVuelta := 0;
  repeat
    LEspera := WaitForSingleObject(ACorrida.Proceso, 500);
    if LEspera = WAIT_OBJECT_0 then
      Break;
    if ACorrida.Cancelar then
    begin
      TerminateJobObject(ACorrida.Trabajo, 1);
      WaitForSingleObject(ACorrida.Proceso, 5000);
      Break;
    end;
    if Now > LLimite then
    begin
      LAgotada := True;
      TerminateJobObject(ACorrida.Trabajo, 1);
      WaitForSingleObject(ACorrida.Proceso, 5000);
      Break;
    end;
    try
      LTamano := TFile.GetSize(ACorrida.Info.RutaLog);
    except
      LTamano := 0;
    end;
    if LTamano > TComprobaciones.MaximoLog then
    begin
      LDemasiado := True;
      TerminateJobObject(ACorrida.Trabajo, 1);
      WaitForSingleObject(ACorrida.Proceso, 5000);
      Break;
    end;
    // Cada segundo: pasos nuevos y actividad.
    Inc(LVuelta);
    if Odd(LVuelta) then
      Observar(ACorrida, LTamano, LUltimoTamano, LUltimaCpu, LUltimoProgreso);
  until False;

  LCodigo := 1;
  GetExitCodeProcess(ACorrida.Proceso, LCodigo);
  // Los handles se quitan de la corrida con el cerrojo: Estado los usa para listar los procesos.
  GCerrojo.Enter;
  try
    LProceso := ACorrida.Proceso;
    LJob := ACorrida.Trabajo;
    ACorrida.Proceso := 0;
    ACorrida.Trabajo := 0;
  finally
    GCerrojo.Leave;
  end;
  CloseHandle(LProceso);
  CloseHandle(LJob);
  try
    if TFile.Exists(ARutaBloqueo) then
      TFile.Delete(ARutaBloqueo);
  except
    on E: Exception do
      ;
  end;
  // Lo último que se vio del log, por si el último paso fue muy corto para verlo en marcha.
  Observar(ACorrida, -2, LUltimoTamano, LUltimaCpu, LUltimoProgreso);

  GCerrojo.Enter;
  try
    TComprobaciones.Interpretar(LeerLog(ACorrida.Info.RutaLog), ACorrida.Info);
    LeerProgreso(ACorrida.Info.RutaLog, ACorrida.Info);
    ACorrida.Info.Fin := Now;
    ACorrida.FinalizadoEn := Now;
    ACorrida.Info.CodigoSalida := Integer(LCodigo);
    if ACorrida.Cancelar then
      ACorrida.Info.Estado := ecCancelada
    else if LAgotada then
      ACorrida.Info.Estado := ecAgotada
    else if LDemasiado then
    begin
      ACorrida.Info.Estado := ecError;
      ACorrida.Info.Detalle := TrF('La salida superó %d MB y se cortó.', [TComprobaciones.MaximoLog div (1024 * 1024)]);
    end
    else if LCodigo = 0 then
      ACorrida.Info.Estado := ecOk
    else
      ACorrida.Info.Estado := ecFallo;
    try
      if ACorrida.Info.Estado = ecOk then
        GuardarDuraciones(ACorrida);
    except
      on E: Exception do
        ;
    end;
    GuardarFicha(ACorrida.Info);
    // Dentro del cerrojo: después de soltarlo, la corrida podría borrarse del historial.
    ACorrida.Terminada.SetEvent;
  finally
    GCerrojo.Leave;
  end;
end;

class function TComprobaciones.Iniciar(const ATrabajo, ARaiz, ACarpetaLogs, AAgente: string; AMinutosMax,
  AEnfriamientoSeg: Integer; out AId, AMotivo: string): Boolean;
begin
  Result := IniciarScript(ATrabajo, ARaiz, ACarpetaLogs, AAgente, '', RutaScript, 'powershell', ArgumentosFijos, True,
    AMinutosMax, AEnfriamientoSeg, AId, AMotivo);
end;

class function TComprobaciones.ResolverInterprete(const AInterprete, APythonConfigurado: string; out ARuta,
  AMotivo: string): Boolean;
var
  LBuffer: array[0..MAX_PATH * 2] of Char;
  LParte: PChar;
  LNombre: string;
  LLongitud: DWORD;
begin
  Result := False;
  ARuta := '';
  AMotivo := '';
  if AInterprete = 'python' then
  begin
    if APythonConfigurado <> '' then
    begin
      if not TFile.Exists(APythonConfigurado) then
      begin
        AMotivo := TrF('La clave PythonExe apunta a %s, que no existe. Corrígela en MiGuguel.ini o déjala vacía para usar ' +
          'el python.exe que encuentre el servidor.', [APythonConfigurado]);
        Exit;
      end;
      ARuta := APythonConfigurado;
      Exit(True);
    end;
    LNombre := 'python.exe';
  end
  else if AInterprete = 'powershell' then
    LNombre := 'powershell.exe'
  else
  begin
    AMotivo := TrF('Intérprete no admitido: %s.', [AInterprete]);
    Exit;
  end;
  LParte := nil;
  LLongitud := SearchPath(nil, PChar(LNombre), nil, Length(LBuffer), LBuffer, LParte);
  if (LLongitud = 0) or (LLongitud >= DWORD(Length(LBuffer))) then
  begin
    if AInterprete = 'python' then
      AMotivo := TrF('El servidor no encuentra %s (busca en su carpeta, en la del sistema y en su PATH). Pon la ruta del ' +
        'intérprete en la clave PythonExe de MiGuguel.ini.', [LNombre])
    else
      AMotivo := TrF('El servidor no encuentra %s (busca en su carpeta, en la del sistema y en su PATH).', [LNombre]);
    Exit;
  end;
  SetString(ARuta, LBuffer, LLongitud);
  Result := True;
end;

class function TComprobaciones.InterpreteEnUso(const AInterprete: string; out ARuta, AMotivo: string): Boolean;
var
  LConfigurado: string;
begin
  LConfigurado := '';
  if TEntorno.Configuracion <> nil then
    LConfigurado := TEntorno.Configuracion.PythonExe;
  Result := ResolverInterprete(AInterprete, LConfigurado, ARuta, AMotivo);
end;

class function TComprobaciones.DescribirInterprete(const AInterprete: string): string;
var
  LRuta, LMotivo: string;
begin
  if not InterpreteEnUso(AInterprete, LRuta, LMotivo) then
    Exit(TrF('No se podría lanzar: %s', [LMotivo]));
  if ContainsText(LRuta, '\WindowsApps') then
    Result := TrF('Intérprete: %s (el Python de la Microsoft Store; si le faltan módulos, pon la ruta de otro en la clave ' +
      'PythonExe de MiGuguel.ini).', [LRuta])
  else
    Result := TrF('Intérprete: %s.', [LRuta]);
end;

class function TComprobaciones.IniciarScript(const ATrabajo, ARaiz, ACarpetaLogs, AAgente, ANombre, ARutaScript,
  AInterprete, AArgumentos: string; AConRaiz: Boolean; AMinutosMax, AEnfriamientoSeg: Integer; out AId,
  AMotivo: string): Boolean;
var
  LRaiz, LScript, LBloqueo, LLinea, LInterprete, LCarpeta: string;
  LPrograma: Boolean;
  LCorrida, LOtra: TCorrida;
  LProceso, LJob: THandle;
  LEdadBloqueo: TDateTime;
begin
  Result := False;
  AId := '';
  AMotivo := '';
  LRaiz := ExcludeTrailingPathDelimiter(TPath.GetFullPath(ARaiz));
  LPrograma := AInterprete = 'ejecutable';
  if (AInterprete <> 'powershell') and (AInterprete <> 'python') and not LPrograma then
  begin
    AMotivo := TrF('Intérprete no admitido: %s.', [AInterprete]);
    Exit;
  end;
  LScript := TPath.GetFullPath(TPath.Combine(LRaiz, ARutaScript));
  // El script debe estar dentro de la raíz del trabajo y existir.
  if not StartsText(LRaiz + PathDelim, LScript) then
  begin
    AMotivo := Tr('El script no está dentro de la raíz del trabajo.');
    Exit;
  end;
  if not TFile.Exists(LScript) then
  begin
    AMotivo := TrF('El trabajo «%s» no tiene %s en su raíz.', [ATrabajo, ARutaScript]);
    Exit;
  end;
  LCarpeta := LRaiz;
  LInterprete := '';
  if LPrograma then
    LCarpeta := ExtractFileDir(LScript)
  else if not InterpreteEnUso(AInterprete, LInterprete, AMotivo) then
    Exit;
  LBloqueo := TPath.Combine(TPath.Combine(LRaiz, 'dcu'), NombreBloqueo);

  GCerrojo.Enter;
  try
    for LOtra in GCorridas do
      if LOtra.Info.Estado = ecEnMarcha then
      begin
        AMotivo := TrF('Ya hay una comprobación en marcha (id %s, trabajo «%s»).', [LOtra.Info.Id, LOtra.Info.Trabajo]);
        Exit;
      end;
    for LOtra in GCorridas do
      if SameText(LOtra.Info.Trabajo, ATrabajo) and (LOtra.Info.Estado <> ecEnMarcha) and
        (SecondsBetween(Now, LOtra.FinalizadoEn) < AEnfriamientoSeg) then
      begin
        AMotivo := TrF('Enfriamiento: la última comprobación de «%s» terminó hace menos de %d s. Espera %d s.',
          [ATrabajo, AEnfriamientoSeg, AEnfriamientoSeg - Integer(SecondsBetween(Now, LOtra.FinalizadoEn))]);
        Exit;
      end;
    // Un bloqueo de otra compilación (el de una comprobación nuestra se borra al acabar). Si es viejo, se ignora.
    if TFile.Exists(LBloqueo) then
    begin
      LEdadBloqueo := TFile.GetLastWriteTime(LBloqueo);
      if Now < IncMinute(LEdadBloqueo, AMinutosMax) then
      begin
        AMotivo := TrF('Hay un bloqueo en %s: otra compilación o comprobación está usando la carpeta dcu.', [LBloqueo]);
        Exit;
      end;
    end;

    TDirectory.CreateDirectory(ACarpetaLogs);
    LCorrida := TCorrida.Create;
    LCorrida.Info.Id := FormatDateTime('yyyymmdd-hhnnss', Now) + '-' + IntToHex(Random($FFFF), 4);
    LCorrida.Info.Trabajo := ATrabajo;
    LCorrida.Info.Raiz := LRaiz;
    LCorrida.Info.Agente := AAgente;
    LCorrida.Info.Script := ANombre;
    LCorrida.Info.Interprete := LInterprete;
    LCorrida.Info.Inicio := Now;
    LCorrida.Info.Estado := ecEnMarcha;
    LCorrida.Info.MinutosMax := AMinutosMax;
    LCorrida.Info.RutaLog := TPath.Combine(ACarpetaLogs, LCorrida.Info.Id + '.log');
    if ANombre <> '' then
      LCorrida.Info.PasosTotales := 0;
    LCorrida.UltimaActividad := Now;

    if LPrograma then
      LLinea := '"' + LScript + '"'
    else if AInterprete = 'python' then
      // -u: sin búfer, para que la salida llegue al log mientras el script corre y no solo al terminar.
      LLinea := '"' + LInterprete + '" -u "' + LScript + '"'
    else
    begin
      LLinea := '"' + LInterprete + '" -NoProfile -ExecutionPolicy Bypass -File "' + LScript + '"';
      if AConRaiz then
        LLinea := LLinea + ' -Raiz "' + LRaiz + '"';
    end;
    if AArgumentos <> '' then
      LLinea := LLinea + ' ' + AArgumentos;
    try
      if TFile.Exists(RutaProgreso(LCorrida.Info.RutaLog)) then
        TFile.Delete(RutaProgreso(LCorrida.Info.RutaLog));
    except
      on E: Exception do
        ;
    end;
    if not LanzarProceso(LLinea, LCarpeta, LCorrida.Info.RutaLog, [VariableProgreso + '=' + RutaProgreso(LCorrida.Info.RutaLog)],
      LProceso, LJob, AMotivo) then
    begin
      LCorrida.Free;
      Exit;
    end;
    LCorrida.Proceso := LProceso;
    LCorrida.Trabajo := LJob;
    try
      // A un proyecto que no tiene dcu\ no se le crea por ejecutar sus pruebas.
      if not LPrograma then
        TDirectory.CreateDirectory(ExtractFilePath(LBloqueo));
      if TDirectory.Exists(ExtractFilePath(LBloqueo)) then
        TFile.WriteAllText(LBloqueo, LCorrida.Info.Id + ' ' + FormatDateTime('yyyy-mm-dd hh:nn:ss', Now));
    except
      on E: Exception do
        ;
    end;
    GuardarFicha(LCorrida.Info);
    GCorridas.Insert(0, LCorrida);
    while GCorridas.Count > MaximoHistorial do
      if GCorridas[GCorridas.Count - 1].Info.Estado = ecEnMarcha then
        Break
      else
        GCorridas.Delete(GCorridas.Count - 1);
    AId := LCorrida.Info.Id;
    TThread.CreateAnonymousThread(
      procedure
      begin
        Vigilar(LCorrida, LBloqueo);
      end).Start;
    Result := True;
  finally
    GCerrojo.Leave;
  end;
end;

class function TComprobaciones.Estado(const AId: string; out AInfo: TInfoComprobacion): Boolean;
var
  LCorrida: TCorrida;
  LPasos: TArray<TPasoVisto>;
  I: Integer;
begin
  Result := False;
  AInfo := Default(TInfoComprobacion);
  LPasos := nil;
  GCerrojo.Enter;
  try
    for LCorrida in GCorridas do
      if SameText(LCorrida.Info.Id, AId) then
      begin
        AInfo := LCorrida.Info;
        if AInfo.Estado = ecEnMarcha then
        begin
          AInfo.Procesos := ProcesosDelJob(LCorrida.Trabajo);
          AInfo.UltimaActividad := LCorrida.UltimaActividad;
          LPasos := LCorrida.Pasos.ToArray;
        end;
        Result := True;
        Break;
      end;
  finally
    GCerrojo.Leave;
  end;
  if not Result then
    Exit;
  // Una en marcha se interpreta ahora; una terminada ya quedó interpretada al acabar.
  if AInfo.Estado = ecEnMarcha then
  begin
    Interpretar(LeerLog(AInfo.RutaLog), AInfo);
    LeerProgreso(AInfo.RutaLog, AInfo);
    for I := Integer(High(LPasos)) downto 0 do
      if SameText(LPasos[I].Clave, AInfo.PasoClave) then
      begin
        AInfo.PasoDesde := LPasos[I].Desde;
        Break;
      end;
  end;
  EstimarFalta(AInfo);
end;

class function TComprobaciones.IdValido(const AId: string): Boolean;
begin
  Result := TRegEx.IsMatch(AId, '^\d{8}-\d{6}-[0-9A-Fa-f]{4}$');
end;

/// <summary>Fecha de inicio que lleva el propio id (aaaammdd-hhnnss).</summary>
function FechaDeId(const AId: string): TDateTime;
begin
  try
    Result := EncodeDateTime(Word(StrToInt(Copy(AId, 1, 4))), Word(StrToInt(Copy(AId, 5, 2))),
      Word(StrToInt(Copy(AId, 7, 2))), Word(StrToInt(Copy(AId, 10, 2))), Word(StrToInt(Copy(AId, 12, 2))),
      Word(StrToInt(Copy(AId, 14, 2))), 0);
  except
    on E: Exception do
      Result := 0;
  end;
end;

/// <summary>Lee la ficha y, si AConLog, también el log de una corrida que está en disco.</summary>
function CargarDelDisco(const ACarpeta, AId: string; AConLog: Boolean; out AInfo: TInfoComprobacion): Boolean;
var
  LFicha: TJSONValue;
  LObjeto: TJSONObject;
  LRutaFicha, LCodigo: string;
  LEstado: TEstadoComprobacion;
begin
  Result := False;
  AInfo := Default(TInfoComprobacion);
  if not TComprobaciones.IdValido(AId) then
    Exit;
  AInfo.Id := AId;
  AInfo.RutaLog := TPath.Combine(ACarpeta, AId + '.log');
  LRutaFicha := RutaFicha(AInfo.RutaLog);
  if not TFile.Exists(AInfo.RutaLog) and not TFile.Exists(LRutaFicha) then
    Exit;
  AInfo.Estado := ecAnterior;
  AInfo.Inicio := FechaDeId(AId);
  AInfo.CodigoSalida := -1;
  AInfo.PruebasEncontradas := -1;
  AInfo.PruebasPasadas := -1;
  AInfo.PruebasFalladas := -1;
  AInfo.TipicaSeg := -1;
  AInfo.FaltanSeg := -1;
  try
    if TFile.Exists(AInfo.RutaLog) then
      AInfo.Fin := TFile.GetLastWriteTime(AInfo.RutaLog);
    if TFile.Exists(LRutaFicha) then
    begin
      LFicha := TJSONObject.ParseJSONValue(TFile.ReadAllText(LRutaFicha, TEncoding.UTF8));
      try
        if LFicha is TJSONObject then
        begin
          LObjeto := TJSONObject(LFicha);
          AInfo.Trabajo := LObjeto.GetValue<string>('trabajo', '');
          AInfo.Script := LObjeto.GetValue<string>('script', '');
          AInfo.Agente := LObjeto.GetValue<string>('agente', '');
          AInfo.Interprete := LObjeto.GetValue<string>('interprete', '');
          AInfo.Detalle := LObjeto.GetValue<string>('detalle', '');
          AInfo.CodigoSalida := LObjeto.GetValue<Integer>('codigo', -1);
          AInfo.MinutosMax := LObjeto.GetValue<Integer>('minutos_max', 0);
          if FechaDeIso(LObjeto.GetValue<string>('inicio', '')) > 0 then
            AInfo.Inicio := FechaDeIso(LObjeto.GetValue<string>('inicio', ''));
          if FechaDeIso(LObjeto.GetValue<string>('fin', '')) > 0 then
            AInfo.Fin := FechaDeIso(LObjeto.GetValue<string>('fin', ''));
          LCodigo := LObjeto.GetValue<string>('estado', '');
          for LEstado := Low(TEstadoComprobacion) to High(TEstadoComprobacion) do
            if CodigosEstado[LEstado] = LCodigo then
              AInfo.Estado := LEstado;
          // Estaba en marcha cuando el servidor se cerró: no hay estado final.
          if AInfo.Estado = ecEnMarcha then
          begin
            AInfo.Estado := ecAnterior;
            AInfo.Detalle := Tr('El servidor se cerró mientras estaba en marcha: no llegó a terminar.');
          end;
        end;
      finally
        LFicha.Free;
      end;
    end;
  except
    on E: Exception do
      ;
  end;
  if AConLog then
  begin
    TComprobaciones.Interpretar(LeerLog(AInfo.RutaLog), AInfo);
    LeerProgreso(AInfo.RutaLog, AInfo);
  end;
  Result := True;
end;

class function TComprobaciones.DelDisco(const ACarpeta, AId: string; out AInfo: TInfoComprobacion): Boolean;
begin
  Result := CargarDelDisco(ACarpeta, AId, True, AInfo);
end;

class function TComprobaciones.Anteriores(const ACarpeta: string; AMaximo: Integer): TArray<TInfoComprobacion>;
var
  LIds: TList<string>;
  LEnMemoria: TArray<TInfoComprobacion>;
  LArchivo, LId: string;
  LInfo, LConocida: TInfoComprobacion;
  LResultado: TList<TInfoComprobacion>;
  LRepetida: Boolean;
begin
  Result := nil;
  if (ACarpeta = '') or not TDirectory.Exists(ACarpeta) then
    Exit;
  LEnMemoria := Historial;
  LIds := TList<string>.Create;
  LResultado := TList<TInfoComprobacion>.Create;
  try
    for LArchivo in TDirectory.GetFiles(ACarpeta, '*.log') do
    begin
      LId := TPath.GetFileNameWithoutExtension(LArchivo);
      if IdValido(LId) then
        LIds.Add(LId);
    end;
    LIds.Sort;
    LIds.Reverse;
    for LId in LIds do
    begin
      if LResultado.Count >= AMaximo then
        Break;
      LRepetida := False;
      for LConocida in LEnMemoria do
        if SameText(LConocida.Id, LId) then
          LRepetida := True;
      if LRepetida then
        Continue;
      if CargarDelDisco(ACarpeta, LId, False, LInfo) then
        LResultado.Add(LInfo);
    end;
    Result := LResultado.ToArray;
  finally
    LResultado.Free;
    LIds.Free;
  end;
end;

class function TComprobaciones.UltimaDe(const ATrabajo: string; out AInfo: TInfoComprobacion): Boolean;
var
  LCorrida: TCorrida;
  LId: string;
begin
  LId := '';
  GCerrojo.Enter;
  try
    for LCorrida in GCorridas do
      if SameText(LCorrida.Info.Trabajo, ATrabajo) then
      begin
        LId := LCorrida.Info.Id;
        Break;
      end;
  finally
    GCerrojo.Leave;
  end;
  Result := (LId <> '') and Estado(LId, AInfo);
end;

class function TComprobaciones.Historial: TArray<TInfoComprobacion>;
var
  I: Integer;
begin
  GCerrojo.Enter;
  try
    SetLength(Result, GCorridas.Count);
    for I := 0 to Integer(GCorridas.Count) - 1 do
    begin
      Result[I] := GCorridas[I].Info;
      if Result[I].Estado = ecEnMarcha then
        Result[I].UltimaActividad := GCorridas[I].UltimaActividad;
    end;
  finally
    GCerrojo.Leave;
  end;
end;

class function TComprobaciones.Cancelar(const AId: string): Boolean;
var
  LCorrida: TCorrida;
begin
  Result := False;
  GCerrojo.Enter;
  try
    for LCorrida in GCorridas do
      if SameText(LCorrida.Info.Id, AId) and (LCorrida.Info.Estado = ecEnMarcha) then
      begin
        LCorrida.Cancelar := True;
        Result := True;
        Break;
      end;
  finally
    GCerrojo.Leave;
  end;
end;

class function TComprobaciones.HayEnMarcha: Boolean;
var
  LCorrida: TCorrida;
begin
  Result := False;
  GCerrojo.Enter;
  try
    for LCorrida in GCorridas do
      if LCorrida.Info.Estado = ecEnMarcha then
        Exit(True);
  finally
    GCerrojo.Leave;
  end;
end;

class function TComprobaciones.Esperar(const AId: string; AMilisegundos: Cardinal): Boolean;
var
  LCorrida: TCorrida;
  LEvento: TEvent;
begin
  LEvento := nil;
  GCerrojo.Enter;
  try
    for LCorrida in GCorridas do
      if SameText(LCorrida.Info.Id, AId) then
      begin
        LEvento := LCorrida.Terminada;
        Break;
      end;
  finally
    GCerrojo.Leave;
  end;
  Result := (LEvento = nil) or (LEvento.WaitFor(AMilisegundos) = wrSignaled);
end;

class procedure TComprobaciones.DetenerTodo;
var
  LCorrida: TCorrida;
  LIds: TArray<string>;
  LId: string;
begin
  LIds := nil;
  GCerrojo.Enter;
  try
    for LCorrida in GCorridas do
      if LCorrida.Info.Estado = ecEnMarcha then
      begin
        LCorrida.Cancelar := True;
        SetLength(LIds, Length(LIds) + 1);
        LIds[High(LIds)] := LCorrida.Info.Id;
      end;
  finally
    GCerrojo.Leave;
  end;
  for LId in LIds do
    Esperar(LId, 8000);
end;

initialization
  Randomize;
  GCerrojo := TCriticalSection.Create;
  GCorridas := TObjectList<TCorrida>.Create(True);
  TComprobaciones.RutaScript := 'tools\comprobar-todo.ps1';
  TComprobaciones.ArgumentosFijos := '-SoloVerificar';
  TComprobaciones.SegundosPorMinuto := 60;

finalization
  TComprobaciones.DetenerTodo;
  GCorridas.Free;
  GCerrojo.Free;

end.
