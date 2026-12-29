// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Dependencias;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Página /dependencias: qué unidades usa una unidad y cuáles la usan, con un grafo. Sin unidad muestra las
  /// unidades más usadas, el camino entre dos unidades, consultas por patrón, las unidades más acopladas y los
  /// grupos de unidades. Exporta el grafo completo a GraphML o DOT (/dependencias/exportar). Los datos salen de las
  /// cláusulas uses indexadas.
  /// </summary>
  TControladorDependencias = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>GET /dependencias/exportar?formato=graphml|dot&amp;raiz=...: descarga del grafo.</summary>
    class procedure Exportar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>El detalle de una unidad o de un proyecto (.dpr, .dpk), sin la plantilla de la página: lo que se prueba.</summary>
    class function ContenidoDetalle(const AUnidad, ARaiz: string): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.IOUtils,
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Dependencias,
  MiGuguel.Busqueda.Grafo,
  MiGuguel.Busqueda.GrafoExportacion,
  MiGuguel.Busqueda.PlanArchivado,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.GrafoDependencias,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorDependencias = '<!--DEPENDENCIAS-->';
  MaxMasUsadas = 30;
  MaxMasAcopladas = 20;
  MaxGrupos = 15;
  MaxAristasPatron = 200;

function Esc(const ATexto: string): string;
begin
  Result := TBuscador.EscaparHtml(ATexto);
end;

/// <summary>URL de la página de una unidad, conservando la raíz elegida.</summary>
function UrlUnidad(const AUnidad, ARaiz: string): string;
begin
  Result := '/dependencias?unidad=' + TNetEncoding.URL.Encode(AUnidad);
  if ARaiz <> '' then
    Result := Result + '&raiz=' + TNetEncoding.URL.Encode(ARaiz);
end;

/// <summary>Parámetro raiz de una URL, o cadena vacía si no hay raíz.</summary>
function ParametroRaiz(const ARaiz: string): string;
begin
  if ARaiz = '' then
    Result := ''
  else
    Result := '&raiz=' + TNetEncoding.URL.Encode(ARaiz);
end;

/// <summary>Sección de la cláusula uses: interface e implementation son palabras de Pascal y no se traducen.</summary>
function EtiquetaSeccion(const ASeccion: string): string;
begin
  if ASeccion = 'interface' then
    Result := 'interface'
  else if ASeccion = 'implementation' then
    Result := 'implementation'
  else
    Result := ASeccion;
end;

function Formulario(const AUnidad, ARaiz: string): string;
begin
  Result := '<form class="buscar-unidad" action="/dependencias" method="get">' +
    '<input type="search" name="unidad" value="' + Esc(AUnidad) + '" placeholder="' +
    Esc(Tr('Nombre de la unidad, por ejemplo MiGuguel.Datos.Conexion')) + '" autocomplete="off" aria-label="' +
    Esc(Tr('Unidad')) + '" autofocus>';
  if ARaiz <> '' then
    Result := Result + '<input type="hidden" name="raiz" value="' + Esc(ARaiz) + '">';
  Result := Result + '<button type="submit">' + Tr('Ver dependencias') + '</button></form>';
end;

function ListaRelaciones(const ARelaciones: TArray<TRelacionUnidad>; const ARaiz: string): string;
var
  LRelacion: TRelacionUnidad;
begin
  if Length(ARelaciones) = 0 then
    Exit('<p class="vacio">' + Tr('Ninguna.') + '</p>');
  Result := '<ul>';
  for LRelacion in ARelaciones do
    Result := Result + '<li' + IfThen(LRelacion.ArchivoId = 0, ' class="externa"', '') + '><a href="' +
      Esc(UrlUnidad(LRelacion.Nombre, ARaiz)) + '">' + Esc(LRelacion.Nombre) + '</a><span class="seccion">' +
      Esc(EtiquetaSeccion(LRelacion.Seccion)) + '</span></li>';
  Result := Result + '</ul>';
end;

function NodosDe(const ARelaciones: TArray<TRelacionUnidad>; const AMutuas: TArray<string>;
  const ARaiz: string): TArray<TNodoGrafo>;
var
  I: Integer;
  LMutua: string;
begin
  SetLength(Result, Length(ARelaciones));
  for I := 0 to Integer(Length(ARelaciones)) - 1 do
  begin
    Result[I].Texto := ARelaciones[I].Nombre;
    Result[I].Url := UrlUnidad(ARelaciones[I].Nombre, ARaiz);
    Result[I].Externo := ARelaciones[I].ArchivoId = 0;
    Result[I].Circular := False;
    for LMutua in AMutuas do
      if SameText(LMutua, ARelaciones[I].Nombre) then
        Result[I].Circular := True;
  end;
end;

