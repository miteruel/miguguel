// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.ClasificadorHallazgos;

// Clasificacion de hallazgos por tipo con un modelo de decision: la tipologia (y que coincide con la de evaluacion\), la
// peticion y la lectura de la respuesta de /v1/systemone, el almacen de la categoria (guardar, filtrar, borrar si cambia el
// texto, resumen con dudosos), la migracion v46 y el proceso en segundo plano con un modelo falso.

interface

uses
  DUnitX.TestFramework,
  MiGuguel.Semantica.Interfaces;

type
  /// <summary>Modelo de decision falso: devuelve siempre la misma eleccion, o falla a partir de la llamada FallarDesde.</summary>
  TDecisionFalsa = class(TInterfacedObject, IProveedorDecision)
  strict private
    FOpcion: string;
    FConfianza: Double;
    FFallarDesde: Integer;
    FLlamadas: Integer;
    FUltimoEstado: string;
    FUltimasOpciones: Integer;
  public
    constructor Create(const AOpcion: string; AConfianza: Double; AFallarDesde: Integer = 0);
    function NombreModelo: string;
    function Elegir(const AEstado, AInstrucciones: string; const AOpciones: TArray<TOpcionDecision>): TEleccionDecision;
    property Llamadas: Integer read FLlamadas;
    property UltimoEstado: string read FUltimoEstado;
    property UltimasOpciones: Integer read FUltimasOpciones;
  end;

  [TestFixture]
  TTestsClasificadorHallazgos = class
  strict private
    FCarpeta: string;
    FTrabajo: Integer;
    procedure GuardarDos;
    function Todos: TArray<Integer>;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure LaTipologiaCoincideConLaDeEvaluacion;
    [Test] procedure ElCuerpoLlevaUnaPreguntaChoiceConTodasLasOpciones;
    [Test] procedure LeerEleccionSacaLaOpcionYLaConfianza;
    [Test] procedure UnaRespuestaSinEleccionEsUnError;
    [Test] procedure DesactivadoNoHaceNingunaPeticion;
    [Test] procedure AlModeloSoloLeLleganLaDescripcionYLaCita;
    [Test] procedure UnaOpcionFueraDeLaTipologiaQuedaComoOtro;
    [Test] procedure LaCategoriaSeGuardaYSeFiltra;
    [Test] procedure SiCambiaElTextoSeBorraLaCategoria;
    [Test] procedure ElResumenCuentaLosDudosos;
    [Test] procedure LaMigracionV46AnadeLasColumnas;
    [Test] procedure ElProcesoClasificaLoPendienteYCuentaLosDudosos;
    [Test] procedure SiElModeloFallaSeDetieneYConservaLoHecho;
    [Test] procedure SinNadaQueClasificarNoArranca;
  end;

implementation

uses
  System.Generics.Collections,
  System.IOUtils,
  System.JSON,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Hallazgos,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Esquema,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.TipologiaHallazgos,
  MiGuguel.Semantica.ClasificadorHallazgos,
  MiGuguel.Semantica.Decision,
  MiGuguel.Semantica.Ollama;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;

function Nuevo(const ATipo, ATexto, ACita: string): THallazgoNuevo;
begin
  Result := Default(THallazgoNuevo);
  Result.Fuente := 'ia:prueba';
  Result.Tipo := ATipo;
  Result.Severidad := 'aviso';
  Result.Confianza := 'media';
  Result.Linea := 10;
  Result.Texto := ATexto;
  Result.Cita := ACita;
end;

{ TDecisionFalsa }

constructor TDecisionFalsa.Create(const AOpcion: string; AConfianza: Double; AFallarDesde: Integer);
begin
  inherited Create;
  FOpcion := AOpcion;
  FConfianza := AConfianza;
  FFallarDesde := AFallarDesde;
end;

function TDecisionFalsa.NombreModelo: string;
begin
  Result := 'decision-falsa';
end;

function TDecisionFalsa.Elegir(const AEstado, AInstrucciones: string; const AOpciones: TArray<TOpcionDecision>): TEleccionDecision;
begin
  Inc(FLlamadas);
  FUltimoEstado := AEstado;
  FUltimasOpciones := Integer(Length(AOpciones));
  if (FFallarDesde > 0) and (FLlamadas >= FFallarDesde) then
    raise EProveedorOllama.Create('Ollama no responde');
  Result.Opcion := FOpcion;
  Result.Confianza := FConfianza;
end;

{ TTestsClasificadorHallazgos }

