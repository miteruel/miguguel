// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.ExtensionIde;

interface

uses
  DUnitX.TestFramework;

type
  /// <summary>
  /// La extensión de Delphi: la cola de «abre esto aquí», la ficha que manda el servidor y cómo la lee la extensión (las unidades
  /// de ide\ que no dependen del IDE).
  /// </summary>
  [TestFixture]
  TTestsExtensionIde = class
  public
    [Setup] procedure Preparar;
    [Test] procedure SinIdeNoSeEspera;
    [Test] procedure ElIdeRecogeElPedido;
    [Test] procedure LoQueNadieRecogeSeRetira;
    [Test] procedure SoloUnidadesEIncludes;
    [Test] procedure LaFichaVaYVuelve;
    [Test] procedure LosTopesNoMienten;
    [Test] procedure UnaRespuestaRotaNoVale;
    [Test] procedure UnPedidoRaroNoSeAbre;
    [Test] procedure SoloPaginasDeMiGuguel;
    [Test] procedure SoloDireccionesDeEsteOrdenador;
    [Test] procedure SinServidorElClienteLoDiceYSeCierra;
    [Test] procedure ElNombreBajoElCursor;
    [Test] procedure LoSeleccionadoSeBuscaTalCual;
    [Test] procedure CadaVistaPideLoSuyo;
    [Test] procedure ElToqueSeLee;
    [Test] procedure AvisaDeLaEdicionQueVioElHook;
    [Test] procedure AvisaDelEncargoSiCambioConUnComando;
    [Test] procedure UnCommitSoloNoEsUnCambio;
    [Test] procedure ElHallazgoLlevaSuId;
  end;

implementation

uses
  System.Classes,
  System.SysUtils,
  Winapi.Windows,
  MiGuguel.Busqueda.FichaIde,
  MiGuguel.Busqueda.Lectura,
  MiGuguel.Busqueda.Llegada,
  MiGuguel.Busqueda.VistasIde,
  MiGuguel.Datos.Bitacora,
  MiGuguel.Datos.Encargos,
  MiGuguel.Datos.Hallazgos,
  MiGuguel.Ide.Cliente,
  MiGuguel.Ide.Datos,
  MiGuguel.Nucleo.ColaIde;

const
  Unidad = 'C:\proyecto\uUna.pas';

procedure TTestsExtensionIde.Preparar;
begin
  TColaIde.Olvidar;
end;

procedure TTestsExtensionIde.SinIdeNoSeEspera;
var
  LInicio: UInt64;
begin
  LInicio := GetTickCount64;
  Assert.IsFalse(TColaIde.Abrir(Unidad, 7, 5000));
  Assert.IsTrue(GetTickCount64 - LInicio < 1000, 'no debe esperar a un IDE que no está');
end;

procedure TTestsExtensionIde.ElIdeRecogeElPedido;
var
  LHilo: TThread;
  LRuta, LRecogida: string;
  LLinea, LRecogidaLinea: Integer;
begin
  // La señal de vida, con la cola vacía.
  Assert.IsFalse(TColaIde.Recoger(LRuta, LLinea));
  Assert.IsTrue(TColaIde.Presente);
  LRecogidaLinea := 0;
  LHilo := TThread.CreateAnonymousThread(
    procedure
    var
      I: Integer;
    begin
      for I := 1 to 200 do
      begin
        if TColaIde.Recoger(LRecogida, LRecogidaLinea) then
          Exit;
        Sleep(10);
      end;
    end);
  LHilo.FreeOnTerminate := False;
  try
    LHilo.Start;
    Assert.IsTrue(TColaIde.Abrir(Unidad, 42, 3000));
    LHilo.WaitFor;
  finally
    LHilo.Free;
  end;
  Assert.AreEqual(Unidad, LRecogida);
  Assert.AreEqual(42, LRecogidaLinea);
end;

procedure TTestsExtensionIde.LoQueNadieRecogeSeRetira;
var
  LRuta: string;
  LLinea: Integer;
begin
  TColaIde.Recoger(LRuta, LLinea);
  Assert.IsFalse(TColaIde.Abrir(Unidad, 7, 50));
  Assert.IsFalse(TColaIde.Recoger(LRuta, LLinea), 'ya se abrió de la otra forma: no debe abrirse dos veces');
end;

procedure TTestsExtensionIde.SoloUnidadesEIncludes;
begin
  Assert.IsTrue(TColaIde.Vale(Unidad));
  Assert.IsTrue(TColaIde.Vale('C:\p\uno.INC'));
  Assert.IsFalse(TColaIde.Vale('C:\p\p.dpr'), 'cambiaría el proyecto abierto');
  Assert.IsFalse(TColaIde.Vale('C:\p\p.dfm'));
end;

