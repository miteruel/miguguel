// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Copias;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Página /copias y sus acciones: crear, descargar y eliminar copias de seguridad de la base de datos.
  /// Solo atiende a Host y Origin locales. Los nombres de copia llegan del cliente y se validan y buscan en el
  /// listado de la carpeta (TGestorCopias); nunca se usan como ruta.
  /// </summary>
  TControladorCopias = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Crear(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Eliminar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Descargar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Compactar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Hace ahora la copia diaria.</summary>
    class procedure Diaria(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Qué trae una copia diaria frente a lo que hay ahora, y el formulario para recuperarla.</summary>
    class procedure DiariaVer(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Recupera una copia diaria en una base nueva de datos\bases\. No toca la que está en uso ni la cambia.</summary>
    class procedure DiariaRecuperar(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Datos.CopiaDatos,
  MiGuguel.Datos.Copias,
  MiGuguel.Datos.Esquema,
  MiGuguel.Datos.Mantenimiento,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Aplicacion.Bases,
  MiGuguel.Aplicacion.CopiaDiaria,
  MiGuguel.Nucleo.Formato,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Mcp,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorCopias = '<!--COPIAS-->';
  RutaPagina = '/copias';

function Escapar(const ATexto: string): string;
begin
  Result := TBuscador.EscaparHtml(ATexto);
end;

/// <summary>True si la petición viene de esta máquina (Host y Origin locales, como en /mcp).</summary>
function PeticionLocal(ARequest: TWebRequest): Boolean;
begin
  Result := TServidorMcp.HostLocal(ARequest.GetFieldByName('Host')) and
    TServidorMcp.HostLocal(ARequest.GetFieldByName('Origin'));
end;

procedure ResponderTexto(AResponse: TWebResponse; ACodigo: Integer; const ATexto: string);
begin
  AResponse.StatusCode := ACodigo;
  AResponse.ContentType := 'text/plain; charset=utf-8';
  AResponse.Content := ATexto;
end;

procedure RedirigirPagina(AResponse: TWebResponse; const ACodigoAviso: string);
begin
  // Patrón «Post/Redirect/Get»: tras una acción, el navegador carga la página con un aviso fijo.
  AResponse.StatusCode := 303;
  AResponse.ContentType := 'text/plain; charset=utf-8';
  AResponse.SetCustomHeader('Location', RutaPagina + '?aviso=' + ACodigoAviso);
  AResponse.Content := '';
end;

/// <summary>Texto fijo para cada código de aviso de la query (nunca se muestra texto libre del cliente).</summary>
function TextoAviso(const ACodigo: string): string;
begin
  if ACodigo = 'creada' then
    Result := Tr('Copia creada y comprobada.')
  else if ACodigo = 'diaria' then
    Result := Tr('Copia de tus datos hecha y comprobada.')
  else if ACodigo = 'eliminada' then
    Result := Tr('Copia eliminada.')
  else if ACodigo = 'espacio' then
    Result := Tr('No hay espacio libre suficiente en el disco para una copia nueva.')
  else if ACodigo = 'comprobacion' then
    Result := Tr('La copia no superó la comprobación de integridad y se ha borrado.')
  else if ACodigo = 'error' then
    Result := Tr('No se pudo completar la operación. Revisa que la copia exista y no esté en uso.')
  else if ACodigo = 'compactada' then
    Result := Tr('Base compactada: se han devuelto al sistema las páginas libres.')
  else if ACodigo = 'activos' then
    Result := Tr('No se puede compactar mientras haya indexaciones o vaciados en curso.')
  else
    Result := '';
end;

function TarjetaDatos(const ARuta: string; ATamano: Int64): string;
begin
  Result := '<dl class="datos copias-datos">' +
    '<div class="dato"><dt>' + Tr('Base de datos actual') + '</dt><dd>' + Escapar(ARuta) + '</dd></div>' +
    '<div class="dato"><dt>' + Tr('Tamaño (fichero y WAL)') + '</dt><dd>' + Escapar(TFormato.Tamano(ATamano)) +
    '</dd></div>' +
    '<div class="dato"><dt>' + Tr('Carpeta de copias') + '</dt><dd>' +
    Escapar(TGestorCopias.CarpetaCopias(ARuta)) + '</dd></div>' +
    '</dl>';
end;

/// <summary>El apartado de la copia diaria: cómo está, el botón para hacerla ahora y las que hay.</summary>
function SeccionDiaria: string;
var
  LCopia: TCopiaDatos;
  LFilas, LCarpeta, LFallo: string;
begin
  LCarpeta := TCopiaDiaria.Carpeta;
  Result := '<h2>' + Tr('Copia diaria de tus datos') + '</h2><p class="resumen">' + Tr('Un zip pequeño con lo que no se puede ' +
    'rehacer: encargos, diálogos archivados, bitácora, decisiones, notas, recetas y sus informes, mensajes, hallazgos ' +
    'marcados y la lista de trabajos. No lleva el índice, que se rehace reindexando.') + '</p>';
  if LCarpeta = '' then
    Exit(Result + '<p class="aviso">' + TrF('Está apagada. Para encenderla, escribe una carpeta en %s, en %s, y reinicia MiGuguel.',
      ['<code>CopiaDiariaCarpeta</code>', '<a href="/estado">' + Tr('Estado') + '</a>']) + '</p>');

  LFallo := TCopiaDiaria.Aviso;
  if LFallo <> '' then
    Result := Result + '<p class="aviso">' + Escapar(LFallo) + '</p>';
  if TCopiaDeDatos.MismoDisco(LCarpeta, TAplicacion.RutaBaseDatos) then
    Result := Result + '<p class="aviso">' + TrF('%s está en el mismo disco físico que la base. Sirve si borras algo o se daña la ' +
      'base, pero no si falla el disco.', ['<code>' + Escapar(LCarpeta) + '</code>']) + '</p>';
  Result := Result + '<form method="post" action="/copias/diaria"><button type="submit">' + Tr('Hacerla ahora') +
    '</button></form><p class="meta">' + TrF('Se hace sola una vez al día en %s, con MiGuguel en marcha. Se conservan los ' +
    'últimos %d días y una de cada mes, hasta %d. No va cifrada y lleva tus conversaciones con los agentes: no la pongas en ' +
    'una carpeta compartida.', ['<code>' + Escapar(LCarpeta) + '</code>', TAplicacion.Configuracion.CopiaDiariaDias,
    TCopiaDeDatos.MesesConservados]) + '</p>';
  LFilas := '';
  for LCopia in TCopiaDiaria.Listar do
    LFilas := LFilas + '<tr><td data-etiqueta="' + Tr('Fecha') + '">' + FormatDateTime('dd/mm/yyyy hh:nn', LCopia.Fecha) +
      '</td><td data-etiqueta="' + Tr('Nombre') + '">' + Escapar(LCopia.Nombre) + '</td><td data-etiqueta="' + Tr('Tamaño') +
      '">' + Escapar(TFormato.Tamano(LCopia.Tamano)) + '</td><td><a href="/copias/diaria/ver?nombre=' + LCopia.Nombre + '">' +
      Tr('Ver qué trae y recuperarla') + '</a></td></tr>';
  if LFilas = '' then
    Result := Result + '<p class="resumen">' + Tr('Todavía no hay ninguna de esta base.') + '</p>'
  else
    Result := Result + '<table class="tabla copias-tabla"><thead><tr><th>' + Tr('Fecha') + '</th><th>' + Tr('Nombre') +
      '</th><th>' + Tr('Tamaño') + '</th><th></th></tr></thead><tbody>' + LFilas + '</tbody></table>';
end;

function TablaCopias(const ACopias: TArray<TCopiaBD>): string;
var
  LCopia: TCopiaBD;
  LNombre: string;
begin
  if Length(ACopias) = 0 then
    Exit('<p class="resumen">' + Tr('Todavía no hay copias de seguridad.') + '</p>');

  Result := '<table class="tabla copias-tabla"><thead><tr><th>' + Tr('Nombre') + '</th><th>' + Tr('Fecha') + '</th><th>' +
    Tr('Tamaño') + '</th><th>' + Tr('Acciones') + '</th></tr></thead><tbody>';
  for LCopia in ACopias do
  begin
    LNombre := Escapar(LCopia.Nombre);
    // La pregunta va dentro de confirm('...') en un atributo: su traducción no puede llevar comillas.
    Result := Result +
      '<tr><td data-etiqueta="' + Tr('Nombre') + '">' + LNombre + '</td>' +
      '<td data-etiqueta="' + Tr('Fecha') + '">' + FormatDateTime('dd/mm/yyyy hh:nn:ss', LCopia.Fecha) + '</td>' +
      '<td data-etiqueta="' + Tr('Tamaño') + '">' + Escapar(TFormato.Tamano(LCopia.Tamano)) + '</td>' +
      '<td class="botones" data-etiqueta="' + Tr('Acciones') + '">' +
      '<a class="copias-descargar" href="/copias/descargar?nombre=' + LNombre + '">' + Tr('Descargar') + '</a> ' +
      '<form method="post" action="/copias/eliminar" class="copias-eliminar" ' +
      'onsubmit="return confirm(''' + TrF('¿Eliminar la copia %s?', [LNombre]) + ''');">' +
      '<input type="hidden" name="nombre" value="' + LNombre + '">' +
      '<button type="submit" class="peligro">' + Tr('Eliminar') + '</button></form>' +
      '</td></tr>';
  end;
  Result := Result + '</tbody></table>';
end;

class procedure TControladorCopias.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LRuta: string;
  LCopias: TArray<TCopiaBD>;
  LAviso: string;
  LCuerpo: string;
begin
  if not PeticionLocal(ARequest) then
  begin
    ResponderTexto(AResponse, 403, Tr('Origen no permitido.'));
    Exit;
  end;

  LRuta := TAplicacion.RutaBaseDatos;
  LCopias := TGestorCopias.Listar(LRuta);
  LAviso := TextoAviso(Trim(ParametroConsulta(ARequest, 'aviso')));

  LCuerpo := '<section class="copias">';
  if LAviso <> '' then
    LCuerpo := LCuerpo + '<p class="aviso copias-aviso">' + Escapar(LAviso) + '</p>';
  LCuerpo := LCuerpo + SeccionDiaria + '<h2>' + Tr('Copia completa') + '</h2>' + TarjetaDatos(LRuta, TGestorCopias.TamanoBaseDatos(LRuta)) +
    '<div class="copias-crear">' +
    '<form method="post" action="/copias"><button type="submit">' + Tr('Crear copia ahora') + '</button></form>' +
    '<p class="resumen">' + Tr('La copia bloquea la base de datos mientras se hace. Con índices grandes puede tardar ' +
    'varios segundos o minutos: la interfaz no responde a otras búsquedas hasta que termina.') + '</p>' +
    '</div>' +
    '<div class="copias-crear">' +
    '<form method="post" action="/copias/compactar"><button type="submit">' + Tr('Compactar base') + '</button></form>' +
    '<p class="resumen">' + TrF('Espacio recuperable: %s. Las páginas libres aparecen al borrar trabajos. Compactar ' +
    'bloquea la base mientras dura y no se puede hacer con indexaciones en curso.',
    [Escapar(TFormato.Tamano(TMantenimientoBase.EspacioRecuperable))]) + '</p>' +
    '</div>' +
    '<h2>' + Tr('Copias guardadas') + '</h2>' +
    '<p class="resumen">' + Tr('De la más reciente a la más antigua.') + '</p>' +
    TablaCopias(LCopias) +
    '<section class="copias-restaurar"><h2>' + Tr('Restaurar una copia (a mano)') + '</h2>' +
    '<p>' + Tr('MiGuguel no restaura copias automáticamente. Para volver a una copia:') + '</p>' +
    '<ol>' +
    '<li>' + Tr('Para MiGuguel (cierra el servidor desde su icono de la bandeja).') + '</li>' +
    '<li>' + TrF('Copia el archivo de la copia elegida sobre %s, sustituyendo el actual.',
    ['<code>' + Escapar(LRuta) + '</code>']) + '</li>' +
    '<li>' + TrF('Borra los archivos %s y %s si existen. Si quedan, pueden mezclar cambios de la base anterior.',
    ['<code>' + Escapar(LRuta) + '-wal</code>', '<code>' + Escapar(LRuta) + '-shm</code>']) + '</li>' +
    '<li>' + Tr('Vuelve a arrancar MiGuguel.') + '</li>' +
    '</ol>' +
    '</section>' +
    '</section>';

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('copias.html').Replace(MarcadorCopias, LCuerpo);
end;

class procedure TControladorCopias.Crear(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  if not PeticionLocal(ARequest) then
  begin
    ResponderTexto(AResponse, 403, Tr('Origen no permitido.'));
    Exit;
  end;
  try
    TGestorCopias.Crear(TAplicacion.RutaBaseDatos);
    RedirigirPagina(AResponse, 'creada');
  except
    on ECopiaEspacio do
      RedirigirPagina(AResponse, 'espacio');
    on ECopiaError do
      RedirigirPagina(AResponse, 'comprobacion');
  end;
end;

class procedure TControladorCopias.Eliminar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LNombre: string;
  LRuta: string;
begin
  if not PeticionLocal(ARequest) then
  begin
    ResponderTexto(AResponse, 403, Tr('Origen no permitido.'));
    Exit;
  end;

  LNombre := ParametroCuerpo(ARequest, 'nombre'); // Sin Trim: un espacio sobrante es un nombre no válido.
  if not TGestorCopias.NombreCopiaValido(LNombre) then
  begin
    ResponderTexto(AResponse, 400, Tr('Nombre de copia no válido.'));
    Exit;
  end;
  if not TGestorCopias.RutaDeCopia(TAplicacion.RutaBaseDatos, LNombre, LRuta) then
  begin
    ResponderTexto(AResponse, 404, Tr('No existe esa copia de seguridad.'));
    Exit;
  end;
  try
    TGestorCopias.Eliminar(TAplicacion.RutaBaseDatos, LNombre);
    RedirigirPagina(AResponse, 'eliminada');
  except
    on ECopiaError do
      RedirigirPagina(AResponse, 'error');
  end;
end;

class procedure TControladorCopias.Descargar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LNombre: string;
  LRuta: string;
  LFlujo: TFileStream;
begin
  if not PeticionLocal(ARequest) then
  begin
    ResponderTexto(AResponse, 403, Tr('Origen no permitido.'));
    Exit;
  end;

  LNombre := ParametroConsulta(ARequest, 'nombre'); // Sin Trim: el nombre se valida tal cual llega.
  if not TGestorCopias.NombreCopiaValido(LNombre) then
  begin
    ResponderTexto(AResponse, 400, Tr('Nombre de copia no válido.'));
    Exit;
  end;
  if not TGestorCopias.RutaDeCopia(TAplicacion.RutaBaseDatos, LNombre, LRuta) then
  begin
    ResponderTexto(AResponse, 404, Tr('No existe esa copia de seguridad.'));
    Exit;
  end;

  // El flujo lo libera el enrutador (FreeContentStream). Si el archivo desaparece antes de abrirlo, 404.
  try
    LFlujo := TFileStream.Create(LRuta, fmOpenRead or fmShareDenyNone);
  except
    on EFOpenError do
    begin
      ResponderTexto(AResponse, 404, Tr('No existe esa copia de seguridad.'));
      Exit;
    end;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := 'application/octet-stream';
  AResponse.SetCustomHeader('Content-Disposition', 'attachment; filename="' + LNombre + '"');
  AResponse.ContentStream := LFlujo;
  AResponse.FreeContentStream := True;
end;

procedure ResponderPagina(AResponse: TWebResponse; const ACuerpo: string);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('copias.html').Replace(MarcadorCopias, '<section class="copias">' + ACuerpo +
    '<p><a href="' + RutaPagina + '">' + Tr('Volver a las copias') + '</a></p></section>');
end;

procedure ResponderAviso(AResponse: TWebResponse; const ATexto: string);
begin
  ResponderPagina(AResponse, '<p class="aviso">' + Escapar(ATexto) + '</p>');
end;

/// <summary>La copia diaria de la lista con ese nombre. Si no está, ya ha respondido 404.</summary>
function CopiaPedida(AResponse: TWebResponse; const ANombre: string; out ACopia: TCopiaDatos): Boolean;
begin
  Result := TCopiaDeDatos.Buscar(TCopiaDiaria.Carpeta, TCopiaDeDatos.NombreBase(TAplicacion.RutaBaseDatos), ANombre, ACopia);
  if not Result then
    ResponderTexto(AResponse, 404, Tr('No existe esa copia de seguridad.'));
end;

/// <summary>Cómo llamar a lo que guarda una tabla, para las que dicen algo a la persona; vacío para las demás.</summary>
function NombreDeTabla(const ATabla: string): string;
begin
  case IndexText(ATabla, ['trabajos', 'encargos', 'acciones_agente', 'decisiones', 'notas', 'recetas', 'recetas_informes',
    'gugu_capturados', 'buzon', 'hallazgos']) of
    0: Result := Tr('Trabajos');
    1: Result := Tr('Encargos a los agentes');
    2: Result := Tr('Acciones de la bitácora');
    3: Result := Tr('Decisiones');
    4: Result := Tr('Notas');
    5: Result := Tr('Recetas');
    6: Result := Tr('Informes de recetas');
    7: Result := Tr('Diálogos archivados');
    8: Result := Tr('Mensajes del buzón');
    9: Result := Tr('Hallazgos');
  else
    Result := '';
  end;
end;

class procedure TControladorCopias.Diaria(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  if not PeticionLocal(ARequest) then
  begin
    ResponderTexto(AResponse, 403, Tr('Origen no permitido.'));
    Exit;
  end;
  if TCopiaDiaria.Carpeta = '' then
  begin
    RedirigirPagina(AResponse, '');
    Exit;
  end;
  try
    TCopiaDiaria.Hacer;
    RedirigirPagina(AResponse, 'diaria');
  except
    // El motivo queda en TCopiaDiaria.UltimoError y la página lo enseña.
    on E: Exception do
      RedirigirPagina(AResponse, '');
  end;
end;

class procedure TControladorCopias.DiariaVer(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LCopia: TCopiaDatos;
  LUna, LAhora: TFilasTabla;
  LActual: TArray<TFilasTabla>;
  LEsquema: Integer;
  LFilas, LNombre, LCuantas, LCuerpo: string;
begin
  if not PeticionLocal(ARequest) then
  begin
    ResponderTexto(AResponse, 403, Tr('Origen no permitido.'));
    Exit;
  end;
  if not CopiaPedida(AResponse, ParametroConsulta(ARequest, 'nombre'), LCopia) then
    Exit;
  LActual := TCopiaDeDatos.ContenidoActual;
  LFilas := '';
  try
    for LUna in TCopiaDeDatos.Contenido(LCopia.Ruta, LEsquema) do
    begin
      LNombre := NombreDeTabla(LUna.Tabla);
      if LNombre = '' then
        Continue;
      LCuantas := '';
      for LAhora in LActual do
        if LAhora.Tabla = LUna.Tabla then
          LCuantas := IntToStr(LAhora.Filas);
      LFilas := LFilas + '<tr><td>' + LNombre + '</td><td>' + IntToStr(LUna.Filas) + '</td><td>' + LCuantas + '</td></tr>';
    end;
  except
    on E: Exception do
    begin
      ResponderAviso(AResponse, TrF('No se puede leer esta copia: %s', [E.Message]));
      Exit;
    end;
  end;
  LCuerpo := '<h2>' + TrF('Copia del %s', [FormatDateTime('dd/mm/yyyy hh:nn', LCopia.Fecha)]) + '</h2>' +
    '<table class="tabla"><thead><tr><th></th><th>' + Tr('En la copia') + '</th><th>' + Tr('Ahora') + '</th></tr></thead><tbody>' +
    LFilas + '</tbody></table>';
  if LEsquema > VersionEsquemaActual then
    LCuerpo := LCuerpo + '<p class="aviso">' + Tr('La hizo un MiGuguel más nuevo que este: actualízalo antes de recuperarla.') + '</p>'
  else
    LCuerpo := LCuerpo + '<h2>' + Tr('Recuperarla') + '</h2><p>' + Tr('Se crea una base nueva con estos datos. La que usas ahora ' +
      'no se toca: después eliges en Estado con cuál trabajar.') + '</p>' +
      '<form method="post" action="/copias/diaria/recuperar"><input type="hidden" name="nombre" value="' + Escapar(LCopia.Nombre) +
      '"><label>' + Tr('Nombre de la base nueva') + ' <input name="base" required maxlength="40" pattern="[A-Za-z0-9_\-]+" value="recuperada-' +
      FormatDateTime('yyyymmdd', LCopia.Fecha) + '"></label> <button type="submit">' + Tr('Recuperar en una base nueva') +
      '</button></form>';
  ResponderPagina(AResponse, LCuerpo);
end;

class procedure TControladorCopias.DiariaRecuperar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LCopia: TCopiaDatos;
  LBase: string;
begin
  if not PeticionLocal(ARequest) then
  begin
    ResponderTexto(AResponse, 403, Tr('Origen no permitido.'));
    Exit;
  end;
  if not CopiaPedida(AResponse, ParametroCuerpo(ARequest, 'nombre'), LCopia) then
    Exit;
  LBase := Trim(ParametroCuerpo(ARequest, 'base'));
  if not TBases.NombreValido(LBase) then
  begin
    ResponderAviso(AResponse, Tr('El nombre de la base solo puede llevar letras, números, guiones y guiones bajos.'));
    Exit;
  end;
  try
    TCopiaDeDatos.Recuperar(LCopia.Ruta, TPath.Combine(TBases.RutaBasesDir, LBase + '.db'));
  except
    on E: Exception do
    begin
      ResponderAviso(AResponse, TrF('No se ha recuperado nada: %s', [E.Message]));
      Exit;
    end;
  end;
  ResponderPagina(AResponse, '<p class="aviso">' + TrF('Recuperada en la base %s. Sigues usando la de antes.',
    ['<strong>' + Escapar(LBase) + '</strong>']) + '</p><p>' + TrF('Para usarla: en %s, «Cambiar a», elígela; después reindexa ' +
    'tus trabajos en %s, porque el índice está vacío.', ['<a href="/estado">' + Tr('Estado') + '</a>', '<a href="/trabajos">' +
    Tr('Trabajos') + '</a>']) + '</p>');
end;

class procedure TControladorCopias.Compactar(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  if not PeticionLocal(ARequest) then
  begin
    ResponderTexto(AResponse, 403, Tr('Origen no permitido.'));
    Exit;
  end;
  // VACUUM no debe correr con trabajos de indexación o vaciados activos (ver MiGuguel.Datos.Mantenimiento).
  if TBases.HayTrabajosActivos then
  begin
    RedirigirPagina(AResponse, 'activos');
    Exit;
  end;
  TMantenimientoBase.Compactar;
  RedirigirPagina(AResponse, 'compactada');
end;

end.