/// <summary>Una unidad sin repetidos: si varios archivos la usan por interface e implementation, cuenta una vez.</summary>
function SinRepetidos(const ARelaciones: TArray<TRelacionUnidad>): TArray<TRelacionUnidad>;
var
  LVistas: TDictionary<string, Boolean>;
  LLista: TList<TRelacionUnidad>;
  LRelacion: TRelacionUnidad;
begin
  LVistas := TDictionary<string, Boolean>.Create;
  LLista := TList<TRelacionUnidad>.Create;
  try
    for LRelacion in ARelaciones do
      if not LVistas.ContainsKey(TDependencias.Normalizar(LRelacion.Nombre)) then
      begin
        LVistas.Add(TDependencias.Normalizar(LRelacion.Nombre), True);
        LLista.Add(LRelacion);
      end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
    LVistas.Free;
  end;
end;

function Resumen(const ARaiz: string): string;
var
  LUnidades: TArray<TUnidadUsada>;
  LUnidad: TUnidadUsada;
begin
  LUnidades := TDependencias.MasUsadas(ARaiz, MaxMasUsadas);
  if Length(LUnidades) = 0 then
    Exit('<p class="vacio">' + TrF('Todavía no hay dependencias indexadas. Indexa o reindexa un trabajo con archivos %s.',
      ['<code>.pas</code>']) + '</p>');
  Result := '<h2>' + Tr('Las unidades más usadas') + '</h2><table class="tabla"><thead><tr><th>' + Tr('Unidad') +
    '</th><th>' + Tr('Archivos que la usan') + '</th><th></th></tr></thead><tbody>';
  for LUnidad in LUnidades do
    Result := Result + '<tr><td><a href="' + Esc(UrlUnidad(LUnidad.Nombre, ARaiz)) + '">' + Esc(LUnidad.Nombre) +
      '</a></td><td>' + IntToStr(LUnidad.Usos) + '</td><td>' + IfThen(LUnidad.ArchivoId = 0, Tr('externa'), '') +
      '</td></tr>';
  Result := Result + '</tbody></table>';
end;

/// <summary>Enlaces de descarga del grafo y acceso a las entidades de los documentos.</summary>
function Herramientas(const ARaiz: string): string;
begin
  Result := '<section class="herramientas-grafo"><h2>' + Tr('Exportar el grafo') + '</h2><p class="resumen">' +
    '<a href="/dependencias/exportar?formato=graphml' + ParametroRaiz(ARaiz) + '">GraphML</a> (Gephi, yEd) · ' +
    '<a href="/dependencias/exportar?formato=dot' + ParametroRaiz(ARaiz) + '">DOT</a> (Graphviz). ' +
    TrF('Las entidades extraídas de los documentos están en %s.', ['<a href="/entidades">' + Tr('Entidades') + '</a>']) +
    '</p></section>';
end;

function FormularioCamino(const ARaiz, ADesde, AHasta: string): string;
begin
  Result := '<form class="buscar-unidad" action="/dependencias" method="get"><h3>' + Tr('Camino entre dos unidades') +
    '</h3><input type="search" name="camino_desde" value="' + Esc(ADesde) + '" placeholder="' +
    Esc(Tr('Desde, por ejemplo MiGuguel.Web.Enrutador')) + '" autocomplete="off" aria-label="' + Esc(Tr('Desde')) + '">' +
    '<input type="search" name="camino_hasta" value="' + Esc(AHasta) + '" placeholder="' +
    Esc(Tr('Hasta, por ejemplo MiGuguel.Datos.Conexion')) + '" autocomplete="off" aria-label="' + Esc(Tr('Hasta')) + '">';
  if ARaiz <> '' then
    Result := Result + '<input type="hidden" name="raiz" value="' + Esc(ARaiz) + '">';
  Result := Result + '<button type="submit">' + Tr('Buscar camino') + '</button></form>';
end;

/// <summary>Camino de dependencias: qué unidades hay que pasar para que una llegue a otra.</summary>
function Camino(AGrafo: TGrafoUnidades; const ARaiz, ADesde, AHasta: string): string;
var
  LCamino: TArray<string>;
  I: Integer;
begin
  Result := FormularioCamino(ARaiz, ADesde, AHasta);
  if (ADesde = '') or (AHasta = '') then
    Exit;
  LCamino := AGrafo.CaminoMasCorto(ADesde, AHasta);
  if Length(LCamino) = 0 then
    Exit(Result + '<p class="vacio">' + TrF('No hay ningún camino de dependencias de %s a %s.',
      ['<strong>' + Esc(ADesde) + '</strong>', '<strong>' + Esc(AHasta) + '</strong>']) + '</p>');
  Result := Result + '<p class="resumen">' + TrF('Camino de %s a %s (%d saltos):', ['<strong>' + Esc(ADesde) + '</strong>',
    '<strong>' + Esc(AHasta) + '</strong>', Length(LCamino) - 1]) + '</p><ol class="camino">';
  for I := 0 to Integer(High(LCamino)) do
    Result := Result + '<li><a href="' + Esc(UrlUnidad(LCamino[I], ARaiz)) + '">' + Esc(LCamino[I]) + '</a></li>';
  Result := Result + '</ol>';
