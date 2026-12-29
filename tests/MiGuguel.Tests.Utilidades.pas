// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Utilidades;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsCodificacion = class
  public
    [Test] procedure Utf8ConBomSeDetectaYQuitaElBom;
    [Test] procedure Utf16LeConBom;
    [Test] procedure Utf16BeConBom;
    [Test] procedure Utf8SinBomConTildes;
    [Test] procedure AnsiConTildesCaeAWindows1252;
    [Test] procedure BytesNulDanBinario;
    [Test] procedure Utf8InvalidoNoEsUtf8;
  end;

  [TestFixture]
  TTestsSubpalabras = class
  public
    [Test] procedure CamelCaseSeParte;
    [Test] procedure AcronimosSeParten;
    [Test] procedure GuionesBajosSeParten;
    [Test] procedure DigitosSeSeparanDeLasLetras;
    [Test] procedure TextoLibreIndexaCadaPalabra;
  end;

  [TestFixture]
  TTestsRutas = class
  public
    [Test] procedure NormalizaBarrasYBarraFinal;
    [Test] procedure LaRaizDeUnidadConservaLaBarra;
    [Test] procedure EsDentroDeRespetaElSeparador;
    [Test] procedure ComparacionNoDistingueMayusculas;
    [Test] procedure DetectaRaicesSolapadas;
  end;

  [TestFixture]
  TTestsMoverUnidad = class
  public
    [Test] procedure RutaRelativaEntreCarpetas;
    [Test] procedure ReemplazoRespetaBytesYMayusculas;
    [Test] procedure EjecutarMueveYActualizaProyecto;
  end;

  [TestFixture]
  TTestsExclusiones = class
  public
    [Test] procedure NombreExactoYComodines;
    [Test] procedure CarpetaDesdeLaRaizNoAfectaAOtrasDelMismoNombre;
    [Test] procedure ListaDeExclusionesDeLaConfiguracion;
    [Test] procedure ListasSeSeparanIgnorandoVacios;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Indexador.Codificacion,
  MiGuguel.Indexador.Exclusiones,
  MiGuguel.Nucleo.Listas,
  MiGuguel.Nucleo.MoverUnidad,
  MiGuguel.Nucleo.Rutas,
  MiGuguel.Nucleo.Subpalabras;

{ TTestsCodificacion }

procedure TTestsCodificacion.Utf8ConBomSeDetectaYQuitaElBom;
var
  LBytes, LCuerpo: TBytes;
  LTexto: string;
  LCodificacion: TCodificacion;
begin
  LCuerpo := TEncoding.UTF8.GetBytes('canción');
  LBytes := [$EF, $BB, $BF] + LCuerpo;
  LCodificacion := TDetectorCodificacion.Detectar(LBytes, LTexto);
  Assert.AreEqual(Ord(cdUtf8Bom), Ord(LCodificacion));
  Assert.AreEqual('canción', LTexto);
end;

procedure TTestsCodificacion.Utf16LeConBom;
var
  LBytes: TBytes;
  LTexto: string;
begin
  LBytes := [$FF, $FE] + TEncoding.Unicode.GetBytes('hola');
  Assert.AreEqual(Ord(cdUtf16Le), Ord(TDetectorCodificacion.Detectar(LBytes, LTexto)));
  Assert.AreEqual('hola', LTexto);
end;

procedure TTestsCodificacion.Utf16BeConBom;
var
  LBytes: TBytes;
  LTexto: string;
begin
  LBytes := [$FE, $FF] + TEncoding.BigEndianUnicode.GetBytes('hola');
  Assert.AreEqual(Ord(cdUtf16Be), Ord(TDetectorCodificacion.Detectar(LBytes, LTexto)));
  Assert.AreEqual('hola', LTexto);
end;

procedure TTestsCodificacion.Utf8SinBomConTildes;
var
  LBytes: TBytes;
  LTexto: string;
begin
  LBytes := TEncoding.UTF8.GetBytes('canción ñandú');
  Assert.AreEqual(Ord(cdUtf8), Ord(TDetectorCodificacion.Detectar(LBytes, LTexto)));
  Assert.AreEqual('canción ñandú', LTexto);
end;

procedure TTestsCodificacion.AnsiConTildesCaeAWindows1252;
var
  LBytes: TBytes;
  LTexto: string;
begin
  // 'canción' en Windows-1252: la 'ó' es el byte $F3, que no es UTF-8 válido.
  LBytes := [$63, $61, $6E, $63, $69, $F3, $6E];
  Assert.AreEqual(Ord(cdAnsi), Ord(TDetectorCodificacion.Detectar(LBytes, LTexto)));
  Assert.AreEqual('canción', LTexto);
end;

