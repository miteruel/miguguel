// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Formulario;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsFormulario = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    procedure Escribir(const ARuta, AContenido: string);
    procedure IndexarCarpeta(const ANombre: string; const AExtensiones: TArray<string>);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure ElRegistroUsaElAnalizadorDeFormularios;
    [Test] procedure RaizComponentesYEventos;
    [Test] procedure LosDatosHexadecimalesNoSeIndexan;
    [Test] procedure ListasYColeccionesNoRompenLaEstructura;
    [Test] procedure LosEventosSeGuardanComoReferencias;
    [Test] procedure FormularioTruncadoSeCierraAlFinal;
    [Test] procedure UnFormularioBinarioDanadoSeIgnora;
    [Test] procedure ElManejadorEnlazaElFormularioConElCodigo;
    [Test] procedure SinDeclaracionesElManejadorSaleEnElFormulario;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Consulta,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor,
  MiGuguel.Parsers.Interfaz;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;

  FormularioEjemplo =
    'object FormCliente: TFormCliente' + sLineBreak +                           // 1
    '  Left = 0' + sLineBreak +                                                 // 2
    '  Caption = ''Cliente''' + sLineBreak +                                    // 3
    '  OnCreate = FormCreate' + sLineBreak +                                    // 4
    '  object BotonGuardar: TButton' + sLineBreak +                             // 5
    '    Caption = ''Guardar''' + sLineBreak +                                  // 6
    '    OnClick = BotonGuardarClick' + sLineBreak +                            // 7
    '  end' + sLineBreak +                                                      // 8
    '  object Logo: TImage' + sLineBreak +                                      // 9
    '    Picture.Data = {' + sLineBreak +                                       // 10
    '      0A544A5045474FFF00AABBCC' + sLineBreak +                             // 11
    '      FF00112233}' + sLineBreak +                                          // 12
    '  end' + sLineBreak +                                                      // 13
    '  object Lista: TListBox' + sLineBreak +                                   // 14
    '    Items.Strings = (' + sLineBreak +                                      // 15
    '      ''object Falso: TFalso''' + sLineBreak +                             // 16
    '      ''OnClick = NoEsUnEvento'')' + sLineBreak +                          // 17
    '    OnDblClick = ListaDblClick' + sLineBreak +                             // 18
    '  end' + sLineBreak +                                                      // 19
    '  object Rejilla: TListView' + sLineBreak +                                // 20
    '    Columns = <' + sLineBreak +                                            // 21
    '      item' + sLineBreak +                                                 // 22
    '        Width = 100' + sLineBreak +                                        // 23
    '      end' + sLineBreak +                                                  // 24
    '      item' + sLineBreak +                                                 // 25
    '        Width = 50' + sLineBreak +                                         // 26
    '      end>' + sLineBreak +                                                 // 27
    '  end' + sLineBreak +                                                      // 28
    '  object Etiqueta: TLabel' + sLineBreak +                                  // 29
    '    OnClick = nil' + sLineBreak +                                          // 30
    '  end' + sLineBreak +                                                      // 31
    'end';                                                                      // 32

procedure TTestsFormulario.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-dfm-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsFormulario.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsFormulario.Escribir(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
end;

procedure TTestsFormulario.IndexarCarpeta(const ANombre: string; const AExtensiones: TArray<string>);
var
  LMotor: TMotorIndexador;
  LId: Integer;
begin
  LId := TRepositorioTrabajos.Crear(FConexion, ANombre, TPath.Combine(FRaiz, ANombre), AExtensiones, [], MegaByte);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, LId));
  finally
    LMotor.Free;
  end;
end;

procedure TTestsFormulario.ElRegistroUsaElAnalizadorDeFormularios;
begin
  Assert.IsTrue(FRegistro.TieneAnalizador('dfm'));
  Assert.IsTrue(FRegistro.TieneAnalizador('FMX'));
end;

procedure TTestsFormulario.RaizComponentesYEventos;
var
  LAnalisis: TResultadoAnalisis;
  LSimbolo: TSimboloAnalizado;
  LRaiz, LBoton, LManejador: Boolean;
