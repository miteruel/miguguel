// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Ide.Registro;

// La única unidad que habla con el IDE (Open Tools API). Todo ocurre en el hilo principal; la red va en TClienteIde.
// Regla de la casa: ninguna excepción sale de aquí hacia el IDE, y al descargar el paquete no queda nada suyo dentro.

interface

procedure Register;

implementation

uses
  System.Classes,
  System.Generics.Collections,
  System.IniFiles,
  System.SysUtils,
  System.Types,
  System.UITypes,
  Vcl.ActnList,
  Vcl.Clipbrd,
  Vcl.ComCtrls,
  Vcl.Controls,
  Vcl.Dialogs,
  Vcl.ExtCtrls,
  Vcl.Forms,
  Vcl.Graphics,
  Vcl.ImgList,
  Vcl.Menus,
  Winapi.ShellAPI,
  Winapi.Windows,
  DesignIntf,
  DockForm,
  ToolsAPI,
  ToolsAPI.Editor,
  MiGuguel.Ide.Ajustes,
  MiGuguel.Ide.Cliente,
  MiGuguel.Ide.Datos,
  MiGuguel.Ide.Marco,
  MiGuguel.Ide.Plantillas;

type
  TExtensionMiGuguel = class;

  /// <summary>La ventana acoplable, tal como la pide el IDE.</summary>
  TVentanaMiGuguel = class(TInterfacedObject, INTACustomDockableForm)
  private
    FExtension: TExtensionMiGuguel;
  public
    constructor Create(AExtension: TExtensionMiGuguel);
    function GetCaption: string;
    function GetIdentifier: string;
    function GetFrameClass: TCustomFrameClass;
    procedure FrameCreated(AFrame: TCustomFrame);
    function GetMenuActionList: TCustomActionList;
    function GetMenuImageList: TCustomImageList;
    procedure CustomizePopupMenu(PopupMenu: TPopupMenu);
    function GetToolBarActionList: TCustomActionList;
    function GetToolBarImageList: TCustomImageList;
    procedure CustomizeToolBar(ToolBar: TToolBar);
    procedure SaveWindowState(Desktop: TCustomIniFile; const Section: string; IsProject: Boolean);
    procedure LoadWindowState(Desktop: TCustomIniFile; const Section: string);
    function GetEditState: TEditState;
    function EditAction(Action: TEditAction): Boolean;
  end;

  /// <summary>Al cerrarse, el IDE puede liberar su menú, con este dentro, antes de descargar el paquete: avisa de que ya no está.</summary>
  TMenuMiGuguel = class(TMenuItem)
  public
    destructor Destroy; override;
  end;

  /// <summary>Los atajos del editor. Se suman a los que tenga la persona.</summary>
  TAtajosMiGuguel = class(TNotifierObject, IOTANotifier, IOTAKeyboardBinding)
  private
    FExtension: TExtensionMiGuguel;
    procedure Usos(const AContext: IOTAKeyContext; AKeyCode: TShortCut; var ABindingResult: TKeyBindingResult);
    procedure Buscar(const AContext: IOTAKeyContext; AKeyCode: TShortCut; var ABindingResult: TKeyBindingResult);
  public
    constructor Create(AExtension: TExtensionMiGuguel);
    function GetBindingType: TBindingType;
    function GetDisplayName: string;
    function GetName: string;
    procedure BindKeyboard(const BindingServices: IOTAKeyBindingServices);
  end;

  /// <summary>Pinta las marcas en el borde izquierdo del editor. Solo pide ese aviso: no cuesta nada al escribir.</summary>
  TPintorMiGuguel = class(TNTACodeEditorNotifier)
  private
    FExtension: TExtensionMiGuguel;
    procedure Pintar(const Rect: TRect; const Stage: TPaintGutterStage; const BeforeEvent: Boolean;
      var AllowDefaultPainting: Boolean; const Context: INTACodeEditorPaintContext);
  protected
    function AllowedEvents: TCodeEditorEvents; override;
    function AllowedGutterStages: TPaintGutterStages; override;
  public
    constructor Create(AExtension: TExtensionMiGuguel);
  end;

  /// <summary>La línea en la que está el cursor, guardada o no.</summary>
  TLineaCursor = record
    Numero: Integer;
    Texto: string;
    /// <summary>En UTF-8, y cuántos bytes hay antes del cursor.</summary>
    Bytes: TBytes;
    Byte: Integer;
    /// <summary>El cursor puede estar más allá del final: cuántos espacios faltan.</summary>
    Faltan: Integer;
  end;

  TExtensionMiGuguel = class
  private
    FAjustes: TAjustesIde;
    FCliente: TClienteIde;
    FReloj: TTimer;
    FMenu: TMenuItem;
    FVentana: INTACustomDockableForm;
    FMarco: TMarcoMiGuguel;
    // El archivo del editor.
    FArchivo: string;
    // Lo que se enseña o se ha pedido.
    FPeticion: TPeticionIde;
    FTiempo: Cardinal;
    // El índice que dio el IDE, o -1.
    FAtajos: Integer;
    // Los avisos que la persona ya ha visto, y el que se está enseñando.
    FVistos: TDictionary<string, Boolean>;
    FAvisado: string;
    // La fecha en el disco de cada archivo abierto, de cuando no tenía cambios sin guardar.
    FFechas: TDictionary<string, TDateTime>;
    // Los que han cambiado en el disco teniendo cambios sin guardar, con la fecha nueva.
    FConflictos: TDictionary<string, TDateTime>;
    // Una nota que no se pudo guardar.
    FBorrador: string;
    FEnviado: string;
    // Lo que se está escribiendo para encargarlo.
    FEncargo: string;
    // Algo que no ha terminado: dónde preguntar y en qué latido.
    FSeguir: string;
    FSeguirEn: Cardinal;
    // Las marcas del margen: de qué archivo, y cómo estaba cuando se pidieron.
    FPintor: INTACodeEditorEvents;
    FIndicePintor: Integer;
    FMarcas: TMarcasIde;
    FMarcasDe: string;
    FMarcasFecha: TDateTime;
    FMarcasTiempo: Cardinal;
    FLineasGuardadas: Integer;
    FMovidas: Integer;
    procedure Crear;
    procedure CrearMenu;
    procedure Latido(Sender: TObject);
    procedure SeguirEditor;
    procedure Recibir;
    procedure MarcoDestruido(Sender: TObject);
    procedure AplicarFunciones;
    procedure SeguirMarcas;
    procedure QuitarMarcas;
    procedure PedirFuncion(AFuncion: TFuncionIde);
    procedure PedirDeLinea(AVista: TVistaIde);
    procedure PedirDelArchivo(AVista: TVistaIde);
    procedure Ejemplos;
    procedure ExplicarError;
    procedure Plantillas;
    procedure InsertarTexto(const ATexto: string);
    procedure Encargar;
    procedure RevisarConflictos;
    procedure AvisarConflicto;
    procedure Actualizar(Sender: TObject);
    procedure Pedir(const APeticion: TPeticionIde);
    procedure PedirVista(AVista: TVistaIde);
    procedure Apuntar(const ATipo: string);
    procedure Marcar(AId: Integer; const AEstado: string);
    procedure Visto(Sender: TObject);
    procedure Tematizar(AFormulario: TForm);
    procedure Ensenar;
    procedure Usos;
    procedure Buscar;
    procedure AbrirPagina(const AUrl: string);
    procedure AbrirArchivo(const ARuta: string; ALinea: Integer);
    procedure MenuVentana(Sender: TObject);
    procedure MenuCambios(Sender: TObject);
    procedure MenuUsos(Sender: TObject);
    procedure MenuBuscar(Sender: TObject);
    procedure MenuHoy(Sender: TObject);
    procedure MenuNota(Sender: TObject);
    procedure MenuDecision(Sender: TObject);
    procedure MenuVerUnidad(Sender: TObject);
    procedure MenuDireccion(Sender: TObject);
    procedure MenuFuncion(Sender: TObject);
    procedure MenuFunciones(Sender: TObject);
  public
    constructor Create;
    destructor Destroy; override;
    procedure MarcoCreado(AMarco: TMarcoMiGuguel);
  end;