procedure TTestsExtensionIde.LaFichaVaYVuelve;
var
  LUnidad: TFichaUnidad;
  LHistoria: THistoriaArchivo;
  LHallazgo: THallazgoRegistro;
  LToque: TToqueArchivo;
  LFicha: TFichaIde;
begin
  LUnidad := Default(TFichaUnidad);
  LUnidad.Ruta := Unidad;
  LUnidad.UsadaPor := ['C:\proyecto\uOtra.pas'];
  LHistoria := Default(THistoriaArchivo);
  LToque := Default(TToqueArchivo);
  LToque.Encargo.Id := 5;
  LToque.Encargo.Fin := '2026-12-28 10:20:30';
  LToque.Encargo.Peticion := 'arregla «esto»' + #13#10 + 'y "aquello"';
  LHistoria.Encargos := [LToque];
  LHallazgo := Default(THallazgoRegistro);
  LHallazgo.Linea := 12;
  LHallazgo.Severidad := 'grave';
  LHallazgo.Texto := 'fuga';
  Assert.IsTrue(TLectorIde.Ficha(TFichasIde.Componer(9, 'alfa', LUnidad, LHistoria, [LHallazgo]), LFicha));
  Assert.AreEqual('uUna.pas', LFicha.Titulo);
  Assert.AreEqual('alfa', LFicha.Subtitulo);
  Assert.AreEqual('/archivo/ver?id=9', LFicha.Url);
  Assert.AreEqual(3, Integer(Length(LFicha.Grupos)), 'los grupos vacíos no salen');
  Assert.AreEqual('2026-12-28 10:20 · arregla «esto»  y "aquello"', LFicha.Grupos[0].Elementos[0].Texto);
  Assert.AreEqual('/encargo?id=5', LFicha.Grupos[0].Elementos[0].Url);
  Assert.AreEqual(Unidad, LFicha.Grupos[1].Elementos[0].Ruta);
  Assert.AreEqual(12, LFicha.Grupos[1].Elementos[0].Linea);
  Assert.AreEqual('uOtra.pas', LFicha.Grupos[2].Elementos[0].Texto);
end;

procedure TTestsExtensionIde.LosTopesNoMienten;
var
  LUnidad: TFichaUnidad;
  LFicha: TFichaIde;
  I: Integer;
begin
  LUnidad := Default(TFichaUnidad);
  LUnidad.Ruta := Unidad;
  for I := 1 to 60 do
    LUnidad.UsadaPor := LUnidad.UsadaPor + ['C:\p\u' + IntToStr(I) + '.pas'];
  Assert.IsTrue(TLectorIde.Ficha(TFichasIde.Componer(9, 'alfa', LUnidad, Default(THistoriaArchivo), nil), LFicha));
  Assert.EndsWith('(60+)', LFicha.Grupos[0].Titulo);
  Assert.AreEqual(TFichasIde.MaxUnidades, Integer(Length(LFicha.Grupos[0].Elementos)));
end;

procedure TTestsExtensionIde.UnaRespuestaRotaNoVale;
var
  LFicha: TFichaIde;
  LTexto: string;
begin
  for LTexto in ['', 'hola', '[]', '{}', '{"titulo":"x"}', '{"titulo":"x","grupos":3}'] do
    Assert.IsFalse(TLectorIde.Ficha(LTexto, LFicha), LTexto);
  Assert.IsTrue(TLectorIde.Ficha('{"titulo":"x","grupos":[7,{"elementos":[1]}]}', LFicha));
  Assert.AreEqual('apagado', TLectorIde.Error('{"error":"apagado"}'));
  Assert.AreEqual('', TLectorIde.Error('<html>'));
end;

procedure TTestsExtensionIde.UnPedidoRaroNoSeAbre;
var
  LRuta: string;
  LLinea: Integer;
begin
  Assert.IsTrue(TLectorIde.Pedido('{"abrir":{"ruta":"C:\\p\\u.pas","linea":7}}', LRuta, LLinea));
  Assert.AreEqual(7, LLinea);
  Assert.IsFalse(TLectorIde.Pedido('{"abrir":null}', LRuta, LLinea));
  Assert.IsFalse(TLectorIde.Pedido('{"abrir":{"ruta":"C:\\p\\p.dpr","linea":1}}', LRuta, LLinea));
  Assert.IsFalse(TLectorIde.Pedido('{"abrir":{"ruta":"u.pas","linea":1}}', LRuta, LLinea));
  Assert.IsFalse(TLectorIde.Pedido('no es json', LRuta, LLinea));
end;

