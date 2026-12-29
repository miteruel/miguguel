// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Servicios;

// Servicios que el código necesita (base de datos, configuración) detrás de interfaces. Fase 1 de la inyección de
// dependencias: los adaptadores por defecto solo reenvían a lo que ya existe, sin cambiar el comportamiento. Quien
// quiera otra implementación (una prueba, una versión custom) la fija con TServicios.Fijar...

interface

uses
  FireDAC.Comp.Client,
  MiGuguel.Nucleo.Contratos;

type
  /// <summary>Reenvía a TFabricaConexiones. No guarda nada: es un nombre para la misma base.</summary>
  TAdaptadorConexiones = class(TInterfacedObject, IConexiones)
  public
    function Conexion: TFDConnection;
    procedure Bloquear;
    procedure Desbloquear;
    procedure BloquearLectura;
    procedure DesbloquearLectura;
  end;

  /// <summary>Lee TEntorno.Configuracion en cada llamada: si la configuración cambia, el adaptador lo ve.</summary>
  TAdaptadorConfiguracion = class(TInterfacedObject, IConfiguracion)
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

  /// <summary>
  /// Punto de composición: devuelve el servicio fijado o, si no hay ninguno, el adaptador por defecto. Fijar nil
  /// vuelve al adaptador por defecto.
  /// </summary>
  TServicios = class sealed
  public
    class function Conexiones: IConexiones; static;
    class function Configuracion: IConfiguracion; static;
    class procedure FijarConexiones(AServicio: IConexiones); static;
    class procedure FijarConfiguracion(AServicio: IConfiguracion); static;
  end;

implementation

uses
  MiGuguel.Datos.Conexion,
  MiGuguel.Nucleo.Entorno,
  MiGuguel.Nucleo.Configuracion;

var
  GConexiones: IConexiones;
  GConfiguracion: IConfiguracion;

function TAdaptadorConexiones.Conexion: TFDConnection;
begin
  Result := TFabricaConexiones.Conexion;
end;

procedure TAdaptadorConexiones.Bloquear;
begin
  TFabricaConexiones.Bloquear;
end;

procedure TAdaptadorConexiones.Desbloquear;
begin
  TFabricaConexiones.Desbloquear;
end;

procedure TAdaptadorConexiones.BloquearLectura;
begin
  TFabricaConexiones.BloquearLectura;
end;

procedure TAdaptadorConexiones.DesbloquearLectura;
begin
  TFabricaConexiones.DesbloquearLectura;
end;

function TAdaptadorConfiguracion.Puerto: Integer;
begin
  Result := TEntorno.Configuracion.Puerto;
end;

function TAdaptadorConfiguracion.GuguPuerto: Integer;
begin
  Result := TEntorno.Configuracion.GuguPuerto;
end;

function TAdaptadorConfiguracion.SemanticaActiva: Boolean;
begin
  Result := TEntorno.Configuracion.SemanticaActiva;
end;

function TAdaptadorConfiguracion.NombreGugu: string;
begin
  Result := TEntorno.Configuracion.NombreGugu;
end;

function TAdaptadorConfiguracion.SoloLectura: Boolean;
begin
  Result := TEntorno.Configuracion.SoloLectura;
end;

function TAdaptadorConfiguracion.GuguMensajes: Boolean;
begin
  Result := TEntorno.Configuracion.GuguMensajes;
end;

function TAdaptadorConfiguracion.GuguLlm: Boolean;
begin
  Result := (TEntorno.Configuracion <> nil) and TEntorno.Configuracion.GuguLlm;
end;

function TAdaptadorConfiguracion.GuguLlmClaveEnMcp: Boolean;
begin
  Result := (TEntorno.Configuracion <> nil) and TEntorno.Configuracion.GuguLlmClaveEnMcp;
end;

class function TServicios.Conexiones: IConexiones;
begin
  if GConexiones = nil then
    GConexiones := TAdaptadorConexiones.Create;
  Result := GConexiones;
end;

class function TServicios.Configuracion: IConfiguracion;
begin
  if GConfiguracion = nil then
    GConfiguracion := TAdaptadorConfiguracion.Create;
  Result := GConfiguracion;
end;

class procedure TServicios.FijarConexiones(AServicio: IConexiones);
begin
  GConexiones := AServicio;
end;

class procedure TServicios.FijarConfiguracion(AServicio: IConfiguracion);
begin
  GConfiguracion := AServicio;
end;

end.
