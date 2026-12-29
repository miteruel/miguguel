// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Entidades;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsEntidades = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    function Indexar(const ANombre, ASubcarpeta: string): Integer;
    function ContarSql(const ASql: string): Integer;
    procedure Escribir(const ARelativa, AContenido: string);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure Interpretar_LeeElJsonRodeadoDeTexto;
    [Test] procedure Interpretar_SinJsonDevuelveFalso;
    [Test] procedure Interpretar_DescartaRelacionesIncompletas;
    [Test] procedure Interpretar_LimitaElNumeroDeEntidades;
    [Test] procedure Generar_ExtraeGuardaYNoRepiteSinCambios;
    [Test] procedure Generar_VuelveAExtraerSiCambiaElHash;
    [Test] procedure Buscar_Y_Relaciones_DevuelvenLoGuardado;
    [Test] procedure Troceo_CortaEnSaltoDeLineaYSolapa;
    [Test] procedure Troceo_CubreTodoElTexto;
  end;

implementation

uses
  System.IOUtils,
  MiGuguel.Busqueda.Entidades,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor,
  MiGuguel.Semantica.Entidades,
  MiGuguel.Semantica.Falso,
  MiGuguel.Semantica.Interfaces;

const
  RutaDllRelativa = '..\sqlite3.dll';
  RespuestaAda =
    '{"entidades":[{"nombre":"Ada Lovelace","tipo":"persona"},{"nombre":"Motor Analítico","tipo":"sistema"}],' +
    '"relaciones":[{"origen":"Ada Lovelace","relacion":"programó","destino":"Motor Analítico"}]}';

procedure TTestsEntidades.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-ent-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsEntidades.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

/// <summary>Crea un trabajo con la carpeta indicada y lo indexa. Devuelve el id del trabajo.</summary>
function TTestsEntidades.Indexar(const ANombre, ASubcarpeta: string): Integer;
var
  LExtensiones: TArray<string>;
  LMotor: TMotorIndexador;
begin
  SetLength(LExtensiones, 2);
  LExtensiones[0] := 'md';
  LExtensiones[1] := 'txt';
  Result := TRepositorioTrabajos.Crear(FConexion, ANombre, TPath.Combine(FRaiz, ASubcarpeta), LExtensiones, [],
    1024 * 1024);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, Result));
  finally
    LMotor.Free;
  end;
end;

function TTestsEntidades.ContarSql(const ASql: string): Integer;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.Open(ASql);
    Result := LConsulta.Fields[0].AsInteger;
    LConsulta.Close;
  finally
    LConsulta.Free;
  end;
end;

/// <summary>Escribe un archivo bajo la raíz de la prueba, creando su carpeta.</summary>
procedure TTestsEntidades.Escribir(const ARelativa, AContenido: string);
var
  LRuta: string;
begin
  LRuta := TPath.Combine(FRaiz, ARelativa);
  TDirectory.CreateDirectory(TPath.GetDirectoryName(LRuta));
  TFile.WriteAllText(LRuta, AContenido, TEncoding.UTF8);
end;

procedure TTestsEntidades.Interpretar_LeeElJsonRodeadoDeTexto;
var
  LResultado: TExtraccionEntidades;
begin
  Assert.IsTrue(TExtractorEntidades.Interpretar('Claro, aquí tienes:' + sLineBreak + RespuestaAda + sLineBreak +
    'Espero que sirva.', LResultado));
  Assert.AreEqual(2, Integer(Length(LResultado.Entidades)));
  Assert.AreEqual('Ada Lovelace', LResultado.Entidades[0].Nombre);
  Assert.AreEqual('persona', LResultado.Entidades[0].Tipo);
  Assert.AreEqual(1, Integer(Length(LResultado.Relaciones)));
  Assert.AreEqual('programó', LResultado.Relaciones[0].Relacion);
end;

procedure TTestsEntidades.Interpretar_SinJsonDevuelveFalso;
var
  LResultado: TExtraccionEntidades;
begin
  Assert.IsFalse(TExtractorEntidades.Interpretar('No he encontrado nada que extraer.', LResultado));
  Assert.IsFalse(TExtractorEntidades.Interpretar('{ esto no es json', LResultado));
end;

procedure TTestsEntidades.Interpretar_DescartaRelacionesIncompletas;
var
  LResultado: TExtraccionEntidades;
begin
  Assert.IsTrue(TExtractorEntidades.Interpretar('{"entidades":[{"nombre":"  ","tipo":"persona"}],' +
    '"relaciones":[{"origen":"A","relacion":"usa","destino":""},{"origen":"A","relacion":"usa","destino":"B"}]}',
    LResultado));
  Assert.AreEqual(0, Integer(Length(LResultado.Entidades)), 'sin nombre no hay entidad');
  Assert.AreEqual(1, Integer(Length(LResultado.Relaciones)), 'solo la relación con los dos extremos');
end;

procedure TTestsEntidades.Interpretar_LimitaElNumeroDeEntidades;
var
  LJson: TStringBuilder;
  LResultado: TExtraccionEntidades;
  I: Integer;
begin
  LJson := TStringBuilder.Create;
  try
    LJson.Append('{"entidades":[');
    for I := 1 to TExtractorEntidades.MaxEntidades + 10 do
    begin
      if I > 1 then
        LJson.Append(',');
      LJson.Append('{"nombre":"Entidad ').Append(IntToStr(I)).Append('","tipo":"concepto"}');
    end;
    LJson.Append(']}');
    Assert.IsTrue(TExtractorEntidades.Interpretar(LJson.ToString, LResultado));
    Assert.AreEqual(TExtractorEntidades.MaxEntidades, Integer(Length(LResultado.Entidades)));
  finally
    LJson.Free;
  end;
