// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Bandeja;

interface

uses
  System.Classes,
  System.SyncObjs,
  System.SysUtils,
  Winapi.Windows;

type
  /// <summary>
  /// Icono de MiGuguel en la bandeja del sistema de Windows, con un menú (abrir panel, abrir manual, salir).
  /// Vive en su propio hilo, que crea una ventana oculta y ejecuta el bucle de mensajes. Así el servidor se
  /// controla desde el icono y no hace falta dejar una consola abierta esperando Intro.
  /// </summary>
  TBandeja = class(TThread)
  strict private
    FUrl: string;
    FTooltip: string;
    FRutaIcono: string;
    FAlSalir: TProc;
    FVentana: HWND;
    FIcono: HICON;
    FIconoPropio: Boolean;
    FMensajeBarraCreada: UINT;
    FListo: TEvent;
    FActiva: Boolean;
    /// <summary>Ruta (relativa al panel) que abre el clic en el último globo, p. ej. /tareas. Vacía: ninguna.</summary>
    FRutaAviso: string;
    function CargarIcono: HICON;
    procedure AnadirIcono;
    procedure EliminarIcono;
    procedure MostrarMenu;
    procedure Abrir(const AUrl: string);
    function ProcesarMensaje(AMensaje: UINT; AWParam: WPARAM; ALParam: LPARAM): LRESULT;
    class function ProcedimientoVentana(AVentana: HWND; AMensaje: UINT; AWParam: WPARAM;
      ALParam: LPARAM): LRESULT; stdcall; static;
  protected
    procedure Execute; override;
  public
    /// <summary>AAlSalir se llama (en el hilo del icono) cuando el usuario elige Salir en el menú.</summary>
    constructor Create(const AUrl, ATooltip, ARutaIcono: string; AAlSalir: TProc);
    destructor Destroy; override;
    /// <summary>Crea el icono y arranca el bucle de mensajes. Al volver, Activa ya indica si funcionó.</summary>
    procedure Iniciar;
    /// <summary>True si el icono se pudo crear. Si no hay escritorio, es False y hay que parar el servidor de otra forma.</summary>
    property Activa: Boolean read FActiva;
    /// <summary>Muestra un globo de aviso en el icono (ver NotificarBandeja).</summary>
    procedure Globo(const ATitulo, ATexto: string; const ARuta: string = '');
    /// <summary>Quita el icono y termina el hilo.</summary>
    procedure Detener;
    /// <summary>
    /// Oculta la ventana de consola si este proceso es el único que la usa (por ejemplo, un doble clic en el .exe).
    /// Si se lanzó desde una terminal que ya existía, no se toca.
    /// </summary>
    class procedure OcultarConsolaPropia; static;
  end;

/// <summary>Muestra un globo en el icono de la bandeja. Sin icono activo no hace nada.</summary>
procedure NotificarBandeja(const ATitulo, ATexto: string; const ARuta: string = '');

implementation

uses
  MiGuguel.Nucleo.Idioma,
  Winapi.Messages,
  Winapi.ShellAPI;

var
  /// <summary>Icono activo (el que se creó con AnadirIcono), para los globos desde cualquier hilo.</summary>
  GBandejaActiva: TBandeja;

const
  NombreClaseVentana = 'MiGuguelBandeja';
  /// <summary>Mensaje que llega al icono cuando se hace clic en el globo (versión 4 del icono).</summary>
  MensajeClicGlobo = WM_USER + 5;
  /// <summary>Versión 4 del icono: permite recibir el clic en el globo.</summary>
  VersionIconoGlobo = 4;
  MensajeBandeja = WM_USER + 1;
  IdIcono = 1;
  OrdenAbrirPanel = 1;
  OrdenAbrirManual = 2;
  OrdenSalir = 3;
  EsperaListoMs = 3000;

function GetConsoleProcessList(ALista: PDWORD; ACuenta: DWORD): DWORD; stdcall; external kernel32;

var
  /// <summary>Instancia que atiende los mensajes de la ventana oculta. Solo existe una a la vez.</summary>
  GInstancia: TBandeja;

constructor TBandeja.Create(const AUrl, ATooltip, ARutaIcono: string; AAlSalir: TProc);
begin
  inherited Create(True);
  FUrl := AUrl;
  FTooltip := ATooltip;
  FRutaIcono := ARutaIcono;
  FAlSalir := AAlSalir;
  FListo := TEvent.Create(nil, True, False, '');
  FreeOnTerminate := False;
end;

procedure TBandeja.Iniciar;
begin
  // Start no puede llamarse dentro del constructor, por eso el arranque es un paso aparte.
  Start;
  // Espera a que el hilo diga si pudo crear el icono: así Activa es fiable al volver.
  FListo.WaitFor(EsperaListoMs);
