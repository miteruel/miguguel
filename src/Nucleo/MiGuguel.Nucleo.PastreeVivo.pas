// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.PastreeVivo;

// pastree-mcp abierto entre llamadas, como servidor MCP por stdio. Lanzarlo en cada llamada (--script) obliga a analizar el
// proyecto otra vez: de 1 a 5 s en MiGuguel. Abierto, la llamada siguiente tarda décimas, porque pastree solo vuelve a leer lo que
// cambió en el disco (su «freshness check»).
//
// Un proceso por proyecto (ejecutable + .dproj/.groupproj), como mucho MaxProcesos a la vez: cada uno ocupa unos 200 MB. Las
// llamadas a un mismo proceso van de una en una; a procesos distintos, a la vez. Un proceso que lleva más de PastreeVivoMin
// minutos sin uso se cierra (lo mira un hilo cada 30 s y cada llamada), y uno que no responde a tiempo se mata: la llamada
// siguiente lo vuelve a lanzar. Cada proceso va en su propio job object con «matar al cerrar»: al cerrarlo muere con todo lo que
// haya lanzado (si un hijo se quedara con la tubería, el lector no terminaría nunca), y si MiGuguel muere, Windows los mata.
//
// Seguridad: igual que TPastree.Llamar (el ejecutable y el proyecto salen de la configuración y de la base, no del cliente; la
// herramienta la filtra quien llama con TPastree.EsHerramientaPermitida). El registro de pastree va a la carpeta temporal.

interface

type
  /// <summary>Lo que dio una llamada a un pastree abierto.</summary>
  TRespuestaPastreeVivo = record
    /// <summary>False si no se pudo hablar con pastree (no arrancó, se cortó por tiempo, se cerró): Texto dice por qué.</summary>
    Respondio: Boolean;
    /// <summary>El texto de la respuesta (result.content), o el motivo si no respondió.</summary>
    Texto: string;
    /// <summary>pastree marcó la respuesta como error (isError, o un error JSON-RPC).</summary>
    EsError: Boolean;
    /// <summary>True si hubo que arrancar el proceso en esta llamada (la primera tarda lo que tarda el análisis).</summary>
    Arrancado: Boolean;
  end;

  TPastreeVivo = class sealed
  public const
    /// <summary>Procesos abiertos como mucho: al pasar, se cierra el que lleva más tiempo sin uso.</summary>
    MaxProcesos = 3;
  public
    /// <summary>
    /// Llama a una herramienta de pastree sobre un proyecto, con un proceso abierto si lo hay o lanzándolo. AArgumentosJson es un
    /// objeto JSON. AVivoMin son los minutos que el proceso sigue abierto sin uso después (mínimo 1). El tiempo máximo cuenta también
    /// el arranque; si se agota, el proceso se mata.
    /// </summary>
    class function Llamar(const AExe, AProyecto, AHerramienta, AArgumentosJson: string;
      ATiempoMaximoMs, AVivoMin: Integer): TRespuestaPastreeVivo; static;
    /// <summary>Cuántos procesos de pastree hay abiertos ahora.</summary>
    class function Abiertos: Integer; static;
    /// <summary>Cierra todos los procesos (al apagar MiGuguel, o desde las pruebas).</summary>
    class procedure CerrarTodos; static;
    /// <summary>Cierra los que llevan más de AMinutos sin uso. Lo llaman el vigilante y cada llamada.</summary>
    class procedure CerrarInactivos(AMinutos: Integer); static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.DateUtils,
  System.Generics.Collections,
  System.IOUtils,
  System.JSON,
  System.SyncObjs,
  System.SysUtils,
  Winapi.Windows,
  MiGuguel.Nucleo.Git,
  MiGuguel.Nucleo.LanzarProceso;

