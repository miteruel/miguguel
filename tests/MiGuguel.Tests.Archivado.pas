// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Archivado;

interface

uses
  DUnitX.TestFramework,
  MiGuguel.Tests.BaseIndice;

type
  /// <summary>Archivar archivos sin uso: destino dentro de _Archivados, sin sobrescribir y sin salir de la raíz.</summary>
  [TestFixture]
  TTestsArchivado = class
  public
    [Test] procedure DestinoConservaLaRutaRelativa;
    [Test] procedure DestinoFueraDeLaRaizEsVacio;
    [Test] procedure MoverNoSobrescribeUnArchivoExistente;
    [Test] procedure CarpetaArchivadaSeIgnoraAlIndexar;
    [Test] procedure MoverValeConRutasDeMasDe260Caracteres;
    [Test] procedure LaRutaExtendidaSoloCambiaLasLargas;
  end;

  /// <summary>Indexar y leer archivos con rutas de más de MAX_PATH: antes su carpeta no se enumeraba y se perdían sin aviso.</summary>
  [TestFixture]
  TTestsIndiceRutasLargas = class(TBaseIndice)
  strict private
    FProfunda: string;
    FTrabajo: Integer;
  protected
    procedure Montar; override;
    procedure AntesDeLimpiar; override;
  public
    [Test] procedure SeIndexaYSeLeeUnArchivoConRutaLarga;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.SysUtils,
  Winapi.Windows,
  MiGuguel.Busqueda.Lectura,
  MiGuguel.Datos.Conexion,
  MiGuguel.Indexador.Exclusiones,
  MiGuguel.Nucleo.Archivado,
  MiGuguel.Nucleo.RutaLarga;

/// <summary>Borra AArchivo y las carpetas vacías desde la suya hasta AHasta (sin incluirla), con rutas extendidas.</summary>
procedure BorrarHasta(const AArchivo, AHasta: string);
var
  LCarpeta: string;
begin
  Winapi.Windows.DeleteFile(PChar(TRutaLarga.Extendida(AArchivo)));
  LCarpeta := ExtractFileDir(AArchivo);
  while (Length(LCarpeta) > Length(AHasta)) do
  begin
    RemoveDirectory(PChar(TRutaLarga.Extendida(LCarpeta)));
    LCarpeta := ExtractFileDir(LCarpeta);
  end;
end;

