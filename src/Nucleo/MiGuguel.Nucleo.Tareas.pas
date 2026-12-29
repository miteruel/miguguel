// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Tareas;

// Cola de tareas de este ordenador. Recibe las peticiones de las parejas y las deja pendientes (o las aprueba solas si
// TareasAutomaticas=1). Al aprobar: descarga el repositorio si falta, ejecuta la orden en segundo plano y avisa a la
// pareja al terminar. Se puede cancelar una tarea en curso (mata el árbol de procesos). El log queda en
// CarpetaRecepcion\tareas\<id>.log.

interface

type
  TColaTareas = class sealed
  public
    /// <summary>Pide una tarea a nombre de una pareja. Devuelve el motivo del rechazo, o vacío si queda en la cola.</summary>
    class function Solicitar(const APareja, ATarea, ARepo: string; out AId: Integer): string; static;
    /// <summary>Aprueba una tarea pendiente y la lanza en segundo plano. Devuelve el motivo si no se puede.</summary>
    class function Aprobar(AId: Integer): string; static;
    /// <summary>Rechaza una tarea pendiente. Devuelve el motivo si no se puede.</summary>
    class function Rechazar(AId: Integer): string; static;
    /// <summary>
    /// Cancela una tarea, según de qué tarea se trate: una que nos pidieron y está en curso, mata sus procesos; una que nos
    /// pidieron y espera aprobación, la rechaza; una que pedimos nosotros a una pareja, se lo pide a la pareja (que la
    /// rechaza o mata sus procesos y nos avisa). Devuelve el motivo si no se puede, o vacío si se hizo.
    /// </summary>
    class function Cancelar(AId: Integer): string; static;
    /// <summary>Carpeta de los logs de las tareas.</summary>
    class function CarpetaTareas: string; static;
    /// <summary>Ruta del log de una tarea.</summary>
    class function LogDe(AId: Integer): string; static;
    /// <summary>Borra las tareas terminadas hace más de AHoras horas, con su log. Devuelve cuántas borró.</summary>
    class function BorrarAntiguas(AHoras: Integer): Integer; static;
    /// <summary>Pide una tarea a una pareja y guarda la copia local. Devuelve su id y ATexto con su respuesta.
    /// Lanza EArgumentException si no existe la pareja o si rechaza la petición.</summary>
    class function Pedir(const APareja, ATarea, ARepo: string; out ATexto: string): Integer; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.Generics.Collections,
  System.IOUtils,
  System.JSON,
  System.RegularExpressions,
  System.SysUtils,
  Winapi.Windows,
  MiGuguel.Datos.TareasGugu,
  MiGuguel.Nucleo.Entorno,
  MiGuguel.Nucleo.Bandeja,
  MiGuguel.Nucleo.GuguCliente,
  MiGuguel.Nucleo.Repositorios,
  MiGuguel.Nucleo.TareasGugu,
  MiGuguel.Datos.Parejas;

var
  // Procesos en marcha: id de la tarea → id del proceso, para poder cancelarla.
  GProcesos: TDictionary<Integer, DWORD>;
  GCerrojo: TObject;

/// <summary>Ejecuta una orden de consola. Si AId es mayor que cero, registra su proceso para poder cancelarlo.</summary>
function EjecutarConsola(const ALinea: string; AId: Integer): Integer;
var
  LOrden: string;
  LInfo: TStartupInfoW;
  LProceso: TProcessInformation;
  LCodigo: DWORD;
begin
  Result := -1;
  LOrden := 'cmd.exe /d /c ' + ALinea;
  UniqueString(LOrden);
  FillChar(LInfo, SizeOf(LInfo), 0);
  LInfo.cb := SizeOf(LInfo);
  FillChar(LProceso, SizeOf(LProceso), 0);
  if not CreateProcessW(nil, PChar(LOrden), nil, nil, False, CREATE_NO_WINDOW, nil, nil, LInfo, LProceso) then
    Exit;
  if AId > 0 then
  begin
    TMonitor.Enter(GCerrojo);
    try
      GProcesos.AddOrSetValue(AId, LProceso.dwProcessId);
    finally
      TMonitor.Exit(GCerrojo);
    end;
  end;
  try
    if WaitForSingleObject(LProceso.hProcess, TTareasGuguNucleo.TiempoMaximoMs) = WAIT_TIMEOUT then
    begin
      TerminateProcess(LProceso.hProcess, 1);
      Result := -2;
    end
    else
    begin
      GetExitCodeProcess(LProceso.hProcess, LCodigo);
      Result := Integer(LCodigo);
    end;
  finally
    if AId > 0 then
    begin
      TMonitor.Enter(GCerrojo);
      try
        GProcesos.Remove(AId);
      finally
        TMonitor.Exit(GCerrojo);
      end;
    end;
    CloseHandle(LProceso.hThread);
    CloseHandle(LProceso.hProcess);
  end;
