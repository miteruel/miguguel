// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Evaluaciones;

// Evaluaciones de modelos sobre un archivo: el mismo archivo y los mismos prompts delante de varios modelos de Ollama. Se
// guarda, por modelo y prompt, cuánto tardó (carga, lectura del prompt, generación), si falló o contestó vacío, la respuesta y
// los hallazgos que citó (con si la cita existe de verdad en el archivo). Sirve para comparar modelos con material propio.

interface

type
  TEvaluacion = record
    Id: Integer;
    TrabajoId: Integer;
    Ruta: string;
    Unidad: string;
    HashArchivo: string;
    /// <summary>Modelos pedidos, separados por coma.</summary>
    Modelos: string;
    /// <summary>Ids de prompt, separados por coma.</summary>
    Prompts: string;
    Contexto: Integer;
    /// <summary>en marcha, terminada, cancelada o detenida (por un error general).</summary>
    Estado: string;
    Error: string;
    Inicio: string;
    Fin: string;
  end;

  TResultadoEvaluacion = record
    Id: Integer;
    EvaluacionId: Integer;
    Modelo: string;
    /// <summary>Vacío en el «hola» de carga.</summary>
    Prompt: string;
    /// <summary>hola o pregunta.</summary>
    Tipo: string;
    /// <summary>Llamadas al modelo que hicieron falta (un archivo grande se manda por tramos).</summary>
    Tramos: Integer;
    EsperaS: Double;
    CargaS: Double;
    EntradaTok: Integer;
    EntradaS: Double;
    SalidaTok: Integer;
    SalidaS: Double;
    RazonFin: string;
    /// <summary>Respuestas que llegaron vacías.</summary>
    Vacias: Integer;
    /// <summary>Caracteres de razonamiento que el modelo devolvió aparte.</summary>
    Pensamiento: Integer;
    Error: string;
    Respuesta: string;
    Hallazgos: Integer;
    /// <summary>Hallazgos cuya cita existe en el archivo.</summary>
    Validos: Integer;
    Inventados: Integer;
  end;

  THallazgoEvaluado = record
    EvaluacionId: Integer;
    Modelo: string;
    Prompt: string;
    Linea: Integer;
    Tipo: string;
    Severidad: string;
    Texto: string;
    Cita: string;
    Valida: Boolean;
  end;

  TEvaluaciones = class sealed
  public const
    /// <summary>Caracteres de la respuesta de un modelo que se guardan.</summary>
    MaxRespuesta = 60000;
    MaxListado = 100;
  public
    /// <summary>Abre una evaluación en marcha. Devuelve su id.</summary>
    class function Crear(ATrabajoId: Integer; const ARuta, AUnidad, AHash, AModelos, APrompts: string;
      AContexto: Integer): Integer; static;
    class procedure Terminar(AId: Integer; const AEstado, AError: string); static;
    /// <summary>Guarda el resultado de un modelo con sus hallazgos, en una transacción. Devuelve el id del resultado.</summary>
    class function GuardarResultado(const AResultado: TResultadoEvaluacion;
      const AHallazgos: TArray<THallazgoEvaluado>): Integer; static;
    class function Obtener(AId: Integer; out AEvaluacion: TEvaluacion): Boolean; static;
    /// <summary>Trabajo y ruta de un archivo indexado, por su id. La ruta sale de la base: el cliente nunca la envía.</summary>
    class function ArchivoPorId(AArchivoId: Integer; out ATrabajoId: Integer; out ARuta: string): Boolean; static;
    /// <summary>Las más recientes primero. ARuta vacía: las de todo el trabajo.</summary>
    class function Listar(ATrabajoId: Integer; const ARuta: string; ALimite: Integer): TArray<TEvaluacion>; static;
    /// <summary>Las más recientes de todos los trabajos, la última primero. ALimite de 1 a MaxListado.</summary>
    class function Recientes(ALimite: Integer): TArray<TEvaluacion>; static;
    /// <summary>
    /// Marca como interrumpidas las que quedaron «en marcha»: al arrancar el servidor ya no tienen hilo (se cerró o se reinició a
    /// mitad). Devuelve cuántas.
    /// </summary>
    class function CerrarInterrumpidas: Integer; static;
    /// <summary>Id del archivo indexado de un trabajo con esa ruta; 0 si ya no está en el índice.</summary>
    class function ArchivoIdDe(ATrabajoId: Integer; const ARuta: string): Integer; static;
    class function Resultados(AEvaluacionId: Integer): TArray<TResultadoEvaluacion>; static;
    class function Hallazgos(AEvaluacionId: Integer): TArray<THallazgoEvaluado>; static;
    /// <summary>Borra la evaluación y todo lo suyo. False si no existe.</summary>
    class function Borrar(AId: Integer): Boolean; static;
    /// <summary>
    /// Vuelve a poner «en marcha» una evaluación que se cortó (sin error ni fin) para continuarla. False si no existe.
    /// </summary>
    class function Reabrir(AId: Integer): Boolean; static;
    /// <summary>
    /// Borra el resultado de un modelo y prompt (APrompt vacío y ATipo «hola» es la carga) y, si era una pregunta, los
    /// hallazgos que guardó, para repetirlo al continuar. Devuelve cuántos resultados borró.
    /// </summary>
    class function BorrarResultado(AEvaluacionId: Integer; const AModelo, APrompt, ATipo: string): Integer; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

