// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.A2A;

// Servidor A2A de solo lectura (protocolo Agent2Agent) sobre las mismas funciones que atiende el MCP. Sin WebBroker:
// esta unidad recibe el cuerpo JSON y devuelve la respuesta JSON, así se puede probar sin servidor HTTP. El enrutador
// la llama desde MiGuguel.Web.Controladores.A2A.
//
// Habilidades (lista cerrada): buscar_codigo, leer_rutina, impacto_cambios y carnet_proyecto. Cada una llama a la
// herramienta MCP correspondiente, así que hereda sus comprobaciones. Ninguna escribe.
// Tareas síncronas: cada mensaje se resuelve en la misma petición. Se guardan las últimas tareas para tasks/get.

interface

type
  TServidorA2A = class sealed
  public const
    MaxCuerpo = 65536;
  public
    /// <summary>Tarjeta del agente (/.well-known/agent-card.json). ABase: http://host:puerto de la petición.</summary>
    class function TarjetaAgente(const ABase: string): string; static;
    /// <summary>Procesa un mensaje JSON-RPC. AEstado: 200 o 400 si el cuerpo no es JSON-RPC.</summary>
    class function Procesar(const ACuerpo, ABase: string; out AEstado: Integer): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.JSON,
  System.SyncObjs,
  System.SysUtils,
  MiGuguel.Datos.AuditoriaMcp,
  MiGuguel.Datos.UsoMcp,
  MiGuguel.Web.Mcp;

const
  ErrorParse = -32700;
  ErrorMetodo = -32601;
  ErrorParametros = -32602;
  ErrorNoEncontrada = -32001;
  ErrorNoCancelable = -32002;
  MaxTareas = 100;

type
  TSkill = record
    Id, Herramienta, Nombre: string;
  end;

const
  Habilidades: array[0..3] of TSkill = (
    (Id: 'buscar_codigo'; Herramienta: 'search_code'; Nombre: 'Buscar código'),
    (Id: 'leer_rutina'; Herramienta: 'leer_rutina'; Nombre: 'Leer rutina'),
    (Id: 'impacto_cambios'; Herramienta: 'impacto_cambios'; Nombre: 'Impacto de cambios'),
    (Id: 'carnet_proyecto'; Herramienta: 'carnet_proyecto'; Nombre: 'Carnet del proyecto'));

var
  GTareas: TDictionary<string, string>;
  GOrden: TList<string>;
  GCerrojo: TCriticalSection;

/// <summary>
/// Descripción de una habilidad: la de la herramienta MCP que la sirve, con sus argumentos leídos de su esquema. Así no hay
/// dos textos que puedan desincronizarse. Vacía si la herramienta ya no existe.
/// </summary>
function DescripcionHabilidad(const AHerramienta: string): string;
var
  LLista: TJSONObject;
  LTools: TJSONArray;
  LHerramienta, LEsquema, LPropiedades: TJSONObject;
  LRequeridos: TJSONArray;
  LArgumentos: TStringBuilder;
  LPar: TJSONPair;
  LValor: TJSONValue;
  LEsRequerido: Boolean;
  I, J: Integer;
begin
  Result := '';
  LLista := ListaHerramientas;
  try
    LTools := LLista.GetValue('tools') as TJSONArray;
    for I := 0 to LTools.Count - 1 do
    begin
      LHerramienta := LTools.Items[I] as TJSONObject;
      if LHerramienta.GetValue<string>('name') <> AHerramienta then
        Continue;
      Result := LHerramienta.GetValue<string>('description');
      LEsquema := LHerramienta.GetValue('inputSchema') as TJSONObject;
      LPropiedades := LEsquema.GetValue('properties') as TJSONObject;
      LRequeridos := LEsquema.GetValue('required') as TJSONArray;
      LArgumentos := TStringBuilder.Create;
      try
        for J := 0 to LPropiedades.Count - 1 do
        begin
          LPar := LPropiedades.Pairs[J];
          LEsRequerido := False;
          for LValor in LRequeridos do
            if LValor.Value = LPar.JsonString.Value then
              LEsRequerido := True;
          if LArgumentos.Length > 0 then
            LArgumentos.Append(', ');
          LArgumentos.Append(LPar.JsonString.Value);
          if LEsRequerido then
            LArgumentos.Append(' (obligatorio)');
        end;
        if LArgumentos.Length > 0 then
          Result := Result + ' Argumentos: ' + LArgumentos.ToString + '.';
      finally
        LArgumentos.Free;
      end;
      Break;
    end;
  finally
    LLista.Free;
  end;
