// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.EstadoDeCambios;

// estado_de_cambios: si el MiGuguel en marcha está al día con el disco. La lógica solo lee archivos: se prueba con
// carpetas temporales, sin servidor ni base de datos.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsEstadoDeCambios = class
  strict private
    FCarpeta: string;
    procedure Escribir(const ARuta, ATexto: string);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure LeerIniLeeLaSeccionGeneralYSaltaLosComentarios;
    [Test] procedure LeerIniDeUnArchivoQueNoExisteEsVacio;
    [Test] procedure LasDiferenciasDistinguenCambiadaAnadidaYQuitada;
    [Test] procedure LasDiferenciasNoDistinguenMayusculasPeroDevuelvenElNombreOriginal;
    [Test] procedure UnaLineaDelRegistroDeGitDaHashFechaYMensajeSinNombreNiCorreo;
    [Test] procedure UnaLineaQueNoEsDelRegistroNoSeInterpreta;
    [Test] procedure LaUltimaEntradaGitEsLaUltimaLineaDelRegistro;
    [Test] procedure ElCorteDelRegistroEnMitadDeUnCaracterNoLoRompe;
    [Test] procedure SinRepositorioNoHayEntradaGit;
    [Test] procedure LosFuentesMasNuevosVanDelMasNuevoAlMasViejoYConRutasRelativas;
    [Test] procedure ElInicioDelProcesoEsRazonable;
    [Test] procedure MarcarArranqueGuardaLasClavesDelIni;
    [Test] procedure SiTodoEstaAlDiaNoHayProblemas;
    [Test] procedure UnEjecutableMasNuevoQueElProcesoPideReiniciar;
    [Test] procedure LosFuentesMasNuevosQueElEjecutableSeAvisan;
    [Test] procedure UnHeadPosteriorAlEjecutableSeAvisa;
    [Test] procedure LasClavesCambiadasDelIniPidenReiniciar;
    [Test] procedure UnIniGuardadoSinCambiarValoresSeDiceAparte;
    [Test] procedure UnArbolDeGitSinSalidaEstaLimpio;
    [Test] procedure UnArbolDeGitCuentaTodosLosArchivosYNombraSoloLosPrimeros;
    [Test] procedure UnArbolDeGitDaRutasDeWindowsYQuitaLasComillas;
    [Test] procedure SinRepositorioElArbolDeGitNoSeSabe;
  end;

implementation

uses
  System.DateUtils,
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Nucleo.EstadoDeCambios;

procedure TTestsEstadoDeCambios.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-estadocambios-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
end;

procedure TTestsEstadoDeCambios.Limpiar;
begin
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsEstadoDeCambios.Escribir(const ARuta, ATexto: string);
begin
  TDirectory.CreateDirectory(ExtractFilePath(ARuta));
  TFile.WriteAllText(ARuta, ATexto, TEncoding.UTF8);
end;

function Par(const AClave, AValor: string): TParIni;
begin
  Result.Clave := AClave;
  Result.Valor := AValor;
end;

function Datos(AEjecutable, AProceso: TDateTime): TDatosCambios;
begin
  Result := Default(TDatosCambios);
  Result.EjecutableFecha := AEjecutable;
  Result.ProcesoInicio := AProceso;
  Result.IniFecha := AProceso - 1;
  Result.HayInstantanea := True;
end;

function Contiene(const ALista: TArray<string>; const ATexto: string): Boolean;
var
  LElemento: string;
begin
  Result := False;
  for LElemento in ALista do
    if Pos(ATexto, LElemento) > 0 then
      Exit(True);
end;

procedure TTestsEstadoDeCambios.LeerIniLeeLaSeccionGeneralYSaltaLosComentarios;
var
  LClaves: TArray<TParIni>;
  LRuta: string;
begin
  LRuta := TPath.Combine(FCarpeta, 'MiGuguel.ini');
  Escribir(LRuta, '[General]' + sLineBreak + '; un comentario' + sLineBreak + 'Puerto=8080' + sLineBreak +
    'DecisionActiva = 1' + sLineBreak + '[Otra]' + sLineBreak + 'Ajena=5' + sLineBreak);
  LClaves := TEstadoDeCambios.LeerIni(LRuta);
  Assert.AreEqual(2, Integer(Length(LClaves)), 'solo la sección General, sin comentarios');
  Assert.AreEqual('Puerto', LClaves[0].Clave);
  Assert.AreEqual('8080', LClaves[0].Valor);
  Assert.AreEqual('DecisionActiva', LClaves[1].Clave, 'sin espacios alrededor');
  Assert.AreEqual('1', LClaves[1].Valor);
