// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Lectura;

interface

type
  /// <summary>Un archivo del índice: su id, su ruta absoluta y la raíz de su trabajo.</summary>
  TArchivoIndexado = record
    Id: Integer;
    Ruta: string;
    RaizTrabajo: string;
  end;

  /// <summary>Un símbolo de un archivo indexado (clase, rutina, constante...), con las líneas que ocupa.</summary>
  TSimboloArchivo = record
    Nombre: string;
    Tipo: string;
    Padre: string;
    Firma: string;
    LineaInicio: Integer;
    LineaFin: Integer;
  end;

  /// <summary>Una rutina indexada: dónde está y su firma.</summary>
  TRutinaRef = record
    Ruta: string;
    Nombre: string;
    Firma: string;
    LineaInicio: Integer;
    LineaFin: Integer;
    Publica: Boolean;
  end;

  /// <summary>Resumen de una unidad: qué usa, quién la usa y qué pruebas la cubren.</summary>
  TFichaUnidad = record
    Nombre: string;
    Ruta: string;
    Tamano: Int64;
    FechaIndexado: string;
    RutinasImplementadas: Integer;
    RutinasPublicas: Integer;
    Usa: TArray<string>;
    UsadaPor: TArray<string>;
    Pruebas: TArray<string>;
  end;

  /// <summary>
  /// Lectura de código indexado para agentes. Solo se lee lo que está en el índice: la ruta que pide el cliente es
  /// relativa a la raíz de un trabajo y se valida antes de tocar el disco. Cada consulta toma el lock de la conexión.
  /// </summary>
  TLectura = class sealed
  public const
    /// <summary>Líneas que se devuelven como máximo en una sola lectura.</summary>
    MaxLineas = 400;
    /// <summary>Líneas que se devuelven si el cliente no pide un rango.</summary>
    LineasPorDefecto = 200;
    /// <summary>Archivos más grandes que esto no se leen.</summary>
    MaxBytes = 5 * 1024 * 1024;
  public
    /// <summary>
    /// True si la ruta es relativa, no sale de su carpeta (sin «..») y no contiene caracteres que tengan sentido
    /// en un comando de la consola.
    /// </summary>
    class function RelativaSegura(const ARelativa: string): Boolean; static;
    /// <summary>Archivo del trabajo con esa ruta relativa, si está indexado.</summary>
    class function ResolverArchivo(ATrabajoId: Integer; const ARelativa: string; out AArchivo: TArchivoIndexado): Boolean; static;
    /// <summary>Archivo que declara la unidad NOMBRE (o que se llama NOMBRE.pas), si está indexado.</summary>
    class function ResolverUnidad(ATrabajoId: Integer; const ANombre: string; out AArchivo: TArchivoIndexado): Boolean; static;
    /// <summary>Líneas ADesde..AHasta del archivo, numeradas. ATotal recibe el número de líneas del archivo.</summary>
    class function LeerRango(const ARuta: string; ADesde, AHasta: Integer; out ATotal: Integer): string; static;
    /// <summary>Línea de la palabra reservada implementation, fuera de comentarios y cadenas; 0 si no está.</summary>
    class function LineaImplementacion(const ATexto: string): Integer; static;
    /// <summary>
    /// La sección interface de una unidad: de ADesde a la línea anterior a implementation, numerada y sin las líneas en
    /// blanco. Es la API de la unidad sin los cuerpos de sus rutinas, para que un agente la lea por una fracción de lo que
    /// cuesta el archivo entero. Devuelve MaxLineas como mucho; ASiguiente es la línea desde la que seguir (0 si ya
    /// está toda). ALineaImplementacion es 0 si la unidad no tiene esa sección, y entonces no devuelve nada.
    /// </summary>
    class function LeerInterfaz(const ARuta: string; ADesde: Integer; out ATotal, ALineaImplementacion,
      ASiguiente: Integer): string; static;
    /// <summary>Rutinas del trabajo con ese nombre (sin la clase), con las declaradas en interface primero.</summary>
    class function Rutinas(ATrabajoId: Integer; const ANombre: string): TArray<TRutinaRef>; static;
    /// <summary>Los símbolos de un archivo indexado por su id, en el orden en que aparecen.</summary>
    class function SimbolosDeArchivo(AId: Integer): TArray<TSimboloArchivo>; static;
    /// <summary>
    /// El archivo indexado con ese nombre (sin distinguir mayúsculas), para localizar la línea de un error del compilador. Si hay
    /// varios con el mismo nombre en distintos trabajos, el que coincide con ARutaPreferida (la de la traza) y, si no, el primero.
    /// False si ninguno está indexado.
    /// </summary>
    class function ArchivoPorNombre(const ANombre, ARutaPreferida: string; out AId: Integer; out ARuta: string): Boolean; static;
    /// <summary>La rutina del archivo que contiene esa línea, como «Clase.Rutina» o «Rutina»; vacío si cae fuera de una rutina.</summary>
    class function RutinaEnLinea(AId, ALinea: Integer): string; static;
    /// <summary>El archivo indexado con ese id y la raíz de su trabajo. False si no existe.</summary>
    class function ArchivoPorId(AId: Integer; out AArchivo: TArchivoIndexado): Boolean; static;
    /// <summary>Ficha de la unidad del archivo dado.</summary>
    class function Ficha(ATrabajoId: Integer; const AArchivo: TArchivoIndexado): TFichaUnidad; static;
    /// <summary>Diferencia del archivo respecto a la última confirmación de git. Vacío si no hay cambios.</summary>
    class function Diff(const AArchivo: TArchivoIndexado): string; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Rutas,
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.Generics.Collections,
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Codificacion,
  MiGuguel.Nucleo.Ejecucion,
  MiGuguel.Nucleo.RutaLarga,
  MiGuguel.Parsers.Pascal.Lexer;

