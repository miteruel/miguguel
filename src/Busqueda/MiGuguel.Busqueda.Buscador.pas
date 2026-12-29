// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Buscador;

interface

uses
  System.SysUtils,
  MiGuguel.Busqueda.Consulta,
  MiGuguel.Busqueda.Orden;

const
  TamanoPagina = 10;
  LineasPorArchivo = 5;
  LineasAmpliadas = 200;

type
  TLineaEncontrada = record
    Numero: Integer;
    Texto: string;
    /// <summary>Rutina que contiene la línea ('TCliente.Guardar'), o vacío si está fuera de toda rutina.</summary>
    Contexto: string;
  end;

  TArchivoEncontrado = record
    Id: Integer;
    Ruta: string;
    Nombre: string;
    Extension: string;
    Tamano: Int64;
    FechaModificacion: string;
    Raiz: string;
    /// <summary>Resumen de la unidad generado por el modelo (vacío si no hay).</summary>
    Resumen: string;
    /// <summary>Notas del usuario sobre este archivo.</summary>
    NumNotas: Integer;
    Lineas: TArray<TLineaEncontrada>;
    /// <summary>Número total de líneas que coinciden (no solo las mostradas).</summary>
    TotalLineas: Integer;
  end;

  TCarpetaEncontrada = record
    Id: Integer;
    Ruta: string;
    Nombre: string;
    Raiz: string;
    NumArchivos: Integer;
  end;

  /// <summary>Un símbolo del índice (clase, rutina, record...) que cumple los filtros sym: y tipo: de una consulta.</summary>
  TSimboloEncontrado = record
    ArchivoId: Integer;
    Ruta: string;
    Nombre: string;
    /// <summary>unit, clase, record, interfaz, procedure, function, constructor, destructor, property, const o type.</summary>
    Tipo: string;
    Firma: string;
    Linea: Integer;
  end;

  /// <summary>Recuentos de las tres pestañas, para mostrar "(N)" en cada una.</summary>
  TRecuentos = record
    Contenido: Integer;
    Archivos: Integer;
    Carpetas: Integer;
  end;

  /// <summary>
  /// Búsquedas sobre el índice. El SQL se construye con condiciones y parámetros: el texto del usuario
  /// nunca se concatena en la consulta. Cada método toma el lock de la conexión compartida.
  /// Ranking y paginación se hacen en Pascal sobre los ids, porque bm25() no admite agregaciones en SQLite.
  /// </summary>
  TBuscador = class sealed
  public
    /// <summary>AVerArchivo &gt; 0 muestra todas las líneas (hasta LineasAmpliadas) de ese archivo.</summary>
    /// <summary>
    /// AOrden distinto de relevancia carga los metadatos de todos los archivos del ranking y ordena antes de paginar.
    /// </summary>
    class function Contenido(const AConsulta: TConsulta; APagina: Integer; out ATotal: Integer;
      AVerArchivo: Integer = 0; AOrden: TOrdenResultados = orRelevancia): TArray<TArchivoEncontrado>; static;
    /// <summary>
    /// Archivos que usan un identificador («quién llama a X»), con las líneas donde aparece. Los filtros de la consulta
    /// (raiz:, dentro:, ext:...) se aplican. Solo hay datos en archivos indexados con el esquema v5 o posterior.
    /// Un nombre calificado («TBuzon.Leer») busca «Leer» solo en los archivos que nombran también «TBuzon» (ClaseDeUso):
    /// el índice no sabe de tipos, y sin esto salían los Leer de una docena de clases (precisión del 12 % al 89 % en
    /// medir-analizadores, el 2026-11-30, sin perder usos). Se escapa un uso a través de una variable cuyo tipo se declara
    /// en otro archivo, o de una clase hija: para verlo todo, el nombre sin calificar. Por defecto salen también las
    /// líneas donde se declara (la pestaña «Usos» de la web las enseña a propósito); con ASinDeclaraciones, solo los
    /// usos (find_usages), y un archivo que solo la declara no cuenta.
    /// </summary>
    class function Usos(const ANombre: string; const AConsulta: TConsulta; APagina: Integer; out ATotal: Integer;
      AVerArchivo: Integer = 0; ASinDeclaraciones: Boolean = False): TArray<TArchivoEncontrado>; static;
    /// <summary>
    /// Los ACuantos primeros de Usos, sin las declaraciones. Con una sola consulta: con un nombre muy común, pedir varias páginas de
    /// Usos repite en cada una la lista entera (de 1 a 6 segundos).
    /// </summary>
    class function PrimerosUsos(const ANombre: string; const AConsulta: TConsulta; ACuantos: Integer;
      out ATotal: Integer): TArray<TArchivoEncontrado>; static;
    /// <summary>Cuántos archivos daría Usos con ese nombre, esa consulta y ASinDeclaraciones, sin cargarlos.</summary>
    class function ContarUsos(const ANombre: string; const AConsulta: TConsulta;
      ASinDeclaraciones: Boolean = False): Integer; static;
    /// <summary>
    /// El calificador de un nombre de uso: «TBuzon» en «TBuzon.Leer» y en «Unidad.TBuzon.Leer»; vacío si no está
    /// calificado.
    /// </summary>
    class function ClaseDeUso(const ANombre: string): string; static;
    /// <summary>AOrden: relevancia (nombre que coincide primero), o nombre, fecha o tamaño (ORDER BY en SQL).</summary>
    class function Archivos(const AConsulta: TConsulta; APagina: Integer; out ATotal: Integer;
      AOrden: TOrdenResultados = orRelevancia): TArray<TArchivoEncontrado>; static;
    class function Carpetas(const AConsulta: TConsulta; APagina: Integer; out ATotal: Integer): TArray<TCarpetaEncontrada>; static;
    /// <summary>
    /// Símbolos que cumplen a la vez sym: (nombre, admite * y ?) y tipo: (clase, record, function...), con los demás filtros
    /// de ámbito de la consulta (raiz:, dentro:, ext:...). Para las consultas sin texto libre: «la clase llamada X». Ordenados
    /// por nombre y ruta, ATamanoPagina por página. Vacío si la consulta no tiene sym: ni tipo:.
    /// </summary>
    class function Simbolos(const AConsulta: TConsulta; APagina, ATamanoPagina: Integer;
      out ATotal: Integer): TArray<TSimboloEncontrado>; static;
    /// <summary>
    /// Tipo de símbolo del índice para lo que se escribe en tipo:. Acepta los del índice y algunos sinónimos (class, interface,
    /// funcion, procedimiento, propiedad, constante, unidad...). Lo que no reconoce lo devuelve en minúsculas.
    /// </summary>
    class function TipoDeSimbolo(const ATexto: string): string; static;
    /// <summary>True si la consulta busca símbolos (sym: o tipo:) y no tiene texto libre.</summary>
    class function SoloSimbolos(const AConsulta: TConsulta): Boolean; static;
    class function Recuentos(const AConsulta: TConsulta): TRecuentos; static;
    /// <summary>Ids de los archivos que cumplen el texto libre en su contenido, del mejor al peor, sin paginar.</summary>
    class function IdsContenido(const AConsulta: TConsulta): TArray<Integer>; static;
    /// <summary>
    /// True si la última búsqueda de contenido de este hilo usó OR porque con AND no salió nada: la página lo avisa.
    /// </summary>
    class function RespaldoOrUltimo: Boolean; static;
    /// <summary>Datos de esos archivos, con sus líneas coincidentes si el texto libre tiene contenido.</summary>
    class function ArchivosConLineas(const AIds: TArray<Integer>; const AConsulta: TConsulta): TArray<TArchivoEncontrado>; static;
    /// <summary>Rutas de carpetas que contienen el fragmento (autocompletado de "Dentro de la carpeta").</summary>
    class function SugerirCarpetas(const AFragmento: string): TArray<string>; static;
    /// <summary>
    /// Nombres distintos de símbolos y de archivos (sin extensión) que empiezan como el término, para «¿Quisiste decir…?».
    /// Solo mira las dos primeras letras del término y devuelve hasta 500 símbolos y 500 archivos.
    /// </summary>
    class function CandidatosSugerencia(const ATermino: string): TArray<string>; static;
    /// <summary>Ruta de un archivo leída de la BD por id: nunca se acepta una ruta del cliente.</summary>
    class function RutaArchivo(AId: Integer): string; static;
    class function RutaCarpeta(AId: Integer): string; static;
    /// <summary>Texto escapado para HTML con las coincidencias de los términos marcadas con &lt;mark&gt;.</summary>
    class function ResaltarHtml(const ATexto: string; const ATerminos: TArray<TTermino>): string; static;
    class function EscaparHtml(const ATexto: string): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Math,
  System.StrUtils,
  System.Variants,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Rutas;

type
  /// <summary>Una condición SQL con sus parámetros posicionales (en el orden de los '?').</summary>
  TCondicion = record
    Sql: string;
    Valores: TArray<Variant>;
  end;

  /// <summary>Acumula condiciones unidas por AND y los valores que les corresponden, en orden.</summary>
  TCondiciones = class sealed
  strict private
    FSql: TList<string>;
    FValores: TList<Variant>;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Agregar(const ACondicion: TCondicion);
    function EstaVacia: Boolean;
    function Where: string;
    function Valores: TArray<Variant>;
  end;

  /// <summary>Un archivo con su relevancia (bm25: cuanto más bajo, mejor).</summary>
  TRelevancia = record
    Id: Integer;
    Valor: Double;
  end;

