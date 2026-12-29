// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Ide.Cliente;

// Un solo hilo para hablar con MiGuguel: el IDE nunca espera a la red. No deja nada en la cola del hilo principal (TThread.Queue)
// para que el paquete se pueda descargar en cualquier momento: el hilo principal recoge los resultados con Tomar.

interface

uses
  System.Classes,
  System.SyncObjs,
  System.SysUtils,
  MiGuguel.Ide.Datos;

type
  /// <summary>
  /// esFicha: hay ficha. esError: MiGuguel respondió con un motivo (Texto): no está indexado, apagado, falta el token.
  /// esSinServidor: no responde nadie.
  /// </summary>
  TEstadoFicha = (esFicha, esError, esSinServidor);

  TResultadoFicha = record
    Peticion: TPeticionIde;
    Estado: TEstadoFicha;
    Texto: string;
    Ficha: TFichaIde;
  end;

  /// <summary>Cómo acabó algo que se mandó guardar.</summary>
  TEscrituraIde = record
    Hecho: Boolean;
    Texto: string;
  end;

  TClienteIde = class(TThread)
  private
    FAviso: TEvent;
    FCerrojo: TCriticalSection;
    FDireccion: string;
    FToken: string;
    FIdioma: string;
    FHayPeticion: Boolean;
    FPeticion: TPeticionIde;
    FRutaToque: string;
    FHayToque: Boolean;
    FToque: TToqueIde;
    FRutaMarcas: string;
    FMarcasDe: string;
    FMarcas: string;
    // Lo que hay que guardar en MiGuguel, por orden: el camino y el cuerpo, seguidos.
    FEscrituras: TArray<string>;
    FEscrito: TArray<TEscrituraIde>;
    FRecoger: Boolean;
    FHayFicha: Boolean;
    FFicha: TResultadoFicha;
    FHayPedido: Boolean;
    FPedidoRuta: string;
    FPedidoLinea: Integer;
    // Hasta cuándo no preguntar por pedidos, tras un fallo.
    FDescanso: UInt64;
    procedure Pedir(const AMetodo, ARuta, ACuerpo: string; out ACodigo: Integer; out ATexto: string);
    procedure LeerFicha(const APeticion: TPeticionIde);
    procedure LeerToque(const ARuta: string);
    procedure LeerMarcas(const ARuta: string);
    procedure Guardar(const ACamino, ACuerpo: string);
    procedure LeerPedido;
  protected
    procedure Execute; override;
    procedure TerminatedSet; override;
  public const
    DescansoMs = 10000;
  public
    constructor Create(const ADireccion, AToken, AIdioma: string);
    destructor Destroy; override;
    procedure Configurar(const ADireccion, AToken: string);
    /// <summary>Si había otra pendiente, la sustituye.</summary>
    procedure PedirFicha(const APeticion: TPeticionIde);
    /// <summary>Pregunta si un agente ha cambiado ese archivo. Un fallo no se cuenta: ya lo dirá la ficha.</summary>
    procedure PedirToque(const ARuta: string);
    /// <summary>Las marcas del margen de ese archivo. Como el toque, un fallo no se cuenta.</summary>
    procedure PedirMarcas(const ARuta: string);
    /// <summary>Guarda una nota (ATipo nota) o una decisión (decision) del archivo.</summary>
    procedure Anotar(const ARuta, ATipo, ATexto: string);
    procedure MarcarHallazgo(AId: Integer; const AEstado: string);
    /// <summary>Pregunta si MiGuguel quiere abrir algo. Tras un fallo descansa DescansoMs.</summary>
    procedure Preguntar;
    function TomarFicha(out AResultado: TResultadoFicha): Boolean;
    function TomarToque(out AToque: TToqueIde): Boolean;
    /// <summary>AJson sin leer; vacío si ese archivo no está en MiGuguel.</summary>
    function TomarMarcas(out ARuta, AJson: string): Boolean;
    function TomarEscritura(out AEscritura: TEscrituraIde): Boolean;
    function TomarPedido(out ARuta: string; out ALinea: Integer): Boolean;
  end;

implementation