type
  /// <summary>Un pastree-mcp abierto: sus tuberías, el hilo que lee su salida y las líneas que aún no ha recogido nadie.</summary>
  TProcesoPastree = class
  strict private
    FExe: string;
    FProyecto: string;
    FProceso: THandle;
    FTrabajo: THandle;
    FEntrada: THandle;
    FSalida: THandle;
    FLector: TThread;
    FLineas: TList<string>;
    FCerrojoLineas: TCriticalSection;
    FSiguienteId: Integer;
    procedure Escribir(const ALinea: string);
    function Esperar(AId: Int64; AHasta: TDateTime; out AObjeto: TJSONObject; out AMotivo: string): Boolean;
    function Vivo: Boolean;
  public
    /// <summary>Usos en curso: lo cuenta el depósito para no cerrar un proceso que alguien va a usar.</summary>
    EnUso: Integer;
    UltimoUso: TDateTime;
    constructor Create(const AExe, AProyecto: string);
    destructor Destroy; override;
    /// <summary>Lanza el proceso y hace el saludo MCP. False y el motivo si no se pudo.</summary>
    function Arrancar(AHasta: TDateTime; out AMotivo: string): Boolean;
    function Abierto: Boolean;
    function Pedir(const AHerramienta, AArgumentosJson: string; AHasta: TDateTime): TRespuestaPastreeVivo;
    procedure Cerrar;
    procedure AnadirLinea(const ALinea: string);
    property Salida: THandle read FSalida;
  end;

  /// <summary>Lee la salida estándar de pastree línea a línea hasta que la tubería se cierra.</summary>
  TLectorPastree = class(TThread)
  strict private
    FProceso: TProcesoPastree;
  protected
    procedure Execute; override;
  public
    constructor Create(AProceso: TProcesoPastree);
  end;

  /// <summary>Cierra los procesos sin uso aunque no llegue ninguna llamada.</summary>
  TVigilantePastree = class(TThread)
  strict private
    FParar: TEvent;
  protected
    procedure Execute; override;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Parar;
  end;

var
  GProcesos: TObjectDictionary<string, TProcesoPastree>;
  GCerrojo: TCriticalSection;
  GVigilante: TVigilantePastree;
  GVivoMin: Integer;

/// <summary>Un job object que mata a todos sus procesos al cerrarse su handle (también si MiGuguel muere).</summary>
function NuevoTrabajoDeProcesos: THandle;
var
  LInfo: JOBOBJECT_EXTENDED_LIMIT_INFORMATION;
begin
  Result := CreateJobObject(nil, nil);
  if Result <> 0 then
  begin
    FillChar(LInfo, SizeOf(LInfo), 0);
    LInfo.BasicLimitInformation.LimitFlags := JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
    SetInformationJobObject(Result, JobObjectExtendedLimitInformation, @LInfo, SizeOf(LInfo));
  end;
end;

{ TLectorPastree }

constructor TLectorPastree.Create(AProceso: TProcesoPastree);
begin
  FProceso := AProceso;
  inherited Create(False);
end;

procedure TLectorPastree.Execute;
var
  LBufer: array[0..65535] of Byte;
  LLeidos: DWORD;
  LPendiente: TBytes;
  LInicio, I, LLargo: Integer;
  LLinea: TBytes;
begin
  NameThreadForDebugging('pastree-lector');
  LPendiente := nil;
  while not Terminated do
  begin
    if not ReadFile(FProceso.Salida, LBufer, SizeOf(LBufer), LLeidos, nil) or (LLeidos = 0) then
      Break;
    LLargo := Integer(Length(LPendiente));
    SetLength(LPendiente, LLargo + Integer(LLeidos));
    Move(LBufer[0], LPendiente[LLargo], LLeidos);
    // Cada respuesta JSON-RPC es una línea: se pasan las completas y se guarda el resto.
    LInicio := 0;
    for I := 0 to Integer(Length(LPendiente)) - 1 do
      if LPendiente[I] = 10 then
      begin
        LLinea := Copy(LPendiente, LInicio, I - LInicio);
        FProceso.AnadirLinea(Trim(TEncoding.UTF8.GetString(LLinea)));
        LInicio := I + 1;
      end;
    LPendiente := Copy(LPendiente, LInicio, Integer(Length(LPendiente)) - LInicio);
  end;
end;

{ TVigilantePastree }

constructor TVigilantePastree.Create;
begin
  FParar := TEvent.Create(nil, True, False, '');
  inherited Create(False);
end;

destructor TVigilantePastree.Destroy;
begin
  inherited;
  FParar.Free;
end;

procedure TVigilantePastree.Parar;
begin
  Terminate;
  FParar.SetEvent;
end;

procedure TVigilantePastree.Execute;
begin
  NameThreadForDebugging('pastree-vigilante');
  while not Terminated do
  begin
    if FParar.WaitFor(30000) = wrSignaled then
      Break;
    TPastreeVivo.CerrarInactivos(GVivoMin);
  end;
