// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Grafos;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Busqueda.Grafo,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsGrafos = class
  public
    [Test] procedure CaminoMasCorto_ElegeElMasCorto;
    [Test] procedure CaminoMasCorto_SinCaminoDevuelveVacio;
    [Test] procedure CaminoMasCorto_MismoNodoDevuelveUno;
    [Test] procedure MasAcopladas_OrdenaPorConexiones;
    [Test] procedure MasAcopladas_ExcluyeLasUnidadesNoDefinidas;
    [Test] procedure Comunidades_SeparanDosGrupos;
    [Test] procedure Filtrar_AplicaPatronesSeccionYLimite;
    [Test] procedure GlobCoincide_CasosBasicos;
    [Test] procedure GraphMl_EscapaYListaNodosYAristas;
    [Test] procedure Dot_MarcaLaImplementationComoDiscontinua;
  end;

  [TestFixture]
  TTestsGrafosDatos = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure Cargar_LeeLasDependenciasIndexadas;
    [Test] procedure Cargar_FiltraPorTrabajo;
    [Test] procedure Mcp_CaminoEntreDosUnidades;
{$IFDEF SIN_CALIDAD}
    [Ignore('Requiere el grupo calidad (acoplamiento).')]
{$ENDIF}
    [Test] procedure Mcp_AcoplamientoListaLasUnidades;
  end;

implementation

uses
  System.IOUtils,
  System.Generics.Collections,
  System.JSON,
  MiGuguel.Busqueda.GrafoExportacion,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor,
  MiGuguel.Web.Mcp;

const
  RutaDllRelativa = '..\sqlite3.dll';

function Arista(const ADesde, AHacia: string; const ASeccion: string = 'interface'): TAristaUnidad;
begin
  Result.Desde := ADesde;
  Result.Hacia := AHacia;
  Result.Seccion := ASeccion;
end;

procedure TTestsGrafos.CaminoMasCorto_ElegeElMasCorto;
var
  LGrafo: TGrafoUnidades;
  LCamino: TArray<string>;
begin
  // A usa a B y a C directamente; el camino a D por C tiene 2 saltos y el de B tiene 3.
  LGrafo := TGrafoUnidades.Crear([], [Arista('A', 'B'), Arista('B', 'C'), Arista('A', 'C'), Arista('C', 'D')]);
  try
    LCamino := LGrafo.CaminoMasCorto('A', 'D');
    Assert.AreEqual(3, Integer(Length(LCamino)), 'A, C y D');
    Assert.AreEqual('A', LCamino[0]);
    Assert.AreEqual('C', LCamino[1]);
    Assert.AreEqual('D', LCamino[2]);
  finally
    LGrafo.Free;
  end;
end;

procedure TTestsGrafos.CaminoMasCorto_SinCaminoDevuelveVacio;
var
  LGrafo: TGrafoUnidades;
begin
  LGrafo := TGrafoUnidades.Crear([], [Arista('A', 'B')]);
  try
    Assert.AreEqual(0, Integer(Length(LGrafo.CaminoMasCorto('B', 'A'))), 'las dependencias no son simétricas');
    Assert.AreEqual(0, Integer(Length(LGrafo.CaminoMasCorto('A', 'Desconocida'))), 'unidad que no está en el grafo');
  finally
    LGrafo.Free;
  end;
end;

procedure TTestsGrafos.CaminoMasCorto_MismoNodoDevuelveUno;
var
  LGrafo: TGrafoUnidades;
  LCamino: TArray<string>;
begin
  LGrafo := TGrafoUnidades.Crear([], [Arista('A', 'B')]);
  try
    LCamino := LGrafo.CaminoMasCorto('A', 'a');
    Assert.AreEqual(1, Integer(Length(LCamino)));
    Assert.AreEqual('A', LCamino[0]);
  finally
    LGrafo.Free;
  end;
end;

procedure TTestsGrafos.MasAcopladas_OrdenaPorConexiones;
var
  LGrafo: TGrafoUnidades;
  LLista: TArray<TAcoplamiento>;
