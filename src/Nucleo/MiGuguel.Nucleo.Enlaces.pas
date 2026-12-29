// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Enlaces;

// Enlaces organizados por temas (herramientas y plataformas, Delphi, IA). Son datos fijos del proyecto: se revisan aquí, no
// se buscan en la red. Funciones puras: no abren nada.
// Las secciones, las descripciones y los títulos que no son un nombre propio se siembran en español en
// datos\enlaces.db (MiGuguel.Datos.Enlaces busca la sección por su título), así que van con TrClave y se traducen al
// mostrarlos. El título de un tema no se guarda: va con Tr.

interface

type
  /// <summary>Un enlace: su nombre, su dirección (https) y para qué sirve.</summary>
  TEnlace = record
    Titulo: string;
    Url: string;
    Descripcion: string;
  end;

  /// <summary>Un bloque de enlaces de un tema, con su subtítulo.</summary>
  TSeccionEnlaces = record
    Titulo: string;
    /// <summary>Sale antes que las demás, que van por orden alfabético.</summary>
    Destacada: Boolean;
    Enlaces: TArray<TEnlace>;
  end;

  TEnlaces = class sealed
  public
    /// <summary>Identificadores de los temas, en el orden de la página: herramientas, delphi, ia.</summary>
    class function Temas: TArray<string>; static;
    /// <summary>
    /// Enlaces que se sembraron en otras versiones y ya no llevan a lo que dicen. Se quitan de una base que los tenga tal
    /// como se sembraron; si la persona los cambió, se quedan.
    /// </summary>
    class function Retirados: TArray<TEnlace>; static;
    /// <summary>Título de un tema, o vacío si no existe.</summary>
    class function TituloTema(const ATema: string): string; static;
    /// <summary>Secciones de un tema. Vacío si el tema no existe.</summary>
    class function Secciones(const ATema: string): TArray<TSeccionEnlaces>; static;
    /// <summary>True si el identificador es uno de los temas.</summary>
    class function EsTema(const ATema: string): Boolean; static;
    /// <summary>
    /// True si la dirección es http o https y no apunta a esta máquina ni a la red interna: sin credenciales, sin localhost,
    /// sin IP privadas literales. No resuelve nombres: un nombre que apunte a una IP privada no se detecta aquí.
    /// </summary>
    class function UrlPermitida(const AUrl: string): Boolean; static;
  end;

/// <summary>True si el texto es una IPv4 literal de una red privada, de bucle local o de enlace local.</summary>
function EsIpPrivada(const AHost: string): Boolean;

implementation

uses
  System.SysUtils,
  MiGuguel.Nucleo.Idioma;

/// <summary>True si el texto es una IPv4 literal de una red privada, de bucle local o de enlace local.</summary>
function EsIpPrivada(const AHost: string): Boolean;
var
  LPartes: TArray<string>;
  LNumeros: array[0..3] of Integer;
  I, LValor: Integer;
begin
  Result := False;
  LPartes := AHost.Split(['.']);
  if Length(LPartes) <> 4 then
    Exit;
  for I := 0 to 3 do
  begin
    if not TryStrToInt(LPartes[I], LValor) or (LValor < 0) or (LValor > 255) then
      Exit(False);
    LNumeros[I] := LValor;
  end;
  Result := (LNumeros[0] = 0) or (LNumeros[0] = 10) or (LNumeros[0] = 127) or
    ((LNumeros[0] = 169) and (LNumeros[1] = 254)) or
    ((LNumeros[0] = 172) and (LNumeros[1] >= 16) and (LNumeros[1] <= 31)) or
    ((LNumeros[0] = 192) and (LNumeros[1] = 168));
end;


function Enlace(const ATitulo, AUrl, ADescripcion: string): TEnlace;
begin
  Result.Titulo := ATitulo;
  Result.Url := AUrl;
  Result.Descripcion := ADescripcion;
end;

function Seccion(const ATitulo: string; const AEnlaces: array of TEnlace; ADestacada: Boolean = False): TSeccionEnlaces;
var
  I: Integer;
begin
  Result.Titulo := ATitulo;
  Result.Destacada := ADestacada;
  SetLength(Result.Enlaces, Length(AEnlaces));
  for I := 0 to Integer(High(AEnlaces)) do
    Result.Enlaces[I] := AEnlaces[I];
end;

