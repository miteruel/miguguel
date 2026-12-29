// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Ide.Ajustes;

// Los ajustes de la extensión, en %APPDATA%\MiGuguel\ide.ini, y sus pocos textos fijos (los de la ficha ya vienen traducidos).

interface

uses
  MiGuguel.Ide.Datos;

type
  TAjustesIde = record
  public const
    DireccionDeFabrica = 'http://127.0.0.1:8080';
    /// <summary>Apagadas: pintar en el editor, ejecutar programas y usar un modelo es algo que se elige.</summary>
    FuncionesDeFabrica = [Low(TFuncionIde)..High(TFuncionIde)] - [fuMarcas, fuPruebas, fuExplicar];
  public
    Direccion: string;
    /// <summary>El ApiToken de MiGuguel.ini, si lo tiene. Se escribe a mano en ide.ini.</summary>
    Token: string;
    Funciones: TFuncionesIde;
    /// <summary>Otra carpeta para las pruebas: vacía, la de la persona.</summary>
    class var OtraCarpeta: string;
    class function Archivo: string; static;
    class function Leer: TAjustesIde; static;
    procedure GuardarDireccion;
    procedure GuardarFunciones;
    /// <summary>Lo que dice el menú.</summary>
    class function NombreDe(AFuncion: TFuncionIde): string; static;
    /// <summary>Qué hace y qué necesita, para la ventana donde se activan.</summary>
    class function ExplicacionDe(AFuncion: TFuncionIde): string; static;
  end;

  /// <summary>
  /// Los cambios que la persona ha marcado como revisados, en revisado.ini. Se guarda la huella: si el archivo cambia después,
  /// deja de estarlo.
  /// </summary>
  TRevisadosIde = class sealed
  public
    class function Esta(const ARuta, AHuella: string): Boolean; static;
    class procedure Marcar(const ARuta, AHuella: string; ARevisado: Boolean); static;
  end;

/// <summary>El texto en español o en inglés, según el idioma de Windows.</summary>
function T(const AEspanol, AIngles: string): string;
function CodigoIdioma: string;

implementation

uses
  System.IniFiles,
  System.IOUtils,
  System.SysUtils,
  System.Hash,
  Winapi.Windows;

const
  Seccion = 'MiGuguel';
  SeccionFunciones = 'Funciones';
  // No se traducen ni se cambian: están en el archivo de la persona.
  Claves: array[TFuncionIde] of string = ('Marcas', 'PorQue', 'Revision', 'Llamadas', 'Error', 'Pruebas', 'Plantillas', 'Ejemplos',
    'Encargar', 'Explicar', 'Avisos', 'Conflictos');

function EnEspanol: Boolean;
begin
  Result := (GetUserDefaultUILanguage and $3FF) = LANG_SPANISH;
end;

function T(const AEspanol, AIngles: string): string;
begin
  if EnEspanol then
    Result := AEspanol
  else
    Result := AIngles;
end;

function CodigoIdioma: string;
begin
  Result := T('es', 'en');
end;

class function TAjustesIde.Archivo: string;
begin
  if OtraCarpeta <> '' then
    Exit(TPath.Combine(OtraCarpeta, 'ide.ini'));
  Result := TPath.Combine(TPath.Combine(TPath.GetHomePath, 'MiGuguel'), 'ide.ini');
end;

class function TAjustesIde.Leer: TAjustesIde;
var
  LIni: TIniFile;
  LLimpia: string;
  LFuncion: TFuncionIde;
begin
  Result.Direccion := DireccionDeFabrica;
  Result.Token := '';
  Result.Funciones := FuncionesDeFabrica;
  if not FileExists(Archivo) then
    Exit;
  LIni := TIniFile.Create(Archivo);
  try
    if TLectorIde.DireccionValida(LIni.ReadString(Seccion, 'Direccion', DireccionDeFabrica), LLimpia) then
      Result.Direccion := LLimpia;
    Result.Token := Trim(LIni.ReadString(Seccion, 'Token', ''));
    for LFuncion := Low(TFuncionIde) to High(TFuncionIde) do
      if LIni.ReadBool(SeccionFunciones, Claves[LFuncion], LFuncion in FuncionesDeFabrica) then
        Include(Result.Funciones, LFuncion)
      else
        Exclude(Result.Funciones, LFuncion);
  finally
    LIni.Free;
  end;
end;

procedure TAjustesIde.GuardarFunciones;
var
  LIni: TIniFile;
  LFuncion: TFuncionIde;
begin
  ForceDirectories(ExtractFilePath(Archivo));
  LIni := TIniFile.Create(Archivo);
  try
    for LFuncion := Low(TFuncionIde) to High(TFuncionIde) do
      LIni.WriteBool(SeccionFunciones, Claves[LFuncion], LFuncion in Funciones);
  finally
    LIni.Free;
  end;
end;