end;

/// <summary>Última parte de un texto, de como mucho AMaximo caracteres (donde está el error).</summary>
function ColaDe(const ATexto: string; AMaximo: Integer): string;
begin
  if Length(ATexto) > AMaximo then
    Result := Copy(ATexto, Length(ATexto) - AMaximo + 1, AMaximo)
  else
    Result := ATexto;
end;

class function TColaTareas.CarpetaTareas: string;
begin
  Result := TPath.Combine(TEntorno.Configuracion.CarpetaRecepcion, 'tareas');
end;

class function TColaTareas.LogDe(AId: Integer): string;
begin
  Result := TPath.Combine(CarpetaTareas, IntToStr(AId) + '.log');
end;

class function TColaTareas.BorrarAntiguas(AHoras: Integer): Integer;
var
  LId: Integer;
begin
  Result := 0;
  for LId in TTareasGugu.Antiguas(AHoras) do
  begin
    // Primero el log: si luego falla el borrado de la fila, la tarea sigue en la lista y se intentará otra vez.
    if TFile.Exists(LogDe(LId)) then
      TFile.Delete(LogDe(LId));
    TTareasGugu.Borrar(LId);
    Inc(Result);
  end;
end;

class function TColaTareas.Solicitar(const APareja, ATarea, ARepo: string; out AId: Integer): string;
var
  LMotivo: string;
begin
  AId := 0;
  LMotivo := TTareasGuguNucleo.Motivo(ATarea, ARepo, TEntorno.Configuracion.CarpetaRecepcion,
    TEntorno.Configuracion.PermitirEjecucion, TEntorno.Configuracion.TareasGugu);
  if LMotivo <> '' then
    Exit(LMotivo);
  AId := TTareasGugu.Crear(APareja, ATarea, ARepo);
  if TEntorno.Configuracion.TareasAutomaticas then
    Aprobar(AId)
  else
    NotificarBandeja(Tr('MiGuguel: tarea pendiente'),
      TrF('%s pide «%s» sobre «%s». Haz clic aquí para verla en el panel de tareas.', [APareja, ATarea, ARepo]), '/tareas');
  Result := '';
end;

/// <summary>Descarga el repositorio de la pareja si no está en CarpetaRecepcion. Lanza excepción si no se puede.</summary>
procedure AsegurarRepositorio(const APareja, ANombreCarpeta: string);
var
  LPareja: TPareja;
  LRepo, LZip, LNombre: string;
begin
  LRepo := TPath.Combine(TEntorno.Configuracion.CarpetaRecepcion, ANombreCarpeta);
  // Una carpeta vacía no cuenta: quedó de una descarga fallida y no tiene el repositorio.
  if TDirectory.Exists(LRepo) and not TDirectory.IsEmpty(LRepo) then
    Exit;
  // La carpeta se llama <pareja>-<repo>: el nombre que tiene la pareja es lo que sigue al prefijo.
  LNombre := Copy(ANombreCarpeta, Length(APareja) + 2, MaxInt);
  if not TParejas.BuscarPorNombre(APareja, LPareja) then
    raise EArgumentException.Create(TrF('No hay ninguna pareja llamada «%s».', [APareja]));
  ForceDirectories(LRepo);
  LZip := TPath.Combine(LRepo, LNombre + '.zip');
  try
    TGuguCliente.DescargarRepo(LPareja, TEntorno.Configuracion.NombreGugu, LNombre, LZip);
    TRepositorios.Descomprimir(LZip, LRepo);
  except
    // Si falla a medias, se borra: si queda una carpeta, la siguiente tarea la daría por buena.
    TDirectory.Delete(LRepo, True);
    raise;
  end;
end;

/// <summary>Avisa a la pareja de cómo acabó su tarea. Si no responde, no pasa nada: consultará tarea_estado.</summary>
procedure AvisarPareja(const APareja: string; AId: Integer; const AEstado: string; ACodigo: Integer;
  const ALog: string);
var
  LPareja: TPareja;
  LRespuesta: TJSONObject;
