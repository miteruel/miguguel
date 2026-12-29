// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.DiffSemantico;

// diff_semantico: extracción y comparación de rutinas (pura) y el diff contra git sobre repositorios temporales reales.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsRutinas = class
  public
    [Test] procedure ExtraeLasRutinasImplementadas;
    [Test] procedure LasSobrecargasTienenClaveDistinta;
    [Test] procedure UnaCabeceraEnVariasLineasEsUnaRutina;
    [Test] procedure ForwardNoTieneCuerpo;
    [Test] procedure UnTextoSinImplementationSeLeeEntero;
  end;

  [TestFixture]
  TTestsCompararTextos = class
  public
    [Test] procedure UnCuerpoMasLargoSeCuentaEnLineas;
    [Test] procedure UnaFirmaCambiadaSeDice;
    [Test] procedure UnaRutinaNuevaYUnaQuitada;
    [Test] procedure SoloEspaciosYLineasVaciasNoCuentan;
    [Test] procedure UnaSobrecargaCambiadaSeDetecta;
    [Test] procedure LoNoCambiadoNoSale;
  end;

  [TestFixture]
  TTestsEnlazarMovidas = class
  public
    [Test] procedure UnaRutinaQueCambiaDeUnidadEsMovida;
    [Test] procedure UnCuerpoIgualConOtroNombreEsRenombrada;
    [Test] procedure UnCuerpoCortoNoSeEnlazaPorAzar;
    [Test] procedure UnCuerpoMedioNoSeRenombra;
  end;

  [TestFixture]
  TTestsDiffDeGit = class
  strict private
    FCarpeta: string;
    procedure Git(const AArgumentos: array of string);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure UnaBaseNoValidaSeRechaza;
    [Test] procedure ModificadoYNuevoSeResumenPorRutina;
    [Test] procedure SinCambiosNoDevuelveNada;
    [Test] procedure LasRutasSalenConBarraInvertida;
    [Test] procedure UnArchivoAnsiConAcentosSeCompara;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.DiffSemantico,
  MiGuguel.Nucleo.Git;

const
  Unidad1 = 'unit U;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
    'procedure A;' + sLineBreak + 'begin' + sLineBreak + '  X;' + sLineBreak + 'end;' + sLineBreak + sLineBreak +
    'function B(const N: Integer): Integer;' + sLineBreak + 'begin' + sLineBreak + '  Result := N;' + sLineBreak + 'end;' + sLineBreak +
    sLineBreak + 'procedure C;' + sLineBreak + 'begin' + sLineBreak + '  Y;' + sLineBreak + 'end;' + sLineBreak + 'end.';

function Cuerpo(const ALineas: array of string): string;
var
  LLinea: string;
begin
  Result := '';
  for LLinea in ALineas do
    Result := Result + LLinea + sLineBreak;
end;

function Hay(const ACambios: TArray<TCambioRutina>; ATipo: TTipoCambioRutina; const ANombre: string): Boolean;
var
  LCambio: TCambioRutina;
begin
  Result := False;
  for LCambio in ACambios do
    if (LCambio.Tipo = ATipo) and SameText(LCambio.Nombre, ANombre) then
      Exit(True);
end;

{ TTestsRutinas }

procedure TTestsRutinas.ExtraeLasRutinasImplementadas;
var
  LRutinas: TArray<TRutinaFuente>;
begin
  LRutinas := TDiffSemantico.Rutinas(Unidad1);
  Assert.AreEqual(3, Integer(Length(LRutinas)));
  Assert.AreEqual('A', LRutinas[0].Nombre);
  Assert.AreEqual('B', LRutinas[1].Nombre);
  Assert.AreEqual('C', LRutinas[2].Nombre);
  Assert.AreEqual(4, LRutinas[0].Linea, 'A empieza en la línea 4');
  Assert.AreEqual(3, LRutinas[0].LineasCuerpo, 'begin, X; y end;');
end;

procedure TTestsRutinas.LasSobrecargasTienenClaveDistinta;
var
  LRutinas: TArray<TRutinaFuente>;