procedure TTestsClasificadorHallazgos.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-clasificar-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
  FTrabajo := TRepositorioTrabajos.Crear(TFabricaConexiones.Conexion, 't', FCarpeta, ['pas'], [], MegaByte);
end;

procedure TTestsClasificadorHallazgos.Limpiar;
begin
  TClasificadorHallazgos.Parar;
  TClasificadorHallazgos.Esperar(10000);
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsClasificadorHallazgos.GuardarDos;
begin
  THallazgos.GuardarAnalisis(FTrabajo, 'c:\p\Uno.pas', 'ia', 'h1', 'modelo', '',
    [Nuevo('resource_leak', 'La lista no se libera en un finally.', 'LLista := TList<string>.Create;'),
     Nuevo('sql_injection', 'Se concatena el nombre en la consulta.', 'Open(''SELECT * FROM t WHERE n = '' + ANombre);')]);
end;

function TTestsClasificadorHallazgos.Todos: TArray<Integer>;
var
  LFiltro: TFiltroHallazgos;
  LLista: TArray<THallazgoRegistro>;
  I: Integer;
begin
  LFiltro := Default(TFiltroHallazgos);
  LFiltro.TrabajoId := FTrabajo;
  LLista := THallazgos.Listar(LFiltro);
  SetLength(Result, Length(LLista));
  for I := 0 to Integer(High(LLista)) do
    Result[I] := LLista[I].Id;
end;

procedure TTestsClasificadorHallazgos.LaTipologiaCoincideConLaDeEvaluacion;
var
  LJson: TJSONValue;
  LTipos: TJSONArray;
  LCodigo: TArray<TTipoHallazgo>;
  I: Integer;
begin
  // El experimento de evaluacion\decision mide con evaluacion\tipologia.json: si las dos listas se separan, lo medido ya no
  // es lo que usa MiGuguel.
  LJson := TJSONObject.ParseJSONValue(TFile.ReadAllText(TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)),
    '..\evaluacion\tipologia.json')), TEncoding.UTF8));
  try
    Assert.IsTrue(LJson is TJSONObject, 'tipologia.json es un objeto');
    LTipos := TJSONObject(LJson).GetValue('tipos') as TJSONArray;
    LCodigo := TTipologiaHallazgos.Todos;
    Assert.AreEqual(Integer(Length(LCodigo)), LTipos.Count, 'mismo numero de tipos');
    for I := 0 to LTipos.Count - 1 do
    begin
      Assert.AreEqual(LCodigo[I].Id, TJSONObject(LTipos.Items[I]).GetValue('id').Value, 'id ' + IntToStr(I));
      Assert.AreEqual(LCodigo[I].Descripcion, TJSONObject(LTipos.Items[I]).GetValue('descripcion').Value, LCodigo[I].Id);
    end;
  finally
    LJson.Free;
  end;
  Assert.IsTrue(TTipologiaHallazgos.Existe('FUGA_RECURSO'), 'sin distinguir mayusculas');
  Assert.IsFalse(TTipologiaHallazgos.Existe('inventado'));
end;

procedure TTestsClasificadorHallazgos.ElCuerpoLlevaUnaPreguntaChoiceConTodasLasOpciones;
var
  LJson: TJSONValue;
  LPregunta, LCriterios: TJSONObject;
begin
  LJson := TJSONObject.ParseJSONValue(TProveedorDecisionOllama.CuerpoPeticion('d1:3b', 'el estado', 'la pregunta',
    TClasificadorHallazgos.Opciones));
  try
    Assert.AreEqual('d1:3b', TJSONObject(LJson).GetValue('model').Value);
    Assert.AreEqual('el estado', TJSONObject(LJson).GetValue('state').Value);
    LPregunta := (TJSONObject(LJson).GetValue('questions') as TJSONObject).GetValue('eleccion') as TJSONObject;
    Assert.AreEqual('choice', LPregunta.GetValue('type').Value);
    Assert.AreEqual('la pregunta', LPregunta.GetValue('instructions').Value);
    LCriterios := LPregunta.GetValue('criteria') as TJSONObject;
    Assert.AreEqual(Integer(Length(TTipologiaHallazgos.Todos)), LCriterios.Count, 'una opcion por tipo');
    Assert.AreEqual(TTipologiaHallazgos.Descripcion('fuga_recurso'), LCriterios.GetValue('fuga_recurso').Value);
  finally
    LJson.Free;
  end;
end;

procedure TTestsClasificadorHallazgos.LeerEleccionSacaLaOpcionYLaConfianza;
var
  LEleccion: TEleccionDecision;