procedure TTestsCodificacion.BytesNulDanBinario;
var
  LBytes: TBytes;
  LTexto: string;
begin
  LBytes := [$41, $00, $42];
  Assert.AreEqual(Ord(cdBinario), Ord(TDetectorCodificacion.Detectar(LBytes, LTexto)));
  Assert.AreEqual('', LTexto);
end;

procedure TTestsCodificacion.Utf8InvalidoNoEsUtf8;
begin
  // Byte de continuación suelto y secuencia de sobrelargo (C0 80): ambos inválidos.
  Assert.IsFalse(TDetectorCodificacion.EsUtf8Valido([$C3, $28]));
  Assert.IsFalse(TDetectorCodificacion.EsUtf8Valido([$C0, $80]));
  Assert.IsTrue(TDetectorCodificacion.EsUtf8Valido([$E2, $82, $AC]));
end;

{ TTestsSubpalabras }

procedure TTestsSubpalabras.CamelCaseSeParte;
begin
  Assert.AreEqual('t mi clase cliente', TSubpalabras.DePalabra('TMiClaseCliente'));
end;

procedure TTestsSubpalabras.AcronimosSeParten;
begin
  Assert.AreEqual('get http value', TSubpalabras.DePalabra('GetHTTPValue'));
end;

procedure TTestsSubpalabras.GuionesBajosSeParten;
begin
  Assert.AreEqual('mi variable', TSubpalabras.DePalabra('mi_variable'));
  Assert.AreEqual('history', TSubpalabras.DePalabra('__history'));
end;

procedure TTestsSubpalabras.DigitosSeSeparanDeLasLetras;
begin
  Assert.AreEqual('win 32', TSubpalabras.DePalabra('Win32'));
end;

procedure TTestsSubpalabras.TextoLibreIndexaCadaPalabra;
begin
  Assert.AreEqual('procedure t mi clase cliente guardar',
    TSubpalabras.DeTexto('procedure TMiClaseCliente.Guardar;'));
  Assert.AreEqual('', TSubpalabras.DeTexto('  ;;  '));
end;

{ TTestsRutas }

procedure TTestsRutas.NormalizaBarrasYBarraFinal;
begin
  Assert.AreEqual('C:\a\b', TRutas.Normalizar('C:/a/b/'));
end;

