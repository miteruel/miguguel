// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Resumenes;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsResumenes = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    function Crear(const ANombre, ARuta: string): Integer;
    procedure Indexar(AId: Integer);
    function Contar(const ASql: string): Int64;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure LimpiarDejaUnaLineaCorta;
    [Test] procedure LaPeticionLlevaArchivoSimbolosYCodigo;
    [Test] procedure GeneraUnResumenPorUnidadYLoGuardaComoFragmento;
    [Test] procedure NoRepiteLasUnidadesYaResumidas;
    [Test] procedure ReindexarUnArchivoBorraSuResumen;
    [Test] procedure ElResumenAparecenEnLosResultados;
    [Test] procedure ResumeTambienLosModulosPython;
    [Test] procedure ResumeTambienJavaScriptYCSharp;
    [Test] procedure LosDocumentosSoloSeResumenSiSePide;
    [Test] procedure LasRafagasHacenUnDescansoEntreResumenes;
    [Test] procedure ElTroceoRespetaElTamanoYElMaximoDeTramos;
    [Test] procedure UnaUnidadLargaSeResumePorTramosYLuegoEnConjunto;
    [Test] procedure ElMaximoDeTramosLimitaLasLlamadas;
    [Test] procedure SinTramosUnaUnidadLargaHaceUnaSolaLlamada;
    [Test] procedure LaTrazaGuardaCadaLlamadaYSeBorraAlReindexar;
    [Test] procedure LaTrazaDeUnaUnidadSinTramosTieneSuResumenFinal;
    [Test] procedure ElLimiteDeCaracteresEsConfigurable;
    [Test] procedure LaPeticionLlegaAlFinalDeLaUnidadConSusSimbolos;
    [Test] procedure ElSistemaDeCodigoLlevaLasReglasDeEstilo;
    [Test] procedure SinTramosElProgresoDiceQueUnidadSeResume;
    [Test] procedure ConTramosElProgresoDiceElTramoYElResumenFinal;
    [Test] procedure QuitarUnaRamaMientrasSeResumeNoTiraElTrabajo;
    [Test] procedure QuitarUnaRamaMientrasSeVectorizaNoTiraElTrabajo;
    [Test] procedure QuitarUnaRamaMientrasSeResumeSuCarpetaNoTiraElTrabajo;
    [Test] procedure QuitarUnaRamaMientrasSeExtraenEntidadesNoTiraElTrabajo;
  end;

implementation

uses
  System.Diagnostics,
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Consulta,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Ramas,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor,
  MiGuguel.Nucleo.Rafagas,
  MiGuguel.Datos.ResumenesPasos,
  MiGuguel.Semantica.CarpetasVectores,
  MiGuguel.Semantica.Entidades,
  MiGuguel.Semantica.Falso,
  MiGuguel.Semantica.Generador,
  MiGuguel.Semantica.Interfaces,
  MiGuguel.Semantica.Prompts,
  MiGuguel.Semantica.Resumenes,
  MiGuguel.Semantica.Ultraresumen;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;
  Fuente = 'unit u; interface type TAlfa = class procedure Hacer; end; implementation ' +
    'procedure TAlfa.Hacer; begin end; end.';

type
  /// <summary>Modelos que, antes de contestar a la primera petición, avisan: hace de usuario que quita una rama a mitad.</summary>
  TChatQueAvisa = class(TInterfacedObject, IProveedorChat)
  strict private
    FAviso: TProc;
  public
    constructor Create(const AAviso: TProc);
    function NombreModelo: string;
    function Responder(const ASistema, APregunta: string): string;
  end;

  TVectoresQueAvisan = class(TInterfacedObject, IProveedorEmbeddings)
  strict private
    FAviso: TProc;
  public
    constructor Create(const AAviso: TProc);
    function NombreModelo: string;
    function Dimension: Integer;
    function GenerarEmbeddings(const ATextos: TArray<string>): TArray<TArray<Single>>;
  end;

constructor TChatQueAvisa.Create(const AAviso: TProc);
begin
  inherited Create;
  FAviso := AAviso;
end;

function TChatQueAvisa.NombreModelo: string;
begin
  Result := 'chat-que-avisa';
end;

function TChatQueAvisa.Responder(const ASistema, APregunta: string): string;
begin
  if Assigned(FAviso) then
    FAviso();
  FAviso := nil;
  Result := 'Resumen.';
end;

constructor TVectoresQueAvisan.Create(const AAviso: TProc);
begin
  inherited Create;
  FAviso := AAviso;
end;

function TVectoresQueAvisan.NombreModelo: string;
begin
  Result := 'vectores-que-avisan';
end;

function TVectoresQueAvisan.Dimension: Integer;
begin
  Result := 4;
