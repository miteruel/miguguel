// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.CambiosRecientes;

// Últimos ficheros añadidos, cambiados o quitados por la indexación, de todos los trabajos, por fecha de indexación.
// Sale de cambios_historial, donde cada indexación registra lo que hizo. Solo lectura.

interface

uses
  FireDAC.Comp.Client;

type
  TCambioReciente = record
    TrabajoId: Integer;
    TrabajoNombre: string;
    Ruta: string;
    /// <summary>Fecha de la indexación que lo registró (yyyy-mm-dd hh:nn:ss.zzz).</summary>
    Fecha: string;
    /// <summary>False si el fichero ya no está en el índice: la indexación lo quitó.</summary>
    Existe: Boolean;
    /// <summary>Id del archivo en el índice, para enlazarlo al visor; 0 si ya no está.</summary>
    ArchivoId: Integer;
  end;

  TRepositorioCambiosRecientes = class sealed
  public
    /// <summary>Los ACantidad cambios más recientes de todos los trabajos (entre 1 y 200).</summary>
    class function Ultimos(AConexion: TFDConnection; ACantidad: Integer): TArray<TCambioReciente>; static;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Datos.Conexion;

class function TRepositorioCambiosRecientes.Ultimos(AConexion: TFDConnection; ACantidad: Integer): TArray<TCambioReciente>;
var
  LConsulta: TFDQuery;
  LFila: TCambioReciente;
  LCantidad: Integer;
begin
  Result := nil;
  LCantidad := ACantidad;
  if LCantidad < 1 then
    LCantidad := 1;
  if LCantidad > 200 then
    LCantidad := 200;

  TFabricaConexiones.BloquearLectura;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      // ParaLeer, no AConexion: quien llama pasa la compartida, y usarla aquí, sin su cerrojo, choca con el indexador
      // (FireDAC rompía su lista de consultas: «List index out of bounds» en TList<TDataSet>).
      LConsulta.Connection := TFabricaConexiones.ParaLeer(AConexion);
      LConsulta.SQL.Text := Format(
        'SELECT h.trabajo_id, t.nombre, h.ruta, h.fecha,' +
        ' (SELECT a.id FROM archivos a WHERE a.trabajo_id = h.trabajo_id AND a.ruta = h.ruta LIMIT 1) AS archivo_id' +
        ' FROM cambios_historial h JOIN trabajos t ON t.id = h.trabajo_id' +
        ' ORDER BY h.fecha DESC, h.id DESC LIMIT %d', [LCantidad]);
      LConsulta.Open;
      while not LConsulta.Eof do
      begin
        LFila.TrabajoId := LConsulta.FieldByName('trabajo_id').AsInteger;
        LFila.TrabajoNombre := LConsulta.FieldByName('nombre').AsString;
        LFila.Ruta := LConsulta.FieldByName('ruta').AsString;
        LFila.Fecha := LConsulta.FieldByName('fecha').AsString;
        LFila.ArchivoId := LConsulta.FieldByName('archivo_id').AsInteger;
        LFila.Existe := LFila.ArchivoId > 0;
        SetLength(Result, Length(Result) + 1);
        Result[High(Result)] := LFila;
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

end.
