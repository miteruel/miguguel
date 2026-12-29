// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.LectoresParalelos;

// El grupo de conexiones de lectura de TFabricaConexiones: con un lector las lecturas van en fila (y con plazo, la que
// espera recibe EBaseOcupada en vez de quedarse colgada); con varios, dos lecturas van a la vez, cada una por su conexion.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsLectoresParalelos = class
  strict private
    FCarpeta: string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure ConUnLectorYPlazoLaSegundaLecturaDiceBaseOcupada;
    [Test] procedure TrasBaseOcupadaElHiloSigueLeyendoConNormalidad;
    [Test] procedure ConVariosLectoresDosLecturasVanALaVezPorConexionesDistintas;
    [Test] procedure UnaLecturaAnidadaNoGastaOtraConexion;
    [Test] procedure AlBajarLosLectoresLasLecturasVuelvenALaFila;
    [Test] procedure LasLecturasEnParaleloVenLoConfirmado;
    [Test] procedure MuchosHilosLeyendoALaVezNoFallanNiSeCuelgan;
    [Test] procedure CambiarDeBaseConVariosLectoresCierraSusConexiones;
    [Test] procedure LeerConLaCompartidaComoArgumentoNoChocaConElEscritor;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.SyncObjs,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.CambiosRecientes,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Estadisticas,
  MiGuguel.Datos.Fases,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos;

const
  RutaDllRelativa = '..\sqlite3.dll';

type
  /// <summary>Un hilo que entra en una seccion de lectura, avisa y se queda dentro hasta que se le dice.</summary>
  TLectorRetenido = class
  public
    Dentro, Soltar: TEvent;
    Hilo: TThread;
    Conexion: TFDConnection;
    Fallo: string;
    constructor Create;
    destructor Destroy; override;
    procedure Terminar;
  end;

constructor TLectorRetenido.Create;
begin
  inherited Create;
  Dentro := TEvent.Create(nil, True, False, '');
  Soltar := TEvent.Create(nil, True, False, '');
  Hilo := TThread.CreateAnonymousThread(
    procedure
    begin
      try
        TFabricaConexiones.BloquearLectura;
        try
          Conexion := TFabricaConexiones.Conexion;
          Dentro.SetEvent;
          Soltar.WaitFor(20000);
        finally
          TFabricaConexiones.DesbloquearLectura;
        end;
      except
        on E: Exception do
        begin
          Fallo := E.ClassName + ': ' + E.Message;
          Dentro.SetEvent;
        end;
      end;
    end);
  Hilo.FreeOnTerminate := False;
  Hilo.Start;
end;

destructor TLectorRetenido.Destroy;
begin
  Terminar;
  Hilo.Free;
  Soltar.Free;
  Dentro.Free;
  inherited Destroy;
end;

procedure TLectorRetenido.Terminar;
begin
  Soltar.SetEvent;
  Hilo.WaitFor;
end;

procedure TTestsLectoresParalelos.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-lectores-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
end;

procedure TTestsLectoresParalelos.Limpiar;
begin
  // El resto de la suite espera el valor por defecto: un lector y sin plazo.
  TFabricaConexiones.ConfigurarLectura(1, 0);
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsLectoresParalelos.LeerConLaCompartidaComoArgumentoNoChocaConElEscritor;
const
  Vueltas = 3000;
var
  LEscritor: TThread;
  LFalloEscritor, LFalloLector: string;
  LParar: Boolean;
  I: Integer;
begin
  // Lo que pasó el 2026-11-25: un trabajo indexaba (consultas sobre la compartida con su cerrojo) y la página de progreso
  // llamaba a TFasesTrabajo.YaHechos(TFabricaConexiones.Conexion, ...) desde otro hilo. Dentro de BloquearLectura no se tiene
  // el cerrojo compartido: si la lectura usaba la conexión recibida, las dos consultas tocaban a la vez la lista de
  // consultas de FireDAC («List index out of bounds» en TList<TDataSet>).
  TFabricaConexiones.ConfigurarLectura(2, 0);
  LFalloEscritor := '';
  LFalloLector := '';
  LParar := False;
  LEscritor := TThread.CreateAnonymousThread(
    procedure
    var
      LConsulta: TFDQuery;
    begin
      try
        while not LParar do
        begin
          TFabricaConexiones.Bloquear;
          try
            LConsulta := TFDQuery.Create(nil);
            try
              LConsulta.Connection := TFabricaConexiones.Conexion;
              LConsulta.Open('SELECT COUNT(*) FROM trabajos');
            finally
              LConsulta.Free;
            end;
          finally
            TFabricaConexiones.Desbloquear;
          end;
        end;
      except
        on E: Exception do
          LFalloEscritor := E.ClassName + ': ' + E.Message;
      end;
    end);
  LEscritor.FreeOnTerminate := False;
  LEscritor.Start;
  try
    try
      for I := 1 to Vueltas do
      begin
        TFasesTrabajo.YaHechos(TFabricaConexiones.Conexion, 1, TFasesTrabajo.Resumenes, False);
        TRepositorioEstadisticas.Obtener(TFabricaConexiones.Conexion);
        TRepositorioCambiosRecientes.Ultimos(TFabricaConexiones.Conexion, 5);
        TRepositorioTrabajos.PascalAntiguo(TFabricaConexiones.Conexion, 1);
        if LFalloEscritor <> '' then
          Break;
      end;
    except
      on E: Exception do
        LFalloLector := E.ClassName + ': ' + E.Message;
    end;
  finally
    LParar := True;
    LEscritor.WaitFor;
    LEscritor.Free;
  end;
  Assert.AreEqual('', LFalloLector, 'el lector');
  Assert.AreEqual('', LFalloEscritor, 'el escritor');
