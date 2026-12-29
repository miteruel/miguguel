// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.GuguCapturados;

interface

type
  /// <summary>Un encargo archivado en GuGu: una copia fija de lo que MiGuguel vio pasar entre una persona y un agente.</summary>
  TCapturadoGugu = record
    Id: string;
    Inicio: string;
    Archivado: string;
    Cliente: string;
    /// <summary>Uno por línea.</summary>
    Trabajos: string;
    /// <summary>El JSON del que se calculó el hash.</summary>
    Contenido: string;
    Hash: string;
    // Lo de Contenido, ya leído:
    Sesion: string;
    Fin: string;
    Peticion: string;
    Respuesta: string;
    /// <summary>«cambio ruta», uno por línea.</summary>
    Archivos: string;
    /// <summary>«hash asunto», uno por línea.</summary>
    Commits: string;
  end;

  /// <summary>
  /// Diálogos capturados (esquema v58): los encargos que una persona decide archivar en GuGu. No van firmados: nadie los
  /// firmó. Su hash queda en la auditoría encadenada, que prueba que la copia no cambió desde que se archivó, no quién dijo
  /// qué. No se borran, tampoco al borrar el encargo. Cada método toma su cerrojo.
  /// </summary>
  TCapturadosGugu = class sealed
  public const
    EventoCapturado = 'capturado';
    MaxListado = 500;
  public
    /// <summary>
    /// Archiva un encargo terminado y devuelve su id. Si ya estaba archivado tal cual, el mismo id sin duplicarlo. Vacío, con
    /// el motivo, si no existe o sigue abierto.
    /// </summary>
    class function Archivar(AEncargoId: Integer; out AError: string): string; static;
    /// <summary>El id con el que se archivó ese encargo tal como está ahora, o vacío.</summary>
    class function IdDe(AEncargoId: Integer): string; static;
    class function Obtener(const AId: string; out ACapturado: TCapturadoGugu): Boolean; static;
    /// <summary>Del más reciente al más antiguo.</summary>
    class function Listar(ALimite: Integer): TArray<TCapturadoGugu>; static;
    /// <summary>
    /// True si el contenido da su hash y ese hash es el que se anotó en la auditoría al archivarlo. No comprueba la cadena
    /// entera: eso es TAlmacenGuguLlm.VerificarAuditoria.
    /// </summary>
    class function Intacto(const ACapturado: TCapturadoGugu): Boolean; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Hash,
  System.JSON,
  System.SysUtils,
  FireDAC.Comp.Client,
  FireDAC.Stan.Param,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Encargos,
  MiGuguel.Datos.GuguLlm;

const
  Campos = 'id, inicio, archivado, cliente, trabajos, contenido, hash';
  CaracteresId = 24;

function Texto(AObjeto: TJSONObject; const ANombre: string): string;
begin
  if not AObjeto.TryGetValue<string>(ANombre, Result) then
    Result := '';
end;

function Leer(AConsulta: TFDQuery): TCapturadoGugu;
var
  LValor: TJSONValue;
begin
  Result := Default(TCapturadoGugu);
  Result.Id := AConsulta.Fields[0].AsString;
  Result.Inicio := AConsulta.Fields[1].AsString;
  Result.Archivado := AConsulta.Fields[2].AsString;
  Result.Cliente := AConsulta.Fields[3].AsString;
  Result.Trabajos := AConsulta.Fields[4].AsString;
  Result.Contenido := AConsulta.Fields[5].AsString;
  Result.Hash := AConsulta.Fields[6].AsString;
  LValor := TJSONObject.ParseJSONValue(Result.Contenido);
  try
    if LValor is TJSONObject then
    begin
      Result.Sesion := Texto(TJSONObject(LValor), 'sesion');
      Result.Fin := Texto(TJSONObject(LValor), 'fin');
      Result.Peticion := Texto(TJSONObject(LValor), 'peticion');
      Result.Respuesta := Texto(TJSONObject(LValor), 'respuesta');
      Result.Archivos := Texto(TJSONObject(LValor), 'archivos');
      Result.Commits := Texto(TJSONObject(LValor), 'commits');
    end;
  finally
    LValor.Free;
  end;
end;

/// <summary>El JSON que se guarda, siempre con los mismos campos y en el mismo orden: de él sale el hash.</summary>
function ContenidoDe(const AEncargo: TEncargo): string;
var
  LObjeto: TJSONObject;
  LArchivo: TArchivoEncargo;
  LCommit: TCommitEncargo;
  LArchivos, LCommits: string;
begin
  LArchivos := '';
  LCommits := '';
  for LArchivo in TEncargos.Archivos(AEncargo.Id) do
    LArchivos := LArchivos + LArchivo.Cambio + ' ' + LArchivo.Ruta + #10;
  for LCommit in TEncargos.Commits(AEncargo.Id) do
    LCommits := LCommits + LCommit.CommitGit + ' ' + LCommit.Asunto + #10;
  LObjeto := TJSONObject.Create;
  try
    LObjeto.AddPair('sesion', AEncargo.Sesion).AddPair('cliente', AEncargo.Cliente).AddPair('trabajos', AEncargo.Trabajos)
      .AddPair('inicio', AEncargo.Inicio).AddPair('fin', AEncargo.Fin).AddPair('estado', AEncargo.Estado)
      .AddPair('peticion', AEncargo.Peticion).AddPair('respuesta', AEncargo.Respuesta).AddPair('avisos', AEncargo.Avisos)
      .AddPair('archivos', Trim(LArchivos)).AddPair('commits', Trim(LCommits));
    Result := LObjeto.ToJSON;
  finally
    LObjeto.Free;
  end;
