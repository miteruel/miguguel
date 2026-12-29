// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.DatosLectura;

// Los datos que usan las páginas de lectura: código compartido entre trabajos, ruta de lectura de unidades, historia del
// ultraresumen de una carpeta, sus suscriptores y el boletín de cambios. Solo lectura. Cada función devuelve las filas como texto,
// en el orden de columnas que dice su resumen.

interface

type
  TDatosLectura = class sealed
  public
    /// <summary>
    /// (carpeta_id, trabajo, ruta de la carpeta, nombre, hash, tamaño) de los archivos con hash de los trabajos de código visibles,
    /// por carpeta y nombre. Con ellos se calcula la firma de cada carpeta.
    /// </summary>
    class function ArchivosDeCodigoConHash: TArray<TArray<string>>; static;
    /// <summary>
    /// (firma, trabajo, ruta, archivos, tamaño) de las carpetas de trabajos de parcelas cuya firma se repite entre trabajos
    /// distintos, las más grandes primero.
    /// </summary>
    class function CarpetasDeParcelasRepetidas: TArray<TArray<string>>; static;
    /// <summary>(nombre en minúsculas, nombre, ruta, id del archivo, resumen) de las unidades del trabajo, hasta ALimite.</summary>
    class function Unidades(ATrabajoId, ALimite: Integer): TArray<TArray<string>>; static;
    /// <summary>(unidad, unidad que usa) de cada dependencia del trabajo: las aristas del grafo de lectura.</summary>
    class function AristasDeUnidades(ATrabajoId: Integer): TArray<TArray<string>>; static;
    /// <summary>Una fila (ruta) de la carpeta, o ninguna si no existe.</summary>
    class function RutaDeCarpeta(ACarpetaId: Integer): TArray<TArray<string>>; static;
    /// <summary>(sesion) de quienes siguen los cambios de la carpeta, por nombre.</summary>
    class function Suscriptores(ACarpetaId: Integer): TArray<TArray<string>>; static;
    /// <summary>Una fila (texto, fecha) del ultraresumen vigente de la carpeta, o ninguna.</summary>
    class function UltraresumenActual(ACarpetaId: Integer): TArray<TArray<string>>; static;
    /// <summary>(texto, cambio, fecha) de las últimas ALimite versiones del ultraresumen de la carpeta, la más reciente primero.</summary>
    class function VersionesAnteriores(ACarpetaId, ALimite: Integer): TArray<TArray<string>>; static;
    /// <summary>Una fila (nombre) del trabajo, o ninguna si no existe.</summary>
    class function NombreDelTrabajo(ATrabajoId: Integer): TArray<TArray<string>>; static;
    /// <summary>(ruta de carpeta, fecha, cambio) de la historia del trabajo desde ADesde, hasta ALimite filas.</summary>
    class function CambiosDelHistorial(ATrabajoId: Integer; const ADesde: string; ALimite: Integer): TArray<TArray<string>>; static;
    /// <summary>Una fila (id) si la carpeta existe, o ninguna.</summary>
    class function ExisteCarpeta(ACarpetaId: Integer): TArray<TArray<string>>; static;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Datos.Filas,
  MiGuguel.Datos.Trabajos;

