// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Hallazgos;

// El indice de hallazgos por unidad: su almacen (huella, triaje, vigencia), el productor estatico sobre unidades de verdad
// indexadas, y el productor de IA con un modelo falso (parseo, comprobacion de la cita, topes, parada por error).

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro,
  MiGuguel.Semantica.Interfaces;

type
  /// <summary>Un modelo que siempre falla, para probar que el proceso se detiene sin perder lo guardado.</summary>
  TProveedorQueFalla = class(TInterfacedObject, IProveedorChat)
  public
    function NombreModelo: string;
    function Responder(const ASistema, APregunta: string): string;
  end;

  [TestFixture]
  TTestsHallazgosAlmacen = class
  strict private
    FCarpeta: string;
    FTrabajo: Integer;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure LaMigracionCreaLasTablas;
    [Test] procedure UnHallazgoNuevoQuedaPendienteYVigente;
    [Test] procedure ElDetectorFiltraLoQueSeClasifica;
    [Test] procedure LaHuellaNoDependeDeLaLineaNiDeLosEspacios;
    [Test] procedure ElTriajeSobreviveAlReanalisis;
    [Test] procedure LoQueYaNoSeDetectaDejaDeEstarVigente;
    [Test] procedure DosHallazgosIgualesEnUnArchivoSonDos;
    [Test] procedure MarcarValidaElEstadoYElId;
    [Test] procedure ListarOcultaLosFalsosPositivosYOrdenaPorGravedad;
    [Test] procedure ElResumenPorUnidadCuentaPorEstado;
    [Test] procedure SeRecuerdaConQueHashSeAnalizo;
    [Test] procedure ElResumenDeAnalisisDiceQueSeRevisoAunqueNoSalieraNada;
    [Test] procedure OlvidarElAnalisisDeUnaFamiliaNoTocaLaOtra;
    [Test] procedure DescartarUnTipoPasaSusPendientesAFalsoPositivo;
    [Test] procedure UnTipoDescartadoNuevoEntraComoFalsoPositivo;
    [Test] procedure RestaurarDevuelveSoloLoQueMarcoElTipo;
    [Test] procedure UnNombreDeTipoNoValidoNoSeDescarta;
  end;

  [TestFixture]
  TTestsHallazgosEstaticos = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    FTrabajo: Integer;
    procedure Escribir(const ANombre, ATexto: string);
    procedure Reindexar;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure VeLasExcepcionesVaciasLosBloquesComentadosYLaAridad;
    [Test] procedure ArreglarElCodigoLoDejaSinVigencia;
    [Test] procedure ElTextoSeGuardaEnEspanolYSeTraduceAlMostrarlo;
    [Test] procedure ElFalsoPositivoNoVuelveAlReanalizar;
    [Test] procedure UnaUnidadSinProblemasNoDejaHallazgos;
    [Test] procedure UnUsesSinUsarSaleEnLaLineaDelUses;
    [Test] procedure PararDesdeElPrincipioNoTocaNada;
    [Test] procedure ElAvanceSeInformaAntesDeCadaUnidad;
    [Test] procedure LoQueNoHaCambiadoNoSeVuelveAAnalizar;
    [Test] procedure UnaUnidadSinCambiosSeRevisaSiCambiaLaQueUsa;
    [Test] procedure EncolarAnalizaEnSegundoPlanoYNoPierdeElQueEspera;
    [Test] procedure LeeUnArchivoUtf8ConBomSinCambiarLosTextos;
    [Test] procedure LeeUnArchivoMezcladoComoAnsiSinFallar;
  end;

  [TestFixture]
  TTestsHallazgosIA = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    FTrabajo: Integer;
    procedure Escribir(const ANombre, ATexto: string);
    procedure Indexar;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure ParsearSacaElArrayDeUnaRespuestaConVallas;
    [Test] procedure ParsearNoSeFiaDeLoQueNoEsUnArray;
    [Test] procedure LaCitaSeLocalizaAunqueCambienLosEspaciosOLasMayusculas;
    [Test] procedure UnaCitaInventadaOMuyCortaNoSeLocaliza;
    [Test] procedure ConVariasCoincidenciasGanaLaMasCercanaALaLineaDicha;
    [Test] procedure SoloEntranLosHallazgosCuyaCitaExiste;
    [Test] procedure LaConfianzaAltaDelModeloSeRecorta;
    [Test] procedure UnaUnidadDemasiadoGrandeSeOmiteYSeAnota;
    [Test] procedure TrocearParteSinCortarLineasYConservaLosNumeros;
    [Test] procedure UnaUnidadGrandeSeRevisaPorTramos;
    [Test] procedure UnaUnidadOmitidaSeReintentaYUnaAnalizadaNo;
    [Test] procedure AlOlvidarLoAnalizadoSeVuelveAAnalizarTodo;
    [Test] procedure SeGuardaAlMasElTopeDeHallazgosPorUnidad;
    [Test] procedure ElPromptLlevaLasLineasNumeradasYElNombreDeLaUnidad;
    [Test] procedure ElProcesoSoloAnalizaLoQueCambioYRespetaElTope;
    [Test] procedure SiElModeloFallaElProcesoSeDetieneYConservaLoHecho;
    [Test] procedure SinModeloNoArranca;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.HallazgosEstaticos,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Hallazgos,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Semantica.Falso,
  MiGuguel.Semantica.HallazgosIA;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;
  Nl = sLineBreak;

function Nuevo(const AFuente, ATipo, ASeveridad: string; ALinea: Integer; const ACita: string): THallazgoNuevo;
begin
  Result.Fuente := AFuente;
  Result.Tipo := ATipo;
  Result.Severidad := ASeveridad;
  Result.Confianza := 'media';
  Result.Linea := ALinea;
  Result.Texto := 'texto de ' + ATipo;
  Result.Cita := ACita;
end;

