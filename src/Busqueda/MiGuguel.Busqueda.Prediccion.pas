// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Prediccion;

interface

type
  /// <summary>
  /// Cuánto tardará reindexar un trabajo, según lo que tardó la última indexación completa por archivo. Es una
  /// estimación lineal: un cambio grande en los archivos (más lentos, más tamaño) la desvía.
  /// </summary>
  TPrediccion = class sealed
  public
    /// <summary>Segundos entre dos fechas yyyy-mm-dd hh:nn:ss. 0 si alguna no es válida o el fin no es posterior.</summary>
    class function SegundosEntre(const AInicio, AFin: string): Int64; static;
    /// <summary>Segundos que tardarían AArchivosNueva archivos, a la velocidad de la última indexación. 0 sin datos.</summary>
    class function Estimar(ASegundosUltima: Int64; AArchivosUltima, AArchivosNueva: Integer): Int64; static;
    /// <summary>Texto con la última duración y la predicción para el número de archivos actual.</summary>
    class function Texto(ATrabajoId: Integer): string; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos;

/// <summary>Fecha y hora de una cadena yyyy-mm-dd hh:nn:ss, leídas campo a campo. 0 si no son válidas.</summary>
function FechaHora(const ATexto: string): TDateTime;
var
  LAnio, LMes, LDia, LHora, LMinuto, LSegundo: Integer;
begin
  Result := 0;
  if Length(ATexto) < 19 then
    Exit;
  LAnio := StrToIntDef(Copy(ATexto, 1, 4), 0);
  LMes := StrToIntDef(Copy(ATexto, 6, 2), 0);
  LDia := StrToIntDef(Copy(ATexto, 9, 2), 0);
  LHora := StrToIntDef(Copy(ATexto, 12, 2), -1);
  LMinuto := StrToIntDef(Copy(ATexto, 15, 2), -1);
  LSegundo := StrToIntDef(Copy(ATexto, 18, 2), -1);
  if (LAnio < 1900) or (LMes < 1) or (LMes > 12) or (LDia < 1) or (LDia > 31) or (LHora < 0) or (LHora > 23) or
    (LMinuto < 0) or (LMinuto > 59) or (LSegundo < 0) or (LSegundo > 59) then
    Exit;
  try
    Result := EncodeDate(Word(LAnio), Word(LMes), Word(LDia)) +
      EncodeTime(Word(LHora), Word(LMinuto), Word(LSegundo), 0);
  except
    Result := 0;
  end;
end;

class function TPrediccion.SegundosEntre(const AInicio, AFin: string): Int64;
var
  LInicio, LFin: TDateTime;
begin
  Result := 0;
  LInicio := FechaHora(AInicio);
  LFin := FechaHora(AFin);
  if (LInicio = 0) or (LFin = 0) or (LFin <= LInicio) then
    Exit;
  Result := Round((LFin - LInicio) * 86400);
end;

class function TPrediccion.Estimar(ASegundosUltima: Int64; AArchivosUltima, AArchivosNueva: Integer): Int64;
begin
  Result := 0;
  if (ASegundosUltima <= 0) or (AArchivosUltima <= 0) or (AArchivosNueva <= 0) then
    Exit;
  // Multiplicar antes de dividir: con pocos archivos el redondeo por archivo sería grosero.
  Result := (ASegundosUltima * AArchivosNueva) div AArchivosUltima;
end;

/// <summary>Duración en minutos y segundos, para leerla sin calcular.</summary>
function Duracion(ASegundos: Int64): string;
begin
  if ASegundos >= 60 then
    Result := IntToStr(ASegundos div 60) + ' min ' + IntToStr(ASegundos mod 60) + ' s'
  else
    Result := IntToStr(ASegundos) + ' s';
end;

class function TPrediccion.Texto(ATrabajoId: Integer): string;
var
  LTrabajo: TTrabajo;
  LSegundos, LEstimado: Int64;
begin
  LTrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, ATrabajoId);
  LSegundos := SegundosEntre(LTrabajo.FechaInicio, LTrabajo.FechaFin);
  // Las fechas van al segundo: una indexación pequeña empieza y acaba en el mismo y da 0 s, no «sin indexación».
  if (LSegundos <= 0) and (LTrabajo.ArchivosProcesados > 0) and (FechaHora(LTrabajo.FechaInicio) <> 0) and
    (FechaHora(LTrabajo.FechaFin) = FechaHora(LTrabajo.FechaInicio)) then
  begin
    LEstimado := Estimar(1, LTrabajo.ArchivosProcesados, LTrabajo.ArchivosTotales);
    Result := TrF('Última indexación de «%s»: menos de 1 s para %d archivos.', [LTrabajo.Nombre,
      LTrabajo.ArchivosProcesados]) + sLineBreak;
    if LEstimado <= 1 then
      Exit(Result + TrF('Reindexar ahora (%d archivos): menos de 1 s.', [LTrabajo.ArchivosTotales]));
    Exit(Result + TrF('Reindexar ahora (%d archivos): como mucho unos %s.', [LTrabajo.ArchivosTotales,
      Duracion(LEstimado)]));
  end;
  if (LSegundos <= 0) or (LTrabajo.ArchivosProcesados <= 0) then
    Exit(TrF('Todavía no hay una indexación completa de «%s» para medir su velocidad.', [LTrabajo.Nombre]));
  LEstimado := Estimar(LSegundos, LTrabajo.ArchivosProcesados, LTrabajo.ArchivosTotales);
  Result := TrF('Última indexación de «%s»: %s para %d archivos.', [LTrabajo.Nombre, Duracion(LSegundos),
    LTrabajo.ArchivosProcesados]) + sLineBreak + TrF('Reindexar ahora (%d archivos): unos %s.',
    [LTrabajo.ArchivosTotales, Duracion(LEstimado)]);
end;

end.