class function TAjustesIde.NombreDe(AFuncion: TFuncionIde): string;
begin
  case AFuncion of
    fuMarcas: Result := T('Marcas de color en el margen', 'Colour marks in the gutter');
    fuPorQue: Result := T('Por qué está así esta línea', 'Why this line is like this');
    fuRevision: Result := T('Revisar antes del commit', 'Review before the commit');
    fuLlamadas: Result := T('Quién llama a esta rutina y a quién llama', 'Who calls this routine and whom it calls');
    fuError: Result := T('Explicar un error de compilación', 'Explain a compiler error');
    fuPruebas: Result := T('Pruebas de esta unidad', 'Tests for this unit');
    fuPlantillas: Result := T('Plantillas de código', 'Code templates');
    fuEjemplos: Result := T('Ejemplos en mis otros proyectos', 'Examples in my other projects');
    fuEncargar: Result := T('Encargar esto a Claude o Codex', 'Hand this to Claude or Codex');
    fuExplicar: Result := T('Explicar esta rutina', 'Explain this routine');
    fuAvisos: Result := T('Avisar si un agente cambia el archivo abierto', 'Warn when an agent changes the open file');
  else
    Result := T('Avisar si cambia en el disco algo sin guardar', 'Warn when a file with unsaved changes changes on disk');
  end;
end;

class function TAjustesIde.ExplicacionDe(AFuncion: TFuncionIde): string;
begin
  case AFuncion of
    fuMarcas: Result := T('Azul: cambiado desde el último commit. Rojo: falta algo que había. Naranja: hallazgo por mirar.',
      'Blue: changed since the last commit. Red: something was removed. Orange: finding to look at.');
    fuPorQue: Result := T('Quién la cambió, en qué commit y qué se había pedido.', 'Who changed it, in which commit and what was asked.');
    fuRevision: Result := T('Todo lo cambiado en el proyecto, y vas marcando lo que ya has visto.',
      'Everything changed in the project; tick what you have already seen.');
    fuLlamadas: Result := T('Y qué puedes romper si la cambias.', 'And what you may break by changing it.');
    fuError: Result := T('Copia el mensaje: dice qué significa y si ya te había pasado.',
      'Copy the message: it says what it means and whether it happened before.');
    fuPruebas: Result := T('Ejecuta programas de tu proyecto. Necesita su nombre en ComprobacionTrabajos.',
      'Runs programs from your project. Needs its name in ComprobacionTrabajos.');
    fuPlantillas: Result := T('Inserta un trozo de código en el cursor, y guarda los tuyos.',
      'Inserts a piece of code at the cursor, and saves your own.');
    fuEjemplos: Result := T('Cómo usaste antes esa clase o esa rutina.', 'How you used that class or routine before.');
    fuEncargar: Result := T('Copia tu petición con el archivo, las líneas y el código. Lo pegas tú.',
      'Copies your request with the file, lines and code. You paste it.');
    fuExplicar: Result := T('Con el modelo de tu red: el código no sale de ella. Necesita SemanticaActiva=1.',
      'With the model in your network: the code never leaves it. Needs SemanticaActiva=1.');
    fuAvisos: Result := T('Un aviso arriba de la ventana de MiGuguel.', 'A notice at the top of the MiGuguel window.');
  else
    Result := T('Para no perder lo tuyo ni lo que escribió el otro.', 'So neither your work nor the other''s is lost.');
  end;
end;

{ TRevisadosIde }

function ArchivoRevisados: string;
begin
  Result := TPath.Combine(ExtractFilePath(TAjustesIde.Archivo), 'revisado.ini');
end;

/// <summary>Una ruta puede llevar «=» o «[», que en un .ini son otra cosa.</summary>
function ClaveDe(const ARuta: string): string;
begin
  Result := Copy(THashSHA2.GetHashString(LowerCase(ARuta)), 1, 24);
end;

class function TRevisadosIde.Esta(const ARuta, AHuella: string): Boolean;
var
  LIni: TIniFile;
begin
  LIni := TIniFile.Create(ArchivoRevisados);
  try
    Result := (AHuella <> '') and (LIni.ReadString('Revisado', ClaveDe(ARuta), '') = AHuella);
  finally
    LIni.Free;
  end;
end;

class procedure TRevisadosIde.Marcar(const ARuta, AHuella: string; ARevisado: Boolean);
var
  LIni: TIniFile;
begin
  ForceDirectories(ExtractFilePath(ArchivoRevisados));
  LIni := TIniFile.Create(ArchivoRevisados);
  try
    if ARevisado then
      LIni.WriteString('Revisado', ClaveDe(ARuta), AHuella)
    else
      LIni.DeleteKey('Revisado', ClaveDe(ARuta));
  finally
    LIni.Free;
  end;
end;

procedure TAjustesIde.GuardarDireccion;
var
  LIni: TIniFile;
begin
  ForceDirectories(ExtractFilePath(Archivo));
  LIni := TIniFile.Create(Archivo);
  try
    LIni.WriteString(Seccion, 'Direccion', Direccion);
  finally
    LIni.Free;
  end;
end;

end.
