// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Indexador.Gestor;

interface

uses
  System.Classes,
  System.Generics.Collections,
  System.SyncObjs,
  System.SysUtils,
  MiGuguel.Datos.Errores,
  MiGuguel.Indexador.Parcelas,
  MiGuguel.Semantica.Interfaces,
  MiGuguel.Semantica.CarpetasVectores,
  MiGuguel.Semantica.Ultraresumen;

type
  TGestorTrabajos = class;

  /// <summary>
  /// Hilo que indexa un trabajo con su propia conexión. La pausa y la cancelación son cooperativas:
  /// el motor pregunta por cada archivo y el hilo espera mientras está pausado.
  /// </summary>
  THiloTrabajo = class(TThread)
  strict private
    FGestor: TGestorTrabajos;
    FTrabajoId: Integer;
    FEvento: TEvent;
    FCancelado: Boolean;
    FPausado: Boolean;
    function PuedeContinuar: Boolean;
  protected
    procedure Execute; override;
  public
    constructor Create(AGestor: TGestorTrabajos; ATrabajoId: Integer);
    destructor Destroy; override;
    procedure Pausar;
    procedure Reanudar;
    procedure Cancelar;
    property TrabajoId: Integer read FTrabajoId;
    property Pausado: Boolean read FPausado;
  end;

  /// <summary>
  /// Cola de trabajos con un máximo de hilos simultáneos. Encolar, pausar, reanudar y cancelar
  /// actualizan también el estado persistido del trabajo.
  /// </summary>
  TGestorTrabajos = class
  strict private
    FMaxSimultaneos: Integer;
    FCerrojo: TCriticalSection;
    FEnCola: TList<Integer>;
    FActivos: TDictionary<Integer, THiloTrabajo>;
    FTerminados: TObjectList<THiloTrabajo>;
    FProveedor: IProveedorEmbeddings;
    FProveedorChat: IProveedorChat;
    FProveedorEntidades: IProveedorChat;
    FDespuesDeIndexar: TProc<Integer>;
    procedure Despachar;
    procedure LiberarTerminados;
    function Activo(ATrabajoId: Integer; out AHilo: THiloTrabajo): Boolean;
  public
    function EnCola(ATrabajoId: Integer): Boolean;
    constructor Create(AMaxSimultaneos: Integer);
    destructor Destroy; override;
    /// <summary>Añade el trabajo a la cola. Lanza ETrabajoInvalido si ya está activo.</summary>
    procedure Encolar(ATrabajoId: Integer);
    procedure Pausar(ATrabajoId: Integer);
    procedure Reanudar(ATrabajoId: Integer);
    /// <summary>Pausa todos los trabajos activos (los que están indexando o en cola de hilo).</summary>
    procedure PausarTodos;
    /// <summary>Reanuda todos los trabajos activos que estén pausados.</summary>
    procedure ReanudarTodos;
    procedure Cancelar(ATrabajoId: Integer);
    function EstaActivo(ATrabajoId: Integer): Boolean;
    function HayActivos: Boolean;
    /// <summary>
    /// Ids de los trabajos que están trabajando (en cola o con su hilo en marcha, sin pausar). Los pausados van aparte en
    /// APausados: tienen hilo, pero no leen ni escriben nada hasta que se reanudan.
    /// </summary>
    function Ocupados(out APausados: TArray<Integer>): TArray<Integer>;
    /// <summary>Trabajos activos más en cola: cuánto trabajo tiene este ordenador ahora mismo.</summary>
    function Carga: Integer;
    /// <summary>Llamado por el hilo al terminar. No usar desde otros sitios.</summary>
    procedure AlTerminarHilo(ATrabajoId: Integer);
    property MaxSimultaneos: Integer read FMaxSimultaneos;
    /// <summary>
    /// Proveedor de embeddings para los trabajos. Nil: no se generan embeddings (búsqueda semántica desactivada).
    /// </summary>
    property Proveedor: IProveedorEmbeddings read FProveedor write FProveedor;
    /// <summary>
    /// Modelo de chat para resumir cada unidad al indexar. Nil: no se generan resúmenes (opción ResumenesActivos).
    /// </summary>
    property ProveedorChat: IProveedorChat read FProveedorChat write FProveedorChat;
    /// <summary>
    /// Modelo de chat para extraer entidades de los documentos al indexar. Nil: no se extraen (opción EntidadesActivas).
    /// </summary>
    property ProveedorEntidades: IProveedorChat read FProveedorEntidades write FProveedorEntidades;
    /// <summary>
    /// Se llama con el id del trabajo cuando acaba de indexar los archivos (antes de los embeddings), para fases que viven
    /// en capas superiores, como el índice de hallazgos estáticos. Nil: nada. Una excepción se anota y no rompe el trabajo.
    /// </summary>
    property DespuesDeIndexar: TProc<Integer> read FDespuesDeIndexar write FDespuesDeIndexar;
  end;

