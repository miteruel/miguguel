// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Semantica.EvaluadorModelos;

// Evalúa varios modelos con el mismo archivo y los mismos prompts. Para cada modelo: 1) le dice «hola» (carga el modelo y se mide
// la carga aparte, para que la primera pregunta no cargue con ella), 2) le hace cada prompt, mandando el archivo por tramos si
// no cabe de una vez, y mide el tiempo de cada llamada con lo que dice Ollama, 3) lo descarga de memoria. Todo en segundo plano
// y con un tiempo máximo largo por llamada: cambiar de modelo tarda. Un fallo de un modelo no corta a los demás.
//
// Los prompts de hallazgos (los que se llaman «hallazgos.<algo>») piden un array JSON de errores con su cita: cada cita se
// comprueba contra el archivo y las que no existen cuentan como inventadas. Con eso se calcula el consenso: qué líneas señalan
// varios modelos a la vez, que es la mejor pista de cuáles son reales cuando no hay respuestas esperadas.

interface

uses
  System.SysUtils,
  MiGuguel.Datos.Evaluaciones,
  MiGuguel.Semantica.Interfaces;

type
  /// <summary>Crea el proveedor de chat de un modelo. Las pruebas ponen uno falso.</summary>
  TFabricaProveedorMedido = reference to function(const AModelo: string): IProveedorChatMedido;

  TInfoEvaluacion = record
    /// <summary>inactivo, en marcha, terminada, cancelada o detenida.</summary>
    Estado: string;
    EvaluacionId: Integer;
    Archivo: string;
    ModelosTotal: Integer;
    /// <summary>Modelo que se está evaluando (vacío si no hay ninguno en marcha).</summary>
    Modelo: string;
    /// <summary>Qué hace ahora: hola, o el prompt que está preguntando.</summary>
    Fase: string;
    /// <summary>Llamadas hechas y previstas (el «hola» no cuenta).</summary>
    Hechas: Integer;
    Previstas: Integer;
    Inicio: TDateTime;
    Fin: TDateTime;
    Error: string;
  end;

  /// <summary>Una línea que han señalado uno o varios modelos con el mismo prompt.</summary>
  TGrupoConsenso = record
    Prompt: string;
    /// <summary>La menor de las líneas agrupadas.</summary>
    Linea: Integer;
    Modelos: TArray<string>;
    Texto: string;
    Cita: string;
  end;

  /// <summary>Lo que le falta a un modelo para dar por hecha una evaluación.</summary>
  TPendienteModelo = record
    Modelo: string;
    /// <summary>True si ya tiene su «hola» bueno: al continuar solo se recarga el modelo, sin volver a anotarlo.</summary>
    HolaHecho: Boolean;
    /// <summary>Prompts sin resultado o cuyo resultado falló.</summary>
    Prompts: TArray<string>;
  end;

  TEvaluadorModelos = class sealed
  private
    class procedure LanzarHilo(AEvaluacionId: Integer; const ARuta: string; const AModelos, APrompts: TArray<string>;
      const AFabrica: TFabricaProveedorMedido; AMaxCaracteres: Integer; AConservarCargado, AContinuar: Boolean); static;
  public const
    /// <summary>Tokens que se dejan generar en el «hola»: lo justo para que el modelo se cargue y conteste.</summary>
    HolaMaxTokens = 8;
    /// <summary>Hallazgos de un modelo que se guardan por prompt (más es ruido).</summary>
    MaxHallazgosPorPrompt = 40;
    MaxModelos = 8;
    MaxPrompts = 4;
    /// <summary>Dos líneas señaladas a esta distancia o menos se tratan como la misma.</summary>
    DistanciaConsenso = 2;
  public
    /// <summary>Los prompts que piden hallazgos en JSON se llaman «hallazgos.algo».</summary>
    class function EsDeHallazgos(const APrompt: string): Boolean; static;
    /// <summary>Los modelos que tiene Ollama instalados (GET /api/tags). False con el motivo si no responde.</summary>
    class function ModelosInstalados(const AUrlOllama: string; out AModelos: TArray<string>; out AError: string): Boolean; static;
    /// <summary>
    /// Fábrica de proveedores de Ollama para evaluar: temperatura 0 y semilla fija (para que se repita), el contexto pedido y un
    /// tiempo de respuesta largo. Evalúa siempre por el chat nativo de Ollama, aunque ProveedorChat sea otro.
    /// </summary>
    class function FabricaOllama(const AUrlOllama: string; ATiempoRespuestaMs, AContexto: Integer): TFabricaProveedorMedido; static;
    /// <summary>Agrupa por prompt y por línea (con DistanciaConsenso) los hallazgos con cita válida. Los más respaldados primero.</summary>
    class function Consenso(const AHallazgos: TArray<THallazgoEvaluado>): TArray<TGrupoConsenso>; static;
    /// <summary>
    /// Hace la evaluación en el hilo que llama: lo que ejecuta el hilo de fondo. AEvaluacionId es el de Iniciar. Las pruebas la
    /// llaman directamente.
    /// </summary>
    class procedure Correr(AEvaluacionId: Integer; const ARuta: string; const AModelos, APrompts: TArray<string>;
      const AFabrica: TFabricaProveedorMedido; AMaxCaracteres: Integer; AConservarCargado: Boolean;
      AContinuar: Boolean = False); static;
    /// <summary>
    /// Lo que falta de una evaluación: por modelo, si le falta el «hola» y qué prompts no tienen resultado o tuvieron un error.
    /// Solo salen los modelos con algo pendiente.
    /// </summary>
    class function PendienteDe(const AEvaluacion: TEvaluacion): TArray<TPendienteModelo>; static;
    /// <summary>Cuántos pasos le faltan (un «hola» o un prompt por modelo). 0 si está completa o no existe.</summary>
    class function Pendientes(AEvaluacionId: Integer): Integer; static;
    /// <summary>
    /// Continúa una evaluación cortada (interrumpida, cancelada, detenida o con errores): hace solo lo que falta o falló, con los
    /// mismos modelos y prompts, y lo anota en la misma evaluación. False con el motivo si hay otra en marcha, si el archivo ya no
    /// existe o cambió desde que se lanzó (los resultados no serían comparables) o si no queda nada pendiente.
    /// </summary>
    class function Continuar(AEvaluacionId: Integer; const AFabrica: TFabricaProveedorMedido; AMaxCaracteres: Integer;
      AConservarCargado: Boolean; out AMotivo: string): Boolean; static;
    /// <summary>
    /// Abre la evaluación y la lanza en segundo plano. False con el motivo si ya hay una en marcha, si el archivo no existe o
    /// si faltan modelos o prompts válidos.
    /// </summary>
    class function Iniciar(ATrabajoId: Integer; const ARuta: string; const AModelos, APrompts: TArray<string>;
      const AFabrica: TFabricaProveedorMedido; AMaxCaracteres, AContexto: Integer; AConservarCargado: Boolean;
      out AEvaluacionId: Integer; out AMotivo: string): Boolean; static;
    class function Info: TInfoEvaluacion; static;
    class function EnMarcha: Boolean; static;
    /// <summary>
    /// El estado de una evaluación para mostrarlo: el guardado, salvo una «en marcha» que no es la que se está ejecutando ahora,
    /// que es una «interrumpida» (el servidor se reinició y todavía no se había cerrado en la base).
    /// </summary>
    class function EstadoVisible(const AEvaluacion: TEvaluacion): string; static;
    /// <summary>Pide parar y aborta la llamada en curso: se conserva lo que ya se midió.</summary>
    class procedure Parar; static;
    /// <summary>Espera a que acabe el hilo. True si acabó antes del plazo.</summary>
    class function Esperar(AMilisegundos: Cardinal): Boolean; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Hash,
  System.IOUtils,
  System.JSON,
  System.Net.HttpClient,
  System.StrUtils,
  System.SyncObjs,
  MiGuguel.Datos.Hallazgos,
  MiGuguel.Nucleo.Cancelacion,
  MiGuguel.Semantica.HallazgosIA,
  MiGuguel.Semantica.OllamaChat,
  MiGuguel.Semantica.Prompts;

