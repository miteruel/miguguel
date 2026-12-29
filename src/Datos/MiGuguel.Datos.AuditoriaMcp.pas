// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.AuditoriaMcp;

// Auditoría de las llamadas al servidor MCP: un registro por cada tools/call, siempre activo, con la herramienta, su riesgo,
// cómo acabó (ok, error, rechazada, tiempo agotado o desconocida), cuánto tardó, quién llamó, el trabajo, un hash de los
// argumentos y un resumen corto y redactado de ellos. Sin los argumentos completos ni la respuesta: para eso está el registro
// de mensajes (McpRegistro), que es opcional. Ninguna herramienta MCP puede apagar ni borrar esta auditoría.

interface

uses
  System.JSON;

const
  /// <summary>Los clientes de las páginas de MiGuguel empiezan así («web (/herramienta)», «web (secciones)»).</summary>
  PrefijoClienteWeb = 'web (';
  /// <summary>Cliente de las habilidades pedidas por A2A.</summary>
  ClienteA2A = 'a2a';

type
  /// <summary>De quién es una llamada: un agente por MCP, una página de MiGuguel, A2A, o todas.</summary>
  TOrigenAuditoria = (oaAgentes, oaWeb, oaA2A, oaTodos);

  TEventoAuditoria = record
    Id: Integer;
    Fecha: string;
    Herramienta: string;
    /// <summary>Riesgo de la ficha (low, medium, high...); vacío si la herramienta no existe.</summary>
    Riesgo: string;
    /// <summary>Confirmación que pide la ficha: ninguna, parametro o humana.</summary>
    Confirmacion: string;
    /// <summary>ok, error, rechazada, tiempo_agotado o desconocida.</summary>
    Resultado: string;
    Motivo: string;
    Ms: Integer;
    Cliente: string;
    Trabajo: string;
    ArgsHash: string;
    Resumen: string;
  end;

  /// <summary>
  /// Llamadas de una herramienta hechas por un agente en una semana (la que empieza el lunes Semana). El agente es el
  /// nombre del cliente sin la IP y sin la versión, para que claude-code/2.1.325 y claude-code/2.1.326 cuenten juntos.
  /// </summary>
  TUsoAgrupado = record
    Semana: string;
    Agente: string;
    Herramienta: string;
    Llamadas: Integer;
    /// <summary>Llamadas cuyo resultado no fue ok (error, rechazada, tiempo agotado, desconocida).</summary>
    Errores: Integer;
    Primera: string;
    Ultima: string;
  end;

  /// <summary>Uso resumido por semana y agente, o solo por agente (Semana vacía).</summary>
  TResumenUso = record
    Semana: string;
    Agente: string;
    Llamadas: Integer;
    /// <summary>Herramientas distintas que ha llamado.</summary>
    Herramientas: Integer;
    Errores: Integer;
    Primera: string;
    Ultima: string;
  end;

  /// <summary>Llamadas, errores y tiempos de una herramienta en todo lo que guarda la auditoría.</summary>
  TEstadisticaHerramienta = record
    Herramienta: string;
    Llamadas: Integer;
    /// <summary>Llamadas cuyo resultado no fue ok (incluye las de tiempo agotado).</summary>
    Errores: Integer;
    /// <summary>Llamadas cortadas por McpTiempoMaximoSeg.</summary>
    Agotadas: Integer;
    MsMedio: Integer;
    MsMaximo: Integer;
    Ultima: string;
  end;

  /// <summary>Llamadas de una herramienta en las últimas semanas, con todos los agentes juntos.</summary>
  TTendenciaHerramienta = record
    Herramienta: string;
    /// <summary>Una casilla por semana: la primera es la más antigua y la última, la semana en curso.</summary>
    Semanas: TArray<Integer>;
    /// <summary>Llamadas anteriores a esas semanas que aún guarda la auditoría.</summary>
    Antes: Integer;
    /// <summary>True si tuvo llamadas antes de las dos últimas semanas y ninguna en ellas.</summary>
    DejoDeUsarse: Boolean;
  end;

  TAuditoriaMcp = class sealed
  public const
    /// <summary>Agente de una llamada que llegó sin nombre de cliente.</summary>
    AgenteSinNombre = '(sin nombre)';
    /// <summary>Nombre del evento que deja cada llamada; sale en _meta de tools/list.</summary>
    Evento = 'mcp.tool_call';
    MaxResumen = 400;
    MaxMotivo = 200;
    MaxListado = 200;
    /// <summary>Cada cuántas llamadas se borra lo que pasa de los días de retención.</summary>
    PurgaCada = 200;
  public
    /// <summary>Resumen corto de los argumentos: nombre=valor, con los secretos quitados y cada valor recortado.</summary>
    class function ResumirArgumentos(AArgumentos: TJSONObject): string; static;
    /// <summary>SHA-256 de los argumentos tal como llegaron (con secretos: es un hash). Vacío si no hay argumentos.</summary>
    class function HashArgumentos(AArgumentos: TJSONObject): string; static;
    /// <summary>
    /// Anota una llamada. Nunca lanza una excepción: auditar no debe romper la herramienta. Cada PurgaCada llamadas borra lo
    /// anterior a ADiasRetencion días.
    /// </summary>
    class procedure Registrar(const AHerramienta, ARiesgo, AConfirmacion, AResultado, AMotivo, ACliente, ATrabajo, AArgsHash,
      AResumen: string; AMs, ADiasRetencion: Integer); static;
    /// <summary>
    /// Lo más reciente primero. Filtros vacíos: sin filtrar. ALimite de 1 a MaxListado. AOrigen: de quién son las llamadas
    /// (los agentes por MCP, las páginas web, A2A o todas).
    /// </summary>
    class function Listar(const AHerramienta, AResultado: string; ALimite: Integer;
      AOrigen: TOrigenAuditoria = oaTodos): TArray<TEventoAuditoria>; static;
    /// <summary>
    /// El origen de su nombre: «agentes», «web», «a2a» o «todos» (sin distinguir mayúsculas). Vacío da ADefecto. False si
    /// no es ninguno de ellos.
    /// </summary>
    class function OrigenDeTexto(const ATexto: string; ADefecto: TOrigenAuditoria; out AOrigen: TOrigenAuditoria): Boolean; static;
    /// <summary>El origen de un cliente de la auditoría: web si empieza por PrefijoClienteWeb, A2A si es ClienteA2A.</summary>
    class function OrigenDeCliente(const ACliente: string): TOrigenAuditoria; static;
    /// <summary>Las llamadas desde ADesde (fecha yyyy-mm-dd hh:nn:ss) en orden cronológico, de un cliente o de todos si
    /// ACliente está vacío. ALimite de 1 a MaxListado; si hay más, se quedan las últimas.</summary>
    class function Desde(const ACliente, ADesde: string; ALimite: Integer): TArray<TEventoAuditoria>; static;
    /// <summary>
    /// Nombre del agente de un cliente de la auditoría («IP · User-Agent»): sin la IP, sin la versión y sin lo que sigue
    /// al nombre. «127.0.0.1 · claude-code/2.1.325 (cli)» da «claude-code».
    /// </summary>
    class function AgenteDe(const ACliente: string): string; static;
    /// <summary>
    /// Las llamadas de los agentes por MCP agrupadas por semana (lunes), agente y herramienta: sin las de las páginas web
    /// ni A2A, que no dicen qué usan los agentes. Lo guardado cubre los McpAuditoriaDias últimos días; para saber desde
    /// cuándo hay datos está PrimeraLlamada.
    /// </summary>
    class function UsoAgrupado: TArray<TUsoAgrupado>; static;
    /// <summary>Fecha de la llamada más antigua que queda en la auditoría, o vacío si no hay ninguna.</summary>
    class function PrimeraLlamada: string; static;
    /// <summary>
    /// Resume las filas de UsoAgrupado por semana y agente (APorSemana) o solo por agente. Por semana, lo más reciente
    /// primero; por agente, el que más llama primero. En los dos, a igualdad, por nombre.
    /// </summary>
    class function Resumir(const AFilas: TArray<TUsoAgrupado>; APorSemana: Boolean): TArray<TResumenUso>; static;
    /// <summary>
    /// Llamadas de los agentes por MCP (sin las de la web ni A2A), errores, tiempo agotado y milisegundos (medio y máximo)
    /// de cada herramienta, por nombre.
    /// </summary>
    class function PorHerramienta: TArray<TEstadisticaHerramienta>; static;
    /// <summary>Lunes de la semana de AFecha (la semana empieza el lunes, como en UsoAgrupado).</summary>
    class function LunesDe(AFecha: TDateTime): TDateTime; static;
    /// <summary>
    /// Suma las filas de UsoAgrupado por herramienta en las ANumeroSemanas semanas que acaban en la de AHoy (todos los
    /// agentes juntos), con lo anterior en Antes. Ordenadas por nombre. No toca la base: es la parte que se prueba.
    /// </summary>
    class function Tendencias(const AFilas: TArray<TUsoAgrupado>; AHoy: TDateTime;
      ANumeroSemanas: Integer): TArray<TTendenciaHerramienta>; static;
    /// <summary>Espera (como mucho 5 s) a que se escriba lo encolado. Las lecturas, la purga y el cierre lo llaman antes.</summary>
    class procedure Vaciar; static;
    class function Total: Integer; static;
    /// <summary>Borra lo anterior a ADias días. Devuelve cuántos registros borró.</summary>
    class function Purgar(ADias: Integer): Integer; static;
  end;

