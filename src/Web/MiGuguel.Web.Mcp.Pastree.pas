// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Mcp.Pastree;

// Grupo opcional «pastree»: cuatro herramientas MCP que consultan un índice semántico de Delphi (pastree-mcp, un ejecutable aparte que
// MiGuguel no trae). Dan lo que la búsqueda por texto no puede: referencias y llamadores por identidad de símbolo, el plan exacto de un
// renombrado y el impacto de un cambio. Están apagadas hasta que la persona que usa MiGuguel pone en MiGuguel.ini PastreeActivo=1,
// PastreeExe y el trabajo en PastreeTrabajos; cada llamada pide además confirmar=1. Todo es de solo lectura: ni siquiera el plan de
// renombrado escribe nada (para aplicarlo está tools\pastree-aplicar-renombrado.ps1). El grupo se excluye al compilar con SIN_PASTREE.
// Además da a find_usages su motor alternativo (UsosConPastree): con motor=pastree y confirmar=1, si el plugin está encendido, su
// ejecutable existe y el trabajo está autorizado, find_usages responde con pastree; sin pedirlo, con el índice de MiGuguel.

interface

uses
  System.JSON;

procedure RegistrarHerramientasPastree(ALista: TJSONArray);
function DespacharPastree(const ANombre: string; AArgumentos: TJSONObject): TJSONObject;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Configuracion,
  MiGuguel.Nucleo.Entorno,
  MiGuguel.Nucleo.Modulos,
  MiGuguel.Nucleo.Pastree,
  MiGuguel.Web.Mcp.Comun;

const
  MaxJson = 200000;

/// <summary>
/// Lo que se añade a la descripción de cada herramienta mientras el plugin está apagado: así el agente lo ve en tools/list
/// sin gastar una llamada, y al encenderlo o apagarlo desde /estado la lista cambia de verdad (notifications/tools/list_changed
/// por SSE). Vacío si está encendido o si aún no hay configuración (las pruebas).
/// </summary>
function NotaApagado: string;
begin
  Result := '';
  if (TEntorno.Configuracion <> nil) and not TPastree.Activo(TEntorno.Configuracion.PastreeActivo) then
    Result := ' ' + Tr('AHORA ESTÁ APAGADO: no la llames hasta que la persona que usa MiGuguel lo encienda en /estado.');
end;

/// <summary>Donde se guardan los .groupproj generados: datos\pastree, junto a la base (también en una copia aislada).</summary>
function CarpetaGrupos(AConfig: TConfiguracion): string;
begin
  Result := TPastree.CarpetaGrupos(AConfig.RutaBaseDatos);
end;

/// <summary>
/// Comprueba todo lo necesario antes de lanzar pastree y deja en ATrabajo y AProyecto lo que se va a analizar. Devuelve nil si se puede
/// seguir, o el resultado que hay que responder: un error, o la vista previa si falta confirmar=1.
/// </summary>
function Preparar(AArgumentos: TJSONObject; out ATrabajo: TTrabajo; out AProyecto: string; out AConfig: TConfiguracion): TJSONObject;
var
  LDescripcion, LMotivo: string;
