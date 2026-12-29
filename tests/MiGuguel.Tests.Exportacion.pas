// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Exportacion;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsExportacion = class
  public
    [Test] procedure EscapaCaracteresDeMarkdown;
    [Test] procedure LosSaltosDeLineaPasanAEspacio;
    [Test] procedure CodigoEnLineaUsaUnaComillaMasQueLaSecuencia;
    [Test] procedure CodigoEnLineaConComillasAlPrincipio;
    [Test] procedure CodigoEnLineaVacioNoGeneraNada;
    [Test] procedure BloqueCodigoConVallaMasLarga;
    [Test] procedure ContenidoIncluyeRutaYLineas;
    [Test] procedure ContenidoConSaltosYCaracteresEspeciales;
    [Test] procedure ArchivosIncluyeTamanoYRuta;
    [Test] procedure CarpetasIncluyeNumeroDeArchivos;
    [Test] procedure SemanticoConBloqueDeCodigoSeguro;
    [Test] procedure SinResultadosLoDice;
    [Test] procedure RecortaA200YLoDiceEnElFichero;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Exportacion,
  MiGuguel.Semantica.Interfaces;

function Contiene(const ATexto, ASubcadena: string): Boolean;
begin
  Result := Pos(ASubcadena, ATexto) > 0;
end;

procedure TTestsExportacion.EscapaCaracteresDeMarkdown;
begin
  Assert.AreEqual('a\*b\_c\|d\`e\[f\]g\\h', EscaparMarkdown('a*b_c|d`e[f]g\h'));
  Assert.AreEqual('x\<y\>z \&amp; \~t', EscaparMarkdown('x<y>z &amp; ~t'));
end;