begin
  // Y tiene 3 entradas y 1 salida; el resto tiene una conexión y se ordena por nombre.
  LGrafo := TGrafoUnidades.Crear([], [Arista('X', 'Y'), Arista('Z', 'Y'), Arista('W', 'Y'), Arista('Y', 'V')]);
  try
    LLista := LGrafo.MasAcopladas(10);
    Assert.AreEqual(5, Integer(Length(LLista)));
    Assert.AreEqual('Y', LLista[0].Nombre);
    Assert.AreEqual(3, LLista[0].Entrada);
    Assert.AreEqual(1, LLista[0].Salida);
    Assert.AreEqual('V', LLista[1].Nombre, 'a igualdad de conexiones, orden alfabético');
    Assert.AreEqual(2, Integer(Length(LGrafo.MasAcopladas(2))), 'respeta el límite');
  finally
    LGrafo.Free;
  end;
end;

procedure TTestsGrafos.MasAcopladas_ExcluyeLasUnidadesNoDefinidas;
var
  LGrafo: TGrafoUnidades;
  LLista: TArray<TAcoplamiento>;
  LAcoplamiento: TAcoplamiento;
  LExterna: Boolean;
begin
  // A usa a una unidad externa (RTL) y a B, que sí está definida en el índice.
  LGrafo := TGrafoUnidades.Crear([], [Arista('A', 'Externa'), Arista('A', 'B')]);
  try
    LGrafo.MarcarDefinidas(['A', 'B']);
    LLista := LGrafo.MasAcopladas(10);
    LExterna := False;
    for LAcoplamiento in LLista do
      if SameText(LAcoplamiento.Nombre, 'Externa') then
        LExterna := True;
    Assert.IsFalse(LExterna, 'una unidad que no está en el índice no es acoplamiento del proyecto');
    Assert.AreEqual(2, Integer(Length(LLista)), 'A y B');
  finally
    LGrafo.Free;
  end;
end;

procedure TTestsGrafos.Comunidades_SeparanDosGrupos;
var
  LGrafo: TGrafoUnidades;
  LGrupos: TArray<TArray<string>>;
begin
  LGrafo := TGrafoUnidades.Crear(['Suelta'], [Arista('A', 'B'), Arista('B', 'C'), Arista('A', 'C'),
    Arista('D', 'E')]);
  try
    LGrupos := LGrafo.Comunidades;
    Assert.AreEqual(2, Integer(Length(LGrupos)), 'la unidad suelta no forma grupo');
    Assert.AreEqual(3, Integer(Length(LGrupos[0])), 'el grupo más grande primero');
    Assert.AreEqual('A', LGrupos[0][0]);
    Assert.AreEqual(2, Integer(Length(LGrupos[1])));
    Assert.AreEqual('D', LGrupos[1][0]);
  finally
    LGrafo.Free;
  end;
end;

procedure TTestsGrafos.Filtrar_AplicaPatronesSeccionYLimite;
var
  LGrafo: TGrafoUnidades;
begin
  LGrafo := TGrafoUnidades.Crear([], [
    Arista('MiGuguel.Web.Enrutador', 'MiGuguel.Datos.Conexion'),
    Arista('MiGuguel.Web.Api', 'MiGuguel.Busqueda.Buscador', 'implementation'),
    Arista('MiGuguel.Datos.Conexion', 'MiGuguel.Nucleo.Configuracion')]);
  try
    Assert.AreEqual(2, Integer(Length(LGrafo.Filtrar('MiGuguel.Web.*', '', '', 10))), 'origen en la capa Web');
    Assert.AreEqual(1, Integer(Length(LGrafo.Filtrar('', '*.Datos.*', '', 10))), 'destino en la capa Datos');
    Assert.AreEqual(1, Integer(Length(LGrafo.Filtrar('*', '*', 'implementation', 10))), 'solo implementation');
    Assert.AreEqual(1, Integer(Length(LGrafo.Filtrar('*', '*', '', 1))), 'respeta el límite');
    Assert.AreEqual(0, Integer(Length(LGrafo.Filtrar('MiGuguel.Nucleo.*', '*', '', 10))), 'sin coincidencias');
  finally
    LGrafo.Free;
  end;