procedure IniciarBase(const ACarpeta: string);
begin
  TDirectory.CreateDirectory(ACarpeta);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(ACarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
end;

function Cuantos(const AValores: TArray<THallazgoRegistro>): Integer;
begin
  Result := Integer(Length(AValores));
end;

{ TProveedorQueFalla }

function TProveedorQueFalla.NombreModelo: string;
begin
  Result := 'modelo-roto';
end;

function TProveedorQueFalla.Responder(const ASistema, APregunta: string): string;
begin
  raise Exception.Create('Ollama no responde');
end;

{ TTestsHallazgosAlmacen }

procedure TTestsHallazgosAlmacen.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-hallazgos-' + TGUID.NewGuid.ToString);
  IniciarBase(FCarpeta);
  FTrabajo := TRepositorioTrabajos.Crear(TFabricaConexiones.Conexion, 't', FCarpeta, ['pas'], [], MegaByte);
end;

procedure TTestsHallazgosAlmacen.Limpiar;
begin
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsHallazgosAlmacen.LaMigracionCreaLasTablas;
var
  LNombre: string;
begin
  for LNombre in ['hallazgos', 'hallazgos_analisis', 'tipos_hallazgo_descartados'] do
    Assert.AreEqual(1, Integer(TFabricaConexiones.Conexion.ExecSQLScalar(
      'SELECT COUNT(*) FROM sqlite_master WHERE type = ''table'' AND name = ?', [LNombre])), LNombre);
end;

procedure TTestsHallazgosAlmacen.ElDetectorFiltraLoQueSeClasifica;
var
  LLista: TArray<THallazgoRegistro>;
begin
  THallazgos.GuardarAnalisis(FTrabajo, 'c:\p\Dos.pas', 'estatico', 'h2', 'estatico', '',
    [Nuevo('estatico:excepcion_vacia', 'excepcion_vacia', 'aviso', 5, 'except end;'),
     Nuevo('estatico:aridad', 'aridad', 'aviso', 9, 'X := F(1);')]);
  Assert.AreEqual(2, THallazgos.CuantosPorClasificar(FTrabajo), 'sin detector: todos');
  Assert.AreEqual(1, THallazgos.CuantosPorClasificar(FTrabajo, 'excepcion_vacia'));
  Assert.AreEqual(0, THallazgos.CuantosPorClasificar(FTrabajo, 'nil_sin_comprobar'));
  LLista := THallazgos.PorClasificar(FTrabajo, 10, 'excepcion_vacia');
  Assert.AreEqual(1, Integer(Length(LLista)));
  Assert.AreEqual('excepcion_vacia', LLista[0].Tipo);
end;

procedure TTestsHallazgosAlmacen.UnHallazgoNuevoQuedaPendienteYVigente;
var
  LLista: TArray<THallazgoRegistro>;
  LFiltro: TFiltroHallazgos;
begin
  THallazgos.GuardarAnalisis(FTrabajo, 'c:\p\Uno.pas', 'estatico', 'h1', 'estatico', '',
    [Nuevo('estatico:aridad', 'aridad', 'aviso', 10, 'X := Suma(1);')]);
  LFiltro := Default(TFiltroHallazgos);
  LFiltro.TrabajoId := FTrabajo;
  LLista := THallazgos.Listar(LFiltro);
  Assert.AreEqual(1, Cuantos(LLista));
  Assert.AreEqual('Uno', LLista[0].Unidad);
  Assert.AreEqual('pendiente', LLista[0].Estado);
  Assert.IsTrue(LLista[0].Vigente);
  Assert.AreEqual('h1', LLista[0].HashArchivo);
  Assert.AreEqual('X := Suma(1);', LLista[0].Cita);
  Assert.AreEqual('estatico', LLista[0].Familia);
end;

procedure TTestsHallazgosAlmacen.LaHuellaNoDependeDeLaLineaNiDeLosEspacios;
begin
  Assert.AreEqual(THallazgos.Huella('estatico', 'aridad', 'C:\P\Uno.pas', 'X := Suma(1);', 1),
    THallazgos.Huella('estatico', 'aridad', 'c:\p\uno.pas', '  x :=   suma(1);  ', 1), 'mayusculas y espacios');
  Assert.AreNotEqual(THallazgos.Huella('estatico', 'aridad', 'a.pas', 'X', 1), THallazgos.Huella('estatico', 'aridad', 'a.pas', 'X', 2),
    'la segunda aparicion es otra');
  Assert.AreNotEqual(THallazgos.Huella('estatico', 'aridad', 'a.pas', 'X', 1), THallazgos.Huella('ia', 'aridad', 'a.pas', 'X', 1),
    'otra familia, otra huella');
end;

procedure TTestsHallazgosAlmacen.ElTriajeSobreviveAlReanalisis;
var
  LLista: TArray<THallazgoRegistro>;
  LFiltro: TFiltroHallazgos;
  LError: string;
begin
  THallazgos.GuardarAnalisis(FTrabajo, 'c:\p\Uno.pas', 'estatico', 'h1', 'estatico', '',
    [Nuevo('estatico:aridad', 'aridad', 'aviso', 10, 'X := Suma(1);')]);
  LFiltro := Default(TFiltroHallazgos);
  LFiltro.TrabajoId := FTrabajo;
  LLista := THallazgos.Listar(LFiltro);
  Assert.IsTrue(THallazgos.Marcar(LLista[0].Id, 'confirmado', 'lo he mirado', LError), LError);
  // El archivo cambia (otro hash) y la linea se desplaza: es el mismo hallazgo.
  THallazgos.GuardarAnalisis(FTrabajo, 'c:\p\Uno.pas', 'estatico', 'h2', 'estatico', '',
    [Nuevo('estatico:aridad', 'aridad', 'aviso', 25, 'X := Suma(1);')]);
  LLista := THallazgos.Listar(LFiltro);
  Assert.AreEqual(1, Cuantos(LLista), 'no se duplica');
  Assert.AreEqual('confirmado', LLista[0].Estado, 'conserva el triaje');
  Assert.AreEqual('lo he mirado', LLista[0].Nota);
  Assert.AreEqual(25, LLista[0].Linea, 'pero la linea se actualiza');
  Assert.AreEqual('h2', LLista[0].HashArchivo);
end;

procedure TTestsHallazgosAlmacen.LoQueYaNoSeDetectaDejaDeEstarVigente;
var
  LLista: TArray<THallazgoRegistro>;
  LFiltro: TFiltroHallazgos;
begin
  THallazgos.GuardarAnalisis(FTrabajo, 'c:\p\Uno.pas', 'estatico', 'h1', 'estatico', '',
    [Nuevo('estatico:aridad', 'aridad', 'aviso', 10, 'X := Suma(1);')]);
  THallazgos.GuardarAnalisis(FTrabajo, 'c:\p\Uno.pas', 'estatico', 'h2', 'estatico', '', nil);
  LFiltro := Default(TFiltroHallazgos);
  LFiltro.TrabajoId := FTrabajo;
  LLista := THallazgos.Listar(LFiltro);
  Assert.AreEqual(1, Cuantos(LLista), 'sigue en el historial');
  Assert.IsFalse(LLista[0].Vigente, 'pero ya no se detecta');
  LFiltro.SoloVigentes := True;
  Assert.AreEqual(0, Cuantos(THallazgos.Listar(LFiltro)));
  // Si vuelve a aparecer, vuelve a estar vigente.
  THallazgos.GuardarAnalisis(FTrabajo, 'c:\p\Uno.pas', 'estatico', 'h3', 'estatico', '',
    [Nuevo('estatico:aridad', 'aridad', 'aviso', 12, 'X := Suma(1);')]);
  Assert.AreEqual(1, Cuantos(THallazgos.Listar(LFiltro)));
  // Y analizar con otra familia no toca los de esta.
  THallazgos.GuardarAnalisis(FTrabajo, 'c:\p\Uno.pas', 'ia', 'h3', 'modelo', '', nil);
  Assert.AreEqual(1, Cuantos(THallazgos.Listar(LFiltro)), 'la IA no cierra lo estatico');
end;

procedure TTestsHallazgosAlmacen.DosHallazgosIgualesEnUnArchivoSonDos;
var
  LFiltro: TFiltroHallazgos;
begin
  THallazgos.GuardarAnalisis(FTrabajo, 'c:\p\Uno.pas', 'estatico', 'h1', 'estatico', '',
    [Nuevo('estatico:excepcion_vacia', 'excepcion_vacia', 'aviso', 10, 'except'),
     Nuevo('estatico:excepcion_vacia', 'excepcion_vacia', 'aviso', 40, 'except')]);
  LFiltro := Default(TFiltroHallazgos);
  LFiltro.TrabajoId := FTrabajo;
  Assert.AreEqual(2, Cuantos(THallazgos.Listar(LFiltro)));
  // Reanalizar lo mismo no los multiplica.
  THallazgos.GuardarAnalisis(FTrabajo, 'c:\p\Uno.pas', 'estatico', 'h1', 'estatico', '',
    [Nuevo('estatico:excepcion_vacia', 'excepcion_vacia', 'aviso', 10, 'except'),
     Nuevo('estatico:excepcion_vacia', 'excepcion_vacia', 'aviso', 40, 'except')]);
  Assert.AreEqual(2, Cuantos(THallazgos.Listar(LFiltro)));
end;

procedure TTestsHallazgosAlmacen.MarcarValidaElEstadoYElId;
var
  LError: string;
begin
  Assert.IsFalse(THallazgos.Marcar(1, 'inventado', '', LError));
  Assert.IsTrue(LError <> '');
  Assert.IsFalse(THallazgos.Marcar(99999, 'confirmado', '', LError));
  Assert.IsTrue(Pos('99999', LError) > 0, LError);
  Assert.IsTrue(THallazgos.EstadoValido('falso_positivo'));
  Assert.IsFalse(THallazgos.EstadoValido('resuelto'));
end;

procedure TTestsHallazgosAlmacen.ListarOcultaLosFalsosPositivosYOrdenaPorGravedad;
var
  LLista: TArray<THallazgoRegistro>;
  LFiltro: TFiltroHallazgos;
  LError: string;
begin
  THallazgos.GuardarAnalisis(FTrabajo, 'c:\p\Uno.pas', 'estatico', 'h1', 'estatico', '',
    [Nuevo('estatico:bloque_comentado', 'bloque_comentado', 'info', 5, '// a := 1;'),
     Nuevo('estatico:aridad', 'aridad', 'aviso', 10, 'X := Suma(1);'),
     Nuevo('ia:m', 'sql_concatenado', 'grave', 20, 'Q := ''x'' + Y;')]);
  LFiltro := Default(TFiltroHallazgos);
  LFiltro.TrabajoId := FTrabajo;
  LLista := THallazgos.Listar(LFiltro);
  Assert.AreEqual(3, Cuantos(LLista));
  Assert.AreEqual('grave', LLista[0].Severidad, 'lo grave primero');
  Assert.AreEqual('info', LLista[2].Severidad);
  Assert.IsTrue(THallazgos.Marcar(LLista[1].Id, 'falso_positivo', 'son comas dentro de una cadena', LError), LError);
  Assert.AreEqual(2, Cuantos(THallazgos.Listar(LFiltro)), 'un falso positivo no se lista por defecto');
  LFiltro.Estado := 'falso_positivo';
  Assert.AreEqual(1, Cuantos(THallazgos.Listar(LFiltro)), 'pero se puede pedir');
  LFiltro.Estado := '';
  LFiltro.Severidad := 'grave';
  Assert.AreEqual(1, Cuantos(THallazgos.Listar(LFiltro)));
  LFiltro.Severidad := '';
  LFiltro.Unidad := 'UNO';
  Assert.AreEqual(2, Cuantos(THallazgos.Listar(LFiltro)), 'la unidad se busca sin distinguir mayusculas');
  LFiltro.Unidad := 'otra';
  Assert.AreEqual(0, Cuantos(THallazgos.Listar(LFiltro)));
end;

procedure TTestsHallazgosAlmacen.ElResumenPorUnidadCuentaPorEstado;
var
  LResumen: TArray<TResumenUnidadHallazgos>;
  LFiltro: TFiltroHallazgos;
  LLista: TArray<THallazgoRegistro>;
  LHallazgo: THallazgoRegistro;
  LError: string;
begin
  THallazgos.GuardarAnalisis(FTrabajo, 'c:\p\Uno.pas', 'estatico', 'h1', 'estatico', '',
    [Nuevo('estatico:aridad', 'aridad', 'aviso', 10, 'a'),
     Nuevo('estatico:aridad', 'aridad', 'grave', 20, 'b'),
     Nuevo('estatico:aridad', 'aridad', 'aviso', 30, 'c')]);
  THallazgos.GuardarAnalisis(FTrabajo, 'c:\p\Dos.pas', 'estatico', 'h2', 'estatico', '',
    [Nuevo('estatico:aridad', 'aridad', 'aviso', 1, 'd')]);
  LFiltro := Default(TFiltroHallazgos);
  LFiltro.TrabajoId := FTrabajo;
  LLista := THallazgos.Listar(LFiltro);
  for LHallazgo in LLista do
    if LHallazgo.Cita = 'b' then
      THallazgos.Marcar(LHallazgo.Id, 'confirmado', '', LError)
    else if LHallazgo.Cita = 'a' then
      THallazgos.Marcar(LHallazgo.Id, 'falso_positivo', '', LError);
  LResumen := THallazgos.ResumenPorUnidad(FTrabajo);
  Assert.AreEqual(2, Integer(Length(LResumen)));
  Assert.AreEqual('Uno', LResumen[0].Unidad, 'la unidad con algo grave por mirar va primero');
  Assert.AreEqual(1, LResumen[0].Confirmados);
  Assert.AreEqual(1, LResumen[0].Pendientes);
  Assert.AreEqual(1, LResumen[0].FalsosPositivos);
  Assert.AreEqual(1, LResumen[1].Pendientes);
end;

procedure TTestsHallazgosAlmacen.SeRecuerdaConQueHashSeAnalizo;
var
  LHash, LModelo: string;
begin
  Assert.IsFalse(THallazgos.UltimoAnalisis(FTrabajo, 'c:\p\Uno.pas', 'ia', LHash, LModelo));
  THallazgos.GuardarAnalisis(FTrabajo, 'c:\p\Uno.pas', 'ia', 'abc', 'llama', '', nil);
  Assert.IsTrue(THallazgos.UltimoAnalisis(FTrabajo, 'c:\p\Uno.pas', 'ia', LHash, LModelo));
  Assert.AreEqual('abc', LHash);
  Assert.AreEqual('llama', LModelo);
  Assert.IsFalse(THallazgos.UltimoAnalisis(FTrabajo, 'c:\p\Uno.pas', 'estatico', LHash, LModelo), 'por familia');
end;

procedure TTestsHallazgosAlmacen.OlvidarElAnalisisDeUnaFamiliaNoTocaLaOtra;
var
  LFiltro: TFiltroHallazgos;
begin
  THallazgos.GuardarAnalisis(FTrabajo, 'c:\p\Uno.pas', 'estatico', 'h1', 'estatico', '', nil);
  THallazgos.GuardarAnalisis(FTrabajo, 'c:\p\Uno.pas', 'ia', 'h1', 'llama', '',
    [Nuevo('ia:llama', 'fuga', 'grave', 7, 'Q := X.Create;')]);
  THallazgos.GuardarAnalisis(FTrabajo, 'c:\p\Dos.pas', 'ia', 'h2', 'llama', 'omitido: demasiado grande', nil);
  Assert.IsTrue(THallazgos.AnalizadoCon(FTrabajo, 'c:\p\Uno.pas', 'ia', 'h1'));
  Assert.AreEqual(2, THallazgos.OlvidarAnalisis(FTrabajo, 'ia'), 'olvida los dos registros de ia');
  Assert.IsFalse(THallazgos.AnalizadoCon(FTrabajo, 'c:\p\Uno.pas', 'ia', 'h1'), 'ya no consta como analizado');
  Assert.AreEqual(0, THallazgos.ResumenAnalisis(FTrabajo, 'ia').Unidades);
  Assert.AreEqual(1, THallazgos.ResumenAnalisis(FTrabajo, 'estatico').Unidades, 'la otra familia no se toca');
  // Lo hallado y su triaje se conservan: solo se olvida que el archivo se analizo.
  LFiltro := Default(TFiltroHallazgos);
  LFiltro.TrabajoId := FTrabajo;
  LFiltro.Familia := 'ia';
  Assert.AreEqual(1, Cuantos(THallazgos.Listar(LFiltro)), 'el hallazgo sigue ahi');
  Assert.AreEqual(0, THallazgos.OlvidarAnalisis(FTrabajo, 'ia'), 'no queda nada que olvidar');
end;

procedure TTestsHallazgosAlmacen.ElResumenDeAnalisisDiceQueSeRevisoAunqueNoSalieraNada;
var
  LResumen: TResumenAnalisis;
begin
  LResumen := THallazgos.ResumenAnalisis(FTrabajo, 'estatico');
  Assert.AreEqual(0, LResumen.Unidades, 'nunca se ha analizado');
  Assert.AreEqual('', LResumen.Ultima);
  // Dos unidades revisadas sin ningun hallazgo, y una omitida por el modelo.
  THallazgos.GuardarAnalisis(FTrabajo, 'c:\p\Uno.pas', 'estatico', 'h1', 'estatico', '', nil);
  THallazgos.GuardarAnalisis(FTrabajo, 'c:\p\Dos.pas', 'estatico', 'h2', 'estatico', '', nil);
  THallazgos.GuardarAnalisis(FTrabajo, 'c:\p\Uno.pas', 'ia', 'h1', 'llama', 'omitido: demasiado grande', nil);
  LResumen := THallazgos.ResumenAnalisis(FTrabajo, 'estatico');
  Assert.AreEqual(2, LResumen.Unidades, 'sin hallazgos, pero revisadas');
  Assert.AreEqual(0, LResumen.Omitidas);
  Assert.IsTrue(LResumen.Ultima <> '', 'hay fecha');
  LResumen := THallazgos.ResumenAnalisis(FTrabajo, 'ia');
  Assert.AreEqual(1, LResumen.Unidades);
  Assert.AreEqual(1, LResumen.Omitidas);
  Assert.AreEqual('llama', LResumen.Modelo);
end;

{ Descarte por tipo }

procedure TTestsHallazgosAlmacen.DescartarUnTipoPasaSusPendientesAFalsoPositivo;
var
  LFiltro: TFiltroHallazgos;
  LAfectados: Integer;
  LTipos: TArray<string>;
begin
  THallazgos.GuardarAnalisis(FTrabajo, 'c:\p\Uno.pas', 'estatico', 'h1', 'estatico', '',
    [Nuevo('estatico:aridad', 'aridad', 'aviso', 10, 'X := Suma(1);'),
     Nuevo('estatico:aridad', 'aridad', 'aviso', 20, 'Y := Suma(2);'),
     Nuevo('estatico:excepcion_vacia', 'excepcion_vacia', 'aviso', 30, 'except')]);
  LTipos := THallazgos.TiposDelTrabajo(FTrabajo);
  Assert.AreEqual(2, Integer(Length(LTipos)), 'dos tipos en el trabajo');
  Assert.AreEqual('aridad', LTipos[0]);
  Assert.IsTrue(THallazgos.DescartarTipo('Aridad', LAfectados), 'el nombre se normaliza');
  Assert.AreEqual(2, LAfectados, 'dos pendientes de aridad');
  Assert.IsTrue(THallazgos.EstaDescartado('aridad'));
  Assert.IsFalse(THallazgos.EstaDescartado('excepcion_vacia'));
  LFiltro := Default(TFiltroHallazgos);
  LFiltro.TrabajoId := FTrabajo;
  Assert.AreEqual(1, Cuantos(THallazgos.Listar(LFiltro)), 'por mirar solo queda excepcion_vacia');
  LFiltro.Estado := 'falso_positivo';
  Assert.AreEqual(2, Cuantos(THallazgos.Listar(LFiltro)), 'los dos de aridad son falsos positivos');
end;

procedure TTestsHallazgosAlmacen.UnTipoDescartadoNuevoEntraComoFalsoPositivo;
var
  LFiltro: TFiltroHallazgos;
  LLista: TArray<THallazgoRegistro>;
  LAfectados: Integer;
begin
  Assert.IsTrue(THallazgos.DescartarTipo('aridad', LAfectados));
  Assert.AreEqual(0, LAfectados, 'todavia no hay ninguno');
  // Un análisis posterior detecta aridad otra vez: entra ya descartado.
  THallazgos.GuardarAnalisis(FTrabajo, 'c:\p\Uno.pas', 'estatico', 'h1', 'estatico', '',
    [Nuevo('estatico:aridad', 'aridad', 'aviso', 10, 'X := Suma(1);')]);
  LFiltro := Default(TFiltroHallazgos);
  LFiltro.TrabajoId := FTrabajo;
  Assert.AreEqual(0, Cuantos(THallazgos.Listar(LFiltro)), 'no sale como pendiente');
  LFiltro.Estado := 'falso_positivo';
  LLista := THallazgos.Listar(LFiltro);
  Assert.AreEqual(1, Integer(Length(LLista)), 'queda como falso positivo');
  Assert.AreEqual(THallazgos.NotaTipoDescartado, LLista[0].Nota);
end;

procedure TTestsHallazgosAlmacen.RestaurarDevuelveSoloLoQueMarcoElTipo;
var
  LFiltro: TFiltroHallazgos;
  LLista: TArray<THallazgoRegistro>;
  LAfectados: Integer;
  LError: string;
begin
  THallazgos.GuardarAnalisis(FTrabajo, 'c:\p\Uno.pas', 'estatico', 'h1', 'estatico', '',
    [Nuevo('estatico:aridad', 'aridad', 'aviso', 10, 'X := Suma(1);'),
     Nuevo('estatico:aridad', 'aridad', 'aviso', 20, 'Y := Suma(2);')]);
  LFiltro := Default(TFiltroHallazgos);
  LFiltro.TrabajoId := FTrabajo;
  LLista := THallazgos.Listar(LFiltro);
  // Uno lo marca una persona a mano antes del descarte; el descarte no lo toca al restaurar.
  Assert.IsTrue(THallazgos.Marcar(LLista[0].Id, 'falso_positivo', 'a mano', LError), LError);
  Assert.IsTrue(THallazgos.DescartarTipo('aridad', LAfectados));
  Assert.AreEqual(1, LAfectados, 'solo el que seguia pendiente');
  Assert.IsTrue(THallazgos.RestaurarTipo('aridad', LAfectados));
  Assert.AreEqual(1, LAfectados, 'vuelve a pendiente el que marco el tipo');
  Assert.IsFalse(THallazgos.EstaDescartado('aridad'));
  Assert.AreEqual(1, Cuantos(THallazgos.Listar(LFiltro)), 'por mirar: el restaurado');
  LFiltro.Estado := 'falso_positivo';
  LLista := THallazgos.Listar(LFiltro);
  Assert.AreEqual(1, Integer(Length(LLista)), 'el marcado a mano sigue como falso positivo');
  Assert.AreEqual('a mano', LLista[0].Nota);
end;

procedure TTestsHallazgosAlmacen.UnNombreDeTipoNoValidoNoSeDescarta;
var
  LAfectados: Integer;
begin
  Assert.IsFalse(THallazgos.DescartarTipo('', LAfectados));
  Assert.IsFalse(THallazgos.DescartarTipo('a b', LAfectados));
  Assert.IsFalse(THallazgos.DescartarTipo('x''; DROP TABLE hallazgos;--', LAfectados));
  Assert.IsFalse(THallazgos.RestaurarTipo('a-b', LAfectados));
  Assert.AreEqual(0, Integer(Length(THallazgos.TiposDescartados)));
end;

{ TTestsHallazgosEstaticos }

procedure TTestsHallazgosEstaticos.Escribir(const ANombre, ATexto: string);
begin
  TFile.WriteAllText(TPath.Combine(FRaiz, ANombre), ATexto, TEncoding.UTF8);
end;

procedure TTestsHallazgosEstaticos.Reindexar;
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

procedure TTestsHallazgosEstaticos.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-hallest-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raiz');
  TDirectory.CreateDirectory(FRaiz);
  IniciarBase(FCarpeta);
  FConexion := TFabricaConexiones.Conexion;
  FRegistro := CrearRegistroPorDefecto;
  Escribir('Mala.pas',
    'unit Mala;' + Nl + 'interface' + Nl + 'procedure Hazlo;' + Nl + 'implementation' + Nl + 'procedure Hazlo;' + Nl +
    'begin' + Nl + '  try' + Nl + '    Trabaja;' + Nl + '  except' + Nl + '  end;' + Nl + '  {' + Nl + '  A := 1;' + Nl +
    '  B := A + 2;' + Nl + '  Foo(A, B);' + Nl + '  }' + Nl + 'end;' + Nl + 'end.');
  Escribir('Suma.pas',
    'unit Suma;' + Nl + 'interface' + Nl + 'function Suma(A, B: Integer): Integer;' + Nl + 'implementation' + Nl +
    'function Suma(A, B: Integer): Integer;' + Nl + 'begin' + Nl + '  Result := A + B;' + Nl + 'end;' + Nl + 'end.');
  Escribir('Usa.pas',
    'unit Usa;' + Nl + 'interface' + Nl + 'implementation' + Nl + 'uses Suma;' + Nl + 'procedure Usa;' + Nl +
    'var X: Integer;' + Nl + 'begin' + Nl + '  X := Suma(1);' + Nl + 'end;' + Nl + 'end.');
  Escribir('Limpia.pas', 'unit Limpia;' + Nl + 'interface' + Nl + 'implementation' + Nl + 'end.');
  FTrabajo := TRepositorioTrabajos.Crear(FConexion, 'est', FRaiz, ['pas'], [], MegaByte);
  Reindexar;
end;

procedure TTestsHallazgosEstaticos.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsHallazgosEstaticos.VeLasExcepcionesVaciasLosBloquesComentadosYLaAridad;
var
  LResultado: TResultadoEstatico;
  LLista: TArray<THallazgoRegistro>;
  LFiltro: TFiltroHallazgos;
  LHallazgo: THallazgoRegistro;
  LTipos: string;
begin
  LResultado := THallazgosEstaticos.Recalcular(FTrabajo);
  Assert.AreEqual(4, LResultado.Archivos, 'las cuatro unidades');
  LFiltro := Default(TFiltroHallazgos);
  LFiltro.TrabajoId := FTrabajo;
  LLista := THallazgos.Listar(LFiltro);
  LTipos := '';
  for LHallazgo in LLista do
    LTipos := LTipos + LHallazgo.Unidad + ':' + LHallazgo.Tipo + ' ';
  Assert.IsTrue(LTipos.Contains('Mala:excepcion_vacia'), LTipos);
  Assert.IsTrue(LTipos.Contains('Mala:bloque_comentado'), LTipos);
  Assert.IsTrue(LTipos.Contains('Usa:aridad'), LTipos);
  Assert.IsFalse(LTipos.Contains('Limpia'), 'una unidad limpia no tiene nada');
  for LHallazgo in LLista do
    if LHallazgo.Tipo = 'aridad' then
    begin
      Assert.AreEqual('baja', LHallazgo.Confianza, 'aridad tiene un historial de falsos positivos');
      Assert.IsTrue(Pos('Suma(1)', LHallazgo.Cita) > 0, 'la cita es la linea real: ' + LHallazgo.Cita);
      Assert.IsTrue(LHallazgo.Linea > 0);
    end
    else if LHallazgo.Tipo = 'excepcion_vacia' then
      Assert.AreEqual('except', Trim(LHallazgo.Cita).ToLower.Replace(';', '').Trim, 'cita');
end;

procedure TTestsHallazgosEstaticos.ElTextoSeGuardaEnEspanolYSeTraduceAlMostrarlo;
var
  LFiltro: TFiltroHallazgos;
  LHallazgo: THallazgoRegistro;
  LMostrado: string;
  LVistos: Integer;
begin
  // La pasada corre en inglés y guarda en español: la siguiente compara con lo guardado, y un cambio de idioma no debe
  // parecer un cambio del código. Al mostrarlo, sale en inglés con sus datos.
  TIdioma.FijarCarpeta(TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), '..\idioma')));
  TIdioma.FijarHilo('en');
  try
    THallazgosEstaticos.Recalcular(FTrabajo);
    LFiltro := Default(TFiltroHallazgos);
    LFiltro.TrabajoId := FTrabajo;
    LVistos := 0;
    for LHallazgo in THallazgos.Listar(LFiltro) do
    begin
      LMostrado := THallazgosEstaticos.TextoParaMostrar(LHallazgo.Familia, LHallazgo.Texto);
      Assert.AreEqual(LHallazgo.Texto, THallazgosEstaticos.TextoParaMostrar(THallazgos.FamiliaIa, LHallazgo.Texto),
        'otra familia, tal cual');
      if LHallazgo.Tipo = 'aridad' then
      begin
        Assert.IsTrue(StartsText('Llamada a ', LHallazgo.Texto), 'guardado: ' + LHallazgo.Texto);
        Assert.IsTrue(StartsText('Call to ', LMostrado), 'mostrado: ' + LMostrado);
        Inc(LVistos);
      end
      else if LHallazgo.Tipo = 'bloque_comentado' then
      begin
        Assert.IsTrue(ContainsText(LHallazgo.Texto, 'líneas de código'), 'guardado: ' + LHallazgo.Texto);
        Assert.IsTrue(ContainsText(LMostrado, 'lines of code'), 'mostrado: ' + LMostrado);
        Inc(LVistos);
      end
      else if LHallazgo.Tipo = 'excepcion_vacia' then
      begin
        Assert.IsTrue(StartsText('except que no registra', LHallazgo.Texto), 'guardado: ' + LHallazgo.Texto);
        Assert.AreNotEqual(LHallazgo.Texto, LMostrado, 'mostrado en inglés');
        Inc(LVistos);
      end;
    end;
    Assert.IsTrue(LVistos >= 3, 'aridad, bloque comentado y excepción vacía');
  finally
    TIdioma.FijarHilo('');
    TIdioma.FijarCarpeta('');
  end;
  Assert.AreEqual('Otra cosa', THallazgosEstaticos.TextoParaMostrar(THallazgos.FamiliaEstatico, 'Otra cosa'),
    'en español, tal cual');
