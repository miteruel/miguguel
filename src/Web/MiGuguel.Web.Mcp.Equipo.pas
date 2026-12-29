// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Mcp.Equipo;

interface

uses
  System.JSON;

procedure RegistrarHerramientasEquipo(ALista: TJSONArray);
function DespacharEquipo(const ANombre: string; AArgumentos: TJSONObject): TJSONObject;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.RegularExpressions,
  MiGuguel.Nucleo.Registro,
  MiGuguel.Datos.TareasGugu,
  MiGuguel.Nucleo.Tareas,
  MiGuguel.Nucleo.Docker,
  System.IOUtils,
  MiGuguel.Nucleo.Repositorios,
  MiGuguel.Nucleo.Servicios,
  MiGuguel.Datos.Red,
  MiGuguel.Indexador.Gestor,
  MiGuguel.Web.Mcp.Comun,
  System.Classes,
  System.Generics.Collections,
  System.Math,
  System.StrUtils,
  System.DateUtils,
  System.SysUtils,
  MiGuguel.Datos.Parejas,
  MiGuguel.Nucleo.GuguCliente,
  MiGuguel.Busqueda.Federada,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Semantica.Buscador,
  MiGuguel.Semantica.Ollama;

function HerramientaParejas: TJSONObject;
var
  LParejas: TArray<TPareja>;
  LPareja: TPareja;
  LTexto: TStringBuilder;
begin
  LParejas := TParejas.Listar;
  if Length(LParejas) = 0 then
    Exit(ResultadoTexto(Tr('Todavía no hay parejas. Se emparejan desde la página Parejas del panel.'), False));
  LTexto := TStringBuilder.Create;
  try
    for LPareja in LParejas do
      LTexto.AppendLine('- ' + LPareja.Nombre + ' (' + LPareja.Url + ')');
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


function HerramientaEstadoPareja(AArgumentos: TJSONObject): TJSONObject;
var
  LNombre, LJson: string;
  LPareja: TPareja;
  LRaiz: TJSONValue;
  LTrabajos: TJSONArray;
  LTrabajo: TJSONValue;
  LObjeto: TJSONObject;
  LTexto: TStringBuilder;
begin
  LNombre := ArgumentoTexto(AArgumentos, 'name');
  if LNombre = '' then
    Exit(ResultadoTexto(Tr('Falta el argumento «name».'), True));
  if not TParejas.BuscarPorNombre(LNombre, LPareja) then
    Exit(ResultadoTexto(TrF('No hay ninguna pareja llamada «%s».', [LNombre]), True));

  // Un fallo de red o una clave que ya no coincide llega como EArgumentException: LlamarHerramienta lo devuelve como error.
  LJson := TGuguCliente.Estado(LPareja, TServicios.Configuracion.NombreGugu);
  LRaiz := TJSONObject.ParseJSONValue(LJson);
  try
    if not (LRaiz is TJSONObject) then
      Exit(ResultadoTexto(TrF('La respuesta de «%s» no es válida.', [LPareja.Nombre]), True));
    LTrabajos := (LRaiz as TJSONObject).GetValue('trabajos') as TJSONArray;
    LTexto := TStringBuilder.Create;
    try
      LTexto.AppendLine(TrF('Estado de «%s» a las %s:', [LPareja.Nombre,
        (LRaiz as TJSONObject).GetValue('generado').Value]));
      if (LTrabajos = nil) or (LTrabajos.Count = 0) then
        LTexto.AppendLine(Tr('No comparte ningún trabajo visible.'))
      else
        for LTrabajo in LTrabajos do
        begin
          LObjeto := LTrabajo as TJSONObject;
          LTexto.AppendLine('- ' + TrF('%s: %s, %s/%s archivos', [LObjeto.GetValue('nombre').Value,
            LObjeto.GetValue('estado').Value, LObjeto.GetValue('archivos_procesados').Value,
            LObjeto.GetValue('archivos_totales').Value]) + IfThen(LObjeto.GetValue('con_error').Value = 'true',
            ' · ' + Tr('con error'), '') + IfThen(LObjeto.GetValue('ultima_indexacion').Value <> '', ' · ' +
            TrF('última indexación %s', [LObjeto.GetValue('ultima_indexacion').Value]), ''));
        end;
      Result := ResultadoTexto(LTexto.ToString, False);
    finally
      LTexto.Free;
    end;
  finally
    LRaiz.Free;
  end;