end;
/// <summary>Habilidad de la lista cerrada, o nil si no existe.</summary>
function BuscarHabilidad(const AId: string; out AHabilidad: TSkill): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(Habilidades) do
    if Habilidades[I].Id = AId then
    begin
      AHabilidad := Habilidades[I];
      Exit(True);
    end;
  Result := False;
end;

function RespuestaError(AId: TJSONValue; ACodigo: Integer; const AMensaje: string): string;
var
  LRespuesta, LError: TJSONObject;
begin
  LRespuesta := TJSONObject.Create;
  try
    LRespuesta.AddPair('jsonrpc', '2.0');
    if AId <> nil then
      LRespuesta.AddPair('id', AId.Clone as TJSONValue)
    else
      LRespuesta.AddPair('id', TJSONNull.Create);
    LError := TJSONObject.Create;
    LError.AddPair('code', TJSONNumber.Create(ACodigo));
    LError.AddPair('message', AMensaje);
    LRespuesta.AddPair('error', LError);
    Result := LRespuesta.ToJSON;
  finally
    LRespuesta.Free;
  end;
end;

function RespuestaOk(AId: TJSONValue; AResultado: TJSONObject): string;
var
  LRespuesta: TJSONObject;
begin
  LRespuesta := TJSONObject.Create;
  try
    LRespuesta.AddPair('jsonrpc', '2.0');
    if AId <> nil then
      LRespuesta.AddPair('id', AId.Clone as TJSONValue)
    else
      LRespuesta.AddPair('id', TJSONNull.Create);
    LRespuesta.AddPair('result', AResultado);
    Result := LRespuesta.ToJSON;
  finally
    LRespuesta.Free;
  end;
end;

/// <summary>Guarda la tarea (JSON) para tasks/get. Con MaxTareas, se descarta la más antigua.</summary>
procedure GuardarTarea(const AId, AJson: string);
begin
  GCerrojo.Enter;
  try
    if not GTareas.ContainsKey(AId) then
    begin
      GOrden.Add(AId);
      if GOrden.Count > MaxTareas then
      begin
        GTareas.Remove(GOrden[0]);
        GOrden.Delete(0);
      end;
    end;
    GTareas.AddOrSetValue(AId, AJson);
  finally
    GCerrojo.Leave;
  end;
end;

function TextoDelResultado(AResultado: TJSONObject): string;
var
  LContenido: TJSONArray;
  LBloque: TJSONObject;
begin
  Result := '';
  if AResultado.GetValue('content') is TJSONArray then
  begin
    LContenido := TJSONArray(AResultado.GetValue('content'));
    if (LContenido.Count > 0) and (LContenido.Items[0] is TJSONObject) then
    begin
      LBloque := TJSONObject(LContenido.Items[0]);
      if LBloque.GetValue('text') <> nil then
        Result := LBloque.GetValue('text').Value;
    end;
  end;
end;

function EsError(AResultado: TJSONObject): Boolean;
begin
  Result := (AResultado.GetValue('isError') <> nil) and (AResultado.GetValue('isError').Value = 'true');
end;

/// <summary>Ejecuta un SendMessage: la habilidad de metadata.skill con metadata.arguments.</summary>
function EnviarMensaje(AId: TJSONValue; AParametros: TJSONObject): string;
var
  LMensaje, LMetadatos: TJSONObject;
  LHabilidad: TSkill;
  LArgumentos, LResultado: TJSONObject;
  LSkill, LContextId, LTaskId, LTexto, LEstado: string;
  LConocida, LFallo: Boolean;
  LTarea, LAviso: TJSONObject;
  LArtefactos: TJSONArray;
  LArtefacto, LParte: TJSONObject;
  LPartes: TJSONArray;
  LJson: TJSONValue;