end;

destructor TBandeja.Destroy;
begin
  Detener;
  FListo.Free;
  inherited;
end;

procedure TBandeja.Detener;
begin
  if (FVentana <> 0) and not Finished then
    PostMessage(FVentana, WM_CLOSE, 0, 0);
  if Started and not Finished then
    WaitFor;
end;

function TBandeja.CargarIcono: HICON;
begin
  Result := 0;
  if FRutaIcono <> '' then
    Result := HICON(LoadImage(0, PChar(FRutaIcono), IMAGE_ICON, GetSystemMetrics(SM_CXSMICON),
      GetSystemMetrics(SM_CYSMICON), LR_LOADFROMFILE));
  FIconoPropio := Result <> 0;
  // Sin el fichero .ico, se usa el icono genérico de aplicación en vez de fallar.
  if Result = 0 then
    Result := LoadIcon(0, IDI_APPLICATION);
end;

procedure TBandeja.AnadirIcono;
var
  LDatos: TNotifyIconData;
begin
  LDatos := Default(TNotifyIconData);
  LDatos.cbSize := SizeOf(LDatos);
  LDatos.Wnd := FVentana;
  LDatos.uID := IdIcono;
  LDatos.uFlags := NIF_ICON or NIF_MESSAGE or NIF_TIP;
  LDatos.uCallbackMessage := MensajeBandeja;
  LDatos.hIcon := FIcono;
  StrLCopy(LDatos.szTip, PChar(FTooltip), Length(LDatos.szTip) - 1);
  FActiva := Shell_NotifyIcon(NIM_ADD, @LDatos);
  if FActiva then
  begin
    // Con la versión 4, Windows avisa cuando se hace clic en el globo (MensajeClicGlobo).
    LDatos := Default(TNotifyIconData);
    LDatos.cbSize := SizeOf(LDatos);
    LDatos.Wnd := FVentana;
    LDatos.uID := IdIcono;
    LDatos.uVersion := VersionIconoGlobo;
    Shell_NotifyIcon(NIM_SETVERSION, @LDatos);
    GBandejaActiva := Self;
  end;
end;

procedure TBandeja.Globo(const ATitulo, ATexto: string; const ARuta: string);
var
  LDatos: TNotifyIconData;
begin
  FRutaAviso := ARuta;
  LDatos := Default(TNotifyIconData);
  LDatos.cbSize := SizeOf(LDatos);
  LDatos.Wnd := FVentana;
  LDatos.uID := IdIcono;
  LDatos.uFlags := NIF_INFO;
  LDatos.dwInfoFlags := NIIF_WARNING;
  StrLCopy(LDatos.szInfoTitle, PChar(ATitulo), Length(LDatos.szInfoTitle) - 1);
  StrLCopy(LDatos.szInfo, PChar(ATexto), Length(LDatos.szInfo) - 1);
  Shell_NotifyIcon(NIM_MODIFY, @LDatos);
end;

procedure NotificarBandeja(const ATitulo, ATexto: string; const ARuta: string);
var
  LBandeja: TBandeja;
begin
  LBandeja := GBandejaActiva;
  if LBandeja <> nil then
    LBandeja.Globo(ATitulo, ATexto, ARuta);
end;

procedure TBandeja.EliminarIcono;
var
  LDatos: TNotifyIconData;
begin
  if GBandejaActiva = Self then
    GBandejaActiva := nil;
  LDatos := Default(TNotifyIconData);
  LDatos.cbSize := SizeOf(LDatos);
  LDatos.Wnd := FVentana;
  LDatos.uID := IdIcono;
  Shell_NotifyIcon(NIM_DELETE, @LDatos);
end;

procedure TBandeja.Abrir(const AUrl: string);
begin
  ShellExecute(0, 'open', PChar(AUrl), nil, nil, SW_SHOWNORMAL);
end;

procedure TBandeja.MostrarMenu;
var
  LMenu: HMENU;
  LPunto: TPoint;
begin
  LMenu := CreatePopupMenu;
  try
    AppendMenu(LMenu, MF_STRING, OrdenAbrirPanel, PChar(Tr('Abrir panel')));
    AppendMenu(LMenu, MF_STRING, OrdenAbrirManual, PChar(Tr('Abrir manual')));
    AppendMenu(LMenu, MF_SEPARATOR, 0, nil);
    AppendMenu(LMenu, MF_STRING, OrdenSalir, PChar(Tr('Salir')));
    GetCursorPos(LPunto);
    // Sin pasar la ventana al primer plano, el menú no se cierra al hacer clic fuera.
    SetForegroundWindow(FVentana);
    TrackPopupMenu(LMenu, TPM_RIGHTBUTTON, LPunto.X, LPunto.Y, 0, FVentana, nil);
    PostMessage(FVentana, WM_NULL, 0, 0);
  finally
    DestroyMenu(LMenu);
  end;
