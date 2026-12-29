// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.AsistenteLocal;

interface

uses
  DUnitX.TestFramework,
  MiGuguel.Semantica.Interfaces;

type
  /// <summary>Chat de pruebas: devuelve una respuesta fija y guarda lo que se le preguntó.</summary>
  TChatFalso = class(TInterfacedObject, IProveedorChat)
  strict private
    FRespuesta: string;
    FSistema: string;
    FPregunta: string;
  public
    constructor Create(const ARespuesta: string);
    function NombreModelo: string;
    function Responder(const ASistema, APregunta: string): string;
    property Sistema: string read FSistema;
    property Pregunta: string read FPregunta;
  end;

  /// <summary>
  /// Los usos acotados del modelo local: el formato que se lee de cada respuesta, lo que pasa cuando el modelo no lo cumple
  /// (resultado neutro, nunca inventado) y los prompts del catálogo.
  /// </summary>
  [TestFixture]
  TTestsAsistenteLocal = class
  public
    [Test] procedure ElMensajeDeCommitSeLimpiaYSeRecorta;
    [Test] procedure ElAsuntoSeCortaEnUnEspacioYNoSeRepitenLasVinetas;
    [Test] procedure ElCodigoQueNoEstaEnLosFragmentosSeAvisa;
    [Test] procedure ElMensajeDeCommitLlevaLosCambiosYElEstilo;
    [Test] procedure ElVeredictoSeLeeDeLaPrimeraLinea;
    [Test] procedure UnVeredictoQueNoSeEntiendeEsDudoso;
    [Test] procedure LosTerminosSoloSonIdentificadoresNuevos;
    [Test] procedure LosTerminosTienenTope;
    [Test] procedure ElOrdenEsSiempreUnaPermutacionCompleta;
    [Test] procedure ReordenarNumeraLosCandidatosYUsaLaRespuesta;
    [Test] procedure LosPromptsEstanEnElCatalogo;
  end;

implementation

uses
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Semantica.AsistenteLocal,
  MiGuguel.Semantica.Preguntas,
  MiGuguel.Semantica.Prompts;

constructor TChatFalso.Create(const ARespuesta: string);
begin
  inherited Create;
  FRespuesta := ARespuesta;
end;

function TChatFalso.NombreModelo: string;
begin
  Result := 'falso';
end;

function TChatFalso.Responder(const ASistema, APregunta: string): string;
begin
  FSistema := ASistema;
  FPregunta := APregunta;
  Result := FRespuesta;
end;

procedure TTestsAsistenteLocal.ElAsuntoSeCortaEnUnEspacioYNoSeRepitenLasVinetas;
var
  LMensaje, LAsunto, LOriginal: string;
begin
  // Lo que dio llama3.2 en la evaluación: asunto cortado a media palabra («archi…») y la misma viñeta dos veces.
  LOriginal := 'Se han actualizado la redacción de seguridad y se han modificado archivos de configuración del núcleo';
  LMensaje := TAsistenteLocal.LimpiarMensajeDeCommit(LOriginal + sLineBreak +
    sLineBreak + '- Se ha modificado Redaccion.pas.' + sLineBreak + '- Se ha modificado Redaccion.pas.' + sLineBreak +
    '- Otra cosa.');
  LAsunto := LMensaje.Split([sLineBreak])[0];
  Assert.IsTrue(Length(LAsunto) <= TAsistenteLocal.MaxPrimeraLinea, LAsunto);
  Assert.IsTrue(LAsunto.EndsWith('…'), LAsunto);
  // Lo que queda antes de «…» es el principio del original y, en el original, le sigue un espacio: palabra entera.
  Assert.IsTrue(LOriginal.StartsWith(Copy(LAsunto, 1, Length(LAsunto) - 1) + ' '), 'no corta a media palabra: ' + LAsunto);
  Assert.AreEqual(1, Integer(Length(LMensaje.Split(['Redaccion.pas'])) - 1), 'la viñeta repetida sale una vez: ' + LMensaje);
  Assert.IsTrue(LMensaje.Contains('- Otra cosa.'));