end;

procedure TTestsEstadoDeCambios.LeerIniDeUnArchivoQueNoExisteEsVacio;
begin
  Assert.AreEqual(0, Integer(Length(TEstadoDeCambios.LeerIni(TPath.Combine(FCarpeta, 'no existe.ini')))));
end;

procedure TTestsEstadoDeCambios.LasDiferenciasDistinguenCambiadaAnadidaYQuitada;
var
  LCambios: TArray<TCambioIni>;
begin
  LCambios := TEstadoDeCambios.Diferencias([Par('A', '1'), Par('B', '2'), Par('C', '3')],
    [Par('A', '1'), Par('B', '9'), Par('D', '4')]);
  Assert.AreEqual(3, Integer(Length(LCambios)), 'A no cambió');
  Assert.AreEqual('B', LCambios[0].Clave);
  Assert.AreEqual(Ord(tciCambiada), Ord(LCambios[0].Tipo));
  Assert.AreEqual('2', LCambios[0].Antes);
  Assert.AreEqual('9', LCambios[0].Ahora);
  Assert.AreEqual('C', LCambios[1].Clave);
  Assert.AreEqual(Ord(tciQuitada), Ord(LCambios[1].Tipo));
  Assert.AreEqual('3', LCambios[1].Antes);
  Assert.AreEqual('D', LCambios[2].Clave);
  Assert.AreEqual(Ord(tciAnadida), Ord(LCambios[2].Tipo));
  Assert.AreEqual('4', LCambios[2].Ahora);
  Assert.AreEqual(0, Integer(Length(TEstadoDeCambios.Diferencias([Par('A', '1')], [Par('A', '1')]))), 'igual: nada');
end;

procedure TTestsEstadoDeCambios.LasDiferenciasNoDistinguenMayusculasPeroDevuelvenElNombreOriginal;
var
  LCambios: TArray<TCambioIni>;
begin
  LCambios := TEstadoDeCambios.Diferencias([Par('decisionactiva', '0')], [Par('DecisionActiva', '1')]);
  Assert.AreEqual(1, Integer(Length(LCambios)), 'es la misma clave escrita distinto');
  Assert.AreEqual('DecisionActiva', LCambios[0].Clave, 'con la mayúscula que escribió la persona');
  Assert.AreEqual(0, Integer(Length(TEstadoDeCambios.Diferencias([Par('a', '1')], [Par('A', '1')]))),
    'misma clave y mismo valor: no es un cambio');
end;

procedure TTestsEstadoDeCambios.UnaLineaDelRegistroDeGitDaHashFechaYMensajeSinNombreNiCorreo;
var
  LEntrada: TEntradaGit;
  LLinea: string;
begin
  LLinea := StringOfChar('0', 40) + ' a73fcc3b9d0e1f2a3b4c5d6e7f8091a2b3c4d5e6 Antonio Alcazar <alguien@ejemplo.com> ' +
    '1794487582 +0100' + #9 + 'commit: Banco de búsqueda';
  Assert.IsTrue(TEstadoDeCambios.ParsearReflog(LLinea, LEntrada));
  Assert.IsTrue(LEntrada.Valida);
  Assert.AreEqual('a73fcc3', LEntrada.Hash, 'los siete primeros del hash nuevo');
  Assert.AreEqual('commit: Banco de búsqueda', LEntrada.Mensaje);
  Assert.AreEqual(UnixToDateTime(1794487582, False), LEntrada.Fecha);
  Assert.AreEqual(0, Pos('@', LEntrada.Hash + LEntrada.Mensaje), 'no devuelve el correo');
  Assert.AreEqual(0, Pos('Antonio', LEntrada.Hash + LEntrada.Mensaje), 'ni el nombre');
end;

procedure TTestsEstadoDeCambios.UnaLineaQueNoEsDelRegistroNoSeInterpreta;
var
  LEntrada: TEntradaGit;
