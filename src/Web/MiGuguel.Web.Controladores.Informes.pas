// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Informes;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Páginas de informes sobre el índice: rutinas sin usos, salud de la indexación, cambios de la última indexación,
  /// proyectos de Delphi y el menú de herramientas. Todas son de solo lectura y comparten la plantilla informe.html.
  /// </summary>
  TControladorInformes = class sealed
  public
    class procedure SinUsos(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Salud(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Cambios(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Proyectos(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Herramientas(AResponse: TWebResponse); static;
  end;

implementation

uses
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Informes,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

function Esc(const ATexto: string): string;
begin
  Result := TBuscador.EscaparHtml(ATexto);
end;

procedure Responder(AResponse: TWebResponse; const ATitulo, ACuerpo: string);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Esc(ATitulo))
    .Replace('<!--CONTENIDO-->', ACuerpo);
end;

function Pagina(ARequest: TWebRequest): Integer;
begin
  Result := StrToIntDef(ParametroConsulta(ARequest, 'pagina'), 1);
  if Result < 1 then
    Result := 1;
end;

function EnlaceVer(AArchivoId, ALinea: Integer): string;
begin
  if AArchivoId <= 0 then
    Exit('');
  Result := '<a class="accion" href="/archivo/ver?id=' + IntToStr(AArchivoId);
  if ALinea > 0 then
    Result := Result + '&amp;linea=' + IntToStr(ALinea) + '#L' + IntToStr(ALinea);
  Result := Result + '">' + Tr('Ver') + '</a>';
end;

/// <summary>Formulario de ámbito (raíz y carpeta) para las páginas que lo admiten.</summary>
function FormularioAmbito(const AAccion, ARaiz, ACarpeta, AOculto, AValorOculto: string): string;
begin
  Result := '<form class="buscar-unidad" action="' + AAccion + '" method="get">' +
    '<input name="raiz" value="' + Esc(ARaiz) + '" placeholder="' + Tr('Raíz (opcional)') + '" aria-label="' + Tr('Raíz') +
    '">' +
    '<input name="carpeta" value="' + Esc(ACarpeta) + '" placeholder="' + Tr('Dentro de la carpeta (opcional)') +
    '" aria-label="' + Tr('Carpeta') + '">';
  if AOculto <> '' then
    Result := Result + '<input type="hidden" name="' + AOculto + '" value="' + Esc(AValorOculto) + '">';
  Result := Result + '<button type="submit">' + Tr('Filtrar') + '</button></form>';
end;

function Paginacion(const AUrlBase: string; APagina, ATotal, APorPagina: Integer): string;
var
  LPaginas: Integer;
begin
  LPaginas := (ATotal + APorPagina - 1) div APorPagina;
  if LPaginas <= 1 then
    Exit('');
  Result := '<div class="paginas">';
  if APagina > 1 then
    Result := Result + '<a class="accion" href="' + Esc(AUrlBase + '&pagina=' + IntToStr(APagina - 1)) + '">' + Tr('Anterior') + '</a>';
  Result := Result + '<span>' + TrF('Página %d de %d', [APagina, LPaginas]) + '</span>';
  if APagina < LPaginas then
    Result := Result + '<a class="accion" href="' + Esc(AUrlBase + '&pagina=' + IntToStr(APagina + 1)) + '">' + Tr('Siguiente') + '</a>';
  Result := Result + '</div>';
end;

function Num(AValor: Integer): string;
begin
  Result := IntToStr(AValor);
end;

{ Rutinas sin usos }

class procedure TControladorInformes.SinUsos(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LRaiz, LCarpeta, LCuerpo, LUrl: string;
  LPagina, LTotal: Integer;
  LRutinas: TArray<TRutinaSinUsos>;
  LRutina: TRutinaSinUsos;
begin
  LRaiz := Trim(ParametroConsulta(ARequest, 'raiz'));
  LCarpeta := Trim(ParametroConsulta(ARequest, 'carpeta'));
  LPagina := Pagina(ARequest);
  LRutinas := TInformes.SinUsos(LRaiz, LCarpeta, LPagina, LTotal);

  LCuerpo := '<p class="resumen">' + Tr('Rutinas que nadie llama en su trabajo: candidatas a código muerto. Una rutina ' +
    'suelta cuenta solo las llamadas desde su unidad o desde las que la usan; un método, las de todo el trabajo, y los ' +
    '<code>override</code> no salen. Es una <strong>pista, no una prueba</strong>: no ve los usos por RTTI o por nombre ' +
    'en una cadena, los manejadores de eventos de formularios que no estén indexados (añade <code>dfm</code> a las ' +
    'extensiones) ni las rutinas llamadas desde fuera del código indexado (bibliotecas, pruebas). Dos métodos con el ' +
    'mismo nombre se distinguen cuando la llamada lleva delante algo de tipo conocido (<code>LBuzon.Leer</code>, ' +
    '<code>Self.Leer</code>, <code>TFoo.Crear</code>); una llamada sin eso los salva a los dos.') + '</p>' +
    FormularioAmbito('/muertas', LRaiz, LCarpeta, '', '');

  if LTotal = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No hay rutinas sin usos en este ámbito. Si el índice es anterior a esta ' +
      'versión, reindexa los trabajos para completar las referencias.') + '</p>'
  else
  begin
    LCuerpo := LCuerpo + '<p class="resumen">' + TrF('%d rutinas, las más largas primero', [LTotal]) + '</p>' +
      '<div class="tabla-ancha"><table class="tabla"><thead><tr><th>' + Tr('Rutina') + '</th><th>' + Tr('Archivo') +
      '</th><th>' + Tr('Líneas') + '</th><th></th></tr></thead><tbody>';
    for LRutina in LRutinas do
      LCuerpo := LCuerpo + '<tr><td><strong>' + Esc(LRutina.Nombre) + '</strong></td><td class="ruta">' + Esc(LRutina.Ruta) +
        '</td><td>' + Num(LRutina.LineaInicio) + '–' + Num(LRutina.LineaFin) + ' (' +
        Num(LRutina.LineaFin - LRutina.LineaInicio + 1) + ')</td><td>' + EnlaceVer(LRutina.ArchivoId, LRutina.LineaInicio) +
        '<a class="accion" href="/buscar?q=' + TNetEncoding.URL.Encode(LRutina.Nombre) + '&amp;modo=usos">' + Tr('Usos') + '</a></td></tr>';
    LCuerpo := LCuerpo + '</tbody></table></div>';
    LUrl := '/muertas?raiz=' + TNetEncoding.URL.Encode(LRaiz) + '&carpeta=' + TNetEncoding.URL.Encode(LCarpeta);
    LCuerpo := LCuerpo + Paginacion(LUrl, LPagina, LTotal, TInformes.PorPagina);
  end;
  Responder(AResponse, Tr('Rutinas sin usos'), LCuerpo);
end;

{ Salud del índice }

function NombreMotivo(const AMotivo: string): string;
begin
  if AMotivo = 'demasiado_grande' then
    Result := Tr('Demasiado grandes')
  else if AMotivo = 'submodulo_vacio' then
    Result := Tr('Submódulos de git sin descargar')
  else if AMotivo = 'binario' then
    Result := Tr('Binarios')
  else if AMotivo = 'error' then
    Result := Tr('Con error')
  else
    Result := AMotivo;
end;

class procedure TControladorInformes.Salud(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LRaiz, LCarpeta, LMotivo, LCuerpo, LUrl: string;
  LPagina, LTotal: Integer;
  LIndexaciones: TArray<TUltimaIndexacion>;
  LIndexacion: TUltimaIndexacion;
  LResumen: TArray<TResumenIgnorados>;
  LItem: TResumenIgnorados;
  LIgnorados: TArray<TArchivoIgnorado>;
  LArchivo: TArchivoIgnorado;
  LSinSimbolos: TArray<TUnidadHuerfana>;
  LUnidad: TUnidadHuerfana;
  LCobertura: TArray<TCoberturaVectores>;
  LVector: TCoberturaVectores;
begin
  LRaiz := Trim(ParametroConsulta(ARequest, 'raiz'));
  LCarpeta := Trim(ParametroConsulta(ARequest, 'carpeta'));
  LMotivo := Trim(ParametroConsulta(ARequest, 'motivo'));
  LPagina := Pagina(ARequest);

  LCuerpo := '<p class="resumen">' + Tr('Lo que la última indexación de cada trabajo no pudo o no quiso indexar, y otras ' +
    'señales de que el índice no está completo.') + '</p>' + FormularioAmbito('/salud', LRaiz, LCarpeta, '', '');

  LCuerpo := LCuerpo + '<h2>' + Tr('Última indexación') + '</h2>';
  LIndexaciones := TInformes.Indexaciones(LRaiz);
  if Length(LIndexaciones) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No hay trabajos.') + '</p>'
  else
  begin
    LCuerpo := LCuerpo + '<div class="tabla-ancha"><table class="tabla"><thead><tr><th>' + Tr('Trabajo') + '</th><th>' +
      Tr('Estado') + '</th><th>' + Tr('Terminó') + '</th><th>' + Tr('Último error') + '</th></tr></thead><tbody>';
    for LIndexacion in LIndexaciones do
      LCuerpo := LCuerpo + '<tr><td>' + Esc(LIndexacion.Trabajo) + '</td><td>' + Esc(LIndexacion.Estado) + '</td><td>' +
        Esc(LIndexacion.FechaFin) + '</td><td class="error">' + Esc(LIndexacion.UltimoError) + '</td></tr>';
    LCuerpo := LCuerpo + '</tbody></table></div>';
  end;

  LCuerpo := LCuerpo + '<p>' + Tr('<a href="/errores">Registro de errores</a> (timeouts, archivos ilegibles o dañados)') +
    '</p>';
  LCuerpo := LCuerpo + '<h2>' + Tr('Archivos ignorados') + '</h2>';
  LResumen := TInformes.ResumenDeIgnorados(LRaiz);
  if Length(LResumen) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('La última indexación no ignoró ningún archivo con las extensiones del ' +
      'trabajo. (Los trabajos indexados antes de esta versión lo registran al volver a indexar.)') + '</p>'
  else
  begin
    LCuerpo := LCuerpo + '<ul class="motivos">';
    for LItem in LResumen do
      LCuerpo := LCuerpo + '<li><a href="/salud?raiz=' + TNetEncoding.URL.Encode(LRaiz) + '&amp;motivo=' +
        TNetEncoding.URL.Encode(LItem.Motivo) + '">' + Esc(NombreMotivo(LItem.Motivo)) + '</a> · ' + Esc(LItem.Trabajo) +
        ': <strong>' + Num(LItem.Cantidad) + '</strong></li>';
    LCuerpo := LCuerpo + '</ul>';
    LIgnorados := TInformes.Ignorados(LRaiz, LMotivo, LPagina, LTotal);
    if Length(LIgnorados) > 0 then
    begin
      LCuerpo := LCuerpo + '<div class="tabla-ancha"><table class="tabla"><thead><tr><th>' + Tr('Motivo') + '</th><th>' +
        Tr('Archivo') + '</th><th>' + Tr('Detalle') + '</th></tr></thead><tbody>';
      for LArchivo in LIgnorados do
        LCuerpo := LCuerpo + '<tr><td>' + Esc(NombreMotivo(LArchivo.Motivo)) + '</td><td class="ruta">' + Esc(LArchivo.Ruta) +
          '</td><td>' + Esc(LArchivo.Detalle) + '</td></tr>';
      LCuerpo := LCuerpo + '</tbody></table></div>';
      LUrl := '/salud?raiz=' + TNetEncoding.URL.Encode(LRaiz) + '&motivo=' + TNetEncoding.URL.Encode(LMotivo);
      LCuerpo := LCuerpo + Paginacion(LUrl, LPagina, LTotal, TInformes.PorPagina);
    end;
  end;

  LCuerpo := LCuerpo + '<h2>' + Tr('Unidades .pas sin símbolos') + '</h2>';
  LSinSimbolos := TInformes.PasSinSimbolos(LRaiz, LCarpeta);
  if Length(LSinSimbolos) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Todas las unidades indexadas tienen símbolos.') + '</p>'
  else
  begin
    LCuerpo := LCuerpo + '<p class="meta">' + TrF('Pueden estar vacías o ser solo comentarios; si no, es un fallo del ' +
      'analizador (hasta %d archivos).', [TInformes.MaxLista]) + '</p><ul class="lista-simple">';
    for LUnidad in LSinSimbolos do
      LCuerpo := LCuerpo + '<li class="ruta">' + Esc(LUnidad.Ruta) + ' ' + EnlaceVer(LUnidad.ArchivoId, 0) + '</li>';
    LCuerpo := LCuerpo + '</ul>';
  end;

  if TAplicacion.Configuracion.SemanticaActiva then
  begin
    LCuerpo := LCuerpo + '<h2>' + Tr('Cobertura de vectores') + '</h2>';
    LCobertura := TInformes.Cobertura(TAplicacion.Proveedor.NombreModelo, LRaiz);
    if Length(LCobertura) = 0 then
      LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Todavía no hay fragmentos.') + '</p>'
    else
    begin
      LCuerpo := LCuerpo + '<div class="tabla-ancha"><table class="tabla"><thead><tr><th>' + Tr('Trabajo') + '</th><th>' +
        Tr('Fragmentos') + '</th><th>' + TrF('Con vector (%s)', [Esc(TAplicacion.Proveedor.NombreModelo)]) +
        '</th><th>%</th></tr></thead><tbody>';
      for LVector in LCobertura do
        LCuerpo := LCuerpo + '<tr><td>' + Esc(LVector.Trabajo) + '</td><td>' + Num(LVector.Fragmentos) + '</td><td>' +
          Num(LVector.ConVector) + '</td><td>' + IfThen(LVector.Fragmentos > 0,
          Num(LVector.ConVector * 100 div LVector.Fragmentos) + ' %', '—') + '</td></tr>';
      LCuerpo := LCuerpo + '</tbody></table></div>';
    end;
  end;
  Responder(AResponse, Tr('Salud del índice'), LCuerpo);
end;

{ Cambios de la última indexación }

function NombreTipo(const ATipo: string): string;
begin
  if ATipo = 'nuevo' then
    Result := Tr('Nuevos')
  else if ATipo = 'modificado' then
    Result := Tr('Modificados')
  else if ATipo = 'eliminado' then
    Result := Tr('Eliminados')
  else
    Result := ATipo;
end;

/// <summary>El tipo de un cambio tal como se muestra en la tabla. Se guarda en español y solo se traduce al mostrarlo.</summary>
function TextoTipoCambio(const ATipo: string): string;
begin
  if ATipo = 'nuevo' then
    Result := Tr('nuevo')
  else if ATipo = 'modificado' then
    Result := Tr('modificado')
  else if ATipo = 'eliminado' then
    Result := Tr('eliminado')
  else
    Result := ATipo;
end;

class procedure TControladorInformes.Cambios(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LRaiz, LTipo, LCuerpo, LUrl: string;
  LPagina, LTotal: Integer;
  LResumen: TArray<TResumenCambios>;
  LItem: TResumenCambios;
  LCambios: TArray<TCambio>;
  LCambio: TCambio;
begin
  LRaiz := Trim(ParametroConsulta(ARequest, 'raiz'));
  LTipo := Trim(ParametroConsulta(ARequest, 'tipo'));
  if not MatchStr(LTipo, ['nuevo', 'modificado', 'eliminado']) then
    LTipo := '';
  LPagina := Pagina(ARequest);

  LCuerpo := '<p class="resumen">' + Tr('Qué archivos añadió, cambió o quitó la última indexación de cada trabajo. Se ' +
    'rehace en cada indexación (también en las automáticas de las carpetas vigiladas).') + '</p>' +
    FormularioAmbito('/cambios', LRaiz, '', 'tipo', LTipo);

  LResumen := TInformes.ResumenDeCambios(LRaiz);
  if Length(LResumen) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Todavía no hay cambios registrados. Se anotan en la próxima ' +
      'indexación.') + '</p>'
  else
  begin
    LCuerpo := LCuerpo + '<ul class="motivos">';
    for LItem in LResumen do
      LCuerpo := LCuerpo + '<li><a href="/cambios?raiz=' + TNetEncoding.URL.Encode(LRaiz) + '&amp;tipo=' +
        TNetEncoding.URL.Encode(LItem.Tipo) + '">' + Esc(NombreTipo(LItem.Tipo)) + '</a> · ' + Esc(LItem.Trabajo) +
        ': <strong>' + Num(LItem.Cantidad) + '</strong> <span class="meta">' + Esc(LItem.Fecha) + '</span></li>';
    LCuerpo := LCuerpo + '</ul>';

    LCambios := TInformes.Cambios(LRaiz, LTipo, LPagina, LTotal);
    if Length(LCambios) > 0 then
    begin
      LCuerpo := LCuerpo + '<p class="resumen">' + TrF('%d cambios', [LTotal]) + IfThen(LTipo <> '', ' (' +
        LowerCase(NombreTipo(LTipo)) + ')', '') + '</p><div class="tabla-ancha"><table class="tabla"><thead><tr><th>' +
        Tr('Cambio') + '</th><th>' + Tr('Archivo') + '</th><th>' + Tr('Trabajo') + '</th><th></th></tr></thead><tbody>';
      for LCambio in LCambios do
        LCuerpo := LCuerpo + '<tr><td>' + Esc(TextoTipoCambio(LCambio.Tipo)) + '</td><td class="ruta">' + Esc(LCambio.Ruta) + '</td><td>' +
          Esc(LCambio.Trabajo) + '</td><td>' + EnlaceVer(LCambio.ArchivoId, 0) + '</td></tr>';
      LCuerpo := LCuerpo + '</tbody></table></div>';
      LUrl := '/cambios?raiz=' + TNetEncoding.URL.Encode(LRaiz) + '&tipo=' + TNetEncoding.URL.Encode(LTipo);
      LCuerpo := LCuerpo + Paginacion(LUrl, LPagina, LTotal, TInformes.PorPagina);
    end;
  end;
  Responder(AResponse, Tr('Cambios de la última indexación'), LCuerpo);
end;

{ Proyectos de Delphi }

class procedure TControladorInformes.Proyectos(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LRaiz, LCarpeta, LCuerpo: string;
  LSeleccionado: Integer;
  LProyectos: TArray<TArchivoProyecto>;
  LProyecto: TArchivoProyecto;
  LMiembros: TArray<TMiembroResuelto>;
  LMiembro: TMiembroResuelto;
  LHuerfanas: TArray<TUnidadHuerfana>;
  LUnidad: TUnidadHuerfana;
begin
  LRaiz := Trim(ParametroConsulta(ARequest, 'raiz'));
  LCarpeta := Trim(ParametroConsulta(ARequest, 'carpeta'));
  LSeleccionado := StrToIntDef(ParametroConsulta(ARequest, 'id'), 0);

  LCuerpo := '<p class="resumen">' + Tr('Proyectos de Delphi indexados (<code>.dpr</code>, <code>.dpk</code>, ' +
    '<code>.dproj</code> y <code>.groupproj</code>) y las unidades que forman cada uno. Añade esas extensiones a las del ' +
    'trabajo para indexarlos.') + '</p>' + FormularioAmbito('/proyectos', LRaiz, LCarpeta, '', '');

  LProyectos := TInformes.Proyectos(LRaiz, LCarpeta);
  if Length(LProyectos) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No hay archivos de proyecto indexados.') + '</p>'
  else
  begin
    LCuerpo := LCuerpo + '<div class="tabla-ancha"><table class="tabla"><thead><tr><th>' + Tr('Proyecto') + '</th><th>' +
      Tr('Trabajo') + '</th><th>' + Tr('Unidades') + '</th><th></th></tr></thead><tbody>';
    for LProyecto in LProyectos do
      LCuerpo := LCuerpo + '<tr><td><strong>' + Esc(LProyecto.Nombre) + '</strong><br><span class="ruta">' +
        Esc(LProyecto.Ruta) + '</span></td><td>' + Esc(LProyecto.Trabajo) + '</td><td>' + Num(LProyecto.Miembros) +
        '</td><td><a class="accion" href="/proyectos?id=' + Num(LProyecto.ArchivoId) + '&amp;raiz=' +
        TNetEncoding.URL.Encode(LRaiz) + '">' + Tr('Ver unidades') + '</a></td></tr>';
    LCuerpo := LCuerpo + '</tbody></table></div>';
  end;

  if LSeleccionado > 0 then
  begin
    LMiembros := TInformes.Miembros(LSeleccionado);
    LCuerpo := LCuerpo + '<h2>' + Tr('Unidades del proyecto') + '</h2>';
    if Length(LMiembros) = 0 then
      LCuerpo := LCuerpo + '<p class="vacio">' + Tr('El proyecto no declara unidades con ruta.') + '</p>'
    else
    begin
      LCuerpo := LCuerpo + '<ul class="lista-simple">';
      for LMiembro in LMiembros do
        LCuerpo := LCuerpo + '<li class="ruta">' + Esc(LMiembro.Ruta) + IfThen(LMiembro.ArchivoId > 0, ' ' +
          EnlaceVer(LMiembro.ArchivoId, 0), ' <span class="meta">' + Tr('(no está en el índice)') + '</span>') + '</li>';
      LCuerpo := LCuerpo + '</ul>';
    end;
  end;

  LCuerpo := LCuerpo + '<h2>' + Tr('Unidades huérfanas') + '</h2>';
  if not TInformes.HayProyectos then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Sin proyectos indexados no se puede saber qué unidades están sueltas.') +
      '</p>'
  else
  begin
    LHuerfanas := TInformes.Huerfanas(LRaiz, LCarpeta);
    if Length(LHuerfanas) = 0 then
      LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Toda unidad está en algún proyecto o la usa otra unidad.') + '</p>'
    else
    begin
      LCuerpo := LCuerpo + '<p class="meta">' + TrF('Unidades que no están en ningún proyecto indexado y que ninguna otra ' +
        'unidad indexada usa (hasta %d). Pueden ser código abandonado, o usarse desde un proyecto no indexado.',
        [TInformes.MaxLista]) + '</p><ul class="lista-simple">';
      for LUnidad in LHuerfanas do
        LCuerpo := LCuerpo + '<li class="ruta">' + Esc(LUnidad.Ruta) + ' ' + EnlaceVer(LUnidad.ArchivoId, 0) + '</li>';
      LCuerpo := LCuerpo + '</ul>';
    end;
  end;
  Responder(AResponse, Tr('Proyectos de Delphi'), LCuerpo);
end;

{ Menú de herramientas }

/// <summary>Icono de trazos para el título de una tarjeta: hereda el color del texto, así sirve en modo claro y oscuro.</summary>
function Icono(const ATrazos: string): string;
begin
  Result := '<svg width="1.2em" height="1.2em" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" ' +
    'stroke-linecap="round" stroke-linejoin="round" style="vertical-align:-0.2em;margin-right:0.35em" aria-hidden="true">' +
    ATrazos + '</svg>';
end;

function Tarjeta(const AEnlace, ATitulo, ADescripcion: string): string;
begin
  Result := '<a class="tarjeta" href="' + AEnlace + '"><strong>' + ATitulo + '</strong><span>' + ADescripcion + '</span></a>';
end;

/// <summary>Un bloque de herramientas: título, una frase y sus tarjetas; nada si el perfil compilado no deja ninguna.</summary>
function Grupo(const ATitulo, ADescripcion, ATarjetas: string): string;
begin
  if ATarjetas = '' then
    Exit('');
  Result := '<section class="grupo-herramientas"><h2>' + ATitulo + '</h2><p class="resumen">' + ADescripcion +
    '</p><div class="tarjetas">' + ATarjetas + '</div></section>';
end;

class procedure TControladorInformes.Herramientas(AResponse: TWebResponse);
var
  LCuerpo: string;
begin
  LCuerpo := '<p class="resumen">' + Tr('Todo lo que MiGuguel sabe hacer además de buscar, agrupado por para qué sirve.') + '</p>' +
    Grupo(Tr('Configurar'), Tr('Por dónde empezar con la IA y los agentes.'),
      Tarjeta('/asistente', Tr('Asistente de configuración'), Tr('Qué activar y por qué, paso a paso: IA local, conexión con Claude Code y Codex, y registro de lo que hacen.'))) +
    Grupo(Tr('Qué se ha hecho'), Tr('Qué has pedido a los agentes, qué cambió en el código y por qué.'),
{$IFNDEF SIN_CALIDAD}
      Tarjeta('/atencion', Tr('Qué necesita tu atención'), Tr('De todos los repositorios a la vez: cambios sin commit, commits sin subir, encargos por revisar y código sin probar.')) +
      Tarjeta('/mis-reglas', Tr('Mis reglas'), Tr('Lo que quieres que te señale en el código o en lo que hacen los agentes, montado con bloques.')) +
      Tarjeta('/mi-dia', Tr('Mi día'), Tr('Qué pediste hoy o esta semana, qué cambió y qué quedó a medias, para leerlo o descargarlo.')) +
      Tarjeta('/buscar-todo', Tr('Buscar en todo'), Tr('Encargos, decisiones, commits, bitácora, diálogos y código a la vez, con filtros.')) +
      Tarjeta('/encargos', Tr('Encargos a los agentes'), Tr('Qué has pedido a los agentes, qué contestaron y qué archivos cambiaron, con buscador.')) +
      Tarjeta('/bitacora', Tr('Bitácora de los agentes'), Tr('Qué han hecho los agentes en los repositorios, contado por ellos y visto por el hook, con su resultado.')) +
      Tarjeta('/fallos-repetidos', Tr('Lo que siempre falla'), Tr('Los errores que salen una y otra vez, y qué se hizo la última vez que dejaron de salir.')) +
      Tarjeta('/archivos-conflictivos', Tr('Archivos conflictivos'), Tr('Los que los agentes tocan sin parar o arreglan y vuelven a fallar.')) +
{$ENDIF}
{$IFNDEF SIN_GUGULLM}
      Tarjeta('/dialogos', Tr('Diálogos'), Tr('Los encargos que archivas en GuGu y los sobres firmados entre agentes, juntos. Requiere GuguLlm=1.')) +
{$ENDIF}
{$IFNDEF SIN_REVISION}
      Tarjeta('/decisiones', Tr('Decisiones'), Tr('Por qué cambió cada archivo, con plantillas para compararlas.')) +
{$ENDIF}
      Tarjeta('/cambios', Tr('Cambios'), Tr('Qué añadió, cambió o quitó la última indexación.')) +
      Tarjeta('/recetas', Tr('Recetas'), Tr('Tus propios informes: encadena herramientas con bloques y ejecútalas sobre un trabajo.'))) +
    Grupo(Tr('Buscar y explorar'), Tr('Encontrar código y moverse por las carpetas indexadas.'),
      Tarjeta('/buscar', Tr('Buscar'), Tr('Contenido, archivos, carpetas, usos, por ejemplo, semántica y preguntas.')) +
      Tarjeta('/explorar', Icono('<path d="M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/>' +
        '<circle cx="11.5" cy="12.5" r="2.5"/><path d="m13.3 14.3 1.7 1.7"/>') + Tr('Explorar carpetas'), Tr('El árbol de carpetas indexadas, con el número de archivos.')) +
      Tarjeta('/trabajos', Tr('Trabajos'), Tr('Las carpetas indexadas, su estado y la vigilancia automática.')) +
      Tarjeta('/proyectos', Icono('<path d="M21 16V8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.73l7 4a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16z"/>' +
        '<path d="m3.3 7 8.7 5 8.7-5"/><path d="M12 22V12"/>') + Tr('Proyectos'), Tr('Unidades de cada .dpr o .dproj y unidades huérfanas.')) +
      Tarjeta('/notas', Tr('Notas y etiquetas'), Tr('Tus anotaciones sobre archivos y rutinas.')) +
      Tarjeta('/entidades', Tr('Entidades y relaciones'), Tr('Personas, organizaciones y relaciones extraídas de documentos md, txt y docx. Requiere EntidadesActivas=1.')) +
{$IFNDEF SIN_CALIDAD}
      Tarjeta('/ruta', Tr('Ruta de lectura'), Tr('Orden sugerido para leer un trabajo de código, con el resumen de cada unidad.')) +
      Tarjeta('/resumen', Tr('Ultraresumen'), Tr('Resumen de cada carpeta y del trabajo, a partir de los resúmenes de sus unidades.')) +
      Tarjeta('/carpetas/buscar', Tr('Carpetas por significado'), Tr('Busca carpetas por lo que hacen, según su ultraresumen.')) +
{$ENDIF}
{$IFNDEF SIN_IA}
      Tarjeta('/calibracion', Tr('Calibración'), Tr('Mide la calidad de la búsqueda con tus consultas.')) +
{$ENDIF}
      Tarjeta('/csv', Tr('Análisis de CSV'), Tr('Perfil de cada columna de un CSV o TSV indexado: tipos, vacíos, estadísticas, atípicos y valores más frecuentes.')) +
      Tarjeta('/multimedia', Tr('Multimedia'), Tr('Imágenes, vídeos y sonidos de la carpeta de un trabajo, con reproductor.'))) +
{$IFNDEF SIN_CALIDAD}
    Grupo(Tr('Estructura del código'), Tr('Cómo se relacionan las unidades, qué pasa si cambian y qué sobra.'),
      Tarjeta('/dependencias', Tr('Dependencias'), Tr('Qué unidades usa una unidad y cuáles la usan, con grafo.')) +
      Tarjeta('/capas', Tr('Capas de la arquitectura'), Tr('Qué capa usa a cuál, y las unidades que van hacia arriba.')) +
      Tarjeta('/arbol-clases', Icono('<rect x="9" y="2" width="6" height="5" rx="1"/><rect x="2" y="17" width="6" height="5" rx="1"/>' +
        '<rect x="16" y="17" width="6" height="5" rx="1"/><path d="M12 7v5"/><path d="M5 17v-2a2 2 0 0 1 2-2h10a2 2 0 0 1 2 2v2"/>') + Tr('Árbol de clases'), Tr('Herencia de las clases de un trabajo, con su archivo y su línea.')) +
      Tarjeta('/llamadas', Tr('Llamadas entre rutinas'), Tr('Diagrama de quién llama a quién desde una rutina, hasta 6 niveles.')) +
      Tarjeta('/relaciones', Tr('Relaciones entre clases'), Tr('Qué clases nombra cada una en su código, sin contar la herencia.')) +
      Tarjeta('/semantica', Tr('Mapa semántico'), Tr('Archivos agrupados por lo que hacen, y los más parecidos a cada uno aunque no se usen entre sí.')) +
      Tarjeta('/impacto/archivo', Tr('Impacto de un archivo'), Tr('Qué archivos y tests dependen de un archivo.')) +
      Tarjeta('/reglas', Tr('Reglas del proyecto'), Tr('Incumplimientos de CLAUDE.md detectables en el índice.')) +
      Tarjeta('/analisis', Tr('Estadísticas del código'), Tr('Líneas, rutinas más largas, clases grandes y tamaños.')) +
      Tarjeta('/muertas', Tr('Rutinas sin usos'), Tr('Candidatas a código muerto.')) +
      Tarjeta('/zombis', Icono('<path d="M12 2.5a7.5 7.5 0 0 0-7.5 7.5c0 2.6 1.3 4.4 3 5.4V17a2 2 0 0 0 2 2h5a2 2 0 0 0 2-2v-1.6c1.7-1 3-2.8 3-5.4A7.5 7.5 0 0 0 12 2.5z"/>' +
        '<path d="m8.6 8.6 2.4 2.4m0-2.4-2.4 2.4"/><path d="m13 8.6 2.4 2.4m0-2.4-2.4 2.4"/>' +
        '<path d="M9 16.5l1.2-1.2 1.2 1.2 1.2-1.2 1.2 1.2 1.2-1.2"/><path d="M10.5 2.9v2.2m3-2.2v2.2"/>' +
        '<path d="M9.8 21.5h4.4"/>') + Tr('Archivos zombi'), Tr('Archivos sin cambios, sin tests y con rutinas sin usos.')) +
      Tarjeta('/usos-compilador', Tr('Usos sobrantes (compilador)'), Tr('Cláusulas uses que el compilador no necesita, del último informe de comprobar_usos.'))) +
    Grupo(Tr('Duplicados y similitud'), Tr('Copias exactas, rutinas y tipos parecidos, carpetas gemelas.'),
      Tarjeta('/repetidos', Tr('Tipos repetidos'), Tr('Clases y tipos con el mismo nombre en varias unidades, con filtros por tipo, longitud y código igual.')) +
      Tarjeta('/duplicados', Tr('Duplicados'), Tr('Copias exactas y rutinas muy parecidas.')) +
      Tarjeta('/suma', Tr('Suma de unidades'), Tr('Valora si varias unidades se pueden juntar en una sola sin choques, y qué hay que cambiar.')) +
      Tarjeta('/gemelas', Tr('Carpetas gemelas'), Tr('Carpetas con archivos del mismo nombre, iguales o muy parecidos.')) +
      Tarjeta('/parcelas', Tr('Carpetas duplicadas'), Tr('Carpetas con contenido idéntico en los trabajos de parcelas. Permite quitar copias.')) +
      Tarjeta('/parcelas/vacias', Tr('Carpetas vacías'), Tr('Ramas sin archivos en los trabajos de parcelas. Se quitan enteras.')) +
      Tarjeta('/parcelas/cubiertas', Tr('Carpetas cubiertas'), Tr('Carpetas cuyos archivos tienen todos copia en otro sitio, aunque esté repartida: se pueden quitar sin perder nada.')) +
      Tarjeta('/compartido', Tr('Código compartido'), Tr('Carpetas con el mismo contenido en varios trabajos de parcelas.'))) +
{$ENDIF}
{$IFNDEF SIN_GUGULLM}
    Grupo(Tr('GuGu-LLM'), Tr('Sobres firmados entre dos partes; con GuguLlmCifrado=1, además cifrados (AES-256-GCM). Requiere GuguLlm=1.'),
      Tarjeta('/sobres-gugu', Tr('Sobres de GuGu-LLM'), Tr('Crea sesiones, únete a la de otra parte (con su clave), envía y lee sobres, emite tokens. La clave la ves solo aquí.')) +
      Tarjeta('/auditoria-gugu', Tr('Auditoría de GuGu-LLM'), Tr('Sesiones, sobres enviados, recibidos y rechazados, y si la cadena de hashes sigue íntegra. Descarga JSON o NDJSON.'))) +
{$ENDIF}
{$IFNDEF SIN_ATLAS}
    Grupo(Tr('Atlas (plugin)'), Tr('Linter de Delphi opcional con las reglas que acertaron sobre MiGuguel. Hay que activarlo en /estado.'),
      Tarjeta('/atlas', Tr('Revisión con Atlas'), Tr('Usos sobrantes, lecturas sin codificación, IfThen con efectos y SQL sin WHERE, con archivo y línea. Solo lee.'))) +
{$ENDIF}
{$IFNDEF SIN_PASTREE}
    Grupo(Tr('pastree (plugin)'), Tr('Índice semántico de Delphi opcional: usos por identidad de símbolo, no por texto. Hay que activarlo en /estado.'),
      Tarjeta('/pastree', Tr('Referencias e impacto con pastree'), Tr('Cada uso de un símbolo, quién lo llama, qué alcanza un cambio, los eventos rotos de un formulario y qué se recompila. Solo lee.'))) +
{$ENDIF}
{$IFNDEF SIN_DOCUMENTACION}
    Grupo(Tr('Documentación'), Tr('Arquitectura de cada trabajo, para leerla o compartirla.'),
      Tarjeta('/documentacion', Tr('Documentación'), Tr('Arquitectura de un trabajo en Markdown, por capas.'))) +
{$ENDIF}
    Grupo(Tr('Calidad y revisión'), Tr('Qué conviene revisar, qué queda por resolver y qué archivos van juntos.'),
{$IFNDEF SIN_CALIDAD}
      Tarjeta('/antes-del-commit', Tr('Antes del commit'), Tr('Qué rutinas cambiaron, qué pruebas lo cubren, qué preguntar al revisarlo y si se puede confirmar. Propone el mensaje.')) +
      Tarjeta('/planificar', Tr('Planificar un cambio'), Tr('Describe lo que quieres hacer: los pasos, dónde va el código nuevo y ejemplos de uso.')) +
      Tarjeta('/mapas', Tr('Mapas del proyecto'), Tr('Pantallas y sus eventos, tablas SQL que usa el código y el carnet del proyecto.')) +
      Tarjeta('/historia', Tr('Historia y pruebas'), Tr('Tendencias y cobertura de un trabajo; pruebas y esqueleto de una unidad; rastro de una rutina.')) +
      Tarjeta('/mantenimiento', Tr('Mantenimiento de un trabajo'), Tr('Cuánto tardará reindexar, historial de resúmenes repetido y volver a analizar el código.')) +
      Tarjeta('/seguridad', Tr('Seguridad y codificación'), Tr('Secretos escritos en el código y .pas con acentos sin BOM, con botón para corregirlos.')) +
      Tarjeta('/hallazgos', Tr('Hallazgos por unidad'), Tr('Lo que los detectores han visto en cada unidad, con su cita, para revisar y marcar. Son pistas.')) +
      Tarjeta('/pendientes', Tr('Pendientes'), Tr('Comentarios TODO, FIXME, HACK, XXX y BUG.')) +
      Tarjeta('/comprobaciones', Tr('Comprobaciones'), Tr('Lanza los scripts de comprobación del proyecto y muestra su resultado.')) +
      Tarjeta('/borrador-revision', Tr('Borrador de revisión'), Tr('Qué cambia en la última indexación, qué revisar y en qué orden leerlo. Descarga Markdown.')) +
      Tarjeta('/riesgo', Tr('Mapa de riesgo de cambio'), Tr('Qué carpetas conviene revisar antes de tocar algo, por dependencias, cambios y deriva.')) +
      Tarjeta('/boletin', Tr('Boletín de cambios'), Tr('Qué ha cambiado en los ultraresúmenes de un trabajo en los últimos días. Descarga Markdown.')) +
      Tarjeta('/evolucion', Tr('Evolución'), Tr('Cómo crece cada trabajo, por fotografías de cada indexación.')) +
      Tarjeta('/calor', Tr('Mapa de calor'), Tr('Carpetas con más cambios en los últimos días.')) +
{$ENDIF}
{$IFNDEF SIN_REVISION}
      Tarjeta('/cochange', Tr('Archivos que cambian juntos'), Tr('Si tocas uno, mira también los que suelen cambiar con él.')) +
{$ENDIF}
      '') +
    Grupo(Tr('Mantenimiento de datos'), Tr('Lo archivado, las copias y el estado del índice.'),
{$IFNDEF SIN_CALIDAD}
      Tarjeta('/archivados', Tr('Archivados'), Tr('Lo archivado, con su registro, para devolverlo a su sitio.')) +
{$ENDIF}
      Tarjeta('/ramas', Tr('Ramas quitadas'), Tr('Carpetas quitadas del índice, y cómo volver a incluirlas.')) +
      Tarjeta('/salud', Tr('Salud del índice'), Tr('Archivos ignorados, errores y cobertura de vectores.')) +
      Tarjeta('/utilidades', Tr('Utilidades'), Tr('Indexar una carpeta, ver los trabajos y su estado, y archivar los archivos marcados.')) +
      Tarjeta('/copias', Tr('Copias de seguridad'), Tr('La copia diaria de tus datos, y copias completas de la base.')) +
      Tarjeta('/esquema', Tr('Esquema de datos'), Tr('Registros de cada tabla, sus campos y las relaciones entre ellas. Solo lectura.')) +
      Tarjeta('/glosario', Tr('Glosario'), Tr('Vocabulario del proyecto: clases, records e interfaces, de los más usados a los menos.')) +
      Tarjeta('/incorporacion', Tr('Incorporación'), Tr('Documento para entrar en un proyecto ajeno: tamaño, por dónde empezar y capas.')) +
      Tarjeta('/calidad', Tr('Calidad'), Tr('Puntos de entrada, unidades sin prueba, código difícil y unidades «dios».')) +
      Tarjeta('/migracion', Tr('Migración'), Tr('Inventario para migrar a otro lenguaje: unidades y dependencias externas agrupadas.')) +
      Tarjeta('/reglas-arquitectura', Tr('Reglas de arquitectura'), Tr('Comprueba las reglas de reglas-arquitectura.txt contra las dependencias indexadas.')) +
      Tarjeta('/sentencias-with', Tr('Sentencias with'), Tr('Dónde usa with el código Delphi, primero las que más cuesta leer. Solo informa.')) +
      Tarjeta('/estilo', Tr('Estilo'), Tr('Nombres, bloques comentados, excepciones vacías, aridad, constantes repetidas y más, una pestaña por revisión.')) +
      Tarjeta('/comparar', Tr('Comparar trabajos'), Tr('Qué archivos solo están en uno de dos trabajos, cuáles difieren y cuál tiene más archivos recientes.')) +
      Tarjeta('/tablas', Tr('Editor de tablas'), Tr('Filtra, exporta y consulta las tablas del índice. Solo lectura, salvo los datos del usuario.')) +
      Tarjeta('/proyectos-web', Tr('Buscar proyectos Pascal'), Tr('Busca en GitHub y trae el proyecto que elijas para buscar en su código. Apagado de fábrica.')) +
      Tarjeta('/repos', Tr('Repositorios git'), Tr('Estado de los repositorios de las carpetas indexadas, con crear y actualizar con confirmación.')) +
      Tarjeta('/descargas/paquete', Tr('Descargar instalador'), Tr('Paquete para instalar MiGuguel en otro ordenador.'))) +
    Grupo(Tr('Proyectos nuevos'), Tr('Crea proyectos mínimos con las unidades de MiGuguel que necesitan.'),
      Tarjeta('/publicar', Tr('Publicar repositorio'), Tr('Crea un repositorio nuevo y limpio de MiGuguel, con solo las partes que elijas.')) +
      Tarjeta('/tuguguel', '<svg width="1.2em" height="1.2em" viewBox="0 0 24 24" fill="none" stroke="#e8590c" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" style="vertical-align:-0.2em;margin-right:0.25em" aria-hidden="true"><path d="M4.5 16.5c-1.5 1.26-2 5-2 5s3.74-.5 5-2c.71-.84.7-2.13-.09-2.91a2.18 2.18 0 0 0-2.91-.09z"/><path d="m12 15-3-3a22 22 0 0 1 2-3.95A12.88 12.88 0 0 1 22 2c0 2.72-.78 7.5-6 11a22.35 22.35 0 0 1-4 2z"/><path d="M9 12H4s.55-3.03 2-4c1.62-1.08 5 0 5 0"/><path d="M12 15v5s3.03-.55 4-2c1.08-1.62 0-5 0-5"/></svg> TuGuguel', Tr('Asistente para crear un proyecto mínimo, compilarlo y ver el resultado. Eliges los grupos que quieras.'))) +
{$IFNDEF SIN_EQUIPO}
    Grupo(Tr('Equipo'), Tr('Emparejar con otros MiGuguel de la red local y pedirles tareas.'),
      Tarjeta('/parejas', Tr('Parejas'), Tr('Emparejar con otros MiGuguel de la red local y ver su estado.')) +
      Tarjeta('/parejas/buscar', Tr('Buscar en las parejas'), Tr('Busca código en este ordenador y en los emparejados.')) +
      Tarjeta('/tareas', Tr('Tareas'), Tr('Pedir tareas a otras parejas, y ver las evaluaciones de modelos y las tareas recibidas.'))) +
{$ENDIF}
{$IFNDEF SIN_API}
    Grupo(Tr('API para scripts'), Tr('Búsqueda, usos y dependencias en JSON, y su documentación interactiva.'),
      Tarjeta('/api', Tr('API JSON'), Tr('Búsqueda, usos y dependencias en JSON para scripts.')) +
      Tarjeta('/estaticos/swagger/index.html', Tr('Swagger de la API'), Tr('Documentación interactiva de la API, con pruebas en vivo.'))) +
{$ENDIF}
    Grupo(Tr('Sistema y diagnóstico'), Tr('Estado de la aplicación, sus procesos, sus registros y la ayuda.'),
      Tarjeta('/estado', Tr('Estado'), Tr('Diagnóstico de la aplicación, la base de datos y Ollama.')) +
      Tarjeta('/herramienta', Tr('Todas las herramientas MCP'), Tr('Cada herramienta con un formulario hecho de sus parámetros: las que leen se ejecutan, las que escriben piden confirmación.')) +
      Tarjeta('/procesos', Tr('Procesos IA'), Tr('Consultas por lotes con su estado, modelo en uso y avisos del buzón de Claude Code.')) +
      Tarjeta('/perfil', Tr('Perfil de ejecución'), Tr('Tiempos y llamadas de la indexación, la IA y los análisis largos.')) +
      Tarjeta('/log', Tr('Registro'), Tr('Avisos, errores y pasos lentos del servidor.')) +
{$IFNDEF SIN_CALIDAD}
      Tarjeta('/errores', Tr('Registro de errores'), Tr('Timeouts de Ollama, archivos ilegibles o dañados, fallos de la web.')) +
      Tarjeta('/uso-mcp', Tr('Uso y auditoría del MCP'), Tr('Qué han llamado Claude Code, Codex y otros clientes: riesgo, resultado, tiempo y herramientas sin usar.')) +
{$ENDIF}
      Tarjeta('/enlaces', Tr('Enlaces'), Tr('Enlaces por temas: herramientas y plataformas, Delphi y IA.')) +
      Tarjeta('/ayuda', Tr('Ayuda de rutas'), Tr('Todas las páginas, acciones, parciales y API de esta instalación, con su descripción.')) +
      Tarjeta('/ayuda-delphi', Tr('Ayuda de Delphi'), Tr('La ayuda que se instala con Delphi, sin conexión: busca una clase o una rutina y lee su página.')) +
      Tarjeta('/manual', Tr('Manual'), Tr('Guía de uso, manual para programadores y el libro.')));
  Responder(AResponse, Tr('Herramientas'), LCuerpo);
end;

end.
