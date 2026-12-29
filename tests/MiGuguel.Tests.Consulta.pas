// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Consulta;

// Consultas sobre CSV: validación de la respuesta del modelo contra el perfil, ejecución (agrupación, filtros, operaciones)
// y la respuesta completa con un proveedor falso. Sin Ollama ni disco.

interface

uses
  DUnitX.TestFramework,
  MiGuguel.Estructuras.Consulta,
  MiGuguel.Estructuras.Perfil,
  MiGuguel.Semantica.Interfaces;

type
  /// <summary>Proveedor falso con respuesta JSON: devuelve el JSON y el texto que se le piden.</summary>
  TProveedorFalsoJson = class(TInterfacedObject, IProveedorChat, IProveedorChatJson)
  strict private
    FJson: string;
    FTexto: string;
  public
    constructor Create(const AJson, ATexto: string);
    function NombreModelo: string;
    function Responder(const ASistema, APregunta: string): string;
    function ResponderJson(const ASistema, APregunta, AEsquemaJson: string): string;
  end;

  /// <summary>Proveedor sin respuesta JSON (como MakerAI en esta versión): debe rechazarse con un mensaje claro.</summary>
  TProveedorFalsoTexto = class(TInterfacedObject, IProveedorChat)
  public
    function NombreModelo: string;
    function Responder(const ASistema, APregunta: string): string;
  end;

  [TestFixture]
  TTestsConsultaCsv = class
  strict private
    function Perfil: TInformePerfil;
    function Cabecera: TArray<string>;
    function Datos: TArray<TArray<string>>;
  public
    [Test] procedure ParsearAceptaUnaConsultaValida;
    [Test] procedure ParsearRechazaColumnasInexistentesYNoNumericas;
    [Test] procedure ParsearRechazaOperacionesYJsonRotos;
    [Test] procedure SumaAgrupadaOrdenadaDelMayorAlMenor;
    [Test] procedure ContarConFiltroIgual;
    [Test] procedure MediaSinAgruparDaUnaFila;
    [Test] procedure DescribeLaConsulta;
    [Test] procedure RespuestaCompletaConProveedorJson;
    [Test] procedure RechazaUnProveedorSinRespuestaJson;
    [Test] procedure ConsultaInvalidaDaMotivoYNoTabla;
    [Test] procedure LanzarYEsperarElResultado;
    [Test] procedure FiltroDeFechasEnDosFormatos;
    [Test] procedure FiltroDeFechaRechazaUnValorQueNoEsFecha;
  end;

implementation

uses
  System.Classes,
  System.SysUtils,
  MiGuguel.Estructuras.Preguntas,
  System.StrUtils;

const
  TextoCsv =
    'Region,Ventas,Anio' + #10 +
    'N,10,2024' + #10 +
    'S,5,2024' + #10 +
    'N,7,2023' + #10 +
    'S,1,2023' + #10 +
    'N,3,2024' + #10 +
    'S,2,2024';

constructor TProveedorFalsoJson.Create(const AJson, ATexto: string);
begin
  inherited Create;
  FJson := AJson;
  FTexto := ATexto;
end;

function TProveedorFalsoJson.NombreModelo: string;
begin
  Result := 'falso';
end;

function TProveedorFalsoJson.Responder(const ASistema, APregunta: string): string;
begin
  Result := FTexto;
end;

function TProveedorFalsoJson.ResponderJson(const ASistema, APregunta, AEsquemaJson: string): string;
begin
  Result := FJson;
end;

function TProveedorFalsoTexto.NombreModelo: string;
begin
  Result := 'solo texto';
end;

function TProveedorFalsoTexto.Responder(const ASistema, APregunta: string): string;
begin
  Result := 'no';
end;

function TTestsConsultaCsv.Perfil: TInformePerfil;
begin
  Result := TPerfilCsv.Analizar(TextoCsv);
end;

function TTestsConsultaCsv.Cabecera: TArray<string>;
var
  LTruncado: Boolean;
  LFilas: TArray<TArray<string>>;
begin
  LFilas := TPerfilCsv.Filas(TextoCsv, ',', 1000, LTruncado);
  Result := LFilas[0];
