// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Dependencias;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsDependencias = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    procedure Escribir(const ARuta, AContenido: string);
    procedure IndexarCarpeta(const ANombre, ASubcarpeta: string);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure ElAnalizadorLeeLasClausulasUses;
    [Test] procedure LaUnidadConPuntosSeGuardaCompleta;
    [Test] procedure UsaYUsadaPorSeCruzan;
    [Test] procedure DetectaDependenciaCircularDirecta;
    [Test] procedure LasMasUsadasVanPorNumeroDeArchivos;
    [Test] procedure UnaUnidadExternaSeMarcaSinArchivo;
    [Test] procedure ElGrafoEscapaElTextoYEnlazaLosNodos;
    [Test] procedure ElGrafoResumeLosNodosSobrantes;
    [Test] procedure ElGrafoAdmiteOtrosRotulosParaLaHerencia;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Dependencias,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor,
  MiGuguel.Parsers.Interfaz,
  MiGuguel.Web.GrafoDependencias;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;

procedure TTestsDependencias.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-dep-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsDependencias.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsDependencias.Escribir(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
end;

procedure TTestsDependencias.IndexarCarpeta(const ANombre, ASubcarpeta: string);
var
  LMotor: TMotorIndexador;
  LId: Integer;
begin
  LId := TRepositorioTrabajos.Crear(FConexion, ANombre, TPath.Combine(FRaiz, ASubcarpeta), ['pas'], [], MegaByte);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, LId));
  finally
    LMotor.Free;
  end;
end;

procedure TTestsDependencias.ElAnalizadorLeeLasClausulasUses;
var
  LAnalisis: TResultadoAnalisis;
  LDependencia: TDependenciaAnalizada;
  LTexto: string;
begin
  LTexto := 'unit u;' + sLineBreak + 'interface' + sLineBreak + 'uses System.SysUtils, Vcl.Forms;' + sLineBreak +
    'type IAlfa = interface end;' + sLineBreak + 'implementation' + sLineBreak +
    'uses MiGuguel.Datos.Conexion in ''x.pas'', Otra;' + sLineBreak + 'end.';
  LAnalisis := FRegistro.Obtener('pas').Analizar(LTexto);
  Assert.AreEqual(4, Integer(Length(LAnalisis.Dependencias)));
  Assert.AreEqual('System.SysUtils', LAnalisis.Dependencias[0].Nombre);
  Assert.AreEqual('interface', LAnalisis.Dependencias[0].Seccion);
  Assert.AreEqual('Vcl.Forms', LAnalisis.Dependencias[1].Nombre);
  Assert.AreEqual('MiGuguel.Datos.Conexion', LAnalisis.Dependencias[2].Nombre, 'la cláusula in no cuenta como unidad');
  Assert.AreEqual('implementation', LAnalisis.Dependencias[2].Seccion);
  Assert.AreEqual('Otra', LAnalisis.Dependencias[3].Nombre);
  for LDependencia in LAnalisis.Dependencias do
    Assert.AreNotEqual('x', LDependencia.Nombre);
end;

procedure TTestsDependencias.LaUnidadConPuntosSeGuardaCompleta;
var
  LAnalisis: TResultadoAnalisis;
begin
  LAnalisis := FRegistro.Obtener('pas').Analizar('unit MiGuguel.Datos.Conexion;' + sLineBreak + 'interface' + sLineBreak +
    'implementation' + sLineBreak + 'end.');
  Assert.AreEqual('MiGuguel.Datos.Conexion', LAnalisis.Simbolos[0].Nombre);
end;

procedure TTestsDependencias.UsaYUsadaPorSeCruzan;
var
  LUsa, LUsadaPor: TArray<TRelacionUnidad>;
begin
  Escribir(TPath.Combine(FRaiz, 'a\base.pas'), 'unit Base;' + sLineBreak + 'interface' + sLineBreak + 'implementation' +
    sLineBreak + 'end.');
  Escribir(TPath.Combine(FRaiz, 'a\cliente.pas'), 'unit Cliente;' + sLineBreak + 'interface' + sLineBreak +
    'uses Base;' + sLineBreak + 'implementation' + sLineBreak + 'uses System.SysUtils;' + sLineBreak + 'end.');
  IndexarCarpeta('a', 'a');

  LUsa := TDependencias.Usa('cliente', '');
  Assert.AreEqual(2, Integer(Length(LUsa)));
  Assert.AreEqual('Base', LUsa[0].Nombre, 'interface primero');
  Assert.AreEqual('interface', LUsa[0].Seccion);
  Assert.IsTrue(LUsa[0].ArchivoId > 0, 'Base está indexada');
  Assert.AreEqual('System.SysUtils', LUsa[1].Nombre);
  Assert.AreEqual('implementation', LUsa[1].Seccion);

  LUsadaPor := TDependencias.UsadaPor('BASE', '');
  Assert.AreEqual(1, Integer(Length(LUsadaPor)));
  Assert.AreEqual('Cliente', LUsadaPor[0].Nombre);
  Assert.AreEqual(1, Integer(Length(TDependencias.Definiciones('base', ''))));
  Assert.AreEqual(0, Integer(Length(TDependencias.UsadaPor('cliente', 'otra raiz'))), 'el filtro de raíz se aplica');
end;

procedure TTestsDependencias.DetectaDependenciaCircularDirecta;
var
  LMutuas: TArray<string>;
