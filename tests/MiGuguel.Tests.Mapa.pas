// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Mapa;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsMapa = class
  public
    [Test] procedure CadenaDeDependenciasTieneUnaCapaPorNivel;
    [Test] procedure CicloMarcaLasUnidadesYSuArista;
    [Test] procedure SinDependenciasTodoEstaEnLaCapaCero;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Busqueda.Grafo,
  MiGuguel.Busqueda.Mapa;

function Arista(const ADesde, AHacia: string): TAristaUnidad;
begin
  Result.Desde := ADesde;
  Result.Hacia := AHacia;
  Result.Seccion := 'interface';
end;

function NodoDe(const AMapa: TMapaCapas; const ANombre: string): TNodoMapa;
var
  LNodo: TNodoMapa;
begin
  for LNodo in AMapa.Nodos do
    if SameText(LNodo.Nombre, ANombre) then
      Exit(LNodo);
  Assert.Fail('No aparece la unidad ' + ANombre);
end;

procedure TTestsMapa.CadenaDeDependenciasTieneUnaCapaPorNivel;
var
  LGrafo: TGrafoUnidades;
  LMapa: TMapaCapas;
begin
  // a usa b, b usa c: a arriba, c abajo.
  LGrafo := TGrafoUnidades.Crear(['a', 'b', 'c'], [Arista('a', 'b'), Arista('b', 'c')]);
  try
    LMapa := TMapa.Calcular(LGrafo);
  finally
    LGrafo.Free;
  end;
  Assert.AreEqual(0, NodoDe(LMapa, 'a').Capa);
  Assert.AreEqual(1, NodoDe(LMapa, 'b').Capa);
  Assert.AreEqual(2, NodoDe(LMapa, 'c').Capa);
  Assert.AreEqual(0, LMapa.Ciclos);
  Assert.AreEqual(2, Integer(Length(LMapa.Aristas)));
  Assert.IsFalse(LMapa.Aristas[0].EnCiclo);
end;

procedure TTestsMapa.CicloMarcaLasUnidadesYSuArista;
var
  LGrafo: TGrafoUnidades;
  LMapa: TMapaCapas;
  LArista: TAristaMapa;
  LCiclicas: Integer;
begin
  // x usa y e y usa x: un ciclo. z usa x desde fuera del ciclo.
  LGrafo := TGrafoUnidades.Crear(['x', 'y', 'z'], [Arista('x', 'y'), Arista('y', 'x'), Arista('z', 'x')]);
  try
    LMapa := TMapa.Calcular(LGrafo);
  finally
    LGrafo.Free;
  end;
  Assert.AreEqual(1, LMapa.Ciclos);
  Assert.IsTrue(NodoDe(LMapa, 'x').EnCiclo);
  Assert.IsTrue(NodoDe(LMapa, 'y').EnCiclo);
  Assert.IsFalse(NodoDe(LMapa, 'z').EnCiclo, 'z no forma parte del ciclo');
  Assert.AreEqual(NodoDe(LMapa, 'x').Capa, NodoDe(LMapa, 'y').Capa, 'las unidades de un ciclo comparten capa');
  Assert.IsTrue(NodoDe(LMapa, 'z').Capa < NodoDe(LMapa, 'x').Capa, 'z usa al ciclo, así que va encima');

  LCiclicas := 0;
  for LArista in LMapa.Aristas do
    if LArista.EnCiclo then
      Inc(LCiclicas);
  Assert.AreEqual(2, LCiclicas, 'x→y e y→x cierran el ciclo; z→x no');
end;

procedure TTestsMapa.SinDependenciasTodoEstaEnLaCapaCero;
var
  LGrafo: TGrafoUnidades;
  LMapa: TMapaCapas;
  LNodo: TNodoMapa;
begin
  LGrafo := TGrafoUnidades.Crear(['p', 'q'], []);
  try
    LMapa := TMapa.Calcular(LGrafo);
  finally
    LGrafo.Free;
  end;
  Assert.AreEqual(2, LMapa.TotalNodos);
  for LNodo in LMapa.Nodos do
    Assert.AreEqual(0, LNodo.Capa);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsMapa);

end.