/// <summary>Lista "1,2,3" para IN (...): solo se usan enteros, nunca texto del usuario.</summary>
function IdsComoLista(const AIds: TArray<Integer>): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to Integer(Length(AIds)) - 1 do
  begin
    if I > 0 then
      Result := Result + ',';
    Result := Result + IntToStr(AIds[I]);
  end;
end;

function Cond(const ASql: string; const AValores: array of Variant): TCondicion;
var
  I: Integer;
begin
  Result.Sql := ASql;
  SetLength(Result.Valores, Length(AValores));
  for I := 0 to Integer(Length(AValores)) - 1 do
    Result.Valores[I] := AValores[I];
end;

/// <summary>Une condiciones con OR entre paréntesis.</summary>
function CondOr(const ACondiciones: TArray<TCondicion>): TCondicion;
var
  LSql: string;
  LValores: TList<Variant>;
  LCondicion: TCondicion;
  LValor: Variant;
begin
  LSql := '';
  LValores := TList<Variant>.Create;
  try
    for LCondicion in ACondiciones do
    begin
      if LSql <> '' then
        LSql := LSql + ' OR ';
      LSql := LSql + LCondicion.Sql;
      for LValor in LCondicion.Valores do
        LValores.Add(LValor);
    end;
    Result.Sql := '(' + LSql + ')';
    Result.Valores := LValores.ToArray;
  finally
    LValores.Free;
  end;
end;

function CondNo(const ACondicion: TCondicion): TCondicion;
begin
  Result.Sql := 'NOT ' + ACondicion.Sql;
  Result.Valores := ACondicion.Valores;
end;

function Concatenar(const A, B: TArray<Variant>): TArray<Variant>;
var
  LLista: TList<Variant>;
  LValor: Variant;
begin
  LLista := TList<Variant>.Create;
  try
    for LValor in A do
      LLista.Add(LValor);
    for LValor in B do
      LLista.Add(LValor);
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

{ TCondiciones }

constructor TCondiciones.Create;
begin
  inherited Create;
  FSql := TList<string>.Create;
  FValores := TList<Variant>.Create;
end;

destructor TCondiciones.Destroy;
begin
  FValores.Free;
  FSql.Free;
  inherited;
end;

procedure TCondiciones.Agregar(const ACondicion: TCondicion);
var
  LValor: Variant;
begin
  FSql.Add(ACondicion.Sql);
  for LValor in ACondicion.Valores do
    FValores.Add(LValor);
end;

function TCondiciones.EstaVacia: Boolean;
begin
  Result := FSql.Count = 0;
end;

function TCondiciones.Where: string;
var
  LSql: string;
begin
  Result := '';
  for LSql in FSql.ToArray do
  begin
    if Result <> '' then
      Result := Result + ' AND ';
    Result := Result + LSql;
  end;
  if Result <> '' then
    Result := ' WHERE ' + Result;
end;

function TCondiciones.Valores: TArray<Variant>;
begin
  Result := FValores.ToArray;
end;

{ Patrones y texto }

