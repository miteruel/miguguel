// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.PurezaRutinas;

// Pureza de rutinas con un modelo de decision falso que responde segun el codigo: que rutinas se mandan (solo las que tienen
// cuerpo), que se guarda, que no se repite lo ya clasificado, que una rutina que solo se movio reutiliza su clase sin llamar al
// modelo, que una que cambia se reclasifica, y la migracion v47.

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro,
  MiGuguel.Semantica.Interfaces;

type
  /// <summary>Decide por el codigo: Inc( es efectos, FValor sin Inc( es lee_estado, lo demas pura. Cuenta las llamadas.</summary>
  TDecisionPorCodigo = class(TInterfacedObject, IProveedorDecision)
  strict private
    FLlamadas: Integer;
    FRespuestaFija: string;
  public
    constructor Create(const ARespuestaFija: string = '');
    function NombreModelo: string;
    function Elegir(const AEstado, AInstrucciones: string; const AOpciones: TArray<TOpcionDecision>): TEleccionDecision;
    property Llamadas: Integer read FLlamadas;
  end;

  [TestFixture]
  TTestsPurezaRutinas = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    FTrabajo: Integer;
    procedure EscribirUnidad(const APrefijo, ACuerpoSuma: string);
    procedure Indexar;
    procedure Clasificar(const AProveedor: IProveedorDecision);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure SoloSeMandanLasRutinasConCuerpo;
    [Test] procedure ElProcesoClasificaYGuardaCadaRutina;
    [Test] procedure LoYaClasificadoNoSeVuelveAMandar;
    [Test] procedure UnaRutinaQueSoloSeMovioReutilizaSuClase;
    [Test] procedure UnaRutinaQueCambiaSeReclasifica;
    [Test] procedure UnaRespuestaQueNoEsUnaClaseNoSeGuarda;
    [Test] procedure LaMigracionV47CreaLaTabla;
    [Test] procedure SinModeloNoArranca;
  end;

implementation

uses
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Esquema,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Pureza,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor,
  MiGuguel.Semantica.PurezaRutinas;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;
  Nl = sLineBreak;
  SumaOriginal = '  Result := A + B;';

{ TDecisionPorCodigo }

constructor TDecisionPorCodigo.Create(const ARespuestaFija: string);
begin
  inherited Create;
  FRespuestaFija := ARespuestaFija;
end;

function TDecisionPorCodigo.NombreModelo: string;
begin
  Result := 'decision-por-codigo';
end;

function TDecisionPorCodigo.Elegir(const AEstado, AInstrucciones: string;
  const AOpciones: TArray<TOpcionDecision>): TEleccionDecision;
begin
  Inc(FLlamadas);
  Result.Confianza := 0.9;
  if FRespuestaFija <> '' then
    Result.Opcion := FRespuestaFija
  else if Pos('Inc(', AEstado) > 0 then
    Result.Opcion := 'efectos'
  else if Pos('FValor', AEstado) > 0 then
    Result.Opcion := 'lee_estado'
  else
  begin
    Result.Opcion := 'pura';
    Result.Confianza := 0.3;
  end;
end;

{ TTestsPurezaRutinas }

procedure TTestsPurezaRutinas.EscribirUnidad(const APrefijo, ACuerpoSuma: string);
begin
  TFile.WriteAllText(TPath.Combine(FRaiz, 'uContador.pas'), APrefijo +
    'unit uContador;' + Nl + 'interface' + Nl + 'type' + Nl + '  TContador = class' + Nl + '  private' + Nl +
    '    FValor: Integer;' + Nl + '  public' + Nl + '    function Valor: Integer;' + Nl + '    procedure Incrementar;' + Nl +
    '  end;' + Nl + 'function Suma(A, B: Integer): Integer;' + Nl + 'implementation' + Nl +
    'function Suma(A, B: Integer): Integer;' + Nl + 'begin' + Nl + ACuerpoSuma + Nl + 'end;' + Nl +
    'function TContador.Valor: Integer;' + Nl + 'begin' + Nl + '  Result := FValor;' + Nl + 'end;' + Nl +
    'procedure TContador.Incrementar;' + Nl + 'begin' + Nl + '  Inc(FValor);' + Nl + 'end;' + Nl + 'end.' + Nl,
    TEncoding.UTF8);
end;

procedure TTestsPurezaRutinas.Indexar;
var
  LMotor: TMotorIndexador;
begin
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, FTrabajo));
  finally
    LMotor.Free;
  end;
end;

