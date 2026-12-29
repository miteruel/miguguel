// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Suscripciones;

// Quién quiere que le avisen en el buzón cuando cambie el ultraresumen de una carpeta (tabla suscripciones_carpeta). Escribe: toma el
// cerrojo de la conexión compartida. Quién está suscrito se lee con TDatosLectura.Suscriptores.

interface

type
  TSuscripcionesCarpeta = class sealed
  public
    /// <summary>Suscribe a la sesión a los cambios de la carpeta. Si ya lo estaba, no hace nada.</summary>
    class procedure Suscribir(const ASesion: string; ACarpetaId: Integer); static;
    /// <summary>Quita la suscripción. Si no existía, no hace nada.</summary>
    class procedure Desuscribir(const ASesion: string; ACarpetaId: Integer); static;
  end;

implementation

uses
  MiGuguel.Datos.Conexion;

class procedure TSuscripcionesCarpeta.Suscribir(const ASesion: string; ACarpetaId: Integer);
begin
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL('INSERT OR IGNORE INTO suscripciones_carpeta (sesion, carpeta_id) VALUES (?, ?)',
      [ASesion, ACarpetaId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TSuscripcionesCarpeta.Desuscribir(const ASesion: string; ACarpetaId: Integer);
begin
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL('DELETE FROM suscripciones_carpeta WHERE sesion = ? AND carpeta_id = ?',
      [ASesion, ACarpetaId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

end.