// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Publicar;

// Publicar un repositorio limpio: nombres válidos, partes, exclusiones, selección de archivos, creación del repositorio y
// revisión de secretos. Todo en carpetas temporales: nunca escribe en el destino real.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsPublicar = class
  strict private
    FOrigen: string;
    FDestino: string;
    procedure Escribir(const ARelativa, AContenido: string);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure NombreValidoSoloLetrasNumerosGuionYBajo;
    [Test] procedure CadaRutaPerteneceASuParte;
    [Test] procedure LasExclusionesSeRespetan;
    [Test] procedure LaSeleccionSoloCopiaLasPartesElegidas;
    [Test] procedure CrearDejaElRepositorioYElScript;
    [Test] procedure LaRevistaNoSePublicaNiSeEnlaza;
    [Test] procedure LasDescargasDelLeemeVanALaEntregaDeGitHub;
    [Test] procedure CrearNoSobrescribeUnDestinoExistente;
    [Test] procedure LaRevisionEncuentraUnaClaveSinMostrarla;
    [Test] procedure LaRevisionNoFallaConTildesNiUnaLineaRara;
    [Test] procedure LaLineaSospechosaNoDevuelveElValor;
    [Test] procedure LasClavesEnEspanolTambienSeDetectan;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Publicar,
  MiGuguel.Nucleo.Secretos;

