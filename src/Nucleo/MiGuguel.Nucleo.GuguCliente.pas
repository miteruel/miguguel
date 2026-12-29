// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.GuguCliente;

interface

uses
  System.JSON,
  System.SysUtils,
  System.Generics.Collections,
  MiGuguel.Datos.Parejas;

type
  /// <summary>Resultado de emparejarse: cómo se presenta el otro ordenador y la clave que comparten.</summary>
  TResultadoEmparejar = record
    Nombre: string;
    Secreto: string;
  end;

  /// <summary>
  /// Llamadas de este MiGuguel a otros (las parejas). Todas van con un tiempo máximo corto: una pareja apagada no
  /// debe bloquear el panel. Las peticiones firmadas llevan X-Gugu-Nombre, X-Gugu-Fecha y X-Gugu-Firma.
  /// </summary>
  TGuguCliente = class sealed
  public const
    TiempoMaximoMs = 5000;
    // La pareja tarda en comprimir el repositorio (decenas de segundos): la descarga espera mucho más.
    TiempoMaximoRepoMs = 600000;
  public
    /// <summary>Canjea un código de emparejamiento en el otro ordenador. Lanza EArgumentException si lo rechaza.</summary>
    class function Emparejar(const AUrl, ACodigo, ANombreLocal: string; APuertoLocal: Integer): TResultadoEmparejar; static;
    /// <summary>Estado de los trabajos de la pareja, como JSON. Lanza EArgumentException con el motivo si falla.</summary>
    class function Estado(const APareja: TPareja; const ANombreLocal: string): string; static;
    /// <summary>Busca AConsulta en los trabajos visibles de la pareja, como JSON. Lanza EArgumentException si falla.</summary>
    class function Buscar(const APareja: TPareja; const ANombreLocal, AConsulta: string): string; static;
    /// <summary>
    /// Consulta firmada a /gugu/consulta: ATipo y pares clave-valor (todo texto). Devuelve el JSON de respuesta.
    /// Lanza EArgumentException con el motivo si la pareja no responde o rechaza la petición.
    /// </summary>
    class function Consulta(const APareja: TPareja; const ANombreLocal, ATipo: string;
      const AArgumentos: TArray<TPair<string, string>>): string; static;
    /// <summary>Como Consulta, pero devuelve el JSON ya leído. Lanza EArgumentException si no es un objeto JSON.</summary>
    class function ConsultaJson(const APareja: TPareja; const ANombreLocal, ATipo: string;
      const AArgumentos: TArray<TPair<string, string>>): TJSONObject; static;
    /// <summary>Descarga el zip de un repositorio que comparte la pareja en ADestinoZip. Devuelve los bytes. Lanza EArgumentException si falla.</summary>
    class function DescargarRepo(const APareja: TPareja; const ANombreLocal, ANombreRepo, ADestinoZip: string): Int64; static;
    /// <summary>Dirección completa de un endpoint de la pareja.</summary>
    class function Direccion(const AUrl, ARuta: string): string; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.Net.HttpClient,
  System.Net.URLClient,
  System.NetEncoding,
  MiGuguel.Nucleo.Gugu;

class function TGuguCliente.Direccion(const AUrl, ARuta: string): string;
begin
  Result := AUrl.TrimRight(['/']) + ARuta;
end;

function ClienteHttp: THTTPClient;
begin
  Result := THTTPClient.Create;
  Result.ConnectionTimeout := TGuguCliente.TiempoMaximoMs;
  Result.ResponseTimeout := TGuguCliente.TiempoMaximoMs;
end;

class function TGuguCliente.Emparejar(const AUrl, ACodigo, ANombreLocal: string; APuertoLocal: Integer): TResultadoEmparejar;
var
  LCliente: THTTPClient;
  LCuerpo: TStringStream;
  LRespuesta: IHTTPResponse;
  LJson: TJSONValue;
begin
  LCliente := ClienteHttp;
  LCuerpo := TStringStream.Create('{"codigo":"' + ACodigo + '","nombre":"' + ANombreLocal + '","puerto":' +
    IntToStr(APuertoLocal) + '}', TEncoding.UTF8);
  try
    LRespuesta := LCliente.Post(Direccion(AUrl, '/gugu/emparejar'), LCuerpo, nil,
      [TNameValuePair.Create('Content-Type', 'application/json; charset=utf-8')]);
    if LRespuesta.StatusCode <> 200 then
      raise EArgumentException.Create(TrF('La otra máquina ha rechazado el emparejamiento (%d): %s',
        [LRespuesta.StatusCode, LRespuesta.ContentAsString(TEncoding.UTF8)]));
    LJson := TJSONObject.ParseJSONValue(LRespuesta.ContentAsString(TEncoding.UTF8));
    try
      if not (LJson is TJSONObject) then
        raise EArgumentException.Create(Tr('La respuesta de la otra máquina no es válida.'));
      Result.Nombre := (LJson as TJSONObject).GetValue('nombre').Value;
      Result.Secreto := (LJson as TJSONObject).GetValue('secreto').Value;
    finally
      LJson.Free;
    end;
  finally
    LCuerpo.Free;
    LCliente.Free;
  end;
