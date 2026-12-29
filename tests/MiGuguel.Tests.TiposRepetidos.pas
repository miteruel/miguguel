// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.TiposRepetidos;

// Tipos repetidos: la agrupación y los filtros (longitud, apariciones, unidades) y la normalización del código, sin base.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsTiposRepetidos = class
  public
    [Test] procedure AgrupaPorTipoYNombreSinMayusculas;
    [Test] procedure FiltraPorLongitudDelNombre;
    [Test] procedure ExigeApariccionesMinimasYUnidadesDistintas;
    [Test] procedure NormalizarPonerValoresPorDefectoYSoloTiposPermitidos;
    [Test] procedure ElMaximoDeAparicionesQuitaLosNombresComunes;
    [Test] procedure NormalizarCuerpoIgnoraSangriaYLineasVacias;
    [Test] procedure LeeArchivosAnsiYUtf8ConSusNumerosDeLinea;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.TiposRepetidos;

function Aparicion(const ANombre, ATipo, ARuta: string; ALinea: Integer): TSimboloRepetido;
begin
  Result := Default(TSimboloRepetido);
  Result.Nombre := ANombre;
  Result.Tipo := ATipo;
  Result.Ruta := ARuta;
  Result.Linea := ALinea;
  Result.LineaFin := ALinea + 5;
end;

procedure TTestsTiposRepetidos.AgrupaPorTipoYNombreSinMayusculas;
var
  LSimbolos: TArray<TSimboloRepetido>;
  LCriterios: TCriteriosRepetidos;
  LGrupos: TArray<TGrupoRepetido>;
begin
  LSimbolos := TArray<TSimboloRepetido>.Create(
    Aparicion('TFoo', 'clase', 'a.pas', 10),
    Aparicion('tfoo', 'clase', 'b.pas', 20),
    Aparicion('TFoo', 'record', 'c.pas', 30));
  LCriterios := TTiposRepetidos.Normalizar(Default(TCriteriosRepetidos));
  LGrupos := TTiposRepetidos.Agrupar(LSimbolos, LCriterios);
  // La clase TFoo aparece dos veces (sin distinguir mayúsculas); el record es otro tipo y no se repite.
  Assert.AreEqual(1, Integer(Length(LGrupos)), 'un solo grupo repetido');
  Assert.AreEqual('clase', LGrupos[0].Tipo);
  Assert.AreEqual(2, Integer(Length(LGrupos[0].Apariciones)));
end;

procedure TTestsTiposRepetidos.FiltraPorLongitudDelNombre;
var
  LSimbolos: TArray<TSimboloRepetido>;
  LCriterios: TCriteriosRepetidos;
begin
  LSimbolos := TArray<TSimboloRepetido>.Create(
    Aparicion('TCorta', 'clase', 'a.pas', 10),
    Aparicion('TCorta', 'clase', 'b.pas', 10),
    Aparicion('TMuyLargoDeVerdad', 'clase', 'a.pas', 40),
    Aparicion('TMuyLargoDeVerdad', 'clase', 'b.pas', 40));
  LCriterios := TTiposRepetidos.Normalizar(Default(TCriteriosRepetidos));
  LCriterios.LongitudMinima := 10;
  Assert.AreEqual(1, Integer(Length(TTiposRepetidos.Agrupar(LSimbolos, LCriterios))), 'solo el nombre largo');
  LCriterios.LongitudMinima := 0;
  LCriterios.LongitudMaxima := 10;
  Assert.AreEqual(1, Integer(Length(TTiposRepetidos.Agrupar(LSimbolos, LCriterios))), 'solo el nombre corto');
  LCriterios.LongitudMaxima := 5;
  Assert.AreEqual(0, Integer(Length(TTiposRepetidos.Agrupar(LSimbolos, LCriterios))), 'ninguno cabe en 5');
end;

procedure TTestsTiposRepetidos.ExigeApariccionesMinimasYUnidadesDistintas;
var
  LSimbolos: TArray<TSimboloRepetido>;
  LCriterios: TCriteriosRepetidos;
begin
  // Tres apariciones, dos en la misma unidad.
  LSimbolos := TArray<TSimboloRepetido>.Create(
    Aparicion('TRep', 'record', 'a.pas', 10),
    Aparicion('TRep', 'record', 'a.pas', 90),
    Aparicion('TRep', 'record', 'b.pas', 10));
  LCriterios := TTiposRepetidos.Normalizar(Default(TCriteriosRepetidos));
  Assert.AreEqual(1, Integer(Length(TTiposRepetidos.Agrupar(LSimbolos, LCriterios))), 'por defecto basta con dos');
  LCriterios.ApariccionesMinimas := 4;
  Assert.AreEqual(0, Integer(Length(TTiposRepetidos.Agrupar(LSimbolos, LCriterios))), 'pide cuatro: no llega');
  LCriterios.ApariccionesMinimas := 2;
  LCriterios.SoloUnidadesDistintas := True;
  Assert.AreEqual(1, Integer(Length(TTiposRepetidos.Agrupar(LSimbolos, LCriterios))), 'hay dos unidades');
  LSimbolos := TArray<TSimboloRepetido>.Create(
    Aparicion('TRep', 'record', 'a.pas', 10),
    Aparicion('TRep', 'record', 'a.pas', 90));
  Assert.AreEqual(0, Integer(Length(TTiposRepetidos.Agrupar(LSimbolos, LCriterios))), 'la misma unidad no cuenta');