procedure TTestsRutas.LaRaizDeUnidadConservaLaBarra;
begin
  Assert.AreEqual('C:\', TRutas.Normalizar('C:\'));
end;

procedure TTestsRutas.EsDentroDeRespetaElSeparador;
begin
  Assert.IsTrue(TRutas.EsDentroDe('C:\a\b\c\x.pas', 'C:\a\b'));
  Assert.IsTrue(TRutas.EsDentroDe('C:\a\b', 'C:\a\b'));
  Assert.IsFalse(TRutas.EsDentroDe('C:\a\bb\x.pas', 'C:\a\b'));
end;

procedure TTestsRutas.ComparacionNoDistingueMayusculas;
begin
  Assert.IsTrue(TRutas.EsDentroDe('C:\A\B\X.pas', 'c:\a\b'));
end;

procedure TTestsRutas.DetectaRaicesSolapadas;
begin
  Assert.IsTrue(TRutas.Solapan('C:\proyectos\tienda', 'C:\proyectos\tienda\src'));
  Assert.IsTrue(TRutas.Solapan('C:\proyectos\tienda\src', 'C:\proyectos\tienda'));
  Assert.IsFalse(TRutas.Solapan('C:\proyectos\tienda', 'C:\proyectos\otro'));
end;

{ TTestsMoverUnidad }

procedure TTestsMoverUnidad.RutaRelativaEntreCarpetas;
begin
  Assert.AreEqual('..\src\Unit.pas', TMoverUnidad.RutaRelativa('E:\p\proy', 'E:\p\src\Unit.pas'));
  Assert.AreEqual('..\Unit.pas', TMoverUnidad.RutaRelativa('E:\p\proy\sub', 'E:\p\proy\Unit.pas'));
  Assert.AreEqual('a\b.pas', TMoverUnidad.RutaRelativa('E:\p', 'E:\p\a\b.pas'));
end;

procedure TTestsMoverUnidad.ReemplazoRespetaBytesYMayusculas;
var
  LVeces: Integer;
  LResultado: TBytes;
begin
  LResultado := TMoverUnidad.ReemplazarBytes(TEncoding.ANSI.GetBytes('Usa src\Unit.pas y SRC\unit.pas.'),
    'src\unit.pas', 'lib\unit.pas', LVeces);
  Assert.AreEqual(2, LVeces);
  Assert.AreEqual('Usa lib\unit.pas y lib\unit.pas.', TEncoding.ANSI.GetString(LResultado));
  LResultado := TMoverUnidad.ReemplazarBytes(TEncoding.ANSI.GetBytes('nada que cambiar'), 'src\unit.pas',
    'lib\unit.pas', LVeces);
  Assert.AreEqual(0, LVeces);
  Assert.AreEqual('nada que cambiar', TEncoding.ANSI.GetString(LResultado));
end;

procedure TTestsMoverUnidad.EjecutarMueveYActualizaProyecto;
var
  LRaiz, LOrigenDir, LDestinoDir, LProyecto, LMotivo: string;
  LPlan: TPlanMovimiento;
begin
  LRaiz := TPath.Combine(TPath.GetTempPath, 'mover-' + TPath.GetGUIDFileName);
  LOrigenDir := TPath.Combine(LRaiz, 'src\A');
  LDestinoDir := TPath.Combine(LRaiz, 'src\B');
  ForceDirectories(LOrigenDir);
  ForceDirectories(LDestinoDir);
  LProyecto := TPath.Combine(LRaiz, 'App.dpr');
  TFile.WriteAllText(TPath.Combine(LOrigenDir, 'Unidad.pas'), 'unit Unidad;', TEncoding.ANSI);
  TFile.WriteAllText(LProyecto, 'program App; uses Unidad in ''src\A\Unidad.pas''; begin end.', TEncoding.ANSI);
  LPlan.Origen := TPath.Combine(LOrigenDir, 'Unidad.pas');
  LPlan.Destino := TPath.Combine(LDestinoDir, 'Unidad.pas');
  LPlan.Proyectos := TArray<string>.Create(LProyecto);
  try
    Assert.IsTrue(TMoverUnidad.Ejecutar(LPlan, LMotivo), LMotivo);
    Assert.IsTrue(TFile.Exists(LPlan.Destino));
    Assert.IsFalse(TFile.Exists(LPlan.Origen));
    Assert.AreEqual('program App; uses Unidad in ''src\B\Unidad.pas''; begin end.',
      TFile.ReadAllText(LProyecto, TEncoding.ANSI));
  finally
    TDirectory.Delete(LRaiz, True);
  end;
end;

{ TTestsExclusiones }

procedure TTestsExclusiones.CarpetaDesdeLaRaizNoAfectaAOtrasDelMismoNombre;
const
  Raiz = 'E:\proyecto';
begin
  // \datos solo aparta la carpeta datos de la raiz; src\Datos sigue indexandose.
  Assert.IsTrue(TExclusiones.EsExcluidaCarpeta(Raiz + '\datos', Raiz, ['\datos']));
  Assert.IsFalse(TExclusiones.EsExcluidaCarpeta(Raiz + '\src\Datos', Raiz, ['\datos']));
  // Sin barra, el patron sigue valiendo en cualquier nivel, como antes.
  Assert.IsTrue(TExclusiones.EsExcluidaCarpeta(Raiz + '\src\Datos', Raiz, ['datos']));
  Assert.IsFalse(TExclusiones.EsExcluidaCarpeta(Raiz + '\src\Nucleo', Raiz, ['\datos']));
end;

procedure TTestsExclusiones.NombreExactoYComodines;
begin
  Assert.IsTrue(TExclusiones.Coincide('__history', '__history'));
  Assert.IsTrue(TExclusiones.Coincide('Win32', 'win*'));
  Assert.IsTrue(TExclusiones.Coincide('node_modules', 'node_*'));
  Assert.IsTrue(TExclusiones.Coincide('uCliente.pas', 'u?liente.pas'));
  Assert.IsTrue(TExclusiones.Coincide('.git', '.git'));
  Assert.IsFalse(TExclusiones.Coincide('uCliente.pas', '*.bak'));
  Assert.IsFalse(TExclusiones.Coincide('Win64', 'Win32'));
end;

procedure TTestsExclusiones.ListaDeExclusionesDeLaConfiguracion;
begin
  Assert.IsTrue(TExclusiones.EsExcluido('Win64', ['__history', 'Win*']));
  Assert.IsFalse(TExclusiones.EsExcluido('src', ['__history', 'Win*']));
end;

procedure TTestsExclusiones.ListasSeSeparanIgnorandoVacios;
var
  LLista: TArray<string>;
begin
  LLista := TListas.Partir('bin, obj ,,lib');
  Assert.AreEqual(3, Integer(Length(LLista)));
  Assert.AreEqual('obj', LLista[1]);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsCodificacion);
  TDUnitX.RegisterTestFixture(TTestsMoverUnidad);
  TDUnitX.RegisterTestFixture(TTestsSubpalabras);
  TDUnitX.RegisterTestFixture(TTestsRutas);
  TDUnitX.RegisterTestFixture(TTestsExclusiones);

end.