end;

class function TGuguCliente.Buscar(const APareja: TPareja; const ANombreLocal, AConsulta: string): string;
const
  Ruta = '/gugu/buscar';
var
  LCliente: THTTPClient;
  LCuerpo, LFecha, LNonce, LFirma: string;
  LFlujo: TStringStream;
  LRespuesta: IHTTPResponse;
begin
  // Cuerpo solo ASCII (porcentajes): la firma y el servidor ven exactamente los mismos bytes.
  LCuerpo := 'q=' + TNetEncoding.URL.Encode(AConsulta);
  LFecha := TGugu.FechaActual;
  LNonce := TGugu.NuevoNonce;
  LFirma := TGugu.Firma(APareja.Secreto, 'POST', Ruta, LFecha, ANombreLocal, LNonce, LCuerpo);
  LCliente := ClienteHttp;
  LFlujo := TStringStream.Create(LCuerpo, TEncoding.ASCII);
  try
    try
      LRespuesta := LCliente.Post(Direccion(APareja.Url, Ruta), LFlujo, nil,
        [TNameValuePair.Create('Content-Type', 'application/x-www-form-urlencoded'),
         TNameValuePair.Create('X-Gugu-Nombre', ANombreLocal),
         TNameValuePair.Create('X-Gugu-Fecha', LFecha),
         TNameValuePair.Create('X-Gugu-Nonce', LNonce),
         TNameValuePair.Create('X-Gugu-Firma', LFirma)]);
    except
      on E: Exception do
        raise EArgumentException.Create(TrF('No se puede llegar a «%s» en %s (¿está encendido y en la misma red?).',
          [APareja.Nombre, APareja.Url]));
    end;
    if LRespuesta.StatusCode <> 200 then
      raise EArgumentException.Create(TrF('«%s» ha respondido %d: %s',
        [APareja.Nombre, LRespuesta.StatusCode, LRespuesta.ContentAsString(TEncoding.UTF8)]));
    Result := LRespuesta.ContentAsString(TEncoding.UTF8);
  finally
    LFlujo.Free;
    LCliente.Free;
  end;
end;

class function TGuguCliente.Consulta(const APareja: TPareja; const ANombreLocal, ATipo: string;
  const AArgumentos: TArray<TPair<string, string>>): string;
const
  Ruta = '/gugu/consulta';
var
  LPeticion: TJSONObject;
  LPar: TPair<string, string>;
  LTexto, LCuerpo, LFecha, LNonce, LFirma: string;
  LCliente: THTTPClient;
  LFlujo: TStringStream;
  LRespuesta: IHTTPResponse;
begin
  LPeticion := TJSONObject.Create;
  try
    LPeticion.AddPair('tipo', ATipo);
    for LPar in AArgumentos do
      LPeticion.AddPair(LPar.Key, LPar.Value);
    LTexto := LPeticion.ToString;
  finally
    LPeticion.Free;
  end;
  // Cuerpo solo ASCII (porcentajes), igual que /gugu/buscar: la firma y el servidor ven los mismos bytes.
  LCuerpo := 'datos=' + TNetEncoding.URL.Encode(LTexto);
  LFecha := TGugu.FechaActual;
  LNonce := TGugu.NuevoNonce;
  LFirma := TGugu.Firma(APareja.Secreto, 'POST', Ruta, LFecha, ANombreLocal, LNonce, LCuerpo);
  LCliente := ClienteHttp;
  LFlujo := TStringStream.Create(LCuerpo, TEncoding.ASCII);
  try
    try
      LRespuesta := LCliente.Post(Direccion(APareja.Url, Ruta), LFlujo, nil,
        [TNameValuePair.Create('Content-Type', 'application/x-www-form-urlencoded'),
         TNameValuePair.Create('X-Gugu-Nombre', ANombreLocal),
         TNameValuePair.Create('X-Gugu-Fecha', LFecha),
         TNameValuePair.Create('X-Gugu-Nonce', LNonce),
         TNameValuePair.Create('X-Gugu-Firma', LFirma)]);
    except
      on E: Exception do
        raise EArgumentException.Create(TrF('No se puede llegar a «%s» en %s (¿está encendido y en la misma red?).',
          [APareja.Nombre, APareja.Url]));
    end;
    if LRespuesta.StatusCode <> 200 then
      raise EArgumentException.Create(TrF('«%s» ha respondido %d: %s',
        [APareja.Nombre, LRespuesta.StatusCode, LRespuesta.ContentAsString(TEncoding.UTF8)]));
    Result := LRespuesta.ContentAsString(TEncoding.UTF8);
  finally
    LFlujo.Free;
    LCliente.Free;
  end;
