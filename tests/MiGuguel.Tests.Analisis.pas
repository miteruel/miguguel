// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Analisis;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Busqueda.Analisis,
  MiGuguel.Parsers.Registro;

type
  /// <summary>
  /// Métricas de /analisis sobre una base real con dos raíces (alfa y beta) indexadas desde archivos conocidos:
  /// alfa\src\uCliente.pas, alfa\src\uUtil.pas, alfa\otra\uOtra.pas y beta\uGrande.pas.
  /// </summary>
  [TestFixture]
  TTestsAnalisis = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    procedure Escribir(const ARuta, AContenido: string);
    function Crear(const ANombre, ARuta: string): Integer;
    procedure Indexar(AId: Integer);
    function Ambito(const ARaiz, ACarpeta: string): TAmbitoAnalisis;
    function Tamano(const ARuta: string): Int64;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure RaicesOrdenadas;
    [Test] procedure ResumenDeTodasLasRaices;
    [Test] procedure ResumenFiltradoPorRaiz;
    [Test] procedure ResumenFiltradoPorCarpeta;
    [Test] procedure RaizInexistenteNoDevuelveFilas;
    [Test] procedure PorExtensionSumaArchivosYLineas;
    [Test] procedure RutinasMasLargasConNombreCompleto;
    [Test] procedure ArchivosMasGrandesOrdenadosPorTamano;
    [Test] procedure ClasesConMasMetodosSinContarDosVeces;
    [Test] procedure HistogramaCuentaCadaRango;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;

  ContenidoCliente =
    'unit uCliente;' + sLineBreak +
    'interface' + sLineBreak +
    'type' + sLineBreak +
    '  TCliente = class' + sLineBreak +
    '  private' + sLineBreak +
    '    FNombre: string;' + sLineBreak +
    '  public' + sLineBreak +
    '    constructor Create;' + sLineBreak +
    '    procedure Guardar;' + sLineBreak +
    '    function Nombre: string;' + sLineBreak +
    '    property NombreCorto: string read FNombre;' + sLineBreak +
    '  end;' + sLineBreak +
    'implementation' + sLineBreak +
    'constructor TCliente.Create;' + sLineBreak +
    'begin' + sLineBreak +
    '  inherited Create;' + sLineBreak +
    'end;' + sLineBreak +
    'procedure TCliente.Guardar;' + sLineBreak +
    'begin' + sLineBreak +
    '  FNombre := ''x'';' + sLineBreak +
    'end;' + sLineBreak +
    'function TCliente.Nombre: string;' + sLineBreak +
    'begin' + sLineBreak +
    '  Result := FNombre;' + sLineBreak +
    'end;' + sLineBreak +
    'end.';

  ContenidoUtil =
    'unit uUtil;' + sLineBreak +
    'interface' + sLineBreak +
    'function Doble(AValor: Integer): Integer;' + sLineBreak +
    'implementation' + sLineBreak +
    'function Doble(AValor: Integer): Integer;' + sLineBreak +
    'begin' + sLineBreak +
    '  Result := AValor * 2;' + sLineBreak +
    'end;' + sLineBreak +
    'end.';

  ContenidoOtra =
    'unit uOtra;' + sLineBreak +
    'interface' + sLineBreak +
    'procedure Otra;' + sLineBreak +
    'implementation' + sLineBreak +
    'procedure Otra;' + sLineBreak +
    'begin' + sLineBreak +
    'end;' + sLineBreak +
    'end.';

  /// <summary>Rutina Grande de 43 líneas (cabecera, begin, 40 sentencias y end;) en la implementación.</summary>
  ContenidoGrande = 'unit uGrande;' + sLineBreak + 'interface' + sLineBreak + 'procedure Grande;' + sLineBreak +
    'implementation' + sLineBreak + 'procedure Grande;' + sLineBreak + 'begin' + sLineBreak;

function Sentencias: string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to 40 do
    Result := Result + '  X := X + 1;' + sLineBreak;
end;

{ TTestsAnalisis }

