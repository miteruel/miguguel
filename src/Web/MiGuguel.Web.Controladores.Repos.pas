// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Repos;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Página /repos: repositorios git de las carpetas indexadas, con su estado, y acciones con confirmación previa:
  /// crear un repositorio (git init) en una carpeta sin él, o actualizarlo (git pull --ff-only) si está limpio y
  /// atrasado. Las acciones solo se ejecutan con confirmar=1 enviado desde la pantalla de confirmación.
  /// </summary>
  TControladorRepos = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Detalle(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Confirmar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Iniciar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Actualizar(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Busqueda.Repos,
  MiGuguel.Nucleo.Git,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

function PaginaInforme(const ATitulo, ACuerpo: string): string;
begin
  Result := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Esc(ATitulo))
    .Replace('<!--CONTENIDO-->', ACuerpo);
end;

function Enlace(const AHref, ATexto: string): string;
begin
  Result := '<a href="' + AHref + '">' + Esc(ATexto) + '</a>';
end;

function EstadoTexto(const AInfo: TRepositorio): string;
begin
  if AInfo.Error <> '' then
    Result := '<span class="peligro">' + Tr('Error') + '</span>'
  else if AInfo.Cambios > 0 then
    Result := '<span class="peligro">' + Tr('Cambios sin confirmar') + '</span>'
  else if AInfo.Adelantados > 0 then
    Result := Tr('Commits locales sin subir')
  else if AInfo.Retrasados > 0 then
    Result := TrF('Atrasado %d commit(s)', [AInfo.Retrasados])
  else if AInfo.Upstream = '' then
    Result := Tr('Sin rama remota')
  else
    Result := Tr('Al día');
end;

function TablaRepos(const ARepos: TArray<TRepositorio>): string;
var
  LRepo: TRepositorio;
  LFilas, LAccion, LMotivo: string;
begin
  if Length(ARepos) = 0 then
    Exit('<p class="resumen">' + Tr('Ningún repositorio git dentro de las carpetas indexadas.') + '</p>');
  LFilas := '';
  for LRepo in ARepos do
  begin
    // «Actualizar repositorio» y no «Actualizar»: en el catálogo, «Actualizar» es recargar la página (Refresh).
    if TRepos.PuedeActualizar(LRepo, LMotivo) then
      LAccion := Enlace('/repos/confirmar?accion=actualizar&amp;id=' + IntToStr(LRepo.CarpetaId),
        Tr('Actualizar repositorio'))
    else
      LAccion := '<span class="resumen">' + Esc(LMotivo) + '</span>';
    LFilas := LFilas + '<tr><td>' + Esc(LRepo.Trabajo) + '</td><td>' + Enlace('/repos/detalle?id=' +
      IntToStr(LRepo.CarpetaId), LRepo.Nombre) + '<br><code>' + Esc(LRepo.Ruta) + '</code></td><td>' +
      Esc(LRepo.Rama) + '</td><td>' + EstadoTexto(LRepo) + '</td><td>' + IntToStr(LRepo.Cambios) + '</td><td>' +
      LAccion + '</td></tr>';
  end;
  Result := '<table class="perfil"><thead><tr><th>' + Tr('Trabajo') + '</th><th>' + Tr('Repositorio') + '</th><th>' +
    Tr('Rama') + '</th><th>' + Tr('Estado') + '</th><th>' + Tr('Cambios') + '</th><th>' + Tr('Acción') +
    '</th></tr></thead><tbody>' + LFilas + '</tbody></table>';
end;

function TablaCandidatas(const ACandidatas: TArray<TCarpetaSinRepo>): string;
var
  LCandidata: TCarpetaSinRepo;
  LFilas: string;
begin
  if Length(ACandidatas) = 0 then
    Exit('<p class="resumen">' + Tr('Todas las carpetas de primer nivel ya tienen repositorio.') + '</p>');
  LFilas := '';
  for LCandidata in ACandidatas do
    LFilas := LFilas + '<tr><td>' + Esc(LCandidata.Trabajo) + '</td><td><code>' + Esc(LCandidata.Ruta) +
      '</code></td><td>' + Enlace('/repos/confirmar?accion=iniciar&amp;id=' + IntToStr(LCandidata.CarpetaId),
      Tr('Crear repositorio')) + '</td></tr>';
  Result := '<table class="perfil"><thead><tr><th>' + Tr('Trabajo') + '</th><th>' + Tr('Carpeta') + '</th><th>' +
    Tr('Acción') + '</th></tr></thead><tbody>' + LFilas + '</tbody></table>';
end;

function FormularioConfirmar(const AAccion: string; AId: Integer; const ATexto: string): string;
begin
  Result := '<form method="post" action="/repos/' + AAccion + '">' +
    '<input type="hidden" name="id" value="' + IntToStr(AId) + '">' +
    '<input type="hidden" name="confirmar" value="1">' +
    '<button type="submit">' + Esc(ATexto) + '</button> ' +
    Enlace('/repos', Tr('Cancelar')) + '</form>';
end;

class procedure TControladorRepos.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LCuerpo: string;
begin
  LCuerpo := '<p class="resumen">' + Tr('Repositorios git que hay dentro de las carpetas indexadas. Actualizar solo ' +
    'avanza una rama limpia y atrasada (git pull --ff-only); nunca fusiona ni descarta cambios.') + '</p>';
  if not TGit.Disponible then
    LCuerpo := LCuerpo + '<p class="aviso">' + Tr('No se encuentra git.exe. Instálalo y ponlo en el PATH.') + '</p>'
  else
    LCuerpo := LCuerpo + '<h2>' + Tr('Repositorios') + '</h2>' + TablaRepos(TRepos.Lista) +
      '<h2>' + Tr('Carpetas sin repositorio') + '</h2>' +
      '<p class="resumen">' + Tr('Raíces de los trabajos y sus subcarpetas directas. Crear un repositorio no hace ' +
      'ningún commit.') + '</p>' + TablaCandidatas(TRepos.Candidatas);

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaInforme(Tr('Repositorios git'), LCuerpo);
end;

class procedure TControladorRepos.Detalle(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
  LInfo: TRepositorio;
  LCommits: TArray<TCommitRepo>;
  LArchivos: TArray<TArchivoCambiado>;
  LCommit: TCommitRepo;
  LArchivo: TArchivoCambiado;
  LCuerpo, LFilas, LMotivo: string;
begin
  LId := StrToIntDef(ParametroConsulta(ARequest, 'id'), 0);
  LInfo := TRepos.Estado(LId);
  if (LInfo.Ruta = '') or ((LInfo.Error <> '') and (LInfo.Rama = '')) then
    LCuerpo := '<p class="aviso">' + Esc(LInfo.Error) + '</p>' + Enlace('/repos', Tr('Volver a repositorios'))
  else
  begin
    LCuerpo := '<p><strong>' + Tr('Trabajo:') + '</strong> ' + Esc(LInfo.Trabajo) + '<br><strong>' + Tr('Carpeta:') +
      '</strong> <code>' + Esc(LInfo.Ruta) + '</code><br><strong>' + Tr('Rama:') + '</strong> ' + Esc(LInfo.Rama) +
      ' <strong>' + Tr('Commit:') + '</strong> ' + Esc(LInfo.Commit) + '<br><strong>' + Tr('Remoto:') + '</strong> ' +
      Esc(LInfo.Remoto) + '<br><strong>' + Tr('Sincronización:') + '</strong> ' +
      TrF('%d adelantados, %d retrasados', [LInfo.Adelantados, LInfo.Retrasados]) + '<br><strong>' +
      Tr('Cambios:') + '</strong> ' + TrF('%d sin confirmar, %d sin seguimiento', [LInfo.Cambios,
      LInfo.SinSeguimiento]) + '<br><strong>' + Tr('Stashes:') + '</strong> ' + IntToStr(LInfo.Stashes) + '</p>';

    if TRepos.PuedeActualizar(LInfo, LMotivo) then
      LCuerpo := LCuerpo + '<p>' + Enlace('/repos/confirmar?accion=actualizar&amp;id=' + IntToStr(LId),
        Tr('Actualizar repositorio')) + '</p>'
    else
      LCuerpo := LCuerpo + '<p class="resumen">' + TrF('No se puede actualizar: %s', [Esc(LMotivo)]) + '</p>';

    LCommits := TRepos.Historial(LId, 20);
    LFilas := '';
    for LCommit in LCommits do
      LFilas := LFilas + '<tr><td><code>' + Esc(LCommit.Hash) + '</code></td><td>' + Esc(LCommit.Fecha) +
        '</td><td>' + Esc(LCommit.Autor) + '</td><td>' + Esc(LCommit.Asunto) + '</td></tr>';
    LCuerpo := LCuerpo + '<h2>' + Tr('Últimos commits') + '</h2>' +
      '<table class="perfil"><thead><tr><th>' + Tr('Commit') + '</th><th>' + Tr('Fecha') + '</th><th>' + Tr('Autor') +
      '</th><th>' + Tr('Asunto') + '</th></tr></thead><tbody>' + LFilas + '</tbody></table>';

    LArchivos := TRepos.ArchivosMasCambiados(LId, 20);
    LFilas := '';
    for LArchivo in LArchivos do
      LFilas := LFilas + '<tr><td><code>' + Esc(LArchivo.Ruta) + '</code></td><td>' + IntToStr(LArchivo.Commits) +
        '</td></tr>';
    LCuerpo := LCuerpo + '<h2>' + Tr('Archivos más cambiados (últimos 300 commits)') + '</h2>' +
      '<table class="perfil"><thead><tr><th>' + Tr('Archivo') + '</th><th>' + Tr('Commits') + '</th></tr></thead><tbody>' +
      LFilas + '</tbody></table>';
    LCuerpo := LCuerpo + '<p>' + Enlace('/repos', Tr('Volver a repositorios')) + '</p>';
  end;

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaInforme(Tr('Repositorio git'), LCuerpo);
end;

class procedure TControladorRepos.Confirmar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LAccion: string;
  LId: Integer;
  LRuta, LMotivo, LCuerpo: string;
  LInfo: TRepositorio;
begin
  LAccion := ParametroConsulta(ARequest, 'accion');
  LId := StrToIntDef(ParametroConsulta(ARequest, 'id'), 0);
  if LAccion = 'iniciar' then
  begin
    LInfo := TRepos.Estado(LId);
    LRuta := LInfo.Ruta;
    if (LRuta = '') or TRepos.EsRepositorio(LRuta) then
      LCuerpo := '<p class="aviso">' + Tr('Esa carpeta no está en el índice o ya tiene repositorio.') + '</p>'
    else
      LCuerpo := '<p>' + TrF('Se ejecutará %s en %s.', ['<code>git init</code>', '<code>' + Esc(LRuta) + '</code>']) +
        '</p><p class="resumen">' + Tr('Crea la carpeta .git. No hace ningún commit ni cambia archivos.') + '</p>' +
        FormularioConfirmar('iniciar', LId, Tr('Crear repositorio'));
  end
  else if LAccion = 'actualizar' then
  begin
    LInfo := TRepos.Estado(LId);
    if TRepos.PuedeActualizar(LInfo, LMotivo) then
      LCuerpo := '<p>' + TrF('Se ejecutará %s en %s, rama %s, con %d commit(s) del remoto por traer.',
        ['<code>git pull --ff-only</code>', '<code>' + Esc(LInfo.Ruta) + '</code>', '<strong>' + Esc(LInfo.Rama) +
        '</strong>', LInfo.Retrasados]) + '</p>' +
        '<p class="resumen">' + Tr('Solo avanza si no hay conflictos. Nunca fusiona, rebasa ni descarta cambios.') +
        '</p>' + FormularioConfirmar('actualizar', LId, Tr('Actualizar repositorio'))
    else
      LCuerpo := '<p class="aviso">' + TrF('No se puede actualizar: %s', [Esc(LMotivo)]) + '</p>';
  end
  else
    LCuerpo := '<p class="aviso">' + Tr('Acción desconocida.') + '</p>';
  LCuerpo := LCuerpo + '<p>' + Enlace('/repos', Tr('Volver a repositorios')) + '</p>';

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaInforme(Tr('Confirmar acción en repositorio'), LCuerpo);
end;

/// <summary>Página con el resultado de una acción y su salida de git.</summary>
function Resultado(const AAccion: TAccionRepo): string;
begin
  if AAccion.Correcto then
    Result := '<p class="resumen">'
  else
    Result := '<p class="aviso">';
  Result := Result + Esc(AAccion.Mensaje) + '</p>';
  if AAccion.Salida <> '' then
    Result := Result + '<pre>' + Esc(AAccion.Salida) + '</pre>';
  Result := Result + '<p>' + Enlace('/repos', Tr('Volver a repositorios')) + '</p>';
end;

class procedure TControladorRepos.Iniciar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
  LCuerpo: string;
begin
  LId := StrToIntDef(ParametroCuerpo(ARequest, 'id'), 0);
  if ParametroCuerpo(ARequest, 'confirmar') <> '1' then
    LCuerpo := '<p class="aviso">' + Tr('Falta la confirmación: usa el botón de la pantalla de confirmación.') + '</p>'
  else
    LCuerpo := Resultado(TRepos.Inicializar(LId));

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaInforme(Tr('Crear repositorio'), LCuerpo);
end;

class procedure TControladorRepos.Actualizar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
  LCuerpo: string;
begin
  LId := StrToIntDef(ParametroCuerpo(ARequest, 'id'), 0);
  if ParametroCuerpo(ARequest, 'confirmar') <> '1' then
    LCuerpo := '<p class="aviso">' + Tr('Falta la confirmación: usa el botón de la pantalla de confirmación.') + '</p>'
  else
    LCuerpo := Resultado(TRepos.Actualizar(LId));

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaInforme(Tr('Actualizar repositorio'), LCuerpo);
end;

end.