const
  RutinasSql = '(''procedure'', ''function'', ''constructor'', ''destructor'')';

/// <summary>Caracteres que no deben llegar a una línea de comandos aunque la ruta venga de la base de datos.</summary>
function CaracterProhibido(AChar: Char): Boolean;
begin
  Result := CharInSet(AChar, ['"', '&', '|', '<', '>', '^', '%', '!', ':', '*', '?']) or (AChar < ' ');
end;

/// <summary>Abre una consulta nueva: un TFDQuery por consulta, porque reutilizar uno con otro número de parámetros falla.</summary>
function AbrirConsulta(const ASql: string; const AParams: array of Variant): TFDQuery;
begin
  Result := TFDQuery.Create(nil);
  try
    Result.Connection := TFabricaConexiones.Conexion;
    Result.Open(ASql, AParams);
  except
    Result.Free;
    raise;
  end;
end;

class function TLectura.RelativaSegura(const ARelativa: string): Boolean;
var
  LLimpia: string;
  LPartes: TArray<string>;
  LParte: string;
  LChar: Char;
begin
  Result := False;
  LLimpia := Trim(ARelativa);
  if (LLimpia = '') or (LLimpia[1] = '\') or (LLimpia[1] = '/') then
    Exit;
  for LChar in LLimpia do
    if CaracterProhibido(LChar) then
      Exit;
  LPartes := StringReplace(LLimpia, '/', '\', [rfReplaceAll]).Split(['\']);
  for LParte in LPartes do
    if (LParte = '') or (LParte = '..') then
      Exit;
  Result := True;
end;

class function TLectura.ResolverArchivo(ATrabajoId: Integer; const ARelativa: string; out AArchivo: TArchivoIndexado): Boolean;
var
  LTrabajo: TTrabajo;
  LConsulta: TFDQuery;
  LCompleta: string;
begin
  Result := False;
  AArchivo.Id := 0;
  AArchivo.Ruta := '';
  AArchivo.RaizTrabajo := '';
  if not RelativaSegura(ARelativa) then
    Exit;
  try
    LTrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, ATrabajoId);
  except
    on E: ETrabajoInvalido do
      Exit;
  end;
  LCompleta := TPath.Combine(LTrabajo.RutaRaiz, Trim(ARelativa));
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT id, ruta FROM archivos WHERE trabajo_id = ? AND ruta_minusculas = ?',
        [ATrabajoId, TRutas.Minusculas(LCompleta)]);
      if not LConsulta.Eof then
      begin
        AArchivo.Id := LConsulta.Fields[0].AsInteger;
        AArchivo.Ruta := LConsulta.Fields[1].AsString;
        AArchivo.RaizTrabajo := LTrabajo.RutaRaiz;
        Result := True;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;