end;

{ TProcesoPastree }

constructor TProcesoPastree.Create(const AExe, AProyecto: string);
begin
  inherited Create;
  FExe := AExe;
  FProyecto := AProyecto;
  FLineas := TList<string>.Create;
  FCerrojoLineas := TCriticalSection.Create;
  FSiguienteId := 1;
  UltimoUso := Now;
end;

destructor TProcesoPastree.Destroy;
begin
  Cerrar;
  FCerrojoLineas.Free;
  FLineas.Free;
  inherited;
end;

procedure TProcesoPastree.AnadirLinea(const ALinea: string);
begin
  if ALinea = '' then
    Exit;
  FCerrojoLineas.Enter;
  try
    FLineas.Add(ALinea);
  finally
    FCerrojoLineas.Leave;
  end;
end;

function TProcesoPastree.Vivo: Boolean;
begin
  Result := (FProceso <> 0) and (WaitForSingleObject(FProceso, 0) = WAIT_TIMEOUT);
end;

function TProcesoPastree.Abierto: Boolean;
begin
  Result := Vivo;
end;

procedure TProcesoPastree.Escribir(const ALinea: string);
var
  LBytes: TBytes;
  LEscritos: DWORD;
begin
  LBytes := TEncoding.UTF8.GetBytes(ALinea + #10);
  if not WriteFile(FEntrada, LBytes[0], DWORD(Length(LBytes)), LEscritos, nil) then
    RaiseLastOSError;
end;

function TProcesoPastree.Esperar(AId: Int64; AHasta: TDateTime; out AObjeto: TJSONObject; out AMotivo: string): Boolean;
var
  I: Integer;
  LValor: TJSONValue;
  LId: Int64;
begin
  AObjeto := nil;
  AMotivo := '';
  repeat
    FCerrojoLineas.Enter;
    try
      I := 0;
      while I < FLineas.Count do
      begin
        LValor := TJSONObject.ParseJSONValue(FLineas[I]);
        // Lo que no es JSON, una notificación o la respuesta a otra petición (una que se cortó por tiempo) se descarta.
        if (LValor is TJSONObject) and TJSONObject(LValor).TryGetValue<Int64>('id', LId) and (LId = AId) then
        begin
          FLineas.Delete(I);
          AObjeto := TJSONObject(LValor);
          Exit(True);
        end;
        LValor.Free;
        FLineas.Delete(I);
      end;
    finally
      FCerrojoLineas.Leave;
    end;
    if not Vivo then
    begin
      AMotivo := Tr('pastree se cerró sin responder.');
      Exit(False);
    end;
    Sleep(15);
  until Now >= AHasta;
  AMotivo := Tr('pastree no respondió a tiempo y se cortó (PastreeTiempoMaxSeg).');
  Result := False;
end;

function TProcesoPastree.Arrancar(AHasta: TDateTime; out AMotivo: string): Boolean;
var
  LSeguridad: TSecurityAttributes;
  LEntradaHijo, LSalidaHijo, LNulo: THandle;
  LInicio: TStartupInfo;
  LInfo: TProcessInformation;
  LLinea, LRegistro, LCarpeta: string;
  LRespuesta: TJSONObject;
begin
  Result := False;
  AMotivo := '';
  Cerrar;
  FillChar(LSeguridad, SizeOf(LSeguridad), 0);
  LSeguridad.nLength := SizeOf(LSeguridad);
  LSeguridad.bInheritHandle := True;
  LEntradaHijo := 0;
  LSalidaHijo := 0;
  if not CreatePipe(LEntradaHijo, FEntrada, @LSeguridad, 0) or not CreatePipe(FSalida, LSalidaHijo, @LSeguridad, 0) then
  begin
    AMotivo := TrF('No se pudieron crear las tuberías para pastree: %s', [SysErrorMessage(GetLastError)]);
    if LEntradaHijo <> 0 then
      CloseHandle(LEntradaHijo);
    Cerrar;
    Exit;
  end;
  // Los extremos de MiGuguel no se heredan: así, al cerrar la entrada, pastree ve el fin de fichero.
  SetHandleInformation(FEntrada, HANDLE_FLAG_INHERIT, 0);
  SetHandleInformation(FSalida, HANDLE_FLAG_INHERIT, 0);
  LNulo := CreateFile('NUL', GENERIC_WRITE, FILE_SHARE_WRITE, @LSeguridad, OPEN_EXISTING, 0, 0);
  try
    FillChar(LInicio, SizeOf(LInicio), 0);
    LInicio.cb := SizeOf(LInicio);
    LInicio.dwFlags := STARTF_USESTDHANDLES or STARTF_USESHOWWINDOW;
    LInicio.wShowWindow := SW_HIDE;
    LInicio.hStdInput := LEntradaHijo;
    LInicio.hStdOutput := LSalidaHijo;
    LInicio.hStdError := LNulo;
    LRegistro := TPath.Combine(TPath.GetTempPath, 'miguguel-pastree-' +
      IntToHex(Cardinal(LowerCase(FProyecto).GetHashCode), 8) + '.log');
    LLinea := TGit.Comilla(FExe) + ' --project ' + TGit.Comilla(FProyecto) + ' --log ' + TGit.Comilla(LRegistro);
    LCarpeta := ExtractFilePath(FProyecto);
    UniqueString(LLinea);
    // Sigue abierto minutos: si heredara todo, se quedaría con los .tmp que otros hilos tuvieran abiertos al lanzarlo.
    if not TLanzarProceso.Crear(LLinea, CREATE_NO_WINDOW or CREATE_SUSPENDED, nil, LCarpeta, LInicio,
      [LEntradaHijo, LSalidaHijo, LNulo], LInfo) then
    begin
      AMotivo := TrF('No se pudo lanzar pastree: %s', [SysErrorMessage(GetLastError)]);
      Cerrar;
      Exit;
    end;
    // A su job object antes de que empiece: lo que lance también irá dentro, y al cerrar se mata todo junto.
    FTrabajo := NuevoTrabajoDeProcesos;
    if FTrabajo <> 0 then
      AssignProcessToJobObject(FTrabajo, LInfo.hProcess);
    ResumeThread(LInfo.hThread);
    CloseHandle(LInfo.hThread);
    FProceso := LInfo.hProcess;
  finally
    // Los extremos del hijo ya son suyos: si MiGuguel los dejara abiertos, la tubería no se cerraría nunca.
    if LEntradaHijo <> 0 then
      CloseHandle(LEntradaHijo);
    if LSalidaHijo <> 0 then
      CloseHandle(LSalidaHijo);
    if LNulo <> INVALID_HANDLE_VALUE then
      CloseHandle(LNulo);
  end;
  FLector := TLectorPastree.Create(Self);
  // El saludo MCP. pastree analiza el proyecto antes de contestar: esta es la espera larga.
  try
    Escribir('{"jsonrpc":"2.0","id":' + IntToStr(FSiguienteId) + ',"method":"initialize","params":{"protocolVersion":' +
      '"2025-06-18","capabilities":{},"clientInfo":{"name":"miguguel","version":"1"}}}');
  except
    on E: Exception do
    begin
      AMotivo := TrF('pastree no aceptó el saludo: %s', [E.Message]);
      Cerrar;
      Exit;
    end;
  end;
  if not Esperar(FSiguienteId, AHasta, LRespuesta, AMotivo) then
  begin
    Cerrar;
    Exit;
  end;
  try
    if LRespuesta.GetValue('result') = nil then
    begin
      AMotivo := TrF('pastree rechazó el saludo MCP: %s', [LRespuesta.ToJSON]);
      Cerrar;
      Exit;
    end;
  finally
    LRespuesta.Free;
  end;
  Inc(FSiguienteId);
  Escribir('{"jsonrpc":"2.0","method":"notifications/initialized"}');
  Result := True;
end;

function TProcesoPastree.Pedir(const AHerramienta, AArgumentosJson: string; AHasta: TDateTime): TRespuestaPastreeVivo;
var
  LPeticion, LParams, LRespuesta, LResultado: TJSONObject;
  LArgumentos: TJSONValue;
  LContenido: TJSONArray;
  LParte: TJSONValue;
  LId: Integer;
  LMotivo: string;
  LError: TJSONObject;
  LTexto: TStringBuilder;
begin
  Result := Default(TRespuestaPastreeVivo);
  LArgumentos := TJSONObject.ParseJSONValue(AArgumentosJson);
  if not (LArgumentos is TJSONObject) then
  begin
    LArgumentos.Free;
    Result.Texto := Tr('Los argumentos para pastree no son un objeto JSON.');
    Exit;
  end;
  LId := FSiguienteId;
  Inc(FSiguienteId);
  LPeticion := TJSONObject.Create;
  try
    LPeticion.AddPair('jsonrpc', '2.0');
    LPeticion.AddPair('id', TJSONNumber.Create(LId));
    LPeticion.AddPair('method', 'tools/call');
    LParams := TJSONObject.Create;
    LParams.AddPair('name', AHerramienta);
    LParams.AddPair('arguments', LArgumentos);
    LPeticion.AddPair('params', LParams);
    try
      Escribir(LPeticion.ToJSON);
    except
      on E: Exception do
      begin
        Result.Texto := TrF('No se pudo escribir a pastree: %s', [E.Message]);
        Cerrar;
        Exit;
      end;
    end;
  finally
    LPeticion.Free;
  end;
  if not Esperar(LId, AHasta, LRespuesta, LMotivo) then
  begin
    Result.Texto := LMotivo;
    Cerrar;
    Exit;
  end;
  try
    Result.Respondio := True;
    if LRespuesta.TryGetValue<TJSONObject>('error', LError) then
    begin
      Result.EsError := True;
      Result.Texto := TrF('pastree devolvió un error: %s', [LError.GetValue<string>('message', LError.ToJSON)]);
      Exit;
    end;
    if not LRespuesta.TryGetValue<TJSONObject>('result', LResultado) then
    begin
      Result.EsError := True;
      Result.Texto := TrF('pastree respondió sin resultado: %s', [LRespuesta.ToJSON]);
      Exit;
    end;
    Result.EsError := LResultado.GetValue<Boolean>('isError', False);
    LTexto := TStringBuilder.Create;
    try
      if LResultado.TryGetValue<TJSONArray>('content', LContenido) then
        for LParte in LContenido do
          if LParte is TJSONObject then
            LTexto.Append(TJSONObject(LParte).GetValue<string>('text', ''));
      Result.Texto := Trim(LTexto.ToString);
    finally
      LTexto.Free;
    end;
  finally
    LRespuesta.Free;
  end;
end;

procedure TProcesoPastree.Cerrar;
begin
  if FEntrada <> 0 then
  begin
    CloseHandle(FEntrada);
    FEntrada := 0;
  end;
  if FProceso <> 0 then
  begin
    // Sin entrada pastree termina solo; si no lo hace enseguida, se le corta.
    if WaitForSingleObject(FProceso, 500) = WAIT_TIMEOUT then
      TerminateProcess(FProceso, 1);
    WaitForSingleObject(FProceso, 2000);
    CloseHandle(FProceso);
    FProceso := 0;
  end;
  if FTrabajo <> 0 then
  begin
    // Y todo lo que hubiera lanzado: si un hijo siguiera vivo con la tubería abierta, el lector no terminaría.
    TerminateJobObject(FTrabajo, 1);
    CloseHandle(FTrabajo);
    FTrabajo := 0;
  end;
  if FLector <> nil then
  begin
    // Con el proceso muerto la tubería se rompe y ReadFile vuelve: el lector termina.
    FLector.Terminate;
    FLector.WaitFor;
    FreeAndNil(FLector);
  end;
  if FSalida <> 0 then
  begin
    CloseHandle(FSalida);
    FSalida := 0;
  end;
  FCerrojoLineas.Enter;
  try
    FLineas.Clear;
  finally
    FCerrojoLineas.Leave;
  end;
  FSiguienteId := 1;
end;

{ TPastreeVivo }

function Clave(const AExe, AProyecto: string): string;
begin
  Result := LowerCase(TPath.GetFullPath(AExe) + '|' + TPath.GetFullPath(AProyecto));
end;

class function TPastreeVivo.Llamar(const AExe, AProyecto, AHerramienta, AArgumentosJson: string;
  ATiempoMaximoMs, AVivoMin: Integer): TRespuestaPastreeVivo;
var
  LClave, LMotivo, LMasViejo: string;
  LProceso: TProcesoPastree;
  LPar: TPair<string, TProcesoPastree>;
  LHasta, LFecha: TDateTime;
  LArrancado: Boolean;
begin
  Result := Default(TRespuestaPastreeVivo);
  if AVivoMin < 1 then
    AVivoMin := 1;
  GVivoMin := AVivoMin;
  CerrarInactivos(AVivoMin);
  LClave := Clave(AExe, AProyecto);
  GCerrojo.Enter;
  try
    if GVigilante = nil then
      GVigilante := TVigilantePastree.Create;
    if not GProcesos.TryGetValue(LClave, LProceso) then
    begin
      // Tope de procesos: se cierra el que lleva más tiempo sin uso, si nadie lo está usando.
      if GProcesos.Count >= MaxProcesos then
      begin
        LMasViejo := '';
        LFecha := MaxDateTime;
        for LPar in GProcesos do
          if (LPar.Value.EnUso = 0) and (LPar.Value.UltimoUso < LFecha) then
          begin
            LFecha := LPar.Value.UltimoUso;
            LMasViejo := LPar.Key;
          end;
        if LMasViejo <> '' then
          GProcesos.Remove(LMasViejo);
      end;
      LProceso := TProcesoPastree.Create(AExe, AProyecto);
      GProcesos.Add(LClave, LProceso);
    end;
    Inc(LProceso.EnUso);
  finally
    GCerrojo.Leave;
  end;
  try
    // Las llamadas a un mismo pastree van de una en una (habla por una sola tubería).
    TMonitor.Enter(LProceso);
    try
      LHasta := IncMilliSecond(Now, ATiempoMaximoMs);
      LArrancado := False;
      if not LProceso.Abierto then
      begin
        if not LProceso.Arrancar(LHasta, LMotivo) then
        begin
          Result.Texto := LMotivo;
          Result.Arrancado := True;
          Exit;
        end;
        LArrancado := True;
      end;
      Result := LProceso.Pedir(AHerramienta, AArgumentosJson, LHasta);
      Result.Arrancado := LArrancado;
      LProceso.UltimoUso := Now;
    finally
      TMonitor.Exit(LProceso);
    end;
  finally
    GCerrojo.Enter;
    try
      Dec(LProceso.EnUso);
    finally
      GCerrojo.Leave;
    end;
  end;
end;

class procedure TPastreeVivo.CerrarInactivos(AMinutos: Integer);
var
  LPar: TPair<string, TProcesoPastree>;
  LQuitar: TList<string>;
  LClave: string;
begin
  if (GCerrojo = nil) or (AMinutos < 1) then
    Exit;
  LQuitar := TList<string>.Create;
  try
    GCerrojo.Enter;
    try
      for LPar in GProcesos do
        if (LPar.Value.EnUso = 0) and ((not LPar.Value.Abierto) or (MinutesBetween(Now, LPar.Value.UltimoUso) >= AMinutos)) then
          LQuitar.Add(LPar.Key);
      for LClave in LQuitar do
        GProcesos.Remove(LClave);
    finally
      GCerrojo.Leave;
    end;
  finally
    LQuitar.Free;
  end;
end;

class function TPastreeVivo.Abiertos: Integer;
var
  LPar: TPair<string, TProcesoPastree>;
begin
  Result := 0;
  GCerrojo.Enter;
  try
    for LPar in GProcesos do
      if LPar.Value.Abierto then
        Inc(Result);
  finally
    GCerrojo.Leave;
  end;
end;

class procedure TPastreeVivo.CerrarTodos;
var
  LPar: TPair<string, TProcesoPastree>;
  LQuitar: TList<string>;
  LClave: string;
begin
  LQuitar := TList<string>.Create;
  try
    GCerrojo.Enter;
    try
      for LPar in GProcesos do
        if LPar.Value.EnUso = 0 then
          LQuitar.Add(LPar.Key);
      for LClave in LQuitar do
        GProcesos.Remove(LClave);
    finally
      GCerrojo.Leave;
    end;
  finally
    LQuitar.Free;
  end;
end;

initialization
  GCerrojo := TCriticalSection.Create;
  GProcesos := TObjectDictionary<string, TProcesoPastree>.Create([doOwnsValues]);

finalization
  if GVigilante <> nil then
  begin
    GVigilante.Parar;
    GVigilante.WaitFor;
    FreeAndNil(GVigilante);
  end;
  FreeAndNil(GProcesos);
  FreeAndNil(GCerrojo);

end.
