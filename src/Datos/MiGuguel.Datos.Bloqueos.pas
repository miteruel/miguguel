// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Bloqueos;

interface

uses
  System.SysUtils;

type
  /// <summary>Un bloqueo lento de la conexión compartida: quién lo tuvo, cuánto esperó y cuánto lo retuvo.</summary>
  TEventoBloqueo = record
    Momento: TDateTime;
    Etiqueta: string;
    EsperaMs: Double;
    RetencionMs: Double;
  end;

  /// <summary>Cifras acumuladas del cerrojo de la base, más lo que está pasando ahora mismo.</summary>
  TResumenBloqueos = record
    Adquisiciones: Int64;
    EsperaTotalMs: Double;
    EsperaMaximaMs: Double;
    RetencionTotalMs: Double;
    RetencionMaximaMs: Double;
    /// <summary>Esperas de al menos UmbralMs.</summary>
    EsperasLentas: Int64;
    /// <summary>Retenciones de al menos UmbralMs.</summary>
    RetencionesLargas: Int64;
    /// <summary>Hilos esperando el cerrojo en este instante.</summary>
    EnEsperaAhora: Integer;
    /// <summary>Espera del hilo que lleva más tiempo esperando.</summary>
    EsperaMasLargaAhoraMs: Double;
    EtiquetaEsperaAhora: string;
    /// <summary>Quién tiene el cerrojo ahora (vacío si nadie). Y desde cuándo.</summary>
    PoseedorEtiqueta: string;
    PoseedorRetenidoMs: Double;
    /// <summary>Último paso del trazado de tiempos que empezó el poseedor, y hace cuánto.</summary>
    PasoPoseedor: string;
    PasoPoseedorHaceMs: Double;
  end;

  /// <summary>
  /// Diagnóstico del cerrojo de la conexión compartida (TFabricaConexiones.Bloquear / Desbloquear). Mide cuánto
  /// espera cada hilo para entrar y cuánto retiene el cerrojo, y guarda los casos lentos con una etiqueta de origen
  /// (la ruta web o el trabajo que lo tenía). Es la base de la sección «Bloqueo de la base» de /perfil.
  /// No depende de ninguna otra unidad de MiGuguel: lo usa la capa de datos.
  /// </summary>
  TBloqueos = class sealed
  public const
    /// <summary>Esperas y retenciones a partir de este tiempo se consideran lentas y se guardan.</summary>
    UmbralMs = 500;
    MaximoEventos = 200;
    /// <summary>Retención o espera a partir de la cual el cerrojo se considera estancado.</summary>
    UmbralEstancadoMs = 10000;
    PeriodoVigilanciaMs = 5000;
    /// <summary>Entre dos avisos del mismo estancamiento pasa al menos este tiempo.</summary>
    PeriodoAvisoMs = 60000;
    /// <summary>Retención a partir de la cual se vuelca la pila del hilo que retiene (una vez por retención).</summary>
    UmbralCajaNegraMs = 60000;
  public
    /// <summary>Carpeta de la caja negra (los volcados de pila). Vacía: no se vuelca nada.</summary>
    class var CarpetaCajaNegra: string;
    /// <summary>
    /// Si el cerrojo compartido o una lectura llevan retenidos más de UmbralCajaNegraMs, vuelca la pila del hilo que
    /// los retiene, con nombres del .map, a un archivo de CarpetaCajaNegra y devuelve su ruta. Una vez por retención.
    /// Lo llama la vigilancia; público para las pruebas.
    /// </summary>
    class function VolcarCajaNegra: string; static;
    /// <summary>Etiqueta del hilo actual (ruta web, trabajo de indexación...). Se muestra si retiene o espera.</summary>
    class procedure FijarEtiqueta(const AEtiqueta: string); static;
    /// <summary>Llamar justo antes de esperar el cerrojo.</summary>
    class procedure Esperando; static;
    /// <summary>Espera del cerrojo de solo lectura (TFabricaConexiones.BloquearLectura): antes era invisible para el vigilante.</summary>
    class procedure EsperandoLectura; static;
    class procedure AdquiridoLectura; static;
    /// <summary>Suelta el registro de que este hilo tiene una conexión de lectura (llamar antes de soltarla).</summary>
    class procedure LiberandoLectura; static;
    /// <summary>El hilo ha dejado de esperar una conexión de lectura sin conseguirla (se agotó el plazo).</summary>
    class procedure EsperaLecturaAbandonada; static;
    /// <summary>
    /// Cuántas lecturas hay en curso ahora y, de la más antigua, quién es y hace cuánto empezó. Para decir a quien
    /// espera qué ocupa la base. AEtiqueta queda vacía si no hay ninguna.
    /// </summary>
    class function LecturasEnCurso(out AEtiqueta: string; out ASegundos: Integer): Integer; static;
    /// <summary>Llamar justo después de conseguir el cerrojo.</summary>
    class procedure Adquirido; static;
    /// <summary>Llamar justo antes de soltar el cerrojo.</summary>
    class procedure Liberando; static;
    /// <summary>True si el hilo actual tiene ahora el cerrojo de la conexión compartida.</summary>
    class function RetenidoPorEsteHilo: Boolean; static;
    /// <summary>
    /// Marca el último paso del trazado de tiempos del hilo que tiene el cerrojo. Así, si se queda parado, el log
    /// y /perfil dicen en qué paso estaba. Los hilos que no lo tienen no hacen nada.
    /// </summary>
    class procedure Paso(const APaso: string); static;
    /// <summary>
    /// True si el cerrojo lleva retenido o con esperas al menos UmbralEstancadoMs. ATexto describe el caso.
    /// </summary>
    class function Estancado(out ATexto: string): Boolean; static;
    /// <summary>Arranca el hilo que revisa el cerrojo cada PeriodoVigilanciaMs y escribe en el log si se estanca.</summary>
    class procedure IniciarVigilancia; static;
    /// <summary>Para el hilo de IniciarVigilancia, espera a que termine y lo libera. No hace nada si nunca se inició.</summary>
    class procedure DetenerVigilancia; static;
    /// <summary>
    /// Activa o desactiva el trazado con log (clave Trazado de MiGuguel.ini). Desactivado: no se marcan pasos ni se
    /// vigila el cerrojo; las cifras de /perfil y los casos lentos siguen contando.
    /// </summary>
    class procedure Activar(AActivo: Boolean); static;
    class function Activo: Boolean; static;
    /// <summary>Qué hacer además del log cuando el cerrojo se estanca (p. ej., un globo de la bandeja).</summary>
    class procedure FijarAvisoEstancado(AAviso: TProc<string>); static;
    class function Resumen: TResumenBloqueos; static;
    /// <summary>Esperas y retenciones lentas, más recientes primero.</summary>
    class function Eventos(ALimite: Integer): TArray<TEventoBloqueo>; static;
    class procedure Reiniciar; static;
  end;