end;

function TTestsConsultaCsv.Datos: TArray<TArray<string>>;
var
  LTruncado: Boolean;
  LFilas: TArray<TArray<string>>;
begin
  LFilas := TPerfilCsv.Filas(TextoCsv, ',', 1000, LTruncado);
  Result := Copy(LFilas, 1, Length(LFilas) - 1);
end;

procedure TTestsConsultaCsv.ParsearAceptaUnaConsultaValida;
var
  LConsulta: TConsultaCsv;
  LError: string;
begin
  Assert.IsTrue(TConsultasCsv.Parsear(
    '{"operacion":"sumar","columna":"Ventas","agrupar_por":"Region","filtro_columna":"","filtro_operador":"","filtro_valor":""}',
    Perfil, LConsulta, LError), LError);
  Assert.AreEqual('sumar', LConsulta.Operacion);
  Assert.AreEqual('Ventas', LConsulta.Columna);
  Assert.AreEqual('Region', LConsulta.AgruparPor);
end;

procedure TTestsConsultaCsv.ParsearRechazaColumnasInexistentesYNoNumericas;
var
  LConsulta: TConsultaCsv;
  LError: string;
begin
  Assert.IsFalse(TConsultasCsv.Parsear('{"operacion":"sumar","columna":"Precio","agrupar_por":"","filtro_columna":"",' +
    '"filtro_operador":"","filtro_valor":""}', Perfil, LConsulta, LError));
  Assert.IsTrue(ContainsText(LError, 'no existe'), 'columna inexistente: ' + LError);

  Assert.IsFalse(TConsultasCsv.Parsear('{"operacion":"sumar","columna":"Region","agrupar_por":"","filtro_columna":"",' +
    '"filtro_operador":"","filtro_valor":""}', Perfil, LConsulta, LError));
  Assert.IsTrue(ContainsText(LError, 'no es numérica'), 'columna no numérica: ' + LError);
end;

procedure TTestsConsultaCsv.ParsearRechazaOperacionesYJsonRotos;
var
  LConsulta: TConsultaCsv;
  LError: string;
begin
  Assert.IsFalse(TConsultasCsv.Parsear('{"operacion":"borrar","columna":"","agrupar_por":"","filtro_columna":"",' +
    '"filtro_operador":"","filtro_valor":""}', Perfil, LConsulta, LError));
  Assert.IsTrue(ContainsText(LError, 'operación no válida'), LError);

  Assert.IsFalse(TConsultasCsv.Parsear('esto no es json', Perfil, LConsulta, LError));
  Assert.IsFalse(LError = '', 'debe dar motivo');
end;

procedure TTestsConsultaCsv.SumaAgrupadaOrdenadaDelMayorAlMenor;
var
  LConsulta: TConsultaCsv;
  LTabla: TTablaCsv;
  LError: string;
begin
  Assert.IsTrue(TConsultasCsv.Parsear('{"operacion":"sumar","columna":"Ventas","agrupar_por":"Region","filtro_columna":"",' +
    '"filtro_operador":"","filtro_valor":""}', Perfil, LConsulta, LError), LError);
  LTabla := TConsultasCsv.Ejecutar(Cabecera, Datos, LConsulta);
  Assert.AreEqual(2, Integer(Length(LTabla.Filas)), 'dos regiones');
  Assert.AreEqual('N', LTabla.Filas[0][0], 'Norte primero: 20 frente a 8');
  Assert.AreEqual('20', LTabla.Filas[0][1]);
  Assert.AreEqual('S', LTabla.Filas[1][0]);
  Assert.AreEqual('8', LTabla.Filas[1][1]);
  Assert.AreEqual('suma de Ventas', LTabla.Columnas[1]);
end;

procedure TTestsConsultaCsv.ContarConFiltroIgual;
var
  LConsulta: TConsultaCsv;
  LTabla: TTablaCsv;
  LError: string;
