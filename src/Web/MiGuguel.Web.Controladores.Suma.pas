// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Suma;

// Página /suma: valora si varias unidades de un trabajo se pueden juntar en una sola sin choques (ver TSumaUnidades).
// Solo lee el índice: no compila ni toca ficheros.

interface

uses
  Web.HTTPApp;

type
  /// <summary>Página /suma?trabajo=ID&amp;unidades=A,B,C.</summary>
  TControladorSuma = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Fusionar(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.FusionUnidades,
  MiGuguel.Busqueda.MismosUsos,
  MiGuguel.Busqueda.SumaUnidades,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

/// <summary>Lista de trabajos con un enlace a su valoración.</summary>
function Selector: string;
var
  LTrabajo: TTrabajo;
  LTrabajos: TArray<TTrabajo>;
begin
  LTrabajos := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
  if Length(LTrabajos) = 0 then
    Exit('<p class="vacio">' + Tr('No hay trabajos indexados.') + '</p>');
  Result := '<p class="meta">' + Tr('Elige un trabajo para valorar juntar sus unidades:') + '</p><ul>';
  for LTrabajo in LTrabajos do
    Result := Result + '<li><a href="/suma?trabajo=' + IntToStr(LTrabajo.Id) + '">' +
      TPlantillas.Escapar(LTrabajo.Nombre) + '</a></li>';
  Result := Result + '</ul>';
end;

/// <summary>Formulario con los nombres de unidad. Lo escrito se conserva al enviar.</summary>
function Formulario(ATrabajo: Integer; const ANombres: string): string;
begin
  Result := '<form method="get" action="/suma" class="ambito"><input type="hidden" name="trabajo" value="' +
    IntToStr(ATrabajo) + '">' +
    '<label>' + Tr('Unidades (nombres, separados por comas)') + ' <input type="text" name="unidades" value="' +
    TPlantillas.Escapar(ANombres) + '" style="width:30em" placeholder="P1, P2"></label> ' +
    '<button type="submit">' + Tr('Valorar') + '</button></form>';
end;

/// <summary>Formulario para fundir el grupo en una unidad nueva. Solo se ofrece si la valoración no tiene problemas.</summary>
function FormularioFusion(ATrabajo: Integer; const ANombres: string): string;
begin
  Result := '<h3>' + Tr('Fusionar en una unidad nueva') + '</h3>' +
    '<form method="post" action="/suma/fusionar" class="ambito">' +
    '<input type="hidden" name="trabajo" value="' + IntToStr(ATrabajo) + '">' +
    '<input type="hidden" name="unidades" value="' + TPlantillas.Escapar(ANombres) + '">' +
    '<label>' + Tr('Nombre de la unidad nueva') + ' <input type="text" name="nombre" value="Fusion_" ' +
    'style="width:18em"></label> ' +
    '<label><input type="checkbox" name="confirmar" value="1" required> ' + Tr('Confirmo: se crea el fichero nuevo; ' +
    'las unidades originales no se tocan.') + '</label> ' +
    '<button type="submit" class="peligro">' + Tr('Fusionar') + '</button></form>';
end;

/// <summary>La valoración del grupo: si se puede juntar, los problemas, los dependientes y los avisos.</summary>
function Resultado(ATrabajo: Integer; const ANombres: string): string;
var
  LNombres, LNoEncontradas, LUnidades: TArray<string>;
  LIds: TArray<Integer>;
  LValoracion: TValoracionSuma;
  LProblema: TProblemaSuma;
  LRuta, LAviso: string;
  LEntrada: Boolean;
begin
  LNombres := SplitString(ANombres, ',');
  LIds := TSumaUnidades.IdsDeNombres(ATrabajo, LNombres, LNoEncontradas);
  Result := '';
  if Length(LNoEncontradas) > 0 then
    Result := '<p class="vacio">' + TrF('No hay ninguna unidad indexada con el nombre: %s.',
      [TPlantillas.Escapar(string.Join(', ', LNoEncontradas))]) + '</p>';

  LValoracion := TSumaUnidades.Valorar(LIds);
  LEntrada := False;
  for LProblema in LValoracion.Problemas do
    if LProblema.Tipo = 'entrada' then
      LEntrada := True;

  if LEntrada then
    Result := Result + '<p class="aviso">' + Tr('No se puede valorar el grupo.') + '</p>'
  else if LValoracion.Puede then
  begin
    LUnidades := LValoracion.Unidades;
    Result := Result + '<p class="ok">' + TrF('Se pueden juntar sin problemas en el índice: %s.',
      [TPlantillas.Escapar(string.Join(' + ', LUnidades))]) + '</p>';
    Result := Result + FormularioFusion(ATrabajo, ANombres);
  end
  else
    Result := Result + '<p class="aviso">' + TrF('No se pueden juntar: %d problema(s).',
      [Length(LValoracion.Problemas)]) + '</p>';

  if Length(LValoracion.Problemas) > 0 then
  begin
    Result := Result + '<h3>' + Tr('Problemas') + '</h3><ul>';
    for LProblema in LValoracion.Problemas do
      Result := Result + '<li><strong>' + TPlantillas.Escapar(LProblema.Tipo) + '</strong> ' +
        TPlantillas.Escapar(LProblema.Detalle) + '</li>';
    Result := Result + '</ul>';
  end;

  if Length(LValoracion.Dependientes) > 0 then
  begin
    Result := Result + '<h3>' + Tr('Unidades fuera del grupo que tendrían que cambiar su uses') + '</h3><ul>';
    for LRuta in LValoracion.Dependientes do
      Result := Result + '<li><code>' + TPlantillas.Escapar(LRuta) + '</code></li>';
    Result := Result + '</ul>';
  end;

  Result := Result + '<h3>' + Tr('Avisos') + '</h3><ul>';
  for LAviso in LValoracion.Avisos do
    Result := Result + '<li>' + TPlantillas.Escapar(LAviso) + '</li>';
  Result := Result + '</ul>';
end;

/// <summary>Los grupos de unidades con los mismos usos del trabajo. Cada grupo enlaza a su valoración en esta página.</summary>
function MismosUsosHtml(ATrabajo: Integer): string;
var
  LGrupos: TArray<TGrupoMismosUsos>;
  LGrupo: TGrupoMismosUsos;
begin
  LGrupos := TMismosUsos.Buscar(ATrabajo, 1, 20);
  Result := '<h3>' + Tr('Unidades con los mismos usos') + '</h3>';
  if Length(LGrupos) = 0 then
    Exit(Result + '<p class="vacio">' + Tr('No hay unidades con los mismos usos.') + '</p>');
  Result := Result + '<ul>';
  for LGrupo in LGrupos do
    Result := Result + '<li>' + TPlantillas.Escapar(string.Join(', ', LGrupo.Unidades)) +
      ' <span class="meta">' + TrF('usan lo mismo: %s', [TPlantillas.Escapar(string.Join('; ', LGrupo.Usos))]) +
      '</span> ' +
      '<a href="/suma?trabajo=' + IntToStr(ATrabajo) + '&amp;unidades=' +
      TNetEncoding.URL.Encode(string.Join(',', LGrupo.Unidades)) + '">' + Tr('Valorar juntarlas') + '</a></li>';
  Result := Result + '</ul>';
end;

/// <summary>
/// Crea la unidad fusionada (POST). Pide la casilla de confirmación y el servidor vuelve a validar el nombre y la
/// valoración antes de escribir nada. Después lista las unidades que tendrán que cambiar su uses.
/// </summary>
class procedure TControladorSuma.Fusionar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: Integer;
  LNombres, LNombre, LRuta, LMensaje, LCuerpo, LDependiente: string;
  LIds: TArray<Integer>;
  LNoEncontradas: TArray<string>;
  LValoracion: TValoracionSuma;
begin
  LTrabajo := StrToIntDef(ParametroCuerpo(ARequest, 'trabajo'), 0);
  LNombres := Trim(ParametroCuerpo(ARequest, 'unidades'));
  LNombre := Trim(ParametroCuerpo(ARequest, 'nombre'));
  if ParametroCuerpo(ARequest, 'confirmar') <> '1' then
    LCuerpo := '<p class="aviso">' + Tr('Falta la confirmación: no se ha creado nada.') + '</p>'
  else if LTrabajo <= 0 then
    LCuerpo := '<p class="aviso">' + Tr('Falta el trabajo.') + '</p>'
  else
  begin
    LIds := TSumaUnidades.IdsDeNombres(LTrabajo, SplitString(LNombres, ','), LNoEncontradas);
    if Length(LNoEncontradas) > 0 then
      LCuerpo := '<p class="aviso">' + TrF('No hay ninguna unidad indexada con el nombre: %s.',
        [TPlantillas.Escapar(string.Join(', ', LNoEncontradas))]) + '</p>'
    else if TFusionUnidades.Fusionar(LTrabajo, LIds, LNombre, LRuta, LMensaje) then
    begin
      LCuerpo := '<p class="ok">' + TPlantillas.Escapar(LMensaje) + '</p>';
      LValoracion := TSumaUnidades.Valorar(LIds);
      if Length(LValoracion.Dependientes) > 0 then
      begin
        LCuerpo := LCuerpo + '<h3>' + TrF('Unidades que ahora tendrían que usar «%s» en su uses',
          [TPlantillas.Escapar(LNombre)]) + '</h3><ul>';
        for LDependiente in LValoracion.Dependientes do
          LCuerpo := LCuerpo + '<li><code>' + TPlantillas.Escapar(LDependiente) + '</code></li>';
        LCuerpo := LCuerpo + '</ul>';
      end;
    end
    else
      LCuerpo := '<p class="aviso">' + TPlantillas.Escapar(LMensaje) + '</p>';
  end;
  LCuerpo := LCuerpo + '<p><a href="/suma?trabajo=' + IntToStr(LTrabajo) + '&amp;unidades=' +
    TNetEncoding.URL.Encode(LNombres) + '">' + Tr('← Volver a la valoración') + '</a></p>';
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Tr('Fusionar unidades'))
    .Replace('<!--CONTENIDO-->', LCuerpo);
end;

class procedure TControladorSuma.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: Integer;
  LNombres, LCuerpo: string;
begin
  LTrabajo := StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0);
  LNombres := Trim(ParametroConsulta(ARequest, 'unidades'));

  if LTrabajo <= 0 then
    LCuerpo := Selector
  else
  begin
    LCuerpo := '<p class="meta">' + TrF('Trabajo %d.', [LTrabajo]) + ' <a href="/suma">' + Tr('Ver todos los trabajos') +
      '</a>. ' + Tr('Valora si varias unidades se pueden juntar en una sola sin choques. Solo lee el índice: no compila.') +
      '</p>' +
      Formulario(LTrabajo, LNombres);
    if LNombres <> '' then
      LCuerpo := LCuerpo + Resultado(LTrabajo, LNombres);
    LCuerpo := LCuerpo + MismosUsosHtml(LTrabajo);
  end;

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Tr('Suma de unidades'))
    .Replace('<!--CONTENIDO-->', LCuerpo);
end;

end.