implementation

uses
  System.Classes,
  System.Diagnostics,
  System.Generics.Collections,
  System.IOUtils,
  System.SyncObjs,
  MiGuguel.Nucleo.PilaHilo,
  MiGuguel.Nucleo.Registro;

type
  TEspera = record
    Etiqueta: string;
    Inicio: Int64;
  end;

var
  GCerrojo: TCriticalSection;
  GEsperas: TDictionary<Cardinal, TEspera>;
  GEventos: TList<TEventoBloqueo>;
  GResumen: TResumenBloqueos;
  GPoseedorInicio: Int64;
  /// <summary>Hilo que retiene el cerrojo compartido (0 si nadie), para la caja negra.</summary>
  GPoseedorHilo: Cardinal;
  /// <summary>Inicio de la última retención ya volcada a la caja negra: una vez por retención.</summary>
  GUltimaVolcada: Int64;
  /// <summary>Los hilos que tienen ahora una conexión de lectura (puede haber varios), con su etiqueta y desde cuándo.</summary>
  GLectores: TDictionary<Cardinal, TEspera>;
  GPaso: string;
  GPasoInicio: Int64;
  GTrazadoActivo: Boolean = True;
  GAvisoEstancado: TProc<string>;
  GHiloVigilancia: TThread;
  GParar: TEvent;

const
  /// <summary>Longitud máxima de la etiqueta de un hilo; lo que pase de ahí se recorta.</summary>
  MaxEtiqueta = 256;

// Sin tipos gestionados: un string en un threadvar no se libera al terminar el hilo, y cada hilo de indexación o de
// Indy que fijaba su etiqueta dejaba una cadena perdida.
threadvar
  GProfundidad: Integer;
  GInicioEspera: Int64;
  GInicioRetencion: Int64;
  GEtiquetaTexto: array[0..MaxEtiqueta - 1] of Char;
  GEtiquetaLongitud: Integer;

