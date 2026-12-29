// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Pastree;

// Página /pastree del plugin opcional pastree: para una persona, lo que las herramientas pastree_* dan al agente. Se elige un
// trabajo autorizado, un símbolo y una consulta (referencias, llamadores, llamados, impacto, plan de renombrado, un formulario o
// qué se recompila) y pastree
// responde por identidad de símbolo, no por texto. Exige lo mismo que las herramientas: plugin activo, ejecutable que existe y
// trabajo marcado en la tarjeta pastree de /estado; además, el servidor fuera de SoloLectura (pastree escribe su registro). Solo
// lee: ni el plan de renombrado escribe nada en el proyecto. El proyecto sale siempre del disco (raíz del trabajo y subcarpetas),
// nunca de una ruta del cliente. El navegador pide confirmar antes de lanzar. No guarda resultados.

interface

uses
  Web.HTTPApp;

type
  TControladorPastree = class sealed
  public
    /// <summary>GET /pastree: el formulario (o por qué no se puede usar todavía).</summary>
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /pastree/consultar: trabajo, consulta, símbolo, nombre nuevo, profundidad y proyecto.</summary>
    class procedure Consultar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Contenido de GET /pastree, sin la plantilla de la página (las pruebas lo leen sin servidor).</summary>
    class function ContenidoPagina: string; static;
    /// <summary>Contenido de POST /pastree/consultar sin la plantilla, con el código HTTP que le toca en ACodigo.</summary>
    class function ContenidoConsultar(ARequest: TWebRequest; out ACodigo: Integer): string; static;
  end;

implementation

uses
  System.Classes,
  System.Generics.Collections,
  System.IOUtils,
  System.JSON,
  System.RegularExpressions,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.ArbolClases,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Notas,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Configuracion,
  MiGuguel.Nucleo.Entorno,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Pastree,
  MiGuguel.Nucleo.Rutas,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  /// <summary>Las consultas de la página, en el orden del selector.</summary>
  Consultas: array[0..6] of string = ('referencias', 'llamadores', 'llamados', 'impacto', 'renombrado', 'formulario',
    'recompila');
  /// <summary>Líneas que se piden a pastree en las referencias y en el plan de renombrado.</summary>
  MaxLineas = 2000;
  /// <summary>Unidades que se piden al preguntar qué se recompila (salen de más a menos).</summary>
  MaxUnidades = 200;
  /// <summary>Archivos distintos de unas referencias que se enlazan al visor (cada uno es una consulta a la base).</summary>
  MaxArchivosEnlazados = 300;
  /// <summary>Expresión de un símbolo de Delphi: TFoo, TFoo.Bar o Unidad.TFoo.Bar (las unidades llevan puntos).</summary>
  PatronSimbolo = '^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*){0,6}$';
  PatronIdentificador = '^[A-Za-z_][A-Za-z0-9_]{0,127}$';

/// <summary>La configuración cargada (la que fija TAplicacion al arrancar), o nil si todavía no hay.</summary>
function Config: TConfiguracion;
begin
  Result := TEntorno.Configuracion;
end;

function DescripcionConsulta(const AConsulta: string): string;
begin
  if AConsulta = 'referencias' then
    Result := Tr('Referencias: cada uso del símbolo')
  else if AConsulta = 'llamadores' then
    Result := Tr('Llamadores: quién lo llama')
  else if AConsulta = 'llamados' then
    Result := Tr('Llamados: a quién llama')
  else if AConsulta = 'impacto' then
    Result := Tr('Impacto: qué alcanza un cambio')
  else if AConsulta = 'renombrado' then
    Result := Tr('Plan de renombrado (no escribe nada)')
  else if AConsulta = 'formulario' then
    Result := Tr('Formulario: componentes, eventos y lo que no existe')
  else if AConsulta = 'recompila' then
    Result := Tr('Qué se recompila al cambiar una interfaz')
  else
    Result := AConsulta;
end;

/// <summary>La herramienta de pastree de cada consulta.</summary>
function HerramientaDe(const AConsulta: string): string;
begin
  if AConsulta = 'referencias' then
    Result := 'references'
  else if AConsulta = 'llamadores' then
    Result := 'callers'
  else if AConsulta = 'llamados' then
    Result := 'callees'
  else if AConsulta = 'impacto' then
    Result := 'impact'
  else if AConsulta = 'formulario' then
    Result := 'form'
  else if AConsulta = 'recompila' then
    Result := 'metrics'
  else
    Result := 'rename_plan';
