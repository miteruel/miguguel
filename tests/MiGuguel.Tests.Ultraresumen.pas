// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Ultraresumen;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro,
  MiGuguel.Semantica.Falso,
  MiGuguel.Semantica.Interfaces;

type
  /// <summary>Ultraresumen de carpetas: de abajo arriba, incremental, sin llamar al modelo si nada ha cambiado.</summary>
  /// <summary>Reindexar sin cambios no debe volver a pedir ningún resumen ni ultraresumen al modelo.</summary>
  [TestFixture]
  TTestsReindexarUltraresumen = class
  strict private
    FCarpeta: string;
    FId: Integer;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    procedure IndexarTrabajo;
    procedure ResumirTodo(AChat: IProveedorChat; out AUnidades, ACarpetas: Integer);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure ReindexarSinCambiosNoRehaceResumenes;
  end;

  [TestFixture]
  TTestsUltraresumen = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FId: Integer;
    FConexion: TFDConnection;
    FArchivoId: Integer;
    function CarpetaId(const ASubcarpeta: string): Integer;
    function Ultraresumen(const ASubcarpeta: string): string;
    function Generar(AChat: IProveedorChat): Integer;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure GeneraDeAbajoArriba;
    [Test] procedure SinCambiosNoLlamaAlModelo;
    [Test] procedure UnCambioSoloRehaceLoQueDependeDeEl;
    [Test] procedure ParecidoMideLasPalabrasComunes;
    [Test] procedure UnCambioMenorNoPideLaFraseAlModelo;
    [Test] procedure AvisaAlaSesionSuscritaCuandoCambia;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Datos.Buzon,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor,
  MiGuguel.Semantica.Resumenes,
  MiGuguel.Semantica.Ultraresumen;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsReindexarUltraresumen.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-reidx-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'raiz\sub'));
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'raiz\sub\a.pas'),
    'unit a;' + sLineBreak + 'interface' + sLineBreak + 'procedure Calcular;' + sLineBreak + 'implementation' +
    sLineBreak + 'procedure Calcular;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + 'end.' + sLineBreak);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
  FId := TRepositorioTrabajos.Crear(FConexion, 'reidx', TPath.Combine(FCarpeta, 'raiz'), ['pas'], [], 1024 * 1024);
end;

procedure TTestsReindexarUltraresumen.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsReindexarUltraresumen.IndexarTrabajo;
var
  LMotor: TMotorIndexador;
begin
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, FId));
  finally
    LMotor.Free;
  end;
end;

procedure TTestsReindexarUltraresumen.ResumirTodo(AChat: IProveedorChat; out AUnidades, ACarpetas: Integer);
begin
  AUnidades := TGeneradorResumenes.Generar(FConexion, AChat, FId, nil);
  ACarpetas := TGeneradorUltraresumen.Generar(FConexion, AChat, FId, nil);
end;

procedure TTestsReindexarUltraresumen.ReindexarSinCambiosNoRehaceResumenes;
var
  LFalso: TProveedorChatFalso;
  LChat: IProveedorChat;
  LUnidades, LCarpetas, LLlamadasAntes: Integer;
begin
  LFalso := TProveedorChatFalso.Create('Resumen de prueba.');
  LChat := LFalso;
  IndexarTrabajo;
  ResumirTodo(LChat, LUnidades, LCarpetas);
  Assert.AreEqual(1, LUnidades, 'una unidad resumida');
  Assert.AreEqual(2, LCarpetas, 'la subcarpeta y la raíz');

  LLlamadasAntes := LFalso.Llamadas;
  IndexarTrabajo;
  ResumirTodo(LChat, LUnidades, LCarpetas);
  Assert.AreEqual(0, LUnidades, 'la unidad no cambió: no se vuelve a resumir');
  Assert.AreEqual(0, LCarpetas, 'ninguna carpeta cambió: no se vuelve a resumir');
  Assert.AreEqual(LLlamadasAntes, LFalso.Llamadas, 'el modelo no se llama al reindexar sin cambios');
end;