var
  GCerrojo: TCriticalSection;
  GInfo: TInfoEvaluacion;
  GParar: Boolean;
  GHilo: TThread;
  GIdHilo: TThreadID;

procedure PonerFase(const AModelo, AFase: string);
begin
  GCerrojo.Enter;
  try
    GInfo.Modelo := AModelo;
    GInfo.Fase := AFase;
  finally
    GCerrojo.Leave;
  end;
end;

function PararPedido: Boolean;
begin
  GCerrojo.Enter;
  try
    Result := GParar;
  finally
    GCerrojo.Leave;
  end;
end;

function HashDeArchivo(const ARuta: string): string;
var
  LHash: THashSHA2;
begin
  LHash := THashSHA2.Create;
  LHash.Update(TFile.ReadAllBytes(ARuta));
  Result := LowerCase(LHash.HashAsString);
end;

class function TEvaluadorModelos.EsDeHallazgos(const APrompt: string): Boolean;
begin
  Result := StartsText('hallazgos.', APrompt);
end;

class function TEvaluadorModelos.ModelosInstalados(const AUrlOllama: string; out AModelos: TArray<string>;
  out AError: string): Boolean;
var
  LCliente: THTTPClient;
  LJson: TJSONValue;
  LLista: TJSONValue;
  LItem: TJSONValue;
  LNombres: TList<string>;
