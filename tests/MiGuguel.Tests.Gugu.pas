// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Gugu;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsGugu = class
  strict private
    FCarpeta: string;
    function EscribirIni(const AContenido: string): string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure HMACCoincideConElVectorRFC4231;
    [Test] procedure LaFirmaDependeDeCadaCampo;
    [Test] procedure NombresValidos;
    [Test] procedure FechaDentroDeLaVentana;
    [Test] procedure UnCodigoSoloSirveUnaVez;
    [Test] procedure UnaFirmaNoSePuedeRepetir;
    [Test] procedure ConfiguracionDeParejasSeValida;
    [Test] procedure ParejasGuardanYRechazanNombresRepetidos;
  end;

implementation

uses
  System.IOUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Parejas,
  MiGuguel.Nucleo.Configuracion,
  MiGuguel.Nucleo.Gugu;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsGugu.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-gugu-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
end;

procedure TTestsGugu.Limpiar;
begin
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsGugu.EscribirIni(const AContenido: string): string;
begin
  Result := TPath.Combine(FCarpeta, 'MiGuguel.ini');
  TFile.WriteAllText(Result, AContenido, TEncoding.UTF8);
end;

procedure TTestsGugu.HMACCoincideConElVectorRFC4231;
begin
  // RFC 4231, caso 1: clave de veinte bytes 0x0b y el mensaje «Hi There».
  Assert.AreEqual('b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7',
    TGugu.HMAC(StringOfChar(Chr(11), 20), 'Hi There'));
end;

procedure TTestsGugu.LaFirmaDependeDeCadaCampo;
var
  LBase: string;
begin
  LBase := TGugu.Firma('secreto', 'GET', '/gugu/estado', '2026-10-21T10:00:00', 'casa', 'n1', '');
  Assert.AreEqual(64, Integer(Length(LBase)), 'SHA-256 en hexadecimal');
  Assert.AreNotEqual(LBase, TGugu.Firma('otro', 'GET', '/gugu/estado', '2026-10-21T10:00:00', 'casa', 'n1', ''), 'clave');
  Assert.AreNotEqual(LBase, TGugu.Firma('secreto', 'GET', '/gugu/otra', '2026-10-21T10:00:00', 'casa', 'n1', ''), 'ruta');
  Assert.AreNotEqual(LBase, TGugu.Firma('secreto', 'GET', '/gugu/estado', '2026-10-21T10:00:01', 'casa', 'n1', ''), 'fecha');
  Assert.AreNotEqual(LBase, TGugu.Firma('secreto', 'GET', '/gugu/estado', '2026-10-21T10:00:00', 'otra', 'n1', ''), 'nombre');
  Assert.AreNotEqual(LBase, TGugu.Firma('secreto', 'GET', '/gugu/estado', '2026-10-21T10:00:00', 'casa', 'n2', ''), 'nonce');
end;

procedure TTestsGugu.NombresValidos;
begin
  Assert.IsTrue(TGugu.NombreValido('casa-1.dev_pc'));
  Assert.IsFalse(TGugu.NombreValido('Casa'), 'mayúsculas');
  Assert.IsFalse(TGugu.NombreValido('mi equipo'), 'espacios');
  Assert.IsFalse(TGugu.NombreValido(''), 'vacío');
end;

procedure TTestsGugu.FechaDentroDeLaVentana;
begin
  Assert.IsTrue(TGugu.FechaEnVentana(TGugu.FechaActual, Now));
  Assert.IsFalse(TGugu.FechaEnVentana('2020-01-01T00:00:00', Now), 'una petición de hace años se rechaza');
  Assert.IsFalse(TGugu.FechaEnVentana('no es una fecha', Now));
end;

procedure TTestsGugu.UnCodigoSoloSirveUnaVez;
var
  LCodigo: string;
begin
  LCodigo := TGugu.GenerarCodigo;
  Assert.AreEqual(TGugu.LongitudCodigo, Integer(Length(LCodigo)));
  Assert.IsFalse(TGugu.ConsumirCodigo('NOESTE00'), 'un código equivocado no sirve');
  Assert.IsTrue(TGugu.ConsumirCodigo(LCodigo), 'el código vigente sirve');
  Assert.IsFalse(TGugu.ConsumirCodigo(LCodigo), 'y solo una vez');
end;

procedure TTestsGugu.UnaFirmaNoSePuedeRepetir;
var
  LFirma: string;
begin
  LFirma := TGugu.Firma('secreto', 'GET', '/gugu/estado', TGugu.FechaActual, 'casa', TGugu.NuevoNonce, '');
  Assert.IsTrue(TGugu.FirmaNueva(LFirma), 'la primera vez entra');
  Assert.IsFalse(TGugu.FirmaNueva(LFirma), 'la repetición se rechaza');
  // Dos peticiones legítimas en el mismo segundo tienen nonce distinto y firmas distintas.
  Assert.AreNotEqual(LFirma, TGugu.Firma('secreto', 'GET', '/gugu/estado', TGugu.FechaActual, 'casa', TGugu.NuevoNonce, ''),
    'el nonce distingue peticiones del mismo segundo');
end;

procedure TTestsGugu.ConfiguracionDeParejasSeValida;
var
  LConfiguracion: TConfiguracion;
begin
  LConfiguracion := TConfiguracion.Create(EscribirIni('[General]' + sLineBreak + 'Puerto=8080' + sLineBreak +
    'GuguPuerto=8081' + sLineBreak + 'NombreGugu=Casa-PC' + sLineBreak));
  try
    Assert.AreEqual(8081, LConfiguracion.GuguPuerto);
    Assert.AreEqual('casa-pc', LConfiguracion.NombreGugu, 'el nombre se normaliza a minúsculas');
  finally
    LConfiguracion.Free;
  end;

  Assert.WillRaise(
    procedure
    var
      LMal: TConfiguracion;
    begin
      LMal := TConfiguracion.Create(EscribirIni('[General]' + sLineBreak + 'Puerto=8080' + sLineBreak +
        'GuguPuerto=8080' + sLineBreak));
      LMal.Free;
    end,
    EConfiguracionInvalida, 'el puerto de parejas no puede ser el del panel');
  Assert.WillRaise(
    procedure
    var
      LMal: TConfiguracion;
    begin
      LMal := TConfiguracion.Create(EscribirIni('[General]' + sLineBreak + 'NombreGugu=Mi equipo' + sLineBreak));
      LMal.Free;
    end,
    EConfiguracionInvalida, 'el nombre con espacios no es válido');
end;

procedure TTestsGugu.ParejasGuardanYRechazanNombresRepetidos;
var
  LExtensiones: TArray<string>;
  LPareja: TPareja;
begin
  // Base temporal propia: esta prueba necesita la tabla parejas.
  TFabricaConexiones.Inicializar(TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)),
    TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
  SetLength(LExtensiones, 0);

  TParejas.Guardar('Oficina', 'http://192.168.1.20:8081', TGugu.NuevoSecreto);
  Assert.IsTrue(TParejas.BuscarPorNombre('oficina', LPareja), 'la búsqueda no distingue mayúsculas');
  Assert.AreEqual('http://192.168.1.20:8081', LPareja.Url);
  Assert.AreEqual(64, Integer(Length(LPareja.Secreto)));
  Assert.WillRaise(
    procedure
    begin
      TParejas.Guardar('OFICINA', 'http://otra:8081', TGugu.NuevoSecreto);
    end,
    EArgumentException, 'un nombre repetido se rechaza');
  TParejas.Borrar(LPareja.Id);
  Assert.IsFalse(TParejas.BuscarPorNombre('oficina', LPareja), 'borrada');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsGugu);

end.
