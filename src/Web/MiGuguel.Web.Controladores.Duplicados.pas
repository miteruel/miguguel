// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Duplicados;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Página /duplicados: copias exactas de rutinas y rutinas muy parecidas (por embeddings). El cálculo solo se
  /// hace con go=1, porque comparar vectores puede tardar unos segundos.
  /// </summary>
  TControladorDuplicados = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Diagnostics,
  System.Math,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Duplicados,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorDuplicados = '<!--DUPLICADOS-->';
  UmbralPorDefecto = 0.95;
  MinCaracteresPorDefecto = 300;

function Esc(const ATexto: string): string;
begin
  Result := TBuscador.EscaparHtml(ATexto);
end;

function Opcion(const AValor, ARotulo, AActual: string): string;
begin
  Result := '<option value="' + AValor + '"' + IfThen(AValor = AActual, ' selected', '') + '>' + ARotulo + '</option>';
end;

function Formulario(const ARaiz, ACarpeta, AUmbral, AMin: string): string;
begin
  Result := '<form class="buscar-unidad" action="/duplicados" method="get">' +
    '<input name="raiz" value="' + Esc(ARaiz) + '" placeholder="' + Tr('Raíz (opcional)') + '" aria-label="' + Tr('Raíz') +
    '">' +
    '<input name="carpeta" value="' + Esc(ACarpeta) + '" placeholder="' + Tr('Dentro de la carpeta (opcional)') +
    '" aria-label="' + Tr('Carpeta') + '">' +
    '<select name="umbral" aria-label="' + Tr('Similitud mínima') + '">' +
    Opcion('0.90', TrF('Similitud ≥ %d %%', [90]), AUmbral) + Opcion('0.93', TrF('Similitud ≥ %d %%', [93]), AUmbral) +
    Opcion('0.95', TrF('Similitud ≥ %d %%', [95]), AUmbral) + Opcion('0.97', TrF('Similitud ≥ %d %%', [97]), AUmbral) +
    Opcion('0.99', TrF('Similitud ≥ %d %%', [99]), AUmbral) + '</select>' +
    '<select name="min" aria-label="' + Tr('Tamaño mínimo') + '">' +
    Opcion('150', TrF('Desde %d caracteres', [150]), AMin) + Opcion('300', TrF('Desde %d caracteres', [300]), AMin) +
    Opcion('600', TrF('Desde %d caracteres', [600]), AMin) + Opcion('1200', TrF('Desde %d caracteres', [1200]), AMin) +
    '</select>' +
    '<input type="hidden" name="go" value="1"><button type="submit">' + Tr('Buscar duplicados') + '</button></form>';
end;

function EnlaceFragmento(const AFragmento: TFragmentoDuplicado): string;
begin
  Result := '<li><strong>' + IfThen(AFragmento.Simbolo <> '', Esc(AFragmento.Simbolo), Tr('(sin nombre)')) + '</strong> ' +
    '<span class="ruta">' + Esc(AFragmento.Ruta) + ' · ' + TrF('líneas %d–%d', [AFragmento.LineaInicio,
    AFragmento.LineaFin]) + '</span> <a class="accion" href="/archivo/ver?id=' + IntToStr(AFragmento.ArchivoId) +
    '&amp;linea=' + IntToStr(AFragmento.LineaInicio) + '#L' + IntToStr(AFragmento.LineaInicio) + '">' + Tr('Ver') +
    '</a></li>';
end;

function SeccionExactos(const ARaiz, ACarpeta: string; AMin: Integer): string;
var
  LGrupos: TArray<TGrupoExacto>;
  LGrupo: TGrupoExacto;
  LFragmento: TFragmentoDuplicado;
begin
  LGrupos := TDuplicados.Exactos(ARaiz, ACarpeta, AMin);
  Result := '<h2>' + Tr('Copias exactas') + '</h2>';
  if Length(LGrupos) = 0 then
    Exit(Result + '<p class="vacio">' + Tr('No hay rutinas con exactamente el mismo texto.') + '</p>');
  for LGrupo in LGrupos do
  begin
    Result := Result + '<article class="resultado"><h3>' + TrF('%d copias · %d caracteres', [Length(LGrupo.Fragmentos),
      LGrupo.Caracteres]) + '</h3><ul class="duplicados">';
    for LFragmento in LGrupo.Fragmentos do
      Result := Result + EnlaceFragmento(LFragmento);
    Result := Result + '</ul></article>';
  end;
