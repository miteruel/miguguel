// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Recetas;

interface

uses
  System.JSON,
  DUnitX.TestFramework;

type
  /// <summary>Las recetas de /recetas (forma, qué admiten y su almacén) y el modo ?herramientas=lectura del MCP.</summary>
  [TestFixture]
  TTestsRecetas = class
  strict private
    FCarpeta: string;
    FLista: TJSONObject;
    function Esquema(ANombre: string): TJSONObject;
    /// <summary>El motivo por el que no vale una definición, o vacío.</summary>
    function Motivo(const ADefinicion: string): string;
    function Mcp(const AMetodo, AParametros, AHerramientas: string): string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure LasPlantillasValenYVuelvenIguales;
    [Test]
    [TestCase('Escribe', 'registrar_accion')]
    [TestCase('Borra', 'compactar_base')]
    [TestCase('Ejecuta procesos', 'compilar_unidad')]
    [TestCase('Puede ejecutar procesos con confirmar', 'find_usages')]
    [TestCase('Ejecuta otra', 'usar')]
    [TestCase('No existe', 'no_existe')]
    procedure NoAdmiteLoQueNoSoloLee(const AHerramienta: string);
    [Test] procedure CompruebaLosDatosDeCadaPaso;
    [Test] procedure UnTextoRotoSeRechazaSinExcepcion;
    [Test] procedure ElTrabajoSoloVaSiLaHerramientaLoAdmite;
    [Test] procedure GuardaCambiaYBorra;
    [Test] procedure DosPestanasNoSePisan;
    [Test] procedure LaMigracionDesdeLaV59CreaLaTabla;
    [Test] procedure ComparaSinMirarElOrdenNiLaLinea;
    [Test] procedure SeparaLoNuevoLoQueNoSaleYLasCifras;
    [Test] procedure LasLineasRepetidasSeCuentanUnaPorUna;
    [Test] procedure SeComparaConElUltimoInformeCompleto;
    [Test] procedure UnPasoNoSeGuardaDosVeces;
    [Test] procedure UnPasoRepetidoVaConElDeSuOrden;
    [Test] procedure SoloSeGuardanLosUltimosInformes;
    [Test] procedure LosInformesSeVanConSuRecetaYConSuTrabajo;
    [Test] procedure ElModoLecturaAnunciaSoloLasQueLeenYDeUnaVez;
    [Test]
    [TestCase('Directa', 'compactar_base|{}', '|')]
    [TestCase('Con usar', 'usar|{"herramienta":"compactar_base","argumentos":{}}', '|')]
    procedure ElModoLecturaRechazaLoDemas(const AHerramienta, AArgumentos: string);
    [Test] procedure ElModoLecturaDejaLeer;
  end;

implementation

uses
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.InformesReceta,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Recetas,
  MiGuguel.Nucleo.CompararTextos,
  MiGuguel.Nucleo.Herramientas,
  MiGuguel.Nucleo.Recetas,
  MiGuguel.Web.Mcp;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsRecetas.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-recetas-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
  FLista := ListaHerramientas;
end;

procedure TTestsRecetas.Limpiar;
begin
  FreeAndNil(FLista);
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsRecetas.Esquema(ANombre: string): TJSONObject;
var
  LValor: TJSONValue;
begin
  Result := nil;
  for LValor in FLista.GetValue('tools') as TJSONArray do
    if TJSONObject(LValor).GetValue('name').Value = ANombre then
      Exit(TJSONObject(LValor).GetValue('inputSchema') as TJSONObject);
end;

function TTestsRecetas.Motivo(const ADefinicion: string): string;
var
  LPasos: TArray<TPasoReceta>;
begin
  if TRecetas.Leer(ADefinicion, LPasos, Result) then
    TRecetas.Comprobar(LPasos, Esquema, Result);
end;

function TTestsRecetas.Mcp(const AMetodo, AParametros, AHerramientas: string): string;
var
  LEstado: Integer;
