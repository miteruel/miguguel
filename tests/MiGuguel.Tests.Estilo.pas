// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Estilo;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsEstilo = class
  public
    [Test] procedure BloqueConCodigoSeDetecta;
    [Test] procedure ComentarioDeTextoNoEsBloque;
    [Test] procedure LaDescripcionDeLaUnidadNoEsCodigoComentado;
    [Test] procedure UnTextoConPuntosYComasNoEsCodigo;
    [Test] procedure UnaCadenaConCountEstrellaOLlavesNoAbreUnComentario;
    [Test] procedure LasFuncionesDelRtlNoSeComparanConLasDelTrabajo;
    [Test] procedure LosParametrosConValorPorDefectoSonOpcionales;
    [Test] procedure ExceptVacioSeSenala;
    [Test] procedure ExceptQueRegistraNoSeSenala;
    [Test] procedure CadenaHeredadaSeDetecta;
    [Test] procedure SangriaMezclada;
    [Test] procedure NumeroDeParametrosDeFirma;
    [Test] procedure NumeroDeArgumentosDeLlamada;
    [Test] procedure LasComasDeCadenasArraysYGenericosNoCuentan;
    [Test] procedure LlamadaSinArgumentos;
    [Test] procedure EtiquetaDeUnidad;
    [Test] procedure TiempoEntreFechas;
    [Test] procedure EstimacionLineal;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Busqueda.Aridad,
  MiGuguel.Busqueda.Estilo,
  MiGuguel.Busqueda.Etiquetas,
  MiGuguel.Busqueda.Prediccion;

function Lineas(const ATextos: array of string): TArray<string>;
var
  I: Integer;
begin
  SetLength(Result, Length(ATextos));
  for I := 0 to Integer(High(ATextos)) do
    Result[I] := ATextos[I];
end;

procedure TTestsEstilo.BloqueConCodigoSeDetecta;
var
  LBloques: TArray<TBloqueComentado>;
begin
  LBloques := TEstilo.BloquesComentados(Lineas([
    'procedure X;',
    '{',
    '  Total := Total + 1;',
    '  if Total > 3 then',
    '    Exit;',
    '}',
    'begin']));
  Assert.AreEqual(1, Integer(Length(LBloques)));
  Assert.AreEqual(2, LBloques[0].Inicio);
  Assert.AreEqual(6, LBloques[0].Fin);
end;

procedure TTestsEstilo.LaDescripcionDeLaUnidadNoEsCodigoComentado;
begin
  // Antes de interface, el comentario describe la unidad, aunque traiga un ejemplo.
  Assert.AreEqual(0, Integer(Length(TEstilo.BloquesComentados(Lineas([
    'unit Guarda;',
    '',
    '{',
    '  Uso:',
    '    FGuarda := Nueva;',
    '    FGuarda.Invalidar;',
    '    Hecho;',
    '}',
    '',
    'interface'])))), 'cabecera');
  // Después sí cuenta.
  Assert.AreEqual(1, Integer(Length(TEstilo.BloquesComentados(Lineas([
    'unit Guarda;',
    '{ Una guarda. }',
    'interface',
    '(*',
    '  FGuarda := Nueva;',
    '  FGuarda.Invalidar;',
    '  Hecho;',
    '*)'])))), 'después de interface');
end;

procedure TTestsEstilo.UnTextoConPuntosYComasNoEsCodigo;
begin
  Assert.AreEqual(0, Integer(Length(TEstilo.BloquesComentados(Lineas([
    'interface',
    '{ Funciona sin red; si falla, lo intenta otra vez',
    '  if it fails, the caller; for each one it waits',
    '  endings are kept; function names are not',
    '  procedure and order; nothing else }'])))));
end;

procedure TTestsEstilo.ComentarioDeTextoNoEsBloque;
begin
  Assert.AreEqual(0, Integer(Length(TEstilo.BloquesComentados(Lineas([
    '{ Esta rutina calcula el total con descuento',
    '  y lo redondea a dos decimales. }'])))));
