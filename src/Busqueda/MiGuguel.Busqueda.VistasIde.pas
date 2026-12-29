// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.VistasIde;

interface

uses
  MiGuguel.Datos.Bitacora,
  MiGuguel.Datos.Encargos;

type
  /// <summary>
  /// Las demás vistas de la ventana de la extensión de Delphi (carpeta ide\): usos, búsqueda, cambios, el día y quién ha tocado
  /// el archivo abierto. En JSON, como TFichasIde y con su misma regla: la ruta del cliente solo se compara con el índice, y lo que
  /// lleva encargos no sale por MCP.
  /// </summary>
  TVistasIde = class sealed
  public const
    /// <summary>Archivos que se dan de cada lista.</summary>
    MaxArchivos = 30;
    MaxCambios = 500;
    MaxEncargos = 40;
    /// <summary>Un cambio de un agente más antiguo ya no se avisa.</summary>
    HorasToque = 12;
  public
    /// <summary>
    /// Dónde se usa el nombre: primero en el trabajo de ARuta y después en los demás. Si allí ya sale en más de MaxArchivos, no se
    /// mira en los demás: con un nombre como Create tarda segundos y no se vería. False si no es un nombre.
    /// </summary>
    class function Usos(const ANombre, ARuta: string; out AJson: string): Boolean; static;
    /// <summary>La misma búsqueda que la página principal.</summary>
    class function Buscar(const ATexto: string): string; static;
    /// <summary>Lo guardado en el disco frente al último commit. False si el archivo no está en ningún trabajo.</summary>
    class function Cambios(const ARuta: string; out AJson: string): Boolean; static;
    /// <summary>Lo que pide atención y los encargos de hoy. Solo la base: git, con varios repositorios, tarda segundos.</summary>
    class function Hoy: string; static;
    /// <summary>{"toque": null} o el último cambio de un agente en ese archivo: clave, texto y url.</summary>
    class function Toque(const ARuta: string): string; static;
    /// <summary>
    /// Qué decir a partir de lo ya leído (para las pruebas). Manda la edición que vio el hook; el encargo terminado, solo si la
    /// edición es anterior a él: también cuenta lo que se cambió con un comando.
    /// </summary>
    class function Redactar(AHayEdicion: Boolean; const AEdicion: TAccionAgente; const ADeEdicion: TEncargo;
      const AToques: TArray<TToqueArchivo>; const ADesde: string; out AClave, ATexto, AUrl: string): Boolean; static;
  end;

implementation

uses
  System.DateUtils,
  System.JSON,
  System.NetEncoding,
  System.RegularExpressions,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Busqueda.Atencion,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.CambiosEncargo,
  MiGuguel.Busqueda.Consulta,
  MiGuguel.Busqueda.FichaIde,
  MiGuguel.Busqueda.Jornada,
  MiGuguel.Busqueda.Lectura;

const
  FormatoFecha = 'yyyy-mm-dd hh:nn:ss';

function PaginaDeBusqueda(const ATexto, AModo: string): string;
begin
  Result := '/buscar?q=' + TNetEncoding.URL.Encode(ATexto) + IfThen(AModo = '', '', '&modo=' + AModo);
end;

function UrlLinea(AArchivoId, ALinea: Integer): string;
begin
  Result := '/archivo/ver?id=' + IntToStr(AArchivoId) + IfThen(ALinea > 0, '&linea=' + IntToStr(ALinea) + '#L' + IntToStr(ALinea), '');
end;

procedure PonerArchivo(ASalida: TArmadorFicha; const AArchivo: TArchivoEncontrado);
var
  LLinea: TLineaEncontrada;
begin
  ASalida.Grupo(AArchivo.Nombre + ' (' + IntToStr(AArchivo.TotalLineas) + ') · ' +
    ExtractFileName(ExcludeTrailingPathDelimiter(AArchivo.Raiz)));
  for LLinea in AArchivo.Lineas do
    ASalida.Poner(IntToStr(LLinea.Numero) + ' · ' + Trim(LLinea.Texto), UrlLinea(AArchivo.Id, LLinea.Numero), AArchivo.Ruta, LLinea.Numero);
  if Length(AArchivo.Lineas) = 0 then
    // Coincide por el nombre, o sus líneas ya no están.
    ASalida.Poner(AArchivo.Ruta, UrlLinea(AArchivo.Id, 0), AArchivo.Ruta)
  else if AArchivo.TotalLineas > Integer(Length(AArchivo.Lineas)) then
    ASalida.Poner(TrF('… y %d líneas más', [AArchivo.TotalLineas - Integer(Length(AArchivo.Lineas))]), UrlLinea(AArchivo.Id, 0));