end;

class function TGuguCliente.ConsultaJson(const APareja: TPareja; const ANombreLocal, ATipo: string;
  const AArgumentos: TArray<TPair<string, string>>): TJSONObject;
begin
  Result := TJSONObject.ParseJSONValue(Consulta(APareja, ANombreLocal, ATipo, AArgumentos)) as TJSONObject;
  if Result = nil then
    raise EArgumentException.Create(TrF('La respuesta de «%s» no es válida.', [APareja.Nombre]));
end;

class function TGuguCliente.Estado(const APareja: TPareja; const ANombreLocal: string): string;
const
  Ruta = '/gugu/estado';
var
  LCliente: THTTPClient;
  LFecha, LNonce, LFirma: string;
  LRespuesta: IHTTPResponse;
begin
  LFecha := TGugu.FechaActual;
  LNonce := TGugu.NuevoNonce;
  LFirma := TGugu.Firma(APareja.Secreto, 'GET', Ruta, LFecha, ANombreLocal, LNonce, '');
  LCliente := ClienteHttp;
  try
    try
      LRespuesta := LCliente.Get(Direccion(APareja.Url, Ruta), nil,
        [TNameValuePair.Create('X-Gugu-Nombre', ANombreLocal),
         TNameValuePair.Create('X-Gugu-Fecha', LFecha),
         TNameValuePair.Create('X-Gugu-Nonce', LNonce),
         TNameValuePair.Create('X-Gugu-Firma', LFirma)]);
    except
      on E: Exception do
        raise EArgumentException.Create(TrF('No se puede llegar a «%s» en %s (¿está encendido y en la misma red?).',
          [APareja.Nombre, APareja.Url]));
    end;
    if LRespuesta.StatusCode <> 200 then
      // Se muestra lo que responde la pareja: distingue una firma mala de una fecha desfasada o una repetición.
      raise EArgumentException.Create(TrF('«%s» ha respondido %d: %s',
        [APareja.Nombre, LRespuesta.StatusCode, LRespuesta.ContentAsString(TEncoding.UTF8)]));
    Result := LRespuesta.ContentAsString(TEncoding.UTF8);
  finally
    LCliente.Free;
  end;
end;

class function TGuguCliente.DescargarRepo(const APareja: TPareja; const ANombreLocal, ANombreRepo, ADestinoZip: string): Int64;
const
  Ruta = '/gugu/repo';
var
  LCliente: THTTPClient;
  LFlujo: TFileStream;
  LFecha, LNonce, LFirma: string;
  LRespuesta: IHTTPResponse;
begin
  LFecha := TGugu.FechaActual;
  LNonce := TGugu.NuevoNonce;
  // Se firma con el cuerpo «nombre=…», el mismo que recalcula el servidor a partir de la consulta.
  LFirma := TGugu.Firma(APareja.Secreto, 'GET', Ruta, LFecha, ANombreLocal, LNonce, 'nombre=' + ANombreRepo);
  LCliente := ClienteHttp;
  try
    LCliente.ResponseTimeout := TGuguCliente.TiempoMaximoRepoMs;
    LFlujo := TFileStream.Create(ADestinoZip, fmCreate);
    try
      try
        LRespuesta := LCliente.Get(Direccion(APareja.Url, Ruta + '?nombre=' + ANombreRepo), LFlujo,
          [TNameValuePair.Create('X-Gugu-Nombre', ANombreLocal),
           TNameValuePair.Create('X-Gugu-Fecha', LFecha),
           TNameValuePair.Create('X-Gugu-Nonce', LNonce),
           TNameValuePair.Create('X-Gugu-Firma', LFirma)]);
      except
        on E: Exception do
          raise EArgumentException.Create(TrF('No se puede llegar a «%s» en %s (¿está encendido y en la misma red?).',
            [APareja.Nombre, APareja.Url]));
      end;
      if LRespuesta.StatusCode <> 200 then
        raise EArgumentException.Create(TrF('«%s» ha respondido %d al pedir el repositorio «%s».',
          [APareja.Nombre, LRespuesta.StatusCode, ANombreRepo]));
      Result := LFlujo.Size;
    finally
      LFlujo.Free;
    end;
  finally
    LCliente.Free;
  end;
end;

end.
