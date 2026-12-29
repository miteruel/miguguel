// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Perfil;

interface

uses
  System.SysUtils;

type
  /// <summary>Un archivo analizado y el tiempo que le costó.</summary>
  TArchivoLento = record
    Ruta: string;
    Milisegundos: Double;
  end;

  /// <summary>Estadística acumulada de una clave medida con TPerfil.Medir o TPerfil.Tarea.</summary>
  TEstadisticaPerfil = record
    Clave: string;
    Llamadas: Int64;
    TotalMs: Double;
    MaximoMs: Double;
    UltimaMs: Double;
    /// <summary>Tiempo medio por llamada, en milisegundos.</summary>
    function MediaMs: Double;
  end;

  /// <summary>
  /// Medida en curso. Al liberarse la última referencia, suma su tiempo a la clave.
  /// Uso: var LMedida: IMedida; ... LMedida := TPerfil.Medir('indexar.archivo'); (se mide hasta salir del método).
  /// </summary>
  IMedida = interface
    ['{15D92E7A-A1E4-4C08-9F32-5AF0DF47CBA1}']
  end;

  /// <summary>
  /// Tarea larga: al liberarse, suma su tiempo a la clave y guarda una fila en el historial con su trabajo.
  /// Se libera igual que IMedida; para cerrarla antes de salir del método, asignar nil.
  /// </summary>
  ITarea = interface
    ['{BB8EF895-F94B-4F33-BE1D-872ED5E18342}']
  end;

  /// <summary>
  /// Perfil de ejecución de MiGuguel: tiempos y número de llamadas de las rutinas medidas, en memoria, desde el
  /// último arranque o desde el último Reiniciar. El historial de tareas largas se guarda en la base.
  /// Medir es barato (un cronómetro y una suma bajo un cerrojo), así que no hay que desactivarlo.
  /// </summary>
  TPerfil = class sealed
  public
    /// <summary>Mide el tiempo de una rutina. La clave identifica la rutina, p. ej. 'indexar.archivo'.</summary>
    class function Medir(const AClave: string): IMedida; static;
    /// <summary>Mide el análisis de un archivo. Además de la rutina, el archivo entra en la lista de los más lentos.</summary>
    class function MedirArchivo(const ARuta: string): IMedida; static;
    /// <summary>Guarda un archivo lento si está entre los diez más lentos de la sesión.</summary>
    class procedure RegistrarArchivo(const ARuta: string; AMilisegundos: Double); static;
    /// <summary>Los diez archivos más lentos de la sesión, el más lento primero.</summary>
    class function ArchivosLentos: TArray<TArchivoLento>; static;
    /// <summary>Mide una tarea larga y la registra en el historial con su trabajo (0 si no es de un trabajo).</summary>
    class function Tarea(const ANombre: string; ATrabajoId: Integer): ITarea; static;
    /// <summary>Estadísticas por clave, la más costosa (tiempo total) primero.</summary>
    class function Estadisticas: TArray<TEstadisticaPerfil>; static;
    /// <summary>Pone a cero los contadores en memoria. No toca el historial de tareas.</summary>
    class procedure Reiniciar; static;
    /// <summary>Suma una duración a la clave. Lo usan las medidas al liberarse.</summary>
    class procedure Registrar(const AClave: string; AMilisegundos: Double); static;
    /// <summary>Escribe las estadísticas actuales en ARuta (JSON). Un fallo de disco no afecta al servidor.</summary>
    class procedure Guardar(const ARuta: string); static;
    /// <summary>Guarda ARuta cada cinco minutos, para no perder la sesión si el servidor se cae.</summary>
    class procedure IniciarGuardado(const ARuta: string); static;
    /// <summary>Al cerrar: para el hilo de IniciarGuardado, espera a que termine y guarda la sesión una última vez.</summary>
    class procedure DetenerGuardado; static;
    /// <summary>Al arrancar: la sesión que quedó en ASesion pasa a AAnterior, para compararla en /perfil.</summary>
    class procedure RotarSesion(const ASesion, AAnterior: string); static;
    /// <summary>Tiempo máximo esperado de una tarea, en segundos. Por encima, el log avisa. 0 = sin aviso.</summary>
    class procedure FijarPresupuesto(ASegundos: Integer); static;
    /// <summary>Estadísticas de la sesión guardada en ARuta. Vacío si no hay fichero.</summary>
    class function SesionGuardada(const ARuta: string): TArray<TEstadisticaPerfil>; static;
  end;