end;

procedure TTestsLectoresParalelos.ConUnLectorYPlazoLaSegundaLecturaDiceBaseOcupada;
var
  LLector: TLectorRetenido;
  LMensaje: string;
begin
  TFabricaConexiones.ConfigurarLectura(1, 1);
  LLector := TLectorRetenido.Create;
  try
    Assert.AreEqual(wrSignaled, LLector.Dentro.WaitFor(10000), 'el primer lector entra');
    Assert.AreEqual('', LLector.Fallo);
    LMensaje := '';
    try
      TFabricaConexiones.BloquearLectura;
      TFabricaConexiones.DesbloquearLectura;
    except
      on E: EBaseOcupada do
        LMensaje := E.Message;
    end;
    Assert.IsTrue(LMensaje <> '', 'con la unica conexion ocupada y plazo de 1 s, la segunda lectura no espera sin fin');
    Assert.IsTrue(Pos('1 lectura(s) en curso', LMensaje) > 0, LMensaje);
  finally
    LLector.Free;
  end;
end;

procedure TTestsLectoresParalelos.TrasBaseOcupadaElHiloSigueLeyendoConNormalidad;
var
  LLector: TLectorRetenido;
  LRechazada: Boolean;
begin
  TFabricaConexiones.ConfigurarLectura(1, 1);
  LLector := TLectorRetenido.Create;
  try
    LLector.Dentro.WaitFor(10000);
    LRechazada := False;
    try
      TFabricaConexiones.BloquearLectura;
      TFabricaConexiones.DesbloquearLectura;
    except
      on EBaseOcupada do
        LRechazada := True;
    end;
    Assert.IsTrue(LRechazada);
    // Un Desbloquear de mas (el finally de quien no llego a entrar) no descuadra nada.
    TFabricaConexiones.DesbloquearLectura;
    LLector.Terminar;
    // Con la conexion libre, el mismo hilo entra, lee y sale; y despues puede escribir por la compartida.
    TFabricaConexiones.BloquearLectura;
    try
      Assert.AreEqual(0, Integer(TFabricaConexiones.Conexion.ExecSQLScalar('SELECT COUNT(*) FROM trabajos')));
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    TFabricaConexiones.Bloquear;
    try
      Assert.AreEqual(0, Integer(TFabricaConexiones.Conexion.ExecSQLScalar('SELECT COUNT(*) FROM ignorados')));
    finally
      TFabricaConexiones.Desbloquear;
    end;
  finally
    LLector.Free;
  end;
end;

procedure TTestsLectoresParalelos.ConVariosLectoresDosLecturasVanALaVezPorConexionesDistintas;
var
  LLector: TLectorRetenido;
  LMia: TFDConnection;
begin
  TFabricaConexiones.ConfigurarLectura(3, 1);
  Assert.AreEqual(3, TFabricaConexiones.Lectores);
  LLector := TLectorRetenido.Create;
  try
    Assert.AreEqual(wrSignaled, LLector.Dentro.WaitFor(10000));
    // El otro hilo sigue dentro: con un solo lector esto daria EBaseOcupada al segundo.
    TFabricaConexiones.BloquearLectura;
    try
      LMia := TFabricaConexiones.Conexion;
      Assert.IsNotNull(LMia);
      Assert.AreNotSame(LLector.Conexion, LMia, 'cada lectura tiene su conexion');
      Assert.AreEqual(0, Integer(LMia.ExecSQLScalar('SELECT COUNT(*) FROM trabajos')));
      Assert.WillRaise(
        procedure
        begin
          LMia.ExecSQL('DELETE FROM trabajos');
        end, nil, 'las conexiones del grupo son de solo lectura');
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Assert.AreNotSame(LMia, TFabricaConexiones.Conexion, 'fuera de la seccion, Conexion vuelve a ser la compartida');
  finally
    LLector.Free;
  end;
end;

procedure TTestsLectoresParalelos.UnaLecturaAnidadaNoGastaOtraConexion;
var
  LLector: TLectorRetenido;
  LFuera, LDentro: TFDConnection;
begin
  // Dos conexiones: una la tiene el otro hilo y otra este. Si la seccion anidada pidiera una tercera, se quedaria esperando.
  TFabricaConexiones.ConfigurarLectura(2, 1);
  LLector := TLectorRetenido.Create;
  try
    LLector.Dentro.WaitFor(10000);
    TFabricaConexiones.BloquearLectura;
    try
      LFuera := TFabricaConexiones.Conexion;
      TFabricaConexiones.BloquearLectura;
      try
        LDentro := TFabricaConexiones.Conexion;
      finally
        TFabricaConexiones.DesbloquearLectura;
      end;
      Assert.AreSame(LFuera, LDentro);
      Assert.AreSame(LFuera, TFabricaConexiones.Conexion, 'al salir de la anidada se sigue en la de fuera');
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LLector.Free;
  end;
