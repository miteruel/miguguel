// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.MisReglas;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Las reglas de la persona: /mis-reglas (la lista), /mis-reglas/editar (el editor de bloques) y /mis-reglas/resultado (qué
  /// cumple una regla ahora, en fragmento). Solo avisan: no paran a ningún agente. Ninguna herramienta MCP las ofrece.
  /// </summary>
  TControladorMisReglas = class sealed
  public
    class procedure Pagina(AResponse: TWebResponse); static;
    class procedure Editar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Guardar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Borrar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Resultado(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST: los archivos cambiados hasta esa fecha dejan de salir en Atención por esa regla.</summary>
    class procedure Visto(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.JSON,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.MisReglas,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Encargos,
  MiGuguel.Datos.MisReglas,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Busqueda.Atencion,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MaxResultados = 50;
  MaxPeticion = 160;

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

procedure Responder(AResponse: TWebResponse; ACodigo: Integer; const ATitulo, ACuerpo: string);
begin
  AResponse.StatusCode := ACodigo;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Esc(ATitulo))
    .Replace('<!--CONTENIDO-->', '<link rel="stylesheet" href="/estaticos/recetas.css"><div class="recetas">' + ACuerpo + '</div>');
end;

procedure Redirigir(AResponse: TWebResponse; const ARuta: string);
begin
  AResponse.StatusCode := 303;
  AResponse.ContentType := 'text/plain; charset=utf-8';
  AResponse.SetCustomHeader('Location', ARuta);
  AResponse.Content := '';
end;

/// <summary>Los que puede mirar una regla de código.</summary>
function NombresDeTrabajos: TArray<string>;
var
  LTrabajo: TTrabajo;
begin
  Result := nil;
  TFabricaConexiones.BloquearLectura;
  try
    for LTrabajo in TRepositorioTrabajos.ListarPorNombre(TFabricaConexiones.Conexion, True) do
      if LTrabajo.Tipo <> TipoTrabajoParcelas then
        Result := Result + [LTrabajo.Nombre];
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

function HuecoResultado(AId: Integer): string;
begin
  Result := Format('<div hx-get="/mis-reglas/resultado?id=%d" hx-trigger="load"><p class="meta">', [AId]) + Tr('Mirando qué la cumple…') +
    '</p></div>';
end;

class procedure TControladorMisReglas.Pagina(AResponse: TWebResponse);
var
  LGuardada: TReglaGuardada;
  LRegla: TReglaPersona;
  LPlantilla: TPlantillaRegla;
  LGuardadas: TArray<TReglaGuardada>;
  LTrabajos: TArray<string>;
  LCuerpo, LError: string;
  LVale: Boolean;
begin
  LGuardadas := TAlmacenMisReglas.Listar;
  LTrabajos := NombresDeTrabajos;
  LCuerpo := '<p class="resumen">' + TrF('Dile a MiGuguel qué quieres que te señale, en el código o en lo que hacen los agentes. Lo que ' +
    'cumpla una regla sale en %s. Solo avisa: no para nada ni cambia tu código.', ['<a href="/atencion">' + Tr('Atención') + '</a>']) + '</p>' +
    '<h2>' + Tr('Tus reglas') + '</h2>';
  if Length(LGuardadas) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Todavía no tienes ninguna. Empieza por un ejemplo de abajo o por una vacía.') + '</p>';
  for LGuardada in LGuardadas do
  begin
    LVale := TReglasPersona.Leer(LGuardada.Definicion, LRegla, LError);
    LCuerpo := LCuerpo + '<section class="receta"><h3>' + Esc(LGuardada.Nombre) +
      IfThen(LGuardada.Activa, '', ' <small class="meta">' + Tr('(apagada)') + '</small>') + '</h3>';
    if LVale then
      LCuerpo := LCuerpo + '<p>' + Esc(TReglasPersona.Describir(LRegla)) + '</p>'
    else
      LCuerpo := LCuerpo + '<p class="aviso">' + Esc(LError) + '</p>';
    if LVale and (LRegla.Trabajo <> '') and not MatchText(LRegla.Trabajo, LTrabajos) then
      LCuerpo := LCuerpo + '<p class="aviso">' + TrF('El trabajo «%s» ya no existe o está oculto: la regla no mirará su código.',
        [Esc(LRegla.Trabajo)]) + '</p>';
    if LVale then
      LCuerpo := LCuerpo + HuecoResultado(LGuardada.Id);
    LCuerpo := LCuerpo + Format('<div class="receta-acciones"><a href="/mis-reglas/editar?id=%d">', [LGuardada.Id]) + Tr('Editar') +
      '</a><form method="post" action="/mis-reglas/borrar" onsubmit="return confirm(this.dataset.pregunta)" data-pregunta="' +
      Esc(TrF('¿Borrar la regla «%s»? No se puede deshacer.', [LGuardada.Nombre])) +
      Format('"><input type="hidden" name="id" value="%d"><button type="submit" class="secundario">', [LGuardada.Id]) + Tr('Borrar') +
      '</button></form></div></section>';
  end;
  LCuerpo := LCuerpo + '<h2>' + Tr('Empezar una nueva') + '</h2><div class="tarjetas">';
  for LPlantilla in TReglasPersona.Plantillas do
    LCuerpo := LCuerpo + '<a class="tarjeta" href="/mis-reglas/editar?plantilla=' + LPlantilla.Clave + '"><strong>' +
      Esc(LPlantilla.Nombre) + '</strong><span>' + Esc(TReglasPersona.Describir(LPlantilla.Regla)) + '</span></a>';
  LCuerpo := LCuerpo + '<a class="tarjeta" href="/mis-reglas/editar?sobre=codigo"><strong>' + Tr('Regla vacía sobre el código') +
    '</strong><span>' + Tr('Mira los archivos Pascal indexados.') + '</span></a>' +
    '<a class="tarjeta" href="/mis-reglas/editar?sobre=encargos"><strong>' + Tr('Regla vacía sobre los encargos') +
    '</strong><span>' + Tr('Mira lo que hacen los agentes. Necesita la captura de encargos.') + '</span></a></div>' +
    '<p class="meta">' + TrF('Para prohibir que una capa use otra en un proyecto, y guardarlo con su código, están las %s.',
    ['<a href="/reglas-arquitectura">' + Tr('reglas de arquitectura') + '</a>']) + '</p>';
  Responder(AResponse, 200, Tr('Mis reglas'), LCuerpo);
end;

/// <summary>Un JSON dentro de una etiqueta script: sin «&lt;», ningún texto puede cerrarla.</summary>
function JsonEnPagina(const AId, AJson: string): string;
begin
  Result := '<script type="application/json" id="' + AId + '">' + AJson.Replace('<', '\u003c') + '</script>';
end;

/// <summary>Las condiciones de esa clase de regla y los trabajos, como los espera estaticos\mis-reglas.js.</summary>
function Catalogo(ADeEncargos: Boolean): string;
const
  Valores: array[TValorCondicion] of string = ('', 'texto', 'numero');
var
  LRaiz: TJSONObject;
  LFichas, LTrabajos: TJSONArray;
  LFicha: TFichaCondicion;
  LNombre: string;
begin
  LRaiz := TJSONObject.Create;
  try
    LFichas := TJSONArray.Create;
    LRaiz.AddPair('condiciones', LFichas);
    for LFicha in TReglasPersona.Fichas do
      if LFicha.DeEncargos = ADeEncargos then
        LFichas.AddElement(TJSONObject.Create.AddPair('tipo', LFicha.Tipo).AddPair('valor', Valores[LFicha.Valor])
          .AddPair('si', LFicha.Si).AddPair('no', LFicha.No).AddPair('sufijo', LFicha.Sufijo));
    LTrabajos := TJSONArray.Create;
    LRaiz.AddPair('trabajos', LTrabajos);
    for LNombre in NombresDeTrabajos do
      LTrabajos.Add(LNombre);
    Result := LRaiz.ToJSON;
  finally
    LRaiz.Free;
  end;
end;

procedure ResponderEditor(AResponse: TWebResponse; ACodigo: Integer; const AGuardada: TReglaGuardada; const ARegla: TReglaPersona;
  const AAviso: string);
var
  LCuerpo: string;
begin
  LCuerpo := '<p><a href="/mis-reglas">← ' + Tr('Mis reglas') + '</a></p>' + AAviso + '<noscript><p class="aviso">' +
    Tr('El editor de bloques necesita JavaScript.') + '</p></noscript>' +
    '<form method="post" action="/mis-reglas/guardar" id="regla-formulario">' +
    Format('<input type="hidden" name="id" value="%d"><input type="hidden" name="version" value="%d">', [AGuardada.Id,
    AGuardada.Version]) + '<input type="hidden" name="definicion" id="regla-definicion" value="' +
    Esc(TReglasPersona.Definicion(ARegla)) + '"><div class="receta-datos"><label>' + Tr('Nombre') +
    Format(' <input type="text" name="nombre" required maxlength="%d" value="', [TReglasPersona.MaxNombre]) + Esc(AGuardada.Nombre) +
    '"></label><label class="regla-activa"><span><input type="checkbox" name="activa" value="1"' + IfThen(AGuardada.Activa, ' checked', '') +
    '> ' + Tr('Avisar en Atención') + '</span></label><button type="submit">' + Tr('Guardar') + '</button></div></form><p class="meta">' +
    Tr('Engancha las condiciones debajo del primer bloque: tienen que cumplirse todas. En cada una puedes elegir lo contrario («no ' +
    'contiene», «no usa»).') + ' ' +
    IfThen(ARegla.DeEncargos, Tr('Los tokens suman entrada, caché y salida, y solo se saben de Claude Code.'),
    Tr('La ruta cuenta desde la carpeta del trabajo. En la unidad, un asterisco al final vale por lo que siga, como en «FireDAC.*». ' +
    '«Nombra» busca un identificador entero. La carpeta «vendor» no se mira.')) + '</p>' +
    '<div class="receta-buscador" id="regla-botones"></div><p id="regla-estado" role="status"></p><div id="receta-lienzo"></div>';
  if ACodigo = 200 then
    if AGuardada.Id > 0 then
      LCuerpo := LCuerpo + '<h2>' + Tr('Lo que la cumple ahora') + '</h2>' + HuecoResultado(AGuardada.Id)
    else
      LCuerpo := LCuerpo + '<p class="meta">' + Tr('Al guardarla verás aquí qué la cumple ahora mismo.') + '</p>';
  LCuerpo := LCuerpo + JsonEnPagina('regla-catalogo', Catalogo(ARegla.DeEncargos)) +
    '<script src="/estaticos/blockly/blockly_compressed.js"></script><script src="/estaticos/blockly/msg/' +
    IfThen(TIdioma.Actual = 'en', 'en', 'es') + '.js"></script><script src="/estaticos/mis-reglas.js"></script>';
  Responder(AResponse, ACodigo, IfThen(AGuardada.Id = 0, Tr('Regla nueva'), Tr('Editar regla')), LCuerpo);
end;

class procedure TControladorMisReglas.Editar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LGuardada: TReglaGuardada;
  LRegla: TReglaPersona;
  LPlantilla: TPlantillaRegla;
  LAviso, LError: string;
  LId: Integer;
begin
  LGuardada := Default(TReglaGuardada);
  LGuardada.Activa := True;
  LRegla := Default(TReglaPersona);
  LRegla.DeEncargos := ParametroConsulta(ARequest, 'sobre') = TReglasPersona.SobreEncargos;
  LAviso := '';
  LId := StrToIntDef(ParametroConsulta(ARequest, 'id'), 0);
  if LId > 0 then
  begin
    if not TAlmacenMisReglas.Obtener(LId, LGuardada) then
    begin
      Responder(AResponse, 404, Tr('Mis reglas'), '<p class="vacio">' + Tr('Esa regla no existe o ya se borró.') +
        ' <a href="/mis-reglas">' + Tr('Ver todas') + '</a></p>');
      Exit;
    end;
    if not TReglasPersona.Leer(LGuardada.Definicion, LRegla, LError) then
      LAviso := '<p class="aviso">' + Esc(LError) + '</p>'
    else if ParametroConsulta(ARequest, 'guardada') = '1' then
      LAviso := '<p class="ok">' + Tr('Regla guardada.') + '</p>';
  end
  else
    for LPlantilla in TReglasPersona.Plantillas do
      if SameText(LPlantilla.Clave, ParametroConsulta(ARequest, 'plantilla')) then
      begin
        LGuardada.Nombre := LPlantilla.Nombre;
        LRegla := LPlantilla.Regla;
      end;
  ResponderEditor(AResponse, 200, LGuardada, LRegla, LAviso);
end;

class procedure TControladorMisReglas.Guardar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LGuardada: TReglaGuardada;
  LRegla: TReglaPersona;
  LError: string;
  LBien: Boolean;
begin
  LGuardada := Default(TReglaGuardada);
  LGuardada.Id := StrToIntDef(ParametroCuerpo(ARequest, 'id'), 0);
  LGuardada.Version := StrToIntDef(ParametroCuerpo(ARequest, 'version'), 0);
  LGuardada.Nombre := Trim(ParametroCuerpo(ARequest, 'nombre'));
  LGuardada.Activa := ParametroCuerpo(ARequest, 'activa') = '1';
  LBien := TReglasPersona.Leer(ParametroCuerpo(ARequest, 'definicion'), LRegla, LError);
  if LBien and ((LGuardada.Nombre = '') or (Length(LGuardada.Nombre) > TReglasPersona.MaxNombre)) then
  begin
    LBien := False;
    LError := TrF('Ponle un nombre, de hasta %d caracteres.', [TReglasPersona.MaxNombre]);
  end;
  if LBien then
  begin
    // Se guarda lo que se ha entendido, no el texto que llegó.
    LGuardada.Definicion := TReglasPersona.Definicion(LRegla);
    LBien := TAlmacenMisReglas.Guardar(LGuardada, LError);
  end;
  if LBien then
    Redirigir(AResponse, Format('/mis-reglas/editar?id=%d&guardada=1', [LGuardada.Id]))
  else
    ResponderEditor(AResponse, 400, LGuardada, LRegla, '<p class="aviso">' + Tr('No se ha guardado.') + ' ' + Esc(LError) + '</p>');
end;

class procedure TControladorMisReglas.Borrar(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  TAlmacenMisReglas.Borrar(StrToIntDef(ParametroCuerpo(ARequest, 'id'), 0));
  Redirigir(AResponse, '/mis-reglas');
end;

class procedure TControladorMisReglas.Visto(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  TAlmacenMisReglas.DarPorVisto(StrToIntDef(ParametroCuerpo(ARequest, 'id'), 0), Copy(Trim(ParametroCuerpo(ARequest, 'hasta')), 1, 23));
  Redirigir(AResponse, '/atencion');
end;

function EnUnaLinea(const ATexto: string): string;
begin
  Result := Trim(ATexto.Replace(#13, ' ').Replace(#10, ' '));
  if Result = '' then
    Result := Tr('(sin texto)')
  else if Length(Result) > MaxPeticion then
    Result := Copy(Result, 1, MaxPeticion - 1) + '…';
end;

class procedure TControladorMisReglas.Resultado(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LGuardada: TReglaGuardada;
  LRegla: TReglaPersona;
  LArchivo: TArchivoDeRegla;
  LEncargo: TEncargo;
  LArchivos: TArray<TArchivoDeRegla>;
  LEncargos: TArray<TEncargo>;
  LLista, LTitulo, LError: string;
  LTotal, I: Integer;
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.SetCustomHeader('Cache-Control', 'no-store');
  if not TAlmacenMisReglas.Obtener(StrToIntDef(ParametroConsulta(ARequest, 'id'), 0), LGuardada) then
  begin
    AResponse.Content := '<p class="vacio">' + Tr('Esa regla no existe o ya se borró.') + '</p>';
    Exit;
  end;
  if not TReglasPersona.Leer(LGuardada.Definicion, LRegla, LError) then
  begin
    AResponse.Content := '<p class="aviso">' + Esc(LError) + '</p>';
    Exit;
  end;
  LLista := '';
  if LRegla.DeEncargos then
  begin
    LEncargos := TAtencion.EncargosDeRegla(LRegla);
    LTotal := Integer(Length(LEncargos));
    for I := 0 to LTotal - 1 do
    begin
      if I = MaxResultados then
        Break;
      LEncargo := LEncargos[I];
      LLista := LLista + '<li>' + Esc(Copy(LEncargo.Fin, 1, 16)) + ' · <a href="/encargo?id=' + IntToStr(LEncargo.Id) + '">' +
        Esc(EnUnaLinea(LEncargo.Peticion)) + '</a></li>';
    end;
    LTitulo := TrF('Encargos de los últimos %d días que la cumplen: %d', [TAtencion.Dias, LTotal]);
  end
  else
  begin
    LArchivos := TAlmacenMisReglas.Archivos(LRegla, '', MaxResultados, LTotal);
    for LArchivo in LArchivos do
      LLista := LLista + '<li>' + Esc(Copy(LArchivo.Modificado, 1, 16)) + ' · <a href="/archivo/ver?id=' + IntToStr(LArchivo.Id) +
        '"><code>' + Esc(LArchivo.Ruta) + '</code></a></li>';
    LTitulo := TrF('Archivos que la cumplen: %d', [LTotal]);
  end;
  if LTotal > MaxResultados then
    LLista := LLista + '<li>' + TrF('y %d más', [LTotal - MaxResultados]) + '</li>';
  if LLista = '' then
    AResponse.Content := '<p class="meta">' + LTitulo + '</p>'
  else
    AResponse.Content := '<details><summary>' + LTitulo + '</summary><ul>' + LLista + '</ul></details>';
end;

end.
