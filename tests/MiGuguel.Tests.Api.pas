// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Api;

interface

uses
  System.JSON,
  DUnitX.TestFramework;

type
  /// <summary>
  /// Constructores JSON de la API (MiGuguel.Web.Api) con datos a mano. Cada salida se parsea de vuelta con
  /// TJSONObject.ParseJSONValue: si el JSON no es válido, el test falla.
  /// </summary>
  [TestFixture]
  TTestsApi = class
  strict private
    function Parsear(const ATexto: string): TJSONObject;
  public
    [Test] procedure ErrorEsJsonConEscapes;
    [Test] procedure IndiceListaLosEndpoints;
    [Test] procedure TrabajosEscapanRutasDeWindows;
    [Test] procedure ContenidoIncluyeLineasYContexto;
    [Test] procedure ConsultaConAcentosYComillasSeConservaIntacta;
    [Test] procedure ArchivosYCarpetasConTamanoGrande;
    [Test] procedure SemanticaUsaPuntoDecimalYTextoConSaltos;
    [Test] procedure UsosTienePaginacion;
    [Test] procedure DependenciasListaCircularesYListasVacias;
    [Test] procedure ArchivoListaSimbolosSinContenido;
    [Test] procedure SimbolosListaArchivoYLinea;
    [Test] procedure EstadoIncluyeVersionYRecuentos;
    [Test] procedure TokenSoloSiEsIgual;
  end;

implementation

uses
  System.Generics.Collections,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Web.Controladores.Api,
  MiGuguel.Busqueda.Dependencias,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Semantica.Interfaces,
  MiGuguel.Web.Api;

function TTestsApi.Parsear(const ATexto: string): TJSONObject;
var
  LValor: TJSONValue;
begin
  LValor := TJSONObject.ParseJSONValue(ATexto);
  Assert.IsTrue(LValor is TJSONObject, 'JSON no válido: ' + ATexto);
  Result := TJSONObject(LValor);
end;

procedure TTestsApi.ErrorEsJsonConEscapes;
var
  LObjeto: TJSONObject;
