// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Lenguajes;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Interfaz,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsLenguajes = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    procedure Escribir(const ARuta, AContenido: string);
    procedure IndexarCarpeta(const ANombre: string; const AExtensiones: TArray<string>);
    function Analizar(const AExtension, ATexto: string): TResultadoAnalisis;
    function Indice(const AAnalisis: TResultadoAnalisis; const ANombre: string): Integer;
    function Existe(const AAnalisis: TResultadoAnalisis; const ANombre, ATipo, APadre: string;
      AInicio, AFin: Integer): Boolean;
    function TieneReferencia(const AAnalisis: TResultadoAnalisis; const ANombre: string): Boolean;
    function CrearArbolPython(const ANombre: string): string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure LosRegistrosConocenLasExtensiones;
    [Test] procedure PythonSimbolosConTipoPadreYRango;
    [Test] procedure PythonDecoradoresYPropiedades;
    [Test] procedure PythonCadenasYComentariosNoProducenSimbolos;
    [Test] procedure PythonLineaContinuadaEntreParentesis;
    [Test] procedure PythonImportsDanDependencias;
    [Test] procedure PythonVisibilidadPorGuionBajo;
    [Test] procedure PythonScriptsSinPaqueteLlevanSuCarpeta;
    [Test] procedure PythonModuloPorNombreDeArchivo;
    [Test] procedure PythonModuloLlevaElNombreDeSuPaquete;
    [Test] procedure PythonImportsSeResuelvenContraElDisco;
    [Test] procedure IntegracionPythonConDosModulosConElMismoNombre;
    [Test] procedure IntegracionPythonDependencias;
    [Test] procedure PythonYaIndexadoRecibeSuModulo;
    [Test] procedure JavaScriptSimbolosYRangos;
    [Test] procedure JavaScriptLlavesEnCadenasYComentarios;
    [Test] procedure JavaScriptFragmentosDeRutina;
    [Test] procedure JavaScriptNoSaleSimboloSinTipo;
    [Test] procedure CSharpSimbolosYAtributos;
    [Test] procedure CSharpCadenasVerbatimYLlaves;
    [Test] procedure CodigoTruncadoNoLanzaExcepciones;
    [Test] procedure IntegracionPython;
    [Test] procedure IntegracionTypeScript;
    [Test] procedure IntegracionCSharp;
    [Test] procedure CSharpReferenciasLlevanElTipoDelCalificador;
    [Test] procedure CSharpUsingDanDependenciasYElNamespaceSuMarca;
    [Test] procedure JavaScriptReferenciasLlevanElTipoDelCalificador;
    [Test] procedure JavaScriptImportsSeResuelvenContraElDisco;
    [Test] procedure IntegracionCSharpCodigoMuertoDistingueHomonimos;
    [Test] procedure ActionScriptSimbolosConTipoPadreYRango;
    [Test] procedure ActionScriptCondicionalesNoEscondenLosMiembros;
    [Test] procedure ActionScriptDeclaracionesPartidasEnVariasLineas;
    [Test] procedure ActionScriptCadenasComentariosYArraysNoDanSimbolos;
    [Test] procedure ActionScriptReferenciasLlevanElTipoDelCalificador;
    [Test] procedure ActionScriptDependenciasPorImportPaqueteYAsterisco;
    [Test] procedure IntegracionActionScript;
    [Test] procedure MxmlEsUnaClaseConLaEtiquetaRaizDePadre;
    [Test] procedure MxmlSoloLeeElCodigoDeLosScript;
    [Test] procedure MxmlManejadoresYEnlacesSonReferencias;
    [Test] procedure MxmlRotoNoRompeElAnalisis;
    [Test] procedure IntegracionMxml;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.ArbolClases,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Consulta,
  MiGuguel.Busqueda.Dependencias,
  MiGuguel.Busqueda.Informes,
  MiGuguel.Parsers.Python,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;

function Unir(const APartes: array of string): string;
begin
  Result := string.Join(sLineBreak, APartes);
end;

/// <summary>Módulo Python: clase con propiedades, constructor, async, decoradores, docstring y constante.</summary>
function MuestraPython: string;
begin
  Result := Unir([
    'import os',                                              // 1
    '',                                                       // 2
    'LIMITE = 10',                                            // 3
    'ver = 1',                                                // 4
    '',                                                       // 5
    'class Calculadora(Base):',                               // 6
    '    """Doc con def falsa() y comillas."""',              // 7
    '',                                                       // 8
    '    def __init__(self, nombre):',                        // 9
    '        self.nombre = nombre',                           // 10
    '',                                                       // 11
    '    @property',                                          // 12
    '    def total(self) -> int:',                            // 13
    '        return 1',                                       // 14
    '',                                                       // 15
    '    @total.setter',                                      // 16
    '    def total(self, valor):',                            // 17
    '        pass',                                           // 18
    '',                                                       // 19
    '    async def sumar(self, a, b):',                       // 20
    '        return a + b',                                   // 21
    '',                                                       // 22
    '    def mostrar(self) -> None:',                         // 23
    '        print("hola # no es comentario")',                // 24
    '',                                                       // 25
    'def funcion_libre(x):',                                  // 26
    '    return x  # comentario']);                           // 27
end;

/// <summary>Módulo TypeScript: llaves en cadenas, plantillas, comentarios y regex; clase, interfaz, enum y tipos.</summary>
function MuestraJavaScript: string;
begin
  Result := Unir([
    '// comentario con function falsa() {',                  // 1
    'import x from "y";',                                     // 2
    '',                                                       // 3
    'export const LIMITE = 5;',                               // 4
    '',                                                       // 5
    'export default function principal(a, b) {',              // 6
    '  const s = "}";           // cadena con llave',         // 7
    '  /* bloque { */',                                       // 8
    '  const r = /[{]\//g;     // regex con llave',           // 9
    '  return a + b;',                                        // 10
    '}',                                                      // 11
    '',                                                       // 12
    'export class Servicio extends Base {',                   // 13
    '  static total = 0;',                                    // 14
    '  constructor(nombre) {',                                // 15
    '    super();',                                           // 16
    '    this.nombre = `valor ${nombre} }`;',                 // 17
    '  }',                                                    // 18
    '  async cargar(id) {',                                   // 19
    '    return id;',                                         // 20
    '  }',                                                    // 21
    '  get tamanio() {',                                      // 22
    '    return 1;',                                          // 23
    '  }',                                                    // 24
    '  flecha = (x) => {',                                    // 25
    '    return x;',                                          // 26
    '  };',                                                   // 27
    '}',                                                      // 28
    '',                                                       // 29
    'const sumar = (a, b) => a + b;',                         // 30
    'const grande = async function (x) {',                    // 31
    '  return x;',                                            // 32
    '};',                                                     // 33
    'interface Opciones {',                                   // 34
    '  activo: boolean;',                                     // 35
    '}',                                                      // 36
    'type Id = string;',                                      // 37
    'enum Color { Rojo, Verde }',                             // 38
    'function otra(): void {',                                // 39
    '}']);                                                    // 40
end;

/// <summary>Archivo C#: namespace, atributos, propiedades, cadenas @"" y $"" con llaves, destructor e interfaz.</summary>
function MuestraCSharp: string;
begin
  Result := Unir([
    'using System;',                                          // 1
    '',                                                       // 2
    'namespace Facturacion.Core',                             // 3
    '{',                                                      // 4
    '    [Serializable]',                                     // 5
    '    public class Factura : IDocumento',                  // 6
    '    {',                                                  // 7
    '        private const int MaximoLineas = 50;',           // 8
    '        private decimal _total;',                        // 9
    '',                                                       // 10
    '        public Factura(string cliente)',                 // 11
    '        {',                                              // 12
    '            Cliente = cliente;',                         // 13
    '            var texto = @"fin de ""bloque"" { } ";',     // 14
    '            var otro = $"valor {_total} }}";',           // 15
    '        }',                                              // 16
    '',                                                       // 17
    '        public string Cliente { get; set; }',            // 18
    '',                                                       // 19
    '        public decimal Total => _total * 1.21m;',        // 20
    '',                                                       // 21
    '        [HttpGet("{id}")]',                              // 22
    '        public async Task<decimal> CalcularAsync(int id)', // 23
    '        {',                                              // 24
    '            return await Task.FromResult(_total);',      // 25
    '        }',                                              // 26
    '',                                                       // 27
    '        public void Limpiar()',                          // 28
    '        {',                                              // 29
    '            // sin llaves { aqui',                       // 30
    '        }',                                              // 31
    '',                                                       // 32
    '        ~Factura()',                                     // 33
    '        {',                                              // 34
    '        }',                                              // 35
    '    }',                                                  // 36
    '',                                                       // 37
    '    public struct Punto { public int X; }',              // 38
    '',                                                       // 39
    '    public interface IDocumento',                        // 40
    '    {',                                                  // 41
    '        void Imprimir();',                               // 42
    '    }',                                                  // 43
    '',                                                       // 44
    '    public enum Estado { Abierta, Cerrada }',            // 45
    '}']);                                                    // 46
end;

function ContieneContexto(const AArchivo: TArchivoEncontrado; const AContexto: string): Boolean;
var
  LLinea: TLineaEncontrada;
begin
  Result := False;
  for LLinea in AArchivo.Lineas do
    if LLinea.Contexto = AContexto then
      Exit(True);
end;