end;

function FormularioPatron(const ARaiz, ADesde, AHasta, ASeccion: string): string;
begin
  Result := '<form class="buscar-unidad" action="/dependencias" method="get"><h3>' + Tr('Consulta por patrón') + '</h3>' +
    '<input type="search" name="patron_desde" value="' + Esc(ADesde) + '" placeholder="' +
    Esc(Tr('Quien usa, por ejemplo MiGuguel.Web.*')) + '" autocomplete="off" aria-label="' + Esc(Tr('Patrón de origen')) +
    '"><input type="search" name="patron_hasta" value="' + Esc(AHasta) + '" placeholder="' +
    Esc(Tr('A quien usa, por ejemplo *.Datos.*')) + '" autocomplete="off" aria-label="' + Esc(Tr('Patrón de destino')) +
    '"><select name="patron_seccion" aria-label="' + Esc(Tr('Sección')) + '">' +
    '<option value=""' + IfThen(ASeccion = '', ' selected', '') + '>' + Tr('Cualquier sección') + '</option>' +
    '<option value="interface"' + IfThen(ASeccion = 'interface', ' selected', '') + '>' + Tr('Solo interface') + '</option>' +
    '<option value="implementation"' + IfThen(ASeccion = 'implementation', ' selected', '') + '>' +
    Tr('Solo implementation') + '</option></select>';
  if ARaiz <> '' then
    Result := Result + '<input type="hidden" name="raiz" value="' + Esc(ARaiz) + '">';
  Result := Result + '<button type="submit">' + Tr('Consultar') + '</button></form>';
end;

/// <summary>Consulta por patrón: aristas cuyo origen y destino casan con los patrones (* cubre cualquier texto).</summary>
function Patron(AGrafo: TGrafoUnidades; const ARaiz, ADesde, AHasta, ASeccion: string): string;
var
  LAristas: TArray<TAristaUnidad>;
  LArista: TAristaUnidad;
begin
  Result := FormularioPatron(ARaiz, ADesde, AHasta, ASeccion);
  if (ADesde = '') and (AHasta = '') then
    Exit;
  LAristas := AGrafo.Filtrar(ADesde, AHasta, ASeccion, MaxAristasPatron);
  if Length(LAristas) = 0 then
    Exit(Result + '<p class="vacio">' + Tr('Ninguna dependencia casa con el patrón.') + '</p>');
  if Length(LAristas) = MaxAristasPatron then
    Result := Result + '<p class="resumen">' + TrF('%d dependencias (se muestran las primeras %d):',
      [Length(LAristas), MaxAristasPatron]) + '</p>'
  else
    Result := Result + '<p class="resumen">' + TrF('%d dependencias:', [Length(LAristas)]) + '</p>';
  Result := Result + '<table class="tabla"><thead><tr><th>' + Tr('Usa') + '</th><th>' + Tr('Sección') + '</th><th>' +
    Tr('Usada') + '</th></tr></thead><tbody>';
  for LArista in LAristas do
    Result := Result + '<tr><td><a href="' + Esc(UrlUnidad(LArista.Desde, ARaiz)) + '">' + Esc(LArista.Desde) +
      '</a></td><td>' + Esc(EtiquetaSeccion(LArista.Seccion)) + '</td><td><a href="' +
      Esc(UrlUnidad(LArista.Hacia, ARaiz)) + '">' + Esc(LArista.Hacia) + '</a></td></tr>';
  Result := Result + '</tbody></table>';
end;

/// <summary>Las unidades con más conexiones: candidatas a revisar por acoplamiento.</summary>
function Acoplamiento(AGrafo: TGrafoUnidades; const ARaiz: string): string;
var
  LLista: TArray<TAcoplamiento>;
  LUnidad: TAcoplamiento;
begin
  LLista := AGrafo.MasAcopladas(MaxMasAcopladas);
  if Length(LLista) = 0 then
    Exit('');
  Result := '<h2>' + Tr('Unidades más acopladas') + '</h2><p class="resumen">' +
    Tr('Las que más unidades usan y más las usan. Suelen ser el sitio donde un cambio se propaga más.') + '</p>' +
    '<table class="tabla"><thead><tr><th>' + Tr('Unidad') + '</th><th>' + Tr('La usan') + '</th><th>' + Tr('Usa') +
    '</th></tr></thead><tbody>';
  for LUnidad in LLista do
    Result := Result + '<tr><td><a href="' + Esc(UrlUnidad(LUnidad.Nombre, ARaiz)) + '">' + Esc(LUnidad.Nombre) +
      '</a></td><td>' + IntToStr(LUnidad.Entrada) + '</td><td>' + IntToStr(LUnidad.Salida) + '</td></tr>';
  Result := Result + '</tbody></table>';
