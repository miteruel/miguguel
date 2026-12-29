// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.FicherosRaros;

interface

uses
  DUnitX.TestFramework;

type
  /// <summary>
  /// Ficheros raros: vacíos, solo espacios, BOM sueltos, binarios, líneas enormes, finales de línea
  /// mezclados y código sin cerrar. Cada caso debe terminar sin excepción y con un resultado razonable.
  /// </summary>
  [TestFixture]
  TTestsFicherosRaros = class
  strict private
    procedure AfirmarTiempo(const AInicio: Int64; AMaximoMs: Int64; const AMensaje: string);
  public
    [Test] procedure DetectorTextoVacio;
    [Test] procedure DetectorSoloEspacios;
    [Test] procedure DetectorSoloBomUtf8;
    [Test] procedure DetectorBomSeguidoDeAnsiNoLanzaExcepcion;
    [Test] procedure DetectorBomSeguidoDeUtf8ValidoSigueSiendoUtf8Bom;
    [Test] procedure DetectorUtf16ConBom;
    [Test] procedure DetectorAnsiConAcentos;
    [Test] procedure DetectorBytesBinariosConCeros;
    [Test] procedure DetectorFormularioBinarioSoloSeLeeComoTextoAlLeer;
    [Test] procedure DetectorFormularioBinarioDanadoSigueSiendoBinario;
    [Test] procedure DetectorUnaLineaDeUnMegaSinSaltos;
    [Test] procedure DetectorCincuentaMilLineasCortas;
    [Test] procedure AnalizadorPascalTextoVacio;
    [Test] procedure AnalizadorPascalSoloEspacios;
    [Test] procedure AnalizadorPascalUnaLineaDeUnMegaSinSaltos;
    [Test] procedure AnalizadorPascalCincuentaMilLineasCortas;
    [Test] procedure AnalizadorPascalFinDeLineaSoloCr;
    [Test] procedure AnalizadorPascalMezclaCrLfYLf;
    [Test] procedure AnalizadorPascalComentarioSinCerrar;
    [Test] procedure AnalizadorPascalCadenaSinCerrar;
  end;

implementation

uses
  System.Classes,
  System.Diagnostics,
  System.SysUtils,
  MiGuguel.Indexador.Codificacion,
  MiGuguel.Parsers.Interfaz,
  MiGuguel.Parsers.Pascal;

const
  // Límite generoso: la prueba cuida que no se cuelgue, no que sea rápida.
  MaximoMs = 20000;
  MegaByte = 1024 * 1024;

function BytesDe(const AValores: array of Byte): TBytes;
var
  I: Integer;
begin
  SetLength(Result, Length(AValores));
  for I := 0 to Integer(High(AValores)) do
    Result[I] := AValores[I];
end;

const
  FormularioDeTexto =
    'object Form1: TForm1'#13#10 +
    '  Caption = ''Hola'''#13#10 +
    '  object Button1: TButton'#13#10 +
    '    OnClick = Button1Click'#13#10 +
    '  end'#13#10 +
    'end'#13#10;

/// <summary>El formulario de texto pasado a binario, como lo guardaba el IDE: con la cabecera de recurso o sin ella.</summary>
function FormularioBinario(AConCabecera: Boolean): TBytes;
var
  LEntrada: TStringStream;
  LSalida: TBytesStream;
begin
  LEntrada := TStringStream.Create(FormularioDeTexto, TEncoding.ASCII);
  LSalida := TBytesStream.Create;
  try
    if AConCabecera then
      ObjectTextToResource(LEntrada, LSalida)
    else
      ObjectTextToBinary(LEntrada, LSalida);
    Result := Copy(LSalida.Bytes, 0, LSalida.Size);
  finally
    LSalida.Free;
    LEntrada.Free;
  end;
end;

function AnalizarPascal(const ATexto: string): TResultadoAnalisis;
var
  LAnalizador: IAnalizadorArchivo;
begin
  LAnalizador := TAnalizadorPascal.Create;
  Result := LAnalizador.Analizar(ATexto);
end;

procedure TTestsFicherosRaros.AfirmarTiempo(const AInicio: Int64; AMaximoMs: Int64; const AMensaje: string);
var
  LTranscurrido: Int64;
begin
  LTranscurrido := (TStopwatch.GetTimeStamp - AInicio) * 1000 div TStopwatch.Frequency;
  Assert.IsTrue(LTranscurrido <= AMaximoMs,
    AMensaje + ': tardó ' + IntToStr(LTranscurrido) + ' ms (límite ' + IntToStr(AMaximoMs) + ')');