end;

function IdDeHash(const AHash: string): string;
begin
  Result := 'cap_' + Copy(AHash, 1, CaracteresId);
end;

class function TCapturadosGugu.Archivar(AEncargoId: Integer; out AError: string): string;
var
  LEncargo: TEncargo;
  LExistente: TCapturadoGugu;
  LContenido, LHash: string;
  LConexion: TFDConnection;
  LConsulta: TFDQuery;
begin
  Result := '';
  AError := '';
  TFabricaConexiones.Bloquear;
  try
    if not TEncargos.Obtener(AEncargoId, LEncargo) then
    begin
      AError := Tr('Ese encargo no existe o ya se borró.');
      Exit;
    end;
    if LEncargo.Fin = '' then
    begin
      AError := Tr('El encargo sigue abierto: se puede archivar cuando el agente termine.');
      Exit;
    end;
    LContenido := ContenidoDe(LEncargo);
    LHash := THashSHA2.GetHashString(LContenido);
    Result := IdDeHash(LHash);
    if Obtener(Result, LExistente) then
      Exit;
    LConexion := TFabricaConexiones.Conexion;
    LConexion.StartTransaction;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := LConexion;
        LConsulta.SQL.Text := 'INSERT INTO gugu_capturados (' + Campos + ') VALUES (:id, :inicio, :archivado, :cliente, ' +
          ':trabajos, :contenido, :hash)';
        LConsulta.ParamByName('id').AsString := Result;
        LConsulta.ParamByName('inicio').AsString := LEncargo.Inicio;
        LConsulta.ParamByName('archivado').AsString := FormatDateTime('yyyy-mm-dd hh:nn:ss', Now);
        LConsulta.ParamByName('cliente').AsString := LEncargo.Cliente;
        LConsulta.ParamByName('trabajos').AsString := LEncargo.Trabajos;
        LConsulta.ParamByName('contenido').AsWideMemo := LContenido;
        LConsulta.ParamByName('hash').AsString := LHash;
        LConsulta.ExecSQL;
      finally
        LConsulta.Free;
      end;
      // Solo el hash: la auditoría se exporta y la leen los agentes, y el texto del diálogo no tiene que ir en ella.
      TAlmacenGuguLlm.Auditar(EventoCapturado, '', Result, 'sha256 ' + LHash);
      LConexion.Commit;
    except
      LConexion.Rollback;
      raise;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TCapturadosGugu.IdDe(AEncargoId: Integer): string;
var
  LEncargo: TEncargo;
  LCapturado: TCapturadoGugu;
begin
  Result := '';
  if not TEncargos.Obtener(AEncargoId, LEncargo) or (LEncargo.Fin = '') then
    Exit;
  Result := IdDeHash(THashSHA2.GetHashString(ContenidoDe(LEncargo)));
  if not Obtener(Result, LCapturado) then
    Result := '';
end;

function Consultar(const ASql: string; const AValores: array of Variant): TArray<TCapturadoGugu>;
var
  LConsulta: TFDQuery;
  LLista: TList<TCapturadoGugu>;
begin
  LLista := TList<TCapturadoGugu>.Create;
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LConsulta.Open(ASql, AValores);
        while not LConsulta.Eof do
        begin
          LLista.Add(Leer(LConsulta));
          LConsulta.Next;
        end;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TCapturadosGugu.Obtener(const AId: string; out ACapturado: TCapturadoGugu): Boolean;
var
  LLista: TArray<TCapturadoGugu>;
begin
  LLista := Consultar('SELECT ' + Campos + ' FROM gugu_capturados WHERE id = ?', [AId]);
  Result := Length(LLista) = 1;
  if Result then
    ACapturado := LLista[0]
  else
    ACapturado := Default(TCapturadoGugu);
end;

class function TCapturadosGugu.Listar(ALimite: Integer): TArray<TCapturadoGugu>;
begin
  if (ALimite < 1) or (ALimite > MaxListado) then
    ALimite := MaxListado;
  Result := Consultar('SELECT ' + Campos + ' FROM gugu_capturados ORDER BY inicio DESC, id LIMIT ' + IntToStr(ALimite), []);
end;

class function TCapturadosGugu.Intacto(const ACapturado: TCapturadoGugu): Boolean;
var
  LConsulta: TFDQuery;
begin
  if THashSHA2.GetHashString(ACapturado.Contenido) <> ACapturado.Hash then
    Exit(False);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT COUNT(*) FROM gugu_auditoria WHERE evento = ? AND sobre_id = ? AND detalle = ?',
        [EventoCapturado, ACapturado.Id, 'sha256 ' + ACapturado.Hash]);
      Result := LConsulta.Fields[0].AsInteger > 0;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

end.