end;

/// <summary>Los trabajos indexados que están marcados en la tarjeta pastree de /estado.</summary>
function TrabajosAutorizados: TArray<TTrabajo>;
var
  LUso: string;
  LTrabajo: TTrabajo;
  LLista: TList<TTrabajo>;
begin
  LUso := TPastree.Trabajos(Config.PastreeTrabajos);
  LLista := TList<TTrabajo>.Create;
  try
    for LTrabajo in TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion) do
      if TPastree.EnLista(LUso, LTrabajo.Nombre) then
        LLista.Add(LTrabajo);
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

/// <summary>Vacío si se puede lanzar pastree; si no, el motivo en texto de persona.</summary>
function MotivoNoDisponible: string;
var
  LExe: string;
begin
  Result := '';
  if Config = nil then
    Exit(Tr('MiGuguel todavía no ha cargado su configuración.'));
  LExe := TPastree.Exe(Config.PastreeExe);
  if not TPastree.Activo(Config.PastreeActivo) then
    Result := Tr('El plugin pastree está apagado.')
  else if (LExe = '') or not TFile.Exists(LExe) then
    Result := Tr('El ejecutable de pastree no existe.')
  else if Config.SoloLectura then
    Result := Tr('El servidor está en modo solo lectura (SoloLectura) y pastree escribe su registro.');
end;

function OpcionesTrabajo(const ATrabajos: TArray<TTrabajo>; const ASeleccionado: string): string;
var
  LTrabajo: TTrabajo;
begin
  Result := '';
  for LTrabajo in ATrabajos do
    Result := Result + '<option value="' + TPlantillas.Escapar(LTrabajo.Nombre) + '"' +
      IfThen(SameText(LTrabajo.Nombre, ASeleccionado), ' selected', '') + '>' + TPlantillas.Escapar(LTrabajo.Nombre) + '</option>';
end;

function OpcionesConsulta(const ASeleccionada: string): string;
var
  LConsulta: string;
begin
  Result := '';
  for LConsulta in Consultas do
    Result := Result + '<option value="' + LConsulta + '"' + IfThen(LConsulta = ASeleccionada, ' selected', '') + '>' +
      TPlantillas.Escapar(DescripcionConsulta(LConsulta)) + '</option>';
end;

function OpcionesProfundidad(ASeleccionada: Integer): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to 4 do
    Result := Result + '<option value="' + IntToStr(I) + '"' + IfThen(I = ASeleccionada, ' selected', '') + '>' +
      IntToStr(I) + '</option>';
end;

function Formulario(const ATrabajos: TArray<TTrabajo>; const ATrabajo, AConsulta, ASimbolo, ANuevo: string;
  AProfundidad: Integer; const AProyecto: string): string;
begin
  Result := TPlantillas.AbrirFormulario('/pastree/consultar', 'ambito',
    Tr('Se ejecutará pastree sobre el proyecto. Solo lee: no escribe nada en él. La primera vez analiza el proyecto (de 1 ' +
    'a 30 s según el tamaño); después responde en décimas mientras siga abierto.')) +
    '<label>' + Tr('Trabajo') + ' <select name="trabajo">' + OpcionesTrabajo(ATrabajos, ATrabajo) + '</select></label> ' +
    '<label>' + Tr('Consulta') + ' <select name="consulta">' + OpcionesConsulta(AConsulta) + '</select></label> ' +
    '<label>' + Tr('Símbolo') + ' <input type="text" name="simbolo" value="' + TPlantillas.Escapar(ASimbolo) +
    '" placeholder="' + Tr('TClase, TClase.Metodo o Unidad.TClase.Metodo') + '" size="34"></label> ' +
    '<label>' + Tr('Nombre nuevo') + ' <input type="text" name="nuevo" value="' + TPlantillas.Escapar(ANuevo) +
    '" placeholder="' + Tr('solo para el plan de renombrado') + '" size="24"></label> ' +
    '<label>' + Tr('Profundidad') + ' <select name="profundidad">' + OpcionesProfundidad(AProfundidad) + '</select></label> ' +
    '<label>' + Tr('Proyecto') + ' <input type="text" name="proyecto" value="' + TPlantillas.Escapar(AProyecto) +
    '" placeholder="' + Tr('opcional: nombre o ruta relativa de un .dproj o .groupproj') + '" size="34"></label> ' +
    '<button type="submit">' + Tr('Consultar') + '</button></form>' +
    '<p class="meta">' + TrF('La profundidad vale para llamadores e impacto. En «Formulario», el símbolo es su clase (TFicha). En «Qué se ' +
    'recompila» puede ir vacío: salen las unidades que más arrastran. Sin proyecto, pastree analiza todos los del ' +
    'trabajo (pruebas incluidas). Se corta a los %d s (clave PastreeTiempoMaxSeg).', [Config.PastreeTiempoMaxSeg]) + '</p>';
