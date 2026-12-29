// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Todo;

interface

type
  /// <summary>Dónde busca «Buscar en todo». El orden es el de la página.</summary>
  TFuenteTodo = (ftEncargos, ftDecisiones, ftCommits, ftBitacora, ftDialogos, ftCodigo);

  TFiltroTodo = record
    /// <summary>Palabras que tienen que salir todas, en cualquier orden; entre comillas, la frase exacta. Sin acentos ni mayúsculas.</summary>
    Texto: string;
    /// <summary>Nombre del trabajo, o vacío.</summary>
    Trabajo: string;
    /// <summary>Parte del nombre del agente, de la sesión o del autor, o vacío.</summary>
    Agente: string;
    /// <summary>Días hacia atrás; 0, sin límite.</summary>
    Dias: Integer;
    /// <summary>Si se buscan también los sobres y los diálogos archivados de GuGu (GuguLlm=1).</summary>
    ConGugu: Boolean;
  end;

  TResultadoTodo = record
    /// <summary>encargo, decisión, nota, experimento, commit, bitácora, sobre, archivado, mensaje o código: ya traducido.</summary>
    Clase: string;
    /// <summary>yyyy-mm-dd hh:nn:ss, o vacía si no tiene.</summary>
    Fecha: string;
    Titulo: string;
    /// <summary>El texto alrededor de la primera coincidencia, en una línea.</summary>
    Extracto: string;
    /// <summary>Ruta interna de la página que lo enseña, o vacía.</summary>
    Enlace: string;
    /// <summary>Uno por línea, o vacío.</summary>
    Trabajo: string;
    Agente: string;
  end;

  TRespuestaTodo = record
    Resultados: TArray<TResultadoTodo>;
    HayMas: Boolean;
    /// <summary>Lo que no se pudo mirar, o por qué esta fuente no se busca con esos filtros.</summary>
    Aviso: string;
  end;

  /// <summary>
  /// Un buscador para todo lo que MiGuguel sabe de un proyecto: por qué se hizo, qué se hizo y dónde está. Para una persona:
  /// ninguna herramienta MCP lo ofrece, porque los diálogos pueden traer texto de fuera. Solo lectura.
  /// </summary>
  TBuscadorTodo = class sealed
  public const
    MaxPorFuente = 20;
    /// <summary>Lo que puede tardar la búsqueda en los commits de todos los trabajos antes de dejarla a medias.</summary>
    SegundosCommits = 20;
  public
    class function Buscar(AFuente: TFuenteTodo; const AFiltro: TFiltroTodo): TRespuestaTodo; static;
    /// <summary>encargos, decisiones, commits, bitacora, dialogos o codigo: el valor de fuente= en la dirección.</summary>
    class function Codigo(AFuente: TFuenteTodo): string; static;
    class function DeCodigo(const ACodigo: string; out AFuente: TFuenteTodo): Boolean; static;
    class function Nombre(AFuente: TFuenteTodo): string; static;
    /// <summary>Las palabras y las frases entre comillas del texto, en minúsculas y sin acentos.</summary>
    class function Palabras(const ATexto: string): TArray<string>; static;
    /// <summary>En minúsculas y sin acentos, con la misma longitud.</summary>
    class function Plano(const ATexto: string): string; static;
  end;

implementation

uses
  System.DateUtils,
  System.Diagnostics,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.IOUtils,
  System.NetEncoding,
  System.RegularExpressions,
  System.StrUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Nucleo.Git,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Datos.Conexion,
{$IFNDEF SIN_GUGULLM}
  MiGuguel.Datos.GuguCapturados,
  MiGuguel.Datos.GuguLlm,
  MiGuguel.Nucleo.GuguLlmSobre,
{$ENDIF}
  MiGuguel.Datos.Trabajos,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Consulta,
  MiGuguel.Busqueda.Experimentos;

const
  Codigos: array[TFuenteTodo] of string = ('encargos', 'decisiones', 'commits', 'bitacora', 'dialogos', 'codigo');
  MaxPalabras = 8;
  MaxTitulo = 160;
  AntesDelExtracto = 80;
  LargoExtracto = 260;

