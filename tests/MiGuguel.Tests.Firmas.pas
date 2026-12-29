// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Firmas;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsFirmas = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    FTrabajo: Integer;
    procedure Escribir(const ARuta, AContenido: string);
    procedure IndexarFuentes;
    function Contiene(const ANombre: string; const AResultados: TArray<string>): Boolean;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure BuscaPorParteDeLaFirma;
    [Test] procedure EncuentraLosGenericosConYSinEspacios;
    [Test] procedure LaBusquedaNoDistingueMayusculas;
    [Test] procedure TextoVacioNoDevuelveNada;
    [Test] procedure LosComodinesSonLiterales;
    [Test] procedure PuntosEntradaSoloPublicosSinUsoFuera;
    [Test] procedure FiltraPorTipoDeSimbolo;
    [Test] procedure PaginaDesplazaLosResultados;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Firmas,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;

  // Interface con un método público que nadie más usa; un método público que sí usa otro archivo;
  // y una rutina interna (solo en implementation).
  FuenteModelo =
    'unit modelo;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
    '  TModelo = class' + sLineBreak +
    '    function Calcular(A: Integer): TArray<string>;' + sLineBreak +
    '    procedure Guardar;' + sLineBreak +
    '  end;' + sLineBreak + 'implementation' + sLineBreak +
    'function TModelo.Calcular(A: Integer): TArray<string>;' + sLineBreak + 'begin' + sLineBreak +
    '  SetLength(Result, A);' + sLineBreak + 'end;' + sLineBreak +
    'procedure TModelo.Guardar;' + sLineBreak + 'begin' + sLineBreak +
    '  Interna;' + sLineBreak + 'end;' + sLineBreak +
    'procedure Interna;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak +
    'end.';

  FuenteUso =
    'unit uso;' + sLineBreak + 'interface' + sLineBreak + 'uses modelo;' + sLineBreak +
    'implementation' + sLineBreak +
    'procedure Usar(M: TModelo);' + sLineBreak + 'begin' + sLineBreak +
    '  M.Guardar;' + sLineBreak + 'end;' + sLineBreak +
    'end.';