begin
  Result := False;
  AModelos := nil;
  AError := '';
  LNombres := TList<string>.Create;
  LCliente := THTTPClient.Create;
  try
    LCliente.ConnectionTimeout := 5000;
    LCliente.ResponseTimeout := 10000;
    try
      LJson := TJSONObject.ParseJSONValue(LCliente.Get(AUrlOllama.TrimRight(['/']) + '/api/tags').ContentAsString);
    except
      on E: Exception do
      begin
        AError := TrF('Ollama no responde en %s: %s', [AUrlOllama, E.Message]);
        Exit;
      end;
    end;
    try
      if LJson is TJSONObject then
      begin
        LLista := TJSONObject(LJson).GetValue('models');
        if LLista is TJSONArray then
          for LItem in TJSONArray(LLista) do
            if (LItem is TJSONObject) and (TJSONObject(LItem).GetValue('name') <> nil) then
              LNombres.Add(TJSONObject(LItem).GetValue('name').Value);
      end;
    finally
      LJson.Free;
    end;
    LNombres.Sort;
    AModelos := LNombres.ToArray;
    Result := True;
  finally
    LCliente.Free;
    LNombres.Free;
  end;
end;

class function TEvaluadorModelos.FabricaOllama(const AUrlOllama: string; ATiempoRespuestaMs,
  AContexto: Integer): TFabricaProveedorMedido;
begin
  Result := function(const AModelo: string): IProveedorChatMedido
    var
      LProveedor: TProveedorOllamaChat;
    begin
      LProveedor := TProveedorOllamaChat.Create(AUrlOllama, AModelo, True, ATiempoRespuestaMs, AContexto);
      LProveedor.Temperatura := 0;
      LProveedor.Semilla := 42;
      // Si se agota el tiempo, el error dice qué clave subir: la de las evaluaciones, no la del chat.
      LProveedor.ClaveTiempo := 'EvaluacionTiempoSegundos';
      Result := LProveedor;
    end;
end;

class function TEvaluadorModelos.Consenso(const AHallazgos: TArray<THallazgoEvaluado>): TArray<TGrupoConsenso>;
var
  LValidos: TList<THallazgoEvaluado>;
  LGrupos: TList<TGrupoConsenso>;
  LHallazgo: THallazgoEvaluado;
  LGrupo: TGrupoConsenso;
  LUltimaLinea: Integer;
  LEnGrupo: Boolean;
  LModelo: string;
  LYa: Boolean;
begin
  LValidos := TList<THallazgoEvaluado>.Create;
  LGrupos := TList<TGrupoConsenso>.Create;
  try
    for LHallazgo in AHallazgos do
      if LHallazgo.Valida then
        LValidos.Add(LHallazgo);
    LValidos.Sort(TComparer<THallazgoEvaluado>.Construct(
      function(const A, B: THallazgoEvaluado): Integer
      begin
        Result := CompareStr(A.Prompt, B.Prompt);
        if Result = 0 then
          Result := A.Linea - B.Linea;
        if Result = 0 then
          Result := CompareStr(A.Modelo, B.Modelo);
      end));
    LEnGrupo := False;
    LUltimaLinea := 0;
    LGrupo := Default(TGrupoConsenso);
    for LHallazgo in LValidos do
    begin
      if LEnGrupo and (LHallazgo.Prompt = LGrupo.Prompt) and (LHallazgo.Linea - LUltimaLinea <= DistanciaConsenso) then
      begin
        LYa := False;
        for LModelo in LGrupo.Modelos do
          if LModelo = LHallazgo.Modelo then
            LYa := True;
        if not LYa then
          LGrupo.Modelos := LGrupo.Modelos + [LHallazgo.Modelo];
        LUltimaLinea := LHallazgo.Linea;
        Continue;
      end;
      if LEnGrupo then
        LGrupos.Add(LGrupo);
      LGrupo := Default(TGrupoConsenso);
      LGrupo.Prompt := LHallazgo.Prompt;
      LGrupo.Linea := LHallazgo.Linea;
      LGrupo.Modelos := [LHallazgo.Modelo];
      LGrupo.Texto := LHallazgo.Texto;
      LGrupo.Cita := LHallazgo.Cita;
      LUltimaLinea := LHallazgo.Linea;
      LEnGrupo := True;
    end;
    if LEnGrupo then
      LGrupos.Add(LGrupo);
    LGrupos.Sort(TComparer<TGrupoConsenso>.Construct(
      function(const A, B: TGrupoConsenso): Integer
      begin
        Result := CompareStr(A.Prompt, B.Prompt);
        if Result = 0 then
          Result := Integer(Length(B.Modelos)) - Integer(Length(A.Modelos));
        if Result = 0 then
          Result := A.Linea - B.Linea;
      end));
    Result := LGrupos.ToArray;
  finally
    LGrupos.Free;
    LValidos.Free;
  end;
end;

