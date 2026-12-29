// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.AuditarSesion;

// Informe de sesión (auditar_sesion) y prompts MCP: el análisis de la auditoría marca los cambios sin consulta previa
// o sin comprobación posterior, y los prompts se listan y se ponen con sus argumentos.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsAnalisisSesion = class
  public
    [Test] procedure SinLlamadasLoDice;
    [Test] procedure UnCambioSinConsultaNiComprobacionSeMarca;
    [Test] procedure ConsultaYComprobacionDespuesNoDanAvisos;
    [Test] procedure UnCambioRechazadoNoCuentaComoCambio;
    [Test] procedure SoloLaComprobacionDeLaListaCuenta;
    [Test] procedure UnCambioSinTrabajoNoSeComparaConNada;
  end;

  [TestFixture]
  TTestsPromptsMcp = class
  public
    [Test] procedure ListaTresPromptsConSusArgumentos;
    [Test] procedure PromptGetPoneLosArgumentosEnElTexto;
    [Test] procedure PromptGetSinUnArgumentoDaError;
    [Test] procedure PromptDesconocidoDaError;
    [Test] procedure LaCapacidadDePromptsSeAnuncia;
  end;

implementation

uses
  System.Generics.Collections,
  System.JSON,
  System.SysUtils,
  MiGuguel.Datos.AuditoriaMcp,
  MiGuguel.Busqueda.AuditarSesion,
  MiGuguel.Web.Mcp;

/// <summary>Un evento de auditoría con los campos que mira el análisis. La hora va sin fecha: «hh:nn:ss».</summary>
function Evento(const AHerramienta, ARiesgo, AResultado, ATrabajo, AHora: string): TEventoAuditoria;
begin
  Result := Default(TEventoAuditoria);
  Result.Fecha := '2026-11-10 ' + AHora;
  Result.Herramienta := AHerramienta;
  Result.Riesgo := ARiesgo;
  Result.Resultado := AResultado;
  Result.Trabajo := ATrabajo;
  Result.Cliente := 'claude-miguguel';
end;

procedure TTestsAnalisisSesion.SinLlamadasLoDice;
var
  LInforme: string;
begin
  LInforme := TAnalisisSesion.Analizar(nil, 'claude-miguguel', 8);
  Assert.IsTrue(Pos('No hay llamadas', LInforme) > 0, LInforme);
end;

procedure TTestsAnalisisSesion.UnCambioSinConsultaNiComprobacionSeMarca;
var
  LEventos: TArray<TEventoAuditoria>;
  LInforme: string;
begin
  LEventos := [Evento('archivar_archivos', 'medium', 'ok', 'miguguel', '10:00:00')];
  LInforme := TAnalisisSesion.Analizar(LEventos, 'claude-miguguel', 8);
  Assert.IsTrue(Pos('sin consulta previa del mismo trabajo', LInforme) > 0, LInforme);
  Assert.IsTrue(Pos('sin comprobación después', LInforme) > 0, LInforme);
  Assert.IsTrue(Pos('1 cambio(s) sin consulta previa', LInforme) > 0, LInforme);
end;

procedure TTestsAnalisisSesion.ConsultaYComprobacionDespuesNoDanAvisos;
var
  LEventos: TArray<TEventoAuditoria>;
  LInforme: string;
begin
  LEventos := [
    Evento('search_code', 'low', 'ok', 'miguguel', '10:00:00'),
    Evento('archivar_archivos', 'medium', 'ok', 'miguguel', '10:05:00'),
    Evento('puerta_de_commit', 'low', 'ok', 'miguguel', '10:10:00')];
  LInforme := TAnalisisSesion.Analizar(LEventos, 'claude-miguguel', 8);
  Assert.IsTrue(Pos('Avisos: ninguno', LInforme) > 0, LInforme);
end;

procedure TTestsAnalisisSesion.UnCambioRechazadoNoCuentaComoCambio;
var
  LEventos: TArray<TEventoAuditoria>;
  LInforme: string;
begin
  LEventos := [Evento('archivar_archivos', 'medium', 'rechazada', 'miguguel', '10:00:00')];
  LInforme := TAnalisisSesion.Analizar(LEventos, 'claude-miguguel', 8);
  Assert.IsTrue(Pos('Cambios (', LInforme) = 0, LInforme);
  Assert.IsTrue(Pos('Avisos: ninguno', LInforme) > 0, LInforme);
end;

procedure TTestsAnalisisSesion.SoloLaComprobacionDeLaListaCuenta;
begin
  Assert.IsTrue(TAnalisisSesion.EsComprobacion('puerta_de_commit'));
  Assert.IsTrue(TAnalisisSesion.EsComprobacion('comprobar_proyecto'));
  Assert.IsFalse(TAnalisisSesion.EsComprobacion('search_code'));
  Assert.IsFalse(TAnalisisSesion.EsComprobacion('auditar_sesion'));
