// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.UsesSinUsar;

// Cláusulas uses sin usar: una unidad indexada en uses cuyo símbolo público no aparece en el archivo. Contra cuatro unidades
// Pascal de verdad, indexadas.

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsUsesSinUsar = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    FTrabajo: Integer;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure UnaUnidadSinUsarSeSenala;
    [Test] procedure UnaUnidadUsadaNoSeSenala;
    [Test] procedure UnaUnidadSinSimbolosPublicosSoloSeIncluyeSiSePide;
    [Test] procedure UnaUnidadNoIndexadaNoSeComprueba;
    [Test] procedure ElLimiteCortaLaLista;
    [Test] procedure SePuedeParar;
    [Test] procedure LosResultadosVanPorRutaYNombreDeUnidad;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.UsesSinUsar,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;
  Nl = sLineBreak;

procedure TTestsUsesSinUsar.Preparar;
var
  LMotor: TMotorIndexador;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-uses-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'codigo');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
  // uUtil declara Ayudar. uUsa la usa; uNoUsa la tiene en uses y no la llama; uSoloInit no declara nada público.
  TFile.WriteAllText(TPath.Combine(FRaiz, 'uUtil.pas'), 'unit uUtil;' + Nl + 'interface' + Nl + 'procedure Ayudar;' + Nl +
    'implementation' + Nl + 'procedure Ayudar;' + Nl + 'begin' + Nl + 'end;' + Nl + 'end.' + Nl, TEncoding.UTF8);
  TFile.WriteAllText(TPath.Combine(FRaiz, 'uSoloInit.pas'), 'unit uSoloInit;' + Nl + 'interface' + Nl +
    'implementation' + Nl + 'initialization' + Nl + '  Writeln(''hola'');' + Nl + 'end.' + Nl, TEncoding.UTF8);
  TFile.WriteAllText(TPath.Combine(FRaiz, 'uUsa.pas'), 'unit uUsa;' + Nl + 'interface' + Nl + 'implementation' + Nl +
    'uses uUtil, uSoloInit;' + Nl + 'procedure Hacer;' + Nl + 'begin' + Nl + '  Ayudar;' + Nl + 'end;' + Nl + 'end.' + Nl,
    TEncoding.UTF8);
  TFile.WriteAllText(TPath.Combine(FRaiz, 'uNoUsa.pas'), 'unit uNoUsa;' + Nl + 'interface' + Nl + 'implementation' + Nl +
    'uses uUtil, System.SysUtils;' + Nl + 'procedure Nada;' + Nl + 'begin' + Nl + '  Writeln(''nada'');' + Nl + 'end;' + Nl +
    'end.' + Nl, TEncoding.UTF8);
  FTrabajo := TRepositorioTrabajos.Crear(FConexion, 'usos', FRaiz, ['pas'], [], MegaByte);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, FTrabajo));
  finally
    LMotor.Free;
  end;
end;

procedure TTestsUsesSinUsar.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsUsesSinUsar.UnaUnidadSinUsarSeSenala;
var
  LLista: TArray<TUsoSinUsar>;
  LUso: TUsoSinUsar;
  LEncontrada: Boolean;
begin
  LLista := TUsesSinUsar.Revisar(FTrabajo, False, 100);
  LEncontrada := False;
  for LUso in LLista do
    if SameText(LUso.Unidad, 'uUtil') and LUso.Ruta.EndsWith('uNoUsa.pas') then
    begin
      LEncontrada := True;
      Assert.AreEqual(TUsesSinUsar.MotivoSinUso, LUso.Motivo);
      Assert.AreEqual('implementation', LUso.Seccion);
    end;
  Assert.IsTrue(LEncontrada, 'uNoUsa tiene uses uUtil y no usa Ayudar');
end;

procedure TTestsUsesSinUsar.UnaUnidadUsadaNoSeSenala;
var
  LLista: TArray<TUsoSinUsar>;
  LUso: TUsoSinUsar;
begin
  LLista := TUsesSinUsar.Revisar(FTrabajo, True, 100);
  for LUso in LLista do
    Assert.IsFalse(SameText(LUso.Unidad, 'uUtil') and LUso.Ruta.EndsWith('uUsa.pas'),
      'uUsa llama a Ayudar: uUtil sí se usa');
end;

procedure TTestsUsesSinUsar.UnaUnidadSinSimbolosPublicosSoloSeIncluyeSiSePide;
var
  LSinIncluir, LIncluidas: TArray<TUsoSinUsar>;
  LUso: TUsoSinUsar;
  LEsta: Boolean;
begin
  LSinIncluir := TUsesSinUsar.Revisar(FTrabajo, False, 100);
  for LUso in LSinIncluir do
    Assert.AreNotEqual(TUsesSinUsar.MotivoSinSimbolos, LUso.Motivo, 'por defecto no se listan');
  LIncluidas := TUsesSinUsar.Revisar(FTrabajo, True, 100);
  LEsta := False;
  for LUso in LIncluidas do
    if SameText(LUso.Unidad, 'uSoloInit') and (LUso.Motivo = TUsesSinUsar.MotivoSinSimbolos) then
      LEsta := True;
  Assert.IsTrue(LEsta, 'uSoloInit no declara nada público: se lista con su motivo al pedirlo');
end;

procedure TTestsUsesSinUsar.UnaUnidadNoIndexadaNoSeComprueba;
var
  LLista: TArray<TUsoSinUsar>;
  LUso: TUsoSinUsar;
begin
  // System.SysUtils no está indexada: en uNoUsa no puede salir como sin uso, aunque no se use.
  LLista := TUsesSinUsar.Revisar(FTrabajo, True, 100);
  for LUso in LLista do
    Assert.IsFalse(LUso.Unidad.StartsWith('System.'), 'las unidades que no están indexadas no se comprueban');
end;

procedure TTestsUsesSinUsar.ElLimiteCortaLaLista;
begin
  // Con las unidades sin simbolos publicos hay al menos dos: uSoloInit en uUsa y uUtil en uNoUsa.
  Assert.IsTrue(Length(TUsesSinUsar.Revisar(FTrabajo, True, 100)) >= 2);
  Assert.AreEqual(1, Integer(Length(TUsesSinUsar.Revisar(FTrabajo, True, 1))), 'el limite corta');
end;

procedure TTestsUsesSinUsar.SePuedeParar;
var
  LLista: TArray<TUsoSinUsar>;
begin
  LLista := TUsesSinUsar.Revisar(FTrabajo, True, 100,
    function: Boolean
    begin
      Result := True;
    end);
  Assert.AreEqual(0, Integer(Length(LLista)), 'parado antes del primer archivo no devuelve nada');
end;

procedure TTestsUsesSinUsar.LosResultadosVanPorRutaYNombreDeUnidad;
var
  LLista: TArray<TUsoSinUsar>;
  I: Integer;
begin
  LLista := TUsesSinUsar.Revisar(FTrabajo, True, 100);
  for I := 1 to Integer(High(LLista)) do
    Assert.IsTrue((LLista[I - 1].Ruta < LLista[I].Ruta) or
      ((LLista[I - 1].Ruta = LLista[I].Ruta) and (LLista[I - 1].Unidad <= LLista[I].Unidad)),
      'orden: ' + LLista[I - 1].Ruta + ' ' + LLista[I - 1].Unidad + ' antes de ' + LLista[I].Ruta + ' ' + LLista[I].Unidad);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsUsesSinUsar);

end.
