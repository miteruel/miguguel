// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Vaciado;

interface

uses
  System.Classes,
  System.Generics.Collections,
  System.SyncObjs,
  FireDAC.Comp.Client;

type
  /// <summary>
  /// Vaciado de un trabajo en segundo plano. Borra los archivos por lotes, de modo que se ve el progreso y se puede
  /// parar entre lotes: cada lote deja la base coherente (los triggers limpian las tablas FTS por archivo).
  /// </summary>
  TVaciadoTrabajo = class(TThread)
  strict private
    FId: Integer;
    /// <summary>1 cuando se ha pedido parar. Se lee y escribe con TInterlocked.</summary>
    FCancelado: Integer;
    procedure Terminar;
  protected
    procedure Execute; override;
  public
    constructor Crear(AId: Integer);
    /// <summary>Pide parar. El lote en curso termina y el trabajo queda con los archivos que falten.</summary>
    procedure Parar;
    /// <summary>El trabajo del vaciado, en el hilo actual. Lo usa Execute y los tests.</summary>
    procedure Ejecutar;
  end;

  /// <summary>Vaciados en curso, uno por trabajo. El registro se protege con un cerrojo.</summary>
  TVaciados = class sealed
  public
    /// <summary>Marca el trabajo como vaciando y arranca el hilo. Lanza una excepción si ya se está vaciando.</summary>
    class procedure Iniciar(AConexion: TFDConnection; AId: Integer); static;
    /// <summary>Pide parar el vaciado de ese trabajo. Sin efecto si no hay ninguno.</summary>
    class procedure Parar(AId: Integer); static;
    class function Activo(AId: Integer): Boolean; static;
    /// <summary>True si hay algún vaciado en curso, de cualquier trabajo.</summary>
    class function HayActivos: Boolean; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos;

const
  /// <summary>Archivos por lote: cada lote tiene su propia transacción y el cerrojo se libera entre lotes.</summary>
  LoteArchivos = 200;

var
  GVaciados: TDictionary<Integer, TVaciadoTrabajo>;
  GCerrojo: TCriticalSection;

constructor TVaciadoTrabajo.Crear(AId: Integer);
begin
  // Creado suspendido: TVaciados lo arranca cuando ya está registrado.
  inherited Create(True);
  FId := AId;
  FCancelado := 0;
end;

procedure TVaciadoTrabajo.Parar;
begin
  TInterlocked.Exchange(FCancelado, 1);
end;

procedure TVaciadoTrabajo.Ejecutar;
var
  LBorrados: Integer;
begin
  try
    LBorrados := 1;
    // Se comprueba la parada antes de cada lote: el lote en curso siempre termina entero.
    while (LBorrados > 0) and (TInterlocked.Add(FCancelado, 0) = 0) do
    begin
      TFabricaConexiones.Bloquear;
      try
        LBorrados := TFabricaConexiones.Conexion.ExecSQL(
          'DELETE FROM archivos WHERE id IN (SELECT id FROM archivos WHERE trabajo_id = ? LIMIT ' +
          IntToStr(LoteArchivos) + ')', [FId]);
        TFabricaConexiones.Conexion.ExecSQL(
          'UPDATE trabajos SET archivos_procesados = archivos_procesados + ? WHERE id = ?', [LBorrados, FId]);
      finally
        TFabricaConexiones.Desbloquear;
      end;
    end;
    Terminar;
  except
    on E: Exception do
    begin
      TFabricaConexiones.Bloquear;
      try
        TFabricaConexiones.Conexion.ExecSQL('UPDATE trabajos SET fase = ?, ultimo_error = ? WHERE id = ?',
          [FaseIndexado, TrF('Vaciado interrumpido: %s', [E.Message]), FId]);
      finally
        TFabricaConexiones.Desbloquear;
      end;
    end;
  end;
end;

procedure TVaciadoTrabajo.Terminar;
var
  LParado: Boolean;