end;

/// <summary>La ruta para enseñar: relativa a la raíz del trabajo si cuelga de ella.</summary>
function RutaParaVer(const ARuta, ARaiz: string): string;
var
  LRaiz: string;
begin
  LRaiz := IncludeTrailingPathDelimiter(ARaiz);
  if StartsText(LRaiz, ARuta) then
    Result := Copy(ARuta, Length(LRaiz) + 1, MaxInt)
  else
    Result := ARuta;
end;

/// <summary>
/// Una ruta de pastree para enseñar, con enlace al visor en su línea si el archivo está en el índice. AIds recuerda los ya
/// buscados: cada archivo distinto es una consulta a la base, con el tope MaxArchivosEnlazados.
/// </summary>
function EnlaceAlVisor(AIds: TDictionary<string, Integer>; const ARuta, ACarpetaProyecto, ARaiz: string; ALinea: Integer;
  const ATexto: string = ''): string;
var
  LRuta: string;
  LId: Integer;
begin
  LRuta := TPath.GetFullPath(TPath.Combine(ACarpetaProyecto, ARuta));
  Result := TPlantillas.Escapar(IfThen(ATexto <> '', ATexto, RutaParaVer(LRuta, ARaiz)));
  if not AIds.TryGetValue(LowerCase(LRuta), LId) then
  begin
    LId := 0;
    if AIds.Count < MaxArchivosEnlazados then
      LId := TNotas.IdArchivo(TRutas.Normalizar(LRuta));
    AIds.Add(LowerCase(LRuta), LId);
  end;
  if LId > 0 then
    Result := '<a href="/archivo/ver?id=' + IntToStr(LId) + IfThen(ALinea > 0, '&amp;linea=' + IntToStr(ALinea), '') + '">' +
      Result + '</a>';
end;

/// <summary>La respuesta de references como tabla, con cada archivo del índice enlazado al visor en su línea.</summary>
function TablaDeReferencias(const ATexto, ACarpetaProyecto, ARaiz: string): string;
var
  LReferencias: TReferenciasPastree;
  LUso: TUsoPastree;
  LIds: TDictionary<string, Integer>;
  LFilas: string;

  function Fila(const AUso: TUsoPastree; AConRutina: Boolean): string;
  begin
    Result := '<tr><td><code>' + EnlaceAlVisor(LIds, AUso.Ruta, ACarpetaProyecto, ARaiz, AUso.Linea) + '</code></td><td>' +
      IntToStr(AUso.Linea) + '</td>' +
      IfThen(AConRutina, '<td>' + TPlantillas.Escapar(AUso.Rutina) + '</td>', '') + '<td><code>' +
      TPlantillas.Escapar(Trim(AUso.Texto)) + '</code></td></tr>';
  end;

begin
  LReferencias := TPastree.LeerReferencias(ATexto);
  if not LReferencias.Correcto then
    Exit('<p class="aviso">' + Tr('pastree no ha dado una lista de referencias:') + '</p><pre>' +
      TPlantillas.Escapar(IfThen(LReferencias.Motivo <> '', LReferencias.Motivo, ATexto)) + '</pre>');
  LIds := TDictionary<string, Integer>.Create;
  try
    Result := '<p class="resumen">' + TPlantillas.Escapar(LReferencias.Declaracion) + '</p>';
    LFilas := '';
    for LUso in LReferencias.Usos do
      LFilas := LFilas + Fila(LUso, True);
    if LFilas <> '' then
      Result := Result + '<table><thead><tr><th>' + Tr('Archivo') + '</th><th>' + Tr('Línea') + '</th><th>' +
        Tr('Rutina') + '</th><th>' + Tr('Código') + '</th></tr></thead><tbody>' + LFilas + '</tbody></table>';
    if Length(LReferencias.SinResolver) > 0 then
    begin
      LFilas := '';
      for LUso in LReferencias.SinResolver do
        LFilas := LFilas + Fila(LUso, False);
      Result := Result + '<h3>' + Tr('Sin resolver') + '</h3><p class="meta">' + Tr('La palabra en archivos que el ' +
        'proyecto no compila: pueden ser homónimos o comentarios.') + '</p><table><thead><tr><th>' + Tr('Archivo') +
        '</th><th>' + Tr('Línea') + '</th><th>' + Tr('Código') + '</th></tr></thead><tbody>' + LFilas + '</tbody></table>';
    end;
    if Trim(LReferencias.Notas) <> '' then
      Result := Result + '<pre class="meta">' + TPlantillas.Escapar(Trim(LReferencias.Notas)) + '</pre>';
  finally
    LIds.Free;
  end;
