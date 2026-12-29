// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.TipoProyecto;

interface

type
  /// <summary>Lo que es una carpeta según los archivos que tiene en disco. No consulta la base de datos.</summary>
  TDeteccionProyecto = record
    /// <summary>False si la carpeta no existe en disco.</summary>
    Existe: Boolean;
    /// <summary>True si tiene marcadores de un proyecto reconocido (.dpr, package.json, pom.xml...).</summary>
    EsProyecto: Boolean;
    /// <summary>True si no es proyecto, pero contiene al menos dos subcarpetas que sí lo son.</summary>
    EsContenedor: Boolean;
    /// <summary>Subcarpetas que son proyecto, contadas hasta TDetectorProyectos.MaxSubproyectos.</summary>
    SubProyectos: Integer;
    /// <summary>Tipo principal, por ejemplo «Aplicación Delphi» o «Carpeta de proyectos». Vacío si no es ninguno.</summary>
    Tipo: string;
    /// <summary>Todos los tipos que delatan los marcadores: un proyecto puede ser Delphi y además Node.js.</summary>
    Tipos: TArray<string>;
    /// <summary>True si hay una carpeta .git (repositorio, o árbol de trabajo de git).</summary>
    Repositorio: Boolean;
  end;

  /// <summary>
  /// Clasifica una carpeta por sus marcadores de disco (el mismo criterio que el catálogo de programas): un
  /// .dpr es una aplicación Delphi, un package.json con «start» o «bin» es una aplicación Node.js, etc. Mira solo
  /// el primer nivel de la carpeta; una carpeta sin marcadores que contenga dos o más proyectos es un contenedor.
  /// Los errores de lectura se tratan como «sin marcador»: una carpeta que no se puede leer no es un proyecto.
  /// </summary>
  TDetectorProyectos = class sealed
  public const
    MaxSubproyectos = 20;
    MaxSubcarpetasRevisadas = 200;
  public
    class function Detectar(const ARuta: string): TDeteccionProyecto; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.IOUtils,
  System.JSON,
  System.SysUtils,
  MiGuguel.Nucleo.Idioma;

const
  // Carpetas que son de herramientas o de compilación, nunca un proyecto por sí mismas.
  CarpetasOmitidas: array[0..6] of string = ('node_modules', 'dcu', '__history', '__pycache__', 'dist', 'Win32', 'Win64');

/// <summary>True si la carpeta contiene un archivo con esa extensión (con punto). False si no se puede leer.</summary>
function TieneExtension(const ARuta, AExtension: string): Boolean;
var
  LArchivos: TArray<string>;
  LArchivo: string;
begin
  Result := False;
  try
    LArchivos := TDirectory.GetFiles(ARuta, '*' + AExtension);
  except
    on E: Exception do
      Exit(False);
  end;
  // GetFiles con comodín puede devolver nombres que solo empiezan igual: se comprueba la extensión exacta.
  for LArchivo in LArchivos do
    if SameText(ExtractFileExt(LArchivo), AExtension) then
      Exit(True);
end;

function TieneArchivo(const ARuta, ANombre: string): Boolean;
begin
  Result := TFile.Exists(TPath.Combine(ARuta, ANombre));
end;

/// <summary>
/// Tipo de un proyecto Node.js según su package.json: aplicación si tiene «bin» o un script «start»; si no,
/// paquete (una librería que se publica en npm). Si el JSON no se puede leer, solo se sabe que es Node.js.
/// </summary>
function TipoNode(const ARuta: string): string;
var
  LJson: TJSONValue;
  LObjeto: TJSONObject;
  LScripts: TJSONValue;
begin
  try
    LJson := TJSONObject.ParseJSONValue(TFile.ReadAllText(TPath.Combine(ARuta, 'package.json'), TEncoding.UTF8));
  except
    on E: Exception do
      LJson := nil;
  end;
  try
    if not (LJson is TJSONObject) then
      Exit(Tr('Proyecto Node.js'));
    LObjeto := TJSONObject(LJson);
    LScripts := LObjeto.GetValue('scripts');
    if (LObjeto.GetValue('bin') <> nil) or
      ((LScripts is TJSONObject) and (TJSONObject(LScripts).GetValue('start') <> nil)) then
      Result := Tr('Aplicación Node.js')
    else
      Result := Tr('Paquete npm');
  finally
    LJson.Free;
  end;
end;

