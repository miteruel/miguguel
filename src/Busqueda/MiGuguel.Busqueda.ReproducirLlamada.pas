// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.ReproducirLlamada;

interface

type
  /// <summary>Una llamada de herramienta guardada por el registro MCP (datos\mcp\mcp-AAAAMMDD.jsonl).</summary>
  TLlamadaGuardada = record
    /// <summary>«AAAAMMDD#N»: la fecha del archivo y el número de línea.</summary>
    Id: string;
    Momento: string;
    Herramienta: string;
    Estado: Integer;
    Milisegundos: Integer;
    Cliente: string;
    /// <summary>El mensaje JSON-RPC que llegó, ya sin secretos y quizá recortado.</summary>
    Entrada: string;
    /// <summary>La respuesta que salió, en el mismo estado.</summary>
    Salida: string;
  end;

  /// <summary>
  /// Repetir una llamada guardada del registro MCP y comparar la respuesta. La auditoría (auditoria_mcp) solo guarda un resumen
  /// y un hash de los argumentos: lo que se puede repetir es lo que guarda el registro opcional McpRegistro. Solo se repiten
  /// herramientas de lectura de riesgo bajo, y nunca una llamada recortada o con datos redactados: repetirla con otros
  /// argumentos no sería repetirla.
  /// </summary>
  TReproducirLlamada = class sealed
  public
    /// <summary>Lee una línea del registro. False si no es una llamada de herramienta (tools/call con nombre).</summary>
    class function LeerLinea(const ALinea, AId: string; out ALlamada: TLlamadaGuardada): Boolean; static;
    /// <summary>Por qué no se puede repetir una llamada, o vacío si se puede.</summary>
    class function MotivoNoReproducible(const ALlamada: TLlamadaGuardada): string; static;
    /// <summary>El texto que devolvió la herramienta (o su error) dentro de una respuesta JSON-RPC; si no se entiende, la propia respuesta.</summary>
    class function TextoDeSalida(const ASalida: string): string; static;
    /// <summary>True si la respuesta de ahora coincide con la guardada. Si la guardada quedó recortada, compara hasta donde llega.</summary>
    class function Comparar(const AGuardada, AAhora: string; out ADetalle: string): Boolean; static;
    /// <summary>Las últimas ALimite llamadas de los últimos ADias días, de la más reciente a la más antigua.</summary>
    class function Listar(const ACarpeta: string; ADias, ALimite: Integer; AHoy: TDateTime): TArray<TLlamadaGuardada>; static;
    /// <summary>La llamada con ese id.</summary>
    class function Buscar(const ACarpeta, AId: string; out ALlamada: TLlamadaGuardada): Boolean; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.IOUtils,
  System.JSON,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Herramientas,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Redaccion;

const
  MarcaRecorte = '…[recortado:';

function Cadena(AObjeto: TJSONObject; const ANombre: string): string;
begin
  Result := '';
  if AObjeto.GetValue(ANombre) is TJSONString then
    Result := TJSONString(AObjeto.GetValue(ANombre)).Value;
end;

function Entero(AObjeto: TJSONObject; const ANombre: string): Integer;
var
  LValor: TJSONValue;
begin
  Result := 0;
  LValor := AObjeto.GetValue(ANombre);
  if LValor is TJSONNumber then
    Result := Integer(Round(TJSONNumber(LValor).AsDouble));
end;

class function TReproducirLlamada.LeerLinea(const ALinea, AId: string; out ALlamada: TLlamadaGuardada): Boolean;
var
  LJson: TJSONValue;
  LObjeto: TJSONObject;
