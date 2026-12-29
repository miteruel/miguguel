// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.FichaProyecto;

interface

uses
  MiGuguel.Nucleo.TipoProyecto;

type
  /// <summary>Un comando que la carpeta declara en sus archivos. Solo se muestra: MiGuguel no lo ejecuta.</summary>
  TComandoProyecto = record
    /// <summary>instalar, build, test, ejecutar u otro.</summary>
    Tipo: string;
    Etiqueta: string;
    Linea: string;
  end;

  /// <summary>Ficha de una carpeta: lo que se deduce de sus archivos, sin ejecutar nada.</summary>
  TFichaProyecto = record
    Deteccion: TDeteccionProyecto;
    Comandos: TArray<TComandoProyecto>;
    /// <summary>Lo que hace falta para instalarlo o ejecutarlo: Node.js 20, Delphi 12, variables de entorno...</summary>
    Requisitos: TArray<string>;
    /// <summary>MIT, Apache 2.0, GPL...; «Sin licencia detectada» si no hay.</summary>
    Licencia: string;
    /// <summary>Avisos («AVISO: ...») e información («Info: ...») sobre la salud de la carpeta.</summary>
    Salud: TArray<string>;
  end;

  /// <summary>
  /// Ficha de un proyecto a partir de sus archivos en disco: comandos de instalación, compilación y arranque,
  /// requisitos, licencia y avisos de salud. Es la lógica del catálogo de programas, sin la búsqueda de claves
  /// en el código. Nunca ejecuta nada ni escribe en la carpeta. Los errores de lectura se convierten en
  /// avisos o se omiten: una ficha incompleta es mejor que ninguna.
  /// </summary>
  TFichaProyectos = class sealed
  public
    class function Leer(const ARuta: string): TFichaProyecto; static;
    class function Comandos(const ARuta: string): TArray<TComandoProyecto>; static;
    class function Requisitos(const ARuta: string): TArray<string>; static;
    class function Licencia(const ARuta: string): string; static;
    class function Salud(const ARuta: string): TArray<string>; static;
    /// <summary>
    /// True si una línea de Salud es un aviso: empieza por «AVISO:» o por su traducción (Tr('AVISO') y dos puntos). Las
    /// líneas se traducen en el hilo que las pide, que es el mismo que las pinta.
    /// </summary>
    class function EsAviso(const ALinea: string): Boolean; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.DateUtils,
  System.IOUtils,
  System.JSON,
  System.RegularExpressions,
  System.SysUtils,
  MiGuguel.Nucleo.Formato,
  MiGuguel.Nucleo.Idioma;

const
  // Carpetas regenerables: se miden porque ocupan espacio y se pueden borrar.
  CarpetasRegenerables: array[0..5] of string = ('node_modules', 'dcu', 'dist', '__pycache__', '__history', 'bin');
  DiasSinActividad = 365;

/// <summary>Texto de un archivo, o cadena vacía si no existe o no se puede leer.</summary>
function Texto(const ARuta: string): string;
begin
  Result := '';
  if TFile.Exists(ARuta) then
    try
      Result := TFile.ReadAllText(ARuta, TEncoding.UTF8);
    except
      on E: Exception do
        Result := '';
    end;
end;

/// <summary>Objeto JSON de un archivo, o nil. El llamador libera el resultado.</summary>
function CargarJson(const ARuta: string): TJSONObject;
var
  LValor: TJSONValue;
begin
  Result := nil;
  if not TFile.Exists(ARuta) then
    Exit;
  try
    LValor := TJSONObject.ParseJSONValue(TFile.ReadAllText(ARuta, TEncoding.UTF8));
  except
    on E: Exception do
      LValor := nil;
  end;
  if LValor is TJSONObject then
    Result := TJSONObject(LValor)
  else
    LValor.Free;
end;

/// <summary>Ruta del primer archivo de la carpeta con esa extensión, o cadena vacía.</summary>
function PrimerArchivo(const ARuta, AExtension: string): string;
var
  LArchivos: TArray<string>;
  LArchivo: string;