var
  GExtension: TExtensionMiGuguel;

function ArchivoDelEditor: string;
var
  LEditores: IOTAEditorServices;
begin
  Result := '';
  if Supports(BorlandIDEServices, IOTAEditorServices, LEditores) and (LEditores.TopBuffer <> nil) then
    Result := LEditores.TopBuffer.FileName;
end;

function VistaDelEditor: IOTAEditView;
var
  LEditores: IOTAEditorServices;
begin
  Result := nil;
  if Supports(BorlandIDEServices, IOTAEditorServices, LEditores) then
    Result := LEditores.TopView;
end;

function Seleccion: string;
var
  LVista: IOTAEditView;
begin
  Result := '';
  LVista := VistaDelEditor;
  if (LVista <> nil) and (LVista.Block <> nil) and LVista.Block.IsValid then
    Result := LVista.Block.Text;
end;

function LeerCursor(out ALinea: TLineaCursor): Boolean;
const
  MaxLinea = 4000;
var
  LVista: IOTAEditView;
  LSitio: TOTAEditPos;
  LCursor, LInicio: TOTACharPos;
  LBytes: TBytes;
  LPrincipio, LLeidos, I: Integer;
begin
  Result := False;
  ALinea := Default(TLineaCursor);
  LVista := VistaDelEditor;
  if (LVista = nil) or (LVista.Buffer = nil) then
    Exit;
  LSitio := LVista.CursorPos;
  LVista.ConvertPos(True, LSitio, LCursor);
  LInicio := LCursor;
  LInicio.CharIndex := 0;
  LPrincipio := LVista.CharPosToPos(LInicio);
  SetLength(LBytes, MaxLinea);
  LLeidos := LVista.Buffer.CreateReader.GetText(LPrincipio, PAnsiChar(@LBytes[0]), MaxLinea - 1);
  if LLeidos < 0 then
    Exit;
  SetLength(LBytes, LLeidos);
  for I := 0 to LLeidos - 1 do
    if LBytes[I] in [0, 10, 13] then
    begin
      SetLength(LBytes, I);
      Break;
    end;
  ALinea.Numero := LCursor.Line;
  ALinea.Bytes := LBytes;
  ALinea.Byte := LVista.CharPosToPos(LCursor) - LPrincipio;
  try
    ALinea.Texto := TEncoding.UTF8.GetString(LBytes);
  except
    // Cortada en medio de una letra, o el archivo no es UTF-8: se sigue sin el texto.
    on EEncodingError do
      ALinea.Texto := '';
  end;
  if ALinea.Byte >= Integer(Length(LBytes)) then
  begin
    ALinea.Byte := Integer(Length(LBytes));
    if LCursor.CharIndex > Length(ALinea.Texto) then
      ALinea.Faltan := LCursor.CharIndex - Length(ALinea.Texto);
  end;
  Result := True;
end;

function NombreBajoElCursor: string;
var
  LLinea: TLineaCursor;
begin
  Result := '';
  if LeerCursor(LLinea) then
    Result := TLectorIde.NombreEn(LLinea.Bytes, LLinea.Byte);
end;

{ TPintorMiGuguel }

constructor TPintorMiGuguel.Create(AExtension: TExtensionMiGuguel);
begin
  inherited Create;
  FExtension := AExtension;
  OnEditorPaintGutter := Pintar;
end;

function TPintorMiGuguel.AllowedEvents: TCodeEditorEvents;
begin
  Result := [cevPaintGutterEvents];
end;

function TPintorMiGuguel.AllowedGutterStages: TPaintGutterStages;
begin
  Result := [pgsEndPaint];
end;

procedure TPintorMiGuguel.Pintar(const Rect: TRect; const Stage: TPaintGutterStage; const BeforeEvent: Boolean;
  var AllowDefaultPainting: Boolean; const Context: INTACodeEditorPaintContext);
const
  Azul = TColor($00E08A2C);
  Rojo = TColor($003C3CDC);
  Naranja = TColor($000094FF);
var
  LSuyas: TMarcasDeLinea;
  LCaja: TRect;
  LAntes: TColor;
begin
  // Se llama por cada línea visible cada vez que se pinta: lo primero, irse si no hay nada que hacer.
  if BeforeEvent or (FExtension.FMarcas.Cuantas = 0) or (Context = nil) or (Context.LineState = nil) or
    not SameText(Context.FileName, FExtension.FMarcasDe) then
    Exit;
  try
    LSuyas := FExtension.FMarcas.De(Context.LogicalLineNum, Context.LineState.Text, FExtension.FMovidas);
    if LSuyas = [] then
      Exit;
    LCaja := Context.LineState.GutterRect;
    LAntes := Context.Canvas.Brush.Color;
    try
      if maCambio in LSuyas then
      begin
        Context.Canvas.Brush.Color := Azul;
        Context.Canvas.FillRect(TRect.Create(LCaja.Left, LCaja.Top, LCaja.Left + 3, LCaja.Bottom));
      end;
      if maQuitada in LSuyas then
      begin
        Context.Canvas.Brush.Color := Rojo;
        Context.Canvas.FillRect(TRect.Create(LCaja.Left, LCaja.Top, LCaja.Left + 8, LCaja.Top + 3));
      end;
      if maHallazgo in LSuyas then
      begin
        Context.Canvas.Brush.Color := Naranja;
        Context.Canvas.FillRect(TRect.Create(LCaja.Left + 4, LCaja.CenterPoint.Y - 3, LCaja.Left + 10, LCaja.CenterPoint.Y + 3));
      end;
    finally
      Context.Canvas.Brush.Color := LAntes;
    end;
  except
    // Una excepción al pintar el editor saldría una y otra vez: se queda sin marcas.
    on Exception do
      FExtension.FMarcas.Vaciar;
  end;