procedure TTestsLenguajes.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-lenguajes-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsLenguajes.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsLenguajes.Escribir(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
end;

procedure TTestsLenguajes.IndexarCarpeta(const ANombre: string; const AExtensiones: TArray<string>);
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

function TTestsLenguajes.Analizar(const AExtension, ATexto: string): TResultadoAnalisis;
begin
  Result := FRegistro.Obtener(AExtension).Analizar(ATexto);
end;

function TTestsLenguajes.Indice(const AAnalisis: TResultadoAnalisis; const ANombre: string): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to Integer(Length(AAnalisis.Simbolos)) - 1 do
    if AAnalisis.Simbolos[I].Nombre = ANombre then
      Exit(I);
end;

function TTestsLenguajes.Existe(const AAnalisis: TResultadoAnalisis; const ANombre, ATipo, APadre: string;
  AInicio, AFin: Integer): Boolean;
var
  LSimbolo: TSimboloAnalizado;
begin
  Result := False;
  for LSimbolo in AAnalisis.Simbolos do
    if (LSimbolo.Nombre = ANombre) and (LSimbolo.Tipo = ATipo) and (LSimbolo.Padre = APadre) and
      (LSimbolo.LineaInicio = AInicio) and (LSimbolo.LineaFin = AFin) then
      Exit(True);
end;

function TTestsLenguajes.TieneReferencia(const AAnalisis: TResultadoAnalisis; const ANombre: string): Boolean;
var
  LReferencia: TReferenciaAnalizada;
begin
  Result := False;
  for LReferencia in AAnalisis.Referencias do
    if LReferencia.Nombre = LowerCase(ANombre) then
      Exit(True);
end;

procedure TTestsLenguajes.LosRegistrosConocenLasExtensiones;
begin
  Assert.IsTrue(FRegistro.TieneAnalizador('py'));
  Assert.IsTrue(FRegistro.TieneAnalizador('PY'));
  Assert.IsTrue(FRegistro.TieneAnalizador('js'));
  Assert.IsTrue(FRegistro.TieneAnalizador('mjs'));
  Assert.IsTrue(FRegistro.TieneAnalizador('ts'));
  Assert.IsTrue(FRegistro.TieneAnalizador('tsx'));
  Assert.IsTrue(FRegistro.TieneAnalizador('cs'));
  Assert.IsTrue(FRegistro.TieneAnalizador('as'));
  Assert.IsFalse(FRegistro.TieneAnalizador('txt'));
end;

procedure TTestsLenguajes.PythonSimbolosConTipoPadreYRango;
var
  LAnalisis: TResultadoAnalisis;
  I: Integer;
begin
  LAnalisis := Analizar('py', MuestraPython);

  I := Indice(LAnalisis, 'LIMITE');
  Assert.IsTrue(I >= 0, 'constante de módulo');
  Assert.AreEqual('const', LAnalisis.Simbolos[I].Tipo);
  Assert.AreEqual('', LAnalisis.Simbolos[I].Padre);
  Assert.AreEqual(3, LAnalisis.Simbolos[I].LineaFin);

  I := Indice(LAnalisis, 'Calculadora');
  Assert.IsTrue(I >= 0, 'clase');
  Assert.AreEqual('clase', LAnalisis.Simbolos[I].Tipo);
  Assert.AreEqual('class Calculadora(Base)', LAnalisis.Simbolos[I].Firma);
  Assert.AreEqual(6, LAnalisis.Simbolos[I].LineaInicio);
  Assert.AreEqual(24, LAnalisis.Simbolos[I].LineaFin, 'la clase termina en su última línea de código');

  Assert.IsTrue(Existe(LAnalisis, '__init__', 'constructor', 'Calculadora', 9, 10), 'constructor');
  Assert.IsTrue(Existe(LAnalisis, 'sumar', 'function', 'Calculadora', 20, 21), 'async def');
  Assert.IsTrue(Existe(LAnalisis, 'mostrar', 'procedure', 'Calculadora', 23, 24), '-> None es procedimiento');
  Assert.IsTrue(Existe(LAnalisis, 'funcion_libre', 'function', '', 26, 27), 'función fuera de la clase');

  I := Indice(LAnalisis, 'sumar');
  Assert.AreEqual('async def sumar(self, a, b)', LAnalisis.Simbolos[I].Firma);
  Assert.IsTrue(Indice(LAnalisis, 'import') < 0, 'import no es un símbolo');
  Assert.IsTrue(Indice(LAnalisis, 'ver') < 0, 'asignación en minúsculas no es constante');
end;

procedure TTestsLenguajes.PythonDecoradoresYPropiedades;
var
  LAnalisis: TResultadoAnalisis;
begin
  LAnalisis := Analizar('py', MuestraPython);
  // El decorador de la línea previa forma parte del símbolo: el rango empieza en @property y @total.setter.
  Assert.IsTrue(Existe(LAnalisis, 'total', 'property', 'Calculadora', 12, 14), 'getter con @property');
  Assert.IsTrue(Existe(LAnalisis, 'total', 'property', 'Calculadora', 16, 18), 'setter con @total.setter');
end;

procedure TTestsLenguajes.PythonCadenasYComentariosNoProducenSimbolos;
var
  LAnalisis: TResultadoAnalisis;
begin
  LAnalisis := Analizar('py', MuestraPython);
  Assert.IsTrue(Indice(LAnalisis, 'falsa') < 0, 'def dentro de un docstring');
  Assert.IsFalse(TieneReferencia(LAnalisis, 'hola'), 'texto de una cadena');
  Assert.IsFalse(TieneReferencia(LAnalisis, 'comentario'), 'texto de un comentario');
  Assert.IsFalse(TieneReferencia(LAnalisis, 'docstring'), 'palabra del docstring');
  Assert.IsFalse(TieneReferencia(LAnalisis, 'return'), 'palabra reservada');
  Assert.IsTrue(TieneReferencia(LAnalisis, 'nombre'), 'identificador de código');
end;

procedure TTestsLenguajes.PythonLineaContinuadaEntreParentesis;
var
  LAnalisis: TResultadoAnalisis;
begin
  LAnalisis := Analizar('py', Unir(['def larga(a,', '          b):', '    return a', 'otra = 1']));
  Assert.IsTrue(Existe(LAnalisis, 'larga', 'function', '', 1, 3), 'la firma ocupa dos líneas');
  Assert.AreEqual('def larga(a,', Trim(LAnalisis.Simbolos[Indice(LAnalisis, 'larga')].Firma).Replace(sLineBreak, ''),
    'la firma se queda con su primera línea');
end;

procedure TTestsLenguajes.PythonImportsDanDependencias;
var
  LAnalisis: TResultadoAnalisis;
  LNombres: TArray<string>;
  I: Integer;
begin
  LAnalisis := Analizar('py', Unir([
    'import os, sys as sistema',
    'import paquete.modulo',
    'from .hermano import algo',
    'from . import utilidades, otro as o',
    'from __future__ import annotations',
    'from typing import (List,',
    '    Dict)',
    '# import comentado',
    'texto = "import en una cadena"',
    'def f():',
    '    import json',
    '    from x.y.z import *',
    'import os']));
  SetLength(LNombres, Length(LAnalisis.Dependencias));
  for I := 0 to Integer(High(LNombres)) do
  begin
    LNombres[I] := LAnalisis.Dependencias[I].Nombre;
    Assert.AreEqual('import', LAnalisis.Dependencias[I].Seccion);
  end;
  // Analizar deja los import como están escritos (con puntos y candidatos «?»); CompletarModulo los resuelve en disco.
  Assert.AreEqual('os,sys,paquete.modulo,.hermano,?.hermano.algo,?.utilidades,?.otro,typing,?typing.List,json,x.y.z',
    string.Join(',', LNombres), 'sin alias, sin __future__, sin comentarios ni cadenas y sin repetir');
end;

procedure TTestsLenguajes.PythonScriptsSinPaqueteLlevanSuCarpeta;
var
  LRaiz, LScript: string;
begin
  // Dos scripts sin __init__.py con el mismo nombre en carpetas distintas: antes los dos eran «alta».
  LRaiz := TPath.Combine(FRaiz, 'scripts');
  Escribir(TPath.Combine(LRaiz, 'uno\alta.py'), 'x = 1');
  Escribir(TPath.Combine(LRaiz, 'dos\alta.py'), 'x = 2');
  Escribir(TPath.Combine(LRaiz, 'raiz.py'), 'x = 3');
  Assert.AreEqual('uno.alta', TAnalizadorPython.ModuloDeRuta(TPath.Combine(LRaiz, 'uno\alta.py'), LRaiz));
  Assert.AreEqual('dos.alta', TAnalizadorPython.ModuloDeRuta(TPath.Combine(LRaiz, 'dos\alta.py'), LRaiz));
  LScript := TAnalizadorPython.ModuloDeRuta(TPath.Combine(LRaiz, 'raiz.py'), LRaiz);
  Assert.AreEqual('raiz', LScript, 'en la raíz del trabajo no lleva carpeta');
  Assert.AreEqual('alta', TAnalizadorPython.ModuloDeRuta(TPath.Combine(LRaiz, 'uno\alta.py'), ''),
    'sin raíz conocida, se queda con su nombre');
end;

procedure TTestsLenguajes.PythonVisibilidadPorGuionBajo;
var
  LAnalisis: TResultadoAnalisis;
begin
  LAnalisis := Analizar('py', Unir([
    'def publica():',
    '    pass',
    'def _privada():',
    '    pass',
    'class _Interna:',
    '    def __repr__(self):',
    '        pass',
    '    def __oculto(self):',
    '        pass']));
  Assert.IsTrue(LAnalisis.Simbolos[Indice(LAnalisis, 'publica')].Publico);
  Assert.IsFalse(LAnalisis.Simbolos[Indice(LAnalisis, '_privada')].Publico, 'empieza por _');
  Assert.IsFalse(LAnalisis.Simbolos[Indice(LAnalisis, '_Interna')].Publico);
  Assert.IsTrue(LAnalisis.Simbolos[Indice(LAnalisis, '__repr__')].Publico, 'los __dunder__ son públicos');
  Assert.IsFalse(LAnalisis.Simbolos[Indice(LAnalisis, '__oculto')].Publico, 'name mangling: privado');
end;

procedure TTestsLenguajes.PythonModuloPorNombreDeArchivo;
var
  LAnalisis: TResultadoAnalisis;
  LPython: TAnalizadorPython;
  LModulo: TSimboloAnalizado;
begin
  Assert.AreEqual('modulo', TAnalizadorPython.ModuloDeRuta('C:\proyecto\paquete\modulo.py', ''));
  Assert.AreEqual('paquete', TAnalizadorPython.ModuloDeRuta('C:\proyecto\paquete\__init__.py', ''), 'el paquete');
  LPython := TAnalizadorPython.Create;
  try
    LAnalisis := LPython.Analizar(MuestraPython);
    LPython.CompletarModulo('C:\proyecto\calculadora.py', '', LAnalisis);
  finally
    LPython.Free;
  end;
  LModulo := LAnalisis.Simbolos[High(LAnalisis.Simbolos)];
  Assert.AreEqual('calculadora', LModulo.Nombre, 'el módulo va al final: los fragmentos apuntan por índice');
  Assert.AreEqual('unit', LModulo.Tipo);
  Assert.AreEqual(1, LModulo.LineaInicio);
  Assert.AreEqual(27, LModulo.LineaFin, 'abarca el archivo');
end;

/// <summary>
/// Árbol parecido al de un proyecto real: pk es un paquete con nucleo y cli; pk\otro\config.py está en una carpeta que
/// no es paquete (otro módulo «config», como en third_party). Devuelve la carpeta que contiene pk.
/// </summary>
function TTestsLenguajes.CrearArbolPython(const ANombre: string): string;
begin
  Result := TPath.Combine(FRaiz, ANombre);
  Escribir(TPath.Combine(Result, 'pk\__init__.py'), '');
  Escribir(TPath.Combine(Result, 'pk\nucleo\__init__.py'), '');
  Escribir(TPath.Combine(Result, 'pk\nucleo\config.py'), 'LIMITE = 1');
  Escribir(TPath.Combine(Result, 'pk\otro\config.py'), 'LIMITE = 2');
  Escribir(TPath.Combine(Result, 'pk\cli\__init__.py'), '');
  Escribir(TPath.Combine(Result, 'pk\cli\hermano.py'), 'def h(): pass');
  Escribir(TPath.Combine(Result, 'pk\cli\app.py'), Unir([
    'from ..nucleo import config',
    'from .hermano import h',
    'import pk.nucleo.config',
    'from pk.nucleo import config as otro_nombre',
    'import json',
    'from . import hermano, no_existe']));
end;

procedure TTestsLenguajes.PythonModuloLlevaElNombreDeSuPaquete;
var
  LRaiz: string;
begin
  LRaiz := CrearArbolPython('modulos');
  Assert.AreEqual('pk.nucleo.config', TAnalizadorPython.ModuloDeRuta(TPath.Combine(LRaiz, 'pk\nucleo\config.py'), LRaiz));
  Assert.AreEqual('pk.cli.app', TAnalizadorPython.ModuloDeRuta(TPath.Combine(LRaiz, 'pk\cli\app.py'), LRaiz));
  Assert.AreEqual('pk.nucleo', TAnalizadorPython.ModuloDeRuta(TPath.Combine(LRaiz, 'pk\nucleo\__init__.py'), LRaiz), 'el paquete');
  Assert.AreEqual('pk', TAnalizadorPython.ModuloDeRuta(TPath.Combine(LRaiz, 'pk\__init__.py'), LRaiz));
  // pk\otro no es un paquete (sin __init__.py): su nombre lleva su carpeta, así que no se confunde con pk.nucleo.config.
  Assert.AreEqual('pk.otro.config', TAnalizadorPython.ModuloDeRuta(TPath.Combine(LRaiz, 'pk\otro\config.py'), LRaiz),
    'dos config distintos: ya no se confunden');
end;

procedure TTestsLenguajes.PythonImportsSeResuelvenContraElDisco;
var
  LAnalisis: TResultadoAnalisis;
  LPython: TAnalizadorPython;
  LRuta, LRaizArbol: string;
  LNombres: TArray<string>;
  I: Integer;
begin
  LRaizArbol := CrearArbolPython('resolver');
  LRuta := TPath.Combine(LRaizArbol, 'pk\cli\app.py');
  LPython := TAnalizadorPython.Create;
  try
    LAnalisis := LPython.Analizar(TFile.ReadAllText(LRuta, TEncoding.UTF8));
    LPython.CompletarModulo(LRuta, LRaizArbol, LAnalisis);
  finally
    LPython.Free;
  end;
  SetLength(LNombres, Length(LAnalisis.Dependencias));
  for I := 0 to Integer(High(LNombres)) do
    LNombres[I] := LAnalisis.Dependencias[I].Nombre;
  // ..nucleo (paquete) y su submódulo config; .hermano; json queda fuera del proyecto. «h» y «no_existe» no son
  // archivos: eran nombres dentro de un módulo o no existen, y no son dependencias. El import absoluto de pk.nucleo.config
  // y el de «from pk.nucleo import config» dan lo mismo que el relativo: sin repetidos.
  Assert.AreEqual('pk.nucleo,pk.nucleo.config,pk.cli.hermano,json', string.Join(',', LNombres));
  Assert.AreEqual('pk.cli.app', LAnalisis.Simbolos[High(LAnalisis.Simbolos)].Nombre);
  Assert.IsTrue(LAnalisis.Simbolos[High(LAnalisis.Simbolos)].Firma.StartsWith('módulo Python v2 '),
    'la marca con la que el motor reconoce los módulos con paquete');
end;

procedure TTestsLenguajes.IntegracionPythonConDosModulosConElMismoNombre;
var
  LUsadaPor, LUsadaPorOtro: TArray<TRelacionUnidad>;
  LRelacion: TRelacionUnidad;
  LApp: Boolean;
begin
  CrearArbolPython('doble');
  IndexarCarpeta('doble', ['py']);
  // Antes los dos config eran el mismo nombre y cualquier import de «config» contaba para los dos.
  LUsadaPor := TDependencias.UsadaPor('pk.nucleo.config', '');
  LApp := False;
  for LRelacion in LUsadaPor do
    if SameText(LRelacion.Nombre, 'pk.cli.app') then
      LApp := True;
  Assert.IsTrue(LApp, 'pk.cli.app usa pk.nucleo.config');
  LUsadaPorOtro := TDependencias.UsadaPor('config', '');
  Assert.AreEqual(0, Integer(Length(LUsadaPorOtro)), 'nadie usa el config de pk\otro');
end;

procedure TTestsLenguajes.IntegracionPythonDependencias;
var
  LUsa, LUsadaPor: TArray<TRelacionUnidad>;
  LRelacion: TRelacionUnidad;
  LUtilidades, LOs, LApp: Boolean;
begin
  Escribir(TPath.Combine(FRaiz, 'pydep\app.py'), Unir(['from utilidades import sumar', 'import os', '',
    'def main():', '    return sumar(1, 2)']));
  Escribir(TPath.Combine(FRaiz, 'pydep\utilidades.py'), Unir(['def sumar(a, b):', '    return a + b']));
  IndexarCarpeta('pydep', ['py']);

  LUsa := TDependencias.Usa('app', '');
  LUtilidades := False;
  LOs := False;
  for LRelacion in LUsa do
  begin
    if LRelacion.Nombre = 'utilidades' then
      LUtilidades := LRelacion.ArchivoId > 0;
    if LRelacion.Nombre = 'os' then
      LOs := LRelacion.ArchivoId = 0;
  end;
  Assert.IsTrue(LUtilidades, 'app usa utilidades y se enlaza con su archivo');
  Assert.IsTrue(LOs, 'os es externo: no está en el índice');

  LUsadaPor := TDependencias.UsadaPor('utilidades', '');
  LApp := False;
  for LRelacion in LUsadaPor do
    if SameText(LRelacion.Nombre, 'app') then
      LApp := True;
  Assert.IsTrue(LApp, 'utilidades la usa app');
end;

procedure TTestsLenguajes.PythonYaIndexadoRecibeSuModulo;
var
  LId: Integer;
  LMotor: TMotorIndexador;
  LConsulta: TFDQuery;

  function Modulos: Integer;
  begin
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := FConexion;
      LConsulta.Open('SELECT COUNT(*) FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
        'WHERE s.tipo = ''unit'' AND a.trabajo_id = ?', [LId]);
      Result := LConsulta.Fields[0].AsInteger;
    finally
      LConsulta.Free;
    end;
  end;

  procedure Indexar;
  begin
    LMotor := TMotorIndexador.Create(FConexion, FRegistro);
    try
      LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, LId));
    finally
      LMotor.Free;
    end;
  end;

