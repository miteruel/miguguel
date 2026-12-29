unit MiGuguel.Nucleo.LlamadasCompartidas;

// Copyright: Antonio Alcazar Ruiz 2026

/// <summary>
/// Una sola ejecución para llamadas iguales que coinciden en el tiempo. La primera que llega con una clave la calcula;
/// las que llegan con la misma clave mientras tanto esperan y se llevan su resultado, sin calcular otra vez. Al acabar,
/// la clave se olvida: una llamada posterior calcula de nuevo (no es una caché). Lo usan las secciones de la web: una
/// recarga, dos pestañas o la prueba de humo mientras alguien mira la página lanzaban dos veces la misma herramienta
/// (tablas_sql sobre proyecto-a: 56 s cada una, a la vez).
/// </summary>

interface

uses
  System.SysUtils;

type
  TResultadoCompartido = record
    Texto: string;
    EsError: Boolean;
  end;

  TLlamadasCompartidas = class
  public const
    /// <summary>Lo más que espera una llamada a la que va delante; pasado ese tiempo, calcula por su cuenta.</summary>
    SegundosMaxEspera = 3700;
  public
    /// <summary>
    /// El resultado de ACalcular para AClave, calculado una vez para todas las llamadas con esa clave que coinciden en el
    /// tiempo. Si el cálculo de la primera lanza una excepción, ella la relanza y las que esperaban calculan cada una.
    /// ACompartida dice si el resultado vino de otra llamada.
    /// </summary>
    class function Ejecutar(const AClave: string; const ACalcular: TFunc<TResultadoCompartido>;
      out ACompartida: Boolean): TResultadoCompartido; static;
    /// <summary>Cuántas claves se están calculando ahora (pruebas).</summary>
    class function EnCurso: Integer; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.SyncObjs;

type
  TLlamadaEnCurso = class
  public
    Hecho: TEvent;
    Resultado: TResultadoCompartido;
    Fallo: Boolean;
    /// <summary>Quienes la tienen: la que calcula y las que esperan. La última que la suelta la libera.</summary>
    Usos: Integer;
    constructor Create;
    destructor Destroy; override;
  end;

var
  GCerrojo: TCriticalSection;
  GEnCurso: TDictionary<string, TLlamadaEnCurso>;

constructor TLlamadaEnCurso.Create;
begin
  inherited Create;
  Hecho := TEvent.Create(nil, True, False, '');
  Usos := 1;
end;

destructor TLlamadaEnCurso.Destroy;
begin
  Hecho.Free;
  inherited;
end;

procedure Soltar(ALlamada: TLlamadaEnCurso);
var
  LLibrar: Boolean;
begin
  GCerrojo.Enter;
  try
    Dec(ALlamada.Usos);
    LLibrar := ALlamada.Usos = 0;
  finally
    GCerrojo.Leave;
  end;
  if LLibrar then
    ALlamada.Free;
end;

class function TLlamadasCompartidas.Ejecutar(const AClave: string; const ACalcular: TFunc<TResultadoCompartido>;
  out ACompartida: Boolean): TResultadoCompartido;
var
  LLlamada: TLlamadaEnCurso;
  LPrimera, LTermino: Boolean;
begin
  ACompartida := False;
  GCerrojo.Enter;
  try
    LPrimera := not GEnCurso.TryGetValue(AClave, LLlamada);
    if LPrimera then
    begin
      LLlamada := TLlamadaEnCurso.Create;
      GEnCurso.Add(AClave, LLlamada);
    end
    else
      Inc(LLlamada.Usos);
  finally
    GCerrojo.Leave;
  end;

  if not LPrimera then
  begin
    try
      LTermino := LLlamada.Hecho.WaitFor(Cardinal(SegundosMaxEspera) * 1000) = wrSignaled;
      if LTermino and not LLlamada.Fallo then
      begin
        ACompartida := True;
        Result := LLlamada.Resultado;
      end;
    finally
      Soltar(LLlamada);
    end;
    if not ACompartida then
      Result := ACalcular();
    Exit;
  end;

  try
    try
      Result := ACalcular();
      LLlamada.Resultado := Result;
    except
      LLlamada.Fallo := True;
      raise;
    end;
  finally
    // Se quita antes de avisar: la que llegue después de este punto calcula de nuevo.
    GCerrojo.Enter;
    try
      GEnCurso.Remove(AClave);
    finally
      GCerrojo.Leave;
    end;
    LLlamada.Hecho.SetEvent;
    // Después de soltarla no se toca: si nadie esperaba, ya está liberada.
    Soltar(LLlamada);
  end;
end;

class function TLlamadasCompartidas.EnCurso: Integer;
begin
  GCerrojo.Enter;
  try
    Result := Integer(GEnCurso.Count);
  finally
    GCerrojo.Leave;
  end;
end;

initialization
  GCerrojo := TCriticalSection.Create;
  GEnCurso := TDictionary<string, TLlamadaEnCurso>.Create;

finalization
  GEnCurso.Free;
  GCerrojo.Free;

end.
