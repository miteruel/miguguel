// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Semantica;

// Página /semantica: mapa semántico de los archivos de un trabajo. Un árbol de temas desplegable y, con
// ?archivo=ID, los archivos más parecidos a ese, marcando si hay uses entre ellos. Solo lee.

interface

uses
  Web.HTTPApp;

type
  /// <summary>Página /semantica?trabajo=ID&amp;archivo=ID&amp;modo=lexico|semantico.</summary>
  TControladorSemantica = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Math,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Busqueda.MapaSemantico,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.GrafoDependencias,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  // Vecinos que se dibujan a cada lado del grafo.
  VecinosEnGrafo = 8;
  MaxConectados = 10;

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

function NombreModo(AModo: TModoMapa): string;
begin
  if AModo = mmSemantico then
    Result := 'semantico'
  else
    Result := 'lexico';
end;

function UrlArchivo(ATrabajo: Integer; AModo: TModoMapa; AArchivoId: Integer): string;
begin
  Result := '/semantica?trabajo=' + IntToStr(ATrabajo) + '&modo=' + NombreModo(AModo) + '&archivo=' +
    IntToStr(AArchivoId);
end;

function Porcentaje(ASimilitud: Single): string;
begin
  Result := IntToStr(Round(EnsureRange(ASimilitud, 0, 1) * 100)) + ' %';
end;

/// <summary>Modelo de embeddings en uso, o vacío si la búsqueda semántica está apagada.</summary>
function ModeloEmbeddings: string;
begin
  Result := '';
  if TAplicacion.Configuracion.SemanticaActiva and (TAplicacion.Proveedor <> nil) then
    Result := TAplicacion.Proveedor.NombreModelo;
end;

function Selector: string;
var
  LTrabajo: TTrabajo;
  LTrabajos: TArray<TTrabajo>;
begin
  LTrabajos := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
  if Length(LTrabajos) = 0 then
    Exit('<p class="vacio">' + Tr('No hay trabajos indexados.') + '</p>');
  Result := '<p class="meta">' + Tr('Elige un trabajo para ver su mapa semántico:') + '</p><ul>';
  for LTrabajo in LTrabajos do
    Result := Result + '<li><a href="/semantica?trabajo=' + IntToStr(LTrabajo.Id) + '">' + Esc(LTrabajo.Nombre) +
      '</a></li>';
  Result := Result + '</ul>';
end;

/// <summary>Qué relación de uses hay entre dos archivos del mapa, en palabras.</summary>
function Relacion(const AMapa: TMapaSemantico; I, J: Integer): string;
var
  LUsa, LUsado: Boolean;
begin
  LUsa := AMapa.UsaA(I, J);
  LUsado := AMapa.UsaA(J, I);
  if LUsa and LUsado then
    Result := Tr('se usan los dos')
  else if LUsa then
    Result := Tr('este lo usa')
  else if LUsado then
    Result := Tr('lo usa a este')
  else if AMapa.TieneUses then
    Result := '<strong>' + Tr('sin uses entre ellos') + '</strong>'
  else
    Result := '—';
end;

function NodoVecino(const AMapa: TMapaSemantico; ATrabajo: Integer; const AVecino: TVecinoMapa): TNodoGrafo;
begin
  Result := Default(TNodoGrafo);
  Result.Texto := ExtractFileName(AMapa.Archivos[AVecino.Indice].Ruta) + ' · ' + Porcentaje(AVecino.Similitud);
  Result.Url := UrlArchivo(ATrabajo, AMapa.Modo, AMapa.Archivos[AVecino.Indice].Id);
end;

/// <summary>Los vecinos de un archivo: grafo, tabla y los que tienen uses con él pero se parecen poco.</summary>
function Vecinos(const AMapa: TMapaSemantico; ATrabajo, I: Integer): string;
var
  LCentro, LNodo: TNodoGrafo;
  LSinUses, LConUses: TArray<TNodoGrafo>;
  LVecino: TVecinoMapa;
  J: Integer;
