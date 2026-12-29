// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.AsistenteConfig;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsAsistenteConfig = class
  public
    [Test] procedure TodasSusClavesExistenYLoRecomendadoVale;
    [Test] procedure SinPreguntarAOllamaNoOfreceLaIa;
    [Test] procedure ConModelosLaIaSaleRecomendada;
    [Test] procedure UnModeloDeLaNubeNoSeProponeNunca;
    [Test] procedure SiYaTieneModeloNoSeCambia;
    [Test] procedure SinModeloDeChatSoloFaltaLoQueLoUsa;
    [Test] procedure LoArriesgadoSaleComoEste;
    [Test] procedure SinSemanticaNoSeEnciendeLoQueDependeDeElla;
    [Test] procedure UnTopeYaPuestoSeRespeta;
  end;

implementation

uses
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.AsistenteConfig,
  MiGuguel.Nucleo.ClavesIni;

function DeFabrica(const AClave: string): string;
var
  LClave: TClaveIni;
begin
  Result := '';
  if TClavesIni.Buscar(AClave, LClave) then
    Result := LClave.Defecto;
end;

function Con(const AModelos: TArray<string>): TSituacionIa;
begin
  Result.Preguntado := True;
  Result.Responde := True;
  Result.ChatConOllama := True;
  Result.Modelos := AModelos;
end;

function Una(APaso: Integer; const ASituacion: TSituacionIa; const AClave: string; const AActual: TValorDeClave): TOpcionAsistente;
var
  LOpcion: TOpcionAsistente;
begin
  Result := Default(TOpcionAsistente);
  for LOpcion in TAsistenteConfig.Opciones(APaso, ASituacion, AActual) do
    if LOpcion.Clave = AClave then
      Exit(LOpcion);
  Assert.Fail('no sale ' + AClave);
end;

function DeIa(const ASituacion: TSituacionIa; const AClave: string): TOpcionAsistente;
begin
  Result := Una(TAsistenteConfig.PasoIa, ASituacion, AClave, DeFabrica);
end;

procedure TTestsAsistenteConfig.TodasSusClavesExistenYLoRecomendadoVale;
var
  LClave: TClaveIni;
  LNombre, LMotivo: string;
  LOpcion: TOpcionAsistente;
  LPaso: Integer;
begin
  for LNombre in TAsistenteConfig.Claves do
    Assert.IsTrue(TClavesIni.Buscar(LNombre, LClave), LNombre);
  for LPaso := TAsistenteConfig.PasoInicio to TAsistenteConfig.PasoRevision do
    for LOpcion in TAsistenteConfig.Opciones(LPaso, Con(['nomic-embed-text:latest', 'llama3.2:latest', 'd1:3b']), DeFabrica) do
    begin
      Assert.IsTrue(MatchText(LOpcion.Clave, TAsistenteConfig.Claves), LOpcion.Clave + ' no se podría guardar');
      Assert.IsTrue(TClavesIni.Buscar(LOpcion.Clave, LClave) and TClavesIni.Valido(LClave, LOpcion.Recomendado, LMotivo),
        LOpcion.Clave + ': ' + LMotivo);
    end;
end;

procedure TTestsAsistenteConfig.SinPreguntarAOllamaNoOfreceLaIa;
var
  LSituacion: TSituacionIa;
begin
  LSituacion := Default(TSituacionIa);
  LSituacion.ChatConOllama := True;
  Assert.AreNotEqual('', DeIa(LSituacion, 'SemanticaActiva').Impedimento);
  Assert.AreNotEqual('', DeIa(LSituacion, 'ResumenesActivos').Impedimento);
  Assert.AreEqual('', DeIa(LSituacion, 'HallazgosAlIndexar').Impedimento, 'no usa modelo');
end;

procedure TTestsAsistenteConfig.ConModelosLaIaSaleRecomendada;
var
  LClave: string;
  LOpcion: TOpcionAsistente;