begin
  LRutinas := TDiffSemantico.Rutinas(Cuerpo(['implementation', 'procedure P(A: Integer);', 'begin', 'end;',
    'procedure P(A: string);', 'begin', 'end;']));
  Assert.AreEqual(2, Integer(Length(LRutinas)));
  Assert.AreEqual('p', LRutinas[0].Clave);
  Assert.AreEqual('p#2', LRutinas[1].Clave);
end;

procedure TTestsRutinas.UnaCabeceraEnVariasLineasEsUnaRutina;
var
  LRutinas: TArray<TRutinaFuente>;
begin
  LRutinas := TDiffSemantico.Rutinas(Cuerpo(['implementation', 'function TFoo.Larga(const A: Integer;', '  const B: string): Boolean;',
    'begin', '  Result := True;', 'end;']));
  Assert.AreEqual(1, Integer(Length(LRutinas)));
  Assert.AreEqual('TFoo.Larga', LRutinas[0].Nombre);
  Assert.IsTrue(Pos('const B: string', LRutinas[0].Firma) > 0, 'la firma junta las dos líneas');
end;

procedure TTestsRutinas.ForwardNoTieneCuerpo;
var
  LRutinas: TArray<TRutinaFuente>;
begin
  LRutinas := TDiffSemantico.Rutinas(Cuerpo(['implementation', 'procedure Adelantada; forward;', 'procedure Real;', 'begin',
    'end;']));
  Assert.AreEqual(1, Integer(Length(LRutinas)));
  Assert.AreEqual('Real', LRutinas[0].Nombre);
end;

procedure TTestsRutinas.UnTextoSinImplementationSeLeeEntero;
begin
  Assert.AreEqual(1, Integer(Length(TDiffSemantico.Rutinas(Cuerpo(['procedure Suelta;', 'begin', 'end;'])))));
end;

{ TTestsCompararTextos }

procedure TTestsCompararTextos.UnCuerpoMasLargoSeCuentaEnLineas;
var
  LCambios: TArray<TCambioRutina>;
begin
  LCambios := TDiffSemantico.CompararTextos(Unidad1, StringReplace(Unidad1, '  X;', '  X;' + sLineBreak + '  Q;', []));
  Assert.AreEqual(1, Integer(Length(LCambios)));
  Assert.IsTrue(LCambios[0].Tipo = tcrCuerpo);
  Assert.AreEqual('A', LCambios[0].Nombre);
  Assert.IsTrue(Pos('+1', LCambios[0].Detalle) > 0, LCambios[0].Detalle);
end;

procedure TTestsCompararTextos.UnaFirmaCambiadaSeDice;
var
  LCambios: TArray<TCambioRutina>;
begin
  LCambios := TDiffSemantico.CompararTextos(Unidad1, StringReplace(Unidad1, 'function B(const N: Integer)', 'function B(N: Int64)', []));
  Assert.IsTrue(Hay(LCambios, tcrFirma, 'B'));
  Assert.IsTrue(Pos('antes:', LCambios[0].Detalle) > 0);
end;

procedure TTestsCompararTextos.UnaRutinaNuevaYUnaQuitada;
var
  LCambios: TArray<TCambioRutina>;
  LNuevo: string;
begin
  LNuevo := StringReplace(Unidad1, 'procedure C;' + sLineBreak + 'begin' + sLineBreak + '  Y;' + sLineBreak + 'end;',
    'procedure D;' + sLineBreak + 'begin' + sLineBreak + '  Z;' + sLineBreak + 'end;', []);
  LCambios := TDiffSemantico.CompararTextos(Unidad1, LNuevo);
  Assert.IsTrue(Hay(LCambios, tcrAnadida, 'D'));
  Assert.IsTrue(Hay(LCambios, tcrQuitada, 'C'));
end;

procedure TTestsCompararTextos.SoloEspaciosYLineasVaciasNoCuentan;
var
  LNuevo: string;