end;

procedure TTestsFicherosRaros.DetectorFormularioBinarioSoloSeLeeComoTextoAlLeer;
var
  LBytes: TBytes;
  LTexto: string;
  LConCabecera: Boolean;
begin
  for LConCabecera in [False, True] do
  begin
    LBytes := FormularioBinario(LConCabecera);
    Assert.IsTrue(TDetectorCodificacion.EsFormularioBinario(LBytes), 'reconoce la firma');
    // Quien reescribe archivos (bom_corregir) usa Detectar: tiene que seguir viéndolo binario para no tocarlo.
    Assert.AreEqual(Ord(cdBinario), Ord(TDetectorCodificacion.Detectar(LBytes, LTexto)), 'Detectar no cambia');
    Assert.AreEqual(Ord(cdFormularioBinario), Ord(TDetectorCodificacion.DetectarParaLeer(LBytes, LTexto)));
    Assert.IsTrue(Pos('object Form1: TForm1', LTexto) > 0, 'sale el texto del formulario: ' + Copy(LTexto, 1, 80));
    Assert.IsTrue(Pos('OnClick = Button1Click', LTexto) > 0, 'con sus eventos');
  end;
  Assert.AreEqual('formulario-binario', TDetectorCodificacion.Nombre(cdFormularioBinario));
  // Un texto normal no cambia, y un binario cualquiera tampoco.
  Assert.AreEqual(Ord(cdUtf8), Ord(TDetectorCodificacion.DetectarParaLeer(TEncoding.UTF8.GetBytes(FormularioDeTexto), LTexto)));
  Assert.AreEqual(Ord(cdBinario), Ord(TDetectorCodificacion.DetectarParaLeer(BytesDe([1, 0, 2, 0]), LTexto)));
end;

procedure TTestsFicherosRaros.DetectorFormularioBinarioDanadoSigueSiendoBinario;
var
  LBytes: TBytes;
  LTexto: string;
begin
  LBytes := FormularioBinario(False);
  SetLength(LBytes, 12);
  LBytes[10] := 0;
  Assert.AreEqual(Ord(cdBinario), Ord(TDetectorCodificacion.DetectarParaLeer(LBytes, LTexto)), 'cortado: binario, sin excepción');
  Assert.AreEqual('', LTexto);
end;

procedure TTestsFicherosRaros.DetectorTextoVacio;
var
  LTexto: string;
begin
  Assert.AreEqual(Ord(cdUtf8), Ord(TDetectorCodificacion.Detectar(BytesDe([]), LTexto)));
  Assert.AreEqual('', LTexto);
end;

procedure TTestsFicherosRaros.DetectorSoloEspacios;
var
  LTexto: string;
