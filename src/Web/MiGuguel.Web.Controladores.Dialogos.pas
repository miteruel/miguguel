// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Dialogos;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// GuGu como archivo de diálogos, para una persona: /dialogos (los sobres firmados y los encargos archivados, juntos y con su
  /// origen a la vista), /dialogo?id= (uno archivado) y POST /dialogos/archivar. Un diálogo capturado nunca se llama «firmado»:
  /// nadie lo firmó. Requiere GuguLlm=1. Ninguna herramienta MCP da el texto de los archivados.
  /// </summary>
  TControladorDialogos = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Detalle(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Archivar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Para la página de un encargo: el botón de archivarlo, o el enlace a su copia. Vacío si GuGu está apagado.</summary>
    class function BotonArchivar(AEncargoId: Integer; ATerminado: Boolean): string; static;
    /// <summary>Lo mismo en corto, para una fila de /atencion o de /mi-dia. AVolver es la página a la que se vuelve.</summary>
    class function BotonFila(AEncargoId: Integer; ATerminado: Boolean; const AVolver: string): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.GuguLlmSobre,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Modulos,
  MiGuguel.Datos.GuguCapturados,
  MiGuguel.Datos.GuguLlm,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Busqueda.Todo,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  Firmado = 'firmado';
  Capturado = 'capturado';
  MaxEnPagina = 200;
  MaxTexto = 300;
  EstiloTexto = ' style="white-space:pre-wrap;overflow-wrap:anywhere"';

type
  TFila = TPair<string, string>; // fecha y HTML

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

function GuguEncendido: Boolean;
begin
  Result := (TAplicacion.Configuracion <> nil) and TAplicacion.Configuracion.GuguLlm and
    TModulos.Disponible('gugullm', TAplicacion.Configuracion.Modulos);
end;

procedure Responder(AResponse: TWebResponse; const ACuerpo: string; AEstado: Integer = 200);
begin
  AResponse.StatusCode := AEstado;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('proyecto.html').Replace('<!--PROYECTO-->', ACuerpo);
end;

/// <summary>Contesta que GuGu está apagado. True si lo estaba.</summary>
function RespondidoApagado(AResponse: TWebResponse): Boolean;
begin
  Result := not GuguEncendido;
  if Result then
    Responder(AResponse, '<h2>' + Tr('Diálogos') + '</h2><p class="aviso">' + TrF('GuGu está apagado. Para archivar diálogos, pon ' +
      '%s en MiGuguel.ini y reinicia MiGuguel.', ['<code>GuguLlm=1</code>']) + '</p>');
end;

function EnCorto(const ATexto: string): string;
begin
  Result := Trim(ATexto.Replace(#13, ' ').Replace(#10, ' '));
  if Length(Result) > MaxTexto then
    Result := Copy(Result, 1, MaxTexto - 1) + '…';
end;

/// <summary>True si el texto tiene todas las palabras.</summary>
function Casa(const ATexto: string; const APalabras: TArray<string>): Boolean;
var
  LPalabra, LPlano: string;
begin
  if Length(APalabras) = 0 then
    Exit(True);
  LPlano := TBuscadorTodo.Plano(ATexto);
  for LPalabra in APalabras do
    if Pos(LPalabra, LPlano) = 0 then
      Exit(False);
  Result := True;
end;

function Fila(const AFecha, AOrigen, AQuien, AHtml: string): TFila;
begin
  Result := TFila.Create(AFecha, '<tr><td>' + Esc(AFecha) + '</td><td>' + AOrigen + '</td><td>' + Esc(AQuien) + '</td><td>' + AHtml +
    '</td></tr>');
end;

procedure AnadirCapturados(AFilas: TList<TFila>; const APalabras: TArray<string>);
var
  LUno: TCapturadoGugu;
begin
  for LUno in TCapturadosGugu.Listar(TCapturadosGugu.MaxListado) do
    if Casa(LUno.Peticion + #10 + LUno.Respuesta + #10 + LUno.Archivos + #10 + LUno.Commits, APalabras) then
      AFilas.Add(Fila(LUno.Inicio, Tr('Capturado'), Tr('persona') + ' ↔ ' + LUno.Cliente, '<a href="/dialogo?id=' + Esc(LUno.Id) + '">' +
        Esc(IfThen(LUno.Peticion = '', Tr('(sin texto)'), EnCorto(LUno.Peticion))) + '</a>'));
end;

procedure AnadirFirmados(AFilas: TList<TFila>; const APalabras: TArray<string>);
var
  LSesion: TSesionGuguLlm;
  LSobre: TSobreAlmacenado;
  LLeido: TSobreGuguLlm;
  LTexto, LError: string;
begin
  for LSesion in TAlmacenGuguLlm.ListarSesiones(TAlmacenGuguLlm.MaxSesiones) do
    for LSobre in TAlmacenGuguLlm.ListarSobres(LSesion.Id, '', '', False, TAlmacenGuguLlm.MaxSobres) do
    begin
      // Un sobre rechazado no está bien firmado: se ve en su sesión, no aquí.
      if not LSobre.Valido then
        Continue;
      LTexto := LSobre.Resumen;
      if TAlmacenGuguLlm.Legible(LSobre, LLeido, LError) then
        LTexto := LLeido.Texto + LLeido.DatosJson
      else if LError <> '' then
        LTexto := TrF('(no se puede leer: %s)', [LError]);
      if Casa(LTexto, APalabras) then
        AFilas.Add(Fila(LSobre.Creado, Tr('Firmado'), LSobre.Emisor + ' → ' + LSobre.Receptor, '<a href="/sobres-gugu/sesion?id=' +
          TNetEncoding.URL.Encode(LSesion.Id) + '">' + Esc(EnCorto(LTexto)) + '</a>'));
    end;
end;

function Opcion(const AValor, ATexto, AElegido: string): string;
begin
  Result := '<option value="' + AValor + '"' + IfThen(AValor = AElegido, ' selected', '') + '>' + ATexto + '</option>';
end;

class procedure TControladorDialogos.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTexto, LOrigen, LCuerpo: string;
  LPalabras: TArray<string>;
  LFilas: TList<TFila>;
  I: Integer;
begin
  if RespondidoApagado(AResponse) then
    Exit;
  LTexto := Copy(Trim(ParametroConsulta(ARequest, 'q')), 1, 200);
  LOrigen := LowerCase(Trim(ParametroConsulta(ARequest, 'origen')));
  LPalabras := TBuscadorTodo.Palabras(LTexto);
  LCuerpo := '<p><a href="/encargos">' + Tr('Encargos a los agentes') + '</a> · <a href="/sobres-gugu">' + Tr('Sobres de GuGu-LLM') +
    '</a> · <a href="/auditoria-gugu">' + Tr('Auditoría') + '</a></p><h2>' + Tr('Diálogos') + '</h2><p class="resumen">' +
    Tr('Lo que se dijeron una persona y un agente, o dos agentes entre sí, guardado para consultarlo.') + '</p><ul><li><strong>' +
    Tr('Firmado') + ':</strong> ' + Tr('un sobre que una de las partes firmó: prueba quién lo mandó.') + '</li><li><strong>' +
    Tr('Capturado') + ':</strong> ' + Tr('un encargo que MiGuguel vio pasar y tú archivaste: prueba que no ha cambiado desde ' +
    'entonces, no quién lo dijo.') + '</li></ul>' +
    '<form method="get" action="/dialogos" class="ambito"><input type="search" name="q" value="' + Esc(LTexto) + '" placeholder="' +
    Esc(Tr('Buscar en los diálogos')) + '" aria-label="' + Esc(Tr('Buscar en los diálogos')) + '" maxlength="200">' +
    '<select name="origen" aria-label="' + Esc(Tr('Origen')) + '">' + Opcion('', Tr('De cualquier origen'), LOrigen) +
    Opcion(Firmado, Tr('Firmado'), LOrigen) + Opcion(Capturado, Tr('Capturado'), LOrigen) + '</select> <button type="submit">' +
    Tr('Buscar') + '</button></form>';
  LFilas := TList<TFila>.Create;
  try
    if LOrigen <> Firmado then
      AnadirCapturados(LFilas, LPalabras);
    if LOrigen <> Capturado then
      AnadirFirmados(LFilas, LPalabras);
    LFilas.Sort(TComparer<TFila>.Construct(
      function(const A, B: TFila): Integer
      begin
        Result := CompareStr(B.Key, A.Key);
      end));
    if LFilas.Count = 0 then
      LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No hay diálogos con esos filtros. Para guardar uno, abre un encargo y pulsa ' +
        '«Archivar en GuGu».') + '</p>'
    else
    begin
      LCuerpo := LCuerpo + '<p>' + TrF('%d diálogo(s), el más reciente primero.', [LFilas.Count]) + '</p><div class="tabla-ancha">' +
        '<table class="tabla"><thead><tr><th>' + Tr('Fecha') + '</th><th>' + Tr('Origen') + '</th><th>' + Tr('Entre quiénes') +
        '</th><th>' + Tr('Texto') + '</th></tr></thead><tbody>';
      for I := 0 to Integer(LFilas.Count) - 1 do
      begin
        if I >= MaxEnPagina then
          Break;
        LCuerpo := LCuerpo + LFilas[I].Value;
      end;
      LCuerpo := LCuerpo + '</tbody></table></div>';
      if LFilas.Count > MaxEnPagina then
        LCuerpo := LCuerpo + '<p class="meta">' + TrF('Solo se muestran los %d primeros.', [MaxEnPagina]) + '</p>';
    end;
  finally
    LFilas.Free;
  end;
  Responder(AResponse, LCuerpo);
end;

class procedure TControladorDialogos.Detalle(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LUno: TCapturadoGugu;
  LCuerpo: string;
  LRoto: Int64;
begin
  if RespondidoApagado(AResponse) then
    Exit;
  if not TCapturadosGugu.Obtener(Trim(ParametroConsulta(ARequest, 'id')), LUno) then
  begin
    Responder(AResponse, '<p><a href="/dialogos">' + Tr('Todos los diálogos') + '</a></p><p class="vacio">' +
      Tr('Ese diálogo no existe.') + '</p>', 404);
    Exit;
  end;
  LCuerpo := '<p><a href="/dialogos">' + Tr('Todos los diálogos') + '</a></p><h2>' + Tr('Diálogo capturado') + '</h2><p>' +
    Esc(LUno.Inicio) + ' → ' + Esc(LUno.Fin) + ' · ' + Esc(LUno.Cliente) + ' · ' + Esc(LUno.Trabajos.Replace(#10, ', ')) + ' · ' +
    TrF('archivado el %s', [Esc(LUno.Archivado)]) + '</p>';
  if not TCapturadosGugu.Intacto(LUno) then
    LCuerpo := LCuerpo + '<p class="aviso"><strong>' + Tr('Esta copia ha cambiado desde que se archivó: no coincide con la auditoría.') +
      '</strong></p>'
  else if not TAlmacenGuguLlm.VerificarAuditoria(LRoto) then
    LCuerpo := LCuerpo + '<p class="aviso"><strong>' + TrF('La copia coincide con su registro, pero la cadena de auditoría está rota ' +
      'en el registro %d.', [LRoto]) + '</strong></p>'
  else
    LCuerpo := LCuerpo + '<p class="aviso-ok">' + Tr('No ha cambiado desde que se archivó: coincide con la auditoría y la cadena está ' +
      'íntegra. No va firmado: esto no prueba quién lo dijo.') + '</p>';
  LCuerpo := LCuerpo + '<h3>' + Tr('Qué se pidió') + '</h3><pre' + EstiloTexto + '>' + Esc(LUno.Peticion) + '</pre><h3>' +
    Tr('Qué dijo el agente') + '</h3>' + IfThen(LUno.Respuesta = '', '<p class="vacio">' + Tr('(sin respuesta)') + '</p>', '<pre' +
    EstiloTexto + '>' + Esc(LUno.Respuesta) + '</pre>');
  if LUno.Archivos <> '' then
    LCuerpo := LCuerpo + '<h3>' + Tr('Qué cambió') + '</h3><pre' + EstiloTexto + '>' + Esc(LUno.Archivos) + '</pre>';
  if LUno.Commits <> '' then
    LCuerpo := LCuerpo + '<h3>Commits</h3><pre' + EstiloTexto + '>' + Esc(LUno.Commits) + '</pre>';
  LCuerpo := LCuerpo + '<p class="meta">SHA-256: <code>' + Esc(LUno.Hash) + '</code></p>';
  Responder(AResponse, LCuerpo);
end;

/// <summary>True si es una de las páginas que llevan el botón en sus filas: nunca se redirige a otro sitio.</summary>
function VueltaValida(const ARuta: string): Boolean;
begin
  Result := (ARuta = '/atencion') or (ARuta.StartsWith('/mi-dia?') and (ARuta.IndexOfAny([#13, #10]) < 0));
end;

class procedure TControladorDialogos.Archivar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId, LError, LVolver: string;
begin
  if RespondidoApagado(AResponse) then
    Exit;
  LId := TCapturadosGugu.Archivar(StrToIntDef(ParametroCuerpo(ARequest, 'id'), 0), LError);
  if LId = '' then
  begin
    Responder(AResponse, '<h2>' + Tr('Diálogos') + '</h2><p class="aviso">' + Esc(LError) + '</p><p><a href="/encargos">' +
      Tr('Todos los encargos') + '</a></p>', 409);
    Exit;
  end;
  AResponse.StatusCode := 303;
  LVolver := ParametroCuerpo(ARequest, 'volver');
  if not VueltaValida(LVolver) then
    LVolver := '/dialogo?id=' + LId;
  AResponse.SetCustomHeader('Location', LVolver);
end;

/// <summary>El formulario de archivar, con su pregunta. ACampos son campos ocultos de más, ya escapados.</summary>
function FormularioArchivar(AEncargoId: Integer; const ACampos, ANota: string): string;
begin
  // Lo que va dentro de confirm('...') no puede llevar comillas, tampoco en su traducción.
  Result := '<form method="post" action="/dialogos/archivar" onsubmit="return confirm(''' + Esc(Tr('La copia archivada en GuGu no se ' +
    'puede borrar, ni siquiera borrando el encargo. Revisa antes que no lleve nada privado. ¿Archivarlo?')) +
    ''')"><input type="hidden" name="id" value="' + IntToStr(AEncargoId) + '">' + ACampos + '<button type="submit">' +
    Tr('Archivar en GuGu') + '</button>' + ANota + '</form>';
end;

class function TControladorDialogos.BotonFila(AEncargoId: Integer; ATerminado: Boolean; const AVolver: string): string;
var
  LId: string;
begin
  if not ATerminado or not GuguEncendido then
    Exit('');
  LId := TCapturadosGugu.IdDe(AEncargoId);
  if LId <> '' then
    Result := '<a href="/dialogo?id=' + LId + '">' + Tr('Archivado') + '</a>'
  else
    Result := FormularioArchivar(AEncargoId, '<input type="hidden" name="volver" value="' + Esc(AVolver) + '">', '');
end;

class function TControladorDialogos.BotonArchivar(AEncargoId: Integer; ATerminado: Boolean): string;
var
  LId: string;
begin
  Result := '';
  if not ATerminado or not GuguEncendido then
    Exit;
  LId := TCapturadosGugu.IdDe(AEncargoId);
  if LId <> '' then
    Exit('<p>' + Tr('Archivado en GuGu:') + ' <a href="/dialogo?id=' + LId + '">' + Tr('ver la copia') + '</a>. ' +
      Tr('Aunque borres el encargo, la copia se queda.') + '</p>');
  Result := FormularioArchivar(AEncargoId, '', ' <span class="meta">' + Tr('Guarda una copia para siempre: luego no se puede ' +
    'borrar.') + '</span>');
end;

end.