end;

procedure TTestsHallazgosEstaticos.ArreglarElCodigoLoDejaSinVigencia;
var
  LResultado: TResultadoEstatico;
  LFiltro: TFiltroHallazgos;
  LAntes: Integer;
begin
  LResultado := THallazgosEstaticos.Recalcular(FTrabajo);
  LAntes := LResultado.VigentesDespues;
  Assert.IsTrue(LAntes >= 3, 'hay al menos tres');
  // Se arregla la excepcion: ahora registra el error.
  Escribir('Mala.pas',
    'unit Mala;' + Nl + 'interface' + Nl + 'procedure Hazlo;' + Nl + 'implementation' + Nl + 'procedure Hazlo;' + Nl +
    'begin' + Nl + '  try' + Nl + '    Trabaja;' + Nl + '  except' + Nl + '    Registra;' + Nl + '  end;' + Nl + 'end;' + Nl + 'end.');
  Reindexar;
  LResultado := THallazgosEstaticos.Recalcular(FTrabajo);
  Assert.AreEqual(LAntes, LResultado.VigentesAntes);
  Assert.IsTrue(LResultado.VigentesDespues < LAntes, 'menos vigentes');
  LFiltro := Default(TFiltroHallazgos);
  LFiltro.TrabajoId := FTrabajo;
  LFiltro.SoloVigentes := True;
  LFiltro.Unidad := 'Mala';
  Assert.AreEqual(0, Cuantos(THallazgos.Listar(LFiltro)), 'la unidad arreglada queda limpia');
  LFiltro.SoloVigentes := False;
  Assert.IsTrue(Cuantos(THallazgos.Listar(LFiltro)) > 0, 'pero el historial sigue ahi');
