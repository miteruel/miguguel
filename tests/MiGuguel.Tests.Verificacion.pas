// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Verificacion;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsVerificacion = class
  public
    [Test] procedure ColumnaQueFaltaSeInforma;
    [Test] procedure TablaSobranteSeInforma;
    [Test] procedure IgualesNoHayDiferencias;
    [Test] procedure ElementosNormalizanMayusculasYOrden;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Datos.Verificacion;

procedure TTestsVerificacion.ColumnaQueFaltaSeInforma;
var
  LDiferencias: TArray<string>;
begin
  LDiferencias := TVerificacionEsquema.Diferencias(
    ['trabajos', 'trabajos.id', 'trabajos.nombre', 'trabajos.visible'],
    ['trabajos', 'trabajos.id', 'trabajos.nombre']);
  Assert.AreEqual(1, Integer(Length(LDiferencias)));
  Assert.AreEqual('falta: trabajos.visible', LDiferencias[0]);
end;

procedure TTestsVerificacion.TablaSobranteSeInforma;
var
  LDiferencias: TArray<string>;
begin
  LDiferencias := TVerificacionEsquema.Diferencias(['trabajos'], ['trabajos', 'tabla_vieja']);
  Assert.AreEqual(1, Integer(Length(LDiferencias)));
  Assert.AreEqual('sobra: tabla_vieja', LDiferencias[0]);
end;

procedure TTestsVerificacion.IgualesNoHayDiferencias;
begin
  Assert.AreEqual(0, Integer(Length(TVerificacionEsquema.Diferencias(['a', 'a.x'], ['a', 'a.x']))));
end;

procedure TTestsVerificacion.ElementosNormalizanMayusculasYOrden;
var
  LElementos: TArray<string>;
begin
  LElementos := TVerificacionEsquema.Elementos(['Trabajos', 'Archivos'], ['Trabajos.Id']);
  Assert.AreEqual('archivos', LElementos[0]);
  Assert.AreEqual('trabajos', LElementos[1]);
  Assert.AreEqual('trabajos.id', LElementos[2]);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsVerificacion);

end.