end;

{ TAtajosMiGuguel }

constructor TAtajosMiGuguel.Create(AExtension: TExtensionMiGuguel);
begin
  inherited Create;
  FExtension := AExtension;
end;

function TAtajosMiGuguel.GetBindingType: TBindingType;
begin
  Result := btPartial;
end;

function TAtajosMiGuguel.GetDisplayName: string;
begin
  Result := 'MiGuguel';
end;

function TAtajosMiGuguel.GetName: string;
begin
  Result := 'MiGuguelIde.Atajos';
end;

procedure TAtajosMiGuguel.BindKeyboard(const BindingServices: IOTAKeyBindingServices);
begin
  BindingServices.AddKeyBinding([ShortCut(Ord('U'), [ssCtrl, ssAlt])], Usos, nil);
  BindingServices.AddKeyBinding([ShortCut(Ord('G'), [ssCtrl, ssAlt])], Buscar, nil);
end;

procedure TAtajosMiGuguel.Usos(const AContext: IOTAKeyContext; AKeyCode: TShortCut; var ABindingResult: TKeyBindingResult);
begin
  ABindingResult := krHandled;
  FExtension.MenuUsos(nil);
end;

procedure TAtajosMiGuguel.Buscar(const AContext: IOTAKeyContext; AKeyCode: TShortCut; var ABindingResult: TKeyBindingResult);
begin
  ABindingResult := krHandled;
  FExtension.MenuBuscar(nil);
end;

{ TMenuMiGuguel }

destructor TMenuMiGuguel.Destroy;
begin
  if (GExtension <> nil) and (GExtension.FMenu = Self) then
    GExtension.FMenu := nil;
  inherited;
end;

{ TVentanaMiGuguel }

constructor TVentanaMiGuguel.Create(AExtension: TExtensionMiGuguel);
begin
  inherited Create;
  FExtension := AExtension;
end;

function TVentanaMiGuguel.GetCaption: string;
begin
  Result := 'MiGuguel';
end;

function TVentanaMiGuguel.GetIdentifier: string;
begin
  Result := 'MiGuguelIde.Ventana';
end;

function TVentanaMiGuguel.GetFrameClass: TCustomFrameClass;
begin
  Result := TMarcoMiGuguel;
end;

procedure TVentanaMiGuguel.FrameCreated(AFrame: TCustomFrame);
begin
  FExtension.MarcoCreado(AFrame as TMarcoMiGuguel);
end;

function TVentanaMiGuguel.GetMenuActionList: TCustomActionList;
begin
  Result := nil;
end;

function TVentanaMiGuguel.GetMenuImageList: TCustomImageList;
begin
  Result := nil;
end;

procedure TVentanaMiGuguel.CustomizePopupMenu(PopupMenu: TPopupMenu);
begin
end;

function TVentanaMiGuguel.GetToolBarActionList: TCustomActionList;
begin
  Result := nil;
end;

function TVentanaMiGuguel.GetToolBarImageList: TCustomImageList;
begin
  Result := nil;
end;

procedure TVentanaMiGuguel.CustomizeToolBar(ToolBar: TToolBar);
begin
end;

procedure TVentanaMiGuguel.SaveWindowState(Desktop: TCustomIniFile; const Section: string; IsProject: Boolean);
begin
end;

procedure TVentanaMiGuguel.LoadWindowState(Desktop: TCustomIniFile; const Section: string);
begin
end;

function TVentanaMiGuguel.GetEditState: TEditState;
begin
  Result := [];
end;

function TVentanaMiGuguel.EditAction(Action: TEditAction): Boolean;
begin
  Result := False;
end;

{ TExtensionMiGuguel }

constructor TExtensionMiGuguel.Create;
begin
  inherited Create;
  FAtajos := -1;
  FIndicePintor := -1;
  FMarcas := TMarcasIde.Create;
  FVistos := TDictionary<string, Boolean>.Create;
  FFechas := TDictionary<string, TDateTime>.Create;
  FConflictos := TDictionary<string, TDateTime>.Create;
  Crear;
end;

procedure TExtensionMiGuguel.Crear;
var
  LServicios: INTAServices;
  LTeclado: IOTAKeyboardServices;
begin
  FAjustes := TAjustesIde.Leer;
  FCliente := TClienteIde.Create(FAjustes.Direccion, FAjustes.Token, CodigoIdioma);
  if Supports(BorlandIDEServices, INTAServices, LServicios) then
  begin
    FVentana := TVentanaMiGuguel.Create(Self);
    LServicios.RegisterDockableForm(FVentana);
    CrearMenu;
  end;
  if Supports(BorlandIDEServices, IOTAKeyboardServices, LTeclado) then
    FAtajos := LTeclado.AddKeyboardBinding(TAtajosMiGuguel.Create(Self));
  AplicarFunciones;
  FReloj := TTimer.Create(nil);
  FReloj.Interval := 500;
  FReloj.OnTimer := Latido;
end;

destructor TExtensionMiGuguel.Destroy;
var
  LServicios: INTAServices;
  LTeclado: IOTAKeyboardServices;
  LFormulario: TCustomForm;
begin
  FReloj.Free;
  if (FAtajos >= 0) and Supports(BorlandIDEServices, IOTAKeyboardServices, LTeclado) then
    LTeclado.RemoveKeyboardBinding(FAtajos);
  QuitarMarcas;
  FMenu.Free;
  if FMarco <> nil then
  begin
    // El formulario es del IDE, pero su marco es una clase de este paquete: no puede quedar vivo.
    LFormulario := GetParentForm(FMarco, False);
    FMarco.AlDestruir := nil;
    if LFormulario is TDockableForm then
      LFormulario.Free
    else
      FMarco.Free;
    FMarco := nil;
  end;
  if (FVentana <> nil) and Supports(BorlandIDEServices, INTAServices, LServicios) then
    LServicios.UnregisterDockableForm(FVentana);
  FVentana := nil;
  // Espera al hilo: como mucho, lo que tarde en vencer la petición en curso.
  FCliente.Free;
  FMarcas.Free;
  FConflictos.Free;
  FFechas.Free;
  FVistos.Free;
  inherited;