begin
  for LClave in TArray<string>.Create('SemanticaActiva', 'ResumenesActivos', 'EntidadesActivas', 'DecisionActiva', 'HallazgosAlIndexar') do
  begin
    LOpcion := DeIa(Con(['nomic-embed-text:latest', 'llama3.2:latest', 'd1:3b']), LClave);
    Assert.AreEqual('1', LOpcion.Recomendado, LClave);
    Assert.AreEqual('', LOpcion.Impedimento, LClave);
  end;
end;

procedure TTestsAsistenteConfig.UnModeloDeLaNubeNoSeProponeNunca;
var
  LOpcion: TOpcionAsistente;
begin
  LOpcion := DeIa(Con(['gpt-oss:120b-cloud', 'glm-5:cloud', 'nomic-embed-text:latest']), 'OllamaModeloChat');
  Assert.AreEqual(0, Integer(Length(LOpcion.Valores)));
  Assert.AreNotEqual('', LOpcion.Impedimento);
  LOpcion := DeIa(Con(['gpt-oss:120b-cloud', 'gemma4:e4b', 'nomic-embed-text:latest']), 'OllamaModeloChat');
  Assert.AreEqual('gemma4:e4b', LOpcion.Recomendado);
end;

procedure TTestsAsistenteConfig.SiYaTieneModeloNoSeCambia;
begin
  Assert.AreEqual('nomic-embed-text', DeIa(Con(['bge-m3:latest', 'nomic-embed-text:latest', 'llama3.2:latest']), 'OllamaModelo').Recomendado,
    'cambiar el nombre obligaría a regenerar los vectores');
  Assert.AreEqual('bge-m3:latest', DeIa(Con(['bge-m3:latest', 'llama3.2:latest']), 'OllamaModelo').Recomendado);
end;

procedure TTestsAsistenteConfig.SinModeloDeChatSoloFaltaLoQueLoUsa;
var
  LSituacion: TSituacionIa;
begin
  LSituacion := Con(['nomic-embed-text:latest', 'd1:3b']);
  Assert.AreEqual('', DeIa(LSituacion, 'SemanticaActiva').Impedimento);
  Assert.AreNotEqual('', DeIa(LSituacion, 'ResumenesActivos').Impedimento, 'd1 no redacta');
  LSituacion.ChatConOllama := False;
  Assert.AreEqual('', DeIa(LSituacion, 'ResumenesActivos').Impedimento, 'el chat va por MakerAI');
end;

procedure TTestsAsistenteConfig.LoArriesgadoSaleComoEste;
var
  LOpcion: TOpcionAsistente;
begin
  for LOpcion in TAsistenteConfig.Opciones(TAsistenteConfig.PasoCuidado, Con(nil), DeFabrica) do
    Assert.AreEqual('0', LOpcion.Recomendado, LOpcion.Clave);
  Assert.AreEqual('1', Una(TAsistenteConfig.PasoCuidado, Con(nil), 'GuguLlm',
    function(const AClave: string): string begin Result := '1'; end).Recomendado, 'no apaga lo que ya usas');
end;

procedure TTestsAsistenteConfig.SinSemanticaNoSeEnciendeLoQueDependeDeElla;
begin
  Assert.IsFalse(TAsistenteConfig.TieneSentido('ResumenesActivos', '1', '0'));
  Assert.IsTrue(TAsistenteConfig.TieneSentido('ResumenesActivos', '0', '0'), 'apagarlo siempre se puede');
  Assert.IsTrue(TAsistenteConfig.TieneSentido('ResumenesActivos', '1', '1'));
  Assert.IsTrue(TAsistenteConfig.TieneSentido('HallazgosAlIndexar', '1', '0'));
end;

procedure TTestsAsistenteConfig.UnTopeYaPuestoSeRespeta;
begin
  Assert.AreEqual('25000', Una(TAsistenteConfig.PasoMcp, Con(nil), 'McpMaxCaracteres', DeFabrica).Recomendado);
  Assert.AreEqual('9000', Una(TAsistenteConfig.PasoMcp, Con(nil), 'McpMaxCaracteres',
    function(const AClave: string): string begin Result := '9000'; end).Recomendado);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsAsistenteConfig);

end.
