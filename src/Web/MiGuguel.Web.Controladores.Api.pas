// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Api;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Endpoints JSON de solo lectura bajo /api (para curl y scripts). Solo consulta el índice y delega el JSON en
  /// MiGuguel.Web.Api. Los errores salen siempre como {"error": "..."}, nunca como HTML.
  /// </summary>
  TControladorApi = class sealed
  public
    class procedure Indice(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Trabajos(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Buscar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Usos(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Dependencias(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Simbolos(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Estado(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Archivo(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Una ruta /api/... que no existe, o un método que no es GET.</summary>
    class procedure NoEncontrado(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Compara dos tokens sin que el tiempo de respuesta revele cuántos caracteres coinciden.</summary>
    class function TokenIgual(const AEsperado, ARecibido: string): Boolean; static;
    /// <summary>True si la petición puede seguir: no hay ApiToken o la cabecera X-Api-Token lo trae. Si no, responde 401.</summary>
    class function Autorizada(ARequest: TWebRequest; AResponse: TWebResponse): Boolean; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Consulta,
  MiGuguel.Busqueda.Dependencias,
  MiGuguel.Busqueda.Lectura,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Esquema,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Semantica.Buscador,
  MiGuguel.Semantica.Interfaces,
  MiGuguel.Web.Api,
  MiGuguel.Web.Mcp,
  MiGuguel.Web.Parametros;

const
  MaxPagina = 1000000;

/// <summary>Responde con el código y el cuerpo JSON dados.</summary>
procedure Responder(AResponse: TWebResponse; AEstado: Integer; const ACuerpo: string);
begin
  AResponse.StatusCode := AEstado;
  AResponse.ContentType := 'application/json; charset=utf-8';
  AResponse.Content := ACuerpo;
end;

procedure RespuestaError(AResponse: TWebResponse; AEstado: Integer; const AMensaje: string);
begin
  Responder(AResponse, AEstado, TApiJson.Error(AMensaje));
end;

/// <summary>
/// Solo atiende a clientes que se dirigen a esta máquina (misma regla que el servidor MCP): frena DNS rebinding y
/// páginas web que intenten leer el índice desde el navegador. Sin cabeceras CORS.
/// </summary>
function OrigenPermitido(ARequest: TWebRequest; AResponse: TWebResponse): Boolean;
begin
  Result := TServidorMcp.HostLocal(ARequest.GetFieldByName('Host')) and
    TServidorMcp.HostLocal(ARequest.GetFieldByName('Origin'));
  if not Result then
    RespuestaError(AResponse, 403, 'Origen no permitido: la API solo atiende peticiones locales.');
end;

/// <summary>Lee «pagina»: vacío vale 1; si no, un entero entre 1 y MaxPagina. Si no, responde 400.</summary>
function LeerPagina(ARequest: TWebRequest; AResponse: TWebResponse; out APagina: Integer): Boolean;
var
  LTexto: string;
begin
  LTexto := Trim(ParametroConsulta(ARequest, 'pagina'));
  APagina := 1;
  Result := True;
  if LTexto = '' then
    Exit;
  if not TryStrToInt(LTexto, APagina) or (APagina < 1) or (APagina > MaxPagina) then
  begin
    RespuestaError(AResponse, 400, 'El parámetro «pagina» debe ser un entero entre 1 y ' + IntToStr(MaxPagina) + '.');
    Result := False;
  end;
end;

/// <summary>Lee un parámetro de texto obligatorio. Si falta, responde 400 y devuelve False.</summary>
function LeerObligatorio(ARequest: TWebRequest; AResponse: TWebResponse; const ANombre: string;
  out AValor: string): Boolean;
begin
  AValor := Trim(ParametroConsulta(ARequest, ANombre));
  Result := AValor <> '';
  if not Result then
    RespuestaError(AResponse, 400, 'Falta el parámetro «' + ANombre + '».');
end;

/// <summary>
/// Ámbito de una consulta: «raiz» (nombre del trabajo) y «carpeta». Los dos son opcionales.
/// </summary>
function ConsultaDeAmbito(ARequest: TWebRequest; const ATexto: string): TConsulta;
begin
  Result := TParserConsulta.Analizar(ATexto);
  Result.AplicarAmbito(Trim(ParametroConsulta(ARequest, 'raiz')), Trim(ParametroConsulta(ARequest, 'carpeta')));
end;

function SemanticaDisponible: Boolean;
begin
  Result := Assigned(TAplicacion.Configuracion) and TAplicacion.Configuracion.SemanticaActiva;
end;

/// <summary>Símbolos de un archivo, leídos por id.</summary>
function SimbolosDeArchivo(AId: Integer): TArray<TSimboloApi>;
var
  LSimbolos: TArray<TSimboloArchivo>;
  I: Integer;
begin
  LSimbolos := TLectura.SimbolosDeArchivo(AId);
  SetLength(Result, Length(LSimbolos));
  for I := 0 to Integer(Length(LSimbolos)) - 1 do
  begin
    Result[I].Nombre := LSimbolos[I].Nombre;
    Result[I].Tipo := LSimbolos[I].Tipo;
    Result[I].Padre := LSimbolos[I].Padre;
    Result[I].Firma := LSimbolos[I].Firma;
    Result[I].LineaInicio := LSimbolos[I].LineaInicio;
    Result[I].LineaFin := LSimbolos[I].LineaFin;
  end;
end;
class function TControladorApi.TokenIgual(const AEsperado, ARecibido: string): Boolean;
var
  I, LDiferencia: Integer;
begin
  LDiferencia := Length(AEsperado) xor Length(ARecibido);
  for I := 1 to Length(AEsperado) do
    if I <= Length(ARecibido) then
      LDiferencia := LDiferencia or (Ord(AEsperado[I]) xor Ord(ARecibido[I]))
    else
      LDiferencia := LDiferencia or 1;
  Result := LDiferencia = 0;
end;

class function TControladorApi.Autorizada(ARequest: TWebRequest; AResponse: TWebResponse): Boolean;
begin
  Result := True;
  if (TAplicacion.Configuracion = nil) or (TAplicacion.Configuracion.ApiToken = '') then
    Exit;
  if TokenIgual(TAplicacion.Configuracion.ApiToken, Trim(ARequest.GetFieldByName('X-Api-Token'))) then
    Exit;
  Result := False;
  AResponse.StatusCode := 401;
  AResponse.ContentType := 'application/json; charset=utf-8';
  AResponse.Content := '{"error":"Falta o no es válido el token de la API (cabecera X-Api-Token)."}';
end;

class procedure TControladorApi.Indice(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  if not OrigenPermitido(ARequest, AResponse) then
    Exit;
  Responder(AResponse, 200, TApiJson.Indice);
end;

class procedure TControladorApi.Trabajos(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  if not OrigenPermitido(ARequest, AResponse) then
    Exit;
  try
    Responder(AResponse, 200, TApiJson.Trabajos(TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion)));
  except
    on E: Exception do
      RespuestaError(AResponse, 500, 'Error interno: ' + E.Message);
  end;
end;

class procedure TControladorApi.Buscar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LQuery, LModo: string;
  LPagina, LTotal: Integer;
  LConsulta: TConsulta;
  LArchivos: TArray<TArchivoEncontrado>;
  LCarpetas: TArray<TCarpetaEncontrada>;
  LFragmentos: TArray<TResultadoSemantico>;
  LAmbito: TAmbitoBusqueda;
  LBuscador: IBuscadorSemantico;
begin
  if not OrigenPermitido(ARequest, AResponse) then
    Exit;
  if not LeerObligatorio(ARequest, AResponse, 'q', LQuery) then
    Exit;
  LModo := LowerCase(Trim(ParametroConsulta(ARequest, 'modo')));
  if LModo = '' then
    LModo := 'contenido';
  if not MatchText(LModo, ['contenido', 'archivos', 'carpetas', 'semantica']) then
  begin
    RespuestaError(AResponse, 400, 'Modo desconocido «' + LModo + '». Usa contenido, archivos, carpetas o semantica.');
    Exit;
  end;
  if not LeerPagina(ARequest, AResponse, LPagina) then
    Exit;

  try
    if LModo = 'semantica' then
    begin
      if not SemanticaDisponible then
      begin
        RespuestaError(AResponse, 404, 'La búsqueda semántica está desactivada (SemanticaActiva=0). ' +
          'Actívala en MiGuguel.ini para usar modo=semantica.');
        Exit;
      end;
      LAmbito.Raiz := Trim(ParametroConsulta(ARequest, 'raiz'));
      LAmbito.Dentro := Trim(ParametroConsulta(ARequest, 'carpeta'));
      LBuscador := TBuscadorSemantico.Create(TAplicacion.Proveedor);
      LFragmentos := LBuscador.Buscar(LQuery, LAmbito, (LPagina - 1) * TamanoPagina, TamanoPagina, LTotal);
      Responder(AResponse, 200, TApiJson.BusquedaSemantica(LQuery, LPagina, LTotal, LFragmentos));
      Exit;
    end;

    LConsulta := ConsultaDeAmbito(ARequest, LQuery);
    if LModo = 'contenido' then
    begin
      LArchivos := TBuscador.Contenido(LConsulta, LPagina, LTotal);
      Responder(AResponse, 200, TApiJson.BusquedaContenido(LQuery, LPagina, LTotal, LArchivos));
    end
    else if LModo = 'archivos' then
    begin
      LArchivos := TBuscador.Archivos(LConsulta, LPagina, LTotal);
      Responder(AResponse, 200, TApiJson.BusquedaArchivos(LQuery, LPagina, LTotal, LArchivos));
    end
    else
    begin
      LCarpetas := TBuscador.Carpetas(LConsulta, LPagina, LTotal);
      Responder(AResponse, 200, TApiJson.BusquedaCarpetas(LQuery, LPagina, LTotal, LCarpetas));
    end;
  except
    on E: Exception do
      RespuestaError(AResponse, 500, 'Error interno: ' + E.Message);
  end;
end;

class procedure TControladorApi.Usos(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LNombre: string;
  LPagina, LTotal: Integer;
  LArchivos: TArray<TArchivoEncontrado>;
begin
  if not OrigenPermitido(ARequest, AResponse) then
    Exit;
  if not LeerObligatorio(ARequest, AResponse, 'nombre', LNombre) then
    Exit;
  if not LeerPagina(ARequest, AResponse, LPagina) then
    Exit;
  try
    LArchivos := TBuscador.Usos(LNombre, ConsultaDeAmbito(ARequest, ''), LPagina, LTotal);
    Responder(AResponse, 200, TApiJson.Usos(LNombre, LPagina, LTotal, LArchivos));
  except
    on E: Exception do
      RespuestaError(AResponse, 500, 'Error interno: ' + E.Message);
  end;
end;

class procedure TControladorApi.Dependencias(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LUnidad, LRaiz: string;
  LDefiniciones, LUsa, LUsadaPor: TArray<TRelacionUnidad>;
  LCirculares: TArray<string>;
begin
  if not OrigenPermitido(ARequest, AResponse) then
    Exit;
  if not LeerObligatorio(ARequest, AResponse, 'unidad', LUnidad) then
    Exit;
  LRaiz := Trim(ParametroConsulta(ARequest, 'raiz'));
  try
    LDefiniciones := TDependencias.Definiciones(LUnidad, LRaiz);
    LUsa := TDependencias.Usa(LUnidad, LRaiz);
    LUsadaPor := TDependencias.UsadaPor(LUnidad, LRaiz);
    if (Length(LDefiniciones) = 0) and (Length(LUsa) = 0) and (Length(LUsadaPor) = 0) then
    begin
      RespuestaError(AResponse, 404, 'No hay ninguna unidad «' + LUnidad + '» indexada. Si el trabajo se indexó con una ' +
        'versión anterior, reindexa para completar las dependencias.');
      Exit;
    end;
    LCirculares := TDependencias.Mutuas(LUsa, LUsadaPor);
    Responder(AResponse, 200, TApiJson.Dependencias(LUnidad, LUsa, LUsadaPor, LCirculares));
  except
    on E: Exception do
      RespuestaError(AResponse, 500, 'Error interno: ' + E.Message);
  end;
end;

class procedure TControladorApi.Simbolos(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LNombre, LTipo: string;
  LPagina, LTotal: Integer;
  LConsulta: TConsulta;
  LSimbolos: TArray<TSimboloEncontrado>;
begin
  if not OrigenPermitido(ARequest, AResponse) then
    Exit;
  if not LeerObligatorio(ARequest, AResponse, 'nombre', LNombre) then
    Exit;
  LTipo := LowerCase(Trim(ParametroConsulta(ARequest, 'tipo')));
  if not LeerPagina(ARequest, AResponse, LPagina) then
    Exit;
  try
    LConsulta := ConsultaDeAmbito(ARequest, '');
    LConsulta.Sym := LNombre;
    LConsulta.Tipo := LTipo;
    LSimbolos := TBuscador.Simbolos(LConsulta, LPagina, TamanoPagina, LTotal);
    Responder(AResponse, 200, TApiJson.Simbolos(LNombre, LTipo, LPagina, LTotal, LSimbolos));
  except
    on E: Exception do
      RespuestaError(AResponse, 500, 'Error interno: ' + E.Message);
  end;
end;

class procedure TControladorApi.Estado(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajos: TArray<TTrabajo>;
  LTrabajo: TTrabajo;
  LArchivos: Integer;
begin
  if not OrigenPermitido(ARequest, AResponse) then
    Exit;
  try
    LTrabajos := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
    LArchivos := 0;
    for LTrabajo in LTrabajos do
      Inc(LArchivos, LTrabajo.ArchivosTotales);
    Responder(AResponse, 200, TApiJson.Estado(TAplicacion.VersionAplicacion, VersionEsquemaActual, SemanticaDisponible,
      Integer(Length(LTrabajos)), LArchivos));
  except
    on E: Exception do
      RespuestaError(AResponse, 500, 'Error interno: ' + E.Message);
  end;
end;

class procedure TControladorApi.Archivo(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTexto: string;
  LId: Integer;
  LIds: TArray<Integer>;
  LArchivos: TArray<TArchivoEncontrado>;
begin
  if not OrigenPermitido(ARequest, AResponse) then
    Exit;
  if not LeerObligatorio(ARequest, AResponse, 'id', LTexto) then
    Exit;
  if not TryStrToInt(LTexto, LId) or (LId < 1) then
  begin
    RespuestaError(AResponse, 400, 'El parámetro «id» debe ser un entero positivo.');
    Exit;
  end;
  try
    SetLength(LIds, 1);
    LIds[0] := LId;
    // Sin texto libre no se cargan líneas: solo los metadatos del archivo, con su ruta de la base de datos.
    LArchivos := TBuscador.ArchivosConLineas(LIds, TParserConsulta.Analizar(''));
    if Length(LArchivos) = 0 then
    begin
      RespuestaError(AResponse, 404, 'No hay ningún archivo con id ' + IntToStr(LId) + ' en el índice.');
      Exit;
    end;
    Responder(AResponse, 200, TApiJson.Archivo(LArchivos[0], SimbolosDeArchivo(LId)));
  except
    on E: Exception do
      RespuestaError(AResponse, 500, 'Error interno: ' + E.Message);
  end;
end;

class procedure TControladorApi.NoEncontrado(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  if not OrigenPermitido(ARequest, AResponse) then
    Exit;
  if not SameText(ARequest.Method, 'GET') then
  begin
    AResponse.SetCustomHeader('Allow', 'GET');
    RespuestaError(AResponse, 405, 'La API solo admite GET.');
    Exit;
  end;
  RespuestaError(AResponse, 404, 'No existe el endpoint «' + ARequest.PathInfo + '». Consulta /api para ver la lista.');
end;

end.
