// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Recetas;

interface

type
  TReceta = record
    /// <summary>0 si todavía no se ha guardado.</summary>
    Id: Integer;
    Nombre: string;
    Descripcion: string;
    /// <summary>El JSON de TRecetas (MiGuguel.Nucleo.Recetas).</summary>
    Definicion: string;
    /// <summary>Sube con cada cambio: dice si otra pestaña la guardó antes.</summary>
    Version: Integer;
    Cambiada: string;
  end;

  /// <summary>Las recetas de la persona (esquema v60). No valida lo que contienen. Cada método toma su cerrojo.</summary>
  TAlmacenRecetas = class sealed
  public
    /// <summary>Por nombre.</summary>
    class function Listar: TArray<TReceta>; static;
    class function Obtener(AId: Integer; out AReceta: TReceta): Boolean; static;
    /// <summary>
    /// Crea la receta (Id = 0) o la cambia, y deja en AReceta su Id y su Version. False, con el motivo, si el nombre ya
    /// está usado o si Version no es la guardada.
    /// </summary>
    class function Guardar(var AReceta: TReceta; out AError: string): Boolean; static;
    class function Borrar(AId: Integer): Boolean; static;
  end;

implementation

uses
  System.SysUtils,
  FireDAC.Comp.Client,
  FireDAC.Stan.Param,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Datos.Conexion;

const
  Seleccion = 'SELECT id, nombre, descripcion, definicion, version, cambiada FROM recetas';

function Leer(AConsulta: TFDQuery): TReceta;
begin
  Result.Id := AConsulta.Fields[0].AsInteger;
  Result.Nombre := AConsulta.Fields[1].AsString;
  Result.Descripcion := AConsulta.Fields[2].AsString;
  Result.Definicion := AConsulta.Fields[3].AsString;
  Result.Version := AConsulta.Fields[4].AsInteger;
  Result.Cambiada := AConsulta.Fields[5].AsString;
end;

class function TAlmacenRecetas.Listar: TArray<TReceta>;
var
  LConsulta: TFDQuery;
begin
  Result := nil;
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open(Seleccion + ' ORDER BY nombre');
      while not LConsulta.Eof do
      begin
        Result := Result + [Leer(LConsulta)];
        LConsulta.Next;
      end;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TAlmacenRecetas.Obtener(AId: Integer; out AReceta: TReceta): Boolean;
var
  LConsulta: TFDQuery;
begin
  AReceta := Default(TReceta);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open(Seleccion + ' WHERE id = ?', [AId]);
      Result := not LConsulta.Eof;
      if Result then
        AReceta := Leer(LConsulta);
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TAlmacenRecetas.Guardar(var AReceta: TReceta; out AError: string): Boolean;
var
  LConsulta: TFDQuery;
begin
  AError := '';
  TFabricaConexiones.Bloquear;
  try
    if Integer(TFabricaConexiones.Conexion.ExecSQLScalar('SELECT COUNT(*) FROM recetas WHERE nombre = ? AND id <> ?',
      [AReceta.Nombre, AReceta.Id])) > 0 then
    begin
      AError := TrF('Ya hay otra receta llamada «%s».', [AReceta.Nombre]);
      Exit(False);
    end;
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      if AReceta.Id = 0 then
        LConsulta.SQL.Text := 'INSERT INTO recetas (nombre, descripcion, definicion, version, cambiada) VALUES (:nombre, ' +
          ':descripcion, :definicion, 1, :cambiada)'
      else
      begin
        LConsulta.SQL.Text := 'UPDATE recetas SET nombre = :nombre, descripcion = :descripcion, definicion = :definicion, ' +
          'version = version + 1, cambiada = :cambiada WHERE id = :id AND version = :version';
        LConsulta.ParamByName('id').AsInteger := AReceta.Id;
        LConsulta.ParamByName('version').AsInteger := AReceta.Version;
      end;
      AReceta.Cambiada := FormatDateTime('yyyy-mm-dd hh:nn:ss', Now);
      LConsulta.ParamByName('nombre').AsString := AReceta.Nombre;
      LConsulta.ParamByName('descripcion').AsString := AReceta.Descripcion;
      LConsulta.ParamByName('definicion').AsWideMemo := AReceta.Definicion;
      LConsulta.ParamByName('cambiada').AsString := AReceta.Cambiada;
      LConsulta.ExecSQL;
      if LConsulta.RowsAffected = 0 then
      begin
        AError := Tr('La receta se cambió o se borró en otra pestaña después de abrirla aquí. Guárdala con otro nombre como ' +
          'receta nueva, o vuelve a abrirla.');
        Exit(False);
      end;
      if AReceta.Id = 0 then
      begin
        AReceta.Id := Integer(TFabricaConexiones.Conexion.ExecSQLScalar('SELECT last_insert_rowid()'));
        AReceta.Version := 1;
      end
      else
        Inc(AReceta.Version);
      Result := True;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TAlmacenRecetas.Borrar(AId: Integer): Boolean;
begin
  TFabricaConexiones.Bloquear;
  try
    Result := TFabricaConexiones.Conexion.ExecSQL('DELETE FROM recetas WHERE id = ?', [AId]) > 0;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

end.