/// <summary>Una pregunta de un prompt a un modelo: una o varias llamadas, medidas y anotadas con sus hallazgos.</summary>
procedure PreguntarPrompt(AEvaluacionId: Integer; const AProveedor: IProveedorChatMedido; const AModelo, APrompt: string;
  const ALineas: TArray<string>; const ATexto: string; const ATrozos: TArray<TTrozoCodigo>; const AUnidad: string;
  AMaxCaracteres: Integer; var AHechas: Integer; out AFalloGeneral: Boolean);
var
  LResultado: TResultadoEvaluacion;
  LHallazgos: TList<THallazgoEvaluado>;
  LEvaluado: THallazgoEvaluado;
  LDelModelo: TArray<THallazgoDeModelo>;
  LItem: THallazgoDeModelo;
  LMedidas: TMedidasChat;
  LSistema, LUsuario, LRespuesta, LTexto: string;
  LTrozo: TTrozoCodigo;
  LLlamadas: TArray<string>;
  LLinea, I: Integer;
  LDeHallazgos: Boolean;
begin
  AFalloGeneral := False;
  LResultado := Default(TResultadoEvaluacion);
  LResultado.EvaluacionId := AEvaluacionId;
  LResultado.Modelo := AModelo;
  LResultado.Prompt := APrompt;
  LResultado.Tipo := 'pregunta';
  LHallazgos := TList<THallazgoEvaluado>.Create;
  try
    LDeHallazgos := TEvaluadorModelos.EsDeHallazgos(APrompt);
    LSistema := TCatalogoPrompts.Texto(APrompt);
    // Un prompt de hallazgos recibe el código numerado por tramos; cualquier otro, el principio del texto.
    if LDeHallazgos then
    begin
      SetLength(LLlamadas, Length(ATrozos));
      for I := 0 to Integer(High(ATrozos)) do
      begin
        LTrozo := ATrozos[I];
        LLlamadas[I] := 'Unidad: ' + AUnidad + IfThen(Length(ATrozos) > 1, ' (líneas ' + IntToStr(LTrozo.Inicio) + ' a ' +
          IntToStr(LTrozo.Fin) + ' de ' + IntToStr(Length(ALineas)) + '; solo este tramo)', '') + sLineBreak +
          'Código con el número de cada línea:' + sLineBreak + LTrozo.Texto;
      end;
    end
    else
    begin
      SetLength(LLlamadas, 1);
      LLlamadas[0] := Copy(ATexto, 1, AMaxCaracteres);
    end;
    LResultado.Tramos := Integer(Length(LLlamadas));
    LTexto := '';
    for I := 0 to Integer(High(LLlamadas)) do
    begin
      if PararPedido then
        Break;
      LUsuario := LLlamadas[I];
      try
        LRespuesta := AProveedor.ResponderMedido(LSistema, LUsuario, 0, LMedidas);
      except
        on EOperacionCancelada do
          raise;
        on E: Exception do
        begin
          // Un fallo del proveedor (tiempo agotado, modelo que no responde) deja lo medido hasta aquí y para los prompts de este modelo.
          LResultado.Error := E.Message;
          AFalloGeneral := True;
          Break;
        end;
      end;
      Inc(AHechas);
      GCerrojo.Enter;
      try
        GInfo.Hechas := AHechas;
      finally
        GCerrojo.Leave;
      end;
      LResultado.EsperaS := LResultado.EsperaS + LMedidas.EsperaS;
      LResultado.CargaS := LResultado.CargaS + LMedidas.CargaS;
      LResultado.EntradaTok := LResultado.EntradaTok + LMedidas.EntradaTok;
      LResultado.EntradaS := LResultado.EntradaS + LMedidas.EntradaS;
      LResultado.SalidaTok := LResultado.SalidaTok + LMedidas.SalidaTok;
      LResultado.SalidaS := LResultado.SalidaS + LMedidas.SalidaS;
      LResultado.Pensamiento := LResultado.Pensamiento + LMedidas.CaracteresPensamiento;
      if (LResultado.RazonFin = '') or (LMedidas.RazonFin <> 'stop') then
        LResultado.RazonFin := LMedidas.RazonFin;
      if Trim(LRespuesta) = '' then
        Inc(LResultado.Vacias);
      if Length(LLlamadas) > 1 then
        LTexto := LTexto + '--- tramo ' + IntToStr(I + 1) + ' de ' + IntToStr(Length(LLlamadas)) + ' ---' + sLineBreak;
      LTexto := LTexto + LRespuesta + sLineBreak;
      if LDeHallazgos then
      begin
        LDelModelo := THallazgosIA.Parsear(LRespuesta);
        for LItem in LDelModelo do
        begin
          Inc(LResultado.Hallazgos);
          LEvaluado := Default(THallazgoEvaluado);
          LEvaluado.EvaluacionId := AEvaluacionId;
          LEvaluado.Modelo := AModelo;
          LEvaluado.Prompt := APrompt;
          LEvaluado.Tipo := LItem.Tipo;
          LEvaluado.Severidad := LItem.Severidad;
          LEvaluado.Texto := LItem.Texto;
          LEvaluado.Valida := THallazgosIA.LocalizarCita(ALineas, LItem.Cita, LItem.Linea, LLinea);
          if LEvaluado.Valida then
          begin
            Inc(LResultado.Validos);
            LEvaluado.Linea := LLinea;
            LEvaluado.Cita := Trim(ALineas[LLinea - 1]);
          end
          else
          begin
            Inc(LResultado.Inventados);
            LEvaluado.Linea := LItem.Linea;
            LEvaluado.Cita := LItem.Cita;
          end;
          if LHallazgos.Count < TEvaluadorModelos.MaxHallazgosPorPrompt then
            LHallazgos.Add(LEvaluado);
        end;
      end;
    end;
    LResultado.Respuesta := LTexto;
    TEvaluaciones.GuardarResultado(LResultado, LHallazgos.ToArray);
  finally
    LHallazgos.Free;
  end;