procedure FijarAvisoTrabajoTerminado(AAviso: TProc<Integer>);

implementation

uses
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Cancelacion,
  MiGuguel.Nucleo.GuguAvisos,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Datos.Coordinacion,
  MiGuguel.Datos.Fases,
  MiGuguel.Datos.Bloqueos,
  MiGuguel.Indexador.Motor,
  MiGuguel.Parsers.Registro,
  MiGuguel.Semantica.Entidades,
  MiGuguel.Semantica.Generador,
  MiGuguel.Semantica.Ollama,
  MiGuguel.Semantica.Resumenes;

{ THiloTrabajo }

constructor THiloTrabajo.Create(AGestor: TGestorTrabajos; ATrabajoId: Integer);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FGestor := AGestor;
  FTrabajoId := ATrabajoId;
  // Señalizado = en marcha; sin señalizar = pausado.
  FEvento := TEvent.Create(nil, True, True, '');
end;

destructor THiloTrabajo.Destroy;
begin
  FEvento.Free;
  inherited;
end;

function THiloTrabajo.PuedeContinuar: Boolean;
begin
  while FEvento.WaitFor(200) <> wrSignaled do
    if FCancelado or Terminated then
      Exit(False);
  Result := not FCancelado;
end;

procedure THiloTrabajo.Pausar;
begin
  FPausado := True;
  FEvento.ResetEvent;
end;

procedure THiloTrabajo.Reanudar;
begin
  FPausado := False;
  FEvento.SetEvent;
end;

procedure THiloTrabajo.Cancelar;
begin
  FCancelado := True;
  // Despierta al hilo si estaba pausado para que termine.
  FEvento.SetEvent;
  // Y si está esperando a Ollama, aborta esa llamada: sin esto, un trabajo cancelado seguía hasta que el modelo respondía.
  TLlamadasCancelables.CancelarHilo(ThreadID);
end;

/// <summary>Un trabajo de parcelas no tiene fases de texto ni de modelo: solo recorre y guarda hashes y firmas.</summary>
procedure IndexarParcelas(AConexion: TFDConnection; ATrabajoId: Integer; const ATrabajo: TTrabajo;
  const AContinuar: TFunc<Boolean>; ACancelado: Boolean);
var
  LMotorParcelas: TMotorParcelas;
  LResultadoParcelas: TEstadisticasParcelas;
  LEstado, LError: string;
begin
  TFasesTrabajo.Iniciar(AConexion, ATrabajoId, TFasesTrabajo.Indexado);
  LMotorParcelas := TMotorParcelas.Create(AConexion);
  try
    LResultadoParcelas := LMotorParcelas.Indexar(ATrabajo, AContinuar);
  finally
    LMotorParcelas.Free;
  end;
  TFasesTrabajo.Terminar(AConexion, ATrabajoId, TFasesTrabajo.Indexado);
  // Las fases de texto y de modelo no existen en un trabajo de parcelas: se muestran como omitidas, no pendientes.
  TFasesTrabajo.Omitir(AConexion, ATrabajoId, TFasesTrabajo.Resumenes, Tr('no aplica a los trabajos de parcelas'));
  TFasesTrabajo.Omitir(AConexion, ATrabajoId, TFasesTrabajo.Entidades, Tr('no aplica a los trabajos de parcelas'));
  TFasesTrabajo.Omitir(AConexion, ATrabajoId, TFasesTrabajo.Embeddings, Tr('no aplica a los trabajos de parcelas'));
  TFasesTrabajo.CerrarEnCurso(AConexion, ATrabajoId, 'interrumpida');
  LEstado := EstadoTerminado;
  LError := '';
  if ACancelado then
    LEstado := EstadoCancelado
  else if Length(LResultadoParcelas.Errores) > 0 then
    LError := LResultadoParcelas.Errores[High(LResultadoParcelas.Errores)];
  TRepositorioTrabajos.MarcarFin(AConexion, ATrabajoId, LEstado, LError);
