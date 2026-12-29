// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Consola;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsConsola = class
  public
    [Test]
    procedure CadaOrdenVaASuHerramienta;
    [Test]
    procedure TodasLasHerramientasSoloLeen;
    [Test]
    procedure ElTextoSeUneYUnGuionSueltoEsTexto;
    [Test]
    procedure DosGuionesDejanPasarTextoQuePareceOpcion;
    [Test]
    procedure LoMalEscritoSeDice;
    [Test]
    procedure SinNadaOConAyudaEnsenaLaAyuda;
    [Test]
    procedure ElTrabajoEsElDeLaRaizMasLargaYVisible;
    [Test]
    procedure UnaCarpetaDeNombreParecidoNoCuenta;
    [Test]
    procedure LaPeticionEscapaYSoloLlevaLoQueHay;
    [Test]
    procedure LaRespuestaDaTextoYCodigo;
  end;

implementation

uses
  System.JSON,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Consola.Ordenes,
  MiGuguel.Nucleo.Herramientas;

const
  Trabajos = '{"trabajos":[' +
    '{"nombre":"todo","ruta_raiz":"C:\\codigo","visible":true},' +
    '{"nombre":"web","ruta_raiz":"C:\\codigo\\Web","visible":true},' +
    '{"nombre":"oculto","ruta_raiz":"C:\\codigo\\web\\src","visible":false}]}';

procedure TTestsConsola.CadaOrdenVaASuHerramienta;
var
  LOrden: TOrdenConsola;
begin
  LOrden := TConsola.Interpretar(['Usos', 'TCliente', '--limite', '5', '--trabajo', 'web', '--url', 'http://127.0.0.1:9/']);
  Assert.AreEqual('', LOrden.Error);
  Assert.AreEqual('find_usages', LOrden.Herramienta);
  Assert.AreEqual('name', LOrden.Argumento);
  Assert.AreEqual('TCliente', LOrden.Texto);
  Assert.AreEqual(5, LOrden.Limite);
  Assert.AreEqual('web', LOrden.Trabajo);
  Assert.AreEqual('http://127.0.0.1:9', LOrden.Url);
  Assert.AreEqual('search_code', TConsola.Interpretar(['buscar', 'x']).Herramienta);
  Assert.AreEqual('unit_dependencies', TConsola.Interpretar(['dependencias', 'x']).Herramienta);
  Assert.AreEqual('leer_rutina', TConsola.Interpretar(['rutina', 'x']).Herramienta);
  Assert.IsTrue(TConsola.Interpretar(['trabajos']).Accion = acTrabajos);
end;

procedure TTestsConsola.TodasLasHerramientasSoloLeen;
var
  LNombre: string;
  LOrden: TOrdenConsola;
  LFicha: TFichaHerramienta;
begin
  // Si una deja de ser de solo lectura, el servidor la rechazaría por /mcp?herramientas=lectura.
  for LNombre in ['buscar', 'usos', 'dependencias', 'rutina', 'unidad'] do
  begin
    LOrden := TConsola.Interpretar([LNombre, 'x']);
    Assert.IsTrue(TCatalogoHerramientas.Buscar(LOrden.Herramienta, LFicha), LNombre);
    if LNombre = 'usos' then
    begin
      // Puede lanzar pastree, así que no cabe en la vía de solo lectura: se le fija el motor del índice.
      Assert.IsFalse(rhEscribe in LFicha.Rasgos);
      Assert.Contains(TConsola.Peticion(LOrden, ''), '"motor":"nativo"');
      Assert.AreEqual('/mcp', TConsola.Ruta(LOrden));
    end
    else
    begin
      Assert.IsTrue(TCatalogoHerramientas.SoloLee(LFicha), LNombre);
      Assert.AreEqual('/mcp?herramientas=lectura', TConsola.Ruta(LOrden));
    end;
  end;
end;

procedure TTestsConsola.ElTextoSeUneYUnGuionSueltoEsTexto;
begin
  Assert.AreEqual('guardar -borrar ext:pas', TConsola.Interpretar(['buscar', 'guardar', '-borrar', '--todos', 'ext:pas']).Texto);
end;

procedure TTestsConsola.DosGuionesDejanPasarTextoQuePareceOpcion;
var
  LOrden: TOrdenConsola;
begin
  LOrden := TConsola.Interpretar(['buscar', '--', '--trabajo']);
  Assert.AreEqual('', LOrden.Error);
  Assert.AreEqual('--trabajo', LOrden.Texto);
  Assert.AreEqual('', LOrden.Trabajo);
end;