function Ahora: string;
begin
  Result := FormatDateTime('yyyy-mm-dd hh:nn:ss', Now);
end;

function Recortar(const ATexto: string; AMax: Integer): string;
begin
  if Length(ATexto) > AMax then
    Result := Copy(ATexto, 1, AMax)
  else
    Result := ATexto;
end;

const
  CamposEvaluacion = 'id, trabajo_id, ruta, unidad, hash_archivo, modelos, prompts, contexto, estado, error, inicio, fin';
  CamposResultado = 'id, evaluacion_id, modelo, prompt, tipo, tramos, espera_s, carga_s, entrada_tok, entrada_s, salida_tok, ' +
    'salida_s, razon_fin, vacias, pensamiento, error, respuesta, hallazgos, validos, inventados';

function LeerEvaluacion(AConsulta: TFDQuery): TEvaluacion;
begin
  Result.Id := AConsulta.Fields[0].AsInteger;
  Result.TrabajoId := AConsulta.Fields[1].AsInteger;
  Result.Ruta := AConsulta.Fields[2].AsString;
  Result.Unidad := AConsulta.Fields[3].AsString;
  Result.HashArchivo := AConsulta.Fields[4].AsString;
  Result.Modelos := AConsulta.Fields[5].AsString;
  Result.Prompts := AConsulta.Fields[6].AsString;
  Result.Contexto := AConsulta.Fields[7].AsInteger;
  Result.Estado := AConsulta.Fields[8].AsString;
  Result.Error := AConsulta.Fields[9].AsString;
  Result.Inicio := AConsulta.Fields[10].AsString;
  Result.Fin := AConsulta.Fields[11].AsString;
end;

function LeerResultado(AConsulta: TFDQuery): TResultadoEvaluacion;
begin
  Result.Id := AConsulta.Fields[0].AsInteger;
  Result.EvaluacionId := AConsulta.Fields[1].AsInteger;
  Result.Modelo := AConsulta.Fields[2].AsString;
  Result.Prompt := AConsulta.Fields[3].AsString;
  Result.Tipo := AConsulta.Fields[4].AsString;
  Result.Tramos := AConsulta.Fields[5].AsInteger;
  Result.EsperaS := AConsulta.Fields[6].AsFloat;
  Result.CargaS := AConsulta.Fields[7].AsFloat;
  Result.EntradaTok := AConsulta.Fields[8].AsInteger;
  Result.EntradaS := AConsulta.Fields[9].AsFloat;
  Result.SalidaTok := AConsulta.Fields[10].AsInteger;
  Result.SalidaS := AConsulta.Fields[11].AsFloat;
  Result.RazonFin := AConsulta.Fields[12].AsString;
  Result.Vacias := AConsulta.Fields[13].AsInteger;
  Result.Pensamiento := AConsulta.Fields[14].AsInteger;
  Result.Error := AConsulta.Fields[15].AsString;
  Result.Respuesta := AConsulta.Fields[16].AsString;
  Result.Hallazgos := AConsulta.Fields[17].AsInteger;
  Result.Validos := AConsulta.Fields[18].AsInteger;
  Result.Inventados := AConsulta.Fields[19].AsInteger;
end;

class function TEvaluaciones.Crear(ATrabajoId: Integer; const ARuta, AUnidad, AHash, AModelos, APrompts: string;
  AContexto: Integer): Integer;
var
  LConsulta: TFDQuery;
begin
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL(
      'INSERT INTO evaluaciones (trabajo_id, ruta, unidad, hash_archivo, modelos, prompts, contexto, estado, error, inicio, fin) ' +
      'VALUES (?, ?, ?, ?, ?, ?, ?, ''en marcha'', '''', ?, '''')',
      [ATrabajoId, ARuta, AUnidad, AHash, AModelos, APrompts, AContexto, Ahora]);
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT last_insert_rowid()');
      Result := LConsulta.Fields[0].AsInteger;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TEvaluaciones.Terminar(AId: Integer; const AEstado, AError: string);