end;

procedure TTestsHallazgosEstaticos.ElFalsoPositivoNoVuelveAlReanalizar;
var
  LFiltro: TFiltroHallazgos;
  LLista: TArray<THallazgoRegistro>;
  LError: string;
begin
  THallazgosEstaticos.Recalcular(FTrabajo);
  LFiltro := Default(TFiltroHallazgos);
  LFiltro.TrabajoId := FTrabajo;
  LFiltro.Unidad := 'Usa';
  LLista := THallazgos.Listar(LFiltro);
  Assert.AreEqual(1, Cuantos(LLista));
  Assert.IsTrue(THallazgos.Marcar(LLista[0].Id, 'falso_positivo', 'prueba', LError), LError);
  THallazgosEstaticos.Recalcular(FTrabajo);
  Assert.AreEqual(0, Cuantos(THallazgos.Listar(LFiltro)), 'no vuelve a salir como pendiente');
  LFiltro.Estado := 'falso_positivo';
  Assert.AreEqual(1, Cuantos(THallazgos.Listar(LFiltro)), 'y sigue siendo el mismo, no uno nuevo');
end;

procedure TTestsHallazgosEstaticos.UnUsesSinUsarSaleEnLaLineaDelUses;
var
  LFiltro: TFiltroHallazgos;
  LLista: TArray<THallazgoRegistro>;
  LHallazgo: THallazgoRegistro;
  LEncontrados: Integer;
