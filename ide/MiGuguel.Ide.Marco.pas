// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Ide.Marco;

// Lo que se ve en la ventana acoplable. No conoce el IDE: avisa con eventos, y así se puede probar suelto.

interface

uses
  System.Classes,
  System.SysUtils,
  Vcl.ComCtrls,
  Vcl.Controls,
  Vcl.ExtCtrls,
  Vcl.Forms,
  Vcl.Menus,
  Vcl.StdCtrls,
  MiGuguel.Ide.Datos,
  MiGuguel.Ide.Plantillas;

type
  TPedirVista = procedure(AVista: TVistaIde) of object;
  /// <summary>ATipo: nota o decision, como lo espera MiGuguel.</summary>
  TApuntar = procedure(const ATipo: string) of object;
  TMarcarHallazgo = procedure(AId: Integer; const AEstado: string) of object;
  TPedirFuncion = procedure(AFuncion: TFuncionIde) of object;
  TAbrirPagina = procedure(const AUrl: string) of object;
  TAbrirArchivo = procedure(const ARuta: string; ALinea: Integer) of object;

  TMarcoMiGuguel = class(TFrame)
  private
    FCabecera: TPanel;
    FTitulo: TLabel;
    FBotones: TFlowPanel;
    FVer: TButton;
    FEstado: TLabel;
    // El aviso de que alguien ha cambiado el archivo.
    FTextoAviso: TLabel;
    FBotonesAviso: TFlowPanel;
    FVerAviso: TButton;
    FUrlAviso: string;
    FArbol: TTreeView;
    // Un texto largo, en lugar del árbol.
    FCuerpo: TMemo;
    FMas: TButton;
    FMenuMas: TPopupMenu;
    FFunciones: TFuncionesIde;
    FMenu: TPopupMenu;
    FFicha: TFichaIde;
    FAlAbrirPagina: TAbrirPagina;
    FAlAbrirArchivo: TAbrirArchivo;
    FAlActualizar: TNotifyEvent;
    FAlPedir: TPedirVista;
    FAlApuntar: TApuntar;
    FAlMarcar: TMarcarHallazgo;
    FAlVisto: TNotifyEvent;
    FAlFuncion: TPedirFuncion;
    FAlDestruir: TNotifyEvent;
    procedure VerPulsado(Sender: TObject);
    procedure ActualizarPulsado(Sender: TObject);
    procedure VistaPulsada(Sender: TObject);
    procedure ApuntarPulsado(Sender: TObject);
    procedure VerAvisoPulsado(Sender: TObject);
    procedure VistoPulsado(Sender: TObject);
    procedure MenuAbierto(Sender: TObject);
    procedure MarcarPulsado(Sender: TObject);
    procedure CopiarPulsado(Sender: TObject);
    procedure MasPulsado(Sender: TObject);
    procedure FuncionPulsada(Sender: TObject);
    procedure CasillaCambiada(Sender: TCustomTreeView; ANodo: TTreeNode; AEstado: TNodeCheckState);
    procedure ContarRevisados;
    procedure PonerFunciones(const AFunciones: TFuncionesIde);
    procedure EnsenarCuerpo(const ATexto: string);
    procedure ArbolRaton(Sender: TObject; AButton: TMouseButton; AShift: TShiftState; X, Y: Integer);
    function Elegido(out AElemento: TElementoIde): Boolean;
    procedure ArbolDobleClic(Sender: TObject);
    procedure ArbolTecla(Sender: TObject; var AKey: Char);
    procedure AbrirElegido;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Mostrar(const AFicha: TFichaIde);
    /// <summary>Vacía el árbol y dice por qué.</summary>
    procedure Avisar(const ATitulo, ATexto: string);
    /// <summary>Un texto debajo del título, sin quitar lo que hay.</summary>
    procedure Decir(const ATexto: string);
    /// <summary>El aviso de arriba, que se queda hasta que la persona pulsa «Visto». AUrl: su encargo, o vacía.</summary>
    procedure MostrarAviso(const ATexto, AUrl: string);
    procedure QuitarAviso;
    /// <summary>Lo que hay en la ventana.</summary>
    property Ficha: TFichaIde read FFicha;
    /// <summary>Las que están activadas: solo esas salen en «Más…».</summary>
    property Funciones: TFuncionesIde read FFunciones write PonerFunciones;
    property AlFuncion: TPedirFuncion read FAlFuncion write FAlFuncion;
    property AlPedir: TPedirVista read FAlPedir write FAlPedir;
    property AlApuntar: TApuntar read FAlApuntar write FAlApuntar;
    property AlMarcar: TMarcarHallazgo read FAlMarcar write FAlMarcar;
    property AlVisto: TNotifyEvent read FAlVisto write FAlVisto;
    property AlAbrirPagina: TAbrirPagina read FAlAbrirPagina write FAlAbrirPagina;
    property AlAbrirArchivo: TAbrirArchivo read FAlAbrirArchivo write FAlAbrirArchivo;
    property AlActualizar: TNotifyEvent read FAlActualizar write FAlActualizar;
    property AlDestruir: TNotifyEvent read FAlDestruir write FAlDestruir;
  end;