uses
  System.Net.HttpClient,
  System.Net.URLClient,
  System.StrUtils,
  Winapi.Windows;

constructor TClienteIde.Create(const ADireccion, AToken, AIdioma: string);
begin
  FAviso := TEvent.Create(nil, False, False, '');
  FCerrojo := TCriticalSection.Create;
  FDireccion := ADireccion;
  FToken := AToken;
  FIdioma := AIdioma;
  inherited Create(False);
end;

destructor TClienteIde.Destroy;
begin
  // El heredado termina el hilo y lo espera: lo que usa se libera después.
  inherited;
  FCerrojo.Free;
  FAviso.Free;
end;

procedure TClienteIde.TerminatedSet;
begin
  inherited;
  FAviso.SetEvent;
end;

procedure TClienteIde.Configurar(const ADireccion, AToken: string);
begin
  FCerrojo.Enter;
  try
    FDireccion := ADireccion;
    FToken := AToken;
    FDescanso := 0;
  finally
    FCerrojo.Leave;
  end;
end;

procedure TClienteIde.PedirToque(const ARuta: string);
begin
  FCerrojo.Enter;
  try
    if GetTickCount64 < FDescanso then
      Exit;
    FRutaToque := ARuta;
  finally
    FCerrojo.Leave;
  end;
  FAviso.SetEvent;
end;

procedure TClienteIde.PedirMarcas(const ARuta: string);
begin
  FCerrojo.Enter;
  try
    if GetTickCount64 < FDescanso then
      Exit;
    FRutaMarcas := ARuta;
  finally
    FCerrojo.Leave;
  end;
  FAviso.SetEvent;
end;

function TClienteIde.TomarMarcas(out ARuta, AJson: string): Boolean;
begin
  FCerrojo.Enter;
  try
    Result := FMarcasDe <> '';
    ARuta := FMarcasDe;
    AJson := FMarcas;
    FMarcasDe := '';
  finally
    FCerrojo.Leave;
  end;
end;

procedure TClienteIde.Guardar(const ACamino, ACuerpo: string);
begin
  FCerrojo.Enter;
  try
    FEscrituras := FEscrituras + [ACamino, ACuerpo];
  finally
    FCerrojo.Leave;
  end;
  FAviso.SetEvent;
end;

procedure TClienteIde.Anotar(const ARuta, ATipo, ATexto: string);
begin
  Guardar('/ide/nota', 'ruta=' + TLectorIde.Codificar(ARuta) + '&tipo=' + ATipo + '&texto=' + TLectorIde.Codificar(ATexto));
end;

procedure TClienteIde.MarcarHallazgo(AId: Integer; const AEstado: string);
begin
  Guardar('/ide/hallazgo', 'id=' + IntToStr(AId) + '&estado=' + AEstado);
end;

function TClienteIde.TomarToque(out AToque: TToqueIde): Boolean;
begin
  FCerrojo.Enter;
  try
    Result := FHayToque;
    AToque := FToque;
    FHayToque := False;
  finally
    FCerrojo.Leave;
  end;
end;

function TClienteIde.TomarEscritura(out AEscritura: TEscrituraIde): Boolean;
begin
  AEscritura := Default(TEscrituraIde);
  FCerrojo.Enter;
  try
    Result := Length(FEscrito) > 0;
    if Result then
    begin
      AEscritura := FEscrito[0];
      Delete(FEscrito, 0, 1);
    end;
  finally
    FCerrojo.Leave;
  end;
end;

procedure TClienteIde.PedirFicha(const APeticion: TPeticionIde);
begin
  FCerrojo.Enter;
  try
    FPeticion := APeticion;
    FHayPeticion := True;
  finally
    FCerrojo.Leave;
  end;
  FAviso.SetEvent;
end;

procedure TClienteIde.Preguntar;
begin
  FCerrojo.Enter;
  try
    if FHayPedido or (GetTickCount64 < FDescanso) then
      Exit;
    FRecoger := True;
  finally
    FCerrojo.Leave;
  end;
  FAviso.SetEvent;
end;