begin
  AProyecto := '';
  AConfig := TEntorno.Configuracion;
  if AConfig = nil then
    Exit(ResultadoTexto(Tr('MiGuguel todavía no ha cargado su configuración.'), True));
  if not TPastree.Activo(AConfig.PastreeActivo) then
    Exit(ResultadoTexto(Tr('El plugin pastree está apagado. La persona que usa MiGuguel lo activa en el ' +
        'selector de la tarjeta pastree de /estado, o en MiGuguel.ini con PastreeActivo=1, PastreeExe=<ruta de ' +
        'pastree-mcp.exe> y PastreeTrabajos=<trabajos> (reinicia después). pastree no viene con MiGuguel: se ' +
        'compila aparte desde su repositorio (ver docs\MANUAL_IA_AVANZADO.md).'), True));
  if (TPastree.Exe(AConfig.PastreeExe) = '') or not TFile.Exists(TPastree.Exe(AConfig.PastreeExe)) then
    Exit(ResultadoTexto(Tr('El ejecutable de pastree no existe: elígelo en la tarjeta pastree de /estado o pon ' +
        'PastreeExe en MiGuguel.ini.'), True));
  Result := TrabajoDeArgumento(AArgumentos, ATrabajo);
  if Result <> nil then
    Exit;
  if not TPastree.TrabajoAutorizado(AConfig.PastreeTrabajos, ATrabajo.Nombre) then
    Exit(ResultadoTexto(TrF('pastree no está autorizado para «%s». La persona que usa MiGuguel marca el trabajo ' +
        'en la tarjeta pastree de /estado, o pone su nombre en PastreeTrabajos de MiGuguel.ini.', [ATrabajo.Nombre]), True));
  // Sin proyecto pedido, el del trabajo (con las pruebas y los programas auxiliares si hay varios: un grupo generado); con
  // él, uno de los del trabajo, de la raíz o de sus subcarpetas. Nunca la ruta que manda el cliente.
  if not TPastree.ProyectoPedido(ATrabajo.RutaRaiz, ATrabajo.Exclusiones, CarpetaGrupos(AConfig), ATrabajo.Nombre,
    ArgumentoTexto(AArgumentos, 'proyecto'), AProyecto, LDescripcion, LMotivo) then
    Exit(ResultadoTexto(LMotivo, True));
  if ArgumentoTexto(AArgumentos, 'confirmar') <> '1' then
    Exit(ResultadoTexto(TrF('Vista previa, no se ha lanzado nada. Con confirmar=1 se ejecutaría pastree sobre %s ' +
        'de «%s». Solo lee: no escribe en el proyecto. La primera vez tarda de 1 a 30 s según el tamaño (se ' +
        'corta a los %d s); después pastree sigue abierto %d minutos y responde en décimas.', [LDescripcion,
      ATrabajo.Nombre, AConfig.PastreeTiempoMaxSeg, AConfig.PastreeVivoMin]), False));
  Result := nil;
end;

/// <summary>Lanza la herramienta de pastree con esos argumentos (los libera) y devuelve su respuesta como resultado MCP.</summary>
function Lanzar(AArgumentos: TJSONObject; const AHerramienta: string; AJson: TJSONObject; const APie: string): TJSONObject;
var
  LTrabajo: TTrabajo;
  LProyecto, LTexto: string;
  LConfig: TConfiguracion;
  LResultado: TResultadoPastree;
begin
  try
    Result := Preparar(AArgumentos, LTrabajo, LProyecto, LConfig);
    if Result <> nil then
      Exit;
    LResultado := TPastree.Llamar(TPastree.Exe(LConfig.PastreeExe), LProyecto, AHerramienta, AJson.ToJSON,
      LConfig.PastreeTiempoMaxSeg * 1000, LConfig.PastreeVivoMin);
    LTexto := LResultado.Texto;
    if LResultado.Correcto and (APie <> '') then
      LTexto := LTexto + sLineBreak + sLineBreak + APie;
    Result := ResultadoTexto(LTexto, not LResultado.Correcto);
  finally
    AJson.Free;
  end;
end;

procedure PonerTexto(AJson: TJSONObject; const AClave, AValor: string);
begin
  if Trim(AValor) <> '' then
    AJson.AddPair(AClave, Trim(AValor));
end;

procedure PonerEntero(AJson: TJSONObject; AArgumentos: TJSONObject; const AClave: string);
var
  LValor: Integer;
begin
  LValor := ArgumentoEnteroEntre(AArgumentos, AClave, -1, -1, 100000);
  if LValor >= 0 then
    AJson.AddPair(AClave, TJSONNumber.Create(LValor));
end;

function HerramientaReferencias(AArgumentos: TJSONObject): TJSONObject;
var
  LSimbolo: string;
  LJson: TJSONObject;
begin
  Result := Obligatorio(AArgumentos, 'symbol', LSimbolo);
  if Result <> nil then
    Exit;
  LJson := TJSONObject.Create;
  LJson.AddPair('symbol', LSimbolo);
  PonerTexto(LJson, 'kind', ArgumentoTexto(AArgumentos, 'kind'));
  PonerEntero(LJson, AArgumentos, 'limit');
  Result := Lanzar(AArgumentos, 'references', LJson, '');
end;

function HerramientaRenombrar(AArgumentos: TJSONObject): TJSONObject;
var
  LSimbolo, LNuevo: string;
  LJson: TJSONObject;