begin
  // Sobra usa la unidad Sumar en el uses pero no llama a nada de ella: el hallazgo sale en la línea 4, la del uses.
  // (Sumar exporta Suma, no Sumar: un símbolo con el mismo nombre que su unidad cuenta como uso, ver la nota en UsesSinUsar.)
  Escribir('Sumar.pas', 'unit Sumar;' + Nl + 'interface' + Nl + 'function Suma(A, B: Integer): Integer;' + Nl +
    'implementation' + Nl + 'function Suma(A, B: Integer): Integer;' + Nl + 'begin' + Nl + '  Result := A + B;' + Nl +
    'end;' + Nl + 'end.');
  Escribir('Sobra.pas', 'unit Sobra;' + Nl + 'interface' + Nl + 'implementation' + Nl + 'uses Sumar;' + Nl +
    'procedure Nada;' + Nl + 'begin' + Nl + '  Writeln(1);' + Nl + 'end;' + Nl + 'end.');
  Reindexar;
  THallazgosEstaticos.Recalcular(FTrabajo);
  LFiltro := Default(TFiltroHallazgos);
  LFiltro.TrabajoId := FTrabajo;
  LFiltro.Unidad := 'Sobra';
  LLista := THallazgos.Listar(LFiltro);
  LEncontrados := 0;
  for LHallazgo in LLista do
    if LHallazgo.Tipo = 'uses_sin_usar' then
    begin
      Inc(LEncontrados);
      Assert.AreEqual(4, LHallazgo.Linea, 'la línea del uses');
      Assert.AreEqual('uses Sumar;', LHallazgo.Cita);
      Assert.AreEqual('info', LHallazgo.Severidad);
      Assert.IsTrue(LHallazgo.Texto.Contains('Suma'), LHallazgo.Texto);
    end;
  Assert.AreEqual(1, LEncontrados, 'una cláusula uses sin usar');
  // Usa sí usa Suma: no debe tener hallazgo de este tipo.
  LFiltro.Unidad := 'Usa';
  for LHallazgo in THallazgos.Listar(LFiltro) do
    Assert.AreNotEqual('uses_sin_usar', LHallazgo.Tipo, 'Usa llama a Suma');
end;

procedure TTestsHallazgosEstaticos.UnaUnidadSinProblemasNoDejaHallazgos;
var
  LFiltro: TFiltroHallazgos;
begin
  THallazgosEstaticos.Recalcular(FTrabajo);
  LFiltro := Default(TFiltroHallazgos);
  LFiltro.TrabajoId := FTrabajo;
  LFiltro.Unidad := 'Limpia';
  LFiltro.Estado := 'pendiente';
  Assert.AreEqual(0, Cuantos(THallazgos.Listar(LFiltro)));
end;

procedure TTestsHallazgosEstaticos.PararDesdeElPrincipioNoTocaNada;
var
  LAntes, LAvances: Integer;
  LResultado: TResultadoEstatico;
begin
  LAntes := THallazgosEstaticos.Recalcular(FTrabajo).VigentesDespues;
  LAvances := 0;
  LResultado := THallazgosEstaticos.RecalcularCon(FTrabajo,
    function: Boolean
    begin
      Result := True;
    end,
    procedure(AHechas, ATotal: Integer)
    begin
      Inc(LAvances);
    end);
  Assert.IsTrue(LResultado.Cancelado, 'se pidio parar desde el principio');
  Assert.AreEqual(0, LResultado.Archivos, 'no analizo ninguna unidad');
  Assert.AreEqual(LAntes, LResultado.VigentesDespues, 'lo que habia sigue igual');
  Assert.AreEqual(0, LAvances, 'sin unidades no hay avance');
end;

procedure TTestsHallazgosEstaticos.ElAvanceSeInformaAntesDeCadaUnidad;
var
  LResultado: TResultadoEstatico;
  LUltimoHechas, LUltimoTotal: Integer;
begin
  LUltimoHechas := -1;
  LUltimoTotal := -1;
  LResultado := THallazgosEstaticos.RecalcularCon(FTrabajo, nil,
    procedure(AHechas, ATotal: Integer)
    begin
      LUltimoHechas := AHechas;
      LUltimoTotal := ATotal;
    end);
  Assert.IsFalse(LResultado.Cancelado);
  Assert.AreEqual(4, LResultado.Archivos, 'las cuatro unidades');
  Assert.AreEqual(4, LUltimoTotal, 'el total previsto');
  Assert.AreEqual(3, LUltimoHechas, 'antes de la ultima quedaban tres hechas');
end;

procedure TTestsHallazgosEstaticos.LoQueNoHaCambiadoNoSeVuelveAAnalizar;
var
  LPrimera, LSegunda: TResultadoEstatico;
begin
  LPrimera := THallazgosEstaticos.Recalcular(FTrabajo);
  Assert.AreEqual(0, LPrimera.SinCambios, 'la primera vez se analizan todas');
  LSegunda := THallazgosEstaticos.Recalcular(FTrabajo);
  Assert.AreEqual(4, LSegunda.Archivos, 'siguen contando las cuatro unidades');
  Assert.AreEqual(4, LSegunda.SinCambios, 'ninguna ha cambiado: no se lee ninguna del disco');
  Assert.AreEqual(LPrimera.Hallazgos, LSegunda.Hallazgos, 'los hallazgos son los mismos');
  Assert.AreEqual(LPrimera.VigentesDespues, LSegunda.VigentesDespues, 'y siguen vigentes');