implementation

uses
  System.Classes,
  System.DateUtils,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Hash,
  System.Math,
  System.StrUtils,
  System.SyncObjs,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Nucleo.Redaccion;

type
  TFilaAuditoria = record
    Fecha, Herramienta, Riesgo, Confirmacion, Resultado, Motivo, Cliente, Trabajo, ArgsHash, Resumen: string;
    Ms, Dias: Integer;
  end;

var
  GContador: Integer;
  GCola: TQueue<TFilaAuditoria>;
  GCerrojo: TCriticalSection;
  GEvento: TEvent;
  GPendientes: Integer;
  GHilo: TThread;
  GParar: Boolean;

function Recortar(const ATexto: string; AMax: Integer): string;
begin
  if Length(ATexto) > AMax then
    Result := Copy(ATexto, 1, AMax - 1) + '…'
  else
    Result := ATexto;
end;

function Una(const ATexto: string): string;
begin
  // Una sola línea: el resumen no debe romper una lista ni esconder saltos de línea dentro de un valor.
  Result := StringReplace(StringReplace(ATexto, #13, ' ', [rfReplaceAll]), #10, ' ', [rfReplaceAll]);
end;

class function TAuditoriaMcp.ResumirArgumentos(AArgumentos: TJSONObject): string;
var
  LPar: TJSONPair;
  LValor, LTexto: string;
  LPartes: TArray<string>;
begin
  Result := '';
  if AArgumentos = nil then
    Exit;
  LPartes := nil;
  for LPar in AArgumentos do
  begin
    if TRedaccion.EsClaveSecreta(LPar.JsonString.Value) then
      LValor := TRedaccion.Marca
    else
    begin
      if LPar.JsonValue is TJSONString then
        LTexto := LPar.JsonValue.Value
      else
        LTexto := LPar.JsonValue.ToJSON;
      LValor := Recortar(Una(TRedaccion.Texto(LTexto)), 80);
    end;
    LPartes := LPartes + [LPar.JsonString.Value + '=' + LValor];
  end;
  Result := Recortar(string.Join('; ', LPartes), MaxResumen);
end;

class function TAuditoriaMcp.HashArgumentos(AArgumentos: TJSONObject): string;
begin
  if AArgumentos = nil then
    Exit('');
  Result := THashSHA2.GetHashString(AArgumentos.ToJSON);
end;



function PurgarDirecto(ADias: Integer): Integer;
begin
  if ADias < 1 then
    Exit(0);
  TFabricaConexiones.Bloquear;
  try
    Result := TFabricaConexiones.Conexion.ExecSQL('DELETE FROM mcp_auditoria WHERE fecha < ?',
      [FormatDateTime('yyyy-mm-dd hh:nn:ss', Now - ADias)]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

/// <summary>
/// Borra lo anterior a ADias días usando la conexión que se le pasa (la del escritor, que no es la compartida).
/// </summary>
function PurgarConConexion(AConexion: TFDConnection; ADias: Integer): Integer;
begin
  if ADias < 1 then
    Exit(0);
  Result := AConexion.ExecSQL('DELETE FROM mcp_auditoria WHERE fecha < ?',
    [FormatDateTime('yyyy-mm-dd hh:nn:ss', Now - ADias)]);
end;

/// <summary>
/// Escribe lo encolado en tandas de hasta 50 filas, en una transacción por tanda, con una conexión propia que se cierra al
/// terminar (así no depende de la vida de la compartida, que las pruebas cierran y cambian de base), pero siempre con el
/// cerrojo compartido tomado. Sin el cerrojo era un segundo escritor a la vez que el indexador: en WAL, la transacción del
/// indexador que coincidía con una tanda fallaba al instante con «database is locked» (sin esperar el busy_timeout) y la
/// carpeta que estaba guardando se perdía del índice. Lo llama el hilo escritor. Las filas se descuentan al final, cuando
/// ya están escritas o perdidas.
/// </summary>
procedure EscribirPendientes;
var
  LTanda: TList<TFilaAuditoria>;
  LFila: TFilaAuditoria;
  LConexion: TFDConnection;
  LPurgar: Integer;
  LEscrita: Boolean;
begin
  repeat
    LTanda := TList<TFilaAuditoria>.Create;
    try
      GCerrojo.Enter;
      try
        while (GCola.Count > 0) and (LTanda.Count < 50) do
          LTanda.Add(GCola.Dequeue);
      finally
        GCerrojo.Leave;
      end;
      if LTanda.Count = 0 then
        Exit;
      // Se pide el cerrojo con plazo y se reintenta: el hilo no puede quedarse colgado esperándolo. Al cerrar el programa
      // (GParar) se deja de reintentar y la tanda se pierde; si no, el cierre esperaría a este hilo para siempre cuando
      // otro hilo no suelta el cerrojo.
      LEscrita := False;
      try
        while not LEscrita do
        begin
          if TFabricaConexiones.IntentarBloquear(1000) then
            LEscrita := True
          else if GParar then
            Break;
        end;
      except
        // La fábrica aún no está lista o ya se cerró: la tanda se pierde.
        LEscrita := False;
      end;
      if LEscrita then
      try
        LConexion := nil;
        try
          LConexion := TFabricaConexiones.CrearConexion(TFabricaConexiones.RutaBaseDatos);
          LConexion.StartTransaction;
          try
            for LFila in LTanda do
              LConexion.ExecSQL(
                'INSERT INTO mcp_auditoria (fecha, herramienta, riesgo, confirmacion, resultado, motivo, ms, cliente, trabajo, ' +
                'args_hash, resumen) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                [LFila.Fecha, LFila.Herramienta, LFila.Riesgo, LFila.Confirmacion, LFila.Resultado, LFila.Motivo, LFila.Ms,
                 LFila.Cliente, LFila.Trabajo, LFila.ArgsHash, LFila.Resumen]);
            LConexion.Commit;
          except
            LConexion.Rollback;
            raise;
          end;
          LPurgar := 0;
          for LFila in LTanda do
            if (LFila.Dias > 0) and (TInterlocked.Increment(GContador) mod TAuditoriaMcp.PurgaCada = 0) then
              LPurgar := LFila.Dias;
          if LPurgar > 0 then
            PurgarConConexion(LConexion, LPurgar);
        finally
          LConexion.Free;
          TFabricaConexiones.Desbloquear;
        end;
      except
        // Auditar nunca debe romper nada: una tanda que falle se pierde del registro, no de la aplicación.
      end;
      GCerrojo.Enter;
      try
        Dec(GPendientes, LTanda.Count);
      finally
        GCerrojo.Leave;
      end;
    finally
      LTanda.Free;
    end;
  until False;
end;

class procedure TAuditoriaMcp.Registrar(const AHerramienta, ARiesgo, AConfirmacion, AResultado, AMotivo, ACliente, ATrabajo,
  AArgsHash, AResumen: string; AMs, ADiasRetencion: Integer);
var
  LFila: TFilaAuditoria;
begin
  // Solo encola: un hilo escribe por lotes, para no competir por el cerrojo de escritura en cada llamada MCP.
  LFila.Fecha := FormatDateTime('yyyy-mm-dd hh:nn:ss', Now);
  LFila.Herramienta := Recortar(AHerramienta, 100);
  LFila.Riesgo := ARiesgo;
  LFila.Confirmacion := AConfirmacion;
  LFila.Resultado := AResultado;
  LFila.Motivo := Recortar(Una(AMotivo), MaxMotivo);
  LFila.Ms := AMs;
  LFila.Cliente := Recortar(Una(ACliente), 200);
  LFila.Trabajo := Recortar(ATrabajo, 100);
  LFila.ArgsHash := AArgsHash;
  LFila.Resumen := Recortar(Una(AResumen), MaxResumen);
  LFila.Dias := ADiasRetencion;
  try
    GCerrojo.Enter;
    try
      GCola.Enqueue(LFila);
      Inc(GPendientes);
      if GHilo = nil then
      begin
        GHilo := TThread.CreateAnonymousThread(
          procedure
          begin
            while not GParar do
            begin
              GEvento.WaitFor(200);
              EscribirPendientes;
            end;
            EscribirPendientes;
          end);
        GHilo.FreeOnTerminate := False;
        GHilo.Start;
      end;
    finally
      GCerrojo.Leave;
    end;
    GEvento.SetEvent;
  except
    // Auditar nunca debe impedir que la herramienta responda.
  end;
end;
/// <summary>
/// Condición SQL del origen. Solo constantes (nunca texto del cliente): los clientes de la web empiezan por «web (» y el de
/// A2A es «a2a»; lo demás es de un agente por MCP.
/// </summary>
function CondicionOrigen(AOrigen: TOrigenAuditoria): string;
begin
  case AOrigen of
    oaAgentes: Result := '(cliente NOT LIKE ''' + PrefijoClienteWeb + '%'' AND cliente <> ''' + ClienteA2A + ''')';
    oaWeb: Result := 'cliente LIKE ''' + PrefijoClienteWeb + '%''';
    oaA2A: Result := 'cliente = ''' + ClienteA2A + '''';
  else
    Result := '1 = 1';
  end;
end;

class function TAuditoriaMcp.OrigenDeTexto(const ATexto: string; ADefecto: TOrigenAuditoria;
  out AOrigen: TOrigenAuditoria): Boolean;
var
  LTexto: string;
begin
  LTexto := LowerCase(Trim(ATexto));
  Result := True;
  if LTexto = '' then
    AOrigen := ADefecto
  else if LTexto = 'agentes' then
    AOrigen := oaAgentes
  else if LTexto = 'web' then
    AOrigen := oaWeb
  else if LTexto = 'a2a' then
    AOrigen := oaA2A
  else if LTexto = 'todos' then
    AOrigen := oaTodos
  else
  begin
    AOrigen := ADefecto;
    Result := False;
  end;
end;

class function TAuditoriaMcp.OrigenDeCliente(const ACliente: string): TOrigenAuditoria;
begin
  if StartsText(PrefijoClienteWeb, ACliente) then
    Result := oaWeb
  else if SameText(ACliente, ClienteA2A) then
    Result := oaA2A
  else
    Result := oaAgentes;
end;

class function TAuditoriaMcp.Listar(const AHerramienta, AResultado: string; ALimite: Integer;
  AOrigen: TOrigenAuditoria): TArray<TEventoAuditoria>;
var
  LConsulta: TFDQuery;
  LLista: TList<TEventoAuditoria>;
  LEvento: TEventoAuditoria;
  LSql: string;
  LParametros: TList<Variant>;
begin
  Vaciar;
  if (ALimite < 1) or (ALimite > MaxListado) then
    ALimite := MaxListado;
  LLista := TList<TEventoAuditoria>.Create;
  LParametros := TList<Variant>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    LSql := 'SELECT id, fecha, herramienta, riesgo, confirmacion, resultado, motivo, ms, cliente, trabajo, args_hash, resumen ' +
      'FROM mcp_auditoria WHERE ' + CondicionOrigen(AOrigen);
    if AHerramienta <> '' then
    begin
      LSql := LSql + ' AND herramienta = ?';
      LParametros.Add(AHerramienta);
    end;
    if AResultado <> '' then
    begin
      LSql := LSql + ' AND resultado = ?';
      LParametros.Add(AResultado);
    end;
    LSql := LSql + ' ORDER BY id DESC LIMIT ' + IntToStr(ALimite);
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open(LSql, LParametros.ToArray);
      while not LConsulta.Eof do
      begin
        LEvento.Id := LConsulta.Fields[0].AsInteger;
        LEvento.Fecha := LConsulta.Fields[1].AsString;
        LEvento.Herramienta := LConsulta.Fields[2].AsString;
        LEvento.Riesgo := LConsulta.Fields[3].AsString;
        LEvento.Confirmacion := LConsulta.Fields[4].AsString;
        LEvento.Resultado := LConsulta.Fields[5].AsString;
        LEvento.Motivo := LConsulta.Fields[6].AsString;
        LEvento.Ms := LConsulta.Fields[7].AsInteger;
        LEvento.Cliente := LConsulta.Fields[8].AsString;
        LEvento.Trabajo := LConsulta.Fields[9].AsString;
        LEvento.ArgsHash := LConsulta.Fields[10].AsString;
        LEvento.Resumen := LConsulta.Fields[11].AsString;
        LLista.Add(LEvento);
        LConsulta.Next;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LParametros.Free;
    LLista.Free;
  end;
end;

class function TAuditoriaMcp.Desde(const ACliente, ADesde: string; ALimite: Integer): TArray<TEventoAuditoria>;
var
  LConsulta: TFDQuery;
  LLista: TList<TEventoAuditoria>;
  LEvento: TEventoAuditoria;
  LSql: string;
  LParametros: TList<Variant>;
begin
  Vaciar;
  if (ALimite < 1) or (ALimite > MaxListado) then
    ALimite := MaxListado;
  LLista := TList<TEventoAuditoria>.Create;
  LParametros := TList<Variant>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    // Se piden las más recientes y luego se invierten: el análisis necesita el orden en que ocurrieron.
    LSql := 'SELECT id, fecha, herramienta, riesgo, confirmacion, resultado, motivo, ms, cliente, trabajo, args_hash, resumen ' +
      'FROM mcp_auditoria WHERE fecha >= ?';
    LParametros.Add(ADesde);
    if ACliente <> '' then
    begin
      // La auditoría guarda «IP · User-Agent». El filtro acepta el nombre completo o solo el User-Agent.
      LSql := LSql + ' AND (cliente = ? OR (instr(cliente, '' · '') > 0 AND substr(cliente, instr(cliente, '' · '') + 3) = ?))';
      LParametros.Add(ACliente);
      LParametros.Add(ACliente);
    end;
    LSql := LSql + ' ORDER BY id DESC LIMIT ' + IntToStr(ALimite);
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open(LSql, LParametros.ToArray);
      while not LConsulta.Eof do
      begin
        LEvento.Id := LConsulta.Fields[0].AsInteger;
        LEvento.Fecha := LConsulta.Fields[1].AsString;
        LEvento.Herramienta := LConsulta.Fields[2].AsString;
        LEvento.Riesgo := LConsulta.Fields[3].AsString;
        LEvento.Confirmacion := LConsulta.Fields[4].AsString;
        LEvento.Resultado := LConsulta.Fields[5].AsString;
        LEvento.Motivo := LConsulta.Fields[6].AsString;
        LEvento.Ms := LConsulta.Fields[7].AsInteger;
        LEvento.Cliente := LConsulta.Fields[8].AsString;
        LEvento.Trabajo := LConsulta.Fields[9].AsString;
        LEvento.ArgsHash := LConsulta.Fields[10].AsString;
        LEvento.Resumen := LConsulta.Fields[11].AsString;
        LLista.Add(LEvento);
        LConsulta.Next;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    LLista.Reverse;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LParametros.Free;
    LLista.Free;
  end;
end;

class function TAuditoriaMcp.AgenteDe(const ACliente: string): string;
var
  LPosicion: Integer;
begin
  Result := ACliente;
  // La auditoría guarda «IP · User-Agent» (con el agente vacío acaba en «IP · »); sin separador, todo el texto es el nombre.
  LPosicion := Pos(' · ', Result);
  if LPosicion > 0 then
    Result := Copy(Result, LPosicion + 3, MaxInt)
  else if Result.EndsWith(' ·') then
    Result := '';
  Result := Trim(Result);
  LPosicion := Pos('/', Result);
  if LPosicion > 0 then
    Result := Copy(Result, 1, LPosicion - 1);
  LPosicion := Pos(' ', Result);
  if LPosicion > 0 then
    Result := Copy(Result, 1, LPosicion - 1);
  Result := Trim(Result);
  if Result = '' then
    Result := AgenteSinNombre;
end;

class function TAuditoriaMcp.UsoAgrupado: TArray<TUsoAgrupado>;
var
  LConsulta: TFDQuery;
  LLista: TList<TUsoAgrupado>;
  LIndices: TDictionary<string, Integer>;
  LFila: TUsoAgrupado;
  LClave: string;
  LIndice: Integer;
begin
  Vaciar;
  LLista := TList<TUsoAgrupado>.Create;
  LIndices := TDictionary<string, Integer>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    // La semana empieza el lunes: se retrocede seis días y se avanza hasta el lunes siguiente o igual.
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT date(fecha, ''-6 days'', ''weekday 1''), cliente, herramienta, COUNT(*), ' +
        'SUM(CASE WHEN resultado <> ''ok'' THEN 1 ELSE 0 END), MIN(fecha), MAX(fecha) FROM mcp_auditoria ' +
        'WHERE ' + CondicionOrigen(oaAgentes) + ' GROUP BY 1, 2, 3');
      while not LConsulta.Eof do
      begin
        LFila.Semana := LConsulta.Fields[0].AsString;
        LFila.Agente := AgenteDe(LConsulta.Fields[1].AsString);
        LFila.Herramienta := LConsulta.Fields[2].AsString;
        LFila.Llamadas := LConsulta.Fields[3].AsInteger;
        LFila.Errores := LConsulta.Fields[4].AsInteger;
        LFila.Primera := LConsulta.Fields[5].AsString;
        LFila.Ultima := LConsulta.Fields[6].AsString;
        // Dos clientes con el mismo agente (otra IP u otra versión) se juntan en una fila.
        LClave := LFila.Semana + #1 + LFila.Agente + #1 + LFila.Herramienta;
        if LIndices.TryGetValue(LClave, LIndice) then
        begin
          LFila := LLista[LIndice];
          Inc(LFila.Llamadas, LConsulta.Fields[3].AsInteger);
          Inc(LFila.Errores, LConsulta.Fields[4].AsInteger);
          if LConsulta.Fields[5].AsString < LFila.Primera then
            LFila.Primera := LConsulta.Fields[5].AsString;
          if LConsulta.Fields[6].AsString > LFila.Ultima then
            LFila.Ultima := LConsulta.Fields[6].AsString;
          LLista[LIndice] := LFila;
        end
        else
        begin
          LIndices.Add(LClave, Integer(LLista.Count));
          LLista.Add(LFila);
        end;
        LConsulta.Next;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LIndices.Free;
    LLista.Free;
  end;
end;

class function TAuditoriaMcp.PrimeraLlamada: string;
var
  LConsulta: TFDQuery;
begin
  Vaciar;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT MIN(fecha) FROM mcp_auditoria');
      Result := LConsulta.Fields[0].AsString;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;

class function TAuditoriaMcp.Resumir(const AFilas: TArray<TUsoAgrupado>; APorSemana: Boolean): TArray<TResumenUso>;
var
  LResumenes: TList<TResumenUso>;
  LIndices: TDictionary<string, Integer>;
  LHerramientas: TDictionary<string, Boolean>;
  LFila: TUsoAgrupado;
  LResumen: TResumenUso;
  LClave, LVista: string;
  LIndice: Integer;
begin
  LResumenes := TList<TResumenUso>.Create;
  LIndices := TDictionary<string, Integer>.Create;
  LHerramientas := TDictionary<string, Boolean>.Create;
  try
    for LFila in AFilas do
    begin
      if APorSemana then
        LClave := LFila.Semana + #1 + LFila.Agente
      else
        LClave := LFila.Agente;
      if not LIndices.TryGetValue(LClave, LIndice) then
      begin
        LResumen := Default(TResumenUso);
        if APorSemana then
          LResumen.Semana := LFila.Semana;
        LResumen.Agente := LFila.Agente;
        LResumen.Primera := LFila.Primera;
        LResumen.Ultima := LFila.Ultima;
        LIndice := Integer(LResumenes.Add(LResumen));
        LIndices.Add(LClave, LIndice);
      end;
      LResumen := LResumenes[LIndice];
      Inc(LResumen.Llamadas, LFila.Llamadas);
      Inc(LResumen.Errores, LFila.Errores);
      if LFila.Primera < LResumen.Primera then
        LResumen.Primera := LFila.Primera;
      if LFila.Ultima > LResumen.Ultima then
        LResumen.Ultima := LFila.Ultima;
      // Una herramienta cuenta una sola vez por resumen aunque aparezca en varias semanas.
      LVista := LClave + #2 + LFila.Herramienta;
      if not LHerramientas.ContainsKey(LVista) then
      begin
        LHerramientas.Add(LVista, True);
        Inc(LResumen.Herramientas);
      end;
      LResumenes[LIndice] := LResumen;
    end;
    LResumenes.Sort(TComparer<TResumenUso>.Construct(
      function(const A, B: TResumenUso): Integer
      begin
        if APorSemana and (A.Semana <> B.Semana) then
          Exit(CompareStr(B.Semana, A.Semana));
        if A.Llamadas <> B.Llamadas then
          Exit(B.Llamadas - A.Llamadas);
        Result := CompareStr(A.Agente, B.Agente);
      end));
    Result := LResumenes.ToArray;
  finally
    LHerramientas.Free;
    LIndices.Free;
    LResumenes.Free;
  end;
end;

class function TAuditoriaMcp.Total: Integer;
var
  LConsulta: TFDQuery;
begin
  Vaciar;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT COUNT(*) FROM mcp_auditoria');
      Result := LConsulta.Fields[0].AsInteger;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;

class function TAuditoriaMcp.Purgar(ADias: Integer): Integer;
begin
  Vaciar;
  Result := PurgarDirecto(ADias);
end;

class procedure TAuditoriaMcp.Vaciar;
var
  LEspera, LPendientes: Integer;
begin
  // Ya cerrado el módulo (finalización): no hay nada que esperar.
  if GCerrojo = nil then
    Exit;
  LEspera := 0;
  repeat
    GCerrojo.Enter;
    try
      LPendientes := GPendientes;
    finally
      GCerrojo.Leave;
    end;
    if (LPendientes = 0) or (LEspera >= 5000) then
      Exit;
    TThread.Sleep(5);
    Inc(LEspera, 5);
  until False;
end;

class function TAuditoriaMcp.PorHerramienta: TArray<TEstadisticaHerramienta>;
var
  LConsulta: TFDQuery;
  LLista: TList<TEstadisticaHerramienta>;
  LFila: TEstadisticaHerramienta;
begin
  Vaciar;
  LLista := TList<TEstadisticaHerramienta>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT herramienta, COUNT(*), SUM(CASE WHEN resultado <> ''ok'' THEN 1 ELSE 0 END), ' +
        'SUM(CASE WHEN resultado = ''tiempo_agotado'' THEN 1 ELSE 0 END), CAST(AVG(ms) AS INTEGER), MAX(ms), MAX(fecha) ' +
        'FROM mcp_auditoria WHERE ' + CondicionOrigen(oaAgentes) + ' GROUP BY herramienta ORDER BY herramienta');
      while not LConsulta.Eof do
      begin
        LFila.Herramienta := LConsulta.Fields[0].AsString;
        LFila.Llamadas := LConsulta.Fields[1].AsInteger;
        LFila.Errores := LConsulta.Fields[2].AsInteger;
        LFila.Agotadas := LConsulta.Fields[3].AsInteger;
        LFila.MsMedio := LConsulta.Fields[4].AsInteger;
        LFila.MsMaximo := LConsulta.Fields[5].AsInteger;
        LFila.Ultima := LConsulta.Fields[6].AsString;
        LLista.Add(LFila);
        LConsulta.Next;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TAuditoriaMcp.LunesDe(AFecha: TDateTime): TDateTime;
begin
  Result := Trunc(AFecha) - (DayOfTheWeek(AFecha) - 1);
end;

class function TAuditoriaMcp.Tendencias(const AFilas: TArray<TUsoAgrupado>; AHoy: TDateTime;
  ANumeroSemanas: Integer): TArray<TTendenciaHerramienta>;
var
  LPorNombre: TDictionary<string, Integer>;
  LLista: TList<TTendenciaHerramienta>;
  LTendencia: TTendenciaHerramienta;
  LFila: TUsoAgrupado;
  LLunesActual, LLunesFila: TDateTime;
  LIndice, LDistancia, LPrevias, I: Integer;
begin
  if ANumeroSemanas < 1 then
    ANumeroSemanas := 1;
  LLunesActual := LunesDe(AHoy);
  LPorNombre := TDictionary<string, Integer>.Create;
  LLista := TList<TTendenciaHerramienta>.Create;
  try
    for LFila in AFilas do
    begin
      if not TryEncodeDate(Word(StrToIntDef(Copy(LFila.Semana, 1, 4), 0)), Word(StrToIntDef(Copy(LFila.Semana, 6, 2), 0)),
        Word(StrToIntDef(Copy(LFila.Semana, 9, 2), 0)), LLunesFila) then
        Continue;
      if not LPorNombre.TryGetValue(LFila.Herramienta, LIndice) then
      begin
        LTendencia.Herramienta := LFila.Herramienta;
        SetLength(LTendencia.Semanas, ANumeroSemanas);
        for I := 0 to ANumeroSemanas - 1 do
          LTendencia.Semanas[I] := 0;
        LTendencia.Antes := 0;
        LTendencia.DejoDeUsarse := False;
        LIndice := Integer(LLista.Count);
        LLista.Add(LTendencia);
        LPorNombre.Add(LFila.Herramienta, LIndice);
      end;
      LTendencia := LLista[LIndice];
      // Una semana posterior a la de AHoy (reloj cambiado) cuenta como la semana en curso.
      LDistancia := Max(0, Integer(Round(LLunesActual - LLunesFila)) div 7);
      if LDistancia >= ANumeroSemanas then
        Inc(LTendencia.Antes, LFila.Llamadas)
      else
        Inc(LTendencia.Semanas[ANumeroSemanas - 1 - LDistancia], LFila.Llamadas);
      LLista[LIndice] := LTendencia;
    end;

    for LIndice := 0 to Integer(LLista.Count) - 1 do
    begin
      LTendencia := LLista[LIndice];
      if ANumeroSemanas >= 3 then
      begin
        LPrevias := LTendencia.Antes;
        for I := 0 to ANumeroSemanas - 3 do
          Inc(LPrevias, LTendencia.Semanas[I]);
        LTendencia.DejoDeUsarse := (LPrevias > 0) and (LTendencia.Semanas[ANumeroSemanas - 2] = 0) and
          (LTendencia.Semanas[ANumeroSemanas - 1] = 0);
      end;
      LLista[LIndice] := LTendencia;
    end;
    LLista.Sort(TComparer<TTendenciaHerramienta>.Construct(
      function(const A, B: TTendenciaHerramienta): Integer
      begin
        Result := CompareText(A.Herramienta, B.Herramienta);
      end));
    Result := LLista.ToArray;
  finally
    LLista.Free;
    LPorNombre.Free;
  end;
end;


initialization
  GCola := TQueue<TFilaAuditoria>.Create;
  GCerrojo := TCriticalSection.Create;
  GEvento := TEvent.Create(nil, False, False, '');
  TFabricaConexiones.EnAntesDeLiberar(
    procedure
    begin
      TAuditoriaMcp.Vaciar;
    end);

finalization
  // Primero se desengancha de la conexión: si se liberara después, el gancho usaría objetos ya liberados.
  TFabricaConexiones.EnAntesDeLiberar(nil);
  GParar := True;
  if GHilo <> nil then
  begin
    GEvento.SetEvent;
    GHilo.WaitFor;
    FreeAndNil(GHilo);
  end;
  GEvento.Free;
  GCola.Free;
  GCerrojo.Free;

end.
