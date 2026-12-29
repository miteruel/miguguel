// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.RegistroMcp;

interface

type
  /// <summary>
  /// Registro de las comunicaciones del servidor MCP: cada intercambio (mensaje que llega y respuesta que sale) como una
  /// línea JSON en «datos\mcp\mcp-AAAAMMDD.jsonl». Desactivado por defecto: lo que pasa por el MCP puede incluir código
  /// y rutas. Nunca guarda cabeceras y quita los tokens, claves y firmas que reconoce (TRedaccion). Un fallo al escribir no afecta a la respuesta del MCP.
  /// </summary>
  TRegistroMcp = class sealed
  strict private
    class var FActivo: Boolean;
    class var FCarpeta: string;
    class var FDias: Integer;
    class var FMaxCaracteres: Integer;
    class var FDiaLimpiado: Integer;
    class var FFalloAvisado: Boolean;
  public const
    Prefijo = 'mcp-';
    Extension = '.jsonl';
  public
    /// <summary>Activa o desactiva el registro. ADias: cuántos días se conservan los archivos (se borran los más viejos).</summary>
    class procedure Configurar(AActivo: Boolean; const ACarpeta: string; ADias, AMaxCaracteres: Integer); static;
    class function Activo: Boolean; static;
    /// <summary>Ruta del archivo del día.</summary>
    class function RutaDelDia(const ACarpeta: string; AFecha: TDateTime): string; static;
    /// <summary>
    /// La línea JSON de un intercambio. Saca el método y la herramienta del mensaje de entrada si se pueden leer, y
    /// recorta cada texto a AMaxCaracteres.
    /// </summary>
    class function Linea(const AEntrada, ASalida: string; AEstado, AMilisegundos: Integer; const ACliente: string;
      AMaxCaracteres: Integer; AMomento: TDateTime): string; static;
    /// <summary>Anota un intercambio si el registro está activo. No lanza excepciones.</summary>
    class procedure Anotar(const AEntrada, ASalida: string; AEstado, AMilisegundos: Integer; const ACliente: string); static;
    /// <summary>Borra los archivos del registro con más de ADias días respecto a AHoy. Devuelve cuántos borró.</summary>
    class function Limpiar(const ACarpeta: string; ADias: Integer; AHoy: TDateTime): Integer; static;
  end;

implementation

uses
  System.IOUtils,
  System.JSON,
  System.SyncObjs,
  System.SysUtils,
  MiGuguel.Nucleo.Redaccion,
  MiGuguel.Nucleo.Registro;

var
  GCerrojo: TCriticalSection;

/// <summary>Recorta un texto a AMaximo caracteres y avisa de cuánto había.</summary>
function Recortar(const ATexto: string; AMaximo: Integer): string;
begin
  if (AMaximo <= 0) or (Length(ATexto) <= AMaximo) then
    Exit(ATexto);
  Result := Copy(ATexto, 1, AMaximo) + '…[recortado: ' + IntToStr(Length(ATexto)) + ' caracteres en total]';
end;

class procedure TRegistroMcp.Configurar(AActivo: Boolean; const ACarpeta: string; ADias, AMaxCaracteres: Integer);
begin
  GCerrojo.Enter;
  try
    FActivo := AActivo and (ACarpeta <> '');
    FCarpeta := ACarpeta;
    FDias := ADias;
    FMaxCaracteres := AMaxCaracteres;
    FDiaLimpiado := 0;
    FFalloAvisado := False;
  finally
    GCerrojo.Leave;
  end;
end;

class function TRegistroMcp.Activo: Boolean;
begin
  Result := FActivo;
end;

class function TRegistroMcp.RutaDelDia(const ACarpeta: string; AFecha: TDateTime): string;
begin
  Result := TPath.Combine(ACarpeta, Prefijo + FormatDateTime('yyyymmdd', AFecha) + Extension);
end;

class function TRegistroMcp.Linea(const AEntrada, ASalida: string; AEstado, AMilisegundos: Integer;
  const ACliente: string; AMaxCaracteres: Integer; AMomento: TDateTime): string;
var
  LObjeto, LEntrada, LParametros: TJSONObject;
  LValor: TJSONValue;
  LAnalizada: TJSONValue;
  LMetodo, LHerramienta: string;