begin
  LParado := TInterlocked.Add(FCancelado, 0) = 1;
  TFabricaConexiones.Bloquear;
  try
    if LParado then
    begin
      // Quedan archivos: se recalculan los contadores para que la lista y la indexación digan lo que hay de verdad.
      TFabricaConexiones.Conexion.ExecSQL('UPDATE carpetas SET num_archivos = (SELECT COUNT(*) FROM archivos a ' +
        'WHERE a.carpeta_id = carpetas.id) WHERE trabajo_id = ?', [FId]);
      TFabricaConexiones.Conexion.ExecSQL('UPDATE trabajos SET fase = ?, ultimo_error = ?, ' +
        'archivos_totales = (SELECT COUNT(*) FROM archivos WHERE trabajo_id = ?), archivos_procesados = 0 WHERE id = ?',
        [FaseIndexado, Tr('Vaciado parado: quedan archivos en el índice.'), FId, FId]);
    end
    else
    begin
      // Mismo estado final que el vaciado síncrono: un trabajo recién creado, sin índice.
      TFabricaConexiones.Conexion.ExecSQL('DELETE FROM carpetas WHERE trabajo_id = ?', [FId]);
      TFabricaConexiones.Conexion.ExecSQL('UPDATE trabajos SET estado = ?, fecha_fin = NULL, progreso = 0, ' +
        'archivos_totales = 0, archivos_procesados = 0, embeddings_totales = 0, embeddings_procesados = 0, ' +
        'fase = ?, ultimo_error = ? WHERE id = ?', [EstadoInactivo, FaseIndexado, '', FId]);
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

procedure TVaciadoTrabajo.Execute;
begin
  Ejecutar;
  // Se quita del registro antes de terminar: después el hilo se libera solo (FreeOnTerminate).
  GCerrojo.Enter;
  try
    GVaciados.Remove(FId);
  finally
    GCerrojo.Leave;
  end;
end;

class procedure TVaciados.Iniciar(AConexion: TFDConnection; AId: Integer);
var
  LHilo: TVaciadoTrabajo;
begin
  GCerrojo.Enter;
  try
    if GVaciados.ContainsKey(AId) then
      raise ETrabajoInvalido.Create(Tr('Este trabajo ya se está vaciando.'));
    TFabricaConexiones.Bloquear;
    try
      AConexion.ExecSQL('UPDATE trabajos SET fase = ?, ultimo_error = ?, ' +
        'archivos_totales = (SELECT COUNT(*) FROM archivos WHERE trabajo_id = ?), archivos_procesados = 0 WHERE id = ?',
        [FaseVaciando, '', AId, AId]);
    finally
      TFabricaConexiones.Desbloquear;
    end;
    LHilo := TVaciadoTrabajo.Crear(AId);
    LHilo.FreeOnTerminate := True;
    GVaciados.Add(AId, LHilo);
    LHilo.Start;
  finally
    GCerrojo.Leave;
  end;
end;

class procedure TVaciados.Parar(AId: Integer);
var
  LHilo: TVaciadoTrabajo;
begin
  GCerrojo.Enter;
  try
    if GVaciados.TryGetValue(AId, LHilo) then
      LHilo.Parar;
  finally
    GCerrojo.Leave;
  end;
end;

class function TVaciados.HayActivos: Boolean;
begin
  GCerrojo.Enter;
  try
    Result := GVaciados.Count > 0;
  finally
    GCerrojo.Leave;
  end;
end;

class function TVaciados.Activo(AId: Integer): Boolean;
begin
  GCerrojo.Enter;
  try
    Result := GVaciados.ContainsKey(AId);
  finally
    GCerrojo.Leave;
  end;
end;

initialization
  GVaciados := TDictionary<Integer, TVaciadoTrabajo>.Create;
  GCerrojo := TCriticalSection.Create;

finalization
  GCerrojo.Free;
  GVaciados.Free;

end.
