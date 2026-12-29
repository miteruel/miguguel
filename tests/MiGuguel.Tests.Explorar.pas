// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Explorar;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsArbolExplorar = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    procedure Escribir(const ARuta, AContenido: string);
    function Crear(const ANombre, ARuta: string): Integer;
    procedure Indexar(AId: Integer);
    /// <summary>
    /// Escribe la estructura de prueba «proyecto»: raíz con archivos, subcarpetas anidadas, una carpeta con '_'
    /// (comodín de LIKE), una hermana con prefijo parecido («src2») y una carpeta sin código («docs»).
    /// </summary>
    procedure EscribirProyecto;
    procedure CrearProyecto;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure RaicesDevuelveElTrabajoConSuCarpetaYSuTotal;
    [Test] procedure RaizSinIndexarTieneCarpetaCero;
    [Test] procedure HijasDevuelvenTotalesRecursivos;
    [Test] procedure TotalRecursivoNoConfundePrefijosNiComodines;
    [Test] procedure ArchivosRespetanElLimiteYAvisan;
    [Test] procedure IdInexistenteNoDaDatos;
    [Test] procedure FragmentoEscapaLosNombresYEnlazaABuscar;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Arbol,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor,
  MiGuguel.Web.Controladores.Explorar;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;

/// <summary>Busca una subcarpeta por nombre entre las hijas de una carpeta.</summary>
function BuscarHija(const AHijas: TArray<TCarpetaArbol>; const ANombre: string; out AHija: TCarpetaArbol): Boolean;
var
  LHija: TCarpetaArbol;
begin
  Result := False;
  for LHija in AHijas do
    if SameText(LHija.Nombre, ANombre) then
    begin
      AHija := LHija;
      Exit(True);
    end;
end;

procedure TTestsArbolExplorar.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-explorar-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsArbolExplorar.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsArbolExplorar.Escribir(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
end;

function TTestsArbolExplorar.Crear(const ANombre, ARuta: string): Integer;
begin
  Result := TRepositorioTrabajos.Crear(FConexion, ANombre, ARuta, ['pas'], [], MegaByte);
end;

procedure TTestsArbolExplorar.Indexar(AId: Integer);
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

procedure TTestsArbolExplorar.EscribirProyecto;
var
  LRaiz: string;
begin
  LRaiz := TPath.Combine(FRaiz, 'proyecto');
  Escribir(TPath.Combine(LRaiz, 'root.pas'), 'unit root; interface implementation end.');
  Escribir(TPath.Combine(LRaiz, 'src\a.pas'), 'unit a; interface implementation end.');
  Escribir(TPath.Combine(LRaiz, 'src\sub\b.pas'), 'unit b; interface implementation end.');
  Escribir(TPath.Combine(LRaiz, 'src\sub\c.pas'), 'unit c; interface implementation end.');
  Escribir(TPath.Combine(LRaiz, 'src\sub\deep\d.pas'), 'unit d; interface implementation end.');
  Escribir(TPath.Combine(LRaiz, 'src2\e.pas'), 'unit e; interface implementation end.');
  Escribir(TPath.Combine(LRaiz, 'a_b\x1.pas'), 'unit x1; interface implementation end.');
  Escribir(TPath.Combine(LRaiz, 'axb\y1.pas'), 'unit y1; interface implementation end.');
  Escribir(TPath.Combine(LRaiz, 'axb\y2.pas'), 'unit y2; interface implementation end.');
  // Carpeta sin archivos indexables (.txt no está en la lista de extensiones): debe aparecer con 0.
  Escribir(TPath.Combine(LRaiz, 'docs\nota.txt'), 'texto');
end;

procedure TTestsArbolExplorar.CrearProyecto;
begin
  EscribirProyecto;
  Indexar(Crear('proyecto', TPath.Combine(FRaiz, 'proyecto')));
end;

procedure TTestsArbolExplorar.RaicesDevuelveElTrabajoConSuCarpetaYSuTotal;
var
  LRaices: TArray<TRaizArbol>;
begin
  CrearProyecto;

  LRaices := TArbolExplorar.Raices;
  Assert.AreEqual(1, Integer(Length(LRaices)), 'un trabajo');
  Assert.AreEqual('proyecto', LRaices[0].Nombre);
  Assert.IsTrue(LRaices[0].Carpeta.Id > 0, 'tiene carpeta raíz');
  Assert.AreEqual('proyecto', LRaices[0].Carpeta.Nombre);
  Assert.AreEqual(9, LRaices[0].Carpeta.Total, 'root.pas + 4 de src + src2 + a_b + axb');
  Assert.AreEqual(1, LRaices[0].Carpeta.Directos, 'solo root.pas está directamente en la raíz');
end;

procedure TTestsArbolExplorar.RaizSinIndexarTieneCarpetaCero;
var
  LRaices: TArray<TRaizArbol>;
begin
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'vacio'));
  Crear('vacio', TPath.Combine(FRaiz, 'vacio'));

  LRaices := TArbolExplorar.Raices;
  Assert.AreEqual(1, Integer(Length(LRaices)));
  Assert.AreEqual(0, LRaices[0].Carpeta.Id, 'sin carpetas indexadas');
  Assert.AreEqual(0, LRaices[0].Carpeta.Total);
  Assert.AreEqual(0, Integer(Length(TArbolExplorar.Hijas(LRaices[0].Carpeta.Id))), 'sin hijas');