begin
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL('UPDATE evaluaciones SET estado = ?, error = ?, fin = ? WHERE id = ?',
      [AEstado, Recortar(AError, 2000), Ahora, AId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TEvaluaciones.GuardarResultado(const AResultado: TResultadoEvaluacion;
  const AHallazgos: TArray<THallazgoEvaluado>): Integer;
var
  LConsulta: TFDQuery;
  LHallazgo: THallazgoEvaluado;
begin
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.StartTransaction;
    try
      TFabricaConexiones.Conexion.ExecSQL(
        'INSERT INTO evaluaciones_resultados (evaluacion_id, modelo, prompt, tipo, tramos, espera_s, carga_s, entrada_tok, ' +
        'entrada_s, salida_tok, salida_s, razon_fin, vacias, pensamiento, error, respuesta, hallazgos, validos, inventados) ' +
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [AResultado.EvaluacionId, AResultado.Modelo, AResultado.Prompt, AResultado.Tipo, AResultado.Tramos, AResultado.EsperaS,
         AResultado.CargaS, AResultado.EntradaTok, AResultado.EntradaS, AResultado.SalidaTok, AResultado.SalidaS,
         AResultado.RazonFin, AResultado.Vacias, AResultado.Pensamiento, Recortar(AResultado.Error, 2000),
         Recortar(AResultado.Respuesta, MaxRespuesta), AResultado.Hallazgos, AResultado.Validos, AResultado.Inventados]);
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LConsulta.Open('SELECT last_insert_rowid()');
        Result := LConsulta.Fields[0].AsInteger;
      finally
        LConsulta.Free;
      end;
      for LHallazgo in AHallazgos do
        TFabricaConexiones.Conexion.ExecSQL(
          'INSERT INTO evaluaciones_hallazgos (evaluacion_id, modelo, prompt, linea, tipo, severidad, texto, cita, valida) ' +
          'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
          [AResultado.EvaluacionId, LHallazgo.Modelo, LHallazgo.Prompt, LHallazgo.Linea, Recortar(LHallazgo.Tipo, 80),
           Recortar(LHallazgo.Severidad, 20), Recortar(LHallazgo.Texto, 1000), Recortar(LHallazgo.Cita, 500),
           Ord(LHallazgo.Valida)]);
      TFabricaConexiones.Conexion.Commit;
    except
      TFabricaConexiones.Conexion.Rollback;
      raise;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TEvaluaciones.Obtener(AId: Integer; out AEvaluacion: TEvaluacion): Boolean;
var
  LConsulta: TFDQuery;
begin
  AEvaluacion := Default(TEvaluacion);
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT ' + CamposEvaluacion + ' FROM evaluaciones WHERE id = ?', [AId]);
      Result := not LConsulta.Eof;
      if Result then
        AEvaluacion := LeerEvaluacion(LConsulta);
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;

class function TEvaluaciones.ArchivoPorId(AArchivoId: Integer; out ATrabajoId: Integer; out ARuta: string): Boolean;
var
  LConsulta: TFDQuery;
begin
  ATrabajoId := 0;
  ARuta := '';
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT trabajo_id, ruta FROM archivos WHERE id = ?', [AArchivoId]);
      Result := not LConsulta.Eof;
      if Result then
      begin
        ATrabajoId := LConsulta.Fields[0].AsInteger;
        ARuta := LConsulta.Fields[1].AsString;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;

class function TEvaluaciones.Listar(ATrabajoId: Integer; const ARuta: string; ALimite: Integer): TArray<TEvaluacion>;
var
  LConsulta: TFDQuery;
  LLista: TList<TEvaluacion>;
begin
  if (ALimite < 1) or (ALimite > MaxListado) then
    ALimite := MaxListado;
  LLista := TList<TEvaluacion>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      if ARuta = '' then
        LConsulta.Open('SELECT ' + CamposEvaluacion + ' FROM evaluaciones WHERE trabajo_id = ? ORDER BY id DESC LIMIT ' +
          IntToStr(ALimite), [ATrabajoId])
      else
        LConsulta.Open('SELECT ' + CamposEvaluacion + ' FROM evaluaciones WHERE trabajo_id = ? AND ruta = ? ORDER BY id DESC ' +
          'LIMIT ' + IntToStr(ALimite), [ATrabajoId, ARuta]);
      while not LConsulta.Eof do
      begin
        LLista.Add(LeerEvaluacion(LConsulta));
        LConsulta.Next;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TEvaluaciones.Recientes(ALimite: Integer): TArray<TEvaluacion>;
var
  LConsulta: TFDQuery;
  LLista: TList<TEvaluacion>;
begin
  if (ALimite < 1) or (ALimite > MaxListado) then
    ALimite := MaxListado;
  LLista := TList<TEvaluacion>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT ' + CamposEvaluacion + ' FROM evaluaciones ORDER BY id DESC LIMIT ' + IntToStr(ALimite));
      while not LConsulta.Eof do
      begin
        LLista.Add(LeerEvaluacion(LConsulta));
        LConsulta.Next;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TEvaluaciones.CerrarInterrumpidas: Integer;
begin
  TFabricaConexiones.Bloquear;
  try
    Result := TFabricaConexiones.Conexion.ExecSQL(
      'UPDATE evaluaciones SET estado = ''interrumpida'', error = ?, fin = ? WHERE estado = ''en marcha''',
      [Tr('El servidor se cerró o se reinició antes de que terminara.'), Ahora]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TEvaluaciones.ArchivoIdDe(ATrabajoId: Integer; const ARuta: string): Integer;
var
  LConsulta: TFDQuery;
begin
  Result := 0;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT id FROM archivos WHERE trabajo_id = ? AND ruta = ?', [ATrabajoId, ARuta]);
      if not LConsulta.Eof then
        Result := LConsulta.Fields[0].AsInteger;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;

class function TEvaluaciones.Reabrir(AId: Integer): Boolean;
begin
  TFabricaConexiones.Bloquear;
  try
    Result := TFabricaConexiones.Conexion.ExecSQL(
      'UPDATE evaluaciones SET estado = ''en marcha'', error = '''', fin = '''' WHERE id = ?', [AId]) > 0;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TEvaluaciones.BorrarResultado(AEvaluacionId: Integer; const AModelo, APrompt, ATipo: string): Integer;
begin
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.StartTransaction;
    try
      Result := TFabricaConexiones.Conexion.ExecSQL(
        'DELETE FROM evaluaciones_resultados WHERE evaluacion_id = ? AND modelo = ? AND prompt = ? AND tipo = ?',
        [AEvaluacionId, AModelo, APrompt, ATipo]);
      if ATipo = 'pregunta' then
        TFabricaConexiones.Conexion.ExecSQL(
          'DELETE FROM evaluaciones_hallazgos WHERE evaluacion_id = ? AND modelo = ? AND prompt = ?',
          [AEvaluacionId, AModelo, APrompt]);
      TFabricaConexiones.Conexion.Commit;
    except
      TFabricaConexiones.Conexion.Rollback;
      raise;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TEvaluaciones.Resultados(AEvaluacionId: Integer): TArray<TResultadoEvaluacion>;
var
  LConsulta: TFDQuery;
  LLista: TList<TResultadoEvaluacion>;
begin
  LLista := TList<TResultadoEvaluacion>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT ' + CamposResultado + ' FROM evaluaciones_resultados WHERE evaluacion_id = ? ORDER BY id',
        [AEvaluacionId]);
      while not LConsulta.Eof do
      begin
        LLista.Add(LeerResultado(LConsulta));
        LConsulta.Next;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TEvaluaciones.Hallazgos(AEvaluacionId: Integer): TArray<THallazgoEvaluado>;
var
  LConsulta: TFDQuery;
  LLista: TList<THallazgoEvaluado>;
  LHallazgo: THallazgoEvaluado;
begin
  LLista := TList<THallazgoEvaluado>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT evaluacion_id, modelo, prompt, linea, tipo, severidad, texto, cita, valida ' +
        'FROM evaluaciones_hallazgos WHERE evaluacion_id = ? ORDER BY prompt, linea, id', [AEvaluacionId]);
      while not LConsulta.Eof do
      begin
        LHallazgo.EvaluacionId := LConsulta.Fields[0].AsInteger;
        LHallazgo.Modelo := LConsulta.Fields[1].AsString;
        LHallazgo.Prompt := LConsulta.Fields[2].AsString;
        LHallazgo.Linea := LConsulta.Fields[3].AsInteger;
        LHallazgo.Tipo := LConsulta.Fields[4].AsString;
        LHallazgo.Severidad := LConsulta.Fields[5].AsString;
        LHallazgo.Texto := LConsulta.Fields[6].AsString;
        LHallazgo.Cita := LConsulta.Fields[7].AsString;
        LHallazgo.Valida := LConsulta.Fields[8].AsInteger <> 0;
        LLista.Add(LHallazgo);
        LConsulta.Next;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TEvaluaciones.Borrar(AId: Integer): Boolean;
var
  LEvaluacion: TEvaluacion;
begin
  Result := Obtener(AId, LEvaluacion);
  if not Result then
    Exit;
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL('DELETE FROM evaluaciones WHERE id = ?', [AId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

end.
