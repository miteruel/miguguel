// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.PerfilAnomalias;

interface

uses
  DUnitX.TestFramework;

type
  /// <summary>Reglas que marcan las medidas del perfil con datos raros.</summary>
  [TestFixture]
  TTestsPerfilAnomalias = class
  public
    [Test] procedure UnaMedidaNormalNoSale;
    [Test] procedure UnaSolaLlamadaDeMasDeUnMinutoSale;
    [Test] procedure UnaRutaWebLentaSaleAunqueTodasLasLlamadasSeanLentas;
    [Test] procedure UnaRutaNoWebLentaNoSalePorSerLentaSola;
    [Test] procedure UnPicoSaleSoloConSuficientesLlamadas;
    [Test] procedure UnEmpeoramientoRespectoALaSesionAnteriorSale;
    [Test] procedure UnaMedidaSaleUnaSolaVezConLaPrimeraRegla;
    [Test] procedure LasDuracionesSeEscribenEnPalabras;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Nucleo.Perfil,
  MiGuguel.Nucleo.PerfilAnomalias;

function Medida(const AClave: string; ALlamadas: Int64; ATotalMs, AMaximoMs: Double): TEstadisticaPerfil;
begin
  Result := Default(TEstadisticaPerfil);
  Result.Clave := AClave;
  Result.Llamadas := ALlamadas;
  Result.TotalMs := ATotalMs;
  Result.MaximoMs := AMaximoMs;
  Result.UltimaMs := AMaximoMs;
end;

procedure TTestsPerfilAnomalias.UnaMedidaNormalNoSale;
begin
  Assert.AreEqual(0, Integer(Length(TPerfilAnomalias.Detectar(
    [Medida('indexar.archivo', 12000, 12000 * 40, 300), Medida('web GET /estado', 20, 40, 5)], nil))));
end;

procedure TTestsPerfilAnomalias.UnaSolaLlamadaDeMasDeUnMinutoSale;
var
  LAnomalias: TArray<TAnomaliaPerfil>;
begin
  LAnomalias := TPerfilAnomalias.Detectar([Medida('entidades', 1, 162879, 162879)], nil);
  Assert.AreEqual(1, Integer(Length(LAnomalias)));
  Assert.AreEqual('entidades', LAnomalias[0].Clave);
  Assert.IsTrue(Pos('163 s', LAnomalias[0].Motivo) > 0, LAnomalias[0].Motivo);
end;

procedure TTestsPerfilAnomalias.UnaRutaWebLentaSaleAunqueTodasLasLlamadasSeanLentas;
var
  LAnomalias: TArray<TAnomaliaPerfil>;
begin
  // 13 llamadas de unos 64 s: sin pico (el máximo no supera 5 veces la media), pero la ruta es lenta.
  LAnomalias := TPerfilAnomalias.Detectar([Medida('web POST /zombis/archivar', 13, 13 * 4000, 5000)], nil);
  Assert.AreEqual(1, Integer(Length(LAnomalias)));
  Assert.IsTrue(Pos('ruta web lenta', LAnomalias[0].Motivo) > 0, LAnomalias[0].Motivo);
end;

procedure TTestsPerfilAnomalias.UnaRutaNoWebLentaNoSalePorSerLentaSola;
begin
  // Una rutina de indexación que tarda 4 s por llamada puede ser lo normal para ella.
  Assert.AreEqual(0, Integer(Length(TPerfilAnomalias.Detectar([Medida('indexar.bloque.lote', 10, 40000, 6000)], nil))));
end;

procedure TTestsPerfilAnomalias.UnPicoSaleSoloConSuficientesLlamadas;
begin
  // Máximo 11 s con media de 200 ms en 50 llamadas: pico.
  Assert.AreEqual(1, Integer(Length(TPerfilAnomalias.Detectar([Medida('indexar.bloque.lote', 50, 10000, 11000)], nil))));
  // Con 2 llamadas no hay base para hablar de pico.
  Assert.AreEqual(0, Integer(Length(TPerfilAnomalias.Detectar([Medida('indexar.bloque.lote', 2, 3000, 2900)], nil))));
  // Un pico por debajo de un segundo no cuenta.
  Assert.AreEqual(0, Integer(Length(TPerfilAnomalias.Detectar([Medida('x', 50, 500, 900)], nil))));
end;

procedure TTestsPerfilAnomalias.UnEmpeoramientoRespectoALaSesionAnteriorSale;
var
  LAnomalias: TArray<TAnomaliaPerfil>;
begin
  LAnomalias := TPerfilAnomalias.Detectar([Medida('indexar.archivo', 100, 100 * 120, 200)],
    [Medida('indexar.archivo', 100, 100 * 30, 200)]);
  Assert.AreEqual(1, Integer(Length(LAnomalias)));
  Assert.IsTrue(Pos('empeora', LAnomalias[0].Motivo) > 0, LAnomalias[0].Motivo);
  // Sin sesión anterior no hay con qué comparar.
  Assert.AreEqual(0, Integer(Length(TPerfilAnomalias.Detectar([Medida('indexar.archivo', 100, 100 * 120, 200)], nil))));
  // Una mejora no es rara.
  Assert.AreEqual(0, Integer(Length(TPerfilAnomalias.Detectar([Medida('indexar.archivo', 100, 100 * 30, 200)],
    [Medida('indexar.archivo', 100, 100 * 120, 200)]))));
end;

procedure TTestsPerfilAnomalias.UnaMedidaSaleUnaSolaVezConLaPrimeraRegla;
var
  LAnomalias: TArray<TAnomaliaPerfil>;
begin
  // Cumple "llamada de más de un minuto", "ruta web lenta" y "pico" a la vez.
  LAnomalias := TPerfilAnomalias.Detectar([Medida('web GET /dependencias', 15, 15 * 45000, 155000)], nil);
  Assert.AreEqual(1, Integer(Length(LAnomalias)));
  Assert.IsTrue(Pos('una llamada duró', LAnomalias[0].Motivo) > 0, LAnomalias[0].Motivo);
end;

procedure TTestsPerfilAnomalias.LasDuracionesSeEscribenEnPalabras;
begin
  Assert.AreEqual('240 ms', TPerfilAnomalias.Duracion(240));
  Assert.AreEqual('1' + FormatSettings.DecimalSeparator + '9 s', TPerfilAnomalias.Duracion(1900));
  Assert.AreEqual('162 s', TPerfilAnomalias.Duracion(162000));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsPerfilAnomalias);

end.