end;

procedure TTestsGrafos.GlobCoincide_CasosBasicos;
begin
  Assert.IsTrue(TGrafoUnidades.GlobCoincide('MiGuguel.*', 'miguguel.datos.conexion'), 'sin distinguir mayúsculas');
  Assert.IsTrue(TGrafoUnidades.GlobCoincide('*.Conexion', 'MiGuguel.Datos.Conexion'));
  Assert.IsTrue(TGrafoUnidades.GlobCoincide('*Datos*Conexion', 'MiGuguel.Datos.Conexion'));
  Assert.IsTrue(TGrafoUnidades.GlobCoincide('a*b*c', 'axxbyyc'));
  Assert.IsFalse(TGrafoUnidades.GlobCoincide('a*b*c', 'axxbyy'));
  Assert.IsFalse(TGrafoUnidades.GlobCoincide('MiGuguel.Web*', 'MiGuguel.Datos'));
  Assert.IsFalse(TGrafoUnidades.GlobCoincide('', 'algo'));
  Assert.IsTrue(TGrafoUnidades.GlobCoincide('', ''));
  Assert.IsTrue(TGrafoUnidades.GlobCoincide('*', ''));
end;

procedure TTestsGrafos.GraphMl_EscapaYListaNodosYAristas;
var
  LGrafo: TGrafoUnidades;
  LXml: string;
begin
  LGrafo := TGrafoUnidades.Crear(['Uno&Dos'], [Arista('Uno&Dos', 'Tres')]);
  try
    LXml := TExportacionGrafo.GraphMl(LGrafo);
    Assert.IsTrue(Pos('<graphml', LXml) > 0);
    Assert.IsTrue(Pos('Uno&amp;Dos', LXml) > 0, 'el & se escapa en XML');
    // Los nodos van en orden alfabético: Tres es n0 y Uno&amp;Dos es n1.
    Assert.IsTrue(Pos('<edge source="n1" target="n0">', LXml) > 0, 'la arista apunta a los índices de los nodos');
    Assert.IsTrue(Pos('<data key="seccion">interface</data>', LXml) > 0);
  finally
    LGrafo.Free;
  end;
end;

procedure TTestsGrafos.Dot_MarcaLaImplementationComoDiscontinua;
var
  LGrafo: TGrafoUnidades;
  LDot: string;
begin
  LGrafo := TGrafoUnidades.Crear([], [Arista('A', 'B', 'interface'), Arista('A', 'C', 'implementation')]);
  try
    LDot := TExportacionGrafo.Dot(LGrafo);
    Assert.IsTrue(Pos('digraph dependencias', LDot) > 0);
    Assert.IsTrue(Pos('"A" -> "B";', LDot) > 0, 'interface: línea continua');
    Assert.IsTrue(Pos('"A" -> "C" [style=dashed];', LDot) > 0, 'implementation: discontinua');
  finally
    LGrafo.Free;
  end;
end;

{ TTestsGrafosDatos }

procedure TTestsGrafosDatos.Preparar;
var
  LTrabajo: Integer;
  LExtensiones: TArray<string>;
  LMotor: TMotorIndexador;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-grafos-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'grafos'));
  TFile.WriteAllText(TPath.Combine(FRaiz, 'grafos\uno.pas'),
    'unit Uno.Alfa;' + sLineBreak + sLineBreak + 'interface' + sLineBreak + sLineBreak + 'uses' + sLineBreak +
    '  Uno.Beta;' + sLineBreak + sLineBreak + 'implementation' + sLineBreak + sLineBreak + 'end.' + sLineBreak,
    TEncoding.UTF8);
  TFile.WriteAllText(TPath.Combine(FRaiz, 'grafos\beta.pas'),
    'unit Uno.Beta;' + sLineBreak + sLineBreak + 'interface' + sLineBreak + sLineBreak + 'implementation' +
    sLineBreak + sLineBreak + 'end.' + sLineBreak, TEncoding.UTF8);

  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;

  SetLength(LExtensiones, 1);
  LExtensiones[0] := 'pas';
  LTrabajo := TRepositorioTrabajos.Crear(FConexion, 'grafos', TPath.Combine(FRaiz, 'grafos'), LExtensiones, [],
    1024 * 1024);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, LTrabajo));
  finally
    LMotor.Free;
  end;
