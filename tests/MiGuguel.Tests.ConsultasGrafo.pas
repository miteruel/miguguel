// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.ConsultasGrafo;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsConsultasGrafo = class
  strict private
    FCarpeta: string;
    function Ruta(const ANombre: string): string;
    function EsperarFin(const ACarpeta: string): string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure LanzaYTerminaTodosLosArchivos;
    [Test] procedure ReanudaSinRepetirLasRespuestasHechas;
    [Test] procedure ReanudarUnaCarpetaInexistenteDaError;
    [Test] procedure ReanudarConRutasDaError;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.SysUtils,
  System.Types,
  MiGuguel.Semantica.Consultas,
  MiGuguel.Semantica.ConsultasGrafo,
  MiGuguel.Semantica.Interfaces;

type
  /// <summary>Chat de pruebas que falla a propósito en una llamada (0 = nunca), para simular un modelo caído.</summary>
  TChatQueFalla = class(TInterfacedObject, IProveedorChat)
  strict private
    FFallaEn: Integer;
    FLlamadas: Integer;
  public
    constructor Create(AFallaEn: Integer);
    function NombreModelo: string;
    function Responder(const ASistema, APregunta: string): string;
    property Llamadas: Integer read FLlamadas;
  end;

constructor TChatQueFalla.Create(AFallaEn: Integer);
begin
  inherited Create;
  FFallaEn := AFallaEn;
end;

function TChatQueFalla.NombreModelo: string;
begin
  Result := 'chat-que-falla';
end;

function TChatQueFalla.Responder(const ASistema, APregunta: string): string;
begin
  Inc(FLlamadas);
  if (FFallaEn > 0) and (FLlamadas = FFallaEn) then
    raise Exception.Create('modelo caído');
  Result := 'Respuesta de prueba.';
end;

procedure TTestsConsultasGrafo.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-grafo-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  TConsultasLote.FijarCarpeta(TPath.Combine(FCarpeta, 'consultas'));
  TDirectory.CreateDirectory(Ruta('src'));
  TFile.WriteAllText(Ruta('src\Uno.pas'), 'unit Uno; interface implementation end.', TEncoding.UTF8);
  TFile.WriteAllText(Ruta('src\Dos.pas'), 'unit Dos; interface implementation end.', TEncoding.UTF8);
end;

procedure TTestsConsultasGrafo.Limpiar;
begin
  TConsultasLote.FijarCarpeta('');
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsConsultasGrafo.Ruta(const ANombre: string): string;
begin
  Result := TPath.Combine(FCarpeta, ANombre);
end;

function TTestsConsultasGrafo.EsperarFin(const ACarpeta: string): string;
var
  LReloj: Integer;
begin
  // El grafo va en segundo plano: se espera a que el estado diga cómo acabó (como mucho quince segundos).
  LReloj := 0;
  Result := '';
  while (LReloj < 300) and not (Result.StartsWith('terminado') or Result.StartsWith('detenido')) do
  begin
    Sleep(50);
    Inc(LReloj);
    Result := TFile.ReadAllText(TPath.Combine(ACarpeta, 'estado.txt'), TEncoding.UTF8);
  end;
end;

procedure TTestsConsultasGrafo.LanzaYTerminaTodosLosArchivos;
var
  LChat: IProveedorChat;
  LFalso: TChatQueFalla;
  LCarpeta, LEstado: string;
begin
  LFalso := TChatQueFalla.Create(0);
  LChat := LFalso;
  LCarpeta := TConsultaGrafo.Lanzar(LChat, 'globales', 'Lista las variables globales.',
    TArray<string>.Create(Ruta('src\Uno.pas'), Ruta('src\Dos.pas')), '');

  LEstado := EsperarFin(LCarpeta);
  Assert.IsTrue(LEstado.StartsWith('terminado'), 'termina. Estado: ' + LEstado);
  Assert.AreEqual(2, LFalso.Llamadas, 'una llamada por archivo');
  Assert.IsTrue(TFile.Exists(TPath.Combine(LCarpeta, '001-Uno.md')));
  Assert.IsTrue(TFile.Exists(TPath.Combine(LCarpeta, '002-Dos.md')));
  Assert.IsTrue(TFile.Exists(TPath.Combine(LCarpeta, 'resumen.md')), 'el paso consolidar escribe el resumen');
end;

procedure TTestsConsultasGrafo.ReanudaSinRepetirLasRespuestasHechas;
var
  LCarpeta, LEstado, LNombre: string;
  LRoto, LSano: TChatQueFalla;
begin
  // El modelo cae en el segundo archivo: el primero ya queda guardado como .md y el motivo va a estado.txt.
  LRoto := TChatQueFalla.Create(2);
  LCarpeta := TConsultaGrafo.Lanzar(LRoto, 'globales', 'Lista las variables globales.',
    TArray<string>.Create(Ruta('src\Uno.pas'), Ruta('src\Dos.pas')), '');
  LEstado := EsperarFin(LCarpeta);
  Assert.IsTrue(LEstado.StartsWith('detenido'), 'se detiene al caer el modelo. Estado: ' + LEstado);
  Assert.IsTrue(LEstado.Contains('modelo caído'), 'el motivo llega a estado.txt. Estado: ' + LEstado);
  Assert.IsTrue(TFile.Exists(TPath.Combine(LCarpeta, '001-Uno.md')), 'el primer archivo ya estaba hecho');
  Assert.IsFalse(TFile.Exists(TPath.Combine(LCarpeta, '002-Dos.md')), 'el segundo queda pendiente');

  // Reanudar con un modelo sano: solo se pide el archivo que faltaba.
  LNombre := ExtractFileName(LCarpeta);
  LSano := TChatQueFalla.Create(0);
  TConsultaGrafo.Lanzar(LSano, '', '', nil, LNombre);
  LEstado := EsperarFin(LCarpeta);
  Assert.IsTrue(LEstado.StartsWith('terminado'), 'la reanudación termina. Estado: ' + LEstado);
  Assert.AreEqual(1, LSano.Llamadas, 'solo una llamada: el archivo que faltaba');
  Assert.IsTrue(TFile.Exists(TPath.Combine(LCarpeta, '002-Dos.md')));
end;

procedure TTestsConsultasGrafo.ReanudarUnaCarpetaInexistenteDaError;
var
  LError: Boolean;
begin
  LError := False;
  try
    TConsultaGrafo.Lanzar(TChatQueFalla.Create(0), '', '', nil, 'no-existe');
  except
    on EArgumentException do
      LError := True;
  end;
  Assert.IsTrue(LError);
end;

procedure TTestsConsultasGrafo.ReanudarConRutasDaError;
var
  LError: Boolean;
begin
  LError := False;
  try
    TConsultaGrafo.Lanzar(TChatQueFalla.Create(0), '', '', nil, '..\otra');
  except
    on EArgumentException do
      LError := True;
  end;
  Assert.IsTrue(LError, 'no acepta rutas al reanudar');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsConsultasGrafo);

end.