end;

procedure PonerResto(ASalida: TArmadorFicha; AFaltan: Integer; const AUrl: string);
begin
  if AFaltan <= 0 then
    Exit;
  ASalida.Grupo(TrF('Hay %d archivos más', [AFaltan]));
  ASalida.Poner(Tr('Verlos todos en MiGuguel'), AUrl);
end;

class function TVistasIde.Usos(const ANombre, ARuta: string; out AJson: string): Boolean;
var
  LNombre, LTrabajo, LRaiz, LSubtitulo, LUrl: string;
  LArchivo: TArchivoIndexado;
  LTrabajoId, LSuyos, LTodos: Integer;
  LConsulta: TConsulta;
  LUno: TArchivoEncontrado;
  LDeAqui, LDeFuera: TArray<TArchivoEncontrado>;
  LSalida: TArmadorFicha;
begin
  AJson := '';
  LNombre := Trim(ANombre);
  Result := (Length(LNombre) <= 200) and TRegEx.IsMatch(LNombre, '^[\p{L}_][\w]*(\.[\p{L}_][\w]*)*$');
  if not Result then
    Exit;
  LSuyos := 0;
  LRaiz := '';
  LDeAqui := nil;
  LDeFuera := nil;
  if TFichasIde.Localizar(ARuta, LArchivo, LTrabajoId, LTrabajo) then
  begin
    LConsulta := TParserConsulta.Analizar('');
    LConsulta.Raiz := LTrabajo;
    LDeAqui := TBuscador.PrimerosUsos(LNombre, LConsulta, MaxArchivos, LSuyos);
    if Length(LDeAqui) > 0 then
      LRaiz := LDeAqui[0].Raiz;
  end;
  LTodos := 0;
  if LSuyos <= MaxArchivos then
  begin
    // De todos los trabajos salen otra vez los de aquí: se saltan.
    LConsulta := TParserConsulta.Analizar('');
    for LUno in TBuscador.PrimerosUsos(LNombre, LConsulta, LSuyos + MaxArchivos, LTodos) do
      if (LRaiz = '') or not SameText(LUno.Raiz, LRaiz) then
        LDeFuera := LDeFuera + [LUno];
  end;
  // Un trabajo oculto no sale en la búsqueda de todos.
  if LTodos < LSuyos then
    LTodos := LSuyos;
  if LTodos = 0 then
    LSubtitulo := Tr('No se usa en ningún trabajo, o aún no está indexado.')
  else if LTrabajo = '' then
    LSubtitulo := TrF('Archivos: %d', [LTodos])
  else if LSuyos > MaxArchivos then
    LSubtitulo := TrF('Archivos: %d en %s. Es muy común: no se ha mirado en los demás trabajos.', [LSuyos, LTrabajo])
  else
    LSubtitulo := TrF('Archivos: %d en %s y %d en otros trabajos', [LSuyos, LTrabajo, LTodos - LSuyos]);
  LUrl := PaginaDeBusqueda(LNombre, 'usos');
  LSalida := TArmadorFicha.Create(TrF('Usos de %s', [LNombre]), LSubtitulo, LUrl);
  try
    for LUno in LDeAqui do
      PonerArchivo(LSalida, LUno);
    for LUno in LDeFuera do
      PonerArchivo(LSalida, LUno);
    PonerResto(LSalida, LTodos - Integer(Length(LDeAqui)) - Integer(Length(LDeFuera)), LUrl);
    AJson := LSalida.Json;
  finally
    LSalida.Free;
  end;
end;

class function TVistasIde.Buscar(const ATexto: string): string;
var
  LConsulta: TConsulta;
  LTexto, LUrl: string;
  LTotal: Integer;
  LIds: TArray<Integer>;
  LEncontrados: TArray<TArchivoEncontrado>;
  LUno: TArchivoEncontrado;
  LSimbolos: TArray<TSimboloEncontrado>;
  LSimbolo: TSimboloEncontrado;
  LSalida: TArmadorFicha;