begin
  Result := '';
  try
    LArchivos := TDirectory.GetFiles(ARuta, '*' + AExtension);
  except
    on E: Exception do
      Exit;
  end;
  for LArchivo in LArchivos do
    if SameText(ExtractFileExt(LArchivo), AExtension) then
      Exit(LArchivo);
end;

function Existe(const ARuta, ANombre: string): Boolean;
begin
  Result := TFile.Exists(TPath.Combine(ARuta, ANombre));
end;

procedure Anadir(var ALista: TList<TComandoProyecto>; const ATipo, AEtiqueta, ALinea: string);
var
  LComando: TComandoProyecto;
begin
  LComando.Tipo := ATipo;
  LComando.Etiqueta := AEtiqueta;
  LComando.Linea := ALinea;
  ALista.Add(LComando);
end;

/// <summary>Nombre de imagen Docker a partir del nombre de la carpeta: minúsculas y guiones.</summary>
function NombreImagen(const ARuta: string): string;
begin
  Result := TRegEx.Replace(LowerCase(TPath.GetFileName(ExcludeTrailingPathDelimiter(ARuta))), '[^a-z0-9]+', '-');
end;

class function TFichaProyectos.Comandos(const ARuta: string): TArray<TComandoProyecto>;
var
  LLista: TList<TComandoProyecto>;
  LJson: TJSONObject;
  LScripts: TJSONValue;
  LPm, LNombre, LDproj, LLinea, LTarget: string;
  LLineas: TArray<string>;
  LContador: Integer;
begin
  LLista := TList<TComandoProyecto>.Create;
  try
    if not TDirectory.Exists(ARuta) then
      Exit(nil);

    // Node: npm o bun según el lockfile; scripts de package.json
    if Existe(ARuta, 'package.json') then
    begin
      if Existe(ARuta, 'bun.lock') or Existe(ARuta, 'bun.lockb') then
        LPm := 'bun'
      else
        LPm := 'npm';
      Anadir(LLista, 'instalar', Tr('Instalar dependencias'), LPm + ' install');
      LJson := CargarJson(TPath.Combine(ARuta, 'package.json'));
      try
        if LJson <> nil then
        begin
          LScripts := LJson.GetValue('scripts');
          if LScripts is TJSONObject then
            for LNombre in ['dev', 'start', 'preview', 'build', 'test', 'lint'] do
              if TJSONObject(LScripts).GetValue(LNombre) <> nil then
                if LNombre = 'dev' then
                  Anadir(LLista, 'ejecutar', Tr('Desarrollo (dev)'), LPm + ' run dev')
                else if LNombre = 'start' then
                  Anadir(LLista, 'ejecutar', Tr('Arranque (start)'), LPm + ' run start')
                else if LNombre = 'preview' then
                  Anadir(LLista, 'ejecutar', Tr('Vista previa (preview)'), LPm + ' run preview')
                else if LNombre = 'build' then
                  Anadir(LLista, 'build', Tr('Compilar (build)'), LPm + ' run build')
                else if LNombre = 'test' then
                  Anadir(LLista, 'test', Tr('Pruebas (test)'), LPm + ' run test')
                else
                  Anadir(LLista, 'otro', 'Lint', LPm + ' run lint');
        end;
      finally
        LJson.Free;
      end;
    end;

    // Python: requisitos, pruebas y punto de entrada
    if Existe(ARuta, 'requirements.txt') then
      Anadir(LLista, 'instalar', Tr('Instalar dependencias'), 'pip install -r requirements.txt')
    else if Existe(ARuta, 'pyproject.toml') then
      Anadir(LLista, 'instalar', Tr('Instalar el paquete'), 'pip install -e .');
    if Existe(ARuta, 'pytest.ini') or (TDirectory.Exists(TPath.Combine(ARuta, 'tests')) and
      (Existe(ARuta, 'requirements.txt') or Existe(ARuta, 'pyproject.toml'))) then
      Anadir(LLista, 'test', Tr('Pruebas (pytest)'), 'pytest');
    for LNombre in ['server.py', 'main.py', 'app.py'] do
      if Existe(ARuta, LNombre) and (Existe(ARuta, 'requirements.txt') or Existe(ARuta, 'pyproject.toml')) then
      begin
        Anadir(LLista, 'ejecutar', TrF('Arranque (%s)', [LNombre]), 'python ' + LNombre);
        Break;
      end;

    // Delphi: build.bat o MSBuild sobre el primer .dproj
    LDproj := PrimerArchivo(ARuta, '.dproj');
    if LDproj <> '' then
      if Existe(ARuta, 'build.bat') then
        Anadir(LLista, 'build', Tr('Compilar (build.bat)'), 'build.bat')
      else
        Anadir(LLista, 'build', Tr('Compilar (MSBuild)'),
          'msbuild "' + TPath.GetFileName(LDproj) + '" /t:Build /p:Config=Debug /p:Platform=Win64');

    // Make: primeros objetivos del Makefile
    if Existe(ARuta, 'Makefile') then
    begin
      LContador := 0;
      LLineas := TFile.ReadAllLines(TPath.Combine(ARuta, 'Makefile'), TEncoding.UTF8);
      for LLinea in LLineas do
        if (LContador < 5) and TRegEx.IsMatch(LLinea, '^[A-Za-z0-9_][A-Za-z0-9_.-]*:') then
        begin
          LTarget := TRegEx.Match(LLinea, '^[A-Za-z0-9_][A-Za-z0-9_.-]*').Value;
          Anadir(LLista, 'otro', TrF('Objetivo make %s', [LTarget]), 'make ' + LTarget);
          Inc(LContador);
        end;
    end;

    // Docker: compose o Dockerfile
    if Existe(ARuta, 'docker-compose.yml') or Existe(ARuta, 'docker-compose.yaml') or Existe(ARuta, 'compose.yaml') then
    begin
      Anadir(LLista, 'ejecutar', Tr('Levantar contenedores'), 'docker compose up -d');
      Anadir(LLista, 'otro', Tr('Parar contenedores'), 'docker compose down');
    end
    else if Existe(ARuta, 'Dockerfile') then
      Anadir(LLista, 'build', Tr('Imagen Docker'), 'docker build -t ' + NombreImagen(ARuta) + ' .');

    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TFichaProyectos.Requisitos(const ARuta: string): TArray<string>;
