// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Lectura;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsLectura = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    FTrabajo: Integer;
    procedure Escribir(const ARuta, AContenido: string);
    procedure IndexarFuentes;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure RutaRelativaRechazaSalidasDeCarpeta;
    [Test] procedure ResuelveSoloArchivosIndexados;
    [Test] procedure LeeRangoNumerado;
    [Test] procedure LeeRangoLimitadoAMaxLineas;
    [Test] procedure RutinaSinClaseEncuentraElMetodo;
    [Test] procedure FichaDiceQuienUsaLaUnidad;
    [Test] procedure ResuelveUnidadPorSuNombre;
    [Test] procedure LeeLaInterfazSinCuerpos;
    [Test] procedure LaInterfazLargaSePagina;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Lectura,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;

  FuenteModelo =
    'unit modelo;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
    '  TModelo = class' + sLineBreak +
    '    procedure Guardar;' + sLineBreak +
    '  end;' + sLineBreak + 'implementation' + sLineBreak +
    'procedure TModelo.Guardar;' + sLineBreak + 'begin' + sLineBreak +
    '  // Guarda el modelo.' + sLineBreak + 'end;' + sLineBreak +
    'end.';

  FuenteUso =
    'unit uso;' + sLineBreak + 'interface' + sLineBreak + 'uses modelo;' + sLineBreak +
    'implementation' + sLineBreak +
    'procedure Usar(M: TModelo);' + sLineBreak + 'begin' + sLineBreak +
    '  M.Guardar;' + sLineBreak + 'end;' + sLineBreak +
    'end.';

function ContarLineas(const ATexto: string): Integer;
var
  LChar: Char;
begin
  Result := 0;
  for LChar in ATexto do
    if LChar = #10 then
      Inc(Result);
end;