class function TEnlaces.Retirados: TArray<TEnlace>;
begin
  // Los foros se cerraron: la dirección lleva al blog.
  Result := [Enlace('Comunidad Embarcadero', 'https://community.embarcadero.com/', 'Foros oficiales de Delphi.')];
end;

class function TEnlaces.Temas: TArray<string>;
begin
  Result := TArray<string>.Create('herramientas', 'delphi', 'ia');
end;

class function TEnlaces.EsTema(const ATema: string): Boolean;
var
  LTema: string;
begin
  Result := False;
  for LTema in Temas do
    if SameText(LTema, ATema) then
      Exit(True);
end;

class function TEnlaces.UrlPermitida(const AUrl: string): Boolean;
var
  LUrl, LHost, LMinusculas: string;
  LInicio, I: Integer;
begin
  Result := False;
  LUrl := Trim(AUrl);
  if (LUrl = '') or (Length(LUrl) > 2000) then
    Exit;
  for I := 1 to Length(LUrl) do
    if Ord(LUrl[I]) <= 32 then
      Exit;
  LMinusculas := LowerCase(LUrl);
  if LMinusculas.StartsWith('https://') then
    LInicio := 8
  else if LMinusculas.StartsWith('http://') then
    LInicio := 7
  else
    Exit;
  // La parte de máquina: hasta la primera barra, interrogación o almohadilla.
  LHost := Copy(LUrl, LInicio + 1, MaxInt);
  for I := 1 to Length(LHost) do
    if CharInSet(LHost[I], ['/', '?', '#']) then
    begin
      LHost := Copy(LHost, 1, I - 1);
      Break;
    end;
  if (LHost = '') or LHost.Contains('@') or LHost.StartsWith('[') then
    Exit;
  if Pos(':', LHost) > 0 then
    LHost := Copy(LHost, 1, Pos(':', LHost) - 1);
  LHost := LowerCase(LHost);
  if (LHost = '') or (LHost = 'localhost') or LHost.EndsWith('.local') or LHost.EndsWith('.localhost') then
    Exit;
  if EsIpPrivada(LHost) then
    Exit;
  Result := True;
end;

class function TEnlaces.TituloTema(const ATema: string): string;
begin
  if SameText(ATema, 'herramientas') then
    Result := Tr('Herramientas y plataformas')
  else if SameText(ATema, 'delphi') then
    Result := Tr('Delphi: librerías y enlaces')
  else if SameText(ATema, 'ia') then
    Result := Tr('Herramientas y enlaces de IA')
  else
    Result := '';
end;