function TClienteIde.TomarFicha(out AResultado: TResultadoFicha): Boolean;
begin
  FCerrojo.Enter;
  try
    Result := FHayFicha;
    if Result then
      AResultado := FFicha;
    FHayFicha := False;
  finally
    FCerrojo.Leave;
  end;
end;

function TClienteIde.TomarPedido(out ARuta: string; out ALinea: Integer): Boolean;
begin
  FCerrojo.Enter;
  try
    Result := FHayPedido;
    ARuta := FPedidoRuta;
    ALinea := FPedidoLinea;
    FHayPedido := False;
  finally
    FCerrojo.Leave;
  end;
end;

procedure TClienteIde.Pedir(const AMetodo, ARuta, ACuerpo: string; out ACodigo: Integer; out ATexto: string);
var
  LCliente: THTTPClient;
  LRespuesta: IHTTPResponse;
  LCabeceras: TNetHeaders;
  LCuerpo: TStringStream;
  LDireccion, LToken: string;
begin
  ACodigo := 0;
  ATexto := '';
  FCerrojo.Enter;
  try
    LDireccion := FDireccion;
    LToken := FToken;
  finally
    FCerrojo.Leave;
  end;
  LCuerpo := nil;
  LCliente := THTTPClient.Create;
  try
    try
      // MiGuguel está en este ordenador: sin el proxy del sistema, sin seguir a otro sitio y sin esperar mucho.
      LCliente.ProxySettings := TProxySettings.Create('http://direct:80');
      LCliente.HandleRedirects := False;
      LCliente.ConnectionTimeout := 2000;
      LCliente.SendTimeout := 2000;
      // Lo que mira todos los trabajos o el repositorio entero tarda segundos; lo que se pregunta solo, no debe estorbar.
      if MatchStr(ARuta.Split(['?'])[0], ['/ide/recoger', '/ide/toque', '/ide/marcas', '/ide/unidad']) then
        LCliente.ResponseTimeout := 8000
      else
        LCliente.ResponseTimeout := 20000;
      LCabeceras := [TNameValuePair.Create('Accept-Language', FIdioma)];
      if LToken <> '' then
        LCabeceras := LCabeceras + [TNameValuePair.Create('X-Api-Token', LToken)];
      if ACuerpo <> '' then
      begin
        LCuerpo := TStringStream.Create(ACuerpo, TEncoding.ASCII);
        LCabeceras := LCabeceras + [TNameValuePair.Create('Content-Type', 'application/x-www-form-urlencoded')];
      end;
      LRespuesta := LCliente.Execute(AMetodo, LDireccion + ARuta, LCuerpo, nil, LCabeceras) as IHTTPResponse;
      ACodigo := LRespuesta.StatusCode;
      ATexto := LRespuesta.ContentAsString(TEncoding.UTF8);
    except
      // Apagado, ocupado o una respuesta rota: para el IDE es lo mismo, no hay servidor.
      on Exception do
        ACodigo := 0;
    end;
  finally
    LCliente.Free;
    LCuerpo.Free;
  end;
end;

procedure TClienteIde.LeerFicha(const APeticion: TPeticionIde);
var
  LResultado: TResultadoFicha;
  LTexto: string;
  LCodigo: Integer;
begin
  LResultado := Default(TResultadoFicha);
  LResultado.Peticion := APeticion;
  if APeticion.Cuerpo = '' then
    Pedir('GET', APeticion.Url, '', LCodigo, LTexto)
  else
    Pedir('POST', APeticion.Url, APeticion.Cuerpo, LCodigo, LTexto);
  if LCodigo = 0 then
    LResultado.Estado := esSinServidor
  else if (LCodigo = 200) and TLectorIde.Ficha(LTexto, LResultado.Ficha) then
    LResultado.Estado := esFicha
  else
  begin
    LResultado.Estado := esError;
    LResultado.Texto := TLectorIde.Error(LTexto);
    if LResultado.Texto = '' then
      LResultado.Texto := 'HTTP ' + IntToStr(LCodigo);
  end;
  FCerrojo.Enter;
  try
    FFicha := LResultado;
    FHayFicha := True;
  finally
    FCerrojo.Leave;
  end;
