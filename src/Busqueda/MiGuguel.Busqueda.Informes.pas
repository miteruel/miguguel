// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Informes;

interface

uses
  System.SysUtils;

type
  /// <summary>Una rutina que ningún otro sitio del código indexado parece usar.</summary>
  TRutinaSinUsos = record
    ArchivoId: Integer;
    Ruta: string;
    /// <summary>'TCliente.Guardar', o solo el nombre si no tiene clase.</summary>
    Nombre: string;
    LineaInicio: Integer;
    LineaFin: Integer;
  end;

  /// <summary>
  /// Rutinas sin usos, calculadas por trabajo en pocas pasadas: los usos de cada nombre en el trabajo se cuentan una vez
  /// (referencias menos declaraciones) y solo las rutinas que quedan se comprueban una a una (visibilidad de las sueltas,
  /// override de los métodos). Antes era una subconsulta por rutina sobre todo el índice: 503 s en el servidor del usuario.
  /// </summary>
  TRutinasMuertas = class sealed
  public
    /// <summary>Trabajos con archivos que cumplen ACondicion (alias a de archivos; con ' AND ' delante).</summary>
    class function Trabajos(const ACondicion: string; const AValores: TArray<Variant>): TArray<Integer>; static;
    /// <summary>
    /// Rutinas (procedure y function con cuerpo) del trabajo sin ningún uso que pueda verlas: un método, ninguna
    /// referencia a su nombre en el trabajo que no sea una declaración, y que no sea override; una suelta, ninguna en su
    /// unidad ni en las que la usan. El resultado se guarda hasta que el trabajo se vuelva a indexar (estado y fechas
    /// de la última indexación); mientras se indexa no se guarda.
    /// </summary>
    class function DeTrabajo(ATrabajoId: Integer): TArray<TRutinaSinUsos>; static;
    /// <summary>Olvida lo guardado (para las pruebas).</summary>
    class procedure Olvidar; static;
  end;

  /// <summary>Cuántos archivos de un trabajo se ignoraron por un motivo.</summary>
  TResumenIgnorados = record
    Trabajo: string;
    Motivo: string;
    Cantidad: Integer;
  end;

  TArchivoIgnorado = record
    Trabajo: string;
    Ruta: string;
    Motivo: string;
    Detalle: string;
  end;

  TCoberturaVectores = record
    Trabajo: string;
    Fragmentos: Integer;
    ConVector: Integer;
  end;

  TUltimaIndexacion = record
    Trabajo: string;
    Estado: string;
    FechaFin: string;
    UltimoError: string;
  end;

  TResumenCambios = record
    Trabajo: string;
    Tipo: string;
    Cantidad: Integer;
    Fecha: string;
  end;

  TCambio = record
    Trabajo: string;
    Tipo: string;
    Ruta: string;
    Fecha: string;
    /// <summary>Id del archivo si sigue indexado (para enlazar al visor), o 0.</summary>
    ArchivoId: Integer;
  end;

  TArchivoProyecto = record
    ArchivoId: Integer;
    Ruta: string;
    Nombre: string;
    Trabajo: string;
    Miembros: Integer;
  end;

  TMiembroResuelto = record
    /// <summary>Ruta tal como está escrita en el proyecto.</summary>
    Ruta: string;
    /// <summary>Archivo indexado que corresponde, o 0 si no se encuentra.</summary>
    ArchivoId: Integer;
  end;

  TUnidadHuerfana = record
    ArchivoId: Integer;
    Ruta: string;
  end;

  /// <summary>
  /// Informes sobre el índice: rutinas sin usos, salud de la indexación, cambios de la última ejecución y proyectos de
  /// Delphi. Todos aceptan raíz (nombre de un trabajo) y carpeta como ámbito opcional. Solo leen: cada método toma la
  /// conexión de lectura (antes el cerrojo de escritura, que paraba la web y el indexado mientras duraban) y usa una
  /// consulta propia.
  /// </summary>
  TInformes = class sealed
  public const
    PorPagina = 50;
    MaxLista = 100;
    /// <summary>
    /// Rutinas (procedure y function con cuerpo) sin ningún uso que pueda verlas en su trabajo (TRutinasMuertas),
    /// las más largas primero. Es una pista, no una prueba: no ve el uso por RTTI ni los manejadores de eventos de un
    /// .dfm o .fmx no indexado (los de uno indexado sí cuentan como uso). Dos métodos homónimos se distinguen si la
    /// llamada lleva delante algo de tipo conocido (referencias.tipo, v53); si no, cualquier llamada los salva a los
    /// dos. ATamano: rutinas por página (0 = PorPagina); muertas_confianza pide de una vez las que antes leía en veinte
    /// páginas, cada una con su recuento.
    /// </summary>
    /// <summary>ATamano: cuántas por página (0, las de siempre; MaxInt, todas en la primera).</summary>
    class function SinUsos(const ARaiz, ACarpeta: string; APagina: Integer; out ATotal: Integer;
      ATamano: Integer = 0): TArray<TRutinaSinUsos>; static;
    class function ResumenDeIgnorados(const ARaiz: string): TArray<TResumenIgnorados>; static;
    class function Ignorados(const ARaiz, AMotivo: string; APagina: Integer; out ATotal: Integer): TArray<TArchivoIgnorado>; static;
    /// <summary>Archivos .pas indexados sin ningún símbolo: puede ser un fallo del analizador (o un archivo vacío).</summary>
    class function PasSinSimbolos(const ARaiz, ACarpeta: string): TArray<TUnidadHuerfana>; static;
    class function Cobertura(const AModelo, ARaiz: string): TArray<TCoberturaVectores>; static;
    class function Indexaciones(const ARaiz: string): TArray<TUltimaIndexacion>; static;
    class function ResumenDeCambios(const ARaiz: string): TArray<TResumenCambios>; static;
    class function Cambios(const ARaiz, ATipo: string; APagina: Integer; out ATotal: Integer): TArray<TCambio>; static;
    class function Proyectos(const ARaiz, ACarpeta: string): TArray<TArchivoProyecto>; static;
    class function Miembros(AArchivoProyecto: Integer): TArray<TMiembroResuelto>; static;
    /// <summary>
    /// Unidades .pas que no están en ningún proyecto indexado y que ninguna otra unidad indexada usa. Solo es fiable si
    /// los .dpr o .dproj del código están indexados (extensiones del trabajo).
    /// </summary>
    class function Huerfanas(const ARaiz, ACarpeta: string): TArray<TUnidadHuerfana>; static;
    /// <summary>True si hay algún archivo de proyecto con miembros indexado.</summary>
    class function HayProyectos: Boolean; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Math,
  System.StrUtils,
  System.SyncObjs,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Ambito,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Datos.UsosVisibles,
  MiGuguel.Nucleo.Perfil,
  MiGuguel.Nucleo.Rutas;