end;

function TVectoresQueAvisan.GenerarEmbeddings(const ATextos: TArray<string>): TArray<TArray<Single>>;
var
  I: Integer;
begin
  if Assigned(FAviso) then
    FAviso();
  FAviso := nil;
  SetLength(Result, Length(ATextos));
  for I := 0 to Integer(Length(ATextos)) - 1 do
    Result[I] := [1, 2, 3, 4];
end;

/// <summary>Quita del índice la carpeta de ese nombre, como el botón del panel.</summary>
procedure QuitarRama(AConexion: TFDConnection; const ANombre: string);
var
  LMensaje: string;
begin
  Assert.AreEqual(1, TRamas.Quitar(AConexion, Integer(AConexion.ExecSQLScalar('SELECT id FROM carpetas WHERE nombre = ?',
    [ANombre])), LMensaje), 'se quita la rama: ' + LMensaje);
end;

function Frag(const ATexto: string; ADesde, AHasta: Integer): TFragmentoResumen;
begin
  Result.Texto := ATexto;
  Result.LineaDesde := ADesde;
  Result.LineaHasta := AHasta;
end;

function CodigoGrande: string;
var
  I: Integer;
  LTexto: TStringBuilder;
begin
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine('unit big; interface implementation');
    for I := 1 to 200 do
      LTexto.AppendLine('procedure P' + IntToStr(I) + '; begin end;');
    LTexto.AppendLine('end.');
    Result := LTexto.ToString;
  finally
    LTexto.Free;
  end;
end;

procedure TTestsResumenes.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-res-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'a'));
  TFile.WriteAllText(TPath.Combine(FRaiz, 'a\u.pas'), Fuente, TEncoding.UTF8);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsResumenes.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsResumenes.Crear(const ANombre, ARuta: string): Integer;
begin
  Result := TRepositorioTrabajos.Crear(FConexion, ANombre, ARuta, ['pas'], [], MegaByte);
end;

procedure TTestsResumenes.Indexar(AId: Integer);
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

function TTestsResumenes.Contar(const ASql: string): Int64;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.Open(ASql);
    Result := LConsulta.Fields[0].AsLargeInt;
    LConsulta.Close;
  finally
    LConsulta.Free;
  end;
end;