end;



/// <summary>Consulta firmada a una pareja. Lanza EArgumentException con el motivo si no responde.</summary>
function ConsultaPareja(const APareja: TPareja; const ATipo: string; const AArgs: TArray<TPair<string, string>>): TJSONObject;
begin
  Result := TJSONObject.ParseJSONValue(TGuguCliente.Consulta(APareja, TServicios.Configuracion.NombreGugu, ATipo, AArgs)) as TJSONObject;
  if Result = nil then
    raise EArgumentException.Create(TrF('La respuesta de «%s» no es válida.', [APareja.Nombre]));
end;

/// <summary>Hay un trabajo visible con ese nombre en este ordenador.</summary>
function TrabajoLocalVisible(const ANombre: string): Boolean;
var
  LTrabajo: TTrabajo;
begin
  Result := False;
  for LTrabajo in TRepositorioTrabajos.Listar(TServicios.Conexiones.Conexion) do
    if LTrabajo.Visible and SameText(LTrabajo.Nombre, ANombre) then
      Exit(True);
end;

/// <summary>Fecha «yyyy-mm-dd hh:nn:ss» de la indexación. 0 si está vacía o no se entiende.</summary>
function FechaIndexacion(const ATexto: string): TDateTime;
begin
  Result := 0;
  if Length(ATexto) < 19 then
    Exit;
  try
    Result := EncodeDate(Word(StrToInt(Copy(ATexto, 1, 4))), Word(StrToInt(Copy(ATexto, 6, 2))), Word(StrToInt(Copy(ATexto, 9, 2)))) +
      EncodeTime(Word(StrToInt(Copy(ATexto, 12, 2))), Word(StrToInt(Copy(ATexto, 15, 2))), Word(StrToInt(Copy(ATexto, 18, 2))), 0);
  except
    on E: Exception do
      Result := 0;
  end;
end;

/// <summary>Estado de un trabajo visible en este ordenador, o vacío si no existe.</summary>
function EstadoLocal(const ANombre: string): string;
var
  LTrabajo: TTrabajo;
begin
  Result := '';
  for LTrabajo in TRepositorioTrabajos.Listar(TServicios.Conexiones.Conexion) do
    if LTrabajo.Visible and SameText(LTrabajo.Nombre, ANombre) then
      Exit(LTrabajo.Estado);
end;

/// <summary>Estado de un trabajo en la pareja, o vacío si no responde o no lo tiene visible.</summary>
function EstadoRemoto(const APareja: TPareja; const ANombre: string): string;
var
  LRaiz: TJSONValue;
  LTrabajos: TJSONArray;
  LTrabajo: TJSONValue;
begin
  Result := '';
  try
    LRaiz := TJSONObject.ParseJSONValue(TGuguCliente.Estado(APareja, TServicios.Configuracion.NombreGugu));
  except
    on E: EArgumentException do
      Exit;
  end;
  try
    if not (LRaiz is TJSONObject) then
      Exit;
    LTrabajos := (LRaiz as TJSONObject).GetValue('trabajos') as TJSONArray;
    if LTrabajos = nil then
      Exit;
    for LTrabajo in LTrabajos do
      if SameText((LTrabajo as TJSONObject).GetValue('nombre').Value, ANombre) then
        Exit((LTrabajo as TJSONObject).GetValue('estado').Value);
  finally
    LRaiz.Free;
  end;
end;

function HerramientaReindexarEnPareja(AArgumentos: TJSONObject): TJSONObject;
var
  LNombre, LRaiz: string;
  LPareja: TPareja;
  LRespuesta: TJSONObject;
begin
  LNombre := ArgumentoTexto(AArgumentos, 'name');
  if not TParejas.BuscarPorNombre(LNombre, LPareja) then
    Exit(ResultadoTexto(TrF('No hay ninguna pareja llamada «%s».', [LNombre]), True));
  Result := Obligatorio(AArgumentos, 'root', LRaiz);
  if Result <> nil then
    Exit;
  LRespuesta := ConsultaPareja(LPareja, 'reindexar', [TPair<string, string>.Create('trabajo', LRaiz)]);
  try
    Result := ResultadoTexto(TrF('«%s» dice: %s', [LPareja.Nombre, LRespuesta.GetValue('resultado').Value]), False);
  finally
    LRespuesta.Free;
  end;
