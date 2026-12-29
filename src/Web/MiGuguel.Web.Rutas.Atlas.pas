// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Rutas.Atlas;

// Rutas del plugin opcional Atlas. Todo el grupo va dentro de {$IFNDEF SIN_ATLAS} en MiGuguel.dpr.

interface

uses
  Web.HTTPApp,
  MiGuguel.Web.Rutas;

function DefinicionesRutasAtlas: TArray<TDefinicionRuta>;
function DespacharRutasAtlas(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse): Boolean;

implementation

uses
  MiGuguel.Web.Controladores.Atlas;

function DefinicionesRutasAtlas: TArray<TDefinicionRuta>;
begin
  Result := [
    Definir('GET', '/atlas', rwAtlas),
    Definir('POST', '/atlas/revisar', rwAtlasRevisar)
  ];
end;

function DespacharRutasAtlas(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse): Boolean;
begin
  Result := True;
  case ARuta of
    rwAtlas: TControladorAtlas.Pagina(ARequest, AResponse);
    rwAtlasRevisar: TControladorAtlas.Revisar(ARequest, AResponse);
  else
    Result := False;
  end;
end;

initialization
  TRegistroRutas.Registrar(DefinicionesRutasAtlas, DespacharRutasAtlas);

end.