end;

procedure TTestsAnalisisSesion.UnCambioSinTrabajoNoSeComparaConNada;
var
  LEventos: TArray<TEventoAuditoria>;
  LInforme: string;
begin
  LEventos := [Evento('tuguguel_crear', 'medium', 'ok', '', '10:00:00')];
  LInforme := TAnalisisSesion.Analizar(LEventos, 'claude-miguguel', 8);
  Assert.IsTrue(Pos('sin trabajo indicado', LInforme) > 0, LInforme);
  Assert.IsTrue(Pos('Avisos: ninguno', LInforme) > 0, LInforme);
  Assert.IsTrue(Pos('sin consulta previa', LInforme) = 0, LInforme);
end;

/// <summary>Llamada a prompts/list o prompts/get con el cuerpo JSON-RPC dado; devuelve el objeto de respuesta.</summary>
function Llamar(const ACuerpo: string): TJSONObject;
var
  LEstado: Integer;
  LTexto: string;
begin
  LTexto := TServidorMcp.Procesar(ACuerpo, LEstado);
  Assert.AreEqual(200, LEstado, LTexto);
  Result := TJSONObject.ParseJSONValue(LTexto) as TJSONObject;
  Assert.IsNotNull(Result, 'La respuesta debe ser JSON: ' + LTexto);
end;

procedure TTestsPromptsMcp.ListaTresPromptsConSusArgumentos;
var
  LRespuesta, LResultado: TJSONObject;
  LPrompts: TJSONArray;
begin
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":1,"method":"prompts/list"}');
  try
    LResultado := LRespuesta.GetValue('result') as TJSONObject;
    LPrompts := LResultado.GetValue('prompts') as TJSONArray;
    Assert.AreEqual(9, LPrompts.Count, 'Tres prompts fijos y uno por cada uno de los seis perfiles de trabajo');
    Assert.IsTrue(LPrompts.ToJSON.Contains('auditar_trabajo'));
    Assert.IsTrue(LPrompts.ToJSON.Contains('antes_de_tocar'));
    Assert.IsTrue(LPrompts.ToJSON.Contains('cerrar_sesion'));
    Assert.IsTrue(LPrompts.ToJSON.Contains('"required":true'), 'Los argumentos son obligatorios');
  finally
    LRespuesta.Free;
  end;
end;

procedure TTestsPromptsMcp.PromptGetPoneLosArgumentosEnElTexto;
var
  LRespuesta: TJSONObject;
  LTexto: string;
begin
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":2,"method":"prompts/get","params":{"name":"auditar_trabajo",' +
    '"arguments":{"root":"miguguel"}}}');
  try
    LTexto := ((((LRespuesta.GetValue('result') as TJSONObject).GetValue('messages') as TJSONArray).Items[0] as TJSONObject).
      GetValue('content') as TJSONObject).GetValue('text').Value;
    Assert.IsTrue(Pos('miguguel', LTexto) > 0, LTexto);
    Assert.IsTrue(Pos('{root}', LTexto) = 0, 'No deben quedar marcadores: ' + LTexto);
  finally
    LRespuesta.Free;
  end;
end;

procedure TTestsPromptsMcp.PromptGetSinUnArgumentoDaError;
var
  LRespuesta: TJSONObject;
begin
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":3,"method":"prompts/get","params":{"name":"antes_de_tocar",' +
    '"arguments":{"root":"miguguel"}}}');
  try
    Assert.IsNotNull(LRespuesta.GetValue('error'), 'Falta el argumento «name» y debe dar error');
  finally
    LRespuesta.Free;
  end;
end;

procedure TTestsPromptsMcp.PromptDesconocidoDaError;
var
  LRespuesta: TJSONObject;
begin
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":4,"method":"prompts/get","params":{"name":"no_existe"}}');
  try
    Assert.IsNotNull(LRespuesta.GetValue('error'));
  finally
    LRespuesta.Free;
  end;
end;

procedure TTestsPromptsMcp.LaCapacidadDePromptsSeAnuncia;
var
  LRespuesta: TJSONObject;
  LCapacidades: TJSONObject;
begin
  LRespuesta := Llamar('{"jsonrpc":"2.0","id":5,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}');
  try
    LCapacidades := ((LRespuesta.GetValue('result') as TJSONObject).GetValue('capabilities') as TJSONObject);
    Assert.IsNotNull(LCapacidades.GetValue('prompts'), 'El servidor debe anunciar prompts');
  finally
    LRespuesta.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsAnalisisSesion);
  TDUnitX.RegisterTestFixture(TTestsPromptsMcp);

end.