begin
  Result := Obligatorio(AArgumentos, 'symbol', LSimbolo);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'new_name', LNuevo);
  if Result <> nil then
    Exit;
  LJson := TJSONObject.Create;
  LJson.AddPair('symbol', LSimbolo);
  LJson.AddPair('new_name', LNuevo);
  PonerTexto(LJson, 'kind', ArgumentoTexto(AArgumentos, 'kind'));
  PonerEntero(LJson, AArgumentos, 'limit');
  Result := Lanzar(AArgumentos, 'rename_plan', LJson,
    Tr('No se ha escrito nada: es un plan. Para aplicarlo está tools\pastree-aplicar-renombrado.ps1, que ' +
        'comprueba todas las posiciones antes de escribir. Después, compila y pasa las pruebas: pastree no ' +
        'comprueba colisiones de nombres, no cambia comentarios y avisa de los archivos fuera del índice que ' +
        'usan el nombre.'));
end;

function HerramientaImpacto(AArgumentos: TJSONObject): TJSONObject;
var
  LJson: TJSONObject;
  LLista: TJSONArray;
  LNombre, LDiff, LSimbolos, LSimbolo: string;
begin
  LDiff := ArgumentoTexto(AArgumentos, 'diff');
  LSimbolos := Trim(ArgumentoTexto(AArgumentos, 'symbols'));
  LNombre := Trim(ArgumentoTexto(AArgumentos, 'symbol'));
  if (LDiff = '') and (LSimbolos = '') and (LNombre = '') then
    Exit(ResultadoTexto(Tr('Indica diff (la salida de git diff, tras editar), symbols (varios nombres separados ' +
        'por comas) o symbol (uno), antes de editar.'), True));
  if Length(LDiff) > MaxJson then
    Exit(ResultadoTexto(TrF('El diff es demasiado grande (más de %d caracteres): pásalo por partes.', [MaxJson]), True));
  LJson := TJSONObject.Create;
  if LDiff <> '' then
    LJson.AddPair('diff', LDiff)
  else if LSimbolos <> '' then
  begin
    LLista := TJSONArray.Create;
    for LSimbolo in LSimbolos.Split([',']) do
      if Trim(LSimbolo) <> '' then
        LLista.Add(Trim(LSimbolo));
    LJson.AddPair('symbols', LLista);
  end
  else
    LJson.AddPair('symbol', LNombre);
  PonerEntero(LJson, AArgumentos, 'depth');
  PonerEntero(LJson, AArgumentos, 'limit');
  Result := Lanzar(AArgumentos, 'impact', LJson, '');
end;

function HerramientaConsultar(AArgumentos: TJSONObject): TJSONObject;
var
  LHerramienta, LTexto: string;
  LValor: TJSONValue;
  LJson: TJSONObject;
begin
  Result := Obligatorio(AArgumentos, 'herramienta', LHerramienta);
  if Result <> nil then
    Exit;
  if not TPastree.EsHerramientaPermitida(LHerramienta) then
    Exit(ResultadoTexto(TrF('La herramienta «%s» no está permitida. Solo las de lectura: %s.', [LHerramienta,
      string.Join(', ', TPastree.HerramientasPermitidas)]), True));
  LTexto := Trim(ArgumentoTexto(AArgumentos, 'argumentos'));
  if LTexto = '' then
    LTexto := '{}';
  if Length(LTexto) > MaxJson then
    Exit(ResultadoTexto(Tr('argumentos es demasiado grande.'), True));
  LValor := TJSONObject.ParseJSONValue(LTexto);
  try
    if not (LValor is TJSONObject) then
      Exit(ResultadoTexto(Tr('argumentos debe ser un objeto JSON, por ejemplo {"symbol":"TFoo.Bar"}.'), True));
    LJson := TJSONObject(LValor);
    LValor := nil;
  finally
    LValor.Free;
  end;
  Result := Lanzar(AArgumentos, LHerramienta, LJson, '');
end;

/// <summary>
/// El motor de usos de find_usages con pastree (TRegistroMcp.FijarMotorUsos), para motor=pastree. Pide lo mismo que las
/// herramientas pastree_*: el plugin encendido y en Modulos, su ejecutable en el disco, el trabajo autorizado con algún proyecto
/// y el servidor fuera de SoloLectura (pastree escribe su registro). Si falta algo, Disponible=False y Motivo dice qué.
/// Con AEjecutar=False (sin confirmar=1) no lanza nada: Motivo describe lo que lanzaría.
/// </summary>
function UsosConPastree(const ARaiz, ANombre: string; AEjecutar: Boolean): TUsosExternos;
var
  LConfig: TConfiguracion;
  LTrabajo: TTrabajo;
  LProyecto, LCarpeta, LRuta, LDescripcion: string;
  LJson: TJSONObject;
  LResultado: TResultadoPastree;
  LReferencias: TReferenciasPastree;
  LUso: TUsoPastree;
  LLinea: TLineaEncontrada;
  LSinResolver: TUsoSinResolver;
  LArchivos: TList<TArchivoEncontrado>;
  LArchivo: TArchivoEncontrado;
  LIndice: Integer;
