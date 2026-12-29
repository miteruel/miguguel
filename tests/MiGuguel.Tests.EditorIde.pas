// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.EditorIde;

interface

uses
  DUnitX.TestFramework;

type
  /// <summary>Lo que la extensión de Delphi pide de una línea, una rutina o el proyecto, y lo que hace ella sola (plantillas, encargos).</summary>
  [TestFixture]
  TTestsEditorIde = class
  public
    [Test] procedure LaLineaSeBuscaPorSuTexto;
    [Test] procedure UnaLineaSinGuardarNoEstaEnElDisco;
    [Test] procedure LoCambiadoSeMarcaYLoQuitadoTambien;
    [Test] procedure SoloQuitarMarcaLaSiguiente;
    [Test] procedure ElParcheSeParteEnArchivos;
    [Test] procedure LasPruebasQueFallanConSuMensaje;
    [Test] procedure LasMarcasSoloSiElTextoEsElMismo;
    [Test] procedure LasMarcasSiguenALasLineasMovidas;
    [Test] procedure UnaRespuestaRotaNoBorraLasMarcas;
    [Test] procedure LaFichaTraeHuellaCuerpoYSeguir;
    [Test] procedure SeguirSoloVaAlIde;
    [Test] procedure EjecutarYExplicarVanPorPost;
    [Test] procedure DelPortapapelesSoloElError;
    [Test] procedure ElEncargoLlevaElSitioYElCodigo;
    [Test] procedure SoloEsDeCasaLaRedPrivada;
    [Test] procedure LaPlantillaSigueLaSangria;
    [Test] procedure LoGuardadoPierdeLaSangriaComun;
    [Test] procedure UnaPlantillaPropiaTapaALaDeFabrica;
    [Test] procedure DeFabricaNiPintaNiEjecutaNiPregunta;
    [Test] procedure LoElegidoYLoRevisadoSeRecuerda;
    [Test] procedure UnResultadoDeOtroNoSeEntrega;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.CambiosEncargo,
  MiGuguel.Busqueda.EditorIde,
  MiGuguel.Busqueda.FichaIde,
  MiGuguel.Ide.Ajustes,
  MiGuguel.Ide.Datos,
  MiGuguel.Ide.Plantillas,
  MiGuguel.Nucleo.DireccionLocal,
  MiGuguel.Nucleo.ResultadosPendientes;

const
  Parche = 'diff --git a/src/uUna.pas b/src/uUna.pas'#10'index 1..2 100644'#10'--- a/src/uUna.pas'#10'+++ b/src/uUna.pas'#10 +
    '@@ -3 +3,2 @@'#10'-vieja'#10'+nueva'#10'+otra'#10'@@ -10,2 +10,0 @@'#10'-fuera'#10'-fuera dos'#10;

procedure TTestsEditorIde.LaLineaSeBuscaPorSuTexto;
begin
  Assert.AreEqual(3, TEditorIde.LineaEnDisco(['a', 'end;', '  b;', 'end;'], 3, 'b;'));
  Assert.AreEqual(3, TEditorIde.LineaEnDisco(['a', 'end;', '  b;', 'end;'], 9, 'b;'), 'se ha movido');
  Assert.AreEqual(4, TEditorIde.LineaEnDisco(['a', 'end;', '  b;', 'end;'], 5, 'end;'), 'la más cercana');
  Assert.AreEqual(2, TEditorIde.LineaEnDisco(['a', '', 'c'], 2, '  '), 'en blanco, la misma');
end;

procedure TTestsEditorIde.UnaLineaSinGuardarNoEstaEnElDisco;
begin
  Assert.AreEqual(0, TEditorIde.LineaEnDisco(['a', 'b'], 1, 'nueva'));
  Assert.AreEqual(0, TEditorIde.LineaEnDisco(nil, 1, ''));
  Assert.AreEqual(0, TEditorIde.LineaEnDisco(['a'], -5, 'x'));
end;

procedure TTestsEditorIde.LoCambiadoSeMarcaYLoQuitadoTambien;
var
  LMarcas: TArray<TMarcaLinea>;