begin
  Assert.IsTrue(TConsultasCsv.Parsear('{"operacion":"contar","columna":"","agrupar_por":"","filtro_columna":"Anio",' +
    '"filtro_operador":"igual","filtro_valor":"2024"}', Perfil, LConsulta, LError), LError);
  LTabla := TConsultasCsv.Ejecutar(Cabecera, Datos, LConsulta);
  Assert.AreEqual(1, Integer(Length(LTabla.Filas)), 'un solo total');
  Assert.AreEqual('4', LTabla.Filas[0][1], 'cuatro filas de 2024');
end;

procedure TTestsConsultaCsv.MediaSinAgruparDaUnaFila;
var
  LConsulta: TConsultaCsv;
  LTabla: TTablaCsv;
  LError: string;
begin
  Assert.IsTrue(TConsultasCsv.Parsear('{"operacion":"media","columna":"Ventas","agrupar_por":"","filtro_columna":"",' +
    '"filtro_operador":"","filtro_valor":""}', Perfil, LConsulta, LError), LError);
  LTabla := TConsultasCsv.Ejecutar(Cabecera, Datos, LConsulta);
  Assert.AreEqual('todas las filas', LTabla.Filas[0][0]);
  Assert.AreEqual('4.6667', LTabla.Filas[0][1], '28 entre 6 filas');
end;

procedure TTestsConsultaCsv.DescribeLaConsulta;
var
  LConsulta: TConsultaCsv;
  LError: string;
begin
  Assert.IsTrue(TConsultasCsv.Parsear('{"operacion":"sumar","columna":"Ventas","agrupar_por":"Region","filtro_columna":"Anio",' +
    '"filtro_operador":"igual","filtro_valor":"2024"}', Perfil, LConsulta, LError), LError);
  Assert.IsTrue(ContainsText(TConsultasCsv.Describir(LConsulta), 'suma de Ventas'));
  Assert.IsTrue(ContainsText(TConsultasCsv.Describir(LConsulta), 'agrupado por Region'));
end;

procedure TTestsConsultaCsv.RespuestaCompletaConProveedorJson;
var
  LProveedor: IProveedorChat;
  LRespuesta: TRespuestaCsv;
begin
  LProveedor := TProveedorFalsoJson.Create(
    '{"operacion":"sumar","columna":"Ventas","agrupar_por":"Region","filtro_columna":"","filtro_operador":"","filtro_valor":""}',
    'Norte vende más.');
  LRespuesta := TPreguntasCsv.Responder(LProveedor, Perfil, Cabecera, Datos, 'qué región vende más');
  Assert.AreEqual('', LRespuesta.Error, LRespuesta.Error);
  Assert.AreEqual('Norte vende más.', LRespuesta.Narrativa);
  Assert.AreEqual(2, Integer(Length(LRespuesta.Tabla.Filas)));
  Assert.IsTrue(ContainsText(LRespuesta.Consulta, 'suma de Ventas'));
end;

procedure TTestsConsultaCsv.RechazaUnProveedorSinRespuestaJson;
var
  LProveedor: IProveedorChat;
  LRespuesta: TRespuestaCsv;
begin
  LProveedor := TProveedorFalsoTexto.Create;
  LRespuesta := TPreguntasCsv.Responder(LProveedor, Perfil, Cabecera, Datos, 'algo');
  Assert.IsTrue(ContainsText(LRespuesta.Error, 'Ollama'), LRespuesta.Error);
end;

procedure TTestsConsultaCsv.ConsultaInvalidaDaMotivoYNoTabla;
var
  LProveedor: IProveedorChat;
  LRespuesta: TRespuestaCsv;
begin
  LProveedor := TProveedorFalsoJson.Create('{"operacion":"sumar","columna":"Inventado"}', 'no');
  LRespuesta := TPreguntasCsv.Responder(LProveedor, Perfil, Cabecera, Datos, 'algo raro');
  Assert.IsTrue(ContainsText(LRespuesta.Error, 'no existe'), LRespuesta.Error);
  Assert.AreEqual(0, Integer(Length(LRespuesta.Tabla.Filas)), 'sin tabla si la consulta no vale');
end;

