// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Enlaces;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsTablasSql = class
  public
    [Test] procedure SelectLeeLaTabla;
    [Test] procedure InsertEscribeLaTabla;
    [Test] procedure DeleteFromEscribeUnaVez;
    [Test] procedure JoinLeeOtraTabla;
    [Test] procedure SinTablaNoHayAcceso;
  end;

  [TestFixture]
  TTestsEnlaceRevision = class
  public
    [Test] procedure FirmaVigenteEsValida;
    [Test] procedure PasadaLaCaducidadNoVale;
    [Test] procedure FirmaAlteradaNoVale;
    [Test] procedure FirmaDeOtroTrabajoNoVale;
    [Test] procedure FirmaDeOtraVersionNoVale;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Busqueda.TablasSql,
  MiGuguel.Nucleo.EnlaceRevision;

procedure TTestsTablasSql.SelectLeeLaTabla;
var
  LAccesos: TArray<TAccesoTabla>;
begin
  LAccesos := TTablasSql.Accesos('  SELECT * FROM archivos WHERE id = 1');
  Assert.AreEqual(1, Integer(Length(LAccesos)));
  Assert.AreEqual('archivos', LAccesos[0].Tabla);
  Assert.IsFalse(LAccesos[0].Escribe);
end;

procedure TTestsTablasSql.InsertEscribeLaTabla;
var
  LAccesos: TArray<TAccesoTabla>;
begin
  LAccesos := TTablasSql.Accesos('  INSERT INTO notas (ruta) VALUES (?)');
  Assert.AreEqual(1, Integer(Length(LAccesos)));
  Assert.AreEqual('notas', LAccesos[0].Tabla);
  Assert.IsTrue(LAccesos[0].Escribe);
end;

procedure TTestsTablasSql.DeleteFromEscribeUnaVez;
var
  LAccesos: TArray<TAccesoTabla>;
begin
  LAccesos := TTablasSql.Accesos('  DELETE FROM clics WHERE id = 1');
  Assert.AreEqual(1, Integer(Length(LAccesos)), 'el FROM de un DELETE no cuenta como lectura');
  Assert.AreEqual('clics', LAccesos[0].Tabla);
  Assert.IsTrue(LAccesos[0].Escribe);
end;

procedure TTestsTablasSql.JoinLeeOtraTabla;
var
  LAccesos: TArray<TAccesoTabla>;
begin
  LAccesos := TTablasSql.Accesos('  LEFT JOIN simbolos s ON s.id = h.id');
  Assert.AreEqual(1, Integer(Length(LAccesos)));
  Assert.AreEqual('simbolos', LAccesos[0].Tabla);
  Assert.IsFalse(LAccesos[0].Escribe);
end;

procedure TTestsTablasSql.SinTablaNoHayAcceso;
begin
  Assert.AreEqual(0, Integer(Length(TTablasSql.Accesos('  Total := Total + 1;'))));
end;

procedure TTestsEnlaceRevision.FirmaVigenteEsValida;
var
  LFirma: string;
begin
  LFirma := TEnlaceRevision.Firma('clave-prueba', 3, 1000, 'v1');
  Assert.IsTrue(TEnlaceRevision.Valido('clave-prueba', 3, 1000, 999, 'v1', LFirma));
end;

procedure TTestsEnlaceRevision.PasadaLaCaducidadNoVale;
var
  LFirma: string;
begin
  LFirma := TEnlaceRevision.Firma('clave-prueba', 3, 1000, 'v1');
  Assert.IsFalse(TEnlaceRevision.Valido('clave-prueba', 3, 1000, 1001, 'v1', LFirma));
end;

procedure TTestsEnlaceRevision.FirmaAlteradaNoVale;
begin
  Assert.IsFalse(TEnlaceRevision.Valido('clave-prueba', 3, 1000, 999, 'v1', 'firma-inventada'));
end;

procedure TTestsEnlaceRevision.FirmaDeOtroTrabajoNoVale;
var
  LFirma: string;
begin
  LFirma := TEnlaceRevision.Firma('clave-prueba', 3, 1000, 'v1');
  Assert.IsFalse(TEnlaceRevision.Valido('clave-prueba', 4, 1000, 999, 'v1', LFirma), 'la firma va atada al id del trabajo');
end;

procedure TTestsEnlaceRevision.FirmaDeOtraVersionNoVale;
var
  LFirma: string;
begin
  // Si el trabajo se reindexó (otra versión), el enlace firmado con la anterior ya no vale.
  LFirma := TEnlaceRevision.Firma('clave-prueba', 3, 1000, 'v1');
  Assert.IsFalse(TEnlaceRevision.Valido('clave-prueba', 3, 1000, 999, 'v2', LFirma), 'la firma va atada a la versión');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsTablasSql);
  TDUnitX.RegisterTestFixture(TTestsEnlaceRevision);

end.