begin
  Result := TServidorMcp.Procesar('{"jsonrpc":"2.0","id":1,"method":"' + AMetodo + '","params":' + AParametros + '}', '', 'prueba',
    AHerramientas, LEstado);
end;

procedure TTestsRecetas.LasPlantillasValenYVuelvenIguales;
var
  LPlantilla: TPlantillaReceta;
  LPasos: TArray<TPasoReceta>;
  LDefinicion, LError, LClaves: string;
begin
  Assert.IsTrue(Length(TRecetas.Plantillas) > 0);
  LClaves := ',';
  for LPlantilla in TRecetas.Plantillas do
  begin
    Assert.DoesNotContain(LClaves, ',' + LPlantilla.Clave + ',', 'la clave va en la dirección: no se repite');
    LClaves := LClaves + LPlantilla.Clave + ',';
    LDefinicion := TRecetas.Definicion(LPlantilla.Pasos);
    Assert.AreEqual('', Motivo(LDefinicion), LPlantilla.Clave);
    Assert.IsTrue(TRecetas.Leer(LDefinicion, LPasos, LError), LError);
    Assert.AreEqual(LDefinicion, TRecetas.Definicion(LPasos));
  end;
end;

procedure TTestsRecetas.NoAdmiteLoQueNoSoloLee(const AHerramienta: string);
begin
  Assert.IsFalse(TRecetas.Admite(AHerramienta));
  Assert.Contains(Motivo('{"pasos":[{"herramienta":"' + AHerramienta + '"}]}'), 'no puede ir en una receta');
end;

procedure TTestsRecetas.CompruebaLosDatosDeCadaPaso;
begin
  Assert.AreEqual('', Motivo('{"pasos":[{"herramienta":"codigo_dificil","argumentos":{"limit":"5"}}]}'));
  Assert.Contains(Motivo('{"pasos":[{"herramienta":"codigo_dificil","argumentos":{"limit":"cinco"}}]}'), 'número entero');
  Assert.Contains(Motivo('{"pasos":[{"herramienta":"codigo_dificil","argumentos":{"inventado":"5"}}]}'), 'no tiene el dato');
  Assert.Contains(Motivo('{"pasos":[{"herramienta":"codigo_dificil","argumentos":{"root":"otro"}}]}'), 'no tiene el dato');
  Assert.Contains(Motivo('{"pasos":[{"herramienta":"ficha_unidad"}]}'), 'falta el dato «unidad»');
  Assert.Contains(Motivo('{"pasos":[{"nota":"Solo un título"}]}'), 'ninguna herramienta');
end;

procedure TTestsRecetas.UnTextoRotoSeRechazaSinExcepcion;
begin
  Assert.AreNotEqual('', Motivo(''));
  Assert.AreNotEqual('', Motivo('[]'));
  Assert.AreNotEqual('', Motivo('{"pasos":3}'));
  Assert.AreNotEqual('', Motivo('{"pasos":[3]}'));
  Assert.AreNotEqual('', Motivo('{"pasos":[{"nota":"a","herramienta":"capas"}]}'));
  Assert.Contains(Motivo('{"pasos":[' + DupeString('{"nota":"a"},', TRecetas.MaxPasos) + '{"nota":"a"}]}'), 'como mucho');
end;

procedure TTestsRecetas.ElTrabajoSoloVaSiLaHerramientaLoAdmite;
var
  LPasos: TArray<TPasoReceta>;
  LError: string;
  LArgumentos: TJSONObject;