procedure TTestsFirmas.Escribir(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
end;

procedure TTestsFirmas.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-firmas-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
  Escribir(TPath.Combine(FRaiz, 'modelo.pas'), FuenteModelo);
  Escribir(TPath.Combine(FRaiz, 'uso.pas'), FuenteUso);
  IndexarFuentes;
end;

procedure TTestsFirmas.IndexarFuentes;
var
  LMotor: TMotorIndexador;
  LTrabajo: TTrabajo;
begin
  FTrabajo := TRepositorioTrabajos.Crear(FConexion, 'firmas', FRaiz, ['pas'], [], MegaByte);
  LTrabajo := TRepositorioTrabajos.Obtener(FConexion, FTrabajo);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(LTrabajo);
  finally
    LMotor.Free;
  end;
end;

procedure TTestsFirmas.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsFirmas.Contiene(const ANombre: string; const AResultados: TArray<string>): Boolean;
var
  LItem: string;
begin
  Result := False;
  for LItem in AResultados do
    if LItem = ANombre then
      Exit(True);
end;

procedure TTestsFirmas.FiltraPorTipoDeSimbolo;
var
  LFunciones, LProcedimientos: TArray<TFirmaEncontrada>;
begin
  // Calcular tiene Integer en la firma, y aparece dos veces (declaración en interface e implementación).
  // Ningún procedimiento tiene Integer en la firma.
  LFunciones := TFirmas.Buscar(FTrabajo, 'Integer', 20, 'function');
  Assert.IsTrue(Length(LFunciones) >= 1, 'hay al menos una función con Integer');
  Assert.AreEqual('Calcular', LFunciones[0].Nombre);
  LProcedimientos := TFirmas.Buscar(FTrabajo, 'Integer', 20, 'procedure');
  Assert.AreEqual(0, Integer(Length(LProcedimientos)), 'ningún procedimiento con Integer');
end;

procedure TTestsFirmas.PaginaDesplazaLosResultados;
var
  LPrimera, LSegunda: TArray<TFirmaEncontrada>;
begin
  // De uno en uno, cada página trae una fila distinta hasta agotar los resultados; luego la página viene vacía.
  LPrimera := TFirmas.Buscar(FTrabajo, 'Integer', 1, '', 1);
  LSegunda := TFirmas.Buscar(FTrabajo, 'Integer', 1, '', 2);
  Assert.AreEqual(1, Integer(Length(LPrimera)), 'primera página');
  Assert.IsTrue(Length(LSegunda) = 1, 'la segunda página trae la siguiente rutina');
  Assert.AreNotEqual(LPrimera[0].Linea, LSegunda[0].Linea, 'las páginas no se repiten');
  Assert.AreEqual(0, Integer(Length(TFirmas.Buscar(FTrabajo, 'Integer', 1, '', 3))), 'después de agotarlos, vacía');
end;

procedure TTestsFirmas.BuscaPorParteDeLaFirma;
var
  LEncontradas: TArray<TFirmaEncontrada>;
  LNombres: TArray<string>;
  I: Integer;
begin
  LEncontradas := TFirmas.Buscar(FTrabajo, 'Integer', 20);
  SetLength(LNombres, Length(LEncontradas));
  for I := 0 to Integer(High(LEncontradas)) do
    LNombres[I] := LEncontradas[I].Nombre;
  Assert.IsTrue(Contiene('Calcular', LNombres), 'Calcular tiene un parámetro Integer');
  Assert.IsFalse(Contiene('Interna', LNombres), 'Interna no tiene parámetros Integer');
end;

procedure TTestsFirmas.EncuentraLosGenericosConYSinEspacios;
var
  LTexto: string;
  LEncontradas: TArray<TFirmaEncontrada>;
  LFirma: TFirmaEncontrada;
begin
  // El analizador guarda «TArray < string >»; quien busca escribe «TArray<string>» (el ejemplo de la ayuda de
  // buscar_firma), y antes no salía nada.
  for LTexto in ['TArray<string>', 'TArray < string >', 'array<STRING>', ': TArray<string>'] do
  begin
    LEncontradas := TFirmas.Buscar(FTrabajo, LTexto, 20);
    Assert.IsTrue(Length(LEncontradas) > 0, LTexto);
    for LFirma in LEncontradas do
      Assert.AreEqual('Calcular', LFirma.Nombre, LTexto);
  end;
  Assert.AreEqual(0, Integer(Length(TFirmas.Buscar(FTrabajo, 'TArray<Integer>', 20))), 'otro tipo no casa');
  Assert.AreEqual('TDictionary<string,Integer>', TFirmas.NormalizarFirma('TDictionary < string , Integer >'));
  Assert.AreEqual('TDictionary<string,Integer>', TFirmas.NormalizarFirma('TDictionary<string, Integer>'));
end;

procedure TTestsFirmas.LaBusquedaNoDistingueMayusculas;
begin
  Assert.AreEqual(Length(TFirmas.Buscar(FTrabajo, 'INTEGER', 20)), Length(TFirmas.Buscar(FTrabajo, 'integer', 20)));
  Assert.IsTrue(Length(TFirmas.Buscar(FTrabajo, 'integer', 20)) > 0);
end;

procedure TTestsFirmas.TextoVacioNoDevuelveNada;
begin
  Assert.AreEqual(0, Integer(Length(TFirmas.Buscar(FTrabajo, '   ', 20))));
end;

procedure TTestsFirmas.LosComodinesSonLiterales;
begin
  Assert.AreEqual(0, Integer(Length(TFirmas.Buscar(FTrabajo, '%', 20))), '% no es un comodín');
  Assert.AreEqual(0, Integer(Length(TFirmas.Buscar(FTrabajo, '_', 20))), '_ no es un comodín');
end;

procedure TTestsFirmas.PuntosEntradaSoloPublicosSinUsoFuera;
var
  LPuntos: TArray<TPuntoEntrada>;
  LNombres: TArray<string>;
  I: Integer;
begin
  LPuntos := TFirmas.PuntosEntrada(FTrabajo, 50);
  SetLength(LNombres, Length(LPuntos));
  for I := 0 to Integer(High(LPuntos)) do
    LNombres[I] := LPuntos[I].Nombre;
  Assert.IsTrue(Contiene('Calcular', LNombres), 'Calcular es pública y nadie la usa');
  Assert.IsFalse(Contiene('Guardar', LNombres), 'Guardar la usa uso.pas');
  Assert.IsFalse(Contiene('Interna', LNombres), 'Interna no es pública');
  Assert.IsFalse(Contiene('Usar', LNombres), 'Usar no es pública');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsFirmas);

end.
