// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Procesos;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsProcesos = class
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure ListarMuestraLasMasRecientesConSuEstado;
    [Test] procedure EscribirEstadoAguantaUnLectorALaVez;
    [Test] procedure ProcedenciaCambiaSoloConElArchivoOElPrompt;
    [Test] procedure VigenciaDetectaArchivosCambiadosYAusentes;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Semantica.Consultas;

var
  GCarpeta: string;

procedure TTestsProcesos.Preparar;
begin
  GCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-procesos-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(GCarpeta);
  TConsultasLote.FijarCarpeta(GCarpeta);
end;

procedure TTestsProcesos.Limpiar;
begin
  TConsultasLote.FijarCarpeta('');
  if TDirectory.Exists(GCarpeta) then
    TDirectory.Delete(GCarpeta, True);
end;

procedure TTestsProcesos.ListarMuestraLasMasRecientesConSuEstado;
var
  LLista: TArray<TConsultaResumen>;
begin
  TDirectory.CreateDirectory(TPath.Combine(GCarpeta, '20260101-100000-antigua'));
  TFile.WriteAllText(TPath.Combine(GCarpeta, '20260101-100000-antigua\estado.txt'), 'terminado 1/1', TEncoding.UTF8);
  TDirectory.CreateDirectory(TPath.Combine(GCarpeta, '20260202-120000-nueva'));
  TFile.WriteAllText(TPath.Combine(GCarpeta, '20260202-120000-nueva\estado.txt'), 'en curso 1/2', TEncoding.UTF8);
  TFile.WriteAllText(TPath.Combine(GCarpeta, '20260202-120000-nueva\001-a.md'), 'x', TEncoding.UTF8);

  LLista := TConsultasLote.Listar(10);
  Assert.AreEqual(2, Integer(Length(LLista)), 'dos consultas');
  Assert.AreEqual('20260202-120000-nueva', LLista[0].Nombre, 'la más reciente primero');
  Assert.AreEqual('en curso 1/2', LLista[0].Estado);
  Assert.AreEqual(1, LLista[0].Respuestas, 'cuenta las respuestas .md');
  Assert.AreEqual(0, LLista[1].Respuestas);
  Assert.AreEqual(1, Integer(Length(TConsultasLote.Listar(1))), 'respeta el límite');
end;

procedure TTestsProcesos.EscribirEstadoAguantaUnLectorALaVez;
var
  LCarpeta: string;
  LParar: Boolean;
  LFallos, I: Integer;
  LLector: TThread;
begin
  // Antes, leer estado.txt mientras el hilo lo escribía hacía fallar la escritura y el hilo moría sin avisar.
  LCarpeta := TPath.Combine(GCarpeta, 'concurrente');
  TDirectory.CreateDirectory(LCarpeta);
  TConsultasLote.EscribirEstado(LCarpeta, 'en curso 0/500');
  LParar := False;
  LFallos := 0;
  LLector := TThread.CreateAnonymousThread(
    procedure
    begin
      while not LParar do
        try
          TConsultasLote.Estado(LCarpeta);
        except
          Inc(LFallos);
        end;
    end);
  LLector.FreeOnTerminate := False;
  LLector.Start;
  try
    for I := 1 to 500 do
      TConsultasLote.EscribirEstado(LCarpeta, 'en curso ' + IntToStr(I) + '/500');
    TConsultasLote.EscribirEstado(LCarpeta, 'terminado 500/500');
  finally
    LParar := True;
    LLector.WaitFor;
    LLector.Free;
  end;
  Assert.AreEqual('terminado 500/500', TConsultasLote.Estado(LCarpeta), 'la última escritura llega con un lector a la vez');
  Assert.AreEqual(0, LFallos, 'leer mientras se escribe no falla');
end;

procedure TTestsProcesos.ProcedenciaCambiaSoloConElArchivoOElPrompt;
var
  LArchivo, LPrimera, LRepetida, LTrasCambio, LOtroPrompt: string;
begin
  LArchivo := TPath.Combine(GCarpeta, 'p.pas');
  TFile.WriteAllText(LArchivo, 'unit p;', TEncoding.UTF8);
  LPrimera := TConsultasLote.Procedencia('prompt', 'modelo', TArray<string>.Create(LArchivo));
  LRepetida := TConsultasLote.Procedencia('prompt', 'modelo', TArray<string>.Create(LArchivo));
  Assert.AreEqual(LPrimera, LRepetida, 'mismas entradas, misma procedencia');
  Assert.IsTrue(LPrimera.Contains('modelo: modelo'), 'registra el modelo');

  TFile.WriteAllText(LArchivo, 'unit p; // cambio', TEncoding.UTF8);
  LTrasCambio := TConsultasLote.Procedencia('prompt', 'modelo', TArray<string>.Create(LArchivo));
  Assert.AreNotEqual(LPrimera, LTrasCambio, 'un archivo cambiado cambia la procedencia');

  LOtroPrompt := TConsultasLote.Procedencia('otro prompt', 'modelo', TArray<string>.Create(LArchivo));
  Assert.AreNotEqual(LTrasCambio, LOtroPrompt, 'un prompt distinto cambia la procedencia');

  Assert.IsTrue(TConsultasLote.Procedencia('prompt', 'modelo', TArray<string>.Create(TPath.Combine(GCarpeta, 'no.pas')))
    .Contains('ausente'), 'un archivo que falta sale como ausente');
end;

procedure TTestsProcesos.VigenciaDetectaArchivosCambiadosYAusentes;
var
  LCarpeta, LA, LB, LC: string;
  LTiene: Boolean;
  LCambios: TArray<string>;
begin
  LCarpeta := TPath.Combine(GCarpeta, 'vigencia');
  TDirectory.CreateDirectory(LCarpeta);
  LA := TPath.Combine(GCarpeta, 'a b.pas');
  LB := TPath.Combine(GCarpeta, 'b.pas');
  LC := TPath.Combine(GCarpeta, 'c.pas');
  TFile.WriteAllText(LA, 'unit a;', TEncoding.UTF8);
  TFile.WriteAllText(LB, 'unit b;', TEncoding.UTF8);
  LCambios := TConsultasLote.Vigencia(LCarpeta, LTiene);
  Assert.IsFalse(LTiene, 'sin procedencia.txt se avisa');

  TFile.WriteAllText(TPath.Combine(LCarpeta, 'procedencia.txt'),
    TConsultasLote.Procedencia('p', 'm', TArray<string>.Create(LA, LB, LC)), TEncoding.UTF8);
  LCambios := TConsultasLote.Vigencia(LCarpeta, LTiene);
  Assert.IsTrue(LTiene);
  Assert.AreEqual(0, Integer(Length(LCambios)), 'nada ha cambiado');

  TFile.WriteAllText(LA, 'unit a; // cambio', TEncoding.UTF8);
  TFile.Delete(LB);
  TFile.WriteAllText(LC, 'unit c;', TEncoding.UTF8);
  LCambios := TConsultasLote.Vigencia(LCarpeta, LTiene);
  Assert.AreEqual(3, Integer(Length(LCambios)), 'cambiado, desaparecido y aparecido');
  Assert.AreEqual('cambiado: ' + LA, LCambios[0], 'la ruta con espacios se conserva');
  Assert.AreEqual('ya no existe: ' + LB, LCambios[1]);
  Assert.AreEqual('ahora existe: ' + LC, LCambios[2]);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsProcesos);

end.