begin
  LTexto := Trim(ATexto);
  LUrl := PaginaDeBusqueda(LTexto, '');
  LConsulta := TParserConsulta.Analizar(LTexto);
  LTotal := 0;
  LEncontrados := nil;
  LSimbolos := nil;
  if TBuscador.SoloSimbolos(LConsulta) then
    LSimbolos := TBuscador.Simbolos(LConsulta, 1, MaxArchivos, LTotal)
  else if LConsulta.SoloNombre then
    LEncontrados := TBuscador.Archivos(LConsulta, 1, LTotal)
  else
  begin
    LIds := TBuscador.IdsContenido(LConsulta);
    LTotal := Integer(Length(LIds));
    LEncontrados := TBuscador.ArchivosConLineas(Copy(LIds, 0, MaxArchivos), LConsulta);
  end;
  LSalida := TArmadorFicha.Create(TrF('Buscar: %s', [LTexto]), IfThen(LTotal = 0, Tr('No se ha encontrado nada.'),
    TrF('Encontrados: %d', [LTotal])), LUrl);
  try
    if Length(LSimbolos) > 0 then
    begin
      LSalida.Grupo(Tr('Símbolos'), LTotal, MaxInt);
      for LSimbolo in LSimbolos do
        LSalida.Poner(LSimbolo.Tipo + ' ' + LSimbolo.Nombre + ' · ' + ExtractFileName(LSimbolo.Ruta) + ':' + IntToStr(LSimbolo.Linea),
          UrlLinea(LSimbolo.ArchivoId, LSimbolo.Linea), LSimbolo.Ruta, LSimbolo.Linea);
    end
    else
    begin
      for LUno in LEncontrados do
        PonerArchivo(LSalida, LUno);
      PonerResto(LSalida, LTotal - Integer(Length(LEncontrados)), LUrl);
    end;
    Result := LSalida.Json;
  finally
    LSalida.Free;
  end;
end;

class function TVistasIde.Cambios(const ARuta: string; out AJson: string): Boolean;
var
  LArchivo: TArchivoIndexado;
  LTrabajoId, LAnadidas, LQuitadas, LPuestas, LSitio: Integer;
  LTrabajo, LSubtitulo: string;
  LConGit: Boolean;
  LCambio: TCambioArchivo;
  LLinea: TLineaCambio;
  LSalida: TArmadorFicha;
  LEnGrupo: Boolean;
begin
  AJson := '';
  Result := TFichasIde.Localizar(ARuta, LArchivo, LTrabajoId, LTrabajo);
  if not Result then
    Exit;
  LCambio := TCambiosEncargo.DesdeElCommit(LArchivo.Ruta, LConGit);
  LAnadidas := 0;
  LQuitadas := 0;
  for LLinea in LCambio.Lineas do
    case LLinea.Tipo of
      tcAnadida: Inc(LAnadidas);
      tcQuitada: Inc(LQuitadas);
    end;
  if not LConGit then
    LSubtitulo := Tr('No está en un repositorio git: no se sabe qué ha cambiado.')
  else if LCambio.Binario then
    LSubtitulo := Tr('No es un archivo de texto: no hay líneas que enseñar.')
  else if LCambio.Origen = ocNinguno then
    LSubtitulo := Tr('Está igual que en el último commit.')
  else
    LSubtitulo := TrF('Añadidas: %d · Quitadas: %d', [LAnadidas, LQuitadas]) + IfThen(LCambio.Recortado, '+', '') + ' · ' +
      Tr('lo guardado en el disco, sea tuyo o de un agente');
  LSalida := TArmadorFicha.Create(TrF('Cambios en %s desde el último commit', [ExtractFileName(LArchivo.Ruta)]), LSubtitulo,
    '/archivo/historia?id=' + IntToStr(LArchivo.Id));
  try
    LPuestas := 0;
    LSitio := 1;
    LEnGrupo := False;
    for LLinea in LCambio.Lineas do
    begin
      if LLinea.Despues > 0 then
        LSitio := LLinea.Despues;
      // Un grupo por cada racha de líneas cambiadas seguidas.
      if not (LLinea.Tipo in [tcAnadida, tcQuitada]) then
      begin
        LEnGrupo := False;
        Continue;
      end;
      if LPuestas >= MaxCambios then
      begin
        LSalida.Grupo(TrF('Son muchas: solo salen las primeras %d líneas.', [MaxCambios]));
        Break;
      end;
      if not LEnGrupo then
        LSalida.Grupo(TrF('Línea %d', [LSitio]));
      LEnGrupo := True;
      // Una quitada ya no está: lleva a donde estaba.
      LSalida.Poner(IfThen(LLinea.Tipo = tcAnadida, '+ ', '− ') + LLinea.Texto, '', LArchivo.Ruta, LSitio);
      Inc(LPuestas);
    end;
    AJson := LSalida.Json;
  finally
    LSalida.Free;
  end;