begin
  LMarcas := TEditorIde.MarcasDe(TCambiosEncargo.LeerParche(Parche));
  Assert.AreEqual(3, Integer(Length(LMarcas)));
  Assert.AreEqual('cambio', LMarcas[0].Tipo);
  Assert.AreEqual(3, LMarcas[0].Linea);
  Assert.AreEqual(4, LMarcas[1].Linea);
  Assert.AreEqual('quitada', LMarcas[2].Tipo);
end;

procedure TTestsEditorIde.SoloQuitarMarcaLaSiguiente;
var
  LMarcas: TArray<TMarcaLinea>;
begin
  LMarcas := TEditorIde.MarcasDe(TCambiosEncargo.LeerParche('diff --git a/u.pas b/u.pas'#10'--- a/u.pas'#10'+++ b/u.pas'#10 +
    '@@ -4,3 +4,2 @@'#10' antes'#10'-fuera'#10' despues'#10));
  Assert.AreEqual(1, Integer(Length(LMarcas)));
  Assert.AreEqual('quitada', LMarcas[0].Tipo);
  Assert.AreEqual(5, LMarcas[0].Linea);
end;

procedure TTestsEditorIde.ElParcheSeParteEnArchivos;
var
  LPartes: TArray<TParteParche>;
begin
  LPartes := TEditorIde.Partir(Parche + 'diff --git a/con espacio/b b.pas b/con espacio/b b.pas'#10'deleted file mode 100644'#10);
  Assert.AreEqual(2, Integer(Length(LPartes)));
  Assert.AreEqual('src/uUna.pas', LPartes[0].Ruta);
  Assert.AreEqual('con espacio/b b.pas', LPartes[1].Ruta);
  Assert.IsFalse(LPartes[0].Parche.Contains('deleted'));
  Assert.AreEqual(0, Integer(Length(TEditorIde.Partir(''))));
end;

procedure TTestsEditorIde.LasPruebasQueFallanConSuMensaje;
var
  LFallidas: TArray<TPruebaFallida>;
begin
  LFallidas := TEditorIde.Fallidas('Tests Found   : 3'#13#10'Failing Tests'#13#10#13#10'  uPruebas.Una.TPruebas.Suma'#13#10 +
    '  Message: Expected 4 but got 5'#13#10#13#10'Tests With Errors'#13#10#13#10'  uPruebas.TPruebas.Resta(1,2)'#13#10 +
    '  Message: Access violation'#13#10);
  Assert.AreEqual(2, Integer(Length(LFallidas)));
  Assert.AreEqual('uPruebas.Una.TPruebas.Suma', LFallidas[0].Nombre);
  Assert.AreEqual('Expected 4 but got 5', LFallidas[0].Mensaje);
  Assert.AreEqual('Access violation', LFallidas[1].Mensaje);
end;

const
  Respuesta = '{"marcas":[{"linea":5,"tipo":"cambio","texto":"Beep;"},{"linea":5,"tipo":"hallazgo","texto":"Beep;"},' +
    '{"linea":9,"tipo":"quitada","texto":"end;"},{"linea":10,"tipo":"otro","texto":"x"}]}';

procedure TTestsEditorIde.LasMarcasSoloSiElTextoEsElMismo;
var
  LMarcas: TMarcasIde;
begin
  LMarcas := TMarcasIde.Create;
  try
    Assert.IsTrue(LMarcas.Leer(Respuesta));
    Assert.AreEqual(2, LMarcas.Cuantas);
    Assert.IsTrue(LMarcas.De(5, '  Beep;', 0) = [maCambio, maHallazgo]);
    Assert.IsTrue(LMarcas.De(5, '  Beep(1);', 0) = [], 'sin guardar: ya no es esa línea');
    Assert.IsTrue(LMarcas.De(6, '  Beep;', 0) = []);
  finally
    LMarcas.Free;
  end;
end;

procedure TTestsEditorIde.LasMarcasSiguenALasLineasMovidas;
var
  LMarcas: TMarcasIde;
begin
  LMarcas := TMarcasIde.Create;
  try
    LMarcas.Leer(Respuesta);
    Assert.IsTrue(LMarcas.De(7, 'Beep;', 2) = [maCambio, maHallazgo], 'dos líneas nuevas encima');
    Assert.IsTrue(LMarcas.De(5, 'Beep;', 2) = [maCambio, maHallazgo], 'dos líneas nuevas debajo');
  finally
    LMarcas.Free;
  end;
end;

procedure TTestsEditorIde.UnaRespuestaRotaNoBorraLasMarcas;
var
  LMarcas: TMarcasIde;
begin
  LMarcas := TMarcasIde.Create;
  try
    LMarcas.Leer(Respuesta);
    Assert.IsFalse(LMarcas.Leer('<html>'));
    Assert.IsFalse(LMarcas.Leer('{"error":"no"}'));
    Assert.AreEqual(2, LMarcas.Cuantas);
  finally
    LMarcas.Free;
  end;
end;

procedure TTestsEditorIde.LaFichaTraeHuellaCuerpoYSeguir;
var
  LSalida: TArmadorFicha;
  LFicha: TFichaIde;
begin
  LSalida := TArmadorFicha.Create('t', 's', '');
  try
    LSalida.Archivo('nuevo · u.pas', 'C:\p\u.pas', 'abc');
    LSalida.Poner('1 + x', '', 'C:\p\u.pas', 1);
    LSalida.Subtitulo('otro');
    LSalida.Cuerpo('largo'#13#10'texto');
    Assert.IsTrue(TLectorIde.Ficha(LSalida.Json, LFicha));
  finally
    LSalida.Free;
  end;
  Assert.AreEqual('otro', LFicha.Subtitulo);
  Assert.AreEqual('C:\p\u.pas', LFicha.Grupos[0].Ruta);
  Assert.AreEqual('abc', LFicha.Grupos[0].Huella);
  Assert.AreEqual('largo'#13#10'texto', LFicha.Cuerpo);
  Assert.AreEqual('', LFicha.Seguir);
end;

procedure TTestsEditorIde.SeguirSoloVaAlIde;
var
  LFicha: TFichaIde;
begin
  Assert.IsTrue(TLectorIde.Ficha(TEditorIde.EnMarcha('t', 's', '/ide/explicar/estado?id=1'), LFicha));
  Assert.AreEqual('/ide/explicar/estado?id=1', LFicha.Seguir);
  TLectorIde.Ficha(TEditorIde.EnMarcha('t', 's', '/encargos/borrar'), LFicha);
  Assert.AreEqual('', LFicha.Seguir);
  TLectorIde.Ficha(TEditorIde.EnMarcha('t', 's', '//malo.example/ide/'), LFicha);
  Assert.AreEqual('', LFicha.Seguir);
end;

procedure TTestsEditorIde.EjecutarYExplicarVanPorPost;
var
  LUna: TPeticionIde;
begin
  Assert.AreEqual('', TPeticionIde.Nueva(viLlamadas, 'C:\u.pas', 'x', 3).Cuerpo);
  Assert.AreEqual('/ide/llamadas?ruta=C%3A%5Cu.pas&linea=3&texto=x%20%2B', TPeticionIde.Nueva(viLlamadas, 'C:\u.pas', 'x +', 3).Url);
  Assert.AreEqual('ruta=C%3A%5Cu.pas', TPeticionIde.Nueva(viPruebas, 'C:\u.pas').Cuerpo);
  LUna := TPeticionIde.Nueva(viExplicar, 'C:\u.pas', 'x', 3);
  Assert.AreEqual('/ide/explicar', LUna.Url);
  Assert.IsTrue(LUna.Cuerpo.Contains('linea=3'));
  LUna.Seguir := '/ide/explicar/estado?id=1';
  Assert.AreEqual(LUna.Seguir, LUna.Url);
  Assert.AreEqual('', LUna.Cuerpo, 'esperar no vuelve a lanzar');
  Assert.IsTrue(LUna.Igual(TPeticionIde.Nueva(viExplicar, 'C:\u.pas', 'x', 3)));
end;

procedure TTestsEditorIde.DelPortapapelesSoloElError;
begin
  Assert.AreEqual('[dcc64 Error] u.pas(3): E2003 Undeclared identifier: ''x''',
    TLectorIde.ErrorDe('Build'#13#10'  [dcc64 Error] u.pas(3): E2003 Undeclared identifier: ''x'''#13#10'Failed'));
  Assert.AreEqual('', TLectorIde.ErrorDe('una contraseña o lo que sea'));
end;

procedure TTestsEditorIde.ElEncargoLlevaElSitioYElCodigo;
var
  LTexto: string;
begin
  LTexto := TLectorIde.EncargoDe(' hazlo ', 'C:\p\u.pas', 3, 5, '  x;'#13#10, '');
  Assert.IsTrue(LTexto.StartsWith('hazlo'#13#10));
  Assert.IsTrue(LTexto.Contains('C:\p\u.pas:3-5'));
  Assert.IsTrue(LTexto.Contains('```pascal'#13#10'  x;'#13#10'```'));
  Assert.IsTrue(TLectorIde.EncargoDe('a', 'C:\u.pas', 3, 3, 'x', '(ojo)').Contains('C:\u.pas:3'#13#10'(ojo)'));
end;

procedure TTestsEditorIde.SoloEsDeCasaLaRedPrivada;
begin
  Assert.IsTrue(TDireccionLocal.EsDeCasa('http://127.0.0.1:11434'));
  Assert.IsTrue(TDireccionLocal.EsDeCasa('http://localhost:11434'));
  Assert.IsTrue(TDireccionLocal.EsDeCasa('http://192.168.1.20:11434/api'));
  Assert.IsTrue(TDireccionLocal.EsDeCasa('http://10.0.0.3'));
  Assert.IsTrue(TDireccionLocal.EsDeCasa('http://172.16.0.1'));
  Assert.IsTrue(TDireccionLocal.EsDeCasa('http://mi-servidor:11434'));
  Assert.IsTrue(TDireccionLocal.EsDeCasa('http://pc.local:11434'));
  Assert.IsFalse(TDireccionLocal.EsDeCasa(''), 'no se sabe a dónde va');
  Assert.IsFalse(TDireccionLocal.EsDeCasa('https://ollama.com'));
  Assert.IsFalse(TDireccionLocal.EsDeCasa('http://172.32.0.1'));
  Assert.IsFalse(TDireccionLocal.EsDeCasa('http://8.8.8.8'));
  Assert.IsFalse(TDireccionLocal.EsDeCasa('http://192.168.1.1@malo.example'));
  Assert.IsFalse(TDireccionLocal.EsDeCasa('http://10.malo.example.com'));
  Assert.IsFalse(TDireccionLocal.EsDeCasa('http://134744072'), 'es 8.8.8.8');
end;

procedure TTestsEditorIde.LaPlantillaSigueLaSangria;
begin
  Assert.AreEqual('try'#13#10'      '#13#10'    end;', TPlantillasIde.ParaInsertar('try'#10'  '#10'end;', '    '));
  Assert.AreEqual('a'#13#10#13#10'  b', TPlantillasIde.ParaInsertar('a'#13#10#13#10'b', '  x := '));
end;

procedure TTestsEditorIde.LoGuardadoPierdeLaSangriaComun;
begin
  Assert.AreEqual('if a then'#13#10'  b;', TPlantillasIde.SinSangria('    if a then'#13#10'      b;'#13#10));
  Assert.AreEqual('a'#13#10#13#10'b', TPlantillasIde.SinSangria('  a'#13#10#13#10'  b'));
end;

procedure TTestsEditorIde.UnaPlantillaPropiaTapaALaDeFabrica;
var
  LCarpeta, LNombre: string;
  LDeFabrica, LUna: TPlantillaIde;
  LTodas: TArray<TPlantillaIde>;
begin
  LCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-plantillas-' + TGUID.NewGuid.ToString.Trim(['{', '}']));
  LTodas := TPlantillasIde.Listar(LCarpeta);
  Assert.IsTrue(Length(LTodas) >= 5, 'las de fábrica, sin crear la carpeta');
  Assert.IsFalse(TDirectory.Exists(LCarpeta));
  LDeFabrica := LTodas[0];
  try
    TPlantillasIde.Guardar(LCarpeta, LDeFabrica.Nombre, 'mía con ñ');
    LNombre := '';
    for LUna in TPlantillasIde.Listar(LCarpeta) do
      if SameText(LUna.Nombre, LDeFabrica.Nombre) then
      begin
        Assert.AreEqual('', LNombre, 'sale una vez');
        LNombre := LUna.Nombre;
        Assert.IsTrue(LUna.Propia);
        Assert.AreEqual('mía con ñ', LUna.Texto);
      end;
    Assert.AreNotEqual('', LNombre);
  finally
    TDirectory.Delete(LCarpeta, True);
  end;
  Assert.IsFalse(TPlantillasIde.NombreValido('..\fuera'));
  Assert.IsFalse(TPlantillasIde.NombreValido('a/b'));
  Assert.IsFalse(TPlantillasIde.NombreValido(' '));
end;

procedure TTestsEditorIde.DeFabricaNiPintaNiEjecutaNiPregunta;
begin
  Assert.IsTrue(TAjustesIde.FuncionesDeFabrica * [fuMarcas, fuPruebas, fuExplicar] = []);
  Assert.IsTrue(fuRevision in TAjustesIde.FuncionesDeFabrica);
end;

procedure TTestsEditorIde.LoElegidoYLoRevisadoSeRecuerda;
const
  Ruta = 'C:\p [1]\a=b.pas';
var
  LAjustes: TAjustesIde;
begin
  TAjustesIde.OtraCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-ide-' + TGUID.NewGuid.ToString.Trim(['{', '}']));
  try
    LAjustes := TAjustesIde.Leer;
    Assert.IsTrue(LAjustes.Funciones = TAjustesIde.FuncionesDeFabrica);
    LAjustes.Funciones := [fuMarcas, fuEncargar];
    LAjustes.GuardarFunciones;
    LAjustes := TAjustesIde.Leer;
    Assert.IsTrue(LAjustes.Funciones = [fuMarcas, fuEncargar]);
    Assert.IsFalse(TRevisadosIde.Esta(Ruta, 'abc'));
    TRevisadosIde.Marcar(Ruta, 'abc', True);
    Assert.IsTrue(TRevisadosIde.Esta(LowerCase(Ruta), 'abc'));
    Assert.IsFalse(TRevisadosIde.Esta(Ruta, 'abd'), 'ha cambiado después');
    TRevisadosIde.Marcar(Ruta, 'abc', False);
    Assert.IsFalse(TRevisadosIde.Esta(Ruta, 'abc'));
    Assert.IsFalse(TRevisadosIde.Esta('C:\otra.pas', ''), 'sin huella no hay nada que revisar');
  finally
    if TDirectory.Exists(TAjustesIde.OtraCarpeta) then
      TDirectory.Delete(TAjustesIde.OtraCarpeta, True);
    TAjustesIde.OtraCarpeta := '';
  end;
end;

procedure TTestsEditorIde.UnResultadoDeOtroNoSeEntrega;
var
  LId, LSegundos: Integer;
  LDe, LJson: string;
begin
  LId := TResultadosPendientes.Registrar('otra');
  TResultadosPendientes.Completar(LId, '{}');
  Assert.IsTrue(TResultadosPendientes.Consultar(LId, LDe, LJson, LSegundos, 'ide_explicar') = epDesconocido);
  Assert.IsTrue(TResultadosPendientes.Consultar(LId, LDe, LJson, LSegundos) = epTerminado, 'sigue ahí para quien lo pidió');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsEditorIde);

end.
