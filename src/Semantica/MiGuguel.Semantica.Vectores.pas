// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Semantica.Vectores;

interface

uses
  System.SysUtils,
  FireDAC.Comp.Client;

type
  /// <summary>Un vecino devuelto por la búsqueda: rowid de la fila de embeddings y distancia coseno (0 = igual).</summary>
  TVecino = record
    Rowid: Int64;
    Distancia: Double;
  end;

  /// <summary>
  /// Tablas virtuales vec0 (sqlite-vec) con los vectores de cada modelo. Hay una tabla por modelo y dimensión,
  /// y su rowid es el rowid de la fila de embeddings correspondiente. Todo requiere que la conexión tenga
  /// la extensión cargada (TFabricaConexiones.VecDisponible) y que el llamador tenga el lock, salvo Sincronizar, que lo toma.
  /// Una consulta a vec0 no pasa de 4096 vecinos: con más vectores la búsqueda no usa la tabla, así que tampoco se mantiene.
  /// Mantenerla costaba minutos con la base retenida en cada indexado (tools\medir-vectores.py).
  /// </summary>
  TVectoresVec = class sealed
  public const
    /// <summary>Vecinos que admite como mucho una consulta a vec0.</summary>
    MaxVecinos = 4096;
  public
    /// <summary>Vectores de un modelo hasta los que la tabla se mantiene y se usa. Solo lo cambian las pruebas.</summary>
    class var MaxFilas: Integer;
    /// <summary>
    /// True si la tabla de ese modelo se usa, y entonces la deja creada. Con más de MaxFilas vectores devuelve False y la
    /// tabla deja de estar al día: se borra, salvo que sea grande (borrarla retendría la base mucho rato). Si los vectores
    /// vuelven a caber y quedaba una de esas, se empieza de nuevo. False sin la extensión.
    /// </summary>
    class function Vigente(AConexion: TFDConnection; const AModelo: string; ADimension: Integer): Boolean; static;
    /// <summary>Nombre de la tabla de un modelo y dimensión: 'vec_' + modelo en minúsculas sin símbolos + '_' + dimensión.</summary>
    class function NombreTabla(const AModelo: string; ADimension: Integer): string; static;
    class function Existe(AConexion: TFDConnection; const AModelo: string; ADimension: Integer): Boolean; static;
    /// <summary>Crea la tabla del modelo si no existe. No hace nada sin la extensión.</summary>
    class procedure Asegurar(AConexion: TFDConnection; const AModelo: string; ADimension: Integer); static;
    /// <summary>Guarda el vector con ese rowid. Si ya había una fila con ese rowid (un borrado anterior), la sustituye.</summary>
    class procedure Insertar(AConexion: TFDConnection; const AModelo: string; ADimension: Integer;
      ARowid: Int64; const ABytes: TBytes); static;
    class procedure Borrar(AConexion: TFDConnection; const AModelo: string; ADimension: Integer;
      ARowid: Int64); static;
    /// <summary>Los AK vecinos más cercanos por coseno, del más parecido al menos.</summary>
    class function Vecinos(AConexion: TFDConnection; const AModelo: string; ADimension: Integer;
      const ABytes: TBytes; AK: Integer): TArray<TVecino>; static;
    /// <summary>
    /// Deja la tabla igual que embeddings para ese modelo, tocando solo lo que sobra (fragmentos borrados: la cascada no
    /// llega a la tabla virtual) y lo que falta. Toma el lock por pasos cortos: llamar sin tenerlo. Devuelve si la tabla
    /// se puede usar para buscar (ver Vigente).
    /// </summary>
    class function Sincronizar(AConexion: TFDConnection; const AModelo: string; ADimension: Integer): Boolean; static;
  end;

implementation

uses
  System.Classes,
  System.Generics.Collections,
  System.Math,
  Data.DB,
  FireDAC.Stan.Param,
  MiGuguel.Datos.Conexion;

const
  /// <summary>Filas que se corrigen de una vez: entre un paso y otro se suelta el cerrojo.</summary>
  FilasPorPaso = 50;

/// <summary>Cuántas filas da la consulta, sin pasar de ATope: no recorre una tabla grande para saber que lo es.</summary>
function ContarHasta(AConexion: TFDConnection; const ASql: string; const AValores: array of Variant; ATope: Integer): Integer;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := AConexion;
    LConsulta.Open('SELECT COUNT(*) FROM (' + ASql + ' LIMIT ' + IntToStr(ATope) + ')', AValores);
    Result := LConsulta.Fields[0].AsInteger;
    LConsulta.Close;
  finally
    LConsulta.Free;
  end;