procedure TTestsAnalisis.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-analisis-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;

  Escribir(TPath.Combine(FRaiz, 'alfa\src\uCliente.pas'), ContenidoCliente);
  Escribir(TPath.Combine(FRaiz, 'alfa\src\uUtil.pas'), ContenidoUtil);
  Escribir(TPath.Combine(FRaiz, 'alfa\otra\uOtra.pas'), ContenidoOtra);
  Escribir(TPath.Combine(FRaiz, 'beta\uGrande.pas'), ContenidoGrande + Sentencias + 'end;' + sLineBreak + 'end.');

  Indexar(Crear('alfa', TPath.Combine(FRaiz, 'alfa')));
  Indexar(Crear('beta', TPath.Combine(FRaiz, 'beta')));
end;

procedure TTestsAnalisis.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsAnalisis.Escribir(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
end;

function TTestsAnalisis.Crear(const ANombre, ARuta: string): Integer;
begin
  Result := TRepositorioTrabajos.Crear(FConexion, ANombre, ARuta, ['pas'], [], MegaByte);
end;

procedure TTestsAnalisis.Indexar(AId: Integer);
var
  LMotor: TMotorIndexador;
begin
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, AId));
  finally
    LMotor.Free;
  end;
end;

function TTestsAnalisis.Ambito(const ARaiz, ACarpeta: string): TAmbitoAnalisis;
begin
  Result.Raiz := ARaiz;
  Result.Carpeta := ACarpeta;
end;

function TTestsAnalisis.Tamano(const ARuta: string): Int64;
begin
  Result := TFile.GetSize(ARuta);
end;

procedure TTestsAnalisis.RaicesOrdenadas;
var
  LRaices: TArray<string>;
begin
  LRaices := TAnalisisCodigo.Raices;
  Assert.AreEqual(2, Integer(Length(LRaices)));
  Assert.AreEqual('alfa', LRaices[0]);
  Assert.AreEqual('beta', LRaices[1]);
end;

procedure TTestsAnalisis.ResumenDeTodasLasRaices;
var
  LResumen: TArray<TResumenRaiz>;
  LTamanoAlfa, LTamanoBeta: Int64;
begin
  LResumen := TAnalisisCodigo.ResumenPorRaiz(Ambito('', ''));
  Assert.AreEqual(2, Integer(Length(LResumen)));

  LTamanoAlfa := Tamano(TPath.Combine(FRaiz, 'alfa\src\uCliente.pas')) +
    Tamano(TPath.Combine(FRaiz, 'alfa\src\uUtil.pas')) + Tamano(TPath.Combine(FRaiz, 'alfa\otra\uOtra.pas'));
  LTamanoBeta := Tamano(TPath.Combine(FRaiz, 'beta\uGrande.pas'));

  // alfa: uCliente (26 líneas), uUtil (9) y uOtra (8). Rutinas: 6 + 2 + 2 (declaración y cuerpo).
  Assert.AreEqual('alfa', LResumen[0].Nombre);
  Assert.AreEqual(3, Integer(LResumen[0].Archivos), 'archivos de alfa');
  Assert.AreEqual(LTamanoAlfa, LResumen[0].Tamano, 'tamaño de alfa');
  Assert.AreEqual(43, Integer(LResumen[0].Lineas), 'líneas no vacías de alfa');
  Assert.AreEqual(3, Integer(LResumen[0].Unidades), 'unidades de alfa');
  Assert.AreEqual(1, Integer(LResumen[0].Clases), 'clases de alfa');
  Assert.AreEqual(10, Integer(LResumen[0].Rutinas), 'rutinas de alfa');
  Assert.AreEqual(1, Integer(LResumen[0].Propiedades), 'propiedades de alfa');

  // beta: uGrande (48 líneas), 2 rutinas (Grande declarada y implementada), 1 unidad.
  Assert.AreEqual('beta', LResumen[1].Nombre);
  Assert.AreEqual(1, Integer(LResumen[1].Archivos), 'archivos de beta');
  Assert.AreEqual(LTamanoBeta, LResumen[1].Tamano, 'tamaño de beta');
  Assert.AreEqual(48, Integer(LResumen[1].Lineas), 'líneas no vacías de beta');
  Assert.AreEqual(1, Integer(LResumen[1].Unidades));
  Assert.AreEqual(0, Integer(LResumen[1].Clases));
  Assert.AreEqual(2, Integer(LResumen[1].Rutinas));
  Assert.AreEqual(0, Integer(LResumen[1].Propiedades));