procedure TTestsExportacion.LosSaltosDeLineaPasanAEspacio;
begin
  Assert.AreEqual('uno dos tres', EscaparMarkdown('uno' + #13#10 + 'dos' + #10 + 'tres'));
end;

procedure TTestsExportacion.CodigoEnLineaUsaUnaComillaMasQueLaSecuencia;
begin
  Assert.AreEqual('`Calcular`', CodigoEnLinea('Calcular'));
  Assert.AreEqual('``a`b``', CodigoEnLinea('a`b'));
  Assert.AreEqual('```a``b```', CodigoEnLinea('a``b'));
  Assert.AreEqual('`x y`', CodigoEnLinea('x' + #10 + 'y'));
end;

procedure TTestsExportacion.CodigoEnLineaConComillasAlPrincipio;
begin
  // Empieza por comilla invertida: se rellena con espacios para que el Markdown no lo confunda.
  Assert.AreEqual('`` `x ``', CodigoEnLinea('`x'));
  Assert.AreEqual('`` x` ``', CodigoEnLinea('x`'));
end;

procedure TTestsExportacion.CodigoEnLineaVacioNoGeneraNada;
begin
  Assert.AreEqual('', CodigoEnLinea(''));
end;

procedure TTestsExportacion.BloqueCodigoConVallaMasLarga;
begin
  Assert.AreEqual('```' + sLineBreak + 'a' + sLineBreak + '```', BloqueCodigo('a'));
  Assert.AreEqual('````' + sLineBreak + 'x ``` y' + sLineBreak + '````', BloqueCodigo('x ``` y'));
end;

procedure TTestsExportacion.ContenidoIncluyeRutaYLineas;
var
  LArchivo: TArchivoEncontrado;
  LLineas: TArray<TLineaEncontrada>;
  LTexto: string;
begin
  LArchivo.Id := 1;
  LArchivo.Nombre := 'uFacturas.pas';
  LArchivo.Ruta := 'C:\proyecto\uFacturas.pas';
  LArchivo.TotalLineas := 1;
  SetLength(LLineas, 1);
  LLineas[0].Numero := 42;
  LLineas[0].Texto := 'Result := Subtotal * 1.21;';
  LLineas[0].Contexto := 'TFactura.Calcular';
  LArchivo.Lineas := LLineas;

  LTexto := ExportarContenidoMarkdown('CalcularImpuestoIVA', [LArchivo]);

  Assert.IsTrue(Contiene(LTexto, '# Búsqueda: `CalcularImpuestoIVA`'), 'Falta el título');
  Assert.IsTrue(Contiene(LTexto, '## uFacturas.pas' + sLineBreak), 'Falta el encabezado del archivo');
  Assert.IsTrue(Contiene(LTexto, '`C:\proyecto\uFacturas.pas`'), 'Falta la ruta en código');
  Assert.IsTrue(Contiene(LTexto, '- línea 42 (en TFactura.Calcular): `Result := Subtotal * 1.21;`'),
    'Falta la línea encontrada');
  Assert.IsTrue(Contiene(LTexto, 'Exportado el '), 'Falta la fecha');
end;

procedure TTestsExportacion.ContenidoConSaltosYCaracteresEspeciales;
var
  LArchivo: TArchivoEncontrado;
  LLineas: TArray<TLineaEncontrada>;
  LTexto: string;
begin
  LArchivo.Nombre := 'textos.pas';
  LArchivo.Ruta := 'C:\p\textos.pas';
  LArchivo.TotalLineas := 3;
  SetLength(LLineas, 2);
  // Comillas invertidas, barra vertical, asteriscos, almohadillas y un salto de línea dentro del texto.
  LLineas[0].Numero := 42;
  LLineas[0].Texto := 'Total := Subtotal * 1.21 | IVA; // `x`';
  LLineas[0].Contexto := 'TFactura.Calcular';
  LLineas[1].Numero := 43;
  LLineas[1].Texto := 'a' + #10 + 'b # *c*';
  LLineas[1].Contexto := '';
  LArchivo.Lineas := LLineas;

  LTexto := ExportarContenidoMarkdown('x', [LArchivo]);

  Assert.IsTrue(Contiene(LTexto, '- línea 42 (en TFactura.Calcular): `` Total := Subtotal * 1.21 | IVA; // `x` ``'),
    'El texto con comillas invertidas no se delimitó bien');
  Assert.IsTrue(Contiene(LTexto, '- línea 43: `a b # *c*`'), 'El salto de línea o los asteriscos salieron mal');
  Assert.IsTrue(Contiene(LTexto, '- Coincidencias en este archivo: 3 (se muestran 2).'),
    'Falta la nota de coincidencias no exportadas');
  Assert.IsFalse(Contiene(LTexto, '<'), 'El Markdown no debe llevar HTML');
end;

procedure TTestsExportacion.ArchivosIncluyeTamanoYRuta;
var
  LArchivo: TArchivoEncontrado;
  LTexto: string;
begin
  LArchivo.Nombre := 'conexion_base.pas';
  LArchivo.Ruta := 'C:\p\conexion_base.pas';
  LArchivo.Raiz := 'proyecto';
  LArchivo.Tamano := 2500;
  LArchivo.FechaModificacion := '2026-05-01 10:00';

  LTexto := ExportarArchivosMarkdown('conexion', [LArchivo]);

  Assert.IsTrue(Contiene(LTexto, '# Búsqueda: `conexion`'), 'Falta el título');
  Assert.IsTrue(Contiene(LTexto, '## conexion\_base.pas' + sLineBreak), 'El nombre debe ir escapado en el encabezado');
  Assert.IsTrue(Contiene(LTexto, '`C:\p\conexion_base.pas`'), 'Falta la ruta');
  Assert.IsTrue(Contiene(LTexto, '- Tamaño: 3 KB'), 'Falta el tamaño');
end;

procedure TTestsExportacion.CarpetasIncluyeNumeroDeArchivos;
var
  LCarpeta: TCarpetaEncontrada;
  LTexto: string;
begin
  LCarpeta.Nombre := 'src';
  LCarpeta.Ruta := 'C:\p\src';
  LCarpeta.Raiz := 'p';
  LCarpeta.NumArchivos := 7;

  LTexto := ExportarCarpetasMarkdown('src', [LCarpeta]);

  Assert.IsTrue(Contiene(LTexto, '## src' + sLineBreak), 'Falta el encabezado de la carpeta');
  Assert.IsTrue(Contiene(LTexto, '`C:\p\src`'), 'Falta la ruta');
  Assert.IsTrue(Contiene(LTexto, '- Archivos indexados: 7'), 'Falta el recuento de archivos');
end;

procedure TTestsExportacion.SemanticoConBloqueDeCodigoSeguro;
var
  LResultado: TResultadoSemantico;
  LTexto: string;
begin
  LResultado.Ruta := 'C:\p\facturas.pas';
  LResultado.LineaInicio := 10;
  LResultado.LineaFin := 25;
  LResultado.Simbolo := 'TFactura.Calcular';
  // El texto trae una valla de tres comillas: el bloque tiene que usar una de cuatro.
  LResultado.Texto := 'function X;' + #13#10 + '``` fin';
  LResultado.Similitud := 0.83;

  LTexto := ExportarSemanticoMarkdown('calcular iva', [LResultado]);

  Assert.IsTrue(Contiene(LTexto, '## facturas.pas' + sLineBreak), 'Falta el encabezado');
  Assert.IsTrue(Contiene(LTexto, '`C:\p\facturas.pas`'), 'Falta la ruta');
  Assert.IsTrue(Contiene(LTexto, '- Líneas 10–25 (en TFactura.Calcular) · similitud 0,83'),
    'Falta la descripción del fragmento');
  Assert.IsTrue(Contiene(LTexto, '````' + sLineBreak + 'function X;' + sLineBreak + '``` fin' + sLineBreak + '````'),
    'El bloque de código no usa una valla más larga que el texto');
end;

procedure TTestsExportacion.SinResultadosLoDice;
var
  LTexto: string;
begin
  LTexto := ExportarCarpetasMarkdown('nada', []);
  Assert.IsTrue(Contiene(LTexto, 'No hay resultados para esta búsqueda.'), 'Falta el aviso de vacío');
  Assert.IsFalse(Contiene(LTexto, '## '), 'Sin resultados no debe haber encabezados');
end;

procedure TTestsExportacion.RecortaA200YLoDiceEnElFichero;
var
  LArchivos: TArray<TArchivoEncontrado>;
  LTexto: string;
  I: Integer;
begin
  SetLength(LArchivos, 205);
  for I := 0 to 204 do
  begin
    LArchivos[I].Nombre := 'f' + IntToStr(I + 1) + '.pas';
    LArchivos[I].Ruta := 'C:\p\f' + IntToStr(I + 1) + '.pas';
  end;

  LTexto := ExportarArchivosMarkdown('f', LArchivos);

  Assert.IsTrue(Contiene(LTexto, 'Se exportan los primeros 200 de 205 resultados'), 'Falta la nota de recorte');
  Assert.IsTrue(Contiene(LTexto, '## f200.pas' + sLineBreak), 'El resultado 200 debe estar');
  Assert.IsFalse(Contiene(LTexto, '## f201.pas'), 'El resultado 201 no debe exportarse');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsExportacion);

end.