begin
  // Forma de la respuesta de d1 en Ollama (documentada en su ficha).
  LEleccion := TProveedorDecisionOllama.LeerEleccion('{"model":"d1:3b","answers":{"eleccion":{"type":"choice",' +
    '"choice":"sql_concatenado","probabilities":{"sql_concatenado":0.9,"otro":0.1},"confidence":0.83}},' +
    '"usage":{"input_tokens":175,"output_tokens":0}}');
  Assert.AreEqual('sql_concatenado', LEleccion.Opcion);
  Assert.AreEqual(0.83, LEleccion.Confianza, 0.0001);
  LEleccion := TProveedorDecisionOllama.LeerEleccion('{"answers":{"eleccion":{"type":"choice","choice":"otro"}}}');
  Assert.AreEqual('otro', LEleccion.Opcion);
  Assert.AreEqual(0.0, LEleccion.Confianza, 0.0001, 'sin confianza: 0');
end;

procedure TTestsClasificadorHallazgos.UnaRespuestaSinEleccionEsUnError;
begin
  Assert.WillRaise(
    procedure
    begin
      TProveedorDecisionOllama.LeerEleccion('{"error":"\"tev1:0.8b\" does not support chat"}');
    end, EProveedorOllama);
  Assert.WillRaise(
    procedure
    begin
      TProveedorDecisionOllama.LeerEleccion('no es json');
    end, EProveedorOllama);
  Assert.WillRaise(
    procedure
    begin
      TProveedorDecisionOllama.LeerEleccion('{"answers":{"eleccion":{"type":"choice","choice":""}}}');
    end, EProveedorOllama);
end;

procedure TTestsClasificadorHallazgos.DesactivadoNoHaceNingunaPeticion;
var
  LProveedor: IProveedorDecision;
begin
  // Puerto 1: si llegara a llamar, fallaria con otro error. Desactivado no llega a la red.
  LProveedor := TProveedorDecisionOllama.Create('http://127.0.0.1:1', 'd1:3b', False);
  Assert.WillRaise(
    procedure
    begin
      LProveedor.Elegir('estado', 'pregunta', TClasificadorHallazgos.Opciones);
    end, EProveedorDesactivado);
end;

procedure TTestsClasificadorHallazgos.AlModeloSoloLeLleganLaDescripcionYLaCita;
var
  LFalsa: TDecisionFalsa;
  LProveedor: IProveedorDecision;
  LRegistro: THallazgoRegistro;
begin
  GuardarDos;
  Assert.IsTrue(THallazgos.Obtener(Todos[0], LRegistro));
  LFalsa := TDecisionFalsa.Create('fuga_recurso', 0.9);
  LProveedor := LFalsa;
  TClasificadorHallazgos.Clasificar(LProveedor, LRegistro);
  Assert.Contains(LFalsa.UltimoEstado, LRegistro.Texto);
  Assert.Contains(LFalsa.UltimoEstado, LRegistro.Cita);
  Assert.DoesNotContain(LFalsa.UltimoEstado, LRegistro.Tipo, True, 'la etiqueta del detector no se le da');
  Assert.AreEqual(Integer(Length(TTipologiaHallazgos.Todos)), LFalsa.UltimasOpciones);
end;

procedure TTestsClasificadorHallazgos.UnaOpcionFueraDeLaTipologiaQuedaComoOtro;
var
  LProveedor: IProveedorDecision;
  LRegistro: THallazgoRegistro;
  LEleccion: TEleccionDecision;
begin
  GuardarDos;
  Assert.IsTrue(THallazgos.Obtener(Todos[0], LRegistro));
  LProveedor := TDecisionFalsa.Create('Inventado', 0.95);
  LEleccion := TClasificadorHallazgos.Clasificar(LProveedor, LRegistro);
  Assert.AreEqual(TTipologiaHallazgos.Otro, LEleccion.Opcion);
  Assert.AreEqual(0.0, LEleccion.Confianza, 0.0001, 'y sin confianza');
  LProveedor := TDecisionFalsa.Create(' SQL_Concatenado ', 0.7);
  LEleccion := TClasificadorHallazgos.Clasificar(LProveedor, LRegistro);
  Assert.AreEqual('sql_concatenado', LEleccion.Opcion, 'se normaliza');
end;

procedure TTestsClasificadorHallazgos.LaCategoriaSeGuardaYSeFiltra;
var
  LIds: TArray<Integer>;
  LFiltro: TFiltroHallazgos;
  LLista: TArray<THallazgoRegistro>;
  LRegistro: THallazgoRegistro;