begin
  LMetodo := '';
  LHerramienta := '';
  LAnalizada := TJSONObject.ParseJSONValue(AEntrada);
  try
    if LAnalizada is TJSONObject then
    begin
      LEntrada := TJSONObject(LAnalizada);
      if LEntrada.TryGetValue<TJSONValue>('method', LValor) and (LValor is TJSONString) then
        LMetodo := LValor.Value;
      if LEntrada.TryGetValue<TJSONValue>('params', LValor) and (LValor is TJSONObject) then
      begin
        LParametros := TJSONObject(LValor);
        if LParametros.TryGetValue<TJSONValue>('name', LValor) and (LValor is TJSONString) then
          LHerramienta := LValor.Value;
      end;
    end;
  finally
    LAnalizada.Free;
  end;

  LObjeto := TJSONObject.Create;
  try
    LObjeto.AddPair('t', FormatDateTime('yyyy-mm-dd"T"hh:nn:ss.zzz', AMomento));
    LObjeto.AddPair('cliente', ACliente);
    LObjeto.AddPair('metodo', LMetodo);
    if LHerramienta <> '' then
      LObjeto.AddPair('herramienta', LHerramienta);
    LObjeto.AddPair('estado', TJSONNumber.Create(AEstado));
    LObjeto.AddPair('ms', TJSONNumber.Create(AMilisegundos));
    // Se quitan tokens, claves y firmas antes de recortar y guardar.
    LObjeto.AddPair('entrada', Recortar(TRedaccion.Texto(AEntrada), AMaxCaracteres));
    LObjeto.AddPair('salida', Recortar(TRedaccion.Texto(ASalida), AMaxCaracteres));
    Result := LObjeto.ToJSON;
  finally
    LObjeto.Free;
  end;
end;

class function TRegistroMcp.Limpiar(const ACarpeta: string; ADias: Integer; AHoy: TDateTime): Integer;
var
  LRuta, LNombre, LFecha: string;
  LDia: TDateTime;
  LAnio, LMes, LDiaMes: Word;
begin
  Result := 0;
  if (ADias <= 0) or (not TDirectory.Exists(ACarpeta)) then
    Exit;
  for LRuta in TDirectory.GetFiles(ACarpeta, Prefijo + '*' + Extension) do
  begin
    // Solo se tocan los archivos con el nombre exacto del registro: mcp-AAAAMMDD.jsonl.
    LNombre := ExtractFileName(LRuta);
    LFecha := Copy(LNombre, Length(Prefijo) + 1, 8);
    if (Length(LNombre) <> Length(Prefijo) + 8 + Length(Extension)) or (StrToIntDef(LFecha, -1) < 0) then
      Continue;
    LAnio := Word(StrToInt(Copy(LFecha, 1, 4)));
    LMes := Word(StrToInt(Copy(LFecha, 5, 2)));
    LDiaMes := Word(StrToInt(Copy(LFecha, 7, 2)));
    if not TryEncodeDate(LAnio, LMes, LDiaMes, LDia) then
      Continue;
    if Trunc(AHoy) - Trunc(LDia) > ADias then
    begin
      TFile.Delete(LRuta);
      Inc(Result);
    end;
  end;
end;

class procedure TRegistroMcp.Anotar(const AEntrada, ASalida: string; AEstado, AMilisegundos: Integer;
  const ACliente: string);
var
  LRuta, LLinea: string;
  LCodificacion: TEncoding;
  LAhora: TDateTime;
begin
  if not FActivo then
    Exit;
  try
    LAhora := Now;
    LLinea := Linea(AEntrada, ASalida, AEstado, AMilisegundos, ACliente, FMaxCaracteres, LAhora);
    GCerrojo.Enter;
    try
      TDirectory.CreateDirectory(FCarpeta);
      // Una vez al día, antes de escribir, se retiran los archivos que ya pasaron del plazo.
      if FDiaLimpiado <> Integer(Trunc(LAhora)) then
      begin
        FDiaLimpiado := Integer(Trunc(LAhora));
        Limpiar(FCarpeta, FDias, LAhora);
      end;
      LRuta := RutaDelDia(FCarpeta, LAhora);
      // UTF-8 sin BOM: cada línea es JSON por sí sola y el archivo se puede leer línea a línea.
      LCodificacion := TUTF8Encoding.Create(False);
      try
        TFile.AppendAllText(LRuta, LLinea + sLineBreak, LCodificacion);
      finally
        LCodificacion.Free;
      end;
    finally
      GCerrojo.Leave;
    end;
  except
    on E: Exception do
      if not FFalloAvisado then
      begin
        FFalloAvisado := True;
        TRegistro.Info('Registro MCP: no se pudo escribir (' + E.Message + '). Se sigue sin registrar.');
      end;
  end;
end;

initialization
  GCerrojo := TCriticalSection.Create;

finalization
  GCerrojo.Free;

end.