procedure TTestsExtensionIde.SoloPaginasDeMiGuguel;
begin
  Assert.IsTrue(TLectorIde.UrlValida('/encargo?id=3'));
  Assert.IsTrue(TLectorIde.UrlValida(TLectorIde.UrlDeVer('C:\Mis cosas\año & mes\uUna.pas')), TLectorIde.UrlDeVer('C:\Mis cosas\año & mes\uUna.pas'));
  Assert.IsFalse(TLectorIde.UrlDeVer('C:\a & b\u.pas').Contains(' & '));
  Assert.IsFalse(TLectorIde.UrlValida(''));
  Assert.IsFalse(TLectorIde.UrlValida('//malo.example/'));
  Assert.IsFalse(TLectorIde.UrlValida('@malo.example/'));
  Assert.IsFalse(TLectorIde.UrlValida('/x" calc'));
end;

procedure TTestsExtensionIde.SoloDireccionesDeEsteOrdenador;
var
  LLimpia: string;
begin
  Assert.IsTrue(TLectorIde.DireccionValida(' http://LOCALHOST:8081/lo-que-sea ', LLimpia));
  Assert.AreEqual('http://localhost:8081', LLimpia);
  Assert.IsFalse(TLectorIde.DireccionValida('http://192.168.1.5:8080', LLimpia));
  Assert.IsFalse(TLectorIde.DireccionValida('http://127.0.0.1@malo.example/', LLimpia));
  Assert.IsFalse(TLectorIde.DireccionValida('https://127.0.0.1', LLimpia));
  Assert.IsFalse(TLectorIde.DireccionValida('', LLimpia));
end;

procedure TTestsExtensionIde.SinServidorElClienteLoDiceYSeCierra;
var
  LCliente: TClienteIde;
  LResultado: TResultadoFicha;
  LHay: Boolean;
  I: Integer;
begin
  // El puerto 1 no lo atiende nadie.
  LCliente := TClienteIde.Create('http://127.0.0.1:1', '', 'es');
  try
    LCliente.PedirFicha(TPeticionIde.Nueva(viUnidad, Unidad));
    I := 0;
    repeat
      Sleep(100);
      LHay := LCliente.TomarFicha(LResultado);
      Inc(I);
    until LHay or (I = 100);
    Assert.IsTrue(LHay, 'tiene que contestar aunque no haya servidor');
    Assert.IsTrue(LResultado.Estado = esSinServidor);
    Assert.AreEqual(Unidad, LResultado.Peticion.Ruta);
  finally
    LCliente.Free;
  end;
end;

procedure TTestsExtensionIde.ElNombreBajoElCursor;

  function En(const ALinea: string; ACaracteres: Integer): string;
  begin
    Result := TLectorIde.NombreEn(TEncoding.UTF8.GetBytes(ALinea), TEncoding.UTF8.GetByteCount(Copy(ALinea, 1, ACaracteres)));
  end;

begin
  Assert.AreEqual('Leer', En('  LBuzon.Leer(Año);', 9));
  Assert.AreEqual('Leer', En('  LBuzon.Leer(Año);', 13), 'justo detrás');
  Assert.AreEqual('LBuzon', En('  LBuzon.Leer(Año);', 8), 'entre el nombre y el punto');
  Assert.AreEqual('Año', En('  LBuzon.Leer(Año);', 16), 'con un acento delante del cursor');
  Assert.AreEqual('', En('  LBuzon.Leer(Año);', 0));
  Assert.AreEqual('', En('X := 123;', 7), 'un número no es un nombre');
  Assert.AreEqual('', TLectorIde.NombreEn(TEncoding.UTF8.GetBytes('corta'), 5000), 'el cursor más allá del final');
  Assert.AreEqual('', En('', 0));
end;