end;

procedure TTestsEntidades.Generar_ExtraeGuardaYNoRepiteSinCambios;
var
  LChat: IProveedorChat;
  LTrabajo: Integer;
begin
  Escribir('docs\notas.md', '# Notas' + sLineBreak + 'Ada Lovelace programó el Motor Analítico.' + sLineBreak);
  LTrabajo := Indexar('docs', 'docs');
  LChat := TProveedorChatFalso.Create(RespuestaAda);

  Assert.AreEqual(1, TExtractorEntidades.Generar(FConexion, LChat, LTrabajo, nil), 'un documento');
  Assert.AreEqual(2, ContarSql('SELECT COUNT(*) FROM entidades'));
  Assert.AreEqual(1, ContarSql('SELECT COUNT(*) FROM entidades_relaciones'));
  Assert.AreEqual(0, TExtractorEntidades.Generar(FConexion, LChat, LTrabajo, nil), 'segunda pasada: nada que hacer');
end;

procedure TTestsEntidades.Generar_VuelveAExtraerSiCambiaElHash;
var
  LChat: IProveedorChat;
  LTrabajo: Integer;
begin
  Escribir('hash\notas.txt', 'Ada Lovelace');
  LTrabajo := Indexar('hash', 'hash');
  LChat := TProveedorChatFalso.Create(RespuestaAda);
  Assert.AreEqual(1, TExtractorEntidades.Generar(FConexion, LChat, LTrabajo, nil));

  // Un cambio en el archivo cambia su hash: la extracción se rehace y sustituye a la anterior.
  FConexion.ExecSQL('UPDATE archivos SET hash = ''otro'' WHERE trabajo_id = ?', [LTrabajo]);
  Assert.AreEqual(1, TExtractorEntidades.Generar(FConexion, LChat, LTrabajo, nil));
  Assert.AreEqual(2, ContarSql('SELECT COUNT(*) FROM entidades'), 'sin duplicar las entidades');
end;

procedure TTestsEntidades.Buscar_Y_Relaciones_DevuelvenLoGuardado;
var
  LChat: IProveedorChat;
  LEntidades: TArray<TEntidadEncontrada>;
  LRelaciones: TArray<TRelacionEntidad>;
  LTrabajo: Integer;
begin
  Escribir('busca\informe.md', 'Ada Lovelace');
  LTrabajo := Indexar('busca', 'busca');
  LChat := TProveedorChatFalso.Create(RespuestaAda);
  TExtractorEntidades.Generar(FConexion, LChat, LTrabajo, nil);

  LEntidades := TEntidades.Buscar('ADA');
  Assert.AreEqual(1, Integer(Length(LEntidades)), 'sin distinguir mayúsculas');
  Assert.AreEqual('Ada Lovelace', LEntidades[0].Nombre);
  Assert.AreEqual('persona', LEntidades[0].Tipo);
  Assert.IsTrue(Pos('informe.md', LEntidades[0].Ruta) > 0);

  LRelaciones := TEntidades.Relaciones(LEntidades[0].Id);
  Assert.AreEqual(1, Integer(Length(LRelaciones)));
  Assert.IsTrue(LRelaciones[0].Saliente, 'Ada es el origen');
  Assert.AreEqual('Motor Analítico', LRelaciones[0].Otra);
end;

procedure TTestsEntidades.Troceo_CortaEnSaltoDeLineaYSolapa;
var
  LTexto, LTrozo: string;
  LSiguiente: Integer;
begin
  // Líneas de 99 caracteres: el corte debe caer en un salto de línea, y el siguiente trozo empieza antes del final.
  LTexto := '';
  while Length(LTexto) < 9000 do
    LTexto := LTexto + StringOfChar('x', 99) + sLineBreak;
  LTrozo := TExtractorEntidades.Troceo(LTexto, 1, LSiguiente);
  Assert.IsTrue(Length(LTrozo) <= TExtractorEntidades.MaxTextoPeticion, 'no pasa del tope');
  Assert.IsTrue(LTrozo.EndsWith(sLineBreak), 'corta en un salto de línea');
  Assert.IsTrue(LSiguiente <= Length(LTrozo) + 1, 'el siguiente trozo solapa con este');
  Assert.IsTrue(LSiguiente > 1, 'avanza');
end;

procedure TTestsEntidades.Troceo_CubreTodoElTexto;
var
  LTexto: string;
  LInicio, LSiguiente, LVeces: Integer;
  LCubierto: Boolean;
begin
  LTexto := '';
  while Length(LTexto) < 20000 do
    LTexto := LTexto + 'linea de prueba ' + IntToStr(Length(LTexto)) + sLineBreak;
  LInicio := 1;
  LVeces := 0;
  LCubierto := False;
  // Cada trozo empieza donde acaba el anterior menos el solape: el texto debe quedar cubierto hasta el final.
  while (LInicio <= Length(LTexto)) and (LVeces < 100) do
  begin
    TExtractorEntidades.Troceo(LTexto, LInicio, LSiguiente);
    Inc(LVeces);
    if LSiguiente > Length(LTexto) then
      LCubierto := True;
    LInicio := LSiguiente;
  end;
  Assert.IsTrue(LCubierto, 'los trozos llegan hasta el final del texto');
  Assert.IsTrue(LVeces < 100, 'no da vueltas sin avanzar');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsEntidades);

end.
