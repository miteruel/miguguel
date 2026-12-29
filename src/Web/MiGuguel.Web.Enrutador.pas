// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Enrutador;

interface

uses
  Web.HTTPApp,
  MiGuguel.Web.Rutas;

/// <summary>Tabla de definiciones de rutas compiladas en este binario (básicas y de los grupos activos).</summary>
function DefinicionesRutas: TArray<TDefinicionRuta>;

type

  /// <summary>Despacha cada petición a su controlador o sirve los archivos de estaticos\.</summary>
  TEnrutadorWeb = class sealed
  strict private
    class procedure ServirEstatico(const ARuta: string; ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure ResponderNoEncontrado(AResponse: TWebResponse); static;
    class procedure ResponderPaginaNoEncontrada(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class function TipoMime(const ARuta: string): string; static;
    class procedure Despachar(ARuta: TRutaWeb; const AParametros: TArray<string>;
      ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure ProcesarPeticion(ARequest: TWebRequest; AResponse: TWebResponse); static;
  public
    class procedure Procesar(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas,
  System.Classes,
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Aplicacion.Aplicacion,
{$IFNDEF SIN_API}
  MiGuguel.Web.Controladores.Api,
{$ENDIF}
  MiGuguel.Web.Controladores.Ayuda,
  MiGuguel.Datos.Errores,
  MiGuguel.Datos.Bloqueos,
  MiGuguel.Datos.Conexion,
  MiGuguel.Nucleo.Perfil,
  MiGuguel.Nucleo.Registro,
  MiGuguel.Nucleo.Simbolos,
  MiGuguel.Web.Controladores.Buscar,
  MiGuguel.Web.Controladores.Log,
  MiGuguel.Web.Controladores.Perfil,
  MiGuguel.Web.Controladores.ProyectosWeb,
  MiGuguel.Web.Controladores.Repos,
  MiGuguel.Web.Controladores.Exportar,
  MiGuguel.Web.Controladores.Inicio,
  MiGuguel.Web.Controladores.Manual,
  MiGuguel.Web.Controladores.AyudaDelphi,
  MiGuguel.Web.Controladores.Mcp,
  MiGuguel.Web.Controladores.Copias,
  MiGuguel.Web.Controladores.Ficha,
  MiGuguel.Web.Controladores.Paquete,
  System.TypInfo,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Modulos,
  MiGuguel.Web.Controladores.Progreso,
  MiGuguel.Web.Controladores.Ramas,
  MiGuguel.Web.Controladores.Csv,
  MiGuguel.Web.Controladores.Publicar,
  MiGuguel.Web.Controladores.Esquema,
  MiGuguel.Web.Controladores.AnalisisTrabajo,
  MiGuguel.Web.Controladores.Diff,
  MiGuguel.Web.Controladores.InformePdf,
  MiGuguel.Web.Controladores.Paneles,
  MiGuguel.Web.Controladores.HerramientaWeb,
  MiGuguel.Web.Controladores.Tablas,
  MiGuguel.Web.Controladores.Bases,
  MiGuguel.Web.Controladores.Informes,
  MiGuguel.Web.Controladores.Enlaces,
  MiGuguel.Web.Controladores.Notas,
  MiGuguel.Web.Seguridad,
  MiGuguel.Web.CacheEstaticos,
  MiGuguel.Web.Controladores.AsistenteConfig,
  MiGuguel.Web.Controladores.Recetas,
  MiGuguel.Web.Controladores.Estado,
  MiGuguel.Web.Controladores.Consejos,
  MiGuguel.Web.Controladores.Mover,
  MiGuguel.Web.Controladores.Procesos,
  MiGuguel.Web.Controladores.Prompts,
  MiGuguel.Web.Controladores.A2A,
  MiGuguel.Web.Controladores.Explorar,
  MiGuguel.Web.Controladores.Sugerir,
  MiGuguel.Web.Controladores.Trabajos,
  MiGuguel.Web.Controladores.Multimedia,
  MiGuguel.Web.Controladores.Visor,
  MiGuguel.Web.Controladores.Idioma;

function DefinicionesRutas: TArray<TDefinicionRuta>;
begin
  Result := TRegistroRutas.Definiciones + [
    Definir('GET', '/', rwInicio),
    Definir('GET', '/parciales/estadisticas', rwEstadisticas),
    Definir('GET', '/parciales/cambios-recientes', rwCambiosRecientes),
    Definir('GET', '/trabajos', rwTrabajosPagina),
    Definir('POST', '/trabajos/pausar-todos', rwTrabajosPausarTodos),
    Definir('POST', '/trabajos/reanudar-todos', rwTrabajosReanudarTodos),
    Definir('GET', '/log', rwLog),
    Definir('GET', '/trabajos/informe', rwTrabajoInforme),
    Definir('GET', '/trabajos/informe.pdf', rwTrabajoInformePdf),
    Definir('GET', '/estilo', rwEstilo),
    Definir('GET', '/comparar', rwComparar),
    Definir('GET', '/explicar', rwExplicar),
    Definir('GET', '/trabajos/lista', rwTrabajosLista),
    Definir('GET', '/trabajos/nuevo', rwTrabajoFormularioNuevo),
    Definir('GET', '/trabajos/{id}/editar', rwTrabajoFormularioEditar),
    Definir('POST', '/trabajos', rwTrabajoCrear),
    Definir('POST', '/trabajos/{id}/guardar', rwTrabajoGuardar),
    Definir('POST', '/trabajos/{id}/solo-lectura', rwTrabajoSoloLectura),
    Definir('POST', '/trabajos/{id}/indexar', rwTrabajoIndexar),
    Definir('POST', '/trabajos/{id}/pausar', rwTrabajoPausar),
    Definir('POST', '/trabajos/{id}/reanudar', rwTrabajoReanudar),
    Definir('POST', '/trabajos/{id}/cancelar', rwTrabajoCancelar),
    Definir('POST', '/trabajos/{id}/vaciar', rwTrabajoVaciar),
    Definir('POST', '/trabajos/{id}/parar-vaciado', rwTrabajoPararVaciado),
    Definir('POST', '/trabajos/{id}/eliminar', rwTrabajoEliminar),
    Definir('POST', '/trabajos/{id}/regenerar', rwTrabajoRegenerar),
    Definir('GET', '/trabajos/exportar', rwTrabajoExportar),
    Definir('POST', '/trabajos/importar', rwTrabajoImportar),
    Definir('GET', '/buscar', rwBuscar),
    Definir('GET', '/exportar', rwExportar),
    Definir('GET', '/carpetas/sugerir', rwCarpetasSugerir),
    Definir('POST', '/archivo/abrir', rwArchivoAbrir),
    Definir('GET', '/archivo/ver', rwArchivoVer),
    Definir('GET', '/idioma.js', rwIdiomaJs),
    Definir('GET', '/multimedia', rwMultimedia),
    Definir('GET', '/multimedia/archivo', rwMultimediaArchivo),
    Definir('POST', '/carpeta/abrir', rwCarpetaAbrir),
    Definir('GET', '/manual', rwManualIndice),
    Definir('GET', '/manual/{nombre}', rwManual),
    Definir('GET', '/manual/imagen/{nombre}', rwManualImagen),
    Definir('GET', '/ayuda-delphi', rwAyudaDelphi),
    Definir('GET', '/ayuda-delphi/nombre', rwAyudaDelphiNombre),
    Definir('GET', '/ayuda-delphi/imagen', rwAyudaDelphiImagen),
    Definir('POST', '/mcp', rwMcpMensaje),
    Definir('GET', '/mcp', rwMcpNoPermitido),
{$IFNDEF SIN_API}
    Definir('GET', '/api', rwApiIndice),
    Definir('GET', '/api/trabajos', rwApiTrabajos),
    Definir('GET', '/api/buscar', rwApiBuscar),
    Definir('GET', '/api/usos', rwApiUsos),
    Definir('GET', '/api/dependencias', rwApiDependencias),
    Definir('GET', '/api/simbolos', rwApiSimbolos),
    Definir('GET', '/api/estado', rwApiEstado),
    Definir('GET', '/api/archivo', rwApiArchivo),
{$ENDIF}
    Definir('GET', '/estado', rwEstado),
    Definir('GET', '/asistente', rwAsistente),
    Definir('POST', '/asistente/guardar', rwAsistenteGuardar),
    Definir('GET', '/recetas', rwRecetas),
    Definir('GET', '/recetas/editar', rwRecetasEditar),
    Definir('POST', '/recetas/guardar', rwRecetasGuardar),
    Definir('POST', '/recetas/borrar', rwRecetasBorrar),
    Definir('POST', '/recetas/ejecutar', rwRecetasEjecutar),
    Definir('GET', '/recetas/informe', rwRecetasInforme),
    Definir('POST', '/recetas/paso', rwRecetasPaso),
    Definir('POST', '/ollama/modelo-chat', rwOllamaModeloChat),
    Definir('GET', '/procesos', rwProcesos),
    Definir('POST', '/procesos/consulta', rwProcesosConsulta),
    Definir('GET', '/prompts/editar', rwPromptsEditar),
    Definir('POST', '/prompts/guardar', rwPromptsGuardar),
    Definir('POST', '/prompts/restaurar', rwPromptsRestaurar),
    Definir('GET', '/prompts/nuevo', rwPromptsNuevo),
    Definir('POST', '/prompts/crear', rwPromptsCrear),
    Definir('POST', '/consulta/abrir', rwConsultaAbrir),
    Definir('GET', '/mover', rwMover),
    Definir('GET', '/consejo', rwConsejo),
    Definir('POST', '/mover/confirmar', rwMoverConfirmar),
    Definir('POST', '/estado/ajuste', rwEstadoAjuste),
    Definir('GET', '/estado/modelos', rwEstadoModelos),
    Definir('POST', '/estado/guardar', rwEstadoGuardar),
    Definir('POST', '/estado/configuracion', rwEstadoConfiguracion),
    Definir('GET', '/estado/rafagas', rwEstadoRafagas),
    Definir('GET', '/.well-known/agent-card.json', rwA2ATarjeta),
    Definir('POST', '/a2a', rwA2AMensaje),
    Definir('GET', '/ramas', rwRamas),
    Definir('GET', '/ramas/quitar', rwRamasConfirmar),
    Definir('POST', '/ramas/quitar', rwRamasQuitar),
    Definir('POST', '/ramas/incluir', rwRamasIncluir),
    Definir('GET', '/tablas', rwTablas),
    Definir('GET', '/tablas/exportar', rwTablasExportar),
    Definir('POST', '/tablas/borrar', rwTablasBorrar),
    Definir('GET', '/tablas/editar', rwTablasEditarForm),
    Definir('POST', '/tablas/editar', rwTablasGuardar),
    Definir('GET', '/esquema', rwEsquema),
    Definir('GET', '/glosario', rwGlosario),
    Definir('GET', '/incorporacion', rwIncorporacion),
    Definir('GET', '/calidad', rwCalidad),
    Definir('GET', '/migracion', rwMigracion),
    Definir('GET', '/reglas-arquitectura', rwReglasArquitectura),
    Definir('GET', '/sentencias-with', rwSentenciasWith),
    Definir('GET', '/diff', rwDiff),
    Definir('GET', '/csv', rwCsv),
    Definir('GET', '/csv/ver', rwCsvVer),
    Definir('POST', '/csv/preguntar', rwCsvPreguntar),
    Definir('GET', '/publicar', rwPublicar),
    Definir('POST', '/publicar/crear', rwPublicarCrear),
    Definir('POST', '/bases/cambiar', rwBasesCambiar),
    Definir('POST', '/bases/crear', rwBasesCrear),
    Definir('GET', '/notas', rwNotas),
    Definir('GET', '/notas/archivo', rwNotasArchivo),
    Definir('POST', '/notas', rwNotasGuardar),
    Definir('POST', '/notas/eliminar', rwNotasEliminar),
    Definir('POST', '/archivo/editar', rwArchivoEditar),
    Definir('GET', '/salud', rwSalud),
    Definir('GET', '/cambios', rwCambios),
    Definir('GET', '/proyectos', rwProyectos),
    Definir('GET', '/herramientas', rwHerramientas),
    Definir('GET', '/herramienta', rwHerramientaWeb),
    Definir('POST', '/herramienta/ejecutar', rwHerramientaWebEjecutar),
    Definir('GET', '/resultado-pendiente', rwResultadoPendiente),
    Definir('GET', '/enlaces', rwEnlaces),
    Definir('POST', '/enlaces/guardar', rwEnlacesGuardar),
    Definir('POST', '/enlaces/borrar', rwEnlacesBorrar),
    Definir('POST', '/enlaces/indexar', rwEnlacesIndexar),
    Definir('GET', '/ayuda', rwAyuda),
    Definir('GET', '/explorar', rwExplorar),
    Definir('GET', '/explorar/hijos', rwExplorarHijos),
    Definir('POST', '/explorar/tipo', rwExplorarTipo),
    Definir('GET', '/ficha', rwFicha),
    Definir('POST', '/ficha/ejecutar', rwFichaEjecutar),
    Definir('GET', '/descargas/paquete', rwDescargaPaquete),
    Definir('GET', '/trabajos/progreso', rwTrabajoProgreso),
    Definir('GET', '/trabajos/progreso/fragmento', rwTrabajoProgresoFragmento),
    Definir('POST', '/trabajos/progreso/tipos', rwTrabajoProgresoTipo),
    Definir('GET', '/sugerir/simbolos', rwSugerirSimbolos),
    Definir('GET', '/copias', rwCopias),
    Definir('POST', '/copias/diaria', rwCopiasDiaria),
    Definir('GET', '/copias/diaria/ver', rwCopiasDiariaVer),
    Definir('POST', '/copias/diaria/recuperar', rwCopiasDiariaRecuperar),
    Definir('POST', '/copias', rwCopiasCrear),
    Definir('POST', '/copias/eliminar', rwCopiasEliminar),
    Definir('GET', '/copias/descargar', rwCopiasDescargar),
    Definir('POST', '/copias/compactar', rwCopiasCompactar),
    Definir('GET', '/perfil', rwPerfil),
    Definir('POST', '/perfil/reiniciar', rwPerfilReiniciar),
    Definir('GET', '/perfil/exportar', rwPerfilExportar),
    Definir('GET', '/perfil/informe', rwPerfilInforme),
    Definir('GET', '/ollama/probar', rwOllamaProbar),
    Definir('GET', '/proyectos-web', rwProyectosWeb),
    Definir('GET', '/proyectos-web/confirmar', rwProyectosWebConfirmar),
    Definir('GET', '/proyectos-web/estado', rwProyectosWebEstado),
    Definir('POST', '/proyectos-web/traer', rwProyectosWebTraer),
    Definir('POST', '/proyectos-web/dejar', rwProyectosWebDejar),
    Definir('GET', '/repos', rwRepos),
    Definir('GET', '/repos/detalle', rwReposDetalle),
    Definir('GET', '/repos/confirmar', rwReposConfirmar),
    Definir('POST', '/repos/iniciar', rwReposIniciar),
    Definir('POST', '/repos/actualizar', rwReposActualizar)];
end;

/// <summary>Ruta sin ids numéricos (/trabajos/12/indexar → /trabajos/#/indexar), para agrupar las medidas del perfil.</summary>
function RutaParaPerfil(const ARuta: string): string;
var
  I: Integer;
  LEnDigitos: Boolean;
begin
  Result := '';
  LEnDigitos := False;
  for I := 1 to Length(ARuta) do
    if CharInSet(ARuta[I], ['0'..'9']) then
    begin
      if not LEnDigitos then
        Result := Result + '#';
      LEnDigitos := True;
    end
    else
    begin
      Result := Result + ARuta[I];
      LEnDigitos := False;
    end;
end;

class procedure TEnrutadorWeb.Procesar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LInicio: Cardinal;
  LRuta: string;
  LMedida: IMedida;
begin
  LInicio := TThread.GetTickCount;
  LMedida := TPerfil.Medir('web ' + ARequest.Method + ' ' + RutaParaPerfil(ARequest.PathInfo));
  TBloqueos.FijarEtiqueta('web ' + ARequest.PathInfo);
  // Los hilos de Indy se reutilizan: el idioma de una petición se fija y se limpia en cada una.
  if (TAplicacion.Configuracion <> nil) and (TAplicacion.Configuracion.Idioma = TIdioma.Automatico) then
    TIdioma.FijarHilo(TIdioma.DeCabecera(ARequest.GetFieldByName('Accept-Language')))
  else
    TIdioma.FijarHilo('');
  try
    ProcesarPeticion(ARequest, AResponse);
  finally
    TIdioma.FijarHilo('');
  end;
  // La auditoría de la API no guarda el token ni el cuerpo: solo método, ruta, código y duración.
  LRuta := ARequest.PathInfo;
  if (TAplicacion.Configuracion <> nil) and TAplicacion.Configuracion.AuditoriaApi and
    ((LRuta = '/api') or LRuta.StartsWith('/api/')) then
    TRegistro.Info(Format('API %s %s %d %d ms', [ARequest.Method, LRuta, AResponse.StatusCode, TThread.GetTickCount - LInicio]));
end;

class procedure TEnrutadorWeb.ProcesarPeticion(ARequest: TWebRequest; AResponse: TWebResponse);
const
  PrefijoEstaticos = '/estaticos/';
var
  LRuta, LSimbolo: string;
  LDefinicion: TDefinicionRuta;
  LParametros: TArray<string>;
  LSoloLee: Boolean;
begin
  LRuta := ARequest.PathInfo;
  if LRuta = '' then
    LRuta := '/';
  // Ejecutar una receta es un POST porque guarda su informe, pero no cambia el índice ni el trabajo.
  LSoloLee := SameText(ARequest.Method, 'GET') or SameText(ARequest.Method, 'HEAD') or (LRuta = '/recetas/ejecutar') or
    (LRuta = '/recetas/paso');

  // Modo solo lectura: nada que cambie el índice ni el emparejamiento. Las consultas /gugu/consulta y el MCP
  // pasan; cada herramienta que escribe se rechaza allí (y /gugu/consulta rechaza sus tipos de escritura).
  if TAplicacion.Configuracion.SoloLectura and not LSoloLee and
    (LRuta <> '/mcp') and (LRuta <> '/gugu/consulta') then
  begin
    AResponse.StatusCode := 403;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := 'Servidor en modo solo lectura (clave SoloLectura): esta acción no está permitida.';
    Exit;
  end;

  // Un trabajo de solo lectura no admite cambios desde la web. El interruptor que lo cambia queda fuera, si no no habría
  // manera de volver a permitirlos.
  if not LSoloLee and
    not ((Length(LRuta) >= 13) and SameText(Copy(LRuta, Length(LRuta) - 12, 13), '/solo-lectura')) and
    TControladorTrabajos.SoloLecturaPeticion(ARequest) then
  begin
    AResponse.StatusCode := 403;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := 'El trabajo es de solo lectura: no admite cambios.';
    Exit;
  end;

  // Las peticiones que cambian algo solo se aceptan si vienen de esta misma dirección: así una página web abierta en el
  // navegador no puede lanzar un POST contra el servidor local (CSRF) ni valerse de un nombre de dominio que apunte aquí.
  // El puerto de parejas solo atiende /gugu/* y los enlaces de revisión firmados (/revision): el resto del panel no se expone.
  // Segunda barrera: ServerPort viene de la cabecera Host y se puede falsear. El filtro que cuenta está en el propio
  // listener de parejas (TPuenteParejas, en MiGuguel.Web.Servidor).
  if (TAplicacion.Configuracion.GuguPuerto > 0) and (ARequest.ServerPort = TAplicacion.Configuracion.GuguPuerto) and
    not TSeguridadWeb.RutaDeParejas(LRuta) then
  begin
    AResponse.StatusCode := 404;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := 'No encontrado.';
    Exit;
  end;

  // Las rutas /gugu/ se autentican con firma (MiGuguel.Nucleo.Gugu), no con el origen de la petición.
  if (not LRuta.StartsWith('/gugu/')) and (not LRuta.StartsWith('/revision')) and
    (not (SameText(ARequest.Method, 'GET') or SameText(ARequest.Method, 'HEAD'))) then
    if not TSeguridadWeb.OrigenPermitido(ARequest.GetFieldByName('Host'), ARequest.GetFieldByName('Origin')) then
    begin
      AResponse.StatusCode := 403;
      AResponse.ContentType := 'text/plain; charset=utf-8';
      AResponse.Content := 'Origen no permitido.';
      Exit;
    end;

  if LRuta.StartsWith(PrefijoEstaticos) then
  begin
    ServirEstatico(LRuta, ARequest, AResponse);
    Exit;
  end;

  for LDefinicion in DefinicionesRutas do
    if SameText(LDefinicion.Metodo, ARequest.Method) and
      TPatronRuta.Coincide(LDefinicion.Patron, LRuta, LParametros) then
    begin
      try
        // Una página de un grupo que no está en el perfil (Modulos) no existe para este servidor.
        if not TModulos.Activo(TModulos.GrupoDeRuta(GetEnumName(TypeInfo(TRutaWeb), Ord(LDefinicion.Ruta))),
          TAplicacion.Configuracion.Modulos) then
        begin
          AResponse.StatusCode := 404;
          AResponse.ContentType := 'text/plain; charset=utf-8';
          AResponse.Content := 'Esta función no está incluida en el perfil de este MiGuguel (clave Modulos).';
          Exit;
        end;
        Despachar(LDefinicion.Ruta, LParametros, ARequest, AResponse);
      except
        on E: EBaseOcupada do
        begin
          // No es un fallo del programa: todas las conexiones de lectura estaban ocupadas y se agotó LecturaPlazoSeg.
          TRegistro.Aviso('base ocupada en ' + LRuta + ': ' + E.Message);
          AResponse.StatusCode := 503;
          AResponse.ContentType := 'text/plain; charset=utf-8';
          AResponse.SetCustomHeader('Retry-After', '5');
          AResponse.Content := E.Message;
        end;
        on E: Exception do
        begin
          // Un fallo en un controlador no debe cortar la conexión: se responde 500 con un código que sale también en el registro.
          LSimbolo := TSimbolos.Nombre(NativeUInt(ExceptAddr));
          TErrores.Registrar('web', 0, LRuta, E.ClassName + ': ' + E.Message + ' ' + LSimbolo);
          AResponse.StatusCode := 500;
          AResponse.ContentType := 'text/plain; charset=utf-8';
          AResponse.Content := TRegistro.ErrorInterno(E, LRuta);
        end;
      end;
      Exit;
    end;

{$IFNDEF SIN_API}
  // Las rutas /api/... no encontradas responden JSON, como el resto de la API.
  if (LRuta = '/api') or LRuta.StartsWith('/api/') then
    TControladorApi.NoEncontrado(ARequest, AResponse)
  else
    ResponderPaginaNoEncontrada(ARequest, AResponse);
{$ELSE}
  ResponderPaginaNoEncontrada(ARequest, AResponse);
{$ENDIF}
end;

class procedure TEnrutadorWeb.Despachar(ARuta: TRutaWeb; const AParametros: TArray<string>;
  ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
begin
{$IFNDEF SIN_API}
  if (ARuta in [rwApiIndice..rwApiArchivo]) and not TControladorApi.Autorizada(ARequest, AResponse) then
    Exit;
{$ENDIF}
  // Los parámetros {id} llegan como texto: se validan antes de llegar a los controladores.
  LId := 0;
  if Length(AParametros) > 0 then
    LId := StrToIntDef(AParametros[0], 0);

  if TRegistroRutas.Despachar(ARuta, ARequest, AResponse) then
    Exit;
  case ARuta of
    rwInicio: TControladorInicio.Pagina(AResponse);
    rwEstadisticas: TControladorInicio.Estadisticas(AResponse);
    rwCambiosRecientes: TControladorInicio.CambiosRecientes(AResponse);
    rwTrabajosPagina: TControladorTrabajos.Pagina(AResponse);
    rwTrabajosPausarTodos: TControladorTrabajos.PausarTodos(AResponse);
    rwTrabajosReanudarTodos: TControladorTrabajos.ReanudarTodos(AResponse);
    rwLog: TControladorLog.Pagina(ARequest, AResponse);
    rwTrabajoInforme: TControladorTrabajos.InformeHtml(ARequest, AResponse);
    rwTrabajoInformePdf: TControladorInformePdf.Pagina(ARequest, AResponse);
    rwEstilo: TControladorPaneles.Estilo(ARequest, AResponse);
    rwComparar: TControladorPaneles.Comparar(ARequest, AResponse);
    rwExplicar: TControladorPaneles.Explicar(ARequest, AResponse);
    rwTrabajosLista: TControladorTrabajos.Lista(AResponse);
    rwTrabajoFormularioNuevo: TControladorTrabajos.Formulario(AResponse, 0);
    rwTrabajoCrear: TControladorTrabajos.Guardar(ARequest, AResponse, 0);
    rwTrabajoExportar: TControladorTrabajos.Exportar(AResponse);
    rwTrabajoImportar: TControladorTrabajos.Importar(ARequest, AResponse);
    rwBuscar: TControladorBuscar.Pagina(ARequest, AResponse);
    rwExportar: TControladorExportar.Exportar(ARequest, AResponse);
    rwCarpetasSugerir: TControladorBuscar.SugerirCarpetas(ARequest, AResponse);
    rwArchivoAbrir: TControladorBuscar.AbrirArchivo(ARequest, AResponse);
    rwCarpetaAbrir: TControladorBuscar.AbrirCarpeta(ARequest, AResponse);
    rwMcpMensaje: TControladorMcp.Mensaje(ARequest, AResponse);
    rwMcpNoPermitido: TControladorMcp.NoPermitido(AResponse);
{$IFNDEF SIN_API}
    rwApiIndice: TControladorApi.Indice(ARequest, AResponse);
    rwApiTrabajos: TControladorApi.Trabajos(ARequest, AResponse);
    rwApiBuscar: TControladorApi.Buscar(ARequest, AResponse);
    rwApiUsos: TControladorApi.Usos(ARequest, AResponse);
    rwApiDependencias: TControladorApi.Dependencias(ARequest, AResponse);
    rwApiSimbolos: TControladorApi.Simbolos(ARequest, AResponse);
    rwApiEstado: TControladorApi.Estado(ARequest, AResponse);
    rwApiArchivo: TControladorApi.Archivo(ARequest, AResponse);
{$ENDIF}
    rwArchivoVer: TControladorVisor.Ver(ARequest, AResponse);
    rwIdiomaJs: TControladorIdioma.Js(ARequest, AResponse);
    rwMultimedia: TControladorMultimedia.Pagina(ARequest, AResponse);
    rwMultimediaArchivo: TControladorMultimedia.Archivo(ARequest, AResponse);
    rwManualIndice: TControladorManual.Indice(AResponse);
    rwManual:
      if Length(AParametros) > 0 then
        TControladorManual.Pagina(AResponse, AParametros[0])
      else
        ResponderNoEncontrado(AResponse);
    rwManualImagen:
      if Length(AParametros) > 0 then
        TControladorManual.Imagen(AResponse, AParametros[0])
      else
        ResponderNoEncontrado(AResponse);
    rwAyudaDelphi: TControladorAyudaDelphi.Pagina(ARequest, AResponse);
    rwAyudaDelphiNombre: TControladorAyudaDelphi.Nombre(ARequest, AResponse);
    rwAyudaDelphiImagen: TControladorAyudaDelphi.Imagen(ARequest, AResponse);
    rwEstado: TControladorEstado.Pagina(AResponse);
    rwAsistente: TControladorAsistenteConfig.Pagina(ARequest, AResponse);
    rwAsistenteGuardar: TControladorAsistenteConfig.Guardar(ARequest, AResponse);
    rwRecetas: TControladorRecetas.Pagina(ARequest, AResponse);
    rwRecetasEditar: TControladorRecetas.Editar(ARequest, AResponse);
    rwRecetasGuardar: TControladorRecetas.Guardar(ARequest, AResponse);
    rwRecetasBorrar: TControladorRecetas.Borrar(ARequest, AResponse);
    rwRecetasEjecutar: TControladorRecetas.Ejecutar(ARequest, AResponse);
    rwRecetasInforme: TControladorRecetas.Informe(ARequest, AResponse);
    rwRecetasPaso: TControladorRecetas.Paso(ARequest, AResponse);
    rwOllamaModeloChat: TControladorEstado.CambiarModeloChat(ARequest, AResponse);
    rwProcesos: TControladorProcesos.Pagina(ARequest, AResponse);
    rwProcesosConsulta: TControladorProcesos.Lanzar(ARequest, AResponse);
    rwPromptsEditar: TControladorPrompts.Editar(ARequest, AResponse);
    rwPromptsGuardar: TControladorPrompts.Guardar(ARequest, AResponse);
    rwPromptsRestaurar: TControladorPrompts.Restaurar(ARequest, AResponse);
    rwPromptsNuevo: TControladorPrompts.Nuevo(ARequest, AResponse);
    rwPromptsCrear: TControladorPrompts.Crear(ARequest, AResponse);
    rwConsultaAbrir: TControladorProcesos.AbrirCarpeta(ARequest, AResponse);
    rwMover: TControladorMover.Pagina(ARequest, AResponse);
    rwConsejo: TControladorConsejos.Pagina(ARequest, AResponse);
    rwMoverConfirmar: TControladorMover.Confirmar(ARequest, AResponse);
    rwEstadoAjuste: TControladorEstado.Ajustar(ARequest, AResponse);
    rwEstadoModelos: TControladorEstado.Modelos(ARequest, AResponse);
    rwEstadoGuardar: TControladorEstado.Guardar(ARequest, AResponse);
    rwEstadoConfiguracion: TControladorEstado.Configuracion(ARequest, AResponse);
    rwEstadoRafagas: TControladorEstado.Rafagas(ARequest, AResponse);
    rwA2ATarjeta: TControladorA2A.Tarjeta(ARequest, AResponse);
    rwA2AMensaje: TControladorA2A.Mensaje(ARequest, AResponse);
    rwExplorar: TControladorExplorar.Pagina(AResponse);
    rwExplorarHijos: TControladorExplorar.Hijos(ARequest, AResponse);
    rwExplorarTipo: TControladorExplorar.FijarTipo(ARequest, AResponse);
    rwFicha: TControladorFicha.Pagina(ARequest, AResponse);
    rwFichaEjecutar: TControladorFicha.Ejecutar(ARequest, AResponse);
    rwDescargaPaquete: TControladorPaquete.Descargar(ARequest, AResponse);
    rwTrabajoProgreso: TControladorProgreso.Pagina(ARequest, AResponse);
    rwTrabajoProgresoFragmento: TControladorProgreso.Fragmento(ARequest, AResponse);
    rwTrabajoProgresoTipo: TControladorProgreso.AnadirTipo(ARequest, AResponse);
    rwRamas: TControladorRamas.Listar(ARequest, AResponse);
    rwRamasConfirmar: TControladorRamas.Confirmar(ARequest, AResponse);
    rwRamasQuitar: TControladorRamas.Quitar(ARequest, AResponse);
    rwRamasIncluir: TControladorRamas.Incluir(ARequest, AResponse);
    rwTablas: TControladorTablas.Pagina(ARequest, AResponse);
    rwTablasExportar: TControladorTablas.Exportar(ARequest, AResponse);
    rwTablasBorrar: TControladorTablas.Borrar(ARequest, AResponse);
    rwTablasEditarForm: TControladorTablas.EditarFormulario(ARequest, AResponse);
    rwTablasGuardar: TControladorTablas.Guardar(ARequest, AResponse);
    rwEsquema: TControladorEsquema.Pagina(ARequest, AResponse);
    rwGlosario: TControladorAnalisisTrabajo.Glosario(ARequest, AResponse);
    rwIncorporacion: TControladorAnalisisTrabajo.Incorporacion(ARequest, AResponse);
    rwCalidad: TControladorAnalisisTrabajo.Calidad(ARequest, AResponse);
    rwMigracion: TControladorAnalisisTrabajo.Migracion(ARequest, AResponse);
    rwReglasArquitectura: TControladorAnalisisTrabajo.ReglasArquitectura(ARequest, AResponse);
    rwSentenciasWith: TControladorAnalisisTrabajo.SentenciasWith(ARequest, AResponse);
    rwDiff: TControladorDiff.Pagina(ARequest, AResponse);
    rwCsv: TControladorCsv.Lista(ARequest, AResponse);
    rwCsvVer: TControladorCsv.Ver(ARequest, AResponse);
    rwCsvPreguntar: TControladorCsv.Preguntar(ARequest, AResponse);
    rwPublicar: TControladorPublicar.Formulario(ARequest, AResponse);
    rwPublicarCrear: TControladorPublicar.Crear(ARequest, AResponse);
    rwBasesCambiar: TControladorBases.Cambiar(ARequest, AResponse);
    rwBasesCrear: TControladorBases.Crear(ARequest, AResponse);
    rwNotas: TControladorNotas.Pagina(ARequest, AResponse);
    rwNotasArchivo: TControladorNotas.DeArchivo(ARequest, AResponse);
    rwNotasGuardar: TControladorNotas.Guardar(ARequest, AResponse);
    rwNotasEliminar: TControladorNotas.Eliminar(ARequest, AResponse);
    rwArchivoEditar: TControladorBuscar.EditarArchivo(ARequest, AResponse);
    rwSalud: TControladorInformes.Salud(ARequest, AResponse);
    rwCambios: TControladorInformes.Cambios(ARequest, AResponse);
    rwProyectos: TControladorInformes.Proyectos(ARequest, AResponse);
    rwHerramientas: TControladorInformes.Herramientas(AResponse);
    rwHerramientaWeb: TControladorHerramientaWeb.Pagina(ARequest, AResponse);
    rwHerramientaWebEjecutar: TControladorHerramientaWeb.Ejecutar(ARequest, AResponse);
    rwResultadoPendiente: TControladorPaneles.Pendiente(ARequest, AResponse);
    rwEnlaces: TControladorEnlaces.Pagina(ARequest, AResponse);
    rwEnlacesGuardar: TControladorEnlaces.Guardar(ARequest, AResponse);
    rwEnlacesBorrar: TControladorEnlaces.Borrar(ARequest, AResponse);
    rwEnlacesIndexar: TControladorEnlaces.Indexar(ARequest, AResponse);
    rwAyuda: TControladorAyuda.Pagina(DefinicionesRutas, AResponse);
    rwSugerirSimbolos: TControladorSugerir.Simbolos(ARequest, AResponse);
    rwCopias: TControladorCopias.Pagina(ARequest, AResponse);
    rwCopiasDiaria: TControladorCopias.Diaria(ARequest, AResponse);
    rwCopiasDiariaVer: TControladorCopias.DiariaVer(ARequest, AResponse);
    rwCopiasDiariaRecuperar: TControladorCopias.DiariaRecuperar(ARequest, AResponse);
    rwCopiasCrear: TControladorCopias.Crear(ARequest, AResponse);
    rwCopiasEliminar: TControladorCopias.Eliminar(ARequest, AResponse);
    rwCopiasDescargar: TControladorCopias.Descargar(ARequest, AResponse);
    rwCopiasCompactar: TControladorCopias.Compactar(ARequest, AResponse);
    rwPerfil: TControladorPerfil.Pagina(ARequest, AResponse);
    rwPerfilReiniciar: TControladorPerfil.Reiniciar(ARequest, AResponse);
    rwPerfilExportar: TControladorPerfil.Exportar(ARequest, AResponse);
    rwPerfilInforme: TControladorPerfil.Informe(ARequest, AResponse);
    rwOllamaProbar: TControladorPerfil.ProbarOllama(ARequest, AResponse);
    rwProyectosWeb: TControladorProyectosWeb.Pagina(ARequest, AResponse);
    rwProyectosWebConfirmar: TControladorProyectosWeb.Confirmar(ARequest, AResponse);
    rwProyectosWebEstado: TControladorProyectosWeb.Estado(ARequest, AResponse);
    rwProyectosWebTraer: TControladorProyectosWeb.Traer(ARequest, AResponse);
    rwProyectosWebDejar: TControladorProyectosWeb.Dejar(ARequest, AResponse);
    rwRepos: TControladorRepos.Pagina(ARequest, AResponse);
    rwReposDetalle: TControladorRepos.Detalle(ARequest, AResponse);
    rwReposConfirmar: TControladorRepos.Confirmar(ARequest, AResponse);
    rwReposIniciar: TControladorRepos.Iniciar(ARequest, AResponse);
    rwReposActualizar: TControladorRepos.Actualizar(ARequest, AResponse);
    rwTrabajoFormularioEditar, rwTrabajoGuardar, rwTrabajoSoloLectura, rwTrabajoIndexar, rwTrabajoPausar,
    rwTrabajoReanudar, rwTrabajoCancelar, rwTrabajoVaciar, rwTrabajoPararVaciado, rwTrabajoEliminar, rwTrabajoRegenerar:
      begin
        if LId <= 0 then
        begin
          ResponderNoEncontrado(AResponse);
          Exit;
        end;
        case ARuta of
          rwTrabajoFormularioEditar: TControladorTrabajos.Formulario(AResponse, LId);
          rwTrabajoGuardar: TControladorTrabajos.Guardar(ARequest, AResponse, LId);
          rwTrabajoSoloLectura: if ParametroConsulta(ARequest, 'valor') = '1' then TControladorTrabajos.Ejecutar(AResponse, LId, atSoloLectura) else TControladorTrabajos.Ejecutar(AResponse, LId, atPermitirCambios);
          rwTrabajoIndexar: TControladorTrabajos.Ejecutar(AResponse, LId, atIndexar);
          rwTrabajoPausar: TControladorTrabajos.Ejecutar(AResponse, LId, atPausar);
          rwTrabajoReanudar: TControladorTrabajos.Ejecutar(AResponse, LId, atReanudar);
          rwTrabajoCancelar: TControladorTrabajos.Ejecutar(AResponse, LId, atCancelar);
          rwTrabajoVaciar: TControladorTrabajos.Ejecutar(AResponse, LId, atVaciar);
          rwTrabajoPararVaciado: TControladorTrabajos.Ejecutar(AResponse, LId, atPararVaciado);
          rwTrabajoEliminar: TControladorTrabajos.Ejecutar(AResponse, LId, atEliminar);
          rwTrabajoRegenerar: TControladorTrabajos.Ejecutar(AResponse, LId, atRegenerar);
        end;
      end;
  else
    ResponderNoEncontrado(AResponse);
  end;
end;

class procedure TEnrutadorWeb.ServirEstatico(const ARuta: string; ARequest: TWebRequest; AResponse: TWebResponse);
const
  PrefijoEstaticos = '/estaticos/';
var
  LRelativa: string;
  LBase: string;
  LArchivo: string;
  LEtag: string;
  LFlujo: TFileStream;
begin
  LRelativa := ARuta.Substring(Length(PrefijoEstaticos)).Replace('/', '\');
  LBase := TPath.GetFullPath(TAplicacion.RutaEstaticos);
  LArchivo := TPath.GetFullPath(TPath.Combine(LBase, LRelativa));

  // Impide salir de estaticos\ con '..' o rutas absolutas.
  if (LRelativa = '') or not LArchivo.StartsWith(LBase + '\', True) or not TFile.Exists(LArchivo) then
  begin
    ResponderNoEncontrado(AResponse);
    Exit;
  end;

  // no-cache: el navegador pregunta cada vez si cambió, pero si no cambió recibe un 304 vacío y no baja el archivo.
  LEtag := TCacheEstaticos.EtagDe(LArchivo);
  AResponse.SetCustomHeader('ETag', LEtag);
  AResponse.SetCustomHeader('Cache-Control', 'no-cache');
  if TCacheEstaticos.Coincide(ARequest.GetFieldByName('If-None-Match'), LEtag) then
  begin
    AResponse.StatusCode := 304;
    Exit;
  end;

  LFlujo := TFileStream.Create(LArchivo, fmOpenRead or fmShareDenyNone);
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoMime(LArchivo);
  AResponse.ContentStream := LFlujo;
  AResponse.FreeContentStream := True;
end;

class procedure TEnrutadorWeb.ResponderPaginaNoEncontrada(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  // Quien navega recibe una página con el menú y enlaces de vuelta. htmx y los clientes que no piden HTML reciben el texto corto.
  if (ARequest.GetFieldByName('HX-Request') <> '') or (Pos('text/html', ARequest.GetFieldByName('Accept')) = 0) then
  begin
    ResponderNoEncontrado(AResponse);
    Exit;
  end;
  AResponse.StatusCode := 404;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', 'Página no encontrada')
    .Replace('<!--CONTENIDO-->', '<h2>No hay ninguna página en esa dirección</h2><p>La ruta <code>' +
      TPlantillas.Escapar(ARequest.PathInfo) + '</code> no existe en esta instalación.</p>' +
      '<p><a href="/">Ir al inicio</a> · <a href="/ayuda">Ver todas las páginas</a></p>');
end;
class procedure TEnrutadorWeb.ResponderNoEncontrado(AResponse: TWebResponse);
begin
  AResponse.StatusCode := 404;
  AResponse.ContentType := 'text/plain; charset=utf-8';
  AResponse.Content := 'No encontrado';
end;

class function TEnrutadorWeb.TipoMime(const ARuta: string): string;
var
  LExtension: string;
begin
  LExtension := LowerCase(ExtractFileExt(ARuta));
  if LExtension = '.js' then
    Result := 'text/javascript; charset=utf-8'
  else if LExtension = '.css' then
    Result := 'text/css; charset=utf-8'
  else if LExtension = '.svg' then
    Result := 'image/svg+xml'
  else if LExtension = '.png' then
    Result := 'image/png'
  else if LExtension = '.ico' then
    Result := 'image/x-icon'
  else if LExtension = '.gif' then
    Result := 'image/gif'
  else if LExtension = '.html' then
    Result := TipoHtml
  else if LExtension = '.json' then
    Result := 'application/json; charset=utf-8'
  else
    Result := 'application/octet-stream';
end;

end.