const
  EscapeLike = '~';
  TiposRutina = '''procedure'', ''function''';

type
  TConsultaPropia = class sealed
  public
    class function Abrir(const ASql: string; const AValores: TArray<Variant>): TFDQuery; static;
  end;

class function TConsultaPropia.Abrir(const ASql: string; const AValores: TArray<Variant>): TFDQuery;
begin
  Result := TFDQuery.Create(nil);
  try
    Result.Connection := TFabricaConexiones.Conexion;
    Result.Open(ASql, AValores);
  except
    Result.Free;
    raise;
  end;
end;

/// <summary>Condición de ámbito sobre archivos (alias a) y sus valores, en el orden de los '?'.</summary>
procedure Ambito(const ARaiz, ACarpeta: string; out ASql: string; out AValores: TArray<Variant>);
var
  LRuta: string;
begin
  // Los trabajos ocultos no salen en los informes de código.
  ASql := ' AND ' + CondicionTrabajoVisible('a.trabajo_id');
  AValores := nil;
  if ARaiz <> '' then
  begin
    ASql := ASql + ' AND a.trabajo_id IN (SELECT id FROM trabajos WHERE nombre = ? COLLATE NOCASE)';
    AValores := [ARaiz];
  end;
  if ACarpeta <> '' then
  begin
    try
      LRuta := TRutas.Minusculas(TRutas.Normalizar(ACarpeta));
    except
      LRuta := TRutas.Minusculas(ACarpeta);
    end;
    if not LRuta.EndsWith('\') then
      LRuta := LRuta + '\';
    LRuta := StringReplace(LRuta, EscapeLike, EscapeLike + EscapeLike, [rfReplaceAll]);
    LRuta := StringReplace(LRuta, '%', EscapeLike + '%', [rfReplaceAll]);
    LRuta := StringReplace(LRuta, '_', EscapeLike + '_', [rfReplaceAll]);
    ASql := ASql + ' AND a.ruta_minusculas LIKE ? ESCAPE ''' + EscapeLike + '''';
    AValores := AValores + [LRuta + '%'];
  end;
end;

/// <summary>Filtro por trabajo (alias t).</summary>
procedure FiltroTrabajo(const ARaiz: string; out ASql: string; out AValores: TArray<Variant>);
begin
  ASql := '';
  AValores := nil;
  if ARaiz <> '' then
  begin
    ASql := ' AND t.nombre = ? COLLATE NOCASE';
    AValores := [ARaiz];
  end;
end;

function Pagina(APagina: Integer): Integer;
begin
  if APagina < 1 then
    Result := 0
  else
    Result := (APagina - 1) * TInformes.PorPagina;
end;

type
  TMuertasGuardadas = record
    Sello: string;
    Rutinas: TArray<TRutinaSinUsos>;
  end;

var
  GCerrojoMuertas: TCriticalSection;
  GMuertas: TDictionary<Integer, TMuertasGuardadas>;

/// <summary>Sello de la última indexación de un trabajo; vacío si se está indexando (no se guarda nada).</summary>
function SelloDeTrabajo(ATrabajoId: Integer): string;
begin
  Result := TRepositorioTrabajos.SelloIndexacion(TFabricaConexiones.Conexion, ATrabajoId);
end;

function CalcularMuertas(ATrabajoId: Integer): TArray<TRutinaSinUsos>; forward;

class function TRutinasMuertas.DeTrabajo(ATrabajoId: Integer): TArray<TRutinaSinUsos>;
var
  LSello: string;
  LGuardadas: TMuertasGuardadas;
begin
  LSello := SelloDeTrabajo(ATrabajoId);
  if LSello <> '' then
  begin
    GCerrojoMuertas.Enter;
    try
      if GMuertas.TryGetValue(ATrabajoId, LGuardadas) and (LGuardadas.Sello = LSello) then
        Exit(LGuardadas.Rutinas);
    finally
      GCerrojoMuertas.Leave;
    end;
  end;
  Result := CalcularMuertas(ATrabajoId);
  if LSello <> '' then
  begin
    LGuardadas.Sello := LSello;
    LGuardadas.Rutinas := Result;
    GCerrojoMuertas.Enter;
    try
      GMuertas.AddOrSetValue(ATrabajoId, LGuardadas);
    finally
      GCerrojoMuertas.Leave;
    end;
  end;
end;

class procedure TRutinasMuertas.Olvidar;
begin
  GCerrojoMuertas.Enter;
  try
    GMuertas.Clear;
  finally
    GCerrojoMuertas.Leave;
  end;
end;

/// <summary>Una consulta propia dentro de su propia sección de lectura: el cerrojo se suelta entre una y otra.</summary>
procedure LeerFilas(const ASql: string; const AValores: TArray<Variant>; const AFila: TProc<TFDQuery>);
var
  LConsulta: TFDQuery;
begin
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta := TConsultaPropia.Abrir(ASql, AValores);
    try
      while not LConsulta.Eof do
      begin
        AFila(LConsulta);
        LConsulta.Next;
      end;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

type
  TCandidataMuerta = record
    Rutina: TRutinaSinUsos;
    Metodo: Boolean;
    Minusculas: string;
  end;

function CalcularMuertas(ATrabajoId: Integer): TArray<TRutinaSinUsos>;
const
  RutinasConConstructores = '''procedure'', ''function'', ''constructor'', ''destructor''';
  /// <summary>
  /// Archivos por tanda: cada consulta va por tandas de archivos, soltando el cerrojo de lectura entre una y otra, para que
  /// ninguna retenga las demás lecturas más de un par de segundos (en proyecto-d, 6000 archivos y 4 millones de referencias,
  /// la agregación de golpe retenía la lectura 11 s).
  /// </summary>
  ArchivosPorTanda = 150;
var
  LReferencias, LDeclaraciones: TDictionary<string, Integer>;
  // Por nombre, las referencias de cada tipo de calificador (vacío: sin tipo). Distingue métodos homónimos de clases distintas.
  LPorTipo: TObjectDictionary<string, TDictionary<string, Integer>>;
  LHerencia: THerencia;
  LOverride, LVisibles: TDictionary<string, Boolean>;
  LCandidatas: TList<TCandidataMuerta>;
  LArchivos: TList<Integer>;
  LLista: TList<TRutinaSinUsos>;
  LCandidata: TCandidataMuerta;
  LHayMetodos, LHaySueltas, LUsada: Boolean;
  LTotal, LDeclaradas, I: Integer;
  LMedida: IMedida;
  LRango: TArray<Variant>;
begin
  LReferencias := TDictionary<string, Integer>.Create;
  LPorTipo := TObjectDictionary<string, TDictionary<string, Integer>>.Create([doOwnsValues]);
  LHerencia := nil;
  LDeclaraciones := TDictionary<string, Integer>.Create;
  LOverride := TDictionary<string, Boolean>.Create;
  LVisibles := TDictionary<string, Boolean>.Create;
  LCandidatas := TList<TCandidataMuerta>.Create;
  LArchivos := TList<Integer>.Create;
  LLista := TList<TRutinaSinUsos>.Create;
  try
    // 1. Cuántas referencias tiene cada nombre en el trabajo y en cuántas líneas se declara una rutina con ese nombre
    //    (el analizador anota el nombre también ahí). Un nombre se usa si tiene más referencias que declaraciones. Antes
    //    era una subconsulta por rutina sobre todo el índice: 503 s en el servidor del usuario. Los formularios (.dfm,
    //    .fmx) no declaran: el «procedure» que su analizador anota en «OnClick = Boton1Click» es el enganche del
    //    manejador, un uso; contado como declaración anulaba su propia referencia y el manejador salía como muerto.
    LeerFilas('SELECT id FROM archivos WHERE trabajo_id = ? ORDER BY id', [ATrabajoId],
      procedure(AFila: TFDQuery)
      begin
        LArchivos.Add(AFila.Fields[0].AsInteger);
      end);
    LMedida := TPerfil.Medir('informes.sin_usos.referencias');
    I := 0;
    while I < LArchivos.Count do
    begin
      LRango := [ATrabajoId, LArchivos[I], LArchivos[Min(I + ArchivosPorTanda, LArchivos.Count) - 1]];
      LeerFilas('SELECT r.nombre, r.tipo, COUNT(*) FROM referencias r JOIN archivos ra ON ra.id = r.archivo_id ' +
        'WHERE ra.trabajo_id = ? AND ra.id BETWEEN ? AND ? GROUP BY r.nombre, r.tipo', LRango,
        procedure(AFila: TFDQuery)
        var
          LPrevio: Integer;
          LTipos: TDictionary<string, Integer>;
        begin
          if not LReferencias.TryGetValue(AFila.Fields[0].AsString, LPrevio) then
            LPrevio := 0;
          LReferencias.AddOrSetValue(AFila.Fields[0].AsString, LPrevio + AFila.Fields[2].AsInteger);
          if not LPorTipo.TryGetValue(AFila.Fields[0].AsString, LTipos) then
          begin
            LTipos := TDictionary<string, Integer>.Create;
            LPorTipo.Add(AFila.Fields[0].AsString, LTipos);
          end;
          if not LTipos.TryGetValue(AFila.Fields[1].AsString, LPrevio) then
            LPrevio := 0;
          LTipos.AddOrSetValue(AFila.Fields[1].AsString, LPrevio + AFila.Fields[2].AsInteger);
        end);
      LeerFilas('SELECT s.nombre_minusculas, COUNT(DISTINCT s.archivo_id * 1048576 + s.linea_inicio) FROM simbolos s ' +
        'JOIN archivos ra ON ra.id = s.archivo_id WHERE ra.trabajo_id = ? AND ra.id BETWEEN ? AND ? AND s.tipo IN (' +
        RutinasConConstructores + ') AND ra.ruta_minusculas NOT LIKE ''%.dfm'' AND ra.ruta_minusculas NOT LIKE ' +
        '''%.fmx'' GROUP BY s.nombre_minusculas', LRango,
        procedure(AFila: TFDQuery)
        var
          LPrevio: Integer;
        begin
          if not LDeclaraciones.TryGetValue(AFila.Fields[0].AsString, LPrevio) then
            LPrevio := 0;
          LDeclaraciones.AddOrSetValue(AFila.Fields[0].AsString, LPrevio + AFila.Fields[1].AsInteger);
        end);
      Inc(I, ArchivosPorTanda);
    end;

    LHerencia := THerencia.DeTrabajo(ATrabajoId);
    // 2. Las rutinas candidatas: una por archivo y nombre (la declaración más larga, que es la implementación). Se
    //    quedan las que pueden estar muertas: un método con el nombre sin usar en el trabajo, o una suelta (que además
    //    tiene que verse desde su unidad o una que la use).
    LMedida := TPerfil.Medir('informes.sin_usos.candidatas');
    LHayMetodos := False;
    LHaySueltas := False;
    I := 0;
    while I < LArchivos.Count do
    begin
      LRango := [ATrabajoId, LArchivos[I], LArchivos[Min(I + ArchivosPorTanda, LArchivos.Count) - 1]];
      Inc(I, ArchivosPorTanda);
      LeerFilas('SELECT a.id, a.ruta, COALESCE(s.padre, ''''), s.nombre, s.nombre_minusculas, s.linea_inicio, ' +
        's.linea_fin FROM simbolos s JOIN archivos a ON a.id = s.archivo_id WHERE a.trabajo_id = ? AND a.id BETWEEN ? ' +
        'AND ? AND s.tipo IN (' + TiposRutina + ') AND s.linea_fin > s.linea_inicio AND NOT EXISTS (SELECT 1 FROM ' +
        'simbolos s3 WHERE s3.archivo_id = s.archivo_id AND s3.nombre_minusculas = s.nombre_minusculas AND s3.tipo IN (' +
        TiposRutina + ') AND s3.id <> s.id AND (s3.linea_fin - s3.linea_inicio) > (s.linea_fin - s.linea_inicio))', LRango,
        procedure(AFila: TFDQuery)
        var
          LNueva: TCandidataMuerta;
          LPadre, LClase: string;
          LRefs, LDecl: Integer;
          LTipos: TDictionary<string, Integer>;
          LPar: TPair<string, Integer>;
        begin
          LNueva.Minusculas := AFila.Fields[4].AsString;
          LPadre := AFila.Fields[2].AsString;
          LNueva.Metodo := LPadre <> '';
          if not LReferencias.TryGetValue(LNueva.Minusculas, LRefs) then
            LRefs := 0;
          // Un método solo cuenta las referencias que pueden llegar a su clase: sin tipo, de un tipo de fuera del trabajo o de
          // uno de su familia. «LA.Leer» con LA: TA no salva a TB.Leer.
          if LNueva.Metodo and LPorTipo.TryGetValue(LNueva.Minusculas, LTipos) then
          begin
            LClase := LowerCase(LPadre);
            if Pos('<', LClase) > 0 then
              LClase := Copy(LClase, 1, Pos('<', LClase) - 1);
            if LastDelimiter('.', LClase) > 0 then
              LClase := Copy(LClase, LastDelimiter('.', LClase) + 1, MaxInt);
            LRefs := 0;
            for LPar in LTipos do
              if LHerencia.PuedeLlegar(LPar.Key, LClase) then
                Inc(LRefs, LPar.Value);
          end;
          if not LDeclaraciones.TryGetValue(LNueva.Minusculas, LDecl) then
            LDecl := 0;
          if LNueva.Metodo and (LRefs > LDecl) then
            Exit;
          LNueva.Rutina.ArchivoId := AFila.Fields[0].AsInteger;
          LNueva.Rutina.Ruta := AFila.Fields[1].AsString;
          if LNueva.Metodo then
            LNueva.Rutina.Nombre := LPadre + '.' + AFila.Fields[3].AsString
          else
            LNueva.Rutina.Nombre := AFila.Fields[3].AsString;
          LNueva.Rutina.LineaInicio := AFila.Fields[5].AsInteger;
          LNueva.Rutina.LineaFin := AFila.Fields[6].AsInteger;
          LCandidatas.Add(LNueva);
          if LNueva.Metodo then
            LHayMetodos := True
          else if LRefs > LDecl then
            LHaySueltas := True;
        end);
    end;

    // 3. Los override del trabajo, de una vez: un override lo llama la clase base aunque nadie lo nombre.
    LMedida := TPerfil.Medir('informes.sin_usos.override');
    I := 0;
    while LHayMetodos and (I < LArchivos.Count) do
    begin
      LRango := [ATrabajoId, LArchivos[I], LArchivos[Min(I + ArchivosPorTanda, LArchivos.Count) - 1]];
      Inc(I, ArchivosPorTanda);
      LeerFilas('SELECT DISTINCT so.archivo_id, so.nombre_minusculas FROM simbolos so JOIN archivos ra ON ' +
        'ra.id = so.archivo_id JOIN lineas_fts lo ON lo.rowid = so.archivo_id * 4194304 + so.linea_inicio ' +
        'WHERE ra.trabajo_id = ? AND ra.id BETWEEN ? AND ? AND so.tipo IN (' + TiposRutina + ') AND lo.texto LIKE ' +
        '''%override%''', LRango,
        procedure(AFila: TFDQuery)
        begin
          LOverride.AddOrSetValue(AFila.Fields[0].AsString + '|' + AFila.Fields[1].AsString, True);
        end);
    end;

    // 4. Las sueltas cuyo nombre se usa en el trabajo: ¿desde su unidad o desde una que la use? Por tandas de archivos,
    //    soltando el cerrojo entre una y otra (en proyecto-d, 6000 archivos, son unos 40 s en total).
    LMedida := TPerfil.Medir('informes.sin_usos.visibilidad');
    if LHaySueltas then
    begin
      I := 0;
      while I < LArchivos.Count do
      begin
        LeerFilas('WITH c AS (SELECT DISTINCT s.archivo_id AS aid, s.nombre_minusculas AS nm, ' +
          'COALESCE(u.nombre_minusculas, '''') AS un FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
          'LEFT JOIN simbolos u ON u.archivo_id = s.archivo_id AND u.tipo = ''unit'' WHERE a.trabajo_id = ? ' +
          'AND a.id BETWEEN ? AND ? AND s.tipo IN (' + TiposRutina + ') AND COALESCE(s.padre, '''') = '''' ' +
          'AND s.linea_fin > s.linea_inicio) SELECT aid, nm FROM c WHERE EXISTS (SELECT 1 FROM referencias r ' +
          'WHERE r.nombre = c.nm AND (r.archivo_id = c.aid OR r.archivo_id IN (SELECT d.archivo_id FROM dependencias d ' +
          'WHERE d.unidad = c.un)) AND NOT EXISTS (SELECT 1 FROM simbolos dc WHERE dc.archivo_id = r.archivo_id ' +
          'AND dc.nombre_minusculas = r.nombre AND dc.linea_inicio = r.linea AND dc.tipo IN (' +
          RutinasConConstructores + ')))',
          [ATrabajoId, LArchivos[I], LArchivos[Min(I + ArchivosPorTanda, LArchivos.Count) - 1]],
          procedure(AFila: TFDQuery)
          begin
            LVisibles.AddOrSetValue(AFila.Fields[0].AsString + '|' + AFila.Fields[1].AsString, True);
          end);
        Inc(I, ArchivosPorTanda);
      end;
    end;
    LMedida := nil;

    // 5. Lo que queda muerto.
    for LCandidata in LCandidatas do
    begin
      if LCandidata.Metodo then
        LUsada := LOverride.ContainsKey(IntToStr(LCandidata.Rutina.ArchivoId) + '|' + LCandidata.Minusculas)
      else
      begin
        if not LReferencias.TryGetValue(LCandidata.Minusculas, LTotal) then
          LTotal := 0;
        if not LDeclaraciones.TryGetValue(LCandidata.Minusculas, LDeclaradas) then
          LDeclaradas := 0;
        LUsada := (LTotal > LDeclaradas) and
          LVisibles.ContainsKey(IntToStr(LCandidata.Rutina.ArchivoId) + '|' + LCandidata.Minusculas);
      end;
      if not LUsada then
        LLista.Add(LCandidata.Rutina);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
    LArchivos.Free;
    LCandidatas.Free;
    LVisibles.Free;
    LOverride.Free;
    LDeclaraciones.Free;
    LHerencia.Free;
    LPorTipo.Free;
    LReferencias.Free;
  end;