/// <summary>Tipos que delatan los marcadores de la carpeta, sin mirar subcarpetas.</summary>
function TiposDe(const ARuta: string): TArray<string>;
var
  LLista: TList<string>;
begin
  LLista := TList<string>.Create;
  try
    // Un proyecto Delphi tiene un solo tipo aunque tenga varios archivos (.dpr y .dproj).
    if TieneExtension(ARuta, '.dpr') then
      LLista.Add(Tr('Aplicación Delphi'))
    else if TieneExtension(ARuta, '.dpk') then
      LLista.Add(Tr('Paquete Delphi'))
    else if TieneExtension(ARuta, '.dproj') then
      LLista.Add(Tr('Proyecto Delphi'));
    if TieneExtension(ARuta, '.groupproj') then
      LLista.Add(Tr('Grupo de proyectos Delphi'));

    if TieneArchivo(ARuta, 'package.json') then
      LLista.Add(TipoNode(ARuta));

    if TieneExtension(ARuta, '.csproj') or TieneExtension(ARuta, '.sln') then
      LLista.Add(Tr('Proyecto .NET'));

    if TieneArchivo(ARuta, 'pyproject.toml') or TieneArchivo(ARuta, 'setup.py') or
      TieneArchivo(ARuta, 'requirements.txt') then
      LLista.Add(Tr('Proyecto Python'));

    if TieneArchivo(ARuta, 'CMakeLists.txt') then
      LLista.Add(Tr('Proyecto C/C++ (CMake)'))
    else if TieneArchivo(ARuta, 'Makefile') then
      LLista.Add(Tr('Proyecto con Makefile'));

    if TieneArchivo(ARuta, 'pom.xml') or TieneArchivo(ARuta, 'build.gradle') or TieneArchivo(ARuta, 'build.gradle.kts') then
      LLista.Add(Tr('Proyecto Java'));

    if TieneArchivo(ARuta, 'go.mod') then
      LLista.Add(Tr('Módulo Go'));

    if TieneArchivo(ARuta, 'Cargo.toml') then
      LLista.Add(Tr('Crate Rust'));

    // index.html solo cuenta si no hay otro tipo: muchas herramientas generan una página de ejemplo.
    if (LLista.Count = 0) and TieneArchivo(ARuta, 'index.html') then
      LLista.Add(Tr('Sitio web estático'));

    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

function Omitida(const ARuta: string): Boolean;
var
  LNombre: string;
  I: Integer;
begin
  LNombre := TPath.GetFileName(ARuta);
  if (LNombre = '') or (LNombre[1] = '.') then
    Exit(True);
  for I := 0 to Integer(High(CarpetasOmitidas)) do
    if SameText(LNombre, CarpetasOmitidas[I]) then
      Exit(True);
  Result := False;
end;

class function TDetectorProyectos.Detectar(const ARuta: string): TDeteccionProyecto;
var
  LSubcarpetas: TArray<string>;
  LSub: string;
  LRevisadas: Integer;
begin
  Result := Default(TDeteccionProyecto);
  Result.Existe := TDirectory.Exists(ARuta);
  if not Result.Existe then
    Exit;

  Result.Tipos := TiposDe(ARuta);
  Result.EsProyecto := Length(Result.Tipos) > 0;
  Result.Repositorio := TDirectory.Exists(TPath.Combine(ARuta, '.git')) or TFile.Exists(TPath.Combine(ARuta, '.git'));
  if Result.EsProyecto then
  begin
    Result.Tipo := Result.Tipos[0];
    Exit;
  end;

  // Sin marcadores propios: ¿es una carpeta de proyectos? Solo se mira el primer nivel, y se corta al llegar al tope.
  LSubcarpetas := nil;
  try
    LSubcarpetas := TDirectory.GetDirectories(ARuta);
  except
    on E: Exception do
      LSubcarpetas := nil;
  end;
  LRevisadas := 0;
  for LSub in LSubcarpetas do
  begin
    if (LRevisadas >= MaxSubcarpetasRevisadas) or (Result.SubProyectos >= MaxSubproyectos) then
      Break;
    Inc(LRevisadas);
    if (not Omitida(LSub)) and (Length(TiposDe(LSub)) > 0) then
      Inc(Result.SubProyectos);
  end;
  Result.EsContenedor := Result.SubProyectos >= 2;
  if Result.EsContenedor then
    Result.Tipo := Tr('Carpeta de proyectos');
end;

end.