begin
  LCentro := Default(TNodoGrafo);
  LCentro.Texto := ExtractFileName(AMapa.Archivos[I].Ruta);
  Result := '<section id="vecinos"><h2>' + TrF('Parecidos a %s', [Esc(AMapa.RutaRelativa(I))]) + '</h2>' +
    '<p class="meta"><a href="/archivo/ver?id=' + IntToStr(AMapa.Archivos[I].Id) + '">' + Tr('Abrir el archivo') +
    '</a></p>';
  if Length(AMapa.Vecinos[I]) = 0 then
    Exit(Result + '<p class="vacio">' + Tr('No se parece a ningún otro archivo del mapa.') + '</p></section>');

  // Grafo: a la izquierda los parecidos sin uses con él, a la derecha los parecidos con uses.
  for LVecino in AMapa.Vecinos[I] do
  begin
    LNodo := NodoVecino(AMapa, ATrabajo, LVecino);
    if AMapa.UsaA(I, LVecino.Indice) or AMapa.UsaA(LVecino.Indice, I) then
    begin
      if Length(LConUses) < VecinosEnGrafo then
        LConUses := LConUses + [LNodo];
    end
    else if Length(LSinUses) < VecinosEnGrafo then
      LSinUses := LSinUses + [LNodo];
  end;
  Result := Result + '<div class="grafo">' + GrafoSvg(LCentro, LSinUses, LConUses, Tr('parecidos sin uses'),
    Tr('parecidos con uses'), Tr('Archivos parecidos a')) + '</div>';

  Result := Result + '<table><thead><tr><th>' + Tr('Archivo') + '</th><th>' + Tr('Parecido') + '</th><th>' +
    Tr('Uses') + '</th></tr></thead><tbody>';
  for LVecino in AMapa.Vecinos[I] do
    Result := Result + '<tr><td><a href="' + UrlArchivo(ATrabajo, AMapa.Modo, AMapa.Archivos[LVecino.Indice].Id) +
      '">' + Esc(AMapa.RutaRelativa(LVecino.Indice)) + '</a></td><td>' + Porcentaje(LVecino.Similitud) + '</td><td>' +
      Relacion(AMapa, I, LVecino.Indice) + '</td></tr>';
  Result := Result + '</tbody></table>';

  if Length(AMapa.Conectados[I]) > 0 then
  begin
    Result := Result + '<h3>' + Tr('Con uses entre ellos, del menos parecido al más') + '</h3><p class="meta">' +
      Tr('Un archivo que usa a otro muy distinto de él puede ser un acoplamiento que conviene mirar.') +
      '</p><table><thead><tr><th>' + Tr('Archivo') + '</th><th>' + Tr('Parecido') + '</th><th>' + Tr('Uses') +
      '</th></tr></thead><tbody>';
    for J := 0 to Min(MaxConectados, Integer(Length(AMapa.Conectados[I]))) - 1 do
    begin
      LVecino := AMapa.Conectados[I][J];
      Result := Result + '<tr><td><a href="' + UrlArchivo(ATrabajo, AMapa.Modo, AMapa.Archivos[LVecino.Indice].Id) +
        '">' + Esc(AMapa.RutaRelativa(LVecino.Indice)) + '</a></td><td>' + Porcentaje(LVecino.Similitud) +
        '</td><td>' + Relacion(AMapa, I, LVecino.Indice) + '</td></tr>';
    end;
    Result := Result + '</tbody></table>';
  end;
  Result := Result + '</section>';
end;

function Contiene(const ALista: TArray<Integer>; AValor: Integer): Boolean;
var
  LValor: Integer;
begin
  for LValor in ALista do
    if LValor = AValor then
      Exit(True);
  Result := False;
end;

/// <summary>Un tema del árbol como &lt;details&gt; anidado. Se abre el que contiene el archivo elegido.</summary>
function Tema(const AMapa: TMapaSemantico; ATrabajo, ATema, AElegido: Integer): string;
var
  LTema: TTemaMapa;
  LTitulo: string;
  LHijo, LArchivo: Integer;
begin
  LTema := AMapa.Temas[ATema];
  if Length(LTema.Terminos) > 0 then
    LTitulo := Esc(string.Join(' · ', LTema.Terminos))
  else
    LTitulo := Tr('(sin identificadores comunes)');
  Result := '<details' + IfThen((AElegido >= 0) and Contiene(LTema.Archivos, AElegido), ' open', '') +
    '><summary>' + LTitulo + ' <span class="meta">' + IfThen(Length(LTema.Archivos) = 1, Tr('(1 archivo)'),
    TrF('(%d archivos)', [Length(LTema.Archivos)])) +
    '</span></summary><div style="margin-left:1.2em">';
  if Length(LTema.Hijos) > 0 then
    for LHijo in LTema.Hijos do
      Result := Result + Tema(AMapa, ATrabajo, LHijo, AElegido)
  else
  begin
    Result := Result + '<ul>';
    for LArchivo in LTema.Archivos do
      Result := Result + '<li><a href="' + UrlArchivo(ATrabajo, AMapa.Modo, AMapa.Archivos[LArchivo].Id) + '#vecinos"' +
        IfThen(LArchivo = AElegido, ' aria-current="true"', '') + '>' + Esc(AMapa.RutaRelativa(LArchivo)) + '</a></li>';
    Result := Result + '</ul>';
  end;
  Result := Result + '</div></details>';
end;

function Arbol(const AMapa: TMapaSemantico; ATrabajo, AElegido: Integer): string;
var
  LHijo: Integer;
begin
  Result := '<section><h2>' + Tr('Temas') + '</h2><p class="meta">' +
    Tr('Cada tema se nombra con los identificadores que más lo distinguen del tema del que sale.') + '</p>';
  if Length(AMapa.Temas[0].Hijos) = 0 then
    Result := Result + Tema(AMapa, ATrabajo, 0, AElegido)
  else
    for LHijo in AMapa.Temas[0].Hijos do
      Result := Result + Tema(AMapa, ATrabajo, LHijo, AElegido);
  Result := Result + '</section>';
end;

function Pares(const AMapa: TMapaSemantico; ATrabajo: Integer): string;
var
  LPar: TParMapa;
