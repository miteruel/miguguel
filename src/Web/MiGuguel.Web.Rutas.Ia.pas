// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Rutas.Ia;

interface

uses
  Web.HTTPApp,
  MiGuguel.Web.Rutas;

function DefinicionesIa: TArray<TDefinicionRuta>;
function DespacharIa(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse): Boolean;

implementation

uses
  MiGuguel.Web.Controladores.Calibracion,
  MiGuguel.Web.Controladores.Entidades;

function DefinicionesIa: TArray<TDefinicionRuta>;
begin
  Result := [
    Definir('GET', '/entidades', rwEntidades),
    Definir('GET', '/calibracion', rwCalibracion),
    Definir('POST', '/calibracion', rwCalibracionEjecutar)
  ];
end;

function DespacharIa(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse): Boolean;
begin
  Result := True;
  case ARuta of
    rwEntidades: TControladorEntidades.Pagina(ARequest, AResponse);
    rwCalibracion, rwCalibracionEjecutar: TControladorCalibracion.Pagina(ARequest, AResponse);
  else
    Result := False;
  end;
end;

initialization
  TRegistroRutas.Registrar(DefinicionesIa, DespacharIa);

end.