end;

function EnHora(const AFecha: string): string;
begin
  Result := Copy(AFecha, 12, 5);
end;

class function TVistasIde.Hoy: string;
var
  LSalida: TArmadorFicha;
  LAtencion: TArray<TEncargoAtencion>;
  LUno: TEncargoAtencion;
  LFiltro: TFiltroEncargos;
  LEncargos: TArray<TEncargo>;
  LEncargo: TEncargo;
  LRegla: TReglaIncumplida;
  LSinProbar: TTrabajoSinProbar;
  LResumen: TResumenHoy;
  LMotivo, LHoy: string;
  I: Integer;
begin
  LHoy := FormatDateTime('yyyy-mm-dd', Date);
  LAtencion := TAtencion.Encargos;
  LResumen := TAtencion.ResumenHoy(LAtencion);
  LSalida := TArmadorFicha.Create(Tr('Hoy'), TrF('Encargos: %d · revisados: %d', [LResumen.Total, LResumen.Revisados]), '/atencion');
  try
    if Length(LAtencion) > 0 then
    begin
      LSalida.Grupo(Tr('Por revisar'), Integer(Length(LAtencion)), MaxInt);
      for I := 0 to Integer(Length(LAtencion)) - 1 do
      begin
        if I >= MaxEncargos then
          Break;
        LUno := LAtencion[I];
        LMotivo := '';
        if LUno.Fallando <> '' then
          LMotivo := Tr('acabó fallando') + ' · ';
        if LUno.EsperaRespuesta then
          LMotivo := LMotivo + Tr('espera tu respuesta') + ' · ';
        LSalida.Poner(IfThen(LUno.Encargo.Fin.StartsWith(LHoy), EnHora(LUno.Encargo.Fin), Copy(LUno.Encargo.Fin, 6, 11)) + ' · ' +
          LMotivo + TJornadas.EnCorto(LUno.Encargo.Peticion), '/encargo?id=' + IntToStr(LUno.Encargo.Id));
      end;
    end;
    for LRegla in TAtencion.ReglasDeCodigo do
    begin
      LSalida.Grupo(TrF('Mi regla: %s', [LRegla.Regla.Guardada.Nombre]), LRegla.Total, MaxInt);
      for I := 0 to Integer(Length(LRegla.Muestra)) - 1 do
        LSalida.Poner(ExtractFileName(LRegla.Muestra[I].Ruta), '/mis-reglas', LRegla.Muestra[I].Ruta);
    end;
    for LSinProbar in TAtencion.SinProbar do
    begin
      LSalida.Grupo(TrF('Cambiado sin probar en %s', [LSinProbar.Trabajo]), LSinProbar.Total, MaxInt);
      for LMotivo in LSinProbar.Muestra do
        LSalida.Poner(ExtractFileName(LMotivo), '/atencion', LMotivo);
    end;
    LFiltro := Default(TFiltroEncargos);
    LFiltro.Desde := LHoy + ' 00:00:00';
    LFiltro.Limite := TEncargos.MaxListado;
    LEncargos := TEncargos.Listar(LFiltro);
    if Length(LEncargos) > 0 then
    begin
      LSalida.Grupo(Tr('Todos los encargos de hoy'), Integer(Length(LEncargos)), TEncargos.MaxListado);
      for I := 0 to Integer(Length(LEncargos)) - 1 do
      begin
        if I >= MaxEncargos then
          Break;
        LEncargo := LEncargos[I];
        LSalida.Poner(EnHora(LEncargo.Inicio) + ' · ' + IfThen(LEncargo.Fin = '', Tr('en marcha') + ' · ', '') +
          TJornadas.EnCorto(LEncargo.Peticion), '/encargo?id=' + IntToStr(LEncargo.Id));
      end;
    end;
    Result := LSalida.Json;
  finally
    LSalida.Free;
  end;