class function TLectura.ResolverUnidad(ATrabajoId: Integer; const ANombre: string; out AArchivo: TArchivoIndexado): Boolean;
var
  LConsulta: TFDQuery;
  LNombre: string;
begin
  Result := False;
  AArchivo.Id := 0;
  AArchivo.Ruta := '';
  AArchivo.RaizTrabajo := '';
  LNombre := LowerCase(Trim(ANombre));
  if LNombre = '' then
    Exit;
  TFabricaConexiones.BloquearLectura;
  try
    // Primero por la cláusula «unit» del archivo; si no, por el nombre del archivo (Unidad.pas).
    LConsulta := AbrirConsulta('SELECT a.id, a.ruta FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
      'WHERE a.trabajo_id = ? AND s.tipo = ? AND s.nombre_minusculas = ? LIMIT 1', [ATrabajoId, 'unit', LNombre]);
    try
      if not LConsulta.Eof then
      begin
        AArchivo.Id := LConsulta.Fields[0].AsInteger;
        AArchivo.Ruta := LConsulta.Fields[1].AsString;
        Result := True;
      end;
    finally
      LConsulta.Free;
    end;
    if not Result then
    begin
      LConsulta := AbrirConsulta('SELECT id, ruta FROM archivos WHERE trabajo_id = ? AND LOWER(nombre) = ? LIMIT 1',
        [ATrabajoId, LNombre + '.pas']);
      try
        if not LConsulta.Eof then
        begin
          AArchivo.Id := LConsulta.Fields[0].AsInteger;
          AArchivo.Ruta := LConsulta.Fields[1].AsString;
          Result := True;
        end;
      finally
        LConsulta.Free;
      end;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
  if Result then
    AArchivo.RaizTrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, ATrabajoId).RutaRaiz;
end;

class function TLectura.LeerRango(const ARuta: string; ADesde, AHasta: Integer; out ATotal: Integer): string;
var
  LBytes: TBytes;
  LTexto: string;
  LLineas: TStringList;
  LSalida: TStringBuilder;
  I, LFin: Integer;
begin
  ATotal := 0;
  if not TRutaLarga.ExisteArchivo(ARuta) then
    Exit(Tr('El archivo ya no existe en disco. Reindexa el trabajo.'));
  if TRutaLarga.Tamano(ARuta) > MaxBytes then
    Exit('Archivo demasiado grande para leerlo desde MiGuguel.');
  LBytes := TRutaLarga.LeerBytes(ARuta);
  // Igual que el indexador: un formulario binario se lee pasado a texto, con las mismas líneas que el índice.
  TDetectorCodificacion.DetectarParaLeer(LBytes, LTexto);
  LLineas := TStringList.Create;
  LSalida := TStringBuilder.Create;
  try
    LLineas.Text := LTexto;
    ATotal := LLineas.Count;
    if ADesde < 1 then
      ADesde := 1;
    LFin := AHasta;
    if LFin > ATotal then
      LFin := ATotal;
    if LFin > ADesde + MaxLineas - 1 then
      LFin := ADesde + MaxLineas - 1;
    for I := ADesde to LFin do
      LSalida.Append(IntToStr(I)).Append(': ').AppendLine(LLineas[I - 1]);
    Result := LSalida.ToString;
  finally
    LSalida.Free;
    LLineas.Free;
  end;
end;

class function TLectura.LineaImplementacion(const ATexto: string): Integer;
var
  LToken: TToken;
