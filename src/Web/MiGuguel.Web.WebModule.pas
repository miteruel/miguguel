// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.WebModule;

interface

uses
  System.Classes,
  Web.HTTPApp;

type
  /// <summary>
  /// Módulo WebBroker. No contiene lógica: toda petición pasa al enrutador.
  /// </summary>
  TWebModuleMiGuguel = class(TWebModule)
  published
    procedure AccionPorDefecto(Sender: TObject; Request: TWebRequest;
      Response: TWebResponse; var Handled: Boolean);
  end;

implementation

{$R *.dfm}

uses
  MiGuguel.Web.Enrutador;

procedure TWebModuleMiGuguel.AccionPorDefecto(Sender: TObject; Request: TWebRequest;
  Response: TWebResponse; var Handled: Boolean);
begin
  TEnrutadorWeb.Procesar(Request, Response);
  Handled := True;
end;

end.