/// <summary>
/// Pide un texto de varias líneas. False si se cancela o queda vacío. APreparar recibe el formulario antes de enseñarlo (el tema).
/// </summary>
function PedirTexto(const ATitulo: string; var ATexto: string; const APreparar: TProc<TForm>; const AAceptar: string = ''): Boolean;

/// <summary>Las casillas de «Funciones…». False si se cancela.</summary>
function PedirFunciones(var AFunciones: TFuncionesIde; const APreparar: TProc<TForm>): Boolean;

type
  /// <summary>Lo que se eligió en la ventana de plantillas.</summary>
  TQuePlantilla = (qpNada, qpInsertar, qpGuardar, qpCarpeta);

/// <summary>Enseña las plantillas. AConSeleccion: hay código seleccionado que se puede guardar como una.</summary>
function PedirPlantilla(const APlantillas: TArray<TPlantillaIde>; AConSeleccion: Boolean; out AElegida: TPlantillaIde;
  const APreparar: TProc<TForm>): TQuePlantilla;

implementation

{$R *.dfm}

uses
  System.Types,
  System.UITypes,
  Vcl.Clipbrd,
  Vcl.Graphics,
  MiGuguel.Ide.Ajustes;

/// <summary>Una ventana vacía con su pie para los botones.</summary>
function Dialogo(const ATitulo: string; AAncho, AAlto: Integer; out APie: TPanel): TForm;
begin
  Result := TForm.CreateNew(nil);
  Result.Caption := ATitulo;
  Result.BorderIcons := [biSystemMenu];
  Result.Position := poMainFormCenter;
  Result.ClientWidth := AAncho;
  Result.ClientHeight := AAlto;
  APie := TPanel.Create(Result);
  APie.BevelOuter := bvNone;
  APie.Height := 36;
  APie.Align := alBottom;
  APie.Parent := Result;
end;

/// <summary>De derecha a izquierda, según se añaden.</summary>
function BotonDePie(APie: TPanel; const ATitulo: string; AResultado: TModalResult; AAncho: Integer = 100): TButton;
begin
  Result := TButton.Create(APie.Owner);
  Result.Caption := ATitulo;
  Result.ModalResult := AResultado;
  Result.Cancel := AResultado = mrCancel;
  Result.Width := AAncho;
  Result.AlignWithMargins := True;
  Result.Align := alRight;
  Result.Left := -1;
  Result.Parent := APie;
end;

function PedirFunciones(var AFunciones: TFuncionesIde; const APreparar: TProc<TForm>): Boolean;
const
  Alto = 42;
var
  LFormulario: TForm;
  LPie: TPanel;
  LCasillas: array[TFuncionIde] of TCheckBox;
  LTexto: TLabel;
  LFuncion: TFuncionIde;