end;

procedure TTestsTiposRepetidos.ElMaximoDeAparicionesQuitaLosNombresComunes;
var
  LSimbolos: TArray<TSimboloRepetido>;
  LCriterios: TCriteriosRepetidos;
  LGrupos: TArray<TGrupoRepetido>;
begin
  // TComun aparece tres veces; TRaro dos. Con máximo 2 solo sale TRaro.
  LSimbolos := TArray<TSimboloRepetido>.Create(
    Aparicion('TComun', 'clase', 'a.pas', 10),
    Aparicion('TComun', 'clase', 'b.pas', 10),
    Aparicion('TComun', 'clase', 'c.pas', 10),
    Aparicion('TRaro', 'clase', 'a.pas', 20),
    Aparicion('TRaro', 'clase', 'b.pas', 20));
  LCriterios := TTiposRepetidos.Normalizar(Default(TCriteriosRepetidos));
  Assert.AreEqual(2, Integer(Length(TTiposRepetidos.Agrupar(LSimbolos, LCriterios))), 'sin máximo salen los dos');
  LCriterios.ApariccionesMaximas := 2;
  LGrupos := TTiposRepetidos.Agrupar(LSimbolos, LCriterios);
  Assert.AreEqual(1, Integer(Length(LGrupos)), 'con máximo 2 solo queda el que tiene dos');
  Assert.AreEqual('TRaro', LGrupos[0].Nombre);
end;

procedure TTestsTiposRepetidos.NormalizarPonerValoresPorDefectoYSoloTiposPermitidos;
var
  LCriterios: TCriteriosRepetidos;
begin
  LCriterios := TTiposRepetidos.Normalizar(Default(TCriteriosRepetidos));
  Assert.AreEqual(4, Integer(Length(LCriterios.Tipos)), 'sin tipos elegidos, los cuatro');
  Assert.AreEqual(2, LCriterios.ApariccionesMinimas, 'por debajo de dos, se usa dos');

  LCriterios := Default(TCriteriosRepetidos);
  LCriterios.Tipos := TArray<string>.Create('CLASE', 'procedure', ' record ', 'clase');
  LCriterios := TTiposRepetidos.Normalizar(LCriterios);
  Assert.AreEqual(2, Integer(Length(LCriterios.Tipos)), 'sin mayúsculas, sin repetidos, sin tipos fuera de la lista');
  Assert.AreEqual('clase', LCriterios.Tipos[0]);
  Assert.AreEqual('record', LCriterios.Tipos[1]);
end;

procedure TTestsTiposRepetidos.NormalizarCuerpoIgnoraSangriaYLineasVacias;
var
  LCopia, LOriginal: string;
begin
  LOriginal := TTiposRepetidos.NormalizarCuerpo(
    TArray<string>.Create('type', '  TFoo = class', '', '    FX: Integer;', '  end;'), 2, 5);
  LCopia := TTiposRepetidos.NormalizarCuerpo(
    TArray<string>.Create('', '        TFoo = class', '    FX: Integer;', '', '  end;'), 2, 5);
  Assert.AreEqual(LOriginal, LCopia, 'la sangría y las líneas vacías no cambian el código');
  Assert.AreNotEqual('', LOriginal);
end;

procedure TTestsTiposRepetidos.LeeArchivosAnsiYUtf8ConSusNumerosDeLinea;
var
  LRuta, LRutaUtf8: string;
  LLineas: TArray<string>;
begin
  // Un archivo antiguo en ANSI (á es el byte 0xE1) y uno en UTF-8 (á son dos bytes): los dos se leen sin excepción.
  LRuta := TPath.Combine(TPath.GetTempPath, 'miguguel-ansi-' + TGUID.NewGuid.ToString + '.pas');
  LRutaUtf8 := TPath.Combine(TPath.GetTempPath, 'miguguel-utf8-' + TGUID.NewGuid.ToString + '.pas');
  try
    TFile.WriteAllBytes(LRuta, TBytes.Create($75, $6E, $69, $74, $20, $41, $3B, $0D, $0A, $76, $61, $72, $20, $78, $3A, $20,
      $73, $74, $72, $69, $6E, $67, $20, $3D, $20, $27, $E1, $27, $3B));
    TFile.WriteAllText(LRutaUtf8, 'unit B;' + sLineBreak + 'var x: string = ''á'';', TEncoding.UTF8);
    LLineas := TTiposRepetidos.LeerLineas(LRuta);
    Assert.AreEqual(2, Integer(Length(LLineas)), 'dos líneas en el ANSI');
    Assert.IsTrue(Pos(#$E1, LLineas[1]) > 0, 'el á ANSI llega como á');
    LLineas := TTiposRepetidos.LeerLineas(LRutaUtf8);
    Assert.AreEqual(2, Integer(Length(LLineas)), 'dos líneas en el UTF-8');
    Assert.IsTrue(Pos(#$E1, LLineas[1]) > 0, 'el á UTF-8 también llega como á');
  finally
    TFile.Delete(LRuta);
    TFile.Delete(LRutaUtf8);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsTiposRepetidos);

end.