const
  // Escape de LIKE. No es '\' porque las rutas usan '\' como separador.
  EscapeLike = '~';
  // Bonus de relevancia (bm25) para un archivo que define un símbolo igual a un término.
  BonusSimbolo = 5;
  /// <summary>Bonus cuando un término es un segmento del nombre del archivo (el nombre se parte por puntos).</summary>
  BonusNombre = 5;
  ClausulaEscape = ' ESCAPE ''' + EscapeLike + '''';

function EscaparLike(const ATexto: string): string;
begin
  Result := StringReplace(ATexto, EscapeLike, EscapeLike + EscapeLike, [rfReplaceAll]);
  Result := StringReplace(Result, '%', EscapeLike + '%', [rfReplaceAll]);
  Result := StringReplace(Result, '_', EscapeLike + '_', [rfReplaceAll]);
end;

/// <summary>
/// Patrón LIKE a partir de un texto con comodines * y ?. Con AEnvolver y sin comodines busca subcadena;
/// sin AEnvolver busca exacto. Con comodines, se usan tal cual.
/// </summary>
function PatronLike(const ATexto: string; AEnvolver: Boolean): string;
var
  LTieneComodin: Boolean;
begin
  LTieneComodin := (Pos('*', ATexto) > 0) or (Pos('?', ATexto) > 0);
  Result := EscaparLike(LowerCase(ATexto));
  Result := StringReplace(Result, '*', '%', [rfReplaceAll]);
  Result := StringReplace(Result, '?', '_', [rfReplaceAll]);
  if AEnvolver and not LTieneComodin then
    Result := '%' + Result + '%';
end;

/// <summary>Término entre comillas para FTS5, con las comillas internas duplicadas.</summary>
function EscaparFts(const ATexto: string): string;
begin
  Result := '"' + StringReplace(ATexto, '"', '""', [rfReplaceAll]) + '"';
end;

/// <summary>Palabras vacías del castellano: solas no buscan nada útil, así que no cuentan en una frase.</summary>
function EsPalabraVacia(const ATexto: string): Boolean;
const
  PalabrasVacias: array[0..23] of string = ('a', 'al', 'con', 'de', 'del', 'e', 'el', 'en', 'es', 'la', 'las', 'lo', 'los',
    'o', 'para', 'por', 'que', 'se', 'su', 'sus', 'un', 'una', 'unas', 'unos');
var
  LTexto, LPalabra: string;
begin
  LTexto := LowerCase(Trim(ATexto));
  Result := False;
  for LPalabra in PalabrasVacias do
    if LPalabra = LTexto then
      Exit(True);
end;

/// <summary>True si el texto es un segmento completo del nombre: «Migraciones» en «MiGuguel.Datos.Migraciones.pas».</summary>
function EsSegmentoDelNombre(const ANombre, ATexto: string): Boolean;
var
  LSegmento, LTexto: string;
begin
  LTexto := LowerCase(Trim(ATexto));
  Result := False;
  for LSegmento in LowerCase(ANombre).Split(['.']) do
    if LSegmento = LTexto then
      Exit(True);
end;

/// <summary>Un grupo de un solo término que es una palabra vacía.</summary>
function EsPalabraVaciaSola(const AGrupo: TArray<TTermino>): Boolean;
begin
  Result := (Length(AGrupo) = 1) and (AGrupo[0].Tipo = ttPalabra) and EsPalabraVacia(AGrupo[0].Texto);
end;

/// <summary>True si hay algún grupo con contenido (no solo palabras vacías).</summary>
function HayGrupoConContenido(const AConsulta: TConsulta): Boolean;
var
  LGrupo: TArray<TTermino>;
begin
  Result := False;
  for LGrupo in AConsulta.Positivos do
    if not EsPalabraVaciaSola(LGrupo) then
      Exit(True);
end;

function ExpresionFtsModo(const AConsulta: TConsulta; AOr: Boolean): string;
var
  LGrupo: TArray<TTermino>;
  LTermino: TTermino;
  LPositivos, LNegativos, LGrupoTexto: string;
  LHayContenido: Boolean;

  function TerminoFts(const ATermino: TTermino): string;
  begin
    Result := EscaparFts(ATermino.Texto);
    if ATermino.Tipo = ttPrefijo then
      Result := Result + '*';
  end;

begin
  LPositivos := '';
  LHayContenido := HayGrupoConContenido(AConsulta);
  for LGrupo in AConsulta.Positivos do
  begin
    // Una palabra vacía sola (de, la...) no aporta si hay otros términos con contenido: se salta.
    if LHayContenido and EsPalabraVaciaSola(LGrupo) then
      Continue;
    LGrupoTexto := '';
    for LTermino in LGrupo do
    begin
      if LGrupoTexto <> '' then
        LGrupoTexto := LGrupoTexto + ' OR ';
      LGrupoTexto := LGrupoTexto + TerminoFts(LTermino);
    end;
    if Length(LGrupo) > 1 then
      LGrupoTexto := '(' + LGrupoTexto + ')';
    if LPositivos <> '' then
    begin
      // Entre grupos: AND (todas las palabras en la misma línea) salvo que se pida OR (cualquiera de ellas).
      if AOr then
        LPositivos := LPositivos + ' OR '
      else
        LPositivos := LPositivos + ' ';
    end;
    LPositivos := LPositivos + LGrupoTexto;
  end;

  // FTS5 no admite una búsqueda solo de exclusiones: sin términos positivos no hay resultados.
  if LPositivos = '' then
    Exit('');

  LNegativos := '';
  for LTermino in AConsulta.Negativos do
  begin
    if LNegativos <> '' then
      LNegativos := LNegativos + ' OR ';
    LNegativos := LNegativos + TerminoFts(LTermino);
  end;
  if LNegativos = '' then
    Result := LPositivos
  else
    Result := '(' + LPositivos + ') NOT (' + LNegativos + ')';
end;

function ExpresionFts(const AConsulta: TConsulta): string;
begin
  Result := ExpresionFtsModo(AConsulta, False);
end;

/// <summary>
/// El nombre de AAlias en minúsculas, sacado del final de su ruta: LOWER() de SQLite no baja las letras con tilde («Índice»).
/// </summary>
function NombreMinusculas(const AAlias: string): string;
begin
  Result := Format('substr(%0:s.ruta_minusculas, length(%0:s.ruta_minusculas) - length(%0:s.nombre) + 1)', [AAlias]);
end;

/// <summary>Ámbito por ruta: la carpeta y todo lo de debajo; 'bb' no entra con 'b'.</summary>
function CondDentro(const AColumna, ACarpeta: string): TCondicion;
var
  LRuta: string;
begin
  try
    LRuta := TRutas.Minusculas(TRutas.Normalizar(ACarpeta));
  except
    LRuta := TRutas.Minusculas(ACarpeta);
  end;
  if LRuta.EndsWith('\') and (Length(LRuta) > 3) then
    LRuta := LRuta.Substring(0, Length(LRuta) - 1);
  if LRuta.EndsWith('\') then
    Result := Cond('substr(' + AColumna + ', 1, ?) = ?', [Length(LRuta), LRuta])
  else
    Result := Cond('(' + AColumna + ' = ? OR substr(' + AColumna + ', 1, ?) = ?)',
      [LRuta, Length(LRuta) + 1, LRuta + '\']);
end;

/// <summary>El archivo (alias a) tiene un símbolo que cumple sym: y tipo: de la consulta, los dos sobre el mismo símbolo.</summary>
function CondSimbolo(const AConsulta: TConsulta): TCondicion;
var
  LSql: string;
  LValores: TList<Variant>;
begin
  LSql := 'EXISTS (SELECT 1 FROM simbolos s WHERE s.archivo_id = a.id';
  LValores := TList<Variant>.Create;
  try
    if AConsulta.Sym <> '' then
    begin
      LSql := LSql + ' AND s.nombre_minusculas LIKE ?' + ClausulaEscape;
      LValores.Add(PatronLike(AConsulta.Sym, False));
    end;
    if AConsulta.Tipo <> '' then
    begin
      LSql := LSql + ' AND s.tipo = ?';
      LValores.Add(TBuscador.TipoDeSimbolo(AConsulta.Tipo));
    end;
    Result := Cond(LSql + ')', LValores.ToArray);
  finally
    LValores.Free;
  end;
end;

/// <summary>Filtros de ámbito y de nombre para archivos (alias a) o carpetas (alias c).</summary>
procedure AgregarFiltros(ACondiciones: TCondiciones; const AConsulta: TConsulta; AEsCarpeta: Boolean);
var
  LAlias: string;
begin
  if AEsCarpeta then
    LAlias := 'c'
  else
    LAlias := 'a';

  // Los trabajos ocultos no salen en las búsquedas generales. Si la consulta nombra el trabajo (root o raiz:), ese sí: quien
  // lo pide por su nombre sabe que existe, igual que estado_indice o resumen_carpeta, que ya lo atendían. Antes un trabajo
  // oculto daba 0 resultados también con su root, sin decir por qué.
  if AConsulta.Raiz <> '' then
    ACondiciones.Agregar(Cond(LAlias + '.trabajo_id IN (SELECT id FROM trabajos WHERE nombre = ? COLLATE NOCASE)',
      [AConsulta.Raiz]))
  else
    ACondiciones.Agregar(Cond(CondicionTrabajoVisible(LAlias + '.trabajo_id'), []));
  if AConsulta.Dentro <> '' then
    ACondiciones.Agregar(CondDentro(LAlias + '.ruta_minusculas', AConsulta.Dentro));
  if AConsulta.Path <> '' then
    ACondiciones.Agregar(Cond(LAlias + '.ruta_minusculas LIKE ?' + ClausulaEscape, [PatronLike(TRutas.Minusculas(AConsulta.Path), True)]));

  if AEsCarpeta then
  begin
    if AConsulta.Carpeta <> '' then
      ACondiciones.Agregar(Cond(NombreMinusculas('c') + ' LIKE ?' + ClausulaEscape,
        [PatronLike(TRutas.Minusculas(AConsulta.Carpeta), True)]));
    Exit;
  end;

  // Fechas y tamaños: el texto de fecha tiene el formato de fecha_modificacion; los enteros van literales.
  if AConsulta.FechaDesde <> '' then
    ACondiciones.Agregar(Cond('a.fecha_modificacion >= ?', [AConsulta.FechaDesde]));
  if AConsulta.FechaHastaExclusiva <> '' then
    ACondiciones.Agregar(Cond('a.fecha_modificacion < ?', [AConsulta.FechaHastaExclusiva]));
  if AConsulta.TamanoMinimo > 0 then
    ACondiciones.Agregar(Cond('a.tamano >= ' + IntToStr(AConsulta.TamanoMinimo), []));
  if AConsulta.TamanoMaximoExclusivo > 0 then
    ACondiciones.Agregar(Cond('a.tamano < ' + IntToStr(AConsulta.TamanoMaximoExclusivo), []));
  if AConsulta.Ext <> '' then
    ACondiciones.Agregar(Cond('a.extension = ?', [AConsulta.Ext]));
  if AConsulta.Archivo <> '' then
    ACondiciones.Agregar(Cond(NombreMinusculas('a') + ' LIKE ?' + ClausulaEscape,
      [PatronLike(TRutas.Minusculas(AConsulta.Archivo), True)]));
  // Carpeta de archivos: su ruta contiene \nombre\ en algún nivel.
  if AConsulta.Carpeta <> '' then
    ACondiciones.Agregar(Cond('a.ruta_minusculas LIKE ?' + ClausulaEscape,
      ['%\' + PatronLike(TRutas.Minusculas(AConsulta.Carpeta), False) + '\%']));
  // sym: y tipo: juntos se refieren al mismo símbolo («la clase llamada X»); cada uno solo, a cualquier símbolo del archivo.
  if (AConsulta.Sym <> '') or (AConsulta.Tipo <> '') then
    ACondiciones.Agregar(CondSimbolo(AConsulta));
end;

/// <summary>Un término sobre el nombre de archivo o carpeta.</summary>
function CondNombre(const ATermino: TTermino; AEsCarpeta: Boolean): TCondicion;
var
  LTipo, LId, LNombre: string;
begin
  if AEsCarpeta then
  begin
    LTipo := 'carpeta';
    LId := 'c.id';
    LNombre := 'c.nombre';
  end
  else
  begin
    LTipo := 'archivo';
    LId := 'a.id';
    LNombre := 'a.nombre';
  end;
  // El trigram necesita 3 caracteres: con menos se busca subcadena con LIKE.
  if Length(ATermino.Texto) >= 3 then
    Result := Cond(LId + ' IN (SELECT ref_id FROM nombres_fts WHERE tipo = ''' + LTipo +
      ''' AND nombres_fts MATCH ?)', [EscaparFts(ATermino.Texto)])
  else
    Result := Cond('LOWER(' + LNombre + ') LIKE ?' + ClausulaEscape,
      ['%' + EscaparLike(LowerCase(ATermino.Texto)) + '%']);
end;

/// <summary>Términos libres sobre nombres: cada elemento es AND, sus alternativas OR, y los negativos NOT.</summary>
procedure AgregarNombres(ACondiciones: TCondiciones; const AConsulta: TConsulta; AEsCarpeta: Boolean);
var
  LGrupo: TArray<TTermino>;
  LCondiciones: TArray<TCondicion>;
  LTermino: TTermino;
  I: Integer;
begin
  for LGrupo in AConsulta.Positivos do
  begin
    SetLength(LCondiciones, Length(LGrupo));
    for I := 0 to Integer(Length(LGrupo)) - 1 do
      LCondiciones[I] := CondNombre(LGrupo[I], AEsCarpeta);
    if Length(LCondiciones) = 1 then
      ACondiciones.Agregar(LCondiciones[0])
    else
      ACondiciones.Agregar(CondOr(LCondiciones));
  end;
  for LTermino in AConsulta.Negativos do
    ACondiciones.Agregar(CondNo(CondNombre(LTermino, AEsCarpeta)));
end;

/// <summary>
/// Clase de relevancia de nombre para el primer término: 0 exacto, 1 prefijo, 2 resto. Sin términos, todo es 0.
/// Se usa en una subconsulta, no en el ORDER BY: FireDAC no enlaza bien parámetros en ORDER BY junto a LIMIT.
/// </summary>
function RangoNombre(const AConsulta: TConsulta; AEsCarpeta: Boolean; out AValores: TArray<Variant>): string;
var
  LTerminos: TArray<TTermino>;
  LColumna, LTexto: string;
begin
  if AEsCarpeta then
    LColumna := 'c.nombre'
  else
    LColumna := 'a.nombre';
  LTerminos := AConsulta.TerminosLibres;
  if Length(LTerminos) = 0 then
  begin
    SetLength(AValores, 0);
    Exit('0');
  end;
  LTexto := LowerCase(LTerminos[0].Texto);
  SetLength(AValores, 2);
  AValores[0] := LTexto;
  AValores[1] := EscaparLike(LTexto) + '%';
  Result := 'CASE WHEN LOWER(' + LColumna + ') = ? THEN 0 WHEN LOWER(' + LColumna + ')' +
    ' LIKE ?' + ClausulaEscape + ' THEN 1 ELSE 2 END';
end;

/// <summary>
/// Una página de ids de archivos (o carpetas) que cumplen nombre y filtros, en orden de relevancia de nombre.
/// El conteo y la paginación van en SQL (LIMIT y OFFSET literales): no se cargan todos los ids.
/// </summary>
function IdsPorNombre(const AConsulta: TConsulta; AEsCarpeta: Boolean; APagina: Integer; AOrden: TOrdenResultados;
  out ATotal: Integer): TArray<Integer>;
var
  LCondiciones: TCondiciones;
  LRango: string;
  LValoresRango: TArray<Variant>;
  LConsulta, LPagina: TFDQuery;
  LLista: TList<Integer>;
  LTabla, LColumnaId, LColumnaNombre, LColumnasExtra, LOrdenSql: string;
begin
  Result := nil;
  ATotal := 0;
  LCondiciones := TCondiciones.Create;
  try
    AgregarNombres(LCondiciones, AConsulta, AEsCarpeta);
    AgregarFiltros(LCondiciones, AConsulta, AEsCarpeta);
    // Sin ningún criterio no se listan todos los archivos del índice.
    if LCondiciones.EstaVacia then
      Exit;

    if AEsCarpeta then
    begin
      LTabla := 'carpetas c';
      LColumnaId := 'c.id';
      LColumnaNombre := 'c.nombre';
    end
    else
    begin
      LTabla := 'archivos a';
      LColumnaId := 'a.id';
      LColumnaNombre := 'a.nombre';
    end;
    LRango := RangoNombre(AConsulta, AEsCarpeta, LValoresRango);

    // Orden de la página. Las columnas de orden van fijas en SQL: nunca texto del cliente.
    LColumnasExtra := '';
    LOrdenSql := 'x.rango, LENGTH(x.nombre), x.nombre';
    if not AEsCarpeta then
    begin
      LColumnasExtra := ', a.fecha_modificacion AS fecha, a.tamano AS tamano';
      case AOrden of
        orNombre: LOrdenSql := 'LOWER(x.nombre), x.id';
        orFecha: LOrdenSql := 'x.fecha DESC, x.id';
        orTamano: LOrdenSql := 'x.tamano DESC, x.id';
      end;
    end;

    // Dos objetos de consulta: el conteo y la página tienen distinto SQL y distinto número de parámetros.
    LConsulta := TFDQuery.Create(nil);
    LPagina := TFDQuery.Create(nil);
    LLista := TList<Integer>.Create;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT COUNT(*) FROM ' + LTabla + LCondiciones.Where, LCondiciones.Valores);
      ATotal := Integer(LConsulta.Fields[0].AsLargeInt);
      LConsulta.Close;

      if (APagina >= 1) and ((APagina - 1) * TamanoPagina < ATotal) then
      begin
        // Clasificación en la subconsulta; fuera, orden por clase, después nombre más corto y alfabético.
        // A igual clase, el nombre más corto primero: 'uCliente' antes que 'uClienteVipExtendido'.
        LPagina.Connection := TFabricaConexiones.Conexion;
        LPagina.Open('SELECT x.id FROM (SELECT ' + LColumnaId + ' AS id, ' + LColumnaNombre + ' AS nombre, ' +
          LRango + ' AS rango' + LColumnasExtra + ' FROM ' + LTabla + LCondiciones.Where + ') x ORDER BY ' + LOrdenSql +
          ' LIMIT ' + IntToStr(TamanoPagina) + ' OFFSET ' + IntToStr((APagina - 1) * TamanoPagina),
          Concatenar(LValoresRango, LCondiciones.Valores));
        while not LPagina.Eof do
        begin
          LLista.Add(LPagina.Fields[0].AsInteger);
          LPagina.Next;
        end;
        LPagina.Close;
      end;
      Result := LLista.ToArray;
    finally
      LLista.Free;
      LPagina.Free;
      LConsulta.Free;
    end;
  finally
    LCondiciones.Free;
  end;
end;

/// <summary>Archivos que cumplen el texto libre en su contenido, con su mejor bm25, del mejor al peor.</summary>
function ArchivosPorContenido(const AConsulta: TConsulta; const AExpresion: string): TArray<TRelevancia>;
var
  LCondiciones: TCondiciones;
  LConsulta: TFDQuery;
  LMejor: TDictionary<Integer, Double>;
  LId: Integer;
  LValor: Double;
  LLista: TList<TRelevancia>;
  LRelevancia: TRelevancia;
  LSql: string;
  LTermino: TTermino;
begin
  Result := nil;
  LCondiciones := TCondiciones.Create;
  LMejor := TDictionary<Integer, Double>.Create;
  try
    AgregarFiltros(LCondiciones, AConsulta, False);
    // Dos pasos: primero las líneas (con bm25, sin agregar), después el mejor valor por archivo en Pascal.
    LSql := 'SELECT lineas_fts.archivo_id, bm25(lineas_fts) FROM lineas_fts WHERE lineas_fts MATCH ?' +
      ' AND lineas_fts.archivo_id IN (SELECT a.id FROM archivos a' + LCondiciones.Where + ')';
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open(LSql, Concatenar([AExpresion], LCondiciones.Valores));
      while not LConsulta.Eof do
      begin
        LId := LConsulta.Fields[0].AsInteger;
        LValor := LConsulta.Fields[1].AsFloat;
        if (not LMejor.ContainsKey(LId)) or (LValor < LMejor[LId]) then
          LMejor.AddOrSetValue(LId, LValor);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;

    // Bonus: un archivo que define un símbolo igual a un término gana relevancia (bm25 más bajo = mejor).
    for LTermino in AConsulta.TerminosLibres do
      if LTermino.Tipo = ttPalabra then
      begin
        LConsulta := TFDQuery.Create(nil);
        try
          LConsulta.Connection := TFabricaConexiones.Conexion;
          LConsulta.Open('SELECT DISTINCT archivo_id FROM simbolos WHERE nombre_minusculas = ?',
            [LowerCase(LTermino.Texto)]);
          while not LConsulta.Eof do
          begin
            LId := LConsulta.Fields[0].AsInteger;
            if LMejor.TryGetValue(LId, LValor) then
              LMejor[LId] := LValor - BonusSimbolo;
            LConsulta.Next;
          end;
          LConsulta.Close;
        finally
          LConsulta.Free;
        end;
      end;

    // Bonus: un término que es un segmento del nombre del archivo (Migraciones en MiGuguel.Datos.Migraciones.pas).
    for LTermino in AConsulta.TerminosLibres do
      if (LTermino.Tipo = ttPalabra) and not EsPalabraVacia(LTermino.Texto) then
      begin
        LConsulta := TFDQuery.Create(nil);
        try
          LConsulta.Connection := TFabricaConexiones.Conexion;
          LConsulta.Open('SELECT id, nombre FROM archivos WHERE instr(LOWER(nombre), ?) > 0',
            [LowerCase(LTermino.Texto)]);
          while not LConsulta.Eof do
          begin
            LId := LConsulta.Fields[0].AsInteger;
            if EsSegmentoDelNombre(LConsulta.Fields[1].AsString, LTermino.Texto) and LMejor.TryGetValue(LId, LValor) then
              LMejor[LId] := LValor - BonusNombre;
            LConsulta.Next;
          end;
          LConsulta.Close;
        finally
          LConsulta.Free;
        end;
      end;
    LLista := TList<TRelevancia>.Create;
    try
      for LId in LMejor.Keys do
      begin
        LRelevancia.Id := LId;
        LRelevancia.Valor := LMejor[LId];
        LLista.Add(LRelevancia);
      end;
      LLista.Sort(TComparer<TRelevancia>.Construct(
        function(const A, B: TRelevancia): Integer
        begin
          Result := CompareValue(A.Valor, B.Valor);
          if Result = 0 then
            Result := CompareValue(A.Id, B.Id);
        end));
      Result := LLista.ToArray;
    finally
      LLista.Free;
    end;
  finally
    LMejor.Free;
    LCondiciones.Free;
  end;
end;

/// <summary>
/// Número de archivos que cumplen el texto libre y los filtros. Es un COUNT(DISTINCT) en SQL: no calcula
/// bm25 ni carga ids, así que el recuento de la pestaña es barato aunque haya muchas coincidencias.
/// </summary>
function ContarContenido(const AConsulta: TConsulta; const AExpresion: string): Integer;
var
  LCondiciones: TCondiciones;
  LConsulta: TFDQuery;
begin
  LCondiciones := TCondiciones.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    AgregarFiltros(LCondiciones, AConsulta, False);
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT COUNT(DISTINCT lineas_fts.archivo_id) FROM lineas_fts WHERE lineas_fts MATCH ?' +
      ' AND lineas_fts.archivo_id IN (SELECT a.id FROM archivos a' + LCondiciones.Where + ')',
      Concatenar([AExpresion], LCondiciones.Valores));
    Result := Integer(LConsulta.Fields[0].AsLargeInt);
    LConsulta.Close;
  finally
    LConsulta.Free;
    LCondiciones.Free;
  end;
end;

/// <summary>Datos de los archivos indicados, en el mismo orden que los ids.</summary>
function CargarArchivos(const AIds: TArray<Integer>): TArray<TArchivoEncontrado>;
var
  LConsulta: TFDQuery;
  LPorId: TDictionary<Integer, TArchivoEncontrado>;
  LArchivo: TArchivoEncontrado;
  LId: Integer;
  LLista: TList<TArchivoEncontrado>;
begin
  Result := nil;
  if Length(AIds) = 0 then
    Exit;
  LPorId := TDictionary<Integer, TArchivoEncontrado>.Create;
  LLista := TList<TArchivoEncontrado>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT a.id, a.ruta, a.nombre, a.extension, a.tamano, a.fecha_modificacion, t.ruta_raiz, ' +
      'COALESCE(r.texto, ''''), (SELECT COUNT(*) FROM notas n WHERE n.ruta_minusculas = a.ruta_minusculas) FROM archivos a JOIN trabajos t ON t.id = a.trabajo_id ' +
      'LEFT JOIN resumenes r ON r.archivo_id = a.id WHERE a.id IN (' + IdsComoLista(AIds) + ')');
    while not LConsulta.Eof do
    begin
      LArchivo := Default(TArchivoEncontrado);
      LArchivo.Id := LConsulta.Fields[0].AsInteger;
      LArchivo.Ruta := LConsulta.Fields[1].AsString;
      LArchivo.Nombre := LConsulta.Fields[2].AsString;
      LArchivo.Extension := LConsulta.Fields[3].AsString;
      LArchivo.Tamano := LConsulta.Fields[4].AsLargeInt;
      LArchivo.FechaModificacion := LConsulta.Fields[5].AsString;
      LArchivo.Raiz := LConsulta.Fields[6].AsString;
      LArchivo.Resumen := LConsulta.Fields[7].AsString;
      LArchivo.NumNotas := LConsulta.Fields[8].AsInteger;
      LPorId.AddOrSetValue(LArchivo.Id, LArchivo);
      LConsulta.Next;
    end;
    LConsulta.Close;
    for LId in AIds do
      if LPorId.TryGetValue(LId, LArchivo) then
        LLista.Add(LArchivo);
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
    LPorId.Free;
  end;