procedure TTestsConsultaCsv.LanzarYEsperarElResultado;
var
  LProveedor: IProveedorChat;
  LId: string;
  LRespuesta: TRespuestaCsv;
  LEstado: TEstadoTrabajoCsv;
  LVuelta: Integer;
begin
  LProveedor := TProveedorFalsoJson.Create(
    '{"operacion":"contar","columna":"","agrupar_por":"","filtro_columna":"","filtro_operador":"","filtro_valor":""}', 'Hay seis.');
  LId := TPreguntasCsv.Lanzar(LProveedor, Perfil, Cabecera, Datos, 'cuántas filas');
  LEstado := TPreguntasCsv.Estado(LId, LRespuesta);
  for LVuelta := 1 to 100 do
  begin
    if LEstado = etTerminado then
      Break;
    TThread.Sleep(50);
    LEstado := TPreguntasCsv.Estado(LId, LRespuesta);
  end;
  Assert.AreEqual(Ord(etTerminado), Ord(LEstado), 'el trabajo debe terminar');
  Assert.AreEqual('6', LRespuesta.Tabla.Filas[0][1], 'seis filas');
  Assert.AreEqual(Ord(etNoExiste), Ord(TPreguntasCsv.Estado('no-existe', LRespuesta)));
end;

procedure TTestsConsultaCsv.FiltroDeFechasEnDosFormatos;
var
  LTexto: string;
  LTruncado: Boolean;
  LFilas: TArray<TArray<string>>;
  LPerfil: TInformePerfil;
  LConsulta: TConsultaCsv;
  LTabla: TTablaCsv;
  LError: string;
begin
  LTexto := 'Fecha,Monto' + #10 + '05/01/2024,10' + #10 + '31/12/2023,5' + #10 + '2024-02-01,7';
  LPerfil := TPerfilCsv.Analizar(LTexto);
  LFilas := TPerfilCsv.Filas(LTexto, ',', 1000, LTruncado);
  Assert.AreEqual('fecha', LPerfil.Perfiles[0].Tipo, 'la columna Fecha se reconoce como fecha');
  // Después del 1 de enero de 2024: 05/01/2024 (10) y 2024-02-01 (7). El 31/12/2023 queda fuera.
  Assert.IsTrue(TConsultasCsv.Parsear('{"operacion":"sumar","columna":"Monto","agrupar_por":"","filtro_columna":"Fecha",' +
    '"filtro_operador":"mayor","filtro_valor":"2024-01-01"}', LPerfil, LConsulta, LError), LError);
  LTabla := TConsultasCsv.Ejecutar(LFilas[0], Copy(LFilas, 1, Length(LFilas) - 1), LConsulta);
  Assert.AreEqual('17', LTabla.Filas[0][1], 'ISO en el filtro');
  Assert.IsTrue(TConsultasCsv.Parsear('{"operacion":"sumar","columna":"Monto","agrupar_por":"","filtro_columna":"Fecha",' +
    '"filtro_operador":"mayor","filtro_valor":"01/01/2024"}', LPerfil, LConsulta, LError), LError);
  LTabla := TConsultasCsv.Ejecutar(LFilas[0], Copy(LFilas, 1, Length(LFilas) - 1), LConsulta);
  Assert.AreEqual('17', LTabla.Filas[0][1], 'dd/mm/aaaa en el filtro da el mismo resultado');
end;

procedure TTestsConsultaCsv.FiltroDeFechaRechazaUnValorQueNoEsFecha;
var
  LTexto: string;
  LPerfil: TInformePerfil;
  LConsulta: TConsultaCsv;
  LError: string;
begin
  LTexto := 'Fecha,Monto' + #10 + '05/01/2024,10' + #10 + '2024-02-01,7';
  LPerfil := TPerfilCsv.Analizar(LTexto);
  Assert.IsFalse(TConsultasCsv.Parsear('{"operacion":"sumar","columna":"Monto","agrupar_por":"","filtro_columna":"Fecha",' +
    '"filtro_operador":"mayor","filtro_valor":"hoy"}', LPerfil, LConsulta, LError));
  Assert.IsTrue(ContainsText(LError, 'no es una fecha'), LError);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsConsultaCsv);

end.
