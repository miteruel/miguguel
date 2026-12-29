// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.ScriptsProyecto;

// La lista cerrada de scripts de tools\ que la herramienta MCP ejecutar_script puede lanzar: los que montan el libro, el
// inventario de herramientas, la documentación MCP, la prueba de GuGu-LLM, la comprobación de usos y los experimentos
// de modelos de decisión. Cada uno tiene su nombre, su ruta, su
// intérprete, lo que escribe y su tiempo máximo. Lo único que el cliente elige es el nombre y, a lo sumo, una opción de
// las que la entrada admite: nunca una ruta ni texto libre en la línea de comandos. Funciones puras: no ejecutan nada.

interface

type
  TScriptProyecto = record
    /// <summary>Nombre con el que se pide (generar_libro...).</summary>
    Nombre: string;
    /// <summary>Ruta relativa a la raíz del trabajo.</summary>
    Ruta: string;
    /// <summary>«powershell» o «python».</summary>
    Interprete: string;
    Descripcion: string;
    /// <summary>Qué archivos o carpetas del proyecto escribe. Vacío si no escribe nada en él.</summary>
    Escribe: string;
    /// <summary>Valores que admite como única opción, separados por «;». Vacío si no admite opción.</summary>
    Opciones: string;
    OpcionPorDefecto: string;
    /// <summary>Se mata pasado este tiempo.</summary>
    MinutosMax: Integer;
  end;

  TScriptsProyecto = class sealed
  public
    class function Todos: TArray<TScriptProyecto>; static;
    class function Buscar(const ANombre: string; out AScript: TScriptProyecto): Boolean; static;
    /// <summary>
    /// Valida la opción pedida (vacía: la de por defecto) y devuelve el argumento que va tras la ruta del script.
    /// False con el motivo si la opción no es una de las admitidas.
    /// </summary>
    class function Argumento(const AScript: TScriptProyecto; const AOpcion: string; out AArgumento, AMotivo: string): Boolean;
      static;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Nucleo.Idioma;

function Script(const ANombre, ARuta, AInterprete, ADescripcion, AEscribe, AOpciones, APorDefecto: string;
  AMinutos: Integer): TScriptProyecto;
begin
  Result.Nombre := ANombre;
  Result.Ruta := ARuta;
  Result.Interprete := AInterprete;
  Result.Descripcion := ADescripcion;
  Result.Escribe := AEscribe;
  Result.Opciones := AOpciones;
  Result.OpcionPorDefecto := APorDefecto;
  Result.MinutosMax := AMinutos;
end;

class function TScriptsProyecto.Todos: TArray<TScriptProyecto>;
begin
  Result := TArray<TScriptProyecto>.Create(
    Script('generar_libro', 'tools\generar-libro.py', 'python',
      Tr('Monta el libro de MiGuguel en PDF (y su HTML) desde los Markdown de docs\libro. Opción: el formato, a4 o ' +
          'a5.'),
      Tr('docs\libro\salida\MiGuguel-libro-<formato>.pdf y .html'), 'a4;a5', 'a4', 15),
    Script('generar_imagenes_libro', 'tools\generar-imagenes-libro.py', 'python',
      Tr('Redibuja las ilustraciones del libro (un SVG por capítulo).'), 'docs\libro\imagenes\cap*.svg', '', '', 5),
    Script('inventario_libro', 'tools\inventario-libro.py', 'python',
      Tr('Regenera el inventario de herramientas del libro: capítulo, problema y caso real de cada una.'),
      'docs\libro\apoyo\inventario.md', '', '', 5),
    Script('generar_material_libro', 'tools\generar-material-libro.ps1', 'powershell',
      Tr('Regenera el material de apoyo del libro: compila un MiGuguel aparte, lo levanta con una demostración en el ' +
          'puerto 8099 y guarda la salida real de las herramientas y las capturas. No toca el MiGuguel en marcha.'),
      Tr('docs\libro\generado\ y una carpeta temporal'), '', '', 40),
    Script('generar_docs_mcp', 'tools\generar-herramientas-mcp.ps1', 'powershell',
      Tr('Regenera docs\HERRAMIENTAS_MCP.md desde el código.'), 'docs\HERRAMIENTAS_MCP.md', '', '', 5),
    Script('prueba_gugullm', 'tools\prueba-gugullm.ps1', 'powershell',
      Tr('Prueba de extremo a extremo de GuGu-LLM con dos MiGuguel aislados emparejados de verdad (compila aparte; ' +
          'no toca el MiGuguel en marcha).'), Tr('solo una carpeta temporal'), '', '', 25),
    Script('comprobar_usos', 'tools\comprobar-uses-compilador.ps1', 'powershell',
      Tr('Comprueba con el compilador qué unidades de src no necesita cada cláusula uses (tarda unas dos horas). Lo ' +
          'que no compila sin una unidad es necesario; lo que sí compila, sobra. Se ve en /usos-compilador.'),
      Tr('dcu\usos-compilador\ (informe.txt y una copia temporal por cada unidad)'), '', '', 180),
    Script('experimento_tipologia', 'tools\experimento-tipologia.ps1', 'powershell',
      Tr('Mide los modelos de decisión clasificando por tipo las muestras etiquetadas a mano ' +
          '(evaluacion\decision\referencia-hallazgos.json): tipo, gravedad y estilo, por modelo. No toca la base.'),
      Tr('evaluacion\decision\resultados\ (un JSON por ejecución)'), '', '', 30),
    Script('experimento_decision', 'tools\experimento-decision.ps1', 'powershell',
      Tr('Mide si un modelo de decisión descarta los falsos positivos sin perder los errores reales (muestras de ' +
          'evaluacion\muestras). No toca la base.'),
      Tr('evaluacion\decision\resultados\ (un JSON por ejecución)'), '', '', 30),
    Script('experimento_pureza', 'tools\experimento-pureza.ps1', 'powershell',
      Tr('Mide si un modelo de decisión distingue una función pura de una que no lo es ' +
          '(evaluacion\decision\referencia-pureza.json). No toca la base.'),
      Tr('evaluacion\decision\resultados\ (un JSON por ejecución)'), '', '', 30));
end;

class function TScriptsProyecto.Buscar(const ANombre: string; out AScript: TScriptProyecto): Boolean;
var
  LScript: TScriptProyecto;
begin
  for LScript in Todos do
    if SameText(LScript.Nombre, Trim(ANombre)) then
    begin
      AScript := LScript;
      Exit(True);
    end;
  AScript := Default(TScriptProyecto);
  Result := False;
end;

class function TScriptsProyecto.Argumento(const AScript: TScriptProyecto; const AOpcion: string; out AArgumento,
  AMotivo: string): Boolean;
var
  LOpcion, LAdmitida: string;
begin
  Result := False;
  AArgumento := '';
  AMotivo := '';
  LOpcion := LowerCase(Trim(AOpcion));
  if AScript.Opciones = '' then
  begin
    if LOpcion <> '' then
    begin
      AMotivo := TrF('«%s» no admite opciones.', [AScript.Nombre]);
      Exit;
    end;
    Exit(True);
  end;
  if LOpcion = '' then
    LOpcion := AScript.OpcionPorDefecto;
  for LAdmitida in AScript.Opciones.Split([';']) do
    if LAdmitida = LOpcion then
    begin
      AArgumento := LAdmitida;
      Exit(True);
    end;
  AMotivo := TrF('Opción «%s» no admitida para «%s»: usa %s.', [AOpcion, AScript.Nombre,
    AScript.Opciones.Replace(';', ' ' + Tr('o') + ' ')]);
end;

end.
