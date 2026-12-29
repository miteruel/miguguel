// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Custom.Arranque;

// Arranque de los proyectos custom: lee su configuración, abre su base de datos y aplica el esquema. Se registra
// sola como arranque del servidor mínimo (TServidorMinimo.RegistrarArranque).

interface

uses
  MiGuguel.Indexador.Gestor;

type
  TArranqueCustom = class sealed
  public
    class procedure Preparar; static;
    /// <summary>Gestor de trabajos del proyecto (indexación en segundo plano). Nil hasta el arranque.</summary>
    class function Gestor: TGestorTrabajos; static;
    /// <summary>[Servidor] McpToken de custom.ini; vacío hasta el arranque o si no hay.</summary>
    class function McpToken: string; static;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Nucleo.ConfiguracionMinima,
  MiGuguel.Web.Minimo.Servidor;

var
  GConfiguracion: TConfiguracionMinima;
  GGestor: TGestorTrabajos;

class procedure TArranqueCustom.Preparar;
var
  LCarpeta: string;
begin
  LCarpeta := ExtractFilePath(ParamStr(0));
  GConfiguracion := TConfiguracionMinima.Create(TPath.Combine(LCarpeta, 'custom.ini'));
  TDirectory.CreateDirectory(ExtractFilePath(GConfiguracion.RutaBaseDatos));
  TFabricaConexiones.Inicializar(TPath.Combine(LCarpeta, 'sqlite3.dll'), GConfiguracion.RutaBaseDatos);
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
  GGestor := TGestorTrabajos.Create(1);
end;

class function TArranqueCustom.Gestor: TGestorTrabajos;
begin
  Result := GGestor;
end;

class function TArranqueCustom.McpToken: string;
begin
  Result := '';
  if GConfiguracion <> nil then
    Result := GConfiguracion.McpToken;
end;

initialization
  TServidorMinimo.RegistrarArranque(TArranqueCustom.Preparar);

end.