end;

type
  /// <summary>Una rutina de un archivo: su nombre completo y el rango de líneas que ocupa.</summary>
  TRutinaDeArchivo = record
    Nombre: string;
    Inicio: Integer;
    Fin: Integer;
  end;

/// <summary>
/// Rellena el Contexto de cada línea encontrada con la rutina que la contiene. Una sola consulta para todos
/// los archivos de la página. Si dos rutinas contienen la línea, gana la que empieza más tarde (la más interna).
/// </summary>
procedure CargarContextos(const AIds: TArray<Integer>; var AArchivos: TArray<TArchivoEncontrado>);
var
  LConsulta: TFDQuery;
  LRutinas: TDictionary<Integer, TList<TRutinaDeArchivo>>;
  LLista: TList<TRutinaDeArchivo>;
  LRutina, LMejor: TRutinaDeArchivo;
  LPadre: string;
  LId, I, J: Integer;
  LEncontrada: Boolean;
begin
  if Length(AIds) = 0 then
    Exit;
  LRutinas := TDictionary<Integer, TList<TRutinaDeArchivo>>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT archivo_id, nombre, padre, linea_inicio, linea_fin FROM simbolos ' +
      'WHERE archivo_id IN (' + IdsComoLista(AIds) + ') ' +
      'AND tipo IN (''procedure'', ''function'', ''constructor'', ''destructor'') ORDER BY archivo_id, linea_inicio');
    while not LConsulta.Eof do
    begin
      LId := LConsulta.Fields[0].AsInteger;
      LPadre := LConsulta.Fields[2].AsString;
      if LPadre <> '' then
        LRutina.Nombre := LPadre + '.' + LConsulta.Fields[1].AsString
      else
        LRutina.Nombre := LConsulta.Fields[1].AsString;
      LRutina.Inicio := LConsulta.Fields[3].AsInteger;
      LRutina.Fin := LConsulta.Fields[4].AsInteger;
      if not LRutinas.TryGetValue(LId, LLista) then
      begin
        LLista := TList<TRutinaDeArchivo>.Create;
        LRutinas.Add(LId, LLista);
      end;
      LLista.Add(LRutina);
      LConsulta.Next;
    end;
    LConsulta.Close;

    for I := 0 to Integer(Length(AArchivos)) - 1 do
    begin
      if not LRutinas.TryGetValue(AArchivos[I].Id, LLista) then
        Continue;
      for J := 0 to Integer(Length(AArchivos[I].Lineas)) - 1 do
      begin
        LEncontrada := False;
        for LRutina in LLista do
          if (AArchivos[I].Lineas[J].Numero >= LRutina.Inicio) and (AArchivos[I].Lineas[J].Numero <= LRutina.Fin) and
            ((not LEncontrada) or (LRutina.Inicio > LMejor.Inicio)) then
          begin
            LMejor := LRutina;
            LEncontrada := True;
          end;
        if LEncontrada then
          AArchivos[I].Lineas[J].Contexto := LMejor.Nombre;
      end;
    end;
  finally
    for LLista in LRutinas.Values do
      LLista.Free;
    LRutinas.Free;
    LConsulta.Free;
  end;
