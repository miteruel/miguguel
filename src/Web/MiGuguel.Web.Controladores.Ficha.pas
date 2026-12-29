// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Ficha;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Página /ficha?carpeta=ID: comandos de instalación, compilación y arranque, requisitos, licencia y avisos de
  /// salud de una carpeta indexada. La carpeta se identifica por su id; la ruta sale de la base. Los comandos se
  /// muestran para copiarlos: MiGuguel no los ejecuta.
  /// </summary>
  TControladorFicha = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>
    /// POST /ficha/ejecutar (carpeta, indice, linea): ejecuta en segundo plano un comando de la ficha. Solo si
    /// PermitirEjecucion=1, y solo si el índice y el texto coinciden con la lista que se lee del disco ahora.
    /// </summary>
    class procedure Ejecutar(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Arbol,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Datos.TiposManuales,
  MiGuguel.Semantica.FueraDeLugar,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.Ejecucion,
  MiGuguel.Nucleo.FichaProyecto,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorFicha = '<!--FICHA-->';

function Esc(const ATexto: string): string;
begin
  Result := TBuscador.EscaparHtml(ATexto);
end;

function Lista(const AElementos: TArray<string>; const AClase: string): string;
var
  LElemento: string;
begin
  if Length(AElementos) = 0 then
    Exit('<p class="vacio">' + Tr('Ninguno detectado.') + '</p>');
  Result := '<ul class="' + AClase + '">';
  for LElemento in AElementos do
    Result := Result + '<li>' + Esc(LElemento) + '</li>';
  Result := Result + '</ul>';
end;

/// <summary>Avisos con su clase CSS: los «AVISO:» en rojo, lo demás informativo.</summary>
function ListaSalud(const AAvisos: TArray<string>): string;
var
  LAviso, LClase: string;
begin
  if Length(AAvisos) = 0 then
    Exit('<p class="vacio">' + Tr('Sin avisos.') + '</p>');
  Result := '<ul class="salud">';
  for LAviso in AAvisos do
  begin
    if TFichaProyectos.EsAviso(LAviso) then
      LClase := 'aviso-salud'
    else
      LClase := 'info-salud';
    Result := Result + '<li class="' + LClase + '">' + Esc(LAviso) + '</li>';
  end;
  Result := Result + '</ul>';
end;

/// <summary>
/// Botón para ejecutar un comando. Envía el índice y el texto que se ve: el servidor los vuelve a leer del disco
/// y solo ejecuta si coinciden. El cliente nunca envía una ruta ni un comando nuevo.
/// </summary>
function FormularioEjecucion(AId, AIndice: Integer; const AComando: TComandoProyecto): string;
begin
  Result := '<form method="post" action="/ficha/ejecutar" ' +
    'onsubmit="return confirm(''' + Tr('¿Ejecutar este comando en la carpeta del proyecto?') + ''');">' +
    '<input type="hidden" name="carpeta" value="' + IntToStr(AId) + '">' +
    '<input type="hidden" name="indice" value="' + IntToStr(AIndice) + '">' +
    '<input type="hidden" name="linea" value="' + Esc(AComando.Linea) + '">' +
    '<button type="submit">' + Tr('Ejecutar') + '</button></form>';
end;

function TablaComandos(const AComandos: TArray<TComandoProyecto>; AId: Integer; APermitido: Boolean): string;
var
  LComando: TComandoProyecto;
  LIndice: Integer;
begin
  if Length(AComandos) = 0 then
    Exit('<p class="vacio">' + Tr('No se encontraron comandos en los archivos de la carpeta.') + '</p>');
  Result := '<table class="tabla comandos"><thead><tr><th>' + Tr('Para') + '</th><th>' + Tr('Comando') + '</th>' +
    IfThen(APermitido, '<th></th>', '') + '</tr></thead><tbody>';
  LIndice := 0;
  for LComando in AComandos do
  begin
    Result := Result + '<tr><td>' + Esc(LComando.Etiqueta) + '</td><td><code>' + Esc(LComando.Linea) + '</code></td>';
    if APermitido then
      Result := Result + '<td>' + FormularioEjecucion(AId, LIndice, LComando) + '</td>';
    Result := Result + '</tr>';
    Inc(LIndice);
  end;
  Result := Result + '</tbody></table>';
  if APermitido then
    Result := Result + '<p class="resumen">' + Tr('Los comandos salen de los archivos del proyecto. Se ejecutan en su ' +
      'carpeta, en segundo plano, durante cinco minutos como máximo.') + '</p>'
  else
    Result := Result + '<p class="resumen">' + Tr('Cópialos y ejecútalos en una terminal. Para que MiGuguel los ' +
      'ejecute, pon <code>PermitirEjecucion=1</code> en MiGuguel.ini.') + '</p>';
end;

/// <summary>Estado del último comando: en curso (la página se recarga sola) o su resultado.</summary>
function SeccionEjecucion(AId: Integer): string;
var
  LEstado: TEstadoEjecucion;
begin
  LEstado := TEjecuciones.Estado(AId);
  if LEstado.Linea = '' then
    Exit('');
  if LEstado.Activa then
    Result := '<section class="ejecucion"><h3>' + Tr('En curso') + '</h3><p>' + TrF('Ejecutando <code>%s</code> ' +
      'desde las %s.', [Esc(LEstado.Linea), FormatDateTime('hh:nn:ss', LEstado.Inicio)]) + '</p>' +
      '<script>setTimeout(function(){location.reload();}, 3000);</script></section>'
  else
    Result := '<section class="ejecucion"><h3>' + Tr('Último resultado') + '</h3><p><code>' + Esc(LEstado.Linea) +
      '</code>: ' + IfThen(LEstado.Codigo = 0, Tr('terminó bien (código 0).'), TrF('terminó con código %d.',
      [LEstado.Codigo])) +
      '</p><pre>' + Esc(LEstado.Salida) + '</pre></section>';
end;

function Cabecera(const ANombre, ARuta: string; const ATipoManual: string; const ATipos: TArray<string>): string;
begin
  Result := '<h2>' + Esc(ANombre) + '</h2><p class="ruta">' + Esc(ARuta) + '</p>';
  if ATipoManual <> '' then
    Result := Result + '<p class="resumen">' + TrF('Tipo asignado a mano: <strong>%s</strong>', [Esc(ATipoManual)]) +
      '</p>';
  if Length(ATipos) > 0 then
    Result := Result + '<p class="resumen">' + TrF('Tipo detectado: %s', [Esc(string.Join(', ', ATipos))]) + '</p>'
  else
    Result := Result + '<p class="resumen">' + Tr('No se detecta un proyecto en esta carpeta.') + '</p>';
end;

function TrabajoDeCarpeta(AIdCarpeta: Integer): Integer;
begin
  Result := TRepositorioTrabajos.DeCarpeta(TFabricaConexiones.Conexion, AIdCarpeta);
end;

function SeccionFueraDeLugar(AIdCarpeta: Integer; const ARuta: string): string;
const
  MinimoUnidades = 4;
  MaximoUnidades = 500;
var
  LModelo, LLista: string;
  LTrabajo: Integer;
  LFuera: TArray<TUnidadFueraDeLugar>;
  LUnidad: TUnidadFueraDeLugar;
  LEsta: Boolean;
begin
  Result := '<section><h3>' + Tr('Unidades fuera de lugar') + '</h3>';
  LModelo := TAplicacion.Configuracion.OllamaModelo;
  if LModelo = '' then
    Exit(Result + '<p class="vacio">' + Tr('Hace falta SemanticaActiva=1, ResumenesActivos=1 y OllamaModelo para ' +
      'comparar los resúmenes.') + '</p></section>');
  LTrabajo := TrabajoDeCarpeta(AIdCarpeta);
  LFuera := TFueraDeLugar.Buscar(TFabricaConexiones.Conexion, LModelo, LTrabajo, MinimoUnidades, MaximoUnidades);
  LLista := '';
  LEsta := False;
  for LUnidad in LFuera do
    if SameText(LUnidad.CarpetaRuta, ARuta) then
    begin
      LEsta := True;
      LLista := LLista + '<li><a href="/archivo/ver?id=' + IntToStr(LUnidad.ArchivoId) + '">' + Esc(LUnidad.Ruta) +
        '</a> · ' + TrF('parecido %s', [FormatFloat('0.00', LUnidad.Similitud, TFormatSettings.Invariant)]);
      if LUnidad.MejorCarpeta <> '' then
        LLista := LLista + ' · ' + TrF('encaja mejor en <a href="/ficha?carpeta=%d">%s</a> (%s)',
          [LUnidad.MejorCarpetaId, Esc(LUnidad.MejorCarpeta), FormatFloat('0.00', LUnidad.SimilitudMejor,
          TFormatSettings.Invariant)])
      else
        LLista := LLista + ' · ' + Tr('ninguna carpeta le encaja mejor');
      if LUnidad.MejorCarpetaId > 0 then
        LLista := LLista + ' · <a href="/mover?archivo=' + IntToStr(LUnidad.ArchivoId) + '&amp;carpeta=' +
          IntToStr(LUnidad.MejorCarpetaId) + '">' + Tr('Mover a la carpeta sugerida') + '</a>';
      LLista := LLista + '</li>';
    end;
  if not LEsta then
    Exit(Result + '<p class="vacio">' + TrF('Ninguna unidad de esta carpeta se aparta del resto. Hace falta que la ' +
      'carpeta tenga al menos %d unidades con resumen vectorizado.', [MinimoUnidades]) + '</p></section>');
  Result := Result + '<ul class="lista">' + LLista + '</ul></section>';
end;

class procedure TControladorFicha.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LCarpeta: TCarpetaArbol;
  LFicha: TFichaProyecto;
  LCuerpo: string;
begin
  if not TArbolExplorar.Carpeta(StrToIntDef(ParametroConsulta(ARequest, 'carpeta'), 0), LCarpeta) then
  begin
    AResponse.StatusCode := 404;
    AResponse.ContentType := TipoHtml;
    AResponse.Content := TPlantillas.Renderizar('ficha.html').Replace(MarcadorFicha,
      '<p class="aviso">' + Tr('Esa carpeta no está en el índice. Vuelve al <a href="/explorar">navegador de ' +
      'carpetas</a>.') + '</p>');
    Exit;
  end;

  LFicha := TFichaProyectos.Leer(LCarpeta.Ruta);
  LCuerpo := Cabecera(LCarpeta.Nombre, LCarpeta.Ruta, TTiposManuales.Obtener(LCarpeta.Ruta),
    LFicha.Deteccion.Tipos);
  if not LFicha.Deteccion.Existe then
    LCuerpo := LCuerpo + '<p class="aviso">' + Tr('La carpeta ya no existe en disco. Reindexa el trabajo o quítala del ' +
      'índice.') + '</p>'
  else
  begin
    LCuerpo := LCuerpo + '<section><h3>' + Tr('Comandos') + '</h3>' + TablaComandos(LFicha.Comandos, LCarpeta.Id,
      TAplicacion.Configuracion.PermitirEjecucion) + '</section>' + SeccionEjecucion(LCarpeta.Id) +
      '<section><h3>' + Tr('Requisitos') + '</h3>' + Lista(LFicha.Requisitos, 'requisitos') + '</section>' +
      '<section><h3>' + Tr('Licencia') + '</h3><p>' + Esc(LFicha.Licencia) + '</p></section>' +
      '<section><h3>' + Tr('Salud') + '</h3>' + ListaSalud(LFicha.Salud) + '</section>' +
      SeccionFueraDeLugar(LCarpeta.Id, LCarpeta.Ruta);
  end;

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('ficha.html').Replace(MarcadorFicha, LCuerpo);
end;

class procedure TControladorFicha.Ejecutar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LCarpeta: TCarpetaArbol;
  LComandos: TArray<TComandoProyecto>;
  LId, LIndice: Integer;
  LLinea, LMotivo: string;
begin
  AResponse.ContentType := 'text/plain; charset=utf-8';
  if not TAplicacion.Configuracion.PermitirEjecucion then
  begin
    AResponse.StatusCode := 403;
    AResponse.Content := Tr('La ejecución de comandos está desactivada. Pon PermitirEjecucion=1 en MiGuguel.ini y ' +
      'reinicia el servidor.');
    Exit;
  end;

  LId := StrToIntDef(ParametroCuerpo(ARequest, 'carpeta'), 0);
  if not TArbolExplorar.Carpeta(LId, LCarpeta) then
  begin
    AResponse.StatusCode := 404;
    AResponse.Content := Tr('Esa carpeta no está en el índice.');
    Exit;
  end;

  // El comando se vuelve a leer del disco: lo que llega del formulario solo sirve para comprobarlo.
  LIndice := StrToIntDef(ParametroCuerpo(ARequest, 'indice'), -1);
  LLinea := ParametroCuerpo(ARequest, 'linea');
  LComandos := TFichaProyectos.Comandos(LCarpeta.Ruta);
  if (LIndice < 0) or (LIndice > Integer(High(LComandos))) or (LComandos[LIndice].Linea <> LLinea) then
  begin
    AResponse.StatusCode := 400;
    AResponse.Content := Tr('La lista de comandos ha cambiado desde que abriste la ficha. Recárgala y vuelve a ' +
      'intentarlo.');
    Exit;
  end;

  if not TEjecuciones.Iniciar(LId, LCarpeta.Ruta, LLinea, LMotivo) then
  begin
    AResponse.StatusCode := 409;
    AResponse.Content := LMotivo;
    Exit;
  end;

  // Tras lanzarlo se vuelve a la ficha, que muestra el estado y se actualiza mientras corre.
  AResponse.StatusCode := 303;
  AResponse.SetCustomHeader('Location', '/ficha?carpeta=' + IntToStr(LId));
  AResponse.Content := '';
end;

end.