begin
  if not TParejas.BuscarPorNombre(APareja, LPareja) then
    Exit;
  try
    LRespuesta := TGuguCliente.ConsultaJson(LPareja, TEntorno.Configuracion.NombreGugu, 'tarea_aviso',
      [TPair<string, string>.Create('id', IntToStr(AId)), TPair<string, string>.Create('estado', AEstado),
       TPair<string, string>.Create('codigo', IntToStr(ACodigo)),
       TPair<string, string>.Create('log', ColaDe(ALog, 1500))]);
    LRespuesta.Free;
  except
    on E: Exception do
      ;
  end;
end;

class function TColaTareas.Aprobar(AId: Integer): string;
var
  LTarea: TTareaGugu;
  LRepo, LOrden, LLog, LPareja, LCarpeta: string;
begin
  if not TTareasGugu.Obtener(AId, LTarea) then
    Exit(TrF('No hay ninguna tarea con id %d.', [AId]));
  if LTarea.Estado <> TTareasGugu.EstadoPendiente then
    Exit(TrF('La tarea %d ya está %s.', [AId, LTarea.Estado]));
  // Se vuelve a comprobar con las reglas actuales: la configuración pudo cambiar desde que llegó la petición.
  Result := TTareasGuguNucleo.Motivo(LTarea.Tarea, LTarea.Repo, TEntorno.Configuracion.CarpetaRecepcion,
    TEntorno.Configuracion.PermitirEjecucion, TEntorno.Configuracion.TareasGugu);
  if Result <> '' then
    Exit;

  LPareja := LTarea.Pareja;
  LCarpeta := LTarea.Repo;
  LRepo := TPath.Combine(TEntorno.Configuracion.CarpetaRecepcion, LCarpeta);
  ForceDirectories(CarpetaTareas);
  LLog := LogDe(AId);
  LOrden := TTareasGuguNucleo.Comando(LTarea.Tarea, LRepo, LRepo);
  // Se ejecuta dentro de la carpeta del repositorio y la salida completa va al log.
  LOrden := 'cd /d "' + LRepo + '" && (' + LOrden + ') > "' + LLog + '" 2>&1';
  TTareasGugu.Cambiar(AId, TTareasGugu.EstadoEnCurso);
  TThread.CreateAnonymousThread(
    procedure
    var
      LCodigo: Integer;
      LTexto, LEstado: string;
    begin
      try
        try
          // Actualizar borra la copia para volver a descargarla, por si la pareja la cambió.
          if LTarea.Tarea = TTareasGuguNucleo.RepoActualizar then
            if TDirectory.Exists(LRepo) then
              TDirectory.Delete(LRepo, True);
          // Si el repositorio no está, se trae de la pareja antes de ejecutar.
          AsegurarRepositorio(LPareja, LCarpeta);
          LCodigo := EjecutarConsola(LOrden, AId);
        except
          on E: Exception do
          begin
            LCodigo := -1;
            // Mismo formato que la salida de cmd (ANSI), para que el log se lea igual que el resto.
            TFile.WriteAllText(LLog, TrF('No se pudo preparar el repositorio: %s', [E.Message]), TEncoding.Default);
          end;
        end;
        if TFile.Exists(LLog) then
          LTexto := TFile.ReadAllText(LLog, TEncoding.Default)
        else
          LTexto := '';
        if LCodigo = 0 then
          LEstado := TTareasGugu.EstadoTerminada
        else
          LEstado := TTareasGugu.EstadoFallida;
        TTareasGugu.Terminar(AId, LCodigo, LEstado, LTexto);
        AvisarPareja(LPareja, AId, LEstado, LCodigo, LTexto);
      except
        on E: Exception do
          TTareasGugu.Terminar(AId, -1, TTareasGugu.EstadoFallida, TrF('Error al ejecutar: %s', [E.Message]));
      end;
    end).Start;
  Result := '';
end;

class function TColaTareas.Pedir(const APareja, ATarea, ARepo: string; out ATexto: string): Integer;
var
  LPareja: TPareja;
  LRespuesta: TJSONObject;
begin
  if not TParejas.BuscarPorNombre(APareja, LPareja) then
    raise EArgumentException.Create(TrF('No hay ninguna pareja llamada «%s».', [APareja]));
  LRespuesta := TGuguCliente.ConsultaJson(LPareja, TEntorno.Configuracion.NombreGugu, 'tarea',
    [TPair<string, string>.Create('tarea', ATarea), TPair<string, string>.Create('repo', ARepo)]);
  try
    ATexto := LRespuesta.GetValue('resultado').Value;
  finally
    LRespuesta.Free;
  end;
  // Copia local: así la tarea aparece en nuestro panel y los avisos la actualizan.
  Result := StrToIntDef(TRegEx.Match(ATexto, 'Tarea (\d+)').Groups[1].Value, 0);
  if Result > 0 then
    TTareasGugu.CrearEnviada(LPareja.Nombre, ATarea, ARepo, Result);