end;

procedure TTestsLectoresParalelos.AlBajarLosLectoresLasLecturasVuelvenALaFila;
var
  LLector: TLectorRetenido;
  LRechazada: Boolean;
begin
  TFabricaConexiones.ConfigurarLectura(4, 1);
  TFabricaConexiones.ConfigurarLectura(1, 1);
  Assert.AreEqual(1, TFabricaConexiones.Lectores);
  LLector := TLectorRetenido.Create;
  try
    LLector.Dentro.WaitFor(10000);
    LRechazada := False;
    try
      TFabricaConexiones.BloquearLectura;
      TFabricaConexiones.DesbloquearLectura;
    except
      on EBaseOcupada do
        LRechazada := True;
    end;
    Assert.IsTrue(LRechazada, 'con un lector otra vez, la segunda lectura espera a la primera');
  finally
    LLector.Free;
  end;
end;

procedure TTestsLectoresParalelos.LasLecturasEnParaleloVenLoConfirmado;
var
  LLector: TLectorRetenido;
begin
  TFabricaConexiones.ConfigurarLectura(3, 5);
  // Un lector entra antes de la escritura y se queda dentro.
  LLector := TLectorRetenido.Create;
  try
    LLector.Dentro.WaitFor(10000);
    TFabricaConexiones.Bloquear;
    try
      TFabricaConexiones.Conexion.ExecSQL(
        'INSERT INTO trabajos (nombre, ruta_raiz) VALUES (''uno'', ''c:\x'')');
    finally
      TFabricaConexiones.Desbloquear;
    end;
    // Otra lectura, por otra conexion del grupo, ya ve la fila confirmada.
    TFabricaConexiones.BloquearLectura;
    try
      Assert.AreEqual(1, Integer(TFabricaConexiones.Conexion.ExecSQLScalar('SELECT COUNT(*) FROM trabajos')));
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LLector.Free;
  end;
end;

procedure TTestsLectoresParalelos.MuchosHilosLeyendoALaVezNoFallanNiSeCuelgan;
const
  Hilos = 8;
  Vueltas = 40;
var
  LHilos: array[0..Hilos - 1] of TThread;
  LHechas, LFallos: Integer;
  I: Integer;
begin
  TFabricaConexiones.ConfigurarLectura(3, 30);
  LHechas := 0;
  LFallos := 0;
  for I := 0 to Hilos - 1 do
  begin
    LHilos[I] := TThread.CreateAnonymousThread(
      procedure
      var
        J: Integer;
      begin
        for J := 1 to Vueltas do
          try
            TFabricaConexiones.BloquearLectura;
            try
              TFabricaConexiones.Conexion.ExecSQLScalar('SELECT COUNT(*) FROM trabajos');
              // Una de cada cuatro, ademas, escribe desde dentro de la lectura: lectura y despues compartido.
              if J mod 4 = 0 then
              begin
                TFabricaConexiones.Bloquear;
                try
                  TFabricaConexiones.Conexion.ExecSQLScalar('SELECT COUNT(*) FROM ignorados');
                finally
                  TFabricaConexiones.Desbloquear;
                end;
              end;
            finally
              TFabricaConexiones.DesbloquearLectura;
            end;
            TInterlocked.Increment(LHechas);
          except
            TInterlocked.Increment(LFallos);
          end;
      end);
    LHilos[I].FreeOnTerminate := False;
    LHilos[I].Start;
  end;
  for I := 0 to Hilos - 1 do
  begin
    LHilos[I].WaitFor;
    LHilos[I].Free;
  end;
  Assert.AreEqual(0, LFallos);
  Assert.AreEqual(Hilos * Vueltas, LHechas);
end;

procedure TTestsLectoresParalelos.CambiarDeBaseConVariosLectoresCierraSusConexiones;
var
  LOtra: string;
begin
  TFabricaConexiones.ConfigurarLectura(3, 5);
  TFabricaConexiones.BloquearLectura;
  try
    Assert.AreEqual(0, Integer(TFabricaConexiones.Conexion.ExecSQLScalar('SELECT COUNT(*) FROM trabajos')));
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
  // Otra base, con una fila: la lectura siguiente tiene que salir de la base nueva, no de una conexion vieja.
  LOtra := TPath.Combine(FCarpeta, 'otra.db');
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), LOtra);
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
  TFabricaConexiones.Conexion.ExecSQL(
    'INSERT INTO trabajos (nombre, ruta_raiz) VALUES (''nueva'', ''c:\y'')');
  TFabricaConexiones.BloquearLectura;
  try
    Assert.AreEqual(1, Integer(TFabricaConexiones.Conexion.ExecSQLScalar('SELECT COUNT(*) FROM trabajos')));
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsLectoresParalelos);

end.