end;

procedure TTestsAsistenteLocal.ElCodigoQueNoEstaEnLosFragmentosSeAvisa;
var
  LFuentes: TArray<TResultadoSemantico>;
  LReal, LInventada: string;
  LTotal: Integer;
begin
  SetLength(LFuentes, 1);
  LFuentes[0].Texto := 'class function TRedaccion.Texto(const ATexto: string): string;' + sLineBreak + 'begin' + sLineBreak +
    '  Result := ATexto;' + sLineBreak + '  for LPatron in Patrones do' + sLineBreak + 'end;';
  // Cita el código tal cual (con otra sangría): no se avisa.
  LReal := 'Lo hace así:' + sLineBreak + '```pascal' + sLineBreak + 'class function TRedaccion.Texto(const ATexto: string): string;' +
    sLineBreak + 'begin' + sLineBreak + '    Result := ATexto;' + sLineBreak + 'for LPatron in Patrones do' + sLineBreak +
    'end;' + sLineBreak + '```';
  Assert.AreEqual(0, TPreguntador.LineasDeCodigoInventadas(LReal, LFuentes, LTotal));
  Assert.AreEqual(3, LTotal, 'begin y end; no cuentan');
  Assert.AreEqual('', TPreguntador.AvisoCodigoInventado(LReal, LFuentes));
  // Lo que inventó llama3.2: otro cuerpo para la misma rutina.
  LInventada := '```pascal' + sLineBreak + 'class function TRedaccion.Texto(const ATexto: string): string;' + sLineBreak +
    '  for i := 0 to High(Patrones[0]) do' + sLineBreak + '    if ATexto[i] = Patrones[0][i] then' + sLineBreak +
    '      Tipo := TSecretos.Tipo(Patrones[0][i]);' + sLineBreak + '```';
  Assert.AreEqual(3, TPreguntador.LineasDeCodigoInventadas(LInventada, LFuentes, LTotal));
  Assert.IsTrue(TPreguntador.AvisoCodigoInventado(LInventada, LFuentes).Contains('puede haberlas inventado'));
  // Sin bloques de código no hay nada que comprobar.
  Assert.AreEqual('', TPreguntador.AvisoCodigoInventado('Lo hace TRedaccion.Texto [1].', LFuentes));
end;

procedure TTestsAsistenteLocal.ElMensajeDeCommitSeLimpiaYSeRecorta;
var
  LLargo: string;
begin
  Assert.AreEqual('Añade /api/simbolos', TAsistenteLocal.LimpiarMensajeDeCommit('"Añade /api/simbolos"'), 'comillas');
  Assert.AreEqual('Añade /api/simbolos', TAsistenteLocal.LimpiarMensajeDeCommit('Mensaje de commit: Añade /api/simbolos'));
  Assert.AreEqual('Asunto' + sLineBreak + sLineBreak + '- uno',
    TAsistenteLocal.LimpiarMensajeDeCommit('```' + sLineBreak + 'Asunto' + sLineBreak + sLineBreak + '- uno' + sLineBreak + '```'),
    'vallas de código');
  LLargo := StringOfChar('a', 200);
  Assert.IsTrue(Length(TAsistenteLocal.LimpiarMensajeDeCommit(LLargo)) <= TAsistenteLocal.MaxPrimeraLinea,
    'el asunto se corta a 72');
  Assert.AreEqual('', TAsistenteLocal.LimpiarMensajeDeCommit('   '), 'una respuesta vacía sigue vacía');
  Assert.AreEqual(TAsistenteLocal.MaxLineasCommit, Integer(Length(TAsistenteLocal.LimpiarMensajeDeCommit(
    'Asunto' + sLineBreak + StringOfChar('x', 5) + sLineBreak + sLineBreak + '- a' + sLineBreak + '- b' + sLineBreak + '- c' + sLineBreak + '- d' + sLineBreak + '- e' + sLineBreak + '- f' + sLineBreak + '- g' + sLineBreak + '- h').Split([sLineBreak]))),
    'como mucho ' + IntToStr(TAsistenteLocal.MaxLineasCommit) + ' líneas');
