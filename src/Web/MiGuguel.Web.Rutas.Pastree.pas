// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Rutas.Pastree;

// Rutas del plugin opcional pastree. Todo el grupo va dentro de {$IFNDEF SIN_PASTREE} en MiGuguel.dpr.

interface

uses
  Web.HTTPApp,
  MiGuguel.Web.Rutas;

function DefinicionesRutasPastree: TArray<TDefinicionRuta>;
function DespacharRutasPastree(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse): Boolean;

implementation

uses
  MiGuguel.Web.Controladores.Pastree;

function DefinicionesRutasPastree: TArray<TDefinicionRuta>;
begin
  Result := [
    Definir('GET', '/pastree', rwPastree),
    Definir('POST', '/pastree/consultar', rwPastreeConsultar)
  ];
end;

function DespacharRutasPastree(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse): Boolean;
begin
  Result := True;
  case ARuta of
    rwPastree: TControladorPastree.Pagina(ARequest, AResponse);
    rwPastreeConsultar: TControladorPastree.Consultar(ARequest, AResponse);
  else
    Result := False;
  end;
end;

initialization
  TRegistroRutas.Registrar(DefinicionesRutasPastree, DespacharRutasPastree);

end.
