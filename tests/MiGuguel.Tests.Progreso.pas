// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Progreso;

// Registrador de DUnitX que deja en un archivo la prueba que se está ejecutando: «pruebas 640/985 Unidad.Clase.Metodo».
// Solo escribe si existe la variable de entorno MIGUGUEL_PROGRESO (la pone MiGuguel al lanzar una comprobación, ver
// MiGuguel.Nucleo.Comprobaciones); en una consola normal no hace nada. Se escribe antes de cada prueba, así que si una se
// cuelga, el archivo dice cuál es.

interface

uses
  System.Classes,
  DUnitX.TestFramework,
  DUnitX.Loggers.Null;

type
  TRegistradorProgreso = class(TDUnitXNullLogger)
  strict private
    FRuta: string;
    FTotal: Cardinal;
    FHechas: Cardinal;
    FPrefijo: string;
    procedure Escribir(const ATexto: string);
  protected
    procedure OnTestingStarts(const threadId: TThreadID; testCount, testActiveCount: Cardinal); override;
    procedure OnBeginTest(const threadId: TThreadID; const Test: ITestInfo); override;
    procedure OnTestingEnds(const RunResults: IRunResults); override;
  public
    /// <summary>APrefijo distingue varios ejecutables de pruebas en el mismo archivo («pruebas», «pruebas de TuGuguel»).</summary>
    constructor Create(const APrefijo: string);
    /// <summary>Un registrador si MIGUGUEL_PROGRESO está definida; nil si no.</summary>
    class function SiHaceFalta(const APrefijo: string): ITestLogger; static;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils;

constructor TRegistradorProgreso.Create(const APrefijo: string);
begin
  inherited Create;
  FPrefijo := APrefijo;
  FRuta := GetEnvironmentVariable('MIGUGUEL_PROGRESO');
end;

class function TRegistradorProgreso.SiHaceFalta(const APrefijo: string): ITestLogger;
begin
  if GetEnvironmentVariable('MIGUGUEL_PROGRESO') = '' then
    Exit(nil);
  Result := TRegistradorProgreso.Create(APrefijo);
end;

procedure TRegistradorProgreso.Escribir(const ATexto: string);
begin
  if FRuta = '' then
    Exit;
  try
    TFile.WriteAllText(FRuta, ATexto, TEncoding.UTF8);
  except
    on E: Exception do
      ; // El progreso es una ayuda: si no se puede escribir, las pruebas siguen.
  end;
end;

procedure TRegistradorProgreso.OnTestingStarts(const threadId: TThreadID; testCount, testActiveCount: Cardinal);
begin
  FTotal := testActiveCount;
  FHechas := 0;
  Escribir(FPrefijo + ' 0/' + IntToStr(FTotal) + ': empezando');
end;

procedure TRegistradorProgreso.OnBeginTest(const threadId: TThreadID; const Test: ITestInfo);
begin
  Inc(FHechas);
  Escribir(FPrefijo + ' ' + IntToStr(FHechas) + '/' + IntToStr(FTotal) + ': ' + Test.FullName);
end;

procedure TRegistradorProgreso.OnTestingEnds(const RunResults: IRunResults);
begin
  Escribir(FPrefijo + ' terminadas: ' + IntToStr(FHechas) + '/' + IntToStr(FTotal));
end;

end.
