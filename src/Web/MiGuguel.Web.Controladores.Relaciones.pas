// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Relaciones;

// Página /relaciones: relaciones entre clases por referencia (qué clases nombra el cuerpo de cada una). Es un grafo de
// «usa», aparte de la herencia (/arbol-clases). Con ?clase=NOMBRE, el grafo de esa clase: a la izquierda las que la
// nombran, a la derecha las que nombra ella; las de composición (un campo guarda una instancia de la otra) llevan ◆ y
// salen además en su propio bloque, con los campos. Sin clase, las más nombradas. Solo lee.

interface

uses
  Web.HTTPApp;

type
  /// <summary>Página /relaciones?trabajo=ID&amp;clase=NOMBRE.</summary>
  TControladorRelaciones = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Generics.Collections,
  System.IOUtils,
  System.Math,
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Relaciones,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.GrafoDependencias,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  // Nodos por lado del grafo: más que esto no se lee, y el SVG se hace enorme.
  MaximoNodos = 30;
  // Filas de la tabla de las más nombradas.
  MaximoFilas = 25;
  // Clases por lado en el bloque «Dónde se nombran», y líneas de código por clase.
  MaximoClasesPorBloque = 8;
  MaximoLineasPorClase = 6;

function UrlClase(ATrabajo: Integer; const ANombre: string): string;
begin
  Result := '/relaciones?trabajo=' + IntToStr(ATrabajo) + '&clase=' + TNetEncoding.URL.Encode(ANombre);
end;

function Nodo(const ATexto, AUrl: string): TNodoGrafo;
begin
  Result := Default(TNodoGrafo);
  Result.Texto := ATexto;
  Result.Url := AUrl;
end;

/// <summary>Lista de trabajos con un enlace a sus relaciones.</summary>
function Selector: string;
var
  LTrabajo: TTrabajo;
  LTrabajos: TArray<TTrabajo>;
begin
  LTrabajos := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
  if Length(LTrabajos) = 0 then
    Exit('<p class="vacio">' + Tr('No hay trabajos indexados.') + '</p>');
  Result := '<p class="meta">' + Tr('Elige un trabajo para ver las relaciones entre sus clases:') + '</p><ul>';
  for LTrabajo in LTrabajos do
    Result := Result + '<li><a href="/relaciones?trabajo=' + IntToStr(LTrabajo.Id) + '">' +
      TPlantillas.Escapar(LTrabajo.Nombre) + '</a></li>';
  Result := Result + '</ul>';
end;

/// <summary>Formulario para elegir la clase. Los nombres repetidos (la misma clase en varias unidades) salen una vez.</summary>
function Formulario(ATrabajo: Integer; const AClases: TArray<TRelacionesPorReferencia>; const AClase: string): string;
var
  LRelaciones: TRelacionesPorReferencia;
  LVistas: TDictionary<string, Boolean>;
begin
  Result := '<form method="get" action="/relaciones" class="ambito"><input type="hidden" name="trabajo" value="' +
    IntToStr(ATrabajo) + '"><label>' + Tr('Clase') + ' <select name="clase">';
  LVistas := TDictionary<string, Boolean>.Create;
  try
    for LRelaciones in AClases do
    begin
      if LVistas.ContainsKey(LowerCase(LRelaciones.Clase.Nombre)) then
        Continue;
      LVistas.Add(LowerCase(LRelaciones.Clase.Nombre), True);
      Result := Result + '<option value="' + TPlantillas.Escapar(LRelaciones.Clase.Nombre) + '"' +
        IfThen(SameText(LRelaciones.Clase.Nombre, AClase), ' selected', '') + '>' +
        TPlantillas.Escapar(LRelaciones.Clase.Nombre) + '</option>';
    end;
  finally
    LVistas.Free;
  end;
  Result := Result + '</select></label> <button type="submit">' + Tr('Ver grafo') + '</button></form>';
end;

/// <summary>Un vínculo como nodo: nombre y número de referencias, con ◆ delante si es de composición.</summary>
function NodoVinculo(ATrabajo: Integer; const AVinculo: TVinculoClase): TNodoGrafo;
begin
  Result := Nodo(IfThen(AVinculo.Campos <> '', '◆ ', '') + AVinculo.Otra.Nombre + ' ×' + IntToStr(AVinculo.Veces),
    UrlClase(ATrabajo, AVinculo.Otra.Nombre));
end;

/// <summary>Cuántos vínculos de la lista son de composición.</summary>
function DeComposicion(const AVinculos: TArray<TVinculoClase>): Integer;
var
  LVinculo: TVinculoClase;
begin
  Result := 0;
  for LVinculo in AVinculos do
    if LVinculo.Campos <> '' then
      Inc(Result);
end;

