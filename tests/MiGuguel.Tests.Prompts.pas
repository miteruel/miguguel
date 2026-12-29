// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Prompts;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsPrompts = class
  strict private
    FCarpeta: string;
    function Ruta(const ANombre: string): string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure ExportarEscribeSoloLosQueFaltan;
    [Test] procedure UnArchivoPersonalizadoManda;
    [Test] procedure SinArchivoSeUsaElDefecto;
    [Test] procedure UnPromptDesconocidoDaError;
    [Test] procedure ConsultaGuardaUnaRespuestaPorArchivo;
    [Test] procedure GuardarEscribeYManda;
    [Test] procedure GuardarRechazaIdDesconocidoVacioYLargo;
    [Test] procedure RestaurarApartaElPersonalizado;
    [Test] procedure CrearPromptPropioAparece;
    [Test] procedure CrearRechazaNombresInvalidosYDuplicados;
    [Test] procedure ExportarNoFallaConPropios;
    [Test] procedure ElTextoPideLaRespuestaEnElIdiomaDeLaPeticion;
    [Test] procedure UnPromptGuardadoConLaMarcaTambienCambia;
    [Test] procedure NingunPromptDelProgramaFijaElEspanol;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Semantica.Consultas,
  MiGuguel.Semantica.Falso,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Semantica.Interfaces,
  MiGuguel.Semantica.Prompts;

procedure TTestsPrompts.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-prompts-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  TCatalogoPrompts.FijarCarpeta(TPath.Combine(FCarpeta, 'prompts'));
  TConsultasLote.FijarCarpeta(TPath.Combine(FCarpeta, 'consultas'));
end;

procedure TTestsPrompts.Limpiar;
begin
  TCatalogoPrompts.FijarCarpeta('');
  TConsultasLote.FijarCarpeta('');
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsPrompts.Ruta(const ANombre: string): string;
begin
  Result := TPath.Combine(FCarpeta, ANombre);
end;

procedure TTestsPrompts.ExportarEscribeSoloLosQueFaltan;
var
  LPrimera, LSegunda: Integer;
begin
  LPrimera := TCatalogoPrompts.Exportar;
  Assert.AreEqual(Integer(Length(TCatalogoPrompts.Ids)), LPrimera, 'escribe todos la primera vez');
  Assert.IsTrue(TFile.Exists(TPath.Combine(TCatalogoPrompts.Carpeta, TCatalogoPrompts.Auditor + '.txt')));
  LSegunda := TCatalogoPrompts.Exportar;
  Assert.AreEqual(0, LSegunda, 'la segunda vez no toca nada');
end;

procedure TTestsPrompts.UnArchivoPersonalizadoManda;
begin
  TDirectory.CreateDirectory(TCatalogoPrompts.Carpeta);
  TFile.WriteAllText(TPath.Combine(TCatalogoPrompts.Carpeta, TCatalogoPrompts.Auditor + '.txt'),
    'Texto propio del auditor.', TEncoding.UTF8);
  Assert.AreEqual('Texto propio del auditor.', TCatalogoPrompts.Texto(TCatalogoPrompts.Auditor));
  Assert.IsTrue(TCatalogoPrompts.Personalizado(TCatalogoPrompts.Auditor));
end;

procedure TTestsPrompts.SinArchivoSeUsaElDefecto;
begin
  Assert.AreEqual(TCatalogoPrompts.Defecto(TCatalogoPrompts.Preguntas).Replace('{idioma}', 'español'),
    TCatalogoPrompts.Texto(TCatalogoPrompts.Preguntas));
  Assert.IsFalse(TCatalogoPrompts.Personalizado(TCatalogoPrompts.Preguntas));
end;

procedure TTestsPrompts.UnPromptDesconocidoDaError;
var
  LError: Boolean;
begin
  LError := False;
  try
    TCatalogoPrompts.Defecto('no.existe');
  except
    on EArgumentException do
      LError := True;
  end;
  Assert.IsTrue(LError);
end;

procedure TTestsPrompts.ConsultaGuardaUnaRespuestaPorArchivo;
var
  LChat: IProveedorChat;
  LFalso: TProveedorChatFalso;
  LCarpeta, LEstado: string;
  LArchivos: TArray<string>;
  I: Integer;
  LReloj: Integer;