/// <summary>Etiqueta del hilo actual, la que fijó TBloqueos.FijarEtiqueta.</summary>
function EtiquetaActual: string;
begin
  SetString(Result, PChar(@GEtiquetaTexto[0]), GEtiquetaLongitud);
end;

/// <summary>Milisegundos entre dos marcas de TStopwatch.GetTimeStamp.</summary>
function Transcurrido(ADesde, AHasta: Int64): Double;
begin
  Result := (AHasta - ADesde) * 1000 / TStopwatch.Frequency;
end;

procedure RegistrarEvento(const AEtiqueta: string; AEsperaMs, ARetencionMs: Double);
var
  LEvento: TEventoBloqueo;
begin
  LEvento.Momento := Now;
  LEvento.Etiqueta := AEtiqueta;
  LEvento.EsperaMs := AEsperaMs;
  LEvento.RetencionMs := ARetencionMs;
  GEventos.Add(LEvento);
  if GEventos.Count > TBloqueos.MaximoEventos then
    GEventos.Delete(0);
end;

class procedure TBloqueos.FijarEtiqueta(const AEtiqueta: string);
begin
  GEtiquetaLongitud := Length(AEtiqueta);
  if GEtiquetaLongitud > MaxEtiqueta then
    GEtiquetaLongitud := MaxEtiqueta;
  if GEtiquetaLongitud > 0 then
    Move(AEtiqueta[1], GEtiquetaTexto[0], GEtiquetaLongitud * SizeOf(Char));
end;

class procedure TBloqueos.Esperando;
var
  LEspera: TEspera;
begin
  // Solo la entrada real cuenta: las entradas anidadas del mismo hilo no esperan.
  if GProfundidad > 0 then
    Exit;
  GInicioEspera := TStopwatch.GetTimeStamp;
  LEspera.Etiqueta := EtiquetaActual;
  LEspera.Inicio := GInicioEspera;
  GCerrojo.Enter;
  try
    GEsperas.AddOrSetValue(TThread.CurrentThread.ThreadID, LEspera);
  finally
    GCerrojo.Leave;
  end;
end;

/// <summary>Clave de la espera de lectura del hilo actual: la del hilo con el bit alto, para no mezclarla con la del compartido.</summary>
function ClaveLectura: Cardinal;
begin
  Result := Cardinal(TThread.CurrentThread.ThreadID) or $80000000;
end;

class procedure TBloqueos.EsperandoLectura;
var
  LEspera: TEspera;
begin
  LEspera.Etiqueta := '[lectura] ' + EtiquetaActual;
  LEspera.Inicio := TStopwatch.GetTimeStamp;
  GCerrojo.Enter;
  try
    GEsperas.AddOrSetValue(ClaveLectura, LEspera);
  finally
    GCerrojo.Leave;
  end;
end;

class procedure TBloqueos.AdquiridoLectura;
var
  LLector: TEspera;
begin
  GCerrojo.Enter;
  try
    GEsperas.Remove(ClaveLectura);
    LLector.Etiqueta := EtiquetaActual;
    LLector.Inicio := TStopwatch.GetTimeStamp;
    GLectores.AddOrSetValue(TThread.CurrentThread.ThreadID, LLector);
  finally
    GCerrojo.Leave;
  end;
end;

class procedure TBloqueos.LiberandoLectura;
begin
  GCerrojo.Enter;
  try
    GLectores.Remove(TThread.CurrentThread.ThreadID);
  finally
    GCerrojo.Leave;
  end;
end;

class procedure TBloqueos.EsperaLecturaAbandonada;
begin
  GCerrojo.Enter;
  try
    GEsperas.Remove(ClaveLectura);
  finally
    GCerrojo.Leave;
  end;
end;

/// <summary>El lector que lleva más tiempo dentro. Llamar con GCerrojo tomado. False si no hay ninguno.</summary>
function LectorMasAntiguo(out AHilo: Cardinal; out ALector: TEspera): Boolean;
var
  LPar: TPair<Cardinal, TEspera>;
begin
  Result := False;
  for LPar in GLectores do
    if (not Result) or (LPar.Value.Inicio < ALector.Inicio) then
    begin
      AHilo := LPar.Key;
      ALector := LPar.Value;
      Result := True;
    end;
end;

class function TBloqueos.LecturasEnCurso(out AEtiqueta: string; out ASegundos: Integer): Integer;
var
  LHilo: Cardinal;
  LLector: TEspera;