begin
  Assert.IsTrue(TRecetas.Leer('{"pasos":[{"herramienta":"codigo_dificil","argumentos":{"limit":"5"}},{"herramienta":"impact",' +
    '"argumentos":{"name":"X"}}]}', LPasos, LError), LError);
  LArgumentos := TRecetas.Argumentos(LPasos[0], Esquema('codigo_dificil'), 'demo');
  try
    Assert.AreEqual('{"root":"demo","limit":5}', LArgumentos.ToJSON);
  finally
    LArgumentos.Free;
  end;
  LArgumentos := TRecetas.Argumentos(LPasos[1], Esquema('impact'), 'demo');
  try
    Assert.AreEqual('{"name":"X"}', LArgumentos.ToJSON);
  finally
    LArgumentos.Free;
  end;
end;

function Nueva(const ANombre: string): TReceta;
begin
  Result := Default(TReceta);
  Result.Nombre := ANombre;
  // Más de 4000 caracteres: un parámetro de texto normal los cortaría.
  Result.Definicion := '{"pasos":[{"nota":"' + DupeString('ñ', 6000) + '"}]}';
end;

procedure TTestsRecetas.GuardaCambiaYBorra;
var
  LReceta, LLeida: TReceta;
  LError: string;
begin
  LReceta := Nueva('Mía');
  Assert.IsTrue(TAlmacenRecetas.Guardar(LReceta, LError), LError);
  Assert.IsTrue(TAlmacenRecetas.Obtener(LReceta.Id, LLeida));
  Assert.AreEqual(LReceta.Definicion, LLeida.Definicion);
  Assert.AreEqual('', LLeida.Descripcion);
  LReceta.Descripcion := 'Para el lunes';
  Assert.IsTrue(TAlmacenRecetas.Guardar(LReceta, LError), LError);
  Assert.IsTrue(TAlmacenRecetas.Obtener(LReceta.Id, LLeida));
  Assert.AreEqual('Para el lunes', LLeida.Descripcion);
  Assert.AreEqual(LReceta.Version, LLeida.Version);
  LReceta := Nueva('MíA');
  Assert.IsFalse(TAlmacenRecetas.Guardar(LReceta, LError));
  Assert.Contains(LError, 'Ya hay otra receta');
  Assert.IsTrue(TAlmacenRecetas.Borrar(LLeida.Id));
  Assert.IsFalse(TAlmacenRecetas.Borrar(LLeida.Id));
  Assert.AreEqual(0, Integer(Length(TAlmacenRecetas.Listar)));
end;

procedure TTestsRecetas.DosPestanasNoSePisan;
var
  LUna, LOtra: TReceta;
  LError: string;
begin
  LUna := Nueva('Mía');
  Assert.IsTrue(TAlmacenRecetas.Guardar(LUna, LError), LError);
  LOtra := LUna;
  LUna.Descripcion := 'primera';
  Assert.IsTrue(TAlmacenRecetas.Guardar(LUna, LError), LError);
  LOtra.Descripcion := 'segunda';
  Assert.IsFalse(TAlmacenRecetas.Guardar(LOtra, LError));
  Assert.Contains(LError, 'otra pestaña');
  Assert.IsTrue(TAlmacenRecetas.Obtener(LUna.Id, LOtra));
  Assert.AreEqual('primera', LOtra.Descripcion);
end;

procedure TTestsRecetas.LaMigracionDesdeLaV59CreaLaTabla;
begin
  TFabricaConexiones.Conexion.ExecSQL('DROP TABLE recetas');
  TFabricaConexiones.Conexion.ExecSQL('PRAGMA user_version = 59');
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
  Assert.AreEqual(0, Integer(Length(TAlmacenRecetas.Listar)));
end;

