// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Gemelas;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Busqueda.Gemelas,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsJaccardGemelas = class
  public
    [Test] procedure ListasIgualesDan100;
    [Test] procedure SinNadaEnComunDan0;
    [Test] procedure LaMitadEnComunDa50;
  end;

  [TestFixture]
  TTestsGemelas = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    procedure Escribir(const ARuta, AContenido: string);
    function Lineas(const APrefijo: string; ASustituida: Integer): string;
    function Crear(const ANombre, ARuta: string): Integer;
    procedure Indexar(AId: Integer);
    /// <summary>Dos carpetas: uno\ y dos\, con x.pas idéntico en las dos e y.pas con una línea cambiada en dos\.</summary>
    procedure PrepararDosCarpetas;
    function Criterios(AFecha, ATamano, AContenido, AParecido: Boolean; AUmbral, AMinimo: Integer): TCriteriosGemelas;
    function Buscar(const ACriterios: TCriteriosGemelas; out ATotal: Integer): TArray<TPareja>;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure SinCriteriosBastaElNombre;
    [Test] procedure ContenidoIdenticoCuentaSoloLosIguales;
    [Test] procedure ParecidoRespetaElUmbral;
    [Test] procedure MinimoOcultaLasParejasFlojas;
    [Test] procedure CarpetasEliminablesRechazaLoPeligroso;
  end;

implementation

uses
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';

{ TTestsJaccardGemelas }

procedure TTestsJaccardGemelas.ListasIgualesDan100;
begin
  Assert.AreEqual(100, TGemelas.Jaccard([1, 2, 3], [1, 2, 3]));
end;

procedure TTestsJaccardGemelas.SinNadaEnComunDan0;
begin
  Assert.AreEqual(0, TGemelas.Jaccard([1, 2], [3, 4]));
end;

procedure TTestsJaccardGemelas.LaMitadEnComunDa50;
begin
  // Dos en común de cuatro distintos en total.
  Assert.AreEqual(50, TGemelas.Jaccard([1, 2, 3], [2, 3, 4]));
end;

{ TTestsGemelas }