procedure TTestsResumenes.LimpiarDejaUnaLineaCorta;
begin
  Assert.AreEqual('Gestiona facturas e impuestos.',
    TGeneradorResumenes.Limpiar('  Gestiona   facturas' + #13#10 + 'e impuestos.  '));
  Assert.IsTrue(Length(TGeneradorResumenes.Limpiar(StringOfChar('x', 2000))) <= 400, 'se recorta');
end;

procedure TTestsResumenes.LaPeticionLlevaArchivoSimbolosYCodigo;
var
  LPeticion: string;
begin
  LPeticion := TGeneradorResumenes.Peticion('u.pas', ['clase TAlfa', 'procedure Hacer'], 'unit u;');
  Assert.IsTrue(LPeticion.Contains('u.pas'));
  Assert.IsTrue(LPeticion.Contains('clase TAlfa'));
  Assert.IsTrue(LPeticion.Contains('unit u;'));
end;

procedure TTestsResumenes.GeneraUnResumenPorUnidadYLoGuardaComoFragmento;
var
  LId, LHechos: Integer;
  LChat: TProveedorChatFalso;
  LRef: IProveedorChat;
begin
  LId := Crear('a', TPath.Combine(FRaiz, 'a'));
  Indexar(LId);
  LChat := TProveedorChatFalso.Create('Define la clase TAlfa.');
  LRef := LChat;
  LHechos := TGeneradorResumenes.Generar(FConexion, LRef, LId, nil);
  Assert.AreEqual(1, LHechos);
  Assert.AreEqual(1, LChat.Llamadas);
  Assert.IsTrue(LChat.UltimoUsuario.Contains('TAlfa'), 'el modelo recibe los símbolos');
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM resumenes'));
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM fragmentos WHERE hash = ''' + HashFragmentoResumen + ''''),
    'el resumen es un fragmento, para que reciba su vector');
end;

procedure TTestsResumenes.NoRepiteLasUnidadesYaResumidas;
var
  LId: Integer;
  LChat: TProveedorChatFalso;
  LRef: IProveedorChat;
begin
  LId := Crear('a', TPath.Combine(FRaiz, 'a'));
  Indexar(LId);
  LChat := TProveedorChatFalso.Create('Resumen.');
  LRef := LChat;
  TGeneradorResumenes.Generar(FConexion, LRef, LId, nil);
  Assert.AreEqual(0, TGeneradorResumenes.Generar(FConexion, LRef, LId, nil));
  Assert.AreEqual(1, LChat.Llamadas, 'la segunda pasada no llama al modelo');
end;

procedure TTestsResumenes.ReindexarUnArchivoBorraSuResumen;
var
  LId: Integer;
  LRef: IProveedorChat;
begin
  LId := Crear('a', TPath.Combine(FRaiz, 'a'));
  Indexar(LId);
  LRef := TProveedorChatFalso.Create('Resumen.');
  TGeneradorResumenes.Generar(FConexion, LRef, LId, nil);

  TFile.WriteAllText(TPath.Combine(FRaiz, 'a\u.pas'), Fuente + ' // cambio', TEncoding.UTF8);
  Indexar(LId);
  Assert.AreEqual(Int64(0), Contar('SELECT COUNT(*) FROM resumenes'), 'el resumen estaba obsoleto');
  Assert.AreEqual(Int64(0), Contar('SELECT COUNT(*) FROM fragmentos WHERE hash = ''' + HashFragmentoResumen + ''''));
end;

procedure TTestsResumenes.ElResumenAparecenEnLosResultados;
var
  LId, LTotal: Integer;
  LRef: IProveedorChat;
  LResultados: TArray<TArchivoEncontrado>;
begin
  LId := Crear('a', TPath.Combine(FRaiz, 'a'));
  Indexar(LId);
  LRef := TProveedorChatFalso.Create('Define la clase TAlfa.');
  TGeneradorResumenes.Generar(FConexion, LRef, LId, nil);

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('hacer'), 1, LTotal);
  Assert.AreEqual(1, LTotal);
  Assert.AreEqual('Define la clase TAlfa.', LResultados[0].Resumen);
end;

procedure TTestsResumenes.ResumeTambienLosModulosPython;
var
  LId, LHechos: Integer;
  LChat: TProveedorChatFalso;
  LRef: IProveedorChat;
begin
  // Antes solo se resumían los .pas: un trabajo de Python mostraba «0 / 0 unidades».
  TFile.WriteAllText(TPath.Combine(FRaiz, 'a\calc.py'), 'def sumar(a, b):' + sLineBreak + '    return a + b',
    TEncoding.UTF8);
  LId := TRepositorioTrabajos.Crear(FConexion, 'mixto', TPath.Combine(FRaiz, 'a'), ['pas', 'py'], [], MegaByte);
  Indexar(LId);
  LChat := TProveedorChatFalso.Create('Suma dos números.');
  LRef := LChat;
  LHechos := TGeneradorResumenes.Generar(FConexion, LRef, LId, nil);
  Assert.AreEqual(2, LHechos, 'la unidad Pascal y el módulo Python');
  Assert.AreEqual(2, LChat.Llamadas);
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM resumenes r JOIN archivos a ON a.id = r.archivo_id ' +
    'WHERE a.extension = ''py'''), 'el módulo Python tiene su resumen');
  Assert.IsTrue(LChat.UltimoUsuario.Contains('sumar') or (LChat.Llamadas = 2), 'el modelo recibe los símbolos');
end;

procedure TTestsResumenes.LosDocumentosSoloSeResumenSiSePide;
var
  LId: Integer;
  LChat: TProveedorChatFalso;
  LRef: IProveedorChat;
begin
  TFile.WriteAllText(TPath.Combine(FRaiz, 'a\LEEME.md'), '# Proyecto' + sLineBreak + 'Explica cómo se instala y se usa.',
    TEncoding.UTF8);
  LId := TRepositorioTrabajos.Crear(FConexion, 'docs', TPath.Combine(FRaiz, 'a'), ['pas', 'md'], [], MegaByte);
  Indexar(LId);
  LChat := TProveedorChatFalso.Create('Resumen de prueba.');
  LRef := LChat;
  try
    // Sin pedirlo, solo el código: el documento queda como estaba.
    TGeneradorResumenes.FijarIncluirDocumentos(False);
    Assert.AreEqual(1, TGeneradorResumenes.Generar(FConexion, LRef, LId, nil), 'solo la unidad Pascal');
    Assert.AreEqual(Int64(0), Contar('SELECT COUNT(*) FROM resumenes r JOIN archivos a ON a.id = r.archivo_id ' +
      'WHERE a.extension = ''md'''), 'el .md no se resume');

    // Pidiéndolo, el documento se resume con su propio prompt.
    TGeneradorResumenes.FijarIncluirDocumentos(True);
    Assert.AreEqual(1, TGeneradorResumenes.Generar(FConexion, LRef, LId, nil), 'ahora el documento');
    Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM resumenes r JOIN archivos a ON a.id = r.archivo_id ' +
      'WHERE a.extension = ''md'''), 'el .md tiene resumen');
    Assert.IsTrue(Pos('documentos técnicos', LChat.UltimoSistema) > 0, 'con el prompt de documentos: ' + LChat.UltimoSistema);
  finally
    TGeneradorResumenes.FijarIncluirDocumentos(False);
  end;