end;

/// <summary>Grupos de unidades que se usan entre sí: posibles módulos con una responsabilidad común.</summary>
function Grupos(AGrafo: TGrafoUnidades; const ARaiz: string): string;
var
  LGrupos: TArray<TArray<string>>;
  LGrupo: TArray<string>;
  LMiembro: string;
  I: Integer;
begin
  LGrupos := AGrafo.Comunidades;
  if Length(LGrupos) = 0 then
    Exit('');
  Result := '<h2>' + Tr('Grupos de unidades') + '</h2><p class="resumen">' +
    Tr('Unidades que se usan sobre todo entre ellas. Se calculan sin mirar la dirección de las dependencias.') +
    '</p><ol class="grupos">';
  for I := 0 to Integer(High(LGrupos)) do
  begin
    if I >= MaxGrupos then
      Break;
    LGrupo := LGrupos[I];
    Result := Result + '<li><span class="meta">' + TrF('%d unidades:', [Length(LGrupo)]) + '</span> ';
    for LMiembro in LGrupo do
      Result := Result + '<a href="' + Esc(UrlUnidad(LMiembro, ARaiz)) + '">' + Esc(LMiembro) + '</a> ';
    Result := Result + '</li>';
  end;
  Result := Result + '</ol>';
end;

/// <summary>
/// Botón para archivar el archivo de una unidad. Se habilita si ninguna unidad la usa, o si queda otra copia con el mismo
/// nombre (las que la usan se resuelven contra ella). La confirmación y la comprobación final están en /zombis/archivar.
/// </summary>
function AccionArchivar(const ADefinicion: TRelacionUnidad; const AUsadaPor: TArray<TRelacionUnidad>;
  const ARaiz: string): string;
const
  MaxNombres = 5;
var
  LUsuarias, LCopia: string;
  I: Integer;
begin
  Result := '';
  if ADefinicion.ArchivoId = 0 then
    Exit;
  LCopia := '';
  if Length(AUsadaPor) > 0 then
    LCopia := TPlanArchivado.CopiaDelMismoNombre(ADefinicion.ArchivoId);
  if (Length(AUsadaPor) = 0) or (LCopia <> '') then
  begin
    if LCopia = '' then
      LUsuarias := Tr('Ninguna unidad lo usa. Se moverá a _Archivados.')
    else
      LUsuarias := TrF('Lo usan %d unidad(es), que pasarán a resolverse contra la copia %s. Se moverá a _Archivados.',
        [Length(AUsadaPor), Esc(LCopia)]);
    Result := TPlantillas.AbrirFormulario('/zombis/archivar', 'archivar-unidad', '') +
      '<input type="hidden" name="archivo" value="' + IntToStr(ADefinicion.ArchivoId) + '">' +
      '<button type="submit" class="peligro">' + Tr('Archivar este archivo') + '</button> ' +
      '<span class="resumen">' + LUsuarias + '</span></form>';
  end
  else
  begin
    // Quién la usa, con enlace: si es un proyecto, desde su página se puede archivar junto con sus unidades.
    LUsuarias := '';
    for I := 0 to Integer(Length(AUsadaPor)) - 1 do
    begin
      if I >= MaxNombres then
      begin
        LUsuarias := LUsuarias + ' ' + TrF('y %d más', [Length(AUsadaPor) - MaxNombres]);
        Break;
      end;
      if I > 0 then
        LUsuarias := LUsuarias + ', ';
      LUsuarias := LUsuarias + '<a href="' + Esc(UrlUnidad(AUsadaPor[I].Nombre, ARaiz)) + '">' +
        Esc(AUsadaPor[I].Nombre) + '</a>';
    end;
    Result := '<p class="archivar-unidad"><button type="button" disabled>' + Tr('Archivar este archivo') + '</button> ' +
      '<span class="resumen">' + TrF('No se puede: la usan %d: %s. Si es un proyecto, ábrelo para archivarlo con sus unidades.',
      [Length(AUsadaPor), LUsuarias]) + '</span></p>';
  end;
end;

/// <summary>
/// Botón para archivar un proyecto bloqueado por un grupo (.groupproj) junto con ese grupo. El plan se calcula con los
/// grupos incluidos: si aun así el proyecto no puede irse, se dice por qué. Avisa de qué otros proyectos incluye el
/// grupo, que se quedan sin él.
/// </summary>
function AccionConGrupo(const AProyecto: TRelacionUnidad; const AIds: TArray<Integer>): string;
var
  LPlanes: TArray<TPlanDeTrabajo>;
  LPlan: TPlanDeTrabajo;
  LMovimiento: TMovimientoArchivo;
  LNombresGrupos, LIncluidos, LMotivo, LOcultos, LNombre: string;
  LVa: Boolean;
  I: Integer;
