// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.DeshacerEncargo;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework;

type
  /// <summary>Qué pasaría si se deshace un encargo, con un repositorio git de verdad en una carpeta temporal.</summary>
  [TestFixture]
  TTestsDeshacerEncargo = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    procedure Git(const AArgumentos: array of string);
    procedure Escribir(const ANombre, ATexto: string);
    function Leer(const ANombre: string): string;
    function Evento(const AEvento, APeticion: string; ADias: Integer = 30): Integer;
    /// <summary>«nombre:estado» de cada archivo, por orden.</summary>
    function Plan(AId: Integer): string;
    /// <summary>Las líneas que cambiarían al deshacer: «-quitada+puesta».</summary>
    function Lineas(AId: Integer; const ANombre: string): string;
    function Guardados: Integer;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure DeFabricaNoSeGuardaNada;
    [Test] procedure RecienAcabadoSePuedeDeshacerTodo;
    [Test] procedure LoQueYaEstabaCambiadoVuelveAEsoYNoAlCommit;
    [Test] procedure LoCambiadoDespuesEnOtraParteSeConserva;
    [Test] procedure LoCambiadoDespuesEnElMismoSitioChoca;
    [Test] procedure SiYaSeDeshizoLoDice;
    [Test] procedure BorradoDespuesOVueltoACrearChoca;
    [Test] procedure UnNuevoQueEsDeAntesPideMirarlo;
    [Test] procedure MirarNoCambiaNada;
    [Test] procedure VaElContenidoExactoAunqueNoSeaTexto;
    [Test] procedure ConUnCommitDentroTambienSeSabe;
    [Test] procedure LosFinesDeLineaDeGitNoSonUnCambio;
    [Test] procedure LasLineasDelEncargoSonExactasAunqueCambieDespues;
    [Test] procedure BorrarElEncargoBorraLoGuardado;
    [Test] procedure LoCaducadoSeBorraYLoQueSeUsaNo;
    [Test] procedure UnoEstropeadoNoSeDaPorBueno;
    [Test] procedure ApagarloNoBorraLoGuardado;
    [Test]
    [TestCase('De Windows a Unix', 'a#13#10b#13#10|x#10|a#10b#10', '|')]
    [TestCase('De Unix a Windows', 'a#10b|x#13#10|a#13#10b', '|')]
    [TestCase('Mezclado se queda', 'a#13#10b#10|x#10|a#13#10b#10', '|')]
    [TestCase('Un binario se queda', 'a#0b#10|x#13#10|a#0b#10', '|')]
    [TestCase('Un CR suelto se queda', 'a#13b#13#10|x#10|a#13b#10', '|')]
    procedure SePonenLosFinesDelModelo(const ATexto, AModelo, AEsperado: string);
  end;

implementation

uses
  System.DateUtils,
  System.IOUtils,
  System.JSON,
  MiGuguel.Nucleo.Git,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Encargos,
  MiGuguel.Datos.FotosEncargo,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Busqueda.CambiosEncargo,
  MiGuguel.Busqueda.DeshacerEncargo,
  MiGuguel.Busqueda.Encargos;

const
  Diez = '1'#10'2'#10'3'#10'4'#10'5'#10'6'#10'7'#10'8'#10'9'#10'10'#10;

procedure TTestsDeshacerEncargo.Git(const AArgumentos: array of string);
var
  LResultado: TResultadoGit;
begin
  LResultado := TGit.Ejecutar(FRaiz, AArgumentos);
  Assert.IsTrue(LResultado.Correcto, LResultado.Salida);
end;

procedure TTestsDeshacerEncargo.Escribir(const ANombre, ATexto: string);
begin
  TFile.WriteAllBytes(TPath.Combine(FRaiz, ANombre), TEncoding.UTF8.GetBytes(ATexto));
end;