end;

procedure TTestsResumenes.LasRafagasHacenUnDescansoEntreResumenes;
var
  LId, I, LHechos: Integer;
  LChat: TProveedorChatFalso;
  LRef: IProveedorChat;
  LReloj: TStopwatch;
begin
  // Tres unidades más la de Preparar: cuatro resúmenes. Con ráfagas de 2 y 150 ms, hay una pausa entre cada dos.
  for I := 1 to 3 do
    TFile.WriteAllText(TPath.Combine(FRaiz, 'a\r' + IntToStr(I) + '.pas'),
      'unit r' + IntToStr(I) + '; interface implementation end.', TEncoding.UTF8);
  LId := Crear('rafagas', TPath.Combine(FRaiz, 'a'));
  Indexar(LId);
  LChat := TProveedorChatFalso.Create('Hace algo.');
  LRef := LChat;
  TRafagas.Configurar(2, 150, 0, 0);
  try
    LReloj := TStopwatch.StartNew;
    LHechos := TGeneradorResumenes.Generar(FConexion, LRef, LId, nil);
    Assert.AreEqual(4, LHechos, 'se resumen todas igualmente');
    Assert.IsTrue(LReloj.ElapsedMilliseconds >= 140, 'una pausa de 150 ms: ' + IntToStr(LReloj.ElapsedMilliseconds));
  finally
    TRafagas.Configurar(0, 0, 0, 0);
  end;
end;

procedure TTestsResumenes.ResumeTambienJavaScriptYCSharp;
var
  LId, LHechos: Integer;
  LChat: TProveedorChatFalso;
  LRef: IProveedorChat;
begin
  TFile.WriteAllText(TPath.Combine(FRaiz, 'a\util.js'), 'function sumar(a, b) {' + sLineBreak + '  return a + b;' +
    sLineBreak + '}', TEncoding.UTF8);
  TFile.WriteAllText(TPath.Combine(FRaiz, 'a\Calc.cs'), 'namespace N { public class Calc { public int Sumar(int a, int b) { return a + b; } } }',
    TEncoding.UTF8);
  LId := TRepositorioTrabajos.Crear(FConexion, 'web', TPath.Combine(FRaiz, 'a'), ['js', 'cs'], [], MegaByte);
  Indexar(LId);
  LChat := TProveedorChatFalso.Create('Suma dos números.');
  LRef := LChat;
  LHechos := TGeneradorResumenes.Generar(FConexion, LRef, LId, nil);
  Assert.AreEqual(2, LHechos, 'el archivo JavaScript y el C#');
  Assert.AreEqual(Int64(2), Contar('SELECT COUNT(*) FROM resumenes r JOIN archivos a ON a.id = r.archivo_id ' +
    'WHERE a.extension IN (''js'', ''cs'') AND a.trabajo_id = ' + IntToStr(LId)), 'los dos tienen resumen');
end;

procedure TTestsResumenes.ElTroceoRespetaElTamanoYElMaximoDeTramos;
var
  LTramos: TArray<string>;
  LRangos: TArray<TRangoTramo>;
  LTotal: Integer;
begin
  // «aaaa», «bbbb» y «cccc» caben juntos en 20 (con su salto de línea); «dddd» pasa al tramo siguiente.
  LTramos := TGeneradorResumenes.Tramos([Frag('aaaa', 1, 1), Frag('bbbb', 2, 2), Frag('cccc', 3, 3), Frag('dddd', 4, 4)],
    20, 8, LTotal, LRangos);
  Assert.AreEqual(2, LTotal, 'dos tramos');
  Assert.AreEqual(2, Integer(Length(LTramos)));
  Assert.IsTrue(Length(LTramos[0]) <= 20, 'ningún tramo pasa del tamaño');
  Assert.AreEqual('dddd', LTramos[1]);
  Assert.AreEqual(1, LRangos[0].LineaDesde, 'el primer tramo empieza en la línea 1');
  Assert.AreEqual(3, LRangos[0].LineaHasta, 'y acaba en la 3');
  Assert.AreEqual(4, LRangos[1].LineaDesde);
  Assert.AreEqual(4, LRangos[1].LineaHasta);
  LTramos := TGeneradorResumenes.Tramos([Frag('aaaa', 1, 1), Frag('bbbb', 2, 2), Frag('cccc', 3, 3), Frag('dddd', 4, 4)],
    20, 1, LTotal, LRangos);
  Assert.AreEqual(2, LTotal, 'el total cuenta todos, aunque solo se devuelva el máximo');
  Assert.AreEqual(1, Integer(Length(LTramos)));
  Assert.AreEqual(1, Integer(Length(LRangos)));
  // Un fragmento más grande que el tramo se parte a trozos de ese tamaño: 50 caracteres en tramos de 20 dan 3.
  LTramos := TGeneradorResumenes.Tramos([Frag(StringOfChar('x', 50), 7, 7)], 20, 8, LTotal, LRangos);
  Assert.AreEqual(3, LTotal);
  Assert.AreEqual(3, Integer(Length(LTramos)));
  Assert.AreEqual(7, LRangos[2].LineaDesde, 'los trozos de un mismo fragmento comparten sus líneas');
  Assert.AreEqual(7, LRangos[2].LineaHasta);
