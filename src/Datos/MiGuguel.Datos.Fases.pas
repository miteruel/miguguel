// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Fases;

interface

uses
  System.SysUtils,
  FireDAC.Comp.Client;

type
  /// <summary>Estado de una fase de un trabajo: lo que se muestra en el detalle del trabajo.</summary>
  TFaseTrabajo = record
    Fase: string;
    /// <summary>pendiente, en_curso, terminada u omitida.</summary>
    Estado: string;
    /// <summary>Por qué no se ejecutó, si está omitida.</summary>
    Motivo: string;
    /// <summary>Último archivo o unidad tratado.</summary>
    Elemento: string;
    Procesados: Integer;
    Total: Integer;
    /// <summary>Instante de inicio y de fin como TDateTime; 0 si no ha ocurrido.</summary>
    Inicio: TDateTime;
    Fin: TDateTime;
    /// <summary>Último avance de la fase (0 si la fila es anterior a la v50).</summary>
    Actualizado: TDateTime;
  end;

  /// <summary>
  /// Estado de las fases de cada trabajo (tabla trabajo_fases). Las escrituras crean la fila si falta. Cada método
  /// toma el lock de la conexión compartida. Las fases son, en orden: indexado, resúmenes, entidades y embeddings.
  /// </summary>
  TFasesTrabajo = class sealed
  public const
    Indexado = 'indexado';
    Resumenes = 'resumenes';
    Entidades = 'entidades';
    Embeddings = 'embeddings';
    EstadoPendiente = 'pendiente';
    EstadoEnCurso = 'en_curso';
    EstadoTerminada = 'terminada';
    EstadoOmitida = 'omitida';
  public
    /// <summary>Deja todas las fases del trabajo en pendiente. Se llama al empezar una ejecución.</summary>
    class procedure Reiniciar(AConexion: TFDConnection; ATrabajo: Integer); static;
    class procedure Iniciar(AConexion: TFDConnection; ATrabajo: Integer; const AFase: string); static;
    class procedure Progreso(AConexion: TFDConnection; ATrabajo: Integer; const AFase, AElemento: string;
      AProcesados, ATotal: Integer); static;
    /// <summary>Marca la fase como terminada.</summary>
    class procedure Terminar(AConexion: TFDConnection; ATrabajo: Integer; const AFase: string); static;
    /// <summary>Marca la fase como omitida y deja el motivo.</summary>
    class procedure Omitir(AConexion: TFDConnection; ATrabajo: Integer; const AFase, AMotivo: string); static;
    /// <summary>Las fases que siguen en curso (la ejecución se cortó) pasan a omitidas con el motivo indicado.</summary>
    class procedure CerrarEnCurso(AConexion: TFDConnection; ATrabajo: Integer; const AMotivo: string); static;
    /// <summary>Las cuatro fases del trabajo, en su orden.</summary>
    class function Listar(AConexion: TFDConnection; ATrabajo: Integer): TArray<TFaseTrabajo>; static;
    /// <summary>
    /// Cuántos resultados de una fase tiene ya el trabajo (resúmenes, archivos con entidades, vectores), o -1 si esa fase no se
    /// cuenta. Sirve para decir «sin pendientes · N ya hechos» cuando una reindexación no tuvo nada nuevo que hacer. Los vectores
    /// solo se cuentan con ACuentaVectores (el recuento recorre mucho y se evita mientras el trabajo está activo).
    /// </summary>
    class function YaHechos(AConexion: TFDConnection; ATrabajo: Integer; const AFase: string;
      ACuentaVectores: Boolean): Int64; static;
  end;

implementation

uses
  System.DateUtils,
  System.Generics.Collections,
  Data.DB,
  MiGuguel.Datos.Conexion;

const
  OrdenFases: array[0..3] of string = (TFasesTrabajo.Indexado, TFasesTrabajo.Resumenes, TFasesTrabajo.Entidades,
    TFasesTrabajo.Embeddings);

