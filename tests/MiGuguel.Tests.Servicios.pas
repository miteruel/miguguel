// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Servicios;

// Pruebas de la fase 1 de la inyección de dependencias: los servicios se pueden fijar con dobles, y los adaptadores por
// defecto dan lo mismo que lo que envuelven.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsServicios = class
  public
    [TearDown] procedure Restaurar;

    [Test] procedure ConexionesFijadasSeUsan;
    [Test] procedure ConfiguracionFijadaSeUsa;
    [Test] procedure PlantillasDefectoDanLoMismoQueTPlantillas;
    [Test] procedure PlantillasFijadasSeUsan;
    [Test] procedure SinFijarHayAdaptadorPorDefecto;
  end;

implementation

uses
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Nucleo.Contratos,
  MiGuguel.Nucleo.Servicios,
  MiGuguel.Web.Plantillas,
  MiGuguel.Web.Servicios;

type
  /// <summary>Doble de IConexiones: cuenta los bloqueos sin tocar la base.</summary>
  TConexionesFalsas = class(TInterfacedObject, IConexiones)
  public
    Bloqueos: Integer;
    function Conexion: TFDConnection;
    procedure Bloquear;
    procedure Desbloquear;
    procedure BloquearLectura;
    procedure DesbloquearLectura;
  end;

  /// <summary>Doble de IConfiguracion con valores fijos.</summary>
  TConfiguracionFalsa = class(TInterfacedObject, IConfiguracion)
  public
    function Puerto: Integer;
    function GuguPuerto: Integer;
    function SemanticaActiva: Boolean;
    function NombreGugu: string;
    function SoloLectura: Boolean;
    function GuguMensajes: Boolean;
    function GuguLlm: Boolean;
    function GuguLlmClaveEnMcp: Boolean;
  end;

  /// <summary>Doble de IPlantillas que siempre devuelve el mismo texto.</summary>
  TPlantillasFalsas = class(TInterfacedObject, IPlantillas)
  public
    function Renderizar(const ANombre: string): string;
    function Escapar(const ATexto: string): string;
  end;

function TConexionesFalsas.Conexion: TFDConnection;
begin
  Result := nil;
end;

procedure TConexionesFalsas.Bloquear;
begin
  Inc(Bloqueos);
end;

procedure TConexionesFalsas.Desbloquear;
begin
end;

procedure TConexionesFalsas.BloquearLectura;
begin
end;

procedure TConexionesFalsas.DesbloquearLectura;
begin
end;

function TConfiguracionFalsa.Puerto: Integer;
begin
  Result := 1234;
end;

function TConfiguracionFalsa.GuguPuerto: Integer;
begin
  Result := 0;
end;

function TConfiguracionFalsa.SemanticaActiva: Boolean;
begin
  Result := False;
end;

function TConfiguracionFalsa.NombreGugu: string;
begin
  Result := 'falso';
end;

function TConfiguracionFalsa.SoloLectura: Boolean;
begin
  Result := False;
end;

function TConfiguracionFalsa.GuguMensajes: Boolean;
begin
  Result := True;
end;

function TConfiguracionFalsa.GuguLlm: Boolean;
begin
  Result := False;
end;

function TConfiguracionFalsa.GuguLlmClaveEnMcp: Boolean;
begin
  Result := False;
end;

function TPlantillasFalsas.Renderizar(const ANombre: string): string;
begin
  Result := 'plantilla falsa';
end;

function TPlantillasFalsas.Escapar(const ATexto: string): string;
begin
  Result := 'escapado falso';
end;

procedure TTestsServicios.Restaurar;
begin
  TServicios.FijarConexiones(nil);
  TServicios.FijarConfiguracion(nil);
  TServiciosWeb.FijarPlantillas(nil);
end;

procedure TTestsServicios.ConexionesFijadasSeUsan;
var
  LFalsas: TConexionesFalsas;
  LServicio: IConexiones;
begin
  LFalsas := TConexionesFalsas.Create;
  LServicio := LFalsas;
  TServicios.FijarConexiones(LServicio);
  TServicios.Conexiones.Bloquear;
  TServicios.Conexiones.Bloquear;
  Assert.AreEqual(2, LFalsas.Bloqueos, 'el doble debe recibir las llamadas');
end;

procedure TTestsServicios.ConfiguracionFijadaSeUsa;
var
  LServicio: IConfiguracion;
begin
  LServicio := TConfiguracionFalsa.Create;
  TServicios.FijarConfiguracion(LServicio);
  Assert.AreEqual(1234, TServicios.Configuracion.Puerto);
  Assert.AreEqual('falso', TServicios.Configuracion.NombreGugu);
end;

procedure TTestsServicios.PlantillasDefectoDanLoMismoQueTPlantillas;
begin
  Assert.AreEqual(TPlantillas.Escapar('<a href="x">&</a>'), TServiciosWeb.Plantillas.Escapar('<a href="x">&</a>'));
end;

procedure TTestsServicios.PlantillasFijadasSeUsan;
var
  LServicio: IPlantillas;
begin
  LServicio := TPlantillasFalsas.Create;
  TServiciosWeb.FijarPlantillas(LServicio);
  Assert.AreEqual('plantilla falsa', TServiciosWeb.Plantillas.Renderizar('informe.html'));
  Assert.AreEqual('escapado falso', TServiciosWeb.Plantillas.Escapar('x'));
end;

procedure TTestsServicios.SinFijarHayAdaptadorPorDefecto;
begin
  Assert.IsNotNull(TServicios.Conexiones, 'conexiones por defecto');
  Assert.IsNotNull(TServicios.Configuracion, 'configuración por defecto');
  Assert.IsNotNull(TServiciosWeb.Plantillas, 'plantillas por defecto');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsServicios);

end.