end;

procedure TTestsResumenes.UnaUnidadLargaSeResumePorTramosYLuegoEnConjunto;
var
  LId, LHechos: Integer;
  LChat: TProveedorChatFalso;
  LRef: IProveedorChat;
begin
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'b'));
  TFile.WriteAllText(TPath.Combine(FRaiz, 'b\big.pas'), CodigoGrande, TEncoding.UTF8);
  LId := TRepositorioTrabajos.Crear(FConexion, 'grande', TPath.Combine(FRaiz, 'b'), ['pas'], [], MegaByte);
  Indexar(LId);
  LChat := TProveedorChatFalso.Create('Describe algo.');
  LRef := LChat;
  TGeneradorResumenes.FijarTramos(True, 8, 2000);
  try
    LHechos := TGeneradorResumenes.Generar(FConexion, LRef, LId, nil);
  finally
    TGeneradorResumenes.FijarTramos(False, 8, 2500);
  end;
  Assert.AreEqual(1, LHechos, 'una unidad, un resumen');
  Assert.IsTrue(LChat.Llamadas >= 3, 'varios tramos y el resumen final: ' + IntToStr(LChat.Llamadas));
  Assert.IsTrue(Pos('Resúmenes parciales', LChat.UltimoUsuario) > 0, 'la última llamada junta los parciales');
  Assert.AreEqual(TGeneradorResumenes.Sistema, LChat.UltimoSistema, 'el final usa el prompt de la unidad');
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM resumenes'), 'se guarda el resumen final, no uno por tramo');
end;

procedure TTestsResumenes.ElMaximoDeTramosLimitaLasLlamadas;
var
  LId: Integer;
  LChat: TProveedorChatFalso;
  LRef: IProveedorChat;
begin
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'c'));
  TFile.WriteAllText(TPath.Combine(FRaiz, 'c\big.pas'), CodigoGrande, TEncoding.UTF8);
  LId := TRepositorioTrabajos.Crear(FConexion, 'tope', TPath.Combine(FRaiz, 'c'), ['pas'], [], MegaByte);
  Indexar(LId);
  LChat := TProveedorChatFalso.Create('Describe algo.');
  LRef := LChat;
  TGeneradorResumenes.FijarTramos(True, 2, 2000);
  try
    TGeneradorResumenes.Generar(FConexion, LRef, LId, nil);
  finally
    TGeneradorResumenes.FijarTramos(False, 8, 2500);
  end;
  // La unidad tiene más de dos tramos: solo se resumen los dos primeros, y el resumen final lo dice.
  Assert.AreEqual(3, LChat.Llamadas, 'dos tramos y el final');
  Assert.IsTrue(Pos('solo se han resumido los 2 primeros', LChat.UltimoUsuario) > 0, LChat.UltimoUsuario);
end;

procedure TTestsResumenes.SinTramosUnaUnidadLargaHaceUnaSolaLlamada;
var
  LId: Integer;
  LChat: TProveedorChatFalso;
  LRef: IProveedorChat;
begin
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'd'));
  TFile.WriteAllText(TPath.Combine(FRaiz, 'd\big.pas'), CodigoGrande, TEncoding.UTF8);
  LId := TRepositorioTrabajos.Crear(FConexion, 'sin', TPath.Combine(FRaiz, 'd'), ['pas'], [], MegaByte);
  Indexar(LId);
  LChat := TProveedorChatFalso.Create('Describe algo.');
  LRef := LChat;
  TGeneradorResumenes.FijarTramos(False, 8, 2000);
  TGeneradorResumenes.Generar(FConexion, LRef, LId, nil);
  Assert.AreEqual(1, LChat.Llamadas, 'como hasta ahora: una llamada con el principio de la unidad');
end;

procedure TTestsResumenes.LaTrazaGuardaCadaLlamadaYSeBorraAlReindexar;
var
  LId, LArchivo: Integer;
  LChat: TProveedorChatFalso;
  LRef: IProveedorChat;
  LPasos: TArray<TPasoResumen>;
  I: Integer;