begin
  LNuevo := StringReplace(Unidad1, '  Result := N;', '    Result   :=   N;' + sLineBreak + sLineBreak, []);
  Assert.AreEqual(0, Integer(Length(TDiffSemantico.CompararTextos(Unidad1, LNuevo))));
end;

procedure TTestsCompararTextos.UnaSobrecargaCambiadaSeDetecta;
var
  LViejo, LNuevo: string;
  LCambios: TArray<TCambioRutina>;
begin
  LViejo := Cuerpo(['implementation', 'procedure P(A: Integer);', 'begin', '  Uno;', 'end;', 'procedure P(A: string);', 'begin',
    '  Dos;', 'end;']);
  LNuevo := StringReplace(LViejo, '  Dos;', '  Dos;' + sLineBreak + '  Tres;', []);
  LCambios := TDiffSemantico.CompararTextos(LViejo, LNuevo);
  Assert.AreEqual(1, Integer(Length(LCambios)));
  Assert.IsTrue(Pos('(A: string)', LCambios[0].Nombre) = 0);
  Assert.IsTrue(LCambios[0].Tipo = tcrCuerpo, 'solo cambia la segunda sobrecarga');
end;

procedure TTestsCompararTextos.LoNoCambiadoNoSale;
begin
  Assert.AreEqual(0, Integer(Length(TDiffSemantico.CompararTextos(Unidad1, Unidad1))));
end;

{ TTestsEnlazarMovidas }

function Cinco(const ANombre: string): string;
begin
  Result := Cuerpo(['implementation', 'procedure ' + ANombre + ';', 'begin', '  Uno;', '  Dos;', '  Tres;', '  Cuatro;',
    '  Cinco;', '  Seis;', 'end;']);
end;

procedure TTestsEnlazarMovidas.UnaRutinaQueCambiaDeUnidadEsMovida;
var
  LArchivos: TArray<TDiffArchivo>;
begin
  SetLength(LArchivos, 2);
  LArchivos[0].Ruta := 'a.pas';
  LArchivos[0].Cambios := TDiffSemantico.CompararTextos(Cinco('Mueve'), Cuerpo(['implementation']));
  LArchivos[1].Ruta := 'b.pas';
  LArchivos[1].Cambios := TDiffSemantico.CompararTextos(Cuerpo(['implementation']), Cinco('Mueve'));
  TDiffSemantico.EnlazarMovidas(LArchivos);
  Assert.AreEqual(0, Integer(Length(LArchivos[0].Cambios)), 'la quitada se absorbe');
  Assert.AreEqual(1, Integer(Length(LArchivos[1].Cambios)));
  Assert.IsTrue(LArchivos[1].Cambios[0].Tipo = tcrMovida);
  Assert.IsTrue(Pos('a.pas', LArchivos[1].Cambios[0].Detalle) > 0, 'dice de dónde viene');
end;

procedure TTestsEnlazarMovidas.UnCuerpoIgualConOtroNombreEsRenombrada;
var
  LArchivos: TArray<TDiffArchivo>;
begin
  SetLength(LArchivos, 1);
  LArchivos[0].Ruta := 'a.pas';
  LArchivos[0].Cambios := TDiffSemantico.CompararTextos(Cinco('Antes'), Cinco('Despues'));
  Assert.AreEqual(2, Integer(Length(LArchivos[0].Cambios)), 'antes de enlazar: una nueva y una quitada');
  TDiffSemantico.EnlazarMovidas(LArchivos);
  Assert.AreEqual(1, Integer(Length(LArchivos[0].Cambios)));
  Assert.IsTrue(LArchivos[0].Cambios[0].Tipo = tcrRenombrada);
  Assert.IsTrue(Pos('Antes', LArchivos[0].Cambios[0].Detalle) > 0);
end;

procedure TTestsEnlazarMovidas.UnCuerpoCortoNoSeEnlazaPorAzar;
var
  LArchivos: TArray<TDiffArchivo>;
