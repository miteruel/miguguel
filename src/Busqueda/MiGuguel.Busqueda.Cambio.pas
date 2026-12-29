// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Cambio;

interface

type
  /// <summary>Estado de un archivo indexado frente a su copia en disco.</summary>
  TFrescura = record
    /// <summary>False si el archivo no está en ningún trabajo visible del índice.</summary>
    Indexado: Boolean;
    ArchivoId: Integer;
    TrabajoId: Integer;
    Trabajo: string;
    Ruta: string;
    /// <summary>True si el archivo existe en disco ahora.</summary>
    Existe: Boolean;
    /// <summary>True si no existe o su hash ya no coincide con el indexado.</summary>
    Cambiado: Boolean;
    HashIndexado: string;
    HashDisco: string;
    FechaIndexado: string;
  end;

  /// <summary>Un incumplimiento o aviso sobre el contenido actual de un archivo.</summary>
  THallazgoCambio = record
    /// <summary>R1, R2, R3 (reglas de CLAUDE.md), CAPA (capas), CICLO (dependencia circular directa), ARCHIVO.</summary>
    Codigo: string;
    /// <summary>error: rompe la compilación o la arquitectura. aviso: revisar a mano (heurística).</summary>
    Severidad: string;
    /// <summary>Línea, o 0 si el hallazgo es sobre el archivo entero o sobre una cláusula uses.</summary>
    Linea: Integer;
    Detalle: string;
  end;

  /// <summary>
  /// Comprobaciones para usar después de editar un archivo. Solo se leen archivos que ya están en el índice: la
  /// ruta que llega de un cliente se busca en la base y nunca se abre directamente. Frescura compara el hash del
  /// disco con el indexado. Comprobar analiza el contenido actual del archivo; las relaciones con el resto del
  /// código (quién usa la unidad) siguen el índice, y por eso Frescura se muestra junto al resultado.
  /// </summary>
  TComprobacionCambio = class sealed
  public const
    MaximoHallazgos = 100;
  public
    class function Frescura(const ARuta: string): TFrescura; static;
    class function Comprobar(const ARuta: string; out AFrescura: TFrescura): TArray<THallazgoCambio>; static;
    /// <summary>True si el archivo está bajo una carpeta vendor\: código de terceros que el proyecto no registra.</summary>
    class function EsCodigoExterno(const ARuta: string): Boolean; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Rutas,
  System.Generics.Collections,
  System.Hash,
  System.IOUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Busqueda.Capas,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Codificacion,
  MiGuguel.Parsers.Interfaz,
  MiGuguel.Parsers.Registro,
  MiGuguel.Nucleo.Idioma;

const
  LongitudMaximaLinea = 160;

/// <summary>Primera columna de la primera fila de la consulta, o cadena vacía. Toma el lock.</summary>
function Valor(const ASql: string; const AValores: array of Variant): string;
var
  LConsulta: TFDQuery;
begin
  Result := '';
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open(ASql, AValores);
    if not LConsulta.Eof then
      Result := LConsulta.Fields[0].AsString;
    LConsulta.Close;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
  end;
end;

function HashArchivo(const ABytes: TBytes): string;
var
  LHash: THashSHA2;
begin
  LHash := THashSHA2.Create;
  LHash.Update(ABytes);
  Result := LHash.HashAsString;
end;

function EmpiezaConBom(const ABytes: TBytes): Boolean;
begin
  Result := (Length(ABytes) >= 3) and (ABytes[0] = $EF) and (ABytes[1] = $BB) and (ABytes[2] = $BF);
end;

function TieneNoAscii(const ATexto: string): Boolean;
var
  LCaracter: Char;
begin
  Result := False;
  for LCaracter in ATexto do
    if Ord(LCaracter) > 127 then
      Exit(True);
end;

/// <summary>Línea con + armando SQL, como la regla R2 del índice. Es una heurística.</summary>
function SqlConcatenado(const ALinea: string): Boolean;
var
  LMinusculas: string;
