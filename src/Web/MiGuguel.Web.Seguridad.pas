// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Seguridad;

interface

type
  /// <summary>
  /// Defensa contra CSRF y DNS rebinding en las peticiones que cambian algo (POST...). El servidor solo escucha en
  /// 127.0.0.1, pero una página web abierta en el navegador puede enviar un POST a esa dirección. Los navegadores
  /// añaden la cabecera Origin a esos envíos: si viene y no coincide con la dirección a la que se ha llamado, se rechaza.
  /// </summary>
  TSeguridadWeb = class sealed
  public
    /// <summary>
    /// True si la petición es aceptable: sin Origin (curl, scripts, algunos navegadores en navegación directa) o con un
    /// Origin cuyo servidor y puerto son los de la cabecera Host. Además Host debe ser local, para que un nombre de
    /// dominio que apunte a 127.0.0.1 (rebinding) no sirva. Se ignora el esquema (http/https).
    /// </summary>
    class function OrigenPermitido(const AHost, AOrigin: string): Boolean; static;
    /// <summary>True si la cabecera Host es una dirección local (localhost, 127.0.0.1 o [::1]), con o sin puerto.</summary>
    class function HostLocal(const AHost: string): Boolean; static;
    /// <summary>
    /// True si ARuta es de las que atiende el puerto de parejas (GuguPuerto): /gugu/* y los enlaces de revisión
    /// firmados (/revision...). Rechaza «..» y la barra invertida. Es lo único que ese puerto, abierto a la red local,
    /// debe servir: lo comprueba el propio listener con la ruta de la petición, sin fiarse de ninguna cabecera.
    /// </summary>
    class function RutaDeParejas(const ARuta: string): Boolean; static;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Nucleo.DireccionLocal;

class function TSeguridadWeb.HostLocal(const AHost: string): Boolean;
begin
  Result := TDireccionLocal.EsLocal(AHost);
end;

class function TSeguridadWeb.RutaDeParejas(const ARuta: string): Boolean;
begin
  Result := (ARuta.StartsWith('/gugu/') or ARuta.StartsWith('/revision')) and (Pos('..', ARuta) = 0) and
    (Pos('\', ARuta) = 0);
end;

class function TSeguridadWeb.OrigenPermitido(const AHost, AOrigin: string): Boolean;
begin
  Result := TDireccionLocal.OrigenPermitido(AHost, AOrigin);
end;

end.