end;

/// <summary>Los elementos de una lista separada por comas, recortados y sin vacíos.</summary>
function SepararLista(const ALista: string): TArray<string>;
var
  LElemento: string;
  LLista: TList<string>;
begin
  LLista := TList<string>.Create;
  try
    for LElemento in ALista.Split([',']) do
      if Trim(LElemento) <> '' then
        LLista.Add(Trim(LElemento));
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

/// <summary>Llamadas al modelo que hace un conjunto de prompts: una por tramo en los de hallazgos y una en los demás.</summary>
function LlamadasDe(const APrompts: TArray<string>; ATramos: Integer): Integer;
var
  LPrompt: string;
begin
  Result := 0;
  for LPrompt in APrompts do
    if TEvaluadorModelos.EsDeHallazgos(LPrompt) then
      Inc(Result, ATramos)
    else
      Inc(Result);
end;

/// <summary>Todos los modelos con todos los prompts por hacer: lo que se evalúa en una evaluación nueva.</summary>
function TodoPendiente(const AModelos, APrompts: TArray<string>): TArray<TPendienteModelo>;
var
  I: Integer;
begin
  SetLength(Result, Length(AModelos));
  for I := 0 to Integer(High(AModelos)) do
  begin
    Result[I].Modelo := AModelos[I];
    Result[I].HolaHecho := False;
    Result[I].Prompts := APrompts;
  end;
end;

class function TEvaluadorModelos.PendienteDe(const AEvaluacion: TEvaluacion): TArray<TPendienteModelo>;
var
  LResultados: TArray<TResultadoEvaluacion>;
  LResultado: TResultadoEvaluacion;
  LModelo, LPrompt: string;
  LPendiente: TPendienteModelo;
  LPrompts: TList<string>;
  LLista: TList<TPendienteModelo>;
  LHecho: Boolean;
begin
  LResultados := TEvaluaciones.Resultados(AEvaluacion.Id);
  LLista := TList<TPendienteModelo>.Create;
  LPrompts := TList<string>.Create;
  try
    for LModelo in SepararLista(AEvaluacion.Modelos) do
    begin
      LPendiente := Default(TPendienteModelo);
      LPendiente.Modelo := LModelo;
      for LResultado in LResultados do
        if (LResultado.Modelo = LModelo) and (LResultado.Tipo = 'hola') and (LResultado.Error = '') then
          LPendiente.HolaHecho := True;
      LPrompts.Clear;
      for LPrompt in SepararLista(AEvaluacion.Prompts) do
      begin
        LHecho := False;
        for LResultado in LResultados do
          if (LResultado.Modelo = LModelo) and (LResultado.Tipo = 'pregunta') and (LResultado.Prompt = LPrompt) and
            (LResultado.Error = '') then
            LHecho := True;
        if not LHecho then
          LPrompts.Add(LPrompt);
      end;
      LPendiente.Prompts := LPrompts.ToArray;
      if (not LPendiente.HolaHecho) or (Length(LPendiente.Prompts) > 0) then
        LLista.Add(LPendiente);
    end;
    Result := LLista.ToArray;
  finally
    LPrompts.Free;
    LLista.Free;
  end;
end;

class function TEvaluadorModelos.Pendientes(AEvaluacionId: Integer): Integer;
var
  LEvaluacion: TEvaluacion;
  LPendiente: TPendienteModelo;
begin
  Result := 0;
  if not TEvaluaciones.Obtener(AEvaluacionId, LEvaluacion) then
    Exit;
  for LPendiente in PendienteDe(LEvaluacion) do
  begin
    Inc(Result, Integer(Length(LPendiente.Prompts)));
    if not LPendiente.HolaHecho then
      Inc(Result);
  end;