end;

function LeerRowids(AConexion: TFDConnection; const ASql, AModelo: string): TArray<Int64>;
var
  LConsulta: TFDQuery;
  LLista: TList<Int64>;
begin
  LLista := TList<Int64>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := AConexion;
    LConsulta.Open(ASql, [AModelo]);
    while not LConsulta.Eof do
    begin
      LLista.Add(LConsulta.Fields[0].AsLargeInt);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TVectoresVec.NombreTabla(const AModelo: string; ADimension: Integer): string;
var
  I: Integer;
  LLimpio: string;
begin
  LLimpio := '';
  for I := 1 to Length(AModelo) do
    if CharInSet(AModelo[I], ['a' .. 'z', 'A' .. 'Z', '0' .. '9']) then
      LLimpio := LLimpio + LowerCase(AModelo[I]);
  Result := 'vec_' + LLimpio + '_' + IntToStr(ADimension);
end;

class function TVectoresVec.Existe(AConexion: TFDConnection; const AModelo: string; ADimension: Integer): Boolean;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := AConexion;
    LConsulta.Open('SELECT COUNT(*) FROM sqlite_master WHERE type = ''table'' AND name = ?',
      [NombreTabla(AModelo, ADimension)]);
    Result := LConsulta.Fields[0].AsInteger > 0;
    LConsulta.Close;
  finally
    LConsulta.Free;
  end;
end;

class procedure TVectoresVec.Asegurar(AConexion: TFDConnection; const AModelo: string; ADimension: Integer);
begin
  if not TFabricaConexiones.VecDisponible then
    Exit;
  if not Existe(AConexion, AModelo, ADimension) then
    AConexion.ExecSQL('CREATE VIRTUAL TABLE ' + NombreTabla(AModelo, ADimension) +
      ' USING vec0(embedding float[' + IntToStr(ADimension) + '] distance_metric=cosine)');
end;

class procedure TVectoresVec.Borrar(AConexion: TFDConnection; const AModelo: string; ADimension: Integer;
  ARowid: Int64);
begin
  if not TFabricaConexiones.VecDisponible then
    Exit;
  AConexion.ExecSQL('DELETE FROM ' + NombreTabla(AModelo, ADimension) + ' WHERE rowid = ?', [ARowid]);
end;

class procedure TVectoresVec.Insertar(AConexion: TFDConnection; const AModelo: string; ADimension: Integer;
  ARowid: Int64; const ABytes: TBytes);
var
  LComando: TFDCommand;
begin
  if not TFabricaConexiones.VecDisponible then
    Exit;
  // Un rowid reutilizado por SQLite puede dejar una fila vieja: se quita antes de insertar.
  Borrar(AConexion, AModelo, ADimension, ARowid);
  LComando := TFDCommand.Create(nil);
  try
    LComando.Connection := AConexion;
    LComando.CommandText.Text := 'INSERT INTO ' + NombreTabla(AModelo, ADimension) +
      ' (rowid, embedding) VALUES (:r, :v)';
    LComando.ParamByName('r').AsLargeInt := ARowid;
    LComando.ParamByName('v').DataType := ftBlob;
    LComando.ParamByName('v').Value := ABytes;
    LComando.Execute;
  finally
    LComando.Free;
  end;
end;

class function TVectoresVec.Vecinos(AConexion: TFDConnection; const AModelo: string; ADimension: Integer;
  const ABytes: TBytes; AK: Integer): TArray<TVecino>;
var
  LConsulta: TFDQuery;
  LLista: TArray<TVecino>;
  LVecino: TVecino;
  LCuenta: Integer;
begin
  Result := nil;
  if not TFabricaConexiones.VecDisponible then
    Exit;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := AConexion;
    // k va literal: es un entero de la aplicación, no texto del usuario.
    LConsulta.SQL.Text := 'SELECT rowid, distance FROM ' + NombreTabla(AModelo, ADimension) +
      ' WHERE embedding MATCH :v AND k = ' + IntToStr(AK) + ' ORDER BY distance';
    LConsulta.ParamByName('v').DataType := ftBlob;
    LConsulta.ParamByName('v').Value := ABytes;
    LConsulta.Open;
    LCuenta := 0;
    SetLength(LLista, AK);
    while not LConsulta.Eof do
    begin
      LVecino.Rowid := LConsulta.Fields[0].AsLargeInt;
      LVecino.Distancia := LConsulta.Fields[1].AsFloat;
      LLista[LCuenta] := LVecino;
      Inc(LCuenta);
      LConsulta.Next;
    end;
    LConsulta.Close;
    SetLength(LLista, LCuenta);
    Result := LLista;
  finally
    LConsulta.Free;
  end;