end;


/// <summary>Cuánto lleva esperando una tarea, a partir de su fecha de creación («aaaa-mm-dd hh:nn:ss»).</summary>
function EsperaTexto(const ACreada: string): string;
var
  LCreada: TDateTime;
  LMinutos: Int64;
begin
  try
    LCreada := EncodeDate(Word(StrToInt(Copy(ACreada, 1, 4))), Word(StrToInt(Copy(ACreada, 6, 2))),
      Word(StrToInt(Copy(ACreada, 9, 2)))) +
      EncodeTime(Word(StrToInt(Copy(ACreada, 12, 2))), Word(StrToInt(Copy(ACreada, 15, 2))),
      Word(StrToInt(Copy(ACreada, 18, 2))), 0);
  except
    Exit('');
  end;
  LMinutos := MinutesBetween(Now, LCreada);
  if LMinutos < 60 then
    Result := IntToStr(LMinutos) + ' min'
  else if LMinutos < 1440 then
    Result := IntToStr(LMinutos div 60) + ' h'
  else
    Result := TrF('%d días', [LMinutos div 1440]);
end;

function HerramientaTareasPendientes: TJSONObject;
var
  LTarea: TTareaGugu;
  LTexto: TStringBuilder;
begin
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(Tr('Tareas pendientes de aprobación:'));
    for LTarea in TTareasGugu.Listar(TTareasGugu.EstadoPendiente, TTareasGugu.SentidoRecibida, 50) do
      LTexto.AppendLine(TrF('#%d · %s pide «%s» sobre «%s» (%s, esperando %s)', [LTarea.Id, LTarea.Pareja,
        LTarea.Tarea, LTarea.Repo, LTarea.Creada, EsperaTexto(LTarea.Creada)]));
    if LTexto.Length = Length(Tr('Tareas pendientes de aprobación:') + sLineBreak) then
      LTexto.Append(Tr('(ninguna)'));
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;

/// <summary>Sin confirmar=1, aprobar o cancelar solo muestra la tarea y no hace nada.</summary>
function VistaPreviaTarea(AId: Integer; AAprobar: Boolean): TJSONObject;
var
  LTarea: TTareaGugu;
  LFrase: string;
begin
  if not TTareasGugu.Obtener(AId, LTarea) then
    Exit(ResultadoTexto(TrF('No hay ninguna tarea con id %d.', [AId]), True));
  if AAprobar then
    LFrase := TrF('Se aprobaría la tarea %d: «%s» sobre el repositorio «%s» de la pareja «%s» (ahora: %s).', [AId,
      LTarea.Tarea, LTarea.Repo, LTarea.Pareja, LTarea.Estado])
  else
    LFrase := TrF('Se cancelaría la tarea %d: «%s» sobre el repositorio «%s» de la pareja «%s» (ahora: %s).', [AId,
      LTarea.Tarea, LTarea.Repo, LTarea.Pareja, LTarea.Estado]);
  Result := ResultadoTexto(LFrase + sLineBreak + Tr('No se ha hecho nada todavía. Vuelve a llamar con confirmar=1 para ' +
    'hacerlo.'), False);
end;

function HerramientaTareaCambiar(AArgumentos: TJSONObject; AAprobar: Boolean): TJSONObject;
var
  LId: Integer;
  LMotivo: string;
begin
  // Número JSON o texto. Sin mínimo 1: un id que falta o no se entiende es 0 y se dice, no se convierte en la tarea 1.
  LId := ArgumentoEnteroEntre(AArgumentos, 'id', 0, 0, 2147483647);
  if LId = 0 then
    Exit(ResultadoTexto(Tr('Falta el argumento «id».'), True));
  // Aprobar ejecuta órdenes en la otra máquina: exige confirmar=1. Rechazar no ejecuta nada, así que no lo pide.
  if AAprobar and (ArgumentoEnteroEntre(AArgumentos, 'confirmar', 0, 0, 1) <> 1) then
    Exit(VistaPreviaTarea(LId, True));
  if AAprobar then
    LMotivo := TColaTareas.Aprobar(LId)
  else
    LMotivo := TColaTareas.Rechazar(LId);
  if LMotivo <> '' then
    Exit(ResultadoTexto(LMotivo, True));
  if AAprobar then
    Result := ResultadoTexto(TrF('Tarea %d aprobada: se ejecuta en segundo plano. Consulta su log en %s.', [LId,
      TColaTareas.LogDe(LId)]), False)
  else
    Result := ResultadoTexto(TrF('Tarea %d rechazada.', [LId]), False);