begin
  // Un índice anterior a esta versión: el .py está indexado pero sin su símbolo de módulo.
  Escribir(TPath.Combine(FRaiz, 'pyviejo\viejo.py'), Unir(['def f():', '    pass']));
  LId := TRepositorioTrabajos.Crear(FConexion, 'pyviejo', TPath.Combine(FRaiz, 'pyviejo'), ['py'], [], MegaByte);
  Indexar;
  Assert.AreEqual(1, Modulos, 'indexado ahora, ya trae su módulo');
  FConexion.ExecSQL('DELETE FROM simbolos WHERE tipo = ''unit'' AND archivo_id IN ' +
    '(SELECT id FROM archivos WHERE trabajo_id = ?)', [LId]);
  Assert.AreEqual(0, Modulos);

  // Reindexar sin tocar el archivo: el atajo de «sin cambios» no vale mientras le falte el módulo.
  Indexar;
  Assert.AreEqual(1, Modulos, 'el archivo sin cambios recibe su módulo al reindexar');
end;

procedure TTestsLenguajes.JavaScriptSimbolosYRangos;
var
  LAnalisis: TResultadoAnalisis;
begin
  LAnalisis := Analizar('ts', MuestraJavaScript);
  Assert.IsTrue(Existe(LAnalisis, 'LIMITE', 'const', '', 4, 4), 'constante exportada');
  Assert.IsTrue(Existe(LAnalisis, 'principal', 'function', '', 6, 11), 'función exportada por defecto');
  Assert.IsTrue(Existe(LAnalisis, 'Servicio', 'clase', '', 13, 28), 'clase');
  Assert.IsTrue(Existe(LAnalisis, 'constructor', 'constructor', 'Servicio', 15, 18), 'constructor');
  Assert.IsTrue(Existe(LAnalisis, 'cargar', 'function', 'Servicio', 19, 21), 'método async');
  Assert.IsTrue(Existe(LAnalisis, 'tamanio', 'property', 'Servicio', 22, 24), 'get');
  Assert.IsTrue(Existe(LAnalisis, 'flecha', 'function', 'Servicio', 25, 27), 'campo con función flecha');
  Assert.IsTrue(Existe(LAnalisis, 'sumar', 'function', '', 30, 30), 'const con función flecha');
  Assert.IsTrue(Existe(LAnalisis, 'grande', 'function', '', 31, 33), 'const con async function');
  Assert.IsTrue(Existe(LAnalisis, 'Opciones', 'interfaz', '', 34, 36), 'interface');
  Assert.IsTrue(Existe(LAnalisis, 'Id', 'type', '', 37, 37), 'alias de tipo');
  Assert.IsTrue(Existe(LAnalisis, 'Color', 'type', '', 38, 38), 'enum');
  Assert.IsTrue(Existe(LAnalisis, 'otra', 'procedure', '', 39, 40), 'función con : void');
  Assert.IsTrue(Indice(LAnalisis, 'total') < 0, 'propiedad estática sin función no es símbolo');
  Assert.IsTrue(Indice(LAnalisis, 'activo') < 0, 'miembro de interfaz sin función no es símbolo');
