// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Capas;

interface

type
  /// <summary>Un uso entre dos capas: cuántas dependencias van de la primera a la segunda.</summary>
  TArcoCapas = record
    Desde: string;
    Hacia: string;
    Cuenta: Integer;
  end;

  /// <summary>Una unidad de una capa inferior que usa una unidad de una capa superior.</summary>
  TInfraccionCapas = record
    UnidadDesde: string;
    UnidadHacia: string;
    CapaDesde: string;
    CapaHacia: string;
  end;

  TResumenCapas = record
    /// <summary>Capas en el orden de la tabla: de la superior a la inferior.</summary>
    Orden: TArray<string>;
    Arcos: TArray<TArcoCapas>;
    Infracciones: TArray<TInfraccionCapas>;
    TotalInfracciones: Integer;
  end;

  /// <summary>
  /// Capas de la arquitectura según CLAUDE.md. La capa de una unidad es el segundo segmento de su nombre
  /// (MiGuguel.Datos.Conexion está en Datos). Una capa puede usar las que están por debajo, nunca al revés.
  /// </summary>
  TCapas = class sealed
  public
    class function Orden: TArray<string>; static;
    /// <summary>Capa de una unidad, o cadena vacía si no pertenece a ninguna capa del orden (RTL, librerías).</summary>
    class function CapaDe(const AUnidad: string): string; static;
    /// <summary>True si una unidad de la capa Desde no puede usar una de la capa Hacia.</summary>
    class function EsInfraccion(const ADesde, AHacia: string): Boolean; static;
    /// <summary>Capas de los trabajos visibles; con ATrabajoId > 0, solo de ese trabajo.</summary>
    class function Analizar(ATrabajoId: Integer = 0): TResumenCapas; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos;

const
  MaximoInfracciones = 200;
  OrdenCapas: array[0..6] of string = ('Web', 'Busqueda', 'Semantica', 'Indexador', 'Parsers', 'Datos', 'Nucleo');

/// <summary>Condición SQL para acotar a un trabajo (alias a de archivos); vacía si ATrabajoId no es positivo.</summary>
function FiltroTrabajo(ATrabajoId: Integer): string;
begin
  if ATrabajoId > 0 then
    Result := ' AND a.trabajo_id = ' + IntToStr(ATrabajoId)
  else
    Result := '';
end;

function Posicion(const ACapa: string): Integer;
var
  I: Integer;
begin
  for I := 0 to High(OrdenCapas) do
    if SameText(OrdenCapas[I], ACapa) then
      Exit(I);
  Result := -1;
end;

class function TCapas.Orden: TArray<string>;
var
  I: Integer;
begin
  SetLength(Result, Length(OrdenCapas));
  for I := 0 to High(OrdenCapas) do
    Result[I] := OrdenCapas[I];
end;

class function TCapas.CapaDe(const AUnidad: string): string;
var
  LSegmentos: TArray<string>;
begin
  Result := '';
  LSegmentos := AUnidad.Split(['.']);
  if (Length(LSegmentos) >= 3) and (Posicion(LSegmentos[1]) >= 0) then
    Result := OrdenCapas[Posicion(LSegmentos[1])];
end;

class function TCapas.EsInfraccion(const ADesde, AHacia: string): Boolean;
var
  LDesde, LHacia: Integer;
begin
  LDesde := Posicion(ADesde);
  LHacia := Posicion(AHacia);
  // Solo cuentan las capas del orden; con un índice mayor la capa está más abajo.
  Result := (LDesde >= 0) and (LHacia >= 0) and (LDesde > LHacia);
end;

class function TCapas.Analizar(ATrabajoId: Integer): TResumenCapas;
var
  LConsulta: TFDQuery;
  LArcos: TDictionary<string, Integer>;
  LInfracciones: TList<TInfraccionCapas>;
  LClave, LDesde, LHacia: string;
  LInfraccion: TInfraccionCapas;
  LArco: TArcoCapas;
  LLista: TList<TArcoCapas>;
  LPar: TPair<string, Integer>;
  LUnidadDesde, LUnidadHacia: string;
begin
  Result := Default(TResumenCapas);
  Result.Orden := TCapas.Orden;
  LArcos := TDictionary<string, Integer>.Create;
  LInfracciones := TList<TInfraccionCapas>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    // Pares únicos unidad-que-usa, unidad-usada, solo de trabajos visibles.
    LConsulta.Open('SELECT DISTINCT s.nombre, d.unidad FROM dependencias d ' +
      'JOIN archivos a ON a.id = d.archivo_id JOIN simbolos s ON s.archivo_id = d.archivo_id AND s.tipo = ''unit'' ' +
      'WHERE ' + CondicionTrabajoVisible('a.trabajo_id') + FiltroTrabajo(ATrabajoId));
    while not LConsulta.Eof do
    begin
      LUnidadDesde := LConsulta.Fields[0].AsString;
      LUnidadHacia := LConsulta.Fields[1].AsString;
      LDesde := TCapas.CapaDe(LUnidadDesde);
      LHacia := TCapas.CapaDe(LUnidadHacia);
      if (LDesde <> '') and (LHacia <> '') then
      begin
        LClave := LDesde + '>' + LHacia;
        if LArcos.ContainsKey(LClave) then
          LArcos[LClave] := LArcos[LClave] + 1
        else
          LArcos.Add(LClave, 1);
        if TCapas.EsInfraccion(LDesde, LHacia) then
        begin
          Inc(Result.TotalInfracciones);
          if LInfracciones.Count < MaximoInfracciones then
          begin
            LInfraccion.UnidadDesde := LUnidadDesde;
            LInfraccion.UnidadHacia := LUnidadHacia;
            LInfraccion.CapaDesde := LDesde;
            LInfraccion.CapaHacia := LHacia;
            LInfracciones.Add(LInfraccion);
          end;
        end;
      end;
      LConsulta.Next;
    end;
    LConsulta.Close;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
  end;

  LLista := TList<TArcoCapas>.Create;
  try
    for LPar in LArcos do
    begin
      LClave := LPar.Key;
      LDesde := Copy(LClave, 1, Pos('>', LClave) - 1);
      LHacia := Copy(LClave, Pos('>', LClave) + 1, MaxInt);
      LArco.Desde := LDesde;
      LArco.Hacia := LHacia;
      LArco.Cuenta := LPar.Value;
      LLista.Add(LArco);
    end;
    Result.Arcos := LLista.ToArray;
  finally
    LLista.Free;
  end;
  Result.Infracciones := LInfracciones.ToArray;
  LInfracciones.Free;
  LArcos.Free;
end;

end.