end;

function HerramientaTareaPedir(AArgumentos: TJSONObject): TJSONObject;
var
  LTexto: string;
  LId: Integer;
begin
  try
    LId := TColaTareas.Pedir(ArgumentoTexto(AArgumentos, 'name'), ArgumentoTexto(AArgumentos, 'tarea'),
      ArgumentoTexto(AArgumentos, 'repo'), LTexto);
    Result := ResultadoTexto(LTexto, LId = 0);
  except
    on E: Exception do
      Result := ResultadoTexto(ErrorMcp(E), True);
  end;
end;

/// <summary>Las últimas ANumero líneas de un texto. Si tiene menos, devuelve el texto entero.</summary>
function UltimasLineas(const ATexto: string; ANumero: Integer): string;
var
  I, LCuenta: Integer;
begin
  LCuenta := 0;
  for I := Length(ATexto) downto 1 do
    if ATexto[I] = #10 then
    begin
      Inc(LCuenta);
      if LCuenta > ANumero then
        Exit(Copy(ATexto, I + 1, MaxInt));
    end;
  Result := ATexto;
end;

function HerramientaTareaEstadoPareja(AArgumentos: TJSONObject): TJSONObject;
var
  LNombre, LTexto: string;
  LPareja: TPareja;
  LRespuesta: TJSONObject;
  LId: Integer;
  LUltimas: Integer;
  LCoincide: TMatch;
begin
  LNombre := ArgumentoTexto(AArgumentos, 'name');
  if not TParejas.BuscarPorNombre(LNombre, LPareja) then
    Exit(ResultadoTexto(TrF('No hay ninguna pareja llamada «%s».', [LNombre]), True));
  // Número JSON o texto. Sin mínimo 1: un id que falta o no se entiende no pregunta por la tarea 1.
  LId := ArgumentoEnteroEntre(AArgumentos, 'id', 0, 0, 2147483647);
  if LId = 0 then
    Exit(ResultadoTexto(Tr('Falta el argumento «id».'), True));
  LRespuesta := TGuguCliente.ConsultaJson(LPareja, TAplicacion.Configuracion.NombreGugu, 'tarea_estado',
    [TPair<string, string>.Create('id', IntToStr(LId))]);
  try
    LTexto := LRespuesta.GetValue('resultado').Value;
    // Se refresca la copia local con lo que dice la pareja.
    LCoincide := TRegEx.Match(LTexto, '^estado=(\S+) codigo=(-?\d+)\r?\n?([\s\S]*)$');
    if LCoincide.Success then
      TTareasGugu.ActualizarEnviada(LPareja.Nombre, LId, LCoincide.Groups[1].Value,
        StrToIntDef(LCoincide.Groups[2].Value, -1), LCoincide.Groups[3].Value);
    // «ultimas» recorta el log a sus últimas líneas, para no traer uno largo entero. La línea de estado se mantiene.
    LUltimas := ArgumentoEnteroEntre(AArgumentos, 'ultimas', 0, 0, 100000);
    if LCoincide.Success and (LUltimas > 0) then
      LTexto := Copy(LTexto, 1, Length(LTexto) - Length(LCoincide.Groups[3].Value)) +
        UltimasLineas(LCoincide.Groups[3].Value, LUltimas);
    Result := ResultadoTexto(LTexto, False);
  finally
    LRespuesta.Free;
  end;
end;

function HerramientaTareaCancelar(AArgumentos: TJSONObject): TJSONObject;
var
  LId: Integer;
  LMotivo: string;
  LTarea: TTareaGugu;