end;

procedure TTestsLenguajes.JavaScriptLlavesEnCadenasYComentarios;
var
  LAnalisis: TResultadoAnalisis;
begin
  LAnalisis := Analizar('ts', MuestraJavaScript);
  // Las llaves de cadenas, plantillas, comentarios y regex no cierran bloques: principal termina en la línea 11.
  Assert.AreEqual(11, LAnalisis.Simbolos[Indice(LAnalisis, 'principal')].LineaFin);
  Assert.AreEqual(28, LAnalisis.Simbolos[Indice(LAnalisis, 'Servicio')].LineaFin);
  Assert.IsFalse(TieneReferencia(LAnalisis, 'falsa'), 'texto de un comentario');
  Assert.IsFalse(TieneReferencia(LAnalisis, 'cadena'), 'texto de un comentario');
  Assert.IsFalse(TieneReferencia(LAnalisis, 'bloque'), 'texto de un comentario de bloque');
  Assert.IsFalse(TieneReferencia(LAnalisis, 'valor'), 'texto de una plantilla');
  Assert.IsTrue(TieneReferencia(LAnalisis, 'nombre'));
end;

procedure TTestsLenguajes.JavaScriptFragmentosDeRutina;
var
  LAnalisis: TResultadoAnalisis;
  LFragmento: TFragmentoAnalizado;
  LIndice: Integer;
  LEncontrado, LSeccion: Boolean;
begin
  LAnalisis := Analizar('js', MuestraJavaScript);
  LIndice := Indice(LAnalisis, 'principal');
  Assert.IsTrue(LIndice >= 0);
  LEncontrado := False;
  LSeccion := False;
  for LFragmento in LAnalisis.Fragmentos do
  begin
    if LFragmento.SimboloIndice = LIndice then
    begin
      LEncontrado := True;
      Assert.IsTrue(LFragmento.Texto.Contains('return a + b'), 'texto de la función');
      Assert.AreEqual(6, LFragmento.LineaInicio);
      Assert.AreEqual(11, LFragmento.LineaFin);
    end;
    if (LFragmento.SimboloIndice = -1) and LFragmento.Texto.Contains('import x from') then
      LSeccion := True;
  end;
  Assert.IsTrue(LEncontrado, 'fragmento de la rutina');
  Assert.IsTrue(LSeccion, 'fragmento de sección con el import');
end;

procedure TTestsLenguajes.JavaScriptNoSaleSimboloSinTipo;
var
  LAnalisis: TResultadoAnalisis;
  LSimbolo: TSimboloAnalizado;
begin
  // «type: string» dentro de un objeto no es una declaración. Antes salía como símbolo sin tipo y la base lo rechazaba.
  LAnalisis := Analizar('ts', Unir([
    'const config = {',
    '  type: string,',
    '  kind: 1',
    '};',
    'type Props = { a: number };']));
  for LSimbolo in LAnalisis.Simbolos do
    Assert.AreNotEqual('', LSimbolo.Tipo, 'símbolo sin tipo: ' + LSimbolo.Nombre);
  Assert.IsTrue(Indice(LAnalisis, 'Props') >= 0, 'el alias de tipo sí se reconoce');
end;

procedure TTestsLenguajes.CSharpSimbolosYAtributos;
var
  LAnalisis: TResultadoAnalisis;
begin
  LAnalisis := Analizar('cs', MuestraCSharp);
  Assert.IsTrue(Existe(LAnalisis, 'Facturacion.Core', 'unit', '', 3, 46), 'namespace');
  Assert.IsTrue(Existe(LAnalisis, 'Factura', 'clase', '', 5, 36), 'clase con atributo previo');
  Assert.IsTrue(Existe(LAnalisis, 'MaximoLineas', 'const', 'Factura', 8, 8), 'constante de miembro');
  Assert.IsTrue(Existe(LAnalisis, 'Factura', 'constructor', 'Factura', 11, 16), 'constructor');
  Assert.IsTrue(Existe(LAnalisis, 'Cliente', 'property', 'Factura', 18, 18), 'propiedad { get; set; }');
  Assert.IsTrue(Existe(LAnalisis, 'Total', 'property', 'Factura', 20, 20), 'propiedad con =>');
  Assert.IsTrue(Existe(LAnalisis, 'CalcularAsync', 'function', 'Factura', 22, 26), 'método con atributo');
  Assert.IsTrue(Existe(LAnalisis, 'Limpiar', 'procedure', 'Factura', 28, 31), 'método void');
  Assert.IsTrue(Existe(LAnalisis, 'Factura', 'destructor', 'Factura', 33, 35), 'destructor');
  Assert.IsTrue(Existe(LAnalisis, 'Punto', 'record', '', 38, 38), 'struct');
  Assert.IsTrue(Existe(LAnalisis, 'IDocumento', 'interfaz', '', 40, 43), 'interface');
  Assert.IsTrue(Existe(LAnalisis, 'Imprimir', 'procedure', 'IDocumento', 42, 42), 'miembro de interface');
  Assert.IsTrue(Existe(LAnalisis, 'Estado', 'type', '', 45, 45), 'enum');
  Assert.IsTrue(Indice(LAnalisis, '_total') < 0, 'campo sin función no es símbolo');
end;

procedure TTestsLenguajes.CSharpCadenasVerbatimYLlaves;
var
  LAnalisis: TResultadoAnalisis;
begin
  LAnalisis := Analizar('cs', MuestraCSharp);
  // Las llaves de @"" (con "" escapadas) y de $"" no cierran bloques: Factura termina en la línea 36.
  Assert.AreEqual(36, LAnalisis.Simbolos[Indice(LAnalisis, 'Factura')].LineaFin);
  Assert.IsFalse(TieneReferencia(LAnalisis, 'bloque'), 'texto de una cadena @""');
  Assert.IsFalse(TieneReferencia(LAnalisis, 'valor'), 'texto de una cadena $""');
  Assert.IsFalse(TieneReferencia(LAnalisis, 'llaves'), 'texto de un comentario');
  Assert.IsTrue(TieneReferencia(LAnalisis, 'cliente'));
  Assert.IsTrue(TieneReferencia(LAnalisis, 'total'));
end;