end;

procedure TTestsHallazgosEstaticos.UnaUnidadSinCambiosSeRevisaSiCambiaLaQueUsa;
var
  LResultado: TResultadoEstatico;
  LFiltro: TFiltroHallazgos;
begin
  THallazgosEstaticos.Recalcular(FTrabajo);
  LFiltro := Default(TFiltroHallazgos);
  LFiltro.TrabajoId := FTrabajo;
  LFiltro.SoloVigentes := True;
  LFiltro.Unidad := 'Usa';
  Assert.AreEqual(1, Cuantos(THallazgos.Listar(LFiltro)), 'Usa llama a Suma con un argumento y la firma pide dos');
  // Cambia la firma de Suma, no Usa.pas: la llamada de Usa pasa a cuadrar.
  Escribir('Suma.pas',
    'unit Suma;' + Nl + 'interface' + Nl + 'function Suma(A: Integer): Integer;' + Nl + 'implementation' + Nl +
    'function Suma(A: Integer): Integer;' + Nl + 'begin' + Nl + '  Result := A;' + Nl + 'end;' + Nl + 'end.');
  Reindexar;
  LResultado := THallazgosEstaticos.Recalcular(FTrabajo);
  Assert.AreEqual(2, LResultado.SinCambios, 'Mala y Limpia no cambian; Suma cambio y Usa pierde su hallazgo');
  Assert.AreEqual(0, Cuantos(THallazgos.Listar(LFiltro)), 'el hallazgo de Usa deja de estar vigente aunque Usa.pas sea el mismo');
end;

procedure TTestsHallazgosEstaticos.EncolarAnalizaEnSegundoPlanoYNoPierdeElQueEspera;
var
  LEstado: TEstadoAnalisisEstatico;
  LFiltro: TFiltroHallazgos;
begin
  // Dos seguidos, como dos indexaciones que acaban casi a la vez: el segundo espera al primero y tambien se hace.
  THallazgosEstaticosEnSegundoPlano.Encolar(FTrabajo);
  THallazgosEstaticosEnSegundoPlano.Encolar(FTrabajo);
  Assert.IsTrue(THallazgosEstaticosEnSegundoPlano.Esperar(20000), 'termina en su hilo');
  LEstado := THallazgosEstaticosEnSegundoPlano.Estado;
  Assert.AreEqual('terminado', LEstado.Estado, LEstado.Error);
  Assert.AreEqual(FTrabajo, LEstado.TrabajoId);
  Assert.AreEqual(4, LEstado.Hechas, 'las cuatro unidades');
  LFiltro := Default(TFiltroHallazgos);
  LFiltro.TrabajoId := FTrabajo;
  Assert.IsTrue(Cuantos(THallazgos.Listar(LFiltro)) >= 3, 'los hallazgos quedan guardados');
end;

procedure TTestsHallazgosEstaticos.LeeUnArchivoUtf8ConBomSinCambiarLosTextos;
var
  LRuta: string;
  LLineas: TArray<string>;
