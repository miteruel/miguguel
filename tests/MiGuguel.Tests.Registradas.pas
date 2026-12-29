// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Registradas;

interface

uses
  DUnitX.TestFramework;

type
  /// <summary>Una clase de pruebas sin registrar, o fuera del .dpr, no se ejecuta y nadie se entera: esto lo hace fallar.</summary>
  [TestFixture]
  TTestsRegistradas = class
  strict private
    procedure Comprobar(const ACarpeta, AProyecto: string);
  public
    [Test] procedure LasDeMiGuguelSeEjecutanTodas;
    [Test] procedure LasDeTuGuguelSeEjecutanTodas;
    [Test] procedure ReconoceUnaSinRegistrar;
  end;

implementation

uses
  System.IOUtils,
  System.RegularExpressions,
  System.StrUtils,
  System.SysUtils;

/// <summary>Las clases marcadas con [TestFixture] que no pasan por RegisterTestFixture en ese mismo texto.</summary>
function SinRegistrar(const ATexto: string): TArray<string>;
var
  LClase: TMatch;
  LTexto: string;
begin
  Result := [];
  // Fuera los comentarios de línea: uno comentado no registra nada.
  LTexto := TRegEx.Replace(ATexto, '//[^\r\n]*', '');
  for LClase in TRegEx.Matches(LTexto, '\[TestFixture\b[^\]]*\]\s*(?:\[[^\]]*\]\s*)*(\w+)\s*=\s*class', [roIgnoreCase]) do
    if not TRegEx.IsMatch(LTexto, 'RegisterTestFixture\s*\(\s*' + LClase.Groups[1].Value + '\b', [roIgnoreCase]) then
      Result := Result + [LClase.Groups[1].Value];
end;

procedure TTestsRegistradas.Comprobar(const ACarpeta, AProyecto: string);
var
  LArchivo, LClase, LProyecto, LFaltan: string;
begin
  LProyecto := TFile.ReadAllText(TPath.Combine(ACarpeta, AProyecto), TEncoding.UTF8);
  LFaltan := '';
  for LArchivo in TDirectory.GetFiles(ACarpeta, '*.pas') do
  begin
    if not ContainsText(LProyecto, TPath.GetFileName(LArchivo)) then
      LFaltan := LFaltan + sLineBreak + TPath.GetFileName(LArchivo) + ' no está en ' + AProyecto;
    for LClase in SinRegistrar(TFile.ReadAllText(LArchivo, TEncoding.UTF8)) do
      LFaltan := LFaltan + sLineBreak + LClase + ' (' + TPath.GetFileName(LArchivo) + ') no se registra';
  end;
  Assert.AreEqual('', LFaltan, 'Hay pruebas que no se ejecutan');
end;

procedure TTestsRegistradas.LasDeMiGuguelSeEjecutanTodas;
begin
  Comprobar(ExtractFilePath(ParamStr(0)), 'MiGuguel.Tests.dpr');
end;

procedure TTestsRegistradas.LasDeTuGuguelSeEjecutanTodas;
begin
  Comprobar(TPath.Combine(ExtractFilePath(ParamStr(0)), 'tuguguel'), 'MiGuguel.TuGuguel.Tests.dpr');
end;

procedure TTestsRegistradas.ReconoceUnaSinRegistrar;
const
  Clase = 'type'#13#10'  [TestFixture]'#13#10'  TUna = class'#13#10;
begin
  Assert.AreEqual(1, Integer(Length(SinRegistrar(Clase))));
  Assert.AreEqual(1, Integer(Length(SinRegistrar(Clase + '// TDUnitX.RegisterTestFixture(TUna);'))));
  Assert.AreEqual(1, Integer(Length(SinRegistrar(Clase + 'TDUnitX.RegisterTestFixture(TUnaMas);'))));
  Assert.AreEqual(0, Integer(Length(SinRegistrar(Clase + 'TDUnitX.RegisterTestFixture(TUna);'))));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsRegistradas);

end.