begin
  SetLength(LArchivos, 2);
  LArchivos[0].Cambios := TDiffSemantico.CompararTextos(Cuerpo(['implementation', 'procedure Vacia;', 'begin', 'end;']),
    Cuerpo(['implementation']));
  LArchivos[1].Cambios := TDiffSemantico.CompararTextos(Cuerpo(['implementation']), Cuerpo(['implementation', 'procedure Vacia;',
    'begin', 'end;']));
  TDiffSemantico.EnlazarMovidas(LArchivos);
  Assert.IsTrue(LArchivos[0].Cambios[0].Tipo = tcrQuitada, 'dos líneas de cuerpo: no basta para decir que se movió');
  Assert.IsTrue(LArchivos[1].Cambios[0].Tipo = tcrAnadida);
end;

procedure TTestsEnlazarMovidas.UnCuerpoMedioNoSeRenombra;
var
  LArchivos: TArray<TDiffArchivo>;
  LViejo, LNuevo: string;
begin
  LViejo := Cuerpo(['implementation', 'procedure Antes;', 'begin', '  Uno;', 'end;']);
  LNuevo := Cuerpo(['implementation', 'procedure Despues;', 'begin', '  Uno;', 'end;']);
  SetLength(LArchivos, 1);
  LArchivos[0].Cambios := TDiffSemantico.CompararTextos(LViejo, LNuevo);
  TDiffSemantico.EnlazarMovidas(LArchivos);
  Assert.AreEqual(2, Integer(Length(LArchivos[0].Cambios)), 'tres líneas bastan para mover, no para renombrar');
end;

{ TTestsDiffDeGit }

procedure TTestsDiffDeGit.Git(const AArgumentos: array of string);
begin
  Assert.IsTrue(TGit.Ejecutar(FCarpeta, AArgumentos).Correcto, 'git ' + AArgumentos[0]);
end;

procedure TTestsDiffDeGit.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-diff-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
end;

procedure TTestsDiffDeGit.Limpiar;
begin
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsDiffDeGit.UnaBaseNoValidaSeRechaza;
begin
  Assert.IsTrue(TDiffSemantico.EsBaseValida('HEAD'));
  Assert.IsTrue(TDiffSemantico.EsBaseValida('HEAD~2'));
  Assert.IsTrue(TDiffSemantico.EsBaseValida('origin/master'));
  Assert.IsFalse(TDiffSemantico.EsBaseValida('--output=x'), 'una opción no es una revisión');
  Assert.IsFalse(TDiffSemantico.EsBaseValida('a b'), 'sin espacios');
  Assert.IsFalse(TDiffSemantico.EsBaseValida(''));
  Assert.IsFalse(TDiffSemantico.EsBaseValida('x;y'));
end;

procedure TTestsDiffDeGit.ModificadoYNuevoSeResumenPorRutina;
var
  LArchivos: TArray<TDiffArchivo>;
  LError: string;
  LArchivo: TDiffArchivo;
  LModificado, LNuevo: Boolean;
begin
  if not TGit.Disponible then
    Assert.Pass('git no está disponible en este equipo');
  Git(['init', '-q']);
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'u.pas'), Unidad1);
  Git(['add', 'u.pas']);
  Git(['-c', 'user.name=Prueba', '-c', 'user.email=prueba@example.com', 'commit', '-q', '-m', 'inicial']);
  // Cambia A y aparece un archivo nuevo sin seguir.
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'u.pas'), StringReplace(Unidad1, '  X;', '  X;' + sLineBreak + '  Q;', []));
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'nuevo.pas'), Cuerpo(['unit N;', 'interface', 'implementation', 'procedure Nueva;',
    'begin', 'end;', 'end.']));
  LArchivos := TDiffSemantico.DeGit(FCarpeta, 'HEAD', LError);
  Assert.AreEqual('', LError);
  Assert.AreEqual(2, Integer(Length(LArchivos)));
  LModificado := False;
  LNuevo := False;
  for LArchivo in LArchivos do
  begin
    if LArchivo.Ruta = 'u.pas' then
    begin
      LModificado := True;
      Assert.AreEqual('modificado', LArchivo.Estado);
      Assert.IsTrue(Hay(LArchivo.Cambios, tcrCuerpo, 'A'), 'A cambia de cuerpo');
      Assert.AreEqual(1, Integer(Length(LArchivo.Cambios)), 'solo A');
    end
    else if LArchivo.Ruta = 'nuevo.pas' then
    begin
      LNuevo := True;
      Assert.AreEqual('nuevo', LArchivo.Estado);
      Assert.IsTrue(Hay(LArchivo.Cambios, tcrAnadida, 'Nueva'));
    end;
  end;
  Assert.IsTrue(LModificado and LNuevo, 'salen el modificado y el nuevo');
