// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.ProyectosWeb;

// Las peticiones a GitHub de «Buscar proyectos Pascal»: buscar, la ficha de un proyecto y bajar su zip. Sin cuenta ni
// token, y solo cuando la persona pulsa un botón. A GitHub le llega lo que se busca y el nombre del proyecto, nada más.

interface

uses
  System.SysUtils,
  MiGuguel.Nucleo.ProyectosWeb;

type
  TBuscadorProyectos = class sealed
  public const
    MaximoBajado = Int64(500) * 1024 * 1024;
  public
    class function Buscar(const ATexto: string; AOrden: TOrdenProyectos; APagina: Integer;
      out ATotal: Integer): TArray<TProyectoWeb>; static;
    class function Ficha(const ANombre: string): TProyectoWeb; static;
    /// <summary>
    /// Baja el zip a ARuta. AAvance recibe los bytes que lleva y devuelve False para dejarlo; entonces Bajar devuelve False.
    /// EProyectosWeb si no se puede.
    /// </summary>
    class function Bajar(const ANombre, ARuta: string; const AAvance: TFunc<Int64, Boolean>): Boolean; static;
  end;

implementation

uses
  System.Classes,
  System.DateUtils,
  System.Net.HttpClient,
  System.Net.URLClient,
  System.NetConsts,
  MiGuguel.Nucleo.Idioma;

const
  EsperaMs = 30000;

type
  TVigiaBajada = class
  public
    Avance: TFunc<Int64, Boolean>;
    Dejado, Grande: Boolean;
    procedure AlRecibir(const Sender: TObject; AContentLength: Int64; AReadCount: Int64; var AAbort: Boolean);
  end;

procedure TVigiaBajada.AlRecibir(const Sender: TObject; AContentLength: Int64; AReadCount: Int64; var AAbort: Boolean);
begin
  if AReadCount > TBuscadorProyectos.MaximoBajado then
    Grande := True;
  if Assigned(Avance) and not Avance(AReadCount) then
    Dejado := True;
  AAbort := Grande or Dejado;
end;

function NuevoCliente: THTTPClient;
begin
  Result := THTTPClient.Create;
  Result.HandleRedirects := False;
  Result.ConnectionTimeout := EsperaMs;
  Result.ResponseTimeout := EsperaMs;
  // GitHub rechaza una petición sin agente. Uno genérico: no hace falta decir quién pregunta.
  Result.UserAgent := 'Delphi-HTTPClient';
end;

/// <summary>Lanza EProyectosWeb con el motivo si la respuesta no es un 200.</summary>
procedure Exigir200(const ARespuesta: IHTTPResponse);
var
  LSegundos: Int64;
begin
  case ARespuesta.StatusCode of
    200: ;
    404: raise EProyectosWeb.Create(Tr('Ese proyecto no existe en GitHub, o es privado.'));
    301, 302, 307, 308: raise EProyectosWeb.Create(Tr('El proyecto ha cambiado de nombre en GitHub: búscalo otra vez.'));
    403, 429:
      begin
        LSegundos := StrToInt64Def(ARespuesta.HeaderValue['X-RateLimit-Reset'], 0);
        if LSegundos > 0 then
          LSegundos := LSegundos - DateTimeToUnix(Now, False);
        if (LSegundos > 0) and (ARespuesta.HeaderValue['X-RateLimit-Remaining'] = '0') then
          raise EProyectosWeb.Create(TrF('GitHub no admite más peticiones sin cuenta por ahora. Prueba dentro de %d ' +
            'segundos.', [LSegundos]));
        raise EProyectosWeb.Create(Tr('GitHub no admite más peticiones sin cuenta por ahora. Prueba dentro de un minuto.'));
      end;
    422: raise EProyectosWeb.Create(Tr('GitHub no entiende esa búsqueda. Prueba con menos símbolos.'));
  else
    raise EProyectosWeb.Create(TrF('GitHub respondió %d.', [ARespuesta.StatusCode]));
  end;
end;

function Pedir(const AUrl: string): string;
var
  LCliente: THTTPClient;
  LRespuesta: IHTTPResponse;
begin
  LCliente := NuevoCliente;
  try
    LCliente.Accept := 'application/vnd.github+json';
    try
      LRespuesta := LCliente.Get(AUrl);
    except
      on E: Exception do
        raise EProyectosWeb.Create(TrF('No se pudo hablar con GitHub: %s', [E.Message]));
    end;
    Exigir200(LRespuesta);
    Result := LRespuesta.ContentAsString(TEncoding.UTF8);
  finally
    LCliente.Free;
  end;
end;

class function TBuscadorProyectos.Buscar(const ATexto: string; AOrden: TOrdenProyectos; APagina: Integer;
  out ATotal: Integer): TArray<TProyectoWeb>;
begin
  Result := TProyectosWeb.LeerLista(Pedir(TProyectosWeb.DireccionBusqueda(ATexto, AOrden, APagina)), ATotal);
end;

class function TBuscadorProyectos.Ficha(const ANombre: string): TProyectoWeb;
begin
  Result := TProyectosWeb.LeerProyecto(Pedir(TProyectosWeb.DireccionProyecto(ANombre)));
end;

class function TBuscadorProyectos.Bajar(const ANombre, ARuta: string; const AAvance: TFunc<Int64, Boolean>): Boolean;
var
  LCliente: THTTPClient;
  LRespuesta: IHTTPResponse;
  LFlujo: TFileStream;
  LVigia: TVigiaBajada;
begin
  LVigia := nil;
  LFlujo := nil;
  LCliente := NuevoCliente;
  try
    LVigia := TVigiaBajada.Create;
    LVigia.Avance := AAvance;
    LCliente.OnReceiveData := LVigia.AlRecibir;
    LFlujo := TFileStream.Create(ARuta, fmCreate);
    try
      LRespuesta := LCliente.Get(TProyectosWeb.DireccionZip(ANombre), LFlujo);
    except
      on E: Exception do
        if not (LVigia.Dejado or LVigia.Grande) then
          raise EProyectosWeb.Create(TrF('No se pudo hablar con GitHub: %s', [E.Message]));
    end;
    if LVigia.Dejado then
      Exit(False);
    if LVigia.Grande then
      raise EProyectosWeb.Create(TrF('El proyecto pesa más de %d MB: no se trae.', [MaximoBajado div (1024 * 1024)]));
    Exigir200(LRespuesta);
    Result := True;
  finally
    LFlujo.Free;
    LVigia.Free;
    LCliente.Free;
  end;
end;

end.