procedure TTestsLenguajes.CodigoTruncadoNoLanzaExcepciones;
const
  Entradas: array[0..14] of string = ('def f(', 'class A', '"""sin cerrar', '}}}]]])', 'function f( {',
    '/* sin cerrar', '`plantilla', '[Atributo', 'class A { void M() { ', '@"sin cerrar', '{{{', 'const x = (a) =>',
    'namespace', 'enum { ', '"');
var
  LExtensiones: TArray<string>;
  LExtension, LEntrada: string;
  LAnalisis: TResultadoAnalisis;
  LSimbolo: TSimboloAnalizado;
begin
  LExtensiones := ['py', 'ts', 'cs'];
  for LExtension in LExtensiones do
    for LEntrada in Entradas do
    begin
      LAnalisis := Analizar(LExtension, LEntrada);
      for LSimbolo in LAnalisis.Simbolos do
        Assert.IsTrue(LSimbolo.LineaFin >= LSimbolo.LineaInicio, LExtension + ': rango válido en «' + LEntrada + '»');
    end;
  for LExtension in LExtensiones do
  begin
    LAnalisis := Analizar(LExtension, '');
    Assert.AreEqual(0, Integer(Length(LAnalisis.Simbolos)), 'texto vacío');
    Assert.AreEqual(0, Integer(Length(LAnalisis.Lineas)), 'texto vacío');
  end;
  // Muchas llaves sin cerrar y un bloque muy anidado: el análisis termina.
  LAnalisis := Analizar('cs', Unir(['class A {', 'class B {', 'void M() {', '{', '{', '}', '"']));
  Assert.AreEqual(7, Integer(Length(LAnalisis.Lineas)));
end;

procedure TTestsLenguajes.IntegracionPython;
var
  LTotal: Integer;
  LArchivos, LUsos: TArray<TArchivoEncontrado>;
begin
  Escribir(TPath.Combine(FRaiz, 'py\calculadora.py'), MuestraPython);
  IndexarCarpeta('py', ['py']);
  LArchivos := TBuscador.Archivos(TParserConsulta.Analizar('sym:sumar'), 1, LTotal);
  Assert.AreEqual(1, Integer(Length(LArchivos)), 'sym:sumar encuentra el archivo .py');
  Assert.AreEqual('py', LArchivos[0].Extension);
  LArchivos := TBuscador.Contenido(TParserConsulta.Analizar('sumar sym:sumar'), 1, LTotal);
  Assert.AreEqual(1, Integer(Length(LArchivos)));
  Assert.IsTrue(ContieneContexto(LArchivos[0], 'Calculadora.sumar'), 'contexto «en Clase.método»');
  LUsos := TBuscador.Usos('sumar', TParserConsulta.Analizar(''), 1, LTotal);
  Assert.IsTrue(Integer(Length(LUsos)) >= 1, 'Usos de sumar');
end;

procedure TTestsLenguajes.IntegracionTypeScript;
var
  LTotal: Integer;
  LArchivos: TArray<TArchivoEncontrado>;
begin
  Escribir(TPath.Combine(FRaiz, 'ts\servicio.ts'), MuestraJavaScript);
  IndexarCarpeta('ts', ['ts']);
  LArchivos := TBuscador.Archivos(TParserConsulta.Analizar('sym:cargar'), 1, LTotal);
  Assert.AreEqual(1, Integer(Length(LArchivos)), 'sym:cargar encuentra el archivo .ts');
  Assert.AreEqual('ts', LArchivos[0].Extension);
  LArchivos := TBuscador.Contenido(TParserConsulta.Analizar('cargar sym:cargar'), 1, LTotal);
  Assert.AreEqual(1, Integer(Length(LArchivos)));
  Assert.IsTrue(ContieneContexto(LArchivos[0], 'Servicio.cargar'), 'contexto «en Clase.método»');
end;

procedure TTestsLenguajes.IntegracionCSharp;
var
  LTotal: Integer;
  LArchivos: TArray<TArchivoEncontrado>;
begin
  Escribir(TPath.Combine(FRaiz, 'cs\factura.cs'), MuestraCSharp);
  IndexarCarpeta('cs', ['cs']);
  LArchivos := TBuscador.Archivos(TParserConsulta.Analizar('sym:CalcularAsync'), 1, LTotal);
  Assert.AreEqual(1, Integer(Length(LArchivos)), 'sym:CalcularAsync encuentra el archivo .cs');
  Assert.AreEqual('cs', LArchivos[0].Extension);
  LArchivos := TBuscador.Contenido(TParserConsulta.Analizar('CalcularAsync sym:CalcularAsync'), 1, LTotal);
  Assert.AreEqual(1, Integer(Length(LArchivos)));
  Assert.IsTrue(ContieneContexto(LArchivos[0], 'Factura.CalcularAsync'), 'contexto «en Clase.método»');
end;

/// <summary>El tipo de la referencia a ANombre en ALinea; '-' si no hay ninguna, '*' si hay varias.</summary>
function TipoDeReferencia(const AAnalisis: TResultadoAnalisis; const ANombre: string; ALinea: Integer): string;
var
  LReferencia: TReferenciaAnalizada;
begin
  Result := '-';
  for LReferencia in AAnalisis.Referencias do
    if (LReferencia.Linea = ALinea) and (LReferencia.Nombre = ANombre) then
      if Result = '-' then
        Result := LReferencia.Tipo
      else
        Result := '*';
end;

procedure TTestsLenguajes.CSharpReferenciasLlevanElTipoDelCalificador;
var
  LAnalisis: TResultadoAnalisis;
begin
  LAnalisis := Analizar('cs', string.Join(sLineBreak, [
    'namespace MiApp.Datos {',                                  // 1
    '  public class Buzon {',                                   // 2
    '    private Otra _otra;',                                  // 3
    '    public Otra Propia { get; set; }',                     // 4
    '    public void Leer(Otra parametro) {',                   // 5
    '      _otra.Leer();',                                      // 6 campo
    '      this.Leer(parametro);',                              // 7 this
    '      parametro.Leer();',                                  // 8 parámetro
    '      var local = new Otra();',                            // 9
    '      local.Leer();',                                      // 10 var = new
    '      Propia.Leer();',                                     // 11 propiedad
    '      Console.WriteLine("x");',                            // 12 nombre de clase
    '      desconocido.Leer();',                                // 13 sin declarar
    '      a.b.Leer();',                                        // 14 cadena
    '    }',
    '  }',
    '}']));
  Assert.AreEqual('otra', TipoDeReferencia(LAnalisis, 'leer', 6), 'un campo');
  Assert.AreEqual('buzon', TipoDeReferencia(LAnalisis, 'leer', 7), 'this es la clase');
  Assert.AreEqual('otra', TipoDeReferencia(LAnalisis, 'leer', 8), 'un parámetro');
  Assert.AreEqual('otra', TipoDeReferencia(LAnalisis, 'leer', 10), 'var x = new T');
  Assert.AreEqual('otra', TipoDeReferencia(LAnalisis, 'leer', 11), 'una propiedad');
  Assert.AreEqual('console', TipoDeReferencia(LAnalisis, 'writeline', 12), 'un nombre de clase');
  Assert.AreEqual('', TipoDeReferencia(LAnalisis, 'leer', 13), 'lo que no está declarado no tiene tipo');
  Assert.AreEqual('', TipoDeReferencia(LAnalisis, 'leer', 14), 'el final de una cadena tampoco');
end;

procedure TTestsLenguajes.CSharpUsingDanDependenciasYElNamespaceSuMarca;
var
  LAnalisis: TResultadoAnalisis;
  LDependencia: TDependenciaAnalizada;
  LNombres: string;
  LSimbolo: TSimboloAnalizado;
begin
  LAnalisis := Analizar('cs', string.Join(sLineBreak, [
    'using System;', 'global using MiApp.Comun;', 'using static System.Math;', 'using Alias = MiApp.Otro;',
    'namespace MiApp.Datos;', 'public class C {', '  void F() {', '    using (var x = Abrir()) { }', '    using var y = Abrir();',
    '  }', '}']));
  LNombres := '';
  for LDependencia in LAnalisis.Dependencias do
    LNombres := LNombres + LDependencia.Nombre + '(' + LDependencia.Seccion + ');';
  Assert.AreEqual('System(using);MiApp.Comun(using);', LNombres,
    'los using de nivel superior; no los static, los alias ni los de una sentencia');
  for LSimbolo in LAnalisis.Simbolos do
    if LSimbolo.Tipo = 'unit' then
      Assert.StartsWith('espacio C# v2 ', LSimbolo.Firma, 'la marca que hace reanalizar los .cs de antes');
end;

procedure TTestsLenguajes.JavaScriptReferenciasLlevanElTipoDelCalificador;
var
  LAnalisis: TResultadoAnalisis;
begin
  LAnalisis := Analizar('js', string.Join(sLineBreak, [
    'class Servicio {',                                         // 1
    '  ejecutar() {',                                           // 2
    '    this.guardar();',                                      // 3
    '    const repo = new Repositorio();',                      // 4
    '    repo.guardar();',                                      // 5
    '    otro.guardar();',                                      // 6
    '  }',
    '}']));
  Assert.AreEqual('servicio', TipoDeReferencia(LAnalisis, 'guardar', 3), 'this es la clase');
  Assert.AreEqual('repositorio', TipoDeReferencia(LAnalisis, 'guardar', 5), 'const x = new T');
  Assert.AreEqual('', TipoDeReferencia(LAnalisis, 'guardar', 6));
end;

