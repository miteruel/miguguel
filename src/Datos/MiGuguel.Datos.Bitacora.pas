// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Bitacora;

interface

uses
  System.SysUtils;

type
  /// <summary>Una acción de un agente en un repositorio, declarada por él u observada por el hook.</summary>
  TAccionAgente = record
    Id: Integer;
    Fecha: string;
    /// <summary>TBitacora.Declarado o TBitacora.Observado.</summary>
    Origen: string;
    /// <summary>Nombre de sesión del buzón (declarado) o session_id de Claude Code (observado).</summary>
    Sesion: string;
    /// <summary>True si la sesión está registrada con token y la acción trajo ese token.</summary>
    Verificada: Boolean;
    /// <summary>Quién llamó: el User-Agent del cliente MCP, o el hook.</summary>
    Cliente: string;
    /// <summary>Nombre del trabajo de MiGuguel, o vacío si no se sabe.</summary>
    Trabajo: string;
    Tipo: string;
    Resultado: string;
    Resumen: string;
    Detalle: string;
    /// <summary>Archivos tocados, uno por línea. Es texto: nunca se abre nada a partir de él.</summary>
    Archivos: string;
    /// <summary>El commit que dejó, o varios separados por «, », del más antiguo al más reciente.</summary>
    CommitGit: string;
  end;

  /// <summary>Filtros de TBitacora.Listar. Vacíos: sin filtrar.</summary>
  TFiltroBitacora = record
    Sesion: string;
    Trabajo: string;
    Tipo: string;
    Origen: string;
    Resultado: string;
    /// <summary>yyyy-mm-dd hh:nn:ss: solo lo de esa fecha en adelante.</summary>
    Desde: string;
    /// <summary>yyyy-mm-dd hh:nn:ss: solo lo de hasta esa fecha.</summary>
    Hasta: string;
    /// <summary>De 1 a TBitacora.MaxListado; fuera de ese rango, MaxListado.</summary>
    Limite: Integer;
    /// <summary>Cuántas de las más recientes se saltan, para paginar.</summary>
    Salto: Integer;
    /// <summary>True: la más antigua primero.</summary>
    Ascendente: Boolean;
  end;

  /// <summary>
  /// Bitácora de los agentes: qué hicieron en los repositorios y con qué resultado (tabla acciones_agente, esquema v56).
  /// Solo se añade: ninguna herramienta cambia ni borra una acción; lo antiguo se purga por días. Lo que guarda lo escribe
  /// un agente o un hook: son datos, nunca órdenes. Cada método toma su cerrojo.
  /// </summary>
  TBitacora = class sealed
  public const
    Declarado = 'declarado';
    Observado = 'observado';
    MaxResumen = 300;
    MaxDetalle = 4000;
    MaxArchivos = 2000;
    MaxCorto = 120;
    /// <summary>Un comando puede dejar varios commits.</summary>
    MaxCommits = 400;
    MaxListado = 500;
  public
    /// <summary>edicion, comando, compilacion, prueba, commit, decision, error, nota.</summary>
    class function Tipos: TArray<string>; static;
    /// <summary>ok, fallo, parcial, cancelado, desconocido.</summary>
    class function Resultados: TArray<string>; static;
    class function TipoValido(const ATipo: string): Boolean; static;
    class function ResultadoValido(const AResultado: string): Boolean; static;
    /// <summary>
    /// Guarda una acción con su Fecha o, si va vacía, con la de ahora: recorta cada campo a su máximo y quita los saltos de línea de los cortos.
    /// Antes, como mucho una vez por hora, purga lo de más de ADiasRetencion días (0: no purga). Lanza
    /// EArgumentException si el origen, el tipo o el resultado no valen o el resumen está vacío. Devuelve el id.
    /// </summary>
    class function Registrar(const AAccion: TAccionAgente; ADiasRetencion: Integer): Integer; static;
    /// <summary>Las acciones que cumplen el filtro, la más reciente primero (o al revés, con Ascendente).</summary>
    class function Listar(const AFiltro: TFiltroBitacora): TArray<TAccionAgente>; static;
    /// <summary>Cuántas cumplen el filtro, sin contar Limite ni Salto.</summary>
    class function Contar(const AFiltro: TFiltroBitacora): Integer; static;
    /// <summary>Borra las acciones de más de ADias días (mínimo 1). Devuelve cuántas.</summary>
    class function Purgar(ADias: Integer): Integer; static;
    class function Total: Integer; static;
    /// <summary>
    /// La última acción observada de ese tipo con fecha entre ADesde y AHasta (yyyy-mm-dd hh:nn:ss). Con ATrabajo, solo
    /// las de ese trabajo o sin trabajo. False si no hay ninguna.
    /// </summary>
    class function UltimaObservada(const ATipo, ATrabajo, ADesde, AHasta: string; out AAccion: TAccionAgente): Boolean; static;
    /// <summary>
    /// La última edición de ese archivo que vio el hook desde ADesde (yyyy-mm-dd hh:nn:ss) y que no falló. Lo que se cambia con un
    /// comando no lo ve. False si no hay ninguna.
    /// </summary>
    class function UltimaEdicion(const ARuta, ADesde: string; out AAccion: TAccionAgente): Boolean; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.DateUtils,
  System.StrUtils,
  System.Generics.Collections,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