end;

procedure TTestsAnalisis.ResumenFiltradoPorRaiz;
var
  LResumen: TArray<TResumenRaiz>;
begin
  LResumen := TAnalisisCodigo.ResumenPorRaiz(Ambito('beta', ''));
  Assert.AreEqual(1, Integer(Length(LResumen)), 'solo la raíz pedida');
  Assert.AreEqual('beta', LResumen[0].Nombre);
  Assert.AreEqual(1, Integer(LResumen[0].Archivos));
  Assert.AreEqual(48, Integer(LResumen[0].Lineas));

  // El nombre de la raíz no distingue mayúsculas.
  LResumen := TAnalisisCodigo.ResumenPorRaiz(Ambito('ALFA', ''));
  Assert.AreEqual(3, Integer(LResumen[0].Archivos), 'raíz en mayúsculas');
end;

procedure TTestsAnalisis.ResumenFiltradoPorCarpeta;
var
  LResumen: TArray<TResumenRaiz>;
  LExtensiones: TArray<TResumenExtension>;
begin
  // Carpeta alfa\src: uCliente y uUtil. uOtra queda fuera. beta sale con cero.
  LResumen := TAnalisisCodigo.ResumenPorRaiz(Ambito('', TPath.Combine(FRaiz, 'alfa\src')));
  Assert.AreEqual(2, Integer(Length(LResumen)));
  Assert.AreEqual(2, Integer(LResumen[0].Archivos), 'alfa\src tiene dos archivos');
  Assert.AreEqual(35, Integer(LResumen[0].Lineas));
  Assert.AreEqual(8, Integer(LResumen[0].Rutinas));
  Assert.AreEqual(0, Integer(LResumen[1].Archivos), 'beta no tiene archivos en esa carpeta');

  LExtensiones := TAnalisisCodigo.PorExtension(Ambito('', TPath.Combine(FRaiz, 'alfa\src')));
  Assert.AreEqual(1, Integer(Length(LExtensiones)));
  Assert.AreEqual(2, Integer(LExtensiones[0].Archivos));

  // Una carpeta que solo es prefijo de otra (alfa\s) no cuenta sus archivos.
  LResumen := TAnalisisCodigo.ResumenPorRaiz(Ambito('', TPath.Combine(FRaiz, 'alfa\s')));
  Assert.AreEqual(0, Integer(LResumen[0].Archivos), 'alfa\s no es una carpeta indexada');
end;

procedure TTestsAnalisis.RaizInexistenteNoDevuelveFilas;
begin
  Assert.AreEqual(0, Integer(Length(TAnalisisCodigo.ResumenPorRaiz(Ambito('nada', '')))));
  Assert.AreEqual(0, Integer(Length(TAnalisisCodigo.PorExtension(Ambito('nada', '')))));
  Assert.AreEqual(0, Integer(Length(TAnalisisCodigo.RutinasMasLargas(Ambito('nada', ''), 20))));
  Assert.AreEqual(0, Integer(Length(TAnalisisCodigo.ArchivosMasGrandes(Ambito('nada', ''), 20))));
  Assert.AreEqual(0, Integer(Length(TAnalisisCodigo.ClasesConMasMetodos(Ambito('nada', ''), 20))));
  Assert.AreEqual(0, Integer(TAnalisisCodigo.HistogramaRutinas(Ambito('nada', ''))[0].Rutinas));
end;

procedure TTestsAnalisis.PorExtensionSumaArchivosYLineas;
var
  LExtensiones: TArray<TResumenExtension>;
begin
  LExtensiones := TAnalisisCodigo.PorExtension(Ambito('', ''));
  Assert.AreEqual(1, Integer(Length(LExtensiones)), 'todos los archivos son .pas');
  Assert.AreEqual('pas', LExtensiones[0].Extension);
  Assert.AreEqual(4, Integer(LExtensiones[0].Archivos));
  Assert.AreEqual(91, Integer(LExtensiones[0].Lineas), '43 de alfa + 48 de beta');
end;

procedure TTestsAnalisis.RutinasMasLargasConNombreCompleto;
var
  LRutinas: TArray<TRutinaLarga>;
  I: Integer;
  LEncontrada: Boolean;