implementation

uses
  System.Diagnostics,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.SyncObjs,
  System.Classes,
  System.IOUtils,
  System.JSON,
  MiGuguel.Datos.Bloqueos,
  MiGuguel.Datos.TareasPerfil,
  MiGuguel.Nucleo.EscrituraSegura,
  MiGuguel.Nucleo.Registro;

const
  /// <summary>Una medida que tarde al menos esto se escribe en el log, para ver en qué paso se va el tiempo.</summary>
  UmbralTrazadoMs = 2000;

type
  TMedida = class(TInterfacedObject, IMedida)
  private
    FClave: string;
    FArchivo: string;
    FCronometro: TStopwatch;
  public
    constructor Create(const AClave: string; const AArchivo: string = '');
    destructor Destroy; override;
  end;

  TTarea = class(TInterfacedObject, ITarea)
  private
    FNombre: string;
    FTrabajoId: Integer;
    FInicio: TDateTime;
    FCronometro: TStopwatch;
  public
    constructor Create(const ANombre: string; ATrabajoId: Integer);
    destructor Destroy; override;
  end;

var
  GCerrojo: TCriticalSection;
  GPresupuestoSegundos: Integer;
  GArchivosLentos: TList<TArchivoLento>;
  GEstadisticas: TDictionary<string, TEstadisticaPerfil>;
  GHiloGuardado: TThread;
  GParar: TEvent;
  GRutaGuardado: string;

class function TPerfil.MedirArchivo(const ARuta: string): IMedida;
begin
  Result := TMedida.Create('indexar.archivo', ARuta);
end;

class procedure TPerfil.RegistrarArchivo(const ARuta: string; AMilisegundos: Double);
const
  MaximoArchivos = 10;
var
  LArchivo: TArchivoLento;
  I, LPeor: Integer;
begin
  LArchivo.Ruta := ARuta;
  LArchivo.Milisegundos := AMilisegundos;
  GCerrojo.Enter;
  try
    if GArchivosLentos.Count < MaximoArchivos then
      GArchivosLentos.Add(LArchivo)
    else
    begin
      // Sustituye al más rápido de la lista, solo si este es más lento.
      LPeor := 0;
      for I := 1 to Integer(GArchivosLentos.Count) - 1 do
        if GArchivosLentos[I].Milisegundos < GArchivosLentos[LPeor].Milisegundos then
          LPeor := I;
      if AMilisegundos > GArchivosLentos[LPeor].Milisegundos then
        GArchivosLentos[LPeor] := LArchivo;
    end;
  finally
    GCerrojo.Leave;
  end;
end;

class function TPerfil.ArchivosLentos: TArray<TArchivoLento>;
var
  LLista: TList<TArchivoLento>;
begin
  LLista := TList<TArchivoLento>.Create;
  try
    GCerrojo.Enter;
    try
      LLista.AddRange(GArchivosLentos.ToArray);
    finally
      GCerrojo.Leave;
    end;
    LLista.Sort(TComparer<TArchivoLento>.Construct(
      function(const A, B: TArchivoLento): Integer
      begin
        if A.Milisegundos > B.Milisegundos then
          Result := -1
        else if A.Milisegundos < B.Milisegundos then
          Result := 1
        else
          Result := CompareText(A.Ruta, B.Ruta);
      end));
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class procedure TPerfil.FijarPresupuesto(ASegundos: Integer);
begin
  GPresupuestoSegundos := ASegundos;
end;

function TEstadisticaPerfil.MediaMs: Double;
begin
  if Llamadas > 0 then
    Result := TotalMs / Llamadas
  else
    Result := 0;
end;

constructor TMedida.Create(const AClave: string; const AArchivo: string);
begin
  inherited Create;
  FClave := AClave;
  FArchivo := AArchivo;
  FCronometro := TStopwatch.StartNew;
  TBloqueos.Paso(AClave);
end;

destructor TMedida.Destroy;
var
  LMilisegundos: Double;