procedure TTestsExtensionIde.LoSeleccionadoSeBuscaTalCual;
begin
  Assert.AreEqual('Leer', TLectorIde.ConsultaDe(' Leer '));
  Assert.AreEqual('"if x then"', TLectorIde.ConsultaDe(#13#10'  if x then'#13#10'    y;'));
  Assert.AreEqual('"dice  hola"', TLectorIde.ConsultaDe('dice "hola"'));
  Assert.AreEqual('', TLectorIde.ConsultaDe(#13#10'  '));
end;

procedure TTestsExtensionIde.CadaVistaPideLoSuyo;
begin
  Assert.AreEqual('/ide/usos?nombre=TUno.Dos&ruta=C%3A%5Ca%20%26%20b%5Cu.pas',
    TPeticionIde.Nueva(viUsos, 'C:\a & b\u.pas', 'TUno.Dos').Url);
  Assert.AreEqual('/ide/buscar?q=a%2Bb%20%C3%B1', TPeticionIde.Nueva(viBuscar, '', 'a+b ñ').Url);
  Assert.AreEqual('/ide/hoy', TPeticionIde.Nueva(viHoy, '').Url);
  Assert.IsTrue(TPeticionIde.Nueva(viUnidad, 'C:\U.pas').Igual(TPeticionIde.Nueva(viUnidad, 'c:\u.PAS')));
  Assert.IsFalse(TPeticionIde.Nueva(viUnidad, 'C:\U.pas').Igual(TPeticionIde.Nueva(viCambios, 'C:\U.pas')));
end;

procedure TTestsExtensionIde.ElToqueSeLee;
var
  LToque: TToqueIde;
begin
  Assert.IsTrue(TLectorIde.Toque('{"toque":{"clave":"a1","texto":"t","url":"/bitacora"}}', LToque));
  Assert.AreEqual('a1', LToque.Clave);
  Assert.IsTrue(TLectorIde.Toque('{"toque":null}', LToque));
  Assert.AreEqual('', LToque.Clave);
  Assert.IsFalse(TLectorIde.Toque('{"error":"x"}', LToque));
end;

function Edicion(const AFecha: string): TAccionAgente;
begin
  Result := Default(TAccionAgente);
  Result.Id := 7;
  Result.Cliente := 'codex (hook)';
  Result.Fecha := AFecha;
end;

function Toque(const AInicio, AFin, ACambio: string): TToqueArchivo;
begin
  Result := Default(TToqueArchivo);
  Result.Encargo.Id := 5;
  Result.Encargo.Cliente := 'claude-code';
  Result.Encargo.Inicio := AInicio;
  Result.Encargo.Fin := AFin;
  Result.Encargo.Peticion := 'arregla la fuga';
  Result.Cambio := ACambio;
end;

procedure TTestsExtensionIde.AvisaDeLaEdicionQueVioElHook;
var
  LClave, LTexto, LUrl: string;
  LEncargo: TEncargo;
begin
  LEncargo := Toque('', '', '').Encargo;
  Assert.IsTrue(TVistasIde.Redactar(True, Edicion('2026-12-28 10:30:00'), LEncargo,
    [Toque('2026-12-28 10:00:00', '2026-12-28 11:00:00', 'modificado')], '2026-12-28 00:00:00', LClave, LTexto, LUrl));
  Assert.AreEqual('a7', LClave, 'ya avisada: al acabar su encargo no se avisa otra vez');
  Assert.Contains(LTexto, 'codex');
  Assert.IsFalse(LTexto.Contains('hook'));
  Assert.Contains(LTexto, '10:30');
  Assert.Contains(LTexto, 'arregla la fuga');
  Assert.AreEqual('/encargo?id=5', LUrl);
  Assert.IsTrue(TVistasIde.Redactar(True, Edicion('2026-12-28 10:30:00'), Default(TEncargo), nil, '2026-12-28 00:00:00', LClave,
    LTexto, LUrl));
  Assert.AreEqual('/bitacora', LUrl, 'sin saber el encargo');
end;

procedure TTestsExtensionIde.AvisaDelEncargoSiCambioConUnComando;
var
  LClave, LTexto, LUrl: string;
begin
  Assert.IsTrue(TVistasIde.Redactar(True, Edicion('2026-12-28 09:00:00'), Default(TEncargo),
    [Toque('2026-12-28 10:00:00', '2026-12-28 11:00:00', 'modificado')], '2026-12-28 00:00:00', LClave, LTexto, LUrl));
  Assert.AreEqual('e5-2026-12-28 11:00:00', LClave);
  Assert.Contains(LTexto, '11:00');
  Assert.IsFalse(TVistasIde.Redactar(False, Default(TAccionAgente), Default(TEncargo),
    [Toque('2026-12-27 10:00:00', '2026-12-27 11:00:00', 'modificado')], '2026-12-28 00:00:00', LClave, LTexto, LUrl), 'es viejo');
end;

procedure TTestsExtensionIde.UnCommitSoloNoEsUnCambio;
var
  LClave, LTexto, LUrl: string;
begin
  Assert.IsFalse(TVistasIde.Redactar(False, Default(TAccionAgente), Default(TEncargo),
    [Toque('2026-12-28 10:00:00', '2026-12-28 11:00:00', 'confirmado')], '2026-12-28 00:00:00', LClave, LTexto, LUrl));
end;

procedure TTestsExtensionIde.ElHallazgoLlevaSuId;
var
  LUnidad: TFichaUnidad;
  LHallazgo: THallazgoRegistro;
  LFicha: TFichaIde;
begin
  LUnidad := Default(TFichaUnidad);
  LUnidad.Ruta := Unidad;
  LHallazgo := Default(THallazgoRegistro);
  LHallazgo.Id := 33;
  LHallazgo.Linea := 1;
  Assert.IsTrue(TLectorIde.Ficha(TFichasIde.Componer(9, 'alfa', LUnidad, Default(THistoriaArchivo), [LHallazgo]), LFicha));
  Assert.AreEqual(33, LFicha.Grupos[0].Elementos[0].Hallazgo);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsExtensionIde);

end.
