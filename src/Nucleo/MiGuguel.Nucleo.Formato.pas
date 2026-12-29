// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Formato;

interface

type
  /// <summary>Textos legibles para la interfaz: tamaños de archivo y comparación de nombres de modelo.</summary>
  TFormato = class sealed
  public
    /// <summary>Tamaño legible: '0 B', '512 B', '1,5 KB', '5,0 MB' (coma decimal, una cifra).</summary>
    class function Tamano(ABytes: Int64): string; static;
    /// <summary>
    /// True si AModelo (tal como aparece en MiGuguel.ini) está en ANombres, la lista de modelos
    /// que devuelve Ollama. Un nombre sin etiqueta equivale a su variante ':latest'.
    /// </summary>
    class function ModeloDescargado(const AModelo: string; const ANombres: TArray<string>): Boolean; static;
  end;

implementation

uses
  System.SysUtils;

class function TFormato.Tamano(ABytes: Int64): string;
var
  LFormato: TFormatSettings;
const
  Kilo = Int64(1024);
  Mega = Int64(1024) * 1024;
  Giga = Int64(1024) * 1024 * 1024;
begin
  LFormato := TFormatSettings.Invariant;
  LFormato.DecimalSeparator := ',';
  if ABytes < Kilo then
    Result := IntToStr(ABytes) + ' B'
  else if ABytes < Mega then
    Result := FormatFloat('0.0', ABytes / Kilo, LFormato) + ' KB'
  else if ABytes < Giga then
    Result := FormatFloat('0.0', ABytes / Mega, LFormato) + ' MB'
  else
    Result := FormatFloat('0.0', ABytes / Giga, LFormato) + ' GB';
end;

class function TFormato.ModeloDescargado(const AModelo: string; const ANombres: TArray<string>): Boolean;
var
  LNombre: string;
begin
  Result := False;
  if AModelo = '' then
    Exit;
  for LNombre in ANombres do
    if SameText(LNombre, AModelo) or
      ((Pos(':', AModelo) = 0) and SameText(LNombre, AModelo + ':latest')) then
      Exit(True);
end;

end.
