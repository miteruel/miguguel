// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.PerfilAnomalias;

// Qué medidas del perfil de ejecución tienen datos raros. Sin esto había que mirar la tabla entera y saber qué era
// normal: aquí se dice cuáles se salen y por qué, con reglas simples y explicables.

interface

uses
  MiGuguel.Nucleo.Perfil;

type
  /// <summary>Una medida con datos raros y la razón, en una frase que se pueda leer sin saber de estadística.</summary>
  TAnomaliaPerfil = record
    Clave: string;
    Motivo: string;
  end;

  TPerfilAnomalias = class sealed
  public
    /// <summary>
    /// Las medidas de AActuales que se salen de lo normal. AAnteriores (la sesión anterior, puede ser vacío) sirve para
    /// detectar empeoramientos. Reglas, de la más específica a la más general (una medida sale una sola vez, con la
    /// primera que cumple):
    /// - una sola llamada de más de un minuto;
    /// - una ruta web («web …») que tarda de media más de un segundo;
    /// - un pico: el máximo es más de 5 veces la media (con 5 llamadas o más y más de un segundo);
    /// - un empeoramiento: la media es más de 3 veces la de la sesión anterior (con 3 llamadas o más en las dos).
    /// </summary>
    class function Detectar(const AActuales, AAnteriores: TArray<TEstadisticaPerfil>): TArray<TAnomaliaPerfil>; static;
    /// <summary>Duración en palabras: «162 s», «1,9 s», «240 ms».</summary>
    class function Duracion(AMilisegundos: Double): string; static;
  end;

const
  /// <summary>Una llamada por encima de esto es rara por sí sola (milisegundos).</summary>
  LlamadaLargaMs = 60000;
  /// <summary>Una ruta web con media por encima de esto es lenta (milisegundos).</summary>
  RutaWebLentaMs = 1000;
  PicoMinimoMs = 1000;
  PicoMinimoLlamadas = 5;
  PicoFactor = 5;
  EmpeoraFactor = 3;
  EmpeoraMinimoLlamadas = 3;
  EmpeoraMinimoMs = 50;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.StrUtils,
  System.SysUtils;

class function TPerfilAnomalias.Duracion(AMilisegundos: Double): string;
begin
  if AMilisegundos >= 10000 then
    Result := FormatFloat('0', AMilisegundos / 1000) + ' s'
  else if AMilisegundos >= 1000 then
    Result := FormatFloat('0.0', AMilisegundos / 1000) + ' s'
  else
    Result := FormatFloat('0', AMilisegundos) + ' ms';
end;

class function TPerfilAnomalias.Detectar(const AActuales, AAnteriores: TArray<TEstadisticaPerfil>): TArray<TAnomaliaPerfil>;
var
  LAnterior: TDictionary<string, TEstadisticaPerfil>;
  LLista: TList<TAnomaliaPerfil>;
  LActual, LPrevia: TEstadisticaPerfil;
  LAnomalia: TAnomaliaPerfil;
  LMedia: Double;
begin
  LAnterior := TDictionary<string, TEstadisticaPerfil>.Create;
  LLista := TList<TAnomaliaPerfil>.Create;
  try
    for LPrevia in AAnteriores do
      LAnterior.AddOrSetValue(LPrevia.Clave, LPrevia);
    for LActual in AActuales do
    begin
      if LActual.Llamadas <= 0 then
        Continue;
      LMedia := LActual.MediaMs;
      LAnomalia.Clave := LActual.Clave;
      LAnomalia.Motivo := '';
      if LActual.MaximoMs > LlamadaLargaMs then
        LAnomalia.Motivo := TrF('una llamada duró %s (%d en total)', [Duracion(LActual.MaximoMs), LActual.Llamadas])
      else if StartsText('web ', LActual.Clave) and (LMedia > RutaWebLentaMs) then
        LAnomalia.Motivo := TrF('ruta web lenta: %s de media en %d llamada(s), la peor de %s',
          [Duracion(LMedia), LActual.Llamadas, Duracion(LActual.MaximoMs)])
      else if (LActual.Llamadas >= PicoMinimoLlamadas) and (LActual.MaximoMs > PicoMinimoMs) and
        (LActual.MaximoMs > PicoFactor * LMedia) then
        LAnomalia.Motivo := TrF('un pico: la peor llamada tardó %s y la media es %s', [Duracion(LActual.MaximoMs),
          Duracion(LMedia)])
      else if LAnterior.TryGetValue(LActual.Clave, LPrevia) and (LPrevia.Llamadas >= EmpeoraMinimoLlamadas) and
        (LActual.Llamadas >= EmpeoraMinimoLlamadas) and (LMedia > EmpeoraMinimoMs) and
        (LMedia > EmpeoraFactor * LPrevia.MediaMs) then
        LAnomalia.Motivo := TrF('empeora: %s de media frente a %s en la sesión anterior', [Duracion(LMedia),
          Duracion(LPrevia.MediaMs)]);
      if LAnomalia.Motivo <> '' then
        LLista.Add(LAnomalia);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
    LAnterior.Free;
  end;
end;

end.
