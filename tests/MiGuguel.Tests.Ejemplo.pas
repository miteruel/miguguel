// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Ejemplo;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsEjemplo = class
  strict private
    FCarpeta: string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure SacaLosIdentificadoresMasLargosSinRepetir;
    [Test] procedure DescartaReservadasCortosYComunes;
    [Test] procedure RespetaElMaximoYNoDistingueMayusculas;
    [Test] procedure UnTextoSinIdentificadoresDaListaVacia;
    [Test] procedure LaConsultaUneConOr;
    [Test] procedure EncuentraArchivosQueUsanLosMismosNombres;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Consulta,
  MiGuguel.Busqueda.Ejemplo,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor,
  MiGuguel.Parsers.Registro;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsEjemplo.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-eje-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
end;

procedure TTestsEjemplo.Limpiar;
begin
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsEjemplo.SacaLosIdentificadoresMasLargosSinRepetir;
var
  LIds: TArray<string>;
begin
  LIds := TEjemplo.Identificadores('procedure TFactura.CalcularImpuestoIVA(AImporte: Currency);' + sLineBreak +
    'begin' + sLineBreak + '  Result := AImporte * TasaIVA;' + sLineBreak + '  CalcularImpuestoIVA(AImporte);' + sLineBreak +
    'end;');
  Assert.AreEqual('CalcularImpuestoIVA', LIds[0], 'el más largo primero');
  Assert.AreEqual(5, Integer(Length(LIds)), 'TFactura, CalcularImpuestoIVA, AImporte, Currency y TasaIVA, una vez cada uno');
  Assert.AreEqual(1, Integer(Length(TEjemplo.Identificadores('CalcularImpuestoIVA calcularimpuestoiva'))),
    'las mayúsculas no distinguen');
end;

procedure TTestsEjemplo.DescartaReservadasCortosYComunes;
var
  LIds: TArray<string>;
  LId: string;
begin
  LIds := TEjemplo.Identificadores('begin if A then Result := Create; Free; end; procedure Hacer; Sender: TObject;');
  for LId in LIds do
  begin
    Assert.AreNotEqual('begin', LowerCase(LId));
    Assert.AreNotEqual('result', LowerCase(LId));
    Assert.AreNotEqual('create', LowerCase(LId));
    Assert.AreNotEqual('sender', LowerCase(LId));
    Assert.AreNotEqual('tobject', LowerCase(LId));
    Assert.IsTrue(Length(LId) >= 4, 'los nombres cortos no distinguen: ' + LId);
  end;
  Assert.AreEqual(1, Integer(Length(LIds)), 'solo queda «Hacer»');
  Assert.AreEqual('Hacer', LIds[0]);
end;

procedure TTestsEjemplo.RespetaElMaximoYNoDistingueMayusculas;
begin
  Assert.AreEqual(3, Integer(Length(TEjemplo.Identificadores('alfa1 beta22 gamma333 delta4444 epsilon55555', 3))));
  Assert.AreEqual(0, Integer(Length(TEjemplo.Identificadores('alfa1', 0))));
end;

procedure TTestsEjemplo.UnTextoSinIdentificadoresDaListaVacia;
begin
  Assert.AreEqual(0, Integer(Length(TEjemplo.Identificadores(''))));
  Assert.AreEqual(0, Integer(Length(TEjemplo.Identificadores('1 + 2 * 3; // un comentario'))), 'los comentarios no cuentan');
end;

procedure TTestsEjemplo.LaConsultaUneConOr;
begin
  Assert.AreEqual('uno OR dos OR tres', TEjemplo.ConsultaPalabras(['uno', 'dos', 'tres']));
  Assert.AreEqual('', TEjemplo.ConsultaPalabras(nil));
end;

procedure TTestsEjemplo.EncuentraArchivosQueUsanLosMismosNombres;
var
  LConexion: TFDConnection;
  LRegistro: TRegistroAnalizadores;
  LMotor: TMotorIndexador;
  LId, LTotal: Integer;
  LConsulta: TConsulta;
  LArchivos: TArray<TArchivoEncontrado>;
begin
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'fuente'));
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'fuente\facturas.pas'), 'unit Facturas; interface implementation' + sLineBreak +
    'procedure CalcularImpuestoIVA; begin TasaGeneral := 21; end;' + sLineBreak + 'end.', TEncoding.UTF8);
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'fuente\otra.pas'), 'unit Otra; interface implementation' + sLineBreak +
    'procedure NadaQueVer; begin end;' + sLineBreak + 'end.', TEncoding.UTF8);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  LConexion := TFabricaConexiones.Conexion;
  LRegistro := CrearRegistroPorDefecto;
  try
    TMigraciones.Aplicar(LConexion);
    LId := TRepositorioTrabajos.Crear(LConexion, 'f', TPath.Combine(FCarpeta, 'fuente'), ['pas'], [], 1024 * 1024);
    LMotor := TMotorIndexador.Create(LConexion, LRegistro);
    try
      LMotor.Indexar(TRepositorioTrabajos.Obtener(LConexion, LId));
    finally
      LMotor.Free;
    end;

    // El ejemplo pegado no es el mismo código, pero usa los mismos nombres.
    LConsulta := TParserConsulta.Analizar(TEjemplo.ConsultaPalabras(TEjemplo.Identificadores(
      'begin' + sLineBreak + '  CalcularImpuestoIVA(100);' + sLineBreak + '  Total := TasaGeneral + 1;' + sLineBreak + 'end;')));
    LArchivos := TBuscador.Contenido(LConsulta, 1, LTotal);
    Assert.AreEqual(1, LTotal, 'solo facturas.pas tiene esos identificadores');
    Assert.AreEqual('facturas.pas', LArchivos[0].Nombre);
  finally
    LRegistro.Free;
    TFabricaConexiones.Liberar;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsEjemplo);

end.