end;

procedure TTestsEstilo.UnaCadenaConCountEstrellaOLlavesNoAbreUnComentario;
begin
  // Un SQL con COUNT(*) contiene «(*»; un JSON, «{»: dentro de una cadena no son comentarios.
  Assert.AreEqual(0, Integer(Length(TEstilo.BloquesComentados(Lineas([
    'LConsulta.Open(''SELECT COUNT(*) FROM archivos'');',
    'if LConsulta.Eof then',
    '  Exit;',
    'LJson := ''{"a": 1}'';',
    'Result := LConsulta.Fields[0].AsInteger;',
    'LConsulta.Close;',
    'LOtra.Open(''SELECT COUNT(*) FROM carpetas'');'])))), 'las cadenas no abren comentarios');
  // Una comilla doble dentro de la cadena no la cierra antes de tiempo.
  Assert.AreEqual(0, Integer(Length(TEstilo.BloquesComentados(Lineas([
    'LTexto := ''it''''s (* not a comment'';',
    'Exit;'])))));
end;

procedure TTestsEstilo.LasFuncionesDelRtlNoSeComparanConLasDelTrabajo;
begin
  Assert.IsTrue(TAridad.EsIncorporada('High'), 'High es del RTL');
  Assert.IsTrue(TAridad.EsIncorporada('setlength'), 'sin distinguir mayusculas');
  Assert.IsFalse(TAridad.EsIncorporada('Suma'), 'una funcion del trabajo no es del RTL');
end;

procedure TTestsEstilo.LosParametrosConValorPorDefectoSonOpcionales;
begin
  Assert.AreEqual(3, TAridad.NumeroParametros('(A: Integer; B: Boolean = False; C: string = '''')'));
  Assert.AreEqual(1, TAridad.NumeroParametrosObligatorios('(A: Integer; B: Boolean = False; C: string = '''')'));
  Assert.AreEqual(2, TAridad.NumeroParametrosObligatorios('(A, B: Integer)'));
  Assert.AreEqual(0, TAridad.NumeroParametrosObligatorios(''));
  // Las líneas de declaración no son llamadas.
  Assert.IsTrue(TAridad.EsDeclaracion('function Cond(const ASql: string; const AValores: array of Variant): TCondicion;'));
  Assert.IsTrue(TAridad.EsDeclaracion('    class function LeerU16(const ADatos: TBytes): Integer; static;'));
  Assert.IsTrue(TAridad.EsDeclaracion('constructor Create(AValor: Integer);'));
  Assert.IsFalse(TAridad.EsDeclaracion('  LTotal := LeerU16(LDatos, LFin + 10);'));
  Assert.IsFalse(TAridad.EsDeclaracion('  FunctionCall(1);'));
end;

procedure TTestsEstilo.ExceptVacioSeSenala;
var
  LLineas: TArray<Integer>;
begin
  LLineas := TEstilo.ExceptVacios(Lineas([
    'try',
    '  Guardar;',
    'except',
    'end;']));
  Assert.AreEqual(1, Integer(Length(LLineas)));
  Assert.AreEqual(3, LLineas[0]);
end;

procedure TTestsEstilo.ExceptQueRegistraNoSeSenala;
begin
  Assert.AreEqual(0, Integer(Length(TEstilo.ExceptVacios(Lineas([
    'try',
    '  Guardar;',
    'except',
    '  on E: Exception do',
    '    Log(E.Message);',
    'end;'])))));
end;

procedure TTestsEstilo.CadenaHeredadaSeDetecta;
begin
  Assert.IsTrue(TEstilo.UsaCadenaHeredada('  Nombre: AnsiString;'));
  Assert.IsFalse(TEstilo.UsaCadenaHeredada('  Nombre: string; // antes AnsiString'), 'el comentario no cuenta');
end;

procedure TTestsEstilo.SangriaMezclada;
var
  LMezcla: TMezclaIndentacion;
begin
  LMezcla := TEstilo.Mezcla(Lineas([
    #9'Total := 1;',
    '  Otra := 2;',
    '',
    #9'Tercera := 3;']));
  Assert.AreEqual(2, LMezcla.Tabuladores);
  Assert.AreEqual(1, LMezcla.Espacios);
end;

procedure TTestsEstilo.NumeroDeParametrosDeFirma;
begin
  Assert.AreEqual(3, TAridad.NumeroParametros('(A, B: Integer; C: string)'));
  Assert.AreEqual(1, TAridad.NumeroParametros('function(var AError: string): Boolean'));
  Assert.AreEqual(0, TAridad.NumeroParametros(''));
  Assert.AreEqual(0, TAridad.NumeroParametros('()'));
end;

procedure TTestsEstilo.NumeroDeArgumentosDeLlamada;
begin
  Assert.AreEqual(2, TAridad.NumeroArgumentos('  Total := Calcular(Precio, Cantidad);', 'Calcular'));
  Assert.AreEqual(2, TAridad.NumeroArgumentos('  X := Calcular(Y(1, 2), 3);', 'Calcular'), 'las comas anidadas no cuentan');
  Assert.AreEqual(-1, TAridad.NumeroArgumentos('  Calcular;', 'Calcular'), 'sin paréntesis no se puede contar');
end;

procedure TTestsEstilo.LasComasDeCadenasArraysYGenericosNoCuentan;
begin
  Assert.AreEqual(2, TAridad.NumeroArgumentos('  Avisar(P, ''use AAAA-MM-DD, AAAA-MM'');', 'Avisar'), 'coma dentro de una cadena');
  Assert.AreEqual(2, TAridad.NumeroArgumentos('  Cond(''substr(a, 1, ?)'', [Length(R), R]);', 'Cond'), 'cadena con paréntesis y array');
  Assert.AreEqual(1, TAridad.NumeroArgumentos('  AbrirConsulta([A.Id]);', 'AbrirConsulta'));
  Assert.AreEqual(3, TAridad.NumeroArgumentos('  Consulta(P, ''x'', [TPair<string, string>.Create(''a'', B)]);', 'Consulta'), 'coma de un genérico');
  Assert.AreEqual(2, TAridad.NumeroArgumentos('  F(''it''''s, ok'', 1);', 'F'), 'comilla doblada dentro de la cadena');
end;

procedure TTestsEstilo.LlamadaSinArgumentos;
begin
  Assert.AreEqual(0, TAridad.NumeroArgumentos('  Guardar();', 'Guardar'));
  Assert.AreEqual(-1, TAridad.NumeroArgumentos('  RecalcularTodo(1);', 'Calcular'), 'otro identificador no cuenta');
end;

procedure TTestsEstilo.EtiquetaDeUnidad;
begin
  Assert.AreEqual('VCL', TEtiquetas.Etiqueta('Vcl.Forms'));
  Assert.AreEqual('FireDAC', TEtiquetas.Etiqueta('FireDAC.Comp.Client'));
  Assert.AreEqual('', TEtiquetas.Etiqueta('System.Classes'), 'las unidades del RTL no añaden etiqueta');
end;

procedure TTestsEstilo.TiempoEntreFechas;
begin
  Assert.AreEqual(Int64(90), TPrediccion.SegundosEntre('2026-10-21 10:00:00', '2026-10-21 10:01:30'));
  Assert.AreEqual(Int64(0), TPrediccion.SegundosEntre('2026-10-21 10:01:30', '2026-10-21 10:00:00'));
  Assert.AreEqual(Int64(0), TPrediccion.SegundosEntre('no es una fecha', '2026-10-21 10:00:00'));
end;

procedure TTestsEstilo.EstimacionLineal;
begin
  // 100 archivos en 60 s; con 300 archivos, unos 180 s.
  Assert.AreEqual(Int64(180), TPrediccion.Estimar(60, 100, 300));
  Assert.AreEqual(Int64(0), TPrediccion.Estimar(0, 100, 300), 'sin datos, sin estimación');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsEstilo);

end.