begin
  LPlanes := TPlanArchivado.PlanificarIds(AIds, True);
  LVa := False;
  LMotivo := '';
  LNombresGrupos := '';
  LIncluidos := '';
  for LPlan in LPlanes do
    for LMovimiento in LPlan.Movimientos do
    begin
      if SameText(LMovimiento.Desde, AProyecto.Ruta) then
      begin
        LVa := LMovimiento.Motivo = '';
        LMotivo := LMovimiento.Motivo;
      end;
      if (LMovimiento.Motivo = '') and SameText(ExtractFileExt(LMovimiento.Desde), '.groupproj') then
      begin
        LNombresGrupos := LNombresGrupos + IfThen(LNombresGrupos = '', '', ', ') + ExtractFileName(LMovimiento.Desde);
        for LNombre in TPlanArchivado.ProyectosDelGrupo(LMovimiento.Desde) do
          LIncluidos := LIncluidos + IfThen(LIncluidos = '', '', ', ') + LNombre;
      end;
    end;
  if not LVa then
    Exit('<p class="resumen">' + TrF('Ni siquiera con el grupo se puede: %s.', [Esc(LMotivo)]) + '</p>');
  LOcultos := '';
  for I := 0 to Integer(High(AIds)) do
    LOcultos := LOcultos + '<input type="hidden" name="archivo" value="' + IntToStr(AIds[I]) + '">';
  Result := TPlantillas.AbrirFormulario('/zombis/archivar', 'archivar-unidad', '') + LOcultos +
    '<input type="hidden" name="con_grupos" value="1">' +
    '<button type="submit" class="peligro">' + Tr('Archivar el proyecto, sus unidades y el grupo') + '</button> ' +
    '<span class="resumen">' + TrF('Lo nombra %s, que se archivaría con él. El grupo incluye: %s; los demás proyectos se ' +
    'quedan donde están, sin su grupo. Antes verás el plan completo.', [Esc(LNombresGrupos), Esc(LIncluidos)]) +
    '</span></form>';
end;

/// <summary>
/// Formulario de archivado forzado: solo se ofrece cuando lo que bloquea es que dejaría unidades sin proyecto. El
/// checkbox es obligatorio en el navegador; la vista previa del servidor lo vuelve a enseñar antes de confirmar.
/// </summary>
function AccionForzada(const AIds: TArray<Integer>): string;
var
  LOcultos: string;
  I: Integer;
begin
  LOcultos := '';
  for I := 0 to Integer(High(AIds)) do
    LOcultos := LOcultos + '<input type="hidden" name="archivo" value="' + IntToStr(AIds[I]) + '">';
  Result := TPlantillas.AbrirFormulario('/zombis/archivar', 'archivar-unidad', '') + LOcultos +
    '<p class="resumen"><label><input type="checkbox" name="forzar" value="1" required> ' +
    Tr('Seguro que quiero archivar el proyecto y sus unidades, aunque otras unidades las usen. Esas quedarán sin su ' +
    'proyecto o sin usar.') + '</label></p>' +
    '<button type="submit" class="peligro">' + Tr('Ver el plan forzado') + '</button></form>';
end;

/// <summary>
/// Panel de un proyecto (.dpr, .dpk): sus unidades indexadas y el botón para archivarlo con ellas. El cálculo es el de
/// la herramienta archivar_archivos: el proyecto y sus unidades van en el mismo plan, y lo que no puede irse (una
/// unidad que usa otro proyecto, por ejemplo) se queda y se explica por qué.
/// </summary>
function PanelProyecto(const AProyecto: TRelacionUnidad; const ARaiz: string): string;
var
  LMiembros: TArray<TRelacionUnidad>;
  LMiembro: TRelacionUnidad;
  LIds: TArray<Integer>;
  LPlanes: TArray<TPlanDeTrabajo>;
  LPlan: TPlanDeTrabajo;
  LMovimiento: TMovimientoArchivo;
  LQuedan: TDictionary<string, string>;
  LMotivoProyecto, LOcultos, LMotivo, LRutaFalta: string;
  LBloqueoProyecto: TBloqueoArchivo;
  LFaltan: TArray<string>;
  LSeVan, I: Integer;
  LProyectoVa: Boolean;
