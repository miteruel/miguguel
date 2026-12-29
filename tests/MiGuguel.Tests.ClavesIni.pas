// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.ClavesIni;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsClavesIni = class
  public
    [Test] procedure EnteroRespetaElRango;
    [Test] procedure BooleanoSoloCeroOUno;
    [Test] procedure TextoConOpcionesSoloAceptaLasOpciones;
    [Test] procedure SecretoVacioNoCambiaYCortoNoVale;
    [Test] procedure ComprobacionNocturnaEsUnaHora;
    [Test] procedure NingunValorTieneSaltosDeLinea;
    [Test] procedure TodasLasClavesTienenValorPorDefectoValido;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Nucleo.ClavesIni;

function Clave(const ANombre: string): TClaveIni;
begin
  Assert.IsTrue(TClavesIni.Buscar(ANombre, Result), 'la clave ' + ANombre + ' existe');
end;

procedure TTestsClavesIni.EnteroRespetaElRango;
var
  LMotivo: string;
begin
  Assert.IsTrue(TClavesIni.Valido(Clave('Puerto'), '8080', LMotivo));
  Assert.IsTrue(TClavesIni.Valido(Clave('Puerto'), '65535', LMotivo));
  Assert.IsFalse(TClavesIni.Valido(Clave('Puerto'), '0', LMotivo), 'Puerto mínimo 1');
  Assert.IsFalse(TClavesIni.Valido(Clave('Puerto'), '65536', LMotivo), 'Puerto máximo 65535');
  Assert.IsFalse(TClavesIni.Valido(Clave('Puerto'), 'ocho', LMotivo), 'no es un número');
end;

procedure TTestsClavesIni.BooleanoSoloCeroOUno;
var
  LMotivo: string;
begin
  Assert.IsTrue(TClavesIni.Valido(Clave('Bandeja'), '0', LMotivo));
  Assert.IsTrue(TClavesIni.Valido(Clave('Bandeja'), '1', LMotivo));
  Assert.IsFalse(TClavesIni.Valido(Clave('Bandeja'), 'true', LMotivo));
end;

procedure TTestsClavesIni.TextoConOpcionesSoloAceptaLasOpciones;
var
  LMotivo: string;
begin
  Assert.IsTrue(TClavesIni.Valido(Clave('ProveedorChat'), 'makerai', LMotivo));
  Assert.IsTrue(TClavesIni.Valido(Clave('ProveedorChat'), '', LMotivo), 'vacío también es válido para elegir');
  Assert.IsFalse(TClavesIni.Valido(Clave('ProveedorChat'), 'openai', LMotivo), 'openai no es una opción de ProveedorChat');
end;

procedure TTestsClavesIni.SecretoVacioNoCambiaYCortoNoVale;
var
  LMotivo: string;
begin
  Assert.IsTrue(TClavesIni.Valido(Clave('ApiToken'), '', LMotivo), 'vacío: no cambiar');
  Assert.IsTrue(TClavesIni.Valido(Clave('ApiToken'), '0123456789abcdef', LMotivo), '16 caracteres');
  Assert.IsFalse(TClavesIni.Valido(Clave('ApiToken'), 'corto', LMotivo), 'menos de 16 caracteres');
end;

procedure TTestsClavesIni.ComprobacionNocturnaEsUnaHora;
var
  LMotivo: string;
begin
  Assert.IsTrue(TClavesIni.Valido(Clave('ComprobacionNocturna'), '02:00', LMotivo));
  Assert.IsTrue(TClavesIni.Valido(Clave('ComprobacionNocturna'), '', LMotivo), 'vacía: apagada');
  Assert.IsFalse(TClavesIni.Valido(Clave('ComprobacionNocturna'), '24:00', LMotivo));
  Assert.IsFalse(TClavesIni.Valido(Clave('ComprobacionNocturna'), '2:00', LMotivo));
end;

procedure TTestsClavesIni.NingunValorTieneSaltosDeLinea;
var
  LMotivo: string;
begin
  Assert.IsFalse(TClavesIni.Valido(Clave('OllamaUrl'), 'http://a' + sLineBreak + 'Puerto=1', LMotivo),
    'un salto de línea rompería el .ini');
end;

procedure TTestsClavesIni.TodasLasClavesTienenValorPorDefectoValido;
var
  LClave: TClaveIni;
  LMotivo: string;
begin
  for LClave in TClavesIni.Todas do
    Assert.IsTrue(TClavesIni.Valido(LClave, LClave.Defecto, LMotivo),
      LClave.Nombre + ': el valor por defecto debe ser válido (' + LMotivo + ')');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsClavesIni);

end.