begin
  LAnalisis := FRegistro.Obtener('dfm').Analizar(FormularioEjemplo);
  LRaiz := False;
  LBoton := False;
  LManejador := False;
  for LSimbolo in LAnalisis.Simbolos do
  begin
    if (LSimbolo.Tipo = 'clase') and (LSimbolo.Nombre = 'TFormCliente') then
    begin
      LRaiz := True;
      Assert.AreEqual(1, LSimbolo.LineaInicio);
      Assert.AreEqual(32, LSimbolo.LineaFin);
      Assert.AreEqual('FormCliente: TFormCliente', LSimbolo.Firma);
    end;
    if (LSimbolo.Tipo = 'property') and (LSimbolo.Nombre = 'BotonGuardar') then
    begin
      LBoton := True;
      Assert.AreEqual('TFormCliente', LSimbolo.Padre);
      Assert.AreEqual('TButton', LSimbolo.Firma);
      Assert.AreEqual(5, LSimbolo.LineaInicio);
      Assert.AreEqual(8, LSimbolo.LineaFin);
    end;
    if (LSimbolo.Tipo = 'procedure') and (LSimbolo.Nombre = 'BotonGuardarClick') then
    begin
      LManejador := True;
      Assert.AreEqual('TFormCliente', LSimbolo.Padre);
      Assert.AreEqual('OnClick de BotonGuardar', LSimbolo.Firma);
      Assert.AreEqual(7, LSimbolo.LineaInicio);
    end;
  end;
  Assert.IsTrue(LRaiz, 'objeto raíz');
  Assert.IsTrue(LBoton, 'componente');
  Assert.IsTrue(LManejador, 'manejador de evento');
  Assert.AreEqual(1, Integer(Length(LAnalisis.Fragmentos)), 'un fragmento por formulario');
end;

procedure TTestsFormulario.LosDatosHexadecimalesNoSeIndexan;
var
  LAnalisis: TResultadoAnalisis;
begin
  LAnalisis := FRegistro.Obtener('dfm').Analizar(FormularioEjemplo);
  Assert.AreEqual('', Trim(LAnalisis.Lineas[10].Texto), 'línea 11: datos hexadecimales');
  Assert.AreEqual('', Trim(LAnalisis.Lineas[11].Texto), 'línea 12: datos hexadecimales');
  Assert.IsFalse(LAnalisis.Fragmentos[0].Texto.Contains('0A544A'), 'tampoco en el fragmento');
  Assert.IsTrue(LAnalisis.Fragmentos[0].Texto.Contains('BotonGuardar'));
end;

procedure TTestsFormulario.ListasYColeccionesNoRompenLaEstructura;
var
  LAnalisis: TResultadoAnalisis;
  LSimbolo: TSimboloAnalizado;
begin
  LAnalisis := FRegistro.Obtener('dfm').Analizar(FormularioEjemplo);
  for LSimbolo in LAnalisis.Simbolos do
  begin
    Assert.AreNotEqual('Falso', LSimbolo.Nombre, 'un objeto dentro de una lista de cadenas no es un componente');
    Assert.AreNotEqual('NoEsUnEvento', LSimbolo.Nombre);
    Assert.AreNotEqual('nil', LSimbolo.Nombre, 'OnClick = nil no es un manejador');
    if LSimbolo.Nombre = 'Rejilla' then
    begin
      Assert.AreEqual(20, LSimbolo.LineaInicio);
      Assert.AreEqual(28, LSimbolo.LineaFin, 'los item...end no cierran el componente');
    end;
    if LSimbolo.Nombre = 'Etiqueta' then
      Assert.AreEqual(31, LSimbolo.LineaFin);
    if LSimbolo.Nombre = 'ListaDblClick' then
      Assert.AreEqual('OnDblClick de Lista', LSimbolo.Firma);
  end;
end;

procedure TTestsFormulario.LosEventosSeGuardanComoReferencias;
var
  LAnalisis: TResultadoAnalisis;
  LReferencia: TReferenciaAnalizada;
  LEncontrada: Boolean;
begin
  LAnalisis := FRegistro.Obtener('dfm').Analizar(FormularioEjemplo);
  LEncontrada := False;
  for LReferencia in LAnalisis.Referencias do
    if (LReferencia.Nombre = 'botonguardarclick') and (LReferencia.Linea = 7) then
      LEncontrada := True;
  Assert.IsTrue(LEncontrada);
end;

procedure TTestsFormulario.FormularioTruncadoSeCierraAlFinal;
var
  LAnalisis: TResultadoAnalisis;