end;

procedure TTestsArbolExplorar.HijasDevuelvenTotalesRecursivos;
var
  LRaiz, LSrc, LSub, LDocs: TCarpetaArbol;
  LHijas: TArray<TCarpetaArbol>;
begin
  CrearProyecto;
  Assert.IsTrue(TArbolExplorar.Carpeta(TArbolExplorar.Raices[0].Carpeta.Id, LRaiz), 'raíz');

  LHijas := TArbolExplorar.Hijas(LRaiz.Id);
  Assert.AreEqual(5, Integer(Length(LHijas)), 'a_b, axb, docs, src, src2');

  Assert.IsTrue(BuscarHija(LHijas, 'src', LSrc), 'src');
  Assert.AreEqual(1, LSrc.Directos, 'src tiene a.pas');
  Assert.AreEqual(4, LSrc.Total, 'a, b, c y d');

  Assert.IsTrue(BuscarHija(LHijas, 'docs', LDocs), 'docs');
  Assert.AreEqual(0, LDocs.Total, 'carpeta sin archivos indexables');

  LHijas := TArbolExplorar.Hijas(LSrc.Id);
  Assert.AreEqual(1, Integer(Length(LHijas)), 'src solo tiene la subcarpeta sub');
  Assert.IsTrue(BuscarHija(LHijas, 'sub', LSub), 'sub');
  Assert.AreEqual(2, LSub.Directos, 'b.pas y c.pas');
  Assert.AreEqual(3, LSub.Total, 'b, c y d (deep)');
end;

procedure TTestsArbolExplorar.TotalRecursivoNoConfundePrefijosNiComodines;
var
  LHijas: TArray<TCarpetaArbol>;
  LAxb, LABarra, LSrc2: TCarpetaArbol;
begin
  CrearProyecto;
  Assert.AreEqual(9, TArbolExplorar.TotalRecursivo(TArbolExplorar.Raices[0].Carpeta.Id));

  LHijas := TArbolExplorar.Hijas(TArbolExplorar.Raices[0].Carpeta.Id);
  // «a_b» tiene '_', que en LIKE es un comodín: sin escapar, su subárbol incluiría «axb».
  Assert.IsTrue(BuscarHija(LHijas, 'a_b', LABarra), 'a_b');
  Assert.AreEqual(1, LABarra.Total, 'a_b contiene solo x1.pas');
  Assert.IsTrue(BuscarHija(LHijas, 'axb', LAxb), 'axb');
  Assert.AreEqual(2, LAxb.Total, 'axb contiene y1 e y2');

  // «src2» empieza igual que «src»: no cuenta dentro de src.
  Assert.IsTrue(BuscarHija(LHijas, 'src2', LSrc2), 'src2');
  Assert.AreEqual(1, LSrc2.Total, 'src2 contiene e.pas');
