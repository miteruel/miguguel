// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.ConfiguracionMinima;

// Configuración de los proyectos custom: un .ini junto al ejecutable, sin la configuración completa de MiGuguel.
// Las claves que faltan toman su valor por defecto.

interface

uses
  MiGuguel.Nucleo.Contratos;

type
  TConfiguracionMinima = class(TInterfacedObject, IConfiguracion)
  strict private
    FPuerto: Integer;
    FNombreGugu: string;
    FSoloLectura: Boolean;
    FRutaBaseDatos: string;
    FMcpToken: string;
  public
    constructor Create(const ARutaIni: string);
    function Puerto: Integer;
    function GuguPuerto: Integer;
    function SemanticaActiva: Boolean;
    function NombreGugu: string;
    function SoloLectura: Boolean;
    function GuguMensajes: Boolean;
    function GuguLlm: Boolean;
    function GuguLlmClaveEnMcp: Boolean;
    /// <summary>Base de datos del proyecto: datos\indice.db junto al ejecutable, salvo que el .ini diga otra cosa.</summary>
    property RutaBaseDatos: string read FRutaBaseDatos;
    /// <summary>
    /// [Servidor] McpToken: si no está vacío, POST /mcp exige «Authorization: Bearer &lt;token&gt;». Vacío (por defecto),
    /// basta con que la petición sea local.
    /// </summary>
    property McpToken: string read FMcpToken;
  end;

implementation

uses
  System.IniFiles,
  System.IOUtils,
  System.SysUtils;

constructor TConfiguracionMinima.Create(const ARutaIni: string);
var
  LIni: TIniFile;
  LCarpeta: string;
begin
  inherited Create;
  LCarpeta := ExtractFilePath(ParamStr(0));
  LIni := TIniFile.Create(ARutaIni);
  try
    FPuerto := LIni.ReadInteger('Servidor', 'Puerto', 6969);
    FNombreGugu := LIni.ReadString('Servidor', 'NombreGugu', 'custom');
    FSoloLectura := LIni.ReadBool('Servidor', 'SoloLectura', False);
    FRutaBaseDatos := LIni.ReadString('Datos', 'Base', 'datos\indice.db');
    FMcpToken := Trim(LIni.ReadString('Servidor', 'McpToken', ''));
  finally
    LIni.Free;
  end;
  if TPath.IsRelativePath(FRutaBaseDatos) then
    FRutaBaseDatos := TPath.Combine(LCarpeta, FRutaBaseDatos);
end;

function TConfiguracionMinima.Puerto: Integer;
begin
  Result := FPuerto;
end;

function TConfiguracionMinima.GuguPuerto: Integer;
begin
  // Sin emparejamiento en red: los proyectos custom no abren el puerto de parejas.
  Result := 0;
end;

function TConfiguracionMinima.SemanticaActiva: Boolean;
begin
  Result := False;
end;

function TConfiguracionMinima.NombreGugu: string;
begin
  Result := FNombreGugu;
end;

function TConfiguracionMinima.SoloLectura: Boolean;
begin
  Result := FSoloLectura;
end;

function TConfiguracionMinima.GuguMensajes: Boolean;
begin
  Result := False;
end;

function TConfiguracionMinima.GuguLlm: Boolean;
begin
  Result := False;
end;

function TConfiguracionMinima.GuguLlmClaveEnMcp: Boolean;
begin
  Result := False;
end;

end.