begin
  LFormulario := Dialogo(T('Funciones de MiGuguel', 'MiGuguel features'), 560, 46 + Alto * (Ord(High(TFuncionIde)) + 1), LPie);
  try
    LFormulario.BorderStyle := bsDialog;
    BotonDePie(LPie, T('Cancelar', 'Cancel'), mrCancel);
    BotonDePie(LPie, T('Guardar', 'Save'), mrOk).Default := True;
    for LFuncion := Low(TFuncionIde) to High(TFuncionIde) do
    begin
      LCasillas[LFuncion] := TCheckBox.Create(LFormulario);
      LCasillas[LFuncion].SetBounds(12, 8 + Alto * Ord(LFuncion), 536, 18);
      LCasillas[LFuncion].Caption := TAjustesIde.NombreDe(LFuncion);
      LCasillas[LFuncion].Checked := LFuncion in AFunciones;
      LCasillas[LFuncion].Parent := LFormulario;
      LTexto := TLabel.Create(LFormulario);
      LTexto.SetBounds(30, 27 + Alto * Ord(LFuncion), 518, 16);
      LTexto.Caption := TAjustesIde.ExplicacionDe(LFuncion);
      LTexto.Parent := LFormulario;
    end;
    LFormulario.ActiveControl := LCasillas[Low(TFuncionIde)];
    if Assigned(APreparar) then
      APreparar(LFormulario);
    Result := LFormulario.ShowModal = mrOk;
    if Result then
      for LFuncion := Low(TFuncionIde) to High(TFuncionIde) do
        if LCasillas[LFuncion].Checked then
          Include(AFunciones, LFuncion)
        else
          Exclude(AFunciones, LFuncion);
  finally
    LFormulario.Free;
  end;
end;

type
  /// <summary>La lista de plantillas y su vista previa.</summary>
  TVentanaPlantillas = class(TComponent)
  public
    Plantillas: TArray<TPlantillaIde>;
    Lista: TListBox;
    Previa: TMemo;
    Insertar: TButton;
    procedure Elegida(Sender: TObject);
    procedure DobleClic(Sender: TObject);
  end;

procedure TVentanaPlantillas.Elegida(Sender: TObject);
begin
  Insertar.Enabled := Lista.ItemIndex >= 0;
  if Insertar.Enabled then
    Previa.Text := Plantillas[Lista.ItemIndex].Texto;
end;

procedure TVentanaPlantillas.DobleClic(Sender: TObject);
begin
  if Lista.ItemIndex >= 0 then
    GetParentForm(Lista).ModalResult := mrOk;
end;

function PedirPlantilla(const APlantillas: TArray<TPlantillaIde>; AConSeleccion: Boolean; out AElegida: TPlantillaIde;
  const APreparar: TProc<TForm>): TQuePlantilla;
var
  LFormulario: TForm;
  LPie: TPanel;
  LVentana: TVentanaPlantillas;
  LUna: TPlantillaIde;
