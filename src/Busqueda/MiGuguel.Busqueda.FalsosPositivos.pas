// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.FalsosPositivos;

interface

uses
  System.SysUtils;

type
  /// <summary>Cuántos hallazgos vigentes de un detector (tipo) hay en cada estado de triaje, y su veredicto.</summary>
  TResumenDetector = record
    Tipo: string;
    Confirmados: Integer;
    FalsosPositivos: Integer;
    Pendientes: Integer;
    Arreglados: Integer;
    Veredicto: string;
  end;

  /// <summary>
  /// Resume el triaje de los hallazgos por detector: cuántos se confirmaron, cuántos se descartaron como falso positivo
  /// y cuál conviene ajustar. Solo lee la tabla hallazgos; no cambia ningún estado.
  /// </summary>
  TFalsosPositivos = class sealed
  public
    /// <summary>Veredicto de un detector a partir de sus decisiones (confirmados y falsos positivos).</summary>
    class function Veredicto(AConfirmados, AFalsosPositivos: Integer): string; static;
    /// <summary>Resumen por detector del trabajo; ADetector vacío: todos. Orden por tipo.</summary>
    class function Resumir(ATrabajoId: Integer; const ADetector: string): TArray<TResumenDetector>; static;
  end;

implementation

uses
  System.Generics.Collections,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

const
  // Con menos decisiones que esto, el porcentaje no dice nada: se avisa en vez de juzgar.
  MinimoDecididos = 5;

class function TFalsosPositivos.Veredicto(AConfirmados, AFalsosPositivos: Integer): string;
var
  LDecididos: Integer;
begin
  LDecididos := AConfirmados + AFalsosPositivos;
  if LDecididos < MinimoDecididos then
    Result := 'pocos casos decididos para juzgarlo'
  else if AFalsosPositivos * 2 >= LDecididos then
    Result := 'conviene ajustar: la mayoría se descarta como falso positivo'
  else
    Result := 'acierta en la mayoría de los casos decididos';
end;

class function TFalsosPositivos.Resumir(ATrabajoId: Integer; const ADetector: string): TArray<TResumenDetector>;
var
  LConsulta: TFDQuery;
  LLista: TList<TResumenDetector>;
  LDetector, LTipo, LEstado: string;
  LCantidad: Integer;
  LResumen: TResumenDetector;
  LIndice: Integer;
begin
  LDetector := LowerCase(Trim(ADetector));
  LLista := TList<TResumenDetector>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT tipo, estado, COUNT(*) FROM hallazgos WHERE trabajo_id = ? AND vigente = 1 ' +
        'AND (? = '''' OR tipo = ?) GROUP BY tipo, estado ORDER BY tipo, estado', [ATrabajoId, LDetector, LDetector]);
      while not LConsulta.Eof do
      begin
        LTipo := LConsulta.Fields[0].AsString;
        LEstado := LConsulta.Fields[1].AsString;
        LCantidad := LConsulta.Fields[2].AsInteger;
        // Las filas llegan ordenadas por tipo: el último resumen es el del tipo actual, si es el mismo.
        LIndice := -1;
        if (LLista.Count > 0) and SameText(LLista[Integer(LLista.Count) - 1].Tipo, LTipo) then
          LIndice := Integer(LLista.Count) - 1;
        if LIndice < 0 then
        begin
          LResumen := Default(TResumenDetector);
          LResumen.Tipo := LTipo;
          LLista.Add(LResumen);
          LIndice := Integer(LLista.Count) - 1;
        end;
        LResumen := LLista[LIndice];
        if LEstado = 'confirmado' then
          Inc(LResumen.Confirmados, LCantidad)
        else if LEstado = 'falso_positivo' then
          Inc(LResumen.FalsosPositivos, LCantidad)
        else if LEstado = 'arreglado' then
          Inc(LResumen.Arreglados, LCantidad)
        else
          Inc(LResumen.Pendientes, LCantidad);
        LLista[LIndice] := LResumen;
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    for LIndice := 0 to Integer(LLista.Count) - 1 do
    begin
      LResumen := LLista[LIndice];
      LResumen.Veredicto := Veredicto(LResumen.Confirmados, LResumen.FalsosPositivos);
      LLista[LIndice] := LResumen;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

end.