/// <summary>
/// Bloque «Composición»: las clases que guarda en sus campos y las que la guardan a ella, con los campos. Si alguna unidad
/// del trabajo se indexó antes de que el analizador guardara los campos, lo dice: hasta reindexar falta parte.
/// </summary>
function Composicion(ATrabajo: Integer; const ARelaciones: TRelacionesPorReferencia): string;
var
  LVinculo: TVinculoClase;
  LNombre, LContiene, LContenida: string;
begin
  LNombre := TPlantillas.Escapar(ARelaciones.Clase.Nombre);
  LContiene := '';
  for LVinculo in ARelaciones.Usa do
    if LVinculo.Campos <> '' then
      LContiene := LContiene + '<li><a href="' + UrlClase(ATrabajo, LVinculo.Otra.Nombre) + '">' +
        TPlantillas.Escapar(LVinculo.Otra.Nombre) + '</a> · <code>' + TPlantillas.Escapar(LVinculo.Campos) + '</code></li>';
  LContenida := '';
  for LVinculo in ARelaciones.UsadaPor do
    if LVinculo.Campos <> '' then
      LContenida := LContenida + '<li><a href="' + UrlClase(ATrabajo, LVinculo.Otra.Nombre) + '">' +
        TPlantillas.Escapar(LVinculo.Otra.Nombre) + '</a> · <code>' + TPlantillas.Escapar(LVinculo.Campos) + '</code></li>';
  Result := '<h2>' + Tr('Composición') + '</h2><p class="meta">' + Tr('Una clase contiene a otra si guarda una instancia ' +
    'suya (o un array) en un campo. Un TList<T>, una interfaz o un tipo que no está en el índice cuentan solo como ' +
    'referencia.') + '</p>';
  if TRepositorioTrabajos.PascalAntiguo(TFabricaConexiones.Conexion, ATrabajo) then
    Result := Result + '<p class="aviso">' + Tr('Parte de las unidades se indexó antes de que MiGuguel guardara los campos ' +
      'de las clases: la composición estará completa cuando reindexes el trabajo.') + '</p>';
  Result := Result + '<h3>' + TrF('Qué contiene %s', [LNombre]) + '</h3>';
  if LContiene = '' then
    Result := Result + '<p class="vacio">' + Tr('Ningún campo suyo es de una clase del trabajo.') + '</p>'
  else
    Result := Result + '<ul>' + LContiene + '</ul>';
  Result := Result + '<h3>' + TrF('Quién contiene a %s', [LNombre]) + '</h3>';
  if LContenida = '' then
    Result := Result + '<p class="vacio">' + Tr('Ninguna clase del trabajo la guarda en un campo.') + '</p>'
  else
    Result := Result + '<ul>' + LContenida + '</ul>';
end;

/// <summary>Grafo de la clase: a la izquierda las que la nombran, a la derecha las que nombra ella.</summary>
function Grafo(ATrabajo: Integer; const ARelaciones: TRelacionesPorReferencia): string;
var
  LCentro: TNodoGrafo;
  LUsadaPor, LUsa: TArray<TNodoGrafo>;
  LTotalUsadaPor, LTotalUsa: Integer;
  I: Integer;
begin
  LCentro := Nodo(ARelaciones.Clase.Nombre, '');
  LTotalUsadaPor := Integer(Length(ARelaciones.UsadaPor));
  LTotalUsa := Integer(Length(ARelaciones.Usa));
  SetLength(LUsadaPor, Min(LTotalUsadaPor, MaximoNodos));
  for I := 0 to Integer(High(LUsadaPor)) do
    LUsadaPor[I] := NodoVinculo(ATrabajo, ARelaciones.UsadaPor[I]);
  SetLength(LUsa, Min(LTotalUsa, MaximoNodos));
  for I := 0 to Integer(High(LUsa)) do
    LUsa[I] := NodoVinculo(ATrabajo, ARelaciones.Usa[I]);
  Result := '<div class="grafo">' + GrafoSvg(LCentro, LUsadaPor, LUsa, Tr('la nombran'), Tr('nombra'),
    Tr('Grafo de relaciones de')) + '</div>';
  if (LTotalUsadaPor > MaximoNodos) or (LTotalUsa > MaximoNodos) then
    Result := Result + '<p class="meta">' + TrF('Se dibujan como mucho %d por lado: hay %d que la nombran y %d que ' +
      'nombra.', [MaximoNodos, LTotalUsadaPor, LTotalUsa]) + '</p>';
  Result := Result + '<p class="meta">' + Tr('◆: composición (la clase de la izquierda guarda la del centro en un campo, ' +
    'o la del centro guarda la de la derecha). ×N: cuántas veces la nombra.') + '</p>';
end;