begin
  LId := ArgumentoEnteroEntre(AArgumentos, 'id', 0, 0, 2147483647);
  if LId = 0 then
    Exit(ResultadoTexto(Tr('Falta el argumento «id».'), True));
  // Cancelar mata procesos que pueden llevar un rato: exige confirmar=1.
  if ArgumentoEnteroEntre(AArgumentos, 'confirmar', 0, 0, 1) <> 1 then
    Exit(VistaPreviaTarea(LId, False));
  TTareasGugu.Obtener(LId, LTarea);
  LMotivo := TColaTareas.Cancelar(LId);
  if LMotivo <> '' then
    Exit(ResultadoTexto(LMotivo, True));
  if LTarea.Sentido = TTareasGugu.SentidoEnviada then
    Result := ResultadoTexto(TrF('Se ha pedido a «%s» que cancele la tarea %d: si no había empezado queda ' +
        'rechazada, y si estaba en curso mata sus procesos. Comprueba su estado con tarea_estado_pareja.',
      [LTarea.Pareja, LId]), False)
  else if LTarea.Estado = TTareasGugu.EstadoPendiente then
    Result := ResultadoTexto(TrF('Tarea %d cancelada: no había empezado, así que queda rechazada.', [LId]), False)
  else
    Result := ResultadoTexto(TrF('Tarea %d cancelada: se han parado sus procesos.', [LId]), False);
end;

function HerramientaDockerEstado: TJSONObject;
var
  LEstado: TEstadoDocker;
  LTexto: string;
begin
  LEstado := TDocker.Estado;
  LTexto := TDocker.Resumen(LEstado);
  // Con Docker instalado, también los contenedores de MiGuguel (los que levanta docker-up).
  if LEstado.Instalado then
    LTexto := LTexto + sLineBreak + Tr('Contenedores de MiGuguel:') + sLineBreak + TDocker.Contenedores;
  Result := ResultadoTexto(LTexto, False);
end;

function HerramientaDockerDePareja(AArgumentos: TJSONObject): TJSONObject;
var
  LNombre: string;
  LPareja: TPareja;
  LRespuesta: TJSONObject;
begin
  LNombre := ArgumentoTexto(AArgumentos, 'name');
  if not TParejas.BuscarPorNombre(LNombre, LPareja) then
    Exit(ResultadoTexto(TrF('No hay ninguna pareja llamada «%s».', [LNombre]), True));
  LRespuesta := TGuguCliente.ConsultaJson(LPareja, TAplicacion.Configuracion.NombreGugu, 'docker', nil);
  try
    Result := ResultadoTexto(LRespuesta.GetValue('resultado').Value + ' (' + LPareja.Nombre + ')', False);
  finally
    LRespuesta.Free;
  end;
end;

function HerramientaReposDePareja(AArgumentos: TJSONObject): TJSONObject;
var
  LNombre: string;
  LPareja: TPareja;
  LRespuesta: TJSONObject;
  LLista: TJSONArray;
  LValor: TJSONValue;
  LTexto: TStringBuilder;
begin
  LNombre := ArgumentoTexto(AArgumentos, 'name');
  if not TParejas.BuscarPorNombre(LNombre, LPareja) then
    Exit(ResultadoTexto(TrF('No hay ninguna pareja llamada «%s».', [LNombre]), True));
  LRespuesta := TGuguCliente.ConsultaJson(LPareja, TAplicacion.Configuracion.NombreGugu, 'repos', nil);
  try
    LLista := LRespuesta.GetValue('resultado') as TJSONArray;
    LTexto := TStringBuilder.Create;
    try
      LTexto.AppendLine(TrF('Repositorios que comparte «%s»:', [LPareja.Nombre]));
      if (LLista = nil) or (LLista.Count = 0) then
        LTexto.Append(Tr('(ninguno)'))
      else
        for LValor in LLista do
          LTexto.AppendLine('- ' + LValor.Value);
      Result := ResultadoTexto(LTexto.ToString, False);
    finally
      LTexto.Free;
    end;
  finally
    LRespuesta.Free;
  end;
end;

function HerramientaRecibirRepo(AArgumentos: TJSONObject): TJSONObject;
var
  LNombre, LRepo, LCarpeta, LZip: string;
  LPareja: TPareja;
  LArchivos: Integer;