end;

class procedure TEvaluadorModelos.Correr(AEvaluacionId: Integer; const ARuta: string; const AModelos, APrompts: TArray<string>;
  const AFabrica: TFabricaProveedorMedido; AMaxCaracteres: Integer; AConservarCargado: Boolean; AContinuar: Boolean);
var
  LLineas: TArray<string>;
  LTexto, LEstado, LError, LModelo, LPrompt, LUnidad: string;
  LPendientes: TArray<TPendienteModelo>;
  LPendiente: TPendienteModelo;
  LEvaluacion: TEvaluacion;
  LTrozos: TArray<TTrozoCodigo>;
  LProveedor: IProveedorChatMedido;
  LMedidas: TMedidasChat;
  LResultado: TResultadoEvaluacion;
  LHechas, LPorModelo: Integer;
  LFallo: Boolean;
begin
  LEstado := 'terminada';
  LError := '';
  LHechas := 0;
  try
    try
      LLineas := TFile.ReadAllLines(ARuta);
      LTexto := TFile.ReadAllText(ARuta);
    except
      on E: Exception do
      begin
        LEstado := 'detenida';
        LError := TrF('No se pudo leer el archivo: %s', [E.Message]);
        Exit;
      end;
    end;
    LUnidad := THallazgos.UnidadDe(ARuta);
    LTrozos := THallazgosIA.Trocear(LLineas, AMaxCaracteres);
    if Length(LTrozos) > THallazgosIA.MaxTrozos then
      SetLength(LTrozos, THallazgosIA.MaxTrozos);
    // Qué hay que hacer: todo, o al continuar solo lo que falta o falló. Un prompt de hallazgos hace una llamada por tramo.
    if AContinuar and TEvaluaciones.Obtener(AEvaluacionId, LEvaluacion) then
      LPendientes := PendienteDe(LEvaluacion)
    else
      LPendientes := TodoPendiente(AModelos, APrompts);
    LHechas := 0;
    LPorModelo := 0;
    for LPendiente in LPendientes do
      Inc(LPorModelo, LlamadasDe(LPendiente.Prompts, Integer(Length(LTrozos))));
    GCerrojo.Enter;
    try
      GInfo.Previstas := LPorModelo;
    finally
      GCerrojo.Leave;
    end;

    for LPendiente in LPendientes do
    begin
      LModelo := LPendiente.Modelo;
      LPorModelo := LlamadasDe(LPendiente.Prompts, Integer(Length(LTrozos)));
      if PararPedido then
      begin
        LEstado := 'cancelada';
        Break;
      end;
      LProveedor := nil;
      try
        try
          PonerFase(LModelo, 'hola');
          LProveedor := AFabrica(LModelo);
          LResultado := Default(TResultadoEvaluacion);
          LResultado.EvaluacionId := AEvaluacionId;
          LResultado.Modelo := LModelo;
          LResultado.Tipo := 'hola';
          LResultado.Tramos := 1;
          LFallo := False;
          try
            LResultado.Respuesta := LProveedor.ResponderMedido('', 'hola', HolaMaxTokens, LMedidas);
            LResultado.EsperaS := LMedidas.EsperaS;
            LResultado.CargaS := LMedidas.CargaS;
            LResultado.EntradaTok := LMedidas.EntradaTok;
            LResultado.EntradaS := LMedidas.EntradaS;
            LResultado.SalidaTok := LMedidas.SalidaTok;
            LResultado.SalidaS := LMedidas.SalidaS;
            LResultado.RazonFin := LMedidas.RazonFin;
            LResultado.Pensamiento := LMedidas.CaracteresPensamiento;
          except
            on EOperacionCancelada do
              raise;
            on E: Exception do
            begin
              LResultado.Error := E.Message;
              LFallo := True;
            end;
          end;
          // Al continuar, si el modelo ya tenía su «hola» bueno solo se ha recargado: no se anota otro. Si no lo tenía, o ahora falla,
          // el nuevo sustituye al anterior.
          if (not LPendiente.HolaHecho) or LFallo then
          begin
            if AContinuar then
              TEvaluaciones.BorrarResultado(AEvaluacionId, LModelo, '', 'hola');
            TEvaluaciones.GuardarResultado(LResultado, nil);
          end;
          if LFallo then
          begin
            // Un modelo que no carga no recibe preguntas: se salta y se sigue con el siguiente. Sus llamadas no se harán.
            Inc(LHechas, LPorModelo);
            GCerrojo.Enter;
            try
              GInfo.Hechas := LHechas;
            finally
              GCerrojo.Leave;
            end;
            Continue;
          end;
          for LPrompt in LPendiente.Prompts do
          begin
            if PararPedido then
            begin
              LEstado := 'cancelada';
              Break;
            end;
            PonerFase(LModelo, LPrompt);
            if AContinuar then
              TEvaluaciones.BorrarResultado(AEvaluacionId, LModelo, LPrompt, 'pregunta');
            PreguntarPrompt(AEvaluacionId, LProveedor, LModelo, LPrompt, LLineas, LTexto, LTrozos, LUnidad, AMaxCaracteres,
              LHechas, LFallo);
            if LFallo then
              Break;
          end;
        except
          on EOperacionCancelada do
            LEstado := 'cancelada';
        end;
      finally
        if (LProveedor <> nil) and not AConservarCargado then
          try
            // Si se paró, el hilo está marcado como cancelado y Descargar no saldría: se le quita la marca para poder descargar.
            TLlamadasCancelables.Olvidar(TThread.CurrentThread.ThreadID);
            LProveedor.Descargar;
          except
            on Exception do
              ;
          end;
      end;
      if LEstado = 'cancelada' then
        Break;
    end;
  finally
    TEvaluaciones.Terminar(AEvaluacionId, LEstado, LError);
    GCerrojo.Enter;
    try
      GInfo.Estado := LEstado;
      GInfo.Error := LError;
      GInfo.Fin := Now;
      GInfo.Modelo := '';
      GInfo.Fase := '';
    finally
      GCerrojo.Leave;
    end;
  end;
