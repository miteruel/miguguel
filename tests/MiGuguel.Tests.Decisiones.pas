// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Decisiones;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsDecisiones = class
  strict private
    FCarpeta: string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure VaciaNoSeGuarda;
    [Test] procedure SeLeenDeLaMasRecienteALaMasAntigua;
    [Test] procedure LaRutaNoDistingueMayusculas;
    [Test] procedure EliminarQuitaLaDecision;
    [Test] procedure RecientesIncluyeLasDeVariosArchivos;
    [Test] procedure DeRaizSoloLasDeLaCarpeta;
    [Test] procedure SinAutorSiempreSePermite;
    [Test] procedure NombreDeAuditorEstaReservado;
    [Test] procedure NombreConTokenExigeElSuyo;
    [Test] procedure SobreviveASuEncargo;
    [Test] procedure LaMigracionDesdeLaV60ConservaLasQueHabia;
  end;

implementation

uses
  System.IOUtils,
  MiGuguel.Datos.Buzon,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Decisiones,
  MiGuguel.Datos.Encargos,
  MiGuguel.Datos.Migraciones;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsDecisiones.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-decisiones-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
end;

procedure TTestsDecisiones.Limpiar;
begin
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsDecisiones.SobreviveASuEncargo;
var
  LEncargo: TEncargo;
begin
  LEncargo := Default(TEncargo);
  LEncargo.Sesion := 's';
  LEncargo.Peticion := 'Cambia Uno';
  LEncargo.Id := TEncargos.Abrir(LEncargo, nil, 0);
  TDecisiones.Agregar('C:\a\Uno.pas', 'Porque sí', '', LEncargo.Id);
  TDecisiones.Agregar('C:\a\Uno.pas', 'Sin encargo', '');
  Assert.AreEqual(1, Integer(Length(TDecisiones.DeEncargo(LEncargo.Id))));
  Assert.AreEqual(0, TDecisiones.DeArchivo('C:\a\Uno.pas')[0].Encargo);
  Assert.AreEqual(LEncargo.Id, TDecisiones.DeArchivo('C:\a\Uno.pas')[1].Encargo);
  Assert.IsTrue(TEncargos.Borrar(LEncargo.Id));
  Assert.AreEqual(2, Integer(Length(TDecisiones.DeArchivo('C:\a\Uno.pas'))));
  Assert.AreEqual(0, TDecisiones.DeArchivo('C:\a\Uno.pas')[1].Encargo);
end;

procedure TTestsDecisiones.LaMigracionDesdeLaV60ConservaLasQueHabia;
begin
  TDecisiones.Agregar('C:\a\Uno.pas', 'De antes', 'Ana');
  TFabricaConexiones.Conexion.ExecSQL('DROP INDEX ix_decisiones_encargo');
  TFabricaConexiones.Conexion.ExecSQL('ALTER TABLE decisiones DROP COLUMN encargo');
  TFabricaConexiones.Conexion.ExecSQL('DROP TABLE recetas_dia');
  TFabricaConexiones.Conexion.ExecSQL('DROP TABLE recetas_pasos');
  TFabricaConexiones.Conexion.ExecSQL('DROP TABLE recetas_informes');
  TFabricaConexiones.Conexion.ExecSQL('PRAGMA user_version = 60');
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
  Assert.AreEqual('De antes', TDecisiones.DeArchivo('c:\a\uno.pas')[0].Texto);
  Assert.AreEqual(0, TDecisiones.DeArchivo('c:\a\uno.pas')[0].Encargo);
  Assert.AreEqual(0, Integer(TFabricaConexiones.Conexion.ExecSQLScalar('SELECT COUNT(*) FROM recetas_informes')));
end;

procedure TTestsDecisiones.VaciaNoSeGuarda;
begin
  Assert.WillRaise(
    procedure
    begin
      TDecisiones.Agregar('C:\proyecto\a.pas', '   ', 'ana');
    end,
    EArgumentException);
