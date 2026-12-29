// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Minimo.Servidor;

// Servidor web mínimo para los proyectos que TuGuguel genera en versión web. No depende de la aplicación de MiGuguel:
// solo usa Indy (WebBroker) y el enrutador mínimo. El módulo se crea en código, sin .dfm, para que se pueda copiar.

interface

uses
  System.Classes,
  System.SysUtils,
  Web.HTTPApp,
  IdContext,
  IdHTTPWebBrokerBridge;

type
  /// <summary>Módulo WebBroker: toda petición pasa al enrutador mínimo.</summary>
  TModuloMinimo = class(TWebModule)
  published
    procedure AccionPorDefecto(Sender: TObject; Request: TWebRequest; Response: TWebResponse; var Handled: Boolean);
  end;

  /// <summary>Servidor HTTP en 127.0.0.1, en el puerto que se le pasa.</summary>
  TServidorMinimo = class sealed
  strict private
    FPuerto: Integer;
    FServidor: TIdHTTPWebBrokerBridge;
    /// <summary>
    /// Deja pasar cualquier cabecera Authorization sin interpretarla. Sin esto, Indy solo entiende «Basic» y responde a
    /// «Bearer» con «Unsupported authorization scheme» antes de llegar al enrutador: el McpToken de los proyectos custom
    /// no podía funcionar. Quien necesite la cabecera la lee de la petición (GetFieldByName('Authorization')).
    /// </summary>
    procedure AceptarAutorizacion(AContext: TIdContext; const AAuthType, AAuthData: string; var VUsername,
      VPassword: string; var VHandled: Boolean);
  public
    constructor Create(APuerto: Integer);
    destructor Destroy; override;
    /// <summary>Añade una acción que se ejecuta antes de abrir el puerto (por ejemplo, abrir la base de datos).</summary>
    class procedure RegistrarArranque(AAccion: TProc); static;
    procedure Iniciar;
    procedure Detener;
  end;

implementation

{$R *.dfm}

uses
  System.Generics.Collections,
  Web.WebBroker,
  Web.WebReq,
  MiGuguel.Web.Minimo.Enrutador;



var
  GArranque: TList<TProc>;
procedure TModuloMinimo.AccionPorDefecto(Sender: TObject; Request: TWebRequest; Response: TWebResponse;
  var Handled: Boolean);
begin
  TEnrutadorMinimo.Procesar(Request, Response);
  Handled := True;
end;

constructor TServidorMinimo.Create(APuerto: Integer);
begin
  inherited Create;
  FPuerto := APuerto;
  FServidor := TIdHTTPWebBrokerBridge.Create(nil);
  FServidor.Bindings.Clear;
  with FServidor.Bindings.Add do
  begin
    IP := '127.0.0.1';
    Port := Word(FPuerto);
  end;
  FServidor.OnParseAuthentication := AceptarAutorizacion;
end;

procedure TServidorMinimo.AceptarAutorizacion(AContext: TIdContext; const AAuthType, AAuthData: string; var VUsername,
  VPassword: string; var VHandled: Boolean);
begin
  VHandled := True;
end;

destructor TServidorMinimo.Destroy;
begin
  FServidor.Free;
  inherited;
end;

class procedure TServidorMinimo.RegistrarArranque(AAccion: TProc);
begin
  GArranque.Add(AAccion);
end;

procedure TServidorMinimo.Iniciar;
var
  LAccion: TProc;
begin
  for LAccion in GArranque do
    LAccion();
  WebRequestHandler.WebModuleClass := TModuloMinimo;
  FServidor.Active := True;
end;

procedure TServidorMinimo.Detener;
begin
  FServidor.Active := False;
end;

initialization
  GArranque := TList<TProc>.Create;

finalization
  GArranque.Free;

end.