class function TDatosLectura.ArchivosDeCodigoConHash: TArray<TArray<string>>;
begin
  Result := TFilasDeTexto.Leer('SELECT a.carpeta_id, t.nombre, c.ruta, a.nombre, a.hash, a.tamano FROM archivos a ' +
    'JOIN carpetas c ON c.id = a.carpeta_id JOIN trabajos t ON t.id = a.trabajo_id ' +
    'WHERE t.tipo = ? AND t.visible = 1 AND a.hash IS NOT NULL AND a.hash <> '''' ' +
    'ORDER BY a.carpeta_id, a.nombre', [TipoTrabajoCodigo], 6);
end;

class function TDatosLectura.CarpetasDeParcelasRepetidas: TArray<TArray<string>>;
begin
  // El tamaño va como texto: segunda protección, además de la regla de 64 bits de TFabricaConexiones, para tamaños de más de 2 GB.
  Result := TFilasDeTexto.Leer('SELECT c.firma, t.nombre, c.ruta, c.archivos, CAST(c.tamano AS TEXT) FROM parcelas_carpetas c ' +
    'JOIN trabajos t ON t.id = c.trabajo_id WHERE t.tipo = ? AND c.archivos > 0 AND c.firma <> '''' ' +
    'AND c.firma IN (SELECT firma FROM parcelas_carpetas WHERE archivos > 0 AND firma <> '''' ' +
    'GROUP BY firma HAVING COUNT(DISTINCT trabajo_id) > 1) ORDER BY c.tamano DESC, c.ruta LIMIT 5000',
    [TipoTrabajoParcelas], 5);
end;

class function TDatosLectura.Unidades(ATrabajoId, ALimite: Integer): TArray<TArray<string>>;
begin
  Result := TFilasDeTexto.Leer('SELECT s.nombre_minusculas, s.nombre, a.ruta, a.id, COALESCE(r.texto, '''') ' +
    'FROM simbolos s JOIN archivos a ON a.id = s.archivo_id LEFT JOIN resumenes r ON r.archivo_id = a.id ' +
    'WHERE a.trabajo_id = ? AND s.tipo = ? ORDER BY s.nombre_minusculas LIMIT ' + IntToStr(ALimite),
    [ATrabajoId, 'unit'], 5);
end;

class function TDatosLectura.AristasDeUnidades(ATrabajoId: Integer): TArray<TArray<string>>;
begin
  Result := TFilasDeTexto.Leer('SELECT u.nombre_minusculas, d.unidad FROM dependencias d ' +
    'JOIN archivos a ON a.id = d.archivo_id JOIN simbolos u ON u.archivo_id = a.id AND u.tipo = ? ' +
    'WHERE a.trabajo_id = ?', ['unit', ATrabajoId], 2);
end;

class function TDatosLectura.RutaDeCarpeta(ACarpetaId: Integer): TArray<TArray<string>>;
begin
  Result := TFilasDeTexto.Leer('SELECT ruta FROM carpetas WHERE id = ?', [ACarpetaId], 1);
end;

class function TDatosLectura.Suscriptores(ACarpetaId: Integer): TArray<TArray<string>>;
begin
  Result := TFilasDeTexto.Leer('SELECT sesion FROM suscripciones_carpeta WHERE carpeta_id = ? ORDER BY sesion', [ACarpetaId], 1);
end;

class function TDatosLectura.UltraresumenActual(ACarpetaId: Integer): TArray<TArray<string>>;
begin
  Result := TFilasDeTexto.Leer('SELECT texto, fecha FROM resumenes_carpetas WHERE carpeta_id = ?', [ACarpetaId], 2);
end;

class function TDatosLectura.VersionesAnteriores(ACarpetaId, ALimite: Integer): TArray<TArray<string>>;
begin
  Result := TFilasDeTexto.Leer('SELECT texto, cambio, fecha FROM resumenes_carpetas_historial WHERE carpeta_id = ? ' +
    'ORDER BY id DESC LIMIT ' + IntToStr(ALimite), [ACarpetaId], 3);
end;

class function TDatosLectura.NombreDelTrabajo(ATrabajoId: Integer): TArray<TArray<string>>;
begin
  Result := TFilasDeTexto.Leer('SELECT nombre FROM trabajos WHERE id = ?', [ATrabajoId], 1);
end;

class function TDatosLectura.CambiosDelHistorial(ATrabajoId: Integer; const ADesde: string;
  ALimite: Integer): TArray<TArray<string>>;
begin
  Result := TFilasDeTexto.Leer('SELECT c.ruta, h.fecha, h.cambio FROM resumenes_carpetas_historial h ' +
    'JOIN carpetas c ON c.id = h.carpeta_id WHERE h.trabajo_id = ? AND h.fecha >= ? ' +
    'ORDER BY c.ruta, h.fecha DESC LIMIT ' + IntToStr(ALimite), [ATrabajoId, ADesde], 3);
end;

class function TDatosLectura.ExisteCarpeta(ACarpetaId: Integer): TArray<TArray<string>>;
begin
  Result := TFilasDeTexto.Leer('SELECT id FROM carpetas WHERE id = ?', [ACarpetaId], 1);
end;

end.