begin
  Result := False;
  ALlamada := Default(TLlamadaGuardada);
  if Trim(ALinea) = '' then
    Exit;
  LJson := TJSONObject.ParseJSONValue(ALinea);
  if LJson = nil then
    Exit;
  try
    if not (LJson is TJSONObject) then
      Exit;
    LObjeto := TJSONObject(LJson);
    if (Cadena(LObjeto, 'metodo') <> 'tools/call') or (Cadena(LObjeto, 'herramienta') = '') then
      Exit;
    ALlamada.Id := AId;
    ALlamada.Momento := Cadena(LObjeto, 't');
    ALlamada.Herramienta := Cadena(LObjeto, 'herramienta');
    ALlamada.Estado := Entero(LObjeto, 'estado');
    ALlamada.Milisegundos := Entero(LObjeto, 'ms');
    ALlamada.Cliente := Cadena(LObjeto, 'cliente');
    ALlamada.Entrada := Cadena(LObjeto, 'entrada');
    ALlamada.Salida := Cadena(LObjeto, 'salida');
    Result := True;
  finally
    LJson.Free;
  end;
end;

class function TReproducirLlamada.MotivoNoReproducible(const ALlamada: TLlamadaGuardada): string;
var
  LFicha: TFichaHerramienta;
  LJson: TJSONValue;
begin
  Result := '';
  if ALlamada.Herramienta = 'reproducir_llamada' then
    Exit(Tr('es esta misma herramienta'));
  if Pos(MarcaRecorte, ALlamada.Entrada) > 0 then
    Exit(Tr('la entrada quedó recortada (McpRegistroMaxCaracteres)'));
  if Pos(TRedaccion.Marca, ALlamada.Entrada) > 0 then
    Exit(Tr('la entrada tiene datos redactados (tokens o claves)'));
  LJson := TJSONObject.ParseJSONValue(ALlamada.Entrada);
  if LJson = nil then
    Exit(Tr('la entrada no es un JSON legible'));
  LJson.Free;
  if not TCatalogoHerramientas.Buscar(ALlamada.Herramienta, LFicha) then
    Exit(Tr('la herramienta ya no existe'));
  if rhEscribe in LFicha.Rasgos then
    Exit(Tr('la herramienta escribe: no se repiten las llamadas que cambian algo'));
  if LFicha.Riesgo <> rrLow then
    Exit(Tr('la herramienta no es de riesgo bajo'));
  if Pos('proceso:ejecutar', LFicha.Permisos) > 0 then
    Exit(Tr('la herramienta lanza procesos'));
end;

class function TReproducirLlamada.TextoDeSalida(const ASalida: string): string;
var
  LJson: TJSONValue;
  LResultado, LError, LContenido: TJSONValue;
begin
  Result := ASalida;
  LJson := TJSONObject.ParseJSONValue(ASalida);
  if LJson = nil then
    Exit;
  try
    if not (LJson is TJSONObject) then
      Exit;
    LResultado := TJSONObject(LJson).GetValue('result');
    if LResultado is TJSONObject then
    begin
      LContenido := TJSONObject(LResultado).GetValue('content');
      if (LContenido is TJSONArray) and (TJSONArray(LContenido).Count > 0) and (TJSONArray(LContenido).Items[0] is TJSONObject) then
        Exit(Cadena(TJSONObject(TJSONArray(LContenido).Items[0]), 'text'));
    end;
    LError := TJSONObject(LJson).GetValue('error');
    if LError is TJSONObject then
      Exit('ERROR: ' + Cadena(TJSONObject(LError), 'message'));
  finally
    LJson.Free;
  end;
end;

class function TReproducirLlamada.Comparar(const AGuardada, AAhora: string; out ADetalle: string): Boolean;
var
  LAntes, LAhora, LPrefijo: string;
  LLineasA, LLineasB: TArray<string>;
  I, N: Integer;
