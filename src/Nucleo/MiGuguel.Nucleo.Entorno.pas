// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Entorno;

// Lo que el resto del Nucleo necesita saber de la aplicación sin depender de ella: la configuración activa. La fija la aplicación al
// arrancar (TAplicacion.Inicializar) y la quita al cerrar. Vive aparte, como TRutasPropias, para que una unidad de Nucleo no tenga que
// usar la raíz de composición (que usa capas superiores) solo para leer un valor del .ini.

interface

uses
  MiGuguel.Nucleo.Configuracion;

type
  TEntorno = class sealed
  public
    /// <summary>La aplicación fija su configuración al arrancar y la pone a nil al cerrar.</summary>
    class procedure FijarConfiguracion(AConfiguracion: TConfiguracion); static;
    /// <summary>La configuración activa, o nil si la aplicación aún no ha arrancado (o ya ha cerrado).</summary>
    class function Configuracion: TConfiguracion; static;
  end;

implementation

var
  GConfiguracion: TConfiguracion;

class procedure TEntorno.FijarConfiguracion(AConfiguracion: TConfiguracion);
begin
  GConfiguracion := AConfiguracion;
end;

class function TEntorno.Configuracion: TConfiguracion;
begin
  Result := GConfiguracion;
end;

end.