var
  LLista: TList<string>;
  LTexto, LVariables, LDproj, LNombre, LEnv, LLinea: string;
  LJson, LMotores: TJSONObject;
  LNode: TJSONValue;
  LMatch: TMatch;
  LLineas: TArray<string>;
begin
  LLista := TList<string>.Create;
  try
    if not TDirectory.Exists(ARuta) then
      Exit(nil);

    LTexto := Texto(TPath.Combine(ARuta, 'README.md'));

    // Node: engines.node o la versión que menciona el README
    if Existe(ARuta, 'package.json') then
    begin
      LJson := CargarJson(TPath.Combine(ARuta, 'package.json'));
      try
        LNode := nil;
        if LJson <> nil then
          if LJson.GetValue('engines') is TJSONObject then
          begin
            LMotores := TJSONObject(LJson.GetValue('engines'));
            LNode := LMotores.GetValue('node');
          end;
        if LNode <> nil then
          LLista.Add('Node.js ' + LNode.Value)
        else
        begin
          LMatch := TRegEx.Match(LTexto, 'Node(?:\.js)?[^\n]{0,20}?(\d+)');
          if LMatch.Success then
            LLista.Add(TrF('Node.js %s o superior', [LMatch.Groups[1].Value]));
        end;
      finally
        LJson.Free;
      end;
    end;

    // Delphi: versión del .dproj o del README
    LDproj := PrimerArchivo(ARuta, '.dproj');
    if LDproj <> '' then
    begin
      LMatch := TRegEx.Match(Texto(LDproj), 'Delphi\.Personality\.(\d+)');
      if LMatch.Success then
        LLista.Add('Delphi ' + LMatch.Groups[1].Value)
      else
        LLista.Add(Tr('Delphi (versión del .dproj)'));
    end
    else
    begin
      LMatch := TRegEx.Match(LTexto, 'Delphi (\d+)');
      if LMatch.Success then
        LLista.Add('Delphi ' + LMatch.Groups[1].Value);
    end;

    // Python: requires-python de pyproject.toml o la versión del README
    if Existe(ARuta, 'pyproject.toml') then
    begin
      LMatch := TRegEx.Match(Texto(TPath.Combine(ARuta, 'pyproject.toml')), 'requires-python\s*=\s*"([^"]+)"');
      if LMatch.Success then
        LLista.Add('Python ' + LMatch.Groups[1].Value);
    end
    else
    begin
      LMatch := TRegEx.Match(LTexto, 'Python[^\n]{0,20}?(\d+\.\d+)');
      if LMatch.Success then
        LLista.Add(TrF('Python %s o superior', [LMatch.Groups[1].Value]));
    end;

    // Docker
    if Existe(ARuta, 'Dockerfile') or Existe(ARuta, 'docker-compose.yml') or Existe(ARuta, 'compose.yaml') then
      LLista.Add('Docker');

    // Variables de entorno declaradas en la plantilla de .env
    LVariables := '';
    for LEnv in ['.env.example', '.env.sample', '.env.template'] do
      if Existe(ARuta, LEnv) then
      begin
        LLineas := TFile.ReadAllLines(TPath.Combine(ARuta, LEnv), TEncoding.UTF8);
        for LLinea in LLineas do
          if TRegEx.IsMatch(LLinea, '^[A-Z][A-Z0-9_]+=') then
          begin
            LNombre := TRegEx.Match(LLinea, '^[A-Z][A-Z0-9_]+').Value;
            if LVariables <> '' then
              LVariables := LVariables + ', ';
            LVariables := LVariables + LNombre;
          end;
        Break;
      end;
    if LVariables <> '' then
      LLista.Add(TrF('Variables de entorno: %s', [LVariables]));

    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TFichaProyectos.Licencia(const ARuta: string): string;
