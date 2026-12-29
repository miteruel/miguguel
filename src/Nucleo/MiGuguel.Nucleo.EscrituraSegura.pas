// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.EscrituraSegura;

interface

uses
  System.SysUtils;

type
  /// <summary>
  /// Guarda un archivo entero sin que un corte a mitad (de luz, del proceso) lo deje incompleto: escribe en un temporal al
  /// lado, lo vuelca al disco y lo pone en el sitio del bueno con un solo cambio de nombre. Quien lo lea ve el de antes o
  /// el nuevo. Si algo falla, el de antes queda como estaba.
  /// </summary>
  TEscrituraSegura = class sealed
  public const
    /// <summary>Lo que se añade al nombre del temporal. Si queda uno de un corte, el siguiente guardado lo sustituye.</summary>
    Sufijo = '.tmp';
  public
    class procedure Bytes(const ARuta: string; const ABytes: TBytes); static;
  end;

implementation

uses
  System.Classes,
  Winapi.Windows,
  MiGuguel.Nucleo.Idioma;

const
  // Un antivirus o un editor pueden tener el archivo abierto un momento.
  Intentos = 10;
  EsperaMs = 50;

function Sustituir(const ATemporal, ADestino: string): Cardinal;
var
  LIntento: Integer;
begin
  LIntento := 1;
  while not MoveFileEx(PChar(ATemporal), PChar(ADestino), MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH) do
  begin
    Result := GetLastError;
    if ((Result <> ERROR_ACCESS_DENIED) and (Result <> ERROR_SHARING_VIOLATION)) or (LIntento = Intentos) then
      Exit;
    Inc(LIntento);
    Sleep(EsperaMs);
  end;
  Result := ERROR_SUCCESS;
end;

class procedure TEscrituraSegura.Bytes(const ARuta: string; const ABytes: TBytes);
var
  LTemporal: string;
  LFlujo: TFileStream;
  LError: Cardinal;
begin
  LTemporal := ARuta + Sufijo;
  LFlujo := TFileStream.Create(LTemporal, fmCreate or fmShareExclusive);
  try
    try
      if Length(ABytes) > 0 then
        LFlujo.WriteBuffer(ABytes[0], Length(ABytes));
      // Sin esto, tras un corte de luz el nombre podría estar cambiado y el contenido no haber llegado al disco.
      if not FlushFileBuffers(LFlujo.Handle) then
        RaiseLastOSError;
    finally
      LFlujo.Free;
    end;
    LError := Sustituir(LTemporal, ARuta);
    if LError <> ERROR_SUCCESS then
      raise EInOutError.Create(TrF('No se pudo guardar «%s», que queda como estaba: %s',
        [ARuta, SysErrorMessage(LError)]));
  except
    System.SysUtils.DeleteFile(LTemporal);
    raise;
  end;
end;

end.