end;

/// <summary>
/// Líneas que cumplen la expresión por archivo: LineasPorArchivo como máximo, o LineasAmpliadas
/// para el archivo que el usuario ha pedido ver completo. Cuenta también el total de coincidencias.
/// </summary>
procedure CargarLineas(const AIds: TArray<Integer>; const AExpresion: string; var AArchivos: TArray<TArchivoEncontrado>;
  AVerArchivo: Integer);
var
  LConsulta: TFDQuery;
  LPorArchivo: TDictionary<Integer, TList<TLineaEncontrada>>;
  LTotales: TDictionary<Integer, Integer>;
  LLista: TList<TLineaEncontrada>;
  LLinea: TLineaEncontrada;
  LId, LLimite, LTotal: Integer;
  I: Integer;
begin
  if Length(AIds) = 0 then
    Exit;
  LPorArchivo := TDictionary<Integer, TList<TLineaEncontrada>>.Create;
  LTotales := TDictionary<Integer, Integer>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT archivo_id, num_linea, texto FROM lineas_fts WHERE lineas_fts MATCH ?' +
      ' AND archivo_id IN (' + IdsComoLista(AIds) + ') ORDER BY archivo_id, num_linea', [AExpresion]);
    while not LConsulta.Eof do
    begin
      LId := LConsulta.Fields[0].AsInteger;
      if LTotales.TryGetValue(LId, LTotal) then
        LTotales[LId] := LTotal + 1
      else
        LTotales.Add(LId, 1);
      if not LPorArchivo.TryGetValue(LId, LLista) then
      begin
        LLista := TList<TLineaEncontrada>.Create;
        LPorArchivo.Add(LId, LLista);
      end;
      if LId = AVerArchivo then
        LLimite := LineasAmpliadas
      else
        LLimite := LineasPorArchivo;
      if LLista.Count < LLimite then
      begin
        LLinea.Numero := LConsulta.Fields[1].AsInteger;
        LLinea.Texto := LConsulta.Fields[2].AsString;
        LLista.Add(LLinea);
      end;
      LConsulta.Next;
    end;
    LConsulta.Close;

    for I := 0 to Integer(Length(AArchivos)) - 1 do
    begin
      if LPorArchivo.TryGetValue(AArchivos[I].Id, LLista) then
        AArchivos[I].Lineas := LLista.ToArray;
      if LTotales.TryGetValue(AArchivos[I].Id, LTotal) then
        AArchivos[I].TotalLineas := LTotal;
    end;
    CargarContextos(AIds, AArchivos);
  finally
    for LLista in LPorArchivo.Values do
      LLista.Free;
    LPorArchivo.Free;
    LTotales.Free;
    LConsulta.Free;
  end;
end;
/// <summary>Página de un array de ids (pagina empieza en 1).</summary>
function Pagina(const AIds: TArray<Integer>; APagina: Integer): TArray<Integer>;
var
  LInicio, LCuenta: Integer;
begin
  LInicio := (APagina - 1) * TamanoPagina;
  if (LInicio < 0) or (LInicio >= Integer(Length(AIds))) then
    Exit(nil);
  LCuenta := Min(TamanoPagina, Integer(Length(AIds)) - LInicio);
  Result := Copy(AIds, LInicio, LCuenta);
end;

function IdsDeRelevancia(const ARelevancias: TArray<TRelevancia>): TArray<Integer>;
var
  I: Integer;
begin
  SetLength(Result, Length(ARelevancias));
  for I := 0 to Integer(Length(ARelevancias)) - 1 do
    Result[I] := ARelevancias[I].Id;
end;

/// <summary>
/// Nombre, fecha y tamaño de los archivos indicados, para ordenar. Una consulta por tramo de 500 ids (IN con enteros
/// literales). El llamador libera el diccionario. Hay que tener el lock tomado.
/// </summary>
function MetadatosDeArchivos(const AIds: TArray<Integer>): TMetadatosOrden;
const
  TamanoTramo = 500;
var
  LInicio, LCuenta: Integer;
  LTramo: TArray<Integer>;
  LConsulta: TFDQuery;
  LMetadato: TMetadatoOrden;
  LMetadatos: TMetadatosOrden;