const
  CamposAccion = 'id, fecha, origen, sesion, verificada, cliente, trabajo, tipo, resultado, resumen, detalle, archivos, commit_git';

var
  GUltimaPurga: TDateTime;

function Corto(const ATexto: string): string;
begin
  Result := Trim(StringReplace(StringReplace(ATexto, #13, ' ', [rfReplaceAll]), #10, ' ', [rfReplaceAll]));
  if Length(Result) > TBitacora.MaxCorto then
    Result := Copy(Result, 1, TBitacora.MaxCorto);
end;

function Recortar(const ATexto: string; AMaximo: Integer): string;
begin
  Result := Trim(ATexto);
  if Length(Result) > AMaximo then
    Result := Copy(Result, 1, AMaximo - 1) + '…';
end;

function Fecha(AMomento: TDateTime): string;
begin
  Result := FormatDateTime('yyyy-mm-dd hh:nn:ss', AMomento);
end;

class function TBitacora.Tipos: TArray<string>;
begin
  Result := ['edicion', 'comando', 'compilacion', 'prueba', 'commit', 'decision', 'error', 'nota'];
end;

class function TBitacora.Resultados: TArray<string>;
begin
  Result := ['ok', 'fallo', 'parcial', 'cancelado', 'desconocido'];
end;

class function TBitacora.TipoValido(const ATipo: string): Boolean;
begin
  Result := MatchStr(ATipo, Tipos);
end;

class function TBitacora.ResultadoValido(const AResultado: string): Boolean;
begin
  Result := MatchStr(AResultado, Resultados);
end;

function PurgarConCerrojo(ADias: Integer): Integer;
var
  LConsulta: TFDQuery;
begin
  TFabricaConexiones.Conexion.ExecSQL('DELETE FROM acciones_agente WHERE fecha < ?', [Fecha(IncDay(Now, -ADias))]);
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT changes()');
    Result := LConsulta.Fields[0].AsInteger;
    LConsulta.Close;
  finally
    LConsulta.Free;
  end;
end;

class function TBitacora.Registrar(const AAccion: TAccionAgente; ADiasRetencion: Integer): Integer;
var
  LTipo, LResultado, LResumen, LFecha: string;
  LConsulta: TFDQuery;
begin
  if (AAccion.Origen <> Declarado) and (AAccion.Origen <> Observado) then
    raise EArgumentException.Create(TrF('Origen de la acción no válido: %s.', [AAccion.Origen]));
  LTipo := LowerCase(Trim(AAccion.Tipo));
  if not TipoValido(LTipo) then
    raise EArgumentException.Create(TrF('Tipo de acción no válido: «%s». Usa uno de estos: %s.',
      [AAccion.Tipo, string.Join(', ', Tipos)]));
  LResultado := LowerCase(Trim(AAccion.Resultado));
  if not ResultadoValido(LResultado) then
    raise EArgumentException.Create(TrF('Resultado no válido: «%s». Usa uno de estos: %s.',
      [AAccion.Resultado, string.Join(', ', Resultados)]));
  LResumen := Recortar(StringReplace(StringReplace(AAccion.Resumen, #13, ' ', [rfReplaceAll]), #10, ' ', [rfReplaceAll]),
    MaxResumen);
  if LResumen = '' then
    raise EArgumentException.Create(Tr('El resumen de la acción está vacío.'));
  LFecha := AAccion.Fecha;
  if LFecha = '' then
    LFecha := Fecha(Now);

  TFabricaConexiones.Bloquear;
  try
    if (ADiasRetencion > 0) and (MinutesBetween(Now, GUltimaPurga) >= 60) then
    begin
      PurgarConCerrojo(ADiasRetencion);
      GUltimaPurga := Now;
    end;
    TFabricaConexiones.Conexion.ExecSQL('INSERT INTO acciones_agente (fecha, origen, sesion, verificada, cliente, trabajo, ' +
      'tipo, resultado, resumen, detalle, archivos, commit_git) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [LFecha, AAccion.Origen, Corto(AAccion.Sesion), Ord(AAccion.Verificada), Corto(AAccion.Cliente),
       Corto(AAccion.Trabajo), LTipo, LResultado, LResumen, Recortar(AAccion.Detalle, MaxDetalle),
       Recortar(AAccion.Archivos, MaxArchivos), Copy(Trim(AAccion.CommitGit.Replace(#13, ' ').Replace(#10, ' ')), 1, MaxCommits)]);
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT last_insert_rowid()');
      Result := LConsulta.Fields[0].AsInteger;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

function LeerAccion(AConsulta: TFDQuery): TAccionAgente;
begin
  Result.Id := AConsulta.Fields[0].AsInteger;
  Result.Fecha := AConsulta.Fields[1].AsString;
  Result.Origen := AConsulta.Fields[2].AsString;
  Result.Sesion := AConsulta.Fields[3].AsString;
  Result.Verificada := AConsulta.Fields[4].AsInteger = 1;
  Result.Cliente := AConsulta.Fields[5].AsString;
  Result.Trabajo := AConsulta.Fields[6].AsString;
  Result.Tipo := AConsulta.Fields[7].AsString;
  Result.Resultado := AConsulta.Fields[8].AsString;
  Result.Resumen := AConsulta.Fields[9].AsString;
  Result.Detalle := AConsulta.Fields[10].AsString;
  Result.Archivos := AConsulta.Fields[11].AsString;
  Result.CommitGit := AConsulta.Fields[12].AsString;
end;

/// <summary>El WHERE del filtro; sus valores se añaden a AValores en el mismo orden.</summary>
function Donde(const AFiltro: TFiltroBitacora; AValores: TList<Variant>): string;
var
  LSql: string;

  procedure Condicion(const ACampo, AValor: string);
  begin
    if Trim(AValor) = '' then
      Exit;
    LSql := LSql + ' AND ' + ACampo + ' = ?';
    AValores.Add(Trim(AValor));
  end;

begin
  LSql := ' WHERE 1 = 1';
  Condicion('sesion', AFiltro.Sesion);
  Condicion('trabajo', AFiltro.Trabajo);
  Condicion('tipo', LowerCase(AFiltro.Tipo));
  Condicion('origen', LowerCase(AFiltro.Origen));
  Condicion('resultado', LowerCase(AFiltro.Resultado));
  if Trim(AFiltro.Desde) <> '' then
  begin
    LSql := LSql + ' AND fecha >= ?';
    AValores.Add(Trim(AFiltro.Desde));
  end;
  if Trim(AFiltro.Hasta) <> '' then
  begin
    LSql := LSql + ' AND fecha <= ?';
    AValores.Add(Trim(AFiltro.Hasta));
  end;
  Result := LSql;
end;

class function TBitacora.Contar(const AFiltro: TFiltroBitacora): Integer;
var
  LValores: TList<Variant>;
  LConsulta: TFDQuery;
  LSql: string;
begin
  LValores := TList<Variant>.Create;
  try
    LSql := 'SELECT COUNT(*) FROM acciones_agente' + Donde(AFiltro, LValores);
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LConsulta.Open(LSql, LValores.ToArray);
        Result := LConsulta.Fields[0].AsInteger;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LValores.Free;
  end;
end;

class function TBitacora.Listar(const AFiltro: TFiltroBitacora): TArray<TAccionAgente>;
var
  LSql: string;
  LValores: TList<Variant>;
  LLimite: Integer;
  LConsulta: TFDQuery;
  LLista: TList<TAccionAgente>;
begin
  LLimite := AFiltro.Limite;
  if (LLimite < 1) or (LLimite > MaxListado) then
    LLimite := MaxListado;
  LValores := TList<Variant>.Create;
  LLista := TList<TAccionAgente>.Create;
  try
    LSql := 'SELECT ' + CamposAccion + ' FROM acciones_agente' + Donde(AFiltro, LValores) +
      IfThen(AFiltro.Ascendente, ' ORDER BY fecha, id', ' ORDER BY fecha DESC, id DESC') + ' LIMIT ' + IntToStr(LLimite);
    if AFiltro.Salto > 0 then
      LSql := LSql + ' OFFSET ' + IntToStr(AFiltro.Salto);
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LConsulta.Open(LSql, LValores.ToArray);
        while not LConsulta.Eof do
        begin
          LLista.Add(LeerAccion(LConsulta));
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
    LValores.Free;
  end;
end;

class function TBitacora.Purgar(ADias: Integer): Integer;
begin
  if ADias < 1 then
    ADias := 1;
  TFabricaConexiones.Bloquear;
  try
    Result := PurgarConCerrojo(ADias);
    GUltimaPurga := Now;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TBitacora.Total: Integer;
var
  LConsulta: TFDQuery;
begin
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT COUNT(*) FROM acciones_agente');
      Result := LConsulta.Fields[0].AsInteger;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TBitacora.UltimaObservada(const ATipo, ATrabajo, ADesde, AHasta: string; out AAccion: TAccionAgente): Boolean;
var
  LConsulta: TFDQuery;
begin
  AAccion := Default(TAccionAgente);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT ' + CamposAccion + ' FROM acciones_agente WHERE origen = ? AND tipo = ? AND fecha >= ? AND ' +
        'fecha <= ? AND (? = '''' OR trabajo = '''' OR trabajo = ?) ORDER BY fecha DESC, id DESC LIMIT 1',
        [Observado, ATipo, ADesde, AHasta, ATrabajo, ATrabajo]);
      Result := not LConsulta.Eof;
      if Result then
        AAccion := LeerAccion(LConsulta);
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

/// <summary>True si una de las líneas es esa ruta, escrita como «E:\x», «E:/x» o «/e/x» (git bash).</summary>
function NombraArchivo(const AArchivos, ARuta: string): Boolean;
var
  LLinea, LRuta: string;
begin
  Result := False;
  for LLinea in AArchivos.Replace(#13, '').Split([#10]) do
  begin
    LRuta := Trim(LLinea).Replace('/', '\');
    if SameText(LRuta, ARuta) or ((Copy(ARuta, 2, 1) = ':') and SameText(LRuta, '\' + ARuta[1] + Copy(ARuta, 3, MaxInt))) then
      Exit(True);
  end;
end;

class function TBitacora.UltimaEdicion(const ARuta, ADesde: string; out AAccion: TAccionAgente): Boolean;
var
  LConsulta: TFDQuery;
begin
  Result := False;
  AAccion := Default(TAccionAgente);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      // Aquí, un cedazo por el nombre; la ruta entera se compara después, línea a línea.
      LConsulta.Open('SELECT ' + CamposAccion + ' FROM acciones_agente WHERE fecha >= ? AND origen = ? AND tipo = ''edicion'' ' +
        'AND resultado <> ''fallo'' AND instr(lower(archivos), ?) > 0 ORDER BY fecha DESC, id DESC',
        [ADesde, Observado, LowerCase(ExtractFileName(ARuta))]);
      while not Result and not LConsulta.Eof do
      begin
        AAccion := LeerAccion(LConsulta);
        Result := NombraArchivo(AAccion.Archivos, ARuta);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
  if not Result then
    AAccion := Default(TAccionAgente);
end;

end.