begin
  AElegida := Default(TPlantillaIde);
  LFormulario := Dialogo(T('Plantillas de código', 'Code templates'), 760, 420, LPie);
  try
    LVentana := TVentanaPlantillas.Create(LFormulario);
    LVentana.Plantillas := APlantillas;
    BotonDePie(LPie, T('Cancelar', 'Cancel'), mrCancel);
    LVentana.Insertar := BotonDePie(LPie, T('Insertar en el cursor', 'Insert at the cursor'), mrOk, 140);
    LVentana.Insertar.Default := True;
    BotonDePie(LPie, T('Guardar lo seleccionado…', 'Save the selection…'), mrYes, 160).Enabled := AConSeleccion;
    BotonDePie(LPie, T('Abrir la carpeta', 'Open the folder'), mrIgnore, 120);
    LVentana.Lista := TListBox.Create(LFormulario);
    LVentana.Lista.AlignWithMargins := True;
    LVentana.Lista.Align := alLeft;
    LVentana.Lista.Width := 270;
    LVentana.Lista.Parent := LFormulario;
    LVentana.Previa := TMemo.Create(LFormulario);
    LVentana.Previa.AlignWithMargins := True;
    LVentana.Previa.Align := alClient;
    LVentana.Previa.ReadOnly := True;
    LVentana.Previa.WordWrap := False;
    LVentana.Previa.ScrollBars := ssBoth;
    LVentana.Previa.Parent := LFormulario;
    for LUna in APlantillas do
      if LUna.Propia then
        LVentana.Lista.Items.Add(LUna.Nombre + T(' (tuya)', ' (yours)'))
      else
        LVentana.Lista.Items.Add(LUna.Nombre);
    LVentana.Lista.OnClick := LVentana.Elegida;
    LVentana.Lista.OnDblClick := LVentana.DobleClic;
    if LVentana.Lista.Items.Count > 0 then
      LVentana.Lista.ItemIndex := 0;
    LVentana.Elegida(nil);
    LFormulario.ActiveControl := LVentana.Lista;
    if Assigned(APreparar) then
      APreparar(LFormulario);
    LVentana.Previa.Font.Name := 'Consolas';
    case LFormulario.ShowModal of
      mrOk:
        begin
          Result := qpInsertar;
          AElegida := APlantillas[LVentana.Lista.ItemIndex];
        end;
      mrYes: Result := qpGuardar;
      mrIgnore: Result := qpCarpeta;
    else
      Result := qpNada;
    end;
  finally
    LFormulario.Free;
  end;
end;

function PedirTexto(const ATitulo: string; var ATexto: string; const APreparar: TProc<TForm>; const AAceptar: string): Boolean;
var
  LFormulario: TForm;
  LMemo: TMemo;
  LPie: TPanel;
begin
  LFormulario := Dialogo(ATitulo, 480, 220, LPie);
  try
    BotonDePie(LPie, T('Cancelar', 'Cancel'), mrCancel);
    if AAceptar = '' then
      BotonDePie(LPie, T('Guardar', 'Save'), mrOk)
    else
      BotonDePie(LPie, AAceptar, mrOk);
    LMemo := TMemo.Create(LFormulario);
    LMemo.AlignWithMargins := True;
    LMemo.Align := alClient;
    LMemo.ScrollBars := ssVertical;
    LMemo.Parent := LFormulario;
    LMemo.Text := ATexto;
    LFormulario.ActiveControl := LMemo;
    if Assigned(APreparar) then
      APreparar(LFormulario);
    Result := (LFormulario.ShowModal = mrOk) and (Trim(LMemo.Text) <> '');
    if Result then
      ATexto := Trim(LMemo.Text);
  finally
    LFormulario.Free;
  end;
end;

constructor TMarcoMiGuguel.Create(AOwner: TComponent);

  function Fila: TFlowPanel;
  begin
    Result := TFlowPanel.Create(Self);
    Result.BevelOuter := bvNone;
    Result.Align := alTop;
    Result.Top := 10000;
    Result.Parent := FCabecera;
    Result.AutoSize := True;
  end;

  function Boton(APadre: TFlowPanel; const ATexto: string; APulsar: TNotifyEvent; AAncho: Integer; AEtiqueta: Integer = 0): TButton;
  begin
    Result := TButton.Create(Self);
    Result.Caption := ATexto;
    Result.Width := AAncho;
    Result.AlignWithMargins := True;
    Result.Margins.SetBounds(1, 1, 1, 1);
    Result.Tag := AEtiqueta;
    Result.OnClick := APulsar;
    Result.Parent := APadre;
  end;

  procedure CrearMas;
  var
    LFuncion: TFuncionIde;
    LOpcion: TMenuItem;
  begin
    FMenuMas := TPopupMenu.Create(Self);
    // Los avisos no se piden: salen solos.
    for LFuncion := fuPorQue to fuExplicar do
    begin
      LOpcion := TMenuItem.Create(FMenuMas);
      LOpcion.Caption := TAjustesIde.NombreDe(LFuncion);
      LOpcion.Tag := Ord(LFuncion);
      LOpcion.OnClick := FuncionPulsada;
      FMenuMas.Items.Add(LOpcion);
    end;
  end;

  procedure Opcion(const ATexto: string; APulsar: TNotifyEvent; AEtiqueta: Integer);
  var
    LOpcion: TMenuItem;
  begin
    LOpcion := TMenuItem.Create(FMenu);
    LOpcion.Caption := ATexto;
    LOpcion.OnClick := APulsar;
    LOpcion.Tag := AEtiqueta;
    FMenu.Items.Add(LOpcion);
  end;

  function Texto: TLabel;
  begin
    Result := TLabel.Create(Self);
    Result.Align := alTop;
    Result.AlignWithMargins := True;
    Result.WordWrap := True;
    // Con «&» en un nombre de archivo o en un texto no debe salir subrayado.
    Result.ShowAccelChar := False;
    // alTop ordena por Top: así cada uno queda debajo del anterior.
    Result.Top := 10000;
    Result.Parent := FCabecera;
  end;