end;

class function TVectoresVec.Vigente(AConexion: TFDConnection; const AModelo: string; ADimension: Integer): Boolean;
var
  LTabla: string;
  LGrande: Boolean;
begin
  if not TFabricaConexiones.VecDisponible then
    Exit(False);
  // Solo por modelo: así basta el índice de la clave, sin leer las filas, que llevan el vector.
  Result := ContarHasta(AConexion, 'SELECT 1 FROM embeddings WHERE modelo = ?', [AModelo], MaxFilas + 1) <= MaxFilas;
  if Existe(AConexion, AModelo, ADimension) then
  begin
    LTabla := NombreTabla(AModelo, ADimension);
    // Una tabla que se mantiene no llega a este tamaño: es una abandonada, y sus filas pueden ser de otros fragmentos.
    LGrande := ContarHasta(AConexion, 'SELECT rowid FROM ' + LTabla, [], 2 * MaxFilas + 1) > 2 * MaxFilas;
    if Result = LGrande then
      AConexion.ExecSQL('DROP TABLE ' + LTabla);
  end;
  if Result then
    Asegurar(AConexion, AModelo, ADimension);
end;

class function TVectoresVec.Sincronizar(AConexion: TFDConnection; const AModelo: string; ADimension: Integer): Boolean;
var
  LTabla: string;
  LSobran, LFaltan: TArray<Int64>;

  /// Por pasos, volviendo a mirar cada fila: entre un paso y otro otro hilo puede haberla cambiado.
  procedure Corregir(const ARowids: TArray<Int64>; ASobran: Boolean);
  var
    I, J: Integer;
    LHay: Boolean;
  begin
    I := 0;
    while I < Integer(Length(ARowids)) do
    begin
      TFabricaConexiones.Bloquear;
      try
        // Puede haber dejado de usarse, y ya no existir.
        if not Existe(AConexion, AModelo, ADimension) then
          Exit;
        AConexion.StartTransaction;
        try
          for J := I to Min(I + FilasPorPaso, Integer(Length(ARowids))) - 1 do
          begin
            LHay := ContarHasta(AConexion, 'SELECT 1 FROM embeddings WHERE rowid = ? AND modelo = ? AND dimension = ?',
              [ARowids[J], AModelo, ADimension], 1) > 0;
            if LHay = ASobran then
              Continue;
            Borrar(AConexion, AModelo, ADimension, ARowids[J]);
            if LHay then
              AConexion.ExecSQL('INSERT INTO ' + LTabla + ' (rowid, embedding) SELECT rowid, vector FROM embeddings ' +
                'WHERE rowid = ?', [ARowids[J]]);
          end;
          AConexion.Commit;
        except
          AConexion.Rollback;
          raise;
        end;
      finally
        TFabricaConexiones.Desbloquear;
      end;
      Inc(I, FilasPorPaso);
    end;
  end;

begin
  if not TFabricaConexiones.VecDisponible then
    Exit(False);
  LTabla := NombreTabla(AModelo, ADimension);
  TFabricaConexiones.Bloquear;
  try
    Result := Vigente(AConexion, AModelo, ADimension);
    if not Result then
      Exit;
    LSobran := LeerRowids(AConexion, 'SELECT rowid FROM ' + LTabla +
      ' WHERE rowid NOT IN (SELECT rowid FROM embeddings WHERE modelo = ?)', AModelo);
    LFaltan := LeerRowids(AConexion, 'SELECT rowid FROM embeddings WHERE modelo = ? AND rowid NOT IN (SELECT rowid FROM ' +
      LTabla + ')', AModelo);
  finally
    TFabricaConexiones.Desbloquear;
  end;
  Corregir(LSobran, True);
  Corregir(LFaltan, False);
end;

initialization
  TVectoresVec.MaxFilas := TVectoresVec.MaxVecinos;

end.