begin
  ADetalle := '';
  // Una respuesta guardada recortada no es JSON: se compara el principio con la de ahora, redactada igual que la guardada.
  if Pos(MarcaRecorte, AGuardada) > 0 then
  begin
    LPrefijo := Copy(AGuardada, 1, Pos(MarcaRecorte, AGuardada) - 1);
    Result := StartsStr(LPrefijo, TRedaccion.Texto(AAhora));
    if Result then
      ADetalle := Tr('la respuesta guardada estaba recortada: coincide hasta donde se guardó')
    else
      ADetalle := Tr('la respuesta guardada estaba recortada y ya no coincide ni en lo que se guardó');
    Exit;
  end;
  LAntes := TextoDeSalida(AGuardada);
  LAhora := TextoDeSalida(TRedaccion.Texto(AAhora));
  Result := LAntes = LAhora;
  if Result then
    Exit;
  LLineasA := LAntes.Replace(#13#10, #10).Split([#10]);
  LLineasB := LAhora.Replace(#13#10, #10).Split([#10]);
  N := Integer(Length(LLineasA));
  if Integer(Length(LLineasB)) < N then
    N := Integer(Length(LLineasB));
  for I := 0 to N - 1 do
    if LLineasA[I] <> LLineasB[I] then
    begin
      ADetalle := TrF('la primera diferencia está en la línea %d (antes %d líneas, ahora %d)', [I + 1,
        Length(LLineasA), Length(LLineasB)]);
      Exit;
    end;
  ADetalle := TrF('una es más larga que la otra (antes %d líneas, ahora %d)', [Length(LLineasA), Length(LLineasB)]);
end;

class function TReproducirLlamada.Listar(const ACarpeta: string; ADias, ALimite: Integer; AHoy: TDateTime): TArray<TLlamadaGuardada>;
var
  LArchivos: TArray<string>;
  LArchivo, LFecha, LMinima: string;
  LLineas: TArray<string>;
  LLista: TList<TLlamadaGuardada>;
  LLlamada: TLlamadaGuardada;
  I, LNumero: Integer;
begin
  Result := nil;
  if not TDirectory.Exists(ACarpeta) then
    Exit;
  LMinima := FormatDateTime('yyyymmdd', AHoy - ADias + 1);
  LArchivos := TDirectory.GetFiles(ACarpeta, 'mcp-*.jsonl');
  TArray.Sort<string>(LArchivos);
  LLista := TList<TLlamadaGuardada>.Create;
  try
    // De la más reciente a la más antigua: el último archivo y, dentro de él, la última línea.
    for I := Integer(Length(LArchivos)) - 1 downto 0 do
    begin
      LArchivo := LArchivos[I];
      LFecha := Copy(ChangeFileExt(ExtractFileName(LArchivo), ''), 5, 8);
      if LFecha < LMinima then
        Continue;
      LLineas := TFile.ReadAllLines(LArchivo, TEncoding.UTF8);
      for LNumero := Integer(Length(LLineas)) downto 1 do
      begin
        if Integer(LLista.Count) >= ALimite then
          Break;
        if LeerLinea(LLineas[LNumero - 1], LFecha + '#' + IntToStr(LNumero), LLlamada) then
          LLista.Add(LLlamada);
      end;
      if Integer(LLista.Count) >= ALimite then
        Break;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TReproducirLlamada.Buscar(const ACarpeta, AId: string; out ALlamada: TLlamadaGuardada): Boolean;
var
  LNumero: Integer;
  LFecha, LRuta: string;
  LLineas: TArray<string>;
begin
  Result := False;
  ALlamada := Default(TLlamadaGuardada);
  if Pos('#', AId) <> 9 then
    Exit;
  LFecha := Copy(AId, 1, 8);
  LNumero := StrToIntDef(Copy(AId, 10, MaxInt), 0);
  if (LNumero < 1) or (StrToIntDef(LFecha, 0) = 0) then
    Exit;
  LRuta := TPath.Combine(ACarpeta, 'mcp-' + LFecha + '.jsonl');
  if not TFile.Exists(LRuta) then
    Exit;
  LLineas := TFile.ReadAllLines(LRuta, TEncoding.UTF8);
  if LNumero > Integer(Length(LLineas)) then
    Exit;
  Result := LeerLinea(LLineas[LNumero - 1], AId, ALlamada);
end;

end.