begin
  LMetadatos := TMetadatosOrden.Create;
  try
    LInicio := 0;
    while LInicio < Integer(Length(AIds)) do
    begin
      LCuenta := Min(TamanoTramo, Integer(Length(AIds)) - LInicio);
      LTramo := Copy(AIds, LInicio, LCuenta);
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LConsulta.Open('SELECT id, nombre, fecha_modificacion, tamano FROM archivos WHERE id IN (' +
          IdsComoLista(LTramo) + ')');
        while not LConsulta.Eof do
        begin
          LMetadato.Nombre := LConsulta.Fields[1].AsString;
          LMetadato.FechaModificacion := LConsulta.Fields[2].AsString;
          LMetadato.Tamano := LConsulta.Fields[3].AsLargeInt;
          LMetadatos.AddOrSetValue(LConsulta.Fields[0].AsInteger, LMetadato);
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
      Inc(LInicio, LCuenta);
    end;
  except
    LMetadatos.Free;
    raise;
  end;
  Result := LMetadatos;
end;

const
  // rowid de lineas_fts = archivo_id * BaseLineaFts + num_linea (ver el esquema).
  BaseLineaFts = 4194304;

/// <summary>Nombre para buscar usos: sin calificar y en minúsculas («TFactura.Calcular» busca «calcular»).</summary>
function NombreDeUso(const ATexto: string): string;
begin
  Result := Trim(ATexto);
  if Pos('.', Result) > 0 then
    Result := Copy(Result, LastDelimiter('.', Result) + 1, MaxInt);
  Result := LowerCase(Trim(Result));
end;

const
  /// <summary>
  /// Condición sobre una referencia «r» para ASinDeclaraciones: no es la línea donde se declara el nombre. El analizador anota el nombre también
  /// en su declaración (el forward, la del tipo, la implementación) y eso no es un uso. Los formularios (.dfm, .fmx) son
  /// la excepción: su «procedure» en «OnClick = Boton1Click» y su «property» en «object Boton1: TButton» son el enganche
  /// del manejador y el componente, usos de lo que declara el .pas.
  /// </summary>
  SinDeclaraciones = ' AND NOT EXISTS (SELECT 1 FROM simbolos sd JOIN archivos ad ON ad.id = sd.archivo_id' +
    ' WHERE sd.nombre_minusculas = r.nombre AND sd.archivo_id = r.archivo_id AND sd.linea_inicio = r.linea' +
    ' AND ad.ruta_minusculas NOT LIKE ''%.dfm'' AND ad.ruta_minusculas NOT LIKE ''%.fmx'')';

/// <summary>
/// Ids de los archivos que usan el identificador, primero los que más veces lo usan; sin contar las líneas donde se
/// declara si ASinDeclaraciones (SinDeclaraciones). Con AClase (en minúsculas), solo los que nombran también esa clase.
/// </summary>
function IdsDeUsos(const ANombre: string; const AConsulta: TConsulta; const AClase: string;
  ASinDeclaraciones: Boolean): TArray<Integer>;
var
  LCondiciones: TCondiciones;
  LConsulta: TFDQuery;
  LLista: TList<Integer>;
  LDeclaraciones: string;
begin
  if ASinDeclaraciones then
    LDeclaraciones := SinDeclaraciones
  else
    LDeclaraciones := '';
  LCondiciones := TCondiciones.Create;
  LLista := TList<Integer>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    AgregarFiltros(LCondiciones, AConsulta, False);
    LConsulta.Connection := TFabricaConexiones.Conexion;
    if AClase <> '' then
      LConsulta.Open('SELECT r.archivo_id FROM referencias r WHERE r.nombre = ?' +
        ' AND r.archivo_id IN (SELECT a.id FROM archivos a' + LCondiciones.Where + ')' +
        ' AND r.archivo_id IN (SELECT c.archivo_id FROM referencias c WHERE c.nombre = ?)' + LDeclaraciones +
        ' GROUP BY r.archivo_id ORDER BY COUNT(*) DESC, r.archivo_id',
        Concatenar(Concatenar([ANombre], LCondiciones.Valores), [AClase]))
    else
      LConsulta.Open('SELECT r.archivo_id FROM referencias r WHERE r.nombre = ?' +
        ' AND r.archivo_id IN (SELECT a.id FROM archivos a' + LCondiciones.Where + ')' + LDeclaraciones +
        ' GROUP BY r.archivo_id ORDER BY COUNT(*) DESC, r.archivo_id',
        Concatenar([ANombre], LCondiciones.Valores));
    while not LConsulta.Eof do
    begin
      LLista.Add(LConsulta.Fields[0].AsInteger);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
    LCondiciones.Free;
  end;
end;

/// <summary>
/// Líneas donde cada archivo usa el identificador (con su texto), con los mismos límites que CargarLineas; sin las de su
/// declaración si ASinDeclaraciones.
/// </summary>
procedure CargarLineasDeUsos(const AIds: TArray<Integer>; const ANombre: string;
  var AArchivos: TArray<TArchivoEncontrado>; AVerArchivo: Integer; ASinDeclaraciones: Boolean);
var
  LConsulta: TFDQuery;
  LPorArchivo: TDictionary<Integer, TList<TLineaEncontrada>>;
  LTotales: TDictionary<Integer, Integer>;
  LLista: TList<TLineaEncontrada>;
  LLinea: TLineaEncontrada;
  LId, LLimite, LTotal, I: Integer;
begin
  if Length(AIds) = 0 then
    Exit;
  LPorArchivo := TDictionary<Integer, TList<TLineaEncontrada>>.Create;
  LTotales := TDictionary<Integer, Integer>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT r.archivo_id, r.linea, l.texto FROM referencias r ' +
      'LEFT JOIN lineas_fts l ON l.rowid = r.archivo_id * ' + IntToStr(BaseLineaFts) + ' + r.linea ' +
      'WHERE r.nombre = ? AND r.archivo_id IN (' + IdsComoLista(AIds) + ')' + IfThen(ASinDeclaraciones,
      SinDeclaraciones, '') + ' ORDER BY r.archivo_id, r.linea', [ANombre]);
    while not LConsulta.Eof do
    begin
      LId := LConsulta.Fields[0].AsInteger;
      if LTotales.TryGetValue(LId, LTotal) then
        LTotales[LId] := LTotal + 1
      else
        LTotales.Add(LId, 1);
      if not LPorArchivo.TryGetValue(LId, LLista) then
      begin
        LLista := TList<TLineaEncontrada>.Create;
        LPorArchivo.Add(LId, LLista);
      end;
      if LId = AVerArchivo then
        LLimite := LineasAmpliadas
      else
        LLimite := LineasPorArchivo;
      if LLista.Count < LLimite then
      begin
        LLinea := Default(TLineaEncontrada);
        LLinea.Numero := LConsulta.Fields[1].AsInteger;
        LLinea.Texto := LConsulta.Fields[2].AsString;
        LLista.Add(LLinea);
      end;
      LConsulta.Next;
    end;
    LConsulta.Close;

    for I := 0 to Integer(Length(AArchivos)) - 1 do
    begin
      if LPorArchivo.TryGetValue(AArchivos[I].Id, LLista) then
        AArchivos[I].Lineas := LLista.ToArray;
      if LTotales.TryGetValue(AArchivos[I].Id, LTotal) then
        AArchivos[I].TotalLineas := LTotal;
    end;
    CargarContextos(AIds, AArchivos);
  finally
    for LLista in LPorArchivo.Values do
      LLista.Free;
    LPorArchivo.Free;
    LTotales.Free;
    LConsulta.Free;
  end;
end;

const
  SelectCarpetas = 'SELECT c.id, c.ruta, c.nombre, t.nombre, c.num_archivos FROM carpetas c ' +
    'JOIN trabajos t ON t.id = c.trabajo_id';

{ TBuscador }