procedure TTestsLenguajes.JavaScriptImportsSeResuelvenContraElDisco;
var
  LRaiz, LRuta: string;
  LAnalisis: TResultadoAnalisis;
  LModulo: IAnalizadorConModulo;
  LDependencia: TDependenciaAnalizada;
  LNombres, LUnidad: string;
  LSimbolo: TSimboloAnalizado;
begin
  LRaiz := TPath.Combine(FRaiz, 'web');
  Escribir(TPath.Combine(LRaiz, 'src\util.ts'), 'export const x = 1;');
  Escribir(TPath.Combine(LRaiz, 'src\comun\index.js'), 'export const y = 2;');
  Escribir(TPath.Combine(LRaiz, 'lib\b.mjs'), 'export const z = 3;');
  LRuta := TPath.Combine(LRaiz, 'src\app.js');
  Escribir(LRuta, string.Join(sLineBreak, [
    'import { x } from ''./util'';', 'import ''./comun'';', 'export { z } from "../lib/b.mjs";',
    'const r = require(''react'');', 'const f = await import(''./falta'');', '// import nada from ''./comentado'';']));
  LAnalisis := Analizar('js', TFile.ReadAllText(LRuta));
  Assert.IsTrue(Supports(FRegistro.Obtener('js'), IAnalizadorConModulo, LModulo), 'JavaScript nombra el módulo por el archivo');
  LModulo.CompletarModulo(LRuta, LRaiz, LAnalisis);
  LNombres := '';
  for LDependencia in LAnalisis.Dependencias do
    LNombres := LNombres + LDependencia.Nombre + ';';
  Assert.AreEqual('src/util;src/comun/index;lib/b;react;src/falta;', LNombres,
    'relativas resueltas contra el disco (extensión, index); un paquete con su nombre; lo comentado no cuenta');
  LUnidad := '';
  for LSimbolo in LAnalisis.Simbolos do
    if LSimbolo.Tipo = 'unit' then
      LUnidad := LSimbolo.Nombre + '|' + LSimbolo.Firma;
  Assert.AreEqual('src/app|módulo JavaScript v1 src/app', LUnidad);
end;

procedure TTestsLenguajes.IntegracionCSharpCodigoMuertoDistingueHomonimos;
var
  LId: Integer;
  LMotor: TMotorIndexador;
  LRutina: TRutinaSinUsos;
  LMuertas: string;
begin
  // A.Leer y B.Leer: solo se llama a la de A (por una variable de tipo A). Repo implementa IRepo y se llama por la interfaz:
  // la herencia de C# (tras «:») tiene que llegar a él.
  Escribir(TPath.Combine(FRaiz, 'cs\Modelo.cs'), string.Join(sLineBreak, [
    'namespace App {',
    '  public class A {', '    public void Leer() {', '      int x = 1;', '    }', '  }',
    '  public class B {', '    public void Leer() {', '      int y = 2;', '    }', '  }',
    '  public interface IRepo {', '    void Guardar();', '  }',
    '  public class Repo : IRepo {', '    public void Guardar() {', '      int z = 3;', '    }', '  }',
    '}']));
  Escribir(TPath.Combine(FRaiz, 'cs\Uso.cs'), string.Join(sLineBreak, [
    'using App;', 'namespace App {', '  public class Uso {', '    public void Principal(IRepo repo) {',
    '      var a = new A();', '      a.Leer();', '      repo.Guardar();', '    }', '  }', '}']));
  LId := TRepositorioTrabajos.Crear(FConexion, 'cs', TPath.Combine(FRaiz, 'cs'), ['cs'], [], MegaByte);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, LId));
  finally
    LMotor.Free;
  end;
  LMuertas := '';
  for LRutina in TRutinasMuertas.DeTrabajo(LId) do
    LMuertas := LMuertas + LRutina.Nombre + ';';
  Assert.Contains(LMuertas, 'B.Leer;', 'la llamada es por una variable de tipo A: ' + LMuertas);
  Assert.DoesNotContain(LMuertas, 'A.Leer;', LMuertas);
  Assert.DoesNotContain(LMuertas, 'Repo.Guardar;', 'se llama por la interfaz que implementa: ' + LMuertas);
end;

procedure TTestsLenguajes.ActionScriptSimbolosConTipoPadreYRango;
var
  LAnalisis: TResultadoAnalisis;
begin
  LAnalisis := Analizar('as', string.Join(sLineBreak, [
    'package com.juego',                                                   // 1
    '{',                                                                   // 2
    '  import flash.display.Sprite;',                                      // 3
    '  [Event(name="fin", type="flash.events.Event")]',                    // 4
    '  public final class Nave extends Sprite implements IMovil',          // 5
    '  {',                                                                 // 6
    '    public static const MAXIMO:int = 3;',                             // 7
    '    [Bindable] private var _vida:int = 0;',                           // 8
    '    public function Nave()',                                          // 9
    '    {',                                                               // 10
    '      super();',                                                      // 11
    '    }',                                                               // 12
    '    public function get vida():int { return _vida; }',                // 13
    '    [Bindable]',                                                      // 14
    '    public function set vida(valor:int):void',                        // 15
    '    {',                                                               // 16
    '      _vida = valor;',                                                // 17
    '    }',                                                               // 18
    '    mx_internal function mover(x:Number, y:Number = 0):void {',       // 19
    '      var f:Function = function(a:int):void { trace(a); };',          // 20
    '    }',                                                               // 21
    '    override protected function sumar (a:int):int { return a; }',     // 22
    '    public function get(clave:String):Object { return null; }',       // 23
    '  }',                                                                 // 24
    '}',                                                                   // 25
    'interface IMovil {',                                                  // 26
    '  function mover(x:Number):void',                                     // 27
    '  /** Para la nave. */',                                              // 28
    '  function parar():Boolean',                                          // 29
    '}']));                                                                // 30
  Assert.IsTrue(Existe(LAnalisis, 'Nave', 'clase', '', 4, 24), 'la clase, con sus metadatos');
  Assert.IsTrue(Existe(LAnalisis, 'MAXIMO', 'const', 'Nave', 7, 7), 'constante');
  Assert.IsTrue(Existe(LAnalisis, 'Nave', 'constructor', 'Nave', 9, 12), 'constructor');
  Assert.IsTrue(Existe(LAnalisis, 'vida', 'property', 'Nave', 13, 13), 'get');
  Assert.IsTrue(Existe(LAnalisis, 'vida', 'property', 'Nave', 14, 18), 'set, con [Bindable] en la línea de antes');
  Assert.IsTrue(Existe(LAnalisis, 'mover', 'procedure', 'Nave', 19, 21), 'void, con un namespace propio delante');
  Assert.IsTrue(Existe(LAnalisis, 'sumar', 'function', 'Nave', 22, 22), 'devuelve algo');
  Assert.IsTrue(Existe(LAnalisis, 'get', 'function', 'Nave', 23, 23), 'un método que se llama get');
  Assert.IsTrue(Existe(LAnalisis, 'IMovil', 'interfaz', '', 26, 30), 'interfaz fuera del paquete');
  Assert.IsTrue(Existe(LAnalisis, 'mover', 'procedure', 'IMovil', 27, 27), 'sin punto y coma, y sin el comentario del siguiente');
  Assert.IsTrue(Existe(LAnalisis, 'parar', 'function', 'IMovil', 29, 30), 'el último llega hasta la llave');
  Assert.AreEqual(11, Integer(Length(LAnalisis.Simbolos)), 'ni la variable ni la función sin nombre');
  Assert.AreEqual('public final class Nave extends Sprite implements IMovil',
    LAnalisis.Simbolos[Indice(LAnalisis, 'Nave')].Firma);
end;

procedure TTestsLenguajes.ActionScriptCondicionalesNoEscondenLosMiembros;
var
  LAnalisis: TResultadoAnalisis;
begin
  // Apache Royale: el mismo método para Flash y para JavaScript, en bloques COMPILE.
  LAnalisis := Analizar('as', string.Join(sLineBreak, [
    'package p {',                                                         // 1
    '  COMPILE::SWF { import flash.utils.Dictionary; }',                   // 2
    '  public class A {',                                                  // 3
    '    COMPILE::JS',                                                     // 4
    '    {',                                                               // 5
    '      private var m:Object = {};',                                    // 6
    '      public function leer():void { if (m) { } }',                    // 7
    '    }',                                                               // 8
    '    COMPILE::SWF{',                                                   // 9
    '      public function leer():void { }',                               // 10
    '    }',                                                               // 11
    '    COMPILE::SWF { override }',                                       // 12
    '    public function tras():int {',                                    // 13
    '      COMPILE::JS { return 1; }',                                     // 14
    '      COMPILE::SWF { return 2; }',                                    // 15
    '    }',                                                               // 16
    '    public function ultimo():void { }',                               // 17
    '  }',                                                                 // 18
    '}']));                                                                // 19
  Assert.IsTrue(Existe(LAnalisis, 'A', 'clase', '', 3, 18), 'la clase acaba en su llave');
  Assert.IsTrue(Existe(LAnalisis, 'leer', 'procedure', 'A', 7, 7), 'el de JS');
  Assert.IsTrue(Existe(LAnalisis, 'leer', 'procedure', 'A', 10, 10), 'el de SWF');
  Assert.IsTrue(Existe(LAnalisis, 'tras', 'function', 'A', 12, 16), 'con override condicional en la línea de antes');
  Assert.IsTrue(Existe(LAnalisis, 'ultimo', 'procedure', 'A', 17, 17), 'los de después');
  Assert.AreEqual(1, Integer(Length(LAnalisis.Dependencias)), 'el import condicional');
