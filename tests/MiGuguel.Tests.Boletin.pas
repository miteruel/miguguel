// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Boletin;

interface

uses
  DUnitX.TestFramework;

type
  /// <summary>Formato del boletín de cambios: agrupado por carpeta y con mensaje si no hay cambios.</summary>
  [TestFixture]
  TTestsBoletin = class
  public
    [Test] procedure AgrupaLosCambiosPorCarpeta;
    [Test] procedure SinCambiosLoDice;
    [Test] procedure SinFraseDeCambioLoIndica;
  end;

implementation

uses
  System.StrUtils,
  MiGuguel.Busqueda.Boletin;

procedure TTestsBoletin.AgrupaLosCambiosPorCarpeta;
var
  LCambios: TArray<TCambioCarpeta>;
  LTexto: string;
begin
  SetLength(LCambios, 3);
  LCambios[0].Ruta := 'C:\proy\src';
  LCambios[0].Fecha := '2026-10-23T10:00:00';
  LCambios[0].Cambio := 'Ahora calcula el IVA.';
  LCambios[1].Ruta := 'C:\proy\src';
  LCambios[1].Fecha := '2026-10-20T09:00:00';
  LCambios[1].Cambio := 'Añade el cálculo de descuentos.';
  LCambios[2].Ruta := 'C:\proy\test';
  LCambios[2].Fecha := '2026-10-22T08:00:00';
  LCambios[2].Cambio := '';
  LTexto := TBoletin.Markdown('proy', '2026-10-16', LCambios);
  Assert.IsTrue(Pos('## C:\proy\src', LTexto) > 0, 'la carpeta aparece como encabezado');
  Assert.AreEqual(0, PosEx('## C:\proy\src', LTexto, Pos('## C:\proy\src', LTexto) + 1), 'una sola vez aunque tenga dos cambios');
  Assert.IsTrue(Pos('- 2026-10-23T10:00:00: Ahora calcula el IVA.', LTexto) > 0);
end;

procedure TTestsBoletin.SinCambiosLoDice;
begin
  Assert.IsTrue(Pos('No hay cambios en el periodo.', TBoletin.Markdown('proy', '2026-10-16', nil)) > 0);
end;

procedure TTestsBoletin.SinFraseDeCambioLoIndica;
var
  LCambios: TArray<TCambioCarpeta>;
begin
  SetLength(LCambios, 1);
  LCambios[0].Ruta := 'C:\proy\test';
  LCambios[0].Fecha := '2026-10-22T08:00:00';
  LCambios[0].Cambio := '';
  Assert.IsTrue(Pos('resumen actualizado (sin frase de cambio)', TBoletin.Markdown('proy', '2026-10-16', LCambios)) > 0);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsBoletin);

end.