end;

/// <summary>
/// Fase de indexado de archivos. Devuelve el estado con el que debe acabar el trabajo y, en AError, el último error
/// por archivo (el trabajo termina igualmente, pero se muestra).
/// </summary>
function IndexarArchivos(AConexion: TFDConnection; ATrabajoId: Integer; const ATrabajo: TTrabajo;
  const AContinuar: TFunc<Boolean>; ACancelado: Boolean; out AError: string): string;
var
  LRegistro: TRegistroAnalizadores;
  LMotor: TMotorIndexador;
  LResultado: TEstadisticasIndexado;
begin
  LRegistro := CrearRegistroPorDefecto;
  try
    LMotor := TMotorIndexador.Create(AConexion, LRegistro);
    try
      TFasesTrabajo.Iniciar(AConexion, ATrabajoId, TFasesTrabajo.Indexado);
      LResultado := LMotor.Indexar(ATrabajo, AContinuar);
      TFasesTrabajo.Terminar(AConexion, ATrabajoId, TFasesTrabajo.Indexado);
    finally
      LMotor.Free;
    end;
  finally
    LRegistro.Free;
  end;

  AError := '';
  if ACancelado then
    Result := EstadoCancelado
  else
  begin
    Result := EstadoTerminado;
    if Length(LResultado.Errores) > 0 then
      AError := LResultado.Errores[High(LResultado.Errores)];
  end;
end;

type
  /// <summary>
  /// Lo que hace un hilo cuando un proveedor de modelo falla: pausar el trabajo con el motivo y esperar. Devuelve True
  /// si el usuario lo reanuda (hay que repetir el paso) y False si lo cancela. Nil: no se pausa, el paso se omite.
  /// </summary>
  TEsperarTrasError = reference to function(const AMensaje: string): Boolean;

/// <summary>
/// Ejecuta un paso que llama a un modelo. Si el proveedor falla (Ollama sin responder, un 500...), anota el error, pausa
/// el trabajo y espera: al reanudarlo repite el paso, que solo procesa lo que falta (lo ya guardado no se pierde); si se
/// cancela, devuelve False. AError deja el último fallo.
/// </summary>
function EjecutarPasoConPausa(const ANombre: string; ATrabajoId: Integer; const AEsperar: TEsperarTrasError;
  var AError: string; const ACuerpo: TProc): Boolean;
var
  LMensaje: string;
begin
  repeat
    try
      ACuerpo();
      Exit(True);
    except
      on E: EProveedorOllama do
      begin
        LMensaje := ANombre + ': ' + E.Message;
        AError := LMensaje;
        TErrores.Registrar('ollama', ATrabajoId, '', LMensaje);
        if not Assigned(AEsperar) or not AEsperar(LMensaje) then
          Exit(False);
        // Reanudado: se repite el paso y el fallo anterior ya no cuenta.
        AError := '';
      end;
    end;
  until False;
end;

/// <summary>
/// Resúmenes de las unidades nuevas, ultraresumen de carpetas y sus vectores. Van antes de los embeddings: cada resumen
/// es un fragmento más. Un fallo de Ollama pausa el trabajo (AEsperar); al reanudarlo se sigue por donde iba.
/// </summary>
procedure GenerarResumenesYUltraresumen(AGestor: TGestorTrabajos; AConexion: TFDConnection; ATrabajoId: Integer;
  const ATrabajo: TTrabajo; const AContinuar: TFunc<Boolean>; const AEsperar: TEsperarTrasError; var AError: string);
var
  LBase, LUltimo, LTotalActual: Integer;
  LElemento: string;
  LCompleta: Boolean;
