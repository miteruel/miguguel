// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Consola.Ordenes;

interface

const
  SalidaBien = 0;
  /// <summary>El servidor contestó, pero con un error (un trabajo que no existe, por ejemplo).</summary>
  SalidaError = 1;
  /// <summary>La orden está mal escrita.</summary>
  SalidaUso = 2;
  /// <summary>MiGuguel no responde.</summary>
  SalidaSinServidor = 3;

type
  TAccionConsola = (acAyuda, acTrabajos, acHerramienta);

  /// <summary>Una línea de órdenes ya entendida.</summary>
  TOrdenConsola = record
    Accion: TAccionConsola;
    /// <summary>Lo que está mal, o vacío.</summary>
    Error: string;
    Herramienta: string;
    /// <summary>Nombre del argumento de la herramienta que recibe Texto.</summary>
    Argumento: string;
    Texto: string;
    /// <summary>El de --trabajo; vacío: el de la carpeta actual.</summary>
    Trabajo: string;
    /// <summary>--todos: no limitar a un trabajo.</summary>
    Todos: Boolean;
    /// <summary>La herramienta no funciona sin un trabajo.</summary>
    ExigeTrabajo: Boolean;
    /// <summary>0: el que ponga el servidor.</summary>
    Limite: Integer;
    /// <summary>El de --url, sin barra final; vacío: el de siempre.</summary>
    Url: string;
  end;

  /// <summary>
  /// La parte de mg.exe que no toca la red ni la consola: entender la línea de órdenes, elegir el trabajo de una carpeta y
  /// traducir a y desde JSON-RPC. Las órdenes son una lista cerrada, y todas de solo lectura.
  /// </summary>
  TConsola = class sealed
  public
    class function Interpretar(const AArgumentos: TArray<string>): TOrdenConsola; static;
    class function Ayuda: string; static;
    /// <summary>Trabajo cuya raíz contiene ACarpeta (el de la raíz más larga), de la respuesta de /api/trabajos; o vacío.</summary>
    class function TrabajoDeCarpeta(const AJson, ACarpeta: string): string; static;
    /// <summary>Los trabajos visibles, uno por línea: nombre, tabulador y carpeta.</summary>
    class function ListaTrabajos(const AJson: string): string; static;
    /// <summary>Cuerpo del tools/call. Sin ATrabajo, no lleva root.</summary>
    class function Peticion(const AOrden: TOrdenConsola; const ATrabajo: string): string; static;
    /// <summary>
    /// Ruta del servidor para una orden: la de solo lectura, que rechaza lo que escribe. find_usages no cabe en ella porque
    /// puede lanzar pastree; va por la normal, y Peticion le fija siempre el motor del índice.
    /// </summary>
    class function Ruta(const AOrden: TOrdenConsola): string; static;
    /// <summary>Texto de una respuesta de /mcp. Devuelve el código de salida.</summary>
    class function Respuesta(const AJson: string; out ATexto: string): Integer; static;
  end;

implementation

uses
  System.JSON,
  System.StrUtils,
  System.SysUtils;

const
  LimiteMaximo = 20;
  HerramientaUsos = 'find_usages';

type
  TFichaOrden = record
    Nombre, Herramienta, Argumento: string;
    ExigeTrabajo, AdmiteLimite: Boolean;
  end;

const
  Ordenes: array[0..4] of TFichaOrden = (
    (Nombre: 'buscar'; Herramienta: 'search_code'; Argumento: 'query'; ExigeTrabajo: False; AdmiteLimite: True),
    (Nombre: 'usos'; Herramienta: HerramientaUsos; Argumento: 'name'; ExigeTrabajo: False; AdmiteLimite: True),
    (Nombre: 'dependencias'; Herramienta: 'unit_dependencies'; Argumento: 'unit'; ExigeTrabajo: False; AdmiteLimite: False),
    (Nombre: 'rutina'; Herramienta: 'leer_rutina'; Argumento: 'nombre'; ExigeTrabajo: True; AdmiteLimite: False),
    (Nombre: 'unidad'; Herramienta: 'ficha_unidad'; Argumento: 'unidad'; ExigeTrabajo: True; AdmiteLimite: False));

