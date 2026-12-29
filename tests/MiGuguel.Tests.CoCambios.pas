// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.CoCambios;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsCoCambios = class
  strict private
    FCarpeta: string;
    FTrabajo: Integer;
    procedure Historial(const ACorrida, ARuta: string);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure DosArchivosQueCambianJuntosDosVecesSeMarcan;
    [Test] procedure UnaSolaVezNoBasta;
    [Test] procedure DosArchivosDeLaMismaUnidadNoCuentan;
    [Test] procedure UnaIndexacionMasivaNoEmparejaSusArchivos;
    [Test] procedure LosFicherosDeRegistroYLosDeTestsNoCuentan;
  end;

implementation

uses
  System.IOUtils,
  MiGuguel.Busqueda.CoCambios,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsCoCambios.Preparar;
var
  LExtensiones: TArray<string>;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-cocambios-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'raiz'));
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
  SetLength(LExtensiones, 1);
  LExtensiones[0] := 'pas';
  FTrabajo := TRepositorioTrabajos.Crear(TFabricaConexiones.Conexion, 'cc', TPath.Combine(FCarpeta, 'raiz'),
    LExtensiones, [], 1024 * 1024);
end;

procedure TTestsCoCambios.Limpiar;
begin
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsCoCambios.Historial(const ACorrida, ARuta: string);
begin
  TFabricaConexiones.Conexion.ExecSQL(
    'INSERT INTO cambios_historial (trabajo_id, corrida, ruta, fecha) VALUES (?, ?, ?, ?)',
    [FTrabajo, ACorrida, ARuta, '2026-10-21 10:00:00']);
end;

procedure TTestsCoCambios.DosArchivosQueCambianJuntosDosVecesSeMarcan;
var
  LPares: TArray<TParCambio>;
begin
  Historial('r1', 'C:\cc\raiz\a.pas');
  Historial('r1', 'C:\cc\raiz\b.pas');
  Historial('r2', 'C:\cc\raiz\a.pas');
  Historial('r2', 'C:\cc\raiz\b.pas');
  Historial('r3', 'C:\cc\raiz\c.pas');

  LPares := TCoCambios.Pares(FTrabajo, 'cc');
  Assert.AreEqual(1, Integer(Length(LPares)), 'solo a y b cambian juntos dos veces');
  Assert.AreEqual(2, LPares[0].Veces);
  Assert.AreEqual('C:\cc\raiz\a.pas', LPares[0].Ruta1);
  Assert.AreEqual('C:\cc\raiz\b.pas', LPares[0].Ruta2);
end;

procedure TTestsCoCambios.UnaSolaVezNoBasta;
begin
  Historial('r1', 'C:\cc\raiz\a.pas');
  Historial('r1', 'C:\cc\raiz\b.pas');
  Assert.AreEqual(0, Integer(Length(TCoCambios.Pares(FTrabajo, 'cc'))));
end;

procedure TTestsCoCambios.DosArchivosDeLaMismaUnidadNoCuentan;
begin
  Historial('r1', 'C:\cc\raiz\a.pas');
  Historial('r1', 'C:\cc\raiz\a.dfm');
  Historial('r2', 'C:\cc\raiz\a.pas');
  Historial('r2', 'C:\cc\raiz\a.dfm');
  Assert.AreEqual(0, Integer(Length(TCoCambios.Pares(FTrabajo, 'cc'))), 'el .pas y el .dfm son la misma unidad');
end;

procedure TTestsCoCambios.UnaIndexacionMasivaNoEmparejaSusArchivos;
var
  LCorrida: string;
  I: Integer;
begin
  // Dos cargas enormes en las que a y b aparecen juntos: no es una señal, y emparejarlas costaría una barbaridad.
  for LCorrida in ['r1', 'r2'] do
  begin
    Historial(LCorrida, 'C:\cc\raiz\a.pas');
    Historial(LCorrida, 'C:\cc\raiz\b.pas');
    for I := 1 to TCoCambios.MaxArchivosPorCorrida do
      Historial(LCorrida, 'C:\cc\raiz\relleno' + IntToStr(I) + '.pas');
  end;
  Assert.AreEqual(0, Integer(Length(TCoCambios.Pares(FTrabajo, 'cc'))));
end;

procedure TTestsCoCambios.LosFicherosDeRegistroYLosDeTestsNoCuentan;
begin
  // El registro de unidades y la documentación cambian con casi cualquier función; los tests se mueven con su unidad.
  Historial('r1', 'C:\cc\raiz\MiGuguel.dpr');
  Historial('r1', 'C:\cc\raiz\a.pas');
  Historial('r1', 'C:\cc\raiz\tests\t.pas');
  Historial('r1', 'C:\cc\raiz\docs\x.md');
  Historial('r2', 'C:\cc\raiz\MiGuguel.dpr');
  Historial('r2', 'C:\cc\raiz\a.pas');
  Historial('r2', 'C:\cc\raiz\tests\t.pas');
  Historial('r2', 'C:\cc\raiz\docs\x.md');
  Assert.AreEqual(0, Integer(Length(TCoCambios.Pares(FTrabajo, 'cc'))), 'ni .dpr, ni .md, ni tests');
end;
initialization
  TDUnitX.RegisterTestFixture(TTestsCoCambios);

end.