begin
  Assert.AreEqual(Ord(cdUtf8), Ord(TDetectorCodificacion.Detectar(BytesDe([$20, $20, $0D, $0A, $20]), LTexto)));
  Assert.AreEqual('  ' + #13#10 + ' ', LTexto);
end;

procedure TTestsFicherosRaros.DetectorSoloBomUtf8;
var
  LTexto: string;
begin
  Assert.AreEqual(Ord(cdUtf8Bom), Ord(TDetectorCodificacion.Detectar(BytesDe([$EF, $BB, $BF]), LTexto)));
  Assert.AreEqual('', LTexto, 'el BOM no es texto');
end;

procedure TTestsFicherosRaros.DetectorBomSeguidoDeAnsiNoLanzaExcepcion;
var
  LTexto: string;
begin
  // El caso real de proyecto-a: BOM UTF-8 y, detrás, texto en Windows-1252 ('año' y un byte 0x81 sin asignar). Antes
  // lanzaba EEncodingError y el archivo se perdía.
  Assert.AreEqual(Ord(cdAnsi), Ord(TDetectorCodificacion.Detectar(
    BytesDe([$EF, $BB, $BF, $61, $F1, $6F, $20, $81, $20, $E9]), LTexto)));
  Assert.AreEqual(Char($F1), LTexto[2], 'la ñ en ANSI');
  Assert.AreEqual(7, Length(LTexto), 'un carácter por byte, sin el BOM');
end;

procedure TTestsFicherosRaros.DetectorBomSeguidoDeUtf8ValidoSigueSiendoUtf8Bom;
var
  LTexto: string;
begin
  // BOM + 'año' en UTF-8 (ñ = C3 B1).
  Assert.AreEqual(Ord(cdUtf8Bom), Ord(TDetectorCodificacion.Detectar(BytesDe([$EF, $BB, $BF, $61, $C3, $B1, $6F]), LTexto)));
  Assert.AreEqual('año', LTexto);
end;

procedure TTestsFicherosRaros.DetectorUtf16ConBom;
var
  LTexto: string;
begin
  // BOM UTF-16 LE seguido de 'ab' en UTF-16 LE.
  Assert.AreEqual(Ord(cdUtf16Le), Ord(TDetectorCodificacion.Detectar(BytesDe([$FF, $FE, $61, $00, $62, $00]), LTexto)));
  Assert.AreEqual('ab', LTexto);
end;

procedure TTestsFicherosRaros.DetectorAnsiConAcentos;
var
  LTexto: string;
begin
  // 'Ñandú: año, café €' en Windows-1252. Ningún byte de alto valor forma UTF-8 válido.
  Assert.AreEqual(Ord(cdAnsi), Ord(TDetectorCodificacion.Detectar(
    BytesDe([$D1, $61, $6E, $64, $FA, $3A, $20, $61, $F1, $6F, $2C, $20, $63, $61, $66, $E9, $20, $80]), LTexto)));
  Assert.AreEqual('Ñandú: año, café €', LTexto);
end;

procedure TTestsFicherosRaros.DetectorBytesBinariosConCeros;
var
  LTexto: string;
begin
  // Cabecera de un ejecutable (MZ) con ceros: debe marcarse como binario y no devolver texto.
  Assert.AreEqual(Ord(cdBinario), Ord(TDetectorCodificacion.Detectar(
    BytesDe([$4D, $5A, $90, $00, $03, $00, $00, $00, $FF, $00, $B8]), LTexto)));
  Assert.AreEqual('', LTexto);
end;

procedure TTestsFicherosRaros.DetectorUnaLineaDeUnMegaSinSaltos;
var
  LTexto, LDetectado: string;
  LBytes: TBytes;
  LInicio: Int64;
begin
  LTexto := 'unit Gigante; interface var ' + StringOfChar('a', MegaByte) + ': Integer; implementation end.';
  LBytes := TEncoding.UTF8.GetBytes(LTexto);
  LInicio := TStopwatch.GetTimeStamp;
  Assert.AreEqual(Ord(cdUtf8), Ord(TDetectorCodificacion.Detectar(LBytes, LDetectado)));
  AfirmarTiempo(LInicio, MaximoMs, 'detectar una línea de 1 MB');
  Assert.AreEqual(Integer(Length(LTexto)), Integer(Length(LDetectado)));
end;

procedure TTestsFicherosRaros.DetectorCincuentaMilLineasCortas;
var
  LSb: TStringBuilder;
  LTexto, LDetectado: string;
  I: Integer;
  LInicio: Int64;
begin
  LSb := TStringBuilder.Create;
  try
    for I := 1 to 50000 do
      LSb.Append('x').Append(I).Append(#13#10);
    LTexto := LSb.ToString;
  finally
    LSb.Free;
  end;
  LInicio := TStopwatch.GetTimeStamp;
  Assert.AreEqual(Ord(cdUtf8), Ord(TDetectorCodificacion.Detectar(TEncoding.UTF8.GetBytes(LTexto), LDetectado)));
  AfirmarTiempo(LInicio, MaximoMs, 'detectar 50000 líneas');
  Assert.IsTrue(LTexto = LDetectado, 'el texto decodificado debe ser igual al original');
end;

procedure TTestsFicherosRaros.AnalizadorPascalTextoVacio;
var
  LResultado: TResultadoAnalisis;
begin
  LResultado := AnalizarPascal('');
  Assert.AreEqual(0, Integer(Length(LResultado.Simbolos)));
  Assert.AreEqual(0, Integer(Length(LResultado.Dependencias)));
end;

procedure TTestsFicherosRaros.AnalizadorPascalSoloEspacios;
var
  LResultado: TResultadoAnalisis;
begin
  LResultado := AnalizarPascal('   ' + #13#10 + '  ' + #10 + ' ');
  Assert.AreEqual(0, Integer(Length(LResultado.Simbolos)));
  Assert.AreEqual(0, Integer(Length(LResultado.Dependencias)));
end;

procedure TTestsFicherosRaros.AnalizadorPascalUnaLineaDeUnMegaSinSaltos;
var
  LResultado: TResultadoAnalisis;
  LTexto: string;
  LInicio: Int64;
begin
  LTexto := 'unit Gigante; interface var ' + StringOfChar('a', MegaByte) + ': Integer; implementation end.';
  LInicio := TStopwatch.GetTimeStamp;
  LResultado := AnalizarPascal(LTexto);
  AfirmarTiempo(LInicio, MaximoMs, 'analizar una línea de 1 MB');
  Assert.IsTrue(Length(LResultado.Simbolos) > 0, 'debe encontrar al menos la unidad');
  Assert.AreEqual('Gigante', LResultado.Simbolos[0].Nombre);
end;

procedure TTestsFicherosRaros.AnalizadorPascalCincuentaMilLineasCortas;
var
  LSb: TStringBuilder;
  LTexto: string;
  LResultado: TResultadoAnalisis;
  I: Integer;
  LInicio: Int64;
begin
  LSb := TStringBuilder.Create;
  try
    LSb.Append('unit Grande;').Append(#13#10);
    LSb.Append('interface').Append(#13#10);
    LSb.Append('var').Append(#13#10);
    for I := 1 to 50000 do
      LSb.Append('  V').Append(I).Append(': Integer;').Append(#13#10);
    LSb.Append('implementation').Append(#13#10);
    LSb.Append('end.');
    LTexto := LSb.ToString;
  finally
    LSb.Free;
  end;
  LInicio := TStopwatch.GetTimeStamp;
  LResultado := AnalizarPascal(LTexto);
  AfirmarTiempo(LInicio, MaximoMs, 'analizar 50000 líneas');
  Assert.IsTrue(Integer(Length(LResultado.Lineas)) >= 50000, 'una línea por cada línea del fichero');
  Assert.AreEqual('Grande', LResultado.Simbolos[0].Nombre);
end;

procedure TTestsFicherosRaros.AnalizadorPascalFinDeLineaSoloCr;
var
  LResultado: TResultadoAnalisis;
begin
  LResultado := AnalizarPascal('unit SoloCR;' + #13 + 'interface' + #13 + 'uses System.SysUtils;' + #13 +
    'implementation' + #13 + 'end.');
  Assert.IsTrue(Length(LResultado.Simbolos) > 0, 'debe encontrar la unidad con saltos CR');
  Assert.AreEqual('SoloCR', LResultado.Simbolos[0].Nombre);
  Assert.AreEqual(5, Integer(Length(LResultado.Lineas)), 'CR solo cuenta como salto de línea');
  Assert.AreEqual('System.SysUtils', LResultado.Dependencias[0].Nombre);
end;

procedure TTestsFicherosRaros.AnalizadorPascalMezclaCrLfYLf;
var
  LResultado: TResultadoAnalisis;
begin
  LResultado := AnalizarPascal('unit Mezcla;' + #13#10 + 'interface' + #10 + 'uses System.SysUtils;' + #13#10 +
    'implementation' + #10 + 'end.' + #13#10);
  Assert.AreEqual('Mezcla', LResultado.Simbolos[0].Nombre);
  Assert.AreEqual(1, Integer(Length(LResultado.Dependencias)));
  Assert.AreEqual('System.SysUtils', LResultado.Dependencias[0].Nombre);
  Assert.AreEqual(5, Integer(Length(LResultado.Lineas)), 'CRLF y LF son ambos saltos de línea');
end;

procedure TTestsFicherosRaros.AnalizadorPascalComentarioSinCerrar;
var
  LResultado: TResultadoAnalisis;
begin
  // Una llave sin cerrar comenta el resto del fichero: no debe haber excepción ni cuelgue.
  LResultado := AnalizarPascal('unit Comentario;' + #13#10 + 'interface' + #13#10 + '{ sin cerrar' + #13#10 +
    'type' + #13#10 + '  TA = class end;' + #13#10 + 'implementation' + #13#10 + 'end.');
  Assert.IsTrue(Length(LResultado.Simbolos) > 0, 'la unidad va antes del comentario');
  Assert.AreEqual('Comentario', LResultado.Simbolos[0].Nombre);
end;

procedure TTestsFicherosRaros.AnalizadorPascalCadenaSinCerrar;
var
  LResultado: TResultadoAnalisis;
begin
  // Una cadena de Pascal no puede cruzar la línea: la comilla suelta no debe afectar al resto.
  LResultado := AnalizarPascal('unit Cadena;' + #13#10 + 'interface' + #13#10 + 'const' + #13#10 +
    '  S = ''abc;' + #13#10 + 'implementation' + #13#10 + 'end.');
  Assert.IsTrue(Length(LResultado.Simbolos) > 0, 'la unidad debe encontrarse');
  Assert.AreEqual('Cadena', LResultado.Simbolos[0].Nombre);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsFicherosRaros);

end.