end;

procedure TTestsDiffDeGit.SinCambiosNoDevuelveNada;
var
  LError: string;
begin
  if not TGit.Disponible then
    Assert.Pass('git no está disponible en este equipo');
  Git(['init', '-q']);
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'u.pas'), Unidad1);
  Git(['add', 'u.pas']);
  Git(['-c', 'user.name=Prueba', '-c', 'user.email=prueba@example.com', 'commit', '-q', '-m', 'inicial']);
  Assert.AreEqual(0, Integer(Length(TDiffSemantico.DeGit(FCarpeta, 'HEAD', LError))));
  Assert.AreEqual('', LError);
end;

procedure TTestsDiffDeGit.LasRutasSalenConBarraInvertida;
var
  LArchivos: TArray<TDiffArchivo>;
  LError: string;
begin
  if not TGit.Disponible then
    Assert.Pass('git no está disponible en este equipo');
  Git(['init', '-q']);
  TDirectory.CreateDirectory(TPath.Combine(FCarpeta, 'sub'));
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'sub\u.pas'), Unidad1);
  Git(['add', '-A']);
  Git(['-c', 'user.name=Prueba', '-c', 'user.email=prueba@example.com', 'commit', '-q', '-m', 'inicial']);
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'sub\u.pas'), StringReplace(Unidad1, '  X;', '  X;' + sLineBreak + '  Q;', []));
  LArchivos := TDiffSemantico.DeGit(FCarpeta, 'HEAD', LError);
  Assert.AreEqual(1, Integer(Length(LArchivos)));
  Assert.AreEqual('sub\u.pas', LArchivos[0].Ruta, 'la ruta sale con barra invertida');
end;

procedure TTestsDiffDeGit.UnArchivoAnsiConAcentosSeCompara;
var
  LArchivos: TArray<TDiffArchivo>;
  LError, LTexto: string;
begin
  if not TGit.Disponible then
    Assert.Pass('git no está disponible en este equipo');
  // En ANSI en el disco y en el commit: antes, los dos lados daban un error de codificación.
  LTexto := StringReplace(Unidad1, '  X;', '  X; // año', []);
  Git(['init', '-q']);
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'u.pas'), LTexto, TEncoding.ANSI);
  Git(['add', 'u.pas']);
  Git(['-c', 'user.name=Prueba', '-c', 'user.email=prueba@example.com', 'commit', '-q', '-m', 'inicial']);
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'u.pas'), StringReplace(LTexto, '// año', '// año' + sLineBreak + '  Q;', []),
    TEncoding.ANSI);
  LArchivos := TDiffSemantico.DeGit(FCarpeta, 'HEAD', LError);
  Assert.AreEqual('', LError);
  Assert.AreEqual(1, Integer(Length(LArchivos)));
  Assert.IsTrue(Hay(LArchivos[0].Cambios, tcrCuerpo, 'A'), 'A cambia de cuerpo');
  Assert.AreEqual(1, Integer(Length(LArchivos[0].Cambios)), 'solo A');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsRutinas);
  TDUnitX.RegisterTestFixture(TTestsCompararTextos);
  TDUnitX.RegisterTestFixture(TTestsEnlazarMovidas);
  TDUnitX.RegisterTestFixture(TTestsDiffDeGit);

end.