function TTestsDeshacerEncargo.Leer(const ANombre: string): string;
begin
  Result := TEncoding.UTF8.GetString(TFile.ReadAllBytes(TPath.Combine(FRaiz, ANombre)));
end;

procedure TTestsDeshacerEncargo.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-deshacer-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'repo');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), '..\sqlite3.dll')),
    TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
  TRepositorioTrabajos.Crear(TFabricaConexiones.Conexion, 'repo', FRaiz, ['pas'], [], 1024 * 1024);
  Git(['init', '-q']);
  Git(['config', 'user.name', 'prueba']);
  Git(['config', 'user.email', 'prueba@example.com']);
  Git(['config', 'core.autocrlf', 'false']);
  Escribir('uno.pas', Diez);
  Escribir('dos.pas', 'dos'#10);
  Escribir('.gitignore', '*.log'#10);
  Git(['add', '-A']);
  Git(['commit', '-q', '-m', 'Primero']);
end;

procedure TTestsDeshacerEncargo.Limpiar;
var
  LArchivo: string;
begin
  TFabricaConexiones.Liberar;
  if not TDirectory.Exists(FCarpeta) then
    Exit;
  for LArchivo in TDirectory.GetFiles(FCarpeta, '*', TSearchOption.soAllDirectories) do
    TFile.SetAttributes(LArchivo, []);
  TDirectory.Delete(FCarpeta, True);
end;

function TTestsDeshacerEncargo.Evento(const AEvento, APeticion: string; ADias: Integer): Integer;
var
  LEvento: TJSONObject;
  LMotivo: string;
begin
  LEvento := TJSONObject.Create;
  try
    LEvento.AddPair('evento', AEvento).AddPair('sesion', 's1').AddPair('peticion_id', APeticion).AddPair('cliente', 'prueba')
      .AddPair('texto', 'x').AddPair('carpeta', FRaiz);
    Result := TAnalisisEncargos.Evento(LEvento, 'repo', 0, LMotivo, ADias);
    Assert.IsTrue(Result > 0, LMotivo);
  finally
    LEvento.Free;
  end;
end;

function TTestsDeshacerEncargo.Plan(AId: Integer): string;
const
  Nombres: array[TEstadoDeshacer] of string = ('limpio', 'mezcla', 'choque', 'ya', 'duda', 'no');
var
  LEncargo: TEncargo;
  LUno: TArchivoDeshacer;
  LTotal: Integer;
begin
  Result := '';
  Assert.IsTrue(TEncargos.Obtener(AId, LEncargo));
  for LUno in TDeshacerEncargo.Plan(LEncargo, LTotal) do
    Result := Trim(Result + ' ' + ExtractFileName(LUno.Archivo.Ruta) + ':' + Nombres[LUno.Estado]);
end;

function TTestsDeshacerEncargo.Lineas(AId: Integer; const ANombre: string): string;
var
  LEncargo: TEncargo;
  LArchivo: TArchivoEncargo;
  LCambio: TCambioArchivo;
  LEstado: TEstadoDeshacer;
  LLinea: TLineaCambio;
begin
  Result := '';
  TEncargos.Obtener(AId, LEncargo);
  for LArchivo in TEncargos.Archivos(AId) do
    if SameText(ExtractFileName(LArchivo.Ruta), ANombre) then
    begin
      Assert.IsTrue(TDeshacerEncargo.Lineas(LEncargo, LArchivo, LEstado, LCambio));
      for LLinea in LCambio.Lineas do
        case LLinea.Tipo of
          tcAnadida: Result := Result + '+' + LLinea.Texto;
          tcQuitada: Result := Result + '-' + LLinea.Texto;
        end;
      Exit;
    end;
  Assert.Fail('no está en el encargo: ' + ANombre);
end;

function TTestsDeshacerEncargo.Guardados: Integer;
begin
  Result := 0;
  if TDirectory.Exists(TFotosEncargo.Carpeta) then
    Result := Integer(Length(TDirectory.GetFiles(TFotosEncargo.Carpeta, '*.z', TSearchOption.soAllDirectories)));
end;

procedure TTestsDeshacerEncargo.DeFabricaNoSeGuardaNada;
var
  LId: Integer;
begin
  Escribir('dos.pas', 'de antes'#10);
  LId := Evento('UserPromptSubmit', 'p1', 0);
  Escribir('uno.pas', 'otro'#10);
  Evento('Stop', 'p1', 0);
  Assert.IsFalse(TDirectory.Exists(TFotosEncargo.Carpeta));
  Assert.AreEqual('uno.pas:no', Plan(LId));
end;

procedure TTestsDeshacerEncargo.RecienAcabadoSePuedeDeshacerTodo;
var
  LId: Integer;
begin
  LId := Evento('UserPromptSubmit', 'p1');
  Escribir('uno.pas', Diez.Replace('5', 'cinco'));
  Escribir('nuevo.pas', 'n'#10);
  TFile.Delete(TPath.Combine(FRaiz, 'dos.pas'));
  Evento('Stop', 'p1');
  Assert.AreEqual('dos.pas:limpio nuevo.pas:limpio uno.pas:limpio', Plan(LId));
  Assert.AreEqual('-cinco+5', Lineas(LId, 'uno.pas'));
  Assert.AreEqual('-n', Lineas(LId, 'nuevo.pas'), 'se borraría');
  Assert.AreEqual('+dos', Lineas(LId, 'dos.pas'), 'volvería');
end;

procedure TTestsDeshacerEncargo.LoQueYaEstabaCambiadoVuelveAEsoYNoAlCommit;
var
  LId: Integer;
begin
  Escribir('dos.pas', 'mío sin commit'#10);
  Escribir('sin seguir.txt', 'mío'#10);
  LId := Evento('UserPromptSubmit', 'p1');
  Escribir('dos.pas', 'del agente'#10);
  TFile.Delete(TPath.Combine(FRaiz, 'sin seguir.txt'));
  Evento('Stop', 'p1');
  Assert.AreEqual('dos.pas:limpio sin seguir.txt:limpio', Plan(LId));
  Assert.AreEqual('-del agente+mío sin commit', Lineas(LId, 'dos.pas'));
  Assert.AreEqual('+mío', Lineas(LId, 'sin seguir.txt'), 'git no lo tenía en ningún sitio');
end;

procedure TTestsDeshacerEncargo.LoCambiadoDespuesEnOtraParteSeConserva;
var
  LId, LOtro, LTotal: Integer;
  LEncargo: TEncargo;
  LPlan: TArray<TArchivoDeshacer>;
begin
  LId := Evento('UserPromptSubmit', 'p1');
  Escribir('uno.pas', Diez.Replace('2'#10, 'dos'#10));
  Evento('Stop', 'p1');
  LOtro := Evento('UserPromptSubmit', 'p2');
  Escribir('uno.pas', Diez.Replace('2'#10, 'dos'#10).Replace('9'#10, 'nueve'#10));
  Evento('Stop', 'p2');
  Assert.AreEqual('uno.pas:mezcla', Plan(LId));
  Assert.AreEqual('-dos+2', Lineas(LId, 'uno.pas'), 'lo del segundo no se toca');
  TEncargos.Obtener(LId, LEncargo);
  LPlan := TDeshacerEncargo.Plan(LEncargo, LTotal);
  Assert.AreEqual(1, Integer(Length(LPlan[0].Posteriores)));
  Assert.AreEqual(LOtro, LPlan[0].Posteriores[0]);
  Assert.AreEqual('uno.pas:limpio', Plan(LOtro), 'el último sí está como lo dejó');
end;

procedure TTestsDeshacerEncargo.LoCambiadoDespuesEnElMismoSitioChoca;
var
  LId: Integer;
begin
  LId := Evento('UserPromptSubmit', 'p1');
  Escribir('uno.pas', Diez.Replace('5', 'cinco'));
  Evento('Stop', 'p1');
  Escribir('uno.pas', Diez.Replace('5', 'V'));
  Assert.AreEqual('uno.pas:choque', Plan(LId));
  Assert.AreEqual('-5+cinco', Lineas(LId, 'uno.pas'), 'lo que hizo el encargo');
end;

procedure TTestsDeshacerEncargo.SiYaSeDeshizoLoDice;
var
  LId: Integer;
begin
  LId := Evento('UserPromptSubmit', 'p1');
  Escribir('uno.pas', Diez.Replace('2'#10, 'dos'#10));
  Escribir('nuevo.pas', 'n'#10);
  Evento('Stop', 'p1');
  Escribir('uno.pas', Diez);
  TFile.Delete(TPath.Combine(FRaiz, 'nuevo.pas'));
  Assert.AreEqual('nuevo.pas:ya uno.pas:ya', Plan(LId));
  Escribir('uno.pas', Diez.Replace('9'#10, 'nueve'#10));
  Assert.AreEqual('nuevo.pas:ya uno.pas:ya', Plan(LId), 'deshecho y cambiado en otra parte');
end;

procedure TTestsDeshacerEncargo.BorradoDespuesOVueltoACrearChoca;
var
  LId: Integer;
begin
  LId := Evento('UserPromptSubmit', 'p1');
  Escribir('uno.pas', Diez.Replace('5', 'cinco'));
  Escribir('nuevo.pas', 'n'#10);
  TFile.Delete(TPath.Combine(FRaiz, 'dos.pas'));
  Evento('Stop', 'p1');
  TFile.Delete(TPath.Combine(FRaiz, 'uno.pas'));
  Escribir('nuevo.pas', 'n'#10'y lo mío'#10);
  Escribir('dos.pas', 'otra cosa'#10);
  Assert.AreEqual('dos.pas:choque nuevo.pas:choque uno.pas:choque', Plan(LId));
end;

procedure TTestsDeshacerEncargo.UnNuevoQueEsDeAntesPideMirarlo;
var
  LId: Integer;
  LRuta: string;
begin
  // Ignorado por git: la foto del principio no lo ve.
  Escribir('apuntes.log', 'míos'#10);
  LRuta := TPath.Combine(FRaiz, 'apuntes.log');
  TFile.SetCreationTime(LRuta, IncDay(Now, -5));
  LId := Evento('UserPromptSubmit', 'p1');
  Escribir('.gitignore', ''#10);
  Evento('Stop', 'p1');
  Assert.AreEqual('.gitignore:limpio apuntes.log:duda', Plan(LId));
end;

procedure TTestsDeshacerEncargo.MirarNoCambiaNada;
var
  LId: Integer;
  LAntes: TResultadoGit;
begin
  LId := Evento('UserPromptSubmit', 'p1');
  Escribir('uno.pas', Diez.Replace('2'#10, 'dos'#10));
  Escribir('nuevo.pas', 'n'#10);
  Evento('Stop', 'p1');
  Escribir('uno.pas', Diez.Replace('2'#10, 'dos'#10).Replace('9'#10, 'nueve'#10));
  LAntes := TGit.Ejecutar(FRaiz, ['status', '--porcelain']);
  Plan(LId);
  Lineas(LId, 'uno.pas');
  Assert.AreEqual(Diez.Replace('2'#10, 'dos'#10).Replace('9'#10, 'nueve'#10), Leer('uno.pas'));
  Assert.AreEqual('n'#10, Leer('nuevo.pas'));
  Assert.AreEqual(LAntes.Salida, TGit.Ejecutar(FRaiz, ['status', '--porcelain']).Salida);
end;

procedure TTestsDeshacerEncargo.VaElContenidoExactoAunqueNoSeaTexto;
var
  LId: Integer;
  LAntes, LLeido: TBytes;
  LRuta: string;
  LArchivo: TArchivoEncargo;
begin
  LAntes := TBytes.Create(0, 255, 13, 10, 10, 128, 0);
  LRuta := TPath.Combine(FRaiz, 'icono.res');
  TFile.WriteAllBytes(LRuta, LAntes);
  Git(['add', '-A']);
  Git(['commit', '-q', '-m', 'Con icono']);
  LId := Evento('UserPromptSubmit', 'p1');
  TFile.WriteAllBytes(LRuta, TBytes.Create(1, 2, 0));
  Evento('Stop', 'p1');
  Assert.AreEqual('icono.res:limpio', Plan(LId));
  LArchivo := TEncargos.Archivos(LId)[0];
  Assert.IsTrue(TFotosEncargo.Leer(LArchivo.Antes, LLeido));
  Assert.AreEqual(TFotosEncargo.Huella(LAntes), TFotosEncargo.Huella(LLeido));
  Assert.AreEqual(Length(LAntes), Length(LLeido));
end;

procedure TTestsDeshacerEncargo.ConUnCommitDentroTambienSeSabe;
var
  LId: Integer;
begin
  LId := Evento('UserPromptSubmit', 'p1');
  Escribir('uno.pas', Diez.Replace('5', 'cinco'));
  Escribir('nuevo.pas', 'n'#10);
  Git(['add', '-A']);
  Git(['commit', '-q', '-m', 'Del agente']);
  Evento('Stop', 'p1');
  Assert.AreEqual('nuevo.pas:limpio uno.pas:limpio', Plan(LId));
  Assert.AreEqual('-cinco+5', Lineas(LId, 'uno.pas'));
end;

procedure TTestsDeshacerEncargo.LosFinesDeLineaDeGitNoSonUnCambio;
var
  LId: Integer;
begin
  // Git daría el archivo con CRLF, pero en el disco está con LF: el agente solo cambia una línea.
  Git(['config', 'core.autocrlf', 'true']);
  LId := Evento('UserPromptSubmit', 'p1');
  Escribir('uno.pas', Diez.Replace('5', 'cinco'));
  Evento('Stop', 'p1');
  Assert.AreEqual('-cinco+5', Lineas(LId, 'uno.pas'));
  // Y después alguien lo saca otra vez de git, ya con CRLF.
  Escribir('uno.pas', Diez.Replace('5', 'cinco').Replace(#10, #13#10));
  Assert.AreEqual('uno.pas:limpio', Plan(LId));
  Escribir('uno.pas', Diez.Replace('5', 'cinco').Replace('9', 'nueve').Replace(#10, #13#10));
  Assert.AreEqual('uno.pas:mezcla', Plan(LId));
  Assert.AreEqual('-cinco+5', Lineas(LId, 'uno.pas'));
end;

procedure TTestsDeshacerEncargo.LasLineasDelEncargoSonExactasAunqueCambieDespues;
var
  LId: Integer;
  LEncargo: TEncargo;
  LCambio: TCambioArchivo;
  LLinea: TLineaCambio;
  LTexto: string;
begin
  LId := Evento('UserPromptSubmit', 'p1');
  Escribir('uno.pas', Diez.Replace('5', 'cinco'));
  Evento('Stop', 'p1');
  Escribir('uno.pas', 'nada que ver'#10);
  TEncargos.Obtener(LId, LEncargo);
  LCambio := TCambiosEncargo.DeArchivo(LEncargo, TEncargos.Archivos(LId)[0]);
  Assert.IsTrue(LCambio.Origen = ocGuardado);
  LTexto := '';
  for LLinea in LCambio.Lineas do
    if LLinea.Tipo in [tcAnadida, tcQuitada] then
      LTexto := LTexto + LLinea.Texto + ' ';
  Assert.AreEqual('5 cinco ', LTexto);
end;

procedure TTestsDeshacerEncargo.BorrarElEncargoBorraLoGuardado;
var
  LId, LOtro, LCuantos: Integer;
begin
  LId := Evento('UserPromptSubmit', 'p1');
  Escribir('uno.pas', 'a'#10);
  Evento('Stop', 'p1');
  LOtro := Evento('UserPromptSubmit', 'p2');
  Escribir('dos.pas', 'b'#10);
  Evento('Stop', 'p2');
  LCuantos := Guardados;
  Assert.AreEqual(4, LCuantos, 'dos de antes y dos de después');
  TEncargos.Borrar(LId);
  TAnalisisEncargos.LimpiarFotos(30);
  // «uno» de después sigue en la foto del principio del segundo.
  Assert.AreEqual(3, Guardados);
  Assert.AreEqual('dos.pas:limpio', Plan(LOtro));
  TEncargos.Borrar(LOtro);
  TAnalisisEncargos.LimpiarFotos(30);
  Assert.AreEqual(0, Guardados);
end;

procedure TTestsDeshacerEncargo.LoCaducadoSeBorraYLoQueSeUsaNo;
var
  LId, LOtro: Integer;
begin
  LId := Evento('UserPromptSubmit', 'p1');
  Escribir('dos.pas', 'a'#10);
  Evento('Stop', 'p1');
  LOtro := Evento('UserPromptSubmit', 'p2');
  Escribir('uno.pas', 'b'#10);
  Evento('Stop', 'p2');
  TFile.WriteAllText(TPath.Combine(TFotosEncargo.Carpeta, 'mis notas.zip'), 'mías');
  TFabricaConexiones.Conexion.ExecSQL('UPDATE encargos SET inicio = ?, fin = ? WHERE id = ?', ['2020-01-01 00:00:00', '2020-01-01 00:00:00', LId]);
  TAnalisisEncargos.LimpiarFotos(30);
  Assert.AreEqual('dos.pas:no', Plan(LId));
  Assert.AreEqual('uno.pas:limpio', Plan(LOtro));
  Assert.IsTrue(TFile.Exists(TPath.Combine(TFotosEncargo.Carpeta, 'mis notas.zip')), 'lo que no es suyo no se toca');
end;

procedure TTestsDeshacerEncargo.UnoEstropeadoNoSeDaPorBueno;
var
  LId: Integer;
  LRuta: string;
begin
  LId := Evento('UserPromptSubmit', 'p1');
  Escribir('uno.pas', 'a'#10);
  Evento('Stop', 'p1');
  for LRuta in TDirectory.GetFiles(TFotosEncargo.Carpeta, '*.z', TSearchOption.soAllDirectories) do
    TFile.WriteAllText(LRuta, 'roto');
  Assert.AreEqual('uno.pas:no', Plan(LId));
end;

procedure TTestsDeshacerEncargo.ApagarloNoBorraLoGuardado;
var
  LId: Integer;
begin
  LId := Evento('UserPromptSubmit', 'p1');
  Escribir('uno.pas', 'a'#10);
  Evento('Stop', 'p1');
  Evento('UserPromptSubmit', 'p2', 0);
  Escribir('dos.pas', 'b'#10);
  Evento('Stop', 'p2', 0);
  Assert.AreEqual('uno.pas:limpio', Plan(LId));
end;

procedure TTestsDeshacerEncargo.SePonenLosFinesDelModelo(const ATexto, AModelo, AEsperado: string);

  function Bytes(const ATextoCon: string): TBytes;
  begin
    Result := TEncoding.ANSI.GetBytes(ATextoCon.Replace('#13', #13).Replace('#10', #10).Replace('#0', #0));
  end;

begin
  Assert.AreEqual(TFotosEncargo.Huella(Bytes(AEsperado)), TFotosEncargo.Huella(TFotosEncargo.ConFinesDe(Bytes(ATexto), Bytes(AModelo))));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsDeshacerEncargo);

end.