end;

class function TEvaluadorModelos.Iniciar(ATrabajoId: Integer; const ARuta: string; const AModelos, APrompts: TArray<string>;
  const AFabrica: TFabricaProveedorMedido; AMaxCaracteres, AContexto: Integer; AConservarCargado: Boolean;
  out AEvaluacionId: Integer; out AMotivo: string): Boolean;
var
  LModelos, LPrompts: TList<string>;
  LValor, LIds: string;
  LIdsConocidos: TArray<string>;
  LConocido: Boolean;
  LModelosLista, LPromptsLista: TArray<string>;
  LHash: string;
begin
  Result := False;
  AEvaluacionId := 0;
  AMotivo := '';
  if EnMarcha then
  begin
    AMotivo := TrF('Ya hay una evaluación en marcha (%s).', [Info.Archivo]);
    Exit;
  end;
  if (ARuta = '') or not TFile.Exists(ARuta) then
  begin
    AMotivo := Tr('El archivo no existe en disco.');
    Exit;
  end;
  LModelos := TList<string>.Create;
  LPrompts := TList<string>.Create;
  try
    for LValor in AModelos do
      if (Trim(LValor) <> '') and not LModelos.Contains(Trim(LValor)) then
        LModelos.Add(Trim(LValor));
    LIdsConocidos := TCatalogoPrompts.Ids;
    for LValor in APrompts do
    begin
      LConocido := False;
      for LIds in LIdsConocidos do
        if LIds = Trim(LValor) then
          LConocido := True;
      if not LConocido then
      begin
        AMotivo := TrF('No existe el prompt «%s».', [LValor]);
        Exit;
      end;
      if not LPrompts.Contains(Trim(LValor)) then
        LPrompts.Add(Trim(LValor));
    end;
    if (LModelos.Count = 0) or (LModelos.Count > MaxModelos) then
    begin
      AMotivo := TrF('Indica entre 1 y %d modelos.', [MaxModelos]);
      Exit;
    end;
    if (LPrompts.Count = 0) or (LPrompts.Count > MaxPrompts) then
    begin
      AMotivo := TrF('Indica entre 1 y %d prompts.', [MaxPrompts]);
      Exit;
    end;
    LModelosLista := LModelos.ToArray;
    LPromptsLista := LPrompts.ToArray;
  finally
    LPrompts.Free;
    LModelos.Free;
  end;

  LHash := HashDeArchivo(ARuta);
  AEvaluacionId := TEvaluaciones.Crear(ATrabajoId, ARuta, THallazgos.UnidadDe(ARuta), LHash, string.Join(',', LModelosLista),
    string.Join(',', LPromptsLista), AContexto);
  LanzarHilo(AEvaluacionId, ARuta, LModelosLista, LPromptsLista, AFabrica, AMaxCaracteres, AConservarCargado, False);
  Result := True;
end;

class procedure TEvaluadorModelos.LanzarHilo(AEvaluacionId: Integer; const ARuta: string; const AModelos, APrompts: TArray<string>;
  const AFabrica: TFabricaProveedorMedido; AMaxCaracteres: Integer; AConservarCargado, AContinuar: Boolean);
var
  LId: Integer;
