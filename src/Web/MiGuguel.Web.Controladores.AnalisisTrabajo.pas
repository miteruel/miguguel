// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.AnalisisTrabajo;

// Páginas de análisis de un trabajo que antes solo existían en MCP: /glosario, /incorporacion, /calidad, /migracion y
// /reglas-arquitectura; y /sentencias-with. Solo leen. Los datos y los textos salen de MiGuguel.Busqueda.*; aquí solo se presentan.
// Cada página tiene una función Contenido* que devuelve solo el HTML del cuerpo, para probarla sin la plantilla.

interface

uses
  Web.HTTPApp,
  MiGuguel.Datos.Trabajos;

type
  /// <summary>Páginas de análisis de un trabajo. Todas son de solo lectura.</summary>
  TControladorAnalisisTrabajo = class sealed
  public
    class procedure Glosario(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Incorporacion(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Calidad(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Migracion(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure ReglasArquitectura(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure SentenciasWith(ARequest: TWebRequest; AResponse: TWebResponse); static;

    /// <summary>
    /// Cuerpo de la página para elegir trabajo: AFrase (la invitación entera, ya traducida) y un enlace por trabajo
    /// indexado a ARuta.
    /// </summary>
    class function ContenidoSelector(const ARuta, AFrase: string): string; static;
    /// <summary>Cuerpo de /incorporacion para un trabajo.</summary>
    class function ContenidoIncorporacion(const ATrabajo: TTrabajo): string; static;
    /// <summary>Cuerpo de /migracion para un trabajo.</summary>
    class function ContenidoMigracion(const ATrabajo: TTrabajo): string; static;
    /// <summary>Cuerpo de /reglas-arquitectura para un trabajo.</summary>
    class function ContenidoReglas(const ATrabajo: TTrabajo): string; static;
    /// <summary>
    /// Cuerpo de /sentencias-with para un trabajo o, con AArchivoId, para uno de sus archivos. AOcultar: carpetas que no se
    /// enseñan, separadas por comas.
    /// </summary>
    class function ContenidoWith(const ATrabajo: TTrabajo; AArchivoId: Integer; const AOcultar: string = ''): string; static;
    /// <summary>Cuerpo de /calidad para un trabajo: cuatro listas, cada una con su pista.</summary>
    class function ContenidoCalidad(const ATrabajo: TTrabajo): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Math,
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Calidad,
  MiGuguel.Busqueda.Dificil,
  MiGuguel.Busqueda.Diagnostico,
  MiGuguel.Busqueda.Firmas,
  MiGuguel.Busqueda.Glosario,
  MiGuguel.Busqueda.Incorporacion,
  MiGuguel.Busqueda.InventarioMigracion,
  MiGuguel.Busqueda.ReglasPropias,
  MiGuguel.Busqueda.SentenciasWith,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Datos.Conexion,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Modulos,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MaximoFilas = 300;
  MaximoArchivosWith = 1000;
  MaximoLimiteCalidad = 50;
  EstiloAnalisis =
    '<style>' +
    '.an{overflow-x:auto;background:var(--superficie);border:1px solid var(--borde);border-radius:var(--radio);margin:8px 0}' +
    '.an table{border-collapse:collapse;width:100%;font-size:13px}' +
    '.an th,.an td{text-align:left;padding:6px 10px;border-bottom:1px solid var(--borde);vertical-align:top}' +
    '.an th{color:var(--secundario);font-size:12px;text-transform:uppercase;letter-spacing:.04em}' +
    '.an .num{text-align:right;font-variant-numeric:tabular-nums}' +
    '.an th,.an .num{overflow-wrap:normal}' +
    // En el móvil, una tabla de muchas columnas se desliza de lado en vez de estrujarse.
    '@media(max-width:720px){.an table:has(th:nth-child(4)){min-width:640px}}' +
    '.md{white-space:pre-wrap;background:var(--superficie);border:1px solid var(--borde);border-radius:var(--radio);' +
    'padding:12px 14px;font-size:13px;overflow-x:auto}' +
    '.an-aviso{color:var(--secundario);font-size:13px;margin:4px 0 8px}' +
    '</style>';

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

/// <summary>Página completa con el layout del panel, el título dado y el cuerpo.</summary>
procedure Responder(const ATitulo, ACuerpo: string; AResponse: TWebResponse);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Esc(ATitulo))
    .Replace('<!--CONTENIDO-->', EstiloAnalisis + ACuerpo);
end;

/// <summary>Trabajo de la petición (?trabajo=ID). False si no hay parámetro válido o no existe.</summary>
function TrabajoDePeticion(ARequest: TWebRequest; out ATrabajo: TTrabajo): Boolean;
var
  LId: Integer;
begin
  LId := StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0);
  ATrabajo := Default(TTrabajo);
  if LId <= 0 then
    Exit(False);
  ATrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, LId);
  Result := ATrabajo.Id > 0;
end;

/// <summary>Un informe en Markdown mostrado tal cual: saltos de línea y sin interpretar el HTML.</summary>
function Texto(const AMarkdown: string): string;
begin
  Result := '<pre class="md">' + Esc(AMarkdown) + '</pre>';
end;

/// <summary>Encabezado común: el trabajo y un enlace para cambiar de trabajo.</summary>
function Cabecera(const ATrabajo: TTrabajo; const ARuta, AAviso: string): string;
begin
  Result := '<p class="an-aviso">' + TrF('Trabajo %d.', [ATrabajo.Id]) + ' ' + AAviso +
    ' <a href="' + ARuta + '">' + Tr('Ver todos los trabajos') + '</a></p>';
end;

class function TControladorAnalisisTrabajo.ContenidoSelector(const ARuta, AFrase: string): string;
var
  LTrabajos: TArray<TTrabajo>;
  LTrabajo: TTrabajo;
begin
  LTrabajos := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
  if Length(LTrabajos) = 0 then
    Exit('<p class="vacio">' + Tr('No hay trabajos indexados.') + '</p>');
  Result := '<p class="meta">' + Esc(AFrase) + '</p><ul>';
  for LTrabajo in LTrabajos do
    Result := Result + '<li><a href="' + ARuta + '?trabajo=' + IntToStr(LTrabajo.Id) + '">' + Esc(LTrabajo.Nombre) +
      '</a></li>';
  Result := Result + '</ul>';
end;

class function TControladorAnalisisTrabajo.ContenidoIncorporacion(const ATrabajo: TTrabajo): string;
begin
  Result := Cabecera(ATrabajo, '/incorporacion', '') + Texto(TIncorporacion.Documento(ATrabajo));
end;

class function TControladorAnalisisTrabajo.ContenidoMigracion(const ATrabajo: TTrabajo): string;
begin
  Result := Cabecera(ATrabajo, '/migracion', Tr('Las pistas son orientativas: lo que no tiene equivalente hay que ' +
    'decidirlo a mano.')) + Texto(TInventarioMigracion.Informe(ATrabajo));
end;

class function TControladorAnalisisTrabajo.ContenidoReglas(const ATrabajo: TTrabajo): string;
begin
  Result := Cabecera(ATrabajo, '/reglas-arquitectura', '') + Texto(TReglasPropias.Informe(ATrabajo));
end;

class function TControladorAnalisisTrabajo.ContenidoWith(const ATrabajo: TTrabajo; AArchivoId: Integer; const AOcultar: string): string;
var
  LInforme: TInformeWith;
  LEncontrado: TWithEncontrado;
  LArchivo: TWithPorArchivo;
  LBase: string;
  I: Integer;

  function Relativa(const ARuta: string): string;
  begin
    Result := ARuta;
    if ARuta.StartsWith(IncludeTrailingPathDelimiter(ATrabajo.RutaRaiz), True) then
      Result := ARuta.Substring(Length(IncludeTrailingPathDelimiter(ATrabajo.RutaRaiz)));
    Result := Esc(Result);
  end;

begin
  LBase := '/sentencias-with?trabajo=' + IntToStr(ATrabajo.Id);
  // El filtro va en los enlaces: entrar en un archivo y volver no lo pierde.
  if AOcultar <> '' then
    LBase := LBase + '&amp;ocultar=' + Esc(TNetEncoding.URL.Encode(AOcultar));
  // Quien pide un archivo concreto lo quiere ver, aunque su carpeta esté oculta.
  if AArchivoId <> 0 then
    LInforme := TSentenciasWith.DelTrabajo(ATrabajo, AArchivoId, nil)
  else
    LInforme := TSentenciasWith.DelTrabajo(ATrabajo, 0, TSentenciasWith.Carpetas(AOcultar));
  Result := '<p class="an-aviso"><strong>' + Esc(ATrabajo.Nombre) + '</strong> · <a href="/sentencias-with">' +
    Tr('Ver todos los trabajos') + '</a>';
  if AArchivoId <> 0 then
    Result := Result + ' · <a href="' + LBase + '">' + Tr('Todos los archivos') + '</a>';
  Result := Result + '</p><p>' + Tr('Dentro de un <code>with</code> no se ve de quién es cada nombre. Si están unos dentro de otros o ' +
    'abren varios objetos, manda el último que tenga ese nombre, y añadirle un campo puede cambiar lo que hace el código sin que ' +
    'el compilador avise. Aquí salen primero los más difíciles de leer. Solo informa: no cambia nada.') + '</p>';
  if AArchivoId = 0 then
    Result := Result + '<form method="get" action="/sentencias-with" class="ambito"><input type="hidden" name="trabajo" value="' +
      IntToStr(ATrabajo.Id) + '"><label>' + Tr('Ocultar carpetas') + ' <input type="text" name="ocultar" size="48" maxlength="500" value="' +
      Esc(AOcultar) + '" placeholder="' + Tr('libs, terceros\informes') + '"></label> <button type="submit">' + Tr('Aplicar') +
      '</button></form><p class="an-aviso">' + Tr('Nombres de carpeta separados por comas, para apartar código que no es tuyo. ' +
      'Solo cambia esta página; guárdala en favoritos para conservar el filtro.') + '</p>';
  if LInforme.Ocultas > 0 then
    Result := Result + '<p class="an-aviso">' + TrF('Sentencias with ocultas por ese filtro: %d.', [LInforme.Ocultas]) + '</p>';
  if LInforme.SinLeer > 0 then
    Result := Result + '<p class="aviso">' + TrF('Archivos que no se han podido leer: %d.', [LInforme.SinLeer]) + '</p>';
  if Length(LInforme.Sentencias) = 0 then
    Exit(Result + '<p class="vacio">' + IfThen(LInforme.Ocultas > 0, Tr('Todas están en las carpetas ocultas.'),
      Tr('No hay ninguna sentencia with.')) + '</p>');
  Result := Result + '<p class="resumen">' + TrF('Sentencias with: %d, en %d archivos. Con nombres que pueden ser de varios ' +
    'objetos: %d.', [Integer(Length(LInforme.Sentencias)), Integer(Length(LInforme.Archivos)), LInforme.Mezclan]) + '</p>';
  Result := Result + '<h2>' + Tr('Primero, las más difíciles') + '</h2>';
  if Length(LInforme.Sentencias) > MaximoFilas then
    Result := Result + '<p class="an-aviso">' + TrF('Se enseñan %d. Para ver las demás, entra en su archivo, más abajo.', [MaximoFilas]) + '</p>';
  Result := Result + '<div class="an"><table><thead><tr><th>' + Tr('Dónde') + '</th><th>' + Tr('Rutina') + '</th><th>' +
    Tr('Objetos que abre') + '</th><th class="num">' + Tr('Dentro de') + '</th><th class="num">' + Tr('Líneas') +
    '</th></tr></thead><tbody>';
  for I := 0 to Min(Integer(High(LInforme.Sentencias)), MaximoFilas - 1) do
  begin
    LEncontrado := LInforme.Sentencias[I];
    Result := Result + '<tr><td><a href="/archivo/ver?id=' + IntToStr(LEncontrado.ArchivoId) + '&amp;linea=' +
      IntToStr(LEncontrado.Sentencia.Linea) + '"><code>' + Relativa(LEncontrado.Ruta) + ':' + IntToStr(LEncontrado.Sentencia.Linea) +
      '</code></a></td><td><code>' + Esc(LEncontrado.Sentencia.Rutina) + '</code></td><td><code>' +
      Esc(LEncontrado.Sentencia.Objetos) + '</code></td><td class="num">';
    if LEncontrado.Sentencia.Nivel > 1 then
      Result := Result + TrF('%d with', [LEncontrado.Sentencia.Nivel - 1]);
    Result := Result + '</td><td class="num">' + IntToStr(LEncontrado.Sentencia.Lineas) + '</td></tr>';
  end;
  Result := Result + '</tbody></table></div>';
  if AArchivoId = 0 then
  begin
    Result := Result + '<h2>' + Tr('Archivos con más') + '</h2><div class="an"><table><thead><tr><th>' + Tr('Archivo') +
      '</th><th class="num">' + Tr('Sentencias with') + '</th><th class="num">' + Tr('Con varios objetos') + '</th></tr></thead><tbody>';
    for I := 0 to Min(Integer(High(LInforme.Archivos)), MaximoArchivosWith - 1) do
    begin
      LArchivo := LInforme.Archivos[I];
      Result := Result + '<tr><td><a href="' + LBase + '&amp;archivo=' + IntToStr(LArchivo.ArchivoId) + '"><code>' +
        Relativa(LArchivo.Ruta) + '</code></a></td><td class="num">' + IntToStr(LArchivo.Cuantos) + '</td><td class="num">' +
        IntToStr(LArchivo.Mezclan) + '</td></tr>';
    end;
    Result := Result + '</tbody></table></div>';
  end;
end;

/// <summary>Una sección de /asistentes/seccion que se carga sola (htmx), con su título y una frase.</summary>
function SeccionAsistente(const ATitulo, AQueEs, ASeccion: string; ATrabajoId: Integer): string;
begin
  Result := '<h2>' + Esc(ATitulo) + '</h2><p class="an-aviso">' + Esc(AQueEs) + '</p><div hx-get="/asistentes/seccion?seccion=' +
    ASeccion + '&amp;trabajo=' + IntToStr(ATrabajoId) + '" hx-trigger="load" hx-swap="innerHTML"><p class="an-aviso">' +
    Tr('Calculando…') + '</p></div>';
end;

/// <summary>
/// Herramientas de calidad que no tienen página propia, servidas por /asistentes/seccion (grupo calidad): solo si el grupo
/// está disponible, porque sin él esa ruta no existe.
/// </summary>
function MasAnalisis(const ATrabajo: TTrabajo): string;
begin
  Result := '';
  if (TAplicacion.Configuracion = nil) or not TModulos.Disponible('calidad', TAplicacion.Configuracion.Modulos) then
    Exit;
  Result := '<style>.asistente-texto{white-space:pre-wrap;background:var(--superficie);border:1px solid var(--borde);' +
    'border-radius:var(--radio);padding:10px 12px;font-size:13px;overflow-x:auto;margin:6px 0}' +
    '.asistente-error{border-color:var(--peligro,#c0392b)}.asistente-aviso{color:var(--secundario);font-size:13px}</style>' +
    '<h2>' + Tr('¿Es verdad que…?') + '</h2><p class="an-aviso">' + Tr('Comprueba una frase contra el índice, con ' +
    'citas. Entiende tres formas: «X llama a Y», «X no se usa» y «X está en la unidad Y».') + '</p><form ' +
    'class="an-form" hx-get="/asistentes/seccion" ' +
    'hx-target="#verificar-resultado" hx-swap="innerHTML"><input type="hidden" name="seccion" value="verificar">' +
    '<input type="hidden" name="trabajo" value="' + IntToStr(ATrabajo.Id) + '"><input name="afirmacion" size="60" style="max-width:100%;box-sizing:border-box" ' +
    'placeholder="' + Tr('CalcularTotal llama a Redondear') + '"> <button type="submit">' + Tr('Comprobar') +
    '</button></form>' +
    '<div id="verificar-resultado"></div>' +
    SeccionAsistente(Tr('Pureza de las rutinas'), Tr('Qué rutinas son puras, leen estado o tienen efectos, según el ' +
      'modelo de decisión. Clasificarlas usa el modelo y pide confirmación.'), 'pureza', ATrabajo.Id) +
    SeccionAsistente(Tr('Estructuras de datos'), Tr('Los CSV, TSV y XLSX del trabajo agrupados por las columnas de su ' +
      'cabecera.'), 'estructuras', ATrabajo.Id) +
    SeccionAsistente(Tr('Copias entre proyectos'), Tr('Archivos de dos trabajos distintos con rutinas idénticas: copias ' +
      'de librerías propias. Mira todos los trabajos y puede tardar.'), 'copias', ATrabajo.Id) +
    SeccionAsistente(Tr('Atajos de búsqueda'), Tr('Búsquedas que llevaron a abrir un archivo, de más a menos usadas.'),
      'atajos', ATrabajo.Id);
end;

class function TControladorAnalisisTrabajo.ContenidoCalidad(const ATrabajo: TTrabajo): string;
var
  LPuntos: TArray<TPuntoEntrada>;
  LPunto: TPuntoEntrada;
  LSinPrueba: TArray<TSinPrueba>;
  LSin: TSinPrueba;
  LDificiles: TArray<TRutinaDificil>;
  LDificil: TRutinaDificil;
  LDios: TArray<TUnidadDios>;
  LDio: TUnidadDios;
  I: Integer;
begin
  Result := Cabecera(ATrabajo, '/calidad', Tr('Son pistas para revisar, no veredictos.'));

  Result := Result + '<h2>' + Tr('Puntos de entrada') + '</h2><p class="an-aviso">' +
    Tr('Rutinas públicas que ningún otro archivo usa.') + '</p>';
  LPuntos := TFirmas.PuntosEntrada(ATrabajo.Id, 20);
  if Length(LPuntos) = 0 then
    Result := Result + '<p class="vacio">' + Tr('No hay rutinas públicas sin usos fuera de su unidad.') + '</p>'
  else
  begin
    Result := Result + '<div class="an"><table><thead><tr><th>' + Tr('Rutina') + '</th><th>' + Tr('Archivo') +
      '</th></tr></thead><tbody>';
    for LPunto in LPuntos do
      Result := Result + '<tr><td><code>' + Esc(LPunto.Nombre) + '</code></td><td><code>' + Esc(LPunto.Ruta) + ':' +
        IntToStr(LPunto.Linea) + '</code></td></tr>';
    Result := Result + '</tbody></table></div>';
  end;

  Result := Result + '<h2>' + Tr('Unidades sin prueba') + '</h2><p class="an-aviso">' +
    Tr('Unidades con rutinas y ningún test que las nombre.') + '</p>';
  LSinPrueba := TCalidad.SinPrueba(ATrabajo.Id);
  if Length(LSinPrueba) = 0 then
    Result := Result + '<p class="vacio">' + Tr('Todas las unidades con rutinas tienen algún test que las nombra.') +
      '</p>'
  else
  begin
    Result := Result + '<div class="an"><table><thead><tr><th>' + Tr('Archivo') + '</th><th class="num">' +
      Tr('Símbolos') + '</th></tr></thead><tbody>';
    for I := 0 to Min(Integer(High(LSinPrueba)), MaximoLimiteCalidad - 1) do
    begin
      LSin := LSinPrueba[I];
      Result := Result + '<tr><td><code>' + Esc(LSin.Ruta) + '</code></td><td class="num">' + IntToStr(LSin.Simbolos) +
        '</td></tr>';
    end;
    Result := Result + '</tbody></table></div>';
  end;

  Result := Result + '<h2>' + Tr('Código difícil de tocar') + '</h2><p class="an-aviso">' +
    Tr('Largas, muy usadas y sin notas.') + '</p>';
  LDificiles := TCodigoDificil.Ranking(ATrabajo.Id, 20);
  if Length(LDificiles) = 0 then
    Result := Result + '<p class="vacio">' + Tr('No hay rutinas que destaquen.') + '</p>'
  else
  begin
    Result := Result + '<div class="an"><table><thead><tr><th>' + Tr('Rutina') + '</th><th>' + Tr('Archivo') +
      '</th><th class="num">' + Tr('Líneas') + '</th><th class="num">' + Tr('Usos') + '</th><th class="num">' +
      Tr('Notas') + '</th><th class="num">' + Tr('Puntuación') + '</th></tr></thead><tbody>';
    for LDificil in LDificiles do
      Result := Result + '<tr><td><code>' + Esc(LDificil.Nombre) + '</code></td><td><code>' + Esc(LDificil.Ruta) +
        '</code></td><td class="num">' + IntToStr(LDificil.Lineas) + '</td><td class="num">' + IntToStr(LDificil.Usos) +
        '</td><td class="num">' + IntToStr(LDificil.Notas) + '</td><td class="num">' + IntToStr(LDificil.Puntuacion) +
        '</td></tr>';
    Result := Result + '</tbody></table></div>';
  end;

  Result := Result + '<h2>' + Tr('Unidades «dios»') + '</h2><p class="an-aviso">' +
    Tr('Muchas rutinas y de tipos muy distintos.') + '</p>';
  LDios := TDiagnostico.Dioses(ATrabajo.Id);
  if Length(LDios) = 0 then
    Result := Result + '<p class="vacio">' + Tr('Ninguna unidad es demasiado grande en rutinas y en tipos.') + '</p>'
  else
  begin
    Result := Result + '<div class="an"><table><thead><tr><th>' + Tr('Archivo') + '</th><th class="num">' +
      Tr('Rutinas') + '</th><th class="num">' + Tr('Prefijos') + '</th><th class="num">' + Tr('Puntuación') +
      '</th></tr></thead><tbody>';
    for LDio in LDios do
      Result := Result + '<tr><td><code>' + Esc(LDio.Ruta) + '</code></td><td class="num">' + IntToStr(LDio.Rutinas) +
        '</td><td class="num">' + IntToStr(LDio.Prefijos) + '</td><td class="num">' + IntToStr(LDio.Puntuacion) +
        '</td></tr>';
    Result := Result + '</tbody></table></div>';
  end;
  Result := Result + MasAnalisis(ATrabajo);
end;

class procedure TControladorAnalisisTrabajo.Glosario(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LFiltro, LCuerpo: string;
  LTerminos: TArray<TTerminoGlosario>;
  LTermino: TTerminoGlosario;
  I: Integer;
begin
  LFiltro := Trim(ParametroConsulta(ARequest, 'filtro'));
  LTerminos := TGlosario.Terminos(LFiltro, '');
  LCuerpo := '<p class="an-aviso">' + Tr('Vocabulario del equipo: clases, records e interfaces del código indexado. ' +
    'Sin vendor.') + '</p>' +
    '<form method="get" action="/glosario" class="ambito"><label>' + Tr('Buscar') +
    ' <input type="search" name="filtro" value="' + Esc(LFiltro) + '" placeholder="' + Tr('Parte del nombre') +
    '"></label> <button type="submit">' + Tr('Buscar') + '</button></form>';
  if (Length(LTerminos) = 0) and (LFiltro <> '') then
    LCuerpo := LCuerpo + '<p class="vacio">' + TrF('Ningún término coincide con «%s».', [Esc(LFiltro)]) + '</p>'
  else if Length(LTerminos) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Ningún término.') + '</p>'
  else
  begin
    if Length(LTerminos) > MaximoFilas then
      LCuerpo := LCuerpo + '<p class="meta">' + TrF('%d términos; se muestran los primeros %d.',
        [Integer(Length(LTerminos)), MaximoFilas]) + '</p>'
    else
      LCuerpo := LCuerpo + '<p class="meta">' + TrF('%d términos.', [Integer(Length(LTerminos))]) + '</p>';
    LCuerpo := LCuerpo + '<div class="an"><table><thead><tr><th>' + Tr('Nombre') + '</th><th>' + Tr('Archivo') +
      '</th><th class="num">' + Tr('Usos') + '</th></tr></thead><tbody>';
    for I := 0 to Min(Integer(High(LTerminos)), MaximoFilas - 1) do
    begin
      LTermino := LTerminos[I];
      LCuerpo := LCuerpo + '<tr><td><code>' + Esc(LTermino.Nombre) + '</code></td><td><code>' + Esc(LTermino.Ruta) +
        '</code></td><td class="num">' + IntToStr(LTermino.Usos) + '</td></tr>';
    end;
    LCuerpo := LCuerpo + '</tbody></table></div>';
  end;
  Responder(Tr('Glosario'), LCuerpo, AResponse);
end;

class procedure TControladorAnalisisTrabajo.Incorporacion(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: TTrabajo;
begin
  if TrabajoDePeticion(ARequest, LTrabajo) then
    Responder(Tr('Incorporación'), ContenidoIncorporacion(LTrabajo), AResponse)
  else
    Responder(Tr('Incorporación'), ContenidoSelector('/incorporacion', Tr('Elige un trabajo para entrar en el proyecto:')), AResponse);
end;

class procedure TControladorAnalisisTrabajo.Migracion(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: TTrabajo;
begin
  if TrabajoDePeticion(ARequest, LTrabajo) then
    Responder(Tr('Inventario de migración'), ContenidoMigracion(LTrabajo), AResponse)
  else
    Responder(Tr('Inventario de migración'), ContenidoSelector('/migracion', Tr('Elige un trabajo para inventariar la migración:')), AResponse);
end;

class procedure TControladorAnalisisTrabajo.ReglasArquitectura(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: TTrabajo;
begin
  if TrabajoDePeticion(ARequest, LTrabajo) then
    Responder(Tr('Reglas de arquitectura'), ContenidoReglas(LTrabajo), AResponse)
  else
    Responder(Tr('Reglas de arquitectura'), ContenidoSelector('/reglas-arquitectura', Tr('Elige un trabajo para comprobar sus reglas:')), AResponse);
end;

class procedure TControladorAnalisisTrabajo.SentenciasWith(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: TTrabajo;
begin
  if TrabajoDePeticion(ARequest, LTrabajo) then
    Responder(Tr('Sentencias with'), ContenidoWith(LTrabajo, StrToIntDef(ParametroConsulta(ARequest, 'archivo'), 0),
      Trim(Copy(ParametroConsulta(ARequest, 'ocultar'), 1, 500))), AResponse)
  else
    Responder(Tr('Sentencias with'), ContenidoSelector('/sentencias-with', Tr('Elige un trabajo para ver sus sentencias with:')), AResponse);
end;

class procedure TControladorAnalisisTrabajo.Calidad(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: TTrabajo;
begin
  if TrabajoDePeticion(ARequest, LTrabajo) then
    Responder(Tr('Calidad'), ContenidoCalidad(LTrabajo), AResponse)
  else
    Responder(Tr('Calidad'), ContenidoSelector('/calidad', Tr('Elige un trabajo para revisar su calidad:')), AResponse);
end;

end.
