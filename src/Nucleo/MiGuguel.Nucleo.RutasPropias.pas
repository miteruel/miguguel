// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.RutasPropias;

// Rutas de la propia aplicación que no deben indexarse: su base de datos y la carpeta datos\. Las fija la aplicación
// cada vez que cambia la base activa. Vive aparte para que los adaptadores la consulten sin depender de
// MiGuguel.Aplicacion.Aplicacion (ese uso cerraba un ciclo: Aplicacion → Gestor → Motor → Registro → Sqlite → Aplicacion).

interface

type
  TRutasPropias = class sealed
  public
    /// <summary>Fija la base activa y la carpeta de la aplicación (la que contiene datos\).</summary>
    class procedure Fijar(const ARutaBaseDatos, ACarpetaBase: string); static;
    /// <summary>True si ARuta es la base de datos de la aplicación o está dentro de su carpeta datos\.</summary>
    class function EsPropia(const ARuta: string): Boolean; static;
  end;

implementation

uses
  System.IOUtils,
  System.StrUtils,
  System.SysUtils;

var
  GRutaBaseDatos: string;
  GCarpetaBase: string;

class procedure TRutasPropias.Fijar(const ARutaBaseDatos, ACarpetaBase: string);
begin
  GRutaBaseDatos := ARutaBaseDatos;
  GCarpetaBase := ACarpetaBase;
end;

class function TRutasPropias.EsPropia(const ARuta: string): Boolean;
begin
  Result := SameText(ARuta, GRutaBaseDatos) or SameText(ExtractFileName(ARuta), 'miguguel.db') or
    StartsText(IncludeTrailingPathDelimiter(TPath.Combine(GCarpetaBase, 'datos')), ARuta);
end;

end.
