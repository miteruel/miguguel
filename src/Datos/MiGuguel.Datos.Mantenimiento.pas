// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Mantenimiento;

interface

type
  /// <summary>
  /// Espacio libre de la base de datos y su compactación con VACUUM. Las páginas libres aparecen al borrar trabajos:
  /// SQLite no devuelve ese espacio al sistema hasta compactar. Cada consulta toma el lock de la conexión compartida.
  /// </summary>
  TMantenimientoBase = class sealed
  public
    /// <summary>Bytes que ocupan las páginas libres: lo que liberaría VACUUM.</summary>
    class function EspacioRecuperable: Int64; static;
    /// <summary>
    /// Compacta la base con VACUUM y devuelve los bytes liberados. Mantiene el lock de la conexión durante todo el
    /// VACUUM, así que nadie más usa la base mientras dura. No debe llamarse con trabajos de indexación activos.
    /// </summary>
    class function Compactar: Int64; static;
  end;

implementation

uses
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

class function TMantenimientoBase.EspacioRecuperable: Int64;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT freelist_count * page_size FROM pragma_freelist_count(), pragma_page_size()');
      Result := LConsulta.Fields[0].AsLargeInt;
      LConsulta.Close;
    finally
      TFabricaConexiones.Desbloquear;
    end;
  finally
    LConsulta.Free;
  end;
end;

class function TMantenimientoBase.Compactar: Int64;
begin
  Result := EspacioRecuperable;
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL('VACUUM');
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

end.