var
  LArchivo, LTexto: string;
begin
  Result := Tr('Sin licencia detectada');
  for LArchivo in ['LICENSE', 'LICENSE.txt', 'LICENSE.md', 'COPYING'] do
    if Existe(ARuta, LArchivo) then
    begin
      LTexto := UpperCase(Texto(TPath.Combine(ARuta, LArchivo)));
      if Pos('MIT LICENSE', LTexto) > 0 then
        Exit('MIT')
      else if Pos('APACHE LICENSE', LTexto) > 0 then
        Exit('Apache 2.0')
      else if Pos('GNU GENERAL PUBLIC LICENSE', LTexto) > 0 then
        Exit('GPL')
      else if Pos('MOZILLA PUBLIC LICENSE', LTexto) > 0 then
        Exit('MPL 2.0')
      else if Pos('BSD', LTexto) > 0 then
        Exit('BSD')
      else
        Exit(TrF('Licencia en %s', [LArchivo]));
    end;
  if Existe(ARuta, 'README.md') and (Pos('LICEN', UpperCase(Texto(TPath.Combine(ARuta, 'README.md')))) > 0) then
    Result := Tr('Ver README');
end;

/// <summary>Tamaño de todos los archivos de la carpeta, en bytes.</summary>
function TamanoCarpeta(const ARuta: string): Int64;
var
  LArchivo: string;
begin
  Result := 0;
  for LArchivo in TDirectory.GetFiles(ARuta, '*', TSearchOption.soAllDirectories) do
    Result := Result + TFile.GetSize(LArchivo);
end;

/// <summary>Último commit del repositorio, leído de .git\logs\HEAD. 0 si no se puede leer.</summary>
function FechaUltimoCommit(const ARuta: string): TDateTime;
var
  LLineas: TArray<string>;
  LTokens: TArray<string>;
  LTiempo: string;
