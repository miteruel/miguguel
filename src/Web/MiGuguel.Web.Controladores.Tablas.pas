// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Tablas;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Editor de tablas: /tablas (filtros, paginación y consulta SELECT), /tablas/exportar (CSV o JSON) y
  /// /tablas/borrar (borrado de un grupo de filas, con confirmación y solo en tablas de datos del usuario).
  /// </summary>
  TControladorTablas = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Exportar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Borrar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>GET /tablas/editar?t=&amp;id=: formulario para editar una fila de una tabla editable.</summary>
    class procedure EditarFormulario(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /tablas/editar: guarda los cambios de la fila.</summary>
    class procedure Guardar(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  FireDAC.Comp.Client,
  System.JSON,
  System.Math,
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Tablas,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorTablas = '<!--TABLAS-->';
  NumeroFiltros = 3;

function Esc(const ATexto: string): string;
begin
  Result := TBuscador.EscaparHtml(ATexto);
end;

function EtiquetaOperador(const ACodigo: string): string;
begin
  if ACodigo = 'igual' then Result := Tr('es igual a')
  else if ACodigo = 'distinto' then Result := Tr('es distinto de')
  else if ACodigo = 'contiene' then Result := Tr('contiene')
  else if ACodigo = 'empieza' then Result := Tr('empieza por')
  else if ACodigo = 'mayor' then Result := Tr('es mayor que')
  else if ACodigo = 'menor' then Result := Tr('es menor que')
  else if ACodigo = 'nulo' then Result := Tr('es nulo')
  else Result := Tr('no es nulo');
end;

/// <summary>Filtros de las ranuras c1/o1/v1 .. c3/o3/v3 (las vacías se ignoran). Por cuerpo o por URL.</summary>
function FiltrosDe(ARequest: TWebRequest; APorCuerpo: Boolean): TArray<TFiltroTabla>;
var
  I: Integer;
  LLista: TArray<TFiltroTabla>;
  LFiltro: TFiltroTabla;

  function Valor(const ANombre: string): string;
  begin
    if APorCuerpo then
      Result := ParametroCuerpo(ARequest, ANombre)
    else
      Result := ParametroConsulta(ARequest, ANombre);
  end;

begin
  LLista := nil;
  for I := 1 to NumeroFiltros do
  begin
    LFiltro.Columna := Valor('c' + IntToStr(I));
    LFiltro.Operador := Valor('o' + IntToStr(I));
    LFiltro.Valor := Valor('v' + IntToStr(I));
    if LFiltro.Columna = '' then
      Continue;
    if LFiltro.Operador = '' then
      LFiltro.Operador := 'igual';
    SetLength(LLista, Length(LLista) + 1);
    LLista[High(LLista)] := LFiltro;
  end;
  Result := LLista;
end;

/// <summary>Parámetros de filtro en la URL, en orden de ranura, para enlazar la misma vista.</summary>
function ParametrosFiltros(const AFiltros: TArray<TFiltroTabla>): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to Integer(High(AFiltros)) do
    Result := Result + '&c' + IntToStr(I + 1) + '=' + TNetEncoding.URL.Encode(AFiltros[I].Columna) + '&o' +
      IntToStr(I + 1) + '=' + AFiltros[I].Operador + '&v' + IntToStr(I + 1) + '=' +
      TNetEncoding.URL.Encode(AFiltros[I].Valor);
end;

function SelectorTablas(const ATablas: TArray<string>; const AActual: string): string;
var
  LTabla: string;
begin
  Result := '<nav class="tablas-lista"><strong>' + Tr('Tablas:') + '</strong> ';
  for LTabla in ATablas do
    if LTabla = AActual then
      Result := Result + '<span class="activa">' + Esc(LTabla) + '</span> '
    else
      Result := Result + '<a href="/tablas?t=' + TNetEncoding.URL.Encode(LTabla) + '">' + Esc(LTabla) + '</a> ';
  Result := Result + '</nav>';
end;

function FormularioSql(const ASql: string): string;
begin
  Result := '<form class="sql-tablas" method="get" action="/tablas"><label>' +
    Tr('Consulta SELECT (una sentencia, solo lectura)') + ' <textarea name="sql" rows="3">' + Esc(ASql) + '</textarea></label> ' +
    '<button type="submit">' + Tr('Ejecutar') + '</button></form>';
end;

function FormularioFiltros(const ATabla: string; const AColumnas: TArray<string>; const AFiltros: TArray<TFiltroTabla>;
  const AOrden, ASentido: string): string;
var
  I, J: Integer;
  LOpciones, LColumna, LOperador, LValor: string;
  LFiltro: TFiltroTabla;
  LOperadores: TArray<string>;
  LCuenta: Integer;
begin
  LOperadores := TTablas.Operadores;
  Result := '<form class="filtros-tabla" method="get" action="/tablas"><input type="hidden" name="t" value="' +
    Esc(ATabla) + '">';
  LCuenta := Integer(Length(AFiltros));
  for I := 1 to NumeroFiltros do
  begin
    if I <= LCuenta then
      LFiltro := AFiltros[I - 1]
    else
    begin
      LFiltro.Columna := '';
      LFiltro.Operador := 'igual';
      LFiltro.Valor := '';
    end;
    LOpciones := '<option value="">' + Tr('(ninguna)') + '</option>';
    for LColumna in AColumnas do
      LOpciones := LOpciones + '<option value="' + Esc(LColumna) + '"' +
        IfThen(LColumna = LFiltro.Columna, ' selected', '') + '>' + Esc(LColumna) + '</option>';
    LOperador := '';
    for J := 0 to Integer(High(LOperadores)) do
      LOperador := LOperador + '<option value="' + LOperadores[J] + '"' +
        IfThen(LOperadores[J] = LFiltro.Operador, ' selected', '') + '>' + EtiquetaOperador(LOperadores[J]) + '</option>';
    LValor := Esc(LFiltro.Valor);
    Result := Result + '<div class="filtro"><select name="c' + IntToStr(I) + '">' + LOpciones + '</select> ' +
      '<select name="o' + IntToStr(I) + '">' + LOperador + '</select> ' +
      '<input name="v' + IntToStr(I) + '" value="' + LValor + '"></div>';
  end;
  LOpciones := '<option value="">' + Tr('(sin orden)') + '</option>';
  for LColumna in AColumnas do
    LOpciones := LOpciones + '<option value="' + Esc(LColumna) + '"' + IfThen(LColumna = AOrden, ' selected', '') +
      '>' + Esc(LColumna) + '</option>';
  Result := Result + '<label>' + Tr('Ordenar por') + ' <select name="orden">' + LOpciones + '</select></label> ' +
    '<select name="sentido"><option value="asc"' + IfThen(not SameText(ASentido, 'desc'), ' selected', '') +
    '>' + Tr('ascendente') + '</option><option value="desc"' + IfThen(SameText(ASentido, 'desc'), ' selected', '') +
    '>' + Tr('descendente') + '</option></select> <button type="submit">' + Tr('Aplicar') + '</button></form>';
end;

function IndexOfColumna(const AColumnas: TArray<string>; const ANombre: string): Integer;
var
  I: Integer;
begin
  for I := 0 to Integer(High(AColumnas)) do
    if AColumnas[I] = ANombre then
      Exit(I);
  Result := -1;
end;

function TablaHtml(const AResultado: TTablaResultado; const ATabla: string; AEditable: Boolean): string;
var
  LColumna: string;
  LFila: TArray<string>;
  LCelda: string;
  LIdPosicion: Integer;
begin
  if Length(AResultado.Filas) = 0 then
    Exit('<p class="vacio">' + Tr('No hay filas con estos filtros.') + '</p>');
  LIdPosicion := IndexOfColumna(AResultado.Columnas, 'id');
  Result := '<div class="tabla-scroll"><table class="tabla"><thead><tr>';
  if AEditable and (LIdPosicion >= 0) then
    Result := Result + '<th></th>';
  for LColumna in AResultado.Columnas do
    Result := Result + '<th>' + Esc(LColumna) + '</th>';
  Result := Result + '</tr></thead><tbody>';
  for LFila in AResultado.Filas do
  begin
    Result := Result + '<tr>';
    if AEditable and (LIdPosicion >= 0) then
      Result := Result + '<td><a href="/tablas/editar?t=' + TNetEncoding.URL.Encode(ATabla) + '&amp;id=' +
        Esc(LFila[LIdPosicion]) + '">' + Tr('Editar') + '</a></td>';
    for LCelda in LFila do
      Result := Result + '<td>' + Esc(LCelda) + '</td>';
    Result := Result + '</tr>';
  end;
  Result := Result + '</tbody></table></div>';
end;

function Paginacion(const ATabla: string; const AFiltros: TArray<TFiltroTabla>; const AOrden, ASentido: string;
  APagina, ATotal: Integer): string;
var
  LPaginas: Integer;
  LBase: string;
begin
  LPaginas := Max(1, (ATotal + TTablas.FilasPorPagina - 1) div TTablas.FilasPorPagina);
  LBase := '/tablas?t=' + TNetEncoding.URL.Encode(ATabla) + ParametrosFiltros(AFiltros) + '&orden=' +
    TNetEncoding.URL.Encode(AOrden) + '&sentido=' + ASentido + '&pagina=';
  Result := '<p class="paginacion">' + TrF('%d filas. Página %d de %d.', [ATotal, APagina, LPaginas]) + ' ';
  if APagina > 1 then
    Result := Result + '<a href="' + LBase + IntToStr(APagina - 1) + '">← ' + Tr('Anterior') + '</a> ';
  if APagina < LPaginas then
    Result := Result + '<a href="' + LBase + IntToStr(APagina + 1) + '">' + Tr('Siguiente') + ' →</a>';
  Result := Result + '</p>';
end;

function HiddenFiltros(const AFiltros: TArray<TFiltroTabla>): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to Integer(High(AFiltros)) do
    Result := Result + '<input type="hidden" name="c' + IntToStr(I + 1) + '" value="' + Esc(AFiltros[I].Columna) +
      '"><input type="hidden" name="o' + IntToStr(I + 1) + '" value="' + AFiltros[I].Operador +
      '"><input type="hidden" name="v' + IntToStr(I + 1) + '" value="' + Esc(AFiltros[I].Valor) + '">';
end;

function Acciones(const ATabla: string; const AFiltros: TArray<TFiltroTabla>; const AOrden, ASentido: string): string;
var
  LQuery: string;
begin
  LQuery := 't=' + TNetEncoding.URL.Encode(ATabla) + ParametrosFiltros(AFiltros);
  Result := '<p class="acciones-tabla"><a href="/tablas/exportar?' + LQuery + '&formato=csv">' + Tr('Exportar CSV') +
    '</a> · <a href="/tablas/exportar?' + LQuery + '&formato=json">' + Tr('Exportar JSON') + '</a>';
  // Este botón lleva a la vista previa, que dice cuántas filas se borrarían y pide confirmar otra vez.
  if TTablas.EsBorrable(ATabla) and (Length(AFiltros) > 0) then
    Result := Result + '<form class="borrar-grupo" method="post" action="/tablas/borrar" onsubmit="return confirm(''' +
      Tr('¿Borrar las filas que cumplen los filtros?') + ''');">' +
      '<input type="hidden" name="t" value="' + Esc(ATabla) + '">' + HiddenFiltros(AFiltros) +
      '<button type="submit" class="peligro">' + Tr('Borrar las filas que cumplen los filtros…') + '</button></form>';
  Result := Result + '</p>';
end;

function PaginaTablas(const ACuerpo: string): string;
begin
  Result := TPlantillas.Renderizar('tablas.html').Replace(MarcadorTablas, ACuerpo);
end;

class procedure TControladorTablas.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LConexion: TFDConnection;
  LTablas, LColumnas: TArray<string>;
  LTabla, LSql, LOrden, LSentido, LCuerpo: string;
  LFiltros: TArray<TFiltroTabla>;
  LResultado: TTablaResultado;
  LPagina: Integer;
begin
  LConexion := TFabricaConexiones.Conexion;
  LTablas := TTablas.Nombres(LConexion);
  LTabla := ParametroConsulta(ARequest, 't');
  if (LTabla = '') and (Length(LTablas) > 0) then
    LTabla := LTablas[0];
  LSql := Trim(ParametroConsulta(ARequest, 'sql'));
  LOrden := ParametroConsulta(ARequest, 'orden');
  LSentido := LowerCase(ParametroConsulta(ARequest, 'sentido'));
  LPagina := StrToIntDef(ParametroConsulta(ARequest, 'pagina'), 1);
  LFiltros := FiltrosDe(ARequest, False);

  LCuerpo := SelectorTablas(LTablas, LTabla) + FormularioSql(LSql);
  try
    if LSql <> '' then
    begin
      LResultado := TTablas.EjecutarSelect(LConexion, LSql);
      LCuerpo := LCuerpo + '<p class="meta">' + TrF('Consulta de solo lectura: %d filas (máximo %d).',
        [LResultado.Total, TTablas.MaximoSelect]) + '</p>' + TablaHtml(LResultado, '', False);
    end
    else if LTabla <> '' then
    begin
      LColumnas := TTablas.Columnas(LConexion, LTabla);
      LResultado := TTablas.Consultar(LConexion, LTabla, LFiltros, LOrden, LSentido, LPagina, TTablas.FilasPorPagina);
      LCuerpo := LCuerpo + '<h2 class="titulo-tabla">' + TrF('Tabla %s', ['<code>' + Esc(LTabla) + '</code>']) +
        ' <span class="meta">' + IfThen(TTablas.EsEditable(LTabla), TrF('%d filas · editable', [LResultado.Total]),
        TrF('%d filas · solo lectura', [LResultado.Total])) + '</span></h2>' +
        FormularioFiltros(LTabla, LColumnas, LFiltros, LOrden, LSentido) +
        TablaHtml(LResultado, LTabla, TTablas.EsEditable(LTabla)) +
        Paginacion(LTabla, LFiltros, LOrden, LSentido, LPagina, LResultado.Total) +
        Acciones(LTabla, LFiltros, LOrden, LSentido);
    end;
  except
    on E: Exception do
      LCuerpo := LCuerpo + '<p class="vacio">' + Esc(E.Message) + '</p>';
  end;

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaTablas(LCuerpo);
end;

class procedure TControladorTablas.Exportar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTabla, LFormato, LTexto: string;
  LResultado: TTablaResultado;
  LCabeceras: TStringBuilder;
  LFila: TArray<string>;
  LCelda: string;
  LArray: TJSONArray;
  LObjeto: TJSONObject;
  I: Integer;
begin
  LTabla := ParametroConsulta(ARequest, 't');
  LFormato := LowerCase(ParametroConsulta(ARequest, 'formato'));
  try
    LResultado := TTablas.Consultar(TFabricaConexiones.Conexion, LTabla, FiltrosDe(ARequest, False), '', '', 1,
      TTablas.MaximoExportacion);
  except
    on E: Exception do
    begin
      AResponse.StatusCode := 400;
      AResponse.ContentType := 'text/plain; charset=utf-8';
      AResponse.Content := E.Message;
      Exit;
    end;
  end;

  if LFormato = 'json' then
  begin
    LArray := TJSONArray.Create;
    try
      for LFila in LResultado.Filas do
      begin
        LObjeto := TJSONObject.Create;
        for I := 0 to Integer(High(LResultado.Columnas)) do
          LObjeto.AddPair(LResultado.Columnas[I], LFila[I]);
        LArray.AddElement(LObjeto);
      end;
      LTexto := LArray.ToJSON;
    finally
      LArray.Free;
    end;
    AResponse.ContentType := 'application/json; charset=utf-8';
    AResponse.SetCustomHeader('Content-Disposition', 'attachment; filename="' + LTabla + '.json"');
  end
  else
  begin
    LCabeceras := TStringBuilder.Create;
    try
      for I := 0 to Integer(High(LResultado.Columnas)) do
        LCabeceras.Append(IfThen(I > 0, ',', '') + '"' + StringReplace(LResultado.Columnas[I], '"', '""', [rfReplaceAll]) + '"');
      LCabeceras.AppendLine;
      for LFila in LResultado.Filas do
      begin
        for I := 0 to Integer(High(LFila)) do
        begin
          LCelda := StringReplace(LFila[I], '"', '""', [rfReplaceAll]);
          LCabeceras.Append(IfThen(I > 0, ',', '') + '"' + LCelda + '"');
        end;
        LCabeceras.AppendLine;
      end;
      LTexto := LCabeceras.ToString;
    finally
      LCabeceras.Free;
    end;
    AResponse.ContentType := 'text/csv; charset=utf-8';
    AResponse.SetCustomHeader('Content-Disposition', 'attachment; filename="' + LTabla + '.csv"');
  end;
  AResponse.StatusCode := 200;
  AResponse.Content := LTexto;
end;

class procedure TControladorTablas.Borrar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTabla, LCuerpo: string;
  LFiltros: TArray<TFiltroTabla>;
  LConexion: TFDConnection;
  LCuenta: Integer;
begin
  LConexion := TFabricaConexiones.Conexion;
  LTabla := ParametroCuerpo(ARequest, 't');
  LFiltros := FiltrosDe(ARequest, True);
  LCuerpo := '<p><a href="/tablas?t=' + TNetEncoding.URL.Encode(LTabla) + '">← ' + Tr('Volver a la tabla') + '</a></p>';
  try
    if ParametroCuerpo(ARequest, 'confirmar') <> '1' then
    begin
      LCuenta := TTablas.Contar(LConexion, LTabla, LFiltros);
      LCuerpo := LCuerpo + '<h2>' + TrF('Borrar filas de %s', [Esc(LTabla)]) + '</h2><p class="aviso">' +
        TrF('Se borrarán <strong>%d</strong> filas que cumplen los filtros. No se puede deshacer desde MiGuguel.', [LCuenta]) +
        '</p><form method="post" action="/tablas/borrar" onsubmit="return confirm(''' +
        TrF('¿Borrar %d filas? No se puede deshacer.', [LCuenta]) + ''');"><input type="hidden" name="t" value="' +
        Esc(LTabla) + '">' + HiddenFiltros(LFiltros) + '<input type="hidden" name="confirmar" value="1">' +
        '<button type="submit" class="peligro">' + TrF('Borrar %d filas', [LCuenta]) + '</button></form>';
    end
    else
      LCuerpo := LCuerpo + '<p class="aviso">' + TrF('Se han borrado %d filas de %s.',
        [TTablas.Borrar(LConexion, LTabla, LFiltros), Esc(LTabla)]) + '</p>';
  except
    on E: Exception do
      LCuerpo := LCuerpo + '<p class="vacio">' + Esc(E.Message) + '</p>';
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaTablas(LCuerpo);
end;
class procedure TControladorTablas.EditarFormulario(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTabla, LCuerpo, LColumna, LValor: string;
  LId, I: Integer;
  LFiltro: TFiltroTabla;
  LResultado: TTablaResultado;
  LEditables: TArray<string>;
begin
  LTabla := ParametroConsulta(ARequest, 't');
  LId := StrToIntDef(ParametroConsulta(ARequest, 'id'), 0);
  LCuerpo := '<p><a href="/tablas?t=' + TNetEncoding.URL.Encode(LTabla) + '">← ' + Tr('Volver a la tabla') + '</a></p>';
  try
    if not TTablas.EsEditable(LTabla) then
      raise Exception.Create(TrF('Esta tabla no se puede editar: %s', [LTabla]));
    LFiltro.Columna := 'id';
    LFiltro.Operador := 'igual';
    LFiltro.Valor := IntToStr(LId);
    LResultado := TTablas.Consultar(TFabricaConexiones.Conexion, LTabla, TArray<TFiltroTabla>.Create(LFiltro), '', '', 1, 1);
    if Length(LResultado.Filas) = 0 then
      raise Exception.Create(TrF('No existe la fila %d en %s.', [LId, LTabla]));
    LCuerpo := LCuerpo + '<h2>' + TrF('Editar la fila %d de %s', [LId, '<code>' + Esc(LTabla) + '</code>']) + '</h2>' +
      '<form class="editar-fila" method="post" action="/tablas/editar">' +
      '<input type="hidden" name="t" value="' + Esc(LTabla) + '"><input type="hidden" name="id" value="' +
      IntToStr(LId) + '">';
    LEditables := TTablas.ColumnasEditables(LTabla);
    for LColumna in LEditables do
    begin
      I := IndexOfColumna(LResultado.Columnas, LColumna);
      if I >= 0 then
        LValor := LResultado.Filas[0][I]
      else
        LValor := '';
      LCuerpo := LCuerpo + '<label>' + Esc(LColumna) + '<textarea name="' + Esc(LColumna) + '" rows="' +
        IfThen(LColumna = 'texto', '8', '2') + '">' + Esc(LValor) + '</textarea></label>';
    end;
    LCuerpo := LCuerpo + '<p><button type="submit">' + Tr('Guardar') + '</button> <a href="/tablas?t=' +
      TNetEncoding.URL.Encode(LTabla) + '">' + Tr('Cancelar') + '</a></p></form>';
  except
    on E: Exception do
      LCuerpo := LCuerpo + '<p class="vacio">' + Esc(E.Message) + '</p>';
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaTablas(LCuerpo);
end;

class procedure TControladorTablas.Guardar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTabla, LCuerpo: string;
  LId, I: Integer;
  LEditables: TArray<string>;
  LCambios: TArray<TFiltroTabla>;
begin
  LTabla := ParametroCuerpo(ARequest, 't');
  LId := StrToIntDef(ParametroCuerpo(ARequest, 'id'), 0);
  LCuerpo := '<p><a href="/tablas?t=' + TNetEncoding.URL.Encode(LTabla) + '">← ' + Tr('Volver a la tabla') + '</a></p>';
  try
    LEditables := TTablas.ColumnasEditables(LTabla);
    LCambios := nil;
    SetLength(LCambios, Integer(Length(LEditables)));
    for I := 0 to Integer(High(LEditables)) do
    begin
      LCambios[I].Columna := LEditables[I];
      LCambios[I].Operador := 'igual';
      LCambios[I].Valor := ParametroCuerpo(ARequest, LEditables[I]);
    end;
    TTablas.Actualizar(TFabricaConexiones.Conexion, LTabla, LId, LCambios);
    LCuerpo := LCuerpo + '<p class="aviso">' + Tr('Fila guardada.') + '</p>';
  except
    on E: Exception do
      LCuerpo := LCuerpo + '<p class="vacio">' + Esc(E.Message) + '</p>';
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaTablas(LCuerpo);
end;

end.