class function TConsola.Ayuda: string;
begin
  Result :=
    'mg: consulta el índice de MiGuguel desde la consola. Solo lee.' + sLineBreak +
    sLineBreak +
    '  mg buscar <texto>          Líneas de código. Admite "frase", -excluir, OR, ext:, archivo:, sym:, tipo:' + sLineBreak +
    '  mg usos <nombre>           Dónde se usa un identificador. TClase.Metodo afina.' + sLineBreak +
    '  mg dependencias <unidad>   Qué unidades usa y cuáles la usan' + sLineBreak +
    '  mg rutina <nombre>         El código de una rutina, sin abrir el archivo entero' + sLineBreak +
    '  mg unidad <nombre>         Ficha de una unidad' + sLineBreak +
    '  mg trabajos                Los trabajos indexados y su carpeta' + sLineBreak +
    sLineBreak +
    'Opciones:' + sLineBreak +
    '  --trabajo <nombre>   Trabajo en el que mirar. Sin ella, el de la carpeta actual; si no está en ninguno, todos.' + sLineBreak +
    '  --todos              Mirar en todos los trabajos' + sLineBreak +
    '  --limite <n>         Máximo de resultados de buscar y usos (1 a 20)' + sLineBreak +
    '  --url <dirección>    Servidor. Por defecto, la variable MIGUGUEL_URL o http://127.0.0.1:8080' + sLineBreak +
    '  --                   Lo que sigue es texto, aunque empiece por --' + sLineBreak +
    sLineBreak +
    'Sale con 0 si fue bien, 1 si MiGuguel contestó con un error, 2 si la orden está mal escrita y 3 si no responde.';
end;

class function TConsola.Interpretar(const AArgumentos: TArray<string>): TOrdenConsola;
var
  LFicha, LOrden: TFichaOrden;
  LIndice: Integer;
  LArgumento, LValor: string;
  LSoloTexto: Boolean;

  function Valor: Boolean;
  begin
    Result := LIndice < High(AArgumentos);
    if Result then
    begin
      Inc(LIndice);
      LValor := AArgumentos[LIndice];
      Result := Trim(LValor) <> '';
    end;
    if not Result then
      Interpretar.Error := 'Falta el valor de ' + LArgumento + '.';
  end;

begin
  Result := Default(TOrdenConsola);
  if (Length(AArgumentos) = 0) or MatchText(AArgumentos[0], ['ayuda', '--ayuda', '--help', '-h', '/?']) then
    Exit;
  LOrden := Default(TFichaOrden);
  if SameText(AArgumentos[0], 'trabajos') then
    Result.Accion := acTrabajos
  else
  begin
    Result.Accion := acHerramienta;
    for LFicha in Ordenes do
      if SameText(LFicha.Nombre, AArgumentos[0]) then
        LOrden := LFicha;
    if LOrden.Nombre = '' then
    begin
      Result.Error := 'No conozco la orden «' + AArgumentos[0] + '». «mg ayuda» las enseña.';
      Exit;
    end;
    Result.Herramienta := LOrden.Herramienta;
    Result.Argumento := LOrden.Argumento;
    Result.ExigeTrabajo := LOrden.ExigeTrabajo;
  end;

  LSoloTexto := False;
  LIndice := 1;
  while LIndice <= High(AArgumentos) do
  begin
    LArgumento := AArgumentos[LIndice];
    if LSoloTexto or not LArgumento.StartsWith('--') then
      Result.Texto := Trim(Result.Texto + ' ' + LArgumento)
    else if LArgumento = '--' then
      LSoloTexto := True
    else if SameText(LArgumento, '--todos') then
      Result.Todos := True
    else if SameText(LArgumento, '--trabajo') then
    begin
      if not Valor then
        Exit;
      Result.Trabajo := LValor;
    end
    else if SameText(LArgumento, '--url') then
    begin
      if not Valor then
        Exit;
      Result.Url := LValor.TrimRight(['/']);
    end
    else if SameText(LArgumento, '--limite') and LOrden.AdmiteLimite then
    begin
      if not Valor then
        Exit;
      Result.Limite := StrToIntDef(LValor, 0);
      if (Result.Limite < 1) or (Result.Limite > LimiteMaximo) then
      begin
        Result.Error := Format('--limite va de 1 a %d.', [LimiteMaximo]);
        Exit;
      end;
    end
    else
    begin
      Result.Error := '«' + AArgumentos[0] + '» no admite la opción ' + LArgumento + '. Si es texto, pon -- delante.';
      Exit;
    end;
    Inc(LIndice);
  end;

  if (Result.Accion = acTrabajos) and (Result.Texto <> '') then
    Result.Error := '«trabajos» no lleva texto.'
  else if (Result.Accion = acHerramienta) and (Result.Texto = '') then
    Result.Error := 'Falta qué mirar: mg ' + LOrden.Nombre + ' <texto>.'
  else if Result.Todos and (Result.Trabajo <> '') then
    Result.Error := '--todos y --trabajo no van juntas.'
  else if Result.Todos and Result.ExigeTrabajo then
    Result.Error := '«' + LOrden.Nombre + '» necesita un trabajo: no admite --todos.';