end;

/// <summary>
/// La respuesta de form: primero lo que apunta a algo que no existe y después el árbol de componentes con el método de cada
/// evento. Una línea que no se entiende sale tal cual debajo: no se pierde nada de lo que dijo pastree.
/// </summary>
function TablaDeFormulario(const ATexto, ACarpetaProyecto, ARaiz: string): string;
const
  Cabecera = '^form (.+?) - (.+?\.(?:dfm|fmx))(?:;|\s*$)';
  Linea = '^(\d+)(\s+)(.+?)(?:\s+\(([^()]+\.(?:dfm|fmx))\))?\s*$';
  Enlazado = '^(\w+) -> (.+?)(?: - (no such published method|names no component).*)?$';
var
  LIds: TDictionary<string, Integer>;
  LTextoLinea, LArchivo, LPropio, LNumero, LNombre, LFilas, LRotos, LNotas, LComponente: string;
  LMarca, LParte: TMatch;
  LCuantos, LRotosTotal, LSangria: Integer;
begin
  LMarca := TRegEx.Match(ATexto, Cabecera, [roIgnoreCase, roMultiLine]);
  if not LMarca.Success then
    Exit('<pre>' + TPlantillas.Escapar(ATexto) + '</pre>');
  LPropio := LMarca.Groups[2].Value;
  LFilas := '';
  LRotos := '';
  LNotas := '';
  LComponente := '';
  LCuantos := 0;
  LRotosTotal := 0;
  LIds := TDictionary<string, Integer>.Create;
  try
    Result := '<p class="resumen"><strong>' + TPlantillas.Escapar(LMarca.Groups[1].Value) + '</strong> · <code>' +
      EnlaceAlVisor(LIds, LPropio, ACarpetaProyecto, ARaiz, 0) + '</code></p>';
    for LTextoLinea in ATexto.Replace(#13, '').Split([#10]) do
    begin
      if (Trim(LTextoLinea) = '') or LTextoLinea.StartsWith('form ') or
        TRegEx.IsMatch(LTextoLinea, '^\d+ components?, \d+ events? bound') then
        Continue;
      LMarca := TRegEx.Match(LTextoLinea, Linea, [roIgnoreCase]);
      if not LMarca.Success then
      begin
        LNotas := LNotas + LTextoLinea + sLineBreak;
        Continue;
      end;
      LArchivo := LPropio;
      if (LMarca.Groups.Count > 4) and (LMarca.Groups[4].Value <> '') then
        LArchivo := LMarca.Groups[4].Value;
      LNumero := EnlaceAlVisor(LIds, LArchivo, ACarpetaProyecto, ARaiz, StrToIntDef(LMarca.Groups[1].Value, 0),
        LMarca.Groups[1].Value);
      // El número y los espacios suman el margen del árbol: así «9    » y «10   » quedan a la misma altura.
      LSangria := Length(LMarca.Groups[1].Value) + Length(LMarca.Groups[2].Value);
      LNombre := LMarca.Groups[3].Value;
      LParte := TRegEx.Match(LNombre, Enlazado);
      Inc(LCuantos);
      LFilas := LFilas + '<tr><td>' + LNumero + '</td><td style="padding-left:' + IntToStr(LSangria * 6) + 'px">';
      if LParte.Success then
      begin
        LFilas := LFilas + TPlantillas.Escapar(LParte.Groups[1].Value) + '</td><td><code>' +
          TPlantillas.Escapar(LParte.Groups[2].Value) + '</code>';
        if (LParte.Groups.Count > 3) and (LParte.Groups[3].Value <> '') then
        begin
          Inc(LRotosTotal);
          LFilas := LFilas + ' <strong>' + Tr('no existe') + '</strong>';
          LRotos := LRotos + '<li><code>' + TPlantillas.Escapar(LComponente + '.' + LParte.Groups[1].Value) + '</code> → <code>' +
            TPlantillas.Escapar(LParte.Groups[2].Value) + '</code> (' + EnlaceAlVisor(LIds, LArchivo, ACarpetaProyecto, ARaiz,
            StrToIntDef(LMarca.Groups[1].Value, 0)) + ':' + LMarca.Groups[1].Value + ')</li>';
        end;
      end
      else
      begin
        LComponente := LNombre.Split([':'])[0];
        LFilas := LFilas + '<strong>' + TPlantillas.Escapar(LNombre.Replace(' (no field)', '')) + '</strong></td><td>' +
          IfThen(LNombre.Contains('(no field)'), '<span class="meta">' + Tr('sin campo en la clase') + '</span>', '');
      end;
      LFilas := LFilas + '</td><td><code>' + TPlantillas.Escapar(LArchivo) + '</code></td></tr>';
    end;
    if LCuantos = 0 then
      Exit('<pre>' + TPlantillas.Escapar(ATexto) + '</pre>');
    if LRotosTotal > 0 then
      Result := Result + '<div class="aviso"><p>' + TrF('Apuntan a algo que no existe: %d. Un evento sin su método hace ' +
        'fallar el formulario al abrirse.', [LRotosTotal]) + '</p><ul>' + LRotos + '</ul></div>'
    else
      Result := Result + '<p>' + Tr('Ningún evento apunta a un método que no exista.') + '</p>';
    Result := Result + '<table><thead><tr><th>' + Tr('Línea') + '</th><th>' + Tr('Componente o evento') + '</th><th>' +
      Tr('Ejecuta o nombra') + '</th><th>' + Tr('Archivo') + '</th></tr></thead><tbody>' + LFilas + '</tbody></table>';
    if Trim(LNotas) <> '' then
      Result := Result + '<pre class="meta">' + TPlantillas.Escapar(Trim(LNotas)) + '</pre>';
  finally
    LIds.Free;
  end;
end;

/// <summary>
/// La respuesta de metrics recompile como tabla: sin símbolo, las unidades que más arrastran; con él, las que se recompilan al
/// cambiarlo. Lo que no es una fila sale tal cual.
/// </summary>
function TablaDeRecompilacion(const ATexto, ACarpetaProyecto, ARaiz: string): string;
const
  Cabecera = '^(\d+) of (\d+) own units recompile';
  Puesto = '^(\S.*?\.(?:pas|dpr|dpk)): (\d+) \(.*?\)(?: - most through (.+))?$';
  Arrastrada = '^\s+(\S.*?\.(?:pas|dpr|dpk)) - (?:binds )?(.+)$';
var
  LIds: TDictionary<string, Integer>;
  LTextoLinea, LFilas, LNotas, LMotivo: string;
  LMarca: TMatch;
  LRanking: Boolean;
begin
  Result := '';
  LFilas := '';
  LNotas := '';
  LRanking := False;
  LIds := TDictionary<string, Integer>.Create;
  try
    for LTextoLinea in ATexto.Replace(#13, '').Split([#10]) do
    begin
      LMarca := TRegEx.Match(LTextoLinea, Cabecera);
      if LMarca.Success then
      begin
        LRanking := True;
        Result := '<p class="resumen">' + TrF('%s de %s unidades hacen recompilar otras cuando cambia su interfaz. Primero, las ' +
          'que más arrastran.', [LMarca.Groups[1].Value, LMarca.Groups[2].Value]) + '</p>';
        Continue;
      end;
      LMarca := TRegEx.Match(LTextoLinea, Puesto, [roIgnoreCase]);
      if LMarca.Success then
      begin
        LMotivo := '';
        if LMarca.Groups.Count > 3 then
          LMotivo := LMarca.Groups[3].Value;
        LMotivo := TRegEx.Replace(LMotivo, ' and (\d+) more$', Tr(' y $1 más')).Replace(' and ', ', ');
        LFilas := LFilas + '<tr><td><code>' + EnlaceAlVisor(LIds, LMarca.Groups[1].Value, ACarpetaProyecto, ARaiz, 0) +
          '</code></td><td>' + LMarca.Groups[2].Value + '</td><td><code>' + TPlantillas.Escapar(LMotivo) + '</code></td></tr>';
        Continue;
      end;
      LMarca := TRegEx.Match(LTextoLinea, Arrastrada, [roIgnoreCase]);
      if LMarca.Success then
        LFilas := LFilas + '<tr><td><code>' + EnlaceAlVisor(LIds, LMarca.Groups[1].Value, ACarpetaProyecto, ARaiz, 0) +
          '</code></td><td><code>' + TPlantillas.Escapar(LMarca.Groups[2].Value) + '</code></td></tr>'
      else if Trim(LTextoLinea) <> '' then
        LNotas := LNotas + LTextoLinea + sLineBreak;
    end;
    if Trim(LNotas) <> '' then
      Result := Result + '<pre class="meta">' + TPlantillas.Escapar(Trim(LNotas)) + '</pre>';
    if LFilas <> '' then
      Result := Result + '<table><thead><tr><th>' + Tr('Unidad') + '</th>' + IfThen(LRanking, '<th>' + Tr('Recompila') + '</th><th>' +
        Tr('Sobre todo por') + '</th>', '<th>' + Tr('Porque usa') + '</th>') + '</tr></thead><tbody>' + LFilas + '</tbody></table>';
  finally
    LIds.Free;
  end;
end;

procedure Responder(AResponse: TWebResponse; ACodigo: Integer; const ACuerpo: string);
begin
  AResponse.StatusCode := ACodigo;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Tr('pastree: referencias e impacto'))
    .Replace('<!--CONTENIDO-->', ACuerpo);
end;

/// <summary>
/// El .dfm o .fmx que está junto a la unidad de la clase y la tiene como raíz, o vacío. Uno binario no se mira: ante la duda,
/// vacío, y la página enseña solo lo que dijo pastree.
/// </summary>
function FormularioDeClase(ATrabajoId: Integer; const ASimbolo: string): string;
var
  LClase: TClaseIndice;
  LNombre, LExtension, LRuta: string;
begin
  Result := '';
  LNombre := ASimbolo.Substring(ASimbolo.LastIndexOf('.') + 1);
  for LClase in TArbolClases.Clases(ATrabajoId) do
    if SameText(LClase.Nombre, LNombre) then
      for LExtension in ['.dfm', '.fmx'] do
      begin
        LRuta := ChangeFileExt(LClase.Ruta, LExtension);
        try
          if TFile.Exists(LRuta) and TRegEx.IsMatch(TEncoding.ANSI.GetString(TFile.ReadAllBytes(LRuta)),
            '^\W*(object|inherited)\s+\w+\s*:\s*' + LNombre + '\b', [roIgnoreCase]) then
            Exit(LRuta);
        except
          // Abierto por otro programa: sin él no se puede afirmar nada, y se sigue con el siguiente.
          on E: EInOutError do
            Continue;
          on E: EFOpenError do
            Continue;
        end;
      end;
end;

/// <summary>
/// Lo que hay que añadir a un error de pastree cuando toma por biblioteca código del usuario, o vacío si el error es otro.
/// Pasa con todo lo que cuelga de una carpeta del Library Path de Delphi: no mira sus formularios ni planea renombrarlo.
/// </summary>
function AvisoDeBiblioteca(const AConsulta, ASimbolo, ATexto, ACarpetaProyecto: string; const ATrabajo: TTrabajo): string;
var
  LFormulario: string;
  LIds: TDictionary<string, Integer>;
begin
  Result := '';
  if (AConsulta = 'formulario') and ATexto.Contains('has no form file of its own') then
  begin
    LFormulario := FormularioDeClase(ATrabajo.Id, ASimbolo);
    if LFormulario = '' then
      Exit;
    LIds := TDictionary<string, Integer>.Create;
    try
      Result := '<p><strong>' + Tr('El formulario sí existe:') + '</strong> <code>' +
        EnlaceAlVisor(LIds, LFormulario, ACarpetaProyecto, ATrabajo.RutaRaiz, 0) + '</code></p><p>' +
        Tr('Lo más probable es que su carpeta, o una de las que la contienen, esté en el Library Path de Delphi. pastree toma ' +
        'por biblioteca ajena todo lo que hay ahí y no mira sus formularios.') + '</p>';
    finally
      LIds.Free;
    end;
  end
  else if (AConsulta = 'renombrado') and ATexto.Contains('is a library source') then
    Result := '<p>' + Tr('pastree toma por biblioteca ajena todo lo que cuelga de una carpeta del Library Path de Delphi y no ' +
      'planea renombrarlo. Si ese archivo es tuyo, es que su carpeta, o una de las que la contienen, está en esa lista.') + '</p>'
  else
    Exit;
  Result := '<div class="aviso">' + Result + '<p>' + Tr('La lista está en Delphi, en Tools > Options > Language > Delphi > ' +
    'Library. Antes de quitar una carpeta, mira si otros proyectos la necesitan.') + '</p></div>';
end;

/// <summary>La página entera: encabezado, formulario (si se puede usar) y lo que haya que enseñar debajo.</summary>
function Cuerpo(const ATrabajo, AConsulta, ASimbolo, ANuevo: string; AProfundidad: Integer; const AProyecto,
  ADebajo: string): string;
var
  LMotivo: string;
  LTrabajos: TArray<TTrabajo>;
begin
  Result := '<p class="meta">' + Tr('Índice semántico de Delphi (pastree): referencias, llamadores e impacto por ' +
    'identidad de símbolo, no por texto (un homónimo no sale), y el plan exacto de un renombrado. Solo lee.') +
    ' <a href="/estado">' + Tr('Configuración del plugin') + '</a></p>';
  LMotivo := MotivoNoDisponible;
  if LMotivo <> '' then
    Exit(Result + '<p class="aviso">' + TPlantillas.Escapar(LMotivo) + ' ' + Tr('Actívalo y elige el ejecutable en la ' +
      'tarjeta «Plugin pastree» de <a href="/estado">/estado</a>.') + '</p>');
  LTrabajos := TrabajosAutorizados;
  if Length(LTrabajos) = 0 then
    Exit(Result + '<p class="aviso">' + Tr('Ningún trabajo autorizado para pastree. Marca al menos uno en la tarjeta ' +
      '«Plugin pastree» de <a href="/estado">/estado</a>.') + '</p>');
  Result := Result + Formulario(LTrabajos, ATrabajo, AConsulta, ASimbolo, ANuevo, AProfundidad, AProyecto) + ADebajo;
end;

class procedure TControladorPastree.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  Responder(AResponse, 200, ContenidoPagina);
end;

class function TControladorPastree.ContenidoPagina: string;
begin
  Result := Cuerpo('', Consultas[0], '', '', 1, '', '');
end;

class procedure TControladorPastree.Consultar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LCodigo: Integer;
  LContenido: string;
begin
  LContenido := ContenidoConsultar(ARequest, LCodigo);
  Responder(AResponse, LCodigo, LContenido);
end;

class function TControladorPastree.ContenidoConsultar(ARequest: TWebRequest; out ACodigo: Integer): string;
var
  LNombre, LConsulta, LSimbolo, LNuevo, LPedido, LProyecto, LDescripcion, LMotivo, LDebajo, LHerramienta: string;
  LProfundidad: Integer;
  LTrabajo, LCandidato: TTrabajo;
  LEncontrado: Boolean;
  LConfig: TConfiguracion;
  LJson: TJSONObject;
  LResultado: TResultadoPastree;

  function Rechazo(const AAviso: string): string;
  begin
    ACodigo := 400;
    Result := Cuerpo(LNombre, LConsulta, LSimbolo, LNuevo, LProfundidad, LPedido, '<p class="aviso">' + AAviso + '</p>');
  end;

begin
  LNombre := Trim(ParametroCuerpo(ARequest, 'trabajo'));
  LConsulta := Trim(ParametroCuerpo(ARequest, 'consulta'));
  LSimbolo := Trim(ParametroCuerpo(ARequest, 'simbolo'));
  LNuevo := Trim(ParametroCuerpo(ARequest, 'nuevo'));
  LPedido := Trim(ParametroCuerpo(ARequest, 'proyecto'));
  LProfundidad := StrToIntDef(Trim(ParametroCuerpo(ARequest, 'profundidad')), 1);
  if (LProfundidad < 1) or (LProfundidad > 4) then
    LProfundidad := 1;
  if not MatchStr(LConsulta, Consultas) then
    LConsulta := Consultas[0];
  if MotivoNoDisponible <> '' then
  begin
    ACodigo := 400;
    Exit(Cuerpo(LNombre, LConsulta, LSimbolo, LNuevo, LProfundidad, LPedido, ''));
  end;
  if not ((LConsulta = 'recompila') and (LSimbolo = '')) and not TRegEx.IsMatch(LSimbolo, PatronSimbolo) then
    Exit(Rechazo(Tr('El símbolo debe ser un nombre de Delphi: TClase, TClase.Metodo o Unidad.TClase.Metodo.')));
  if (LConsulta = 'renombrado') and not TRegEx.IsMatch(LNuevo, PatronIdentificador) then
    Exit(Rechazo(Tr('Para el plan de renombrado, el nombre nuevo debe ser un identificador de Delphi, sin puntos.')));
  // El trabajo se busca entre los autorizados: un nombre que no esté marcado en /estado no llega a lanzar nada.
  LEncontrado := False;
  for LCandidato in TrabajosAutorizados do
    if SameText(LCandidato.Nombre, LNombre) then
    begin
      LTrabajo := LCandidato;
      LEncontrado := True;
      Break;
    end;
  if not LEncontrado then
    Exit(Rechazo(Tr('Ese trabajo no está autorizado para pastree.')));
  LConfig := Config;
  // El proyecto sale siempre del disco: el texto del cliente solo sirve para elegir uno de los del trabajo.
  if not TPastree.ProyectoPedido(LTrabajo.RutaRaiz, LTrabajo.Exclusiones, TPastree.CarpetaGrupos(LConfig.RutaBaseDatos),
    LTrabajo.Nombre, LPedido, LProyecto, LDescripcion, LMotivo) then
    Exit(Rechazo(TPlantillas.Escapar(LMotivo)));
  LHerramienta := HerramientaDe(LConsulta);
  LJson := TJSONObject.Create;
  try
    if LSimbolo <> '' then
      LJson.AddPair('symbol', LSimbolo);
    if LConsulta = 'recompila' then
    begin
      LJson.AddPair('metric', 'recompile');
      LJson.AddPair('limit', TJSONNumber.Create(MaxUnidades));
    end;
    if LConsulta = 'renombrado' then
      LJson.AddPair('new_name', LNuevo);
    if MatchStr(LConsulta, ['llamadores', 'impacto']) then
      LJson.AddPair('depth', TJSONNumber.Create(LProfundidad));
    if MatchStr(LConsulta, ['referencias', 'renombrado', 'formulario']) then
      LJson.AddPair('limit', TJSONNumber.Create(MaxLineas));
    // pastree corre fuera de cualquier cerrojo de la base: la primera vez analiza el proyecto (segundos).
    LResultado := TPastree.Llamar(TPastree.Exe(LConfig.PastreeExe), LProyecto, LHerramienta, LJson.ToJSON,
      LConfig.PastreeTiempoMaxSeg * 1000, LConfig.PastreeVivoMin);
  finally
    LJson.Free;
  end;
  LDebajo := '<h2>' + TPlantillas.Escapar(DescripcionConsulta(LConsulta)) + '</h2><p class="meta">' +
    TrF('Proyecto: %s.', [TPlantillas.Escapar(LDescripcion)]) + '</p>';
  if not LResultado.Correcto then
    LDebajo := LDebajo + '<p class="aviso">' + TPlantillas.Escapar(LResultado.Texto) + '</p>' +
      AvisoDeBiblioteca(LConsulta, LSimbolo, LResultado.Texto, ExtractFilePath(LProyecto), LTrabajo)
  else if LConsulta = 'referencias' then
    LDebajo := LDebajo + TablaDeReferencias(LResultado.Texto, ExtractFilePath(LProyecto), LTrabajo.RutaRaiz)
  else if LConsulta = 'formulario' then
    LDebajo := LDebajo + TablaDeFormulario(LResultado.Texto, ExtractFilePath(LProyecto), LTrabajo.RutaRaiz)
  else if LConsulta = 'recompila' then
    LDebajo := LDebajo + TablaDeRecompilacion(LResultado.Texto, ExtractFilePath(LProyecto), LTrabajo.RutaRaiz)
  else
  begin
    LDebajo := LDebajo + '<pre>' + TPlantillas.Escapar(LResultado.Texto) + '</pre>';
    if LConsulta = 'renombrado' then
      LDebajo := LDebajo + '<p class="meta">' + Tr('No se ha escrito nada: es un plan. Para aplicarlo está ' +
        'tools\pastree-aplicar-renombrado.ps1, que comprueba todas las posiciones antes de escribir. Después, compila y ' +
        'pasa las pruebas: pastree no comprueba colisiones de nombres ni cambia comentarios.') + '</p>';
  end;
  ACodigo := 200;
  Result := Cuerpo(LTrabajo.Nombre, LConsulta, LSimbolo, LNuevo, LProfundidad, LDescripcion, LDebajo);
end;

end.