end;

function NombreAgente(const ACliente: string): string;
begin
  Result := Trim(ACliente.Replace('(hook)', ''));
  if Result = '' then
    Result := Tr('Un agente');
end;

function Pedido(const AEncargo: TEncargo): string;
begin
  Result := '';
  if AEncargo.Id > 0 then
    Result := ' · ' + Tr('pediste:') + ' «' + TJornadas.EnCorto(AEncargo.Peticion, 120) + '»';
end;

class function TVistasIde.Redactar(AHayEdicion: Boolean; const AEdicion: TAccionAgente; const ADeEdicion: TEncargo;
  const AToques: TArray<TToqueArchivo>; const ADesde: string; out AClave, ATexto, AUrl: string): Boolean;
var
  LToque: TToqueArchivo;
begin
  AClave := '';
  ATexto := '';
  AUrl := '';
  for LToque in AToques do
    // Confirmado: solo entró en un commit, el archivo no cambió.
    if (LToque.Cambio <> 'confirmado') and (LToque.Encargo.Fin >= ADesde) then
    begin
      if not AHayEdicion or (AEdicion.Fecha < LToque.Encargo.Inicio) then
      begin
        AClave := 'e' + IntToStr(LToque.Encargo.Id) + '-' + LToque.Encargo.Fin;
        ATexto := TrF('%s cambió este archivo en un encargo que acabó a las %s', [NombreAgente(LToque.Encargo.Cliente),
          EnHora(LToque.Encargo.Fin)]) + Pedido(LToque.Encargo);
        AUrl := '/encargo?id=' + IntToStr(LToque.Encargo.Id);
        Exit(True);
      end;
      Break;
    end;
  Result := AHayEdicion;
  if not Result then
    Exit;
  AClave := 'a' + IntToStr(AEdicion.Id);
  ATexto := TrF('%s cambió este archivo a las %s', [NombreAgente(AEdicion.Cliente), EnHora(AEdicion.Fecha)]) + Pedido(ADeEdicion);
  AUrl := IfThen(ADeEdicion.Id > 0, '/encargo?id=' + IntToStr(ADeEdicion.Id), '/bitacora');
end;

class function TVistasIde.Toque(const ARuta: string): string;
var
  LRaiz, LToque: TJSONObject;
  LArchivo: TArchivoIndexado;
  LTrabajoId: Integer;
  LTrabajo, LDesde, LClave, LTexto, LUrl: string;
  LEdicion: TAccionAgente;
  LEncargo: TEncargo;
  LHay: Boolean;
begin
  LRaiz := TJSONObject.Create;
  try
    LHay := TFichasIde.Localizar(ARuta, LArchivo, LTrabajoId, LTrabajo);
    if LHay then
    begin
      LDesde := FormatDateTime(FormatoFecha, IncHour(Now, -HorasToque));
      LHay := TBitacora.UltimaEdicion(LArchivo.Ruta, LDesde, LEdicion);
      // La sesión puede haber empezado otro encargo después de esa edición: entonces no se sabe cuál era.
      if not LHay or not TEncargos.DeSesion(LEdicion.Sesion, '', LEncargo) or (LEncargo.Inicio > LEdicion.Fecha) then
        LEncargo := Default(TEncargo);
      LHay := Redactar(LHay, LEdicion, LEncargo, TEncargos.DeArchivo(LArchivo.Ruta, 5), LDesde, LClave, LTexto, LUrl);
    end;
    if LHay then
    begin
      LToque := TJSONObject.Create;
      LRaiz.AddPair('toque', LToque);
      LToque.AddPair('clave', LClave);
      LToque.AddPair('texto', LTexto);
      LToque.AddPair('url', LUrl);
    end
    else
      LRaiz.AddPair('toque', TJSONNull.Create);
    Result := LRaiz.ToJSON;
  finally
    LRaiz.Free;
  end;
end;

end.