procedure TTestsPurezaRutinas.Clasificar(const AProveedor: IProveedorDecision);
var
  LMotivo: string;
begin
  Assert.IsTrue(TClasificadorPureza.Iniciar(FTrabajo, 'pureza', AProveedor, 100, 0.55, LMotivo), LMotivo);
  Assert.IsTrue(TClasificadorPureza.Esperar(10000), 'termina');
end;

procedure TTestsPurezaRutinas.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-pureza-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'codigo');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
  FTrabajo := TRepositorioTrabajos.Crear(FConexion, 'pureza', FRaiz, ['pas'], [], MegaByte);
  EscribirUnidad('', SumaOriginal);
  Indexar;
end;

procedure TTestsPurezaRutinas.Limpiar;
begin
  TClasificadorPureza.Parar;
  TClasificadorPureza.Esperar(10000);
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsPurezaRutinas.SoloSeMandanLasRutinasConCuerpo;
var
  LCandidatas: TArray<TRutinaCandidata>;
  LReutilizadas, LOmitidas: Integer;
  LCandidata: TRutinaCandidata;
begin
  LCandidatas := TClasificadorPureza.Candidatas(FTrabajo, 100, LReutilizadas, LOmitidas);
  Assert.AreEqual(3, Integer(Length(LCandidatas)), 'Suma, Valor e Incrementar; no las declaraciones de la interfaz');
  Assert.AreEqual(0, LReutilizadas);
  Assert.AreEqual(0, LOmitidas);
  for LCandidata in LCandidatas do
  begin
    Assert.IsTrue(LCandidata.Codigo.TrimRight.EndsWith('end;'), LCandidata.Rutina + ': hasta su end;');
    Assert.AreEqual(64, Length(LCandidata.Hash), 'SHA-256 en hexadecimal');
  end;
  Assert.AreEqual(1, Integer(Length(TClasificadorPureza.Candidatas(FTrabajo, 1, LReutilizadas, LOmitidas))), 'el tope');
end;

procedure TTestsPurezaRutinas.ElProcesoClasificaYGuardaCadaRutina;
var
  LFalsa: TDecisionPorCodigo;
  LProveedor: IProveedorDecision;
  LInfo: TInfoPureza;
  LLista: TArray<TPurezaRutina>;
  LRutina: TPurezaRutina;
  LResumen: TArray<TCuentaPureza>;
  LClases: string;
begin
  LFalsa := TDecisionPorCodigo.Create;
  LProveedor := LFalsa;
  Clasificar(LProveedor);
  LInfo := TClasificadorPureza.Info;
  Assert.AreEqual('terminado', LInfo.Estado);
  Assert.AreEqual(3, LInfo.Previstas);
  Assert.AreEqual(3, LInfo.Hechas);
  Assert.AreEqual(1, LInfo.Dudosas, 'la de 0,3');
  Assert.AreEqual(3, LFalsa.Llamadas);
  LLista := TPurezaRutinas.Listar(FTrabajo, '', '', 50);
  Assert.AreEqual(3, Integer(Length(LLista)));
  LClases := '';
  for LRutina in LLista do
    LClases := LClases + LRutina.Clase + ';';
  Assert.AreEqual('pura;lee_estado;efectos;', LClases, 'Suma, Valor, Incrementar por linea');
  Assert.AreEqual('decision-por-codigo', LLista[0].Modelo);
  Assert.AreEqual(1, Integer(Length(TPurezaRutinas.Listar(FTrabajo, 'efectos', '', 50))), 'filtro por clase');
  Assert.AreEqual(3, Integer(Length(TPurezaRutinas.Listar(FTrabajo, '', 'uContador', 50))), 'filtro por unidad');
  Assert.AreEqual(0, Integer(Length(TPurezaRutinas.Listar(FTrabajo, '', 'otra', 50))));
  LResumen := TPurezaRutinas.Resumen(FTrabajo, 0.55);
  Assert.AreEqual(3, Integer(Length(LResumen)));
  Assert.AreEqual('pura', LResumen[0].Clase);
  Assert.AreEqual(1, LResumen[0].Dudosas);
end;

procedure TTestsPurezaRutinas.LoYaClasificadoNoSeVuelveAMandar;
var
  LFalsa: TDecisionPorCodigo;
  LProveedor: IProveedorDecision;