begin
  inherited Create(AOwner);
  FCabecera := TPanel.Create(Self);
  FCabecera.BevelOuter := bvNone;
  FCabecera.Align := alTop;
  FCabecera.AutoSize := True;
  FCabecera.Parent := Self;
  FBotones := Fila;
  Boton(FBotones, T('Unidad', 'Unit'), VistaPulsada, 56, Ord(viUnidad));
  Boton(FBotones, T('Cambios', 'Changes'), VistaPulsada, 56, Ord(viCambios));
  Boton(FBotones, T('Usos', 'Usages'), VistaPulsada, 56, Ord(viUsos));
  Boton(FBotones, T('Buscar…', 'Search…'), VistaPulsada, 56, Ord(viBuscar));
  Boton(FBotones, T('Hoy', 'Today'), VistaPulsada, 56, Ord(viHoy));
  FMas := Boton(FBotones, T('Más…', 'More…'), MasPulsado, 56);
  CrearMas;
  FTextoAviso := Texto;
  FTextoAviso.Font.Style := [fsBold];
  FBotonesAviso := Fila;
  Boton(FBotonesAviso, T('Ver cambios', 'View changes'), VistaPulsada, 100, Ord(viCambios));
  FVerAviso := Boton(FBotonesAviso, T('Ver encargo', 'View request'), VerAvisoPulsado, 100);
  Boton(FBotonesAviso, T('Visto', 'Dismiss'), VistoPulsado, 70);
  FTitulo := Texto;
  FTitulo.Font.Style := [fsBold];
  FEstado := Texto;
  FBotones := Fila;
  FVer := Boton(FBotones, T('Ver en MiGuguel', 'View in MiGuguel'), VerPulsado, 104);
  Boton(FBotones, T('Actualizar', 'Refresh'), ActualizarPulsado, 66);
  Boton(FBotones, T('Nota…', 'Note…'), ApuntarPulsado, 50, 0);
  Boton(FBotones, T('Decisión…', 'Decision…'), ApuntarPulsado, 64, 1);
  FMenu := TPopupMenu.Create(Self);
  FMenu.OnPopup := MenuAbierto;
  Opcion(T('Abrir', 'Open'), ArbolDobleClic, 0);
  Opcion(T('Copiar', 'Copy'), CopiarPulsado, 0);
  Opcion('-', nil, 1);
  Opcion(T('Confirmar el hallazgo', 'Confirm the finding'), MarcarPulsado, 1);
  Opcion(T('Es un falso positivo', 'It is a false positive'), MarcarPulsado, 2);
  Opcion(T('Está arreglado', 'It is fixed'), MarcarPulsado, 3);
  QuitarAviso;
  FArbol := TTreeView.Create(Self);
  FArbol.Align := alClient;
  FArbol.ReadOnly := True;
  FArbol.HideSelection := False;
  FArbol.RowSelect := True;
  FArbol.ToolTips := True;
  FArbol.OnDblClick := ArbolDobleClic;
  FArbol.OnKeyPress := ArbolTecla;
  FArbol.OnMouseDown := ArbolRaton;
  FArbol.OnCheckStateChanged := CasillaCambiada;
  FArbol.PopupMenu := FMenu;
  FArbol.Parent := Self;
  FCuerpo := TMemo.Create(Self);
  FCuerpo.Align := alClient;
  FCuerpo.ReadOnly := True;
  FCuerpo.ScrollBars := ssVertical;
  FCuerpo.Visible := False;
  FCuerpo.Parent := Self;
  PonerFunciones(TAjustesIde.FuncionesDeFabrica);
  Avisar('MiGuguel', T('Abre una unidad en el editor.', 'Open a unit in the editor.'));