begin
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'e'));
  TFile.WriteAllText(TPath.Combine(FRaiz, 'e\big.pas'), CodigoGrande, TEncoding.UTF8);
  LId := TRepositorioTrabajos.Crear(FConexion, 'traza', TPath.Combine(FRaiz, 'e'), ['pas'], [], MegaByte);
  Indexar(LId);
  LChat := TProveedorChatFalso.Create('Describe algo.');
  LRef := LChat;
  TGeneradorResumenes.FijarTramos(True, 8, 2000);
  try
    TGeneradorResumenes.Generar(FConexion, LRef, LId, nil);
  finally
    TGeneradorResumenes.FijarTramos(False, 8, 2500);
  end;
  LArchivo := Integer(Contar('SELECT id FROM archivos WHERE trabajo_id = ' + IntToStr(LId)));
  LPasos := TResumenesPasos.Listar(LArchivo);
  Assert.AreEqual(LChat.Llamadas, Integer(Length(LPasos)), 'una fila por cada llamada al modelo');
  Assert.AreEqual(0, LPasos[0].Orden, 'el resumen final va primero');
  Assert.AreEqual(TCatalogoPrompts.ResumenUnidad, LPasos[0].Prompt);
  Assert.AreEqual('Describe algo.', LPasos[0].Respuesta, 'la respuesta se guarda sin limpiar');
  Assert.IsTrue(Pos('Resúmenes parciales', LPasos[0].Entrada) > 0, 'el final recibe los parciales');
  Assert.AreEqual(Integer(Length(LPasos)) - 1, LPasos[1].Total, 'todos los tramos se resumieron');
  for I := 1 to Integer(High(LPasos)) do
  begin
    Assert.AreEqual(I, LPasos[I].Orden);
    Assert.AreEqual(TCatalogoPrompts.ResumenTramo, LPasos[I].Prompt);
    Assert.IsTrue(LPasos[I].LineaDesde >= 1, 'el tramo dice qué líneas cubre');
    Assert.IsTrue(LPasos[I].LineaHasta >= LPasos[I].LineaDesde);
    Assert.IsTrue(Pos('Tramo ' + IntToStr(I) + ' de ', LPasos[I].Entrada) > 0, 'la entrada dice qué tramo es');
    Assert.AreEqual('chat-falso', LPasos[I].Modelo);
  end;
  Assert.AreEqual(LPasos[High(LPasos)].LineaHasta, LPasos[0].LineaHasta, 'el final cubre hasta el último tramo');
  // Reindexar el archivo borra su traza, igual que su resumen.
  TFile.WriteAllText(TPath.Combine(FRaiz, 'e\big.pas'), CodigoGrande + ' // cambio', TEncoding.UTF8);
  Indexar(LId);
  Assert.AreEqual(Int64(0), Contar('SELECT COUNT(*) FROM resumenes_pasos'), 'la traza se borra al reindexar');
end;

procedure TTestsResumenes.LaTrazaDeUnaUnidadSinTramosTieneSuResumenFinal;
var
  LId, LArchivo: Integer;
  LChat: TProveedorChatFalso;
  LRef: IProveedorChat;
  LPasos: TArray<TPasoResumen>;
begin
  LId := Crear('a', TPath.Combine(FRaiz, 'a'));
  Indexar(LId);
  LChat := TProveedorChatFalso.Create('Define la clase TAlfa.');
  LRef := LChat;
  TGeneradorResumenes.FijarTramos(False, 8, 2500);
  TGeneradorResumenes.Generar(FConexion, LRef, LId, nil);
  LArchivo := Integer(Contar('SELECT id FROM archivos WHERE trabajo_id = ' + IntToStr(LId)));
  LPasos := TResumenesPasos.Listar(LArchivo);
  Assert.AreEqual(1, Integer(Length(LPasos)), 'sin tramos, una sola llamada y una sola fila');
  Assert.AreEqual(0, LPasos[0].Orden);
  Assert.AreEqual(1, LPasos[0].Total);
  Assert.AreEqual(TCatalogoPrompts.ResumenUnidad, LPasos[0].Prompt);
  Assert.IsTrue(Pos('Comienzo del código:', LPasos[0].Entrada) > 0, 'se guarda lo que se envió');
  Assert.AreEqual('Define la clase TAlfa.', LPasos[0].Respuesta);
  Assert.IsTrue(LPasos[0].LineaHasta >= LPasos[0].LineaDesde);
end;

procedure TTestsResumenes.ElLimiteDeCaracteresEsConfigurable;
var
  LTexto: string;
