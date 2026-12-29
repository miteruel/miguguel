// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Jornada;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// «Mi día»: GET /mi-dia?fecha=&amp;dias=1|7&amp;trabajo=, los encargos de un día o de una semana por trabajo, y
  /// GET /mi-dia/exportar con lo mismo en Markdown (solo=hecho quita los fallos y lo que quedó a medias). Es texto de los
  /// diálogos: para la persona, ninguna herramienta MCP lo da.
  /// </summary>
  TControladorJornada = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Exportar(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.DateUtils,
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Datos.Encargos,
  MiGuguel.Busqueda.Contraste,
  MiGuguel.Busqueda.Jornada,
  MiGuguel.Aplicacion.Aplicacion,
{$IFNDEF SIN_GUGULLM}
  MiGuguel.Web.Controladores.Dialogos,
{$ENDIF}
  MiGuguel.Web.Controladores.Encargos,
  MiGuguel.Web.Controladores.Recetas,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

type
  TPeriodo = record
    /// <summary>El último día que se ve.</summary>
    Dia: TDateTime;
    /// <summary>1 o 7.</summary>
    Dias: Integer;
    Trabajo: string;
    function Primero: TDateTime;
    function Titulo: string;
    function Jornada: TJornada;
    /// <summary>Los parámetros de la dirección para el mismo periodo movido ADesplazamiento días.</summary>
    function Consulta(ADesplazamiento: Integer = 0): string;
  end;

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

function Dia(AFecha: TDateTime): string;
begin
  Result := FormatDateTime('yyyy-mm-dd', AFecha);
end;

function LeerPeriodo(ARequest: TWebRequest): TPeriodo;
begin
  if not TryISO8601ToDate(Trim(ParametroConsulta(ARequest, 'fecha')), Result.Dia) or (Result.Dia > Date) then
    Result.Dia := Date;
  Result.Dia := DateOf(Result.Dia);
  Result.Dias := IfThen(ParametroConsulta(ARequest, 'dias') = '7', '7', '1').ToInteger;
  Result.Trabajo := Copy(Trim(ParametroConsulta(ARequest, 'trabajo')), 1, 120);
end;

function TPeriodo.Primero: TDateTime;
begin
  Result := IncDay(Dia, 1 - Dias);
end;

function TPeriodo.Titulo: string;
begin
  if Dias = 1 then
    Result := TrF('Mi día: %s', [FormatDateTime('yyyy-mm-dd', Dia)])
  else
    Result := TrF('Mi semana: del %s al %s', [FormatDateTime('yyyy-mm-dd', Primero), FormatDateTime('yyyy-mm-dd', Dia)]);
end;

function TPeriodo.Jornada: TJornada;
begin
  Result := TJornadas.Entre(FormatDateTime('yyyy-mm-dd', Primero) + ' 00:00:00',
    FormatDateTime('yyyy-mm-dd', IncDay(Dia, 1)) + ' 00:00:00', Trabajo);
end;

function TPeriodo.Consulta(ADesplazamiento: Integer): string;
begin
  Result := 'fecha=' + FormatDateTime('yyyy-mm-dd', IncDay(Dia, ADesplazamiento)) + '&dias=' + IntToStr(Dias) +
    IfThen(Trabajo = '', '', '&trabajo=' + TNetEncoding.URL.Encode(Trabajo));
end;

function Enlace(const ARuta, ATexto: string): string;
begin
  Result := '<a href="' + Esc(ARuta) + '">' + ATexto + '</a>';
end;

function Navegacion(const APeriodo: TPeriodo): string;
var
  LOtro: TPeriodo;
begin
  LOtro := APeriodo;
  LOtro.Dias := 8 - APeriodo.Dias;
  Result := '<form method="get" action="/mi-dia" class="ambito"><input type="date" name="fecha" value="' + Dia(APeriodo.Dia) +
    '" max="' + Dia(Date) + '" aria-label="' + Esc(Tr('Fecha')) + '"><input type="text" name="trabajo" value="' +
    Esc(APeriodo.Trabajo) + '" placeholder="' + Esc(Tr('Trabajo')) + '" aria-label="' + Esc(Tr('Trabajo')) +
    '" maxlength="120"><input type="hidden" name="dias" value="' + IntToStr(APeriodo.Dias) + '"> <button type="submit">' +
    Tr('Ver') + '</button></form><p>' + Enlace('/mi-dia?' + APeriodo.Consulta(-APeriodo.Dias), '‹ ' + Tr('Anterior'));
  if APeriodo.Dia < Date then
    Result := Result + ' · ' + Enlace('/mi-dia?' + APeriodo.Consulta(APeriodo.Dias), Tr('Siguiente') + ' ›');
  Result := Result + ' · ' + Enlace('/mi-dia?' + LOtro.Consulta, IfThen(APeriodo.Dias = 1, Tr('Ver la semana'),
    Tr('Ver solo el día'))) + '</p>';
end;

function FilaEncargo(const AUno: TEncargoJornada; const APeriodo: TPeriodo): string;
var
  LCommit: TCommitEncargo;
  LDuda: TContrasteDicho;
begin
  Result := '<tr><td>' + Esc(IfThen(APeriodo.Dias > 1, Copy(AUno.Encargo.Inicio, 6, 11), Copy(AUno.Encargo.Inicio, 12, 5))) +
    '</td><td>' + Enlace('/encargo?id=' + IntToStr(AUno.Encargo.Id), Esc(TJornadas.EnCorto(AUno.Encargo.Peticion)));
  for LCommit in AUno.Commits do
    Result := Result + '<div class="meta"><code>' + Esc(Copy(LCommit.CommitGit, 1, 10)) + '</code> ' + Esc(LCommit.Asunto) + '</div>';
  if Length(AUno.Tokens) > 0 then
    Result := Result + '<div class="meta">' + TControladorEncargos.ResumenTokens(AUno.Tokens) + '</div>'
  else if AUno.ContadoEn > 0 then
    Result := Result + '<div class="meta">' + TControladorEncargos.NotaContadoEn(AUno.ContadoEn) + '</div>';
  Result := Result + '</td><td>' + IntToStr(AUno.Encargo.TotalArchivos) + '</td><td>';
  if AUno.AMedias then
    Result := Result + '<div class="' + IfThen(AUno.Fallando = '', 'aviso', 'error') + '">' + Esc(TJornadas.Pendiente(AUno)) + '</div>';
  for LDuda in AUno.Dudas do
    Result := Result + '<div class="aviso">' + TrF('Dijo «%s».', [Esc(TContrasteEncargo.Nombre(LDuda.Dicho.Clase))]) + ' ' +
      Esc(TContrasteEncargo.Explicar(LDuda)) + '</div>';
  if not AUno.AMedias and (Length(AUno.Dudas) = 0) then
    Result := Result + '<span class="ok">' + Tr('terminado') + '</span>';
  Result := Result + '</td><td class="acciones-encargo">';
{$IFNDEF SIN_GUGULLM}
  Result := Result + TControladorDialogos.BotonFila(AUno.Encargo.Id, AUno.Encargo.Fin <> '', '/mi-dia?' + APeriodo.Consulta);
{$ENDIF}
  Result := Result + '</td></tr>';
end;

/// <summary>Las recetas de cada trabajo. Vacío si no se está viendo hoy: un informe dice cómo está ahora, no cómo estaba.</summary>
function Informes(const APeriodo: TPeriodo; const AJornada: TJornada): string;
var
  LGrupo: TGrupoJornada;
  LUno: TEncargoJornada;
  LTrabajos: TArray<string>;
begin
  if APeriodo.Dia < Date then
    Exit('');
  LTrabajos := nil;
  for LGrupo in AJornada.Grupos do
    for LUno in LGrupo.Encargos do
      LTrabajos := LTrabajos + LUno.Encargo.Trabajos.Replace(#13, '').Split([#10]);
  Result := TControladorRecetas.BloqueDelDia(LTrabajos, APeriodo.Trabajo);
end;

function Cuerpo(const APeriodo: TPeriodo): string;
var
  LJornada: TJornada;
  LGrupo: TGrupoJornada;
  LUno: TEncargoJornada;
begin
  LJornada := APeriodo.Jornada;
  Result := '<h2>' + Esc(APeriodo.Titulo) + '</h2><p class="resumen">' + Tr('Qué pediste a los agentes, qué cambió y qué quedó a ' +
    'medias, con tus palabras y con lo que se vio. Lo que haces a mano no sale.') + '</p>' + Navegacion(APeriodo);
  if (TAplicacion.Configuracion <> nil) and (TAplicacion.Configuracion.EncargosTrabajos = '') then
    Result := Result + '<p class="aviso">' + TrF('La captura está apagada. Para encenderla, pon en Estado la clave %s con los ' +
      'trabajos que quieras, separados por comas.', ['<code>EncargosTrabajos</code>']) + '</p>';
  if LJornada.TotalEncargos = 0 then
    Exit(Result + '<p class="vacio">' + Tr('Ningún encargo en estas fechas.') + '</p>' + Informes(APeriodo, LJornada));
  Result := Result + '<p class="recuento-encargo"><span class="cuenta-encargo">' + Tr('Encargos') + ' <strong>' +
    IntToStr(LJornada.TotalEncargos) + '</strong></span><span class="cuenta-encargo">' + Tr('Archivos') + ' <strong>' +
    IntToStr(LJornada.TotalArchivos) + '</strong></span><span class="cuenta-encargo">Commits <strong>' +
    IntToStr(LJornada.TotalCommits) + '</strong></span><span class="cuenta-encargo' + IfThen(LJornada.TotalAMedias > 0, ' duda', '') +
    '">' + Tr('A medias') + ' <strong>' + IntToStr(LJornada.TotalAMedias) + '</strong></span></p>';
  if Length(LJornada.Tokens) > 0 then
    Result := Result + '<p>' + TControladorEncargos.ResumenTokens(LJornada.Tokens) + IfThen(LJornada.SinTokens = 0, '', ' · ' +
      TrF('encargos sin datos: %d', [LJornada.SinTokens])) + '</p>';
  if LJornada.HayMas then
    Result := Result + '<p class="aviso">' + TrF('Solo los últimos %d encargos.', [TEncargos.MaxListado]) + '</p>';
  Result := Result + Informes(APeriodo, LJornada);
  for LGrupo in LJornada.Grupos do
  begin
    Result := Result + '<h3>' + Esc(LGrupo.Trabajo) + ' <small>' + TrF('(encargos: %d, archivos: %d)', [Length(LGrupo.Encargos),
      LGrupo.Archivos]) + '</small></h3>' + IfThen((Length(LGrupo.Tokens) = 0) or (Length(LJornada.Grupos) = 1), '', '<p class="meta">' +
      TControladorEncargos.ResumenTokens(LGrupo.Tokens) + '</p>') + '<div class="tabla-ancha"><table class="tabla"><thead><tr><th>' + Tr('Hora') + '</th><th>' +
      Tr('Qué se pidió') + '</th><th>' + Tr('Archivos') + '</th><th>' + Tr('Cómo quedó') + '</th><th></th></tr></thead><tbody>';
    for LUno in LGrupo.Encargos do
      Result := Result + FilaEncargo(LUno, APeriodo);
    Result := Result + '</tbody></table></div>';
  end;
  Result := Result + '<p>' + Tr('Descargar en Markdown:') + ' ' + Enlace('/mi-dia/exportar?' + APeriodo.Consulta, Tr('todo')) + ' · ' +
    Enlace('/mi-dia/exportar?' + APeriodo.Consulta + '&solo=hecho', Tr('solo lo hecho')) + '</p><p class="meta">' +
    Tr('«Solo lo hecho» quita los fallos y lo que quedó a medias, pero lleva tus peticiones tal como las escribiste: léelo antes ' +
    'de mandárselo a nadie.') + '</p><p class="meta">' + TrF('Lo que cambió carpeta a carpeta está en el %s.',
    ['<a href="/boletin">' + Tr('Boletín de cambios') + '</a>']) + '</p>';
end;

class procedure TControladorJornada.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('proyecto.html').Replace('<!--PROYECTO-->', Cuerpo(LeerPeriodo(ARequest)));
end;

class procedure TControladorJornada.Exportar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LPeriodo: TPeriodo;
begin
  LPeriodo := LeerPeriodo(ARequest);
  AResponse.StatusCode := 200;
  AResponse.ContentType := 'text/markdown; charset=utf-8';
  AResponse.SetCustomHeader('Content-Disposition', 'attachment; filename="' + IfThen(LPeriodo.Dias = 1, 'mi-dia-', 'mi-semana-') +
    Dia(LPeriodo.Dia) + '.md"');
  AResponse.Content := TJornadas.Markdown(LPeriodo.Jornada, LPeriodo.Titulo, ParametroConsulta(ARequest, 'solo') = 'hecho');
end;

end.