begin
  if Length(AMapa.Pares) = 0 then
    Exit('');
  if AMapa.TieneUses then
    Result := '<details><summary>' + TrF('Los %d pares más parecidos sin uses entre ellos', [Length(AMapa.Pares)]) +
      '</summary><p class="meta">' + Tr('Lógica parecida en archivos que no se conocen: puede haber código repetido o ' +
      'un módulo partido en dos.') + '</p>'
  else
    Result := '<details><summary>' + TrF('Los %d pares más parecidos', [Length(AMapa.Pares)]) + '</summary>';
  Result := Result + '<table><thead><tr><th>' + Tr('Archivo') + '</th><th>' + Tr('Archivo') + '</th><th>' +
    Tr('Parecido') + '</th></tr></thead><tbody>';
  for LPar in AMapa.Pares do
    Result := Result + '<tr><td><a href="' + UrlArchivo(ATrabajo, AMapa.Modo, AMapa.Archivos[LPar.A].Id) + '#vecinos">' +
      Esc(AMapa.RutaRelativa(LPar.A)) + '</a></td><td><a href="' +
      UrlArchivo(ATrabajo, AMapa.Modo, AMapa.Archivos[LPar.B].Id) + '#vecinos">' + Esc(AMapa.RutaRelativa(LPar.B)) +
      '</a></td><td>' + Porcentaje(LPar.Similitud) + '</td></tr>';
  Result := Result + '</tbody></table></details>';
end;

function Cabecera(const AMapa: TMapaSemantico; ATrabajo: Integer; AHaySemantica: Boolean): string;
var
  LEnlace: string;
begin
  if AMapa.Modo = mmSemantico then
    Result := '<p class="meta">' + TrF('Parecido por significado, con los embeddings del modelo %s.',
      [Esc(AMapa.Modelo)])
  else
    Result := '<p class="meta">' + Tr('Parecido por los identificadores que nombra cada archivo, pesando más los ' +
      'que pocos archivos usan.');
  Result := Result + ' ' + TrF('%d archivos, calculado en %d ms.', [Length(AMapa.Archivos), AMapa.Milisegundos]);
  if AMapa.Modo = mmSemantico then
    LEnlace := '/semantica?trabajo=' + IntToStr(ATrabajo) + '&modo=lexico'
  else if AHaySemantica then
    LEnlace := '/semantica?trabajo=' + IntToStr(ATrabajo) + '&modo=semantico'
  else
    LEnlace := '';
  if LEnlace <> '' then
    Result := Result + ' <a href="' + LEnlace + '">' + IfThen(AMapa.Modo = mmSemantico,
      Tr('Ver por identificadores'), Tr('Ver por significado')) + '</a>'
  else
    Result := Result + ' ' + Tr('Con la búsqueda semántica activa y embeddings del trabajo, se puede ver también ' +
      'por significado.');
  Result := Result + ' <a href="/semantica">' + Tr('Ver todos los trabajos') + '</a></p>';
  if AMapa.Truncado then
    Result := Result + '<p class="aviso">' + TrF('El trabajo tiene %d archivos que comparar; el mapa usa los %d con ' +
      'más contenido.', [AMapa.Candidatos, Length(AMapa.Archivos)]) + '</p>';
end;

class procedure TControladorSemantica.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo, LArchivo, LElegido: Integer;
  LModelo, LModo, LCuerpo: string;
  LHaySemantica: Boolean;
  LMapa: TMapaSemantico;
begin
  LTrabajo := StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0);
  LArchivo := StrToIntDef(ParametroConsulta(ARequest, 'archivo'), 0);
  LModo := LowerCase(Trim(ParametroConsulta(ARequest, 'modo')));
  if LTrabajo <= 0 then
    LCuerpo := Selector
  else
  begin
    LModelo := ModeloEmbeddings;
    LHaySemantica := (LModelo <> '') and TMapasSemanticos.HayEmbeddings(LTrabajo, LModelo);
    // Por significado si se puede, salvo que se pida lo contrario.
    if LHaySemantica and (LModo <> 'lexico') then
      LMapa := TMapasSemanticos.Obtener(LTrabajo, mmSemantico, LModelo)
    else
      LMapa := TMapasSemanticos.Obtener(LTrabajo, mmLexico, '');
    LCuerpo := Cabecera(LMapa, LTrabajo, LHaySemantica);
    if Length(LMapa.Archivos) < 2 then
      LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No hay archivos suficientes para comparar en este trabajo.') + '</p>'
    else
    begin
      LElegido := -1;
      if LArchivo > 0 then
      begin
        LElegido := LMapa.Indice(LArchivo);
        if LElegido < 0 then
          LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Ese archivo no está en el mapa de este trabajo.') + '</p>'
        else
          LCuerpo := LCuerpo + Vecinos(LMapa, LTrabajo, LElegido);
      end;
      LCuerpo := LCuerpo + Arbol(LMapa, LTrabajo, LElegido) + Pares(LMapa, LTrabajo);
    end;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Tr('Mapa semántico'))
    .Replace('<!--CONTENIDO-->', LCuerpo);
end;

end.