end;

procedure TExtensionMiGuguel.CrearMenu;

  procedure Poner(const ATexto: string; APulsar: TNotifyEvent; AEtiqueta: Integer = -1);
  var
    LUno: TMenuItem;
  begin
    LUno := TMenuItem.Create(FMenu);
    LUno.Caption := ATexto;
    LUno.OnClick := APulsar;
    LUno.Tag := AEtiqueta;
    FMenu.Add(LUno);
  end;

var
  LPrincipal: TMainMenu;
  LFuncion: TFuncionIde;
begin
  LPrincipal := (BorlandIDEServices as INTAServices).MainMenu;
  if LPrincipal = nil then
    Exit;
  FMenu := TMenuMiGuguel.Create(nil);
  FMenu.Caption := 'MiGuguel';
  Poner(T('Qué se sabe de esta unidad', 'What is known about this unit'), MenuVentana);
  Poner(T('Qué ha cambiado desde el último commit', 'What changed since the last commit'), MenuCambios);
  Poner(T('Usos de lo que hay bajo el cursor', 'Usages of what is under the cursor') + #9'Ctrl+Alt+U', MenuUsos);
  Poner(T('Buscar en MiGuguel…', 'Search in MiGuguel…') + #9'Ctrl+Alt+G', MenuBuscar);
  Poner(T('Resumen de hoy', 'Today''s summary'), MenuHoy);
  Poner('-', nil);
  Poner(T('Apuntar una nota…', 'Write a note…'), MenuNota);
  Poner(T('Apuntar una decisión…', 'Write a decision…'), MenuDecision);
  Poner(T('Ver esta unidad en MiGuguel', 'View this unit in MiGuguel'), MenuVerUnidad);
  Poner('-', nil);
  for LFuncion := fuPorQue to fuExplicar do
    Poner(TAjustesIde.NombreDe(LFuncion), MenuFuncion, Ord(LFuncion));
  Poner('-', nil);
  Poner(T('Funciones…', 'Features…'), MenuFunciones);
  Poner(T('Dirección de MiGuguel…', 'MiGuguel address…'), MenuDireccion);
  // Delante de Ayuda, que va la última.
  if LPrincipal.Items.Count > 0 then
    LPrincipal.Items.Insert(LPrincipal.Items.Count - 1, FMenu)
  else
    LPrincipal.Items.Add(FMenu);
end;

procedure TExtensionMiGuguel.MarcoCreado(AMarco: TMarcoMiGuguel);
var
  LTemas: IOTAIDEThemingServices;
begin
  FMarco := AMarco;
  FMarco.Align := alClient;
  FMarco.AlAbrirPagina := AbrirPagina;
  FMarco.AlAbrirArchivo := AbrirArchivo;
  FMarco.AlActualizar := Actualizar;
  FMarco.AlDestruir := MarcoDestruido;
  FMarco.AlPedir := PedirVista;
  FMarco.AlApuntar := Apuntar;
  FMarco.AlMarcar := Marcar;
  FMarco.AlVisto := Visto;
  FMarco.AlFuncion := PedirFuncion;
  FMarco.Funciones := FAjustes.Funciones;
  FArchivo := '';
  FAvisado := '';
  FPeticion := TPeticionIde.Nueva(viUnidad, '');
  if Supports(BorlandIDEServices, IOTAIDEThemingServices, LTemas) and LTemas.IDEThemingEnabled then
    LTemas.ApplyTheme(FMarco);
end;

procedure TExtensionMiGuguel.MarcoDestruido(Sender: TObject);
begin
  if Sender = FMarco then
    FMarco := nil;
end;

procedure TExtensionMiGuguel.Latido(Sender: TObject);
begin
  try
    Inc(FTiempo);
    Recibir;
    if (FSeguir <> '') and (FTiempo >= FSeguirEn) and (FMarco <> nil) then
    begin
      FPeticion.Seguir := FSeguir;
      FSeguir := '';
      FCliente.PedirFicha(FPeticion);
      // Actualizar vuelve a empezar.
      FPeticion.Seguir := '';
    end;
    SeguirEditor;
    // Con un diálogo del IDE abierto no se puede abrir nada: se calla, y MiGuguel lo abre como siempre.
    if (FTiempo mod 2 = 0) and (Application.ModalLevel = 0) then
      FCliente.Preguntar;
    if (FTiempo mod 4 = 0) and (fuConflictos in FAjustes.Funciones) then
      RevisarConflictos;
    if (FTiempo mod 2 = 0) and (fuMarcas in FAjustes.Funciones) then
      SeguirMarcas;
    if (FTiempo mod 10 = 0) and (fuAvisos in FAjustes.Funciones) and (FMarco <> nil) and FMarco.Showing and (FArchivo <> '') then
      FCliente.PedirToque(FArchivo);
  except
    // Un fallo aquí saldría en el IDE dos veces por segundo.
    on E: Exception do
      if FMarco <> nil then
        FMarco.Decir(E.Message);
  end;
end;

procedure TExtensionMiGuguel.SeguirEditor;
var
  LArchivo: string;
begin
  // Oculta o en otra pestaña no se pregunta nada.
  if (FMarco = nil) or not FMarco.Showing then
    Exit;
  LArchivo := ArchivoDelEditor;
  if (LArchivo = '') or SameText(LArchivo, FArchivo) then
    Exit;
  FArchivo := LArchivo;
  FAvisado := '';
  FMarco.QuitarAviso;
  AvisarConflicto;
  if fuAvisos in FAjustes.Funciones then
    FCliente.PedirToque(FArchivo);
  if FPeticion.Vista in [viUnidad, viCambios] then
    Pedir(TPeticionIde.Nueva(FPeticion.Vista, FArchivo));
end;

procedure TExtensionMiGuguel.Pedir(const APeticion: TPeticionIde);
var
  LTitulo: string;
begin
  FPeticion := APeticion;
  FSeguir := '';
  case APeticion.Vista of
    viUnidad, viCambios, viPruebas:
      LTitulo := ExtractFileName(APeticion.Ruta);
    viPorQue, viLlamadas, viExplicar:
      LTitulo := ExtractFileName(APeticion.Ruta) + ':' + IntToStr(APeticion.Linea);
    viRevision:
      LTitulo := T('Revisar antes del commit', 'Review before the commit');
    viHoy:
      LTitulo := T('Hoy', 'Today');
  else
    LTitulo := APeticion.Texto;
  end;
  FMarco.Avisar(LTitulo, T('Preguntando a MiGuguel…', 'Asking MiGuguel…'));
  FCliente.PedirFicha(APeticion);
end;

procedure TExtensionMiGuguel.PedirVista(AVista: TVistaIde);
begin
  case AVista of
    viUsos:
      Usos;
    viBuscar:
      Buscar;
    viHoy:
      Pedir(TPeticionIde.Nueva(viHoy, ''));
  else
    if ArchivoDelEditor <> '' then
      Pedir(TPeticionIde.Nueva(AVista, ArchivoDelEditor))
    else
    begin
      FPeticion := TPeticionIde.Nueva(AVista, '');
      FMarco.Avisar('MiGuguel', T('Abre una unidad en el editor.', 'Open a unit in the editor.'));
    end;
  end;
end;

procedure TExtensionMiGuguel.Usos;
var
  LNombre: string;
begin
  // Seleccionado se puede dar entero, «TBuzon.Leer»: delante de un punto suele ir una variable, que aquí no ayuda.
  LNombre := Trim(Seleccion);
  if (LNombre = '') or (Length(LNombre) > 200) or LNombre.Contains(#10) then
    LNombre := NombreBajoElCursor;
  Ensenar;
  if FMarco = nil then
    Exit;
  if LNombre = '' then
    FMarco.Decir(T('Pon el cursor sobre el nombre de una rutina, una clase o una variable.',
      'Put the cursor on the name of a routine, a class or a variable.'))
  else
    Pedir(TPeticionIde.Nueva(viUsos, ArchivoDelEditor, LNombre));
end;

procedure TExtensionMiGuguel.Buscar;
var
  LTexto: string;
begin
  LTexto := TLectorIde.ConsultaDe(Seleccion);
  if LTexto = '' then
  begin
    LTexto := NombreBajoElCursor;
    if not InputQuery('MiGuguel', T('Buscar en todos los trabajos:', 'Search all projects:'), LTexto) then
      Exit;
    LTexto := Trim(LTexto);
  end;
  if LTexto = '' then
    Exit;
  Ensenar;
  if FMarco <> nil then
    Pedir(TPeticionIde.Nueva(viBuscar, '', LTexto));
end;

procedure TExtensionMiGuguel.Tematizar(AFormulario: TForm);
var
  LTemas: IOTAIDEThemingServices;
begin
  if Supports(BorlandIDEServices, IOTAIDEThemingServices, LTemas) and LTemas.IDEThemingEnabled then
    LTemas.ApplyTheme(AFormulario);
end;

procedure TExtensionMiGuguel.Apuntar(const ATipo: string);
var
  LArchivo, LTitulo: string;
begin
  LArchivo := ArchivoDelEditor;
  if LArchivo = '' then
    Exit;
  if ATipo = 'nota' then
    LTitulo := T('Nota sobre ', 'Note on ')
  else
    LTitulo := T('Decisión sobre ', 'Decision on ');
  if not PedirTexto(LTitulo + ExtractFileName(LArchivo), FBorrador, Tematizar) then
    Exit;
  FEnviado := FBorrador;
  FCliente.Anotar(LArchivo, ATipo, FBorrador);
end;

procedure TExtensionMiGuguel.Marcar(AId: Integer; const AEstado: string);
begin
  FCliente.MarcarHallazgo(AId, AEstado);
end;

procedure TExtensionMiGuguel.RevisarConflictos;
var
  LEditores: IOTAEditorServices;
  LAbiertos: IOTAEditBufferIterator;
  LMensajes: IOTAMessageServices;
  LUno: IOTAEditBuffer;
  LClave: string;
  LFecha, LConocida: TDateTime;
  I: Integer;
begin
  if not Supports(BorlandIDEServices, IOTAEditorServices, LEditores) or not LEditores.GetEditBufferIterator(LAbiertos) then
    Exit;
  for I := 0 to LAbiertos.Count - 1 do
  begin
    LUno := LAbiertos.EditBuffers[I];
    LClave := LowerCase(LUno.FileName);
    // Uno nuevo todavía no está en el disco.
    if not FileAge(LUno.FileName, LFecha) then
      Continue;
    if not LUno.IsModified or not FFechas.TryGetValue(LClave, LConocida) then
    begin
      FFechas.AddOrSetValue(LClave, LFecha);
      if FConflictos.ContainsKey(LClave) then
      begin
        FConflictos.Remove(LClave);
        if (LClave = LowerCase(FArchivo)) and (FMarco <> nil) then
        begin
          FMarco.QuitarAviso;
          FAvisado := '';
        end;
      end;
      Continue;
    end;
    if (LFecha = LConocida) or (FConflictos.TryGetValue(LClave, LConocida) and (LFecha = LConocida)) then
      Continue;
    FConflictos.AddOrSetValue(LClave, LFecha);
    // También en los mensajes del IDE: la ventana puede estar cerrada, o el archivo en otra pestaña.
    if Supports(BorlandIDEServices, IOTAMessageServices, LMensajes) then
      LMensajes.AddTitleMessage('MiGuguel: ' + Format(T('%s ha cambiado en el disco y tiene cambios sin guardar en Delphi.',
        '%s changed on disk and has unsaved changes in Delphi.'), [LUno.FileName]));
    if LClave = LowerCase(FArchivo) then
      AvisarConflicto;
  end;
end;

procedure TExtensionMiGuguel.AvisarConflicto;
var
  LFecha: TDateTime;
  LClave: string;
begin
  if (FMarco = nil) or not FConflictos.TryGetValue(LowerCase(FArchivo), LFecha) then
    Exit;
  LClave := 'c' + LowerCase(FArchivo) + FormatDateTime('yyyymmddhhnnss', LFecha);
  if FVistos.ContainsKey(LClave) then
    Exit;
  FAvisado := LClave;
  FMarco.MostrarAviso(T('¡Ojo! Este archivo ha cambiado en el disco y tienes cambios sin guardar: si guardas, se pierde lo que ' +
    'escribió el otro; si lo recargas, lo tuyo.', 'Careful! This file changed on disk and you have unsaved changes: saving ' +
    'loses what the other wrote; reloading loses yours.'), '');
end;

procedure TExtensionMiGuguel.Visto(Sender: TObject);
begin
  if FAvisado <> '' then
    FVistos.AddOrSetValue(FAvisado, True);
  FAvisado := '';
  // Puede haber debajo el aviso de quién fue.
  if (FArchivo <> '') and (fuAvisos in FAjustes.Funciones) then
    FCliente.PedirToque(FArchivo);
end;

procedure TExtensionMiGuguel.Recibir;
var
  LResultado: TResultadoFicha;
  LToque: TToqueIde;
  LEscritura: TEscrituraIde;
  LRuta, LTitulo, LMarcas: string;
  LLinea: Integer;
begin
  if FCliente.TomarMarcas(LRuta, LMarcas) and SameText(LRuta, FMarcasDe) and (FIndicePintor >= 0) then
  begin
    if (LMarcas = '') or not FMarcas.Leer(LMarcas) then
      FMarcas.Vaciar;
    (BorlandIDEServices as INTACodeEditorServices).InvalidateTopEditor;
  end;
  // Si entretanto se pidió otra cosa, esta ficha ya no toca.
  if FCliente.TomarFicha(LResultado) and (FMarco <> nil) and LResultado.Peticion.Igual(FPeticion) then
  begin
    LTitulo := LResultado.Peticion.Texto;
    if LTitulo = '' then
      LTitulo := ExtractFileName(LResultado.Peticion.Ruta);
    if LTitulo = '' then
      LTitulo := 'MiGuguel';
    case LResultado.Estado of
      esFicha:
        begin
          FMarco.Mostrar(LResultado.Ficha);
          FSeguir := LResultado.Ficha.Seguir;
          FSeguirEn := FTiempo + 3;
          if FPeticion.Vista = viUnidad then
            if Length(LResultado.Ficha.Grupos) = 0 then
              FMarco.Decir(T('MiGuguel no tiene nada anotado de esta unidad.', 'MiGuguel has nothing recorded about this unit.'))
            else
              FMarco.Decir(T('Trabajo: ', 'Project: ') + LResultado.Ficha.Subtitulo);
        end;
      esError:
        FMarco.Avisar(LTitulo, LResultado.Texto);
      esSinServidor:
        FMarco.Avisar(LTitulo, Format(T('MiGuguel no responde en %s. Arráncalo y pulsa Actualizar.',
          'MiGuguel does not answer at %s. Start it and press Refresh.'), [FAjustes.Direccion]));
    end;
  end;
  // El de los cambios sin guardar manda: ese no se tapa.
  if FCliente.TomarToque(LToque) and (FMarco <> nil) and SameText(LToque.Ruta, FArchivo) and (LToque.Clave <> '') and
    (fuAvisos in FAjustes.Funciones) and not FAvisado.StartsWith('c') and (LToque.Clave <> FAvisado) and not FVistos.ContainsKey(LToque.Clave) then
  begin
    FAvisado := LToque.Clave;
    FMarco.MostrarAviso(LToque.Texto, LToque.Url);
  end;
  if FCliente.TomarEscritura(LEscritura) then
    if LEscritura.Hecho then
    begin
      if FBorrador = FEnviado then
        FBorrador := '';
      if (FMarco <> nil) and (FPeticion.Vista = viUnidad) then
        Actualizar(nil);
    end
    else
    begin
      if LEscritura.Texto = '' then
        LEscritura.Texto := T('MiGuguel no responde.', 'MiGuguel does not answer.');
      LEscritura.Texto := T('No se ha guardado: ', 'Not saved: ') + LEscritura.Texto;
      if FMarco <> nil then
        FMarco.Decir(LEscritura.Texto)
      else
        MessageDlg(LEscritura.Texto, mtWarning, [mbOK], 0);
    end;
  if FCliente.TomarPedido(LRuta, LLinea) then
  begin
    AbrirArchivo(LRuta, LLinea);
    if IsIconic(Application.MainFormHandle) then
      ShowWindow(Application.MainFormHandle, SW_RESTORE);
    // Windows puede negarse a cambiar de ventana: entonces solo parpadea en la barra de tareas.
    SetForegroundWindow(Application.MainFormHandle);
  end;
end;

procedure TExtensionMiGuguel.Actualizar(Sender: TObject);
begin
  if (FPeticion.Vista in [viUnidad, viCambios]) and (FPeticion.Ruta = '') then
    FArchivo := ''
  else
    Pedir(FPeticion);
end;

procedure TExtensionMiGuguel.AbrirPagina(const AUrl: string);
begin
  if TLectorIde.UrlValida(AUrl) then
    ShellExecute(0, 'open', PChar(FAjustes.Direccion + AUrl), nil, nil, SW_SHOWNORMAL);
end;

procedure TExtensionMiGuguel.AbrirArchivo(const ARuta: string; ALinea: Integer);
var
  LModulo: IOTAModule;
  LEditor: IOTASourceEditor;
  LVista: IOTAEditView;
  I: Integer;
begin
  if not TLectorIde.RutaValida(ARuta) or not FileExists(ARuta) then
    Exit;
  if not (BorlandIDEServices as IOTAActionServices).OpenFile(ARuta) then
    Exit;
  LModulo := (BorlandIDEServices as IOTAModuleServices).FindModule(ARuta);
  if LModulo = nil then
    Exit;
  for I := 0 to LModulo.ModuleFileCount - 1 do
    if Supports(LModulo.ModuleFileEditors[I], IOTASourceEditor, LEditor) and SameText(LEditor.FileName, ARuta) then
    begin
      LEditor.Show;
      if (ALinea > 0) and (LEditor.EditViewCount > 0) then
      begin
        LVista := LEditor.EditViews[0];
        LVista.Position.GotoLine(ALinea);
        LVista.Center(ALinea, 1);
        LVista.Paint;
      end;
      Exit;
    end;
end;

procedure TExtensionMiGuguel.Ensenar;
var
  LFormulario: TCustomForm;
begin
  if FMarco = nil then
    LFormulario := (BorlandIDEServices as INTAServices).CreateDockableForm(FVentana)
  else
    LFormulario := GetParentForm(FMarco, False);
  if LFormulario is TDockableForm then
    TDockableForm(LFormulario).ForceShow
  else if LFormulario <> nil then
    LFormulario.Show;
end;

procedure TExtensionMiGuguel.MenuVentana(Sender: TObject);
begin
  Ensenar;
  if FMarco <> nil then
    PedirVista(viUnidad);
end;

procedure TExtensionMiGuguel.MenuCambios(Sender: TObject);
begin
  Ensenar;
  if FMarco <> nil then
    PedirVista(viCambios);
end;

procedure TExtensionMiGuguel.MenuUsos(Sender: TObject);
begin
  Usos;
end;

procedure TExtensionMiGuguel.MenuBuscar(Sender: TObject);
begin
  Buscar;
end;

procedure TExtensionMiGuguel.MenuHoy(Sender: TObject);
begin
  Ensenar;
  if FMarco <> nil then
    PedirVista(viHoy);
end;

procedure TExtensionMiGuguel.MenuNota(Sender: TObject);
begin
  Apuntar('nota');
end;

procedure TExtensionMiGuguel.MenuDecision(Sender: TObject);
begin
  Apuntar('decision');
end;

procedure TExtensionMiGuguel.MenuVerUnidad(Sender: TObject);
var
  LArchivo: string;
begin
  LArchivo := ArchivoDelEditor;
  if LArchivo <> '' then
    // MiGuguel busca el archivo y lleva a su página: no hace falta tener la ventana abierta.
    AbrirPagina(TLectorIde.UrlDeVer(LArchivo));
end;

procedure TExtensionMiGuguel.MenuDireccion(Sender: TObject);
var
  LTexto, LLimpia: string;
begin
  LTexto := FAjustes.Direccion;
  if not InputQuery('MiGuguel', T('Dirección (en este ordenador):', 'Address (on this computer):'), LTexto) then
    Exit;
  if not TLectorIde.DireccionValida(LTexto, LLimpia) then
  begin
    MessageDlg(T('Tiene que ser como http://127.0.0.1:8080: MiGuguel solo atiende a este ordenador.',
      'It must look like http://127.0.0.1:8080: MiGuguel only serves this computer.'), mtWarning, [mbOK], 0);
    Exit;
  end;
  FAjustes.Direccion := LLimpia;
  FAjustes.GuardarDireccion;
  FCliente.Configurar(FAjustes.Direccion, FAjustes.Token);
  if FMarco <> nil then
    Actualizar(nil);
end;

procedure TExtensionMiGuguel.AplicarFunciones;
var
  LEditor: INTACodeEditorServices;
  I: Integer;
begin
  if FMenu <> nil then
    for I := 0 to FMenu.Count - 1 do
      if FMenu.Items[I].Tag >= 0 then
        FMenu.Items[I].Visible := TFuncionIde(FMenu.Items[I].Tag) in FAjustes.Funciones;
  if FMarco <> nil then
  begin
    FMarco.Funciones := FAjustes.Funciones;
    if FAvisado <> '' then
    begin
      FMarco.QuitarAviso;
      FAvisado := '';
    end;
  end;
  if not (fuConflictos in FAjustes.Funciones) then
  begin
    FConflictos.Clear;
    FFechas.Clear;
  end;
  if not (fuMarcas in FAjustes.Funciones) then
    QuitarMarcas
  else if (FIndicePintor < 0) and Supports(BorlandIDEServices, INTACodeEditorServices, LEditor) then
  begin
    FPintor := TPintorMiGuguel.Create(Self);
    FIndicePintor := LEditor.AddEditorEventsNotifier(FPintor);
  end;
end;

procedure TExtensionMiGuguel.QuitarMarcas;
var
  LEditor: INTACodeEditorServices;
begin
  FMarcas.Vaciar;
  FMarcasDe := '';
  if (FIndicePintor >= 0) and Supports(BorlandIDEServices, INTACodeEditorServices, LEditor) then
  begin
    LEditor.RemoveEditorEventsNotifier(FIndicePintor);
    LEditor.InvalidateTopEditor;
  end;
  FIndicePintor := -1;
  FPintor := nil;
end;

procedure TExtensionMiGuguel.SeguirMarcas;
const
  // Un commit o un agente cambian las marcas sin tocar el archivo: se vuelve a preguntar cada tanto, en latidos.
  CadaLatidos = 30;
var
  LVista: IOTAEditView;
  LArchivo: string;
  LFecha: TDateTime;
  LMovidas: Integer;
begin
  if FIndicePintor < 0 then
    Exit;
  LVista := VistaDelEditor;
  if (LVista = nil) or (LVista.Buffer = nil) then
    Exit;
  LArchivo := LVista.Buffer.FileName;
  if not TLectorIde.RutaValida(LArchivo) or not FileAge(LArchivo, LFecha) then
    Exit;
  if not SameText(LArchivo, FMarcasDe) then
  begin
    FMarcas.Vaciar;
    FMarcasDe := LArchivo;
    FMarcasFecha := 0;
    FLineasGuardadas := LVista.Buffer.GetLinesInBuffer;
  end;
  if not LVista.Buffer.IsModified then
    FLineasGuardadas := LVista.Buffer.GetLinesInBuffer;
  LMovidas := LVista.Buffer.GetLinesInBuffer - FLineasGuardadas;
  if LMovidas <> FMovidas then
  begin
    FMovidas := LMovidas;
    (BorlandIDEServices as INTACodeEditorServices).InvalidateTopEditor;
  end;
  if (LFecha = FMarcasFecha) and (FTiempo - FMarcasTiempo < CadaLatidos) then
    Exit;
  FMarcasFecha := LFecha;
  FMarcasTiempo := FTiempo;
  FCliente.PedirMarcas(LArchivo);
end;

procedure TExtensionMiGuguel.PedirFuncion(AFuncion: TFuncionIde);
begin
  if not (AFuncion in FAjustes.Funciones) then
    Exit;
  case AFuncion of
    fuPorQue: PedirDeLinea(viPorQue);
    fuLlamadas: PedirDeLinea(viLlamadas);
    fuExplicar: PedirDeLinea(viExplicar);
    fuRevision: PedirDelArchivo(viRevision);
    fuPruebas: PedirDelArchivo(viPruebas);
    fuEjemplos: Ejemplos;
    fuError: ExplicarError;
    fuPlantillas: Plantillas;
    fuEncargar: Encargar;
  end;
end;

procedure TExtensionMiGuguel.PedirDeLinea(AVista: TVistaIde);
var
  LLinea: TLineaCursor;
  LHay: Boolean;
begin
  // Antes de enseñar la ventana, que se lleva el foco.
  LHay := LeerCursor(LLinea);
  Ensenar;
  if FMarco = nil then
    Exit;
  if LHay then
    Pedir(TPeticionIde.Nueva(AVista, ArchivoDelEditor, Copy(LLinea.Texto, 1, 500), LLinea.Numero))
  else
    FMarco.Avisar('MiGuguel', T('Abre una unidad en el editor.', 'Open a unit in the editor.'));
end;

procedure TExtensionMiGuguel.PedirDelArchivo(AVista: TVistaIde);
begin
  Ensenar;
  if FMarco <> nil then
    PedirVista(AVista);
end;

procedure TExtensionMiGuguel.Ejemplos;
var
  LNombre: string;
begin
  LNombre := Trim(Seleccion);
  if (LNombre = '') or (Length(LNombre) > 200) or LNombre.Contains(#10) then
    LNombre := NombreBajoElCursor;
  Ensenar;
  if FMarco <> nil then
    Pedir(TPeticionIde.Nueva(viEjemplos, ArchivoDelEditor, LNombre));
end;

procedure TExtensionMiGuguel.ExplicarError;
var
  LTexto: string;
begin
  LTexto := '';
  try
    if Clipboard.HasFormat(CF_UNICODETEXT) or Clipboard.HasFormat(CF_TEXT) then
      LTexto := TLectorIde.ErrorDe(Clipboard.AsText);
  except
    // Otro programa lo tiene abierto: se escribe a mano.
    on Exception do
      LTexto := '';
  end;
  if not InputQuery('MiGuguel', T('El mensaje del compilador (cópialo de la ventana Messages):',
    'The compiler message (copy it from the Messages window):'), LTexto) or (Trim(LTexto) = '') then
    Exit;
  Ensenar;
  if FMarco <> nil then
    Pedir(TPeticionIde.Nueva(viError, '', Trim(LTexto)));
end;

procedure TExtensionMiGuguel.InsertarTexto(const ATexto: string);
var
  LVista: IOTAEditView;
  LLinea: TLineaCursor;
  LEscritor: IOTAEditWriter;
  LDelante, LTexto: string;
  LSitio: TOTAEditPos;
  LCursor: TOTACharPos;
begin
  LVista := VistaDelEditor;
  if (LVista = nil) or (LVista.Buffer = nil) or not LeerCursor(LLinea) then
    Exit;
  if LVista.Buffer.IsReadOnly then
  begin
    MessageDlg(T('Este archivo es de solo lectura.', 'This file is read-only.'), mtWarning, [mbOK], 0);
    Exit;
  end;
  LDelante := TEncoding.UTF8.GetString(LLinea.Bytes, 0, LLinea.Byte) + StringOfChar(' ', LLinea.Faltan);
  LTexto := StringOfChar(' ', LLinea.Faltan) + TPlantillasIde.ParaInsertar(ATexto, LDelante);
  LSitio := LVista.CursorPos;
  LVista.ConvertPos(True, LSitio, LCursor);
  // De una vez: con deshacer se quita entero, y el editor no añade su propia sangría.
  LEscritor := LVista.Buffer.CreateUndoableWriter;
  LEscritor.CopyTo(LVista.CharPosToPos(LCursor));
  LEscritor.Insert(PAnsiChar(UTF8Encode(LTexto)));
  LEscritor := nil;
  LVista.Paint;
end;

procedure TExtensionMiGuguel.Plantillas;
var
  LElegida: TPlantillaIde;
  LSeleccion, LNombre: string;
begin
  LSeleccion := Seleccion;
  case PedirPlantilla(TPlantillasIde.Listar(TPlantillasIde.Carpeta), Trim(LSeleccion) <> '', LElegida, Tematizar) of
    qpInsertar:
      InsertarTexto(LElegida.Texto);
    qpCarpeta:
      begin
        ForceDirectories(TPlantillasIde.Carpeta);
        ShellExecute(0, 'open', PChar(TPlantillasIde.Carpeta), nil, nil, SW_SHOWNORMAL);
      end;
    qpGuardar:
      begin
        LNombre := '';
        if not InputQuery('MiGuguel', T('Nombre de la plantilla:', 'Template name:'), LNombre) then
          Exit;
        if not TPlantillasIde.NombreValido(LNombre) then
          MessageDlg(T('Ese nombre no vale para un archivo.', 'That name is not valid for a file.'), mtWarning, [mbOK], 0)
        else if not FileExists(IncludeTrailingPathDelimiter(TPlantillasIde.Carpeta) + Trim(LNombre) + '.pas') or
          (MessageDlg(T('Ya tienes una con ese nombre. ¿La cambias por esta?', 'You already have one with that name. Replace it?'),
          mtConfirmation, [mbYes, mbNo], 0) = mrYes) then
          TPlantillasIde.Guardar(TPlantillasIde.Carpeta, LNombre, TPlantillasIde.SinSangria(LSeleccion));
      end;
  end;
end;

procedure TExtensionMiGuguel.Encargar;
var
  LVista: IOTAEditView;
  LLinea: TLineaCursor;
  LCodigo, LAviso: string;
  LDesde, LHasta: Integer;
begin
  LVista := VistaDelEditor;
  if (LVista = nil) or (LVista.Buffer = nil) or not LeerCursor(LLinea) then
    Exit;
  LCodigo := Seleccion;
  LDesde := LLinea.Numero;
  LHasta := LDesde;
  if Trim(LCodigo) = '' then
    LCodigo := LLinea.Texto
  else
  begin
    LDesde := LVista.Block.StartingRow;
    LHasta := LVista.Block.EndingRow;
    // Seleccionada hasta el principio de la siguiente, esa no cuenta.
    if (LVista.Block.EndingColumn <= 1) and (LHasta > LDesde) then
      Dec(LHasta);
  end;
  LAviso := '';
  if LVista.Buffer.IsModified then
    LAviso := T('(El archivo tiene cambios sin guardar en Delphi: las líneas pueden no coincidir.)',
      '(The file has unsaved changes in Delphi: line numbers may not match.)');
  if not PedirTexto(T('¿Qué quieres que haga?', 'What should it do?'), FEncargo, Tematizar, T('Copiar', 'Copy')) then
    Exit;
  Clipboard.AsText := TLectorIde.EncargoDe(FEncargo, LVista.Buffer.FileName, LDesde, LHasta, LCodigo, LAviso);
  FEncargo := '';
  if FMarco <> nil then
    FMarco.Decir(T('Copiado: pégalo en Claude o en Codex.', 'Copied: paste it in Claude or Codex.'));
end;

procedure TExtensionMiGuguel.MenuFuncion(Sender: TObject);
begin
  PedirFuncion(TFuncionIde((Sender as TMenuItem).Tag));
end;

procedure TExtensionMiGuguel.MenuFunciones(Sender: TObject);
begin
  if not PedirFunciones(FAjustes.Funciones, Tematizar) then
    Exit;
  FAjustes.GuardarFunciones;
  AplicarFunciones;
end;

procedure Register;
begin
  if (BorlandIDEServices <> nil) and (GExtension = nil) then
    GExtension := TExtensionMiGuguel.Create;
end;

initialization

finalization
  // Free y después nil: mientras se destruye, el menú y el marco todavía preguntan por ella.
  GExtension.Free;
  GExtension := nil;

end.