begin
  GuardarDos;
  LIds := Todos;
  Assert.AreEqual(2, THallazgos.CuantosPorClasificar(FTrabajo));
  Assert.AreEqual(2, Integer(Length(THallazgos.PorClasificar(FTrabajo, 10))));
  Assert.IsTrue(THallazgos.GuardarCategoria(LIds[0], 'fuga_recurso', 0.8, 'd1:3b'));
  Assert.IsFalse(THallazgos.GuardarCategoria(999999, 'fuga_recurso', 0.8, 'd1:3b'), 'id que no existe');
  Assert.AreEqual(1, THallazgos.CuantosPorClasificar(FTrabajo));
  Assert.IsTrue(THallazgos.Obtener(LIds[0], LRegistro));
  Assert.AreEqual('fuga_recurso', LRegistro.Categoria);
  Assert.AreEqual(0.8, LRegistro.CategoriaConfianza, 0.0001);
  Assert.AreEqual('d1:3b', LRegistro.CategoriaModelo);
  Assert.AreEqual('pendiente', LRegistro.Estado, 'no toca el triaje');

  LFiltro := Default(TFiltroHallazgos);
  LFiltro.TrabajoId := FTrabajo;
  LFiltro.Categoria := 'fuga_recurso';
  LLista := THallazgos.Listar(LFiltro);
  Assert.AreEqual(1, Integer(Length(LLista)));
  Assert.AreEqual(LIds[0], LLista[0].Id);
  LFiltro.Categoria := THallazgos.SinClasificar;
  LLista := THallazgos.Listar(LFiltro);
  Assert.AreEqual(1, Integer(Length(LLista)));
  Assert.AreEqual(LIds[1], LLista[0].Id);
end;

procedure TTestsClasificadorHallazgos.SiCambiaElTextoSeBorraLaCategoria;
var
  LIds: TArray<Integer>;
  LRegistro: THallazgoRegistro;
begin
  GuardarDos;
  LIds := Todos;
  THallazgos.GuardarCategoria(LIds[0], 'fuga_recurso', 0.8, 'd1:3b');
  THallazgos.GuardarCategoria(LIds[1], 'sql_concatenado', 0.9, 'd1:3b');
  // Mismo texto en el reanalisis: la categoria se queda. Otro texto en el segundo: se borra para reclasificarlo.
  THallazgos.GuardarAnalisis(FTrabajo, 'c:\p\Uno.pas', 'ia', 'h2', 'modelo', '',
    [Nuevo('resource_leak', 'La lista no se libera en un finally.', 'LLista := TList<string>.Create;'),
     Nuevo('sql_injection', 'Ahora dice otra cosa.', 'Open(''SELECT * FROM t WHERE n = '' + ANombre);')]);
  Assert.IsTrue(THallazgos.Obtener(LIds[0], LRegistro));
  Assert.AreEqual('fuga_recurso', LRegistro.Categoria, 'el texto no cambio');
  Assert.IsTrue(THallazgos.Obtener(LIds[1], LRegistro));
  Assert.AreEqual('', LRegistro.Categoria, 'el texto cambio');
  Assert.AreEqual(0.0, LRegistro.CategoriaConfianza, 0.0001);
  Assert.AreEqual('Ahora dice otra cosa.', LRegistro.Texto);
  Assert.AreEqual(1, THallazgos.CuantosPorClasificar(FTrabajo));
end;

procedure TTestsClasificadorHallazgos.ElResumenCuentaLosDudosos;
var
  LIds: TArray<Integer>;
  LResumen: TArray<TCuentaCategoria>;
begin
  GuardarDos;
  LIds := Todos;
  THallazgos.GuardarCategoria(LIds[0], 'fuga_recurso', 0.8, 'd1:3b');
  THallazgos.GuardarCategoria(LIds[1], 'fuga_recurso', 0.3, 'd1:3b');
  LResumen := THallazgos.ResumenCategorias(FTrabajo, 0.55);
  Assert.AreEqual(1, Integer(Length(LResumen)));
  Assert.AreEqual('fuga_recurso', LResumen[0].Categoria);
  Assert.AreEqual(2, LResumen[0].Cuenta);
  Assert.AreEqual(1, LResumen[0].Dudosos, 'el de 0,3 no llega a 0,55');
end;

procedure TTestsClasificadorHallazgos.LaMigracionV46AnadeLasColumnas;
var
  LColumna: string;