begin
  LMiembros := TDependencias.MiembrosDe(AProyecto.ArchivoId);
  SetLength(LIds, Length(LMiembros) + 1);
  LIds[0] := AProyecto.ArchivoId;
  for I := 0 to Integer(Length(LMiembros)) - 1 do
    LIds[I + 1] := LMiembros[I].ArchivoId;
  LPlanes := TPlanArchivado.PlanificarIds(LIds);

  LQuedan := TDictionary<string, string>.Create;
  try
    LSeVan := 0;
    LProyectoVa := False;
    LMotivoProyecto := '';
    LBloqueoProyecto := baOtro;
    for LPlan in LPlanes do
      for LMovimiento in LPlan.Movimientos do
      begin
        if LMovimiento.Motivo = '' then
          Inc(LSeVan)
        else
          LQuedan.AddOrSetValue(LowerCase(LMovimiento.Desde), LMovimiento.Motivo);
        if SameText(LMovimiento.Desde, AProyecto.Ruta) then
        begin
          LProyectoVa := LMovimiento.Motivo = '';
          LMotivoProyecto := LMovimiento.Motivo;
          LBloqueoProyecto := LMovimiento.Bloqueo;
        end;
      end;

    Result := '<p class="resumen"><strong>' + Esc(AProyecto.Nombre) + '</strong> · <code>' + Esc(AProyecto.Ruta) +
      '</code> · <a href="/archivo/ver?id=' + IntToStr(AProyecto.ArchivoId) + '">' + Tr('Ver el archivo') + '</a></p>' +
      '<p class="resumen">' + TrF('Proyecto con %d unidad(es) indexada(s).', [Length(LMiembros)]) + '</p>';

    if LProyectoVa then
    begin
      LOcultos := '';
      for I := 0 to Integer(High(LIds)) do
        LOcultos := LOcultos + '<input type="hidden" name="archivo" value="' + IntToStr(LIds[I]) + '">';
      Result := Result + TPlantillas.AbrirFormulario('/zombis/archivar', 'archivar-unidad', '') + LOcultos +
        '<button type="submit" class="peligro">' + Tr('Archivar el proyecto y sus unidades') + '</button> ' +
        '<span class="resumen">';
      if LQuedan.Count > 0 then
        Result := Result + TrF('Se moverán %d archivo(s) a _Archivados, con sus complementos; %d se quedan (abajo se ' +
          'explica por qué). Antes verás el plan completo.', [LSeVan, LQuedan.Count])
      else
        Result := Result + TrF('Se moverán %d archivo(s) a _Archivados, con sus complementos. Antes verás el plan completo.',
          [LSeVan]);
      Result := Result + '</span></form>';
    end
    else
    begin
      Result := Result + '<p class="archivar-unidad"><button type="button" disabled>' +
        Tr('Archivar el proyecto y sus unidades') + '</button> <span class="resumen">' +
        TrF('No se puede: %s.', [Esc(LMotivoProyecto)]) + '</span></p>';
      // El motivo sale en el idioma del hilo: la salida se elige por la clase del rechazo, no por su texto.
      // Si lo bloquea un grupo (.groupproj), se ofrece archivarlo con el grupo. El servidor busca el grupo en el disco al
      // confirmar: desde aquí no se envía ninguna ruta.
      if LBloqueoProyecto = baLoNombran then
        Result := Result + AccionConGrupo(AProyecto, LIds);
      if LBloqueoProyecto = baDejaSinProyecto then
        Result := Result + AccionForzada(LIds);
    end;

    Result := Result + '<h3>' + TrF('Unidades del proyecto (%d)', [Length(LMiembros)]) + '</h3><ul>';
    for LMiembro in LMiembros do
    begin
      Result := Result + '<li><a href="' + Esc(UrlUnidad(ChangeFileExt(LMiembro.Nombre, ''), ARaiz)) + '">' +
        Esc(LMiembro.Nombre) + '</a>';
      if LQuedan.TryGetValue(LowerCase(LMiembro.Ruta), LMotivo) then
        Result := Result + ' <span class="seccion">' + TrF('se queda: %s', [Esc(LMotivo)]) + '</span>';
      Result := Result + '</li>';
    end;
    Result := Result + '</ul>';

    // Lo que el proyecto nombra y no está en el índice: se dice si falta en el disco (p. ej. un submódulo de git sin
    // descargar) o si existe pero no se indexó (carpeta excluida o extensión que el trabajo no incluye).
    LFaltan := TDependencias.MiembrosNoIndexados(AProyecto.ArchivoId);
    if Length(LFaltan) > 0 then
    begin
      Result := Result + '<h3>' + TrF('No indexadas (%d)', [Length(LFaltan)]) + '</h3><p class="resumen">' +
        Tr('El proyecto las nombra, pero no están en el índice, así que no se pueden archivar desde aquí.') + '</p><ul>';
      for LRutaFalta in LFaltan do
        Result := Result + '<li><code>' + Esc(LRutaFalta) + '</code> <span class="seccion">' +
          IfThen(TFile.Exists(LRutaFalta), Tr('existe en el disco: ¿carpeta excluida o extensión sin indexar?'),
          Tr('no existe en el disco')) + '</span></li>';
      Result := Result + '</ul>';
    end;
  finally
    LQuedan.Free;
  end;