begin
  TDirectory.CreateDirectory(Ruta('src'));
  TFile.WriteAllText(Ruta('src\Uno.pas'), 'unit Uno; interface var Contador: Integer; implementation end.', TEncoding.UTF8);
  TFile.WriteAllText(Ruta('src\Dos.pas'), 'unit Dos; interface implementation end.', TEncoding.UTF8);
  LFalso := TProveedorChatFalso.Create('Variables: Contador.');
  LChat := LFalso;
  LArchivos := TArray<string>.Create(Ruta('src\Uno.pas'), Ruta('src\Dos.pas'));

  LCarpeta := TConsultasLote.Lanzar(LChat, 'globales', 'Lista las variables globales.', LArchivos);

  // El proceso va en segundo plano: se espera a que el estado diga que terminó (como mucho quince segundos).
  LReloj := 0;
  LEstado := '';
  while (LReloj < 300) and (not LEstado.StartsWith('terminado')) do
  begin
    Sleep(50);
    Inc(LReloj);
    LEstado := TConsultasLote.Estado(LCarpeta);
  end;
  Assert.IsTrue(LEstado.StartsWith('terminado 2/2'), 'termina las dos. Estado: ' + LEstado + ' en ' + LCarpeta);
  Assert.AreEqual(2, LFalso.Llamadas, 'una llamada por archivo');
  Assert.AreEqual('Lista las variables globales.', TFile.ReadAllText(TPath.Combine(LCarpeta, 'prompt.txt'), TEncoding.UTF8));
  Assert.IsTrue(TFile.Exists(TPath.Combine(LCarpeta, '001-Uno.md')), 'una respuesta por archivo');
  Assert.IsTrue(TFile.Exists(TPath.Combine(LCarpeta, '002-Dos.md')));
  I := Integer(Pos('Variables: Contador.', TFile.ReadAllText(TPath.Combine(LCarpeta, '001-Uno.md'), TEncoding.UTF8)));
  Assert.IsTrue(I > 0, 'la respuesta del modelo queda guardada');
end;

procedure TTestsPrompts.GuardarEscribeYManda;
begin
  TCatalogoPrompts.Guardar(TCatalogoPrompts.ResumenUnidad, '  Texto propio: ñandú  ');
  Assert.IsTrue(TCatalogoPrompts.Personalizado(TCatalogoPrompts.ResumenUnidad));
  Assert.AreEqual('Texto propio: ñandú', TCatalogoPrompts.Texto(TCatalogoPrompts.ResumenUnidad), 'recortado y en UTF-8');
end;

procedure TTestsPrompts.GuardarRechazaIdDesconocidoVacioYLargo;
begin
  Assert.WillRaise(procedure begin TCatalogoPrompts.Guardar('../../otro', 'x') end, EArgumentException, 'id fuera del catálogo');
  Assert.WillRaise(procedure begin TCatalogoPrompts.Guardar(TCatalogoPrompts.Auditor, '   ') end, EArgumentException, 'vacío');
  Assert.WillRaise(procedure begin
      TCatalogoPrompts.Guardar(TCatalogoPrompts.Auditor, StringOfChar('a', TCatalogoPrompts.MaximoCaracteres + 1));
    end, EArgumentException, 'demasiado largo');
  Assert.IsFalse(TCatalogoPrompts.Personalizado(TCatalogoPrompts.Auditor), 'no escribe nada si falla');
end;

procedure TTestsPrompts.RestaurarApartaElPersonalizado;
begin
  TCatalogoPrompts.Guardar(TCatalogoPrompts.Entidades, 'Mi versión');
  TCatalogoPrompts.Restaurar(TCatalogoPrompts.Entidades);
  Assert.IsFalse(TCatalogoPrompts.Personalizado(TCatalogoPrompts.Entidades), 'vuelve el texto por defecto');
  Assert.AreEqual(TCatalogoPrompts.Defecto(TCatalogoPrompts.Entidades), TCatalogoPrompts.Texto(TCatalogoPrompts.Entidades));
  Assert.IsTrue(TFile.Exists(TCatalogoPrompts.Carpeta + TCatalogoPrompts.Entidades + '.txt.anterior'), 'queda apartado');
  TCatalogoPrompts.Restaurar(TCatalogoPrompts.Entidades);
  Assert.IsTrue(True, 'restaurar sin archivo no falla');
end;