begin
  Result := 0;
  LLineas := TFile.ReadAllLines(TPath.Combine(ARuta, '.git\logs\HEAD'), TEncoding.UTF8);
  if Length(LLineas) = 0 then
    Exit;
  // Formato: «antigua nueva nombre <correo> 1700000000 +0100<TAB>mensaje»: la marca de tiempo va antes del huso.
  LTiempo := LLineas[High(LLineas)].Split([#9])[0];
  LTokens := LTiempo.Split([' ']);
  if Length(LTokens) >= 2 then
    Result := UnixToDateTime(StrToInt64Def(LTokens[High(LTokens) - 1], 0), False);
end;

class function TFichaProyectos.EsAviso(const ALinea: string): Boolean;
begin
  Result := ALinea.StartsWith('AVISO:') or ALinea.StartsWith(Tr('AVISO') + ':');
end;

class function TFichaProyectos.Salud(const ARuta: string): TArray<string>;
var
  LLista: TList<string>;
  LCarpeta: string;
  LBytes: Int64;
  LFecha: TDateTime;
begin
  LLista := TList<string>.Create;
  try
    if not TDirectory.Exists(ARuta) then
    begin
      LLista.Add(Tr('AVISO: la carpeta no existe en disco.'));
      Exit(LLista.ToArray);
    end;

    // Cada comprobación va en su propio try: si una falla, las demás siguen.
    try
      for LCarpeta in CarpetasRegenerables do
        if TDirectory.Exists(TPath.Combine(ARuta, LCarpeta)) then
        begin
          LBytes := TamanoCarpeta(TPath.Combine(ARuta, LCarpeta));
          LLista.Add(TrF('Info: %s ocupa %s (se puede regenerar y borrar)', [LCarpeta, TFormato.Tamano(LBytes)]));
        end;
    except
      on E: Exception do
        LLista.Add(TrF('AVISO: no se pudo medir el tamaño de las carpetas regenerables (%s)', [E.Message]));
    end;

    try
      if Existe(ARuta, '.env') then
        LLista.Add(Tr('AVISO: hay un fichero .env; comprueba que no contenga claves ni esté versionado.'));
    except
      on E: Exception do
        LLista.Add(TrF('AVISO: no se pudo comprobar el .env (%s)', [E.Message]));
    end;

    // Actividad: último commit si hay git; si no, la fecha de la carpeta.
    try
      if TFile.Exists(TPath.Combine(ARuta, '.git\logs\HEAD')) then
      begin
        LFecha := FechaUltimoCommit(ARuta);
        if LFecha > 0 then
          LLista.Add(TrF('Info: último commit el %s', [FormatDateTime('yyyy-mm-dd', LFecha)]));
      end
      else
      begin
        LFecha := TDirectory.GetLastWriteTime(ARuta);
        LLista.Add(TrF('Info: sin git. Última modificación de la carpeta: %s', [FormatDateTime('yyyy-mm-dd', LFecha)]));
      end;
      if (LFecha > 0) and (Trunc(Now - LFecha) > DiasSinActividad) then
        LLista.Add(TrF('AVISO: sin actividad desde hace %d días.', [Trunc(Now - LFecha)]));
    except
      on E: Exception do
        LLista.Add(TrF('AVISO: no se pudo leer la actividad del repositorio (%s)', [E.Message]));
    end;

    try
      if TDirectory.Exists(TPath.Combine(ARuta, '.git')) and (not Existe(ARuta, '.gitignore')) then
        LLista.Add(Tr('AVISO: el repositorio no tiene .gitignore.'));
    except
      on E: Exception do
        LLista.Add(TrF('AVISO: no se pudo revisar .gitignore (%s)', [E.Message]));
    end;

    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TFichaProyectos.Leer(const ARuta: string): TFichaProyecto;
begin
  Result := Default(TFichaProyecto);
  Result.Deteccion := TDetectorProyectos.Detectar(ARuta);
  if not Result.Deteccion.Existe then
    Exit;
  Result.Comandos := Comandos(ARuta);
  Result.Requisitos := Requisitos(ARuta);
  Result.Licencia := Licencia(ARuta);
  Result.Salud := Salud(ARuta);
end;

end.