end;

procedure TTestsGrafosDatos.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsGrafosDatos.Cargar_LeeLasDependenciasIndexadas;
var
  LGrafo: TGrafoUnidades;
  LAristas: TArray<TAristaUnidad>;
begin
  LGrafo := TGrafoUnidades.Cargar('');
  try
    LAristas := LGrafo.Aristas;
    Assert.AreEqual(1, Integer(Length(LAristas)));
    Assert.AreEqual('Uno.Alfa', LAristas[0].Desde);
    Assert.AreEqual('Uno.Beta', LAristas[0].Hacia);
    Assert.AreEqual('interface', LAristas[0].Seccion);
  finally
    LGrafo.Free;
  end;
end;

procedure TTestsGrafosDatos.Cargar_FiltraPorTrabajo;
var
  LGrafo: TGrafoUnidades;
begin
  LGrafo := TGrafoUnidades.Cargar('grafos');
  try
    Assert.AreEqual(1, Integer(Length(LGrafo.Aristas)), 'el trabajo existe');
  finally
    LGrafo.Free;
  end;
  LGrafo := TGrafoUnidades.Cargar('otro-trabajo');
  try
    Assert.AreEqual(0, Integer(Length(LGrafo.Aristas)), 'un trabajo que no existe no aporta aristas');
  finally
    LGrafo.Free;
  end;
end;

/// <summary>Llama a una herramienta MCP por JSON-RPC y devuelve el texto de su resultado.</summary>
function TextoMcp(const AHerramienta, AArgumentos: string): string;
var
  LEstado: Integer;
  LRespuesta: TJSONValue;
  LResultado: TJSONObject;
  LContenido: TJSONArray;
begin
  LRespuesta := TJSONObject.ParseJSONValue(TServidorMcp.Procesar('{"jsonrpc":"2.0","id":1,"method":"tools/call",' +
    '"params":{"name":"' + AHerramienta + '","arguments":' + AArgumentos + '}}', LEstado));
  try
    LResultado := (LRespuesta as TJSONObject).GetValue('result') as TJSONObject;
    LContenido := LResultado.GetValue('content') as TJSONArray;
    Result := (LContenido.Items[0] as TJSONObject).GetValue('text').Value;
  finally
    LRespuesta.Free;
  end;
end;

procedure TTestsGrafosDatos.Mcp_CaminoEntreDosUnidades;
var
  LTexto: string;
begin
  LTexto := TextoMcp('camino', '{"from":"Uno.Alfa","to":"Uno.Beta"}');
  Assert.IsTrue(Pos('1 saltos', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('Uno.Alfa → Uno.Beta', LTexto) > 0, LTexto);

  LTexto := TextoMcp('camino', '{"from":"Uno.Beta","to":"Uno.Alfa"}');
  Assert.IsTrue(Pos('No hay camino', LTexto) > 0, 'las dependencias no son simétricas: ' + LTexto);
end;

procedure TTestsGrafosDatos.Mcp_AcoplamientoListaLasUnidades;
var
  LTexto: string;
begin
  LTexto := TextoMcp('acoplamiento', '{}');
  Assert.IsTrue(Pos('Uno.Beta: la usan 1, usa 0', LTexto) > 0, LTexto);
  Assert.IsTrue(Pos('Uno.Alfa: la usan 0, usa 1', LTexto) > 0, LTexto);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsGrafos);
  TDUnitX.RegisterTestFixture(TTestsGrafosDatos);

end.
