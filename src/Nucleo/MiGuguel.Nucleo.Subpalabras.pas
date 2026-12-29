// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Subpalabras;

interface

type
  /// <summary>
  /// Parte identificadores en subpalabras en minúsculas:
  /// TMiClaseCliente -> 't mi clase cliente', GetHTTPValue -> 'get http value', mi_variable -> 'mi variable'.
  /// </summary>
  TSubpalabras = class sealed
  public
    class function DePalabra(const APalabra: string): string; static;
    /// <summary>Aplica DePalabra a cada palabra (letras, dígitos y '_') de un texto libre.</summary>
    class function DeTexto(const ATexto: string): string; static;
  end;

implementation

uses
  System.Character,
  System.SysUtils;

function EsCaracterPalabra(C: Char): Boolean;
begin
  Result := C.IsLetterOrDigit or (C = '_');
end;

class function TSubpalabras.DePalabra(const APalabra: string): string;
var
  LSalida: TStringBuilder;
  LPendiente: Boolean;
  I, N: Integer;
  C, LAnterior, LSiguiente: Char;
begin
  LSalida := TStringBuilder.Create;
  try
    N := Length(APalabra);
    LPendiente := False;
    for I := 1 to N do
    begin
      C := APalabra[I];
      if C = '_' then
      begin
        LPendiente := True;
        Continue;
      end;
      if I > 1 then
      begin
        LAnterior := APalabra[I - 1];
        if I < N then
          LSiguiente := APalabra[I + 1]
        else
          LSiguiente := #0;
        // Cambio minúscula -> mayúscula (Cliente|VIP), final de acrónimo (HTTP|Value),
        // y cambio entre letras y dígitos (Win|32).
        if (C.IsUpper and (LAnterior.IsLower or LAnterior.IsDigit)) or
           (C.IsUpper and LAnterior.IsUpper and LSiguiente.IsLower) or
           (C.IsDigit <> LAnterior.IsDigit) then
          LPendiente := True;
      end;
      if LPendiente and (LSalida.Length > 0) then
        LSalida.Append(' ');
      LPendiente := False;
      LSalida.Append(C.ToLower);
    end;
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

class function TSubpalabras.DeTexto(const ATexto: string): string;
var
  LSalida: TStringBuilder;
  LParte: string;
  I, J, N: Integer;
begin
  LSalida := TStringBuilder.Create;
  try
    N := Length(ATexto);
    I := 1;
    while I <= N do
    begin
      if EsCaracterPalabra(ATexto[I]) then
      begin
        J := I;
        while (J <= N) and EsCaracterPalabra(ATexto[J]) do
          Inc(J);
        LParte := DePalabra(Copy(ATexto, I, J - I));
        if LParte <> '' then
        begin
          if LSalida.Length > 0 then
            LSalida.Append(' ');
          LSalida.Append(LParte);
        end;
        I := J;
      end
      else
        Inc(I);
    end;
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

end.