end;

function EnLista(const ANombre: string; const ALista: TArray<string>): Boolean;
var
  LElemento: string;
begin
  Result := False;
  for LElemento in ALista do
    if SameText(LElemento, ANombre) then
      Exit(True);
end;

/// <summary>
/// Archiva a la vez los archivos de una dependencia circular (la unidad y sus mutuas). Se habilita solo si ninguna
/// unidad de fuera del grupo los usa; si alguna lo hace, el botón queda deshabilitado con el número de referencias.
/// </summary>
function AccionArchivarCiclo(const AUnidad, ARaiz: string; const AMutuas: TArray<string>): string;
var
  LGrupo: TArray<string>;
  LMiembro, LOcultos: string;
  LDefinicion, LRelacion: TRelacionUnidad;
  LCuenta, LExternos: Integer;
begin
  Result := '';
  LGrupo := AMutuas + [AUnidad];
  LCuenta := 0;
  LExternos := 0;
  LOcultos := '';
  for LMiembro in LGrupo do
  begin
    for LDefinicion in TDependencias.Definiciones(LMiembro, ARaiz) do
      if LDefinicion.ArchivoId > 0 then
      begin
        Inc(LCuenta);
        LOcultos := LOcultos + '<input type="hidden" name="archivo" value="' + IntToStr(LDefinicion.ArchivoId) + '">';
      end;
    for LRelacion in TDependencias.UsadaPor(LMiembro, ARaiz) do
      if not EnLista(LRelacion.Nombre, LGrupo) then
        Inc(LExternos);
  end;
  if LCuenta = 0 then
    Exit;
  if LExternos = 0 then
    Result := TPlantillas.AbrirFormulario('/zombis/archivar', 'archivar-ciclo', '') + LOcultos +
      '<button type="submit" class="peligro">' + TrF('Archivar los %d archivos del ciclo', [LCuenta]) + '</button> ' +
      '<span class="resumen">' + Tr('Solo se usan entre sí: ninguna unidad fuera del ciclo los usa.') + '</span></form>'
  else
    Result := '<p class="archivar-ciclo"><button type="button" disabled>' +
      TrF('Archivar los %d archivos del ciclo', [LCuenta]) + '</button> <span class="resumen">' +
      TrF('No se puede: %d referencia(s) desde fuera del ciclo.', [LExternos]) + '</span></p>';
end;

function Detalle(const AUnidad, ARaiz: string): string;
var
  LDefiniciones, LUsa, LUsadaPor, LProyectos: TArray<TRelacionUnidad>;
  LMutuas: TArray<string>;
  LCentro: TNodoGrafo;
  LDefinicion, LProyecto: TRelacionUnidad;
  LMutua, LEnlaces: string;
