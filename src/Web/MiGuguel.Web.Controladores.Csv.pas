// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Csv;

// Análisis de CSV y TSV indexados: /csv lista los archivos, /csv/ver?id=N muestra el perfil de cada columna y, si hay
// una pregunta en curso, su resultado. /csv/preguntar lanza una pregunta en lenguaje natural (con IA, vía Ollama) en
// segundo plano. La ruta sale siempre de la base (por id), nunca del cliente.

interface

uses
  Web.HTTPApp;

type
  TControladorCsv = class sealed
  public
    /// <summary>GET /csv: los CSV y TSV indexados, con enlace a su análisis.</summary>
    class procedure Lista(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>GET /csv/ver?id=N[&amp;trabajo=T]: perfil de cada columna y estado de la pregunta T, si la hay.</summary>
    class procedure Ver(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /csv/preguntar: lanza una pregunta sobre el CSV en segundo plano y muestra la página con su estado.</summary>
    class procedure Preguntar(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.SysUtils,
  System.StrUtils,
  MiGuguel.Estructuras.Consulta,
  MiGuguel.Estructuras.Perfil,
  MiGuguel.Estructuras.Preguntas,
  MiGuguel.Datos.Archivos,
  MiGuguel.Indexador.Codificacion,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Semantica.Interfaces,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  /// <summary>Tamaño máximo de un CSV que se analiza entero.</summary>
  MaximoBytesCsv = 20 * 1024 * 1024;
  /// <summary>Archivos que se listan como máximo.</summary>
  MaximoArchivosLista = 500;
  /// <summary>Longitud máxima de una pregunta.</summary>
  MaximoLongitudPregunta = 500;
  MarcadorContenido = '<!--CONTENIDO-->';
  MarcadorTitulo = '<!--TITULO-->';
  EstiloCsv =
    '<style>' +
    '.csv-resumen{display:flex;flex-wrap:wrap;gap:12px;margin:8px 0}' +
    '.csv-kpi{background:var(--superficie);border:1px solid var(--borde);border-radius:var(--radio);padding:10px 14px;flex:1 1 140px;min-width:0}' +
    '.csv-kpi b{display:block;font-size:20px;font-variant-numeric:tabular-nums}' +
    '.csv-kpi span{color:var(--secundario);font-size:12px}' +
    '.csv-col{background:var(--superficie);border:1px solid var(--borde);border-radius:var(--radio);padding:10px 14px;margin:8px 0;min-width:0}' +
    '.csv-col h3{font-size:15px;margin:0 0 4px;overflow-wrap:anywhere}' +
    '.csv-tipo{font-size:11px;border:1px solid var(--acento);color:var(--acento);border-radius:4px;padding:0 5px;margin-left:6px;font-weight:400}' +
    '.csv-datos{font-size:13px;color:var(--secundario);margin:2px 0 6px}' +
    '.csv-frec{display:grid;gap:4px}' +
    '.csv-frec-fila{display:grid;grid-template-columns:minmax(0,220px) 1fr auto;gap:8px;align-items:center;font-size:13px;min-width:0}' +
    '.csv-frec-fila span:first-child{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}' +
    '.csv-pista{height:8px;background:var(--borde);border-radius:4px}' +
    '.csv-relleno{height:8px;background:var(--acento);border-radius:4px}' +
    '.csv-num{text-align:right;font-variant-numeric:tabular-nums;color:var(--secundario)}' +
    '.csv-tabla{overflow-x:auto;background:var(--superficie);border:1px solid var(--borde);border-radius:var(--radio)}' +
    '.csv-tabla table{border-collapse:collapse;width:100%;font-size:13px}' +
    '.csv-tabla th,.csv-tabla td{text-align:left;padding:6px 10px;border-bottom:1px solid var(--borde);vertical-align:top}' +
    '.csv-tabla th{color:var(--secundario);font-size:12px;text-transform:uppercase;letter-spacing:.04em}' +
    '.csv-pregunta{display:flex;flex-wrap:wrap;gap:8px;margin:8px 0}' +
    '.csv-pregunta input[type=text]{flex:1 1 320px;min-width:0;padding:8px;border:1px solid var(--borde);border-radius:8px;background:var(--superficie);color:var(--texto)}' +
    '.csv-pregunta button{padding:8px 14px;border-radius:8px;border:0;background:var(--acento);color:var(--acento-texto);cursor:pointer}' +
    '.csv-narrativa{font-size:14px;margin:8px 0}' +
    '</style>';

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

function Numero(AValor: Double): string;
begin
  Result := FormatFloat('#,##0.##', AValor);
end;

function Entero(AValor: Int64): string;
begin
  Result := FormatFloat('#,##0', AValor);
end;

function Porcentaje(AParte, ATotal: Integer): string;
begin
  if ATotal <= 0 then
    Result := '0'
  else
    Result := FormatFloat('0.#', 100 * AParte / ATotal);
end;

function NombreSeparador(ASeparador: Char): string;
begin
  case ASeparador of
    ';': Result := Tr('punto y coma');
    #9: Result := Tr('tabulador');
  else
    Result := Tr('coma');
  end;
end;

/// <summary>
/// Etiqueta del tipo de una columna. El tipo es un código de TPerfilCsv («numérico», «fecha»...) que se compara en otras
/// unidades: se traduce solo al mostrarlo.
/// </summary>
function EtiquetaTipo(const ATipo: string): string;
begin
  if ATipo = 'vacía' then
    Result := Tr('vacía')
  else if ATipo = 'numérico' then
    Result := Tr('numérico')
  else if ATipo = 'fecha' then
    Result := Tr('fecha')
  else if ATipo = 'booleano' then
    Result := Tr('booleano')
  else if ATipo = 'categórico' then
    Result := Tr('categórico')
  else if ATipo = 'texto' then
    Result := Tr('texto')
  else
    Result := ATipo;
end;

function Pagina(const ATitulo, ACuerpo: string): string;
begin
  Result := TPlantillas.Renderizar('informe.html').Replace(MarcadorTitulo, Esc(ATitulo)).Replace(MarcadorContenido, ACuerpo);
end;

function MensajeError(const AMensaje: string): string;
begin
  Result := EstiloCsv + '<p class="csv-datos">' + Esc(AMensaje) + '</p><p><a href="/csv">' +
    Tr('Volver a la lista de CSV') + '</a></p>';
end;

/// <summary>Lee el texto de un CSV o TSV indexado, por su id. False con AError si no se puede.</summary>
function LeerIndexado(AId: Integer; out ARuta, ATexto, AError: string): Boolean;
var
  LBytes: TBytes;
  LCodificacion: TCodificacion;
  LEncontrado: Boolean;
begin
  Result := False;
  ARuta := '';
  ATexto := '';
  AError := '';
  LEncontrado := TRepositorioArchivos.RutaDeCsv(AId, ARuta);

  if not LEncontrado then
    AError := Tr('Ese archivo no está indexado como CSV o TSV.')
  else if not TFile.Exists(ARuta) then
    AError := TrF('El archivo ya no existe en disco: %s. Reindexa su trabajo.', [ExtractFileName(ARuta)])
  else if TFile.GetSize(ARuta) > MaximoBytesCsv then
    AError := Tr('El archivo pesa más de 20 MB; el análisis se limita a archivos de hasta ese tamaño.')
  else
  begin
    LBytes := TFile.ReadAllBytes(ARuta);
    LCodificacion := TDetectorCodificacion.Detectar(LBytes, ATexto);
    if LCodificacion = cdBinario then
      AError := TrF('%s no es un archivo de texto.', [ExtractFileName(ARuta)])
    else
      Result := True;
  end;
end;

/// <summary>Estadísticas y valores más frecuentes de una columna, en HTML.</summary>
function ColumnaHtml(const AColumna: TColumnaPerfil; AFilas: Integer): string;
var
  LDatos: TStringBuilder;
  LFrecuente: TValorFrecuente;
  LMaximo, LAncho: Integer;
begin
  LDatos := TStringBuilder.Create;
  try
    LDatos.Append('<section class="csv-col"><h3>' + Esc(AColumna.Nombre) + '<span class="csv-tipo">' +
      Esc(EtiquetaTipo(AColumna.Tipo)) + '</span></h3>');
    LDatos.Append('<p class="csv-datos">' + TrF('%s vacíos (%s %%) · %s valores distintos', [Entero(AColumna.Vacios),
      Porcentaje(AColumna.Vacios, AFilas), Entero(AColumna.Distintos)]) + '</p>');

    if AColumna.Tipo = 'numérico' then
      LDatos.Append('<p class="csv-datos">' + TrF('Mínimo %s · máximo %s · media %s · mediana %s · desviación %s · ' +
        'atípicos (IQR) %s', [Numero(AColumna.Minimo), Numero(AColumna.Maximo), Numero(AColumna.Media),
        Numero(AColumna.Mediana), Numero(AColumna.Desviacion), Entero(AColumna.Atipicos)]) + '</p>')
    else if AColumna.Tipo = 'fecha' then
      LDatos.Append('<p class="csv-datos">' + TrF('Desde %s hasta %s', [Esc(AColumna.FechaMinima),
        Esc(AColumna.FechaMaxima)]) + '</p>');

    if Length(AColumna.MasFrecuentes) > 0 then
    begin
      LMaximo := 1;
      for LFrecuente in AColumna.MasFrecuentes do
        if LFrecuente.Cantidad > LMaximo then
          LMaximo := LFrecuente.Cantidad;
      LDatos.Append('<p class="csv-datos">' + Tr('Valores más frecuentes') + '</p><div class="csv-frec">');
      for LFrecuente in AColumna.MasFrecuentes do
      begin
        LAncho := Integer(Round(100 * LFrecuente.Cantidad / LMaximo));
        LDatos.Append('<div class="csv-frec-fila"><span title="' + Esc(LFrecuente.Valor) + '">' +
          IfThen(LFrecuente.Valor = '', Tr('(vacío)'), Esc(LFrecuente.Valor)) + '</span><div class="csv-pista">' +
          '<div class="csv-relleno" style="width:' + IntToStr(LAncho) + '%"></div></div><span class="csv-num">' +
          Entero(LFrecuente.Cantidad) + '</span></div>');
      end;
      LDatos.Append('</div>');
    end;
    LDatos.Append('</section>');
    Result := LDatos.ToString;
  finally
    LDatos.Free;
  end;
end;

/// <summary>Formulario para hacer una pregunta sobre el archivo.</summary>
function FormularioPregunta(AId: Integer): string;
begin
  Result := '<form class="csv-pregunta" method="post" action="/csv/preguntar">' +
    '<input type="hidden" name="id" value="' + IntToStr(AId) + '">' +
    '<input type="text" name="pregunta" maxlength="' + IntToStr(MaximoLongitudPregunta) + '" required ' +
    'placeholder="' + Tr('Por ejemplo: cuántas filas hay por región, o la suma de ventas agrupada por año') + '">' +
    '<button type="submit">' + Tr('Preguntar a la IA') + '</button></form>' +
    '<p class="csv-datos">' + Tr('La IA traduce la pregunta a una consulta sobre las columnas y MiGuguel hace el ' +
    'cálculo. Necesita Ollama con SemanticaActiva=1.') + '</p>';
end;

/// <summary>Tabla de resultados y comentario, o el motivo por el que no hubo respuesta.</summary>
function RespuestaHtml(const ARespuesta: TRespuestaCsv): string;
var
  LSb: TStringBuilder;
  LFila: TArray<string>;
  LValor: string;
begin
  LSb := TStringBuilder.Create;
  try
    LSb.Append('<section class="csv-col"><h3>' + Tr('Respuesta') + '</h3>');
    LSb.Append('<p class="csv-datos">' + TrF('Pregunta: %s', [Esc(ARespuesta.Pregunta)]) + '</p>');
    if ARespuesta.Error <> '' then
      LSb.Append('<p class="csv-datos">' + Esc(ARespuesta.Error) + '</p>')
    else
    begin
      LSb.Append('<p class="csv-datos">' + TrF('Consulta: %s', [Esc(ARespuesta.Consulta)]) + '</p>');
      if ARespuesta.Narrativa <> '' then
        LSb.Append('<p class="csv-narrativa">' + Esc(ARespuesta.Narrativa) + '</p>');
      LSb.Append('<div class="csv-tabla"><table><thead><tr>');
      for LValor in ARespuesta.Tabla.Columnas do
        LSb.Append('<th>' + Esc(LValor) + '</th>');
      LSb.Append('</tr></thead><tbody>');
      for LFila in ARespuesta.Tabla.Filas do
      begin
        LSb.Append('<tr>');
        for LValor in LFila do
          LSb.Append('<td>' + Esc(LValor) + '</td>');
        LSb.Append('</tr>');
      end;
      LSb.Append('</tbody></table></div>');
      if ARespuesta.Tabla.Truncada then
        LSb.Append('<p class="csv-datos">' + TrF('Se muestran las primeras %d filas del resultado.', [MaximoFilasTabla]) +
          '</p>');
    end;
    LSb.Append('</section>');
    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

/// <summary>Estado de la pregunta T: en curso (con actualización automática), resultado o aviso de que ya no existe.</summary>
function SeccionPregunta(AId: Integer; const ATrabajo: string): string;
var
  LRespuesta: TRespuestaCsv;
begin
  Result := '';
  if ATrabajo = '' then
    Exit;
  case TPreguntasCsv.Estado(ATrabajo, LRespuesta) of
    etNoExiste:
      Result := '<p class="csv-datos">' + Tr('Esa pregunta ya no está disponible. Hazla de nuevo.') + '</p>';
    etEnCurso:
      Result := '<p class="csv-datos">' + Tr('Consultando al modelo… la página se actualiza sola.') + ' ' +
        '<a href="/csv/ver?id=' + IntToStr(AId) + '&amp;trabajo=' + Esc(ATrabajo) + '">' + Tr('Actualizar ahora') +
        '</a></p>' +
        '<script>setTimeout(function(){location.reload();},3000);</script>';
    etTerminado:
      Result := RespuestaHtml(LRespuesta);
  end;
end;

/// <summary>Página del perfil de un archivo, con la pregunta T si la hay.</summary>
function PaginaPerfil(AId: Integer; const ATrabajo: string): string;
var
  LRuta, LTexto, LError, LNombre: string;
  LInforme: TInformePerfil;
  LColumna: TColumnaPerfil;
  LSb: TStringBuilder;
begin
  if not LeerIndexado(AId, LRuta, LTexto, LError) then
    Exit(Pagina(Tr('Análisis de CSV'), MensajeError(LError)));

  LNombre := ExtractFileName(LRuta);
  LInforme := TPerfilCsv.Analizar(LTexto);
  LSb := TStringBuilder.Create;
  try
    LSb.Append(EstiloCsv);
    LSb.Append('<div class="csv-resumen">');
    LSb.Append('<div class="csv-kpi"><b>' + Entero(LInforme.Filas) + '</b><span>' + Tr('filas de datos') +
      '</span></div>');
    LSb.Append('<div class="csv-kpi"><b>' + Entero(LInforme.Columnas) + '</b><span>' + Tr('columnas') + '</span></div>');
    LSb.Append('<div class="csv-kpi"><b>' + Entero(LInforme.FilasDuplicadas) + '</b><span>' + Tr('filas repetidas') +
      '</span></div>');
    LSb.Append('<div class="csv-kpi"><b>' + NombreSeparador(LInforme.Separador) + '</b><span>' + Tr('separador') +
      '</span></div>');
    LSb.Append('</div>');
    if LInforme.Truncado then
      LSb.Append('<p class="csv-datos">' + TrF('%s · solo se analizaron las primeras %s filas', [Esc(LNombre),
        Entero(MaximoFilasPerfil)]) + '</p>')
    else
      LSb.Append('<p class="csv-datos">' + Esc(LNombre) + '</p>');
    LSb.Append(FormularioPregunta(AId));
    LSb.Append(SeccionPregunta(AId, ATrabajo));
    for LColumna in LInforme.Perfiles do
      LSb.Append(ColumnaHtml(LColumna, LInforme.Filas));
    LSb.Append('<p class="csv-datos"><a href="/csv">' + Tr('Volver a la lista de CSV') + '</a></p>');
    Result := Pagina(Tr('Análisis de CSV'), LSb.ToString);
  finally
    LSb.Free;
  end;
end;

class procedure TControladorCsv.Lista(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LArchivo: TArchivoCsv;
  LCuerpo: TStringBuilder;
  LFilas: Integer;
  LTamano: Int64;
begin
  LCuerpo := TStringBuilder.Create;
  try
    LCuerpo.Append(EstiloCsv);
    LCuerpo.Append('<p class="csv-datos">' + Tr('CSV y TSV indexados. Pulsa «Analizar» para ver el perfil de cada ' +
      'columna: tipo, vacíos, valores distintos, estadísticas, atípicos y valores más frecuentes. Solo lectura.') +
      '</p>');
    LCuerpo.Append('<div class="csv-tabla"><table><thead><tr><th>' + Tr('Archivo') + '</th><th>' + Tr('Trabajo') +
      '</th><th>' + Tr('Tamaño') + '</th><th></th></tr></thead><tbody>');
    LFilas := 0;
    for LArchivo in TRepositorioArchivos.ListarCsv(MaximoArchivosLista) do
    begin
      LTamano := LArchivo.Tamano;
      LCuerpo.Append('<tr><td><code>' + Esc(ExtractFileName(LArchivo.Ruta)) + '</code></td><td>' +
        Esc(LArchivo.Trabajo) + '</td><td class="csv-num">' + Entero(LTamano div 1024) + ' KB</td><td>' +
        '<a href="/csv/ver?id=' + IntToStr(LArchivo.Id) + '">' + Tr('Analizar') + '</a></td></tr>');
      Inc(LFilas);
    end;
    LCuerpo.Append('</tbody></table></div>');
    if LFilas = 0 then
      LCuerpo.Append('<p class="csv-datos">' + Tr('No hay CSV ni TSV indexados. Indexa una carpeta con esas ' +
        'extensiones.') + '</p>');

    AResponse.StatusCode := 200;
    AResponse.ContentType := TipoHtml;
    AResponse.Content := Pagina(Tr('Análisis de CSV'), LCuerpo.ToString);
  finally
    LCuerpo.Free;
  end;
end;

class procedure TControladorCsv.Ver(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaPerfil(StrToIntDef(ParametroConsulta(ARequest, 'id'), 0),
    ParametroConsulta(ARequest, 'trabajo'));
end;

class procedure TControladorCsv.Preguntar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
  LPregunta, LRuta, LTexto, LError, LTrabajo: string;
  LFilas, LDatos: TArray<TArray<string>>;
  LInforme: TInformePerfil;
  LTruncado: Boolean;
  LCabecera: TArray<string>;
  LProveedor: IProveedorChat;
begin
  LId := StrToIntDef(ParametroCuerpo(ARequest, 'id'), 0);
  LPregunta := Trim(ParametroCuerpo(ARequest, 'pregunta'));
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;

  if (LPregunta = '') or (Length(LPregunta) > MaximoLongitudPregunta) then
  begin
    AResponse.Content := Pagina(Tr('Análisis de CSV'), MensajeError(TrF('Escribe una pregunta de hasta %d caracteres.',
      [MaximoLongitudPregunta])));
    Exit;
  end;
  if not LeerIndexado(LId, LRuta, LTexto, LError) then
  begin
    AResponse.Content := Pagina(Tr('Análisis de CSV'), MensajeError(LError));
    Exit;
  end;

  LProveedor := TAplicacion.ProveedorChat;
  if LProveedor = nil then
  begin
    AResponse.Content := Pagina(Tr('Análisis de CSV'), MensajeError(Tr('No hay proveedor de chat configurado.')));
    Exit;
  end;

  LFilas := TPerfilCsv.Filas(LTexto, TPerfilCsv.DetectarSeparador(LTexto), MaximoFilasPerfil + 1, LTruncado);
  if Length(LFilas) = 0 then
  begin
    AResponse.Content := Pagina(Tr('Análisis de CSV'), MensajeError(Tr('El archivo está vacío.')));
    Exit;
  end;
  LInforme := TPerfilCsv.Analizar(LTexto);
  LCabecera := LFilas[0];
  LDatos := Copy(LFilas, 1, Length(LFilas) - 1);
  LTrabajo := TPreguntasCsv.Lanzar(LProveedor, LInforme, LCabecera, LDatos, LPregunta);
  AResponse.Content := PaginaPerfil(LId, LTrabajo);
end;

end.
