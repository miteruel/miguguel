// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Diagnostico;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsDiagnostico = class
  public
    [Test] procedure PrefijoQuitaLaTDeLosTipos;
    [Test] procedure PrefijoEsLaPrimeraPalabraCamel;
    [Test] procedure UnidadDiosNecesitaRutinasYVariedad;
    [Test] procedure NombresGenericosSeReconocen;
    [Test] procedure ComentarioCitaUnTipoInexistente;
    [Test] procedure ComentarioConUnTipoExistenteNoSeMarca;
    [Test] procedure PalabrasEnMayusculasNoSonIdentificadores;
    [Test] procedure LoQueElCodigoUsaNoEsHuerfano;
  end;

implementation

uses
  System.Generics.Collections,
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Diagnostico,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor,
  MiGuguel.Parsers.Registro;

procedure TTestsDiagnostico.PrefijoQuitaLaTDeLosTipos;
begin
  Assert.AreEqual('Factura', TDiagnostico.PrefijoCamel('TFactura'));
end;

procedure TTestsDiagnostico.PrefijoEsLaPrimeraPalabraCamel;
begin
  Assert.AreEqual('Calcular', TDiagnostico.PrefijoCamel('CalcularTotal'));
  Assert.AreEqual('factura', TDiagnostico.PrefijoCamel('factura'), 'sin mayúscula interna, es la palabra entera');
end;

procedure TTestsDiagnostico.UnidadDiosNecesitaRutinasYVariedad;
begin
  Assert.IsTrue(TDiagnostico.EsDios(30, 7), 'muchas rutinas y muchos grupos');
  Assert.IsFalse(TDiagnostico.EsDios(30, 3), 'muchas rutinas pero todas parecidas');
  Assert.IsFalse(TDiagnostico.EsDios(10, 9), 'variadas pero pocas');
end;

procedure TTestsDiagnostico.NombresGenericosSeReconocen;
begin
  Assert.IsTrue(TDiagnostico.EsGenerico('TDatos'), 'el prefijo T no cuenta');
  Assert.IsTrue(TDiagnostico.EsGenerico('Aux'));
  Assert.IsTrue(TDiagnostico.EsGenerico('x'), 'nombres de una o dos letras');
  Assert.IsFalse(TDiagnostico.EsGenerico('TFactura'));
end;

procedure TTestsDiagnostico.ComentarioCitaUnTipoInexistente;
var
  LSimbolos: TDictionary<string, Boolean>;
  LIds: TArray<string>;
begin
  LSimbolos := TDictionary<string, Boolean>.Create;
  try
    LSimbolos.Add('tfactura', True);
    LIds := TDiagnostico.IdentificadoresHuerfanos('  // Ver TFacturaVieja para el caso antiguo', LSimbolos);
    Assert.AreEqual(1, Integer(Length(LIds)));
    Assert.AreEqual('TFacturaVieja', LIds[0]);
  finally
    LSimbolos.Free;
  end;
end;

procedure TTestsDiagnostico.ComentarioConUnTipoExistenteNoSeMarca;
var
  LSimbolos: TDictionary<string, Boolean>;
begin
  LSimbolos := TDictionary<string, Boolean>.Create;
  try
    LSimbolos.Add('tfactura', True);
    Assert.AreEqual(0, Integer(Length(TDiagnostico.IdentificadoresHuerfanos('// Ver TFactura', LSimbolos))));
    Assert.AreEqual(0, Integer(Length(TDiagnostico.IdentificadoresHuerfanos('código sin comentario TFacturaVieja', LSimbolos))),
      'solo se miran los comentarios');
  finally
    LSimbolos.Free;
  end;
end;

procedure TTestsDiagnostico.PalabrasEnMayusculasNoSonIdentificadores;
var
  LSimbolos: TDictionary<string, Boolean>;
  LIds: TArray<string>;
begin
  LSimbolos := TDictionary<string, Boolean>.Create;
  try
    LIds := TDiagnostico.IdentificadoresHuerfanos('// SELECT ... ORDER BY, formato OOXML; ver TFacturaVieja', LSimbolos);
    Assert.AreEqual(1, Integer(Length(LIds)), 'SQL y siglas no cuentan');
    Assert.AreEqual('TFacturaVieja', LIds[0]);
  finally
    LSimbolos.Free;
  end;
end;

procedure TTestsDiagnostico.LoQueElCodigoUsaNoEsHuerfano;
const
  Fuente =
    'unit u;' + sLineBreak + 'interface' + sLineBreak + 'procedure Hacer(AOrden: Integer);' + sLineBreak +
    'implementation' + sLineBreak + 'uses System.SysUtils;' + sLineBreak + 'procedure Hacer(AOrden: Integer);' + sLineBreak +
    'begin' + sLineBreak +
    '  // AOrden pasa por ExtractFileName en System.SysUtils; antes lo hacia TFacturaVieja' + sLineBreak +
    '  Writeln(ExtractFileName(IntToStr(AOrden)));' + sLineBreak + 'end;' + sLineBreak + 'end.';
var
  LCarpeta, LRaiz: string;
  LId: Integer;
  LMotor: TMotorIndexador;
  LRegistro: TRegistroAnalizadores;
  LHuerfanas: TArray<TDocHuerfana>;
begin
  LCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-huerfana-' + TGUID.NewGuid.ToString);
  LRaiz := TPath.Combine(LCarpeta, 'a');
  TDirectory.CreateDirectory(LRaiz);
  TFile.WriteAllText(TPath.Combine(LRaiz, 'u.pas'), Fuente, TEncoding.UTF8);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), '..\sqlite3.dll')), TPath.Combine(LCarpeta, 'indice.db'));
  LRegistro := CrearRegistroPorDefecto;
  try
    TMigraciones.Aplicar(TFabricaConexiones.Conexion);
    LId := TRepositorioTrabajos.Crear(TFabricaConexiones.Conexion, 'a', LRaiz, ['pas'], [], 1024 * 1024);
    LMotor := TMotorIndexador.Create(TFabricaConexiones.Conexion, LRegistro);
    try
      LMotor.Indexar(TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, LId));
    finally
      LMotor.Free;
    end;
    LHuerfanas := TDiagnostico.DocHuerfana(LId);
    // ExtractFileName (RTL), AOrden (parámetro) y SysUtils (trozo de un nombre de unidad) se usan en el código.
    Assert.AreEqual(1, Integer(Length(LHuerfanas)), 'solo el nombre que el código no usa');
    Assert.AreEqual('TFacturaVieja', LHuerfanas[0].Identificador);
    Assert.AreEqual(8, LHuerfanas[0].Linea);
  finally
    LRegistro.Free;
    TFabricaConexiones.Liberar;
    if TDirectory.Exists(LCarpeta) then
      TDirectory.Delete(LCarpeta, True);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsDiagnostico);

end.