end;

function SeccionParecidos(const ARaiz, ACarpeta: string; AUmbral: Single; AMin: Integer): string;
var
  LResultado: TResultadoParecidos;
  LPar: TParParecido;
begin
  Result := '<h2>' + Tr('Rutinas muy parecidas') + '</h2>';
  if not TAplicacion.Configuracion.SemanticaActiva then
    Exit(Result + '<p class="vacio">' + Tr('Necesita la búsqueda semántica (<code>SemanticaActiva=1</code>) y embeddings ' +
      'generados. Las copias exactas de arriba no la necesitan.') + '</p>');
  LResultado := TDuplicados.Parecidos(TAplicacion.Proveedor.NombreModelo, ARaiz, ACarpeta, AUmbral, AMin);
  if LResultado.Analizados = 0 then
    Exit(Result + '<p class="vacio">' + Tr('No hay rutinas con vectores en este ámbito. ¿Has indexado con «Generar ' +
      'embeddings»?') + '</p>');
  Result := Result + '<p class="resumen">' + TrF('Se compararon %d rutinas.', [LResultado.Analizados]) +
    IfThen(LResultado.Truncado, ' ' + TrF('Hay más de las que se comparan (%d): acota con una raíz o una carpeta.',
      [TDuplicados.MaxFragmentos]), '') + '</p>';
  if Length(LResultado.Pares) = 0 then
    Exit(Result + '<p class="vacio">' + Tr('No hay pares con esa similitud.') + '</p>');
  for LPar in LResultado.Pares do
    Result := Result + '<article class="resultado"><h3>' + TrF('Similitud %d %%', [Round(LPar.Similitud * 100)]) +
      '</h3><ul class="duplicados">' + EnlaceFragmento(LPar.A) + EnlaceFragmento(LPar.B) + '</ul></article>';
end;

class procedure TControladorDuplicados.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LRaiz, LCarpeta, LUmbralTexto, LMinTexto, LCuerpo: string;
  LUmbral: Single;
  LMin: Integer;
  LReloj: TStopwatch;
begin
  LRaiz := Trim(ParametroConsulta(ARequest, 'raiz'));
  LCarpeta := Trim(ParametroConsulta(ARequest, 'carpeta'));
  LUmbralTexto := Trim(ParametroConsulta(ARequest, 'umbral'));
  LMinTexto := Trim(ParametroConsulta(ARequest, 'min'));
  LUmbral := StrToFloatDef(LUmbralTexto, UmbralPorDefecto, TFormatSettings.Invariant);
  LUmbral := EnsureRange(LUmbral, 0.5, 0.9999);
  LMin := EnsureRange(StrToIntDef(LMinTexto, MinCaracteresPorDefecto), 20, 100000);
  if LUmbralTexto = '' then
    LUmbralTexto := '0.95';
  if LMinTexto = '' then
    LMinTexto := IntToStr(MinCaracteresPorDefecto);

  LCuerpo := Formulario(LRaiz, LCarpeta, LUmbralTexto, LMinTexto);
  if ParametroConsulta(ARequest, 'go') = '1' then
  begin
    LReloj := TStopwatch.StartNew;
    LCuerpo := LCuerpo + SeccionExactos(LRaiz, LCarpeta, LMin) + SeccionParecidos(LRaiz, LCarpeta, LUmbral, LMin) +
      '<p class="meta">' + TrF('Calculado en %s s', [FormatFloat('0.0', LReloj.Elapsed.TotalSeconds,
      TFormatSettings.Create('es-ES'))]) + '</p>';
  end
  else
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Busca rutinas repetidas o casi iguales. Las <strong>copias ' +
      'exactas</strong> se detectan por su texto; las <strong>muy parecidas</strong>, por sus vectores (necesitan la ' +
      'búsqueda semántica). Solo se consideran rutinas con el tamaño mínimo elegido.') + '</p>';

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('duplicados.html').Replace(MarcadorDuplicados, LCuerpo);
end;

end.
