// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Rutas.TuGuguel;

// Rutas del panel de TuGuguel. Se registra sola al cargarse; el enrutador consulta el registro (MiGuguel.Web.Rutas).

interface

uses
  Web.HTTPApp,
  MiGuguel.Web.Rutas;

function DefinicionesTuGuguel: TArray<TDefinicionRuta>;
function DespacharTuGuguel(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse): Boolean;

implementation

uses
  MiGuguel.Web.Controladores.TuGuguel;

function DefinicionesTuGuguel: TArray<TDefinicionRuta>;
begin
  Result := [
    Definir('GET', '/tuguguel', rwTuGuguel),
    Definir('POST', '/tuguguel/crear', rwTuGuguelCrear),
    Definir('POST', '/tuguguel/compilar', rwTuGuguelCompilar),
    Definir('GET', '/tuguguel/estado', rwTuGuguelEstado),
    Definir('POST', '/tuguguel/abrir', rwTuGuguelAbrir)
  ];
end;

function DespacharTuGuguel(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse): Boolean;
begin
  Result := True;
  case ARuta of
    rwTuGuguel: TControladorTuGuguel.Pagina(ARequest, AResponse);
    rwTuGuguelCrear: TControladorTuGuguel.Crear(ARequest, AResponse);
    rwTuGuguelCompilar: TControladorTuGuguel.Compilar(ARequest, AResponse);
    rwTuGuguelEstado: TControladorTuGuguel.Estado(ARequest, AResponse);
    rwTuGuguelAbrir: TControladorTuGuguel.Abrir(ARequest, AResponse);
  else
    Result := False;
  end;
end;

initialization
  TRegistroRutas.Registrar(DefinicionesTuGuguel, DespacharTuGuguel);

end.