begin
  if not ATrabajo.GenerarResumenes then
    TFasesTrabajo.Omitir(AConexion, ATrabajoId, TFasesTrabajo.Resumenes, Tr('desactivada en este trabajo'))
  else if not Assigned(AGestor.ProveedorChat) then
    TFasesTrabajo.Omitir(AConexion, ATrabajoId, TFasesTrabajo.Resumenes,
      Tr('ResumenesActivos=0 en MiGuguel.ini (o SemanticaActiva=0)'))
  else
  begin
    TFasesTrabajo.Iniciar(AConexion, ATrabajoId, TFasesTrabajo.Resumenes);
    TRepositorioTrabajos.ComenzarResumenes(AConexion, ATrabajoId);
    // El contador no vuelve a cero tras una pausa: LBase son los resúmenes hechos antes del último reintento.
    LBase := 0;
    LUltimo := 0;
    LTotalActual := 0;
    LElemento := '';
    LCompleta := EjecutarPasoConPausa(Tr('Resúmenes'), ATrabajoId, AEsperar, AError,
      procedure
      begin
        LBase := LBase + LUltimo;
        LUltimo := 0;
        TGeneradorResumenes.Generar(AConexion, AGestor.ProveedorChat, ATrabajoId, AContinuar,
          procedure(AProcesados, ATotal: Integer)
          begin
            LUltimo := AProcesados;
            LTotalActual := ATotal;
            TRepositorioTrabajos.ActualizarEmbeddings(AConexion, ATrabajoId, LBase + AProcesados, LBase + ATotal);
            TFasesTrabajo.Progreso(AConexion, ATrabajoId, TFasesTrabajo.Resumenes, LElemento, LBase + AProcesados, LBase + ATotal);
          end,
          procedure(AElemento: string)
          begin
            // Qué unidad (y qué tramo) está resumiendo ahora: es lo que enseña la columna «Elemento actual» del progreso.
            LElemento := AElemento;
            TFasesTrabajo.Progreso(AConexion, ATrabajoId, TFasesTrabajo.Resumenes, AElemento, LBase + LUltimo, LBase + LTotalActual);
          end);
      end);
    // Ultraresumen: resume cada carpeta a partir de los resúmenes de sus unidades, y así hasta el trabajo.
    if LCompleta then
      LCompleta := EjecutarPasoConPausa('Ultraresumen', ATrabajoId, AEsperar, AError,
        procedure
        begin
          TGeneradorUltraresumen.Generar(AConexion, AGestor.ProveedorChat, ATrabajoId, AContinuar,
            procedure(AProcesados, ATotal: Integer)
            begin
              TFasesTrabajo.Progreso(AConexion, ATrabajoId, TFasesTrabajo.Resumenes,
                Tr('ultraresumen de carpetas'), AProcesados, ATotal);
            end);
        end);
    // Vectores de los ultraresúmenes: permiten buscar carpetas por significado. Requiere embeddings activos.
    if LCompleta and Assigned(AGestor.Proveedor) then
      LCompleta := EjecutarPasoConPausa(Tr('Vectores de carpetas'), ATrabajoId, AEsperar, AError,
        procedure
        begin
          TVectoresCarpetas.Generar(AConexion, AGestor.Proveedor, ATrabajoId, AContinuar);
        end);
    if LCompleta then
      TFasesTrabajo.Terminar(AConexion, ATrabajoId, TFasesTrabajo.Resumenes)
    else
      TFasesTrabajo.Omitir(AConexion, ATrabajoId, TFasesTrabajo.Resumenes, TrF('error: %s', [AError]));
  end;
end;

/// <summary>Entidades de los documentos nuevos o cambiados. Como los resúmenes, van antes de los embeddings.</summary>
procedure ExtraerEntidadesDeDocumentos(AGestor: TGestorTrabajos; AConexion: TFDConnection; ATrabajoId: Integer;
  const ATrabajo: TTrabajo; const AContinuar: TFunc<Boolean>; const AEsperar: TEsperarTrasError; var AError: string);
var
  LBase, LUltimo: Integer;
begin
  if not ATrabajo.ExtraerEntidades then
    TFasesTrabajo.Omitir(AConexion, ATrabajoId, TFasesTrabajo.Entidades, Tr('desactivada en este trabajo'))
  else if not Assigned(AGestor.ProveedorEntidades) then
    TFasesTrabajo.Omitir(AConexion, ATrabajoId, TFasesTrabajo.Entidades,
      Tr('EntidadesActivas=0 en MiGuguel.ini (o SemanticaActiva=0)'))
  else
  begin
    TFasesTrabajo.Iniciar(AConexion, ATrabajoId, TFasesTrabajo.Entidades);
    LBase := 0;
    LUltimo := 0;
    if EjecutarPasoConPausa('Entidades', ATrabajoId, AEsperar, AError,
      procedure
      begin
        LBase := LBase + LUltimo;
        LUltimo := 0;
        TExtractorEntidades.Generar(AConexion, AGestor.ProveedorEntidades, ATrabajoId, AContinuar,
          procedure(ARuta: string; AProcesados, ATotal: Integer)
          begin
            LUltimo := AProcesados;
            TFasesTrabajo.Progreso(AConexion, ATrabajoId, TFasesTrabajo.Entidades, ARuta, LBase + AProcesados,
              LBase + ATotal);
          end);
      end) then
      TFasesTrabajo.Terminar(AConexion, ATrabajoId, TFasesTrabajo.Entidades)
    else
      TFasesTrabajo.Omitir(AConexion, ATrabajoId, TFasesTrabajo.Entidades, TrF('error: %s', [AError]));
  end;
