// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Atencion;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// La portada de atención, para una persona: /atencion (llega enseguida y pide lo demás) y /atencion/contenido (lo que
  /// necesita una mirada en todos los repositorios; ejecuta git, por eso va aparte). POST /encargos/revisado da por visto un
  /// encargo, o todos los terminados hasta una fecha. /atencion/resumen y /atencion/numero son los trozos del inicio y del
  /// menú: van en todas las páginas, así que no ejecutan git (el resumen con git=1, sí, y como mucho cada unos minutos). Ninguna herramienta MCP lo ofrece.
  /// </summary>
  TControladorAtencion = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Contenido(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Resumen(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Numero(AResponse: TWebResponse); static;
    class procedure Revisado(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>El botón «Revisado» de un encargo, o vacío si sigue abierto o ya lo está.</summary>
    class function BotonRevisado(AId: Integer; const AFin, ARevisado: string): string; static;
  end;

implementation

uses
  System.DateUtils,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Git,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Datos.Encargos,
  MiGuguel.Datos.MisReglas,
  MiGuguel.Busqueda.Atencion,
  MiGuguel.Busqueda.ConfianzaEncargo,
  MiGuguel.Busqueda.Contraste,
  MiGuguel.Busqueda.Repos,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Aplicacion.CopiaDiaria,
{$IFNDEF SIN_GUGULLM}
  MiGuguel.Web.Controladores.Dialogos,
{$ENDIF}
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorProyecto = '<!--PROYECTO-->';

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

procedure Responder(AResponse: TWebResponse; const ACuerpo: string);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('proyecto.html').Replace(MarcadorProyecto, ACuerpo);
end;

function EnlaceRepo(const ARepo: TRepositorio): string;
begin
  Result := '<a href="/repos/detalle?id=' + IntToStr(ARepo.CarpetaId) + '" title="' + Esc(ARepo.Ruta) + '">' +
    Esc(ARepo.Nombre) + '</a>';
end;

/// <summary>Las primeras rutas, una por línea, y cuántas más hay. Con ARaiz, relativas a ella.</summary>
function Muestra(const ARutas: TArray<string>; ATotal: Integer; const ARaiz: string): string;
var
  LRuta: string;
begin
  Result := '';
  for LRuta in ARutas do
    Result := Result + IfThen(Result = '', '', '<br>') + '<code>' + Esc(IfThen((ARaiz <> '') and
      LRuta.StartsWith(IncludeTrailingPathDelimiter(ARaiz), True), Copy(LRuta, Length(IncludeTrailingPathDelimiter(ARaiz)) + 1,
      MaxInt), LRuta)) + '</code>';
  if ATotal > Length(ARutas) then
    Result := Result + '<br>' + TrF('y %d más', [ATotal - Integer(Length(ARutas))]);
end;

function Tabla(const ACabeceras: TArray<string>; const AFilas: string): string;
var
  LCabecera: string;
begin
  Result := '<div class="tabla-ancha"><table class="tabla"><thead><tr>';
  for LCabecera in ACabeceras do
    Result := Result + '<th>' + LCabecera + '</th>';
  Result := Result + '</tr></thead><tbody>' + AFilas + '</tbody></table></div>';
end;

class function TControladorAtencion.BotonRevisado(AId: Integer; const AFin, ARevisado: string): string;
begin
  if (AFin = '') or (AFin = ARevisado) then
    Exit('');
  // Va el final que se está viendo: si el agente sigue después, el encargo vuelve a salir.
  Result := '<form method="post" action="/encargos/revisado"><input type="hidden" name="id" value="' + IntToStr(AId) +
    '"><input type="hidden" name="fin" value="' + Esc(AFin) + '"><button type="submit">' + Tr('Revisado') + '</button></form>';
end;

/// <summary>«Hoy», «Ayer» o la fecha, de un «yyyy-mm-dd hh:nn:ss».</summary>
function NombreDelDia(const AFecha: string): string;
begin
  Result := Copy(AFecha, 1, 10);
  if Result = FormatDateTime('yyyy-mm-dd', Date) then
    Result := Tr('Hoy')
  else if Result = FormatDateTime('yyyy-mm-dd', IncDay(Date, -1)) then
    Result := Tr('Ayer');
end;

/// <summary>Cuántos encargos hubo hoy y por qué no salen todos; vacío si no hubo ninguno.</summary>
function NotaDeHoy(const AEncargos: TArray<TEncargoAtencion>): string;
var
  LHoy: TResumenHoy;
begin
  LHoy := TAtencion.ResumenHoy(AEncargos);
  if LHoy.Total = 0 then
    Exit('');
  Result := '<p class="meta">' + TrF('Encargos de hoy: %d. Por revisar: %d. Ya revisados: %d. Los demás no piden nada: siguen en ' +
    'marcha, solo contestaron o solo hicieron commit. Todos están en %s.', [LHoy.Total, LHoy.PorRevisar, LHoy.Revisados,
    '<a href="/mi-dia">' + Tr('Mi día') + '</a>']) + '</p>';
end;

function SeccionEncargos(const AEncargos: TArray<TEncargoAtencion>): string;
var
  LUno: TEncargoAtencion;
  LDicho: TContrasteDicho;
  LPunto: TPuntoConfianza;
  LRegla: string;
  LFilas, LMotivos, LPeticion, LHasta, LDia, LTablas: string;

  procedure CerrarDia;
  begin
    if LFilas <> '' then
      LTablas := LTablas + '<h4>' + NombreDelDia(LDia) + '</h4>' + Tabla([Tr('Hora'), Tr('Qué se pidió'), Tr('Trabajo'),
        Tr('Por qué sale'), ''], LFilas).Replace('class="tabla"', 'class="tabla encargos-atencion"');
    LFilas := '';
  end;

begin
  // El final más reciente de los que se enseñan: lo que termine después no se da por visto.
  LHasta := '';
  if Length(AEncargos) = 0 then
    Exit('');
  LFilas := '';
  LTablas := '';
  LDia := '';
  for LUno in AEncargos do
  begin
    if Copy(LUno.Encargo.Fin, 1, 10) <> LDia then
    begin
      CerrarDia;
      LDia := Copy(LUno.Encargo.Fin, 1, 10);
    end;
    LMotivos := '';
    if LUno.Encargo.Fin > LHasta then
      LHasta := LUno.Encargo.Fin;
    if LUno.Fallando <> '' then
      LMotivos := LMotivos + '<div class="error">' + TrF('Acabó fallando: %s', [Esc(LUno.Fallando)]) + '</div>';
    if LUno.EsperaRespuesta then
      LMotivos := LMotivos + '<div><strong>' + Tr('Espera tu respuesta') + '</strong></div>';
    for LRegla in LUno.Reglas do
      LMotivos := LMotivos + '<div class="aviso">' + TrF('Cumple tu regla «%s»', [Esc(LRegla)]) + '</div>';
    for LDicho in TContrasteEncargo.DeEncargo(LUno.Encargo) do
      if LDicho.Avisa then
        LMotivos := LMotivos + '<div class="aviso">' + TrF('Dijo «%s».', [Esc(TContrasteEncargo.Nombre(LDicho.Dicho.Clase))]) + ' ' +
          Esc(TContrasteEncargo.Explicar(LDicho)) + '</div>';
    for LPunto in TConfianzaEncargo.Sorpresas(LUno.Encargo) do
      if LPunto.Sentido <> spBien then
        LMotivos := LMotivos + '<div class="aviso">' + Esc(LPunto.Texto) + '</div>';
    if LUno.Encargo.TotalArchivos > 0 then
      LMotivos := LMotivos + '<div>' + TrF('Archivos cambiados sin revisar: %d', [LUno.Encargo.TotalArchivos]) + '</div>';
    LPeticion := Trim(LUno.Encargo.Peticion.Replace(#13, ' ').Replace(#10, ' '));
    if LPeticion = '' then
      LPeticion := Tr('(sin texto)')
    else if Length(LPeticion) > 160 then
      LPeticion := Copy(LPeticion, 1, 159) + '…';
    LFilas := LFilas + '<tr><td>' + Esc(Copy(LUno.Encargo.Fin, 12, 5)) + '</td><td><a href="/encargo?id=' + IntToStr(LUno.Encargo.Id) +
      '">' + Esc(LPeticion) + '</a></td><td>' + Esc(LUno.Encargo.Trabajos).Replace(#10, '<br>') + '</td><td>' + LMotivos +
      '</td><td class="acciones-encargo">' + TControladorAtencion.BotonRevisado(LUno.Encargo.Id, LUno.Encargo.Fin,
      LUno.Encargo.Revisado);
{$IFNDEF SIN_GUGULLM}
    LFilas := LFilas + TControladorDialogos.BotonFila(LUno.Encargo.Id, True, '/atencion');
{$ENDIF}
    LFilas := LFilas + '</td></tr>';
  end;
  CerrarDia;
  Result := '<h3>' + TrF('Encargos por revisar (%d)', [Length(AEncargos)]) + '</h3>' + LTablas +
    '<form method="post" action="/encargos/revisado"><input type="hidden" name="hasta" value="' + Esc(LHasta) +
    '"><button type="submit">' + Tr('Dar todos por revisados') + '</button></form>' + NotaDeHoy(AEncargos);
end;

/// <summary>Que la copia diaria falló o lleva días sin hacerse; vacío si va bien o está apagada.</summary>
function SeccionCopia: string;
begin
  Result := TCopiaDiaria.Aviso;
  if Result <> '' then
    Result := '<h3>' + Tr('Copia de tus datos') + '</h3><p class="aviso">' + Esc(Result) + ' <a href="/copias">' +
      Tr('Copias de seguridad') + '</a></p>';
end;

/// <summary>Los archivos cambiados hace poco que cumplen las reglas de la persona (/mis-reglas).</summary>
function SeccionReglas: string;
var
  LUna: TReglaIncumplida;
  LArchivo: TArchivoDeRegla;
  LFilas, LArchivos: string;
begin
  LFilas := '';
  for LUna in TAtencion.ReglasDeCodigo do
  begin
    LArchivos := '';
    for LArchivo in LUna.Muestra do
      LArchivos := LArchivos + IfThen(LArchivos = '', '', '<br>') + '<a href="/archivo/ver?id=' + IntToStr(LArchivo.Id) + '"><code>' +
        Esc(LArchivo.Ruta) + '</code></a>';
    if LUna.Total > Length(LUna.Muestra) then
      LArchivos := LArchivos + '<br>' + TrF('y %d más', [LUna.Total - Integer(Length(LUna.Muestra))]);
    // El primero es el cambiado más tarde: lo que cambie después vuelve a salir.
    LFilas := LFilas + '<tr><td><a href="/mis-reglas/editar?id=' + IntToStr(LUna.Regla.Guardada.Id) + '">' +
      Esc(LUna.Regla.Guardada.Nombre) + '</a></td><td>' + LArchivos + '</td><td><form method="post" action="/mis-reglas/visto">' +
      '<input type="hidden" name="id" value="' + IntToStr(LUna.Regla.Guardada.Id) + '"><input type="hidden" name="hasta" value="' +
      Esc(LUna.Muestra[0].Modificado) + '"><button type="submit">' + Tr('Visto') + '</button></form></td></tr>';
  end;
  if LFilas = '' then
    Exit('');
  Result := '<h3>' + Tr('Archivos que cumplen tus reglas') + '</h3>' + Tabla([Tr('Regla'), Tr('Archivos'), ''], LFilas) +
    '<p class="meta">' + TrF('Solo los cambiados en los últimos %d días. Todos, en %s.', [TAtencion.Dias,
    '<a href="/mis-reglas">' + Tr('Mis reglas') + '</a>']) + '</p>';
end;

function SeccionSinProbar: string;
var
  LUno: TTrabajoSinProbar;
  LFilas: string;
begin
  LFilas := '';
  for LUno in TAtencion.SinProbar do
    LFilas := LFilas + '<tr><td>' + Esc(LUno.Trabajo) + '</td><td>' + Esc(LUno.UltimaPrueba) + '</td><td>' +
      Muestra(LUno.Muestra, LUno.Total, '') + '</td></tr>';
  if LFilas = '' then
    Exit('');
  Result := '<h3>' + Tr('Código cambiado después de las últimas pruebas') + '</h3>' +
    Tabla([Tr('Trabajo'), Tr('Últimas pruebas que pasaron'), Tr('Archivos')], LFilas) +
    '<p class="meta">' + Tr('Cuentan las pruebas que el hook vio pasar, fueran todas o solo una parte. Las lanzadas en segundo ' +
    'plano no cuentan: no se sabe cómo acabaron.') + '</p>';
end;

function EnlacesEncargos(const AIds: TArray<Integer>): string;
const
  Maximo = 5;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to Integer(High(AIds)) do
    if I < Maximo then
      Result := Result + IfThen(I = 0, '', ', ') + '<a href="/encargo?id=' + IntToStr(AIds[I]) + '">' + IntToStr(AIds[I]) + '</a>';
  if Length(AIds) > Maximo then
    Result := Result + ' ' + TrF('y %d más', [Integer(Length(AIds)) - Maximo]);
  if Result = '' then
    Result := Tr('ninguno registrado');
end;

/// <summary>Las secciones de git. En ANotas, lo que conviene saber pero no pide nada hoy.</summary>
function SeccionRepositorios(out ANotas: string): string;
var
  LConError: TArray<TRepositorio>;
  LRepo: TRepositorio;
  LUno: TRepoAtencion;
  LCambios, LSubir, LSinRemoto, LMalos: string;
begin
  LCambios := '';
  LSubir := '';
  LSinRemoto := '';
  LMalos := '';
  for LUno in TAtencion.Repositorios(LConError) do
  begin
    if LUno.TotalArchivos > 0 then
      LCambios := LCambios + '<tr><td>' + EnlaceRepo(LUno.Repo) + '</td><td>' + Esc(LUno.DesdeCuando) + '</td><td>' +
        Muestra(LUno.Muestra, LUno.TotalArchivos, LUno.Repo.Ruta) + '</td><td>' + EnlacesEncargos(LUno.Encargos) + '</td></tr>';
    if LUno.CommitsSinSubir > 0 then
      LSubir := LSubir + '<tr><td>' + EnlaceRepo(LUno.Repo) + '</td><td>' + IntToStr(LUno.CommitsSinSubir) + '</td></tr>';
    if LUno.SinRemoto then
      LSinRemoto := LSinRemoto + IfThen(LSinRemoto = '', '', ', ') + EnlaceRepo(LUno.Repo);
  end;
  for LRepo in LConError do
    LMalos := LMalos + IfThen(LMalos = '', '', ', ') + EnlaceRepo(LRepo);

  Result := '';
  if LCambios <> '' then
    Result := Result + '<h3>' + Tr('Cambios sin commit') + '</h3>' + Tabla([Tr('Repositorio'), Tr('El más antiguo'),
      Tr('Archivos'), Tr('Últimos encargos que los tocaron')], LCambios);
  if LSubir <> '' then
    Result := Result + '<h3>' + Tr('Commits que solo están en este disco') + '</h3>' + Tabla([Tr('Repositorio'),
      Tr('Commits sin subir')], LSubir);
  ANotas := '';
  if LSinRemoto <> '' then
    ANotas := ANotas + '<p class="meta">' + TrF('Sin remoto, con todo su historial solo en este disco: %s.', [LSinRemoto]) + '</p>';
  if LMalos <> '' then
    ANotas := ANotas + '<p class="meta">' + TrF('Git no pudo leer: %s.', [LMalos]) + '</p>';
end;

function Encabezado: string;
begin
  Result := '<h2>' + Tr('Qué necesita tu atención') + '</h2>';
end;

class procedure TControladorAtencion.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  Responder(AResponse, Encabezado + '<div hx-get="/atencion/contenido" hx-trigger="load" hx-swap="innerHTML"><p class="cargando">' +
    Tr('Mirando los repositorios…') + ' <a href="/atencion/contenido">' + Tr('Abrir sin esperar aquí') + '</a></p></div>');
end;

class procedure TControladorAtencion.Contenido(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LCuerpo, LNotas: string;
  LEncargos: TArray<TEncargoAtencion>;
begin
  LNotas := '';
  LEncargos := TAtencion.Encargos;
  LCuerpo := SeccionCopia + SeccionEncargos(LEncargos) + SeccionReglas + SeccionSinProbar;
  if TGit.Disponible then
    LCuerpo := LCuerpo + SeccionRepositorios(LNotas)
  else
    LNotas := '<p class="aviso">' + Tr('No se encuentra git.exe. Instálalo y ponlo en el PATH.') + '</p>';
  if LCuerpo = '' then
    LCuerpo := '<p>' + Tr('Nada que atender.') + '</p>';
  // Con encargos en la lista, va debajo de ella.
  if Length(LEncargos) = 0 then
    LNotas := LNotas + NotaDeHoy(LEncargos);
  if (TAplicacion.Configuracion <> nil) and (TAplicacion.Configuracion.EncargosTrabajos = '') then
    LNotas := LNotas + '<p class="meta">' + TrF('La captura de encargos está apagada (%s): aquí solo sale lo que se ve en git.',
      ['<code>EncargosTrabajos</code>']) + '</p>'
  else
    LNotas := LNotas + '<p class="meta">' + TrF('Los encargos salen durante %d días. Los demás están en %s.', [TAtencion.Dias,
      '<a href="/encargos">' + Tr('Encargos a los agentes') + '</a>']) + '</p>';
  LCuerpo := LCuerpo + LNotas;
  if ARequest.GetFieldByName('HX-Request') = '' then
    Responder(AResponse, Encabezado + LCuerpo)
  else
  begin
    AResponse.StatusCode := 200;
    AResponse.ContentType := TipoHtml;
    AResponse.Content := LCuerpo;
  end;
end;

procedure ResponderTrozo(AResponse: TWebResponse; const AHtml: string);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.SetCustomHeader('Cache-Control', 'no-store');
  AResponse.Content := AHtml;
end;

/// <summary>Un número con su texto, o vacío si es cero: el inicio solo enseña lo que pide algo.</summary>
function Dato(ACuantos: Integer; const ATexto, AClase: string): string;
begin
  if ACuantos = 0 then
    Exit('');
  Result := '<li><a href="/atencion"' + IfThen(AClase = '', '', ' class="' + AClase + '"') + '><strong>' + IntToStr(ACuantos) +
    '</strong> ' + ATexto + '</a></li>';
end;

function Datos(const ALista, ASinNada: string): string;
begin
  if ALista = '' then
    Result := '<p class="meta">' + ASinNada + '</p>'
  else
    Result := '<ul class="estadisticas">' + ALista + '</ul>';
end;

class procedure TControladorAtencion.Resumen(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LUno: TEncargoAtencion;
  LEncargos: TArray<TEncargoAtencion>;
  LFallan, LEsperan: Integer;
  LGit: TResumenGit;
  LTrozo, LCopia: string;
begin
  if ParametroConsulta(ARequest, 'git') = '1' then
  begin
    if not TGit.Disponible then
    begin
      ResponderTrozo(AResponse, '<p class="meta">' + Tr('No se encuentra git.exe. Instálalo y ponlo en el PATH.') + '</p>');
      Exit;
    end;
    LGit := TAtencion.ResumenGit;
    ResponderTrozo(AResponse, Datos(Dato(LGit.ConCambios, Tr('repositorios con cambios sin commit'), '') +
      Dato(LGit.SinSubir, Tr('repositorios con commits sin subir'), ''), Tr('Ningún repositorio con cambios pendientes.')));
    Exit;
  end;
  LFallan := 0;
  LEsperan := 0;
  LEncargos := TAtencion.Encargos;
  for LUno in LEncargos do
  begin
    if LUno.Fallando <> '' then
      Inc(LFallan);
    if LUno.EsperaRespuesta then
      Inc(LEsperan);
  end;
  LTrozo := Datos(Dato(LFallan, Tr('acabaron fallando'), 'error') + Dato(LEsperan, Tr('esperan tu respuesta'), '') +
    Dato(Integer(Length(LEncargos)), Tr('encargos por revisar'), '') +
    Dato(Integer(Length(TAtencion.ReglasDeCodigo)), Tr('reglas tuyas que se cumplen en el código'), '') +
    Dato(Integer(Length(TAtencion.SinProbar)), Tr('trabajos con código sin probar'), ''), Tr('Ningún encargo por revisar.'));
  LCopia := TCopiaDiaria.Aviso;
  if LCopia <> '' then
    LTrozo := '<p class="aviso">' + Esc(LCopia) + ' <a href="/copias">' + Tr('Copias de seguridad') + '</a></p>' + LTrozo;
  ResponderTrozo(AResponse, '<h2><a href="/atencion">' + Tr('Qué necesita tu atención') + '</a></h2>' + LTrozo +
    '<div hx-get="/atencion/resumen?git=1" hx-trigger="load"><p class="meta">' + Tr('Mirando los repositorios…') + '</p></div>');
end;

class procedure TControladorAtencion.Numero(AResponse: TWebResponse);
var
  LCuantos: Integer;
begin
  LCuantos := Integer(Length(TAtencion.Encargos));
  // Nunca vacío: Indy pone su propia página en una respuesta sin cuerpo.
  if LCuantos = 0 then
    ResponderTrozo(AResponse, '<span hidden></span>')
  else
    ResponderTrozo(AResponse, '<span class="insignia" title="' + Esc(Tr('Encargos por revisar')) + '">' + IntToStr(LCuantos) +
      '</span>');
end;

class procedure TControladorAtencion.Revisado(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LHasta: string;
begin
  LHasta := Trim(ParametroCuerpo(ARequest, 'hasta'));
  if LHasta <> '' then
    TEncargos.RevisarHasta(LHasta)
  else
    TEncargos.Revisar(StrToIntDef(ParametroCuerpo(ARequest, 'id'), 0), Trim(ParametroCuerpo(ARequest, 'fin')));
  AResponse.StatusCode := 303;
  AResponse.SetCustomHeader('Location', '/atencion');
end;

end.