begin
  LObjeto := Parsear(TApiJson.Error('Falta «q»: "x" \ C:\datos\ñandú' + #10 + 'segunda línea'));
  try
    Assert.AreEqual(1, Integer(LObjeto.Count));
    Assert.AreEqual('Falta «q»: "x" \ C:\datos\ñandú' + #10 + 'segunda línea', LObjeto.GetValue('error').Value);
  finally
    LObjeto.Free;
  end;
end;

procedure TTestsApi.IndiceListaLosEndpoints;
var
  LObjeto: TJSONObject;
  LEndpoints: TJSONArray;
  LBuscar: TJSONObject;
begin
  LObjeto := Parsear(TApiJson.Indice);
  try
    LEndpoints := LObjeto.GetValue('endpoints') as TJSONArray;
    Assert.IsNotNull(LEndpoints);
    Assert.AreEqual(8, Integer(LEndpoints.Count));
    Assert.AreEqual('/api', (LEndpoints.Items[0] as TJSONObject).GetValue('ruta').Value);
    LBuscar := LEndpoints.Items[2] as TJSONObject;
    Assert.AreEqual('/api/buscar', LBuscar.GetValue('ruta').Value);
    Assert.AreEqual(5, Integer((LBuscar.GetValue('parametros') as TJSONArray).Count));
  finally
    LObjeto.Free;
  end;
end;

procedure TTestsApi.TrabajosEscapanRutasDeWindows;
var
  LTrabajos: TArray<TTrabajo>;
  LObjeto, LTrabajo: TJSONObject;
  LLista: TJSONArray;
begin
  SetLength(LTrabajos, 1);
  LTrabajos[0].Id := 3;
  LTrabajos[0].Nombre := 'Ñandú "principal"';
  LTrabajos[0].RutaRaiz := 'E:\proyectos\Core\src';
  LTrabajos[0].Estado := 'terminado';
  LTrabajos[0].ArchivosTotales := 12;
  LTrabajos[0].Vigilar := True;
  LObjeto := Parsear(TApiJson.Trabajos(LTrabajos));
  try
    LLista := LObjeto.GetValue('trabajos') as TJSONArray;
    Assert.AreEqual(1, Integer(LLista.Count));
    LTrabajo := LLista.Items[0] as TJSONObject;
    Assert.AreEqual('3', LTrabajo.GetValue('id').Value);
    Assert.AreEqual('Ñandú "principal"', LTrabajo.GetValue('nombre').Value);
    Assert.AreEqual('E:\proyectos\Core\src', LTrabajo.GetValue('ruta_raiz').Value);
    Assert.AreEqual('terminado', LTrabajo.GetValue('estado').Value);
    Assert.AreEqual('12', LTrabajo.GetValue('archivos_totales').Value);
    Assert.IsTrue(LTrabajo.GetValue('vigilar') is TJSONTrue);
  finally
    LObjeto.Free;
  end;
end;

procedure TTestsApi.ContenidoIncluyeLineasYContexto;
var
  LArchivos: TArray<TArchivoEncontrado>;
  LObjeto, LArchivo, LLinea: TJSONObject;
  LLineas: TJSONArray;
  LResultados: TJSONArray;
begin
  SetLength(LArchivos, 1);
  LArchivos[0].Id := 7;
  LArchivos[0].Ruta := 'E:\a\b\facturas.pas';
  LArchivos[0].Nombre := 'facturas.pas';
  LArchivos[0].Resumen := 'Calcula «IVA» y totales';
  LArchivos[0].TotalLineas := 9;
  SetLength(LArchivos[0].Lineas, 2);
  LArchivos[0].Lineas[0].Numero := 12;
  LArchivos[0].Lineas[0].Texto := '  X := ''ñ''; // "comentario" \ ruta';
  LArchivos[0].Lineas[0].Contexto := 'TFactura.Calcular';
  LArchivos[0].Lineas[1].Numero := 13;
  LArchivos[0].Lineas[1].Texto := 'tab'#9'y salto';
  LArchivos[0].Lineas[1].Contexto := '';
  LObjeto := Parsear(TApiJson.BusquedaContenido('IVA', 2, 1, LArchivos));
  try
    Assert.AreEqual('contenido', LObjeto.GetValue('modo').Value);
    Assert.AreEqual('1', LObjeto.GetValue('total').Value);
    Assert.AreEqual('2', LObjeto.GetValue('pagina').Value);
    Assert.AreEqual('10', LObjeto.GetValue('por_pagina').Value);
    LResultados := LObjeto.GetValue('resultados') as TJSONArray;
    Assert.AreEqual(1, Integer(LResultados.Count));
    LArchivo := LResultados.Items[0] as TJSONObject;
    Assert.AreEqual('E:\a\b\facturas.pas', LArchivo.GetValue('ruta').Value);
    Assert.AreEqual('Calcula «IVA» y totales', LArchivo.GetValue('resumen').Value);
    Assert.AreEqual('9', LArchivo.GetValue('total_lineas').Value);
    LLineas := LArchivo.GetValue('lineas') as TJSONArray;
    Assert.AreEqual(2, Integer(LLineas.Count));
    Assert.AreEqual('12', (LLineas.Items[0] as TJSONObject).GetValue('numero').Value);
    LLinea := LLineas.Items[0] as TJSONObject;
    Assert.AreEqual('  X := ''ñ''; // "comentario" \ ruta', LLinea.GetValue('texto').Value);
    Assert.AreEqual('TFactura.Calcular', LLinea.GetValue('contexto').Value);
    LLinea := LLineas.Items[1] as TJSONObject;
    Assert.AreEqual('tab'#9'y salto', LLinea.GetValue('texto').Value);
    Assert.AreEqual('', LLinea.GetValue('contexto').Value);
  finally
    LObjeto.Free;
  end;
end;

procedure TTestsApi.ConsultaConAcentosYComillasSeConservaIntacta;
var
  LObjeto: TJSONObject;
begin
  LObjeto := Parsear(TApiJson.BusquedaArchivos('acción "exacta" \ OR ñ', 1, 0, nil));
  try
    Assert.AreEqual('acción "exacta" \ OR ñ', LObjeto.GetValue('q').Value);
    Assert.AreEqual(0, Integer((LObjeto.GetValue('resultados') as TJSONArray).Count));
  finally
    LObjeto.Free;
  end;
end;

procedure TTestsApi.ArchivosYCarpetasConTamanoGrande;
var
  LArchivos: TArray<TArchivoEncontrado>;
  LCarpetas: TArray<TCarpetaEncontrada>;
  LObjeto, LItem: TJSONObject;
begin
  SetLength(LArchivos, 1);
  LArchivos[0].Id := 8;
  LArchivos[0].Ruta := 'E:\x\grande.pas';
  LArchivos[0].Nombre := 'grande.pas';
  LArchivos[0].Tamano := 5000000000;
  LArchivos[0].FechaModificacion := '2026-03-04 05:06:07';
  LObjeto := Parsear(TApiJson.BusquedaArchivos('grande', 1, 1, LArchivos));
  try
    LItem := (LObjeto.GetValue('resultados') as TJSONArray).Items[0] as TJSONObject;
    Assert.AreEqual('8', LItem.GetValue('id').Value);
    Assert.AreEqual('5000000000', LItem.GetValue('tamano').Value);
    Assert.AreEqual('2026-03-04 05:06:07', LItem.GetValue('fecha_modificacion').Value);
    Assert.AreEqual('grande.pas', LItem.GetValue('nombre').Value);
  finally
    LObjeto.Free;
  end;

  SetLength(LCarpetas, 1);
  LCarpetas[0].Id := 2;
  LCarpetas[0].Ruta := 'E:\x\carpeta con ñ';
  LCarpetas[0].Nombre := 'carpeta con ñ';
  LCarpetas[0].NumArchivos := 42;
  LObjeto := Parsear(TApiJson.BusquedaCarpetas('carpeta', 1, 1, LCarpetas));
  try
    LItem := (LObjeto.GetValue('resultados') as TJSONArray).Items[0] as TJSONObject;
    Assert.AreEqual('E:\x\carpeta con ñ', LItem.GetValue('ruta').Value);
    Assert.AreEqual('42', LItem.GetValue('num_archivos').Value);
  finally
    LObjeto.Free;
  end;
end;

procedure TTestsApi.SemanticaUsaPuntoDecimalYTextoConSaltos;
var
  LFragmentos: TArray<TResultadoSemantico>;
  LObjeto, LFragmento: TJSONObject;
begin
  SetLength(LFragmentos, 1);
  LFragmentos[0].ArchivoId := 4;
  LFragmentos[0].Ruta := 'E:\x\y.pas';
  LFragmentos[0].Simbolo := 'TCliente.Guardar';
  LFragmentos[0].LineaInicio := 20;
  LFragmentos[0].LineaFin := 31;
  LFragmentos[0].Similitud := 0.5;
  LFragmentos[0].Texto := 'procedure Guardar;'#10'begin'#10'end;';
  LObjeto := Parsear(TApiJson.BusquedaSemantica('guardar', 1, 1, LFragmentos));
  try
    Assert.AreEqual('semantica', LObjeto.GetValue('modo').Value);
    LFragmento := (LObjeto.GetValue('resultados') as TJSONArray).Items[0] as TJSONObject;
    Assert.AreEqual('4', LFragmento.GetValue('archivo_id').Value);
    Assert.AreEqual('TCliente.Guardar', LFragmento.GetValue('simbolo').Value);
    Assert.AreEqual('0.5', LFragmento.GetValue('similitud').Value);
    Assert.AreEqual('procedure Guardar;'#10'begin'#10'end;', LFragmento.GetValue('texto').Value);
  finally
    LObjeto.Free;
  end;
end;

procedure TTestsApi.UsosTienePaginacion;
var
  LArchivos: TArray<TArchivoEncontrado>;
  LObjeto: TJSONObject;
begin
  SetLength(LArchivos, 0);
  LObjeto := Parsear(TApiJson.Usos('CalcularIva', 3, 25, LArchivos));
  try
    Assert.AreEqual('CalcularIva', LObjeto.GetValue('nombre').Value);
    Assert.AreEqual('25', LObjeto.GetValue('total').Value);
    Assert.AreEqual('3', LObjeto.GetValue('pagina').Value);
    Assert.AreEqual(TamanoPagina, StrToInt(LObjeto.GetValue('por_pagina').Value));
    Assert.AreEqual(0, Integer((LObjeto.GetValue('resultados') as TJSONArray).Count));
  finally
    LObjeto.Free;
  end;
end;

procedure TTestsApi.DependenciasListaCircularesYListasVacias;
var
  LUsa, LUsadaPor: TArray<TRelacionUnidad>;
  LCirculares: TArray<string>;
  LObjeto: TJSONObject;
  LRelacion: TJSONObject;
begin
  SetLength(LUsa, 1);
  LUsa[0].Nombre := 'MiGuguel.Datos.Conexion';
  LUsa[0].Seccion := 'interface';
  LUsa[0].ArchivoId := 4;
  SetLength(LUsadaPor, 1);
  LUsadaPor[0].Nombre := 'MiGuguel.Web.Api';
  LUsadaPor[0].Seccion := 'implementation';
  LUsadaPor[0].ArchivoId := 9;
  SetLength(LCirculares, 1);
  LCirculares[0] := 'MiGuguel.Web.Api';
  LObjeto := Parsear(TApiJson.Dependencias('MiGuguel.Datos.Conexion', LUsa, LUsadaPor, LCirculares));
  try
    Assert.AreEqual('MiGuguel.Datos.Conexion', LObjeto.GetValue('unidad').Value);
    LRelacion := (LObjeto.GetValue('usa') as TJSONArray).Items[0] as TJSONObject;
    Assert.AreEqual('MiGuguel.Datos.Conexion', LRelacion.GetValue('nombre').Value);
    Assert.AreEqual('interface', LRelacion.GetValue('seccion').Value);
    Assert.AreEqual('4', LRelacion.GetValue('archivo_id').Value);
    LRelacion := (LObjeto.GetValue('usada_por') as TJSONArray).Items[0] as TJSONObject;
    Assert.AreEqual('9', LRelacion.GetValue('archivo_id').Value);
    Assert.AreEqual('MiGuguel.Web.Api', (LObjeto.GetValue('circulares') as TJSONArray).Items[0].Value);
  finally
    LObjeto.Free;
  end;

  LObjeto := Parsear(TApiJson.Dependencias('Suelta', nil, nil, nil));
  try
    Assert.AreEqual(0, Integer((LObjeto.GetValue('usa') as TJSONArray).Count));
    Assert.AreEqual(0, Integer((LObjeto.GetValue('usada_por') as TJSONArray).Count));
    Assert.AreEqual(0, Integer((LObjeto.GetValue('circulares') as TJSONArray).Count));
  finally
    LObjeto.Free;
  end;
end;

procedure TTestsApi.ArchivoListaSimbolosSinContenido;
var
  LArchivos: TArray<TArchivoEncontrado>;
  LSimbolos: TArray<TSimboloApi>;
  LObjeto, LSimbolo: TJSONObject;
begin
  SetLength(LArchivos, 1);
  LArchivos[0].Id := 5;
  LArchivos[0].Ruta := 'E:\proyectos\x\u.pas';
  LArchivos[0].Nombre := 'u.pas';
  LArchivos[0].Extension := '.pas';
  LArchivos[0].Tamano := 5000000000;
  LArchivos[0].FechaModificacion := '2026-01-02 10:00:00';
  LArchivos[0].Raiz := 'a';
  SetLength(LSimbolos, 2);
  LSimbolos[0].Nombre := 'TFactura';
  LSimbolos[0].Tipo := 'clase';
  LSimbolos[0].LineaInicio := 3;
  LSimbolos[0].LineaFin := 40;
  LSimbolos[1].Nombre := 'Calcular';
  LSimbolos[1].Tipo := 'procedure';
  LSimbolos[1].Padre := 'TFactura';
  LSimbolos[1].Firma := 'procedure Calcular(const AX: Integer)';
  LSimbolos[1].LineaInicio := 10;
  LSimbolos[1].LineaFin := 20;
  LObjeto := Parsear(TApiJson.Archivo(LArchivos[0], LSimbolos));
  try
    Assert.AreEqual('E:\proyectos\x\u.pas', LObjeto.GetValue('ruta').Value);
    Assert.AreEqual('5000000000', LObjeto.GetValue('tamano').Value);
    Assert.IsTrue(LObjeto.GetValue('lineas') = nil, 'El archivo no debe llevar líneas ni contenido');
    Assert.AreEqual(2, Integer((LObjeto.GetValue('simbolos') as TJSONArray).Count));
    LSimbolo := (LObjeto.GetValue('simbolos') as TJSONArray).Items[1] as TJSONObject;
    Assert.AreEqual('TFactura', LSimbolo.GetValue('padre').Value);
    Assert.AreEqual('procedure Calcular(const AX: Integer)', LSimbolo.GetValue('firma').Value);
    Assert.AreEqual('20', LSimbolo.GetValue('linea_fin').Value);
  finally
    LObjeto.Free;
  end;
end;

procedure TTestsApi.SimbolosListaArchivoYLinea;
var
  LSimbolos: TArray<TSimboloEncontrado>;
  LObjeto, LFila: TJSONObject;
begin
  SetLength(LSimbolos, 1);
  LSimbolos[0].ArchivoId := 7;
  LSimbolos[0].Ruta := 'C:\src\Uno.pas';
  LSimbolos[0].Nombre := 'TBuscador';
  LSimbolos[0].Tipo := 'clase';
  LSimbolos[0].Firma := 'TBuscador = class';
  LSimbolos[0].Linea := 12;
  LObjeto := Parsear(TApiJson.Simbolos('Busc', 'clase', 2, 11, LSimbolos));
  try
    Assert.AreEqual('11', LObjeto.GetValue('total').Value);
    Assert.AreEqual('2', LObjeto.GetValue('pagina').Value);
    Assert.AreEqual('clase', LObjeto.GetValue('tipo').Value);
    LFila := (LObjeto.GetValue('resultados') as TJSONArray).Items[0] as TJSONObject;
    Assert.AreEqual('C:\src\Uno.pas', LFila.GetValue('ruta').Value);
    Assert.AreEqual('7', LFila.GetValue('archivo_id').Value);
    Assert.AreEqual('12', LFila.GetValue('linea').Value);
  finally
    LObjeto.Free;
  end;
end;

procedure TTestsApi.EstadoIncluyeVersionYRecuentos;
var
  LObjeto: TJSONObject;
begin
  LObjeto := Parsear(TApiJson.Estado('1.2.0.0', 50, False, 3, 120));
  try
    Assert.AreEqual('1.2.0.0', LObjeto.GetValue('version').Value);
    Assert.AreEqual('50', LObjeto.GetValue('esquema').Value);
    Assert.AreEqual('false', LObjeto.GetValue('semantica_activa').Value);
    Assert.AreEqual('3', LObjeto.GetValue('trabajos').Value);
    Assert.AreEqual('120', LObjeto.GetValue('archivos').Value);
  finally
    LObjeto.Free;
  end;
end;

procedure TTestsApi.TokenSoloSiEsIgual;
begin
  Assert.IsTrue(TControladorApi.TokenIgual('abcdefghijklmnop', 'abcdefghijklmnop'));
  Assert.IsFalse(TControladorApi.TokenIgual('abcdefghijklmnop', 'abcdefghijklmnoq'), 'un carácter distinto');
  Assert.IsFalse(TControladorApi.TokenIgual('abcdefghijklmnop', 'abcdefghijklmno'), 'más corto');
  Assert.IsFalse(TControladorApi.TokenIgual('abcdefghijklmnop', 'abcdefghijklmnopq'), 'más largo');
  Assert.IsFalse(TControladorApi.TokenIgual('abcdefghijklmnop', ''), 'vacío');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsApi);

end.