end;

/// <summary>
/// Embeddings de los fragmentos nuevos. Si Ollama falla, el trabajo se pausa (AEsperar): los vectores ya guardados se
/// conservan y, al reanudarlo, solo se piden los que faltan.
/// </summary>
procedure GenerarEmbeddingsDeFragmentos(AGestor: TGestorTrabajos; AConexion: TFDConnection; ATrabajoId: Integer;
  const ATrabajo: TTrabajo; const AContinuar: TFunc<Boolean>; const AEsperar: TEsperarTrasError; var AError: string);
var
  LBase, LUltimo: Integer;
begin
  if not ATrabajo.GenerarEmbeddings then
    TFasesTrabajo.Omitir(AConexion, ATrabajoId, TFasesTrabajo.Embeddings, Tr('desactivados en este trabajo'))
  else if not Assigned(AGestor.Proveedor) then
    TFasesTrabajo.Omitir(AConexion, ATrabajoId, TFasesTrabajo.Embeddings, Tr('SemanticaActiva=0 en MiGuguel.ini'))
  else
  begin
    TFasesTrabajo.Iniciar(AConexion, ATrabajoId, TFasesTrabajo.Embeddings);
    TRepositorioTrabajos.ComenzarEmbeddings(AConexion, ATrabajoId);
    // El contador no vuelve a cero tras una pausa: LBase son los fragmentos hechos antes del último reintento.
    LBase := 0;
    LUltimo := 0;
    if EjecutarPasoConPausa('Embeddings', ATrabajoId, AEsperar, AError,
      procedure
      begin
        LBase := LBase + LUltimo;
        LUltimo := 0;
        TGeneradorEmbeddings.Generar(AConexion, AGestor.Proveedor, ATrabajoId, AContinuar,
          procedure(AProcesados, ATotal: Integer)
          begin
            LUltimo := AProcesados;
            TRepositorioTrabajos.ActualizarEmbeddings(AConexion, ATrabajoId, LBase + AProcesados, LBase + ATotal);
            TFasesTrabajo.Progreso(AConexion, ATrabajoId, TFasesTrabajo.Embeddings, '', LBase + AProcesados,
              LBase + ATotal);
          end);
      end) then
    begin
      // El generador vuelve sin error también al cancelar o pausar a mitad: entonces la fase no ha terminado.
      if AContinuar() then
        TFasesTrabajo.Terminar(AConexion, ATrabajoId, TFasesTrabajo.Embeddings)
      else
        TFasesTrabajo.CerrarEnCurso(AConexion, ATrabajoId, 'interrumpida');
    end
    else
      TFasesTrabajo.Omitir(AConexion, ATrabajoId, TFasesTrabajo.Embeddings, TrF('error: %s', [AError]));
  end;
end;

procedure THiloTrabajo.Execute;
var
  LConexion: TFDConnection;
  LTrabajo: TTrabajo;
  LContinuar: TFunc<Boolean>;
  LEsperar: TEsperarTrasError;
  LEstado, LError: string;
