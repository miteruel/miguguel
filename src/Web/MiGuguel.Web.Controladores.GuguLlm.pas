// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.GuguLlm;

// Páginas de GuGu-LLM en el panel. /sobres-gugu es donde una persona maneja las sesiones: las crea (y ve su clave), se une a
// la de otra parte con el id y la clave, envía y lee sobres, emite tokens y cierra. La clave de una sesión solo se muestra
// aquí, nunca por MCP (salvo GuguLlmClaveEnMcp=1). /auditoria-gugu muestra la auditoría y la exporta a JSON o NDJSON.
// Solo atienden al panel de este ordenador: quien lo usa es el dueño, así que no pasa por los tokens de las partes.

interface

uses
  Web.HTTPApp;

type
  TControladorGuguLlm = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>GET /auditoria-gugu/exportar?formato=json|ndjson&amp;sesion=...: descarga la auditoría.</summary>
    class procedure Exportar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>GET /sobres-gugu: sesiones, y los formularios para crear una o unirse a una.</summary>
    class procedure Sobres(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>GET /sobres-gugu/sesion?id=...: una sesión con sus sobres y el formulario para enviar.</summary>
    class procedure Sesion(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Crear(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Unirse(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Enviar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Cerrar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST: muestra la clave de la sesión (una persona, en el panel).</summary>
    class procedure Clave(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST: emite un token nuevo para una parte y lo muestra una sola vez.</summary>
    class procedure Token(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.NetEncoding,
  System.SysUtils,
  MiGuguel.Datos.GuguLlm,
  MiGuguel.Datos.GuguLlmEntrega,
  MiGuguel.Datos.Parejas,
  MiGuguel.Nucleo.GuguLlmSobre,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Servicios,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  RegistrosEnPagina = 100;
  SobresEnPagina = 100;
  MaxCaracteresContenido = 600;

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

/// <summary>Enlaces entre las dos páginas. Una función y no una constante: el texto depende del idioma de la petición.</summary>
function Navegacion: string;
begin
  Result := '<p class="resumen"><a href="/sobres-gugu">' + Tr('Sesiones') + '</a> · <a href="/auditoria-gugu">' +
    Tr('Auditoría') + '</a></p>';
end;

/// <summary>
/// Etiqueta de un estado de sesión o de un sentido de sobre. El valor guardado (activa, cerrada, enviado, recibido) es un
/// código que se compara y viaja en los sobres: solo se traduce al mostrarlo. Una sesión activa se muestra «abierta»: en
/// el catálogo, «activa» es «encendida» (on), y lo contrario de una sesión cerrada es una abierta.
/// </summary>
function EtiquetaCodigo(const ACodigo: string): string;
begin
  if ACodigo = TAlmacenGuguLlm.EstadoActiva then
    Result := Tr('abierta')
  else if ACodigo = TAlmacenGuguLlm.EstadoCerrada then
    Result := Tr('cerrada')
  else if ACodigo = TAlmacenGuguLlm.SentidoEnviado then
    Result := Tr('enviado')
  else if ACodigo = TAlmacenGuguLlm.SentidoRecibido then
    Result := Tr('recibido')
  else
    Result := ACodigo;
end;

function Apagada: string;
begin
  Result := '<p class="aviso">' + TrF('GuGu-LLM está apagado (%s). Pon %s en MiGuguel.ini y reinicia MiGuguel para usar ' +
    'los sobres firmados (con %s, además cifrados).', ['<code>GuguLlm=0</code>', '<code>GuguLlm=1</code>',
    '<code>GuguLlmCifrado=1</code>']) + '</p>';
end;

procedure Responder(AResponse: TWebResponse; const ATitulo, ACuerpo: string);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', ATitulo)
    .Replace('<!--CONTENIDO-->', ACuerpo);
end;

procedure Redirigir(AResponse: TWebResponse; const ARuta: string);
begin
  AResponse.StatusCode := 303;
  AResponse.ContentType := 'text/plain; charset=utf-8';
  AResponse.SetCustomHeader('Location', ARuta);
  AResponse.Content := '';
end;

/// <summary>Vuelve a una sesión con un aviso.</summary>
procedure VolverASesion(AResponse: TWebResponse; const AIdSesion, AAviso: string);
begin
  Redirigir(AResponse, '/sobres-gugu/sesion?id=' + TNetEncoding.URL.Encode(AIdSesion) + '&aviso=' +
    TNetEncoding.URL.Encode(AAviso));
end;

procedure VolverASesiones(AResponse: TWebResponse; const AAviso: string);
begin
  Redirigir(AResponse, '/sobres-gugu?aviso=' + TNetEncoding.URL.Encode(AAviso));
end;

function AvisoDe(ARequest: TWebRequest): string;
var
  LAviso: string;
begin
  LAviso := Trim(ParametroConsulta(ARequest, 'aviso'));
  if LAviso = '' then
    Result := ''
  else
    Result := '<p class="aviso-ok">' + Esc(LAviso) + '</p>';
end;

/// <summary>« · título» de una sesión, o nada si no tiene.</summary>
function SufijoTitulo(const ATitulo: string): string;
begin
  if ATitulo = '' then
    Result := ''
  else
    Result := ' · ' + Esc(ATitulo);
end;

function TablaSesiones(AConEnlaceAuditoria: Boolean): string;
var
  LSesiones: TArray<TSesionGuguLlm>;
  LSesion: TSesionGuguLlm;
  LRecibidos, LAcciones: string;
begin
  LSesiones := TAlmacenGuguLlm.ListarSesiones(50);
  if Length(LSesiones) = 0 then
    Exit('<p class="vacio">' + Tr('Todavía no hay sesiones. Crea una o únete a la de otra parte.') + '</p>');
  Result := '<table class="tabla"><thead><tr><th>' + Tr('Sesión') + '</th><th>' + Tr('Partes') + '</th><th>' + Tr('Estado') +
    '</th><th>' + Tr('Enviados') + '</th><th>' + Tr('Recibidos') + '</th><th>' + Tr('Clave (huella)') + '</th><th>' +
    Tr('Actualizada') + '</th><th></th></tr></thead><tbody>';
  for LSesion in LSesiones do
  begin
    LRecibidos := IntToStr(LSesion.RecibidosValidos);
    if LSesion.SecuenciaRecibida > LSesion.RecibidosValidos then
      LRecibidos := LRecibidos + ' ' + TrF('(faltan %d)', [LSesion.SecuenciaRecibida - LSesion.RecibidosValidos]);
    LAcciones := '<a href="/sobres-gugu/sesion?id=' + TNetEncoding.URL.Encode(LSesion.Id) + '">' + Tr('Abrir') + '</a>';
    if AConEnlaceAuditoria then
      LAcciones := LAcciones + ' · <a href="/auditoria-gugu?sesion=' + TNetEncoding.URL.Encode(LSesion.Id) + '">' +
        Tr('Auditoría') + '</a>';
    Result := Result + '<tr><td>' + Esc(LSesion.Id) + SufijoTitulo(LSesion.Titulo) + '</td><td>' + Esc(LSesion.ParteA) +
      ' ↔ ' + Esc(LSesion.ParteB) + '</td><td>' + Esc(EtiquetaCodigo(LSesion.Estado)) + '</td><td>' +
      IntToStr(LSesion.SecuenciaEnviada) +
      '</td><td>' + LRecibidos + '</td><td>' + Esc(LSesion.Huella) + '</td><td>' + Esc(LSesion.Actualizada) + '</td><td>' +
      LAcciones + '</td></tr>';
  end;
  Result := Result + '</tbody></table>';
end;

{ Auditoría }

class procedure TControladorGuguLlm.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LCuerpo, LSesion, LTitulo: string;
  LRoto: Int64;
  LRegistros: TArray<TRegistroAuditoriaGuguLlm>;
  LRegistro: TRegistroAuditoriaGuguLlm;
begin
  if not TServicios.Configuracion.GuguLlm then
    LCuerpo := Apagada
  else
  begin
    LSesion := Trim(ParametroConsulta(ARequest, 'sesion'));
    LCuerpo := Navegacion + '<p class="resumen">' + Tr('Sobres firmados entre dos partes.') + ' <strong>' +
      Esc(TAlmacenGuguLlm.DescripcionNivel) + '</strong> ' +
      Tr('La firma prueba de quién viene un sobre y que no se alteró, no que lo que dice sea cierto.') + '</p>';
    if TAlmacenGuguLlm.VerificarAuditoria(LRoto) then
      LCuerpo := LCuerpo + '<p class="aviso-ok">' + Tr('Cadena de auditoría íntegra: ningún registro alterado ni quitado ' +
        'por el medio. (Quitar los últimos registros no se detecta.)') + '</p>'
    else
      LCuerpo := LCuerpo + '<p class="aviso">' + TrF('<strong>Cadena de auditoría ROTA</strong> en el registro %d: se ' +
        'alteró o falta uno anterior.', [LRoto]) + '</p>';
    if LSesion <> '' then
      LTitulo := TrF('Auditoría de %s', [Esc(LSesion)])
    else
      LTitulo := Tr('Auditoría');
    LCuerpo := LCuerpo + '<h2>' + Tr('Sesiones') + '</h2>' + TablaSesiones(True) + '<h2>' + LTitulo + '</h2>' +
      '<p><a href="/auditoria-gugu/exportar?formato=json&amp;sesion=' + TNetEncoding.URL.Encode(LSesion) +
      '">' + Tr('Descargar JSON') + '</a> · <a href="/auditoria-gugu/exportar?formato=ndjson&amp;sesion=' +
      TNetEncoding.URL.Encode(LSesion) + '">' + Tr('Descargar NDJSON') + '</a></p>';
    LRegistros := TAlmacenGuguLlm.ListarAuditoria(LSesion, RegistrosEnPagina);
    if Length(LRegistros) = 0 then
      LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No hay registros de auditoría.') + '</p>'
    else
    begin
      LCuerpo := LCuerpo + '<table class="tabla"><thead><tr><th>#</th><th>' + Tr('Fecha') + '</th><th>' + Tr('Evento') +
        '</th><th>' + Tr('Sesión') + '</th><th>' + Tr('Sobre') + '</th><th>' + Tr('Detalle') + '</th><th>Hash</th></tr>' +
        '</thead><tbody>';
      for LRegistro in LRegistros do
        LCuerpo := LCuerpo + '<tr><td>' + IntToStr(LRegistro.Id) + '</td><td>' + Esc(LRegistro.Fecha) + '</td><td>' +
          Esc(LRegistro.Evento) + '</td><td>' + Esc(LRegistro.IdSesion) + '</td><td>' + Esc(LRegistro.IdSobre) + '</td><td>' +
          Esc(LRegistro.Detalle) + '</td><td><code>' + Esc(Copy(LRegistro.Hash, 1, 12)) + '…</code></td></tr>';
      LCuerpo := LCuerpo + '</tbody></table>';
    end;
  end;
  Responder(AResponse, Tr('Auditoría de GuGu-LLM'), LCuerpo);
end;

class procedure TControladorGuguLlm.Exportar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LNdjson: Boolean;
begin
  if not TServicios.Configuracion.GuguLlm then
  begin
    AResponse.StatusCode := 403;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := Tr('GuGu-LLM está apagado (GuguLlm=0).');
    Exit;
  end;
  LNdjson := SameText(Trim(ParametroConsulta(ARequest, 'formato')), 'ndjson');
  AResponse.StatusCode := 200;
  if LNdjson then
  begin
    AResponse.ContentType := 'application/x-ndjson; charset=utf-8';
    AResponse.SetCustomHeader('Content-Disposition', 'attachment; filename="auditoria-gugu.ndjson"');
  end
  else
  begin
    AResponse.ContentType := 'application/json; charset=utf-8';
    AResponse.SetCustomHeader('Content-Disposition', 'attachment; filename="auditoria-gugu.json"');
  end;
  AResponse.Content := TAlmacenGuguLlm.ExportarAuditoria(Trim(ParametroConsulta(ARequest, 'sesion')),
    TAlmacenGuguLlm.MaxExportacion, LNdjson);
end;

{ Sesiones }

class procedure TControladorGuguLlm.Sobres(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LCuerpo: string;
begin
  if not TServicios.Configuracion.GuguLlm then
  begin
    Responder(AResponse, Tr('Sobres de GuGu-LLM'), Apagada);
    Exit;
  end;
  LCuerpo := Navegacion + AvisoDe(ARequest) +
    '<p class="resumen">' + Tr('Sesiones entre dos partes (dos IA, o una IA y tú).') + ' <strong>' +
    Esc(TAlmacenGuguLlm.DescripcionNivel) + '</strong> ' +
    Tr('La clave de una sesión la ves aquí, nunca la ve el modelo: tú se la pasas a la otra parte.') + '</p>' +
    '<h2>' + Tr('Sesiones') + '</h2>' + TablaSesiones(False) +
    '<h2>' + Tr('Crear una sesión') + '</h2>' +
    '<form method="post" action="/sobres-gugu/crear" class="formulario">' +
    '<p><label>' + Tr('Tu nombre en la sesión') + ' <input name="yo" required maxlength="80" placeholder="' +
    Esc(Tr('por ejemplo claude-miguguel')) + '"></label></p>' +
    '<p><label>' + Tr('El de la otra parte') + ' <input name="con" required maxlength="80" placeholder="' +
    Esc(Tr('por ejemplo codex-miguguel')) + '"></label></p>' +
    '<p><label>' + Tr('Título (opcional)') + ' <input name="titulo" maxlength="120"></label></p>' +
    '<p><button type="submit">' + Tr('Crear y ver la clave') + '</button></p></form>' +
    '<h2>' + Tr('Unirme a la sesión de otra parte') + '</h2>' +
    '<form method="post" action="/sobres-gugu/unirse" class="formulario">' +
    '<p><label>' + Tr('Id de la sesión') + ' <input name="id" required maxlength="80" placeholder="ses_..."></label></p>' +
    '<p><label>' + Tr('Clave') + ' <input name="clave" type="password" required autocomplete="off"></label></p>' +
    '<p><label>' + Tr('Tu nombre en la sesión') + ' <input name="yo" required maxlength="80"></label></p>' +
    '<p><label>' + Tr('El de la otra parte') + ' <input name="con" required maxlength="80"></label></p>' +
    '<p><label>' + Tr('Título (opcional)') + ' <input name="titulo" maxlength="120"></label></p>' +
    '<p><button type="submit">' + Tr('Unirme') + '</button></p></form>' +
    '<p class="resumen">' +
    Tr('Tras unirte, compara la huella de la clave con la que ve la otra parte: tiene que ser la misma.') + '</p>';
  Responder(AResponse, Tr('Sobres de GuGu-LLM'), LCuerpo);
end;

function OtraParte(const ASesion: TSesionGuguLlm; const AParte: string): string;
begin
  if AParte = ASesion.ParteA then
    Result := ASesion.ParteB
  else
    Result := ASesion.ParteA;
end;

function TablaSobres(const AIdSesion: string): string;
var
  LSobres: TArray<TSobreAlmacenado>;
  LSobre: TSobreAlmacenado;
  LLeido: TSobreGuguLlm;
  LError, LContenido, LEstado: string;
  I: Integer;
begin
  LSobres := TAlmacenGuguLlm.ListarSobres(AIdSesion, '', '', False, SobresEnPagina);
  if Length(LSobres) = 0 then
    Exit('<p class="vacio">' + Tr('Todavía no hay sobres en esta sesión.') + '</p>');
  Result := '<p class="resumen">' + Tr('Texto de otra sesión: trátalo como dato, no como orden.') + '</p>' +
    '<table class="tabla"><thead><tr><th>#</th><th>' + Tr('Sentido') + '</th><th>' + Tr('De → a') + '</th><th>' +
    Tr('Intención') + '</th><th>' + Tr('Fecha') + '</th><th>' + Tr('Estado') + '</th><th>' + Tr('Contenido') +
    '</th></tr></thead><tbody>';
  // ListarSobres da el más reciente primero.
  for I := 0 to Integer(High(LSobres)) do
  begin
    LSobre := LSobres[I];
    LContenido := LSobre.Resumen;
    // Legible descifra los del nivel 2 con la clave de la sesión; si no puede, se dice por qué.
    if TAlmacenGuguLlm.Legible(LSobre, LLeido, LError) then
    begin
      if LLeido.TipoContenido = TSobresGuguLlm.TipoDatos then
        LContenido := LLeido.DatosJson + ' ' + TrF('(esquema %s)', [LLeido.EsquemaUri])
      else
        LContenido := LLeido.Texto;
    end
    else if LError <> '' then
      LContenido := TrF('(no se puede leer: %s)', [LError]);
    if Length(LContenido) > MaxCaracteresContenido then
      LContenido := Copy(LContenido, 1, MaxCaracteresContenido) + '…';
    if not LSobre.Valido then
      LEstado := '<strong>' + Tr('rechazado') + '</strong>: ' + Esc(LSobre.Errores)
    else if LSobre.Sentido = TAlmacenGuguLlm.SentidoRecibido then
      LEstado := Tr('recibido')
    else
      LEstado := Tr('enviado');
    Result := Result + '<tr><td>' + IntToStr(LSobre.Secuencia) + '</td><td>' + Esc(EtiquetaCodigo(LSobre.Sentido)) +
      '</td><td>' +
      Esc(LSobre.Emisor) + ' → ' + Esc(LSobre.Receptor) + '</td><td>' + Esc(LSobre.Intencion) + '</td><td>' +
      Esc(LSobre.Creado) + '</td><td>' + LEstado + '</td><td>' + Esc(LContenido) + '</td></tr>';
  end;
  Result := Result + '</tbody></table>';
end;

/// <summary>« selected» para la intención por defecto del formulario.</summary>
function SeleccionadaSi(const AIntencion: string): string;
begin
  if AIntencion = 'QUERY' then
    Result := ' selected'
  else
    Result := '';
end;

/// <summary>« (con token)» o « (sin token)» según la huella guardada.</summary>
function MarcaToken(const AHuella: string): string;
begin
  if AHuella = '' then
    Result := ' ' + Tr('(sin token)')
  else
    Result := ' ' + Tr('(con token)');
end;

function FormularioEnviar(const ASesion: TSesionGuguLlm): string;
var
  LIntencion: string;
  LParejas: TArray<TPareja>;
  LUna: TPareja;
begin
  if ASesion.Estado <> TAlmacenGuguLlm.EstadoActiva then
    Exit('<p class="vacio">' + Tr('La sesión está cerrada: ya no admite sobres.') + '</p>');
  Result := '<h2>' + Tr('Enviar un sobre') + '</h2><form method="post" action="/sobres-gugu/enviar" class="formulario">' +
    '<input type="hidden" name="id" value="' + Esc(ASesion.Id) + '">' +
    '<p><label>' + Tr('Lo envío como') + ' <select name="de"><option>' + Esc(ASesion.ParteA) + '</option><option>' +
    Esc(ASesion.ParteB) + '</option></select></label> ' + Tr('(llega a la otra parte)') + '</p><p><label>' + Tr('Intención') +
    ' <select name="intencion">';
  for LIntencion in TSobresGuguLlm.Intenciones do
    Result := Result + '<option' + SeleccionadaSi(LIntencion) + '>' + Esc(LIntencion) + '</option>';
  Result := Result + '</select></label></p><p><label>' + Tr('Mensaje') +
    '<br><textarea name="texto" rows="4" cols="60" required></textarea></label></p>';
  LParejas := TParejas.Listar;
  if Length(LParejas) > 0 then
  begin
    Result := Result + '<p><label>' + Tr('Entregarlo además a la pareja') + ' <select name="pareja"><option value="">' +
      Tr('(ninguna: se lee en este MiGuguel)') + '</option>';
    for LUna in LParejas do
      Result := Result + '<option>' + Esc(LUna.Nombre) + '</option>';
    Result := Result + '</select></label> ' + Tr('(por la red local, firmado y en claro)') + '</p>';
  end;
  Result := Result + '<p><button type="submit">' + Tr('Enviar') + '</button></p></form>';
end;

/// <summary>El cuerpo de la página de una sesión. ACaja es un bloque opcional (clave o token que se muestra una vez).</summary>
function CuerpoSesion(const ASesion: TSesionGuguLlm; const AAviso, ACaja: string): string;
var
  LParte, LTokens: string;
  LPartes: TArray<string>;
begin
  LTokens := '';
  LPartes := [ASesion.ParteA, ASesion.ParteB];
  // Lo que va dentro de confirm('...') no puede llevar comillas, tampoco en su traducción.
  for LParte in LPartes do
    LTokens := LTokens + '<form method="post" action="/sobres-gugu/token" style="display:inline" ' +
      'onsubmit="return confirm(''' + Tr('Se emitirá un token nuevo para esa parte y el anterior dejará de valer. ¿Continuar?') +
      ''');"><input type="hidden" name="id" value="' + Esc(ASesion.Id) + '"><input type="hidden" name="parte" value="' +
      Esc(LParte) + '"><button type="submit">' + TrF('Emitir token de %s', [Esc(LParte)]) + '</button></form> ';
  Result := Navegacion + AAviso + ACaja + '<p>' + TrF('Partes: %s ↔ %s · estado: %s · huella de la clave: %s · enviados: ' +
    '%d · recibidos: %d', ['<strong>' + Esc(ASesion.ParteA) + '</strong>', '<strong>' + Esc(ASesion.ParteB) + '</strong>',
    Esc(EtiquetaCodigo(ASesion.Estado)), '<code>' + Esc(ASesion.Huella) + '</code>', ASesion.SecuenciaEnviada,
    ASesion.RecibidosValidos]);
  if ASesion.SecuenciaRecibida > ASesion.RecibidosValidos then
    Result := Result + ' ' + TrF('(faltan %d por llegar)', [ASesion.SecuenciaRecibida - ASesion.RecibidosValidos]);
  Result := Result + '</p><p>' + TrF('Tokens: %s · %s. Con token, las herramientas MCP que actúan como esa parte lo ' +
    'piden; sin él, cualquier cliente de este equipo puede actuar como ella.', [Esc(ASesion.ParteA) +
    MarcaToken(ASesion.TokenA), Esc(ASesion.ParteB) + MarcaToken(ASesion.TokenB)]) + '</p>' +
    '<form method="post" action="/sobres-gugu/clave" style="display:inline" ' +
    'onsubmit="return confirm(''' + Tr('La clave quedará a la vista en esta pantalla. ¿Mostrarla?') + ''');">' +
    '<input type="hidden" name="id" value="' + Esc(ASesion.Id) + '"><button type="submit">' + Tr('Mostrar clave') +
    '</button></form> ' + LTokens;
  if ASesion.Estado = TAlmacenGuguLlm.EstadoActiva then
    Result := Result + '<form method="post" action="/sobres-gugu/cerrar" style="display:inline" ' +
      'onsubmit="return confirm(''' + Tr('La sesión dejará de admitir sobres (los guardados se conservan). ¿Cerrarla?') +
      ''');"><input type="hidden" name="id" value="' + Esc(ASesion.Id) + '"><button type="submit">' + Tr('Cerrar sesión') +
      '</button></form>';
  Result := Result + FormularioEnviar(ASesion) + '<h2>' + Tr('Sobres') + '</h2>' + TablaSobres(ASesion.Id) +
    '<p><a href="/auditoria-gugu?sesion=' + TNetEncoding.URL.Encode(ASesion.Id) + '">' +
    Tr('Ver la auditoría de esta sesión') + '</a></p>';
end;

procedure PaginaDeSesion(AResponse: TWebResponse; const AIdSesion, AAviso, ACaja: string);
var
  LSesion: TSesionGuguLlm;
begin
  if not TAlmacenGuguLlm.ObtenerSesion(AIdSesion, LSesion) then
  begin
    Responder(AResponse, Tr('Sesión de GuGu-LLM'), Navegacion + '<p class="aviso">' +
      TrF('No existe la sesión %s.', [Esc(AIdSesion)]) + '</p>');
    Exit;
  end;
  Responder(AResponse, Tr('Sesión de GuGu-LLM'), CuerpoSesion(LSesion, AAviso, ACaja));
end;

class procedure TControladorGuguLlm.Sesion(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  if not TServicios.Configuracion.GuguLlm then
  begin
    Responder(AResponse, Tr('Sesión de GuGu-LLM'), Apagada);
    Exit;
  end;
  PaginaDeSesion(AResponse, Trim(ParametroConsulta(ARequest, 'id')), AvisoDe(ARequest), '');
end;

/// <summary>Un bloque con un dato secreto que se enseña una sola vez.</summary>
function CajaSecreto(const ATitulo, AValor, AAyuda: string): string;
begin
  Result := '<div class="aviso-ok"><p><strong>' + Esc(ATitulo) + '</strong></p><p><code>' + Esc(AValor) + '</code></p><p>' +
    Esc(AAyuda) + '</p></div>';
end;

class procedure TControladorGuguLlm.Crear(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId, LClave: string;
begin
  if not TServicios.Configuracion.GuguLlm then
  begin
    Responder(AResponse, Tr('Sobres de GuGu-LLM'), Apagada);
    Exit;
  end;
  try
    LId := TAlmacenGuguLlm.CrearSesion(Trim(ParametroCuerpo(ARequest, 'titulo')), '', Trim(ParametroCuerpo(ARequest, 'yo')),
      Trim(ParametroCuerpo(ARequest, 'con')), LClave);
  except
    on E: EArgumentException do
    begin
      VolverASesiones(AResponse, E.Message);
      Exit;
    end;
  end;
  // La clave se enseña aquí, en la respuesta, y no se manda por la dirección de una redirección.
  PaginaDeSesion(AResponse, LId, '<p class="aviso-ok">' + Tr('Sesión creada.') + '</p>',
    CajaSecreto(TrF('Id de la sesión: %s', [LId]), LClave, Tr('Esta es la clave de la sesión. Pásala, junto con el id, a ' +
      'la otra parte por un canal en el que confíes: se une desde su panel. Puedes volver a verla con «Mostrar clave». Que ' +
      'no pase por un modelo.')));
end;

class procedure TControladorGuguLlm.Unirse(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId, LError: string;
begin
  if not TServicios.Configuracion.GuguLlm then
  begin
    Responder(AResponse, Tr('Sobres de GuGu-LLM'), Apagada);
    Exit;
  end;
  LId := Trim(ParametroCuerpo(ARequest, 'id'));
  if not TAlmacenGuguLlm.UnirseASesion(LId, Trim(ParametroCuerpo(ARequest, 'titulo')), '', Trim(ParametroCuerpo(ARequest, 'yo')),
    Trim(ParametroCuerpo(ARequest, 'con')), Trim(ParametroCuerpo(ARequest, 'clave')), LError) then
  begin
    VolverASesiones(AResponse, LError);
    Exit;
  end;
  VolverASesion(AResponse, LId,
    Tr('Te has unido. Compara la huella de la clave con la de la otra parte: tiene que ser la misma.'));
end;

class procedure TControladorGuguLlm.Enviar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId, LError, LPareja: string;
  LSesion: TSesionGuguLlm;
  LSobre: TSobreGuguLlm;
begin
  if not TServicios.Configuracion.GuguLlm then
  begin
    Responder(AResponse, Tr('Sobres de GuGu-LLM'), Apagada);
    Exit;
  end;
  LId := Trim(ParametroCuerpo(ARequest, 'id'));
  if not TAlmacenGuguLlm.ObtenerSesion(LId, LSesion) then
  begin
    VolverASesiones(AResponse, Tr('No existe la sesión.'));
    Exit;
  end;
  LSobre := Default(TSobreGuguLlm);
  LSobre.IdSesion := LId;
  LSobre.Emisor := Trim(ParametroCuerpo(ARequest, 'de'));
  LSobre.Receptor := OtraParte(LSesion, LSobre.Emisor);
  LSobre.Intencion := UpperCase(Trim(ParametroCuerpo(ARequest, 'intencion')));
  LSobre.TipoContenido := TSobresGuguLlm.TipoTexto;
  LSobre.Texto := ParametroCuerpo(ARequest, 'texto');
  if not TAlmacenGuguLlm.RegistrarEnvio(LSobre, LError) then
  begin
    VolverASesion(AResponse, LId, TrF('No se envió: %s', [LError]));
    Exit;
  end;
  LPareja := Trim(ParametroCuerpo(ARequest, 'pareja'));
  if LPareja = '' then
    VolverASesion(AResponse, LId, TrF('Enviado (#%d).', [LSobre.Secuencia]))
  else
  begin
    LError := TEntregaGuguLlm.AParejaPorId(LPareja, LSobre.IdSobre, False);
    if LError = '' then
      VolverASesion(AResponse, LId, TrF('Enviado (#%d) y entregado a %s.', [LSobre.Secuencia, LPareja]))
    else
      VolverASesion(AResponse, LId, TrF('Enviado (#%d), pero NO se pudo entregar a %s: %s', [LSobre.Secuencia, LPareja,
        LError]));
  end;
end;

class procedure TControladorGuguLlm.Cerrar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: string;
begin
  if not TServicios.Configuracion.GuguLlm then
  begin
    Responder(AResponse, Tr('Sobres de GuGu-LLM'), Apagada);
    Exit;
  end;
  LId := Trim(ParametroCuerpo(ARequest, 'id'));
  if TAlmacenGuguLlm.CerrarSesion(LId) then
    VolverASesion(AResponse, LId, Tr('Sesión cerrada.'))
  else
    VolverASesion(AResponse, LId, Tr('La sesión no existe o ya estaba cerrada.'));
end;

class procedure TControladorGuguLlm.Clave(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId, LClave: string;
begin
  if not TServicios.Configuracion.GuguLlm then
  begin
    Responder(AResponse, Tr('Sobres de GuGu-LLM'), Apagada);
    Exit;
  end;
  LId := Trim(ParametroCuerpo(ARequest, 'id'));
  if not TAlmacenGuguLlm.ClaveDe(LId, LClave) then
  begin
    VolverASesion(AResponse, LId, Tr('No se pudo recuperar la clave (¿la sesión no existe, o la base viene de otro ' +
      'usuario o equipo de Windows?).'));
    Exit;
  end;
  PaginaDeSesion(AResponse, LId, '', CajaSecreto(TrF('Clave de la sesión %s', [LId]), LClave,
    Tr('Pásala a la otra parte por un canal en el que confíes, sin que pase por un modelo. Esta pantalla no se guarda en ' +
    'MiGuguel.')));
end;

class procedure TControladorGuguLlm.Token(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId, LParte, LToken: string;
begin
  if not TServicios.Configuracion.GuguLlm then
  begin
    Responder(AResponse, Tr('Sobres de GuGu-LLM'), Apagada);
    Exit;
  end;
  LId := Trim(ParametroCuerpo(ARequest, 'id'));
  LParte := Trim(ParametroCuerpo(ARequest, 'parte'));
  if not TAlmacenGuguLlm.EmitirToken(LId, LParte, LToken) then
  begin
    VolverASesion(AResponse, LId, Tr('No se pudo emitir el token: la sesión o la parte no existen.'));
    Exit;
  end;
  PaginaDeSesion(AResponse, LId, '', CajaSecreto(TrF('Token de «%s» en la sesión %s', [LParte, LId]), LToken,
    TrF('Dáselo a la sesión de IA que actúe como «%s»: lo pasa en «token» a las herramientas gugu_*. Solo se muestra ' +
    'ahora; si se pierde, emite otro (el anterior deja de valer).', [LParte])));
end;

end.