procedure TTestsArchivado.DestinoConservaLaRutaRelativa;
begin
  Assert.AreEqual('C:\proy\_Archivados\src\a.pas', TArchivado.Destino('C:\proy', 'C:\proy\src\a.pas'));
  Assert.AreEqual('C:\proy\_Archivados\src\a.pas', TArchivado.Destino('C:\proy\', 'C:\proy\src\a.pas'));
end;

procedure TTestsArchivado.DestinoFueraDeLaRaizEsVacio;
begin
  Assert.AreEqual('', TArchivado.Destino('C:\proy', 'C:\otro\a.pas'));
  // Un prefijo parecido no cuenta: proyecto no es la raíz de proy.
  Assert.AreEqual('', TArchivado.Destino('C:\proy', 'C:\proyecto\a.pas'));
end;

procedure TTestsArchivado.MoverNoSobrescribeUnArchivoExistente;
var
  LTemporal, LOrigen, LDestino: string;
  LError: string;
begin
  LTemporal := TPath.Combine(TPath.GetTempPath, 'MiGuguelArchivado_' + IntToStr(Random(MaxInt)));
  try
    TDirectory.CreateDirectory(TPath.Combine(LTemporal, 'src'));
    LOrigen := TPath.Combine(LTemporal, 'src\a.pas');
    LDestino := TPath.Combine(LTemporal, '_Archivados\src\a.pas');
    TFile.WriteAllText(LOrigen, 'nuevo');
    TDirectory.CreateDirectory(TPath.Combine(LTemporal, '_Archivados\src'));
    TFile.WriteAllText(LDestino, 'ya estaba');

    Assert.IsFalse(TArchivado.Mover(LOrigen, LDestino, LError), 'no debe sobrescribir');
    Assert.IsTrue(TFile.Exists(LOrigen), 'el original sigue en su sitio');
    Assert.AreEqual('ya estaba', TFile.ReadAllText(LDestino));

    Assert.IsTrue(TArchivado.Mover(LOrigen, LDestino + '.nuevo', LError));
    Assert.AreEqual('', LError);
    Assert.IsFalse(TFile.Exists(LOrigen), 'el original ya no está');
  finally
    if TDirectory.Exists(LTemporal) then
      TDirectory.Delete(LTemporal, True);
  end;
end;

procedure TTestsArchivado.MoverValeConRutasDeMasDe260Caracteres;
var
  LTemporal, LCarpeta, LOrigen, LDestino, LError: string;
  LFlujo: TFileStream;
  LBytes: TBytes;
  I: Integer;
begin
  // Un proyecto con carpetas profundas: al archivar, «_Archivados\» lo pasaba de MAX_PATH y Mover fallaba.
  LTemporal := TPath.Combine(TPath.GetTempPath, 'MiGuguelLargo_' + IntToStr(Random(MaxInt)));
  LCarpeta := TPath.Combine(LTemporal, 'src');
  for I := 1 to 6 do
    LCarpeta := LCarpeta + '\carpeta-con-un-nombre-bastante-largo-' + IntToStr(I);
  LOrigen := LCarpeta + '\UnidadConNombreLargo.pas';
  LDestino := TArchivado.Destino(LTemporal, LOrigen);
  Assert.IsTrue(Length(LDestino) > MAX_PATH, 'la prueba necesita una ruta de más de 260: ' + IntToStr(Length(LDestino)));
  try
    TRutaLarga.CrearCarpetas(LCarpeta);
    LFlujo := TFileStream.Create(TRutaLarga.Extendida(LOrigen), fmCreate);
    try
      LBytes := TEncoding.UTF8.GetBytes('unit X; end.');
      LFlujo.WriteBuffer(LBytes, Length(LBytes));
    finally
      LFlujo.Free;
    end;
    Assert.IsTrue(TRutaLarga.ExisteArchivo(LOrigen));
    Assert.IsTrue(TArchivado.Mover(LOrigen, LDestino, LError), LError);
    Assert.IsTrue(TRutaLarga.ExisteArchivo(LDestino), 'archivado');
    Assert.IsFalse(TRutaLarga.Existe(LOrigen), 'ya no está en su sitio');
    // Y de vuelta, como al desarchivar.
    Assert.IsTrue(TArchivado.Mover(LDestino, LOrigen, LError), LError);
    Assert.IsTrue(TRutaLarga.ExisteArchivo(LOrigen), 'desarchivado');
  finally
    BorrarHasta(LOrigen, LTemporal);
    BorrarHasta(LDestino, LTemporal);
    RemoveDirectory(PChar(LTemporal));
  end;
end;

procedure TTestsArchivado.LaRutaExtendidaSoloCambiaLasLargas;
var
  LLarga: string;
begin
  Assert.AreEqual('C:\proy\a.pas', TRutaLarga.Extendida('C:\proy\a.pas'), 'una corta, tal cual');
  LLarga := 'C:\' + StringOfChar('a', 250) + '\b.pas';
  Assert.AreEqual('\\?\' + LLarga, TRutaLarga.Extendida(LLarga));
  Assert.AreEqual('\\?\' + LLarga, TRutaLarga.Extendida('\\?\' + LLarga), 'no se añade dos veces');
  Assert.AreEqual('\\?\UNC\servidor\' + StringOfChar('r', 250) + '\b.pas',
    TRutaLarga.Extendida('\\servidor\' + StringOfChar('r', 250) + '\b.pas'), 'de red');
  Assert.AreEqual('\\?\' + LLarga, TRutaLarga.Extendida('C:/' + StringOfChar('a', 250) + '/b.pas'), 'con barras normales');
end;

procedure TTestsArchivado.CarpetaArchivadaSeIgnoraAlIndexar;
begin
  Assert.IsTrue(TExclusiones.EsExcluido('_Archivados', []));
  Assert.IsTrue(TExclusiones.EsExcluido('_archivados', []), 'sin distinguir mayúsculas');
  Assert.IsFalse(TExclusiones.EsExcluido('src', []));
end;

{ TTestsIndiceRutasLargas }

procedure TTestsIndiceRutasLargas.Montar;
var
  LCarpeta: string;
  LFlujo: TFileStream;
  LBytes: TBytes;
  I: Integer;
begin
  LCarpeta := TPath.Combine(Raiz, 'p');
  for I := 1 to 6 do
    LCarpeta := LCarpeta + '\carpeta-con-un-nombre-bastante-largo-' + IntToStr(I);
  FProfunda := LCarpeta + '\Profunda.pas';
  TRutaLarga.CrearCarpetas(LCarpeta);
  LFlujo := TFileStream.Create(TRutaLarga.Extendida(FProfunda), fmCreate);
  try
    LBytes := TEncoding.UTF8.GetBytes('unit Profunda;' + sLineBreak + 'interface' + sLineBreak + 'procedure Honda;' + sLineBreak +
      'implementation' + sLineBreak + 'procedure Honda;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + 'end.');
    LFlujo.WriteBuffer(LBytes, Length(LBytes));
  finally
    LFlujo.Free;
  end;
  Escribir(TPath.Combine(Raiz, 'p\Corta.pas'), 'unit Corta;' + sLineBreak + 'interface' + sLineBreak + 'implementation' +
    sLineBreak + 'end.');
  FTrabajo := CrearEIndexar('largo', TPath.Combine(Raiz, 'p'), ['pas']);
end;

procedure TTestsIndiceRutasLargas.AntesDeLimpiar;
begin
  // TDirectory.Delete no puede con la rama larga: se borra antes, con rutas extendidas.
  BorrarHasta(FProfunda, TPath.Combine(Raiz, 'p'));
end;

procedure TTestsIndiceRutasLargas.SeIndexaYSeLeeUnArchivoConRutaLarga;
var
  LTotal: Integer;
  LTexto: string;
begin
  Assert.IsTrue(Length(FProfunda) > 260, IntToStr(Length(FProfunda)));
  Assert.AreEqual(2, Integer(TFabricaConexiones.Conexion.ExecSQLScalar(
    'SELECT COUNT(*) FROM archivos WHERE trabajo_id = ?', [FTrabajo])), 'la profunda y la corta');
  Assert.AreEqual(1, Integer(TFabricaConexiones.Conexion.ExecSQLScalar(
    'SELECT COUNT(*) FROM simbolos s JOIN archivos a ON a.id = s.archivo_id WHERE a.ruta_minusculas = ? AND ' +
    's.nombre_minusculas = ''honda'' AND s.linea_fin > s.linea_inicio', [LowerCase(FProfunda)])), 'analizada');
  LTexto := TLectura.LeerRango(FProfunda, 1, 3, LTotal);
  Assert.AreEqual(8, LTotal);
  Assert.IsTrue(Pos('1: unit Profunda;', LTexto) > 0, LTexto);
  Assert.AreEqual(Int64(Length(TRutaLarga.LeerBytes(FProfunda))), TRutaLarga.Tamano(FProfunda));
  Assert.IsTrue(Abs(TRutaLarga.FechaModificacion(FProfunda) - Now) < 1, 'fecha local de hoy');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsArchivado);
  TDUnitX.RegisterTestFixture(TTestsIndiceRutasLargas);

end.