begin
  LMinusculas := LowerCase(ALinea);
  Result := ((Pos('select ', LMinusculas) > 0) or (Pos('update ', LMinusculas) > 0) or
    (Pos('insert into', LMinusculas) > 0) or (Pos('delete from', LMinusculas) > 0)) and
    (Pos('''', LMinusculas) > 0) and (Pos('+', LMinusculas) > 0) and (Pos('?', LMinusculas) = 0);
end;

procedure Anadir(ALista: TList<THallazgoCambio>; const ACodigo, ASeveridad: string; ALinea: Integer;
  const ADetalle: string);
var
  LHallazgo: THallazgoCambio;
begin
  if ALista.Count >= TComprobacionCambio.MaximoHallazgos then
    Exit;
  LHallazgo.Codigo := ACodigo;
  LHallazgo.Severidad := ASeveridad;
  LHallazgo.Linea := ALinea;
  LHallazgo.Detalle := ADetalle;
  ALista.Add(LHallazgo);
end;

/// <summary>True si la unidad dependencia ya usa a AUnidad en el índice (dependencia circular directa).</summary>
function UsaAUnidad(const ADependencia, AUnidad: string): Boolean;
begin
  Result := StrToIntDef(Valor('SELECT COUNT(*) FROM dependencias d JOIN archivos a ON a.id = d.archivo_id ' +
    'JOIN simbolos s ON s.archivo_id = d.archivo_id AND s.tipo = ''unit'' ' +
    'WHERE s.nombre_minusculas = ? AND d.unidad = ? AND ' + CondicionTrabajoVisible('a.trabajo_id'),
    [LowerCase(ADependencia), LowerCase(AUnidad)]), 0) > 0;
end;

class function TComprobacionCambio.EsCodigoExterno(const ARuta: string): Boolean;
begin
  Result := Pos('\vendor\', LowerCase(ARuta)) > 0;
end;

class function TComprobacionCambio.Frescura(const ARuta: string): TFrescura;
var
  LFila: TFDQuery;
begin
  Result := Default(TFrescura);
  LFila := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LFila.Connection := TFabricaConexiones.Conexion;
    LFila.Open('SELECT a.id, a.trabajo_id, t.nombre, a.ruta, COALESCE(a.hash, ''''), COALESCE(a.fecha_indexado, '''') ' +
      'FROM archivos a JOIN trabajos t ON t.id = a.trabajo_id WHERE a.ruta_minusculas = ? AND ' +
      CondicionTrabajoVisible('a.trabajo_id'), [TRutas.Minusculas(Trim(ARuta))]);
    if not LFila.Eof then
    begin
      Result.Indexado := True;
      Result.ArchivoId := LFila.Fields[0].AsInteger;
      Result.TrabajoId := LFila.Fields[1].AsInteger;
      Result.Trabajo := LFila.Fields[2].AsString;
      Result.Ruta := LFila.Fields[3].AsString;
      Result.HashIndexado := LFila.Fields[4].AsString;
      Result.FechaIndexado := LFila.Fields[5].AsString;
    end;
    LFila.Close;
  finally
    TFabricaConexiones.Desbloquear;
    LFila.Free;
  end;
  if not Result.Indexado then
    Exit;

  Result.Existe := TFile.Exists(Result.Ruta);
  if Result.Existe then
    Result.HashDisco := HashArchivo(TFile.ReadAllBytes(Result.Ruta));
  Result.Cambiado := (not Result.Existe) or (Result.HashDisco <> Result.HashIndexado);
end;

class function TComprobacionCambio.Comprobar(const ARuta: string; out AFrescura: TFrescura): TArray<THallazgoCambio>;
var
  LLista: TList<THallazgoCambio>;
  LBytes: TBytes;
  LTexto, LExtension, LUnidad, LCapaOrigen, LCapaDestino, LLinea: string;
  LLineas: TArray<string>;
  LRegistro: TRegistroAnalizadores;
  LAnalizador: IAnalizadorArchivo;
  LAnalisis: TResultadoAnalisis;
  LDependencia: TDependenciaAnalizada;
  I: Integer;
begin
  AFrescura := Frescura(ARuta);
  if not AFrescura.Indexado then
    Exit(nil);

  LLista := TList<THallazgoCambio>.Create;
  try
    if not AFrescura.Existe then
    begin
      Anadir(LLista, 'ARCHIVO', 'error', 0, Tr('El archivo ya no existe en disco.'));
      Exit(LLista.ToArray);
    end;

    LBytes := TFile.ReadAllBytes(AFrescura.Ruta);
    TDetectorCodificacion.Detectar(LBytes, LTexto);
    LExtension := LowerCase(Copy(ExtractFileExt(AFrescura.Ruta), 2, MaxInt));

    // R3: sin BOM, Delphi lee el archivo como ANSI y los acentos salen rotos.
    if (LExtension = 'pas') and TieneNoAscii(LTexto) and (not EmpiezaConBom(LBytes)) then
      Anadir(LLista, 'R3', 'error', 0, Tr('Archivo con acentos sin BOM UTF-8. Delphi lo lee como ANSI y los textos ' +
          'salen rotos.'));

    // R2: SQL armado con + (heurística, línea a línea).
    LLineas := LTexto.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
    for I := 0 to Integer(High(LLineas)) do
      if SqlConcatenado(LLineas[I]) then
      begin
        LLinea := Trim(LLineas[I]);
        if Length(LLinea) > LongitudMaximaLinea then
          LLinea := Copy(LLinea, 1, LongitudMaximaLinea) + '…';
        Anadir(LLista, 'R2', 'aviso', I + 1, TrF('SQL armado con + (usa parámetros ?): %s', [LLinea]));
      end;

    if LExtension = 'pas' then
    begin
      // Análisis del contenido actual: uses, y la unidad según el índice.
      LRegistro := CrearRegistroPorDefecto;
      try
        LAnalizador := LRegistro.Obtener('pas');
        LAnalisis := LAnalizador.Analizar(LTexto);
      finally
        LRegistro.Free;
      end;

      LUnidad := Valor('SELECT nombre FROM simbolos WHERE archivo_id = ? AND tipo = ''unit'' LIMIT 1',
        [AFrescura.ArchivoId]);
      LCapaOrigen := TCapas.CapaDe(LUnidad);
      for LDependencia in LAnalisis.Dependencias do
      begin
        LCapaDestino := TCapas.CapaDe(LDependencia.Nombre);
        if TCapas.EsInfraccion(LCapaOrigen, LCapaDestino) then
          Anadir(LLista, 'CAPA', 'error', 0, TrF('La capa %s no debe usar %s (capa %s).', [LCapaOrigen,
            LDependencia.Nombre, LCapaDestino]));
        if (LUnidad <> '') and UsaAUnidad(LDependencia.Nombre, LUnidad) then
          Anadir(LLista, 'CICLO', 'aviso', 0, TrF('Dependencia circular directa: %s también usa a %s.',
            [LDependencia.Nombre, LUnidad]));
      end;

      // R1: una unidad que ningún proyecto del trabajo registra. Solo si el trabajo tiene proyectos indexados.
      // El código de vendor\ es de terceros: no lo registra ningún proyecto y no es una infracción de R1.
      if (not EsCodigoExterno(AFrescura.Ruta)) and (StrToIntDef(Valor('SELECT COUNT(*) FROM proyecto_miembros m JOIN archivos p ON p.id = m.archivo_id ' +
        'WHERE p.trabajo_id = ?', [AFrescura.TrabajoId]), 0) > 0) and
        (StrToIntDef(Valor('SELECT COUNT(*) FROM proyecto_miembros WHERE absoluta = ?',
        [TRutas.Minusculas(AFrescura.Ruta)]), 0) = 0) then
        Anadir(LLista, 'R1', 'error', 0, Tr('La unidad no está en ningún .dpr ni .dproj del trabajo. El IDE no la ' +
            'compila.'));
    end;

    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

end.