begin
  LDefiniciones := TDependencias.Definiciones(AUnidad, ARaiz);
  // Un .dpr o .dpk no define una unidad: si el nombre es el de un proyecto indexado, se muestra su panel.
  if Length(LDefiniciones) = 0 then
  begin
    LProyectos := TDependencias.Proyectos(AUnidad, ARaiz);
    if Length(LProyectos) > 0 then
    begin
      Result := '<h2>' + Esc(AUnidad) + '</h2>';
      for LProyecto in LProyectos do
        Result := Result + PanelProyecto(LProyecto, ARaiz);
      Exit;
    end;
  end;
  LUsa := SinRepetidos(TDependencias.Usa(AUnidad, ARaiz));
  LUsadaPor := SinRepetidos(TDependencias.UsadaPor(AUnidad, ARaiz));
  LMutuas := TDependencias.Mutuas(LUsa, LUsadaPor);

  Result := '<h2>' + Esc(AUnidad) + '</h2>';
  if Length(LDefiniciones) = 0 then
    Result := Result + '<p class="resumen">' + Tr('Esta unidad no está indexada (puede ser de la RTL o de una librería). ' +
      'Se muestran las unidades que la usan.') + '</p>'
  else
    for LDefinicion in LDefiniciones do
      Result := Result + '<p class="resumen"><strong>' + Esc(LDefinicion.Nombre) + '</strong> · <code>' +
        Esc(LDefinicion.Ruta) + '</code> · <a href="/archivo/ver?id=' + IntToStr(LDefinicion.ArchivoId) +
        '">' + Tr('Ver el archivo') + '</a>' + IfThen(LDefinicion.ArchivoId > 0, ' · <a href="/impacto/archivo?id=' +
        IntToStr(LDefinicion.ArchivoId) + '">' + Tr('Impacto de este archivo') + '</a>', '') + '</p>' +
        AccionArchivar(LDefinicion, LUsadaPor, ARaiz);

  if Length(LMutuas) > 0 then
  begin
    LEnlaces := '';
    for LMutua in LMutuas do
      LEnlaces := LEnlaces + IfThen(LEnlaces = '', '', ' ') + '<a href="' + Esc(UrlUnidad(LMutua, ARaiz)) + '">' +
        Esc(LMutua) + '</a>';
    Result := Result + '<p class="aviso-circular"><strong>' + Tr('Dependencia circular:') + '</strong> ' +
      TrF('%s y %s se usan entre sí.', [Esc(AUnidad), LEnlaces]) + '</p>' + AccionArchivarCiclo(AUnidad, ARaiz, LMutuas);
  end;

  LCentro.Texto := AUnidad;
  LCentro.Url := '';
  LCentro.Externo := Length(LDefiniciones) = 0;
  LCentro.Circular := False;
  Result := Result + '<div class="grafo-contenedor">' +
    GrafoSvg(LCentro, NodosDe(LUsadaPor, LMutuas, ARaiz), NodosDe(LUsa, LMutuas, ARaiz), Tr('la usan'), Tr('usa'),
    Tr('Grafo de dependencias de')) + '</div>';

  Result := Result + '<div class="columnas"><section><h3>' + TrF('La usan (%d)', [Length(LUsadaPor)]) + '</h3>' +
    ListaRelaciones(LUsadaPor, ARaiz) + '</section><section><h3>' + TrF('Usa (%d)', [Length(LUsa)]) + '</h3>' +
    ListaRelaciones(LUsa, ARaiz) + '</section></div>';
end;

class function TControladorDependencias.ContenidoDetalle(const AUnidad, ARaiz: string): string;
begin
  Result := Detalle(AUnidad, ARaiz);
end;

class procedure TControladorDependencias.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LUnidad, LRaiz, LCuerpo: string;
  LGrafo: TGrafoUnidades;
begin
  LUnidad := Trim(ParametroConsulta(ARequest, 'unidad'));
  LRaiz := Trim(ParametroConsulta(ARequest, 'raiz'));

  LCuerpo := Formulario(LUnidad, LRaiz);
  if LUnidad = '' then
  begin
    // El grafo se carga una vez y lo usan el camino, el patrón, los acoplamientos y los grupos.
    LGrafo := TGrafoUnidades.Cargar(LRaiz);
    try
      LCuerpo := LCuerpo + Herramientas(LRaiz) +
        Camino(LGrafo, LRaiz, Trim(ParametroConsulta(ARequest, 'camino_desde')),
          Trim(ParametroConsulta(ARequest, 'camino_hasta'))) +
        Patron(LGrafo, LRaiz, Trim(ParametroConsulta(ARequest, 'patron_desde')),
          Trim(ParametroConsulta(ARequest, 'patron_hasta')), Trim(ParametroConsulta(ARequest, 'patron_seccion'))) +
        Resumen(LRaiz) + Acoplamiento(LGrafo, LRaiz) + Grupos(LGrafo, LRaiz);
    finally
      LGrafo.Free;
    end;
  end
  else
    LCuerpo := LCuerpo + Detalle(LUnidad, LRaiz);

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('dependencias.html').Replace(MarcadorDependencias, LCuerpo);
end;

class procedure TControladorDependencias.Exportar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LFormato, LRaiz: string;
  LGrafo: TGrafoUnidades;
begin
  LFormato := LowerCase(Trim(ParametroConsulta(ARequest, 'formato')));
  LRaiz := Trim(ParametroConsulta(ARequest, 'raiz'));
  if (LFormato <> 'graphml') and (LFormato <> 'dot') then
  begin
    AResponse.StatusCode := 400;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := Tr('Formato no válido: usa formato=graphml o formato=dot.');
    Exit;
  end;

  LGrafo := TGrafoUnidades.Cargar(LRaiz);
  try
    AResponse.StatusCode := 200;
    if LFormato = 'graphml' then
    begin
      AResponse.ContentType := 'application/graphml+xml; charset=utf-8';
      AResponse.SetCustomHeader('Content-Disposition', 'attachment; filename="dependencias.graphml"');
      AResponse.Content := TExportacionGrafo.GraphMl(LGrafo);
    end
    else
    begin
      AResponse.ContentType := 'text/vnd.graphviz; charset=utf-8';
      AResponse.SetCustomHeader('Content-Disposition', 'attachment; filename="dependencias.dot"');
      AResponse.Content := TExportacionGrafo.Dot(LGrafo);
    end;
  finally
    LGrafo.Free;
  end;
end;

end.