begin
  Result := Default(TUsosExternos);
  LConfig := TEntorno.Configuracion;
  if LConfig = nil then
  begin
    Result.Motivo := Tr('MiGuguel todavía no ha cargado su configuración.');
    Exit;
  end;
  if not TModulos.Disponible('pastree', PerfilActivo) then
  begin
    Result.Motivo := Tr('el grupo pastree no está activo en Modulos de MiGuguel.ini.');
    Exit;
  end;
  if not TPastree.Activo(LConfig.PastreeActivo) then
  begin
    Result.Motivo := Tr('el plugin está apagado. La persona que usa MiGuguel lo enciende en la tarjeta pastree ' +
        'de /estado o con PastreeActivo=1 en MiGuguel.ini.');
    Exit;
  end;
  if LConfig.SoloLectura then
  begin
    Result.Motivo := Tr('el servidor está en modo solo lectura (SoloLectura) y pastree escribe su registro.');
    Exit;
  end;
  if (TPastree.Exe(LConfig.PastreeExe) = '') or not TFile.Exists(TPastree.Exe(LConfig.PastreeExe)) then
  begin
    if TPastree.Exe(LConfig.PastreeExe) = '' then
      Result.Motivo := Tr('no está su ejecutable (PastreeExe vacío). pastree no viene con MiGuguel: se compila aparte ' +
        '(docs\MANUAL_IA_AVANZADO.md §12.22) y se elige en la tarjeta pastree de /estado o en PastreeExe.')
    else
      Result.Motivo := TrF('no está su ejecutable (%s). pastree no viene con MiGuguel: se compila aparte ' +
        '(docs\MANUAL_IA_AVANZADO.md §12.22) y se elige en la tarjeta pastree de /estado o en PastreeExe.',
        [TPastree.Exe(LConfig.PastreeExe)]);
    Exit;
  end;
  if not TrabajoPorNombre(ARaiz, LTrabajo) then
  begin
    Result.Motivo := TrF('no hay ningún trabajo llamado «%s».', [ARaiz]);
    Exit;
  end;
  if not TPastree.TrabajoAutorizado(LConfig.PastreeTrabajos, LTrabajo.Nombre) then
  begin
    Result.Motivo := TrF('no está autorizado para «%s». La persona que usa MiGuguel lo marca en la tarjeta ' +
        'pastree de /estado o lo pone en PastreeTrabajos.', [LTrabajo.Nombre]);
    Exit;
  end;
  LProyecto := TPastree.ProyectoDeTrabajo(LTrabajo.RutaRaiz, LTrabajo.Exclusiones, CarpetaGrupos(LConfig), LTrabajo.Nombre,
    LDescripcion);
  if LProyecto = '' then
  begin
    Result.Motivo := TrF('no hay ningún .groupproj ni .dproj en «%s».', [LTrabajo.Nombre]);
    Exit;
  end;
  Result.Disponible := True;
  if not AEjecutar then
  begin
    Result.Motivo := TrF('Con confirmar=1 se ejecutaría pastree (%s) sobre %s de «%s» para buscar los usos de ' +
        '«%s». Solo lee: no escribe en el proyecto. La primera vez tarda de 1 a 30 s según el tamaño (se corta a ' +
        'los %d s); después pastree sigue abierto %d minutos y responde en décimas.',
      [TPastree.Exe(LConfig.PastreeExe), LDescripcion, LTrabajo.Nombre, ANombre, LConfig.PastreeTiempoMaxSeg,
      LConfig.PastreeVivoMin]);
    Exit;
  end;
  // Sin límite de pastree (corta a unas pocas decenas de líneas): la página la hacen offset y limit de find_usages.
  LJson := TJSONObject.Create;
  try
    LJson.AddPair('symbol', ANombre);
    LJson.AddPair('limit', TJSONNumber.Create(100000));
    LResultado := TPastree.Llamar(TPastree.Exe(LConfig.PastreeExe), LProyecto, 'references', LJson.ToJSON,
      LConfig.PastreeTiempoMaxSeg * 1000, LConfig.PastreeVivoMin);
  finally
    LJson.Free;
  end;
  if not LResultado.Correcto then
  begin
    Result.Motivo := LResultado.Texto;
    Exit;
  end;
  LReferencias := TPastree.LeerReferencias(LResultado.Texto);
  if not LReferencias.Correcto then
  begin
    Result.Motivo := LReferencias.Motivo;
    Exit;
  end;
  // Las rutas de pastree son relativas a la carpeta del proyecto; las de find_usages, absolutas como en el índice.
  LCarpeta := ExtractFilePath(LProyecto);
  LArchivos := TList<TArchivoEncontrado>.Create;
  try
    for LUso in LReferencias.Usos do
    begin
      LRuta := TPath.GetFullPath(TPath.Combine(LCarpeta, LUso.Ruta));
      LIndice := Integer(LArchivos.Count) - 1;
      if (LIndice < 0) or not SameText(LArchivos[LIndice].Ruta, LRuta) then
      begin
        LArchivo := Default(TArchivoEncontrado);
        LArchivo.Ruta := LRuta;
        LArchivo.Nombre := ExtractFileName(LRuta);
        LArchivo.Extension := LowerCase(ExtractFileExt(LRuta));
        LArchivo.Raiz := LTrabajo.Nombre;
        LArchivos.Add(LArchivo);
        LIndice := Integer(LArchivos.Count) - 1;
      end;
      LArchivo := LArchivos[LIndice];
      LLinea.Numero := LUso.Linea;
      LLinea.Texto := LUso.Texto;
      LLinea.Contexto := LUso.Rutina;
      LArchivo.Lineas := LArchivo.Lineas + [LLinea];
      LArchivo.TotalLineas := Integer(Length(LArchivo.Lineas));
      LArchivos[LIndice] := LArchivo;
    end;
    Result.Archivos := LArchivos.ToArray;
  finally
    LArchivos.Free;
  end;
  for LUso in LReferencias.SinResolver do
  begin
    LSinResolver.Ruta := TPath.GetFullPath(TPath.Combine(LCarpeta, LUso.Ruta));
    LSinResolver.Linea := LUso.Linea;
    LSinResolver.Texto := LUso.Texto;
    Result.SinResolver := Result.SinResolver + [LSinResolver];
  end;
  Result.Declaracion := LReferencias.Declaracion;
  Result.Notas := LReferencias.Notas;
  Result.Correcto := True;