procedure TTestsPrompts.CrearPromptPropioAparece;
begin
  TCatalogoPrompts.Crear('Mi.Prompt-1', 'Resume en tres puntos.');
  Assert.IsTrue(TCatalogoPrompts.Propio('mi.prompt-1'), 'es propio');
  Assert.IsTrue(Pos('mi.prompt-1', string.Join(',', TCatalogoPrompts.Ids)) > 0, 'aparece en la lista');
  Assert.AreEqual('Resume en tres puntos.', TCatalogoPrompts.Texto('mi.prompt-1'));
  Assert.AreEqual('', TCatalogoPrompts.Defecto('mi.prompt-1'), 'no tiene texto por defecto');
  TCatalogoPrompts.Restaurar('mi.prompt-1');
  Assert.IsFalse(Pos('mi.prompt-1', string.Join(',', TCatalogoPrompts.Ids)) > 0, 'quitado de la lista');
end;

procedure TTestsPrompts.CrearRechazaNombresInvalidosYDuplicados;
begin
  Assert.WillRaise(procedure begin TCatalogoPrompts.Crear('con espacio', 'x') end, EArgumentException, 'espacio');
  Assert.WillRaise(procedure begin TCatalogoPrompts.Crear('../otro', 'x') end, EArgumentException, 'ruta');
  Assert.WillRaise(procedure begin TCatalogoPrompts.Crear('-empieza', 'x') end, EArgumentException, 'guion inicial');
  Assert.WillRaise(procedure begin TCatalogoPrompts.Crear(TCatalogoPrompts.Auditor, 'x') end, EArgumentException, 'integrado');
  TCatalogoPrompts.Crear('doble', 'uno');
  Assert.WillRaise(procedure begin TCatalogoPrompts.Crear('doble', 'dos') end, EArgumentException, 'duplicado');
  Assert.AreEqual('uno', TCatalogoPrompts.Texto('doble'), 'el duplicado no pisa el texto');
  Assert.WillRaise(procedure begin TCatalogoPrompts.Crear('nuevo', '   ') end, EArgumentException, 'vacío');
end;

procedure TTestsPrompts.ExportarNoFallaConPropios;
begin
  TCatalogoPrompts.Crear('propio.uno', 'texto');
  Assert.IsTrue(TCatalogoPrompts.Exportar >= 0, 'exportar con un prompt propio no falla');
  Assert.AreEqual('texto', TCatalogoPrompts.Texto('propio.uno'), 'y no toca el propio');
end;

procedure TTestsPrompts.ElTextoPideLaRespuestaEnElIdiomaDeLaPeticion;
begin
  Assert.Contains(TCatalogoPrompts.Plantilla(TCatalogoPrompts.ResumenUnidad), 'Escribe en {idioma} ', 'la plantilla lleva la marca');
  Assert.Contains(TCatalogoPrompts.Texto(TCatalogoPrompts.ResumenUnidad), 'Escribe en español ', 'en español, como antes');
  TIdioma.FijarHilo('en');
  try
    Assert.Contains(TCatalogoPrompts.Texto(TCatalogoPrompts.ResumenUnidad), 'Escribe en inglés ', 'en inglés');
    Assert.DoesNotContain(TCatalogoPrompts.Texto(TCatalogoPrompts.CommitMensaje), '{idioma}', 'sin la marca');
  finally
    TIdioma.FijarHilo('');
  end;
end;

procedure TTestsPrompts.UnPromptGuardadoConLaMarcaTambienCambia;
begin
  TCatalogoPrompts.Guardar(TCatalogoPrompts.Auditor, 'Responde en {idioma}.');
  TIdioma.FijarHilo('en');
  try
    Assert.AreEqual('Responde en inglés.', TCatalogoPrompts.Texto(TCatalogoPrompts.Auditor));
    Assert.AreEqual('Responde en {idioma}.', TCatalogoPrompts.Plantilla(TCatalogoPrompts.Auditor), 'se edita con la marca');
  finally
    TIdioma.FijarHilo('');
  end;
end;

procedure TTestsPrompts.NingunPromptDelProgramaFijaElEspanol;
var
  LId: string;
begin
  // Un prompt que pidiera la respuesta «en español» dejaría al modelo en español con la interfaz en otro idioma.
  for LId in TCatalogoPrompts.Ids do
    Assert.DoesNotContain(TCatalogoPrompts.Defecto(LId), 'en español', LId);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsPrompts);

end.