end;

destructor TMarcoMiGuguel.Destroy;
begin
  if Assigned(FAlDestruir) then
    FAlDestruir(Self);
  inherited;
end;

procedure TMarcoMiGuguel.Decir(const ATexto: string);
begin
  FEstado.Caption := ATexto;
  FEstado.Visible := ATexto <> '';
end;

procedure TMarcoMiGuguel.PonerFunciones(const AFunciones: TFuncionesIde);
var
  I: Integer;
  LAlguna: Boolean;
begin
  FFunciones := AFunciones;
  LAlguna := False;
  for I := 0 to FMenuMas.Items.Count - 1 do
  begin
    FMenuMas.Items[I].Visible := TFuncionIde(FMenuMas.Items[I].Tag) in AFunciones;
    LAlguna := LAlguna or FMenuMas.Items[I].Visible;
  end;
  FMas.Visible := LAlguna;
end;

procedure TMarcoMiGuguel.MasPulsado(Sender: TObject);
var
  LSitio: TPoint;
begin
  LSitio := FMas.ClientToScreen(TPoint.Create(0, FMas.Height));
  FMenuMas.Popup(LSitio.X, LSitio.Y);
end;

procedure TMarcoMiGuguel.FuncionPulsada(Sender: TObject);
begin
  if Assigned(FAlFuncion) then
    FAlFuncion(TFuncionIde((Sender as TMenuItem).Tag));
end;

