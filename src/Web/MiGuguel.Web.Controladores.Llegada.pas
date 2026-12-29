// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Llegada;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// «Cómo se llegó aquí»: GET /archivo/historia?id=N, los encargos, commits, decisiones, notas y experimentos de un archivo, en
  /// una línea de tiempo. El visor lo carga dentro al desplegarlo (htmx) y también es una página. La ruta sale de la base con
  /// el id; el cliente nunca envía una ruta.
  /// </summary>
  TControladorLlegada = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>
    /// GET /archivo/linea?id=N&amp;linea=L: qué commit cambió por última vez esa línea y de qué encargo salió. El visor lo pide al
    /// pulsar un número de línea (estaticos\visor.js); suelta, es una página.
    /// </summary>
    class procedure Linea(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>El desplegable que el visor pone encima del código. No calcula nada hasta que se abre.</summary>
    class function Desplegable(AArchivoId: Integer): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Datos.Decisiones,
  MiGuguel.Datos.Encargos,
  MiGuguel.Datos.Notas,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Experimentos,
  MiGuguel.Busqueda.Llegada,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MaxPeticion = 160;

type
  TFila = TPair<string, string>; // fecha y HTML

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

function EnCorto(const ATexto: string): string;
begin
  Result := Trim(ATexto.Replace(#13, ' ').Replace(#10, ' '));
  if Length(Result) > MaxPeticion then
    Result := Copy(Result, 1, MaxPeticion - 1) + '…';
end;

function Ruta(AArchivoId: Integer): string;
begin
  Result := '/archivo/historia?id=' + IntToStr(AArchivoId);
end;

class function TControladorLlegada.Desplegable(AArchivoId: Integer): string;
begin
  Result := '<details class="visor-llegada" hx-get="' + Ruta(AArchivoId) + '" hx-trigger="toggle once" ' +
    'hx-target="find .visor-llegada-cuerpo"><summary>' + Tr('Cómo se llegó aquí') + '</summary><div class="visor-llegada-cuerpo">' +
    '<p class="meta"><a href="' + Ruta(AArchivoId) + '">' + Tr('Encargos, commits y decisiones de este archivo') +
    '</a></p></div><form method="get" action="/archivo/linea" class="ambito"><input type="hidden" name="id" value="' +
    IntToStr(AArchivoId) + '"><label>' + Tr('Motivo de la línea') + ' <input type="number" name="linea" min="1" required></label> ' +
    '<button type="submit">' + Tr('Ver') + '</button></form></details>';
end;

function EnlaceEncargo(AId: Integer): string;
begin
  Result := '<a href="/encargo?id=' + IntToStr(AId) + '">' + TrF('encargo %d', [AId]) + '</a>';
end;

/// <summary>De qué encargo salió un commit, con lo que se puede asegurar.</summary>
function TextoLlegada(const ACommit: TCommitArchivo): string;
var
  LId: Integer;
  LEnlaces: string;
begin
  LEnlaces := '';
  for LId in ACommit.Encargos do
    LEnlaces := LEnlaces + IfThen(LEnlaces = '', '', ', ') + EnlaceEncargo(LId);
  case ACommit.Llegada of
    laEste:
      Result := '<strong>' + Tr('Este encargo') + ':</strong> ' + LEnlaces;
    laAntes:
      Result := '<strong>' + Tr('Cambiado en este encargo y confirmado después') + ':</strong> ' + LEnlaces;
    laVarios:
      Result := '<strong>' + Tr('Uno o varios de estos') + ':</strong> ' + LEnlaces;
    laEnMarcha:
      Result := Tr('Hay un encargo sin terminar: se sabrá cuando acabe.');
  else
    Result := Tr('Solo el commit: ningún encargo capturado lo explica.');
  end;
end;

/// <summary>Lo que se sabe de una línea, en unas pocas líneas de texto.</summary>
function CuerpoLinea(const ALinea: TLineaArchivo): string;
const
  MaxPeticiones = 5;
var
  I: Integer;
  LEncargo: TEncargo;
begin
  if not ALinea.ConGit then
    Exit('<p class="aviso">' + Tr('Git no sabe de dónde sale esta línea: el archivo no está en un repositorio o ya no tiene esa ' +
      'línea.') + '</p>');
  if ALinea.SinConfirmar then
  begin
    Result := '<p><strong>' + Tr('Todavía no está en ningún commit.') + '</strong> ';
    if ALinea.Commit.Llegada = laEnMarcha then
      Result := Result + Tr('Hay un encargo sin terminar: puede ser suya.')
    else if Length(ALinea.Commit.Encargos) = 0 then
      Result := Result + Tr('Ningún encargo capturado la explica: pudo cambiarse a mano.')
    else
      Result := Result + Tr('Pudo cambiarse a mano o en alguno de estos encargos, que dejaron el archivo sin confirmar:');
    Result := Result + '</p>';
  end
  else
    Result := '<p><code>' + Esc(Copy(ALinea.Commit.CommitGit, 1, 10)) + '</code> ' + Esc(ALinea.Commit.Asunto) + '<br><small>' +
      Esc(ALinea.Commit.Fecha) + ' · ' + Esc(ALinea.Commit.Autor) + ' · ' + TextoLlegada(ALinea.Commit) + '</small></p>';
  if Length(ALinea.Commit.Encargos) = 0 then
    Exit;
  Result := Result + '<ul>';
  for I := 0 to Integer(High(ALinea.Commit.Encargos)) do
    if (I < MaxPeticiones) and TEncargos.Obtener(ALinea.Commit.Encargos[I], LEncargo) then
      Result := Result + '<li>' + Esc(LEncargo.Inicio) + ' · <a href="/encargo?id=' + IntToStr(LEncargo.Id) + '">' +
        Esc(IfThen(LEncargo.Peticion = '', Tr('(sin texto)'), EnCorto(LEncargo.Peticion))) + '</a></li>';
  Result := Result + '</ul>';
  if Length(ALinea.Commit.Encargos) > MaxPeticiones then
    Result := Result + '<p class="meta">' + TrF('y %d más', [Integer(Length(ALinea.Commit.Encargos)) - MaxPeticiones]) + '</p>';
end;

class procedure TControladorLlegada.Linea(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId, LLinea: Integer;
  LRuta, LCuerpo: string;
begin
  LId := StrToIntDef(ParametroConsulta(ARequest, 'id'), 0);
  LLinea := StrToIntDef(ParametroConsulta(ARequest, 'linea'), 0);
  LRuta := '';
  if LId > 0 then
    LRuta := TBuscador.RutaArchivo(LId);
  AResponse.ContentType := TipoHtml;
  if LRuta = '' then
  begin
    AResponse.StatusCode := 404;
    LCuerpo := '<p class="vacio">' + Tr('Ese archivo no está en el índice.') + '</p>';
  end
  else
  begin
    AResponse.StatusCode := 200;
    LCuerpo := CuerpoLinea(TLlegada.DeLinea(LRuta, LLinea));
  end;
  if ARequest.GetFieldByName('HX-Request') <> '' then
    AResponse.Content := LCuerpo
  else
    AResponse.Content := TPlantillas.Renderizar('proyecto.html').Replace('<!--PROYECTO-->', '<h2>' + Tr('Motivo de la línea') +
      '</h2>' + IfThen(LRuta = '', '', '<p><a href="/archivo/ver?id=' + IntToStr(LId) + '&amp;linea=' + IntToStr(LLinea) + '#L' +
      IntToStr(LLinea) + '">' + Esc(LRuta) + ':' + IntToStr(LLinea) + '</a></p>') + LCuerpo);
end;

function NombreCambio(const AToque: TToqueArchivo): string;
begin
  if AToque.Cambio = 'nuevo' then
    Result := Tr('lo creó')
  else if AToque.Cambio = 'borrado' then
    Result := Tr('lo borró')
  else if AToque.Cambio = 'confirmado' then
    Result := Tr('no lo cambió: solo hizo el commit')
  else
    Result := Tr('lo cambió');
  if AToque.SinConfirmar and (AToque.Cambio <> 'confirmado') then
    Result := Result + ' · ' + Tr('quedó sin confirmar al acabar');
end;

function Fila(const AFecha, AClase, AHtml: string): TFila;
begin
  Result := TFila.Create(AFecha, '<tr><td>' + Esc(AFecha) + '</td><td>' + AClase + '</td><td>' + AHtml + '</td></tr>');
end;

function Cuerpo(const AHistoria: THistoriaArchivo): string;
var
  LFilas: TList<TFila>;
  LFila: TFila;
  LCommit: TCommitArchivo;
  LToque: TToqueArchivo;
  LDecision: TDecision;
  LNota: TNota;
  LExperimento: TExperimento;
begin
  Result := '';
  LFilas := TList<TFila>.Create;
  try
    for LCommit in AHistoria.Commits do
      LFilas.Add(Fila(LCommit.Fecha, 'commit', '<code>' + Esc(Copy(LCommit.CommitGit, 1, 10)) + '</code> ' + Esc(LCommit.Asunto) +
        '<br><small>' + Esc(LCommit.Autor) + ' · ' + TextoLlegada(LCommit) + '</small>'));
    for LToque in AHistoria.Encargos do
      LFilas.Add(Fila(LToque.Encargo.Inicio, Tr('encargo'), '<a href="/encargo?id=' + IntToStr(LToque.Encargo.Id) + '">' +
        Esc(IfThen(LToque.Encargo.Peticion = '', Tr('(sin texto)'), EnCorto(LToque.Encargo.Peticion))) + '</a><br><small>' +
        Esc(LToque.Encargo.Cliente) + ' · ' + TrF('encargo %d', [LToque.Encargo.Id]) + ' · ' + NombreCambio(LToque) + '</small>'));
    for LDecision in AHistoria.Decisiones do
      LFilas.Add(Fila(LDecision.Creada, Tr('decisión'), Esc(LDecision.Texto).Replace(#10, '<br>') +
        IfThen(LDecision.Autor = '', '', '<br><small>' + Esc(LDecision.Autor) + '</small>')));
    for LNota in AHistoria.Notas do
      LFilas.Add(Fila(LNota.Creada, Tr('nota'), IfThen(LNota.Simbolo = '', '', '<code>' + Esc(LNota.Simbolo) + '</code>: ') +
        Esc(LNota.Texto).Replace(#10, '<br>')));
    LFilas.Sort(TComparer<TFila>.Construct(
      function(const A, B: TFila): Integer
      begin
        Result := CompareStr(B.Key, A.Key);
      end));
    if LFilas.Count = 0 then
      Result := '<p class="vacio">' + Tr('No consta nada de este archivo: ni commits, ni encargos, ni decisiones.') + '</p>'
    else
    begin
      Result := '<div class="tabla-ancha"><table class="tabla"><thead><tr><th>' + Tr('Fecha') + '</th><th>' + Tr('Qué es') +
        '</th><th>' + Tr('Qué pasó') + '</th></tr></thead><tbody>';
      for LFila in LFilas do
        Result := Result + LFila.Value;
      Result := Result + '</tbody></table></div>';
    end;
  finally
    LFilas.Free;
  end;
  if AHistoria.HayMasCommits then
    Result := Result + '<p class="meta">' + TrF('Solo los últimos %d commits.', [TLlegada.MaxCommits]) + '</p>';
  if Length(AHistoria.Encargos) >= TLlegada.MaxEncargos then
    Result := Result + '<p class="meta">' + TrF('Solo los últimos %d encargos.', [TLlegada.MaxEncargos]) + '</p>';
  if not AHistoria.ConGit then
    Result := Result + '<p class="aviso">' + Tr('El archivo no está en un repositorio git, o git no respondió: no hay commits.') + '</p>';
  if Length(AHistoria.Experimentos) > 0 then
  begin
    Result := Result + '<h3>' + Tr('Experimentos fallidos que lo nombran') + '</h3>';
    for LExperimento in AHistoria.Experimentos do
      Result := Result + '<details><summary>' + Esc(LExperimento.Titulo) + '</summary><pre style="white-space:pre-wrap;' +
        'overflow-wrap:anywhere">' + Esc(Trim(LExperimento.Texto)) + '</pre></details>';
  end;
  Result := Result + '<p class="meta">' + Tr('Los cambios hechos a mano, y los de antes de encender la captura, solo se ven en ' +
    'los commits: si los hubo, un encargo puede salir como origen de algo que no hizo él solo.') + '</p>';
end;

class procedure TControladorLlegada.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
  LRuta, LCuerpo: string;
begin
  LId := StrToIntDef(ParametroConsulta(ARequest, 'id'), 0);
  LRuta := '';
  if LId > 0 then
    LRuta := TBuscador.RutaArchivo(LId);
  AResponse.ContentType := TipoHtml;
  if LRuta = '' then
  begin
    AResponse.StatusCode := 404;
    LCuerpo := '<p class="vacio">' + Tr('Ese archivo no está en el índice.') + '</p>';
  end
  else
  begin
    AResponse.StatusCode := 200;
    LCuerpo := Cuerpo(TLlegada.DeArchivo(LRuta));
  end;
  if ARequest.GetFieldByName('HX-Request') <> '' then
    AResponse.Content := LCuerpo
  else
    AResponse.Content := TPlantillas.Renderizar('proyecto.html').Replace('<!--PROYECTO-->', '<h2>' + Tr('Cómo se llegó aquí') +
      '</h2>' + IfThen(LRuta = '', '', '<p><a href="/archivo/ver?id=' + IntToStr(LId) + '">' + Esc(LRuta) + '</a></p>') + LCuerpo);
end;

end.