end;

procedure RegistrarHerramientasPastree(ALista: TJSONArray);
begin
  ALista.AddElement(Herramienta('pastree_referencias',
    Tr('Cada uso de un símbolo de Delphi por identidad resuelta, no por texto (un homónimo no sale), agrupado por la rutina que lo ' +
    'contiene. Úsala en vez de find_usages cuando el nombre sea ambiguo o el resultado deba ser exacto. Necesita el plugin pastree ' +
    '(PastreeActivo=1, PastreeExe y PastreeTrabajos en MiGuguel.ini) y confirmar=1; sin confirmar solo da una vista previa. Solo lee.') +
    NotaApagado,
    Esquema([
      'root|string|' + Tr('Nombre del trabajo (debe estar en PastreeTrabajos).'),
      'symbol|string|' + Tr('Símbolo: TFoo, TFoo.Bar o Unidad.TFoo.Bar.'),
      'kind|string|' + Tr('Para afinar un nombre: type, class, record, interface, routine, procedure, function, constructor, var, const, field, property, enum o unit.'),
      'limit|integer|' + Tr('Máximo de líneas de la respuesta. Opcional.'),
      'proyecto|string|' + Tr('Nombre o ruta relativa de un .dproj o .groupproj del trabajo (raíz y hasta 3 niveles de carpetas). Por defecto, todos los del trabajo (pruebas incluidas).'),
      'confirmar|string|' + Tr('Pon 1 para ejecutar pastree; sin él, solo vista previa.')], ['root', 'symbol'])));
  ALista.AddElement(Herramienta('pastree_renombrar',
    Tr('Plan exacto de un renombrado de Delphi: cada posición (archivo, línea y columna) donde cambiar el nombre, por identidad de símbolo, ' +
    'con los usos, las cabeceras de implementación y los formularios. No escribe nada: para aplicarlo está tools\pastree-aplicar-renombrado.ps1. ' +
    'No cambia comentarios, no comprueba colisiones de nombres y avisa de los archivos fuera del índice que usan el nombre. Necesita el ' +
    'plugin pastree y confirmar=1.') + NotaApagado,
    Esquema([
      'root|string|' + Tr('Nombre del trabajo (debe estar en PastreeTrabajos).'),
      'symbol|string|' + Tr('Símbolo a renombrar: TFoo, TFoo.Bar o Unidad.TFoo.Bar.'),
      'new_name|string|' + Tr('El nombre nuevo, sin calificadores.'),
      'kind|string|' + Tr('Para afinar un nombre ambiguo (routine, type, field...). Opcional.'),
      'limit|integer|' + Tr('Máximo de líneas del plan (por defecto 2000; un plan cortado no es el renombrado entero).'),
      'proyecto|string|' + Tr('Nombre o ruta relativa de un .dproj o .groupproj del trabajo (raíz y hasta 3 niveles de carpetas). Opcional.'),
      'confirmar|string|' + Tr('Pon 1 para ejecutar pastree; sin él, solo vista previa.')], ['root', 'symbol', 'new_name'])));
  ALista.AddElement(Herramienta('pastree_impacto',
    Tr('Qué alcanza un cambio en Delphi. Antes de editar, con symbol o symbols: los llamadores reales a la profundidad pedida. Después de ' +
    'editar, con diff (la salida de git diff): las declaraciones tocadas, sus llamadores y las unidades que usan una unidad cuya interfaz ' +
    'cambió, más los proyectos que compilan los archivos. Necesita el plugin pastree y confirmar=1. Solo lee.') + NotaApagado,
    Esquema([
      'root|string|' + Tr('Nombre del trabajo (debe estar en PastreeTrabajos).'),
      'symbol|string|' + Tr('Un símbolo (antes de editar).'),
      'symbols|string|' + Tr('Varios símbolos separados por comas (antes de editar).'),
      'diff|string|' + Tr('Salida de git diff de lo editado, con los archivos tal como están en disco.'),
      'depth|integer|' + Tr('Niveles de llamadores (1 a 4; por defecto 1).'),
      'limit|integer|' + Tr('Máximo de filas de llamadores (por defecto 150).'),
      'proyecto|string|' + Tr('Nombre o ruta relativa de un .dproj o .groupproj del trabajo (raíz y hasta 3 niveles de carpetas). Opcional.'),
      'confirmar|string|' + Tr('Pon 1 para ejecutar pastree; sin él, solo vista previa.')], ['root'])));
  ALista.AddElement(Herramienta('pastree_consultar',
    Tr('Cualquier otra herramienta de lectura de pastree: callers, callees, definition, source, members, outline, unit_deps, diagnostics, ' +
    'lint, related, find, form, change_plan, status... Lista cerrada de solo lectura (sin compile ni format). `status` dice, entre otras ' +
    'cosas, qué nombres de unidad no resuelve. Necesita el plugin pastree y confirmar=1.') + NotaApagado,
    Esquema([
      'root|string|' + Tr('Nombre del trabajo (debe estar en PastreeTrabajos).'),
      'herramienta|string|' + Tr('Nombre de la herramienta de pastree (por ejemplo callers o unit_deps).'),
      'argumentos|string|' + Tr('Argumentos como objeto JSON, por ejemplo {"symbol":"TFoo.Bar","depth":2}. Opcional.'),
      'proyecto|string|' + Tr('Nombre o ruta relativa de un .dproj o .groupproj del trabajo (raíz y hasta 3 niveles de carpetas). Opcional.'),
      'confirmar|string|' + Tr('Pon 1 para ejecutar pastree; sin él, solo vista previa.')], ['root', 'herramienta'])));
end;

function DespacharPastree(const ANombre: string; AArgumentos: TJSONObject): TJSONObject;
begin
  Result := nil;
  if ANombre = 'pastree_referencias' then
    Result := HerramientaReferencias(AArgumentos)
  else if ANombre = 'pastree_renombrar' then
    Result := HerramientaRenombrar(AArgumentos)
  else if ANombre = 'pastree_impacto' then
    Result := HerramientaImpacto(AArgumentos)
  else if ANombre = 'pastree_consultar' then
    Result := HerramientaConsultar(AArgumentos);
end;

initialization
  TRegistroMcp.Registrar(RegistrarHerramientasPastree, DespacharPastree);
  TRegistroMcp.FijarMotorUsos(UsosConPastree);

end.