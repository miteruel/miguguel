// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Rutas.Revision;

interface

uses
  Web.HTTPApp,
  MiGuguel.Web.Rutas;

function DefinicionesRevision: TArray<TDefinicionRuta>;
function DespacharRevision(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse): Boolean;

implementation

uses
  MiGuguel.Web.Controladores.Decisiones,
  MiGuguel.Web.Controladores.Mapa,
  MiGuguel.Web.Controladores.Revision;

function DefinicionesRevision: TArray<TDefinicionRuta>;
begin
  Result := [
    Definir('GET', '/decisiones', rwDecisiones),
    Definir('POST', '/decisiones/nueva', rwDecisionesNueva),
    Definir('POST', '/decisiones/eliminar', rwDecisionesEliminar),
    Definir('GET', '/mapa', rwMapa),
    Definir('GET', '/cochange', rwCoCambios),
    Definir('GET', '/informe', rwInforme),
    Definir('GET', '/revision', rwRevisionCompartida)
  ];
end;

function DespacharRevision(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse): Boolean;
begin
  Result := True;
  case ARuta of
    rwDecisiones: TControladorDecisiones.Pagina(ARequest, AResponse);
    rwDecisionesNueva: TControladorDecisiones.Nueva(ARequest, AResponse);
    rwDecisionesEliminar: TControladorDecisiones.Eliminar(ARequest, AResponse);
    rwMapa: TControladorMapa.Pagina(ARequest, AResponse);
    rwCoCambios: TControladorCoCambios.Pagina(ARequest, AResponse);
    rwInforme: TControladorRevision.Informe(ARequest, AResponse);
    rwRevisionCompartida: TControladorRevision.Compartido(ARequest, AResponse);
  else
    Result := False;
  end;
end;

initialization
  TRegistroRutas.Registrar(DefinicionesRevision, DespacharRevision);

end.