end;

function ConBarra(const ARuta: string): string;
begin
  Result := IncludeTrailingPathDelimiter(ARuta.Replace('/', '\')).ToLower;
end;

/// <summary>Llama a ACada con el nombre y la carpeta de cada trabajo visible. No hace nada si AJson no es lo que se espera.</summary>
procedure RecorrerTrabajos(const AJson: string; const ACada: TProc<string, string>);
var
  LRaiz, LElemento: TJSONValue;
  LLista: TJSONArray;
begin
  LRaiz := TJSONObject.ParseJSONValue(AJson);
  try
    if (LRaiz is TJSONObject) and LRaiz.TryGetValue<TJSONArray>('trabajos', LLista) then
      for LElemento in LLista do
        if LElemento.GetValue<Boolean>('visible', True) then
          ACada(LElemento.GetValue<string>('nombre', ''), LElemento.GetValue<string>('ruta_raiz', ''));
  finally
    LRaiz.Free;
  end;
end;

class function TConsola.TrabajoDeCarpeta(const AJson, ACarpeta: string): string;
var
  LCarpeta, LNombre: string;
  LLargo: Integer;
begin
  LCarpeta := ConBarra(ACarpeta);
  LNombre := '';
  LLargo := 0;
  RecorrerTrabajos(AJson,
    procedure(ANombre, ARaiz: string)
    begin
      if (ARaiz <> '') and (Length(ConBarra(ARaiz)) > LLargo) and LCarpeta.StartsWith(ConBarra(ARaiz)) then
      begin
        LNombre := ANombre;
        LLargo := Length(ConBarra(ARaiz));
      end;
    end);
  Result := LNombre;
end;

class function TConsola.ListaTrabajos(const AJson: string): string;
var
  LTexto: string;
begin
  LTexto := '';
  RecorrerTrabajos(AJson,
    procedure(ANombre, ARaiz: string)
    begin
      LTexto := LTexto + ANombre + #9 + ARaiz + sLineBreak;
    end);
  Result := TrimRight(LTexto);
end;

class function TConsola.Peticion(const AOrden: TOrdenConsola; const ATrabajo: string): string;
var
  LRaiz, LParametros, LArgumentos: TJSONObject;
begin
  LRaiz := TJSONObject.Create;
  try
    LRaiz.AddPair('jsonrpc', '2.0');
    LRaiz.AddPair('id', TJSONNumber.Create(1));
    LRaiz.AddPair('method', 'tools/call');
    LParametros := TJSONObject.Create;
    LRaiz.AddPair('params', LParametros);
    LParametros.AddPair('name', AOrden.Herramienta);
    LArgumentos := TJSONObject.Create;
    LParametros.AddPair('arguments', LArgumentos);
    LArgumentos.AddPair(AOrden.Argumento, AOrden.Texto);
    if AOrden.Herramienta = HerramientaUsos then
      LArgumentos.AddPair('motor', 'nativo');
    if ATrabajo <> '' then
      LArgumentos.AddPair('root', ATrabajo);
    if AOrden.Limite > 0 then
      LArgumentos.AddPair('limit', TJSONNumber.Create(AOrden.Limite));
    Result := LRaiz.ToJSON;
  finally
    LRaiz.Free;
  end;
end;

class function TConsola.Ruta(const AOrden: TOrdenConsola): string;
begin
  Result := '/mcp';
  if AOrden.Herramienta <> HerramientaUsos then
    Result := Result + '?herramientas=lectura';
end;

class function TConsola.Respuesta(const AJson: string; out ATexto: string): Integer;
var
  LRaiz, LElemento: TJSONValue;
  LContenido: TJSONArray;
begin
  ATexto := '';
  Result := SalidaError;
  LRaiz := TJSONObject.ParseJSONValue(AJson);
  try
    if not (LRaiz is TJSONObject) then
      ATexto := 'MiGuguel devolvió algo que no es JSON.'
    else if LRaiz.TryGetValue<TJSONArray>('result.content', LContenido) then
    begin
      for LElemento in LContenido do
        ATexto := ATexto + IfThen(ATexto <> '', sLineBreak) + LElemento.GetValue<string>('text', '');
      if not LRaiz.GetValue<Boolean>('result.isError', False) then
        Result := SalidaBien;
    end
    else
      ATexto := LRaiz.GetValue<string>('error.message', 'MiGuguel devolvió una respuesta que no entiendo.');
  finally
    LRaiz.Free;
  end;
end;

end.
