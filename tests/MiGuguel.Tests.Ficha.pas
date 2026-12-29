// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Ficha;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsFicha = class
  strict private
    FRaiz: string;
    procedure Escribir(const ARelativa, AContenido: string);
    function Ruta(const ARelativa: string): string;
    function Hay(const AComandos: array of string; const ALineas: array of string): Boolean;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure ComandosDeNodeConBun;
    [Test] procedure ComandosDeDelphiConDproj;
    [Test] procedure ComandosDeMakefileYDocker;
    [Test] procedure RequisitosDeNodeYDelphi;
    [Test] procedure RequisitosDeVariablesDeEntorno;
    [Test] procedure LicenciaMitYSinLicencia;
    [Test] procedure SaludAvisaDeEnvYDeRegenerables;
    [Test] procedure CarpetaInexistenteDaAviso;
    [Test] procedure LosAvisosSeReconocenTambienEnIngles;
  end;

implementation

uses
  System.IOUtils,
  System.Generics.Collections,
  MiGuguel.Nucleo.FichaProyecto,
  MiGuguel.Nucleo.Idioma;

procedure TTestsFicha.Preparar;
begin
  FRaiz := TPath.Combine(TPath.GetTempPath, 'miguguel-ficha-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FRaiz);
end;

procedure TTestsFicha.Limpiar;
begin
  if TDirectory.Exists(FRaiz) then
    TDirectory.Delete(FRaiz, True);
end;

function TTestsFicha.Ruta(const ARelativa: string): string;
begin
  Result := TPath.Combine(FRaiz, ARelativa);
end;

procedure TTestsFicha.Escribir(const ARelativa, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(Ruta(ARelativa)));
  TFile.WriteAllText(Ruta(ARelativa), AContenido, TEncoding.UTF8);
end;

/// <summary>True si cada línea esperada aparece en algún comando de la lista (el comando exacto).</summary>
function TTestsFicha.Hay(const AComandos: array of string; const ALineas: array of string): Boolean;
var
  LLinea: string;
  LEncontrada: Boolean;
  LComando: string;
begin
  Result := True;
  for LLinea in ALineas do
  begin
    LEncontrada := False;
    for LComando in AComandos do
      if LComando = LLinea then
        LEncontrada := True;
    if not LEncontrada then
      Exit(False);
  end;
end;

procedure TTestsFicha.ComandosDeNodeConBun;
var
  LComandos: TArray<TComandoProyecto>;
  LLineas: TArray<string>;
  I: Integer;
begin
  Escribir('web\package.json', '{"scripts":{"dev":"vite","build":"vite build","lint":"eslint ."}}');
  Escribir('web\bun.lock', '');
  LComandos := TFichaProyectos.Comandos(Ruta('web'));
  SetLength(LLineas, Length(LComandos));
  for I := 0 to Integer(High(LComandos)) do
    LLineas[I] := LComandos[I].Linea;
  Assert.IsTrue(Hay(LLineas, ['bun install', 'bun run dev', 'bun run build', 'bun run lint']),
    'con bun.lock se usa bun, no npm');
end;

procedure TTestsFicha.ComandosDeDelphiConDproj;
var
  LComandos: TArray<TComandoProyecto>;
begin
  Escribir('app\App.dproj', '<Project/>');
  LComandos := TFichaProyectos.Comandos(Ruta('app'));
  Assert.AreEqual(1, Integer(Length(LComandos)));
  Assert.AreEqual('build', LComandos[0].Tipo);
  Assert.AreEqual('msbuild "App.dproj" /t:Build /p:Config=Debug /p:Platform=Win64', LComandos[0].Linea);

  Escribir('app\build.bat', '@echo off');
  LComandos := TFichaProyectos.Comandos(Ruta('app'));
  Assert.AreEqual('build.bat', LComandos[0].Linea, 'si hay build.bat, se prefiere');
end;

procedure TTestsFicha.ComandosDeMakefileYDocker;
var
  LComandos: TArray<TComandoProyecto>;
begin
  Escribir('c\Makefile', 'all: main.o' + sLineBreak + 'clean:' + sLineBreak + 'main.o: main.c' + sLineBreak);
  Escribir('c\Dockerfile', 'FROM scratch');
  LComandos := TFichaProyectos.Comandos(Ruta('c'));
  Assert.AreEqual(4, Integer(Length(LComandos)), 'tres objetivos de make y la imagen Docker');
  Assert.AreEqual('make all', LComandos[0].Linea);
  Assert.AreEqual('docker build -t c .', LComandos[3].Linea, 'imagen con el nombre de la carpeta');
end;

procedure TTestsFicha.RequisitosDeNodeYDelphi;
var
  LRequisitos: TArray<string>;
begin
  Escribir('nodo\package.json', '{"engines":{"node":">=20"}}');
  Escribir('nodo\app.dproj', '<Project><PropertyGroup>Delphi.Personality.12</PropertyGroup></Project>');
  LRequisitos := TFichaProyectos.Requisitos(Ruta('nodo'));
  Assert.AreEqual(2, Integer(Length(LRequisitos)));
  Assert.AreEqual('Node.js >=20', LRequisitos[0]);
  Assert.AreEqual('Delphi 12', LRequisitos[1]);
end;

procedure TTestsFicha.RequisitosDeVariablesDeEntorno;
var
  LRequisitos: TArray<string>;
begin
  Escribir('env\.env.example', 'DATABASE_URL=sqlite://x' + sLineBreak + 'API_TOKEN=' + sLineBreak);
  LRequisitos := TFichaProyectos.Requisitos(Ruta('env'));
  Assert.AreEqual(1, Integer(Length(LRequisitos)));
  Assert.AreEqual('Variables de entorno: DATABASE_URL, API_TOKEN', LRequisitos[0]);
end;

procedure TTestsFicha.LicenciaMitYSinLicencia;
begin
  Escribir('mit\LICENSE', 'MIT License' + sLineBreak + 'Copyright ...');
  Assert.AreEqual('MIT', TFichaProyectos.Licencia(Ruta('mit')));
  TDirectory.CreateDirectory(Ruta('nada'));
  Assert.AreEqual('Sin licencia detectada', TFichaProyectos.Licencia(Ruta('nada')));
  Escribir('lic\README.md', 'Proyecto. Ver el archivo de licencia.');
  Assert.AreEqual('Ver README', TFichaProyectos.Licencia(Ruta('lic')));
end;

procedure TTestsFicha.SaludAvisaDeEnvYDeRegenerables;
var
  LSalud: TArray<string>;
  LTexto: string;
  LAviso, LInfo: Boolean;
begin
  Escribir('salud\.env', 'SECRETO=1');
  Escribir('salud\node_modules\dep\index.js', 'x');
  TDirectory.CreateDirectory(Ruta('salud\.git'));
  LSalud := TFichaProyectos.Salud(Ruta('salud'));
  LAviso := False;
  LInfo := False;
  for LTexto in LSalud do
  begin
    if Pos('.env', LTexto) > 0 then
      LAviso := True;
    if Pos('node_modules ocupa', LTexto) > 0 then
      LInfo := True;
  end;
  Assert.IsTrue(LAviso, 'avisa del .env');
  Assert.IsTrue(LInfo, 'mide node_modules como regenerable');
  Assert.IsTrue(Pos('.gitignore', LSalud[High(LSalud)]) > 0, 'repositorio sin .gitignore');
end;

procedure TTestsFicha.CarpetaInexistenteDaAviso;
var
  LFicha: TFichaProyecto;
begin
  LFicha := TFichaProyectos.Leer(Ruta('no-existe'));
  Assert.IsFalse(LFicha.Deteccion.Existe);
  Assert.AreEqual(0, Integer(Length(LFicha.Comandos)));
end;

procedure TTestsFicha.LosAvisosSeReconocenTambienEnIngles;
var
  LSalud: TArray<string>;
  LPar: TPair<string, string>;
  LAvisos: Integer;
begin
  // La página de la ficha pinta en rojo los avisos (EsAviso): en inglés también, aunque la línea venga traducida.
  TIdioma.FijarCarpeta(TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), '..\idioma')));
  TIdioma.FijarHilo('en');
  try
    LSalud := TFichaProyectos.Salud(Ruta('no-existe'));
    Assert.AreEqual(1, Integer(Length(LSalud)), string.Join(' | ', LSalud));
    Assert.IsFalse(LSalud[0].StartsWith('AVISO'), 'sale traducida: ' + LSalud[0]);
    Assert.IsTrue(TFichaProyectos.EsAviso(LSalud[0]), LSalud[0]);
    Assert.IsFalse(TFichaProyectos.EsAviso('Info: nada que avisar'));
    // Toda traducción de un aviso empieza por la traducción de «AVISO»: si no, ese aviso saldría como información.
    LAvisos := 0;
    for LPar in TIdioma.Pares('en') do
      if LPar.Key.StartsWith('AVISO: ') then
      begin
        Inc(LAvisos);
        Assert.IsTrue(TFichaProyectos.EsAviso(LPar.Value), LPar.Key + ' -> ' + LPar.Value);
      end;
    Assert.IsTrue(LAvisos >= 5, 'se han revisado los avisos de la ficha');
  finally
    TIdioma.FijarHilo('');
    TIdioma.FijarCarpeta('');
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsFicha);

end.
