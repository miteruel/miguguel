// Copyright: Antonio Alcazar Ruiz 2026
program MiguguelPuente;

{$APPTYPE CONSOLE}

// Puente stdio ↔ HTTP para MiGuguel. Claude Desktop lanza este programa y le habla por entrada y salida estándar,
// con un mensaje JSON-RPC por línea. Cada mensaje se reenvía por POST al endpoint /mcp del servidor local y la
// respuesta vuelve por la salida. Por la salida solo sale JSON: los diagnósticos van a la salida de error.
//
// Uso: MiguguelPuente.exe [url] [segundos]. Por defecto, http://127.0.0.1:8080/mcp y 3660 segundos de espera
// por respuesta (más que el límite máximo del servidor, McpTiempoMaximoSeg).

uses
  System.Classes,
  System.JSON,
  System.Net.HttpClient,
  System.Net.URLClient,
  System.SysUtils,
  Winapi.Windows;

const
  UrlPorDefecto = 'http://127.0.0.1:8080/mcp';
  // El límite de cada herramienta lo pone el servidor (McpTiempoMaximoSeg, como mucho 3600 s). El puente espera
  // un poco más que ese máximo para no cortar nunca antes que el servidor. Se puede cambiar con el segundo argumento.
  TiempoRespuestaPorDefectoSeg = 3660;
  // Conectar con el servidor local es inmediato: si tarda más, el servidor no está en marcha.
  TiempoConexionMs = 10000;
  ErrorServidor = -32000;
  ErrorJsonNoValido = -32700;

/// <summary>Error JSON-RPC para AId. Sin id (notificación o mensaje roto) la respuesta lleva id null.</summary>
function ErrorJson(AId: TJSONValue; ACodigo: Integer; const AMensaje: string): string;
var
  LObjeto, LError: TJSONObject;
begin
  LObjeto := TJSONObject.Create;
  try
    LObjeto.AddPair('jsonrpc', '2.0');
    if AId <> nil then
      LObjeto.AddPair('id', AId.Clone as TJSONValue)
    else
      LObjeto.AddPair('id', TJSONNull.Create);
    LError := TJSONObject.Create;
    LError.AddPair('code', TJSONNumber.Create(ACodigo));
    LError.AddPair('message', AMensaje);
    LObjeto.AddPair('error', LError);
    Result := LObjeto.ToString;
  finally
    LObjeto.Free;
  end;
end;

/// <summary>Escribe una línea en la salida estándar, en UTF-8 y sin BOM, y la vacía.</summary>
procedure EscribirLinea(ASalida: TStream; const ATexto: string);
var
  LLinea: string;
  LBytes: TBytes;
begin
  // Una respuesta JSON debe ocupar una sola línea: se quitan los saltos que pudiera traer.
  LLinea := ATexto.Replace(#13, ' ').Replace(#10, ' ') + #10;
  LBytes := TEncoding.UTF8.GetBytes(LLinea);
  ASalida.WriteBuffer(LBytes[0], Length(LBytes));
end;

/// <summary>Reenvía un mensaje al servidor y escribe su respuesta, si la hay.</summary>
procedure Procesar(const ALinea, AUrl: string; ACliente: THTTPClient; ASalida: TStream);
var
  LPeticion: TJSONValue;
  LId: TJSONValue;
  LCuerpo: TStringStream;
  LRespuesta: IHTTPResponse;
  LTexto: string;
begin
  LPeticion := TJSONObject.ParseJSONValue(ALinea);
  try
    if not (LPeticion is TJSONObject) then
    begin
      EscribirLinea(ASalida, ErrorJson(nil, ErrorJsonNoValido, 'El mensaje no es JSON válido.'));
      Exit;
    end;
    LId := TJSONObject(LPeticion).GetValue('id');

    LCuerpo := TStringStream.Create(ALinea, TEncoding.UTF8);
    try
      try
        LRespuesta := ACliente.Post(AUrl, LCuerpo, nil,
          [TNameValuePair.Create('Content-Type', 'application/json; charset=utf-8'),
           TNameValuePair.Create('Accept', 'application/json')]);
      except
        on E: Exception do
        begin
          // Sin respuesta del servidor, un mensaje con id se contesta con error: si no, el cliente espera para siempre.
          if LId <> nil then
            EscribirLinea(ASalida, ErrorJson(LId, ErrorServidor,
              'MiGuguel no responde en ' + AUrl + '. ¿Está en marcha? (' + E.Message + ')'));
          Exit;
        end;
      end;
    finally
      LCuerpo.Free;
    end;

    LTexto := Trim(LRespuesta.ContentAsString(TEncoding.UTF8));
    if LRespuesta.StatusCode >= 400 then
    begin
      if LId <> nil then
        EscribirLinea(ASalida, ErrorJson(LId, ErrorServidor,
          'MiGuguel respondió ' + IntToStr(LRespuesta.StatusCode) + ': ' + LTexto));
      Exit;
    end;
    // Las notificaciones no tienen respuesta: el servidor contesta 202 con una página HTML. Eso no es JSON y no se
    // reenvía: a Claude solo le llega JSON por la salida.
    if (LTexto <> '') and ((LTexto[1] = '{') or (LTexto[1] = '[')) then
      EscribirLinea(ASalida, LTexto)
    else if LId <> nil then
      EscribirLinea(ASalida, ErrorJson(LId, ErrorServidor,
        'MiGuguel devolvió una respuesta que no es JSON (código ' + IntToStr(LRespuesta.StatusCode) + ').'));
  finally
    LPeticion.Free;
  end;
end;

var
  LUrl, LLinea: string;
  LCliente: THTTPClient;
  LSalida: THandleStream;
  LSegundos: Integer;
begin
  LUrl := UrlPorDefecto;
  if ParamCount >= 1 then
    LUrl := ParamStr(1);
  LSegundos := TiempoRespuestaPorDefectoSeg;
  if ParamCount >= 2 then
    LSegundos := StrToIntDef(ParamStr(2), TiempoRespuestaPorDefectoSeg);
  if LSegundos < 1 then
    LSegundos := TiempoRespuestaPorDefectoSeg;

  // Claude envía UTF-8: la entrada se lee así para que los acentos lleguen bien.
  SetTextCodePage(Input, CP_UTF8);
  LCliente := THTTPClient.Create;
  LSalida := THandleStream.Create(GetStdHandle(STD_OUTPUT_HANDLE));
  try
    LCliente.ConnectionTimeout := TiempoConexionMs;
    LCliente.ResponseTimeout := LSegundos * 1000;
    while not Eof(Input) do
    begin
      ReadLn(LLinea);
      if Trim(LLinea) <> '' then
        Procesar(LLinea, LUrl, LCliente, LSalida);
    end;
  finally
    LSalida.Free;
    LCliente.Free;
  end;
end.
