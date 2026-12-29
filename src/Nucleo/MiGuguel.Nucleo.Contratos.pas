// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Contratos;

// Contratos de los servicios (interfaces). Van aparte de los adaptadores para que un proyecto que solo necesita la
// interfaz no arrastre la aplicación entera.

interface

uses
  FireDAC.Comp.Client;

type
  /// <summary>Acceso a la base de datos con el mismo cerrojo de escritura y lectura que TFabricaConexiones.</summary>
  IConexiones = interface
    function Conexion: TFDConnection;
    procedure Bloquear;
    procedure Desbloquear;
    procedure BloquearLectura;
    procedure DesbloquearLectura;
  end;

  /// <summary>Lectura de la configuración que usan los controladores y las herramientas.</summary>
  IConfiguracion = interface
    function Puerto: Integer;
    function GuguPuerto: Integer;
    function SemanticaActiva: Boolean;
    function NombreGugu: string;
    function SoloLectura: Boolean;
    function GuguMensajes: Boolean;
    function GuguLlm: Boolean;
    function GuguLlmClaveEnMcp: Boolean;
  end;


implementation

end.