end;

class function TColaTareas.Rechazar(AId: Integer): string;
var
  LTarea: TTareaGugu;
begin
  if not TTareasGugu.Obtener(AId, LTarea) then
    Exit(TrF('No hay ninguna tarea con id %d.', [AId]));
  if LTarea.Estado <> TTareasGugu.EstadoPendiente then
    Exit(TrF('La tarea %d ya está %s.', [AId, LTarea.Estado]));
  TTareasGugu.Cambiar(AId, TTareasGugu.EstadoRechazada);
  // La pareja necesita saberlo: su copia de la tarea no debe quedarse pendiente.
  AvisarPareja(LTarea.Pareja, AId, TTareasGugu.EstadoRechazada, -1, '');
  Result := '';
end;

/// <summary>Pide a la pareja que cancele una tarea que le pedimos. Vacío si lo aceptó; si no, el motivo.</summary>
function PedirCancelacion(const ATarea: TTareaGugu): string;
var
  LPareja: TPareja;
  LRespuesta: TJSONObject;
begin
  if (ATarea.Estado <> TTareasGugu.EstadoPendiente) and (ATarea.Estado <> TTareasGugu.EstadoEnCurso) then
    Exit(TrF('La tarea %d ya está %s: no hay nada que cancelar.', [ATarea.Id, ATarea.Estado]));
  if ATarea.RemotoId <= 0 then
    Exit(TrF('La copia local de la tarea %d no sabe qué id tiene en «%s».', [ATarea.Id, ATarea.Pareja]));
  if not TParejas.BuscarPorNombre(ATarea.Pareja, LPareja) then
    Exit(TrF('No hay ninguna pareja llamada «%s».', [ATarea.Pareja]));
  try
    // El id es el que la tarea tiene en la pareja; ella comprueba que la pedimos nosotros.
    LRespuesta := TGuguCliente.ConsultaJson(LPareja, TEntorno.Configuracion.NombreGugu, 'tarea_cancelar',
      [TPair<string, string>.Create('id', IntToStr(ATarea.RemotoId))]);
    LRespuesta.Free;
  except
    on E: Exception do
      Exit(E.Message);
  end;
  // Una pendiente queda rechazada al momento. Una en curso la actualizará el aviso de la pareja cuando sus procesos acaben.
  if ATarea.Estado = TTareasGugu.EstadoPendiente then
    TTareasGugu.Cambiar(ATarea.Id, TTareasGugu.EstadoRechazada);
  Result := '';
end;

class function TColaTareas.Cancelar(AId: Integer): string;
var
  LTarea: TTareaGugu;
  LPid: DWORD;
  LEncontrado: Boolean;
begin
  if not TTareasGugu.Obtener(AId, LTarea) then
    Exit(TrF('No hay ninguna tarea con id %d.', [AId]));
  if LTarea.Sentido = TTareasGugu.SentidoEnviada then
    Exit(PedirCancelacion(LTarea));
  // Una que espera aprobación no tiene procesos que matar: cancelarla es rechazarla.
  if LTarea.Estado = TTareasGugu.EstadoPendiente then
    Exit(Rechazar(AId));
  if LTarea.Estado <> TTareasGugu.EstadoEnCurso then
    Exit(TrF('La tarea %d no está en curso (está %s).', [AId, LTarea.Estado]));
  TMonitor.Enter(GCerrojo);
  try
    LEncontrado := GProcesos.TryGetValue(AId, LPid);
  finally
    TMonitor.Exit(GCerrojo);
  end;
  if not LEncontrado then
    Exit(TrF('La tarea %d está en curso pero todavía no tiene proceso (preparando el repositorio): vuelve a ' +
      'intentarlo en unos segundos.', [AId]));
  // taskkill /T mata también los procesos hijos (docker, por ejemplo). El hilo de la tarea termina solo y la marca fallida.
  EjecutarConsola('taskkill /T /F /PID ' + IntToStr(LPid), 0);
  Result := '';
end;

initialization
  GProcesos := TDictionary<Integer, DWORD>.Create;
  GCerrojo := TObject.Create;

finalization
  GProcesos.Free;
  GCerrojo.Free;

end.
