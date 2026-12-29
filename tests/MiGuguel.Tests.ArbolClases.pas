// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.ArbolClases;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsArbolClases = class
  public
    [Test] procedure RelacionesDeUnaClaseConPadreIndexado;
    [Test] procedure PadreFueraDelIndiceSeNombraSinEnlace;
    [Test] procedure ClaseDesconocidaNoTieneRelaciones;
    [Test] procedure EncuentraLaClaseSinDistinguirMayusculas;
    [Test] procedure PopularesFiltraPorMinimoDeHijosYOrdena;
    [Test] procedure PopularesNoRepiteUnaClaseEnVariasUnidades;
    [Test] procedure PopularesAcotaElRangoConMaximo;
    [Test] procedure PadreDeTomaSoloElPrimerNombre;
    [Test] procedure LasEtiquetasSoloLlevanUnidadSiElNombreSeRepite;
    [Test] procedure LaEtiquetaConUnidadNuncaPasaDeLoQueCabeEnUnNodo;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Busqueda.ArbolClases;

function Nodo(const ANombre, APadre, ARuta: string; ALinea: Integer): TClaseIndice;
begin
  Result.Nombre := ANombre;
  Result.Padre := APadre;
  Result.Ruta := ARuta;
  Result.Linea := ALinea;
end;

function Clases: TArray<TClaseIndice>;
begin
  // TBase <- TMedia <- TFinal, y TExterna hereda de TComponent (fuera del índice).
  Result := TArray<TClaseIndice>.Create(
    Nodo('TBase', '', 'a.pas', 10),
    Nodo('TExterna', 'TComponent', 'c.pas', 30),
    Nodo('TFinal', 'TMedia', 'b.pas', 50),
    Nodo('TMedia', 'TBase', 'b.pas', 20));
end;

function ConHijos: TArray<TClaseIndice>;
begin
  // TBase tiene dos hijos (TMedia, TOtra); TMedia tiene uno (TFinal).
  Result := TArray<TClaseIndice>.Create(
    Nodo('TBase', '', 'a.pas', 10),
    Nodo('TMedia', 'TBase', 'b.pas', 20),
    Nodo('TOtra', 'TBase', 'c.pas', 30),
    Nodo('TFinal', 'TMedia', 'd.pas', 40));
end;

procedure TTestsArbolClases.RelacionesDeUnaClaseConPadreIndexado;
var
  LRelaciones: TRelacionesClase;
begin
  Assert.IsTrue(TArbolClases.Resolver(Clases, 'TMedia', LRelaciones));
  Assert.AreEqual('TMedia', LRelaciones.Clase.Nombre);
  Assert.IsTrue(LRelaciones.PadreIndexado, 'TBase está en el índice');
  Assert.AreEqual('TBase', LRelaciones.Padre.Nombre);
  Assert.AreEqual(1, Integer(Length(LRelaciones.Hijos)), 'TFinal hereda de TMedia');
  Assert.AreEqual('TFinal', LRelaciones.Hijos[0].Nombre);
end;

procedure TTestsArbolClases.PadreFueraDelIndiceSeNombraSinEnlace;
var
  LRelaciones: TRelacionesClase;
begin
  Assert.IsTrue(TArbolClases.Resolver(Clases, 'TExterna', LRelaciones));
  Assert.IsFalse(LRelaciones.PadreIndexado);
  Assert.AreEqual('TComponent', LRelaciones.Padre.Nombre, 'el nombre del padre se conserva aunque no esté indexado');
  Assert.AreEqual(0, Integer(Length(LRelaciones.Hijos)));
end;

procedure TTestsArbolClases.ClaseDesconocidaNoTieneRelaciones;
var
  LRelaciones: TRelacionesClase;
begin
  Assert.IsFalse(TArbolClases.Resolver(Clases, 'NoExiste', LRelaciones));
end;

procedure TTestsArbolClases.EncuentraLaClaseSinDistinguirMayusculas;
var
  LRelaciones: TRelacionesClase;