type
  /// <summary>Lo que cumple el filtro, hasta uno más del máximo: así se sabe si hay más.</summary>
  TRecogida = class
  strict private
    FLista: TList<TResultadoTodo>;
    FPalabras: TArray<string>;
    FFiltro: TFiltroTodo;
    FDesde: string;
  public
    constructor Create(const AFiltro: TFiltroTodo);
    destructor Destroy; override;
    /// <summary>Añade el resultado si ATexto tiene todas las palabras y pasa los demás filtros.</summary>
    procedure Ofrecer(const AResultado: TResultadoTodo; const ATexto: string);
    procedure Anadir(const AResultado: TResultadoTodo);
    function Lleno: Boolean;
    /// <summary>Los suma a la respuesta, el más reciente primero y recortados al máximo.</summary>
    procedure Entregar(var ARespuesta: TRespuestaTodo);
    /// <summary>Condición y valores de SQL que descartan casi todo lo que no tiene las palabras. Lo que pasa se vuelve a mirar.</summary>
    procedure Filtrar(const AExpresion: string; var ASql: string; AValores: TList<Variant>);
    property Palabras: TArray<string> read FPalabras;
    property Desde: string read FDesde;
  end;

class function TBuscadorTodo.Codigo(AFuente: TFuenteTodo): string;
begin
  Result := Codigos[AFuente];
end;

class function TBuscadorTodo.DeCodigo(const ACodigo: string; out AFuente: TFuenteTodo): Boolean;
var
  LFuente: TFuenteTodo;
begin
  AFuente := ftEncargos;
  for LFuente := Low(TFuenteTodo) to High(TFuenteTodo) do
    if SameText(Codigos[LFuente], Trim(ACodigo)) then
    begin
      AFuente := LFuente;
      Exit(True);
    end;
  Result := False;
end;

class function TBuscadorTodo.Nombre(AFuente: TFuenteTodo): string;
begin
  case AFuente of
    ftEncargos: Result := Tr('Encargos');
    ftDecisiones: Result := Tr('Decisiones, notas y experimentos fallidos');
    ftCommits: Result := 'Commits';
    ftBitacora: Result := Tr('Bitácora');
    ftDialogos: Result := Tr('Diálogos entre agentes');
  else
    Result := Tr('Código');
  end;
end;

class function TBuscadorTodo.Plano(const ATexto: string): string;
const
  Con = 'áàäâãéèëêíìïîóòöôõúùüûñç';
  Sin = 'aaaaaeeeeiiiiooooouuuunc';
var
  I, LPosicion: Integer;
begin
  Result := ATexto.ToLower;
  for I := 1 to Length(Result) do
    if Ord(Result[I]) > 127 then
    begin
      LPosicion := Pos(Result[I], Con);
      if LPosicion > 0 then
        Result[I] := Sin[LPosicion];
    end;
end;

class function TBuscadorTodo.Palabras(const ATexto: string): TArray<string>;
var
  LCoincidencia: TMatch;
  LPalabra: string;
begin
  Result := [];
  for LCoincidencia in TRegEx.Matches(Plano(ATexto), '"([^"]+)"|([^\s"]+)') do
  begin
    LPalabra := Trim(LCoincidencia.Value.Replace('"', ''));
    if (LPalabra <> '') and not MatchStr(LPalabra, Result) and (Length(Result) < MaxPalabras) then
      Result := Result + [LPalabra];
  end;
end;

function EnUnaLinea(const ATexto: string; AMaximo: Integer): string;
begin
  Result := Trim(TRegEx.Replace(ATexto, '\s+', ' '));
  if Length(Result) > AMaximo then
    Result := Copy(Result, 1, AMaximo - 1) + '…';
end;

{ TRecogida }

constructor TRecogida.Create(const AFiltro: TFiltroTodo);
begin
  inherited Create;
  FLista := TList<TResultadoTodo>.Create;
  FFiltro := AFiltro;
  FPalabras := TBuscadorTodo.Palabras(AFiltro.Texto);
  if AFiltro.Dias > 0 then
    FDesde := FormatDateTime('yyyy-mm-dd hh:nn:ss', IncDay(Now, -AFiltro.Dias));
end;

destructor TRecogida.Destroy;
begin
  FLista.Free;
  inherited;
end;

function TRecogida.Lleno: Boolean;
begin
  Result := FLista.Count > TBuscadorTodo.MaxPorFuente;