end;

function TBandeja.ProcesarMensaje(AMensaje: UINT; AWParam: WPARAM; ALParam: LPARAM): LRESULT;
begin
  Result := 0;
  if (FMensajeBarraCreada <> 0) and (AMensaje = FMensajeBarraCreada) then
  begin
    // El Explorador se reinició y perdió los iconos: se vuelve a poner el nuestro.
    AnadirIcono;
    Exit;
  end;

  case AMensaje of
    MensajeBandeja:
      // En lParam llega el mensaje de ratón que ocurrió sobre el icono.
      case UINT(ALParam and $FFFF) of
        WM_LBUTTONDBLCLK: Abrir(FUrl);
        WM_RBUTTONUP: MostrarMenu;
        MensajeClicGlobo:
          if FRutaAviso <> '' then
          begin
            Abrir(FUrl + FRutaAviso);
            FRutaAviso := '';
          end;
      end;
    WM_COMMAND:
      case UINT(AWParam and $FFFF) of
        OrdenAbrirPanel: Abrir(FUrl);
        OrdenAbrirManual: Abrir(FUrl + '/manual');
        OrdenSalir:
          if Assigned(FAlSalir) then
            FAlSalir();
      end;
    WM_CLOSE:
      begin
        EliminarIcono;
        DestroyWindow(FVentana);
      end;
    WM_DESTROY:
      PostQuitMessage(0);
  else
    Result := DefWindowProc(FVentana, AMensaje, AWParam, ALParam);
  end;
end;

class function TBandeja.ProcedimientoVentana(AVentana: HWND; AMensaje: UINT; AWParam: WPARAM;
  ALParam: LPARAM): LRESULT;
var
  LBandeja: TBandeja;
begin
  // Solo hay un icono en el proceso: la instancia se guarda en una variable de unidad, sin pasar punteros por la ventana.
  LBandeja := GInstancia;
  if LBandeja = nil then
    Exit(DefWindowProc(AVentana, AMensaje, AWParam, ALParam));
  LBandeja.FVentana := AVentana;
  Result := LBandeja.ProcesarMensaje(AMensaje, AWParam, ALParam);
end;

procedure TBandeja.Execute;
var
  LClase: TWndClass;
  LMensaje: TMsg;
begin
  try
    LClase := Default(TWndClass);
    LClase.lpfnWndProc := @TBandeja.ProcedimientoVentana;
    LClase.hInstance := HInstance;
    LClase.lpszClassName := NombreClaseVentana;
    Winapi.Windows.RegisterClass(LClase);

    // Ventana oculta normal, no «solo mensajes»: estas últimas no reciben el aviso de que el Explorador se reinició.
    GInstancia := Self;
    FVentana := CreateWindowEx(0, NombreClaseVentana, 'MiGuguel', WS_POPUP, 0, 0, 0, 0, 0, 0, HInstance, nil);
    if FVentana = 0 then
      Exit;
    FMensajeBarraCreada := RegisterWindowMessage('TaskbarCreated');
    FIcono := CargarIcono;
    AnadirIcono;
  finally
    // Se avisa siempre: tanto si el icono se creó como si no, el constructor no debe quedarse esperando.
    FListo.SetEvent;
  end;

  if not FActiva then
  begin
    if FVentana <> 0 then
      DestroyWindow(FVentana);
    Exit;
  end;

  // GetMessage devuelve False al recibir WM_QUIT. No se pasa ninguna ventana, así que no puede dar error.
  while GetMessage(LMensaje, 0, 0, 0) do
  begin
    TranslateMessage(LMensaje);
    DispatchMessage(LMensaje);
  end;

  GInstancia := nil;
  if FIconoPropio and (FIcono <> 0) then
    DestroyIcon(FIcono);
  Winapi.Windows.UnregisterClass(NombreClaseVentana, HInstance);
end;

class procedure TBandeja.OcultarConsolaPropia;
var
  LProcesos: array[0..1] of DWORD;
  LVentana: HWND;
begin
  // Si solo hay un proceso en la consola, es el nuestro: no hay una terminal ajena que ocultar.
  if GetConsoleProcessList(@LProcesos[0], Length(LProcesos)) = 1 then
  begin
    LVentana := GetConsoleWindow;
    if LVentana <> 0 then
      ShowWindow(LVentana, SW_HIDE);
  end;
end;

end.