end;

procedure TTestsDecisiones.SeLeenDeLaMasRecienteALaMasAntigua;
var
  LDecisiones: TArray<TDecision>;
begin
  TDecisiones.Agregar('C:\proyecto\a.pas', 'Primera: se separa la caché', 'ana');
  TDecisiones.Agregar('C:\proyecto\a.pas', 'Segunda: se vuelve a unir', 'luis');
  LDecisiones := TDecisiones.DeArchivo('C:\proyecto\a.pas');
  Assert.AreEqual(2, Integer(Length(LDecisiones)));
  Assert.AreEqual('Segunda: se vuelve a unir', LDecisiones[0].Texto, 'la más reciente primero');
  Assert.AreEqual('luis', LDecisiones[0].Autor);
end;

procedure TTestsDecisiones.LaRutaNoDistingueMayusculas;
begin
  TDecisiones.Agregar('C:\Proyecto\A.pas', 'Decidido con mayúsculas', '');
  Assert.AreEqual(1, Integer(Length(TDecisiones.DeArchivo('c:\proyecto\a.pas'))));
end;

procedure TTestsDecisiones.EliminarQuitaLaDecision;
var
  LId: Integer;
begin
  LId := TDecisiones.Agregar('C:\proyecto\b.pas', 'Se borra', '');
  TDecisiones.Eliminar(LId);
  Assert.AreEqual(0, Integer(Length(TDecisiones.DeArchivo('C:\proyecto\b.pas'))));
end;

procedure TTestsDecisiones.RecientesIncluyeLasDeVariosArchivos;
begin
  TDecisiones.Agregar('C:\proyecto\x.pas', 'Uno', '');
  TDecisiones.Agregar('C:\proyecto\y.pas', 'Dos', '');
  Assert.AreEqual(2, Integer(Length(TDecisiones.Recientes)));
end;

procedure TTestsDecisiones.DeRaizSoloLasDeLaCarpeta;
begin
  TDecisiones.Agregar('C:\proyecto\src\a.pas', 'Dentro', '');
  TDecisiones.Agregar('C:\proyecto-otro\b.pas', 'Carpeta parecida pero distinta', '');
  TDecisiones.Agregar('C:\proyecto\c_100%.pas', 'Nombre con % y _', '');
  Assert.AreEqual(2, Integer(Length(TDecisiones.DeRaiz('C:\proyecto', 10))),
    'no debe colarse la carpeta proyecto-otro');
end;

procedure TTestsDecisiones.SinAutorSiempreSePermite;
begin
  Assert.IsTrue(TDecisiones.AutorPermitido('', ''));
end;

procedure TTestsDecisiones.NombreDeAuditorEstaReservado;
begin
  Assert.IsFalse(TDecisiones.AutorPermitido('auditor (llama3.2)', ''), 'el nombre del auditor no se firma a mano');
  Assert.IsFalse(TDecisiones.AutorPermitido('  Auditor (otro)', 'cualquier-token'), 'ni con token');
end;

procedure TTestsDecisiones.NombreConTokenExigeElSuyo;
var
  LTokenNuevo, LAviso: string;
  LActivos: Boolean;
begin
  LActivos := TBuzon.TokensActivos;
  TBuzon.FijarTokens(True);
  try
    Assert.IsTrue(TBuzon.Registrar('ana', 'claude', 'alfa', False, '', LTokenNuevo, LAviso), 'registro: ' + LAviso);
    Assert.IsFalse(TDecisiones.AutorPermitido('ana', ''), 'sin token no firma');
    Assert.IsFalse(TDecisiones.AutorPermitido('ana', 'un-token-cualquiera'), 'con otro token no firma');
    Assert.IsTrue(TDecisiones.AutorPermitido('ana', LTokenNuevo), 'con el suyo sí firma');
  finally
    TBuzon.FijarTokens(LActivos);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsDecisiones);

end.