begin
  LAnalisis := FRegistro.Obtener('dfm').Analizar('object F: TF' + sLineBreak + '  object B: TButton' + sLineBreak +
    '    OnClick = BClick');
  Assert.AreEqual(1, Integer(Length(LAnalisis.Fragmentos)));
  Assert.AreEqual(3, LAnalisis.Simbolos[0].LineaFin);
end;

procedure TTestsFormulario.UnFormularioBinarioDanadoSeIgnora;
var
  LBytes: TBytes;
  LConsulta: TFDQuery;
begin
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'bin'));
  LBytes := [Ord('T'), Ord('P'), Ord('F'), Ord('0'), 0, 5, 0, 0, 1, 2, 0, 0, 0, 7];
  TFile.WriteAllBytes(TPath.Combine(FRaiz, 'bin\f.dfm'), LBytes);
  IndexarCarpeta('bin', ['dfm']);
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.Open('SELECT COUNT(*) FROM archivos');
    // Firma de formulario binario, pero el resto es basura: no se puede pasar a texto y sigue sin indexarse. Un formulario
    // binario bueno sí se indexa (MiGuguel.Tests.Referencias, UnFormularioBinarioSeIndexaPasadoATextoYNoSeRelee).
    Assert.AreEqual(Int64(0), LConsulta.Fields[0].AsLargeInt, 'el .dfm binario dañado no se indexa');
    LConsulta.Close;
  finally
    LConsulta.Free;
  end;
end;

procedure TTestsFormulario.SinDeclaracionesElManejadorSaleEnElFormulario;
var
  LTotal: Integer;
  LArchivos: TArray<TArchivoEncontrado>;
begin
  // Sin declaraciones (find_usages), el .pas que solo declara e implementa el manejador no es un uso; el enganche del
  // .dfm sí, aunque su analizador lo anote también como símbolo.
  Escribir(TPath.Combine(FRaiz, 'mix\cliente.dfm'), FormularioEjemplo);
  Escribir(TPath.Combine(FRaiz, 'mix\cliente.pas'), 'unit Cliente;' + sLineBreak + 'interface' + sLineBreak +
    'type TFormCliente = class' + sLineBreak + '  procedure BotonGuardarClick(Sender: TObject);' + sLineBreak + 'end;' +
    sLineBreak + 'implementation' + sLineBreak + 'procedure TFormCliente.BotonGuardarClick(Sender: TObject);' +
    sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + 'end.');
  IndexarCarpeta('mix', ['pas', 'dfm']);

  LArchivos := TBuscador.Usos('BotonGuardarClick', TParserConsulta.Analizar(''), 1, LTotal, 0, True);
  Assert.AreEqual(1, LTotal);
  Assert.AreEqual('dfm', LArchivos[0].Extension);
  Assert.AreEqual(1, Integer(Length(LArchivos[0].Lineas)));
end;

procedure TTestsFormulario.ElManejadorEnlazaElFormularioConElCodigo;
var
  LTotal: Integer;
  LArchivos: TArray<TArchivoEncontrado>;
  LTipos: string;
  LArchivo: TArchivoEncontrado;
begin
  Escribir(TPath.Combine(FRaiz, 'mix\cliente.dfm'), FormularioEjemplo);
  Escribir(TPath.Combine(FRaiz, 'mix\cliente.pas'), 'unit Cliente;' + sLineBreak + 'interface' + sLineBreak +
    'type TFormCliente = class' + sLineBreak + '  procedure BotonGuardarClick(Sender: TObject);' + sLineBreak + 'end;' +
    sLineBreak + 'implementation' + sLineBreak + 'procedure TFormCliente.BotonGuardarClick(Sender: TObject);' +
    sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + 'end.');
  IndexarCarpeta('mix', ['pas', 'dfm']);

  // «Usos» del manejador: aparece en el .pas y en el .dfm.
  LArchivos := TBuscador.Usos('BotonGuardarClick', TParserConsulta.Analizar(''), 1, LTotal);
  Assert.AreEqual(2, LTotal);
  LTipos := '';
  for LArchivo in LArchivos do
    LTipos := LTipos + LArchivo.Extension + ' ';
  Assert.IsTrue(LTipos.Contains('dfm'), LTipos);
  Assert.IsTrue(LTipos.Contains('pas'), LTipos);

  // La búsqueda por símbolo también encuentra el manejador en ambos.
  TBuscador.Archivos(TParserConsulta.Analizar('sym:BotonGuardarClick'), 1, LTotal);
  Assert.AreEqual(2, LTotal);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsFormulario);

end.