begin
  Assert.IsFalse(TEstadoDeCambios.ParsearReflog('', LEntrada));
  Assert.IsFalse(LEntrada.Valida);
  Assert.IsFalse(TEstadoDeCambios.ParsearReflog('esto no es una línea del registro de git', LEntrada));
  Assert.IsFalse(TEstadoDeCambios.ParsearReflog(StringOfChar('0', 40) + ' ' + StringOfChar('a', 40) +
    ' Nombre <x@y.z> no_es_un_numero +0100' + #9 + 'mensaje', LEntrada), 'la marca de tiempo no es un número');
end;

procedure TTestsEstadoDeCambios.LaUltimaEntradaGitEsLaUltimaLineaDelRegistro;
var
  LEntrada: TEntradaGit;
  LTexto: string;
  I: Integer;
begin
  // Un registro largo (más de 8 KB): la última línea tiene que salir aunque la primera quede cortada.
  LTexto := '';
  for I := 1 to 120 do
    LTexto := LTexto + StringOfChar('0', 40) + ' ' + StringOfChar('1', 40) + ' Nombre <x@y.z> 1700000000 +0100' + #9 +
      'commit: antiguo ' + IntToStr(I) + #13#10;
  LTexto := LTexto + StringOfChar('1', 40) + ' bbbbbbbcccccccccccccccccccccccccccccccc Nombre <x@y.z> 1794487582 +0100' + #9 +
    'commit: el último' + #13#10;
  Escribir(TPath.Combine(FCarpeta, '.git\logs\HEAD'), LTexto);
  Assert.IsTrue(Length(LTexto) > 8192, 'el registro es mayor que lo que se lee');
  Assert.IsTrue(TEstadoDeCambios.UltimaEntradaGit(FCarpeta, LEntrada));
  Assert.AreEqual('bbbbbbb', LEntrada.Hash);
  Assert.AreEqual('commit: el último', LEntrada.Mensaje);
end;

procedure TTestsEstadoDeCambios.ElCorteDelRegistroEnMitadDeUnCaracterNoLoRompe;
var
  LEntrada: TEntradaGit;
  LRelleno: string;
  LPad: Integer;
begin
  // Se lee solo el final (8 KB): con relleno de dos bytes por carácter, según la paridad el corte cae en mitad de uno.
  // Antes eso daba EEncodingError y /estado entero fallaba. Se prueban las dos paridades.
  for LPad := 0 to 1 do
  begin
    LRelleno := StringOfChar('a', LPad) + StringOfChar(Char($00F1), 5000) + #13#10;
    Escribir(TPath.Combine(FCarpeta, '.git\logs\HEAD'), LRelleno + StringOfChar('1', 40) +
      ' bbbbbbbcccccccccccccccccccccccccccccccc Antonio Alcázar <x@y.z> 1794487582 +0100' + #9 + 'commit: el último' + #13#10);
    Assert.IsTrue(TEstadoDeCambios.UltimaEntradaGit(FCarpeta, LEntrada), 'paridad ' + IntToStr(LPad));
    Assert.AreEqual('commit: el último', LEntrada.Mensaje, 'paridad ' + IntToStr(LPad));
  end;
end;

procedure TTestsEstadoDeCambios.SinRepositorioNoHayEntradaGit;
var
  LEntrada: TEntradaGit;
begin
  Assert.IsFalse(TEstadoDeCambios.UltimaEntradaGit(FCarpeta, LEntrada));
  Assert.IsFalse(LEntrada.Valida);
end;

procedure TTestsEstadoDeCambios.LosFuentesMasNuevosVanDelMasNuevoAlMasViejoYConRutasRelativas;
var
  LReferencia: TDateTime;
  LFuentes: TArray<string>;
  LTotal: Integer;
begin
  LReferencia := Now - 1 / 24;
  Escribir(TPath.Combine(FCarpeta, 'src\Vieja.pas'), 'x');
  Escribir(TPath.Combine(FCarpeta, 'src\sub\Nueva.pas'), 'x');
  Escribir(TPath.Combine(FCarpeta, 'src\Nueva.txt'), 'x');
  Escribir(TPath.Combine(FCarpeta, 'MiGuguel.dpr'), 'x');
  Escribir(TPath.Combine(FCarpeta, 'Otro.dpr'), 'x');
  TFile.SetLastWriteTime(TPath.Combine(FCarpeta, 'src\Vieja.pas'), Now - 2 / 24);
  TFile.SetLastWriteTime(TPath.Combine(FCarpeta, 'src\sub\Nueva.pas'), Now - 30 / 1440);
  TFile.SetLastWriteTime(TPath.Combine(FCarpeta, 'src\Nueva.txt'), Now);
  TFile.SetLastWriteTime(TPath.Combine(FCarpeta, 'MiGuguel.dpr'), Now - 10 / 1440);
  TFile.SetLastWriteTime(TPath.Combine(FCarpeta, 'Otro.dpr'), Now);

  LFuentes := TEstadoDeCambios.FuentesMasNuevos(FCarpeta, LReferencia, 10, LTotal);
  Assert.AreEqual(2, LTotal, 'solo los .pas de src y MiGuguel.dpr posteriores a la referencia');
  Assert.AreEqual(2, Integer(Length(LFuentes)));
  Assert.AreEqual('MiGuguel.dpr', LFuentes[0], 'el más nuevo primero, con ruta relativa');
  Assert.AreEqual('src\sub\Nueva.pas', LFuentes[1]);

  LFuentes := TEstadoDeCambios.FuentesMasNuevos(FCarpeta, LReferencia, 1, LTotal);
  Assert.AreEqual(1, Integer(Length(LFuentes)), 'el máximo limita la lista');
  Assert.AreEqual(2, LTotal, 'pero el total sigue siendo el real');
  Assert.AreEqual(0, Integer(Length(TEstadoDeCambios.FuentesMasNuevos(FCarpeta, Now + 1, 10, LTotal))), 'ninguno más nuevo');
  Assert.AreEqual(0, LTotal);
end;

procedure TTestsEstadoDeCambios.ElInicioDelProcesoEsRazonable;
var
  LInicio: TDateTime;
begin
  LInicio := TEstadoDeCambios.InicioDelProceso;
  Assert.IsTrue(LInicio <= Now, 'no arrancó en el futuro');
  Assert.IsTrue(LInicio > Now - 1, 'el proceso de pruebas no lleva un día en marcha');
end;

procedure TTestsEstadoDeCambios.MarcarArranqueGuardaLasClavesDelIni;
var
  LRuta: string;
begin
  LRuta := TPath.Combine(FCarpeta, 'MiGuguel.ini');
  Escribir(LRuta, '[General]' + sLineBreak + 'Puerto=8123' + sLineBreak);
  TEstadoDeCambios.MarcarArranque(LRuta);
  Assert.IsTrue(TEstadoDeCambios.HayInstantanea);
  Assert.AreEqual(1, Integer(Length(TEstadoDeCambios.Instantanea)));
  Assert.AreEqual('8123', TEstadoDeCambios.Instantanea[0].Valor);
  // Un cambio posterior del archivo no toca lo guardado: eso es lo que se compara.
  Escribir(LRuta, '[General]' + sLineBreak + 'Puerto=9999' + sLineBreak);
  Assert.AreEqual('8123', TEstadoDeCambios.Instantanea[0].Valor);
  Assert.AreEqual(1, Integer(Length(TEstadoDeCambios.Diferencias(TEstadoDeCambios.Instantanea,
    TEstadoDeCambios.LeerIni(LRuta)))));
end;

procedure TTestsEstadoDeCambios.SiTodoEstaAlDiaNoHayProblemas;
var
  LDatos: TDatosCambios;
begin
  LDatos := Datos(Now - 3 / 24, Now - 2 / 24);
  LDatos.Git.Valida := True;
  LDatos.Git.Fecha := Now - 4 / 24;
  Assert.AreEqual(0, Integer(Length(TEstadoDeCambios.Problemas(LDatos))));
end;

procedure TTestsEstadoDeCambios.UnEjecutableMasNuevoQueElProcesoPideReiniciar;
var
  LProblemas: TArray<string>;
begin
  LProblemas := TEstadoDeCambios.Problemas(Datos(Now, Now - 2 / 24));
  Assert.AreEqual(1, Integer(Length(LProblemas)));
  Assert.IsTrue(Contiene(LProblemas, 'reinicia'), LProblemas[0]);
  Assert.AreEqual(0, Integer(Length(TEstadoDeCambios.Problemas(Datos(Now - 2 / 24 + 1 / 86400, Now - 2 / 24)))),
    'un segundo de diferencia no cuenta');
end;

procedure TTestsEstadoDeCambios.LosFuentesMasNuevosQueElEjecutableSeAvisan;
var
  LDatos: TDatosCambios;
  LProblemas: TArray<string>;
begin
  LDatos := Datos(Now - 3 / 24, Now - 2 / 24);
  LDatos.FuentesTotal := 3;
  LDatos.FuentesNuevos := ['src\Web\MiGuguel.Web.Mcp.pas', 'src\Nucleo\Otra.pas'];
  LProblemas := TEstadoDeCambios.Problemas(LDatos);
  Assert.AreEqual(1, Integer(Length(LProblemas)));
  Assert.IsTrue(Contiene(LProblemas, '3 archivo(s)'), LProblemas[0]);
  Assert.IsTrue(Contiene(LProblemas, 'MiGuguel.Web.Mcp.pas'), 'dice el más nuevo');
end;

procedure TTestsEstadoDeCambios.UnHeadPosteriorAlEjecutableSeAvisa;
var
  LDatos: TDatosCambios;
  LProblemas: TArray<string>;
begin
  LDatos := Datos(Now - 3 / 24, Now - 2 / 24);
  LDatos.Git.Valida := True;
  LDatos.Git.Hash := 'abc1234';
  LDatos.Git.Mensaje := 'commit: algo';
  LDatos.Git.Fecha := Now - 1 / 24;
  LProblemas := TEstadoDeCambios.Problemas(LDatos);
  Assert.AreEqual(1, Integer(Length(LProblemas)));
  Assert.IsTrue(Contiene(LProblemas, 'abc1234'), LProblemas[0]);
  Assert.IsTrue(Contiene(LProblemas, 'solo documentación'), 'avisa de que puede no ser código');
  LDatos.Git.Valida := False;
  Assert.AreEqual(0, Integer(Length(TEstadoDeCambios.Problemas(LDatos))), 'sin repositorio no hay aviso de git');
end;

procedure TTestsEstadoDeCambios.LasClavesCambiadasDelIniPidenReiniciar;
var
  LDatos: TDatosCambios;
  LProblemas: TArray<string>;
begin
  LDatos := Datos(Now - 3 / 24, Now - 2 / 24);
  LDatos.CambiosIni := TEstadoDeCambios.Diferencias([Par('DecisionActiva', '0')], [Par('DecisionActiva', '1')]);
  LProblemas := TEstadoDeCambios.Problemas(LDatos);
  Assert.AreEqual(1, Integer(Length(LProblemas)));
  Assert.IsTrue(Contiene(LProblemas, 'DecisionActiva'), LProblemas[0]);
  Assert.IsTrue(Contiene(LProblemas, 'reiniciar'), LProblemas[0]);
end;

procedure TTestsEstadoDeCambios.UnIniGuardadoSinCambiarValoresSeDiceAparte;
var
  LDatos: TDatosCambios;
  LProblemas: TArray<string>;
begin
  LDatos := Datos(Now - 3 / 24, Now - 2 / 24);
  LDatos.IniFecha := Now - 1 / 24;
  LProblemas := TEstadoDeCambios.Problemas(LDatos);
  Assert.AreEqual(1, Integer(Length(LProblemas)));
  Assert.IsTrue(Contiene(LProblemas, 'sin cambiar ningún valor'), LProblemas[0]);
  LDatos.HayInstantanea := False;
  Assert.AreEqual(0, Integer(Length(TEstadoDeCambios.Problemas(LDatos))), 'sin instantánea no se puede decir nada del .ini');
end;

procedure TTestsEstadoDeCambios.UnArbolDeGitSinSalidaEstaLimpio;
var
  LArbol: TArbolGit;
begin
  LArbol := TEstadoDeCambios.ParsearArbolGit('', 5);
  Assert.IsTrue(LArbol.Valido);
  Assert.AreEqual(0, LArbol.Total);
  Assert.AreEqual(0, Integer(Length(LArbol.Primeros)));
  Assert.AreEqual(0, TEstadoDeCambios.ParsearArbolGit(#10, 5).Total, 'una línea en blanco no es un cambio');
end;

procedure TTestsEstadoDeCambios.UnArbolDeGitCuentaTodosLosArchivosYNombraSoloLosPrimeros;
var
  LArbol: TArbolGit;
begin
  LArbol := TEstadoDeCambios.ParsearArbolGit(' M a.pas' + #10 + '?? b.pas' + #10 + 'A  c.pas' + #10 + ' D d.pas' + #10, 2);
  Assert.AreEqual(4, LArbol.Total, 'cuenta todos');
  Assert.AreEqual(2, Integer(Length(LArbol.Primeros)), 'nombra solo los dos primeros');
  Assert.AreEqual('a.pas', LArbol.Primeros[0]);
  Assert.AreEqual('b.pas', LArbol.Primeros[1]);
end;

procedure TTestsEstadoDeCambios.UnArbolDeGitDaRutasDeWindowsYQuitaLasComillas;
var
  LArbol: TArbolGit;
begin
  LArbol := TEstadoDeCambios.ParsearArbolGit(' M src/Web/Uno.pas' + #13#10 + '?? "docs/con espacios.md"' + #13#10, 5);
  Assert.AreEqual(2, LArbol.Total);
  Assert.AreEqual('src\Web\Uno.pas', LArbol.Primeros[0]);
  Assert.AreEqual('docs\con espacios.md', LArbol.Primeros[1]);
end;

procedure TTestsEstadoDeCambios.SinRepositorioElArbolDeGitNoSeSabe;
begin
  Assert.IsFalse(TEstadoDeCambios.ArbolGit(FCarpeta, 5).Valido, 'una carpeta sin .git: no se sabe, no «limpio»');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsEstadoDeCambios);

end.