begin
  Assert.IsTrue(TArbolClases.Resolver(Clases, 'tbase', LRelaciones));
  Assert.AreEqual('TBase', LRelaciones.Clase.Nombre);
  Assert.AreEqual(1, Integer(Length(LRelaciones.Hijos)), 'TMedia hereda de TBase');
end;

procedure TTestsArbolClases.PopularesFiltraPorMinimoDeHijosYOrdena;
var
  LPopulares: TArray<TRelacionesClase>;
begin
  // TBase tiene dos hijos (TMedia, TOtra) y TMedia tiene uno (TFinal).
  LPopulares := TArbolClases.ResolverPopulares(ConHijos, 2, 0);
  Assert.AreEqual(1, Integer(Length(LPopulares)), 'solo TBase llega a dos hijos');
  Assert.AreEqual('TBase', LPopulares[0].Clase.Nombre);
  Assert.AreEqual(2, Integer(Length(LPopulares[0].Hijos)));

  LPopulares := TArbolClases.ResolverPopulares(ConHijos, 1, 0);
  Assert.AreEqual(2, Integer(Length(LPopulares)));
  Assert.AreEqual('TBase', LPopulares[0].Clase.Nombre, 'el que más hijos tiene va primero');
  Assert.AreEqual('TMedia', LPopulares[1].Clase.Nombre);

  Assert.AreEqual(0, Integer(Length(TArbolClases.ResolverPopulares(ConHijos, 3, 0))), 'nadie llega a tres');
end;

procedure TTestsArbolClases.PopularesNoRepiteUnaClaseEnVariasUnidades;
var
  LNodos: TArray<TClaseIndice>;
  LPopulares: TArray<TRelacionesClase>;
begin
  // TBase aparece en dos unidades: debe salir una sola vez.
  LNodos := TArray<TClaseIndice>.Create(
    Nodo('TBase', '', 'a.pas', 10),
    Nodo('TBase', '', 'copia.pas', 10),
    Nodo('TMedia', 'TBase', 'b.pas', 20),
    Nodo('TOtra', 'TBase', 'c.pas', 30));
  LPopulares := TArbolClases.ResolverPopulares(LNodos, 2, 0);
  Assert.AreEqual(1, Integer(Length(LPopulares)));
  Assert.AreEqual('TBase', LPopulares[0].Clase.Nombre);
end;

procedure TTestsArbolClases.PopularesAcotaElRangoConMaximo;
var
  LPopulares: TArray<TRelacionesClase>;
begin
  // TBase tiene 2 hijos y TMedia 1. Con máximo, solo entra lo que cae dentro del rango.
  LPopulares := TArbolClases.ResolverPopulares(ConHijos, 1, 1);
  Assert.AreEqual(1, Integer(Length(LPopulares)), 'entre 1 y 1 hijos: solo TMedia');
  Assert.AreEqual('TMedia', LPopulares[0].Clase.Nombre);

  LPopulares := TArbolClases.ResolverPopulares(ConHijos, 1, 2);
  Assert.AreEqual(2, Integer(Length(LPopulares)), 'entre 1 y 2 hijos: TBase y TMedia');
  Assert.AreEqual('TBase', LPopulares[0].Clase.Nombre);

  Assert.AreEqual(0, Integer(Length(TArbolClases.ResolverPopulares(ConHijos, 2, 1))),
    'mínimo mayor que máximo: nada');
  Assert.AreEqual(0, Integer(Length(TArbolClases.ResolverPopulares(ConHijos, 3, 0))),
    'máximo 0 es sin máximo, pero nadie llega a tres');
end;