begin
  TBloqueos.FijarEtiqueta('indexar trabajo ' + IntToStr(FTrabajoId));
  // La indexación no debe competir con el resto del equipo: el hilo va con prioridad baja.
  Priority := tpLower;
  try
    LConexion := TFabricaConexiones.Conexion;
    try
      LTrabajo := TRepositorioTrabajos.Obtener(LConexion, FTrabajoId);
      TRepositorioTrabajos.MarcarInicio(LConexion, FTrabajoId);
      TFasesTrabajo.Reiniciar(LConexion, FTrabajoId);

      LContinuar :=
        function: Boolean
        begin
          Result := PuedeContinuar;
        end;

      // Un fallo del modelo no acaba el trabajo: lo deja pausado con el motivo hasta que se reanude o se cancele.
      LEsperar :=
        function(const AMensaje: string): Boolean
        begin
          FPausado := True;
          FEvento.ResetEvent;
          TRepositorioTrabajos.PausarPorError(LConexion, FTrabajoId, AMensaje);
          Result := PuedeContinuar;
          if Result then
            TRepositorioTrabajos.LimpiarError(LConexion, FTrabajoId);
        end;

      if LTrabajo.Tipo = TipoTrabajoParcelas then
      begin
        IndexarParcelas(LConexion, FTrabajoId, LTrabajo, LContinuar, FCancelado);
        Exit;
      end;

      LEstado := IndexarArchivos(LConexion, FTrabajoId, LTrabajo, LContinuar, FCancelado, LError);

      if not FCancelado then
        GenerarResumenesYUltraresumen(FGestor, LConexion, FTrabajoId, LTrabajo, LContinuar, LEsperar, LError);

      if not FCancelado then
        ExtraerEntidadesDeDocumentos(FGestor, LConexion, FTrabajoId, LTrabajo, LContinuar, LEsperar, LError);

      // Avisos a las sesiones suscritas a las unidades que han cambiado en esta indexación (van por el buzón).
      if not FCancelado then
      begin
        try
          TCoordinacion.AvisarCambios(FTrabajoId);
        except
          on E: Exception do
            LError := TrF('Avisos: %s', [E.Message]);
        end;
      end;

      if (not FCancelado) and Assigned(FGestor.DespuesDeIndexar) then
      begin
        try
          FGestor.DespuesDeIndexar(FTrabajoId);
        except
          on E: Exception do
            LError := TrF('Después de indexar: %s', [E.Message]);
        end;
      end;

      if not FCancelado then
        GenerarEmbeddingsDeFragmentos(FGestor, LConexion, FTrabajoId, LTrabajo, LContinuar, LEsperar, LError);

      // Si se canceló durante los embeddings, el trabajo queda cancelado y no terminado.
      if FCancelado then
        LEstado := EstadoCancelado;
      // Una fase que seguía en curso (cancelación o error) no se ha terminado: se marca como interrumpida.
      TFasesTrabajo.CerrarEnCurso(LConexion, FTrabajoId, 'interrumpida');
      TRepositorioTrabajos.MarcarFin(LConexion, FTrabajoId, LEstado, LError);
    except
      on EOperacionCancelada do
      begin
        // Se canceló mientras esperaba a Ollama: no es un fallo, el trabajo queda cancelado.
        TFasesTrabajo.CerrarEnCurso(LConexion, FTrabajoId, 'interrumpida');
        TRepositorioTrabajos.MarcarFin(LConexion, FTrabajoId, EstadoCancelado, '');
      end;
      on E: Exception do
      begin
        TFasesTrabajo.CerrarEnCurso(LConexion, FTrabajoId, TrF('interrumpida: %s', [E.Message]));
        TErrores.Registrar('indexado', FTrabajoId, '', E.Message);
        // Diagnóstico: dónde se lanzó la excepción. Con -GD el MiGuguel.map da los nombres; sin pila, se dice.
        // Va en una fila aparte para que el mensaje de arriba siga siendo el que se ve en el panel.
        if E.StackTrace <> '' then
          TErrores.Registrar('indexado', FTrabajoId, '', 'Pila de ' + E.ClassName + ': ' + Copy(E.StackTrace, 1, 3000))
        else
          TErrores.Registrar('indexado', FTrabajoId, '', 'Sin pila de ' + E.ClassName + ' (falta el MiGuguel.map junto al ejecutable)');
        TRepositorioTrabajos.MarcarFin(LConexion, FTrabajoId, EstadoError, E.Message);
      end;
    end;
  finally
    // Los ids de hilo se reutilizan: lo que se supiera de la cancelación de este hilo no debe afectar a otro.
    TLlamadasCancelables.Olvidar(ThreadID);
    // Aviso para las parejas: solo para trabajos visibles. RegistrarTrabajo no lanza excepciones.
    TGuguAvisos.TrabajoTerminado(FTrabajoId);
    FGestor.AlTerminarHilo(FTrabajoId);
  end;
end;

{ TGestorTrabajos }