end;

procedure TTestsLenguajes.ActionScriptDeclaracionesPartidasEnVariasLineas;
var
  LAnalisis: TResultadoAnalisis;
begin
  LAnalisis := Analizar('as', string.Join(sLineBreak, [
    'package p {',                                                         // 1
    '  [Style(name="a",',                                                  // 2
    '    type="b")]',                                                      // 3
    '  public class Uno',                                                  // 4
    '      extends Base   // la de siempre',                               // 5
    '      implements IUno,',                                              // 6
    '        IDos',                                                        // 7
    '  {',                                                                 // 8
    '    public',                                                          // 9
    '    function hacer(a:int,',                                           // 10
    '      b:Function = null)',                                            // 11
    '      :void',                                                         // 12
    '    {',                                                               // 13
    '    }',                                                               // 14
    '  }',                                                                 // 15
    '}']));
  Assert.IsTrue(Existe(LAnalisis, 'Uno', 'clase', '', 2, 15), 'desde los metadatos');
  Assert.AreEqual('public class Uno extends Base implements IUno, IDos', LAnalisis.Simbolos[0].Firma, 'todos los padres');
  Assert.IsTrue(Existe(LAnalisis, 'hacer', 'procedure', 'Uno', 9, 14), 'desde public, y void aunque vaya en otra línea');
end;

procedure TTestsLenguajes.ActionScriptCadenasComentariosYArraysNoDanSimbolos;
var
  LAnalisis: TResultadoAnalisis;
begin
  LAnalisis := Analizar('as', string.Join(sLineBreak, [
    'package p {',
    '  /** public class Falsa { } */',
    '  public class A {',
    '    public function f():Array {',
    '      var s:String = "public function falsa():void { ";',
    '      var x:XML = <nodo a="1"><hijo>{s}</hijo></nodo>;',
    '      var r:RegExp = /\{function g()/;',
    '      // public function comentada():void {',
    '      return [',
    '        1, 2',
    '      ];',
    '    }',
    '    public function g():void { }',
    '  }',
    '}']));
  Assert.AreEqual(3, Integer(Length(LAnalisis.Simbolos)), 'A, f y g');
  Assert.IsTrue(Existe(LAnalisis, 'f', 'function', 'A', 4, 12));
  Assert.IsTrue(Existe(LAnalisis, 'g', 'procedure', 'A', 13, 13));
end;

procedure TTestsLenguajes.ActionScriptReferenciasLlevanElTipoDelCalificador;
var
  LAnalisis: TResultadoAnalisis;
begin
  LAnalisis := Analizar('as', string.Join(sLineBreak, [
    'package p {',                                                         // 1
    '  public class Buzon {',                                              // 2
    '    private var _otra : com.datos.Otra;',                             // 3
    '    public function get propia():Otra { return _otra; }',             // 4
    '    public function leer(parametro:Otra):void {',                     // 5
    '      _otra.leer();',                                                 // 6
    '      this.leer(parametro);',                                         // 7
    '      parametro.leer();',                                             // 8
    '      propia.leer();',                                                // 9
    '      Otra.leer();',                                                  // 10
    '      desconocido.leer();',                                           // 11
    '    }',
    '  }',
    '}']));
  Assert.AreEqual('otra', TipoDeReferencia(LAnalisis, 'leer', 6), 'un campo, con el paquete en el tipo');
  Assert.AreEqual('buzon', TipoDeReferencia(LAnalisis, 'leer', 7), 'this es la clase');
  Assert.AreEqual('otra', TipoDeReferencia(LAnalisis, 'leer', 8), 'un parámetro');
  Assert.AreEqual('otra', TipoDeReferencia(LAnalisis, 'leer', 9), 'un get');
  Assert.AreEqual('otra', TipoDeReferencia(LAnalisis, 'leer', 10), 'un nombre de clase');
  Assert.AreEqual('', TipoDeReferencia(LAnalisis, 'leer', 11), 'sin declarar');
end;

procedure TTestsLenguajes.ActionScriptDependenciasPorImportPaqueteYAsterisco;
var
  LRaiz, LRuta, LNombres, LUnidad: string;
  LAnalisis: TResultadoAnalisis;
  LModulo: IAnalizadorConModulo;
  LDependencia: TDependenciaAnalizada;
  LSimbolo: TSimboloAnalizado;
begin
  LRaiz := TPath.Combine(FRaiz, 'flash');
  Escribir(TPath.Combine(LRaiz, 'src\com\juego\Vecina.as'), 'package com.juego { public class Vecina { } }');
  Escribir(TPath.Combine(LRaiz, 'src\com\juego\Ajena.as'), 'package com.juego { public class Ajena { } }');
  Escribir(TPath.Combine(LRaiz, 'src\com\util\Texto.as'), 'package com.util { public class Texto { } }');
  Escribir(TPath.Combine(LRaiz, 'src\com\util\Panel.mxml'), '<Panel/>');
  Escribir(TPath.Combine(LRaiz, 'src\com\util\Sobra.as'), 'package com.util { public class Sobra { } }');
  LRuta := TPath.Combine(LRaiz, 'src\com\juego\Nave.as');
  Escribir(LRuta, string.Join(sLineBreak, [
    'package com.juego {', '  import flash.display.Sprite;', '  import com.util.*;', '  // import com.comentado.Nada;',
    '  include "../comun/Version.as";', '  public class Nave extends Sprite {',
    '    private var v:Vecina; private var t:Texto; private var p:Panel;',
    '    // Ajena solo sale en un comentario', '    private var sobra:int;', '  }', '}']));
  LAnalisis := Analizar('as', TFile.ReadAllText(LRuta));
  Assert.IsTrue(Supports(FRegistro.Obtener('as'), IAnalizadorConModulo, LModulo));
  LModulo.CompletarModulo(LRuta, LRaiz, LAnalisis);
  LNombres := '';
  for LDependencia in LAnalisis.Dependencias do
    LNombres := LNombres + LDependencia.Nombre + '(' + LDependencia.Seccion + ');';
  Assert.AreEqual('flash.display.Sprite(import);com.util.Panel(import);com.util.Texto(import);Version(include);' +
    'com.juego.Vecina(paquete);', LNombres, 'del asterisco y del paquete, solo las que el código nombra');
  LUnidad := '';
  for LSimbolo in LAnalisis.Simbolos do
    if LSimbolo.Tipo = 'unit' then
      LUnidad := LSimbolo.Nombre + '|' + LSimbolo.Firma;
  Assert.AreEqual('com.juego.Nave|módulo ActionScript v1 com.juego.Nave', LUnidad);
end;

procedure TTestsLenguajes.IntegracionActionScript;
var
  LTotal, LId: Integer;
  LArchivos: TArray<TArchivoEncontrado>;
  LRutina: TRutinaSinUsos;
  LMuertas: string;
begin
  Escribir(TPath.Combine(FRaiz, 'as\app\Modelo.as'), string.Join(sLineBreak, [
    'package app {', '  public class Modelo implements IModelo {', '    public function guardar():void {', '      trace(1);',
    '    }', '    public function olvidada():void {', '      trace(2);', '    }', '  }', '}']));
  Escribir(TPath.Combine(FRaiz, 'as\app\IModelo.as'),
    'package app {' + sLineBreak + '  public interface IModelo {' + sLineBreak + '    function guardar():void;' + sLineBreak +
    '  }' + sLineBreak + '}');
  Escribir(TPath.Combine(FRaiz, 'as\app\Uso.as'), string.Join(sLineBreak, [
    'package app {', '  public class Uso {', '    public function Uso(modelo:IModelo) {', '      modelo.guardar();', '    }',
    '  }', '}']));
  IndexarCarpeta('as', ['as']);
  LArchivos := TBuscador.Archivos(TParserConsulta.Analizar('sym:olvidada'), 1, LTotal);
  Assert.AreEqual(1, Integer(Length(LArchivos)), 'sym:olvidada encuentra el archivo .as');
  LId := FConexion.ExecSQLScalar('SELECT id FROM trabajos WHERE nombre = ''as''');
  // La dependencia apunta al archivo de verdad, no es solo un nombre.
  Assert.AreEqual(2, Integer(FConexion.ExecSQLScalar('SELECT COUNT(*) FROM dependencias d JOIN simbolos s ON ' +
    's.tipo = ''unit'' AND LOWER(s.nombre) = LOWER(d.nombre) WHERE LOWER(d.nombre) = ''app.imodelo''')),
    'Modelo y Uso usan IModelo sin importarla');
  LMuertas := '';
  for LRutina in TRutinasMuertas.DeTrabajo(LId) do
    LMuertas := LMuertas + LRutina.Nombre + ';';
  Assert.Contains(LMuertas, 'Modelo.olvidada;', LMuertas);
  Assert.DoesNotContain(LMuertas, 'Modelo.guardar;', 'se llama por la interfaz que implementa: ' + LMuertas);
end;

procedure TTestsLenguajes.MxmlEsUnaClaseConLaEtiquetaRaizDePadre;
var
  LAnalisis: TResultadoAnalisis;
