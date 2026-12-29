// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Rutas.Documentacion;

interface

uses
  Web.HTTPApp,
  MiGuguel.Web.Rutas;

function DefinicionesDocumentacion: TArray<TDefinicionRuta>;
function DespacharDocumentacion(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse): Boolean;

implementation

uses
  MiGuguel.Web.Controladores.Proyecto;

function DefinicionesDocumentacion: TArray<TDefinicionRuta>;
begin
  Result := [
    Definir('GET', '/documentacion', rwDocumentacion)
  ];
end;

function DespacharDocumentacion(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse): Boolean;
begin
  Result := True;
  case ARuta of
    rwDocumentacion: TControladorProyecto.Documentacion(ARequest, AResponse);
  else
    Result := False;
  end;
end;

initialization
  TRegistroRutas.Registrar(DefinicionesDocumentacion, DespacharDocumentacion);

end.