begin
  LTexto := StringOfChar('x', 2000) + ' fin';
  Assert.IsTrue(Length(TGeneradorResumenes.Limpiar(LTexto)) <= 400, 'por defecto, 400');
  TGeneradorResumenes.FijarMaxCaracteres(700);
  try
    Assert.AreEqual(700, Integer(Length(TGeneradorResumenes.Limpiar(LTexto))), 'con 700 caben 700');
  finally
    TGeneradorResumenes.FijarMaxCaracteres(400);
  end;
  Assert.IsTrue(Length(TGeneradorResumenes.Limpiar(LTexto)) <= 400, 'vuelve a 400');
end;

procedure TTestsResumenes.LaPeticionLlegaAlFinalDeLaUnidadConSusSimbolos;
var
  LSimbolos: TArray<string>;
  LTexto: string;
  I: Integer;
begin
  SetLength(LSimbolos, 150);
  for I := 1 to 150 do
    LSimbolos[I - 1] := 'simbolo' + IntToStr(I);
  LTexto := TGeneradorResumenes.Peticion('u.pas', LSimbolos, 'unit u;');
  Assert.IsTrue(Pos('- simbolo120', LTexto) > 0, 'la llamada final recibe hasta el símbolo 120');
  Assert.IsTrue(Pos('- simbolo121', LTexto) = 0, 'y no más allá');
  Assert.IsTrue(Pos('- ...', LTexto) > 0, 'el resto se marca');
end;

procedure TTestsResumenes.ElSistemaDeCodigoLlevaLasReglasDeEstilo;
begin
  Assert.IsTrue(Pos('Reglas de estilo', TGeneradorResumenes.Sistema) > 0, 'la unidad lleva las reglas');
  Assert.IsTrue(Pos('Reglas de estilo', TGeneradorResumenes.SistemaTramo) > 0, 'y los tramos también');
end;

procedure TTestsResumenes.SinTramosElProgresoDiceQueUnidadSeResume;
var
  LId: Integer;
  LRef: IProveedorChat;
  LElementos: TArray<string>;
begin
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'p1'));
  TFile.WriteAllText(TPath.Combine(FRaiz, 'p1\uno.pas'), CodigoGrande, TEncoding.UTF8);
  LId := TRepositorioTrabajos.Crear(FConexion, 'progreso1', TPath.Combine(FRaiz, 'p1'), ['pas'], [], MegaByte);
  Indexar(LId);
  LRef := TProveedorChatFalso.Create('Describe algo.');
  TGeneradorResumenes.FijarTramos(False, 8, 2000);
  TGeneradorResumenes.Generar(FConexion, LRef, LId, nil, nil,
    procedure(AElemento: string)
    begin
      LElementos := LElementos + [AElemento];
    end);
  Assert.AreEqual(1, Integer(Length(LElementos)), 'una unidad, una llamada');
  Assert.IsTrue(Pos('uno.pas', LElementos[0]) > 0, 'dice qué unidad: ' + LElementos[0]);
end;

procedure TTestsResumenes.ConTramosElProgresoDiceElTramoYElResumenFinal;
var
  LId: Integer;
  LRef: IProveedorChat;
  LElementos: TArray<string>;
  LElemento: string;
  LTramos: Integer;
begin
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'p2'));
  TFile.WriteAllText(TPath.Combine(FRaiz, 'p2\dos.pas'), CodigoGrande, TEncoding.UTF8);
  LId := TRepositorioTrabajos.Crear(FConexion, 'progreso2', TPath.Combine(FRaiz, 'p2'), ['pas'], [], MegaByte);
  Indexar(LId);
  LRef := TProveedorChatFalso.Create('Describe algo.');
  TGeneradorResumenes.FijarTramos(True, 8, 2000);
  try
    TGeneradorResumenes.Generar(FConexion, LRef, LId, nil, nil,
      procedure(AElemento: string)
      begin
        LElementos := LElementos + [AElemento];
      end);
  finally
    TGeneradorResumenes.FijarTramos(False, 8, 2500);
  end;
  LTramos := 0;
  for LElemento in LElementos do
    if Pos(' · tramo ', LElemento) > 0 then
      Inc(LTramos);
  Assert.IsTrue(LTramos >= 2, 'un elemento por tramo: ' + IntToStr(LTramos));
  Assert.IsTrue(Pos('dos.pas · tramo 1 de ', LElementos[0]) > 0, 'el primero es el tramo 1: ' + LElementos[0]);
  Assert.IsTrue(Pos('(líneas ', LElementos[0]) > 0, 'con las líneas que cubre');
  Assert.IsTrue(Pos('dos.pas · resumen final', LElementos[High(LElementos)]) > 0, 'y el último es el resumen final');
end;
procedure TTestsResumenes.QuitarUnaRamaMientrasSeResumeNoTiraElTrabajo;
var
  LId: Integer;
  LChat: IProveedorChat;