/// <summary>Crea la fila de la fase si no existe. El llamador tiene el lock.</summary>
procedure Asegurar(AConexion: TFDConnection; ATrabajo: Integer; const AFase: string);
begin
  AConexion.ExecSQL('INSERT OR IGNORE INTO trabajo_fases (trabajo_id, fase, estado) VALUES (?, ?, ?)',
    [ATrabajo, AFase, TFasesTrabajo.EstadoPendiente]);
end;

class procedure TFasesTrabajo.Reiniciar(AConexion: TFDConnection; ATrabajo: Integer);
var
  LFase: string;
begin
  TFabricaConexiones.Bloquear;
  try
    for LFase in OrdenFases do
    begin
      Asegurar(AConexion, ATrabajo, LFase);
      AConexion.ExecSQL('UPDATE trabajo_fases SET estado = ?, motivo = '''', elemento = '''', procesados = 0, ' +
        'total = 0, inicio = 0, fin = 0 WHERE trabajo_id = ? AND fase = ?', [EstadoPendiente, ATrabajo, LFase]);
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

/// <summary>
/// Instante de una fase leído de la base. Se guarda como número (TDateTime); las filas antiguas, escritas como
/// texto «aaaa-mm-dd hh:nn:ss», se convierten como fecha. Leerlas como número daba años como 2026 días.
/// </summary>
function InstanteDe(ACampo: TField): TDateTime;
var
  LTexto: string;
  LInstante: TDateTime;
begin
  Result := 0;
  if ACampo.IsNull then
    Exit;
  if ACampo.DataType in [ftString, ftWideString, ftMemo, ftWideMemo] then
  begin
    LTexto := ACampo.AsString;
    if TryISO8601ToDate(LTexto, LInstante) or TryStrToDateTime(LTexto, LInstante) then
      Result := LInstante;
    Exit;
  end;
  Result := ACampo.AsFloat;
end;