begin
  LMilisegundos := FCronometro.Elapsed.TotalMilliseconds;
  TPerfil.Registrar(FClave, LMilisegundos);
  if FArchivo <> '' then
    TPerfil.RegistrarArchivo(FArchivo, LMilisegundos);
  inherited;
end;

constructor TTarea.Create(const ANombre: string; ATrabajoId: Integer);
begin
  inherited Create;
  FNombre := ANombre;
  FTrabajoId := ATrabajoId;
  FInicio := Now;
  FCronometro := TStopwatch.StartNew;
  TBloqueos.Paso(ANombre);
end;

destructor TTarea.Destroy;
var
  LMilisegundos: Double;
begin
  LMilisegundos := FCronometro.Elapsed.TotalMilliseconds;
  if (GPresupuestoSegundos > 0) and (LMilisegundos > GPresupuestoSegundos * 1000) then
    TRegistro.Aviso(Format('presupuesto superado: %s, %.0f s (presupuesto %d s)',
      [FNombre, LMilisegundos / 1000, GPresupuestoSegundos]));
  TPerfil.Registrar(FNombre, LMilisegundos);
  // Fuera del cerrojo del perfil: el historial abre su propia conexión.
  TTareasPerfil.Registrar(FNombre, FTrabajoId, FInicio, LMilisegundos);
  inherited;
end;

class function TPerfil.Medir(const AClave: string): IMedida;
begin
  Result := TMedida.Create(AClave);
end;

class function TPerfil.Tarea(const ANombre: string; ATrabajoId: Integer): ITarea;
begin
  Result := TTarea.Create(ANombre, ATrabajoId);
end;

class procedure TPerfil.Registrar(const AClave: string; AMilisegundos: Double);
var
  LEstadistica: TEstadisticaPerfil;
begin
  if TBloqueos.Activo and (AMilisegundos >= UmbralTrazadoMs) then
    TRegistro.Aviso(Format('paso lento: %s, %.0f ms', [AClave, AMilisegundos]));
  GCerrojo.Enter;
  try
    if not GEstadisticas.TryGetValue(AClave, LEstadistica) then
    begin
      LEstadistica := Default(TEstadisticaPerfil);
      LEstadistica.Clave := AClave;
    end;
    Inc(LEstadistica.Llamadas);
    LEstadistica.TotalMs := LEstadistica.TotalMs + AMilisegundos;
    LEstadistica.UltimaMs := AMilisegundos;
    if AMilisegundos > LEstadistica.MaximoMs then
      LEstadistica.MaximoMs := AMilisegundos;
    GEstadisticas.AddOrSetValue(AClave, LEstadistica);
  finally
    GCerrojo.Leave;
  end;
end;

class function TPerfil.Estadisticas: TArray<TEstadisticaPerfil>;
var
  LLista: TList<TEstadisticaPerfil>;
  LPar: TPair<string, TEstadisticaPerfil>;
begin
  LLista := TList<TEstadisticaPerfil>.Create;
  try
    GCerrojo.Enter;
    try
      for LPar in GEstadisticas do
        LLista.Add(LPar.Value);
    finally
      GCerrojo.Leave;
    end;
    LLista.Sort(TComparer<TEstadisticaPerfil>.Construct(
      function(const A, B: TEstadisticaPerfil): Integer
      begin
        if A.TotalMs > B.TotalMs then
          Result := -1
        else if A.TotalMs < B.TotalMs then
          Result := 1
        else
          Result := CompareText(A.Clave, B.Clave);
      end));
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class procedure TPerfil.Reiniciar;
begin
  GCerrojo.Enter;
  try
    GEstadisticas.Clear;
    GArchivosLentos.Clear;
  finally
    GCerrojo.Leave;
  end;
end;

class procedure TPerfil.Guardar(const ARuta: string);
var
  LRaiz, LObjeto: TJSONObject;
  LRutinas: TJSONArray;
  LEstadistica: TEstadisticaPerfil;
  LTexto: string;