begin
  // La base de las pruebas ya esta en la v46. Se devuelve a la v45 quitando lo que anade la v46 y se migra otra vez.
  TFabricaConexiones.Conexion.ExecSQL('DROP INDEX ix_hallazgos_categoria');
  for LColumna in ['categoria', 'categoria_confianza', 'categoria_modelo'] do
    TFabricaConexiones.Conexion.ExecSQL('ALTER TABLE hallazgos DROP COLUMN ' + LColumna);
  TFabricaConexiones.Conexion.ExecSQL('PRAGMA user_version = 45');
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
  Assert.AreEqual(Integer(VersionEsquemaActual), Integer(TFabricaConexiones.Conexion.ExecSQLScalar('PRAGMA user_version')));
  for LColumna in ['categoria', 'categoria_confianza', 'categoria_modelo'] do
    Assert.AreEqual(1, Integer(TFabricaConexiones.Conexion.ExecSQLScalar(
      'SELECT COUNT(*) FROM pragma_table_info(''hallazgos'') WHERE name = ?', [LColumna])), LColumna);
  Assert.AreEqual(1, Integer(TFabricaConexiones.Conexion.ExecSQLScalar(
    'SELECT COUNT(*) FROM sqlite_master WHERE type = ''index'' AND name = ''ix_hallazgos_categoria''')));
end;

procedure TTestsClasificadorHallazgos.ElProcesoClasificaLoPendienteYCuentaLosDudosos;
var
  LFalsa: TDecisionFalsa;
  LProveedor: IProveedorDecision;
  LMotivo: string;
  LInfo: TInfoClasificacion;
  LRegistro: THallazgoRegistro;
begin
  GuardarDos;
  LFalsa := TDecisionFalsa.Create('fuga_recurso', 0.4);
  LProveedor := LFalsa;
  Assert.IsTrue(TClasificadorHallazgos.Iniciar(FTrabajo, 't', LProveedor, 10, 0.55, LMotivo), LMotivo);
  Assert.IsTrue(TClasificadorHallazgos.Esperar(10000), 'termina');
  LInfo := TClasificadorHallazgos.Info;
  Assert.AreEqual('terminado', LInfo.Estado);
  Assert.AreEqual(2, LInfo.Previstos);
  Assert.AreEqual(2, LInfo.Hechos);
  Assert.AreEqual(2, LInfo.Dudosos, '0,4 no llega a 0,55');
  Assert.AreEqual('decision-falsa', LInfo.Modelo);
  Assert.AreEqual(0, THallazgos.CuantosPorClasificar(FTrabajo));
  Assert.IsTrue(THallazgos.Obtener(Todos[1], LRegistro));
  Assert.AreEqual('fuga_recurso', LRegistro.Categoria);
  Assert.AreEqual('decision-falsa', LRegistro.CategoriaModelo);
  Assert.AreEqual(2, LFalsa.Llamadas, 'una llamada por hallazgo');
end;

procedure TTestsClasificadorHallazgos.SiElModeloFallaSeDetieneYConservaLoHecho;
var
  LProveedor: IProveedorDecision;
  LMotivo: string;
  LInfo: TInfoClasificacion;
begin
  GuardarDos;
  LProveedor := TDecisionFalsa.Create('logica', 0.9, 2);
  Assert.IsTrue(TClasificadorHallazgos.Iniciar(FTrabajo, 't', LProveedor, 10, 0.55, LMotivo), LMotivo);
  Assert.IsTrue(TClasificadorHallazgos.Esperar(10000), 'termina');
  LInfo := TClasificadorHallazgos.Info;
  Assert.AreEqual('detenido', LInfo.Estado);
  Assert.AreEqual(1, LInfo.Hechos, 'el primero se clasifico');
  Assert.Contains(LInfo.Error, 'Ollama no responde');
  Assert.AreEqual(1, THallazgos.CuantosPorClasificar(FTrabajo), 'el que fallo sigue pendiente');
end;

procedure TTestsClasificadorHallazgos.SinNadaQueClasificarNoArranca;
var
  LMotivo: string;
  LProveedor: IProveedorDecision;
begin
  LProveedor := TDecisionFalsa.Create('otro', 1);
  Assert.IsFalse(TClasificadorHallazgos.Iniciar(FTrabajo, 't', LProveedor, 10, 0.55, LMotivo));
  Assert.Contains(LMotivo, 'sin clasificar');
  Assert.IsFalse(TClasificadorHallazgos.Iniciar(FTrabajo, 't', nil, 10, 0.55, LMotivo));
  Assert.Contains(LMotivo, 'DecisionActiva');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsClasificadorHallazgos);

end.
