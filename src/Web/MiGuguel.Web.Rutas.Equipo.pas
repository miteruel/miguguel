// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Rutas.Equipo;

interface

uses
  Web.HTTPApp,
  MiGuguel.Web.Rutas;

function DefinicionesEquipo: TArray<TDefinicionRuta>;
function DespacharEquipo(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse): Boolean;

implementation

uses
  MiGuguel.Web.Controladores.Tareas,
  MiGuguel.Web.Controladores.Gugu;

function DefinicionesEquipo: TArray<TDefinicionRuta>;
begin
  Result := [
    Definir('GET', '/parejas', rwParejas),
    Definir('POST', '/parejas/codigo', rwParejasCodigo),
    Definir('POST', '/parejas/nueva', rwParejasNueva),
    Definir('GET', '/parejas/estado', rwParejasEstado),
    Definir('GET', '/parejas/buscar', rwParejasBuscar),
    Definir('POST', '/parejas/borrar', rwParejasBorrar),
    Definir('GET', '/parejas/ajustes', rwParejasAjustes),
    Definir('POST', '/parejas/ajustes', rwParejasAjustesGuardar),
    Definir('POST', '/parejas/conectar', rwParejasConectar),
    Definir('POST', '/parejas/rdcmanagerx', rwParejasRdc),
    Definir('POST', '/gugu/emparejar', rwGuguEmparejar),
    Definir('GET', '/gugu/estado', rwGuguEstado),
    Definir('POST', '/gugu/buscar', rwGuguBuscar),
    Definir('POST', '/gugu/consulta', rwGuguConsulta),
    Definir('GET', '/gugu/repo', rwGuguRepo),
    Definir('GET', '/tareas', rwTareas),
    Definir('POST', '/tareas/aprobar', rwTareasAprobar),
    Definir('POST', '/tareas/rechazar', rwTareasRechazar),
    Definir('POST', '/tareas/cancelar', rwTareasCancelar),
    Definir('POST', '/tareas/borrar-antiguas', rwTareasBorrarAntiguas),
    Definir('POST', '/tareas/pedir', rwTareasPedir)
  ];
end;

function DespacharEquipo(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse): Boolean;
begin
  Result := True;
  case ARuta of
    rwParejas: TControladorParejas.Pagina(AResponse);
    rwParejasCodigo: TControladorParejas.GenerarCodigo(AResponse);
    rwParejasNueva: TControladorParejas.Nueva(ARequest, AResponse);
    rwParejasEstado: TControladorParejas.EstadoPareja(ARequest, AResponse);
    rwParejasBuscar: TControladorParejas.Buscar(ARequest, AResponse);
    rwParejasBorrar: TControladorParejas.Borrar(ARequest, AResponse);
    rwParejasAjustes: TControladorParejas.Ajustes(ARequest, AResponse);
    rwParejasAjustesGuardar: TControladorParejas.GuardarAjustes(ARequest, AResponse);
    rwParejasConectar: TControladorParejas.Conectar(ARequest, AResponse);
    rwParejasRdc: TControladorParejas.AbrirRdc(ARequest, AResponse);
    rwGuguEmparejar: TControladorGuguServidor.Emparejar(ARequest, AResponse);
    rwGuguEstado: TControladorGuguServidor.Estado(ARequest, AResponse);
    rwGuguBuscar: TControladorGuguServidor.Buscar(ARequest, AResponse);
    rwGuguConsulta: TControladorGuguServidor.Consulta(ARequest, AResponse);
    rwGuguRepo: TControladorGuguServidor.Repo(ARequest, AResponse);
    rwTareas: TControladorTareas.Pagina(ARequest, AResponse);
    rwTareasAprobar: TControladorTareas.Aprobar(ARequest, AResponse);
    rwTareasRechazar: TControladorTareas.Rechazar(ARequest, AResponse);
    rwTareasCancelar: TControladorTareas.Cancelar(ARequest, AResponse);
    rwTareasBorrarAntiguas: TControladorTareas.BorrarAntiguas(ARequest, AResponse);
    rwTareasPedir: TControladorTareas.Pedir(ARequest, AResponse);
  else
    Result := False;
  end;
end;

initialization
  TRegistroRutas.Registrar(DefinicionesEquipo, DespacharEquipo);

end.
