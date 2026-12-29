// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Federada;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsFederada = class
  public
    [Test] procedure IdaYVueltaConservaArchivosYLineas;
    [Test] procedure RespuestaMalformadaSeRechaza;
    [Test] procedure ConsultaVaciaNoBuscaNada;
    [Test] procedure LimitaLasLineasYLosArchivos;
  end;

implementation

uses
  System.JSON,
  System.SysUtils,
  MiGuguel.Busqueda.Federada;

function ArchivoDePrueba(const ARuta: string; ANumLineas: Integer): TArchivoFederado;
var
  I: Integer;
begin
  Result.Trabajo := 'proyecto';
  Result.Ruta := ARuta;
  SetLength(Result.Lineas, ANumLineas);
  for I := 0 to ANumLineas - 1 do
  begin
    Result.Lineas[I].Numero := I + 1;
    Result.Lineas[I].Texto := 'linea ' + IntToStr(I + 1);
  end;
end;

procedure TTestsFederada.IdaYVueltaConservaArchivosYLineas;
var
  LObjeto: TJSONObject;
  LArchivos: TArray<TArchivoFederado>;
begin
  LObjeto := TJSONObject.Create;
  try
    LObjeto.AddPair('archivos', TBusquedaFederada.ComoJson([ArchivoDePrueba('src\a.pas', 2)]));
    LArchivos := TBusquedaFederada.Leer(LObjeto.ToString);
  finally
    LObjeto.Free;
  end;
  Assert.AreEqual(1, Integer(Length(LArchivos)));
  Assert.AreEqual('proyecto', LArchivos[0].Trabajo);
  Assert.AreEqual('src\a.pas', LArchivos[0].Ruta);
  Assert.AreEqual(2, Integer(Length(LArchivos[0].Lineas)));
  Assert.AreEqual(2, LArchivos[0].Lineas[1].Numero);
  Assert.AreEqual('linea 2', LArchivos[0].Lineas[1].Texto);
end;

procedure TTestsFederada.RespuestaMalformadaSeRechaza;
begin
  Assert.WillRaise(
    procedure
    begin
      TBusquedaFederada.Leer('esto no es json');
    end,
    EArgumentException);
  Assert.WillRaise(
    procedure
    begin
      TBusquedaFederada.Leer('[1, 2, 3]');
    end,
    EArgumentException);
end;

procedure TTestsFederada.ConsultaVaciaNoBuscaNada;
begin
  Assert.AreEqual(0, Integer(Length(TBusquedaFederada.Locales('   '))));
end;

procedure TTestsFederada.LimitaLasLineasYLosArchivos;
var
  LObjeto: TJSONObject;
  LArchivos: TJSONArray;
  I: Integer;
  LLista: TArray<TArchivoFederado>;
begin
  // Una pareja que manda de más no puede llenar el panel: se recorta al leer.
  LArchivos := TBusquedaFederada.ComoJson([ArchivoDePrueba('src\a.pas', 5)]);
  LObjeto := TJSONObject.Create;
  try
    LObjeto.AddPair('archivos', LArchivos);
    LLista := TBusquedaFederada.Leer(LObjeto.ToString);
  finally
    LObjeto.Free;
  end;
  Assert.AreEqual(TBusquedaFederada.MaxLineasPorArchivo, Integer(Length(LLista[0].Lineas)));

  LObjeto := TJSONObject.Create;
  try
    LArchivos := TJSONArray.Create;
    for I := 1 to TBusquedaFederada.MaxArchivos + 5 do
      LArchivos.AddElement(TJSONObject.ParseJSONValue('{"trabajo":"p","ruta":"src\\' + IntToStr(I) + '.pas","lineas":[]}'));
    LObjeto.AddPair('archivos', LArchivos);
    LLista := TBusquedaFederada.Leer(LObjeto.ToString);
  finally
    LObjeto.Free;
  end;
  Assert.AreEqual(TBusquedaFederada.MaxArchivos, Integer(Length(LLista)));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsFederada);

end.