/// <summary>Tabla de las clases que más clases nombran: cuántas las nombran y cuántas referencias suman.</summary>
function MasNombradas(ATrabajo: Integer; const AClases: TArray<TRelacionesPorReferencia>): string;
var
  LOrden: TArray<TRelacionesPorReferencia>;
  LTotal: Integer;
  LRelaciones: TRelacionesPorReferencia;
  LVinculo: TVinculoClase;
  I, J: Integer;
begin
  LOrden := Copy(AClases, 0, Length(AClases));
  // Ordenación simple: las que más clases la nombran primero (el número de clases es pequeño).
  for I := 0 to Integer(High(LOrden)) - 1 do
    for J := I + 1 to Integer(High(LOrden)) do
      if Length(LOrden[J].UsadaPor) > Length(LOrden[I].UsadaPor) then
      begin
        LRelaciones := LOrden[I];
        LOrden[I] := LOrden[J];
        LOrden[J] := LRelaciones;
      end;
  Result := '<h2>' + Tr('Clases más nombradas') + '</h2><table><thead><tr><th>' + Tr('Clase') + '</th><th>' +
    Tr('La nombran') + '</th><th>' + Tr('La contienen') + '</th><th>' + Tr('Referencias') + '</th><th>' + Tr('Archivo') +
    '</th></tr></thead><tbody>';
  for I := 0 to Min(Integer(High(LOrden)), MaximoFilas - 1) do
  begin
    if Length(LOrden[I].UsadaPor) = 0 then
      Break;
    LTotal := 0;
    for LVinculo in LOrden[I].UsadaPor do
      Inc(LTotal, LVinculo.Veces);
    Result := Result + '<tr><td><a href="' + UrlClase(ATrabajo, LOrden[I].Clase.Nombre) + '">' +
      TPlantillas.Escapar(LOrden[I].Clase.Nombre) + '</a></td><td>' + IntToStr(Length(LOrden[I].UsadaPor)) +
      '</td><td>' + IntToStr(DeComposicion(LOrden[I].UsadaPor)) + '</td><td>' + IntToStr(LTotal) + '</td><td>' + TPlantillas.Escapar(ExtractFileName(LOrden[I].Clase.Ruta)) +
      '</td></tr>';
  end;
  Result := Result + '</tbody></table>';
end;

/// <summary>Una línea del código: número y texto actual del archivo (vacío si ya no existe esa línea).</summary>
function LineaTexto(const ALineas: TArray<string>; ANumero: Integer): string;
begin
  if (ANumero >= 1) and (ANumero <= Integer(Length(ALineas))) then
    Result := ALineas[ANumero - 1]
  else
    Result := Tr('(línea fuera del archivo)');
end;

/// <summary>Lee un archivo una vez por página. Si no se puede leer, deja la lista vacía (la línea sale como fuera del archivo).</summary>
function Contenido(const ARuta: string; ACache: TDictionary<string, TArray<string>>): TArray<string>;
begin
  if ACache.TryGetValue(ARuta, Result) then
    Exit;
  try
    Result := TFile.ReadAllLines(ARuta, TEncoding.UTF8);
  except
    SetLength(Result, 0);
  end;
  ACache.Add(ARuta, Result);
end;

/// <summary>Las líneas del cuerpo de ADonde donde nombra a ANombrada, con su código. Son las primeras de la lista.</summary>
function Lineas(ATrabajo: Integer; const ADonde: TClaseRelacion; const ANombrada: string;
  ACache: TDictionary<string, TArray<string>>): string;
var
  LNumeros: TArray<Integer>;
  LTexto: TArray<string>;
  I: Integer;
begin
  LNumeros := TReferenciasClases.LineasQueNombran(ATrabajo, ADonde, ANombrada);
  if Length(LNumeros) = 0 then
    Exit('<p class="meta">' + Tr('Sin líneas en el cuerpo: quizá el archivo cambió desde la última indexación.') +
      '</p>');
  LTexto := Contenido(ADonde.Ruta, ACache);
  Result := '<pre class="frag">';
  for I := 0 to Min(Integer(High(LNumeros)), MaximoLineasPorClase - 1) do
    Result := Result + Format('%5d  ', [LNumeros[I]]) + TPlantillas.Escapar(LineaTexto(LTexto, LNumeros[I])) + sLineBreak;
  Result := Result + '</pre>';
  if Length(LNumeros) > MaximoLineasPorClase then
    Result := Result + '<p class="meta">' + TrF('… y %d líneas más.', [Length(LNumeros) - MaximoLineasPorClase]) +
      '</p>';
end;

/// <summary>Bloques «Dónde se nombran»: quién nombra a la clase y a quién la nombra ella, con las líneas del código.</summary>
function Fragmentos(ATrabajo: Integer; const ARelaciones: TRelacionesPorReferencia): string;
var
  LCache: TDictionary<string, TArray<string>>;
  LVinculo: TVinculoClase;
  I: Integer;
  LNombre: string;