constructor TGestorTrabajos.Create(AMaxSimultaneos: Integer);
begin
  inherited Create;
  FMaxSimultaneos := AMaxSimultaneos;
  FCerrojo := TCriticalSection.Create;
  FEnCola := TList<Integer>.Create;
  FActivos := TDictionary<Integer, THiloTrabajo>.Create;
  FTerminados := TObjectList<THiloTrabajo>.Create(True);
end;

destructor TGestorTrabajos.Destroy;
var
  LHilos: TArray<THiloTrabajo>;
  LHilo: THiloTrabajo;
begin
  // Cancela lo activo, vacía la cola y espera a que los hilos terminen antes de liberarlos.
  FCerrojo.Enter;
  try
    FEnCola.Clear;
    for LHilo in FActivos.Values do
      LHilo.Cancelar;
    LHilos := FActivos.Values.ToArray;
  finally
    FCerrojo.Leave;
  end;

  for LHilo in LHilos do
    LHilo.WaitFor;

  FCerrojo.Enter;
  try
    LiberarTerminados;
  finally
    FCerrojo.Leave;
  end;
  FTerminados.Free;
  FActivos.Free;
  FEnCola.Free;
  FCerrojo.Free;
  inherited;
end;

procedure TGestorTrabajos.Despachar;
var
  LId: Integer;
  LHilo: THiloTrabajo;
begin
  LiberarTerminados;
  while (FActivos.Count < FMaxSimultaneos) and (FEnCola.Count > 0) do
  begin
    LId := FEnCola[0];
    FEnCola.Delete(0);
    LHilo := THiloTrabajo.Create(Self, LId);
    FActivos.Add(LId, LHilo);
    LHilo.Start;
  end;
end;

procedure TGestorTrabajos.LiberarTerminados;
var
  I: Integer;
begin
  for I := Integer(FTerminados.Count) - 1 downto 0 do
    if FTerminados[I].Finished then
      FTerminados.Delete(I);
end;

function TGestorTrabajos.Activo(ATrabajoId: Integer; out AHilo: THiloTrabajo): Boolean;
begin
  Result := FActivos.TryGetValue(ATrabajoId, AHilo);
end;

function TGestorTrabajos.EnCola(ATrabajoId: Integer): Boolean;
begin
  Result := FEnCola.Contains(ATrabajoId);
end;

procedure TGestorTrabajos.Encolar(ATrabajoId: Integer);
var
  LConexion: TFDConnection;
  LHilo: THiloTrabajo;
begin
  LConexion := TFabricaConexiones.Conexion;
  FCerrojo.Enter;
  try
    if Activo(ATrabajoId, LHilo) or EnCola(ATrabajoId) then
      raise ETrabajoInvalido.Create(TrF('El trabajo %d ya está activo.', [ATrabajoId]));
    // Obtener valida que el trabajo existe antes de tocar la cola.
    TRepositorioTrabajos.Obtener(LConexion, ATrabajoId);
    TRepositorioTrabajos.CambiarEstado(LConexion, ATrabajoId, EstadoEnCola);
    FEnCola.Add(ATrabajoId);
    Despachar;
  finally
    FCerrojo.Leave;
  end;
end;
procedure TGestorTrabajos.Pausar(ATrabajoId: Integer);
var
  LConexion: TFDConnection;
  LHilo: THiloTrabajo;
begin
  LConexion := TFabricaConexiones.Conexion;
  FCerrojo.Enter;
  try
    if EnCola(ATrabajoId) then
      raise ETrabajoInvalido.Create(TrF('El trabajo %d está en cola: solo se puede cancelar.', [ATrabajoId]));
    if not Activo(ATrabajoId, LHilo) then
      raise ETrabajoInvalido.Create(TrF('El trabajo %d no está en ejecución.', [ATrabajoId]));
    if LHilo.Pausado then
      Exit;
    LHilo.Pausar;
    TRepositorioTrabajos.CambiarEstado(LConexion, ATrabajoId, EstadoPausado);
  finally
    FCerrojo.Leave;
  end;
end;

procedure TGestorTrabajos.Reanudar(ATrabajoId: Integer);
var
  LConexion: TFDConnection;
  LHilo: THiloTrabajo;
