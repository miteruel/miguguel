// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.CacheEstaticos;

// Validación de caché de los archivos estáticos (CSS, JS, imágenes). El servidor los enviaba siempre enteros, sin ETag:
// con la etiqueta, el navegador pregunta si cambió y recibe un 304 vacío en lugar del archivo.

interface

type
  TCacheEstaticos = class sealed
  public
    /// <summary>
    /// Etiqueta del archivo (entre comillas): su tamaño y su fecha de modificación. Cambia si cambia el archivo.
    /// Vacía si el archivo no existe.
    /// </summary>
    class function EtagDe(const ARuta: string): string; static;
    /// <summary>
    /// True si la cabecera If-None-Match incluye AEtag. Admite varias etiquetas separadas por comas, el prefijo W/
    /// de las débiles y el comodín «*». Una cabecera vacía no coincide.
    /// </summary>
    class function Coincide(const ACabecera, AEtag: string): Boolean; static;
  end;

implementation

uses
  System.SysUtils;

class function TCacheEstaticos.EtagDe(const ARuta: string): string;
var
  LBusqueda: TSearchRec;
begin
  Result := '';
  if FindFirst(ARuta, faAnyFile, LBusqueda) <> 0 then
    Exit;
  try
    Result := '"' + IntToHex(LBusqueda.Size, 1) + '-' + IntToHex(Round(LBusqueda.TimeStamp * 86400000), 1) + '"';
  finally
    FindClose(LBusqueda);
  end;
end;

class function TCacheEstaticos.Coincide(const ACabecera, AEtag: string): Boolean;
var
  LParte, LEtiqueta: string;
begin
  Result := False;
  if (Trim(ACabecera) = '') or (AEtag = '') then
    Exit;
  if Trim(ACabecera) = '*' then
    Exit(True);
  for LParte in ACabecera.Split([',']) do
  begin
    LEtiqueta := Trim(LParte);
    if LEtiqueta.StartsWith('W/') then
      LEtiqueta := Copy(LEtiqueta, 3, MaxInt);
    if LEtiqueta = AEtag then
      Exit(True);
  end;
end;

end.