end;

procedure TTestsArbolExplorar.ArchivosRespetanElLimiteYAvisan;
var
  LRaiz: string;
  LId: Integer;
  LHayMas: Boolean;
  LArchivos: TArray<TArchivoArbol>;
  I: Integer;
begin
  LRaiz := TPath.Combine(FRaiz, 'masivo');
  for I := 1 to 205 do
    Escribir(TPath.Combine(LRaiz, Format('f%.3d.pas', [I])), 'unit f; interface implementation end.');
  Indexar(Crear('masivo', LRaiz));
  LId := TArbolExplorar.Raices[0].Carpeta.Id;

  LArchivos := TArbolExplorar.Archivos(LId, 200, LHayMas);
  Assert.AreEqual(200, Integer(Length(LArchivos)), 'como mucho 200');
  Assert.IsTrue(LHayMas, 'hay 205: se avisa');
  Assert.AreEqual('f001.pas', LArchivos[0].Nombre, 'ordenados por nombre');

  LArchivos := TArbolExplorar.Archivos(LId, 500, LHayMas);
  Assert.AreEqual(205, Integer(Length(LArchivos)));
  Assert.IsFalse(LHayMas, 'con límite 500 no hay más');
  Assert.IsTrue(LArchivos[0].Tamano > 0, 'el tamaño viene de la base');
end;

procedure TTestsArbolExplorar.IdInexistenteNoDaDatos;
var
  LHayMas: Boolean;
  LCarpeta: TCarpetaArbol;
begin
  CrearProyecto;
  Assert.AreEqual(0, Integer(Length(TArbolExplorar.Hijas(999999))));
  Assert.AreEqual(0, Integer(Length(TArbolExplorar.Archivos(999999, 200, LHayMas))));
  Assert.AreEqual(0, TArbolExplorar.TotalRecursivo(999999));
  Assert.AreEqual(0, Integer(Length(TArbolExplorar.Hijas(0))), 'el id 0 no es una carpeta');
  Assert.IsFalse(TArbolExplorar.Carpeta(999999, LCarpeta));
  Assert.IsTrue(Pos('no está en el índice', TControladorExplorar.FragmentoHijos(999999)) > 0,
    'el fragmento avisa en vez de fallar');
end;

procedure TTestsArbolExplorar.FragmentoEscapaLosNombresYEnlazaABuscar;
var
  LFragmento: string;
begin
  EscribirProyecto;
  // Una carpeta con '&' y espacio: debe salir escapada en el HTML y codificada en el enlace.
  Escribir(TPath.Combine(TPath.Combine(FRaiz, 'proyecto'), 'a&b c\x.pas'), 'unit x; interface implementation end.');
  Indexar(Crear('proyecto', TPath.Combine(FRaiz, 'proyecto')));

  LFragmento := TControladorExplorar.FragmentoHijos(TArbolExplorar.Raices[0].Carpeta.Id);
  Assert.IsTrue(Pos('a&amp;b c', LFragmento) > 0, 'nombre escapado');
  Assert.IsTrue(Pos('a&b', LFragmento) = 0, 'sin & sin escapar en ningún sitio');
  Assert.IsTrue(Pos('href="/buscar?carpeta=', LFragmento) > 0, 'enlace Buscar aquí');
  Assert.IsTrue(Pos('hx-get="/explorar/hijos?id=', LFragmento) > 0, 'carga perezosa de cada subcarpeta');
  Assert.IsTrue(Pos('root.pas', LFragmento) > 0, 'los archivos directos se listan');
end;


initialization
  TDUnitX.RegisterTestFixture(TTestsArbolExplorar);

end.