begin
  LConexion := TFabricaConexiones.Conexion;
  FCerrojo.Enter;
  try
    if not Activo(ATrabajoId, LHilo) or not LHilo.Pausado then
      raise ETrabajoInvalido.Create(TrF('El trabajo %d no está pausado.', [ATrabajoId]));
    LHilo.Reanudar;
    TRepositorioTrabajos.CambiarEstado(LConexion, ATrabajoId, EstadoEjecutando);
  finally
    FCerrojo.Leave;
  end;
end;

procedure TGestorTrabajos.Cancelar(ATrabajoId: Integer);
var
  LConexion: TFDConnection;
  LHilo: THiloTrabajo;
begin
  LConexion := TFabricaConexiones.Conexion;
  FCerrojo.Enter;
  try
    if EnCola(ATrabajoId) then
    begin
      // Nunca llegó a arrancar: se cancela sin hilo.
      FEnCola.Remove(ATrabajoId);
      TRepositorioTrabajos.CambiarEstado(LConexion, ATrabajoId, EstadoCancelado);
    end
    else if Activo(ATrabajoId, LHilo) then
      // El hilo escribe el estado 'cancelado' cuando el motor se detiene.
      LHilo.Cancelar
    else
      raise ETrabajoInvalido.Create(TrF('El trabajo %d no está activo.', [ATrabajoId]));
  finally
    FCerrojo.Leave;
  end;
end;

procedure TGestorTrabajos.PausarTodos;
var
  LIds: TArray<Integer>;
  LId: Integer;
begin
  // Se copian los ids con el cerrojo; Pausar lo toma por su cuenta.
  FCerrojo.Enter;
  try
    LIds := FActivos.Keys.ToArray;
  finally
    FCerrojo.Leave;
  end;
  for LId in LIds do
    Pausar(LId);
end;

procedure TGestorTrabajos.ReanudarTodos;
var
  LIds: TArray<Integer>;
  LId: Integer;
begin
  FCerrojo.Enter;
  try
    LIds := FActivos.Keys.ToArray;
  finally
    FCerrojo.Leave;
  end;
  for LId in LIds do
    Reanudar(LId);
end;

function TGestorTrabajos.EstaActivo(ATrabajoId: Integer): Boolean;
var
  LHilo: THiloTrabajo;
begin
  FCerrojo.Enter;
  try
    Result := EnCola(ATrabajoId) or Activo(ATrabajoId, LHilo);
  finally
    FCerrojo.Leave;
  end;
end;

function TGestorTrabajos.HayActivos: Boolean;
begin
  FCerrojo.Enter;
  try
    Result := (FEnCola.Count > 0) or (FActivos.Count > 0);
  finally
    FCerrojo.Leave;
  end;
end;

function TGestorTrabajos.Ocupados(out APausados: TArray<Integer>): TArray<Integer>;
var
  LOcupados, LPausados: TList<Integer>;
  LPar: TPair<Integer, THiloTrabajo>;
begin
  LOcupados := TList<Integer>.Create;
  LPausados := TList<Integer>.Create;
  try
    FCerrojo.Enter;
    try
      LOcupados.AddRange(FEnCola);
      for LPar in FActivos do
        if LPar.Value.Pausado then
          LPausados.Add(LPar.Key)
        else
          LOcupados.Add(LPar.Key);
    finally
      FCerrojo.Leave;
    end;
    APausados := LPausados.ToArray;
    Result := LOcupados.ToArray;
  finally
    LPausados.Free;
    LOcupados.Free;
  end;
end;

function TGestorTrabajos.Carga: Integer;
begin
  FCerrojo.Enter;
  try
    Result := Integer(FEnCola.Count) + Integer(FActivos.Count);
  finally
    FCerrojo.Leave;
  end;
end;

var
  GAvisoTerminado: TProc<Integer>;

procedure FijarAvisoTrabajoTerminado(AAviso: TProc<Integer>);
begin
  GAvisoTerminado := AAviso;
end;

procedure TGestorTrabajos.AlTerminarHilo(ATrabajoId: Integer);
var
  LHilo: THiloTrabajo;
begin
  if Assigned(GAvisoTerminado) then
    GAvisoTerminado(ATrabajoId);
  FCerrojo.Enter;
  try
    if FActivos.TryGetValue(ATrabajoId, LHilo) then
    begin
      FActivos.Remove(ATrabajoId);
      // Se libera más tarde (LiberarTerminados), cuando el hilo ya ha acabado de verdad.
      FTerminados.Add(LHilo);
    end;
    Despachar;
  finally
    FCerrojo.Leave;
  end;
end;

end.