procedure TTestsPublicar.Preparar;
begin
  FOrigen := TPath.Combine(TPath.GetTempPath, 'miguguel-pub-origen-' + TGUID.NewGuid.ToString);
  FDestino := TPath.Combine(TPath.GetTempPath, 'miguguel-pub-destino-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FOrigen);
  TDirectory.CreateDirectory(FDestino);
  TPublicarRepo.FijarCarpeta(FDestino);
  Escribir('src\a.pas', 'unit a; interface implementation end.');
  Escribir('tests\t.pas', 'unit t; interface implementation end.');
  Escribir('datos\x.db', 'datos del usuario');
  Escribir('MiGuguel.ini', 'configuracion personal');
  Escribir('README.md', '# MiGuguel');
  Escribir('docs\videos\v.mp4', 'video');
  Escribir('vendor\MakerAi-13\m.pas', 'unit m; interface implementation end.');
end;

procedure TTestsPublicar.Limpiar;
begin
  TPublicarRepo.FijarCarpeta('E:\proyectos-publicados');
  if TDirectory.Exists(FOrigen) then
    TDirectory.Delete(FOrigen, True);
  if TDirectory.Exists(FDestino) then
    TDirectory.Delete(FDestino, True);
end;

procedure TTestsPublicar.Escribir(const ARelativa, AContenido: string);
var
  LRuta: string;
begin
  LRuta := TPath.Combine(FOrigen, ARelativa);
  TDirectory.CreateDirectory(ExtractFilePath(LRuta));
  TFile.WriteAllText(LRuta, AContenido, TEncoding.UTF8);
end;

procedure TTestsPublicar.NombreValidoSoloLetrasNumerosGuionYBajo;
begin
  Assert.IsTrue(TPublicarRepo.NombreValido('publico_1-x'));
  Assert.IsFalse(TPublicarRepo.NombreValido('1publico'), 'no empieza por número');
  Assert.IsFalse(TPublicarRepo.NombreValido('con espacio'));
  Assert.IsFalse(TPublicarRepo.NombreValido(''));
  Assert.IsFalse(TPublicarRepo.NombreValido('..\fuera'));
end;

procedure TTestsPublicar.CadaRutaPerteneceASuParte;
begin
  Assert.AreEqual('nucleo', TPublicarRepo.ParteDeRuta('src\Nucleo\X.pas'));
  Assert.AreEqual('pruebas', TPublicarRepo.ParteDeRuta('tests\t.pas'));
  Assert.AreEqual('nucleo', TPublicarRepo.ParteDeRuta('idioma\en.json'));
  Assert.AreEqual('nucleo', TPublicarRepo.ParteDeRuta('ide\MiGuguelIDE.dpk'));
  Assert.AreEqual('nucleo', TPublicarRepo.ParteDeRuta('consola\mg.dpr'));
  Assert.AreEqual('nucleo', TPublicarRepo.ParteDeRuta('MiGuguel.ini.ejemplo'));
  Assert.AreEqual('documentacion', TPublicarRepo.ParteDeRuta('README.en.md'));
  Assert.AreEqual('documentacion', TPublicarRepo.ParteDeRuta('imagen\portada.png'));
  Assert.AreEqual('documentacion', TPublicarRepo.ParteDeRuta('README.md'));
  Assert.AreEqual('nucleo', TPublicarRepo.ParteDeRuta('LICENSE'), 'la licencia va siempre');
  Assert.AreEqual('nucleo', TPublicarRepo.ParteDeRuta('LICENCIAS-TERCEROS.md'), 'y la de lo ajeno');
  Assert.AreEqual('', TPublicarRepo.ParteDeRuta('datos\x.db'), 'los datos no son de ninguna parte');
end;

procedure TTestsPublicar.LasExclusionesSeRespetan;
begin
  Assert.IsTrue(TPublicarRepo.EsExcluida('MiGuguel.ini', False), 'la configuración personal');
  Assert.IsTrue(TPublicarRepo.EsExcluida('datos', True), 'la carpeta de datos');
  Assert.IsTrue(TPublicarRepo.EsExcluida('vendor', True), 'MakerAI');
  Assert.IsTrue(TPublicarRepo.EsExcluida('src\MiGuguel.dcu', False), 'compilado');
  Assert.IsTrue(TPublicarRepo.EsExcluida('docs\videos', True), 'vídeos');
  Assert.IsTrue(TPublicarRepo.EsExcluida('src\Nucleo\__history', True), 'las copias del IDE, en cualquier carpeta');
  Assert.IsTrue(TPublicarRepo.EsExcluida('ide\salida', True), 'la extensión compilada');
  Assert.IsTrue(TPublicarRepo.EsExcluida('evaluacion\resultados', True), 'los resultados de las evaluaciones');
  Assert.IsTrue(TPublicarRepo.EsExcluida('docs\hallazgos.csv', False), 'los hallazgos');
  Assert.IsTrue(TPublicarRepo.EsExcluida('puente\X.dproj.local', False), 'lo que el IDE guarda de cada equipo');
  Assert.IsFalse(TPublicarRepo.EsExcluida('evaluacion\catalogo.json', False));
  Assert.IsFalse(TPublicarRepo.EsExcluida('src\a.pas', False));
end;

procedure TTestsPublicar.LaSeleccionSoloCopiaLasPartesElegidas;
var
  LExcluidos: Integer;
  LArchivos: TArray<TArchivoRepo>;
  LRelativas: string;
  LArchivo: TArchivoRepo;
begin
  // Solo pruebas: el núcleo entra solo, la documentación no.
  LArchivos := TPublicarRepo.Planificar(FOrigen, ['pruebas'], LExcluidos);
  LRelativas := '';
  for LArchivo in LArchivos do
    LRelativas := LRelativas + LArchivo.Relativa + ';';
  Assert.AreEqual(2, Integer(Length(LArchivos)), LRelativas);
  Assert.IsTrue(Pos('src\a.pas;', LRelativas) > 0, 'el núcleo entra siempre');
  Assert.IsTrue(Pos('tests\t.pas;', LRelativas) > 0);
  Assert.IsTrue(Pos('README.md;', LRelativas) = 0, 'la documentación no se eligió');
  Assert.IsTrue(Pos('MiGuguel.ini;', LRelativas) = 0, 'la configuración personal nunca');
  Assert.IsTrue(Pos('datos', LRelativas) = 0, 'los datos nunca');
  Assert.IsTrue(LExcluidos > 0, 'lo que queda fuera se cuenta');
end;

procedure TTestsPublicar.CrearDejaElRepositorioYElScript;
var
  LInforme: TInformePublicacion;
  LError: string;
begin
  Assert.IsTrue(TPublicarRepo.Crear(FOrigen, 'publico_x', ['pruebas'], LInforme, LError), LError);
  Assert.AreEqual(2, LInforme.Archivos);
  Assert.IsTrue(TFile.Exists(TPath.Combine(FDestino, 'publico_x\src\a.pas')), 'copia el núcleo');
  Assert.IsTrue(TFile.Exists(TPath.Combine(FDestino, 'publico_x\tests\t.pas')), 'copia las pruebas');
  Assert.IsFalse(TFile.Exists(TPath.Combine(FDestino, 'publico_x\MiGuguel.ini')), 'no copia la configuración');
  Assert.IsTrue(TFile.Exists(TPath.Combine(FDestino, 'publico_x\iniciar-repo.cmd')), 'script para crear el repositorio git');
  Assert.IsTrue(TFile.Exists(TPath.Combine(FDestino, 'publico_x\PUBLICADO.md')), 'nota de qué se publicó');
end;

procedure TTestsPublicar.LaRevistaNoSePublicaNiSeEnlaza;
var
  LInforme: TInformePublicacion;
  LError, LTexto: string;
  LBytes: TBytes;
begin
  Escribir('docs\revista\Lupa-numero-0.pdf', 'revista');
  Escribir('docs\MANUAL.md', '# Manual');
  Escribir('README.md', '# Título' + #13#10 + '| [Lupa 0](docs/revista/Lupa-numero-0.pdf) | La revista |' + #13#10 +
    '| [Manual](docs/MANUAL.md) | Guía |' + #13#10);
  Assert.IsTrue(TPublicarRepo.Crear(FOrigen, 'publico_r', ['documentacion'], LInforme, LError), LError);
  Assert.IsFalse(TDirectory.Exists(TPath.Combine(FDestino, 'publico_r\docs\revista')), 'la revista no se copia');
  Assert.IsTrue(TFile.Exists(TPath.Combine(FDestino, 'publico_r\docs\MANUAL.md')), 'el resto de docs, sí');
  LTexto := TFile.ReadAllText(TPath.Combine(FDestino, 'publico_r\README.md'), TEncoding.UTF8);
  Assert.AreEqual('# Título' + #13#10 + '| [Manual](docs/MANUAL.md) | Guía |' + #13#10, LTexto);
  LBytes := TFile.ReadAllBytes(TPath.Combine(FDestino, 'publico_r\README.md'));
  Assert.AreEqual($EF, Integer(LBytes[0]), 'conserva el BOM');
  Assert.IsTrue(Pos('docs/revista/', TFile.ReadAllText(TPath.Combine(FOrigen, 'README.md'), TEncoding.UTF8)) > 0,
    'el original no se toca');
end;

procedure TTestsPublicar.LasDescargasDelLeemeVanALaEntregaDeGitHub;
var
  LInforme: TInformePublicacion;
  LError: string;
begin
  Escribir('README.md', '[a](salida-instalador/MiGuguel-instalador-1.3.0.exe) y [b](salida-instalador/MiGuguel-1.3.0.sha256.txt)');
  Assert.IsTrue(TPublicarRepo.Crear(FOrigen, 'publico_d', ['documentacion'], LInforme, LError), LError);
  Assert.AreEqual('[a](../../releases/download/v1.3.0/MiGuguel-instalador-1.3.0.exe) y ' +
    '[b](../../releases/download/v1.3.0/MiGuguel-1.3.0.sha256.txt)',
    TFile.ReadAllText(TPath.Combine(FDestino, 'publico_d\README.md'), TEncoding.UTF8));
end;

procedure TTestsPublicar.CrearNoSobrescribeUnDestinoExistente;
var
  LInforme: TInformePublicacion;
  LError: string;
begin
  Assert.IsTrue(TPublicarRepo.Crear(FOrigen, 'publico_y', ['pruebas'], LInforme, LError), LError);
  Assert.IsFalse(TPublicarRepo.Crear(FOrigen, 'publico_y', ['pruebas'], LInforme, LError));
  Assert.IsTrue(Pos('Ya existe', LError) > 0, LError);
end;

procedure TTestsPublicar.LaRevisionEncuentraUnaClaveSinMostrarla;
var
  LInforme: TInformePublicacion;
  LError: string;
begin
  // Una clave falsa con el formato de las claves de API: la revisión debe avisar de la línea, no del valor.
  Escribir('src\k.pas', 'const' + sLineBreak + '  K = ''sk-abcdefghijklmnopqrstuvwxyz123456'';');
  Assert.IsTrue(TPublicarRepo.Crear(FOrigen, 'publico_z', ['pruebas'], LInforme, LError), LError);
  Assert.IsTrue(Length(LInforme.Sospechosos) >= 1, 'debe encontrar la clave');
  Assert.IsTrue(Pos('k.pas:2', LInforme.Sospechosos[0]) > 0, LInforme.Sospechosos[0]);
  Assert.IsTrue(Pos('sk-abcdef', LInforme.Sospechosos[0]) = 0, 'el valor no se muestra');
end;

procedure TTestsPublicar.LaRevisionNoFallaConTildesNiUnaLineaRara;
var
  LInforme: TInformePublicacion;
  LError: string;
begin
  // Texto con tildes, comillas tipográficas y una clave: la publicación debe completarse y encontrar la clave.
  Escribir('src\tildes.pas', '// Configuración del año «2026» — ñandú…' + sLineBreak + 'const K = ''sk-abcdefghijklmnopqrstuvwxyz123456'';');
  Assert.IsTrue(TPublicarRepo.Crear(FOrigen, 'publico_tildes', ['pruebas'], LInforme, LError), LError);
  Assert.IsTrue(Length(LInforme.Sospechosos) >= 1, 'debe encontrar la clave pese a las tildes');
end;
procedure TTestsPublicar.LaLineaSospechosaNoDevuelveElValor;
var
  LTipo: string;
begin
  // El tipo describe el hallazgo; nunca lleva el valor de la clave.
  Assert.IsTrue(TSecretos.Linea('const K = ''sk-abcdefghijklmnopqrstuvwxyz123456'';', LTipo), 'una clave sk- se detecta');
  Assert.IsTrue(Pos('sk-', LTipo) > 0, LTipo);
  Assert.IsTrue(Pos('abcdef', LTipo) = 0, 'el valor no se muestra');
  Assert.IsFalse(TSecretos.Linea('const Nombre = ''hola'';', LTipo), 'una línea normal no se marca');
  Assert.AreEqual('', LTipo);
end;

procedure TTestsPublicar.LasClavesEnEspanolTambienSeDetectan;
var
  LTipo: string;
begin
  Assert.IsTrue(TSecretos.Linea('  Contrasena = ''inventada-Xk29dLq7'';', LTipo), 'sin eñe');
  Assert.IsTrue(TSecretos.Linea('contraseña=inventada-Xk29dLq7', LTipo), 'con eñe');
  Assert.IsTrue(TSecretos.Linea('CLAVE_API: "inventada-Xk29dLq7"', LTipo), 'clave de API');
  Assert.IsTrue(TSecretos.Linea('  Password := ''inventada-Xk29dLq7'';', LTipo), 'una asignación de Delphi');
  Assert.IsFalse(TSecretos.Linea('  Token := GenerarTokenNuevo;', LTipo), 'otra variable no es una clave');
  Assert.IsFalse(TSecretos.Linea('  Clave = ''pastreetrabajos'';', LTipo), 'la clave de un ajuste no es un secreto');
  Assert.IsFalse(TSecretos.Linea('  Contrasena: string;', LTipo), 'una declaración no es un secreto');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsPublicar);

end.
