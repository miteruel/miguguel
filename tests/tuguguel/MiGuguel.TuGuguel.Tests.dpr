// Copyright: Antonio Alcazar Ruiz 2026
program MiGuguel.TuGuguel.Tests;

// Pruebas de TuGuguel (nivel 1). Se compila con probar-tuguguel.cmd, separado de las pruebas de MiGuguel.

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  DUnitX.TestFramework,
  DUnitX.Loggers.Console,
  MiGuguel.Tests.Progreso in '..\MiGuguel.Tests.Progreso.pas',
  MiGuguel.Tests.TuGuguel in 'MiGuguel.Tests.TuGuguel.pas';

var
  LRunner: ITestRunner;
  LResultados: IRunResults;
  LLogger: ITestLogger;
  LProgreso: ITestLogger;
begin
  try
    TDUnitX.CheckCommandLine;
    LRunner := TDUnitX.CreateRunner;
    LRunner.UseRTTI := True;
    LLogger := TDUnitXConsoleLogger.Create(True);
    LRunner.AddLogger(LLogger);
    LProgreso := TRegistradorProgreso.SiHaceFalta('pruebas de TuGuguel');
    if LProgreso <> nil then
      LRunner.AddLogger(LProgreso);
    LResultados := LRunner.Execute;
    if not LResultados.AllPassed then
      ExitCode := 1;
  except
    on E: Exception do
    begin
      Writeln(E.ClassName + ': ' + E.Message);
      ExitCode := 1;
    end;
  end;
end.