begin
  LRutinas := TAnalisisCodigo.RutinasMasLargas(Ambito('', ''), 20);
  // 6 + 2 + 2 + 2 símbolos de rutina.
  Assert.AreEqual(12, Integer(Length(LRutinas)));
  Assert.AreEqual('Grande', LRutinas[0].Nombre, 'la más larga');
  Assert.AreEqual(43, Integer(LRutinas[0].Lineas));
  Assert.AreEqual('beta', LRutinas[0].Raiz);
  Assert.AreEqual('uGrande.pas', LRutinas[0].Archivo);
  Assert.AreEqual(TPath.Combine(FRaiz, 'beta\uGrande.pas'), LRutinas[0].Ruta);

  LEncontrada := False;
  for I := 0 to Integer(Length(LRutinas)) - 1 do
    if (LRutinas[I].Nombre = 'TCliente.Guardar') and (LRutinas[I].Lineas = 4) then
      LEncontrada := True;
  Assert.IsTrue(LEncontrada, 'el método se nombra padre.nombre y mide 4 líneas');

  // Con límite, se corta en el número pedido.
  Assert.AreEqual(3, Integer(Length(TAnalisisCodigo.RutinasMasLargas(Ambito('', ''), 3))));
end;

procedure TTestsAnalisis.ArchivosMasGrandesOrdenadosPorTamano;
var
  LArchivos: TArray<TArchivoGrande>;
begin
  LArchivos := TAnalisisCodigo.ArchivosMasGrandes(Ambito('', ''), 20);
  Assert.AreEqual(4, Integer(Length(LArchivos)));
  Assert.AreEqual('uGrande.pas', LArchivos[0].Nombre);
  Assert.AreEqual(Tamano(TPath.Combine(FRaiz, 'beta\uGrande.pas')), LArchivos[0].Tamano);
  Assert.IsTrue(LArchivos[0].Tamano >= LArchivos[3].Tamano, 'orden descendente');
end;

procedure TTestsAnalisis.ClasesConMasMetodosSinContarDosVeces;
var
  LClases: TArray<TClaseConMetodos>;
begin
  // TCliente tiene Create, Guardar y Nombre: 3 métodos aunque cada uno aparezca dos veces (declaración y cuerpo).
  LClases := TAnalisisCodigo.ClasesConMasMetodos(Ambito('', ''), 20);
  Assert.AreEqual(1, Integer(Length(LClases)), 'solo TCliente es una clase con métodos');
  Assert.AreEqual('TCliente', LClases[0].Nombre);
  Assert.AreEqual('alfa', LClases[0].Raiz);
  Assert.AreEqual(3, Integer(LClases[0].Metodos));

  // Las rutinas sueltas (padre vacío) no son clases.
  Assert.AreEqual(0, Integer(Length(TAnalisisCodigo.ClasesConMasMetodos(Ambito('beta', ''), 20))));
end;

procedure TTestsAnalisis.HistogramaCuentaCadaRango;
var
  LRangos: TArray<TRangoRutina>;
begin
  LRangos := TAnalisisCodigo.HistogramaRutinas(Ambito('', ''));
  Assert.AreEqual(6, Integer(Length(LRangos)));
  // 11 rutinas de 1-10 líneas: 6 de uCliente, 2 de uUtil, 2 de uOtra y la declaración de Grande.
  Assert.AreEqual(11, Integer(LRangos[0].Rutinas), '1-10');
  Assert.AreEqual(0, Integer(LRangos[1].Rutinas), '11-25');
  // El cuerpo de Grande ocupa 43 líneas.
  Assert.AreEqual(1, Integer(LRangos[2].Rutinas), '26-50');
  Assert.AreEqual(0, Integer(LRangos[3].Rutinas), '51-100');
  Assert.AreEqual(0, Integer(LRangos[4].Rutinas), '101-250');
  Assert.AreEqual(0, Integer(LRangos[5].Rutinas), 'más de 250');

  // Con el ámbito de beta, solo las dos de Grande.
  LRangos := TAnalisisCodigo.HistogramaRutinas(Ambito('beta', ''));
  Assert.AreEqual(1, Integer(LRangos[0].Rutinas));
  Assert.AreEqual(1, Integer(LRangos[2].Rutinas));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsAnalisis);

end.