class function TEnlaces.Secciones(const ATema: string): TArray<TSeccionEnlaces>;
begin
  Result := nil;
  if SameText(ATema, 'herramientas') then
    Result := TArray<TSeccionEnlaces>.Create(
      Seccion(TrClave('Contenedores y despliegue'), [
        Enlace('Docker', 'https://www.docker.com/',
          TrClave('Empaquetar y ejecutar aplicaciones en contenedores aislados.')),
        Enlace(TrClave('Documentación de Docker'), 'https://docs.docker.com/',
          TrClave('Docker, Compose y Dockerfile, en la documentación oficial.')),
        Enlace('Docker Hub', 'https://hub.docker.com/', TrClave('Repositorio público de imágenes de contenedor.')),
        Enlace('Docker Compose', 'https://docs.docker.com/compose/',
          TrClave('Varios contenedores definidos en un solo archivo YAML.')),
        Enlace('Podman', 'https://podman.io/',
          TrClave('Contenedores sin demonio, compatibles con las imágenes de Docker.')),
        Enlace('Kubernetes', 'https://kubernetes.io/', TrClave('Orquestación de contenedores a escala.')),
        Enlace('Helm', 'https://helm.sh/', TrClave('Gestor de paquetes para Kubernetes.')),
        Enlace('Portainer', 'https://www.portainer.io/', TrClave('Interfaz web para gestionar contenedores y pilas.'))
      ]),
      Seccion(TrClave('Lenguajes y entornos'), [
        Enlace('Node.js', 'https://nodejs.org/', TrClave('Entorno de ejecución de JavaScript fuera del navegador.')),
        Enlace('npm', 'https://www.npmjs.com/', TrClave('Registro de paquetes de JavaScript.')),
        Enlace('TypeScript', 'https://www.typescriptlang.org/', TrClave('JavaScript con tipos.')),
        Enlace('Python', 'https://www.python.org/', TrClave('Lenguaje y descargas oficiales.')),
        Enlace(TrClave('Documentación de Python'), 'https://docs.python.org/3/',
          TrClave('Referencia de la biblioteca estándar y del lenguaje.')),
        Enlace('PyPI', 'https://pypi.org/', TrClave('Registro de paquetes de Python, con pip.')),
        Enlace('Go', 'https://go.dev/',
          TrClave('Lenguaje de Google para servicios y herramientas de línea de comandos.')),
        Enlace('Rust', 'https://www.rust-lang.org/', TrClave('Lenguaje de sistemas con gestión de memoria segura.')),
        Enlace('.NET', 'https://dotnet.microsoft.com/', TrClave('Plataforma de Microsoft para C# y otros lenguajes.')),
        Enlace('OpenJDK', 'https://openjdk.org/', TrClave('Implementación abierta de Java.')),
        Enlace('PowerShell', 'https://learn.microsoft.com/powershell/',
          TrClave('Scripts y automatización en Windows.')),
        Enlace('MDN Web Docs', 'https://developer.mozilla.org/', TrClave('Referencia de HTML, CSS y JavaScript.'))
      ]),
      Seccion(TrClave('Integración continua'), [
        Enlace('Jenkins', 'https://www.jenkins.io/', TrClave('Servidor de automatización de compilaciones y pruebas.')),
        Enlace('GitHub Actions', 'https://docs.github.com/actions',
          TrClave('Automatización de compilaciones y pruebas integrada en GitHub.')),
        Enlace('GitLab CI/CD', 'https://docs.gitlab.com/ee/ci/',
          TrClave('Pipelines de compilación y despliegue en GitLab.')),
        Enlace('CircleCI', 'https://circleci.com/', TrClave('Integración continua en la nube.')),
        Enlace('Azure DevOps', 'https://azure.microsoft.com/products/devops',
          TrClave('Planes, repositorios y pipelines de Microsoft.'))
      ]),
      Seccion(TrClave('Control de versiones'), [
        Enlace('Git', 'https://git-scm.com/', TrClave('Control de versiones distribuido.')),
        Enlace(TrClave('Pro Git (libro)'), 'https://git-scm.com/book/en/v2', TrClave('Libro gratuito sobre Git.')),
        Enlace('GitHub', 'https://github.com/',
          TrClave('Repositorios remotos, revisión de código y propuestas de cambio.')),
        Enlace('GitLab', 'https://gitlab.com/', TrClave('Repositorios y CI/CD en una misma plataforma.')),
        Enlace('Bitbucket', 'https://bitbucket.org/', TrClave('Repositorios de Git y Mercurial, de Atlassian.')),
        Enlace('GitHub CLI', 'https://cli.github.com/', TrClave('GitHub desde la línea de comandos.'))
      ]),
      Seccion(TrClave('Bases de datos y búsqueda'), [
        Enlace('SQLite', 'https://www.sqlite.org/', TrClave('La base de datos que usa MiGuguel.')),
        Enlace(TrClave('FTS5 en SQLite'), 'https://www.sqlite.org/fts5.html',
          TrClave('Búsqueda de texto completo, la que usa el índice.')),
        Enlace('PostgreSQL', 'https://www.postgresql.org/', TrClave('Base de datos relacional de código abierto.')),
        Enlace('MySQL', 'https://www.mysql.com/', TrClave('Base de datos relacional muy extendida.')),
        Enlace('Redis', 'https://redis.io/', TrClave('Almacén en memoria para caché y colas.')),
        Enlace('DB Browser for SQLite', 'https://sqlitebrowser.org/',
          TrClave('Explorar y editar archivos SQLite con una interfaz gráfica.')),
        Enlace('DBeaver', 'https://dbeaver.io/', TrClave('Cliente universal para bases de datos.'))
      ]),
      Seccion(TrClave('APIs, métricas y pruebas de servicios'), [
        Enlace('OpenAPI (Swagger)', 'https://swagger.io/',
          TrClave('Especificación y herramientas para documentar APIs REST.')),
        Enlace('Postman', 'https://www.postman.com/', TrClave('Probar y documentar peticiones HTTP.')),
        Enlace('Prometheus', 'https://prometheus.io/', TrClave('Métricas y alertas de servicios.')),
        Enlace('Grafana', 'https://grafana.com/', TrClave('Paneles y gráficos sobre métricas y registros.'))
      ]),
      Seccion(TrClave('Seguridad'), [
        Enlace('OWASP', 'https://owasp.org/', TrClave('Guías y listas de riesgos de seguridad en aplicaciones web.')),
        Enlace('Let''s Encrypt', 'https://letsencrypt.org/', TrClave('Certificados TLS gratuitos.'))
      ]),
      Seccion(TrClave('Instalación, editores y utilidades'), [
        Enlace('Inno Setup', 'https://jrsoftware.org/isinfo.php', TrClave('Creador de instaladores para Windows.')),
        Enlace('Visual Studio Code', 'https://code.visualstudio.com/',
          TrClave('Editor de código con terminal integrada.')),
        Enlace('Windows Terminal', 'https://learn.microsoft.com/windows/terminal/',
          TrClave('Terminal moderna para Windows, con pestañas.')),
        Enlace('WSL', 'https://learn.microsoft.com/windows/wsl/', TrClave('Linux dentro de Windows.')),
        Enlace('Winget', 'https://learn.microsoft.com/windows/package-manager/',
          TrClave('Gestor de paquetes de Windows.')),
        Enlace('Chocolatey', 'https://chocolatey.org/', TrClave('Gestor de paquetes para Windows.')),
        Enlace('Sysinternals', 'https://learn.microsoft.com/sysinternals/',
          TrClave('Herramientas para diagnosticar Windows: procesos, archivos y red.')),
        Enlace('7-Zip', 'https://www.7-zip.org/', TrClave('Compresión de archivos, gratuita.')),
        Enlace('Notepad++', 'https://notepad-plus-plus.org/', TrClave('Editor ligero para Windows.'))
      ]))
  else if SameText(ATema, 'delphi') then
    Result := TArray<TSeccionEnlaces>.Create(
      Seccion(TrClave('Lo que usa MiGuguel'), [
        Enlace(TrClave('WebBroker en DocWiki'), 'https://docwiki.embarcadero.com/RADStudio/en/Using_Web_Broker',
          TrClave('El servidor web de Delphi sobre el que funciona el panel.')),
        Enlace(TrClave('WebStencils en DocWiki'), 'https://docwiki.embarcadero.com/RADStudio/en/WebStencils',
          TrClave('Las plantillas HTML de Delphi que usa el panel.')),
        Enlace(TrClave('Ejemplos de WebStencils'), 'https://github.com/Embarcadero/WebStencilsDemos',
          TrClave('Proyectos oficiales con WebBroker, WebStencils y htmx.')),
        Enlace(TrClave('SQLite con FireDAC en DocWiki'), 'https://docwiki.embarcadero.com/RADStudio/en/Using_SQLite_with_FireDAC',
          TrClave('Cómo se conecta FireDAC a SQLite y sus parámetros.')),
        Enlace('MakerAI', 'https://github.com/gustavoeenriquez/MakerAi',
          TrClave('Modelos de IA y MCP desde Delphi: el proveedor de chat opcional de MiGuguel.')),
        Enlace('htmx', 'https://htmx.org/',
          TrClave('Actualizar partes de una página sin escribir JavaScript.')),
        Enlace('Blockly', 'https://docs.blockly.com/',
          TrClave('El editor de bloques de las recetas y de Mis reglas.'))
      ], True),
      Seccion(TrClave('Análisis de código Delphi'), [
        Enlace('pastree-mcp', 'https://github.com/oskliar83/pastree-mcp',
          TrClave('Referencias y renombrados exactos por MCP: plugin opcional de MiGuguel.')),
        Enlace('object-pascal-tree', 'https://github.com/oskliar83/object-pascal-tree',
          TrClave('El analizador sintáctico de Object Pascal en el que se apoya pastree-mcp.')),
        Enlace('Atlas IDE Expert', 'https://github.com/xKnockOut/Atlas-IDE-Expert',
          TrClave('Experto del IDE con servidor de análisis: plugin opcional de MiGuguel.')),
        Enlace('StaticCodeAnalyser', 'https://github.com/nrodear/StaticCodeAnalyser',
          TrClave('Análisis estático que exporta SARIF, que MiGuguel puede importar.')),
        Enlace('SonarDelphi', 'https://github.com/integrated-application-development/sonar-delphi',
          TrClave('Reglas de Delphi para SonarQube.')),
        Enlace('DelphiLint', 'https://github.com/integrated-application-development/delphilint',
          TrClave('Las reglas de SonarDelphi dentro del IDE.')),
        Enlace('pasfmt', 'https://github.com/integrated-application-development/pasfmt',
          TrClave('Formateador de código Delphi.')),
        Enlace('DelphiAST', 'https://github.com/RomanYankovsky/DelphiAST',
          TrClave('Árbol sintáctico de una unidad de Delphi.')),
        Enlace('tree-sitter-pascal', 'https://github.com/Isopod/tree-sitter-pascal',
          TrClave('Gramática de Pascal y Delphi para tree-sitter, la que usan muchos editores.')),
        Enlace(TrClave('Code Insight y DelphiLSP en DocWiki'), 'https://docwiki.embarcadero.com/RADStudio/en/Using_Code_Insight',
          TrClave('El servidor de lenguaje de Delphi, dentro del IDE y en otros editores.'))
      ]),
      Seccion(TrClave('Paquetes'), [
        Enlace('DPM', 'https://github.com/DelphiPackageManager/DPM',
          TrClave('Gestor de paquetes para Delphi.')),
        Enlace('Boss', 'https://github.com/HashLoad/boss',
          TrClave('Gestor de dependencias para Delphi y Lazarus.')),
        Enlace('GetIt', 'https://getitnow.embarcadero.com/',
          TrClave('El catálogo de componentes de Embarcadero.'))
      ]),
      Seccion(TrClave('Entorno y documentación'), [
        Enlace('Embarcadero DocWiki', 'https://docwiki.embarcadero.com/',
          TrClave('Documentación oficial de RAD Studio, FireDAC, WebBroker y el RTL.')),
        Enlace(TrClave('FireDAC en DocWiki'), 'https://docwiki.embarcadero.com/RADStudio/en/FireDAC',
          TrClave('Acceso a bases de datos con FireDAC.')),
        Enlace('RAD Studio', 'https://www.embarcadero.com/products/rad-studio',
          TrClave('El producto: Delphi y C++Builder.')),
        Enlace(TrClave('Blog de Embarcadero'), 'https://blogs.embarcadero.com/',
          TrClave('Novedades y artículos oficiales de Delphi.')),
        Enlace(TrClave('Embarcadero en GitHub'), 'https://github.com/Embarcadero',
          TrClave('Ejemplos y proyectos oficiales.'))
      ]),
      Seccion(TrClave('Comunidad'), [
        Enlace('Delphi-PRAXIS', 'https://www.delphipraxis.net/', TrClave('Foro con mucha experiencia de Delphi.')),
        Enlace(TrClave('Delphi-PRAXIS en inglés'), 'https://en.delphipraxis.net/',
          TrClave('El mismo foro, en inglés.')),
        Enlace('Learn Delphi', 'https://learndelphi.org/',
          TrClave('Cursos y tutoriales para empezar.')),
        Enlace(TrClave('Preguntas de Delphi en Stack Overflow'), 'https://stackoverflow.com/questions/tagged/delphi',
          TrClave('Preguntas y respuestas etiquetadas delphi.')),
        Enlace('r/delphi', 'https://www.reddit.com/r/delphi/', TrClave('Comunidad de Delphi en Reddit.')),
        Enlace(TrClave('Blog de Marco Cantù'), 'https://blog.marcocantu.com/',
          TrClave('Blog de un autor de referencia sobre Delphi.')),
        Enlace('Rosetta Code: Delphi', 'https://rosettacode.org/wiki/Category:Delphi',
          TrClave('Los mismos problemas resueltos en muchos lenguajes, en Delphi.')),
        Enlace(TrClave('Delphi en GitHub (temas)'), 'https://github.com/topics/delphi',
          TrClave('Proyectos de Delphi publicados en GitHub.'))
      ]),
      Seccion(TrClave('Pruebas'), [
        Enlace('DUnitX', 'https://github.com/VSoftTechnologies/DUnitX',
          TrClave('Framework de pruebas unitarias, el que usan los tests de MiGuguel.')),
        Enlace('Delphi Mocks', 'https://github.com/VSoftTechnologies/Delphi-Mocks',
          TrClave('Objetos simulados para las pruebas.')),
        Enlace('DelphiCodeCoverage', 'https://github.com/DelphiCodeCoverage/DelphiCodeCoverage',
          TrClave('Qué líneas ejecutan las pruebas.'))
      ]),
      Seccion(TrClave('Librerías'), [
        Enlace('Indy', 'https://github.com/IndySockets/Indy', TrClave('Componentes de red (HTTP, TCP, correo).')),
        Enlace('Spring4D', 'https://github.com/spring4d/spring4d',
          TrClave('Utilidades: contenedores, inyección de dependencias, tipos genéricos.')),
        Enlace('DelphiMVCFramework', 'https://github.com/danieleteti/delphimvcframework',
          TrClave('Framework para servicios web y APIs REST.')),
        Enlace('mORMot 2', 'https://github.com/synopse/mORMot2',
          TrClave('Framework de servicios, ORM y bases de datos de alto rendimiento.')),
        Enlace(TrClave('Sitio de mORMot (synopse)'), 'https://synopse.info/',
          TrClave('Sitio del autor de mORMot, con documentación y foro.')),
        Enlace('FastMM4', 'https://github.com/pleriche/FastMM4',
          TrClave('Gestor de memoria para Delphi, para detectar fugas.')),
        Enlace('FastMM5', 'https://github.com/pleriche/FastMM5',
          TrClave('El sucesor de FastMM4, mejor con muchos hilos. Mira su licencia.')),
        Enlace('Horse', 'https://github.com/HashLoad/horse',
          TrClave('Framework web pequeño para APIs REST.')),
        Enlace('Skia4Delphi', 'https://github.com/skia4delphi/skia4delphi',
          TrClave('Gráficos 2D con Skia para VCL y FMX.')),
        Enlace('JCL', 'https://github.com/project-jedi/jcl',
          TrClave('Biblioteca de utilidades del proyecto JEDI.')),
        Enlace('JVCL', 'https://github.com/project-jedi/jvcl',
          TrClave('Componentes visuales del proyecto JEDI.')),
        Enlace(TrClave('Proyecto JEDI'), 'https://github.com/project-jedi/jedi',
          TrClave('Traducciones de cabeceras de Windows y otras bibliotecas para Delphi.'))
      ]),
      Seccion(TrClave('Herramientas del IDE'), [
        Enlace('CnPack', 'https://www.cnpack.org/',
          TrClave('Expertos para el IDE: formateo, comprobaciones y utilidades.')),
        Enlace('GExperts', 'https://www.gexperts.org/',
          TrClave('Expertos para el IDE: navegación y edición de código.'))
      ]),
      Seccion(TrClave('Alternativas y listas'), [
        Enlace('Free Pascal', 'https://www.freepascal.org/',
          TrClave('Compilador de Pascal libre, compatible en parte con Delphi.')),
        Enlace('Lazarus', 'https://www.lazarus-ide.org/', TrClave('Entorno visual para Free Pascal.')),
        Enlace(TrClave('Wiki de Free Pascal'), 'https://wiki.freepascal.org/',
          TrClave('Documentación de Free Pascal y Lazarus.')),
        Enlace('Awesome Delphi', 'https://github.com/Fr0sT-Brutal/awesome-delphi',
          TrClave('Lista comentada de librerías y herramientas de Delphi.'))
      ]))
  else if SameText(ATema, 'ia') then
    Result := TArray<TSeccionEnlaces>.Create(
      Seccion(TrClave('Modelos en local'), [
        Enlace('Ollama', 'https://ollama.com/',
          TrClave('Ejecutar modelos de lenguaje y de embeddings en tu equipo; es el que usa MiGuguel.')),
        Enlace(TrClave('Biblioteca de Ollama'), 'https://ollama.com/library',
          TrClave('Modelos disponibles para descargar en Ollama.')),
        Enlace('LM Studio', 'https://lmstudio.ai/',
          TrClave('Aplicación de escritorio para ejecutar modelos en local.')),
        Enlace('llama.cpp', 'https://github.com/ggml-org/llama.cpp',
          TrClave('Inferencia de modelos en local, en C/C++.')),
        Enlace('Jan', 'https://jan.ai/', TrClave('Aplicación de escritorio de código abierto para modelos en local.')),
        Enlace('Open WebUI', 'https://openwebui.com/', TrClave('Interfaz web para modelos en local y en la nube.')),
        Enlace('vLLM', 'https://github.com/vllm-project/vllm', TrClave('Servidor de inferencia de alto rendimiento.'))
      ]),
      Seccion(TrClave('Modelos en la nube'), [
        Enlace('Anthropic', 'https://www.anthropic.com/', TrClave('Modelos Claude.')),
        Enlace(TrClave('Documentación de Anthropic'), 'https://docs.anthropic.com/',
          TrClave('API y guías de los modelos Claude.')),
        Enlace(TrClave('OpenAI, plataforma'), 'https://platform.openai.com/', TrClave('API de modelos de OpenAI.')),
        Enlace(TrClave('Guía de OpenAI (cookbook)'), 'https://cookbook.openai.com/',
          TrClave('Ejemplos prácticos con la API de OpenAI.')),
        Enlace('Google AI Studio', 'https://aistudio.google.com/',
          TrClave('Probar y obtener claves para los modelos Gemini.')),
        Enlace('Mistral', 'https://mistral.ai/', TrClave('Modelos abiertos y de pago de Mistral AI.')),
        Enlace('DeepSeek', 'https://www.deepseek.com/', TrClave('Modelos de lenguaje, con API.')),
        Enlace('Groq', 'https://groq.com/', TrClave('Inferencia muy rápida de modelos abiertos en la nube.')),
        Enlace('OpenRouter', 'https://openrouter.ai/',
          TrClave('Una sola API para muchos modelos de distintos proveedores.'))
      ]),
      Seccion(TrClave('Protocolos y estándares'), [
        Enlace('Model Context Protocol', 'https://modelcontextprotocol.io/',
          TrClave('Protocolo abierto para conectar modelos con herramientas y datos: el que habla el servidor MCP de MiGuguel.')),
        Enlace(TrClave('Servidores MCP de ejemplo'), 'https://github.com/modelcontextprotocol/servers',
          TrClave('Servidores MCP oficiales de ejemplo, para aprender o copiar.'))
      ]),
      Seccion(TrClave('Herramientas para programar con IA'), [
        Enlace('Cursor', 'https://cursor.com/', TrClave('Editor de código con asistente de IA.')),
        Enlace('GitHub Copilot', 'https://github.com/features/copilot', TrClave('Asistente de código de GitHub.')),
        Enlace('Continue', 'https://www.continue.dev/',
          TrClave('Asistente de código de código abierto, para tu editor y tus modelos.')),
        Enlace('LangChain', 'https://www.langchain.com/',
          TrClave('Biblioteca para construir aplicaciones con modelos y herramientas.')),
        Enlace('LlamaIndex', 'https://www.llamaindex.ai/',
          TrClave('Biblioteca para conectar modelos con tus documentos.'))
      ]),
      Seccion(TrClave('Aprender y comunidad'), [
        Enlace('Hugging Face', 'https://huggingface.co/', TrClave('Modelos, conjuntos de datos y demostraciones.')),
        Enlace(TrClave('Documentación de Transformers'), 'https://huggingface.co/docs/transformers',
          TrClave('Biblioteca para usar y entrenar modelos.')),
        Enlace(TrClave('Guía de prompts'), 'https://www.promptingguide.ai/',
          TrClave('Técnicas de prompting con ejemplos.')),
        Enlace('arXiv', 'https://arxiv.org/',
          TrClave('Artículos científicos, también los de inteligencia artificial.')),
        Enlace('Kaggle', 'https://www.kaggle.com/', TrClave('Concursos, datos y cuadernos de ciencia de datos.')),
        Enlace('Google Colab', 'https://colab.research.google.com/', TrClave('Cuadernos de Python en la nube.')),
        Enlace('PyTorch', 'https://pytorch.org/', TrClave('Biblioteca de aprendizaje profundo.')),
        Enlace('TensorFlow', 'https://www.tensorflow.org/', TrClave('Biblioteca de aprendizaje automático de Google.')),
        Enlace('Sentence Transformers', 'https://www.sbert.net/',
          TrClave('Embeddings de frases, como los que usa la búsqueda semántica.'))
      ]),
      Seccion(TrClave('Búsqueda vectorial, voz y audio'), [
        Enlace('sqlite-vec', 'https://github.com/asg017/sqlite-vec',
          TrClave('Vectores dentro de SQLite: el que usa la búsqueda semántica de MiGuguel.')),
        Enlace('Whisper', 'https://github.com/openai/whisper', TrClave('Reconocimiento de voz de código abierto.')),
        Enlace('faster-whisper', 'https://github.com/SYSTRAN/faster-whisper',
          TrClave('Whisper más rápido, con menos memoria.')),
        Enlace('Piper', 'https://github.com/rhasspy/piper', TrClave('Síntesis de voz local y ligera.'))
      ]));
end;

end.