begin
  LFalsa := TDecisionPorCodigo.Create;
  LProveedor := LFalsa;
  Clasificar(LProveedor);
  Clasificar(LProveedor);
  Assert.AreEqual(0, TClasificadorPureza.Info.Previstas, 'nada pendiente');
  Assert.AreEqual(3, LFalsa.Llamadas, 'la segunda pasada no llama al modelo');
end;

procedure TTestsPurezaRutinas.UnaRutinaQueSoloSeMovioReutilizaSuClase;
var
  LFalsa: TDecisionPorCodigo;
  LProveedor: IProveedorDecision;
  LInfo: TInfoPureza;
  LLista: TArray<TPurezaRutina>;
begin
  LFalsa := TDecisionPorCodigo.Create;
  LProveedor := LFalsa;
  Clasificar(LProveedor);
  // Dos lineas de comentario arriba: todas las rutinas bajan dos lineas sin cambiar.
  EscribirUnidad('// uno' + Nl + '// dos' + Nl, SumaOriginal);
  Indexar;
  Clasificar(LProveedor);
  LInfo := TClasificadorPureza.Info;
  Assert.AreEqual(3, LInfo.Reutilizadas);
  Assert.AreEqual(0, LInfo.Previstas);
  Assert.AreEqual(3, LFalsa.Llamadas, 'sin llamadas nuevas');
  LLista := TPurezaRutinas.Listar(FTrabajo, '', '', 50);
  Assert.AreEqual(3, Integer(Length(LLista)), 'solo las de las lineas nuevas: las viejas ya no estan en el indice');
  Assert.AreEqual('pura', LLista[0].Clase);
end;

procedure TTestsPurezaRutinas.UnaRutinaQueCambiaSeReclasifica;
var
  LFalsa: TDecisionPorCodigo;
  LProveedor: IProveedorDecision;
begin
  LFalsa := TDecisionPorCodigo.Create;
  LProveedor := LFalsa;
  Clasificar(LProveedor);
  EscribirUnidad('', '  Result := A + B + 1;');
  Indexar;
  Clasificar(LProveedor);
  Assert.AreEqual(1, TClasificadorPureza.Info.Previstas, 'solo Suma cambio');
  Assert.AreEqual(4, LFalsa.Llamadas);
end;

procedure TTestsPurezaRutinas.UnaRespuestaQueNoEsUnaClaseNoSeGuarda;
var
  LProveedor: IProveedorDecision;
  LEleccion: TEleccionDecision;
begin
  LProveedor := TDecisionPorCodigo.Create('inventada');
  LEleccion := TClasificadorPureza.Clasificar(LProveedor, 'procedure X; begin end;');
  Assert.AreEqual('', LEleccion.Opcion);
  Clasificar(LProveedor);
  Assert.AreEqual(3, TClasificadorPureza.Info.Omitidas);
  Assert.AreEqual(0, TClasificadorPureza.Info.Hechas);
  Assert.AreEqual(0, Integer(Length(TPurezaRutinas.Listar(FTrabajo, '', '', 50))));
  LProveedor := TDecisionPorCodigo.Create(' Efectos ');
  Assert.AreEqual('efectos', TClasificadorPureza.Clasificar(LProveedor, 'x').Opcion, 'se normaliza');
end;

procedure TTestsPurezaRutinas.LaMigracionV47CreaLaTabla;
begin
  FConexion.ExecSQL('DROP TABLE pureza_rutinas');
  FConexion.ExecSQL('PRAGMA user_version = 46');
  TMigraciones.Aplicar(FConexion);
  Assert.AreEqual(Integer(VersionEsquemaActual), Integer(FConexion.ExecSQLScalar('PRAGMA user_version')));
  Assert.AreEqual(1, Integer(FConexion.ExecSQLScalar(
    'SELECT COUNT(*) FROM sqlite_master WHERE type = ''table'' AND name = ''pureza_rutinas''')));
  Assert.WillRaiseDescendant(
    procedure
    begin
      FConexion.ExecSQL('INSERT INTO pureza_rutinas (trabajo_id, ruta, rutina, linea, hash_codigo, clase, fecha) ' +
        'VALUES (?, ''r'', ''x'', 1, ''h'', ''otra'', ''hoy'')', [FTrabajo]);
    end, Exception, 'la clase tiene un CHECK');
end;

procedure TTestsPurezaRutinas.SinModeloNoArranca;
var
  LMotivo: string;
begin
  Assert.IsFalse(TClasificadorPureza.Iniciar(FTrabajo, 'pureza', nil, 10, 0.55, LMotivo));
  Assert.Contains(LMotivo, 'DecisionActiva');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsPurezaRutinas);

end.