procedure TTestsArbolClases.PadreDeTomaSoloElPrimerNombre;
begin
  Assert.AreEqual('TInterfacedObject', TArbolClases.PadreDe('TInterfacedObject,IAdaptadorFormato'),
    'la lista de interfaces no es el padre');
  Assert.AreEqual('TComponent', TArbolClases.PadreDe('System.Classes.TComponent'), 'sin unidad');
  Assert.AreEqual('', TArbolClases.PadreDe(''), 'sin padre');
  Assert.AreEqual('MouseEvent', TArbolClases.PadreDe('public class A extends org.apache.MouseEvent implements IUno, IDos'),
    'ActionScript y TypeScript');
  Assert.AreEqual('', TArbolClases.PadreDe('public class A implements IUno'), 'una interfaz no es la clase padre');
  Assert.AreEqual('Base', TArbolClases.PadreDe('public class Repo<T> : App.Base, IRepo where T : new()'), 'C#');
  Assert.AreEqual('Base', TArbolClases.PadreDe('class Hija(modulo.Base, Otra)'), 'Python');
  Assert.AreEqual('', TArbolClases.PadreDe('class Suelta'), 'sin padre en otro lenguaje');
end;

procedure TTestsArbolClases.LasEtiquetasSoloLlevanUnidadSiElNombreSeRepite;
var
  LEtiquetas: TArray<string>;
begin
  LEtiquetas := TArbolClases.Etiquetas(TArray<TClaseIndice>.Create(
    Nodo('Address', 'TRemotable', 'E:\p\ServicioA.pas', 10),
    Nodo('Address', 'TRemotable', 'E:\p\ServicioB.pas', 20),
    Nodo('Unica', 'TRemotable', 'E:\p\ServicioA.pas', 30),
    Nodo('SinRuta', 'TRemotable', '', 40)));
  Assert.AreEqual(4, Integer(Length(LEtiquetas)));
  Assert.AreEqual('Address · ServicioA', LEtiquetas[0]);
  Assert.AreEqual('Address · ServicioB', LEtiquetas[1], 'la unidad distingue a las dos');
  Assert.AreEqual('Unica', LEtiquetas[2], 'sin repetir, solo el nombre');
  Assert.AreEqual('SinRuta', LEtiquetas[3]);
  Assert.AreEqual(0, Integer(Length(TArbolClases.Etiquetas(nil))), 'lista vacía');

  LEtiquetas := TArbolClases.Etiquetas(TArray<TClaseIndice>.Create(
    Nodo('Address', 'TRemotable', 'a\U1.pas', 1), Nodo('address', 'TRemotable', 'b\U2.pas', 2)));
  Assert.AreEqual('Address · U1', LEtiquetas[0], 'el nombre se compara sin distinguir mayúsculas');
  Assert.AreEqual('address · U2', LEtiquetas[1]);

  // Si dos repetidas no tienen ruta, no hay con qué distinguirlas y se deja el nombre.
  LEtiquetas := TArbolClases.Etiquetas(TArray<TClaseIndice>.Create(Nodo('X', '', '', 1), Nodo('X', '', '', 2)));
  Assert.AreEqual('X', LEtiquetas[0]);
end;

procedure TTestsArbolClases.LaEtiquetaConUnidadNuncaPasaDeLoQueCabeEnUnNodo;
var
  LEtiquetas: TArray<string>;
  LEtiqueta: string;
begin
  LEtiquetas := TArbolClases.Etiquetas(TArray<TClaseIndice>.Create(
    Nodo('anulacionCuponResponseConUnNombreMuyLargoDeVerdad', 'T', 'E:\p\MiGuguel.Servicios.Cupones.Remotos.Generado.pas', 1),
    Nodo('anulacionCuponResponseConUnNombreMuyLargoDeVerdad', 'T', 'E:\p\Otra.pas', 2)));
  for LEtiqueta in LEtiquetas do
    Assert.IsTrue(Length(LEtiqueta) <= 36, LEtiqueta + ' (' + IntToStr(Length(LEtiqueta)) + ')');
  Assert.IsTrue(LEtiquetas[0].EndsWith('Generado'), 'la unidad se recorta por el principio y conserva su final: ' + LEtiquetas[0]);
  Assert.IsTrue(LEtiquetas[1].EndsWith('Otra'), LEtiquetas[1]);
  Assert.IsTrue(LEtiquetas[0].Contains('…'), 'el nombre largo se recorta con puntos suspensivos');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsArbolClases);

end.