class function TBuscador.EscaparHtml(const ATexto: string): string;
begin
  Result := StringReplace(ATexto, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);
  // Igual que TPlantillas.Escapar: sin esto, un dato entre comillas simples podría cerrar el atributo.
  Result := StringReplace(Result, '''', '&#39;', [rfReplaceAll]);
end;

class function TBuscador.ResaltarHtml(const ATexto: string; const ATerminos: TArray<TTermino>): string;
var
  LMarcas: TArray<Boolean>;
  LMinusculas, LTermino: string;
  LTerminoActual: TTermino;
  I, J, K: Integer;
  LSalida: TStringBuilder;
begin
  SetLength(LMarcas, Length(ATexto));
  LMinusculas := LowerCase(ATexto);
  for LTerminoActual in ATerminos do
  begin
    LTermino := LowerCase(LTerminoActual.Texto);
    if LTermino = '' then
      Continue;
    J := PosEx(LTermino, LMinusculas, 1);
    while J > 0 do
    begin
      for K := J to J + Length(LTermino) - 1 do
        LMarcas[K - 1] := True;
      J := PosEx(LTermino, LMinusculas, J + Length(LTermino));
    end;
  end;

  LSalida := TStringBuilder.Create;
  try
    I := 0;
    while I < Length(ATexto) do
    begin
      if LMarcas[I] then
      begin
        LSalida.Append('<mark>');
        while (I < Length(ATexto)) and LMarcas[I] do
        begin
          LSalida.Append(EscaparHtml(ATexto[I + 1]));
          Inc(I);
        end;
        LSalida.Append('</mark>');
      end
      else
      begin
        LSalida.Append(EscaparHtml(ATexto[I + 1]));
        Inc(I);
      end;
    end;
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

threadvar
  GRespaldoOr: Boolean;

/// <summary>
/// Archivos con el texto libre: primero con AND (todas las palabras en la misma línea). Si no sale nada y hay varias
/// palabras, se repite con OR y se marca en GRespaldoOr. AExpresion devuelve la expresión que se usó, para resaltar.
/// Llamarla con el cerrojo de lectura tomado.
/// </summary>
function BuscarPorContenido(const AConsulta: TConsulta; out AExpresion: string): TArray<TRelevancia>;
begin
  GRespaldoOr := False;
  AExpresion := ExpresionFtsModo(AConsulta, False);
  Result := nil;
  if AExpresion = '' then
    Exit;
  Result := ArchivosPorContenido(AConsulta, AExpresion);
  if (Length(Result) = 0) and (Length(AConsulta.Positivos) > 1) then
  begin
    AExpresion := ExpresionFtsModo(AConsulta, True);
    Result := ArchivosPorContenido(AConsulta, AExpresion);
    GRespaldoOr := Length(Result) > 0;
  end;
end;

class function TBuscador.RespaldoOrUltimo: Boolean;
begin
  Result := GRespaldoOr;
end;

class function TBuscador.Contenido(const AConsulta: TConsulta; APagina: Integer; out ATotal: Integer;
  AVerArchivo: Integer; AOrden: TOrdenResultados): TArray<TArchivoEncontrado>;
var
  LExpresion: string;
  LRelevancias: TArray<TRelevancia>;
  LIds: TArray<Integer>;
  LMetadatos: TMetadatosOrden;
begin
  ATotal := 0;
  Result := nil;
  LExpresion := ExpresionFts(AConsulta);
  if LExpresion = '' then
  begin
    GRespaldoOr := False;
    Exit;
  end;

  TFabricaConexiones.BloquearLectura;
  try
    LRelevancias := BuscarPorContenido(AConsulta, LExpresion);
    LIds := IdsDeRelevancia(LRelevancias);
    if AOrden <> orRelevancia then
    begin
      // Hay que ver todo el ranking para ordenarlo: el orden de otro criterio no sale de la relevancia.
      LMetadatos := MetadatosDeArchivos(LIds);
      try
        LIds := OrdenarIds(LIds, LMetadatos, AOrden);
      finally
        LMetadatos.Free;
      end;
    end;
    ATotal := Integer(Length(LIds));
    LIds := Pagina(LIds, APagina);
    Result := CargarArchivos(LIds);
    CargarLineas(LIds, LExpresion, Result, AVerArchivo);
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TBuscador.Usos(const ANombre: string; const AConsulta: TConsulta; APagina: Integer;
  out ATotal: Integer; AVerArchivo: Integer; ASinDeclaraciones: Boolean): TArray<TArchivoEncontrado>;
var
  LNombre: string;
  LIds, LPagina: TArray<Integer>;
begin
  ATotal := 0;
  Result := nil;
  LNombre := NombreDeUso(ANombre);
  if LNombre = '' then
    Exit;
  TFabricaConexiones.BloquearLectura;
  try
    LIds := IdsDeUsos(LNombre, AConsulta, LowerCase(ClaseDeUso(ANombre)), ASinDeclaraciones);
    ATotal := Integer(Length(LIds));
    LPagina := Pagina(LIds, APagina);
    Result := CargarArchivos(LPagina);
    CargarLineasDeUsos(LPagina, LNombre, Result, AVerArchivo, ASinDeclaraciones);
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TBuscador.PrimerosUsos(const ANombre: string; const AConsulta: TConsulta; ACuantos: Integer;
  out ATotal: Integer): TArray<TArchivoEncontrado>;
var
  LNombre: string;
  LIds: TArray<Integer>;
begin
  ATotal := 0;
  Result := nil;
  LNombre := NombreDeUso(ANombre);
  if LNombre = '' then
    Exit;
  TFabricaConexiones.BloquearLectura;
  try
    LIds := IdsDeUsos(LNombre, AConsulta, LowerCase(ClaseDeUso(ANombre)), True);
    ATotal := Integer(Length(LIds));
    LIds := Copy(LIds, 0, ACuantos);
    Result := CargarArchivos(LIds);
    CargarLineasDeUsos(LIds, LNombre, Result, 0, True);
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TBuscador.ClaseDeUso(const ANombre: string): string;
var
  LPartes: TArray<string>;
begin
  Result := '';
  LPartes := Trim(ANombre).Split(['.']);
  if Length(LPartes) >= 2 then
    Result := Trim(LPartes[High(LPartes) - 1]);
end;

class function TBuscador.ContarUsos(const ANombre: string; const AConsulta: TConsulta;
  ASinDeclaraciones: Boolean): Integer;
var
  LNombre: string;
begin
  Result := 0;
  LNombre := NombreDeUso(ANombre);
  if LNombre = '' then
    Exit;
  TFabricaConexiones.BloquearLectura;
  try
    Result := Integer(Length(IdsDeUsos(LNombre, AConsulta, LowerCase(ClaseDeUso(ANombre)), ASinDeclaraciones)));
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TBuscador.Archivos(const AConsulta: TConsulta; APagina: Integer;
  out ATotal: Integer; AOrden: TOrdenResultados): TArray<TArchivoEncontrado>;
begin
  ATotal := 0;
  Result := nil;
  TFabricaConexiones.BloquearLectura;
  try
    Result := CargarArchivos(IdsPorNombre(AConsulta, False, APagina, AOrden, ATotal));
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TBuscador.Carpetas(const AConsulta: TConsulta; APagina: Integer;
  out ATotal: Integer): TArray<TCarpetaEncontrada>;
var
  LConsulta: TFDQuery;
  LCarpeta: TCarpetaEncontrada;
  LPorId: TDictionary<Integer, TCarpetaEncontrada>;
  LLista: TList<TCarpetaEncontrada>;
  LPagina: TArray<Integer>;
  LId: Integer;
begin
  ATotal := 0;
  Result := nil;
  TFabricaConexiones.BloquearLectura;
  try
    LPagina := IdsPorNombre(AConsulta, True, APagina, orRelevancia, ATotal);
    if Length(LPagina) = 0 then
      Exit;

    LPorId := TDictionary<Integer, TCarpetaEncontrada>.Create;
    LLista := TList<TCarpetaEncontrada>.Create;
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open(SelectCarpetas + ' WHERE c.id IN (' + IdsComoLista(LPagina) + ')');
      while not LConsulta.Eof do
      begin
        LCarpeta := Default(TCarpetaEncontrada);
        LCarpeta.Id := LConsulta.Fields[0].AsInteger;
        LCarpeta.Ruta := LConsulta.Fields[1].AsString;
        LCarpeta.Nombre := LConsulta.Fields[2].AsString;
        LCarpeta.Raiz := LConsulta.Fields[3].AsString;
        LCarpeta.NumArchivos := LConsulta.Fields[4].AsInteger;
        LPorId.AddOrSetValue(LCarpeta.Id, LCarpeta);
        LConsulta.Next;
      end;
      LConsulta.Close;
      for LId in LPagina do
        if LPorId.TryGetValue(LId, LCarpeta) then
          LLista.Add(LCarpeta);
      Result := LLista.ToArray;
    finally
      LConsulta.Free;
      LLista.Free;
      LPorId.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TBuscador.TipoDeSimbolo(const ATexto: string): string;
begin
  Result := LowerCase(Trim(ATexto));
  if (Result = 'class') or (Result = 'clases') then
    Result := 'clase'
  else if (Result = 'interface') or (Result = 'interfaces') then
    Result := 'interfaz'
  else if (Result = 'funcion') or (Result = 'función') or (Result = 'funciones') or (Result = 'functions') then
    Result := 'function'
  else if (Result = 'procedimiento') or (Result = 'procedimientos') or (Result = 'procedures') then
    Result := 'procedure'
  else if (Result = 'propiedad') or (Result = 'propiedades') or (Result = 'properties') then
    Result := 'property'
  else if (Result = 'constante') or (Result = 'constantes') then
    Result := 'const'
  else if (Result = 'records') or (Result = 'registro') then
    Result := 'record'
  else if (Result = 'unidad') or (Result = 'units') then
    Result := 'unit'
  else if (Result = 'tipo') or (Result = 'types') then
    Result := 'type';
end;

class function TBuscador.SoloSimbolos(const AConsulta: TConsulta): Boolean;
begin
  Result := ((AConsulta.Sym <> '') or (AConsulta.Tipo <> '')) and not AConsulta.TieneTextoLibre;
end;

class function TBuscador.Simbolos(const AConsulta: TConsulta; APagina, ATamanoPagina: Integer;
  out ATotal: Integer): TArray<TSimboloEncontrado>;
var
  LFiltro: TConsulta;
  LCondiciones: TCondiciones;
  LConsulta: TFDQuery;
  LLista: TList<TSimboloEncontrado>;
  LSimbolo: TSimboloEncontrado;
  LDesde: string;
begin
  ATotal := 0;
  Result := nil;
  if (AConsulta.Sym = '') and (AConsulta.Tipo = '') then
    Exit;
  if APagina < 1 then
    APagina := 1;
  if ATamanoPagina < 1 then
    ATamanoPagina := TamanoPagina;
  // Los filtros de ámbito (raíz, carpeta, ext...) van sobre el archivo; sym: y tipo:, sobre el propio símbolo.
  LFiltro := AConsulta;
  LFiltro.Sym := '';
  LFiltro.Tipo := '';
  LCondiciones := TCondiciones.Create;
  LLista := TList<TSimboloEncontrado>.Create;
  try
    AgregarFiltros(LCondiciones, LFiltro, False);
    if AConsulta.Sym <> '' then
      LCondiciones.Agregar(Cond('s.nombre_minusculas LIKE ?' + ClausulaEscape, [PatronLike(AConsulta.Sym, False)]));
    if AConsulta.Tipo <> '' then
      LCondiciones.Agregar(Cond('s.tipo = ?', [TipoDeSimbolo(AConsulta.Tipo)]));
    LDesde := ' FROM simbolos s JOIN archivos a ON a.id = s.archivo_id' + LCondiciones.Where;
    TFabricaConexiones.BloquearLectura;
    try
      // Un TFDQuery por consulta: la cuenta y la página tienen columnas distintas.
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LConsulta.Open('SELECT COUNT(*)' + LDesde, LCondiciones.Valores);
        ATotal := LConsulta.Fields[0].AsInteger;
      finally
        LConsulta.Free;
      end;
      if ATotal > 0 then
      begin
        LConsulta := TFDQuery.Create(nil);
        try
          LConsulta.Connection := TFabricaConexiones.Conexion;
          LConsulta.Open('SELECT a.id, a.ruta, s.nombre, s.tipo, COALESCE(s.firma, ''''), s.linea_inicio' + LDesde +
            ' ORDER BY s.nombre_minusculas, a.ruta_minusculas, s.linea_inicio LIMIT ' + IntToStr(ATamanoPagina) +
            ' OFFSET ' + IntToStr((APagina - 1) * ATamanoPagina), LCondiciones.Valores);
          while not LConsulta.Eof do
          begin
            LSimbolo.ArchivoId := LConsulta.Fields[0].AsInteger;
            LSimbolo.Ruta := LConsulta.Fields[1].AsString;
            LSimbolo.Nombre := LConsulta.Fields[2].AsString;
            LSimbolo.Tipo := LConsulta.Fields[3].AsString;
            LSimbolo.Firma := LConsulta.Fields[4].AsString;
            LSimbolo.Linea := LConsulta.Fields[5].AsInteger;
            LLista.Add(LSimbolo);
            LConsulta.Next;
          end;
        finally
          LConsulta.Free;
        end;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
    LCondiciones.Free;
  end;