end;

procedure TRecogida.Anadir(const AResultado: TResultadoTodo);
begin
  FLista.Add(AResultado);
end;

procedure TRecogida.Ofrecer(const AResultado: TResultadoTodo; const ATexto: string);
var
  LPlano, LPalabra: string;
  LResultado: TResultadoTodo;
  LPosicion, LPrimera, LInicio: Integer;
begin
  if (FDesde <> '') and (AResultado.Fecha < FDesde) then
    Exit;
  if (FFiltro.Trabajo <> '') and not MatchText(FFiltro.Trabajo, AResultado.Trabajo.Split([#10])) then
    Exit;
  if (FFiltro.Agente <> '') and (Pos(TBuscadorTodo.Plano(FFiltro.Agente), TBuscadorTodo.Plano(AResultado.Agente)) = 0) then
    Exit;
  LPlano := TBuscadorTodo.Plano(ATexto);
  LPrimera := MaxInt;
  for LPalabra in FPalabras do
  begin
    LPosicion := Pos(LPalabra, LPlano);
    if LPosicion = 0 then
      Exit;
    if LPosicion < LPrimera then
      LPrimera := LPosicion;
  end;
  LResultado := AResultado;
  LResultado.Titulo := EnUnaLinea(AResultado.Titulo, MaxTitulo);
  LInicio := LPrimera - AntesDelExtracto;
  if LInicio < 1 then
    LInicio := 1;
  LResultado.Extracto := IfThen(LInicio > 1, '…', '') + EnUnaLinea(Copy(ATexto, LInicio, LargoExtracto), LargoExtracto) +
    IfThen(LInicio + LargoExtracto <= Length(ATexto), '…', '');
  // Lo que ya dice el título no se repite.
  if LResultado.Extracto = LResultado.Titulo then
    LResultado.Extracto := '';
  FLista.Add(LResultado);
end;

procedure TRecogida.Entregar(var ARespuesta: TRespuestaTodo);
begin
  FLista.Sort(TComparer<TResultadoTodo>.Construct(
    function(const A, B: TResultadoTodo): Integer
    begin
      Result := CompareStr(B.Fecha, A.Fecha);
    end));
  ARespuesta.HayMas := ARespuesta.HayMas or Lleno;
  if Lleno then
    FLista.Count := TBuscadorTodo.MaxPorFuente;
  ARespuesta.Resultados := ARespuesta.Resultados + FLista.ToArray;
end;

/// <summary>
/// La palabra como patrón de LIKE. SQLite solo iguala mayúsculas y minúsculas sin acento, así que cualquier letra que pueda
/// llevarlo va como «_» (un carácter cualquiera).
/// </summary>
function Patron(const APalabra: string): string;
var
  LLetra: Char;
begin
  Result := '%';
  for LLetra in APalabra do
    if (Ord(LLetra) > 127) or CharInSet(LLetra, ['a', 'e', 'i', 'o', 'u', 'n', 'c', '_', '%']) then
      Result := Result + '_'
    else
      Result := Result + LLetra;
  Result := Result + '%';
end;

procedure TRecogida.Filtrar(const AExpresion: string; var ASql: string; AValores: TList<Variant>);
var
  LPalabra: string;
begin
  for LPalabra in FPalabras do
  begin
    ASql := ASql + ' AND ' + AExpresion + ' LIKE ?';
    AValores.Add(Patron(LPalabra));
  end;
end;

/// <summary>Recorre una consulta con el cerrojo de lectura mientras AFila devuelva True.</summary>
procedure Recorrer(const ASql: string; const AValores: TArray<Variant>; const AFila: TFunc<TFDQuery, Boolean>);
var
  LConsulta: TFDQuery;
begin
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open(ASql, AValores);
      while not LConsulta.Eof and AFila(LConsulta) do
        LConsulta.Next;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

function TrabajosBuscados(const AFiltro: TFiltroTodo): TArray<TTrabajo>;
var
  LTrabajo: TTrabajo;
  LTodos: TArray<TTrabajo>;
begin
  Result := [];
  TFabricaConexiones.BloquearLectura;
  try
    LTodos := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
  for LTrabajo in LTodos do
    if (AFiltro.Trabajo = '') or SameText(AFiltro.Trabajo, LTrabajo.Nombre) then
      Result := Result + [LTrabajo];
end;

/// <summary>El trabajo de esa lista que contiene la ruta (el de raíz más larga), o vacío.</summary>
function TrabajoDe(const ARuta: string; const ATrabajos: TArray<TTrabajo>): string;
var
  LTrabajo: TTrabajo;
  LRaiz: string;
  LMejor: Integer;
begin
  Result := '';
  LMejor := 0;
  for LTrabajo in ATrabajos do
  begin
    LRaiz := IncludeTrailingPathDelimiter(LTrabajo.RutaRaiz);
    if (Length(LRaiz) > LMejor) and ARuta.StartsWith(LRaiz, True) then
    begin
      Result := LTrabajo.Nombre;
      LMejor := Length(LRaiz);
    end;
  end;
end;

procedure BuscarEncargos(ARecogida: TRecogida);
const
  Texto = '(e.peticion || char(10) || e.respuesta || char(10) || COALESCE((SELECT group_concat(f.ruta, char(10)) FROM ' +
    'encargo_archivos f WHERE f.encargo_id = e.id), '''') || char(10) || COALESCE((SELECT group_concat(c.commit_git || '' '' || ' +
    'c.asunto, char(10)) FROM encargo_commits c WHERE c.encargo_id = e.id), ''''))';
var
  LSql: string;
  LValores: TList<Variant>;
begin
  LValores := TList<Variant>.Create;
  try
    LSql := 'SELECT e.id, e.inicio, e.peticion, e.trabajos, e.cliente, ' + Texto + ' FROM encargos e WHERE e.inicio >= ?';
    LValores.Add(ARecogida.Desde);
    ARecogida.Filtrar(Texto, LSql, LValores);
    Recorrer(LSql + ' ORDER BY e.id DESC', LValores.ToArray,
      function(AConsulta: TFDQuery): Boolean
      var
        LResultado: TResultadoTodo;
      begin
        LResultado := Default(TResultadoTodo);
        LResultado.Clase := Tr('encargo');
        LResultado.Fecha := AConsulta.Fields[1].AsString;
        LResultado.Titulo := AConsulta.Fields[2].AsString;
        LResultado.Trabajo := AConsulta.Fields[3].AsString;
        LResultado.Agente := AConsulta.Fields[4].AsString;
        LResultado.Enlace := '/encargo?id=' + AConsulta.Fields[0].AsString;
        ARecogida.Ofrecer(LResultado, AConsulta.Fields[5].AsString);
        Result := not ARecogida.Lleno;
      end);
  finally
    LValores.Free;
  end;
end;

/// <summary>Las decisiones o las notas: la ruta, el texto, quién y cuándo.</summary>
procedure BuscarAnotado(ARecogida: TRecogida; const ATrabajos: TArray<TTrabajo>; const AClase, ATabla, AAutor, AExtra, AEnlace: string);
var
  LSql, LTexto: string;
  LValores: TList<Variant>;
begin
  LValores := TList<Variant>.Create;
  try
    LTexto := '(t.texto || char(10) || t.ruta' + AExtra + ')';
    LSql := 'SELECT t.ruta, t.texto, ' + AAutor + ', t.creada, ' + LTexto + ', COALESCE((SELECT MIN(a.id) FROM archivos a ' +
      'WHERE a.ruta = t.ruta), 0) FROM ' + ATabla + ' t WHERE t.creada >= ?';
    LValores.Add(ARecogida.Desde);
    ARecogida.Filtrar(LTexto, LSql, LValores);
    Recorrer(LSql + ' ORDER BY t.id DESC', LValores.ToArray,
      function(AConsulta: TFDQuery): Boolean
      var
        LResultado: TResultadoTodo;
      begin
        LResultado := Default(TResultadoTodo);
        LResultado.Clase := AClase;
        LResultado.Titulo := ExtractFileName(AConsulta.Fields[0].AsString) + ': ' + AConsulta.Fields[1].AsString;
        LResultado.Agente := AConsulta.Fields[2].AsString;
        LResultado.Fecha := AConsulta.Fields[3].AsString;
        LResultado.Trabajo := TrabajoDe(AConsulta.Fields[0].AsString, ATrabajos);
        if AConsulta.Fields[5].AsInteger > 0 then
          LResultado.Enlace := '/archivo/ver?id=' + AConsulta.Fields[5].AsString
        else
          LResultado.Enlace := AEnlace;
        ARecogida.Ofrecer(LResultado, AConsulta.Fields[4].AsString);
        Result := not ARecogida.Lleno;
      end);
  finally
    LValores.Free;
  end;
end;

procedure BuscarDecisiones(ARecogida, ANotas, AExperimentos: TRecogida; const AFiltro: TFiltroTodo; var ARespuesta: TRespuestaTodo);
var
  LTrabajos: TArray<TTrabajo>;
  LTrabajo: TTrabajo;
  LExperimento: TExperimento;
  LResultado: TResultadoTodo;
  LVistas: TArray<string>;
begin
  LTrabajos := TrabajosBuscados(AFiltro);
  BuscarAnotado(ARecogida, LTrabajos, Tr('decisión'), 'decisiones', 't.autor', '', '/decisiones');
  if AFiltro.Agente <> '' then
  begin
    ARespuesta.Aviso := Tr('Las notas y los experimentos fallidos no dicen de quién son: no salen al filtrar por agente.');
    Exit;
  end;
  BuscarAnotado(ANotas, LTrabajos, Tr('nota'), 'notas', '''''', ' || char(10) || t.simbolo || '' '' || t.etiquetas', '/notas');
  if AFiltro.Dias > 0 then
  begin
    ARespuesta.Aviso := Tr('Los experimentos fallidos no llevan fecha: no salen al filtrar por días.');
    Exit;
  end;
  LVistas := [];
  for LTrabajo in LTrabajos do
  begin
    if MatchText(LTrabajo.RutaRaiz, LVistas) then
      Continue;
    LVistas := LVistas + [LTrabajo.RutaRaiz];
    for LExperimento in TExperimentos.Leer(LTrabajo.RutaRaiz) do
    begin
      LResultado := Default(TResultadoTodo);
      LResultado.Clase := Tr('experimento');
      LResultado.Titulo := LExperimento.Titulo;
      LResultado.Trabajo := LTrabajo.Nombre;
      AExperimentos.Ofrecer(LResultado, LExperimento.Titulo + #10 + LExperimento.Texto);
    end;
  end;
end;

/// <summary>Los encargos de esos commits: hash completo → id.</summary>
function EncargosDe(const ACommits: TArray<string>): TDictionary<string, Integer>;
var
  LMapa: TDictionary<string, Integer>;
  LSql, LCommit: string;
  LValores: TList<Variant>;
begin
  LMapa := TDictionary<string, Integer>.Create;
  LValores := TList<Variant>.Create;
  try
    LSql := '';
    for LCommit in ACommits do
    begin
      LSql := LSql + IfThen(LSql = '', '?', ', ?');
      LValores.Add(LCommit);
    end;
    if LSql <> '' then
      Recorrer('SELECT commit_git, MIN(encargo_id) FROM encargo_commits WHERE commit_git IN (' + LSql + ') GROUP BY commit_git',
        LValores.ToArray,
        function(AConsulta: TFDQuery): Boolean
        begin
          LMapa.AddOrSetValue(AConsulta.Fields[0].AsString, AConsulta.Fields[1].AsInteger);
          Result := True;
        end);
  finally
    LValores.Free;
  end;
  Result := LMapa;
end;

procedure BuscarCommits(ARecogida: TRecogida; const AFiltro: TFiltroTodo; var ARespuesta: TRespuestaTodo);
const
  Formato = '--format=%H%x1f%cd%x1f%an%x1f%s%x1f%b';
var
  LReloj: TStopwatch;
  LTrabajo: TTrabajo;
  LComunes, LArgumentos: TArray<string>;
  LPalabra, LClave: string;
  LVistos: TDictionary<string, TResultadoTodo>;
  LEncargos: TDictionary<string, Integer>;
  LResultado: TResultadoTodo;
  LEncargo: Integer;

  procedure Leer(const AExtra: TArray<string>; const ATrabajo, ARaiz: string);
  var
    LGit: TResultadoGit;
    LEntrada: string;
    LCampos: TArray<string>;
    LUno: TResultadoTodo;
  begin
    LGit := TGit.Ejecutar(ARaiz, LComunes + AExtra);
    if not LGit.Correcto then
      Exit;
    for LEntrada in LGit.Salida.Split([#0]) do
    begin
      // TrimLeft y no Trim: el separador cuenta como blanco y un commit sin cuerpo perdería un campo.
      LCampos := TrimLeft(LEntrada).Split([#31], 5);
      if (Length(LCampos) < 5) or LVistos.ContainsKey(LCampos[0]) then
        Continue;
      LUno := Default(TResultadoTodo);
      LUno.Clase := 'commit';
      LUno.Fecha := LCampos[1];
      LUno.Agente := LCampos[2];
      LUno.Titulo := EnUnaLinea(Copy(LCampos[0], 1, 10) + ' ' + LCampos[3], MaxTitulo);
      LUno.Extracto := EnUnaLinea(LCampos[4], LargoExtracto);
      LUno.Trabajo := ATrabajo;
      LVistos.Add(LCampos[0], LUno);
    end;
  end;

begin
  LVistos := TDictionary<string, TResultadoTodo>.Create;
  try
    LComunes := ['--no-optional-locks', 'log', '-z', '-n', IntToStr(TBuscadorTodo.MaxPorFuente + 1),
      '--date=format-local:%Y-%m-%d %H:%M:%S', Formato];
    if ARecogida.Desde <> '' then
      LComunes := LComunes + ['--since=' + ARecogida.Desde];
    LReloj := TStopwatch.StartNew;
    for LTrabajo in TrabajosBuscados(AFiltro) do
    begin
      if LReloj.Elapsed.TotalSeconds > TBuscadorTodo.SegundosCommits then
      begin
        ARespuesta.Aviso := Tr('No dio tiempo a mirar los commits de todos los trabajos: elige uno en el filtro.');
        Break;
      end;
      if not TDirectory.Exists(LTrabajo.RutaRaiz) then
        Continue;
      // En el mensaje. Las palabras van tal cual se escribieron: git no iguala los acentos.
      LArgumentos := ['-i', '-F', '--all-match'];
      for LPalabra in TRegEx.Replace(AFiltro.Texto, '"', '').Trim.Split([' '], TStringSplitOptions.ExcludeEmpty) do
        LArgumentos := LArgumentos + ['--grep=' + LPalabra];
      if AFiltro.Agente <> '' then
        LArgumentos := LArgumentos + ['--author=' + AFiltro.Agente];
      Leer(LArgumentos + ['--', '.'], LTrabajo.Nombre, LTrabajo.RutaRaiz);
      // Y en los nombres de archivo, si se busca una sola palabra que puede serlo.
      if TRegEx.IsMatch(AFiltro.Texto.Trim, '^[\w.\-]{3,}$') then
      begin
        LArgumentos := [];
        if AFiltro.Agente <> '' then
          LArgumentos := ['-i', '-F', '--author=' + AFiltro.Agente];
        Leer(LArgumentos + ['--', ':(icase,glob)**/*' + AFiltro.Texto.Trim + '*'], LTrabajo.Nombre, LTrabajo.RutaRaiz);
      end;
    end;
    LEncargos := EncargosDe(LVistos.Keys.ToArray);
    try
      for LClave in LVistos.Keys do
      begin
        LResultado := LVistos[LClave];
        if LEncargos.TryGetValue(LClave, LEncargo) then
          LResultado.Enlace := '/encargo?id=' + IntToStr(LEncargo);
        ARecogida.Anadir(LResultado);
      end;
    finally
      LEncargos.Free;
    end;
  finally
    LVistos.Free;
  end;
end;

procedure BuscarBitacora(ARecogida: TRecogida);
const
  Texto = '(a.resumen || char(10) || a.detalle || char(10) || a.archivos || char(10) || a.commit_git)';
var
  LSql: string;
  LValores: TList<Variant>;
begin
  LValores := TList<Variant>.Create;
  try
    LSql := 'SELECT a.fecha, a.resumen, a.trabajo, a.cliente, a.sesion, a.tipo, a.resultado, ' + Texto +
      ' FROM acciones_agente a WHERE a.fecha >= ?';
    LValores.Add(ARecogida.Desde);
    ARecogida.Filtrar(Texto, LSql, LValores);
    Recorrer(LSql + ' ORDER BY a.id DESC', LValores.ToArray,
      function(AConsulta: TFDQuery): Boolean
      var
        LResultado: TResultadoTodo;
      begin
        LResultado := Default(TResultadoTodo);
        LResultado.Clase := AConsulta.Fields[5].AsString + ' · ' + AConsulta.Fields[6].AsString;
        LResultado.Fecha := AConsulta.Fields[0].AsString;
        LResultado.Titulo := AConsulta.Fields[1].AsString;
        LResultado.Trabajo := AConsulta.Fields[2].AsString;
        LResultado.Agente := AConsulta.Fields[3].AsString + ' ' + AConsulta.Fields[4].AsString;
        LResultado.Enlace := '/bitacora?dias=3650&sesion=' + TNetEncoding.URL.Encode(AConsulta.Fields[4].AsString);
        ARecogida.Ofrecer(LResultado, AConsulta.Fields[7].AsString);
        Result := not ARecogida.Lleno;
      end);
  finally
    LValores.Free;
  end;
end;

{$IFNDEF SIN_GUGULLM}
procedure BuscarGugu(ASobres, AArchivados: TRecogida);
var
  LSesion: TSesionGuguLlm;
  LSobre: TSobreAlmacenado;
  LLeido: TSobreGuguLlm;
  LCapturado: TCapturadoGugu;
  LResultado: TResultadoTodo;
  LError, LTexto: string;
begin
  for LCapturado in TCapturadosGugu.Listar(TCapturadosGugu.MaxListado) do
  begin
    if AArchivados.Lleno then
      Break;
    LResultado := Default(TResultadoTodo);
    LResultado.Clase := Tr('archivado en GuGu');
    LResultado.Fecha := LCapturado.Inicio;
    LResultado.Titulo := LCapturado.Peticion;
    LResultado.Trabajo := LCapturado.Trabajos;
    LResultado.Agente := LCapturado.Cliente;
    LResultado.Enlace := '/dialogo?id=' + LCapturado.Id;
    AArchivados.Ofrecer(LResultado, LCapturado.Peticion + #10 + LCapturado.Respuesta + #10 + LCapturado.Archivos + #10 +
      LCapturado.Commits);
  end;
  for LSesion in TAlmacenGuguLlm.ListarSesiones(TAlmacenGuguLlm.MaxSesiones) do
    for LSobre in TAlmacenGuguLlm.ListarSobres(LSesion.Id, '', '', False, TAlmacenGuguLlm.MaxSobres) do
    begin
      if ASobres.Lleno then
        Exit;
      LTexto := LSobre.Resumen;
      if TAlmacenGuguLlm.Legible(LSobre, LLeido, LError) then
        LTexto := LLeido.Texto + LLeido.DatosJson;
      LResultado := Default(TResultadoTodo);
      LResultado.Clase := Tr('sobre');
      LResultado.Fecha := LSobre.Creado;
      LResultado.Titulo := LSobre.Emisor + ' → ' + LSobre.Receptor + ' · ' + LSobre.Intencion + IfThen(LSobre.Valido, '',
        ' (' + Tr('rechazado') + ')');
      LResultado.Agente := LSobre.Emisor + ' ' + LSobre.Receptor;
      LResultado.Enlace := '/sobres-gugu/sesion?id=' + TNetEncoding.URL.Encode(LSesion.Id);
      ASobres.Ofrecer(LResultado, LTexto);
    end;
end;
{$ENDIF}

procedure BuscarBuzon(ARecogida: TRecogida);
var
  LSql: string;
  LValores: TList<Variant>;
begin
  LValores := TList<Variant>.Create;
  try
    LSql := 'SELECT b.creado, b.origen, b.destino, b.cuerpo FROM buzon b WHERE b.creado >= ?';
    LValores.Add(ARecogida.Desde);
    ARecogida.Filtrar('b.cuerpo', LSql, LValores);
    Recorrer(LSql + ' ORDER BY b.id DESC', LValores.ToArray,
      function(AConsulta: TFDQuery): Boolean
      var
        LResultado: TResultadoTodo;
      begin
        LResultado := Default(TResultadoTodo);
        LResultado.Clase := Tr('mensaje del buzón');
        LResultado.Fecha := AConsulta.Fields[0].AsString;
        LResultado.Titulo := AConsulta.Fields[1].AsString + ' → ' + AConsulta.Fields[2].AsString;
        LResultado.Agente := AConsulta.Fields[1].AsString + ' ' + AConsulta.Fields[2].AsString;
        ARecogida.Ofrecer(LResultado, AConsulta.Fields[3].AsString);
        Result := not ARecogida.Lleno;
      end);
  finally
    LValores.Free;
  end;
end;

procedure BuscarCodigo(const AFiltro: TFiltroTodo; var ARespuesta: TRespuestaTodo);
var
  LConsulta: TConsulta;
  LArchivo: TArchivoEncontrado;
  LResultado: TResultadoTodo;
  LTotal: Integer;
begin
  LConsulta := TParserConsulta.Analizar(AFiltro.Texto);
  if AFiltro.Trabajo <> '' then
    LConsulta.Raiz := AFiltro.Trabajo;
  if not LConsulta.TieneTextoLibre then
    Exit;
  for LArchivo in TBuscador.Contenido(LConsulta, 1, LTotal) do
  begin
    if Length(ARespuesta.Resultados) >= TBuscadorTodo.MaxPorFuente then
      Break;
    LResultado := Default(TResultadoTodo);
    LResultado.Clase := Tr('código');
    LResultado.Titulo := LArchivo.Ruta;
    LResultado.Trabajo := LArchivo.Raiz;
    LResultado.Enlace := '/archivo/ver?id=' + IntToStr(LArchivo.Id);
    if Length(LArchivo.Lineas) > 0 then
    begin
      LResultado.Extracto := EnUnaLinea(IntToStr(LArchivo.Lineas[0].Numero) + ': ' + LArchivo.Lineas[0].Texto, LargoExtracto);
      LResultado.Enlace := LResultado.Enlace + '&linea=' + IntToStr(LArchivo.Lineas[0].Numero);
    end;
    ARespuesta.Resultados := ARespuesta.Resultados + [LResultado];
  end;
  ARespuesta.HayMas := LTotal > Length(ARespuesta.Resultados);
end;

class function TBuscadorTodo.Buscar(AFuente: TFuenteTodo; const AFiltro: TFiltroTodo): TRespuestaTodo;
var
  LUna, LDos, LTres: TRecogida;
  LFiltro: TFiltroTodo;
begin
  Result := Default(TRespuestaTodo);
  LFiltro := AFiltro;
  LFiltro.Texto := Trim(AFiltro.Texto);
  LFiltro.Trabajo := Trim(AFiltro.Trabajo);
  LFiltro.Agente := Trim(AFiltro.Agente);
  if Length(Palabras(LFiltro.Texto)) = 0 then
    Exit;
  if AFuente = ftCodigo then
  begin
    if (LFiltro.Agente <> '') or (LFiltro.Dias > 0) then
      Result.Aviso := Tr('El código es el de ahora: no se busca al filtrar por agente o por días.')
    else
      BuscarCodigo(LFiltro, Result);
    Exit;
  end;
  if (AFuente = ftDialogos) and (LFiltro.Trabajo <> '') then
    Result.Aviso := Tr('Los sobres y los mensajes del buzón no dicen de qué trabajo son: no salen al filtrar por trabajo.');
  LUna := TRecogida.Create(LFiltro);
  // Cada clase con su cupo: si no, la primera que lo llena taparía a las demás.
  LDos := TRecogida.Create(LFiltro);
  LTres := TRecogida.Create(LFiltro);
  try
    case AFuente of
      ftEncargos: BuscarEncargos(LUna);
      ftDecisiones: BuscarDecisiones(LUna, LDos, LTres, LFiltro, Result);
      ftCommits: BuscarCommits(LUna, LFiltro, Result);
      ftBitacora: BuscarBitacora(LUna);
    else
{$IFNDEF SIN_GUGULLM}
      if LFiltro.ConGugu then
        BuscarGugu(LDos, LUna);
{$ENDIF}
      BuscarBuzon(LTres);
    end;
    LUna.Entregar(Result);
    LDos.Entregar(Result);
    LTres.Entregar(Result);
  finally
    LTres.Free;
    LDos.Free;
    LUna.Free;
  end;
end;

end.
