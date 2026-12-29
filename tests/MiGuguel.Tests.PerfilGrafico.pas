// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.PerfilGrafico;

interface

uses
  DUnitX.TestFramework;

type
  /// <summary>Gráfico de evolución de /perfil: generación del SVG y consultas de solo lectura del historial.</summary>
  [TestFixture]
  TTestsPerfilGrafico = class
  strict private
    FCarpeta: string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure SinDatosDiceQueFaltanEjecuciones;
    [Test] procedure UnSoloPuntoDiceQueFaltanEjecuciones;
    [Test] procedure VariosPuntosDibujanLineaYCirculos;
    [Test] procedure NombreSeEscapa;
    [Test] procedure DuracionesRecientesDevuelvenLasUltimasEnOrden;
    [Test] procedure DuracionesRecientesNoInterpretanElNombre;
    [Test] procedure NombresRegistradosSinRepetir;
  end;

implementation

uses
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.TareasPerfil,
  MiGuguel.Web.Controladores.Perfil;

const
  RutaDllRelativa = '..\sqlite3.dll';

function Ocurrencias(const ATexto, AFragmento: string): Integer;
var
  LPosicion: Integer;
begin
  Result := 0;
  LPosicion := Pos(AFragmento, ATexto);
  while LPosicion > 0 do
  begin
    Inc(Result);
    LPosicion := PosEx(AFragmento, ATexto, LPosicion + Length(AFragmento));
  end;
end;

procedure TTestsPerfilGrafico.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-grafico-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
end;

procedure TTestsPerfilGrafico.Limpiar;
begin
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsPerfilGrafico.SinDatosDiceQueFaltanEjecuciones;
var
  LSvg: string;
begin
  LSvg := GraficoEvolucionSvg('indexar.archivos', nil);
  Assert.IsTrue(Pos('Aún no hay suficientes ejecuciones', LSvg) > 0, 'Debe avisar de que faltan ejecuciones');
  Assert.AreEqual(0, Ocurrencias(LSvg, '<svg'), 'Sin dos puntos no hay gráfico');
end;

procedure TTestsPerfilGrafico.UnSoloPuntoDiceQueFaltanEjecuciones;
var
  LSvg: string;
begin
  LSvg := GraficoEvolucionSvg('indexar.archivos', [120.0]);
  Assert.IsTrue(Pos('Aún no hay suficientes ejecuciones', LSvg) > 0, 'Un solo punto no basta para una línea');
  Assert.AreEqual(0, Ocurrencias(LSvg, '<svg'), 'Con un punto no hay gráfico');
end;

procedure TTestsPerfilGrafico.VariosPuntosDibujanLineaYCirculos;
var
  LSvg: string;
begin
  LSvg := GraficoEvolucionSvg('indexar.archivos', [100.0, 150.0, 90.0]);
  Assert.AreEqual(1, Ocurrencias(LSvg, '<svg'), 'Debe haber un SVG');
  Assert.AreEqual(1, Ocurrencias(LSvg, '<polyline'), 'Una línea con todos los puntos');
  Assert.AreEqual(3, Ocurrencias(LSvg, '<circle'), 'Un marcador por ejecución');
  Assert.IsTrue(Pos('150 ms</text>', LSvg) > 0, 'La etiqueta superior es el máximo de la serie');
  Assert.AreEqual(0, Ocurrencias(LSvg, 'suficientes'), 'Con tres puntos no hay aviso');
end;

procedure TTestsPerfilGrafico.NombreSeEscapa;
var
  LSvg: string;
begin
  LSvg := GraficoEvolucionSvg('<b>x & "y"</b>', [1.0, 2.0]);
  Assert.AreEqual(0, Ocurrencias(LSvg, '<b>'), 'El nombre no debe salir como HTML');
  Assert.IsTrue(Pos('&lt;b&gt;x &amp; &quot;y&quot;&lt;/b&gt;', LSvg) > 0, 'El nombre debe ir escapado');
end;

procedure TTestsPerfilGrafico.DuracionesRecientesDevuelvenLasUltimasEnOrden;
var
  LValores: TArray<Double>;
begin
  TTareasPerfil.Registrar('a', 0, Now, 10);
  TTareasPerfil.Registrar('a', 0, Now, 20);
  TTareasPerfil.Registrar('b', 0, Now, 99);
  TTareasPerfil.Registrar('a', 0, Now, 30);
  TTareasPerfil.Registrar('a', 0, Now, 40);

  LValores := TTareasPerfil.DuracionesRecientes('a', 2);
  Assert.AreEqual(2, Integer(Length(LValores)), 'Solo las dos últimas');
  Assert.AreEqual(30, Integer(Trunc(LValores[0])), 'La más antigua de las dos primero');
  Assert.AreEqual(40, Integer(Trunc(LValores[1])), 'La más reciente al final');

  Assert.AreEqual(0, Integer(Length(TTareasPerfil.DuracionesRecientes('inexistente', 5))), 'Nombre sin ejecuciones');
end;

procedure TTestsPerfilGrafico.DuracionesRecientesNoInterpretanElNombre;
begin
  TTareasPerfil.Registrar('a', 0, Now, 10);
  Assert.AreEqual(0, Integer(Length(TTareasPerfil.DuracionesRecientes('a'' OR 1=1 --', 5))),
    'El nombre va como parámetro, no concatenado en el SQL');
  Assert.AreEqual(1, Integer(Length(TTareasPerfil.DuracionesRecientes('a', 5))), 'La tarea sigue ahí');
end;

procedure TTestsPerfilGrafico.NombresRegistradosSinRepetir;
var
  LNombres: TArray<string>;
begin
  TTareasPerfil.Registrar('b', 0, Now, 1);
  TTareasPerfil.Registrar('a', 0, Now, 1);
  TTareasPerfil.Registrar('a', 0, Now, 1);

  LNombres := TTareasPerfil.NombresRegistrados;
  Assert.AreEqual(2, Integer(Length(LNombres)), 'Sin repetir');
  Assert.AreEqual('a', LNombres[0], 'Orden alfabético');
  Assert.AreEqual('b', LNombres[1], 'Orden alfabético');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsPerfilGrafico);

end.
