// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Tareas;

// Panel de tareas que piden las parejas: se ven las pendientes y se aprueban o rechazan desde aquí. Solo atiende
// peticiones de este ordenador (el panel está en 127.0.0.1).

interface

uses
  Web.HTTPApp;

type
  TControladorTareas = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Aprobar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Rechazar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Cancelar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure BorrarAntiguas(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Pedir(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Datos.Evaluaciones,
  MiGuguel.Datos.Parejas,
  MiGuguel.Datos.TareasGugu,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.Modulos,
  MiGuguel.Nucleo.Tareas,
  MiGuguel.Nucleo.TareasGugu,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Semantica.EvaluadorModelos,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  // Cuánto del log se muestra en el panel: el final, donde está el error.
  LogVisible = 1500;

procedure Redirigir(AResponse: TWebResponse; const ARuta: string);
begin
  AResponse.StatusCode := 303;
  AResponse.ContentType := 'text/plain; charset=utf-8';
  AResponse.SetCustomHeader('Location', ARuta);
  AResponse.Content := '';
end;

function Acciones(const ATarea: TTareaGugu): string;
begin
  // Las tareas que pedimos nosotros se aprueban en la otra máquina: aquí solo se puede pedirle que la cancele.
  if ATarea.Sentido <> TTareasGugu.SentidoRecibida then
  begin
    if (ATarea.Estado = TTareasGugu.EstadoPendiente) or (ATarea.Estado = TTareasGugu.EstadoEnCurso) then
      Exit('<form method="post" action="/tareas/cancelar" style="display:inline" ' +
        'onsubmit="return confirm(''' + TrF('¿Pedir a %s que cancele esta tarea?', [TPlantillas.Escapar(ATarea.Pareja)]) +
        ''')">' +
        '<input type="hidden" name="id" value="' + IntToStr(ATarea.Id) + '"><button type="submit">' + Tr('Cancelar') + '</button></form>');
    Exit('');
  end;
  if ATarea.Estado = TTareasGugu.EstadoEnCurso then
    Exit('<form method="post" action="/tareas/cancelar" style="display:inline" ' +
      'onsubmit="return confirm(''' + Tr('¿Cancelar la tarea en curso? Se matan sus procesos.') + ''')">' +
      '<input type="hidden" name="id" value="' + IntToStr(ATarea.Id) + '"><button type="submit">' + Tr('Cancelar') + '</button></form>');
  if ATarea.Estado <> TTareasGugu.EstadoPendiente then
    Exit('');
  // docker-limpiar borra el volumen de datos de MiGuguel: se pide confirmación antes de aprobarla.
  if ATarea.Tarea = TTareasGuguNucleo.DockerLimpiar then
    Result := '<form method="post" action="/tareas/aprobar" style="display:inline" ' +
      'onsubmit="return confirm(''' + Tr('Esta tarea borra el volumen de datos de MiGuguel (los trabajos indexados). ' +
      '¿Aprobarla?') + ''')">'
 else if (ATarea.Tarea = TTareasGuguNucleo.OllamaActualizar) or (ATarea.Tarea = TTareasGuguNucleo.OllamaActualizarCpu) then
    // No borra datos (los modelos están en un volumen), pero corta lo que use Ollama y descarga varios GB.
    Result := '<form method="post" action="/tareas/aprobar" style="display:inline" ' +
      'onsubmit="return confirm(''' + Tr('Esta tarea descarga la imagen de Ollama y reemplaza su contenedor: se corta ' +
      'lo que lo esté usando. Los modelos se conservan. ¿Aprobarla?') + ''')">'
  else
    Result := '<form method="post" action="/tareas/aprobar" style="display:inline">';
  Result := Result + '<input type="hidden" name="id" value="' + IntToStr(ATarea.Id) + '"><button type="submit">' + Tr('Aprobar') +
    '</button></form> ' +
    '<form method="post" action="/tareas/rechazar" style="display:inline">' +
    '<input type="hidden" name="id" value="' + IntToStr(ATarea.Id) + '"><button type="submit">' + Tr('Rechazar') + '</button></form>';
end;

function FilaTarea(const ATarea: TTareaGugu): string;
var
  LLog: string;
begin
  LLog := ATarea.Log;
  if Length(LLog) > LogVisible then
    LLog := Copy(LLog, Length(LLog) - LogVisible + 1, LogVisible);
  Result := '<tr><td>#' + IntToStr(ATarea.Id) + '</td><td>' + TPlantillas.Escapar(ATarea.Pareja) + '</td><td>' +
    TPlantillas.Escapar(ATarea.Tarea) + '</td><td>' + TPlantillas.Escapar(ATarea.Repo) + '</td><td><strong>' +
    TPlantillas.Escapar(ATarea.Estado) + '</strong></td><td>' + TPlantillas.Escapar(ATarea.Creada) + '</td><td>' +
    IfThen(ATarea.Codigo >= 0, IntToStr(ATarea.Codigo), '') + '</td><td>' + Acciones(ATarea) + '</td></tr>' +
    IfThen(LLog <> '', '<tr><td colspan="8" class="log"><pre>' + TPlantillas.Escapar(LLog) + '</pre></td></tr>', '');
end;

/// <summary>Formulario para pedir una tarea a una pareja. La pareja la aprueba allí; aquí solo se envía.</summary>
function FormularioPedir: string;
var
  LPareja: TPareja;
  LTarea: string;
begin
  Result := '<h2>' + Tr('Pedir una tarea') + '</h2><form method="post" action="/tareas/pedir" class="ambito">' +
    '<label>' + Tr('Pareja') + ' <select name="pareja">';
  for LPareja in TParejas.Listar do
    Result := Result + '<option value="' + TPlantillas.Escapar(LPareja.Nombre) + '">' +
      TPlantillas.Escapar(LPareja.Nombre) + '</option>';
  Result := Result + '</select></label> <label>' + Tr('Tarea') + ' <select name="tarea">';
  for LTarea in TTareasGuguNucleo.Todas do
    Result := Result + '<option value="' + LTarea + '">' + LTarea + '</option>';
  Result := Result + '</select></label> <label>' + Tr('Repositorio') +
    ' <input type="text" name="repo" value="miguguel" size="12">' +
    '</label> <button type="submit">' + Tr('Pedir') + '</button></form>';
end;

/// <summary>
/// Las evaluaciones de modelos más recientes, con enlace a cada una (/evaluar?id=N). Solo con el grupo de calidad activo, que es
/// el que tiene esa página. Es lo que se ha hecho con los modelos de Ollama, no tareas de las parejas, pero se mira aquí.
/// </summary>
function EvaluacionesRecientes: string;
var
  LEvaluaciones: TArray<TEvaluacion>;
  LEvaluacion: TEvaluacion;
  LInfo: TInfoEvaluacion;
  LEstado: string;
begin
  if not TModulos.Disponible('calidad', TAplicacion.Configuracion.Modulos) then
    Exit('');
  Result := '<h2>' + Tr('Evaluaciones de modelos') + '</h2>';
  LEvaluaciones := TEvaluaciones.Recientes(20);
  if Length(LEvaluaciones) = 0 then
    Exit(Result + '<p class="vacio">' + Tr('Todavía no se ha evaluado ningún archivo con modelos. Se lanza desde el ' +
      'visor de un archivo.') + '</p>');
  LInfo := TEvaluadorModelos.Info;
  Result := Result + '<p class="meta">' + Tr('Pone un archivo delante de varios modelos de Ollama y compara tiempos, ' +
    'errores y hallazgos. Cada una abre su informe.') + '</p><table class="tabla"><thead><tr><th>Id</th><th>' +
    Tr('Inicio') + '</th><th>' + Tr('Archivo') + '</th><th>' + Tr('Modelos') + '</th><th>' + Tr('Prompts') + '</th><th>' +
    Tr('Estado') + '</th><th></th></tr></thead><tbody>';
  for LEvaluacion in LEvaluaciones do
  begin
    LEstado := TEvaluadorModelos.EstadoVisible(LEvaluacion);
    if (LEstado = 'en marcha') and (LInfo.Modelo <> '') then
      LEstado := LEstado + ' (' + LInfo.Modelo + ')';
    Result := Result + '<tr><td>#' + IntToStr(LEvaluacion.Id) + '</td><td>' + TPlantillas.Escapar(LEvaluacion.Inicio) +
      '</td><td title="' + TPlantillas.Escapar(LEvaluacion.Ruta) + '">' + TPlantillas.Escapar(ExtractFileName(LEvaluacion.Ruta)) +
      '</td><td>' + TPlantillas.Escapar(StringReplace(LEvaluacion.Modelos, ',', ', ', [rfReplaceAll])) + '</td><td>' +
      TPlantillas.Escapar(StringReplace(LEvaluacion.Prompts, ',', ', ', [rfReplaceAll])) + '</td><td><strong>' +
      TPlantillas.Escapar(LEstado) + '</strong></td><td><a href="/evaluar?id=' + IntToStr(LEvaluacion.Id) + '">' + Tr('Ver') +
      '</a></td></tr>';
  end;
  Result := Result + '</tbody></table>';
end;

class procedure TControladorTareas.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTareas, LEnviadas: TArray<TTareaGugu>;
  LTarea: TTareaGugu;
  LCuerpo, LAviso: string;
begin
  LAviso := ParametroConsulta(ARequest, 'aviso');
  LCuerpo := '<h2>' + Tr('Tareas recibidas') + '</h2>' +
    '<p class="meta">' + Tr('Las tareas que te piden las parejas quedan pendientes hasta que las apruebes aquí. Solo ' +
    'se ejecutan las de la lista TareasGugu de MiGuguel.ini.') + '</p>' +
    IfThen(LAviso <> '', '<p class="aviso">' + TPlantillas.Escapar(LAviso) + '</p>', '');
  LCuerpo := LCuerpo + FormularioPedir;
  // Limpieza: solo borra tareas ya terminadas (las pendientes y en curso no se tocan).
  LCuerpo := LCuerpo + '<form method="post" action="/tareas/borrar-antiguas" class="ambito">' +
    Tr('Borrar las terminadas de hace más de') + ' ' +
    '<input type="number" name="horas" value="24" min="1" max="8760" style="width:6em"> ' + Tr('horas') + ' ' +
    '<button type="submit">' + Tr('Borrar') + '</button></form>';
  LTareas := TTareasGugu.Listar('', TTareasGugu.SentidoRecibida, 50);
  if Length(LTareas) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Todavía no hay tareas.') + '</p>'
  else
  begin
    LCuerpo := LCuerpo + '<table class="tabla con-log"><thead><tr><th>Id</th><th>' + Tr('Pareja') + '</th><th>' +
      Tr('Tarea') + '</th><th>' + Tr('Repositorio') + '</th><th>' + Tr('Estado') + '</th><th>' + Tr('Creada') +
      '</th><th>' + Tr('Código') + '</th><th></th></tr></thead><tbody>';
    for LTarea in LTareas do
      LCuerpo := LCuerpo + FilaTarea(LTarea);
    LCuerpo := LCuerpo + '</tbody></table>';
  end;
  LEnviadas := TTareasGugu.Listar('', TTareasGugu.SentidoEnviada, 50);
  LCuerpo := LCuerpo + '<h2>' + Tr('Tareas que pediste') + '</h2>';
  if Length(LEnviadas) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No has pedido ninguna tarea.') + '</p>'
  else
  begin
    LCuerpo := LCuerpo + '<table class="tabla con-log"><thead><tr><th>Id</th><th>' + Tr('Pareja') + '</th><th>' +
      Tr('Tarea') + '</th><th>' + Tr('Repositorio') + '</th><th>' + Tr('Estado') + '</th><th>' + Tr('Creada') +
      '</th><th>' + Tr('Código') + '</th><th></th></tr></thead><tbody>';
    for LTarea in LEnviadas do
      LCuerpo := LCuerpo + FilaTarea(LTarea);
    LCuerpo := LCuerpo + '</tbody></table>';
  end;
  LCuerpo := LCuerpo + EvaluacionesRecientes;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Tr('Tareas de las parejas'))
    .Replace('<!--CONTENIDO-->', LCuerpo);
end;

class procedure TControladorTareas.Aprobar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
  LMotivo: string;
begin
  LId := StrToIntDef(Trim(ParametroCuerpo(ARequest, 'id')), 0);
  LMotivo := TColaTareas.Aprobar(LId);
  if LMotivo <> '' then
    Redirigir(AResponse, '/tareas?aviso=' + TNetEncoding.URL.Encode(LMotivo))
  else
    Redirigir(AResponse, '/tareas?aviso=' + TNetEncoding.URL.Encode(TrF('Tarea %d aprobada: se ejecuta en segundo plano.',
      [LId])));
end;

class procedure TControladorTareas.Rechazar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
  LMotivo: string;
begin
  LId := StrToIntDef(Trim(ParametroCuerpo(ARequest, 'id')), 0);
  LMotivo := TColaTareas.Rechazar(LId);
  if LMotivo <> '' then
    Redirigir(AResponse, '/tareas?aviso=' + TNetEncoding.URL.Encode(LMotivo))
  else
    Redirigir(AResponse, '/tareas?aviso=' + TNetEncoding.URL.Encode(TrF('Tarea %d rechazada.', [LId])));
end;

class procedure TControladorTareas.Cancelar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
  LMotivo: string;
begin
  LId := StrToIntDef(Trim(ParametroCuerpo(ARequest, 'id')), 0);
  LMotivo := TColaTareas.Cancelar(LId);
  if LMotivo <> '' then
    Redirigir(AResponse, '/tareas?aviso=' + TNetEncoding.URL.Encode(LMotivo))
  else
    Redirigir(AResponse, '/tareas?aviso=' + TNetEncoding.URL.Encode(TrF('Tarea %d cancelada.', [LId])));
end;

class procedure TControladorTareas.Pedir(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTexto: string;
begin
  // La respuesta de la pareja (o el motivo del error) vuelve como aviso en la página.
  try
    TColaTareas.Pedir(Trim(ParametroCuerpo(ARequest, 'pareja')), Trim(ParametroCuerpo(ARequest, 'tarea')),
      Trim(ParametroCuerpo(ARequest, 'repo')), LTexto);
  except
    on E: Exception do
      LTexto := E.Message;
  end;
  Redirigir(AResponse, '/tareas?aviso=' + TNetEncoding.URL.Encode(LTexto));
end;

class procedure TControladorTareas.BorrarAntiguas(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LHoras, LBorradas: Integer;
begin
  // Un valor no válido cuenta como 24 horas; el rango lo marca el formulario (1 a 8760, un año).
  LHoras := StrToIntDef(Trim(ParametroCuerpo(ARequest, 'horas')), 24);
  if (LHoras < 1) or (LHoras > 8760) then
    LHoras := 24;
  LBorradas := TColaTareas.BorrarAntiguas(LHoras);
  Redirigir(AResponse, '/tareas?aviso=' + TNetEncoding.URL.Encode(TrF('%d tareas de hace más de %d horas borradas.',
    [LBorradas, LHoras])));
end;

end.