end;

procedure TTestsAsistenteLocal.ElMensajeDeCommitLlevaLosCambiosYElEstilo;
var
  LChat: TChatFalso;
  LRef: IProveedorChat;
  LMensaje: string;
begin
  LChat := TChatFalso.Create('Añade el endpoint de símbolos');
  LRef := LChat;
  LMensaje := TAsistenteLocal.MensajeDeCommit(LRef, 'Api.pas (modificado); añadida Simbolos', 'Tanda 3 de herramientas');
  Assert.AreEqual('Añade el endpoint de símbolos', LMensaje);
  Assert.IsTrue(Pos('añadida Simbolos', LChat.Pregunta) > 0, 'el modelo ve los cambios');
  Assert.IsTrue(Pos('Tanda 3 de herramientas', LChat.Pregunta) > 0, 'y el estilo anterior');
  Assert.AreEqual(TCatalogoPrompts.Texto(TCatalogoPrompts.CommitMensaje), LChat.Sistema, 'con el prompt del catálogo');
end;

procedure TTestsAsistenteLocal.ElVeredictoSeLeeDeLaPrimeraLinea;
var
  LVeredicto: TVeredictoTriaje;
begin
  LVeredicto := TAsistenteLocal.LeerVeredicto('FALSO' + sLineBreak + 'Es una constante, no puede ser nil.');
  Assert.AreEqual(TAsistenteLocal.VeredictoFalso, LVeredicto.Veredicto);
  Assert.AreEqual('Es una constante, no puede ser nil.', LVeredicto.Motivo);

  Assert.AreEqual(TAsistenteLocal.VeredictoReal, TAsistenteLocal.LeerVeredicto('**REAL**' + sLineBreak + 'El except traga el error.').Veredicto,
    'con asteriscos');
  Assert.AreEqual(TAsistenteLocal.VeredictoFalso, TAsistenteLocal.LeerVeredicto('Veredicto: falso').Veredicto, 'con «Veredicto:»');
  LVeredicto := TAsistenteLocal.LeerVeredicto('REAL: el except está vacío');
  Assert.AreEqual(TAsistenteLocal.VeredictoReal, LVeredicto.Veredicto, 'veredicto y motivo en la misma línea');
  Assert.AreEqual('el except está vacío', LVeredicto.Motivo);
end;

procedure TTestsAsistenteLocal.UnVeredictoQueNoSeEntiendeEsDudoso;
begin
  Assert.AreEqual(TAsistenteLocal.VeredictoDudoso, TAsistenteLocal.LeerVeredicto('').Veredicto, 'vacío');
  Assert.AreEqual(TAsistenteLocal.VeredictoDudoso, TAsistenteLocal.LeerVeredicto('No sé qué decir sobre esto').Veredicto,
    'texto libre');
  Assert.AreEqual(TAsistenteLocal.VeredictoDudoso, TAsistenteLocal.LeerVeredicto('Realmente no lo sé').Veredicto,
    '«Realmente» no es la palabra REAL');
end;

procedure TTestsAsistenteLocal.LosTerminosSoloSonIdentificadoresNuevos;
var
  LTerminos: TArray<string>;
begin
  LTerminos := TAsistenteLocal.LeerTerminos('- ValidarNif, EsVip; "TClienteVip" 3x cliente. validar nif!', 'cliente vip');
  Assert.AreEqual(3, Integer(Length(LTerminos)), 'ValidarNif, EsVip y TClienteVip');
  Assert.AreEqual('ValidarNif', LTerminos[0]);
  Assert.AreEqual('EsVip', LTerminos[1]);
  Assert.AreEqual('TClienteVip', LTerminos[2]);
  // «cliente» ya estaba en la consulta; «3x» y «nif!» no son identificadores; «validar» es una palabra corriente.