procedure TTestsUltraresumen.Preparar;
var
  LConsulta: TFDQuery;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-ultra-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raiz');
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'sub'));
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FId := TRepositorioTrabajos.Crear(FConexion, 'codigo', FRaiz, ['pas'], [], 1024 * 1024);

  // Estructura: raíz > sub > a.pas, con el resumen de a.pas ya guardado (como lo deja la fase de unidades).
  FConexion.ExecSQL('INSERT INTO carpetas (trabajo_id, carpeta_padre_id, ruta, ruta_minusculas, nombre) ' +
    'VALUES (?, NULL, ?, ?, ?)', [FId, FRaiz, LowerCase(FRaiz), 'raiz']);
  FConexion.ExecSQL('INSERT INTO carpetas (trabajo_id, carpeta_padre_id, ruta, ruta_minusculas, nombre) ' +
    'VALUES (?, ?, ?, ?, ?)', [FId, CarpetaId(''), TPath.Combine(FRaiz, 'sub'), LowerCase(TPath.Combine(FRaiz, 'sub')), 'sub']);
  FConexion.ExecSQL('INSERT INTO archivos (trabajo_id, carpeta_id, ruta, ruta_minusculas, nombre, extension, tamano, ' +
    'fecha_modificacion) VALUES (?, ?, ?, ?, ?, ?, ?, ?)', [FId, CarpetaId('sub'), TPath.Combine(FRaiz, 'sub\a.pas'),
    LowerCase(TPath.Combine(FRaiz, 'sub\a.pas')), 'a.pas', 'pas', 10, '2026-01-01 00:00:00']);
  FConexion.ExecSQL('INSERT INTO resumenes (archivo_id, modelo, texto, hash, fecha) SELECT id, ?, ?, ?, ? FROM archivos ' +
    'WHERE nombre = ?', ['modelo', 'Calcula el total del pedido.', 'h1', '2026-01-01', 'a.pas']);
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.Open('SELECT id FROM archivos WHERE nombre = ?', ['a.pas']);
    FArchivoId := LConsulta.Fields[0].AsInteger;
  finally
    LConsulta.Free;
  end;
end;

procedure TTestsUltraresumen.Limpiar;
begin
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsUltraresumen.CarpetaId(const ASubcarpeta: string): Integer;
var
  LConsulta: TFDQuery;
  LRuta: string;
begin
  // Vacío = la raíz; cualquier otro valor = subcarpeta bajo la raíz.
  if ASubcarpeta = '' then
    LRuta := FRaiz
  else
    LRuta := TPath.Combine(FRaiz, ASubcarpeta);
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.Open('SELECT id FROM carpetas WHERE trabajo_id = ? AND ruta = ?', [FId, LRuta]);
    Result := LConsulta.Fields[0].AsInteger;
  finally
    LConsulta.Free;
  end;
end;

function TTestsUltraresumen.Ultraresumen(const ASubcarpeta: string): string;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.Open('SELECT texto FROM resumenes_carpetas WHERE carpeta_id = ?', [CarpetaId(ASubcarpeta)]);
    if LConsulta.Eof then
      Result := ''
    else
      Result := LConsulta.Fields[0].AsString;
  finally
    LConsulta.Free;
  end;
end;

function TTestsUltraresumen.Generar(AChat: IProveedorChat): Integer;
begin
  Result := TGeneradorUltraresumen.Generar(FConexion, AChat, FId, nil);
end;

procedure TTestsUltraresumen.GeneraDeAbajoArriba;
var
  LFalso: TProveedorChatFalso;
  LChat: IProveedorChat;
begin
  LFalso := TProveedorChatFalso.Create('Resumen de prueba.');
  LChat := LFalso;
  Assert.AreEqual(2, Generar(LChat), 'la subcarpeta y la raíz');
  Assert.AreEqual('Resumen de prueba.', Ultraresumen('sub'));
  Assert.AreEqual('Resumen de prueba.', Ultraresumen(''), 'la raíz queda con el resumen del trabajo');
  Assert.AreEqual('Resumen de prueba.', TGeneradorUltraresumen.Texto(CarpetaId('sub')), 'lo lee la vista de carpetas');
  Assert.AreEqual(2, LFalso.Llamadas);
end;

procedure TTestsUltraresumen.SinCambiosNoLlamaAlModelo;
var
  LFalso: TProveedorChatFalso;
  LChat: IProveedorChat;
begin
  LFalso := TProveedorChatFalso.Create('Resumen de prueba.');
  LChat := LFalso;
  Generar(LChat);
  Assert.AreEqual(0, Generar(LChat), 'segunda pasada sin cambios');
  Assert.AreEqual(2, LFalso.Llamadas, 'el modelo no se llama de nuevo');
end;

procedure TTestsUltraresumen.UnCambioSoloRehaceLoQueDependeDeEl;
var
  LFalso: TProveedorChatFalso;
  LChat: IProveedorChat;
  LFalsoNuevo: TProveedorChatFalso;
  LChatNuevo: IProveedorChat;
  LConsulta: TFDQuery;
