// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Filas;

// Lee las filas de una consulta de solo lectura como texto. Es el ayudante común de las unidades que devuelven tablas pequeñas a
// las páginas de análisis (riesgo, parcelas, lectura): cada llamada usa su propio TFDQuery y la conexión de lectura.

interface

type
  TFilasDeTexto = class sealed
  public
    /// <summary>
    /// Las filas de ASql con AColumnas columnas, cada valor como texto. Los valores del cliente van en AValores, nunca dentro del
    /// texto de la consulta. Una excepción de la base se propaga.
    /// </summary>
    class function Leer(const ASql: string; const AValores: array of Variant; AColumnas: Integer): TArray<TArray<string>>; static;
  end;

implementation

uses
  System.Generics.Collections,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

class function TFilasDeTexto.Leer(const ASql: string; const AValores: array of Variant;
  AColumnas: Integer): TArray<TArray<string>>;
var
  LConsulta: TFDQuery;
  LLista: TList<TArray<string>>;
  LFila: TArray<string>;
  I: Integer;
begin
  LLista := TList<TArray<string>>.Create;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      TFabricaConexiones.BloquearLectura;
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LConsulta.Open(ASql, AValores);
        while not LConsulta.Eof do
        begin
          SetLength(LFila, AColumnas);
          for I := 0 to AColumnas - 1 do
            LFila[I] := LConsulta.Fields[I].AsString;
          LLista.Add(LFila);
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

end.