class procedure TFasesTrabajo.Iniciar(AConexion: TFDConnection; ATrabajo: Integer; const AFase: string);
begin
  TFabricaConexiones.Bloquear;
  try
    Asegurar(AConexion, ATrabajo, AFase);
    AConexion.ExecSQL('UPDATE trabajo_fases SET estado = ?, motivo = '''', inicio = ?, fin = 0, actualizado = ? ' +
      'WHERE trabajo_id = ? AND fase = ?', [EstadoEnCurso, Double(Now), Double(Now), ATrabajo, AFase]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TFasesTrabajo.Progreso(AConexion: TFDConnection; ATrabajo: Integer; const AFase, AElemento: string;
  AProcesados, ATotal: Integer);
begin
  TFabricaConexiones.Bloquear;
  try
    Asegurar(AConexion, ATrabajo, AFase);
    AConexion.ExecSQL('UPDATE trabajo_fases SET elemento = ?, procesados = ?, total = ?, actualizado = ? ' +
      'WHERE trabajo_id = ? AND fase = ?', [AElemento, AProcesados, ATotal, Double(Now), ATrabajo, AFase]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TFasesTrabajo.Terminar(AConexion: TFDConnection; ATrabajo: Integer; const AFase: string);
begin
  TFabricaConexiones.Bloquear;
  try
    Asegurar(AConexion, ATrabajo, AFase);
    AConexion.ExecSQL('UPDATE trabajo_fases SET estado = ?, fin = ?, actualizado = ? WHERE trabajo_id = ? AND fase = ?',
      [EstadoTerminada, Double(Now), Double(Now), ATrabajo, AFase]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TFasesTrabajo.Omitir(AConexion: TFDConnection; ATrabajo: Integer; const AFase, AMotivo: string);
begin
  TFabricaConexiones.Bloquear;
  try
    Asegurar(AConexion, ATrabajo, AFase);
    AConexion.ExecSQL('UPDATE trabajo_fases SET estado = ?, motivo = ?, fin = 0, actualizado = ? WHERE trabajo_id = ? AND fase = ?',
      [EstadoOmitida, AMotivo, Double(Now), ATrabajo, AFase]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TFasesTrabajo.CerrarEnCurso(AConexion: TFDConnection; ATrabajo: Integer; const AMotivo: string);
begin
  TFabricaConexiones.Bloquear;
  try
    AConexion.ExecSQL('UPDATE trabajo_fases SET estado = ?, motivo = ?, fin = ?, actualizado = ? WHERE trabajo_id = ? AND estado = ?',
      [EstadoOmitida, AMotivo, Double(Now), Double(Now), ATrabajo, EstadoEnCurso]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TFasesTrabajo.Listar(AConexion: TFDConnection; ATrabajo: Integer): TArray<TFaseTrabajo>;
var
  LConsulta: TFDQuery;
  LLista: TList<TFaseTrabajo>;
  LFase: TFaseTrabajo;
  LFaseTexto: string;
begin
  LLista := TList<TFaseTrabajo>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta.Connection := TFabricaConexiones.ParaLeer(AConexion);
    LConsulta.Open('SELECT fase, estado, motivo, elemento, procesados, total, inicio, fin, actualizado FROM trabajo_fases ' +
      'WHERE trabajo_id = ?', [ATrabajo]);
    // Se devuelven en el orden de la ejecución, con las que faltan como pendientes.
    for LFaseTexto in OrdenFases do
    begin
      LFase := Default(TFaseTrabajo);
      LFase.Fase := LFaseTexto;
      LFase.Estado := EstadoPendiente;
      LConsulta.First;
      while not LConsulta.Eof do
      begin
        if LConsulta.Fields[0].AsString = LFaseTexto then
        begin
          LFase.Estado := LConsulta.Fields[1].AsString;
          LFase.Motivo := LConsulta.Fields[2].AsString;
          LFase.Elemento := LConsulta.Fields[3].AsString;
          LFase.Procesados := LConsulta.Fields[4].AsInteger;
          LFase.Total := LConsulta.Fields[5].AsInteger;
          LFase.Inicio := InstanteDe(LConsulta.Fields[6]);
          LFase.Fin := InstanteDe(LConsulta.Fields[7]);
          LFase.Actualizado := InstanteDe(LConsulta.Fields[8]);
        end;
        LConsulta.Next;
      end;
      LLista.Add(LFase);
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    TFabricaConexiones.DesbloquearLectura;
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TFasesTrabajo.YaHechos(AConexion: TFDConnection; ATrabajo: Integer; const AFase: string;
  ACuentaVectores: Boolean): Int64;
var
  LSql: string;
  LConsulta: TFDQuery;
begin
  Result := -1;
  if AFase = Resumenes then
    LSql := 'SELECT COUNT(*) FROM resumenes r JOIN archivos a ON a.id = r.archivo_id WHERE a.trabajo_id = ?'
  else if AFase = Entidades then
    LSql := 'SELECT COUNT(*) FROM entidades_archivos e JOIN archivos a ON a.id = e.archivo_id WHERE a.trabajo_id = ?'
  else if (AFase = Embeddings) and ACuentaVectores then
    LSql := 'SELECT COUNT(*) FROM embeddings e JOIN fragmentos f ON f.id = e.fragmento_id ' +
      'JOIN archivos a ON a.id = f.archivo_id WHERE a.trabajo_id = ?'
  else
    Exit;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.BloquearLectura;
  try
    // ParaLeer, no AConexion: la página de progreso pasa la compartida y la refresca cada pocos segundos; usarla aquí, sin
    // su cerrojo, mientras otro trabajo indexa rompía la lista de consultas de FireDAC («List index out of bounds» en
    // TList<TDataSet>, que cortaba la indexación).
    LConsulta.Connection := TFabricaConexiones.ParaLeer(AConexion);
    LConsulta.Open(LSql, [ATrabajo]);
    Result := LConsulta.Fields[0].AsLargeInt;
    LConsulta.Close;
  finally
    TFabricaConexiones.DesbloquearLectura;
    LConsulta.Free;
  end;
end;
end.