begin
  LFalso := TProveedorChatFalso.Create('Resumen de prueba.');
  LChat := LFalso;
  Generar(LChat);
  FConexion.ExecSQL('UPDATE resumenes SET texto = ? WHERE archivo_id = ?', ['Calcula el total con IVA.', FArchivoId]);
  // Con otra respuesta del modelo: la subcarpeta cambia y la raíz, que la contiene, también.
  LFalsoNuevo := TProveedorChatFalso.Create('Resumen nuevo.');
  LChatNuevo := LFalsoNuevo;
  Assert.AreEqual(2, Generar(LChatNuevo), 'la subcarpeta y la raíz');
  // Cada una de las dos guarda su versión anterior en la historia.
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.Open('SELECT COUNT(*), MAX(texto) FROM resumenes_carpetas_historial WHERE carpeta_id = ?', [CarpetaId('sub')]);
    Assert.AreEqual(1, LConsulta.Fields[0].AsInteger, 'la versión anterior de la subcarpeta');
    Assert.AreEqual('Resumen de prueba.', LConsulta.Fields[1].AsString);
  finally
    LConsulta.Free;
  end;
  // Cuatro llamadas: resumen y frase de cambio, para la subcarpeta y para la raíz.
  Assert.AreEqual(4, LFalsoNuevo.Llamadas);
end;

procedure TTestsUltraresumen.ParecidoMideLasPalabrasComunes;
begin
  Assert.AreEqual(Double(1), TGeneradorUltraresumen.Parecido('', ''), 0.0001, 'dos vacíos son iguales');
  Assert.AreEqual(Double(1), TGeneradorUltraresumen.Parecido('Calcula el TOTAL.', 'calcula el total'), 0.0001,
    'sin distinguir mayúsculas ni puntuación');
  Assert.AreEqual(Double(0), TGeneradorUltraresumen.Parecido('uno dos', 'tres cuatro'), 0.0001);
  Assert.AreEqual(Double(0.5), TGeneradorUltraresumen.Parecido('a b c', 'b c d'), 0.0001, '2 comunes de 4 distintas');
end;

procedure TTestsUltraresumen.UnCambioMenorNoPideLaFraseAlModelo;
var
  LFalso, LFalsoNuevo: TProveedorChatFalso;
  LChat, LChatNuevo: IProveedorChat;
  LConsulta: TFDQuery;
begin
  LFalso := TProveedorChatFalso.Create('uno dos tres cuatro cinco seis siete ocho nueve diez.');
  LChat := LFalso;
  Generar(LChat);
  FConexion.ExecSQL('UPDATE resumenes SET texto = ? WHERE archivo_id = ?', ['Calcula el total con IVA.', FArchivoId]);
  // Una palabra más sobre diez: casi idéntico, así que solo se pide el resumen (dos carpetas), no la frase de cambio.
  LFalsoNuevo := TProveedorChatFalso.Create('uno dos tres cuatro cinco seis siete ocho nueve diez once.');
  LChatNuevo := LFalsoNuevo;
  Assert.AreEqual(2, Generar(LChatNuevo));
  Assert.AreEqual(2, LFalsoNuevo.Llamadas, 'sin llamadas para la frase de cambio');
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.Open('SELECT cambio FROM resumenes_carpetas_historial WHERE carpeta_id = ?', [CarpetaId('sub')]);
    Assert.IsTrue(LConsulta.Fields[0].AsString.StartsWith('Sin cambio relevante'), 'la historia lo anota como menor');
  finally
    LConsulta.Free;
  end;
end;

procedure TTestsUltraresumen.AvisaAlaSesionSuscritaCuandoCambia;
var
  LFalso, LFalsoNuevo: TProveedorChatFalso;
  LChat, LChatNuevo: IProveedorChat;
  LMensajes: TArray<TMensajeBuzon>;
begin
  LFalso := TProveedorChatFalso.Create('Resumen de prueba.');
  LChat := LFalso;
  Generar(LChat);
  FConexion.ExecSQL('INSERT INTO suscripciones_carpeta (sesion, carpeta_id) VALUES (?, ?)', ['ana', CarpetaId('sub')]);
  FConexion.ExecSQL('UPDATE resumenes SET texto = ? WHERE archivo_id = ?', ['Calcula el total con IVA.', FArchivoId]);
  // La frase de cambio del modelo es relevante: la suscriptora recibe un aviso; la raíz no está suscrita.
  LFalsoNuevo := TProveedorChatFalso.Create('Ahora calcula el IVA de cada factura.');
  LChatNuevo := LFalsoNuevo;
  Generar(LChatNuevo);
  LMensajes := TBuzon.Leer('ana', True);
  Assert.AreEqual(1, Integer(Length(LMensajes)), 'un aviso en el buzón de la sesión suscrita');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsUltraresumen);
  TDUnitX.RegisterTestFixture(TTestsReindexarUltraresumen);

end.
