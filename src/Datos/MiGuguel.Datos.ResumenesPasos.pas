// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.ResumenesPasos;

// Traza de la generación de los resúmenes de unidades: una fila por cada llamada al modelo. El orden 0 es el resumen final de la
// unidad; los órdenes 1..N son sus tramos (solo con ResumenesPorTramos). Guarda lo que se envió al modelo y lo que devolvió sin
// limpiar, para revisar después qué vio cada paso. Se borra al reindexar el archivo, igual que su resumen.

interface

type
  /// <summary>Un paso de la generación de un resumen: un tramo (orden 1 y siguientes) o el resumen final (orden 0).</summary>
  TPasoResumen = record
    Id: Integer;
    ArchivoId: Integer;
    Orden: Integer;
    /// <summary>Tramos de la unidad. En el resumen final, los que había aunque solo se resumieran algunos.</summary>
    Total: Integer;
    LineaDesde: Integer;
    LineaHasta: Integer;
    Modelo: string;
    /// <summary>Id del prompt usado: resumen.tramo, resumen.unidad o resumen.documento.</summary>
    Prompt: string;
    /// <summary>Texto que se envió al modelo.</summary>
    Entrada: string;
    /// <summary>Respuesta tal como la devolvió el modelo, sin limpiar.</summary>
    Respuesta: string;
    Fecha: string;
  end;

  TResumenesPasos = class sealed
  public const
    /// <summary>Caracteres que se guardan de la entrada y de la respuesta de cada paso.</summary>
    MaxTexto = 200000;
  public
    /// <summary>Borra los pasos de un archivo (al reindexarlo, o antes de volver a resumirlo).</summary>
    class procedure Borrar(AArchivoId: Integer); static;
    /// <summary>Guarda un paso. Toma el lock de la conexión por su cuenta: llamarla sin él tomado.</summary>
    class procedure Guardar(AArchivoId, AOrden, ATotal, ALineaDesde, ALineaHasta: Integer;
      const AModelo, APrompt, AEntrada, ARespuesta: string); static;
    /// <summary>Los pasos de un archivo: primero el resumen final (orden 0) y después los tramos en orden.</summary>
    class function Listar(AArchivoId: Integer): TArray<TPasoResumen>; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Ramas;

class procedure TResumenesPasos.Borrar(AArchivoId: Integer);
begin
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL('DELETE FROM resumenes_pasos WHERE archivo_id = ?', [AArchivoId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TResumenesPasos.Guardar(AArchivoId, AOrden, ATotal, ALineaDesde, ALineaHasta: Integer;
  const AModelo, APrompt, AEntrada, ARespuesta: string);
begin
  TFabricaConexiones.Bloquear;
  try
    if not TRamas.SigueArchivo(TFabricaConexiones.Conexion, AArchivoId) then
      Exit;
    TFabricaConexiones.Conexion.ExecSQL(
      'INSERT INTO resumenes_pasos (archivo_id, orden, total, lineas_desde, lineas_hasta, modelo, prompt, entrada, respuesta, fecha) ' +
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [AArchivoId, AOrden, ATotal, ALineaDesde, ALineaHasta, AModelo, APrompt, Copy(AEntrada, 1, MaxTexto),
       Copy(ARespuesta, 1, MaxTexto), FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now)]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TResumenesPasos.Listar(AArchivoId: Integer): TArray<TPasoResumen>;
var
  LConsulta: TFDQuery;
  LLista: TList<TPasoResumen>;
  LPaso: TPasoResumen;
begin
  LLista := TList<TPasoResumen>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT id, archivo_id, orden, total, lineas_desde, lineas_hasta, modelo, prompt, entrada, respuesta, fecha ' +
        'FROM resumenes_pasos WHERE archivo_id = ? ORDER BY orden, id', [AArchivoId]);
      while not LConsulta.Eof do
      begin
        LPaso := Default(TPasoResumen);
        LPaso.Id := LConsulta.Fields[0].AsInteger;
        LPaso.ArchivoId := LConsulta.Fields[1].AsInteger;
        LPaso.Orden := LConsulta.Fields[2].AsInteger;
        LPaso.Total := LConsulta.Fields[3].AsInteger;
        LPaso.LineaDesde := LConsulta.Fields[4].AsInteger;
        LPaso.LineaHasta := LConsulta.Fields[5].AsInteger;
        LPaso.Modelo := LConsulta.Fields[6].AsString;
        LPaso.Prompt := LConsulta.Fields[7].AsString;
        LPaso.Entrada := LConsulta.Fields[8].AsString;
        LPaso.Respuesta := LConsulta.Fields[9].AsString;
        LPaso.Fecha := LConsulta.Fields[10].AsString;
        LLista.Add(LPaso);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

end.