begin
  try
    LRaiz := TJSONObject.Create;
    try
      LRutinas := TJSONArray.Create;
      for LEstadistica in Estadisticas do
      begin
        LObjeto := TJSONObject.Create;
        LObjeto.AddPair('clave', LEstadistica.Clave);
        LObjeto.AddPair('llamadas', TJSONNumber.Create(Double(LEstadistica.Llamadas)));
        LObjeto.AddPair('total_ms', TJSONNumber.Create(LEstadistica.TotalMs));
        LObjeto.AddPair('maximo_ms', TJSONNumber.Create(LEstadistica.MaximoMs));
        LRutinas.AddElement(LObjeto);
      end;
      LRaiz.AddPair('guardado', FormatDateTime('yyyy-mm-dd hh:nn:ss', Now));
      LRaiz.AddPair('rutinas', LRutinas);
      LTexto := LRaiz.ToJSON;
    finally
      LRaiz.Free;
    end;
    // Un corte a mitad no deja el fichero a medias.
    TEscrituraSegura.Bytes(ARuta, TEncoding.UTF8.GetPreamble + TEncoding.UTF8.GetBytes(LTexto));
  except
    // Sin disco o con el fichero abierto: se intenta en el siguiente ciclo.
  end;
end;

class procedure TPerfil.IniciarGuardado(const ARuta: string);
begin
  GRutaGuardado := ARuta;
  GParar := TEvent.Create(nil, True, False, '');
  GHiloGuardado := TThread.CreateAnonymousThread(
    procedure
    begin
      // Espera cinco minutos o a que se pida parar; solo el vencimiento del plazo guarda.
      while GParar.WaitFor(5 * 60 * 1000) = wrTimeout do
        TPerfil.Guardar(ARuta);
    end);
  // Sin liberarse solo: DetenerGuardado lo espera y lo libera, y así no queda nada vivo al cerrar el programa.
  GHiloGuardado.FreeOnTerminate := False;
  GHiloGuardado.Start;
end;

class procedure TPerfil.DetenerGuardado;
begin
  if GHiloGuardado = nil then
    Exit;
  GParar.SetEvent;
  GHiloGuardado.WaitFor;
  FreeAndNil(GHiloGuardado);
  FreeAndNil(GParar);
  TPerfil.Guardar(GRutaGuardado);
end;

class procedure TPerfil.RotarSesion(const ASesion, AAnterior: string);
begin
  try
    if TFile.Exists(ASesion) then
    begin
      if TFile.Exists(AAnterior) then
        TFile.Delete(AAnterior);
      TFile.Move(ASesion, AAnterior);
    end;
  except
    // Si no se puede rotar, la comparación simplemente no aparece.
  end;
end;

class function TPerfil.SesionGuardada(const ARuta: string): TArray<TEstadisticaPerfil>;
var
  LRaiz: TJSONObject;
  LRutinas: TJSONArray;
  LElemento: TJSONValue;
  LEstadistica: TEstadisticaPerfil;
  LLista: TList<TEstadisticaPerfil>;
begin
  Result := nil;
  if not TFile.Exists(ARuta) then
    Exit;
  LLista := TList<TEstadisticaPerfil>.Create;
  try
    try
      LRaiz := TJSONObject.ParseJSONValue(TFile.ReadAllText(ARuta, TEncoding.UTF8)) as TJSONObject;
      if LRaiz <> nil then
      try
        LRutinas := LRaiz.GetValue('rutinas') as TJSONArray;
        if LRutinas <> nil then
          for LElemento in LRutinas do
          begin
            LEstadistica := Default(TEstadisticaPerfil);
            LEstadistica.Clave := (LElemento as TJSONObject).GetValue('clave').Value;
            LEstadistica.Llamadas := Round((LElemento as TJSONObject).GetValue<Double>('llamadas'));
            LEstadistica.TotalMs := (LElemento as TJSONObject).GetValue<Double>('total_ms');
            LEstadistica.MaximoMs := (LElemento as TJSONObject).GetValue<Double>('maximo_ms');
            LLista.Add(LEstadistica);
          end;
      finally
        LRaiz.Free;
      end;
    except
      // Un fichero dañado no tumba la página: se trata como si no hubiera sesión anterior.
      LLista.Clear;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

initialization
  GCerrojo := TCriticalSection.Create;
  GEstadisticas := TDictionary<string, TEstadisticaPerfil>.Create;
  GArchivosLentos := TList<TArchivoLento>.Create;

finalization
  GArchivosLentos.Free;
  GEstadisticas.Free;
  GCerrojo.Free;

end.
