// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Papelera;

interface

type
  /// <summary>
  /// Envía carpetas y archivos a la Papelera de reciclaje de Windows. Es recuperable: no borra definitivamente.
  /// </summary>
  TPapelera = class sealed
  public
    /// <summary>
    /// Envía ARuta (absoluta) a la Papelera. Devuelve False y explica el fallo en AError si no se pudo. Rechaza sin
    /// tocar nada las rutas vacías, relativas, sin unidad, con comodines o que son la raíz de una unidad.
    /// </summary>
    class function Enviar(const ARuta: string; out AError: string): Boolean; static;
    /// <summary>Vacío si ARuta se puede enviar a la Papelera; si no, el motivo. No mira el disco.</summary>
    class function MotivoRechazo(const ARuta: string): string; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.IOUtils,
  System.SysUtils,
  Winapi.ShellAPI;

class function TPapelera.MotivoRechazo(const ARuta: string): string;
begin
  Result := '';
  // SHFileOperation acepta comodines y resuelve las rutas relativas contra la carpeta actual: una ruta mal formada
  // podría mandar a la Papelera mucho más de lo que se ha confirmado.
  if Trim(ARuta) = '' then
    Result := Tr('Ruta vacía.')
  else if (Pos('*', ARuta) > 0) or (Pos('?', ARuta) > 0) then
    Result := TrF('La ruta tiene comodines: %s', [ARuta])
  else if (ExtractFileDrive(ARuta) = '') or not TPath.IsPathRooted(ARuta) then
    Result := TrF('La ruta no es absoluta: %s', [ARuta])
  else if SameText(ExcludeTrailingPathDelimiter(ARuta), ExtractFileDrive(ARuta)) then
    Result := TrF('No se envía a la Papelera la raíz de una unidad: %s', [ARuta]);
end;

class function TPapelera.Enviar(const ARuta: string; out AError: string): Boolean;
var
  LOperacion: TSHFileOpStruct;
  LOrigen: string;
  LResultado: Integer;
begin
  AError := MotivoRechazo(ARuta);
  if AError <> '' then
    Exit(False);
  // SHFileOperation exige una lista terminada en dos nulos.
  LOrigen := ARuta + #0#0;
  FillChar(LOperacion, SizeOf(LOperacion), 0);
  LOperacion.wFunc := FO_DELETE;
  LOperacion.pFrom := PChar(LOrigen);
  // Sin diálogos: la confirmación ya la ha hecho el usuario en la página.
  LOperacion.fFlags := FOF_ALLOWUNDO or FOF_NOCONFIRMATION or FOF_SILENT or FOF_NOERRORUI;
  LResultado := SHFileOperation(LOperacion);
  Result := (LResultado = 0) and not Boolean(LOperacion.fAnyOperationsAborted);
  if not Result then
    AError := TrF('No se pudo enviar a la Papelera (código %d).', [LResultado]);
end;

end.