begin
  if AParametros = nil then
    Exit(RespuestaError(AId, ErrorParametros, 'Falta params.'));
  if not (AParametros.GetValue('message') is TJSONObject) then
    Exit(RespuestaError(AId, ErrorParametros, 'Falta params.message.'));
  LMensaje := TJSONObject(AParametros.GetValue('message'));
  if not (LMensaje.GetValue('metadata') is TJSONObject) then
    Exit(RespuestaError(AId, ErrorParametros, 'Falta message.metadata con la habilidad («skill»).'));
  LMetadatos := TJSONObject(LMensaje.GetValue('metadata'));
  if LMetadatos.GetValue('skill') = nil then
    Exit(RespuestaError(AId, ErrorParametros, 'Falta metadata.skill.'));
  LSkill := LMetadatos.GetValue('skill').Value;
  if not BuscarHabilidad(LSkill, LHabilidad) then
    Exit(RespuestaError(AId, ErrorParametros, 'Habilidad no disponible: «' + LSkill +
      '». Las de este agente están en la tarjeta (/.well-known/agent-card.json).'));

  if LMetadatos.GetValue('arguments') is TJSONObject then
    LArgumentos := TJSONObject(LMetadatos.GetValue('arguments').Clone)
  else
    LArgumentos := TJSONObject.Create;
  try
    LResultado := LlamarHerramientaAuditada(LHabilidad.Herramienta, LArgumentos, ClienteA2A, ouA2A, LConocida);
  finally
    LArgumentos.Free;
  end;
  try
    LTexto := TextoDelResultado(LResultado);
    LFallo := EsError(LResultado);
  finally
    LResultado.Free;
  end;

  if LFallo then
    LEstado := 'failed'
  else
    LEstado := 'completed';

  if (LMensaje.GetValue('contextId') <> nil) then
    LContextId := LMensaje.GetValue('contextId').Value
  else
    LContextId := TGUID.NewGuid.ToString;
  LTaskId := TGUID.NewGuid.ToString;

  LPartes := TJSONArray.Create;
  LParte := TJSONObject.Create;
  LParte.AddPair('kind', 'text');
  LParte.AddPair('text', LTexto);
  LPartes.AddElement(LParte);

  LArtefacto := TJSONObject.Create;
  LArtefacto.AddPair('artifactId', TGUID.NewGuid.ToString);
  LArtefacto.AddPair('name', LHabilidad.Id);
  LArtefacto.AddPair('parts', LPartes);
  LArtefactos := TJSONArray.Create;
  LArtefactos.AddElement(LArtefacto);

  LAviso := TJSONObject.Create;
  LAviso.AddPair('state', LEstado);
  LTarea := TJSONObject.Create;
  LTarea.AddPair('id', LTaskId);
  LTarea.AddPair('contextId', LContextId);
  LTarea.AddPair('status', LAviso);
  LTarea.AddPair('artifacts', LArtefactos);

  // Se guarda una copia para tasks/get; la respuesta se construye con la original.
  GuardarTarea(LTaskId, LTarea.ToJSON);
  // RespuestaOk toma la propiedad del resultado (LJson); solo se libera la copia original.
  LJson := TJSONObject.ParseJSONValue(LTarea.ToJSON);
  LTarea.Free;
  Result := RespuestaOk(AId, TJSONObject(LJson));
end;

class function TServidorA2A.TarjetaAgente(const ABase: string): string;
var
  LTarjeta, LSkill, LAptitud: TJSONObject;
  LSkills: TJSONArray;
  LEtiquetas: TJSONArray;
  I: Integer;
