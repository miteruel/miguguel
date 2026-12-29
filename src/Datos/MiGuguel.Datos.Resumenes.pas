// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Resumenes;

// Los resúmenes que un modelo escribe de cada archivo y de cada carpeta en la fase de resúmenes (tablas resumenes y
// resumenes_carpetas) y su limpieza del historial repetido, que es lo único que borra.

interface

type
  /// <summary>El resumen de una unidad y la carpeta donde está.</summary>
  TUnidadConResumen = record
    CarpetaId: Integer;
    Nombre: string;
    Texto: string;
  end;

  /// <summary>El ultraresumen de una carpeta (o de la raíz del trabajo): texto, modelo y fecha en que se hizo.</summary>
  TUltraresumenCarpeta = record
    CarpetaId: Integer;
    Ruta: string;
    Texto: string;
    Modelo: string;
    Fecha: string;
  end;

  TRepositorioResumenes = class sealed
  public
    /// <summary>Los resúmenes de las unidades de un trabajo, por nombre de unidad.</summary>
    class function DeLasUnidades(ATrabajoId: Integer): TArray<TUnidadConResumen>; static;
    /// <summary>El ultraresumen de la carpeta raíz del trabajo. False si todavía no lo hay.</summary>
    class function DeLaRaiz(ATrabajoId: Integer; out AUltraresumen: TUltraresumenCarpeta): Boolean; static;
    /// <summary>Todas las carpetas del trabajo por ruta; Texto y Fecha vacíos en las que no tienen ultraresumen.</summary>
    class function DeLasCarpetas(ATrabajoId: Integer): TArray<TUltraresumenCarpeta>; static;
    /// <summary>
    /// Cuántas versiones anteriores del historial de ultraresúmenes del trabajo repiten el texto de una versión más reciente de la
    /// misma carpeta.
    /// </summary>
    class function ContarHistorialRepetido(ATrabajoId: Integer): Integer; static;
    /// <summary>Borra esas versiones repetidas del historial y devuelve cuántas. Escribe: toma el cerrojo de la conexión compartida.</summary>
    class function BorrarHistorialRepetido(ATrabajoId: Integer): Integer; static;
    /// <summary>
    /// Los ids de los trabajos con algún resumen de unidad guardado, ordenados. Parte de los resúmenes, que son muchos menos
    /// que los archivos: la lista de trabajos la pide cada segundo mientras hay algo en marcha.
    /// </summary>
    class function TrabajosConResumenes: TArray<Integer>; static;
    /// <summary>El resumen de un archivo tal como está guardado, o vacío si no lo tiene o la base no responde.</summary>
    class function DeArchivo(AArchivoId: Integer): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.SysUtils,
  System.Variants,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

class function TRepositorioResumenes.DeArchivo(AArchivoId: Integer): string;
begin
  Result := '';
  TFabricaConexiones.BloquearLectura;
  try
    try
      Result := VarToStr(TFabricaConexiones.Conexion.ExecSQLScalar('SELECT texto FROM resumenes WHERE archivo_id = ?',
        [AArchivoId]));
    except
      Result := '';
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TRepositorioResumenes.TrabajosConResumenes: TArray<Integer>;
var
  LConsulta: TFDQuery;
begin
  Result := [];
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      // CROSS JOIN fija el orden: primero los resúmenes y después el archivo de cada uno, por su clave.
      LConsulta.Open('SELECT DISTINCT a.trabajo_id FROM resumenes r CROSS JOIN archivos a ON a.id = r.archivo_id ORDER BY 1');
      while not LConsulta.Eof do
      begin
        Result := Result + [LConsulta.Fields[0].AsInteger];
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;

class function TRepositorioResumenes.DeLasUnidades(ATrabajoId: Integer): TArray<TUnidadConResumen>;
var
  LConsulta: TFDQuery;
  LLista: TList<TUnidadConResumen>;
  LUnidad: TUnidadConResumen;