begin
  LId := AEvaluacionId;
  GCerrojo.Enter;
  try
    GInfo := Default(TInfoEvaluacion);
    GInfo.Estado := 'en marcha';
    GInfo.EvaluacionId := AEvaluacionId;
    GInfo.Archivo := ExtractFileName(ARuta);
    GInfo.ModelosTotal := Integer(Length(AModelos));
    GInfo.Inicio := Now;
    GParar := False;
  finally
    GCerrojo.Leave;
  end;
  GHilo := TThread.CreateAnonymousThread(
    procedure
    begin
      GIdHilo := TThread.CurrentThread.ThreadID;
      try
        try
          Correr(LId, ARuta, AModelos, APrompts, AFabrica, AMaxCaracteres, AConservarCargado, AContinuar);
        except
          on E: Exception do
          begin
            // Correr ya deja anotado su estado; esto solo cubre un fallo que se le escapara.
            TEvaluaciones.Terminar(LId, 'detenida', E.Message);
            GCerrojo.Enter;
            try
              GInfo.Estado := 'detenida';
              GInfo.Error := E.Message;
              GInfo.Fin := Now;
            finally
              GCerrojo.Leave;
            end;
          end;
        end;
      finally
        GIdHilo := 0;
        // La marca de cancelado es del id del hilo: se quita para que otro hilo con el mismo id no nazca cancelado.
        TLlamadasCancelables.Olvidar(TThread.CurrentThread.ThreadID);
      end;
    end);
  GHilo.FreeOnTerminate := True;
  GHilo.Start;
end;

class function TEvaluadorModelos.Continuar(AEvaluacionId: Integer; const AFabrica: TFabricaProveedorMedido;
  AMaxCaracteres: Integer; AConservarCargado: Boolean; out AMotivo: string): Boolean;
var
  LEvaluacion: TEvaluacion;
begin
  Result := False;
  AMotivo := '';
  if EnMarcha then
  begin
    AMotivo := TrF('Ya hay una evaluación en marcha (%s).', [Info.Archivo]);
    Exit;
  end;
  if not TEvaluaciones.Obtener(AEvaluacionId, LEvaluacion) then
  begin
    AMotivo := Tr('No existe esa evaluación.');
    Exit;
  end;
  if (LEvaluacion.Ruta = '') or not TFile.Exists(LEvaluacion.Ruta) then
  begin
    AMotivo := Tr('El archivo ya no existe en disco.');
    Exit;
  end;
  if (LEvaluacion.HashArchivo <> '') and (HashDeArchivo(LEvaluacion.Ruta) <> LEvaluacion.HashArchivo) then
  begin
    AMotivo := Tr('El archivo ha cambiado desde que se lanzó esta evaluación: los resultados no serían comparables. Lanza una nueva.');
    Exit;
  end;
  if Length(PendienteDe(LEvaluacion)) = 0 then
  begin
    AMotivo := Tr('No queda nada pendiente: todos los modelos tienen todos sus resultados.');
    Exit;
  end;
  TEvaluaciones.Reabrir(AEvaluacionId);
  LanzarHilo(AEvaluacionId, LEvaluacion.Ruta, SepararLista(LEvaluacion.Modelos), SepararLista(LEvaluacion.Prompts), AFabrica,
    AMaxCaracteres, AConservarCargado, True);
  Result := True;
end;

class function TEvaluadorModelos.Info: TInfoEvaluacion;
begin
  GCerrojo.Enter;
  try
    Result := GInfo;
  finally
    GCerrojo.Leave;
  end;
  if Result.Estado = '' then
    Result.Estado := 'inactivo';
end;

class function TEvaluadorModelos.EstadoVisible(const AEvaluacion: TEvaluacion): string;
begin
  Result := AEvaluacion.Estado;
  if (Result = 'en marcha') and not (EnMarcha and (Info.EvaluacionId = AEvaluacion.Id)) then
    Result := 'interrumpida';
end;

class function TEvaluadorModelos.EnMarcha: Boolean;
begin
  GCerrojo.Enter;
  try
    Result := GInfo.Estado = 'en marcha';
  finally
    GCerrojo.Leave;
  end;
end;

class procedure TEvaluadorModelos.Parar;
var
  LId: TThreadID;
begin
  GCerrojo.Enter;
  try
    // Sin nada en marcha no se marca: la parada se quedaría puesta y la siguiente evaluación nacería cancelada.
    if GInfo.Estado <> 'en marcha' then
      Exit;
    GParar := True;
    LId := GIdHilo;
  finally
    GCerrojo.Leave;
  end;
  // La llamada en curso puede tardar minutos: se aborta para que parar sea inmediato.
  if LId <> 0 then
    TLlamadasCancelables.CancelarHilo(LId);
end;

class function TEvaluadorModelos.Esperar(AMilisegundos: Cardinal): Boolean;
begin
  Result := not EnMarcha;
  while (not Result) and (AMilisegundos > 0) do
  begin
    Sleep(20);
    if AMilisegundos > 20 then
      Dec(AMilisegundos, 20)
    else
      AMilisegundos := 0;
    Result := not EnMarcha;
  end;
end;

initialization
  GCerrojo := TCriticalSection.Create;

finalization
  GCerrojo.Free;

end.