procedure TTestsRecetas.ComparaSinMirarElOrdenNiLaLinea;
begin
  Assert.IsTrue(TComparadorTextos.Comparar('a'#13#10'  Uno.pas:12: larga'#10#10'línea 7'#10'tardó 15 ms',
    'línea 9'#10'tardó 2,5 s'#10'Uno.pas:15: larga'#10'a').Igual);
  Assert.IsTrue(TComparadorTextos.Comparar('', '').Igual);
end;

procedure TTestsRecetas.SeparaLoNuevoLoQueNoSaleYLasCifras;
var
  LDiferencia: TDiferenciaTextos;
begin
  LDiferencia := TComparadorTextos.Comparar('igual'#10'Uno: 6 graves'#10'se va'#10'1 2', 'Uno: 4 graves'#10'igual'#10'llega'#10'3 4');
  Assert.AreEqual('llega|3 4', string.Join('|', LDiferencia.Nuevas));
  Assert.AreEqual('se va|1 2', string.Join('|', LDiferencia.YaNo));
  Assert.AreEqual(1, Integer(Length(LDiferencia.Cifras)));
  Assert.AreEqual('Uno: 6 graves', LDiferencia.Cifras[0].Antes);
  Assert.AreEqual('Uno: 4 graves', LDiferencia.Cifras[0].Ahora);
end;

procedure TTestsRecetas.LasLineasRepetidasSeCuentanUnaPorUna;
var
  LDiferencia: TDiferenciaTextos;
begin
  LDiferencia := TComparadorTextos.Comparar('a'#10'a', 'a'#10'a'#10'a');
  Assert.AreEqual(1, Integer(Length(LDiferencia.Nuevas)));
  Assert.AreEqual(0, Integer(Length(LDiferencia.YaNo)));
end;

/// <summary>Un trabajo mínimo en la base, sin indexar nada. Devuelve su id.</summary>
function NuevoTrabajo(const ANombre: string): Integer;
begin
  TFabricaConexiones.Conexion.ExecSQL('INSERT INTO trabajos (nombre, ruta_raiz) VALUES (?, ?)', [ANombre, 'X:\' + ANombre]);
  Result := Integer(TFabricaConexiones.Conexion.ExecSQLScalar('SELECT last_insert_rowid()'));
end;

function NuevoInforme(AReceta, ATrabajo: Integer; const AIdioma: string = 'es'): TInformeReceta;
begin
  Result := Default(TInformeReceta);
  Result.RecetaId := AReceta;
  Result.TrabajoId := ATrabajo;
  Result.Nombre := 'Mía';
  Result.Definicion := '{"pasos":[{"herramienta":"capas"}]}';
  Result.Idioma := AIdioma;
  Result.Total := 1;
  TAlmacenInformes.Crear(Result);
end;

function UnPaso(const ATexto: string; APendiente: Integer = 0; const AArgumentos: string = ''): TPasoInforme;
begin
  Result := Default(TPasoInforme);
  Result.Herramienta := 'capas';
  Result.Argumentos := AArgumentos;
  Result.Texto := ATexto;
  Result.Pendiente := APendiente;
end;

procedure TTestsRecetas.SeComparaConElUltimoInformeCompleto;
var
  LReceta: TReceta;
  LError: string;
  LTrabajo, LOtro: Integer;
  LBueno, LUltimo, LAnterior: TInformeReceta;
begin
  LReceta := Nueva('Mía');
  Assert.IsTrue(TAlmacenRecetas.Guardar(LReceta, LError), LError);
  LTrabajo := NuevoTrabajo('uno');
  LOtro := NuevoTrabajo('dos');
  LBueno := NuevoInforme(LReceta.Id, LTrabajo);
  Assert.IsFalse(TAlmacenInformes.Anterior(LBueno, LAnterior));
  Assert.IsTrue(TAlmacenInformes.GuardarPaso(LBueno.Id, UnPaso(DupeString('ñ', 6000))));
  Assert.AreEqual(6000, Integer(Length(TAlmacenInformes.Pasos(LBueno.Id)[0].Texto)));
  // No valen: otro trabajo, otro idioma, uno con el paso en segundo plano y uno sin pasos.
  TAlmacenInformes.GuardarPaso(NuevoInforme(LReceta.Id, LOtro).Id, UnPaso('x'));
  TAlmacenInformes.GuardarPaso(NuevoInforme(LReceta.Id, LTrabajo, 'en').Id, UnPaso('x'));
  TAlmacenInformes.GuardarPaso(NuevoInforme(LReceta.Id, LTrabajo).Id, UnPaso('x', 7));
  NuevoInforme(LReceta.Id, LTrabajo);
  LUltimo := NuevoInforme(LReceta.Id, LTrabajo);
  Assert.IsTrue(TAlmacenInformes.Anterior(LUltimo, LAnterior));
  Assert.AreEqual(LBueno.Id, LAnterior.Id);
  Assert.AreEqual('uno', LAnterior.Trabajo);
end;

procedure TTestsRecetas.UnPasoNoSeGuardaDosVeces;
var
  LReceta: TReceta;
  LError: string;
  LInforme: TInformeReceta;
begin
  LReceta := Nueva('Mía');
  Assert.IsTrue(TAlmacenRecetas.Guardar(LReceta, LError), LError);
  LInforme := NuevoInforme(LReceta.Id, NuevoTrabajo('uno'));
  Assert.IsTrue(TAlmacenInformes.GuardarPaso(LInforme.Id, UnPaso('espera', 7)));
  Assert.IsFalse(TAlmacenInformes.GuardarPaso(LInforme.Id, UnPaso('otra pestaña')));
  Assert.IsTrue(TAlmacenInformes.GuardarPaso(LInforme.Id, UnPaso('resultado'), 7));
  Assert.IsFalse(TAlmacenInformes.GuardarPaso(LInforme.Id, UnPaso('llegó tarde'), 7));
  Assert.AreEqual('resultado', TAlmacenInformes.Pasos(LInforme.Id)[0].Texto);
  Assert.IsFalse(TAlmacenInformes.GuardarPaso(99999, UnPaso('sin informe')));
end;

procedure TTestsRecetas.UnPasoRepetidoVaConElDeSuOrden;
var
  LAntes, LAhora: TArray<TPasoInforme>;
begin
  LAntes := [UnPaso('1', 0, 'a'), UnPaso('2', 0, 'b'), UnPaso('3', 0, 'a')];
  LAhora := [UnPaso('1', 0, 'a'), UnPaso('3', 0, 'a'), UnPaso('4', 0, 'a'), UnPaso('5', 0, 'c')];
  Assert.AreEqual(0, TAlmacenInformes.MismoPaso(LAhora, 0, LAntes));
  Assert.AreEqual(2, TAlmacenInformes.MismoPaso(LAhora, 1, LAntes));
  Assert.AreEqual(-1, TAlmacenInformes.MismoPaso(LAhora, 2, LAntes));
  Assert.AreEqual(-1, TAlmacenInformes.MismoPaso(LAhora, 3, LAntes));
end;

procedure TTestsRecetas.SoloSeGuardanLosUltimosInformes;
var
  LReceta: TReceta;
  LError: string;
  LUno, LDos, LPrimero, I: Integer;
  LInforme: TInformeReceta;
begin
  LReceta := Nueva('Mía');
  Assert.IsTrue(TAlmacenRecetas.Guardar(LReceta, LError), LError);
  LUno := NuevoTrabajo('uno');
  LDos := NuevoTrabajo('dos');
  LPrimero := NuevoInforme(LReceta.Id, LUno).Id;
  NuevoInforme(LReceta.Id, LDos);
  for I := 1 to TAlmacenInformes.MaxGuardados do
    NuevoInforme(LReceta.Id, LUno);
  Assert.AreEqual(TAlmacenInformes.MaxGuardados, Integer(Length(TAlmacenInformes.Listar(LReceta.Id, LUno, 100))));
  Assert.IsFalse(TAlmacenInformes.Obtener(LPrimero, LInforme));
  Assert.AreEqual(1, Integer(Length(TAlmacenInformes.Listar(0, LDos, 100))));
end;

procedure TTestsRecetas.LosInformesSeVanConSuRecetaYConSuTrabajo;
var
  LReceta: TReceta;
  LError: string;
  LUno, LDos: Integer;
  LInforme: TInformeReceta;
begin
  LReceta := Nueva('Mía');
  Assert.IsTrue(TAlmacenRecetas.Guardar(LReceta, LError), LError);
  LUno := NuevoTrabajo('uno');
  LDos := NuevoTrabajo('dos');
  LInforme := NuevoInforme(LReceta.Id, LUno);
  TAlmacenInformes.GuardarPaso(LInforme.Id, UnPaso('x'));
  TAlmacenInformes.GuardarPaso(NuevoInforme(LReceta.Id, LDos).Id, UnPaso('y'));
  Assert.AreEqual(0, TAlmacenInformes.RecetaDelDia(LDos));
  TAlmacenInformes.FijarRecetaDelDia(LDos, LReceta.Id);
  TAlmacenInformes.FijarRecetaDelDia(LDos, LReceta.Id);
  Assert.AreEqual(LReceta.Id, TAlmacenInformes.RecetaDelDia(LDos));
  TFabricaConexiones.Conexion.ExecSQL('DELETE FROM trabajos WHERE id = ?', [LUno]);
  Assert.IsFalse(TAlmacenInformes.Obtener(LInforme.Id, LInforme));
  Assert.IsTrue(TAlmacenRecetas.Borrar(LReceta.Id));
  Assert.AreEqual(0, TAlmacenInformes.RecetaDelDia(LDos));
  Assert.AreEqual(0, Integer(TFabricaConexiones.Conexion.ExecSQLScalar('SELECT COUNT(*) FROM recetas_pasos')));
end;

procedure TTestsRecetas.ElModoLecturaAnunciaSoloLasQueLeenYDeUnaVez;
var
  LRespuesta: TJSONObject;
  LValor: TJSONValue;
  LFicha: TFichaHerramienta;
  LEsperadas: Integer;
  LTools: TJSONArray;
begin
  LRespuesta := TJSONObject.ParseJSONValue(Mcp('tools/list', '{}', 'lectura')) as TJSONObject;
  try
    LTools := LRespuesta.FindValue('result.tools') as TJSONArray;
    Assert.IsNull(LRespuesta.FindValue('result.nextCursor'));
    LEsperadas := 0;
    for LValor in FLista.GetValue('tools') as TJSONArray do
      if TCatalogoHerramientas.Buscar(TJSONObject(LValor).GetValue('name').Value, LFicha) and TCatalogoHerramientas.SoloLee(LFicha) then
        Inc(LEsperadas);
    Assert.IsTrue(LEsperadas > 50, 'si caben en una página, esta prueba no dice nada');
    Assert.AreEqual(LEsperadas, Integer(LTools.Count));
    for LValor in LTools do
    begin
      Assert.IsTrue(TCatalogoHerramientas.Buscar(TJSONObject(LValor).GetValue('name').Value, LFicha));
      Assert.IsFalse(rhEscribe in LFicha.Rasgos, LFicha.Nombre);
    end;
  finally
    LRespuesta.Free;
  end;
end;

procedure TTestsRecetas.ElModoLecturaRechazaLoDemas(const AHerramienta, AArgumentos: string);
begin
  Assert.Contains(Mcp('tools/call', '{"name":"' + AHerramienta + '","arguments":' + AArgumentos + '}', 'lectura'), 'modo solo lectura');
end;

procedure TTestsRecetas.ElModoLecturaDejaLeer;
begin
  Assert.DoesNotContain(Mcp('tools/call', '{"name":"estado_indice","arguments":{}}', 'lectura'), 'modo solo lectura');
  Assert.DoesNotContain(Mcp('tools/call', '{"name":"usar","arguments":{"herramienta":"estado_indice"}}', 'lectura'), 'modo solo lectura');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsRecetas);

end.