begin
  AEtiqueta := '';
  ASegundos := 0;
  GCerrojo.Enter;
  try
    Result := Integer(GLectores.Count);
    if LectorMasAntiguo(LHilo, LLector) then
    begin
      AEtiqueta := LLector.Etiqueta;
      ASegundos := Integer(Round(Transcurrido(LLector.Inicio, TStopwatch.GetTimeStamp) / 1000));
    end;
  finally
    GCerrojo.Leave;
  end;
end;

class procedure TBloqueos.Adquirido;
var
  LAhora: Int64;
  LEspera: Double;
begin
  if GProfundidad = 0 then
  begin
    LAhora := TStopwatch.GetTimeStamp;
    LEspera := Transcurrido(GInicioEspera, LAhora);
    GInicioRetencion := LAhora;
    GCerrojo.Enter;
    try
      GEsperas.Remove(TThread.CurrentThread.ThreadID);
      GResumen.Adquisiciones := GResumen.Adquisiciones + 1;
      GResumen.EsperaTotalMs := GResumen.EsperaTotalMs + LEspera;
      if LEspera > GResumen.EsperaMaximaMs then
        GResumen.EsperaMaximaMs := LEspera;
      if LEspera >= UmbralMs then
      begin
        Inc(GResumen.EsperasLentas);
        RegistrarEvento(EtiquetaActual, LEspera, 0);
      end;
      GResumen.PoseedorEtiqueta := EtiquetaActual;
      GPoseedorInicio := LAhora;
      GPoseedorHilo := TThread.CurrentThread.ThreadID;
      GPaso := '';
      GPasoInicio := LAhora;
    finally
      GCerrojo.Leave;
    end;
  end;
  Inc(GProfundidad);
end;

class procedure TBloqueos.Liberando;
var
  LRetencion: Double;
begin
  Dec(GProfundidad);
  if GProfundidad > 0 then
    Exit;
  LRetencion := Transcurrido(GInicioRetencion, TStopwatch.GetTimeStamp);
  GCerrojo.Enter;
  try
    GResumen.RetencionTotalMs := GResumen.RetencionTotalMs + LRetencion;
    if LRetencion > GResumen.RetencionMaximaMs then
      GResumen.RetencionMaximaMs := LRetencion;
    if LRetencion >= UmbralMs then
    begin
      Inc(GResumen.RetencionesLargas);
      RegistrarEvento(EtiquetaActual, 0, LRetencion);
    end;
    GResumen.PoseedorEtiqueta := '';
    GPoseedorHilo := 0;
  finally
    GCerrojo.Leave;
  end;
end;

class function TBloqueos.RetenidoPorEsteHilo: Boolean;
begin
  Result := GProfundidad > 0;
end;

class function TBloqueos.Resumen: TResumenBloqueos;
var
  LPar: TPair<Cardinal, TEspera>;
  LAhora: Int64;
  LMasLarga: Double;
begin
  GCerrojo.Enter;
  try
    Result := GResumen;
    Result.EnEsperaAhora := Integer(GEsperas.Count);
    LAhora := TStopwatch.GetTimeStamp;
    LMasLarga := -1;
    for LPar in GEsperas do
      if Transcurrido(LPar.Value.Inicio, LAhora) > LMasLarga then
      begin
        LMasLarga := Transcurrido(LPar.Value.Inicio, LAhora);
        Result.EtiquetaEsperaAhora := LPar.Value.Etiqueta;
      end;
    if LMasLarga >= 0 then
      Result.EsperaMasLargaAhoraMs := LMasLarga
    else
      Result.EsperaMasLargaAhoraMs := 0;
    if Result.PoseedorEtiqueta <> '' then
      Result.PoseedorRetenidoMs := Transcurrido(GPoseedorInicio, LAhora);
    Result.PasoPoseedor := GPaso;
    Result.PasoPoseedorHaceMs := Transcurrido(GPasoInicio, LAhora);
  finally
    GCerrojo.Leave;
  end;
end;

class procedure TBloqueos.Activar(AActivo: Boolean);
begin
  GTrazadoActivo := AActivo;
end;

class function TBloqueos.Activo: Boolean;
begin
  Result := GTrazadoActivo;
end;

class procedure TBloqueos.FijarAvisoEstancado(AAviso: TProc<string>);
begin
  GAvisoEstancado := AAviso;
end;

