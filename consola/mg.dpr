// Copyright: Antonio Alcazar Ruiz 2026
program mg;

{$APPTYPE CONSOLE}

// Consulta el índice de MiGuguel desde la consola, sin MCP en quien la llama: una persona, un script o un agente que
// ejecuta órdenes. Llama al servidor en marcha, con una lista cerrada de órdenes que solo leen (TConsola.Ruta).
//
// La respuesta va por la salida estándar (UTF-8 si está redirigida) y los avisos y errores por la de error.
// Uso: mg ayuda. Compilar: consola\construir.cmd.

uses
  System.Classes,
  System.Net.HttpClient,
  System.Net.URLClient,
  System.SysUtils,
  Winapi.Windows,
  MiGuguel.Consola.Ordenes in 'MiGuguel.Consola.Ordenes.pas';

const
  UrlPorDefecto = 'http://127.0.0.1:8080';
  TiempoConexionMs = 5000;
  // Más que el límite de fábrica de una herramienta (McpTiempoMaximoSeg, 60 s).
  TiempoRespuestaMs = 120000;

/// <summary>Escribe un texto. En una consola, con sus acentos sea cual sea su página de códigos; redirigido, en UTF-8.</summary>
procedure Escribir(ASalida: DWORD; const ATexto: string);
var
  LManejador: THandle;
  LModo, LEscritos: DWORD;
  LTexto: string;
  LBytes: TBytes;
  LDesde: Integer;
begin
  LManejador := GetStdHandle(ASalida);
  LTexto := TrimRight(ATexto) + sLineBreak;
  if GetConsoleMode(LManejador, LModo) then
  begin
    // WriteConsole no admite textos muy largos de una vez.
    LDesde := 1;
    while LDesde <= Length(LTexto) do
    begin
      if not WriteConsole(LManejador, @LTexto[LDesde], DWORD(Length(Copy(LTexto, LDesde, 8000))), LEscritos, nil) or
        (LEscritos = 0) then
        Exit;
      Inc(LDesde, Integer(LEscritos));
    end;
  end
  else
  begin
    LBytes := TEncoding.UTF8.GetBytes(LTexto);
    LDesde := 0;
    // Si quien lee cierra antes (mg ... | head), se deja de escribir sin dar un error.
    while (LDesde < Length(LBytes)) and
      WriteFile(LManejador, LBytes[LDesde], DWORD(Length(LBytes) - LDesde), LEscritos, nil) and (LEscritos > 0) do
      Inc(LDesde, Integer(LEscritos));
  end;
end;

function Servidor(const AOrden: TOrdenConsola): string;
begin
  Result := AOrden.Url;
  if Result = '' then
    Result := Trim(GetEnvironmentVariable('MIGUGUEL_URL')).TrimRight(['/']);
  if Result = '' then
    Result := UrlPorDefecto;
end;

/// <summary>Los trabajos del servidor, o vacío si este MiGuguel no tiene la API.</summary>
function PedirTrabajos(ACliente: THTTPClient; const AUrl: string): string;
var
  LRespuesta: IHTTPResponse;
begin
  LRespuesta := ACliente.Get(AUrl + '/api/trabajos');
  if LRespuesta.StatusCode = 200 then
    Result := LRespuesta.ContentAsString(TEncoding.UTF8)
  else
    Result := '';
end;

function Llamar(ACliente: THTTPClient; const ADireccion, APeticion: string; out ATexto: string): Integer;
var
  LCuerpo: TStringStream;
  LRespuesta: IHTTPResponse;
begin
  LCuerpo := TStringStream.Create(APeticion, TEncoding.UTF8);
  try
    LRespuesta := ACliente.Post(ADireccion, LCuerpo, nil,
      [TNameValuePair.Create('Content-Type', 'application/json; charset=utf-8'),
       TNameValuePair.Create('Accept', 'application/json')]);
  finally
    LCuerpo.Free;
  end;
  if LRespuesta.StatusCode <> 200 then
  begin
    ATexto := Format('MiGuguel respondió %d: %s', [LRespuesta.StatusCode, LRespuesta.ContentAsString(TEncoding.UTF8)]);
    Exit(SalidaError);
  end;
  Result := TConsola.Respuesta(LRespuesta.ContentAsString(TEncoding.UTF8), ATexto);
end;

function Ejecutar(const AOrden: TOrdenConsola): Integer;
var
  LCliente: THTTPClient;
  LUrl, LTrabajos, LTrabajo, LTexto: string;
begin
  LUrl := Servidor(AOrden);
  LCliente := THTTPClient.Create;
  try
    LCliente.ConnectionTimeout := TiempoConexionMs;
    LCliente.ResponseTimeout := TiempoRespuestaMs;
    // Es el nombre con el que sale en la auditoría.
    LCliente.UserAgent := 'mg-consola/1.0';
    LTrabajo := AOrden.Trabajo;
    if (AOrden.Accion = acTrabajos) or ((LTrabajo = '') and not AOrden.Todos) then
    begin
      LTrabajos := PedirTrabajos(LCliente, LUrl);
      if AOrden.Accion = acTrabajos then
      begin
        if LTrabajos = '' then
        begin
          Escribir(STD_ERROR_HANDLE, 'Este MiGuguel no tiene la API que da la lista (grupo api).');
          Exit(SalidaError);
        end;
        Escribir(STD_OUTPUT_HANDLE, TConsola.ListaTrabajos(LTrabajos));
        Exit(SalidaBien);
      end;
      LTrabajo := TConsola.TrabajoDeCarpeta(LTrabajos, GetCurrentDir);
      if (LTrabajo = '') and AOrden.ExigeTrabajo then
      begin
        Escribir(STD_ERROR_HANDLE, 'Esta carpeta no está en ningún trabajo: di cuál con --trabajo. «mg trabajos» los enseña.');
        Exit(SalidaUso);
      end;
      if LTrabajo = '' then
        Escribir(STD_ERROR_HANDLE, '(Esta carpeta no está en ningún trabajo: se mira en todos.)');
    end;
    Result := Llamar(LCliente, LUrl + TConsola.Ruta(AOrden), TConsola.Peticion(AOrden, LTrabajo), LTexto);
    if Result = SalidaBien then
      Escribir(STD_OUTPUT_HANDLE, LTexto)
    else
      Escribir(STD_ERROR_HANDLE, LTexto);
  finally
    LCliente.Free;
  end;
end;

var
  LArgumentos: TArray<string>;
  LIndice: Integer;
  LOrden: TOrdenConsola;
begin
  SetLength(LArgumentos, ParamCount);
  for LIndice := 1 to ParamCount do
    LArgumentos[LIndice - 1] := ParamStr(LIndice);
  LOrden := TConsola.Interpretar(LArgumentos);
  if LOrden.Error <> '' then
  begin
    Escribir(STD_ERROR_HANDLE, LOrden.Error);
    ExitCode := SalidaUso;
  end
  else if LOrden.Accion = acAyuda then
    Escribir(STD_OUTPUT_HANDLE, TConsola.Ayuda)
  else
    try
      ExitCode := Ejecutar(LOrden);
    except
      on E: Exception do
      begin
        Escribir(STD_ERROR_HANDLE, 'MiGuguel no responde en ' + Servidor(LOrden) + '. ¿Está en marcha? (' + E.Message + ')');
        ExitCode := SalidaSinServidor;
      end;
    end;
end.