begin
  LNombre := ArgumentoTexto(AArgumentos, 'name');
  if not TParejas.BuscarPorNombre(LNombre, LPareja) then
    Exit(ResultadoTexto(TrF('No hay ninguna pareja llamada «%s».', [LNombre]), True));
  LRepo := ArgumentoTexto(AArgumentos, 'repo');
  if LRepo = '' then
    Exit(ResultadoTexto(Tr('Falta el argumento «repo».'), True));
  if TAplicacion.Configuracion.CarpetaRecepcion = '' then
    Exit(ResultadoTexto(Tr('Esta máquina no tiene CarpetaRecepcion en MiGuguel.ini: no hay dónde guardar el ' +
        'repositorio.'), True));
  // Carpeta estable <pareja>-<repo>: las tareas se piden sobre ese nombre, y una recepción nueva la actualiza.
  LCarpeta := TPath.Combine(TAplicacion.Configuracion.CarpetaRecepcion, LPareja.Nombre + '-' + LRepo);
  ForceDirectories(LCarpeta);
  LZip := TPath.Combine(LCarpeta, LRepo + '.zip');
  TGuguCliente.DescargarRepo(LPareja, TAplicacion.Configuracion.NombreGugu, LRepo, LZip);
  LArchivos := Integer(TRepositorios.Descomprimir(LZip, LCarpeta));
  Result := ResultadoTexto(TrF('Repositorio «%s» de «%s» recibido: %d archivos en %s.', [LRepo, LPareja.Nombre,
    LArchivos, LCarpeta]), False);
end;

procedure RegistrarHerramientasEquipo(ALista: TJSONArray);
begin
  ALista.AddElement(Herramienta('reindexar_en_pareja',
    Tr('Pide a una pareja que reindexe un trabajo suyo que tenga visible. Acción de escritura en el índice de la otra máquina.'),
    Esquema([
      'name|string|' + Tr('Nombre de la pareja.'),
      'root|string|' + Tr('Nombre del trabajo en la pareja.')], ['name', 'root'])));
  ALista.AddElement(Herramienta('parejas',
    Tr('Otros ordenadores emparejados con este MiGuguel, con su dirección. No muestra las claves.'),
    Esquema([], [])));
  ALista.AddElement(Herramienta('estado_pareja',
    Tr('Estado de los trabajos visibles de un ordenador emparejado: nombre, estado, archivos y última indexación. ' +
    'Llama a la otra máquina por la red local; puede tardar unos segundos o fallar si está apagada.'),
    Esquema([
      'name|string|' + Tr('Nombre de la pareja, tal como sale en la herramienta parejas.')], ['name'])));
  ALista.AddElement(Herramienta('tareas_pendientes',
    Tr('Tareas que las parejas han pedido a este ordenador y esperan tu aprobación. Solo lee.'),
    Esquema([], [])));
  ALista.AddElement(Herramienta('tarea_aprobar',
    Tr('Aprueba una tarea pendiente de una pareja y la ejecuta en segundo plano. El resultado queda en su log. ' +
    'Sin confirmar=1 solo muestra qué tarea sería: aprobar ejecuta órdenes en este ordenador.'),
    Esquema([
      'id|integer|' + Tr('Id de la tarea (tareas_pendientes).'),
      'confirmar|integer|' + Tr('1 para aprobarla de verdad. Sin él, solo se muestra la tarea.')], ['id'])));
  ALista.AddElement(Herramienta('tarea_cancelar',
    Tr('Cancela una tarea: si la pidieron a este ordenador y está en curso, mata sus procesos (y los hijos, como docker) y queda fallida con el motivo en su log; si espera aprobación, la rechaza; y si la pediste tú a una pareja, se lo pide a ella (ella la rechaza o mata sus procesos y avisa). Sin confirmar=1 solo muestra qué tarea sería.'),
    Esquema([
      'id|integer|' + Tr('Id de la tarea (tareas_pendientes, o el que devolvió tarea_pedir).'),
      'confirmar|integer|' + Tr('1 para cancelarla de verdad. Sin él, solo se muestra la tarea.')], ['id'])));
  ALista.AddElement(Herramienta('tarea_rechazar',
    Tr('Rechaza una tarea pendiente de una pareja. No se ejecuta.'),
    Esquema(['id|integer|' + Tr('Id de la tarea (tareas_pendientes).')], ['id'])));
  ALista.AddElement(Herramienta('tarea_pedir',
    Tr('Pide a una pareja que ejecute una tarea de su lista blanca sobre un repositorio recibido. Queda pendiente hasta que la pareja la apruebe.'),
    Esquema([
      'name|string|' + Tr('Nombre de la pareja.'),
      'tarea|string|' + Tr('docker-version, docker-build, wine-prueba, docker-up, docker-down, docker-reiniciar, docker-limpiar, docker-estado, docker-logs, repo-listar, repo-actualizar, ollama-actualizar (con GPU), ollama-actualizar-cpu, ollama-estado, compilar-basico o probar.'),
      'repo|string|' + Tr('Nombre del repositorio recibido en la pareja.')], ['name', 'tarea', 'repo'])));
  ALista.AddElement(Herramienta('tarea_estado_pareja',
    Tr('Estado y final del log de una tarea que pediste a una pareja. Solo lee. Con ultimas=N devuelve solo las últimas N líneas del log.'),
    Esquema([
      'name|string|' + Tr('Nombre de la pareja.'),
      'id|integer|' + Tr('Id de la tarea que devolvió tarea_pedir.'),
      'ultimas|integer|' + Tr('Cuántas líneas finales del log mostrar. Sin él, el log entero.')], ['name', 'id'])));
  ALista.AddElement(Herramienta('docker_estado',
    Tr('Dice si Docker está instalado en este ordenador, su versión, si tiene compose y, si lo está, los contenedores ' +
    'de MiGuguel con su estado y puertos. Solo lee; no cambia nada.'),
    Esquema([], [])));
  ALista.AddElement(Herramienta('docker_de_pareja',
    Tr('Dice si Docker está instalado en una pareja emparejada, con su versión. Solo lee.'),
    Esquema(['name|string|' + Tr('Nombre de la pareja.')], ['name'])));
  ALista.AddElement(Herramienta('repos_de_pareja',
    Tr('Repositorios que la pareja comparte (solo nombres). Sirve para elegir cuál recibir con recibir_repo.'),
    Esquema(['name|string|' + Tr('Nombre de la pareja.')], ['name'])));
  ALista.AddElement(Herramienta('recibir_repo',
    Tr('Recibe un repositorio que comparte la pareja: lo descarga como zip y lo descomprime en CarpetaRecepcion. Escribe archivos en esta máquina.'),
    Esquema([
      'name|string|' + Tr('Nombre de la pareja.'),
      'repo|string|' + Tr('Nombre del repositorio que comparte la pareja.')], ['name', 'repo'])));