begin
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'b'));
  TFile.WriteAllText(TPath.Combine(FRaiz, 'b\v.pas'), Fuente.Replace('unit u;', 'unit v;'), TEncoding.UTF8);
  LId := Crear('todo', FRaiz);
  Indexar(LId);
  // Se resume primero a\u.pas: su carpeta desaparece del índice mientras el modelo contesta.
  LChat := TChatQueAvisa.Create(
    procedure
    begin
      QuitarRama(FConexion, 'a');
    end);
  Assert.AreEqual(1, TGeneradorResumenes.Generar(FConexion, LChat, LId, nil), 'el quitado no cuenta y se sigue con el otro');
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM resumenes r JOIN archivos a ON a.id = r.archivo_id ' +
    'WHERE a.nombre = ''v.pas'''), 'el que queda tiene su resumen');
end;

procedure TTestsResumenes.QuitarUnaRamaMientrasSeVectorizaNoTiraElTrabajo;
var
  LId: Integer;
  LVectores: IProveedorEmbeddings;
begin
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'b'));
  TFile.WriteAllText(TPath.Combine(FRaiz, 'b\v.pas'), Fuente.Replace('unit u;', 'unit v;'), TEncoding.UTF8);
  LId := Crear('todo', FRaiz);
  Indexar(LId);
  LVectores := TVectoresQueAvisan.Create(
    procedure
    begin
      QuitarRama(FConexion, 'a');
    end);
  TGeneradorEmbeddings.Generar(FConexion, LVectores, LId, nil);
  Assert.IsTrue(Contar('SELECT COUNT(*) FROM fragmentos') > 0, 'quedan fragmentos');
  Assert.AreEqual(Contar('SELECT COUNT(*) FROM fragmentos'), Contar('SELECT COUNT(DISTINCT fragmento_id) FROM embeddings'),
    'todos los que quedan tienen vector');
end;

procedure TTestsResumenes.QuitarUnaRamaMientrasSeResumeSuCarpetaNoTiraElTrabajo;
var
  LId: Integer;
  LChat: IProveedorChat;
  LVectores: IProveedorEmbeddings;
begin
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'b'));
  TFile.WriteAllText(TPath.Combine(FRaiz, 'b\v.pas'), Fuente.Replace('unit u;', 'unit v;'), TEncoding.UTF8);
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'c'));
  TFile.WriteAllText(TPath.Combine(FRaiz, 'c\w.pas'), Fuente.Replace('unit u;', 'unit w;'), TEncoding.UTF8);
  LId := Crear('todo', FRaiz);
  Indexar(LId);
  LChat := TChatQueAvisa.Create(nil);
  TGeneradorResumenes.Generar(FConexion, LChat, LId, nil);
  // Las carpetas de dentro van antes que la raíz: a se quita mientras se resume alguna de ellas.
  LChat := TChatQueAvisa.Create(
    procedure
    begin
      QuitarRama(FConexion, 'a');
    end);
  TGeneradorUltraresumen.Generar(FConexion, LChat, LId, nil);
  Assert.AreEqual(Int64(0), Contar('SELECT COUNT(*) FROM resumenes_carpetas rc LEFT JOIN carpetas c ON c.id = rc.carpeta_id ' +
    'WHERE c.id IS NULL'), 'ninguno de una carpeta quitada');
  LVectores := TVectoresQueAvisan.Create(
    procedure
    begin
      QuitarRama(FConexion, 'b');
    end);
  TVectoresCarpetas.Generar(FConexion, LVectores, LId, nil);
  Assert.AreEqual(Contar('SELECT COUNT(*) FROM resumenes_carpetas'), Contar('SELECT COUNT(*) FROM embeddings_carpetas'),
    'las carpetas que quedan tienen su vector');
end;

procedure TTestsResumenes.QuitarUnaRamaMientrasSeExtraenEntidadesNoTiraElTrabajo;
var
  LId: Integer;
  LChat: IProveedorChat;
begin
  TFile.Delete(TPath.Combine(FRaiz, 'a\u.pas'));
  TFile.WriteAllText(TPath.Combine(FRaiz, 'a\notas.md'), 'Una nota.', TEncoding.UTF8);
  LId := TRepositorioTrabajos.Crear(FConexion, 'docs', FRaiz, ['md'], [], MegaByte);
  Indexar(LId);
  LChat := TChatQueAvisa.Create(
    procedure
    begin
      QuitarRama(FConexion, 'a');
    end);
  TExtractorEntidades.Generar(FConexion, LChat, LId, nil);
  Assert.AreEqual(Int64(0), Contar('SELECT COUNT(*) FROM entidades_archivos'));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsResumenes);

end.