end;

procedure TTestsAsistenteLocal.LosTerminosTienenTope;
var
  LTerminos: TArray<string>;
begin
  LTerminos := TAsistenteLocal.LeerTerminos('AaA, BbB, CcC, DdD, EeE, FfF, GgG, HhH', 'x');
  Assert.AreEqual(TAsistenteLocal.MaxTerminos, Integer(Length(LTerminos)));
  Assert.AreEqual(0, Integer(Length(TAsistenteLocal.LeerTerminos('', 'x'))), 'sin respuesta, sin términos');
end;

procedure TTestsAsistenteLocal.ElOrdenEsSiempreUnaPermutacionCompleta;
var
  LOrden: TArray<Integer>;
begin
  LOrden := TAsistenteLocal.LeerOrden('3, 1', 4);
  Assert.AreEqual(4, Integer(Length(LOrden)), 'lo que no nombra va detrás');
  Assert.AreEqual(2, LOrden[0]);
  Assert.AreEqual(0, LOrden[1]);
  Assert.AreEqual(1, LOrden[2]);
  Assert.AreEqual(3, LOrden[3]);

  LOrden := TAsistenteLocal.LeerOrden('2, 2, 9, 0, 2, texto', 3);
  Assert.AreEqual(3, Integer(Length(LOrden)), 'repetidos y fuera de rango se ignoran');
  Assert.AreEqual(1, LOrden[0]);
  Assert.AreEqual(0, LOrden[1]);
  Assert.AreEqual(2, LOrden[2]);

  LOrden := TAsistenteLocal.LeerOrden('no entiendo', 3);
  Assert.AreEqual(0, LOrden[0], 'sin números, el orden original');
  Assert.AreEqual(1, LOrden[1]);
  Assert.AreEqual(2, LOrden[2]);
  Assert.AreEqual(0, Integer(Length(TAsistenteLocal.LeerOrden('1, 2', 0))), 'sin candidatos');
end;

procedure TTestsAsistenteLocal.ReordenarNumeraLosCandidatosYUsaLaRespuesta;
var
  LChat: TChatFalso;
  LRef: IProveedorChat;
  LOrden: TArray<Integer>;
begin
  LChat := TChatFalso.Create('2, 1');
  LRef := LChat;
  LOrden := TAsistenteLocal.Reordenar(LRef, 'validar nif', ['Uno.pas', 'Dos.pas (rutina ValidarNif)']);
  Assert.AreEqual(1, LOrden[0]);
  Assert.AreEqual(0, LOrden[1]);
  Assert.IsTrue(Pos('1. Uno.pas', LChat.Pregunta) > 0, 'candidatos numerados desde 1');
  Assert.IsTrue(Pos('2. Dos.pas (rutina ValidarNif)', LChat.Pregunta) > 0);
  Assert.IsTrue(Pos('validar nif', LChat.Pregunta) > 0, 'y la consulta');
end;

procedure TTestsAsistenteLocal.LosPromptsEstanEnElCatalogo;
var
  LId: string;
begin
  for LId in [TCatalogoPrompts.CommitMensaje, TCatalogoPrompts.HallazgoTriaje, TCatalogoPrompts.CambiosResumen,
    TCatalogoPrompts.ConsultaExpandir, TCatalogoPrompts.BusquedaReordenar] do
  begin
    Assert.IsTrue(MatchStr(LId, TCatalogoPrompts.Ids), LId + ' está en el catálogo');
    Assert.IsTrue(Length(TCatalogoPrompts.Defecto(LId)) > 40, LId + ' tiene texto');
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsAsistenteLocal);

end.