begin
  Escribir(TPath.Combine(FRaiz, 'a\a.pas'), 'unit A;' + sLineBreak + 'interface' + sLineBreak + 'implementation' +
    sLineBreak + 'uses B;' + sLineBreak + 'end.');
  Escribir(TPath.Combine(FRaiz, 'a\b.pas'), 'unit B;' + sLineBreak + 'interface' + sLineBreak + 'uses A;' +
    sLineBreak + 'implementation' + sLineBreak + 'end.');
  IndexarCarpeta('a', 'a');
  LMutuas := TDependencias.Mutuas(TDependencias.Usa('a', ''), TDependencias.UsadaPor('a', ''));
  Assert.AreEqual(1, Integer(Length(LMutuas)));
  Assert.AreEqual('B', LMutuas[0]);
end;

procedure TTestsDependencias.LasMasUsadasVanPorNumeroDeArchivos;
var
  LUnidades: TArray<TUnidadUsada>;
begin
  Escribir(TPath.Combine(FRaiz, 'a\u1.pas'), 'unit U1; interface uses Comun, Rara; implementation end.');
  Escribir(TPath.Combine(FRaiz, 'a\u2.pas'), 'unit U2; interface uses Comun; implementation end.');
  Escribir(TPath.Combine(FRaiz, 'a\u3.pas'), 'unit U3; interface implementation uses Comun; end.');
  IndexarCarpeta('a', 'a');
  LUnidades := TDependencias.MasUsadas('', 10);
  Assert.AreEqual(2, Integer(Length(LUnidades)));
  Assert.AreEqual('Comun', LUnidades[0].Nombre);
  Assert.AreEqual(3, LUnidades[0].Usos);
  Assert.AreEqual(1, LUnidades[1].Usos);
end;

procedure TTestsDependencias.UnaUnidadExternaSeMarcaSinArchivo;
var
  LUsa: TArray<TRelacionUnidad>;
begin
  Escribir(TPath.Combine(FRaiz, 'a\u.pas'), 'unit U; interface uses Vcl.Forms; implementation end.');
  IndexarCarpeta('a', 'a');
  LUsa := TDependencias.Usa('u', '');
  Assert.AreEqual(1, Integer(Length(LUsa)));
  Assert.AreEqual(0, LUsa[0].ArchivoId, 'Vcl.Forms no está indexada');
end;

procedure TTestsDependencias.ElGrafoEscapaElTextoYEnlazaLosNodos;
var
  LCentro: TNodoGrafo;
  LUsa: TArray<TNodoGrafo>;
  LSvg: string;
begin
  LCentro.Texto := '<script>x';
  LCentro.Url := '';
  LCentro.Externo := False;
  LCentro.Circular := False;
  SetLength(LUsa, 1);
  LUsa[0].Texto := 'Datos & Más';
  LUsa[0].Url := '/dependencias?unidad=Datos';
  LUsa[0].Externo := True;
  LUsa[0].Circular := True;
  LSvg := GrafoSvg(LCentro, nil, LUsa);
  Assert.IsFalse(LSvg.Contains('<script>'), 'el texto va escapado');
  Assert.IsTrue(LSvg.Contains('&lt;script&gt;x'));
  Assert.IsTrue(LSvg.Contains('Datos &amp; Más'));
  Assert.IsTrue(LSvg.Contains('href="/dependencias?unidad=Datos"'));
  Assert.IsTrue(LSvg.Contains('externo'));
  Assert.IsTrue(LSvg.Contains('circular'));
  Assert.IsTrue(LSvg.StartsWith('<svg'));
  Assert.IsTrue(LSvg.EndsWith('</svg>'));
end;

procedure TTestsDependencias.ElGrafoResumeLosNodosSobrantes;
var
  LCentro: TNodoGrafo;
  LNodos: TArray<TNodoGrafo>;
  I: Integer;
  LSvg: string;
begin
  LCentro := Default(TNodoGrafo);
  LCentro.Texto := 'Centro';
  SetLength(LNodos, MaxNodosPorLado + 5);
  for I := 0 to Integer(Length(LNodos)) - 1 do
  begin
    LNodos[I] := Default(TNodoGrafo);
    LNodos[I].Texto := 'U' + IntToStr(I);
  end;
  LSvg := GrafoSvg(LCentro, LNodos, nil);
  Assert.IsTrue(LSvg.Contains('… y 5 más'));
  Assert.IsTrue(LSvg.Contains('>U15<'), 'se dibuja el último que cabe');
  Assert.IsFalse(LSvg.Contains('>U16<'), 'el siguiente ya no se dibuja');
end;

procedure TTestsDependencias.ElGrafoAdmiteOtrosRotulosParaLaHerencia;
var
  LCentro: TNodoGrafo;
  LSvg: string;
begin
  LCentro := Default(TNodoGrafo);
  LCentro.Texto := 'TBase';
  LSvg := GrafoSvg(LCentro, nil, nil);
  Assert.IsTrue(LSvg.Contains('>la usan<'), 'por defecto, los rótulos de dependencias');
  Assert.IsTrue(LSvg.Contains('>usa<'));
  Assert.IsTrue(LSvg.Contains('aria-label="Grafo de dependencias de TBase"'));

  LSvg := GrafoSvg(LCentro, nil, nil, 'heredan de ella', 'hereda de', 'Grafo de herencia de');
  Assert.IsTrue(LSvg.Contains('>heredan de ella<'));
  Assert.IsTrue(LSvg.Contains('>hereda de<'));
  Assert.IsTrue(LSvg.Contains('aria-label="Grafo de herencia de TBase"'));
  Assert.IsFalse(LSvg.Contains('la usan'), 'ya no queda el rótulo de dependencias');

  LSvg := GrafoSvg(LCentro, nil, nil, '<b>x</b>', 'y', 'z');
  Assert.IsFalse(LSvg.Contains('<b>'), 'los rótulos también van escapados');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsDependencias);

end.
