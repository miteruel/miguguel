// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Gugu;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Endpoints del listener de parejas («gugu»), que solo atiende el puerto GuguPuerto. Emparejar canjea un código de
  /// un solo uso; estado exige firma HMAC y fecha reciente. Comparte solo nombres y estados de trabajos visibles.
  /// </summary>
  TControladorGuguServidor = class sealed
  public
    class procedure Emparejar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Estado(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Buscar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Petición firmada con tipo y argumentos en JSON (datos=…). Ver GuguRed en la guía de parejas.</summary>
    class procedure Consulta(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Zip de un repositorio compartido (GET /gugu/repo?nombre=…), firmado por la pareja.</summary>
    class procedure Repo(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

  /// <summary>Página /parejas del panel (solo desde esta máquina): emparejar, ver el estado de cada pareja y borrarla.</summary>
  TControladorParejas = class sealed
  public
    class procedure Pagina(AResponse: TWebResponse); static;
    class procedure GenerarCodigo(AResponse: TWebResponse); static;
    class procedure Nueva(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure EstadoPareja(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Borrar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Formulario con el usuario y los puertos de una pareja, y guardarlos. Con ParejasConexion=0, 403.</summary>
    class procedure Ajustes(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure GuardarAjustes(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Abre el escritorio remoto o la consola en este ordenador. Con ParejasConexion=0, 403. No va por MCP.</summary>
    class procedure Conectar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Prepara la lista de parejas y la abre en RDCManagerX. Con ParejasConexion=0, 403. No va por MCP.</summary>
    class procedure AbrirRdc(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Busca código en este ordenador y en todas las parejas (/parejas/buscar?q=...).</summary>
    class procedure Buscar(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
{$IFNDEF SIN_GUGULLM}
  MiGuguel.Datos.GuguLlm,
  MiGuguel.Nucleo.GuguLlmSobre,
{$ENDIF}
  MiGuguel.Datos.TareasGugu,
  MiGuguel.Nucleo.Tareas,
  MiGuguel.Nucleo.Docker,
  System.Classes,
  MiGuguel.Nucleo.ConexionPareja,
  MiGuguel.Nucleo.Configuracion,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.Repositorios,
  MiGuguel.Nucleo.Servicios,
  System.Generics.Collections,
  MiGuguel.Datos.Red,
  MiGuguel.Datos.Buzon,
  MiGuguel.Busqueda.Asistencia,
  MiGuguel.Indexador.Gestor,
  System.JSON,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Federada,
  MiGuguel.Datos.Errores,
  MiGuguel.Datos.ListaRdc,
  MiGuguel.Datos.Parejas,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Semantica.Ultraresumen,
  System.IOUtils,
  System.Math,
  MiGuguel.Nucleo.Gugu,
  MiGuguel.Nucleo.GuguCliente,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorParejas = '<!--PAREJAS-->';

procedure RespuestaTexto(AResponse: TWebResponse; ACodigo: Integer; const ATexto: string);
begin
  AResponse.StatusCode := ACodigo;
  AResponse.ContentType := 'text/plain; charset=utf-8';
  AResponse.Content := ATexto;
end;

procedure RespuestaJson(AResponse: TWebResponse; ACodigo: Integer; const AJson: string);
begin
  AResponse.StatusCode := ACodigo;
  AResponse.ContentType := 'application/json; charset=utf-8';
  AResponse.Content := AJson;
end;

/// <summary>Valor de un campo de un objeto JSON, o cadena vacía si falta.</summary>
function Campo(AObjeto: TJSONObject; const ANombre: string): string;
var
  LValor: TJSONValue;
begin
  LValor := AObjeto.GetValue(ANombre);
  if LValor = nil then
    Result := ''
  else
    Result := LValor.Value;
end;

/// <summary>Trabajos visibles con su nombre, estado y progreso. Nunca rutas ni mensajes de error.</summary>
function TrabajosVisibles: TJSONArray;
var
  LTrabajo: TTrabajo;
  LObjeto: TJSONObject;
begin
  Result := TJSONArray.Create;
  for LTrabajo in TRepositorioTrabajos.Listar(TServicios.Conexiones.Conexion) do
  begin
    if not LTrabajo.Visible then
      Continue;
    LObjeto := TJSONObject.Create;
    LObjeto.AddPair('nombre', LTrabajo.Nombre);
    // Un trabajo de parcelas no tiene código que buscar: la pareja lo distingue por este campo.
    LObjeto.AddPair('tipo', LTrabajo.Tipo);
    LObjeto.AddPair('estado', LTrabajo.Estado);
    LObjeto.AddPair('archivos_procesados', TJSONNumber.Create(LTrabajo.ArchivosProcesados));
    LObjeto.AddPair('archivos_totales', TJSONNumber.Create(LTrabajo.ArchivosTotales));
    LObjeto.AddPair('ultima_indexacion', LTrabajo.FechaFin);
    LObjeto.AddPair('con_error', TJSONBool.Create(LTrabajo.UltimoError <> ''));
    Result.AddElement(LObjeto);
  end;
end;

/// <summary>Nombres de los repositorios que este ordenador comparte. No revela las rutas.</summary>
function ReposPublicadosJson: TJSONArray;
var
  LRepo: TRepoGugu;
begin
  Result := TJSONArray.Create;
  for LRepo in TAplicacion.Configuracion.ReposGugu do
    Result.Add(LRepo.Nombre);
end;

{ TControladorGuguServidor }

// Las respuestas de TControladorGuguServidor van a otro MiGuguel, que puede tener otro idioma, y alguna la analiza
// (TColaTareas.Solicitar saca el id de «Tarea N»): son protocolo entre máquinas y no pasan por el catálogo.

class procedure TControladorGuguServidor.Emparejar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LJson: TJSONValue;
  LCodigo, LNombre: string;
  LPuerto: Integer;
  LPareja: TPareja;
  LSecreto: string;
  LRespuesta: TJSONObject;
begin
  LJson := TJSONObject.ParseJSONValue(ARequest.Content);
  try
    if not (LJson is TJSONObject) then
    begin
      RespuestaTexto(AResponse, 400, 'Petición no válida.');
      Exit;
    end;
    LCodigo := UpperCase(Trim(Campo(TJSONObject(LJson), 'codigo')));
    LNombre := LowerCase(Trim(Campo(TJSONObject(LJson), 'nombre')));
    LPuerto := StrToIntDef(Campo(TJSONObject(LJson), 'puerto'), 0);

    // Se valida lo que llega antes de gastar el código: un error de forma no consume el emparejamiento.
    if (not TGugu.NombreValido(LNombre)) or SameText(LNombre, TServicios.Configuracion.NombreGugu) or
      (LPuerto < 1) or (LPuerto > 65535) then
    begin
      RespuestaTexto(AResponse, 400, 'Nombre o puerto no válidos.');
      Exit;
    end;
    if not TGugu.ConsumirCodigo(LCodigo) then
    begin
      RespuestaTexto(AResponse, 403, 'Código no válido o caducado. Genera uno nuevo en la otra máquina.');
      Exit;
    end;
    if TParejas.BuscarPorNombre(LNombre, LPareja) then
    begin
      RespuestaTexto(AResponse, 409, 'Ya hay una pareja con ese nombre.');
      Exit;
    end;

    // La dirección de la pareja es la IP desde la que llega y el puerto que anuncia.
    LSecreto := TGugu.NuevoSecreto;
    TParejas.Guardar(LNombre, 'http://' + ARequest.RemoteAddr + ':' + IntToStr(LPuerto), LSecreto);

    LRespuesta := TJSONObject.Create;
    try
      LRespuesta.AddPair('nombre', TServicios.Configuracion.NombreGugu);
      LRespuesta.AddPair('secreto', LSecreto);
      RespuestaJson(AResponse, 200, LRespuesta.ToString);
    finally
      LRespuesta.Free;
    end;
  finally
    LJson.Free;
  end;
end;

/// <summary>
/// Comprueba la firma y la fecha de una petición de una pareja, y que no sea una repetición. Si algo falla responde
/// 403 con el motivo y devuelve False. El cuerpo firmado es ACuerpo (vacío en GET).
/// </summary>
function Autenticada(ARequest: TWebRequest; AResponse: TWebResponse; const AMetodo, ACuerpo: string;
  out APareja: TPareja): Boolean;
var
  LNombre, LFecha, LNonce, LFirma: string;
begin
  Result := False;
  LNombre := LowerCase(Trim(ARequest.GetFieldByName('X-Gugu-Nombre')));
  LFecha := Trim(ARequest.GetFieldByName('X-Gugu-Fecha'));
  LNonce := Trim(ARequest.GetFieldByName('X-Gugu-Nonce'));
  LFirma := LowerCase(Trim(ARequest.GetFieldByName('X-Gugu-Firma')));
  if LNonce = '' then
  begin
    RespuestaTexto(AResponse, 403, 'Falta el identificador de la petición (X-Gugu-Nonce).');
    Exit;
  end;

  if not TParejas.BuscarPorNombre(LNombre, APareja) then
  begin
    RespuestaTexto(AResponse, 403, 'Pareja desconocida.');
    Exit;
  end;
  if not TGugu.FechaEnVentana(LFecha, Now) then
  begin
    RespuestaTexto(AResponse, 403, 'Fecha fuera de la ventana permitida: revisa la hora de los dos ordenadores.');
    Exit;
  end;
  if LFirma <> TGugu.Firma(APareja.Secreto, AMetodo, ARequest.PathInfo, LFecha, LNombre, LNonce, ACuerpo) then
  begin
    RespuestaTexto(AResponse, 403, 'Firma no válida.');
    Exit;
  end;
  if not TGugu.FirmaNueva(LFirma) then
  begin
    RespuestaTexto(AResponse, 403, 'Petición repetida.');
    Exit;
  end;
  Result := True;
end;

class procedure TControladorGuguServidor.Repo(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LPareja: TPareja;
  LNombre, LRuta, LZip: string;
begin
  LNombre := Trim(ParametroConsulta(ARequest, 'nombre'));
  // Firmada por la ruta y el cuerpo «nombre=…», igual que el cliente.
  if not Autenticada(ARequest, AResponse, 'GET', 'nombre=' + LNombre, LPareja) then
    Exit;
  if not TRepositorios.Buscar(TAplicacion.Configuracion.ReposGugu, LNombre, LRuta) then
  begin
    RespuestaTexto(AResponse, 404, 'Ese repositorio no está compartido.');
    Exit;
  end;
  LZip := TPath.Combine(TPath.GetTempPath, 'miguguel-envio-' + LNombre + '.zip');
  TRepositorios.Comprimir(LRuta, LZip);
  AResponse.StatusCode := 200;
  AResponse.ContentType := 'application/zip';
  AResponse.ContentStream := TFileStream.Create(LZip, fmOpenRead or fmShareDenyNone);
  AResponse.FreeContentStream := True;
end;

class procedure TControladorGuguServidor.Estado(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LPareja: TPareja;
  LRespuesta: TJSONObject;
begin
  if not Autenticada(ARequest, AResponse, 'GET', '', LPareja) then
    Exit;

  LRespuesta := TJSONObject.Create;
  try
    LRespuesta.AddPair('nombre', TServicios.Configuracion.NombreGugu);
    LRespuesta.AddPair('generado', TGugu.FechaActual);
    LRespuesta.AddPair('trabajos', TrabajosVisibles);
    LRespuesta.AddPair('carga', TJSONNumber.Create(TAplicacion.Gestor.Carga));
    RespuestaJson(AResponse, 200, LRespuesta.ToString);
  finally
    LRespuesta.Free;
  end;
end;

class procedure TControladorGuguServidor.Buscar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LPareja: TPareja;
  LArchivos: TJSONArray;
  LRespuesta: TJSONObject;
begin
  // El cuerpo entero va firmado: cualquier cambio en la consulta invalida la firma.
  if not Autenticada(ARequest, AResponse, 'POST', ARequest.Content, LPareja) then
    Exit;

  LArchivos := TBusquedaFederada.ComoJson(TBusquedaFederada.Locales(ParametroCuerpo(ARequest, 'q')));
  LRespuesta := TJSONObject.Create;
  try
    LRespuesta.AddPair('nombre', TServicios.Configuracion.NombreGugu);
    LRespuesta.AddPair('generado', TGugu.FechaActual);
    LRespuesta.AddPair('archivos', LArchivos);
    RespuestaJson(AResponse, 200, LRespuesta.ToString);
  finally
    LRespuesta.Free;
  end;
end;

function CampoEntero(AObjeto: TJSONObject; const ANombre: string; AValorPorDefecto: Integer): Integer;
var
  LValor: TJSONValue;
begin
  Result := AValorPorDefecto;
  LValor := AObjeto.GetValue(ANombre);
  if LValor is TJSONNumber then
    Result := TJSONNumber(LValor).AsInt
  else if (LValor is TJSONString) and TryStrToInt(LValor.Value, Result) then
    ;
end;

/// <summary>Reindexa un trabajo visible pedido por nombre. Devuelve un texto con lo que pasó.</summary>
function ReindexarVisible(const ANombre: string): string;
var
  LTrabajo: TTrabajo;
begin
  Result := 'No hay ningún trabajo visible con ese nombre.';
  for LTrabajo in TRepositorioTrabajos.Listar(TServicios.Conexiones.Conexion) do
    if LTrabajo.Visible and SameText(LTrabajo.Nombre, ANombre) then
    begin
      if TAplicacion.Gestor.EstaActivo(LTrabajo.Id) then
        Exit('El trabajo ya se está indexando.');
      if TAplicacion.Gestor.EnCola(LTrabajo.Id) then
        Exit('El trabajo ya está en cola.');
      TAplicacion.Gestor.Encolar(LTrabajo.Id);
      Exit('Reindexación encolada.');
    end;
end;

/// <summary>Trabajo visible con ese nombre. Solo los visibles se comparten con las parejas.</summary>
function TrabajoCompartido(const ANombre: string; out ATrabajo: TTrabajo): Boolean;
var
  LTrabajo: TTrabajo;
begin
  Result := False;
  for LTrabajo in TRepositorioTrabajos.Listar(TServicios.Conexiones.Conexion) do
    if LTrabajo.Visible and SameText(LTrabajo.Nombre, ANombre) then
    begin
      ATrabajo := LTrabajo;
      Exit(True);
    end;
end;

/// <summary>Ultraresumen de una carpeta de un trabajo visible. Solo carpetas dentro de la raíz de ese trabajo.</summary>
function ResumenCompartido(const ATrabajo, ACarpeta: string): string;
var
  LTrabajo: TTrabajo;
  LRuta: string;
  LId: Integer;
begin
  if not TrabajoCompartido(ATrabajo, LTrabajo) then
    Exit('No hay un trabajo visible llamado «' + ATrabajo + '» en esta máquina.');
  LRuta := Trim(ACarpeta);
  if LRuta = '' then
    LRuta := LTrabajo.RutaRaiz
  else if not TPath.IsPathRooted(LRuta) then
    LRuta := TPath.Combine(LTrabajo.RutaRaiz, LRuta);
  // Nunca se sale de la raíz del trabajo: lo de fuera no se comparte.
  if not StartsText(IncludeTrailingPathDelimiter(LowerCase(LTrabajo.RutaRaiz)), LowerCase(LRuta)) then
    Exit('La carpeta no está dentro del trabajo «' + ATrabajo + '».');
  LId := TGeneradorUltraresumen.IdCarpeta(LTrabajo.Id, LRuta);
  if LId = 0 then
    Exit('No hay esa carpeta en el trabajo «' + ATrabajo + '».');
  if TGeneradorUltraresumen.Texto(LId) = '' then
    Exit('Esa carpeta no tiene ultraresumen.');
  Result := TGeneradorUltraresumen.Texto(LId) + ' (generado el ' + TGeneradorUltraresumen.Fecha(LId) + ')';
end;

/// <summary>Últimos errores de un trabajo visible, con origen opcional. Sin trabajo no se comparte nada.</summary>
function ErroresCompartidos(const ATrabajo, AOrigen: string; ALimite: Integer): string;
var
  LTrabajo: TTrabajo;
  LErrores: TArray<TErrorRegistrado>;
  LError: TErrorRegistrado;
begin
  if not TrabajoCompartido(ATrabajo, LTrabajo) then
    Exit('No hay un trabajo visible llamado «' + ATrabajo + '» en esta máquina.');
  LErrores := TErrores.Listar(LowerCase(Trim(AOrigen)), LTrabajo.Id, EnsureRange(ALimite, 1, 100));
  if Length(LErrores) = 0 then
    Exit('No hay errores registrados para ese trabajo.');
  Result := '';
  for LError in LErrores do
  begin
    if Result <> '' then
      Result := Result + sLineBreak;
    Result := Result + '- ' + LError.Fecha + ' · ' + LError.Origen;
    if LError.Ruta <> '' then
      Result := Result + ' · ' + LError.Ruta;
    Result := Result + ': ' + LError.Mensaje;
  end;
end;

class procedure TControladorGuguServidor.Consulta(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LPareja: TPareja;
  LPeticion: TJSONObject;
  LRespuesta: TJSONObject;
  LTipo, LDestino, LCuerpo: string;
  LResultado: TJSONValue;
  LFallos: TArray<string>;
  LFallo: string;
  LFallosJson: TJSONArray;
  LId: Integer;
  LMotivo: string;
  LTarea: TTareaGugu;
begin
  // Firmada por el cuerpo entero, como /gugu/buscar.
  if not Autenticada(ARequest, AResponse, 'POST', ARequest.Content, LPareja) then
    Exit;
  LPeticion := TJSONObject.ParseJSONValue(ParametroCuerpo(ARequest, 'datos')) as TJSONObject;
  if LPeticion = nil then
  begin
    RespuestaTexto(AResponse, 400, 'Petición no válida: se esperaba JSON en «datos».');
    Exit;
  end;
  try
    LTipo := Campo(LPeticion, 'tipo');
    // En modo solo lectura las parejas solo consultan: los tipos que escriben se rechazan.
    if TServicios.Configuracion.SoloLectura and ((LTipo = 'reindexar') or (LTipo = 'mensaje') or (LTipo = 'aviso') or (LTipo = 'tarea') or (LTipo = 'tarea_aviso') or (LTipo = 'tarea_cancelar') or (LTipo = 'sobre')) then
    begin
      RespuestaTexto(AResponse, 403, 'Servidor en modo solo lectura: el tipo «' + LTipo + '» no está permitido.');
      Exit;
    end;
    LRespuesta := TJSONObject.Create;
    try
      LRespuesta.AddPair('nombre', TServicios.Configuracion.NombreGugu);
      LRespuesta.AddPair('generado', TGugu.FechaActual);
      if LTipo = 'unidades' then
        LResultado := TRedUnidades.Lista(Campo(LPeticion, 'trabajo'))
      else if LTipo = 'aviso' then
      begin
        TRedAvisos.Recibir(LPareja.Nombre, Campo(LPeticion, 'trabajo'), Campo(LPeticion, 'estado'), Campo(LPeticion, 'creado'));
        LResultado := TJSONString.Create('Aviso recibido.');
      end
      else if LTipo = 'reclamos' then
        LResultado := TRedReclamos.Lista
      else if LTipo = 'eventos' then
        LResultado := TRedEventos.Desde(CampoEntero(LPeticion, 'desde', 0))
      else if LTipo = 'pruebas' then
      begin
        LFallosJson := TJSONArray.Create;
        LFallos := TRedPruebas.Fallos(Campo(LPeticion, 'trabajo'));
        for LFallo in LFallos do
          LFallosJson.AddElement(TJSONString.Create(LFallo));
        LResultado := LFallosJson;
      end
      else if LTipo = 'riesgo' then
        LResultado := TJSONString.Create(TAsistencia.RiesgoCambio(Campo(LPeticion, 'nombre')))
      else if LTipo = 'reindexar' then
        LResultado := TJSONString.Create(ReindexarVisible(Campo(LPeticion, 'trabajo')))
      else if LTipo = 'resumen' then
        LResultado := TJSONString.Create(ResumenCompartido(Campo(LPeticion, 'trabajo'), Campo(LPeticion, 'carpeta')))
      else if LTipo = 'errores' then
        LResultado := TJSONString.Create(ErroresCompartidos(Campo(LPeticion, 'trabajo'), Campo(LPeticion, 'origen'),
          CampoEntero(LPeticion, 'limit', 20)))
      else if LTipo = 'repos' then
        LResultado := ReposPublicadosJson
      else if LTipo = 'tarea' then
      begin
        // El repositorio que llegó de esta pareja se llama <pareja>-<repo> en CarpetaRecepcion.
        LMotivo := TColaTareas.Solicitar(LPareja.Nombre, Campo(LPeticion, 'tarea'),
          LPareja.Nombre + '-' + Campo(LPeticion, 'repo'), LId);
        if LMotivo <> '' then
        begin
          RespuestaTexto(AResponse, 403, LMotivo);
          Exit;
        end;
        LResultado := TJSONString.Create('Tarea ' + IntToStr(LId) + ' recibida en ' + TServicios.Configuracion.NombreGugu +
          ': pendiente de aprobación.');
      end
      else if LTipo = 'tarea_cancelar' then
      begin
        // Una pareja solo puede cancelar lo que ella misma pidió: de las demás tareas no se entera ni de que existen.
        LId := CampoEntero(LPeticion, 'id', 0);
        if (not TTareasGugu.Obtener(LId, LTarea)) or (LTarea.Pareja <> LPareja.Nombre) or
          (LTarea.Sentido <> TTareasGugu.SentidoRecibida) then
        begin
          RespuestaTexto(AResponse, 404, 'No hay ninguna tarea tuya con ese id.');
          Exit;
        end;
        LMotivo := TColaTareas.Cancelar(LId);
        if LMotivo <> '' then
        begin
          RespuestaTexto(AResponse, 409, LMotivo);
          Exit;
        end;
        LResultado := TJSONString.Create('Tarea ' + IntToStr(LId) + ' cancelada en ' + TServicios.Configuracion.NombreGugu + '.');
      end
      else if LTipo = 'tarea_estado' then
      begin
        if not TTareasGugu.Obtener(CampoEntero(LPeticion, 'id', 0), LTarea) then
        begin
          RespuestaTexto(AResponse, 404, 'No hay ninguna tarea con ese id.');
          Exit;
        end;
        LResultado := TJSONString.Create('estado=' + LTarea.Estado + ' codigo=' + IntToStr(LTarea.Codigo) + sLineBreak + LTarea.Log);
      end
      else if LTipo = 'tarea_aviso' then
      begin
        // La pareja nos cuenta cómo acabó una tarea que le pedimos: se guarda en nuestra copia local.
        TTareasGugu.ActualizarEnviada(LPareja.Nombre, CampoEntero(LPeticion, 'id', 0), Campo(LPeticion, 'estado'),
          CampoEntero(LPeticion, 'codigo', -1), Campo(LPeticion, 'log'));
        LResultado := TJSONString.Create('Aviso recibido.');
      end
      else if LTipo = 'docker' then
        LResultado := TJSONString.Create(TDocker.Resumen(TDocker.Estado))
      else if LTipo = 'mensaje' then
      begin
        if not TServicios.Configuracion.GuguMensajes then
        begin
          RespuestaTexto(AResponse, 403, 'Esta máquina no acepta mensajes de parejas (GuguMensajes=0).');
          Exit;
        end;
        LDestino := Campo(LPeticion, 'destino');
        LCuerpo := Campo(LPeticion, 'cuerpo');
        if not TBuzon.NombreValido(LDestino) then
        begin
          RespuestaTexto(AResponse, 400, 'Destino no válido.');
          Exit;
        end;
        if (Trim(LCuerpo) = '') or (Length(LCuerpo) > 4000) then
        begin
          RespuestaTexto(AResponse, 400, 'El mensaje está vacío o es demasiado largo (4000 caracteres).');
          Exit;
        end;
        TBuzon.Enviar(LPareja.Nombre, LDestino, LCuerpo);
        LResultado := TJSONString.Create('Mensaje entregado a ' + LDestino + '.');
      end
{$IFNDEF SIN_GUGULLM}
      else if LTipo = 'sobre' then
      begin
        // Sobre de GuGu-LLM (nivel 1, firmado y sin cifrar). Llega firmado por la pareja y además con la firma de su sesión.
        if not TServicios.Configuracion.GuguLlm then
        begin
          RespuestaTexto(AResponse, 403, 'Esta máquina no acepta sobres de GuGu-LLM (GuguLlm=0).');
          Exit;
        end;
        LResultado := TJSONObject.ParseJSONValue(TAlmacenGuguLlm.RecibirDePareja(Campo(LPeticion, 'sobre'),
          TSobresGuguLlm.UnixMsDe(Now)));
      end
{$ENDIF}
      else
      begin
        RespuestaTexto(AResponse, 400, 'Tipo de consulta desconocido: ' + LTipo);
        Exit;
      end;
      LRespuesta.AddPair('resultado', LResultado);
      RespuestaJson(AResponse, 200, LRespuesta.ToString);
    finally
      LRespuesta.Free;
    end;
  finally
    LPeticion.Free;
  end;
end;

{ TControladorParejas }

/// <summary>Resultados de búsqueda como HTML: archivo y líneas coincidentes. Todo se escapa.</summary>
function HtmlArchivosFederados(const AArchivos: TArray<TArchivoFederado>): string;
var
  LArchivo: TArchivoFederado;
  LLinea: TLineaFederada;
  LTexto: string;
begin
  Result := '';
  for LArchivo in AArchivos do
  begin
    LTexto := '';
    for LLinea in LArchivo.Lineas do
      LTexto := LTexto + IntToStr(LLinea.Numero) + ': ' + LLinea.Texto + sLineBreak;
    Result := Result + '<article class="resultado-federado"><p class="ruta"><strong>' +
      TBuscador.EscaparHtml(LArchivo.Trabajo) + '</strong> · ' + TBuscador.EscaparHtml(LArchivo.Ruta) +
      '</p><pre>' + TBuscador.EscaparHtml(LTexto) + '</pre></article>';
  end;
end;

class procedure TControladorParejas.Buscar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LConsulta, LCuerpo: string;
  LRespuestas: TArray<TRespuestaPareja>;
  LRespuesta: TRespuestaPareja;
begin
  LConsulta := Trim(ParametroConsulta(ARequest, 'q'));
  LCuerpo := '<form method="get" action="/parejas/buscar" class="busqueda-parejas">' +
    '<input type="search" name="q" value="' + TBuscador.EscaparHtml(LConsulta) + '" maxlength="' +
    IntToStr(TBusquedaFederada.MaxConsulta) + '" placeholder="' + TBuscador.EscaparHtml(Tr('Texto o símbolo a buscar')) +
    '" required><button type="submit">' + Tr('Buscar') + '</button></form>';

  if LConsulta <> '' then
  begin
    LCuerpo := LCuerpo + '<h2>' + TrF('Este ordenador (%s)', [TBuscador.EscaparHtml(TServicios.Configuracion.NombreGugu)]) +
      '</h2>';
    LCuerpo := LCuerpo + HtmlArchivosFederados(TBusquedaFederada.Locales(LConsulta));
    LRespuestas := TBusquedaFederada.Parejas(TServicios.Configuracion.NombreGugu, LConsulta);
    for LRespuesta in LRespuestas do
    begin
      LCuerpo := LCuerpo + '<h2>' + TBuscador.EscaparHtml(LRespuesta.Pareja) + '</h2>';
      if LRespuesta.Error <> '' then
        LCuerpo := LCuerpo + '<p class="aviso">' + TBuscador.EscaparHtml(LRespuesta.Error) + '</p>'
      else if Length(LRespuesta.Archivos) = 0 then
        LCuerpo := LCuerpo + '<p class="resumen">' + Tr('Sin resultados.') + '</p>'
      else
        LCuerpo := LCuerpo + HtmlArchivosFederados(LRespuesta.Archivos);
    end;
  end;

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('parejas_buscar.html').Replace('<!--BUSQUEDA-->', LCuerpo);
end;

/// <summary>Tabla de trabajos de una pareja, con sus cifras y el estado de cada uno.</summary>
function TablaEstado(const AJson: string): string;
var
  LRaiz: TJSONValue;
  LTrabajos: TJSONArray;
  LTrabajo: TJSONValue;
  LObjeto: TJSONObject;
begin
  LRaiz := TJSONObject.ParseJSONValue(AJson);
  try
    if not (LRaiz is TJSONObject) then
      Exit('<p class="aviso">' + Tr('La respuesta de la pareja no es válida.') + '</p>');
    LTrabajos := (LRaiz as TJSONObject).GetValue('trabajos') as TJSONArray;
    if (LTrabajos = nil) or (LTrabajos.Count = 0) then
      Exit('<p class="vacio">' + Tr('La pareja no comparte ningún trabajo visible.') + '</p>');
    Result := '<p class="resumen">' + TrF('Estado de «%s» a las %s:', [TBuscador.EscaparHtml(Campo(LRaiz as TJSONObject,
      'nombre')), TBuscador.EscaparHtml(Campo(LRaiz as TJSONObject, 'generado'))]) + '</p>' +
      '<table class="tabla"><thead><tr><th>' + Tr('Trabajo') + '</th><th>' + Tr('Estado') + '</th><th>' + Tr('Archivos') +
      '</th><th>' + Tr('Última indexación') + '</th></tr></thead><tbody>';
    for LTrabajo in LTrabajos do
    begin
      LObjeto := LTrabajo as TJSONObject;
      Result := Result + '<tr><td>' + TBuscador.EscaparHtml(Campo(LObjeto, 'nombre')) + '</td><td>' +
        TBuscador.EscaparHtml(Campo(LObjeto, 'estado')) + IfThen(LObjeto.GetValue('con_error').Value = 'true',
        ' · ' + Tr('con error'), '') + '</td><td>' + Campo(LObjeto, 'archivos_procesados') + ' / ' +
        Campo(LObjeto, 'archivos_totales') + '</td><td>' + TBuscador.EscaparHtml(Campo(LObjeto, 'ultima_indexacion')) +
        '</td></tr>';
    end;
    Result := Result + '</tbody></table>';
  finally
    LRaiz.Free;
  end;
end;

/// <summary>Botones para conectar con una pareja, o nada si está apagado.</summary>
function BotonesConexion(AId: Integer): string;

  function Boton(const AModo, ATexto, AAyuda: string): string;
  begin
    Result := '<button type="button" hx-post="/parejas/conectar" hx-vals=''{"id":"' + IntToStr(AId) + '","modo":"' + AModo +
      '"}'' hx-target="#estado-pareja" title="' + TBuscador.EscaparHtml(AAyuda) + '">' + ATexto + '</button> ';
  end;

begin
  if not TAplicacion.Configuracion.ParejasConexion then
    Exit('');
  Result := Boton('ventana', Tr('Ventana'), Tr('Abre el Escritorio remoto de Windows')) +
    Boton('consola', Tr('Consola'), Tr('Abre una consola por SSH')) +
    '<button type="button" hx-get="/parejas/ajustes?id=' + IntToStr(AId) + '" hx-target="#estado-pareja">' + Tr('Ajustes') +
    '</button> ';
end;

function Formulario: string;
var
  LPareja: TArray<TPareja>;
  LFila: TPareja;
begin
  LPareja := TParejas.Listar;
  Result := '<h2>' + Tr('Parejas') + '</h2>';
  if Length(LPareja) = 0 then
    Result := Result + '<p class="vacio">' + Tr('Todavía no hay parejas.') + '</p>'
  else
  begin
    Result := Result + '<table class="tabla"><thead><tr><th>' + Tr('Nombre') + '</th><th>' + Tr('Dirección') + '</th><th>' +
      Tr('Emparejada') + '</th><th></th></tr></thead><tbody>';
    for LFila in LPareja do
      Result := Result + '<tr><td>' + TBuscador.EscaparHtml(LFila.Nombre) + '</td><td>' +
        TBuscador.EscaparHtml(LFila.Url) + '</td><td>' + TBuscador.EscaparHtml(LFila.Creado) + '</td><td>' +
        '<button type="button" hx-get="/parejas/estado?id=' + IntToStr(LFila.Id) +
        '" hx-target="#estado-pareja">' + Tr('Ver estado') + '</button> ' + BotonesConexion(LFila.Id) +
        '<button type="button" class="peligro" hx-post="/parejas/borrar" hx-vals=''{"id":"' + IntToStr(LFila.Id) +
        '"}'' hx-target="#estado-pareja">' + Tr('Quitar') + '</button></td></tr>';
    Result := Result + '</tbody></table>';
    if TAplicacion.Configuracion.ParejasConexion and (TAplicacion.Configuracion.RdcManagerXExe <> '') then
      Result := Result + '<p><button type="button" hx-post="/parejas/rdcmanagerx" hx-target="#estado-pareja">' +
        Tr('Abrir todas en RDCManagerX') + '</button></p>';
  end;

  Result := Result + '<div id="estado-pareja"></div>' +
    '<section><h2>' + Tr('Emparejar con otro ordenador') + '</h2>' +
    '<p class="resumen">' + TrF('En el otro ordenador, pulsa «Generar código». Luego escribe aquí su dirección y el código. ' +
    'El código caduca a los %d minutos y solo sirve una vez.', [TGugu.MinutosCodigo]) + '</p>' +
    '<button type="button" hx-post="/parejas/codigo" hx-target="#codigo">' + Tr('Generar código para otra máquina') +
    '</button><div id="codigo"></div>' +
    '<form hx-post="/parejas/nueva" hx-target="#mensaje-pareja" class="formulario">' +
    '<label>' + Tr('Dirección de la otra máquina') + ' <input name="url" placeholder="http://192.168.1.20:8081" required></label>' +
    '<label>' + Tr('Código') + ' <input name="codigo" maxlength="12" required autocomplete="off"></label>' +
    '<button type="submit">' + Tr('Emparejar') + '</button></form><div id="mensaje-pareja"></div></section>';
end;

class procedure TControladorParejas.Pagina(AResponse: TWebResponse);
var
  LAviso: string;
begin
  LAviso := '';
  if TServicios.Configuracion.GuguPuerto = 0 then
    LAviso := '<p class="aviso">' + Tr('El emparejamiento está desactivado. Pon GuguPuerto (por ejemplo 8081) en ' +
      'MiGuguel.ini y reinicia el servidor para que otras máquinas puedan emparejarse contigo.') + '</p>';
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('parejas.html').Replace(MarcadorParejas, LAviso + Formulario);
end;

class procedure TControladorParejas.GenerarCodigo(AResponse: TWebResponse);
var
  LCodigo: string;
begin
  if TServicios.Configuracion.GuguPuerto = 0 then
  begin
    AResponse.StatusCode := 200;
    AResponse.ContentType := TipoHtml;
    AResponse.Content := '<p class="aviso">' + Tr('Activa GuguPuerto en MiGuguel.ini y reinicia el servidor primero.') + '</p>';
    Exit;
  end;
  LCodigo := TGugu.GenerarCodigo;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := '<p>' + TrF('Código: %s (válido %d minutos). Escribe en la otra máquina la dirección de este ' +
    'ordenador en la red local con el puerto %d, por ejemplo %s.', ['<strong class="codigo-gugu">' + LCodigo + '</strong>',
    TGugu.MinutosCodigo, TServicios.Configuracion.GuguPuerto, 'http://192.168.x.x:' +
    IntToStr(TServicios.Configuracion.GuguPuerto)]) + '</p>';
end;

class procedure TControladorParejas.Nueva(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LUrl, LCodigo, LMensaje: string;
  LResultado: TResultadoEmparejar;
begin
  LUrl := Trim(ParametroCuerpo(ARequest, 'url'));
  LCodigo := Trim(ParametroCuerpo(ARequest, 'codigo'));
  if not (LowerCase(LUrl).StartsWith('http://')) then
    LUrl := 'http://' + LUrl;
  LMensaje := '';
  try
    LResultado := TGuguCliente.Emparejar(LUrl, LCodigo, TServicios.Configuracion.NombreGugu,
      TServicios.Configuracion.GuguPuerto);
    TParejas.Guardar(LResultado.Nombre, LUrl, LResultado.Secreto);
    LMensaje := '<p class="aviso-ok">' + TrF('Emparejado con «%s». Recarga la página para verla en la lista.',
      [TBuscador.EscaparHtml(LResultado.Nombre)]) + '</p>';
  except
    on E: Exception do
      LMensaje := '<p class="aviso">' + TBuscador.EscaparHtml(E.Message) + '</p>';
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := LMensaje;
end;

class procedure TControladorParejas.EstadoPareja(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LPareja: TPareja;
  LTexto: string;
begin
  if not TParejas.Obtener(StrToIntDef(ParametroConsulta(ARequest, 'id'), 0), LPareja) then
  begin
    AResponse.StatusCode := 404;
    AResponse.ContentType := TipoHtml;
    AResponse.Content := '<p class="aviso">' + Tr('Esa pareja ya no existe.') + '</p>';
    Exit;
  end;
  try
    LTexto := TablaEstado(TGuguCliente.Estado(LPareja, TServicios.Configuracion.NombreGugu));
  except
    on E: Exception do
      LTexto := '<p class="aviso">' + TBuscador.EscaparHtml(E.Message) + '</p>';
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := LTexto;
end;

class procedure TControladorParejas.Borrar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
  LPareja: TPareja;
begin
  LId := StrToIntDef(ParametroCuerpo(ARequest, 'id'), 0);
  if TParejas.Obtener(LId, LPareja) then
  begin
    TParejas.Borrar(LId);
    AResponse.Content := '<p class="aviso-ok">' + TrF('Quitada la pareja «%s». En la otra máquina sigue apareciendo: ' +
      'bórrala también allí.', [TBuscador.EscaparHtml(LPareja.Nombre)]) + '</p>';
  end
  else
    AResponse.Content := '<p class="aviso">' + Tr('Esa pareja ya no existe.') + '</p>';
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
end;

procedure Responder(AResponse: TWebResponse; ACodigo: Integer; const AHtml: string);
begin
  AResponse.StatusCode := ACodigo;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := AHtml;
end;

/// <summary>La pareja de ese id si se puede conectar con ella; si no, responde por qué no y devuelve False.</summary>
function ParejaParaConectar(const AId: string; AResponse: TWebResponse; out APareja: TPareja): Boolean;
begin
  APareja := Default(TPareja);
  Result := False;
  if not TAplicacion.Configuracion.ParejasConexion then
    Responder(AResponse, 403, '<p class="aviso">' + Tr('Está apagado: pon ParejasConexion=1 en Estado y reinicia el servidor.') +
      '</p>')
  else if not TParejas.Obtener(StrToIntDef(AId, 0), APareja) then
    Responder(AResponse, 404, '<p class="aviso">' + Tr('Esa pareja ya no existe.') + '</p>')
  else
    Result := True;
end;

class procedure TControladorParejas.Ajustes(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LPareja: TPareja;
  LAjustes: TAjustesConexion;

  function CampoPuerto(const ANombre, ATexto: string; AValor: Integer): string;
  begin
    Result := '<label>' + ATexto + ' <input type="number" name="' + ANombre + '" min="1" max="65535" value="' +
      IntToStr(AValor) + '"></label>';
  end;

begin
  if not ParejaParaConectar(ParametroConsulta(ARequest, 'id'), AResponse, LPareja) then
    Exit;
  LAjustes := TParejas.Ajustes(LPareja.Id);
  Responder(AResponse, 200, '<form hx-post="/parejas/ajustes" hx-target="#estado-pareja" class="formulario">' +
    '<h2>' + TrF('Conectar con «%s»', [TBuscador.EscaparHtml(LPareja.Nombre)]) + '</h2>' +
    '<input type="hidden" name="id" value="' + IntToStr(LPareja.Id) + '">' +
    '<label>' + Tr('Usuario para la consola (vacío: el mismo que usas en este ordenador)') + ' <input name="usuario" maxlength="' +
    IntToStr(TConexionPareja.MaximoUsuario) + '" autocomplete="off" value="' + TBuscador.EscaparHtml(LAjustes.Usuario) +
    '"></label>' +
    CampoPuerto('ventana', Tr('Puerto del Escritorio remoto'), LAjustes.PuertoVentana) +
    CampoPuerto('consola', Tr('Puerto de SSH'), LAjustes.PuertoConsola) +
    '<p class="resumen">' + Tr('MiGuguel no guarda contraseñas: las piden el Escritorio remoto y SSH al conectar. En la otra ' +
    'máquina tiene que estar activado el Escritorio remoto o el servidor OpenSSH.') + '</p>' +
    '<button type="submit">' + Tr('Guardar') + '</button></form>');
end;

class procedure TControladorParejas.GuardarAjustes(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LPareja: TPareja;
  LAjustes: TAjustesConexion;
begin
  if not ParejaParaConectar(ParametroCuerpo(ARequest, 'id'), AResponse, LPareja) then
    Exit;
  try
    LAjustes.Usuario := Trim(ParametroCuerpo(ARequest, 'usuario'));
    if not TConexionPareja.UsuarioValido(LAjustes.Usuario) then
      raise EConexionPareja.Create(Tr('Ese nombre de usuario no vale.'));
    LAjustes.PuertoVentana := TConexionPareja.LeerPuerto(ParametroCuerpo(ARequest, 'ventana'), mcVentana);
    LAjustes.PuertoConsola := TConexionPareja.LeerPuerto(ParametroCuerpo(ARequest, 'consola'), mcConsola);
    TParejas.GuardarAjustes(LPareja.Id, LAjustes);
    Responder(AResponse, 200, '<p class="aviso-ok">' + TrF('Guardado para «%s».', [TBuscador.EscaparHtml(LPareja.Nombre)]) +
      '</p>');
  except
    on E: EConexionPareja do
      Responder(AResponse, 200, '<p class="aviso">' + TBuscador.EscaparHtml(E.Message) + '</p>');
  end;
end;

class procedure TControladorParejas.AbrirRdc(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LRuta: string;
  LParejas: TArray<TParejaDeLista>;
begin
  if not TAplicacion.Configuracion.ParejasConexion or (TAplicacion.Configuracion.RdcManagerXExe = '') then
  begin
    Responder(AResponse, 403, '<p class="aviso">' + Tr('Está apagado: hacen falta ParejasConexion=1 y RdcManagerXExe en Estado, ' +
      'y reiniciar el servidor.') + '</p>');
    Exit;
  end;
  try
    LParejas := TListaRdc.Actuales;
    if Length(LParejas) = 0 then
      raise EConexionPareja.Create(Tr('No hay ninguna pareja con la que conectar.'));
    LRuta := TListaRdc.Ruta(TAplicacion.RutaBaseDatos);
    if TListaRdc.Preparar(LRuta, LParejas, ParametroCuerpo(ARequest, 'rehacer') = '1') then
      AResponse.Content := '<p class="aviso-ok">' + TrF('Abriendo RDCManagerX con %d parejas. Haz doble clic en la que quieras.',
        [Length(LParejas)]) + '</p>'
    else
      AResponse.Content := '<p class="aviso-ok">' + Tr('Abriendo RDCManagerX con tu lista. La has cambiado allí y MiGuguel no la ' +
        'toca, así que pueden faltar parejas nuevas o ajustes de aquí.') + '</p><p><button type="button" ' +
        'hx-post="/parejas/rdcmanagerx" hx-vals=''{"rehacer":"1"}'' hx-target="#estado-pareja">' +
        Tr('Rehacer la lista y guardar la tuya aparte') + '</button></p>';
    TConexionPareja.AbrirLista(TAplicacion.Configuracion.RdcManagerXExe, LRuta);
    Responder(AResponse, 200, AResponse.Content);
  except
    on E: Exception do
      if (E is EConexionPareja) or (E is EInOutError) or (E is EStreamError) then
        Responder(AResponse, 200, '<p class="aviso">' + TBuscador.EscaparHtml(E.Message) + '</p>')
      else
        raise;
  end;
end;

class procedure TControladorParejas.Conectar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LPareja: TPareja;
  LAjustes: TAjustesConexion;
  LModo: TModoConexion;
  LPuerto: Integer;
begin
  if not ParejaParaConectar(ParametroCuerpo(ARequest, 'id'), AResponse, LPareja) then
    Exit;
  if not TConexionPareja.LeerModo(ParametroCuerpo(ARequest, 'modo'), LModo) then
  begin
    Responder(AResponse, 400, '<p class="aviso">' + Tr('El modo tiene que ser ventana o consola.') + '</p>');
    Exit;
  end;
  LAjustes := TParejas.Ajustes(LPareja.Id);
  LPuerto := LAjustes.PuertoVentana;
  if LModo = mcConsola then
    LPuerto := LAjustes.PuertoConsola;
  try
    TConexionPareja.Abrir(LModo, LPareja.Url, LAjustes.Usuario, LPuerto);
    Responder(AResponse, 200, '<p class="aviso-ok">' + TrF('Abriendo la conexión con «%s» en una ventana aparte. Si no conecta, ' +
      'esa ventana dirá por qué.', [TBuscador.EscaparHtml(LPareja.Nombre)]) + '</p>');
  except
    on E: EConexionPareja do
      Responder(AResponse, 200, '<p class="aviso">' + TBuscador.EscaparHtml(E.Message) + '</p>');
  end;
end;

end.