procedure TMarcoMiGuguel.EnsenarCuerpo(const ATexto: string);
begin
  FCuerpo.Text := ATexto.Replace(#13#10, #10).Replace(#10, #13#10);
  FCuerpo.Visible := ATexto <> '';
  FArbol.Visible := ATexto = '';
end;

procedure TMarcoMiGuguel.CopiarPulsado(Sender: TObject);
begin
  if FArbol.Selected <> nil then
    Clipboard.AsText := FArbol.Selected.Text;
end;

procedure TMarcoMiGuguel.CasillaCambiada(Sender: TCustomTreeView; ANodo: TTreeNode; AEstado: TNodeCheckState);
begin
  // Al llenar el árbol también avisa: entonces no lo ha hecho la persona.
  if (FArbol.Tag <> 0) or (ANodo.Parent <> nil) or (ANodo.Index >= Integer(Length(FFicha.Grupos))) then
    Exit;
  TRevisadosIde.Marcar(FFicha.Grupos[ANodo.Index].Ruta, FFicha.Grupos[ANodo.Index].Huella, AEstado = ncsChecked);
  if AEstado = ncsChecked then
    ANodo.Collapse(False);
  ContarRevisados;
end;

procedure TMarcoMiGuguel.ContarRevisados;
var
  LNodo: TTreeNode;
  LTotal, LVistos: Integer;
begin
  LTotal := 0;
  LVistos := 0;
  LNodo := FArbol.Items.GetFirstNode;
  while LNodo <> nil do
  begin
    Inc(LTotal);
    if LNodo.CheckState = ncsChecked then
      Inc(LVistos);
    LNodo := LNodo.getNextSibling;
  end;
  Decir(FFicha.Subtitulo + ' · ' + Format(T('revisados: %d de %d', 'reviewed: %d of %d'), [LVistos, LTotal]));
end;

procedure TMarcoMiGuguel.Avisar(const ATitulo, ATexto: string);
begin
  FFicha := Default(TFichaIde);
  FTitulo.Caption := ATitulo;
  Decir(ATexto);
  FVer.Enabled := False;
  EnsenarCuerpo('');
  FArbol.Items.Clear;
end;

procedure TMarcoMiGuguel.Mostrar(const AFicha: TFichaIde);
var
  LGrupo: TTreeNode;
  LUno: TTreeNode;
  I, J: Integer;
  LRevisar, LVisto: Boolean;
begin
  FFicha := AFicha;
  FTitulo.Caption := AFicha.Titulo;
  FVer.Enabled := TLectorIde.UrlValida(AFicha.Url);
  Decir(AFicha.Subtitulo);
  EnsenarCuerpo(AFicha.Cuerpo);
  LRevisar := (Length(AFicha.Grupos) > 0) and (AFicha.Grupos[0].Huella <> '');
  FArbol.Items.BeginUpdate;
  FArbol.Tag := 1;
  try
    FArbol.Items.Clear;
    // Cambiarlo rehace el control: solo si hace falta.
    if FArbol.CheckBoxes <> LRevisar then
      FArbol.CheckBoxes := LRevisar;
    for I := 0 to Integer(Length(AFicha.Grupos)) - 1 do
    begin
      LGrupo := FArbol.Items.AddChild(nil, AFicha.Grupos[I].Titulo);
      LGrupo.SelectedIndex := -1;
      for J := 0 to Integer(Length(AFicha.Grupos[I].Elementos)) - 1 do
      begin
        LUno := FArbol.Items.AddChild(LGrupo, AFicha.Grupos[I].Elementos[J].Texto);
        LUno.SelectedIndex := -1;
        if LRevisar then
          LUno.CheckState := ncsNone;
      end;
      LVisto := LRevisar and TRevisadosIde.Esta(AFicha.Grupos[I].Ruta, AFicha.Grupos[I].Huella);
      if LVisto then
        LGrupo.CheckState := ncsChecked;
      LGrupo.Expanded := (I < 4) and not LVisto;
    end;
    if FArbol.Items.Count > 0 then
      FArbol.Items[0].MakeVisible;
  finally
    FArbol.Tag := 0;
    FArbol.Items.EndUpdate;
  end;
  if LRevisar then
    ContarRevisados;
end;

procedure TMarcoMiGuguel.MostrarAviso(const ATexto, AUrl: string);
begin
  FUrlAviso := AUrl;
  FVerAviso.Visible := TLectorIde.UrlValida(AUrl);
  FBotonesAviso.Visible := True;
  FTextoAviso.Visible := True;
  // Arriba del todo, el texto encima: alTop ordena por Top.
  FBotonesAviso.Top := -1;
  FTextoAviso.Top := -1000;
  // Escondido no se le ajusta el alto: el texto se pone ya visible y con su ancho, y desde vacío para que lo calcule.
  FTextoAviso.Caption := '';
  FTextoAviso.Caption := ATexto;
end;

procedure TMarcoMiGuguel.QuitarAviso;
begin
  FTextoAviso.Visible := False;
  FBotonesAviso.Visible := False;
end;

function TMarcoMiGuguel.Elegido(out AElemento: TElementoIde): Boolean;
var
  LNodo: TTreeNode;
begin
  AElemento := Default(TElementoIde);
  LNodo := FArbol.Selected;
  Result := (LNodo <> nil) and (LNodo.Parent <> nil);
  if Result then
    AElemento := FFicha.Grupos[LNodo.Parent.Index].Elementos[LNodo.Index]
  else if (LNodo <> nil) and (LNodo.Index < Integer(Length(FFicha.Grupos))) then
    // Un grupo que es un archivo: «Abrir» del menú lo abre; el doble clic lo despliega.
    AElemento.Ruta := FFicha.Grupos[LNodo.Index].Ruta;
end;

procedure TMarcoMiGuguel.ArbolRaton(Sender: TObject; AButton: TMouseButton; AShift: TShiftState; X, Y: Integer);
var
  LNodo: TTreeNode;
begin
  // El menú es de lo que hay bajo el ratón, y el botón derecho no lo elige solo.
  if AButton <> mbRight then
    Exit;
  LNodo := FArbol.GetNodeAt(X, Y);
  if LNodo <> nil then
    FArbol.Selected := LNodo;
end;

procedure TMarcoMiGuguel.MenuAbierto(Sender: TObject);
var
  LUno: TElementoIde;
  LHay: Boolean;
  I: Integer;
begin
  LHay := Elegido(LUno);
  FMenu.Items[0].Enabled := LHay or TLectorIde.RutaValida(LUno.Ruta);
  FMenu.Items[1].Enabled := FArbol.Selected <> nil;
  for I := 2 to FMenu.Items.Count - 1 do
    FMenu.Items[I].Visible := LUno.Hallazgo > 0;
end;

procedure TMarcoMiGuguel.MarcarPulsado(Sender: TObject);
const
  Estados: array[1..3] of string = ('confirmado', 'falso_positivo', 'arreglado');
var
  LUno: TElementoIde;
begin
  if Elegido(LUno) and (LUno.Hallazgo > 0) and Assigned(FAlMarcar) then
    FAlMarcar(LUno.Hallazgo, Estados[(Sender as TMenuItem).Tag]);
end;

procedure TMarcoMiGuguel.VistaPulsada(Sender: TObject);
begin
  if Assigned(FAlPedir) then
    FAlPedir(TVistaIde((Sender as TButton).Tag));
end;

procedure TMarcoMiGuguel.ApuntarPulsado(Sender: TObject);
const
  Tipos: array[0..1] of string = ('nota', 'decision');
begin
  if Assigned(FAlApuntar) then
    FAlApuntar(Tipos[(Sender as TButton).Tag]);
end;

procedure TMarcoMiGuguel.VerAvisoPulsado(Sender: TObject);
begin
  if Assigned(FAlAbrirPagina) then
    FAlAbrirPagina(FUrlAviso);
end;

procedure TMarcoMiGuguel.VistoPulsado(Sender: TObject);
begin
  QuitarAviso;
  if Assigned(FAlVisto) then
    FAlVisto(Self);
end;

procedure TMarcoMiGuguel.AbrirElegido;
var
  LUno: TElementoIde;
begin
  if not Elegido(LUno) and (LUno.Ruta = '') then
    Exit;
  if TLectorIde.RutaValida(LUno.Ruta) then
  begin
    if Assigned(FAlAbrirArchivo) then
      FAlAbrirArchivo(LUno.Ruta, LUno.Linea);
  end
  else if TLectorIde.UrlValida(LUno.Url) and Assigned(FAlAbrirPagina) then
    FAlAbrirPagina(LUno.Url);
end;

procedure TMarcoMiGuguel.ArbolDobleClic(Sender: TObject);
var
  LUno: TElementoIde;
begin
  if (Sender = FArbol) and not Elegido(LUno) then
    Exit;
  AbrirElegido;
end;

procedure TMarcoMiGuguel.ArbolTecla(Sender: TObject; var AKey: Char);
begin
  if (AKey = ' ') and FArbol.CheckBoxes then
    // El espacio ya marca la casilla: que no busque.
    AKey := #0
  else if AKey = #13 then
  begin
    AKey := #0;
    AbrirElegido;
  end;
end;

procedure TMarcoMiGuguel.VerPulsado(Sender: TObject);
begin
  if Assigned(FAlAbrirPagina) then
    FAlAbrirPagina(FFicha.Url);
end;

procedure TMarcoMiGuguel.ActualizarPulsado(Sender: TObject);
begin
  if Assigned(FAlActualizar) then
    FAlActualizar(Self);
end;

end.