class procedure TBloqueos.Paso(const APaso: string);
begin
  // Solo el hilo que retiene un cerrojo (el compartido o el de lectura) registra su paso, y solo si el trazado está activo.
  if not GTrazadoActivo then
    Exit;
  GCerrojo.Enter;
  try
    // Las dos condiciones se leen con el cerrojo tomado: el dueño de la lectura puede cambiar en cualquier momento.
    if (GProfundidad <= 0) and not GLectores.ContainsKey(TThread.CurrentThread.ThreadID) then
      Exit;
    GPaso := APaso;
    GPasoInicio := TStopwatch.GetTimeStamp;
  finally
    GCerrojo.Leave;
  end;
end;

class function TBloqueos.Estancado(out ATexto: string): Boolean;
var
  LResumen: TResumenBloqueos;
  LHiloLector: Cardinal;
  LLector: TEspera;
begin
  LResumen := Resumen;
  Result := (LResumen.PoseedorRetenidoMs >= UmbralEstancadoMs) or (LResumen.EsperaMasLargaAhoraMs >= UmbralEstancadoMs);
  ATexto := '';
  if not Result then
    Exit;
  if LResumen.PoseedorEtiqueta <> '' then
    ATexto := Format('el cerrojo lo retiene «%s» desde hace %.0f s; último paso: «%s» hace %.0f s',
      [LResumen.PoseedorEtiqueta, LResumen.PoseedorRetenidoMs / 1000, LResumen.PasoPoseedor,
      LResumen.PasoPoseedorHaceMs / 1000])
  else
    ATexto := '';
  if LResumen.EnEsperaAhora > 0 then
    ATexto := ATexto + Format(' · %d en espera, la más larga %.0f s («%s»)',
      [LResumen.EnEsperaAhora, LResumen.EsperaMasLargaAhoraMs / 1000, LResumen.EtiquetaEsperaAhora]);
  // Las conexiones de lectura también tienen dueño: sin esto un colgado por lectura no dice quién las retiene.
  GCerrojo.Enter;
  try
    if LectorMasAntiguo(LHiloLector, LLector) then
    begin
      ATexto := ATexto + Format(' · lectura retenida por «%s» (hilo %d) desde hace %.0f s',
        [LLector.Etiqueta, LHiloLector, Transcurrido(LLector.Inicio, TStopwatch.GetTimeStamp) / 1000]);
      if GLectores.Count > 1 then
        ATexto := ATexto + Format(' (%d lecturas en curso; esta es la más antigua)', [GLectores.Count]);
      // El paso es de quien lo anotó el último, que puede ser el dueño del cerrojo compartido: es una pista.
      if GPaso <> '' then
        ATexto := ATexto + Format(' · último paso anotado: «%s» hace %.0f s', [GPaso,
          Transcurrido(GPasoInicio, TStopwatch.GetTimeStamp) / 1000]);
    end;
  finally
    GCerrojo.Leave;
  end;
end;

class function TBloqueos.VolcarCajaNegra: string;
var
  LHilo: Cardinal;
  LInicio, LAhora: Int64;
  LEtiqueta, LRuta: string;
  LLector: TEspera;
  LPila: TArray<string>;
  LTexto: TStringBuilder;
  I: Integer;