end;

procedure TClienteIde.LeerToque(const ARuta: string);
var
  LToque: TToqueIde;
  LTexto: string;
  LCodigo: Integer;
begin
  Pedir('GET', '/ide/toque?ruta=' + TLectorIde.Codificar(ARuta), '', LCodigo, LTexto);
  if (LCodigo <> 200) or not TLectorIde.Toque(LTexto, LToque) then
    Exit;
  LToque.Ruta := ARuta;
  FCerrojo.Enter;
  try
    FToque := LToque;
    FHayToque := True;
  finally
    FCerrojo.Leave;
  end;
end;

procedure TClienteIde.LeerMarcas(const ARuta: string);
var
  LTexto: string;
  LCodigo: Integer;
begin
  Pedir('GET', '/ide/marcas?ruta=' + TLectorIde.Codificar(ARuta), '', LCodigo, LTexto);
  if (LCodigo <> 200) and (LCodigo <> 404) then
    Exit;
  if LCodigo = 404 then
    LTexto := '';
  FCerrojo.Enter;
  try
    FMarcasDe := ARuta;
    FMarcas := LTexto;
  finally
    FCerrojo.Leave;
  end;
end;

procedure TClienteIde.LeerPedido;
var
  LTexto, LRuta: string;
  LCodigo, LLinea: Integer;
  LHay: Boolean;
begin
  Pedir('POST', '/ide/recoger', '', LCodigo, LTexto);
  LHay := (LCodigo = 200) and TLectorIde.Pedido(LTexto, LRuta, LLinea);
  FCerrojo.Enter;
  try
    if LCodigo <> 200 then
      FDescanso := GetTickCount64 + DescansoMs;
    if LHay then
    begin
      FHayPedido := True;
      FPedidoRuta := LRuta;
      FPedidoLinea := LLinea;
    end;
  finally
    FCerrojo.Leave;
  end;
end;

procedure TClienteIde.Execute;
var
  LPeticion: TPeticionIde;
  LEscrituras: TArray<string>;
  LEscritura: TEscrituraIde;
  LToque, LMarcas, LTexto: string;
  LHayPeticion, LRecoger: Boolean;
  LCodigo, I: Integer;
begin
  NameThreadForDebugging('MiGuguel');
  while not Terminated do
  begin
    FAviso.WaitFor(INFINITE);
    FCerrojo.Enter;
    try
      LHayPeticion := FHayPeticion;
      LPeticion := FPeticion;
      FHayPeticion := False;
      LToque := FRutaToque;
      FRutaToque := '';
      LMarcas := FRutaMarcas;
      FRutaMarcas := '';
      LEscrituras := FEscrituras;
      FEscrituras := nil;
      LRecoger := FRecoger;
      FRecoger := False;
    finally
      FCerrojo.Leave;
    end;
    // Primero lo que alguien está esperando en el navegador.
    if LRecoger and not Terminated then
      LeerPedido;
    // Lo que hay que guardar se manda aunque se esté cerrando: la persona ya lo escribió.
    for I := 0 to Integer(Length(LEscrituras)) div 2 - 1 do
    begin
      Pedir('POST', LEscrituras[I * 2], LEscrituras[I * 2 + 1], LCodigo, LTexto);
      LEscritura.Hecho := LCodigo = 200;
      LEscritura.Texto := '';
      if not LEscritura.Hecho then
      begin
        LEscritura.Texto := TLectorIde.Error(LTexto);
        // Sin texto: no contestó nadie.
        if (LEscritura.Texto = '') and (LCodigo <> 0) then
          LEscritura.Texto := 'HTTP ' + IntToStr(LCodigo);
      end;
      FCerrojo.Enter;
      try
        FEscrito := FEscrito + [LEscritura];
      finally
        FCerrojo.Leave;
      end;
    end;
    if LHayPeticion and not Terminated then
      LeerFicha(LPeticion);
    if (LToque <> '') and not Terminated then
      LeerToque(LToque);
    if (LMarcas <> '') and not Terminated then
      LeerMarcas(LMarcas);
  end;
end;

end.