begin
  LLista := TList<TUnidadConResumen>.Create;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      TFabricaConexiones.BloquearLectura;
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LConsulta.Open('SELECT a.carpeta_id, a.nombre, r.texto FROM archivos a JOIN resumenes r ON r.archivo_id = a.id ' +
          'WHERE a.trabajo_id = ? ORDER BY a.nombre', [ATrabajoId]);
        while not LConsulta.Eof do
        begin
          LUnidad.CarpetaId := LConsulta.Fields[0].AsInteger;
          LUnidad.Nombre := LConsulta.Fields[1].AsString;
          LUnidad.Texto := LConsulta.Fields[2].AsString;
          LLista.Add(LUnidad);
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        TFabricaConexiones.DesbloquearLectura;
      end;
    finally
      LConsulta.Free;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TRepositorioResumenes.DeLaRaiz(ATrabajoId: Integer; out AUltraresumen: TUltraresumenCarpeta): Boolean;
var
  LConsulta: TFDQuery;
begin
  Result := False;
  AUltraresumen := Default(TUltraresumenCarpeta);
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT rc.texto, rc.modelo, rc.fecha FROM resumenes_carpetas rc JOIN carpetas c ON c.id = rc.carpeta_id ' +
        'WHERE c.trabajo_id = ? AND c.carpeta_padre_id IS NULL', [ATrabajoId]);
      if not LConsulta.Eof then
      begin
        AUltraresumen.Texto := LConsulta.Fields[0].AsString;
        AUltraresumen.Modelo := LConsulta.Fields[1].AsString;
        AUltraresumen.Fecha := LConsulta.Fields[2].AsString;
        Result := True;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;

class function TRepositorioResumenes.DeLasCarpetas(ATrabajoId: Integer): TArray<TUltraresumenCarpeta>;
var
  LConsulta: TFDQuery;
  LLista: TList<TUltraresumenCarpeta>;
  LCarpeta: TUltraresumenCarpeta;
begin
  LLista := TList<TUltraresumenCarpeta>.Create;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      TFabricaConexiones.BloquearLectura;
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LConsulta.Open('SELECT c.id, c.ruta, COALESCE(rc.texto, ''''), COALESCE(rc.fecha, ''''), COALESCE(rc.modelo, '''') ' +
          'FROM carpetas c LEFT JOIN resumenes_carpetas rc ON rc.carpeta_id = c.id WHERE c.trabajo_id = ? ORDER BY c.ruta',
          [ATrabajoId]);
        while not LConsulta.Eof do
        begin
          LCarpeta.CarpetaId := LConsulta.Fields[0].AsInteger;
          LCarpeta.Ruta := LConsulta.Fields[1].AsString;
          LCarpeta.Texto := LConsulta.Fields[2].AsString;
          LCarpeta.Fecha := LConsulta.Fields[3].AsString;
          LCarpeta.Modelo := LConsulta.Fields[4].AsString;
          LLista.Add(LCarpeta);
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        TFabricaConexiones.DesbloquearLectura;
      end;
    finally
      LConsulta.Free;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;
const
  // Versiones anteriores (de una carpeta) cuyo texto ya aparece en una versión más reciente de esa misma carpeta.
  HistorialRepetido = 'FROM resumenes_carpetas_historial WHERE trabajo_id = ? AND EXISTS (SELECT 1 FROM ' +
    'resumenes_carpetas_historial h2 WHERE h2.carpeta_id = resumenes_carpetas_historial.carpeta_id AND ' +
    'h2.texto = resumenes_carpetas_historial.texto AND h2.id > resumenes_carpetas_historial.id)';

class function TRepositorioResumenes.ContarHistorialRepetido(ATrabajoId: Integer): Integer;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT COUNT(*) ' + HistorialRepetido, [ATrabajoId]);
      Result := Integer(LConsulta.Fields[0].AsLargeInt);
      LConsulta.Close;
    finally
      TFabricaConexiones.Desbloquear;
    end;
  finally
    LConsulta.Free;
  end;
end;

class function TRepositorioResumenes.BorrarHistorialRepetido(ATrabajoId: Integer): Integer;
begin
  TFabricaConexiones.Bloquear;
  try
    Result := TFabricaConexiones.Conexion.ExecSQL('DELETE ' + HistorialRepetido, [ATrabajoId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;
end.