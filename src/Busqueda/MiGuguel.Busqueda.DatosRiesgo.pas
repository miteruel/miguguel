// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.DatosRiesgo;

// Los datos que usan las páginas «Mapa de riesgo de cambio» y «Borrador de revisión»: carpetas, unidades que dependen de ellas,
// cambios y derivas recientes, y lo que cambió en la última indexación. Solo lectura. Cada función devuelve las filas como texto,
// en el orden de columnas que dice su resumen.

interface

type
  TDatosRiesgo = class sealed
  public
    /// <summary>(id, ruta) de las carpetas del trabajo.</summary>
    class function Carpetas(ATrabajoId: Integer): TArray<TArray<string>>; static;
    /// <summary>(carpeta_id, cuántos archivos de fuera usan alguna unidad de esa carpeta).</summary>
    class function DependientesPorCarpeta(ATrabajoId: Integer): TArray<TArray<string>>; static;
    /// <summary>(ruta) de cada cambio registrado desde AFecha (yyyy-mm-dd).</summary>
    class function CambiosDesde(ATrabajoId: Integer; const AFecha: string): TArray<TArray<string>>; static;
    /// <summary>(carpeta_id, cuántas veces cambió su ultraresumen) desde AFecha.</summary>
    class function DerivasDesde(ATrabajoId: Integer; const AFecha: string): TArray<TArray<string>>; static;
    /// <summary>Nombre del trabajo si existe y es de código (no de parcelas); vacío si no.</summary>
    class function NombreSiEsDeCodigo(ATrabajoId: Integer): string; static;
    /// <summary>
    /// Archivos nuevos o modificados en la última indexación: (ruta, unidad en minúsculas, unidad, resumen, ruta de su carpeta,
    /// resumen de su carpeta).
    /// </summary>
    class function CambiadosEnLaUltima(ATrabajoId: Integer): TArray<TArray<string>>; static;
    /// <summary>(ruta del archivo, unidad que usa) de todo el trabajo.</summary>
    class function Dependencias(ATrabajoId: Integer): TArray<TArray<string>>; static;
    /// <summary>(unidad en minúsculas, unidad que usa) de todo el trabajo: las aristas del grafo.</summary>
    class function Aristas(ATrabajoId: Integer): TArray<TArray<string>>; static;
  end;

implementation

uses
  MiGuguel.Datos.Filas,
  MiGuguel.Datos.Trabajos;

class function TDatosRiesgo.Carpetas(ATrabajoId: Integer): TArray<TArray<string>>;
begin
  Result := TFilasDeTexto.Leer('SELECT id, ruta FROM carpetas WHERE trabajo_id = ?', [ATrabajoId], 2);
end;

class function TDatosRiesgo.DependientesPorCarpeta(ATrabajoId: Integer): TArray<TArray<string>>;
begin
  Result := TFilasDeTexto.Leer('SELECT ua.carpeta_id, COUNT(DISTINCT d.archivo_id) FROM simbolos su ' +
    'JOIN archivos ua ON ua.id = su.archivo_id JOIN dependencias d ON d.unidad = su.nombre_minusculas ' +
    'WHERE ua.trabajo_id = ? AND su.tipo = ''unit'' AND d.archivo_id <> ua.id GROUP BY ua.carpeta_id', [ATrabajoId], 2);
end;

class function TDatosRiesgo.CambiosDesde(ATrabajoId: Integer; const AFecha: string): TArray<TArray<string>>;
begin
  Result := TFilasDeTexto.Leer('SELECT ruta FROM cambios_historial WHERE trabajo_id = ? AND fecha >= ?',
    [ATrabajoId, AFecha], 1);
end;

class function TDatosRiesgo.DerivasDesde(ATrabajoId: Integer; const AFecha: string): TArray<TArray<string>>;
begin
  Result := TFilasDeTexto.Leer('SELECT carpeta_id, COUNT(*) FROM resumenes_carpetas_historial WHERE trabajo_id = ? ' +
    'AND fecha >= ? AND cambio <> '''' GROUP BY carpeta_id', [ATrabajoId, AFecha], 2);
end;

class function TDatosRiesgo.NombreSiEsDeCodigo(ATrabajoId: Integer): string;
var
  LFilas: TArray<TArray<string>>;
begin
  Result := '';
  LFilas := TFilasDeTexto.Leer('SELECT nombre FROM trabajos WHERE id = ? AND tipo <> ?',
    [ATrabajoId, TipoTrabajoParcelas], 1);
  if Length(LFilas) > 0 then
    Result := LFilas[0][0];
end;

class function TDatosRiesgo.CambiadosEnLaUltima(ATrabajoId: Integer): TArray<TArray<string>>;
begin
  Result := TFilasDeTexto.Leer('SELECT a.ruta, s.nombre_minusculas, s.nombre, COALESCE(r.texto, ''''), COALESCE(k.ruta, ''''), ' +
    'COALESCE(rc.texto, '''') FROM cambios c JOIN archivos a ON a.ruta = c.ruta AND a.trabajo_id = c.trabajo_id ' +
    'JOIN simbolos s ON s.archivo_id = a.id AND s.tipo = ''unit'' LEFT JOIN resumenes r ON r.archivo_id = a.id ' +
    'LEFT JOIN carpetas k ON k.id = a.carpeta_id LEFT JOIN resumenes_carpetas rc ON rc.carpeta_id = a.carpeta_id ' +
    'WHERE c.trabajo_id = ? AND c.tipo IN (''nuevo'', ''modificado'') ORDER BY k.ruta, a.ruta', [ATrabajoId], 6);
end;

class function TDatosRiesgo.Dependencias(ATrabajoId: Integer): TArray<TArray<string>>;
begin
  Result := TFilasDeTexto.Leer('SELECT a2.ruta, d.unidad FROM dependencias d JOIN archivos a2 ON a2.id = d.archivo_id ' +
    'WHERE a2.trabajo_id = ?', [ATrabajoId], 2);
end;

class function TDatosRiesgo.Aristas(ATrabajoId: Integer): TArray<TArray<string>>;
begin
  Result := TFilasDeTexto.Leer('SELECT us.nombre_minusculas, d.unidad FROM dependencias d JOIN archivos a ON a.id = d.archivo_id ' +
    'JOIN simbolos us ON us.archivo_id = a.id AND us.tipo = ''unit'' WHERE a.trabajo_id = ?', [ATrabajoId], 2);
end;

end.