procedure TTestsConsola.LoMalEscritoSeDice;

  procedure Mal(const AArgumentos: TArray<string>; const ATrozo: string);
  begin
    Assert.Contains(TConsola.Interpretar(AArgumentos).Error, ATrozo, string.Join(' ', AArgumentos));
  end;

begin
  Mal(['borrar', 'x'], 'No conozco');
  Mal(['buscar'], 'Falta qué mirar');
  Mal(['buscar', 'x', '--limite'], 'Falta el valor de --limite');
  Mal(['buscar', 'x', '--limite', '21'], 'de 1 a 20');
  Mal(['buscar', 'x', '--limite', 'dos'], 'de 1 a 20');
  Mal(['rutina', 'x', '--limite', '3'], 'no admite la opción --limite');
  Mal(['buscar', 'x', '--otra'], 'no admite la opción --otra');
  Mal(['buscar', 'x', '--todos', '--trabajo', 'web'], 'no van juntas');
  Mal(['rutina', 'x', '--todos'], 'necesita un trabajo');
  Mal(['trabajos', 'x'], 'no lleva texto');
end;

procedure TTestsConsola.SinNadaOConAyudaEnsenaLaAyuda;
begin
  Assert.IsTrue(TConsola.Interpretar([]).Accion = acAyuda);
  Assert.IsTrue(TConsola.Interpretar(['--help']).Accion = acAyuda);
  Assert.Contains(TConsola.Ayuda, 'mg usos');
end;

procedure TTestsConsola.ElTrabajoEsElDeLaRaizMasLargaYVisible;
begin
  Assert.AreEqual('web', TConsola.TrabajoDeCarpeta(Trabajos, 'c:\CODIGO\web\src'));
  Assert.AreEqual('web', TConsola.TrabajoDeCarpeta(Trabajos, 'C:\codigo\web'));
  Assert.AreEqual('todo', TConsola.TrabajoDeCarpeta(Trabajos, 'C:\codigo\datos'));
  Assert.AreEqual('', TConsola.TrabajoDeCarpeta(Trabajos, 'D:\'));
  Assert.AreEqual('', TConsola.TrabajoDeCarpeta('', 'C:\codigo'));
  Assert.AreEqual('', TConsola.TrabajoDeCarpeta('[1]', 'C:\codigo'));
  Assert.AreEqual('todo'#9'C:\codigo'#13#10'web'#9'C:\codigo\Web', TConsola.ListaTrabajos(Trabajos));
end;

procedure TTestsConsola.UnaCarpetaDeNombreParecidoNoCuenta;
begin
  Assert.AreEqual('', TConsola.TrabajoDeCarpeta(Trabajos, 'C:\codigo2'));
  Assert.AreEqual('todo', TConsola.TrabajoDeCarpeta(Trabajos, 'C:\codigo\webservicios'));
end;

procedure TTestsConsola.LaPeticionEscapaYSoloLlevaLoQueHay;
var
  LJson: TJSONValue;
  LTexto: string;
begin
  LTexto := TConsola.Peticion(TConsola.Interpretar(['buscar', '"a\b" ñ', '--limite', '3']), 'web');
  LJson := TJSONObject.ParseJSONValue(LTexto);
  try
    Assert.AreEqual('"a\b" ñ', LJson.GetValue<string>('params.arguments.query'));
    Assert.AreEqual('web', LJson.GetValue<string>('params.arguments.root'));
    Assert.AreEqual(3, LJson.GetValue<Integer>('params.arguments.limit'));
  finally
    LJson.Free;
  end;
  LTexto := TConsola.Peticion(TConsola.Interpretar(['usos', 'x']), '');
  Assert.IsFalse(ContainsStr(LTexto, 'root') or ContainsStr(LTexto, 'limit'), LTexto);
end;

procedure TTestsConsola.LaRespuestaDaTextoYCodigo;
var
  LTexto: string;
begin
  Assert.AreEqual(SalidaBien, TConsola.Respuesta('{"result":{"content":[{"type":"text","text":"uno"}]}}', LTexto));
  Assert.AreEqual('uno', LTexto);
  Assert.AreEqual(SalidaError, TConsola.Respuesta('{"result":{"content":[{"text":"no está"}],"isError":true}}', LTexto));
  Assert.AreEqual('no está', LTexto);
  Assert.AreEqual(SalidaError, TConsola.Respuesta('{"error":{"code":-1,"message":"mal"}}', LTexto));
  Assert.AreEqual('mal', LTexto);
  Assert.AreEqual(SalidaError, TConsola.Respuesta('<html>', LTexto));
  Assert.AreNotEqual('', LTexto);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsConsola);

end.
