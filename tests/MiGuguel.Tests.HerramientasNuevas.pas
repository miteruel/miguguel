// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.HerramientasNuevas;

// Pruebas de la lógica pura de las herramientas incorporacion, reglas_propias, inventario_migracion y consenso_revision:
// lectura de reglas, coincidencias, clasificación de unidades externas y cruce de hallazgos. No usan base de datos.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsHerramientasNuevas = class
  public
    [Test] procedure ReglasSeLeenYSeñalanErroresDeFormato;
    [Test] procedure ReglaSinPuntoCoincideConLaCapa;
    [Test] procedure ReglaConPuntoCoincideConElPrefijo;
    [Test] procedure ReglasDetectanLasInfracciones;
    [Test] procedure ClasificacionDeUnidadesExternas;
    [Test] procedure ConsensoCuentaCoincidenciasConTolerancia;
    [Test] procedure ConsensoRechazaUnaListaRota;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Busqueda.Consenso,
  MiGuguel.Busqueda.InventarioMigracion,
  MiGuguel.Busqueda.ReglasPropias;

procedure TTestsHerramientasNuevas.ReglasSeLeenYSeñalanErroresDeFormato;
var
  LReglas: TArray<TReglaPropia>;
  LErrores: string;
begin
  LReglas := TReglasPropias.Parsear('# comentario' + sLineBreak + 'Datos -> Web' + sLineBreak +
    'linea sin flecha' + sLineBreak + ' -> Solo' + sLineBreak, LErrores);
  Assert.AreEqual(1, Integer(Length(LReglas)), 'solo una regla es válida');
  Assert.AreEqual('Datos', LReglas[0].Desde);
  Assert.AreEqual('Web', LReglas[0].Hacia);
  Assert.AreEqual(2, LReglas[0].Linea, 'la línea se cuenta desde 1, con los comentarios');
  Assert.IsTrue(Pos('línea 3', LErrores) > 0, LErrores);
  Assert.IsTrue(Pos('línea 4', LErrores) > 0, LErrores);
end;

procedure TTestsHerramientasNuevas.ReglaSinPuntoCoincideConLaCapa;
begin
  Assert.IsTrue(TReglasPropias.Coincide('Datos', 'MiGuguel.Datos.Conexion'));
  Assert.IsFalse(TReglasPropias.Coincide('Datos', 'MiGuguel.Nucleo.Datos'), 'Datos está en otra posición');
end;

procedure TTestsHerramientasNuevas.ReglaConPuntoCoincideConElPrefijo;
begin
  Assert.IsTrue(TReglasPropias.Coincide('MiGuguel.Datos', 'MiGuguel.Datos.Conexion'));
  Assert.IsTrue(TReglasPropias.Coincide('MiGuguel.Datos', 'MiGuguel.Datos'));
  Assert.IsFalse(TReglasPropias.Coincide('MiGuguel.Datos', 'MiGuguel.Datosx.Y'), 'el prefijo debe acabar en punto');
end;

procedure TTestsHerramientasNuevas.ReglasDetectanLasInfracciones;
var
  LReglas: TArray<TReglaPropia>;
  LPares: TArray<TParUnidades>;
  LInfracciones: TArray<TInfraccionPropia>;
  LErrores: string;
begin
  LReglas := TReglasPropias.Parsear('Datos -> Web' + sLineBreak, LErrores);
  SetLength(LPares, 3);
  LPares[0].Desde := 'MiGuguel.Datos.A';
  LPares[0].Hacia := 'MiGuguel.Web.B';
  LPares[1].Desde := 'MiGuguel.Web.B';
  LPares[1].Hacia := 'MiGuguel.Datos.A';
  LPares[2].Desde := 'MiGuguel.Datos.A';
  LPares[2].Hacia := 'MiGuguel.Datos.C';
  LInfracciones := TReglasPropias.Infracciones(LReglas, LPares);
  Assert.AreEqual(1, Integer(Length(LInfracciones)), 'solo Datos usando Web incumple');
  Assert.AreEqual('MiGuguel.Datos.A', LInfracciones[0].UnidadDesde);
  Assert.AreEqual('MiGuguel.Web.B', LInfracciones[0].UnidadHacia);
end;

procedure TTestsHerramientasNuevas.ClasificacionDeUnidadesExternas;
var
  LGrupo: string;
begin
  TInventarioMigracion.Pista('Vcl.Forms', LGrupo);
  Assert.AreEqual('Interfaz gráfica', LGrupo);
  TInventarioMigracion.Pista('WinApi.Windows', LGrupo);
  Assert.AreEqual('API de Windows', LGrupo, 'no distingue mayúsculas');
  TInventarioMigracion.Pista('System.SysUtils', LGrupo);
  Assert.AreEqual('RTL', LGrupo);
  TInventarioMigracion.Pista('MiLibreria.Cosa', LGrupo);
  Assert.AreEqual('Otras', LGrupo, 'lo desconocido se marca para revisar');
end;

procedure TTestsHerramientasNuevas.ConsensoCuentaCoincidenciasConTolerancia;
var
  LInforme, LError: string;
begin
  LInforme := TConsenso.Comparar(
    '[{"ruta":"src/a.pas","linea":10},{"ruta":"src/b.pas","linea":5},{"ruta":"src/c.pas","linea":1}]',
    '[{"ruta":"src/a.pas","linea":12},{"ruta":"src/b.pas","linea":40}]', LError);
  Assert.AreEqual('', LError);
  Assert.IsTrue(Pos('## Coinciden (1)', LInforme) > 0, 'a.pas coincide: 10 frente a 12 está en la tolerancia');
  Assert.IsTrue(Pos('## Solo en la primera (2)', LInforme) > 0, LInforme);
  Assert.IsTrue(Pos('## Solo en la segunda (1)', LInforme) > 0, LInforme);
end;

procedure TTestsHerramientasNuevas.ConsensoRechazaUnaListaRota;
var
  LInforme, LError: string;
begin
  LInforme := TConsenso.Comparar('no es json', '[]', LError);
  Assert.AreEqual('', LInforme);
  Assert.IsTrue(LError <> '', 'una lista que no es JSON se rechaza');
  LInforme := TConsenso.Comparar('[{"ruta":"src/a.pas"}]', '[]', LError);
  Assert.AreEqual('', LInforme);
  Assert.IsTrue(Pos('linea', LError) > 0, LError);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsHerramientasNuevas);

end.