end;

class function TBuscador.Recuentos(const AConsulta: TConsulta): TRecuentos;
var
  LExpresion: string;
begin
  Result := Default(TRecuentos);
  LExpresion := ExpresionFts(AConsulta);
  TFabricaConexiones.BloquearLectura;
  try
    if LExpresion <> '' then
      Result.Contenido := ContarContenido(AConsulta, LExpresion);
    IdsPorNombre(AConsulta, False, 1, orRelevancia, Result.Archivos);
    IdsPorNombre(AConsulta, True, 1, orRelevancia, Result.Carpetas);
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TBuscador.IdsContenido(const AConsulta: TConsulta): TArray<Integer>;
var
  LExpresion: string;
begin
  Result := nil;
  LExpresion := ExpresionFts(AConsulta);
  if LExpresion = '' then
  begin
    GRespaldoOr := False;
    Exit;
  end;
  TFabricaConexiones.BloquearLectura;
  try
    Result := IdsDeRelevancia(BuscarPorContenido(AConsulta, LExpresion));
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TBuscador.ArchivosConLineas(const AIds: TArray<Integer>;
  const AConsulta: TConsulta): TArray<TArchivoEncontrado>;
var
  LExpresion: string;
begin
  Result := nil;
  if Length(AIds) = 0 then
    Exit;
  LExpresion := ExpresionFts(AConsulta);
  TFabricaConexiones.BloquearLectura;
  try
    Result := CargarArchivos(AIds);
    if LExpresion <> '' then
      CargarLineas(AIds, LExpresion, Result, 0);
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TBuscador.SugerirCarpetas(const AFragmento: string): TArray<string>;
var
  LConsulta: TFDQuery;
  LLista: TList<string>;
  LFragmento: string;
begin
  Result := nil;
  LFragmento := Trim(AFragmento);
  if LFragmento = '' then
    Exit;
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta := TFDQuery.Create(nil);
    LLista := TList<string>.Create;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT ruta FROM carpetas WHERE ruta_minusculas LIKE ?' + ClausulaEscape +
        ' ORDER BY length(ruta) LIMIT 10', ['%' + EscaparLike(TRutas.Minusculas(LFragmento)) + '%']);
      while not LConsulta.Eof do
      begin
        LLista.Add(LConsulta.Fields[0].AsString);
        LConsulta.Next;
      end;
      LConsulta.Close;
      Result := LLista.ToArray;
    finally
      LLista.Free;
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

/// <summary>Ejecuta una consulta de una sola columna de texto y añade sus filas a ALista. Debe llamarse con el lock tomado.</summary>
procedure AgregarColumna(const ASql: string; const AValores: array of Variant; ALista: TList<string>);
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open(ASql, AValores);
    while not LConsulta.Eof do
    begin
      ALista.Add(LConsulta.Fields[0].AsString);
      LConsulta.Next;
    end;
    LConsulta.Close;
  finally
    LConsulta.Free;
  end;
end;

class function TBuscador.CandidatosSugerencia(const ATermino: string): TArray<string>;
var
  LPrefijo, LTope, LNombre: string;
  LSimbolos, LArchivos: TList<string>;
  LResultado: TList<string>;
  LVistos: TDictionary<string, Boolean>;
  LPunto, I: Integer;
begin
  Result := nil;
  // Las dos primeras letras en minúsculas, como guarda nombre_minusculas.
  LPrefijo := LowerCase(Copy(Trim(ATermino), 1, 2));
  if LPrefijo = '' then
    Exit;
  // Rango [prefijo, siguiente prefijo): usa ix_simbolos_nombre. Un LIKE con prefijo no lo usaría.
  LTope := LPrefijo;
  LTope[Length(LTope)] := Char(Ord(LTope[Length(LTope)]) + 1);

  LSimbolos := TList<string>.Create;
  LArchivos := TList<string>.Create;
  LResultado := TList<string>.Create;
  LVistos := TDictionary<string, Boolean>.Create;
  try
    TFabricaConexiones.BloquearLectura;
    try
      AgregarColumna('SELECT DISTINCT nombre FROM simbolos WHERE nombre_minusculas >= ? AND nombre_minusculas < ? ' +
        'AND archivo_id IN (SELECT a.id FROM archivos a WHERE ' + CondicionTrabajoVisible('a.trabajo_id') + ') ' +
        'LIMIT 500', [LPrefijo, LTope], LSimbolos);
      // archivos no tiene índice por nombre: es un recorrido de la tabla, con el LIMIT cortando en cuanto hay 500.
      AgregarColumna('SELECT nombre FROM archivos WHERE ' + CondicionTrabajoVisible('trabajo_id') +
        ' AND nombre LIKE ?' + ClausulaEscape + ' LIMIT 500',
        [EscaparLike(LPrefijo) + '%'], LArchivos);
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;

    for I := 0 to Integer(LSimbolos.Count) - 1 do
    begin
      LNombre := LSimbolos[I];
      if not LVistos.ContainsKey(LowerCase(LNombre)) then
      begin
        LVistos.Add(LowerCase(LNombre), True);
        LResultado.Add(LNombre);
      end;
    end;
    for I := 0 to Integer(LArchivos.Count) - 1 do
    begin
      // Sin extensión: «uCliente.pas» aporta «uCliente». Un nombre que empieza por punto se deja tal cual.
      LNombre := LArchivos[I];
      LPunto := LastDelimiter('.', LNombre);
      if LPunto > 1 then
        LNombre := Copy(LNombre, 1, LPunto - 1);
      if not LVistos.ContainsKey(LowerCase(LNombre)) then
      begin
        LVistos.Add(LowerCase(LNombre), True);
        LResultado.Add(LNombre);
      end;
    end;
    Result := LResultado.ToArray;
  finally
    LVistos.Free;
    LResultado.Free;
    LArchivos.Free;
    LSimbolos.Free;
  end;
end;

class function TBuscador.RutaArchivo(AId: Integer): string;
var
  LConsulta: TFDQuery;
begin
  Result := '';
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT ruta FROM archivos WHERE id = ?', [AId]);
      if not LConsulta.Eof then
        Result := LConsulta.Fields[0].AsString;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TBuscador.RutaCarpeta(AId: Integer): string;
var
  LConsulta: TFDQuery;
begin
  Result := '';
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT ruta FROM carpetas WHERE id = ?', [AId]);
      if not LConsulta.Eof then
        Result := LConsulta.Fields[0].AsString;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

end.
