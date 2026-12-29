// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Fotos;

interface

uses
  FireDAC.Comp.Client;

type
  /// <summary>Recuento de un trabajo en un momento: archivos, unidades y rutinas.</summary>
  TFoto = record
    Fecha: string;
    Archivos: Integer;
    Unidades: Integer;
    Rutinas: Integer;
  end;

  /// <summary>Fotografías del trabajo tomadas al terminar cada indexación completa.</summary>
  TFotos = class sealed
  public
    class procedure Registrar(AConexion: TFDConnection; ATrabajo: Integer); static;
    /// <summary>Fotografías del trabajo, de la más antigua a la más reciente.</summary>
    class function Historial(AConexion: TFDConnection; ATrabajo: Integer): TArray<TFoto>; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.SysUtils,
  MiGuguel.Datos.Conexion;

class procedure TFotos.Registrar(AConexion: TFDConnection; ATrabajo: Integer);
begin
  TFabricaConexiones.Bloquear;
  try
    AConexion.ExecSQL(
      'INSERT INTO fotos (trabajo_id, fecha, archivos, unidades, rutinas) VALUES (?, ?, ' +
      '(SELECT COUNT(*) FROM archivos WHERE trabajo_id = ?), ' +
      '(SELECT COUNT(*) FROM simbolos s JOIN archivos a ON a.id = s.archivo_id WHERE a.trabajo_id = ? AND s.tipo = ''unit''), ' +
      '(SELECT COUNT(*) FROM simbolos s JOIN archivos a ON a.id = s.archivo_id WHERE a.trabajo_id = ? AND ' +
      's.tipo IN (''procedure'', ''function'', ''constructor'', ''destructor'')))',
      [ATrabajo, FormatDateTime('yyyy-mm-dd hh:nn:ss', Now), ATrabajo, ATrabajo, ATrabajo]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TFotos.Historial(AConexion: TFDConnection; ATrabajo: Integer): TArray<TFoto>;
var
  LConsulta: TFDQuery;
  LLista: TList<TFoto>;
  LFoto: TFoto;
begin
  LLista := TList<TFoto>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := AConexion;
    LConsulta.Open('SELECT fecha, archivos, unidades, rutinas FROM fotos WHERE trabajo_id = ? ORDER BY id', [ATrabajo]);
    while not LConsulta.Eof do
    begin
      LFoto.Fecha := LConsulta.Fields[0].AsString;
      LFoto.Archivos := LConsulta.Fields[1].AsInteger;
      LFoto.Unidades := LConsulta.Fields[2].AsInteger;
      LFoto.Rutinas := LConsulta.Fields[3].AsInteger;
      LLista.Add(LFoto);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
    LLista.Free;
  end;
end;

end.