procedure TTestsLectura.Escribir(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
end;

procedure TTestsLectura.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-lectura-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
  Escribir(TPath.Combine(FRaiz, 'modelo.pas'), FuenteModelo);
  Escribir(TPath.Combine(FRaiz, 'uso.pas'), FuenteUso);
  IndexarFuentes;
end;

procedure TTestsLectura.IndexarFuentes;
var
  LMotor: TMotorIndexador;
  LTrabajo: TTrabajo;
  LLineas: TStringBuilder;
  I: Integer;
begin
  LLineas := TStringBuilder.Create;
  try
    for I := 1 to 500 do
      LLineas.Append('// línea ').Append(IntToStr(I)).Append(sLineBreak);
    TFile.WriteAllText(TPath.Combine(FRaiz, 'grande.pas'), 'unit grande;' + sLineBreak + 'interface' + sLineBreak +
      'implementation' + sLineBreak + LLineas.ToString + 'end.', TEncoding.UTF8);
  finally
    LLineas.Free;
  end;
  FTrabajo := TRepositorioTrabajos.Crear(FConexion, 'lectura', FRaiz, ['pas'], [], MegaByte);
  LTrabajo := TRepositorioTrabajos.Obtener(FConexion, FTrabajo);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(LTrabajo);
  finally
    LMotor.Free;
  end;
end;

procedure TTestsLectura.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsLectura.RutaRelativaRechazaSalidasDeCarpeta;
begin
  Assert.IsFalse(TLectura.RelativaSegura('..\fuera.pas'));
  Assert.IsFalse(TLectura.RelativaSegura('src\..\..\fuera.pas'));
  Assert.IsFalse(TLectura.RelativaSegura('C:\windows\win.ini'));
  Assert.IsFalse(TLectura.RelativaSegura('\raiz\archivo.pas'));
  Assert.IsFalse(TLectura.RelativaSegura('a"b.pas'));
  Assert.IsFalse(TLectura.RelativaSegura(''));
  Assert.IsTrue(TLectura.RelativaSegura('src\Web\MiGuguel.Web.Mcp.pas'));
end;

procedure TTestsLectura.ResuelveSoloArchivosIndexados;
var
  LArchivo: TArchivoIndexado;
begin
  Assert.IsTrue(TLectura.ResolverArchivo(FTrabajo, 'modelo.pas', LArchivo));
  Assert.IsTrue(LArchivo.Ruta.EndsWith('modelo.pas', True));
  Assert.IsFalse(TLectura.ResolverArchivo(FTrabajo, '..\fuera.pas', LArchivo), 'no sale de la raíz');
  Assert.IsFalse(TLectura.ResolverArchivo(FTrabajo, 'noexiste.pas', LArchivo), 'solo lo indexado');
end;

procedure TTestsLectura.LeeRangoNumerado;
var
  LArchivo: TArchivoIndexado;
  LTotal: Integer;
  LTexto: string;
begin
  Assert.IsTrue(TLectura.ResolverArchivo(FTrabajo, 'modelo.pas', LArchivo));
  LTexto := TLectura.LeerRango(LArchivo.Ruta, 1, 2, LTotal);
  Assert.IsTrue(LTexto.StartsWith('1: unit modelo;'), 'empieza con el número de línea');
  Assert.IsTrue(LTotal >= 2);
end;

procedure TTestsLectura.LeeRangoLimitadoAMaxLineas;
var
  LArchivo: TArchivoIndexado;
  LTotal: Integer;
  LTexto: string;
begin
  Assert.IsTrue(TLectura.ResolverArchivo(FTrabajo, 'grande.pas', LArchivo));
  LTexto := TLectura.LeerRango(LArchivo.Ruta, 1, 100000, LTotal);
  Assert.IsTrue(LTotal > TLectura.MaxLineas, 'el archivo es más largo que el tope');
  Assert.IsTrue(ContarLineas(LTexto) <= TLectura.MaxLineas, 'no devuelve más de MaxLineas');
end;

procedure TTestsLectura.LeeLaInterfazSinCuerpos;
var
  LRuta, LTexto: string;
  LTotal, LImplementacion, LSiguiente: Integer;
begin
  LRuta := TPath.Combine(FCarpeta, 'api.pas');
  // «implementation» en un comentario o en una cadena no cuenta: solo la palabra reservada.
  Escribir(LRuta, 'unit api;' + sLineBreak + 'interface' + sLineBreak + '{ implementation en un comentario }' + sLineBreak +
    '// implementation tampoco' + sLineBreak + 'type' + sLineBreak + '  TApi = class' + sLineBreak +
    '    procedure Hacer;' + sLineBreak + '  end;' + sLineBreak + sLineBreak + 'implementation' + sLineBreak +
    'procedure TApi.Hacer;' + sLineBreak + 'begin' + sLineBreak + '  Writeln(''implementation'');' + sLineBreak +
    'end;' + sLineBreak + 'end.');
  LTexto := TLectura.LeerInterfaz(LRuta, 1, LTotal, LImplementacion, LSiguiente);
  Assert.AreEqual(10, LImplementacion);
  Assert.AreEqual(0, LSiguiente, 'cabe entera');
  Assert.IsTrue(LTexto.Contains('7:     procedure Hacer;'), 'numerada como en el archivo: ' + LTexto);
  Assert.IsFalse(LTexto.Contains('begin'), 'sin los cuerpos');
  Assert.IsFalse(LTexto.Contains('9: '), 'sin las líneas en blanco');
  Assert.AreEqual(8, ContarLineas(LTexto));
  Assert.AreEqual(0, TLectura.LineaImplementacion('program p;' + sLineBreak + 'begin' + sLineBreak + 'end.'),
    'un programa no tiene implementation');
end;

procedure TTestsLectura.LaInterfazLargaSePagina;
var
  LRuta, LTexto, LCuerpo: string;
  LTotal, LImplementacion, LSiguiente, I: Integer;
begin
  LCuerpo := 'unit larga;' + sLineBreak + 'interface' + sLineBreak + 'const' + sLineBreak;
  for I := 1 to TLectura.MaxLineas + 50 do
    LCuerpo := LCuerpo + '  C' + IntToStr(I) + ' = ' + IntToStr(I) + ';' + sLineBreak;
  LRuta := TPath.Combine(FCarpeta, 'larga.pas');
  Escribir(LRuta, LCuerpo + 'implementation' + sLineBreak + 'end.');
  LTexto := TLectura.LeerInterfaz(LRuta, 1, LTotal, LImplementacion, LSiguiente);
  Assert.AreEqual(TLectura.MaxLineas, ContarLineas(LTexto), 'tope de MaxLineas');
  Assert.AreEqual(TLectura.MaxLineas + 1, LSiguiente, 'sigue en la primera que no cupo');
  LTexto := TLectura.LeerInterfaz(LRuta, LSiguiente, LTotal, LImplementacion, LSiguiente);
  Assert.AreEqual(53, ContarLineas(LTexto), 'el resto: de la 401 a la 453');
  Assert.AreEqual(0, LSiguiente);
end;

procedure TTestsLectura.RutinaSinClaseEncuentraElMetodo;
var
  LRutinas: TArray<TRutinaRef>;
begin
  LRutinas := TLectura.Rutinas(FTrabajo, 'TModelo.Guardar');
  Assert.IsTrue(Length(LRutinas) >= 1, 'se busca por el nombre del método');
  Assert.AreEqual('Guardar', LRutinas[0].Nombre);
end;

procedure TTestsLectura.FichaDiceQuienUsaLaUnidad;
var
  LArchivo: TArchivoIndexado;
  LFicha: TFichaUnidad;
  LEsDeUso: Boolean;
  LRuta: string;
begin
  Assert.IsTrue(TLectura.ResolverArchivo(FTrabajo, 'modelo.pas', LArchivo));
  LFicha := TLectura.Ficha(FTrabajo, LArchivo);
  LEsDeUso := False;
  for LRuta in LFicha.UsadaPor do
    if LRuta.EndsWith('uso.pas', True) then
      LEsDeUso := True;
  Assert.IsTrue(LEsDeUso, 'uso.pas usa modelo');
  Assert.AreEqual('modelo', LFicha.Nombre);
  Assert.AreEqual(0, Integer(Length(LFicha.Pruebas)), 'no hay carpeta de tests');
end;

procedure TTestsLectura.ResuelveUnidadPorSuNombre;
var
  LArchivo: TArchivoIndexado;
begin
  Assert.IsTrue(TLectura.ResolverUnidad(FTrabajo, 'uso', LArchivo));
  Assert.IsTrue(LArchivo.Ruta.EndsWith('uso.pas', True));
  Assert.IsFalse(TLectura.ResolverUnidad(FTrabajo, 'inexistente', LArchivo));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsLectura);

end.