begin
  LNombre := ARelaciones.Clase.Nombre;
  LCache := TDictionary<string, TArray<string>>.Create;
  try
    Result := '<style>.frag{background:var(--superficie);border:1px solid var(--borde);border-radius:var(--radio);' +
      'padding:10px 12px;font-size:13px;overflow-x:auto;white-space:pre}</style>' +
      '<h2>' + Tr('Dónde se nombran') + '</h2>';

    Result := Result + '<h3>' + TrF('Quién nombra a %s', [TPlantillas.Escapar(LNombre)]) + '</h3>';
    if Length(ARelaciones.UsadaPor) = 0 then
      Result := Result + '<p class="vacio">' + Tr('Ninguna clase la nombra.') + '</p>'
    else
    begin
      for I := 0 to Min(Integer(High(ARelaciones.UsadaPor)), MaximoClasesPorBloque - 1) do
      begin
        LVinculo := ARelaciones.UsadaPor[I];
        Result := Result + '<h4><a href="' + UrlClase(ATrabajo, LVinculo.Otra.Nombre) + '">' +
          TPlantillas.Escapar(LVinculo.Otra.Nombre) + '</a> · ' + TPlantillas.Escapar(ExtractFileName(LVinculo.Otra.Ruta)) +
          '</h4>' + Lineas(ATrabajo, LVinculo.Otra, LNombre, LCache);
      end;
      if Length(ARelaciones.UsadaPor) > MaximoClasesPorBloque then
        Result := Result + '<p class="meta">' + TrF('… y %d clases más.',
          [Length(ARelaciones.UsadaPor) - MaximoClasesPorBloque]) + '</p>';
    end;

    Result := Result + '<h3>' + TrF('A quién nombra %s', [TPlantillas.Escapar(LNombre)]) + '</h3>';
    if Length(ARelaciones.Usa) = 0 then
      Result := Result + '<p class="vacio">' + Tr('No nombra a ninguna clase del trabajo.') + '</p>'
    else
    begin
      for I := 0 to Min(Integer(High(ARelaciones.Usa)), MaximoClasesPorBloque - 1) do
      begin
        LVinculo := ARelaciones.Usa[I];
        Result := Result + '<h4><a href="' + UrlClase(ATrabajo, LVinculo.Otra.Nombre) + '">' +
          TPlantillas.Escapar(LVinculo.Otra.Nombre) + '</a></h4>' +
          Lineas(ATrabajo, ARelaciones.Clase, LVinculo.Otra.Nombre, LCache);
      end;
      if Length(ARelaciones.Usa) > MaximoClasesPorBloque then
        Result := Result + '<p class="meta">' + TrF('… y %d clases más.',
          [Length(ARelaciones.Usa) - MaximoClasesPorBloque]) + '</p>';
    end;
  finally
    LCache.Free;
  end;
end;

class procedure TControladorRelaciones.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: Integer;
  LClase: string;
  LClases: TArray<TRelacionesPorReferencia>;
  LRelaciones: TRelacionesPorReferencia;
  LCuerpo: string;
begin
  LTrabajo := StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0);
  LClase := Trim(ParametroConsulta(ARequest, 'clase'));
  if LTrabajo <= 0 then
    LCuerpo := Selector
  else
  begin
    LClases := TReferenciasClases.Todas(LTrabajo);
    LCuerpo := '<p class="meta">' + TrF('Trabajo %d.', [LTrabajo]) + ' <a href="/relaciones">' +
      Tr('Ver todos los trabajos') + '</a>. ' + TrF('Relaciones por referencia: lo que nombra el cuerpo de cada clase. ' +
      'La herencia está en <a href="/arbol-clases?trabajo=%d">el árbol de clases</a>.', [LTrabajo]) + '</p>' +
      Formulario(LTrabajo, LClases, LClase);
    if LClase <> '' then
    begin
      if TReferenciasClases.Buscar(LClases, LClase, LRelaciones) then
        LCuerpo := LCuerpo + Grafo(LTrabajo, LRelaciones) + Composicion(LTrabajo, LRelaciones) +
          Fragmentos(LTrabajo, LRelaciones)
      else
        LCuerpo := LCuerpo + '<p class="vacio">' + TrF('No hay ninguna clase llamada «%s» en este trabajo.',
          [TPlantillas.Escapar(LClase)]) + '</p>';
    end
    else if Length(LClases) = 0 then
      LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No hay clases en este trabajo.') + '</p>'
    else
      LCuerpo := LCuerpo + MasNombradas(LTrabajo, LClases);
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Tr('Relaciones entre clases'))
    .Replace('<!--CONTENIDO-->', LCuerpo);
end;

end.