begin
  LRuta := TPath.Combine(TPath.GetTempPath, 'miguguel-leer-' + TGUID.NewGuid.ToString + '.pas');
  try
    // BOM UTF-8, con tilde y ñ, y saltos CRLF: sin línea vacía al final, como TFile.ReadAllLines.
    TFile.WriteAllText(LRuta, 'unit Año;' + #13#10 + 'fin' + #13#10, TEncoding.UTF8);
    LLineas := THallazgosEstaticos.LeerLineas(LRuta);
    Assert.AreEqual(2, Integer(Length(LLineas)));
    Assert.AreEqual('unit Año;', LLineas[0]);
    Assert.AreEqual('fin', LLineas[1]);
  finally
    if TFile.Exists(LRuta) then
      TFile.Delete(LRuta);
  end;
end;

procedure TTestsHallazgosEstaticos.LeeUnArchivoMezcladoComoAnsiSinFallar;
var
  LRuta: string;
  LLineas: TArray<string>;
begin
  LRuta := TPath.Combine(TPath.GetTempPath, 'miguguel-mezclado-' + TGUID.NewGuid.ToString + '.pas');
  try
    // Línea 1: UTF-8 válido («á» = C3 A1). Línea 2: «í» en ANSI (ED), que no es UTF-8 válido. Línea 3: «fin».
    TFile.WriteAllBytes(LRuta, TBytes.Create(Ord('u'), Ord('n'), $C3, $A1, $0D, $0A, Ord('v'), $ED, $0D, $0A,
      Ord('f'), Ord('i'), Ord('n'), $0D, $0A));
    LLineas := THallazgosEstaticos.LeerLineas(LRuta);
    Assert.AreEqual(3, Integer(Length(LLineas)), 'no falla y no pierde líneas');
    Assert.AreEqual('ví', LLineas[1], 'el byte ANSI sale como su letra (cp1252)');
    Assert.AreEqual('fin', LLineas[2]);
  finally
    if TFile.Exists(LRuta) then
      TFile.Delete(LRuta);
  end;
end;
{ TTestsHallazgosIA }

procedure TTestsHallazgosIA.Escribir(const ANombre, ATexto: string);
begin
  TFile.WriteAllText(TPath.Combine(FRaiz, ANombre), ATexto, TEncoding.UTF8);
end;

procedure TTestsHallazgosIA.Indexar;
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

procedure TTestsHallazgosIA.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-hallia-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raiz');
  TDirectory.CreateDirectory(FRaiz);
  IniciarBase(FCarpeta);
  FConexion := TFabricaConexiones.Conexion;
  FRegistro := CrearRegistroPorDefecto;
  Escribir('Uno.pas',
    'unit Uno;' + Nl + 'interface' + Nl + 'implementation' + Nl + 'procedure P;' + Nl + 'begin' + Nl +
    '  Datos := Consulta.Abrir(''SELECT * FROM t WHERE x = '' + Valor);' + Nl + '  Q.Free;' + Nl + 'end;' + Nl + 'end.');
  Escribir('Dos.pas', 'unit Dos;' + Nl + 'interface' + Nl + 'implementation' + Nl + 'end.');
  Escribir('Tres.pas', 'unit Tres;' + Nl + 'interface' + Nl + 'implementation' + Nl + 'end.');
  FTrabajo := TRepositorioTrabajos.Crear(FConexion, 'ia', FRaiz, ['pas'], [], MegaByte);
  Indexar;
end;

procedure TTestsHallazgosIA.Limpiar;
begin
  THallazgosIA.Parar;
  THallazgosIA.Esperar(10000);
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsHallazgosIA.ParsearSacaElArrayDeUnaRespuestaConVallas;
var
  LLista: TArray<THallazgoDeModelo>;
begin
  LLista := THallazgosIA.Parsear('Claro, aqui tienes:' + Nl + '```json' + Nl +
    '[{"linea": 6, "tipo": "SQL concatenado", "severidad": "grave", "confianza": "media", "texto": "arma SQL con texto", ' +
    '"cita": "Consulta.Abrir(x)"}, {"linea": "9", "tipo": "x", "texto": "otro", "cita": "Q.Free;"}]' + Nl + '```' + Nl + 'Espero que sirva.');
  Assert.AreEqual(2, Integer(Length(LLista)));
  Assert.AreEqual(6, LLista[0].Linea);
  Assert.AreEqual('grave', LLista[0].Severidad);
  Assert.AreEqual(9, LLista[1].Linea, 'la linea puede venir como texto');
  Assert.AreEqual('Q.Free;', LLista[1].Cita);
end;

procedure TTestsHallazgosIA.ParsearNoSeFiaDeLoQueNoEsUnArray;
begin
  Assert.AreEqual(0, Integer(Length(THallazgosIA.Parsear(''))));
  Assert.AreEqual(0, Integer(Length(THallazgosIA.Parsear('No veo errores.'))));
  Assert.AreEqual(0, Integer(Length(THallazgosIA.Parsear('[esto no es json'))));
  Assert.AreEqual(0, Integer(Length(THallazgosIA.Parsear('{"linea": 3}'))), 'un objeto suelto no es una lista');
  Assert.AreEqual(0, Integer(Length(THallazgosIA.Parsear('[]'))));
  Assert.AreEqual(0, Integer(Length(THallazgosIA.Parsear('[1, "dos", null]'))), 'elementos que no son objetos se ignoran');
end;

procedure TTestsHallazgosIA.LaCitaSeLocalizaAunqueCambienLosEspaciosOLasMayusculas;
var
  LLineas: TArray<string>;
  LLinea: Integer;
begin
  LLineas := ['begin', '    Datos   :=  Consulta.Abrir(X);', 'end;'];
  Assert.IsTrue(THallazgosIA.LocalizarCita(LLineas, 'datos := consulta.abrir(x);', 0, LLinea));
  Assert.AreEqual(2, LLinea);
  Assert.IsTrue(THallazgosIA.LocalizarCita(LLineas, 'Consulta.Abrir', 99, LLinea), 'una parte de la linea vale');
  Assert.AreEqual(2, LLinea);
end;

procedure TTestsHallazgosIA.UnaCitaInventadaOMuyCortaNoSeLocaliza;
var
  LLineas: TArray<string>;
  LLinea: Integer;
begin
  LLineas := ['begin', '  Datos := Consulta.Abrir(X);', 'end;'];
  Assert.IsFalse(THallazgosIA.LocalizarCita(LLineas, 'Conexion.Free;', 2, LLinea), 'no esta en el archivo');
  Assert.IsFalse(THallazgosIA.LocalizarCita(LLineas, 'end;', 3, LLinea), 'demasiado corta: no prueba nada');
  Assert.IsFalse(THallazgosIA.LocalizarCita(LLineas, '', 1, LLinea));
  Assert.IsFalse(THallazgosIA.LocalizarCita(nil, 'Datos := Consulta', 1, LLinea));
end;

procedure TTestsHallazgosIA.ConVariasCoincidenciasGanaLaMasCercanaALaLineaDicha;
var
  LLineas: TArray<string>;
  LLinea: Integer;
begin
  LLineas := ['  Q.Free;', 'x', 'y', 'z', '  Q.Free;', 'w', 'v', 'u', '  Q.Free;'];
  Assert.IsTrue(THallazgosIA.LocalizarCita(LLineas, 'Q.Free;', 5, LLinea));
  Assert.AreEqual(5, LLinea);
  Assert.IsTrue(THallazgosIA.LocalizarCita(LLineas, 'Q.Free;', 8, LLinea));
  Assert.AreEqual(9, LLinea, 'la mas cercana a la que dijo el modelo');
end;

procedure TTestsHallazgosIA.SoloEntranLosHallazgosCuyaCitaExiste;
var
  LProveedor: IProveedorChat;
  LGuardados, LDescartados: Integer;
  LFiltro: TFiltroHallazgos;
  LLista: TArray<THallazgoRegistro>;
begin
  LProveedor := TProveedorChatFalso.Create(
    '[{"linea": 6, "tipo": "SQL concatenado", "severidad": "grave", "confianza": "media", "texto": "arma SQL con texto", ' +
    '"cita": "Consulta.Abrir(''SELECT * FROM t WHERE x = '' + Valor)"},' +
    '{"linea": 7, "tipo": "fuga", "severidad": "aviso", "texto": "inventado", "cita": "Conexion.Cerrar;"},' +
    '{"linea": 7, "tipo": "fuga", "severidad": "aviso", "texto": "", "cita": "Q.Free;"}]');
  Assert.AreEqual('', THallazgosIA.AnalizarUnidad(LProveedor, FTrabajo, TPath.Combine(FRaiz, 'Uno.pas'), 'h', 20000, LGuardados,
    LDescartados));
  Assert.AreEqual(1, LGuardados, 'solo el que tiene cita real y texto');
  Assert.AreEqual(2, LDescartados, 'el inventado y el que no explica nada');
  LFiltro := Default(TFiltroHallazgos);
  LFiltro.TrabajoId := FTrabajo;
  LLista := THallazgos.Listar(LFiltro);
  Assert.AreEqual(1, Cuantos(LLista));
  Assert.AreEqual('ia', LLista[0].Familia);
  Assert.AreEqual('ia:chat-falso', LLista[0].Fuente);
  Assert.AreEqual('sql_concatenado', LLista[0].Tipo, 'el tipo se normaliza');
  Assert.AreEqual(6, LLista[0].Linea, 'la linea es la de verdad');
  Assert.IsTrue(Pos('SELECT * FROM t', LLista[0].Cita) > 0, 'la cita es la linea del archivo: ' + LLista[0].Cita);
end;

procedure TTestsHallazgosIA.LaConfianzaAltaDelModeloSeRecorta;
var
  LProveedor: IProveedorChat;
  LGuardados, LDescartados: Integer;
  LFiltro: TFiltroHallazgos;
  LLista: TArray<THallazgoRegistro>;
begin
  LProveedor := TProveedorChatFalso.Create(
    '[{"linea": 7, "tipo": "x", "severidad": "terrible", "confianza": "alta", "texto": "seguro", "cita": "Q.Free;"}]');
  THallazgosIA.AnalizarUnidad(LProveedor, FTrabajo, TPath.Combine(FRaiz, 'Uno.pas'), 'h', 20000, LGuardados, LDescartados);
  LFiltro := Default(TFiltroHallazgos);
  LFiltro.TrabajoId := FTrabajo;
  LLista := THallazgos.Listar(LFiltro);
  Assert.AreEqual(1, Cuantos(LLista));
  Assert.AreEqual('baja', LLista[0].Confianza, 'un modelo no se da a si mismo alta');
  Assert.AreEqual('aviso', LLista[0].Severidad, 'una gravedad inventada pasa a aviso');
end;

procedure TTestsHallazgosIA.UnaUnidadDemasiadoGrandeSeOmiteYSeAnota;
var
  LProveedor: TProveedorChatFalso;
  LRef: IProveedorChat;
  LGuardados, LDescartados: Integer;
  LResultado, LHash, LModelo: string;
begin
  LProveedor := TProveedorChatFalso.Create('[]');
  LRef := LProveedor;
  LResultado := THallazgosIA.AnalizarUnidad(LRef, FTrabajo, TPath.Combine(FRaiz, 'Uno.pas'), 'hg', 12, LGuardados, LDescartados);
  Assert.IsTrue(LResultado.StartsWith('omitido: demasiado grande'), LResultado);
  Assert.AreEqual(0, LProveedor.Llamadas, 'ni siquiera se llama al modelo');
  Assert.IsTrue(THallazgos.UltimoAnalisis(FTrabajo, TPath.Combine(FRaiz, 'Uno.pas'), 'ia', LHash, LModelo), 'queda anotado');
  Assert.AreEqual('hg', LHash, 'para no intentarlo otra vez mientras no cambie');
end;

procedure TTestsHallazgosIA.TrocearParteSinCortarLineasYConservaLosNumeros;
var
  LTrozos: TArray<TTrozoCodigo>;
  LLineas: TArray<string>;
begin
  LLineas := ['aaaaaaaaaa', 'bbbbbbbbbb', 'cccccccccc', 'dddddddddd'];
  LTrozos := THallazgosIA.Trocear(LLineas, 36);
  Assert.AreEqual(2, Integer(Length(LTrozos)), 'dos lineas numeradas por tramo');
  Assert.AreEqual(1, LTrozos[0].Inicio);
  Assert.AreEqual(2, LTrozos[0].Fin);
  Assert.AreEqual(3, LTrozos[1].Inicio);
  Assert.AreEqual(4, LTrozos[1].Fin);
  Assert.IsTrue(LTrozos[1].Texto.StartsWith('3: cccccccccc'), LTrozos[1].Texto);
  Assert.AreEqual(1, Integer(Length(THallazgosIA.Trocear(LLineas, 20000))), 'cabe en uno');
  Assert.AreEqual(0, Integer(Length(THallazgosIA.Trocear(nil, 20000))), 'sin lineas, sin tramos');
end;

procedure TTestsHallazgosIA.UnaUnidadGrandeSeRevisaPorTramos;
var
  LProveedor: TProveedorChatFalso;
  LRef: IProveedorChat;
  LGuardados, LDescartados: Integer;
  LResultado: string;
begin
  LProveedor := TProveedorChatFalso.Create(
    '[{"linea": 6, "tipo": "sql", "severidad": "grave", "confianza": "media", "texto": "arma SQL", ' +
    '"cita": "Consulta.Abrir(''SELECT * FROM t WHERE x = '' + Valor)"}]');
  LRef := LProveedor;
  LResultado := THallazgosIA.AnalizarUnidad(LRef, FTrabajo, TPath.Combine(FRaiz, 'Uno.pas'), 'ht', 90, LGuardados, LDescartados);
  Assert.AreEqual('', LResultado, 'se analiza, no se omite');
  Assert.IsTrue(LProveedor.Llamadas > 1, 'varias llamadas, una por tramo');
  Assert.IsTrue(LProveedor.Llamadas <= THallazgosIA.MaxTrozos);
  Assert.IsTrue(Pos('solo este tramo', LProveedor.UltimoUsuario) > 0, 'el prompt dice que es un tramo');
  Assert.IsTrue(LGuardados >= 1, 'el hallazgo se guarda');
  Assert.IsTrue(LGuardados <= THallazgosIA.MaxPorUnidad);
end;

procedure TTestsHallazgosIA.UnaUnidadOmitidaSeReintentaYUnaAnalizadaNo;
var
  LProveedor: TProveedorChatFalso;
  LRef: IProveedorChat;
  LMotivo: string;
begin
  LProveedor := TProveedorChatFalso.Create('[]');
  LRef := LProveedor;
  // Con un tope diminuto Uno.pas (9 lineas) necesita mas tramos de los permitidos y se omite; Dos y Tres (4 lineas) no.
  Assert.IsTrue(THallazgosIA.Iniciar(FTrabajo, 'ia', LRef, 10, 12, LMotivo), LMotivo);
  Assert.IsTrue(THallazgosIA.Esperar(30000));
  Assert.AreEqual(3, THallazgosIA.Info.Previstas);
  Assert.AreEqual(1, THallazgosIA.Info.Omitidas, 'solo Uno.pas');
  // Con un tope normal se reintenta la omitida: omitir no es haber analizado.
  Assert.IsTrue(THallazgosIA.Iniciar(FTrabajo, 'ia', LRef, 10, 20000, LMotivo), LMotivo);
  Assert.IsTrue(THallazgosIA.Esperar(30000));
  Assert.AreEqual(1, THallazgosIA.Info.Previstas, 'la omitida vuelve a ser candidata');
  Assert.AreEqual(0, THallazgosIA.Info.Omitidas);
  // Ya analizadas de verdad, no se repiten.
  Assert.IsTrue(THallazgosIA.Iniciar(FTrabajo, 'ia', LRef, 10, 20000, LMotivo), LMotivo);
  Assert.IsTrue(THallazgosIA.Esperar(30000));
  Assert.AreEqual(0, THallazgosIA.Info.Previstas);
end;

procedure TTestsHallazgosIA.AlOlvidarLoAnalizadoSeVuelveAAnalizarTodo;
var
  LProveedor: TProveedorChatFalso;
  LRef: IProveedorChat;
  LMotivo: string;
begin
  LProveedor := TProveedorChatFalso.Create('[]');
  LRef := LProveedor;
  Assert.IsTrue(THallazgosIA.Iniciar(FTrabajo, 'ia', LRef, 10, 20000, LMotivo), LMotivo);
  Assert.IsTrue(THallazgosIA.Esperar(30000));
  Assert.AreEqual(3, THallazgosIA.Info.Previstas);
  Assert.IsTrue(THallazgosIA.Iniciar(FTrabajo, 'ia', LRef, 10, 20000, LMotivo), LMotivo);
  Assert.IsTrue(THallazgosIA.Esperar(30000));
  Assert.AreEqual(0, THallazgosIA.Info.Previstas, 'ya analizadas: no se repiten');
  Assert.AreEqual(3, THallazgos.OlvidarAnalisis(FTrabajo, 'ia'));
  Assert.IsTrue(THallazgosIA.Iniciar(FTrabajo, 'ia', LRef, 10, 20000, LMotivo), LMotivo);
  Assert.IsTrue(THallazgosIA.Esperar(30000));
  Assert.AreEqual(3, THallazgosIA.Info.Previstas, 'tras olvidar, otra vez las tres');
end;

procedure TTestsHallazgosIA.SeGuardaAlMasElTopeDeHallazgosPorUnidad;
var
  LProveedor: IProveedorChat;
  LRespuesta: string;
  I, LGuardados, LDescartados: Integer;
begin
  LRespuesta := '[';
  for I := 1 to 12 do
    LRespuesta := LRespuesta + IfThen(I > 1, ',', '') + '{"linea": 6, "tipo": "t' + IntToStr(I) + '", "severidad": "aviso", ' +
      '"texto": "algo", "cita": "Consulta.Abrir"}';
  LRespuesta := LRespuesta + ']';
  LProveedor := TProveedorChatFalso.Create(LRespuesta);
  THallazgosIA.AnalizarUnidad(LProveedor, FTrabajo, TPath.Combine(FRaiz, 'Uno.pas'), 'h', 20000, LGuardados, LDescartados);
  Assert.AreEqual(THallazgosIA.MaxPorUnidad, LGuardados);
  Assert.AreEqual(12 - THallazgosIA.MaxPorUnidad, LDescartados, 'un modelo que lista doce cosas inventa');
end;

procedure TTestsHallazgosIA.ElPromptLlevaLasLineasNumeradasYElNombreDeLaUnidad;
var
  LProveedor: TProveedorChatFalso;
  LRef: IProveedorChat;
  LGuardados, LDescartados: Integer;
begin
  LProveedor := TProveedorChatFalso.Create('[]');
  LRef := LProveedor;
  THallazgosIA.AnalizarUnidad(LRef, FTrabajo, TPath.Combine(FRaiz, 'Uno.pas'), 'h', 20000, LGuardados, LDescartados);
  Assert.IsTrue(Pos('Unidad: Uno', LProveedor.UltimoUsuario) > 0, LProveedor.UltimoUsuario);
  Assert.IsTrue(Pos('1: unit Uno;', LProveedor.UltimoUsuario) > 0, 'lineas numeradas');
  Assert.IsTrue(Pos('JSON', LProveedor.UltimoSistema) > 0, 'el prompt pide JSON');
  Assert.IsTrue(Pos('cita', LProveedor.UltimoSistema) > 0, 'y una cita literal');
end;

procedure TTestsHallazgosIA.ElProcesoSoloAnalizaLoQueCambioYRespetaElTope;
var
  LProveedor: TProveedorChatFalso;
  LRef: IProveedorChat;
  LInfo: TInfoProcesoHallazgosIA;
  LMotivo: string;
begin
  LProveedor := TProveedorChatFalso.Create('[]');
  LRef := LProveedor;
  Assert.IsTrue(THallazgosIA.Iniciar(FTrabajo, 'ia', LRef, 2, 20000, LMotivo), LMotivo);
  Assert.IsTrue(THallazgosIA.Esperar(30000), 'termino');
  LInfo := THallazgosIA.Info;
  Assert.AreEqual('terminado', LInfo.Estado, LInfo.Error);
  Assert.AreEqual(2, LInfo.Previstas, 'el tope de unidades');
  Assert.AreEqual(2, LInfo.Hechas);
  Assert.AreEqual(2, LProveedor.Llamadas);
  // Segunda pasada: solo queda la tercera.
  Assert.IsTrue(THallazgosIA.Iniciar(FTrabajo, 'ia', LRef, 10, 20000, LMotivo), LMotivo);
  Assert.IsTrue(THallazgosIA.Esperar(30000));
  LInfo := THallazgosIA.Info;
  Assert.AreEqual(1, LInfo.Previstas, 'las dos primeras no han cambiado: no se repiten');
  Assert.AreEqual(3, LProveedor.Llamadas);
  // Tercera: no queda nada.
  Assert.IsTrue(THallazgosIA.Iniciar(FTrabajo, 'ia', LRef, 10, 20000, LMotivo), LMotivo);
  Assert.IsTrue(THallazgosIA.Esperar(30000));
  Assert.AreEqual(0, THallazgosIA.Info.Previstas);
  // Una unidad que cambia se vuelve a analizar, y solo esa.
  Escribir('Dos.pas', 'unit Dos;' + Nl + 'interface' + Nl + 'implementation' + Nl + '// cambiado' + Nl + 'end.');
  Indexar;
  Assert.IsTrue(THallazgosIA.Iniciar(FTrabajo, 'ia', LRef, 10, 20000, LMotivo), LMotivo);
  Assert.IsTrue(THallazgosIA.Esperar(30000));
  Assert.AreEqual(1, THallazgosIA.Info.Previstas);
  Assert.AreEqual(4, LProveedor.Llamadas);
end;

procedure TTestsHallazgosIA.SiElModeloFallaElProcesoSeDetieneYConservaLoHecho;
var
  LProveedor: IProveedorChat;
  LInfo: TInfoProcesoHallazgosIA;
  LMotivo: string;
begin
  LProveedor := TProveedorQueFalla.Create;
  Assert.IsTrue(THallazgosIA.Iniciar(FTrabajo, 'ia', LProveedor, 5, 20000, LMotivo), LMotivo);
  Assert.IsTrue(THallazgosIA.Esperar(30000));
  LInfo := THallazgosIA.Info;
  Assert.AreEqual('detenido', LInfo.Estado);
  Assert.IsTrue(Pos('Ollama no responde', LInfo.Error) > 0, LInfo.Error);
  Assert.AreEqual(0, LInfo.Hechas, 'no cuenta como hecha la que fallo');
  // Un modelo que funciona retoma: nada quedo marcado como analizado.
  LProveedor := TProveedorChatFalso.Create('[]');
  Assert.IsTrue(THallazgosIA.Iniciar(FTrabajo, 'ia', LProveedor, 5, 20000, LMotivo), LMotivo);
  Assert.IsTrue(THallazgosIA.Esperar(30000));
  Assert.AreEqual(3, THallazgosIA.Info.Previstas);
  Assert.AreEqual('terminado', THallazgosIA.Info.Estado);
end;

procedure TTestsHallazgosIA.SinModeloNoArranca;
var
  LMotivo: string;
begin
  Assert.IsFalse(THallazgosIA.Iniciar(FTrabajo, 'ia', nil, 5, 20000, LMotivo));
  Assert.IsTrue(Pos('SemanticaActiva', LMotivo) > 0, LMotivo);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsHallazgosAlmacen);
  TDUnitX.RegisterTestFixture(TTestsHallazgosEstaticos);
  TDUnitX.RegisterTestFixture(TTestsHallazgosIA);

end.
