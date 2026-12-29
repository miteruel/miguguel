// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.DatosParcelas;

// Los datos que usan las páginas de parcelas (carpetas duplicadas y vacías): totales, carpetas con su tamaño y firma, y lo que hace
// falta para valorar una eliminación. Solo lectura. Cada función devuelve las filas como texto, en el orden de columnas que dice
// su resumen.

interface

type
  TDatosParcelas = class sealed
  public
    /// <summary>Ruta raíz del trabajo. False si el trabajo no existe.</summary>
    class function RaizDelTrabajo(ATrabajoId: Integer; out ARaiz: string): Boolean; static;
    /// <summary>(ruta, tamaño) de las carpetas del trabajo con algo dentro.</summary>
    class function CarpetasConTamano(ATrabajoId: Integer): TArray<TArray<string>>; static;
    /// <summary>Una fila (cuántos archivos, suma de tamaños, contenidos distintos por hash).</summary>
    class function TotalesDeArchivos(ATrabajoId: Integer): TArray<string>; static;
    /// <summary>Cuántas carpetas tiene el trabajo.</summary>
    class function NumeroDeCarpetas(ATrabajoId: Integer): string; static;
    /// <summary>(id, ruta, firma, archivos, tamaño) de las carpetas con archivos y firma, las más grandes primero.</summary>
    class function CarpetasConFirma(ATrabajoId: Integer): TArray<TArray<string>>; static;
    /// <summary>Una fila (ruta, firma, ruta raíz del trabajo, tipo de trabajo, id del trabajo) de la carpeta, o ninguna.</summary>
    class function CarpetaConSuTrabajo(ACarpetaId: Integer): TArray<TArray<string>>; static;
    /// <summary>Cuántas carpetas del trabajo con archivos tienen esa firma.</summary>
    class function CopiasConFirma(ATrabajoId: Integer; const AFirma: string): string; static;
    /// <summary>(id, ruta) de las carpetas del trabajo sin archivos en toda su rama, por ruta.</summary>
    class function CarpetasVacias(ATrabajoId: Integer): TArray<TArray<string>>; static;
    /// <summary>Una fila (ruta, ruta raíz del trabajo, tipo de trabajo, archivos) de la carpeta, o ninguna.</summary>
    class function VaciaConSuTrabajo(ACarpetaId: Integer): TArray<TArray<string>>; static;
  end;

implementation

uses
  MiGuguel.Datos.Filas;

class function TDatosParcelas.RaizDelTrabajo(ATrabajoId: Integer; out ARaiz: string): Boolean;
var
  LFilas: TArray<TArray<string>>;
begin
  LFilas := TFilasDeTexto.Leer('SELECT ruta_raiz FROM trabajos WHERE id = ?', [ATrabajoId], 1);
  Result := Length(LFilas) > 0;
  if Result then
    ARaiz := LFilas[0][0]
  else
    ARaiz := '';
end;

class function TDatosParcelas.CarpetasConTamano(ATrabajoId: Integer): TArray<TArray<string>>;
begin
  // Los tamaños van como texto: es una segunda protección por si una conexión no lleva la regla de 64 bits de
  // TFabricaConexiones (sin ella, una carpeta de más de 2 GB llegaba negativa y la tarta pasaba del 100 %).
  Result := TFilasDeTexto.Leer('SELECT ruta, CAST(tamano AS TEXT) FROM parcelas_carpetas WHERE trabajo_id = ? AND tamano > 0',
    [ATrabajoId], 2);
end;

class function TDatosParcelas.TotalesDeArchivos(ATrabajoId: Integer): TArray<string>;
begin
  Result := TFilasDeTexto.Leer('SELECT COUNT(*), CAST(COALESCE(SUM(tamano), 0) AS TEXT), COUNT(DISTINCT hash) FROM parcelas_archivos ' +
    'WHERE trabajo_id = ?', [ATrabajoId], 3)[0];
end;

class function TDatosParcelas.NumeroDeCarpetas(ATrabajoId: Integer): string;
begin
  Result := TFilasDeTexto.Leer('SELECT COUNT(*) FROM parcelas_carpetas WHERE trabajo_id = ?', [ATrabajoId], 1)[0][0];
end;

class function TDatosParcelas.CarpetasConFirma(ATrabajoId: Integer): TArray<TArray<string>>;
begin
  Result := TFilasDeTexto.Leer('SELECT id, ruta, firma, archivos, CAST(tamano AS TEXT) FROM parcelas_carpetas WHERE trabajo_id = ? ' +
    'AND archivos > 0 AND firma <> '''' ORDER BY tamano DESC, ruta', [ATrabajoId], 5);
end;

class function TDatosParcelas.CarpetaConSuTrabajo(ACarpetaId: Integer): TArray<TArray<string>>;
begin
  Result := TFilasDeTexto.Leer('SELECT c.ruta, c.firma, t.ruta_raiz, t.tipo, c.trabajo_id FROM parcelas_carpetas c ' +
    'JOIN trabajos t ON t.id = c.trabajo_id WHERE c.id = ?', [ACarpetaId], 5);
end;

class function TDatosParcelas.CopiasConFirma(ATrabajoId: Integer; const AFirma: string): string;
begin
  Result := TFilasDeTexto.Leer('SELECT COUNT(*) FROM parcelas_carpetas WHERE trabajo_id = ? AND firma = ? AND archivos > 0',
    [ATrabajoId, AFirma], 1)[0][0];
end;

class function TDatosParcelas.CarpetasVacias(ATrabajoId: Integer): TArray<TArray<string>>;
begin
  Result := TFilasDeTexto.Leer('SELECT id, ruta FROM parcelas_carpetas WHERE trabajo_id = ? AND archivos = 0 ORDER BY ruta',
    [ATrabajoId], 2);
end;

class function TDatosParcelas.VaciaConSuTrabajo(ACarpetaId: Integer): TArray<TArray<string>>;
begin
  Result := TFilasDeTexto.Leer('SELECT c.ruta, t.ruta_raiz, t.tipo, c.archivos FROM parcelas_carpetas c ' +
    'JOIN trabajos t ON t.id = c.trabajo_id WHERE c.id = ?', [ACarpetaId], 4);
end;

end.