end;

function DespacharEquipo(const ANombre: string; AArgumentos: TJSONObject): TJSONObject;
begin
  Result := nil;
  if ANombre = 'tareas_pendientes' then
    Result := HerramientaTareasPendientes
  else if ANombre = 'tarea_aprobar' then
    Result := HerramientaTareaCambiar(AArgumentos, True)
  else if ANombre = 'tarea_cancelar' then
    Result := HerramientaTareaCancelar(AArgumentos)
  else if ANombre = 'tarea_rechazar' then
    Result := HerramientaTareaCambiar(AArgumentos, False)
  else if ANombre = 'tarea_pedir' then
    Result := HerramientaTareaPedir(AArgumentos)
  else if ANombre = 'tarea_estado_pareja' then
    Result := HerramientaTareaEstadoPareja(AArgumentos)
  else if ANombre = 'docker_estado' then
    Result := HerramientaDockerEstado
  else if ANombre = 'docker_de_pareja' then
    Result := HerramientaDockerDePareja(AArgumentos)
  else if ANombre = 'repos_de_pareja' then
    Result := HerramientaReposDePareja(AArgumentos)
  else if ANombre = 'recibir_repo' then
    Result := HerramientaRecibirRepo(AArgumentos)
  else if ANombre = 'reindexar_en_pareja' then
    Result := HerramientaReindexarEnPareja(AArgumentos)
  else if ANombre = 'parejas' then

    Result := HerramientaParejas
  else if ANombre = 'estado_pareja' then
    Result := HerramientaEstadoPareja(AArgumentos)
end;

initialization
  TRegistroMcp.Registrar(RegistrarHerramientasEquipo, DespacharEquipo);

end.