begin
  Result := 0;
  for LToken in TLexerPascal.Tokenizar(ATexto) do
    if (LToken.Tipo = ttPalabraReservada) and SameText(LToken.Texto, 'implementation') then
      Exit(LToken.Linea);
end;

class function TLectura.LeerInterfaz(const ARuta: string; ADesde: Integer; out ATotal, ALineaImplementacion,
  ASiguiente: Integer): string;
var
  LTexto: string;
  LLineas: TStringList;
  LSalida: TStringBuilder;
  I, LEscritas, LHasta: Integer;
begin
  ATotal := 0;
  ALineaImplementacion := 0;
  ASiguiente := 0;
  if not TRutaLarga.ExisteArchivo(ARuta) then
    Exit(Tr('El archivo ya no existe en disco. Reindexa el trabajo.'));
  if TRutaLarga.Tamano(ARuta) > MaxBytes then
    Exit('Archivo demasiado grande para leerlo desde MiGuguel.');
  TDetectorCodificacion.DetectarParaLeer(TRutaLarga.LeerBytes(ARuta), LTexto);
  ALineaImplementacion := LineaImplementacion(LTexto);
  if ALineaImplementacion = 0 then
    Exit('');
  LLineas := TStringList.Create;
  LSalida := TStringBuilder.Create;
  try
    LLineas.Text := LTexto;
    ATotal := LLineas.Count;
    if ADesde < 1 then
      ADesde := 1;
    LEscritas := 0;
    LHasta := ALineaImplementacion - 1;
    if LHasta > ATotal then
      LHasta := ATotal;
    for I := ADesde to LHasta do
    begin
      if Trim(LLineas[I - 1]) = '' then
        Continue;
      if LEscritas >= MaxLineas then
      begin
        ASiguiente := I;
        Break;
      end;
      LSalida.Append(IntToStr(I)).Append(': ').AppendLine(LLineas[I - 1]);
      Inc(LEscritas);
    end;
    Result := LSalida.ToString;
  finally
    LSalida.Free;
    LLineas.Free;
  end;
end;

class function TLectura.Rutinas(ATrabajoId: Integer; const ANombre: string): TArray<TRutinaRef>;
var
  LConsulta: TFDQuery;
  LLista: TList<TRutinaRef>;
  LRegistro: TRutinaRef;
  LNombre: string;
begin
  LNombre := LowerCase(Trim(ANombre));
  if Pos('.', LNombre) > 0 then
    LNombre := Copy(LNombre, LastDelimiter('.', LNombre) + 1, MaxInt);
  LConsulta := TFDQuery.Create(nil);
  LLista := TList<TRutinaRef>.Create;
  try
    if LNombre <> '' then
    begin
      TFabricaConexiones.BloquearLectura;
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LConsulta.Open('SELECT a.ruta, s.nombre, s.firma, s.linea_inicio, s.linea_fin, s.publico FROM simbolos s ' +
          'JOIN archivos a ON a.id = s.archivo_id WHERE a.trabajo_id = ? AND s.nombre_minusculas = ? ' +
          'AND s.tipo IN ' + RutinasSql + ' ORDER BY s.publico DESC, a.ruta LIMIT 10',
          [ATrabajoId, LNombre]);
        while not LConsulta.Eof do
        begin
          LRegistro.Ruta := LConsulta.Fields[0].AsString;
          LRegistro.Nombre := LConsulta.Fields[1].AsString;
          LRegistro.Firma := LConsulta.Fields[2].AsString;
          LRegistro.LineaInicio := LConsulta.Fields[3].AsInteger;
          LRegistro.LineaFin := LConsulta.Fields[4].AsInteger;
          LRegistro.Publica := LConsulta.Fields[5].AsInteger = 1;
          LLista.Add(LRegistro);
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        TFabricaConexiones.DesbloquearLectura;
      end;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
    LConsulta.Free;
  end;
end;

class function TLectura.Ficha(ATrabajoId: Integer; const AArchivo: TArchivoIndexado): TFichaUnidad;
var
  LConsulta: TFDQuery;
  LUsa, LUsadaPor: TList<string>;
  LRuta, LRutaMin: string;