begin
  LTarjeta := TJSONObject.Create;
  try
    LTarjeta.AddPair('name', 'MiGuguel');
    LTarjeta.AddPair('description', 'Índice local de código Object Pascal: búsqueda, usos, impacto de cambios y carnet. Solo lectura.');
    LTarjeta.AddPair('url', ABase + '/a2a');
    LTarjeta.AddPair('preferredTransport', 'JSONRPC');
    LTarjeta.AddPair('version', '1.0.0');
    LAptitud := TJSONObject.Create;
    LAptitud.AddPair('streaming', TJSONBool.Create(False));
    LAptitud.AddPair('pushNotifications', TJSONBool.Create(False));
    LTarjeta.AddPair('capabilities', LAptitud);
    LTarjeta.AddPair('defaultInputModes', TJSONArray.Create.Add('text/plain'));
    LTarjeta.AddPair('defaultOutputModes', TJSONArray.Create.Add('text/plain'));
    LSkills := TJSONArray.Create;
    for I := 0 to High(Habilidades) do
    begin
      LSkill := TJSONObject.Create;
      LSkill.AddPair('id', Habilidades[I].Id);
      LSkill.AddPair('name', Habilidades[I].Nombre);
      LSkill.AddPair('description', DescripcionHabilidad(Habilidades[I].Herramienta));
      LEtiquetas := TJSONArray.Create;
      LEtiquetas.Add('codigo');
      LEtiquetas.Add('solo-lectura');
      LSkill.AddPair('tags', LEtiquetas);
      LSkills.AddElement(LSkill);
    end;
    LTarjeta.AddPair('skills', LSkills);
    Result := LTarjeta.ToJSON;
  finally
    LTarjeta.Free;
  end;
end;

class function TServidorA2A.Procesar(const ACuerpo, ABase: string; out AEstado: Integer): string;
var
  LJson: TJSONValue;
  LPeticion: TJSONObject;
  LId: TJSONValue;
  LMetodo: string;
  LTarea: string;
begin
  AEstado := 200;
  if Length(ACuerpo) > MaxCuerpo then
  begin
    AEstado := 400;
    Exit(RespuestaError(nil, ErrorParse, 'Mensaje demasiado grande.'));
  end;
  LJson := TJSONObject.ParseJSONValue(ACuerpo);
  try
    if not (LJson is TJSONObject) then
    begin
      AEstado := 400;
      Exit(RespuestaError(nil, ErrorParse, 'El cuerpo no es un objeto JSON-RPC.'));
    end;
    LPeticion := TJSONObject(LJson);
    LId := LPeticion.GetValue('id');
    if LPeticion.GetValue('method') = nil then
      Exit(RespuestaError(LId, ErrorMetodo, 'Falta el método.'));
    LMetodo := LPeticion.GetValue('method').Value;

    if (LMetodo = 'message/send') or (LMetodo = 'SendMessage') then
      Exit(EnviarMensaje(LId, LPeticion.GetValue('params') as TJSONObject));

    if (LMetodo = 'tasks/get') or (LMetodo = 'GetTask') then
    begin
      LTarea := '';
      if (LPeticion.GetValue('params') is TJSONObject) and (TJSONObject(LPeticion.GetValue('params')).GetValue('id') <> nil) then
      begin
        GCerrojo.Enter;
        try
          if not GTareas.TryGetValue(TJSONObject(LPeticion.GetValue('params')).GetValue('id').Value, LTarea) then
            LTarea := '';
        finally
          GCerrojo.Leave;
        end;
      end;
      if LTarea = '' then
        Exit(RespuestaError(LId, ErrorNoEncontrada, 'Tarea no encontrada (solo se guardan las últimas ' +
          IntToStr(MaxTareas) + ').'));
      Exit(RespuestaOk(LId, TJSONObject(TJSONObject.ParseJSONValue(LTarea))));
    end;

    if (LMetodo = 'tasks/cancel') or (LMetodo = 'CancelTask') then
      // Las tareas son síncronas: cuando llega la respuesta, ya han terminado.
      Exit(RespuestaError(LId, ErrorNoCancelable, 'Las tareas terminan en la misma petición: nada que cancelar.'));

    Result := RespuestaError(LId, ErrorMetodo, 'Método no soportado: ' + LMetodo +
      '. Usa message/send, tasks/get o tasks/cancel.');
  finally
    LJson.Free;
  end;
end;

initialization
  GTareas := TDictionary<string, string>.Create;
  GOrden := TList<string>.Create;
  GCerrojo := TCriticalSection.Create;

finalization
  GCerrojo.Free;
  GOrden.Free;
  GTareas.Free;

end.