end;

class function TRutinasMuertas.Trabajos(const ACondicion: string; const AValores: TArray<Variant>): TArray<Integer>;
var
  LConsulta: TFDQuery;
  LLista: TList<Integer>;
begin
  LLista := TList<Integer>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT DISTINCT a.trabajo_id FROM archivos a WHERE 1 = 1' + ACondicion + ' ORDER BY 1', AValores);
      while not LConsulta.Eof do
      begin
        LLista.Add(LConsulta.Fields[0].AsInteger);
        LConsulta.Next;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TInformes.SinUsos(const ARaiz, ACarpeta: string; APagina: Integer;
  out ATotal: Integer; ATamano: Integer): TArray<TRutinaSinUsos>;
var
  LAmbito, LCarpeta: string;
  LValores: TArray<Variant>;
  LTodas: TList<TRutinaSinUsos>;
  LRutina: TRutinaSinUsos;
  LTrabajo, I, LDesde: Integer;
begin
  ATotal := 0;
  Result := nil;
  if ATamano <= 0 then
    ATamano := PorPagina;
  Ambito(ARaiz, ACarpeta, LAmbito, LValores);
  LAmbito := LAmbito + TAmbito.SqlSinVendor('a');
  // La carpeta y vendor\ filtran lo calculado (que se guarda por trabajo entero), con la misma forma que Ambito.
  LCarpeta := '';
  if ACarpeta <> '' then
  begin
    try
      LCarpeta := TRutas.Minusculas(TRutas.Normalizar(ACarpeta));
    except
      LCarpeta := TRutas.Minusculas(ACarpeta);
    end;
    if not LCarpeta.EndsWith('\') then
      LCarpeta := LCarpeta + '\';
  end;
  LTodas := TList<TRutinaSinUsos>.Create;
  try
    for LTrabajo in TRutinasMuertas.Trabajos(LAmbito, LValores) do
      for LRutina in TRutinasMuertas.DeTrabajo(LTrabajo) do
        if ((LCarpeta = '') or TRutas.Minusculas(LRutina.Ruta).StartsWith(LCarpeta)) and
          not (TAmbito.ExcluirVendor and ContainsText(LRutina.Ruta, '\vendor\')) then
          LTodas.Add(LRutina);
    // Las más largas primero; a igual longitud, por ruta y línea (el orden de antes).
    LTodas.Sort(TComparer<TRutinaSinUsos>.Construct(
      function(const A, B: TRutinaSinUsos): Integer
      begin
        Result := (B.LineaFin - B.LineaInicio) - (A.LineaFin - A.LineaInicio);
        if Result = 0 then
          Result := CompareText(A.Ruta, B.Ruta);
        if Result = 0 then
          Result := A.LineaInicio - B.LineaInicio;
      end));
    ATotal := Integer(LTodas.Count);
    LDesde := Max(APagina - 1, 0) * ATamano;
    // Restando, y no sumando, ATamano puede ser MaxInt (todas).
    SetLength(Result, EnsureRange(ATotal - LDesde, 0, ATamano));
    for I := 0 to Integer(High(Result)) do
      Result[I] := LTodas[LDesde + I];
  finally
    LTodas.Free;
  end;
end;

class function TInformes.ResumenDeIgnorados(const ARaiz: string): TArray<TResumenIgnorados>;
var
  LFiltro: string;
  LValores: TArray<Variant>;
  LConsulta: TFDQuery;
  LLista: TList<TResumenIgnorados>;
  LResumen: TResumenIgnorados;
begin
  FiltroTrabajo(ARaiz, LFiltro, LValores);
  LLista := TList<TResumenIgnorados>.Create;
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta := TConsultaPropia.Abrir('SELECT t.nombre, i.motivo, COUNT(*) FROM ignorados i JOIN trabajos t ON ' +
        't.id = i.trabajo_id WHERE 1 = 1' + LFiltro + ' GROUP BY t.id, i.motivo ORDER BY t.nombre, i.motivo', LValores);
      try
        while not LConsulta.Eof do
        begin
          LResumen.Trabajo := LConsulta.Fields[0].AsString;
          LResumen.Motivo := LConsulta.Fields[1].AsString;
          LResumen.Cantidad := LConsulta.Fields[2].AsInteger;
          LLista.Add(LResumen);
          LConsulta.Next;
        end;
      finally
        LConsulta.Free;
      end;
      Result := LLista.ToArray;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LLista.Free;
  end;
end;

class function TInformes.Ignorados(const ARaiz, AMotivo: string; APagina: Integer;
  out ATotal: Integer): TArray<TArchivoIgnorado>;
var
  LFiltro, LDonde: string;
  LValores: TArray<Variant>;
  LConsulta: TFDQuery;
  LLista: TList<TArchivoIgnorado>;
  LArchivo: TArchivoIgnorado;
begin
  ATotal := 0;
  FiltroTrabajo(ARaiz, LFiltro, LValores);
  if AMotivo <> '' then
  begin
    LFiltro := LFiltro + ' AND i.motivo = ?';
    LValores := LValores + [AMotivo];
  end;
  LDonde := ' FROM ignorados i JOIN trabajos t ON t.id = i.trabajo_id WHERE 1 = 1' + LFiltro;
  LLista := TList<TArchivoIgnorado>.Create;
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta := TConsultaPropia.Abrir('SELECT COUNT(*)' + LDonde, LValores);
      try
        ATotal := Integer(LConsulta.Fields[0].AsLargeInt);
      finally
        LConsulta.Free;
      end;
      LConsulta := TConsultaPropia.Abrir('SELECT t.nombre, i.ruta, i.motivo, i.detalle' + LDonde +
        ' ORDER BY i.motivo, i.ruta LIMIT ' + IntToStr(PorPagina) + ' OFFSET ' + IntToStr(Pagina(APagina)), LValores);
      try
        while not LConsulta.Eof do
        begin
          LArchivo.Trabajo := LConsulta.Fields[0].AsString;
          LArchivo.Ruta := LConsulta.Fields[1].AsString;
          LArchivo.Motivo := LConsulta.Fields[2].AsString;
          LArchivo.Detalle := LConsulta.Fields[3].AsString;
          LLista.Add(LArchivo);
          LConsulta.Next;
        end;
      finally
        LConsulta.Free;
      end;
      Result := LLista.ToArray;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LLista.Free;
  end;
end;

class function TInformes.PasSinSimbolos(const ARaiz, ACarpeta: string): TArray<TUnidadHuerfana>;
var
  LAmbito: string;
  LValores: TArray<Variant>;
  LConsulta: TFDQuery;
  LLista: TList<TUnidadHuerfana>;
  LUnidad: TUnidadHuerfana;
begin
  Ambito(ARaiz, ACarpeta, LAmbito, LValores);
  LLista := TList<TUnidadHuerfana>.Create;
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta := TConsultaPropia.Abrir('SELECT a.id, a.ruta FROM archivos a WHERE a.extension = ''pas'' AND NOT EXISTS ' +
        '(SELECT 1 FROM simbolos s WHERE s.archivo_id = a.id)' + LAmbito + ' ORDER BY a.ruta_minusculas LIMIT ' +
        IntToStr(MaxLista), LValores);
      try
        while not LConsulta.Eof do
        begin
          LUnidad.ArchivoId := LConsulta.Fields[0].AsInteger;
          LUnidad.Ruta := LConsulta.Fields[1].AsString;
          LLista.Add(LUnidad);
          LConsulta.Next;
        end;
      finally
        LConsulta.Free;
      end;
      Result := LLista.ToArray;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LLista.Free;
  end;
end;

class function TInformes.Cobertura(const AModelo, ARaiz: string): TArray<TCoberturaVectores>;
var
  LFiltro: string;
  LValores: TArray<Variant>;
  LConsulta: TFDQuery;
  LLista: TList<TCoberturaVectores>;
  LCobertura: TCoberturaVectores;
  LTodos: TArray<Variant>;
begin
  FiltroTrabajo(ARaiz, LFiltro, LValores);
  LTodos := [AModelo];
  LTodos := LTodos + LValores;
  LLista := TList<TCoberturaVectores>.Create;
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta := TConsultaPropia.Abrir('SELECT t.nombre, COUNT(f.id), SUM(CASE WHEN EXISTS (SELECT 1 FROM embeddings e ' +
        'WHERE e.fragmento_id = f.id AND e.modelo = ?) THEN 1 ELSE 0 END) FROM trabajos t JOIN archivos a ON ' +
        'a.trabajo_id = t.id JOIN fragmentos f ON f.archivo_id = a.id WHERE 1 = 1' + LFiltro +
        ' GROUP BY t.id ORDER BY t.nombre', LTodos);
      try
        while not LConsulta.Eof do
        begin
          LCobertura.Trabajo := LConsulta.Fields[0].AsString;
          LCobertura.Fragmentos := LConsulta.Fields[1].AsInteger;
          LCobertura.ConVector := LConsulta.Fields[2].AsInteger;
          LLista.Add(LCobertura);
          LConsulta.Next;
        end;
      finally
        LConsulta.Free;
      end;
      Result := LLista.ToArray;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LLista.Free;
  end;
end;

class function TInformes.Indexaciones(const ARaiz: string): TArray<TUltimaIndexacion>;
var
  LFiltro: string;
  LValores: TArray<Variant>;
  LConsulta: TFDQuery;
  LLista: TList<TUltimaIndexacion>;
  LIndexacion: TUltimaIndexacion;
begin
  FiltroTrabajo(ARaiz, LFiltro, LValores);
  LLista := TList<TUltimaIndexacion>.Create;
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta := TConsultaPropia.Abrir('SELECT t.nombre, t.estado, COALESCE(t.fecha_fin, ''''), ' +
        'COALESCE(t.ultimo_error, '''') FROM trabajos t WHERE 1 = 1' + LFiltro + ' ORDER BY t.nombre', LValores);
      try
        while not LConsulta.Eof do
        begin
          LIndexacion.Trabajo := LConsulta.Fields[0].AsString;
          LIndexacion.Estado := LConsulta.Fields[1].AsString;
          LIndexacion.FechaFin := LConsulta.Fields[2].AsString;
          LIndexacion.UltimoError := LConsulta.Fields[3].AsString;
          LLista.Add(LIndexacion);
          LConsulta.Next;
        end;
      finally
        LConsulta.Free;
      end;
      Result := LLista.ToArray;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LLista.Free;
  end;
end;

class function TInformes.ResumenDeCambios(const ARaiz: string): TArray<TResumenCambios>;
var
  LFiltro: string;
  LValores: TArray<Variant>;
  LConsulta: TFDQuery;
  LLista: TList<TResumenCambios>;
  LResumen: TResumenCambios;
begin
  FiltroTrabajo(ARaiz, LFiltro, LValores);
  LLista := TList<TResumenCambios>.Create;
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta := TConsultaPropia.Abrir('SELECT t.nombre, c.tipo, COUNT(*), MAX(c.fecha) FROM cambios c JOIN trabajos t ' +
        'ON t.id = c.trabajo_id WHERE 1 = 1' + LFiltro + ' GROUP BY t.id, c.tipo ORDER BY t.nombre, c.tipo', LValores);
      try
        while not LConsulta.Eof do
        begin
          LResumen.Trabajo := LConsulta.Fields[0].AsString;
          LResumen.Tipo := LConsulta.Fields[1].AsString;
          LResumen.Cantidad := LConsulta.Fields[2].AsInteger;
          LResumen.Fecha := LConsulta.Fields[3].AsString;
          LLista.Add(LResumen);
          LConsulta.Next;
        end;
      finally
        LConsulta.Free;
      end;
      Result := LLista.ToArray;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LLista.Free;
  end;
end;

class function TInformes.Cambios(const ARaiz, ATipo: string; APagina: Integer; out ATotal: Integer): TArray<TCambio>;
var
  LFiltro, LDonde: string;
  LValores: TArray<Variant>;
  LConsulta: TFDQuery;
  LLista: TList<TCambio>;
  LCambio: TCambio;
begin
  ATotal := 0;
  FiltroTrabajo(ARaiz, LFiltro, LValores);
  if ATipo <> '' then
  begin
    LFiltro := LFiltro + ' AND c.tipo = ?';
    LValores := LValores + [ATipo];
  end;
  LDonde := ' FROM cambios c JOIN trabajos t ON t.id = c.trabajo_id WHERE 1 = 1' + LFiltro;
  LLista := TList<TCambio>.Create;
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta := TConsultaPropia.Abrir('SELECT COUNT(*)' + LDonde, LValores);
      try
        ATotal := Integer(LConsulta.Fields[0].AsLargeInt);
      finally
        LConsulta.Free;
      end;
      LConsulta := TConsultaPropia.Abrir('SELECT t.nombre, c.tipo, c.ruta, c.fecha, COALESCE((SELECT a.id FROM archivos a ' +
        'WHERE a.ruta = c.ruta), 0)' + LDonde + ' ORDER BY c.tipo, c.ruta LIMIT ' + IntToStr(PorPagina) + ' OFFSET ' +
        IntToStr(Pagina(APagina)), LValores);
      try
        while not LConsulta.Eof do
        begin
          LCambio.Trabajo := LConsulta.Fields[0].AsString;
          LCambio.Tipo := LConsulta.Fields[1].AsString;
          LCambio.Ruta := LConsulta.Fields[2].AsString;
          LCambio.Fecha := LConsulta.Fields[3].AsString;
          LCambio.ArchivoId := LConsulta.Fields[4].AsInteger;
          LLista.Add(LCambio);
          LConsulta.Next;
        end;
      finally
        LConsulta.Free;
      end;
      Result := LLista.ToArray;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LLista.Free;
  end;
end;

class function TInformes.Proyectos(const ARaiz, ACarpeta: string): TArray<TArchivoProyecto>;
var
  LAmbito: string;
  LValores: TArray<Variant>;
  LConsulta: TFDQuery;
  LLista: TList<TArchivoProyecto>;
  LProyecto: TArchivoProyecto;
begin
  Ambito(ARaiz, ACarpeta, LAmbito, LValores);
  LLista := TList<TArchivoProyecto>.Create;
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta := TConsultaPropia.Abrir('SELECT a.id, a.ruta, a.nombre, t.nombre, (SELECT COUNT(*) FROM ' +
        'proyecto_miembros m WHERE m.archivo_id = a.id) FROM archivos a JOIN trabajos t ON t.id = a.trabajo_id WHERE ' +
        'a.extension IN (''dpr'', ''dpk'', ''dproj'', ''groupproj'')' + LAmbito + ' ORDER BY a.ruta_minusculas LIMIT ' +
        IntToStr(MaxLista), LValores);
      try
        while not LConsulta.Eof do
        begin
          LProyecto.ArchivoId := LConsulta.Fields[0].AsInteger;
          LProyecto.Ruta := LConsulta.Fields[1].AsString;
          LProyecto.Nombre := LConsulta.Fields[2].AsString;
          LProyecto.Trabajo := LConsulta.Fields[3].AsString;
          LProyecto.Miembros := LConsulta.Fields[4].AsInteger;
          LLista.Add(LProyecto);
          LConsulta.Next;
        end;
      finally
        LConsulta.Free;
      end;
      Result := LLista.ToArray;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LLista.Free;
  end;
end;

class function TInformes.Miembros(AArchivoProyecto: Integer): TArray<TMiembroResuelto>;
var
  LConsulta: TFDQuery;
  LLista: TList<TMiembroResuelto>;
  LMiembro: TMiembroResuelto;
begin
  LLista := TList<TMiembroResuelto>.Create;
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta := TConsultaPropia.Abrir('SELECT m.ruta, COALESCE((SELECT a2.id FROM archivos a2 WHERE a2.ruta_minusculas = ' +
        'm.absoluta LIMIT 1), 0) FROM proyecto_miembros m WHERE m.archivo_id = ? ORDER BY m.ruta', [AArchivoProyecto]);
      try
        while not LConsulta.Eof do
        begin
          LMiembro.Ruta := LConsulta.Fields[0].AsString;
          LMiembro.ArchivoId := LConsulta.Fields[1].AsInteger;
          LLista.Add(LMiembro);
          LConsulta.Next;
        end;
      finally
        LConsulta.Free;
      end;
      Result := LLista.ToArray;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LLista.Free;
  end;
end;

class function TInformes.Huerfanas(const ARaiz, ACarpeta: string): TArray<TUnidadHuerfana>;
var
  LAmbito: string;
  LValores: TArray<Variant>;
  LConsulta: TFDQuery;
  LLista: TList<TUnidadHuerfana>;
  LUnidad: TUnidadHuerfana;
begin
  Ambito(ARaiz, ACarpeta, LAmbito, LValores);
  LLista := TList<TUnidadHuerfana>.Create;
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta := TConsultaPropia.Abrir('SELECT a.id, a.ruta FROM archivos a WHERE a.extension = ''pas'' AND NOT EXISTS ' +
        '(SELECT 1 FROM proyecto_miembros m WHERE m.absoluta = a.ruta_minusculas) AND NOT EXISTS (SELECT 1 FROM ' +
        'dependencias d JOIN simbolos s ON s.tipo = ''unit'' AND s.nombre_minusculas = d.unidad WHERE s.archivo_id = a.id)' +
        LAmbito + ' ORDER BY a.ruta_minusculas LIMIT ' + IntToStr(MaxLista), LValores);
      try
        while not LConsulta.Eof do
        begin
          LUnidad.ArchivoId := LConsulta.Fields[0].AsInteger;
          LUnidad.Ruta := LConsulta.Fields[1].AsString;
          LLista.Add(LUnidad);
          LConsulta.Next;
        end;
      finally
        LConsulta.Free;
      end;
      Result := LLista.ToArray;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LLista.Free;
  end;
end;

class function TInformes.HayProyectos: Boolean;
var
  LConsulta: TFDQuery;
begin
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta := TConsultaPropia.Abrir('SELECT 1 FROM proyecto_miembros LIMIT 1', nil);
    try
      Result := not LConsulta.Eof;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

initialization
  GCerrojoMuertas := TCriticalSection.Create;
  GMuertas := TDictionary<Integer, TMuertasGuardadas>.Create;

finalization
  GMuertas.Free;
  GCerrojoMuertas.Free;

end.
