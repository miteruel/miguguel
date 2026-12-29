// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.CambiosRecientes;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  MiGuguel.Tests.BaseIndice;

type
  [TestFixture]
  TTestsCambiosRecientesConArchivo = class(TBaseIndice)
  protected
    procedure Montar; override;
  public
    [Test] procedure UnArchivoIndexadoLlevaSuIdParaEnlazarlo;
    [Test] procedure UnArchivoQuitadoLlevaCero;
  end;

  [TestFixture]
  TTestsCambiosRecientes = class
  strict private
    FCarpeta: string;
    FTrabajoA: Integer;
    FTrabajoB: Integer;
    procedure Historial(ATrabajo: Integer; const AFecha, ARuta: string);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure SinHistorialLaListaEsVacia;
    [Test] procedure SaleLoMasRecienteAntesYDeTodosLosTrabajos;
    [Test] procedure LaCantidadLimitaLaLista;
    [Test] procedure UnFicheroQueNoEstaEnElIndiceSeMarcaComoQuitado;
  end;

implementation

uses
  System.IOUtils,
  MiGuguel.Datos.CambiosRecientes,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsCambiosRecientes.Preparar;
var
  LExtensiones: TArray<string>;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-cambiosrec-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'raiz-a'));
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'raiz-b'));
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
  SetLength(LExtensiones, 1);
  LExtensiones[0] := 'pas';
  FTrabajoA := TRepositorioTrabajos.Crear(TFabricaConexiones.Conexion, 'alfa', TPath.Combine(FCarpeta, 'raiz-a'),
    LExtensiones, [], 1024 * 1024);
  FTrabajoB := TRepositorioTrabajos.Crear(TFabricaConexiones.Conexion, 'beta', TPath.Combine(FCarpeta, 'raiz-b'),
    LExtensiones, [], 1024 * 1024);
end;

procedure TTestsCambiosRecientes.Limpiar;
begin
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsCambiosRecientes.Historial(ATrabajo: Integer; const AFecha, ARuta: string);
begin
  TFabricaConexiones.Conexion.ExecSQL(
    'INSERT INTO cambios_historial (trabajo_id, corrida, ruta, fecha) VALUES (?, ?, ?, ?)',
    [ATrabajo, 'r-' + AFecha, ARuta, AFecha]);
end;

procedure TTestsCambiosRecientes.SinHistorialLaListaEsVacia;
begin
  Assert.AreEqual(0, Integer(Length(TRepositorioCambiosRecientes.Ultimos(TFabricaConexiones.Conexion, 10))));
end;

procedure TTestsCambiosRecientes.SaleLoMasRecienteAntesYDeTodosLosTrabajos;
var
  LLista: TArray<TCambioReciente>;
begin
  Historial(FTrabajoA, '2026-11-01 10:00:00.000', 'C:\a\x.pas');
  Historial(FTrabajoB, '2026-11-03 09:00:00.000', 'C:\b\y.pas');
  Historial(FTrabajoA, '2026-11-02 12:00:00.000', 'C:\a\z.pas');

  LLista := TRepositorioCambiosRecientes.Ultimos(TFabricaConexiones.Conexion, 10);
  Assert.AreEqual(3, Integer(Length(LLista)), 'tres cambios en dos trabajos');
  Assert.AreEqual('C:\b\y.pas', LLista[0].Ruta, 'la indexación más reciente va primero, sea cual sea el trabajo');
  Assert.AreEqual('beta', LLista[0].TrabajoNombre);
  Assert.AreEqual('C:\a\z.pas', LLista[1].Ruta);
  Assert.AreEqual('C:\a\x.pas', LLista[2].Ruta);
end;

procedure TTestsCambiosRecientes.LaCantidadLimitaLaLista;
var
  LLista: TArray<TCambioReciente>;
  I: Integer;
begin
  for I := 1 to 12 do
    Historial(FTrabajoA, Format('2026-11-%.2d 10:00:00.000', [I]), 'C:\a\f' + IntToStr(I) + '.pas');

  LLista := TRepositorioCambiosRecientes.Ultimos(TFabricaConexiones.Conexion, 10);
  Assert.AreEqual(10, Integer(Length(LLista)), 'pedidos 10');
  Assert.AreEqual('C:\a\f12.pas', LLista[0].Ruta);
end;

procedure TTestsCambiosRecientes.UnFicheroQueNoEstaEnElIndiceSeMarcaComoQuitado;
var
  LLista: TArray<TCambioReciente>;
begin
  Historial(FTrabajoA, '2026-11-05 08:00:00.000', 'C:\a\borrado.pas');

  LLista := TRepositorioCambiosRecientes.Ultimos(TFabricaConexiones.Conexion, 10);
  Assert.AreEqual(1, Integer(Length(LLista)));
  Assert.IsFalse(LLista[0].Existe, 'no hay ninguna fila en archivos para esa ruta');
end;

{ TTestsCambiosRecientesConArchivo }

procedure TTestsCambiosRecientesConArchivo.Montar;
begin
  Escribir(Raiz + '\p\uno.pas', 'unit uno;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  CrearEIndexar('p', Raiz + '\p', ['pas']);
end;

procedure TTestsCambiosRecientesConArchivo.UnArchivoIndexadoLlevaSuIdParaEnlazarlo;
var
  LLista: TArray<TCambioReciente>;
  LFila: TCambioReciente;
  LRuta: string;
  LId: Integer;
begin
  LRuta := Raiz + '\p\uno.pas';
  LId := TFabricaConexiones.Conexion.ExecSQLScalar('SELECT id FROM archivos WHERE trabajo_id = 1 AND ruta = ?', [LRuta]);
  TFabricaConexiones.Conexion.ExecSQL('INSERT INTO cambios_historial (trabajo_id, corrida, ruta, fecha) VALUES (1, ''r1'', ?, ''2026-11-05 08:00:00.000'')', [LRuta]);
  LLista := TRepositorioCambiosRecientes.Ultimos(TFabricaConexiones.Conexion, 10);
  // La propia indexación del montaje ya dejó una fila de ese archivo: todas las de esa ruta deben llevar el id.
  Assert.IsTrue(LId > 0, 'el archivo está indexado');
  Assert.IsTrue(Length(LLista) >= 1);
  for LFila in LLista do
    if SameText(LFila.Ruta, LRuta) then
    begin
      Assert.IsTrue(LFila.Existe);
      Assert.AreEqual(LId, LFila.ArchivoId, 'el id que usa el visor');
    end;
end;

procedure TTestsCambiosRecientesConArchivo.UnArchivoQuitadoLlevaCero;
var
  LLista: TArray<TCambioReciente>;
  LFila: TCambioReciente;
begin
  TFabricaConexiones.Conexion.ExecSQL('INSERT INTO cambios_historial (trabajo_id, corrida, ruta, fecha) VALUES (1, ''r1'', ''C:\x\quitado.pas'', ''2026-11-05 08:00:00.000'')');
  LLista := TRepositorioCambiosRecientes.Ultimos(TFabricaConexiones.Conexion, 10);
  for LFila in LLista do
    if SameText(LFila.Ruta, 'C:\x\quitado.pas') then
    begin
      Assert.IsFalse(LFila.Existe);
      Assert.AreEqual(0, LFila.ArchivoId, 'sin enlace: ya no se puede ver');
      Exit;
    end;
  Assert.Fail('la fila del archivo quitado no sale en la lista');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsCambiosRecientesConArchivo);
  TDUnitX.RegisterTestFixture(TTestsCambiosRecientes);

end.