begin
  Result := '';
  if CarpetaCajaNegra = '' then
    Exit;
  LAhora := TStopwatch.GetTimeStamp;
  LHilo := 0;
  LInicio := 0;
  GCerrojo.Enter;
  try
    if (GPoseedorHilo <> 0) and (Transcurrido(GPoseedorInicio, LAhora) >= UmbralCajaNegraMs) then
    begin
      LHilo := GPoseedorHilo;
      LInicio := GPoseedorInicio;
      LEtiqueta := GResumen.PoseedorEtiqueta + ' (cerrojo compartido)';
    end
    else if LectorMasAntiguo(LHilo, LLector) and (Transcurrido(LLector.Inicio, LAhora) >= UmbralCajaNegraMs) then
    begin
      LInicio := LLector.Inicio;
      LEtiqueta := LLector.Etiqueta + ' (lectura)';
    end
    else
      LHilo := 0;
    if (LHilo = 0) or (LInicio = GUltimaVolcada) then
      Exit;
    GUltimaVolcada := LInicio;
  finally
    GCerrojo.Leave;
  end;
  try
    LPila := TPilaHilo.Simbolizar(TPilaHilo.Capturar(LHilo), ChangeFileExt(GetModuleName(HInstance), '.map'));
    LTexto := TStringBuilder.Create;
    try
      LTexto.AppendLine('Caja negra de MiGuguel: ' + FormatDateTime('yyyy-mm-dd hh:nn:ss', Now));
      LTexto.AppendLine(Format('Hilo %d, «%s», retiene desde hace %.0f s.', [LHilo, LEtiqueta,
        Transcurrido(LInicio, LAhora) / 1000]));
      if GPaso <> '' then
        LTexto.AppendLine('Último paso anotado: «' + GPaso + '».');
      LTexto.AppendLine('Pila (la llamada más reciente primero):');
      if Length(LPila) = 0 then
        LTexto.AppendLine('  (no se pudo leer la pila del hilo)');
      for I := 0 to Integer(High(LPila)) do
        LTexto.AppendLine('  ' + LPila[I]);
      ForceDirectories(CarpetaCajaNegra);
      LRuta := TPath.Combine(CarpetaCajaNegra, 'cuelgue-' + FormatDateTime('yyyymmdd-hhnnss', Now) + '.txt');
      TFile.WriteAllText(LRuta, LTexto.ToString, TEncoding.UTF8);
      Result := LRuta;
      TRegistro.Aviso('caja negra: pila del hilo que retiene la base en ' + LRuta);
    finally
      LTexto.Free;
    end;
  except
    on E: Exception do
      TRegistro.Aviso('caja negra: no se pudo volcar la pila (' + E.Message + ').');
  end;
end;

class procedure TBloqueos.IniciarVigilancia;
begin
  if (not GTrazadoActivo) or (GHiloVigilancia <> nil) then
    Exit;
  // Sin liberarse solo: DetenerVigilancia lo espera y lo libera, y así no queda nada vivo al cerrar el programa.
  GParar := TEvent.Create(nil, True, False, '');
  GHiloVigilancia := TThread.CreateAnonymousThread(
    procedure
    var
      LTexto, LVolcado: string;
      LUltimoAviso: Int64;
      LAhora: Int64;
    begin
      LUltimoAviso := 0;
      // Revisa cada PeriodoVigilanciaMs o hasta que se pida parar; WaitFor en vez de Sleep para no esperar de más al cerrar.
      while GParar.WaitFor(PeriodoVigilanciaMs) = wrTimeout do
      begin
        if Estancado(LTexto) then
        begin
          LAhora := TStopwatch.GetTimeStamp;
          if (LUltimoAviso = 0) or (Transcurrido(LUltimoAviso, LAhora) >= PeriodoAvisoMs) then
          begin
            TRegistro.Aviso('bloqueo de la base: ' + LTexto);
            LVolcado := VolcarCajaNegra;
            if LVolcado <> '' then
              LTexto := LTexto + ' · pila del hilo en ' + LVolcado;
            if Assigned(GAvisoEstancado) then
              GAvisoEstancado(LTexto);
            LUltimoAviso := LAhora;
          end;
        end
        else
          LUltimoAviso := 0;
      end;
    end);
  GHiloVigilancia.FreeOnTerminate := False;
  GHiloVigilancia.Start;
end;

class procedure TBloqueos.DetenerVigilancia;
begin
  if GHiloVigilancia = nil then
    Exit;
  GParar.SetEvent;
  GHiloVigilancia.WaitFor;
  FreeAndNil(GHiloVigilancia);
  FreeAndNil(GParar);
end;

class function TBloqueos.Eventos(ALimite: Integer): TArray<TEventoBloqueo>;
var
  I, N: Integer;
begin
  GCerrojo.Enter;
  try
    N := Integer(GEventos.Count);
    if N > ALimite then
      N := ALimite;
    SetLength(Result, N);
    for I := 0 to N - 1 do
      Result[I] := GEventos[GEventos.Count - 1 - I];
  finally
    GCerrojo.Leave;
  end;
end;

class procedure TBloqueos.Reiniciar;
begin
  GCerrojo.Enter;
  try
    GResumen := Default(TResumenBloqueos);
    GResumen.PoseedorEtiqueta := '';
    GEventos.Clear;
  finally
    GCerrojo.Leave;
  end;
end;

initialization
  GCerrojo := TCriticalSection.Create;
  GEsperas := TDictionary<Cardinal, TEspera>.Create;
  GLectores := TDictionary<Cardinal, TEspera>.Create;
  GEventos := TList<TEventoBloqueo>.Create;

finalization
  GEventos.Free;
  GLectores.Free;
  GEsperas.Free;
  GCerrojo.Free;

end.