begin
  Result.Nombre := ChangeFileExt(ExtractFileName(AArchivo.Ruta), '');
  Result.Ruta := AArchivo.Ruta;
  Result.Tamano := 0;
  Result.FechaIndexado := '';
  Result.RutinasImplementadas := 0;
  Result.RutinasPublicas := 0;
  LUsa := TList<string>.Create;
  LUsadaPor := TList<string>.Create;
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta := AbrirConsulta('SELECT tamano, COALESCE(fecha_indexado, '''') FROM archivos WHERE id = ?', [AArchivo.Id]);
      try
        if not LConsulta.Eof then
        begin
          Result.Tamano := LConsulta.Fields[0].AsLargeInt;
          Result.FechaIndexado := LConsulta.Fields[1].AsString;
        end;
      finally
        LConsulta.Free;
      end;

      LConsulta := AbrirConsulta('SELECT nombre FROM simbolos WHERE archivo_id = ? AND tipo = ? LIMIT 1',
        [AArchivo.Id, 'unit']);
      try
        if not LConsulta.Eof then
          Result.Nombre := LConsulta.Fields[0].AsString;
      finally
        LConsulta.Free;
      end;

      LConsulta := AbrirConsulta('SELECT SUM(CASE WHEN publico = 0 THEN 1 ELSE 0 END), ' +
        'SUM(CASE WHEN publico = 1 THEN 1 ELSE 0 END) FROM simbolos WHERE archivo_id = ? AND tipo IN ' + RutinasSql,
        [AArchivo.Id]);
      try
        if not LConsulta.Eof then
        begin
          Result.RutinasImplementadas := LConsulta.Fields[0].AsInteger;
          Result.RutinasPublicas := LConsulta.Fields[1].AsInteger;
        end;
      finally
        LConsulta.Free;
      end;

      LConsulta := AbrirConsulta('SELECT DISTINCT nombre FROM dependencias WHERE archivo_id = ? ' +
        'ORDER BY nombre LIMIT 60', [AArchivo.Id]);
      try
        while not LConsulta.Eof do
        begin
          LUsa.Add(LConsulta.Fields[0].AsString);
          LConsulta.Next;
        end;
      finally
        LConsulta.Free;
      end;

      LConsulta := AbrirConsulta('SELECT DISTINCT a.ruta FROM dependencias d JOIN archivos a ON a.id = d.archivo_id ' +
        'WHERE a.trabajo_id = ? AND d.unidad = ? ORDER BY a.ruta LIMIT 60',
        [ATrabajoId, LowerCase(Result.Nombre)]);
      try
        while not LConsulta.Eof do
        begin
          LUsadaPor.Add(LConsulta.Fields[0].AsString);
          LConsulta.Next;
        end;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;

    Result.Usa := LUsa.ToArray;
    Result.UsadaPor := LUsadaPor.ToArray;
    // Pruebas: quien usa la unidad desde la carpeta de tests o con nombre MiGuguel.Tests...
    LUsa.Clear;
    for LRuta in Result.UsadaPor do
    begin
      LRutaMin := LowerCase(LRuta);
      if (Pos('\tests\', LRutaMin) > 0) or StartsText('miguguel.tests', ExtractFileName(LRutaMin)) then
        LUsa.Add(LRuta);
    end;
    Result.Pruebas := LUsa.ToArray;
  finally
    LUsadaPor.Free;
    LUsa.Free;
  end;
end;

class function TLectura.Diff(const AArchivo: TArchivoIndexado): string;
var
  LRelativa: string;
  LCodigo: Integer;
begin
  Result := '';
  if not StartsText(IncludeTrailingPathDelimiter(AArchivo.RaizTrabajo), AArchivo.Ruta) then
    Exit(Tr('El archivo no está dentro de la raíz de su trabajo.'));
  LRelativa := Copy(AArchivo.Ruta, Length(IncludeTrailingPathDelimiter(AArchivo.RaizTrabajo)) + 1, MaxInt);
  if not RelativaSegura(LRelativa) then
    Exit(Tr('Ruta no válida para git.'));
  if not EjecutarLinea(AArchivo.RaizTrabajo, 'git --no-pager diff --no-color -- "' + LRelativa + '"', LCodigo, Result) then
    Exit(Tr('No se pudo ejecutar git.'));
  if LCodigo <> 0 then
  begin
    // git imprime su ayuda entera cuando falla: nos quedamos con la primera línea.
    Result := 'No se pudo mostrar el diff (¿la raíz del trabajo es un repositorio git?): ' +
      Trim(Copy(Result, 1, Pos(#10, Result + #10) - 1));
    Exit;
  end;
  if Trim(Result) = '' then
    Result := 'Sin cambios respecto a la última confirmación de git.';
end;

class function TLectura.ArchivoPorId(AId: Integer; out AArchivo: TArchivoIndexado): Boolean;
var
  LConsulta: TFDQuery;
begin
  Result := False;
  AArchivo.Id := 0;
  AArchivo.Ruta := '';
  AArchivo.RaizTrabajo := '';
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT a.id, a.ruta, t.ruta_raiz FROM archivos a JOIN trabajos t ON t.id = a.trabajo_id WHERE a.id = ?', [AId]);
      if not LConsulta.Eof then
      begin
        AArchivo.Id := LConsulta.Fields[0].AsInteger;
        AArchivo.Ruta := LConsulta.Fields[1].AsString;
        AArchivo.RaizTrabajo := LConsulta.Fields[2].AsString;
        Result := True;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;
class function TLectura.SimbolosDeArchivo(AId: Integer): TArray<TSimboloArchivo>;
var
  LConsulta: TFDQuery;
  LLista: TList<TSimboloArchivo>;
  LSimbolo: TSimboloArchivo;
begin
  LLista := TList<TSimboloArchivo>.Create;
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LConsulta.Open('SELECT nombre, tipo, COALESCE(padre, ''''), COALESCE(firma, ''''), linea_inicio, linea_fin ' +
          'FROM simbolos WHERE archivo_id = ? ORDER BY linea_inicio, id', [AId]);
        while not LConsulta.Eof do
        begin
          LSimbolo.Nombre := LConsulta.Fields[0].AsString;
          LSimbolo.Tipo := LConsulta.Fields[1].AsString;
          LSimbolo.Padre := LConsulta.Fields[2].AsString;
          LSimbolo.Firma := LConsulta.Fields[3].AsString;
          LSimbolo.LineaInicio := LConsulta.Fields[4].AsInteger;
          LSimbolo.LineaFin := LConsulta.Fields[5].AsInteger;
          LLista.Add(LSimbolo);
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.Desbloquear;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;
class function TLectura.ArchivoPorNombre(const ANombre, ARutaPreferida: string; out AId: Integer; out ARuta: string): Boolean;
var
  LConsulta: TFDQuery;
begin
  AId := 0;
  ARuta := ARutaPreferida;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT id, ruta FROM archivos WHERE nombre = ? COLLATE NOCASE', [ANombre]);
      while not LConsulta.Eof do
      begin
        if (AId = 0) or SameText(LConsulta.Fields[1].AsString, ARutaPreferida) then
        begin
          AId := LConsulta.Fields[0].AsInteger;
          ARuta := LConsulta.Fields[1].AsString;
        end;
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
  Result := AId > 0;
end;

class function TLectura.RutinaEnLinea(AId, ALinea: Integer): string;
var
  LConsulta: TFDQuery;
begin
  Result := '';
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT nombre, padre FROM simbolos WHERE archivo_id = ? AND tipo IN (''procedure'', ' +
        '''function'', ''constructor'', ''destructor'') AND linea_inicio <= ? AND linea_fin >= ? ' +
        'ORDER BY linea_inicio DESC LIMIT 1', [AId, ALinea, ALinea]);
      if not LConsulta.Eof then
      begin
        Result := LConsulta.Fields[0].AsString;
        if LConsulta.Fields[1].AsString <> '' then
          Result := LConsulta.Fields[1].AsString + '.' + Result;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;
end.