begin
  LAnalisis := Analizar('mxml', string.Join(sLineBreak, [
    '<?xml version="1.0"?>',                                     // 1
    '<!-- <otra:Raiz> comentada -->',                            // 2
    '<p:Ventana xmlns:p="com.app.*" implements="com.app.IVista"',// 3
    '  xmlns:fx="http://ns.adobe.com/mxml/2009">',               // 4
    '  <fx:Script>',                                             // 5
    '    <![CDATA[',                                             // 6
    '      import com.util.Texto;',                              // 7
    '      [Bindable]',                                          // 8
    '      public var total:int;',                               // 9
    '      private function sumar',                              // 10
    '        (a:int):void {',                                    // 11
    '        if (a < 3) { total += a; }',                        // 12
    '      }',                                                   // 13
    '      public function get doble():int { return 2; }',       // 14
    '    ]]>',                                                   // 15
    '  </fx:Script>',                                            // 16
    '</p:Ventana>', '']));                                       // 17
  Assert.IsTrue(Existe(LAnalisis, 'mxml', 'clase', '', 3, 17), 'la clase va de la etiqueta raíz al final');
  Assert.AreEqual('public class mxml extends com.app.Ventana implements com.app.IVista', LAnalisis.Simbolos[0].Firma);
  Assert.IsTrue(Existe(LAnalisis, 'sumar', 'procedure', 'mxml', 10, 13), 'con sus líneas del archivo');
  Assert.IsTrue(Existe(LAnalisis, 'doble', 'property', 'mxml', 14, 14), 'un get');
  Assert.AreEqual(17, Integer(Length(LAnalisis.Lineas)));
  Assert.AreEqual('    <![CDATA[', LAnalisis.Lineas[5].Texto, 'las líneas son las del archivo, no la copia en blanco');
end;

procedure TTestsLenguajes.MxmlSoloLeeElCodigoDeLosScript;
var
  LAnalisis: TResultadoAnalisis;
begin
  LAnalisis := Analizar('mxml', string.Join(sLineBreak, [
    '<j:Vista xmlns:j="library://ns.apache.org/royale/jewel" xmlns:fx="http://ns.adobe.com/mxml/2009">',
    '  <fx:Style> .function { color: red; } </fx:Style>',
    '  <!-- <fx:Script> function comentada():void { } </fx:Script> -->',
    '  <j:Label text="public function rotulo() { don''t }"/>',
    '  <fx:Script> public function uno():void { } </fx:Script>',
    '  <fx:Script><![CDATA[ public function dos():void { } ]]></fx:Script>',
    '</j:Vista>']));
  Assert.IsTrue(Existe(LAnalisis, 'uno', 'procedure', 'mxml', 5, 5), 'sin CDATA');
  Assert.IsTrue(Existe(LAnalisis, 'dos', 'procedure', 'mxml', 6, 6), 'un segundo bloque');
  Assert.AreEqual(3, Integer(Length(LAnalisis.Simbolos)), 'ni el estilo, ni el comentario, ni un rótulo son código');
  Assert.AreEqual('public class mxml extends Vista', LAnalisis.Simbolos[0].Firma, 'de una librería, solo el nombre');
end;

procedure TTestsLenguajes.MxmlManejadoresYEnlacesSonReferencias;
var
  LAnalisis: TResultadoAnalisis;
begin
  LAnalisis := Analizar('mxml', string.Join(sLineBreak, [
    '<p:Vista xmlns:p="com.app.*" xmlns:fx="http://ns.adobe.com/mxml/2009" creado="iniciar ()">',  // 1
    '  <p:Tabla id="tabla" itemRenderer="com.app.Celda" datos="{modelo.lista}"',                   // 2
    '    click="if (a) { guardar(&quot;x&quot;); }"/>',                                            // 3
    '  <p:Texto rotulo="Hola mundo"/>',                                                            // 4
    '  <fx:Script> public function refrescar():void {',                                            // 5
    '    tabla.pintar(); }',                                                                       // 6
    '  </fx:Script>',                                                                              // 7
    '</p:Vista>']));
  Assert.AreEqual('', TipoDeReferencia(LAnalisis, 'iniciar', 1), 'el manejador de la raíz');
  Assert.AreEqual('', TipoDeReferencia(LAnalisis, 'tabla', 2), 'la clase de la etiqueta');
  Assert.AreEqual('', TipoDeReferencia(LAnalisis, 'modelo', 2), 'un enlace');
  Assert.IsTrue(TieneReferencia(LAnalisis, 'celda'), 'un itemRenderer');
  Assert.AreEqual('', TipoDeReferencia(LAnalisis, 'guardar', 3), 'un manejador con llaves y entidades');
  Assert.IsFalse(TieneReferencia(LAnalisis, 'quot'), 'una entidad no es un nombre');
  Assert.IsFalse(TieneReferencia(LAnalisis, 'mundo'), 'un rótulo no es código');
  Assert.IsTrue(Existe(LAnalisis, 'refrescar', 'procedure', 'mxml', 5, 6), 'los atributos no mueven el ámbito');
  Assert.AreEqual('tabla', TipoDeReferencia(LAnalisis, 'pintar', 6), 'un id es una variable de su tipo');
end;

procedure TTestsLenguajes.MxmlRotoNoRompeElAnalisis;
const
  Entradas: array[0..9] of string = ('<', '<a', '<a b="', '<!-- ', '<fx:Script>', '<a><fx:Script><![CDATA[ function f() {',
    '<a b=c d><e', '</a>', '<a:>', '<a><fx:Script source="x.as"');
var
  LEntrada: string;
  LAnalisis: TResultadoAnalisis;
  LSimbolo: TSimboloAnalizado;
begin
  for LEntrada in Entradas do
  begin
    LAnalisis := Analizar('mxml', LEntrada);
    for LSimbolo in LAnalisis.Simbolos do
      Assert.IsTrue((LSimbolo.LineaInicio = 1) and (LSimbolo.LineaFin = 1), 'rango válido en «' + LEntrada + '»');
  end;
  LAnalisis := Analizar('mxml', '');
  Assert.AreEqual(0, Integer(Length(LAnalisis.Simbolos)), 'texto vacío');
  Assert.AreEqual(0, Integer(Length(LAnalisis.Lineas)), 'texto vacío');
end;

procedure TTestsLenguajes.IntegracionMxml;
var
  LTotal, LId: Integer;
  LRutina: TRutinaSinUsos;
  LMuertas, LNombres, LArbol: string;
  LConsulta: TFDQuery;
begin
  Escribir(TPath.Combine(FRaiz, 'mx\src\com\app\Base.as'), 'package com.app { public class Base { } }');
  Escribir(TPath.Combine(FRaiz, 'mx\src\com\app\Vecina.as'), 'package com.app { public class Vecina { } }');
  Escribir(TPath.Combine(FRaiz, 'mx\src\com\app\vistas\pieChico.mxml'), '<Base xmlns="com.app.*"/>');
  Escribir(TPath.Combine(FRaiz, 'mx\src\com\app\vistas\Alta.mxml'), string.Join(sLineBreak, [
    '<p:Base xmlns:p="com.app.*" xmlns:v="com.app.vistas.*" xmlns:fx="http://ns.adobe.com/mxml/2009">',
    '  <fx:Script source="../comun/Fechas.as"/>', '  <fx:Script><![CDATA[', '    import com.app.Vecina;',
    '    private function guardar():void {', '      trace(1); }', '    private function olvidada():void {', '      trace(2); }',
    '  ]]></fx:Script>', '  <v:pieChico/>', '  <v:columnas/>', '  <p:Boton click="guardar()"/>', '</p:Base>']));
  IndexarCarpeta('mx', ['as', 'mxml']);
  Assert.AreEqual(1, Integer(Length(TBuscador.Archivos(TParserConsulta.Analizar('sym:olvidada'), 1, LTotal))));
  LId := FConexion.ExecSQLScalar('SELECT id FROM trabajos WHERE nombre = ''mx''');
  Assert.AreEqual('módulo MXML v1 com.app.vistas.Alta', string(FConexion.ExecSQLScalar('SELECT s.firma FROM simbolos s ' +
    'JOIN archivos a ON a.id = s.archivo_id WHERE s.tipo = ''unit'' AND a.nombre = ''Alta.mxml''')),
    'el paquete sale de la carpeta, por el package de un .as de encima');
  LNombres := '';
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.Open('SELECT d.nombre, d.seccion FROM dependencias d JOIN archivos a ON a.id = d.archivo_id ' +
      'WHERE a.nombre = ''Alta.mxml'' ORDER BY LOWER(d.nombre)');
    while not LConsulta.Eof do
    begin
      LNombres := LNombres + LConsulta.Fields[0].AsString + '(' + LConsulta.Fields[1].AsString + ');';
      LConsulta.Next;
    end;
  finally
    LConsulta.Free;
  end;
  Assert.AreEqual('com.app.Base(etiqueta);com.app.Boton(etiqueta);com.app.Vecina(import);com.app.vistas.pieChico(paquete);' +
    'Fechas(include);', LNombres, '«columnas» no tiene archivo: es una propiedad');
  LArbol := TArbolClases.Texto(LId, 100);
  Assert.Contains(LArbol, 'Alta', LArbol);
  Assert.Contains(LArbol, 'pieChico', LArbol);
  LMuertas := '';
  for LRutina in TRutinasMuertas.DeTrabajo(LId) do
    LMuertas := LMuertas + LRutina.Nombre + ';';
  Assert.Contains(LMuertas, 'Alta.olvidada;', LMuertas);
  Assert.DoesNotContain(LMuertas, 'Alta.guardar;', 'la llama un manejador: ' + LMuertas);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsLenguajes);

end.
