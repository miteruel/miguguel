// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Parejas;

interface

type
  /// <summary>Un ordenador emparejado: cómo llegar a él y la clave que comparten.</summary>
  TPareja = record
    Id: Integer;
    /// <summary>Nombre con el que el otro ordenador se presenta (único).</summary>
    Nombre: string;
    /// <summary>Dirección de su listener de parejas, por ejemplo http://192.168.1.20:8081.</summary>
    Url: string;
    /// <summary>Clave HMAC compartida. No se muestra nunca en la web.</summary>
    Secreto: string;
    Creado: string;
  end;

  /// <summary>Con qué usuario y puertos se abre el escritorio o la consola de una pareja. Nunca una contraseña.</summary>
  TAjustesConexion = record
    Usuario: string;
    PuertoVentana: Integer;
    PuertoConsola: Integer;
  end;

  /// <summary>Parejas emparejadas. Cada método toma el lock de la conexión compartida.</summary>
  TParejas = class sealed
  public
    class function Listar: TArray<TPareja>; static;
    class function Obtener(AId: Integer; out APareja: TPareja): Boolean; static;
    class function BuscarPorNombre(const ANombre: string; out APareja: TPareja): Boolean; static;
    /// <summary>Guarda una pareja nueva. Lanza EArgumentException si ya existe otra con ese nombre.</summary>
    class procedure Guardar(const ANombre, AUrl, ASecreto: string); static;
    class procedure Borrar(AId: Integer); static;
    /// <summary>Los de esa pareja o, si no se han guardado, sin usuario y con los puertos habituales.</summary>
    class function Ajustes(AId: Integer): TAjustesConexion; static;
    class procedure GuardarAjustes(AId: Integer; const AAjustes: TAjustesConexion); static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Nucleo.ConexionPareja;

const
  Columnas = 'id, nombre, url, secreto, creado';

function Leer(AConsulta: TFDQuery): TPareja;
begin
  Result.Id := AConsulta.Fields[0].AsInteger;
  Result.Nombre := AConsulta.Fields[1].AsString;
  Result.Url := AConsulta.Fields[2].AsString;
  Result.Secreto := AConsulta.Fields[3].AsString;
  Result.Creado := AConsulta.Fields[4].AsString;
end;

class function TParejas.Listar: TArray<TPareja>;
var
  LConsulta: TFDQuery;
  LLista: TList<TPareja>;
begin
  LLista := TList<TPareja>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT ' + Columnas + ' FROM parejas ORDER BY nombre');
    while not LConsulta.Eof do
    begin
      LLista.Add(Leer(LConsulta));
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

class function TParejas.Obtener(AId: Integer; out APareja: TPareja): Boolean;
var
  LConsulta: TFDQuery;
begin
  Result := False;
  APareja := Default(TPareja);
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT ' + Columnas + ' FROM parejas WHERE id = ?', [AId]);
    if not LConsulta.Eof then
    begin
      APareja := Leer(LConsulta);
      Result := True;
    end;
    LConsulta.Close;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
  end;
end;

class function TParejas.BuscarPorNombre(const ANombre: string; out APareja: TPareja): Boolean;
var
  LConsulta: TFDQuery;
begin
  Result := False;
  APareja := Default(TPareja);
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT ' + Columnas + ' FROM parejas WHERE nombre = ?', [LowerCase(Trim(ANombre))]);
    if not LConsulta.Eof then
    begin
      APareja := Leer(LConsulta);
      Result := True;
    end;
    LConsulta.Close;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
  end;
end;

class procedure TParejas.Guardar(const ANombre, AUrl, ASecreto: string);
var
  LPareja: TPareja;
begin
  if BuscarPorNombre(ANombre, LPareja) then
    raise EArgumentException.Create(TrF('Ya hay una pareja con el nombre «%s».', [ANombre]));
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL('INSERT INTO parejas (nombre, url, secreto, creado) VALUES (?, ?, ?, ?)',
      [LowerCase(Trim(ANombre)), Trim(AUrl), ASecreto, FormatDateTime('yyyy-mm-dd hh:nn:ss', Now)]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TParejas.Borrar(AId: Integer);
begin
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL('DELETE FROM parejas WHERE id = ?', [AId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TParejas.Ajustes(AId: Integer): TAjustesConexion;
var
  LConsulta: TFDQuery;
begin
  Result.Usuario := '';
  Result.PuertoVentana := TConexionPareja.PuertoVentana;
  Result.PuertoConsola := TConexionPareja.PuertoConsola;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT usuario, puerto_ventana, puerto_consola FROM parejas_conexion WHERE pareja_id = ?', [AId]);
    if not LConsulta.Eof then
    begin
      Result.Usuario := LConsulta.Fields[0].AsString;
      Result.PuertoVentana := LConsulta.Fields[1].AsInteger;
      Result.PuertoConsola := LConsulta.Fields[2].AsInteger;
    end;
    LConsulta.Close;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
  end;
end;

class procedure TParejas.GuardarAjustes(AId: Integer; const AAjustes: TAjustesConexion);
begin
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL('INSERT OR REPLACE INTO parejas_conexion (pareja_id, usuario, puerto_ventana, ' +
      'puerto_consola) VALUES (?, ?, ?, ?)', [AId, AAjustes.Usuario, AAjustes.PuertoVentana, AAjustes.PuertoConsola]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

end.