procedure TTestsGemelas.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-gem-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsGemelas.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsGemelas.Escribir(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
end;

function TTestsGemelas.Lineas(const APrefijo: string; ASustituida: Integer): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to 10 do
    if I = ASustituida then
      Result := Result + 'cambiada ' + IntToStr(I) + sLineBreak
    else
      Result := Result + APrefijo + ' ' + IntToStr(I) + sLineBreak;
end;

function TTestsGemelas.Crear(const ANombre, ARuta: string): Integer;
begin
  Result := TRepositorioTrabajos.Crear(FConexion, ANombre, ARuta, ['pas'], [], 1024 * 1024);
end;

procedure TTestsGemelas.Indexar(AId: Integer);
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

procedure TTestsGemelas.PrepararDosCarpetas;
var
  LRaiz: string;
begin
  LRaiz := TPath.Combine(FRaiz, 'proyecto');
  Escribir(TPath.Combine(LRaiz, 'uno\x.pas'), Lineas('gamma', 0));
  Escribir(TPath.Combine(LRaiz, 'uno\y.pas'), Lineas('alfa', 0));
  Escribir(TPath.Combine(LRaiz, 'dos\x.pas'), Lineas('gamma', 0));
  Escribir(TPath.Combine(LRaiz, 'dos\y.pas'), Lineas('alfa', 5));
  Indexar(Crear('proyecto', LRaiz));
end;

function TTestsGemelas.Criterios(AFecha, ATamano, AContenido, AParecido: Boolean; AUmbral, AMinimo: Integer): TCriteriosGemelas;
begin
  Result.Fecha := AFecha;
  Result.Tamano := ATamano;
  Result.Contenido := AContenido;
  Result.Parecido := AParecido;
  Result.UmbralParecido := AUmbral;
  Result.MinimoPorcentaje := AMinimo;
end;

function TTestsGemelas.Buscar(const ACriterios: TCriteriosGemelas; out ATotal: Integer): TArray<TPareja>;
var
  LTruncado: Boolean;
begin
  Result := TGemelas.Buscar(ACriterios, 10, ATotal, LTruncado);
  Assert.IsFalse(LTruncado, 'con dos carpetas no se trunca');
end;

procedure TTestsGemelas.SinCriteriosBastaElNombre;
var
  LTotal: Integer;
  LParejas: TArray<TPareja>;
begin
  PrepararDosCarpetas;
  LParejas := Buscar(Criterios(False, False, False, False, 90, 1), LTotal);
  Assert.AreEqual(1, LTotal, 'una pareja de carpetas');
  Assert.AreEqual(2, LParejas[0].ArchivosComunes, 'x.pas e y.pas');
  Assert.AreEqual(100, LParejas[0].Porcentaje, 'con solo el nombre, las dos coinciden');
  Assert.IsTrue(LParejas[0].PocaEvidencia, 'cada carpeta tiene solo 2 archivos');
end;

procedure TTestsGemelas.ContenidoIdenticoCuentaSoloLosIguales;
var
  LTotal: Integer;
  LParejas: TArray<TPareja>;
begin
  PrepararDosCarpetas;
  LParejas := Buscar(Criterios(False, False, True, False, 90, 1), LTotal);
  Assert.AreEqual(1, LTotal);
  Assert.AreEqual(1, LParejas[0].MismoContenido, 'solo x.pas es idéntico');
  Assert.AreEqual(1, LParejas[0].Coincidentes);
  Assert.AreEqual(33, LParejas[0].Porcentaje, 'uno en común de dos+dos archivos distintos: 1 / (2 + 2 - 1)');
end;

procedure TTestsGemelas.ParecidoRespetaElUmbral;
var
  LTotal: Integer;
  LParejas: TArray<TPareja>;
begin
  PrepararDosCarpetas;
  // y.pas tiene 9 líneas en común de 11 distintas: 81 %.
  LParejas := Buscar(Criterios(False, False, False, True, 80, 1), LTotal);
  Assert.AreEqual(100, LParejas[0].Porcentaje, 'con umbral 80 entran los dos');

  LParejas := Buscar(Criterios(False, False, False, True, 90, 1), LTotal);
  Assert.AreEqual(33, LParejas[0].Porcentaje, 'con umbral 90 solo entra x.pas');
  Assert.IsTrue(LParejas[0].SimilitudMedia > 50, 'la similitud media de las dos es alta');
end;

procedure TTestsGemelas.MinimoOcultaLasParejasFlojas;
var
  LTotal: Integer;
  LParejas: TArray<TPareja>;
begin
  PrepararDosCarpetas;
  // Con contenido idéntico la pareja llega al 50 %: con un mínimo de 80 no se muestra.
  LParejas := Buscar(Criterios(False, False, True, False, 90, 80), LTotal);
  Assert.AreEqual(0, LTotal);
  Assert.AreEqual(0, Integer(Length(LParejas)));
end;

procedure TTestsGemelas.CarpetasEliminablesRechazaLoPeligroso;
var
  LConsulta: TFDQuery;
  LIdDos: Integer;
  LEliminables: TArray<TCarpetaEliminable>;
begin
  PrepararDosCarpetas;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.Open('SELECT id FROM carpetas WHERE nombre = ''dos''');
    LIdDos := LConsulta.Fields[0].AsInteger;
  finally
    LConsulta.Free;
  end;

  // Esta comprobación no borra nada: solo decide qué se podría enviar a la Papelera.
  LEliminables := TGemelas.CarpetasEliminables([LIdDos, 999999]);
  Assert.AreEqual('', LEliminables[0].Motivo, 'una carpeta dentro de la raíz, existente y visible, se puede');
  Assert.IsTrue(ContainsText(LEliminables[1].Motivo, 'no está'), 'un id que no está en el índice se rechaza');

  FConexion.ExecSQL('UPDATE trabajos SET visible = 0');
  LEliminables := TGemelas.CarpetasEliminables([LIdDos]);
  Assert.IsTrue(ContainsText(LEliminables[0].Motivo, 'oculto'), 'una carpeta de un trabajo oculto se rechaza');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsJaccardGemelas);
  TDUnitX.RegisterTestFixture(TTestsGemelas);

end.
