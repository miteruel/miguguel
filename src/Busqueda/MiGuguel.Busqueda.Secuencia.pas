// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Secuencia;

interface

type
  /// <summary>Una llamada de Desde a Hacia. Las etiquetas son 'Clase.Metodo' o solo el nombre si no tiene clase.</summary>
  TArista = record
    Desde: string;
    Hacia: string;
  end;

  /// <summary>
  /// Árbol de llamadas de una rutina, en anchura y con tope de profundidad y de nodos. Las llamadas se resuelven por
  /// nombre: si dos clases tienen un método con el mismo nombre, el diagrama las mezcla. Los nombres demasiado comunes
  /// (Create, Free...) no se siguen, porque aparecen en casi todas partes y no dicen nada del flujo.
  /// </summary>
  TSecuencia = class sealed
  public const
    MaxProfundidad = 6;
    MaxAristas = 120;
    MaxNodos = 60;
  public
    class function Arbol(ATrabajoId: Integer; const ANombre: string; AProfundidad: Integer): TArray<TArista>; static;
    /// <summary>
    /// Como Arbol, pero las rutinas de ACerradas (etiquetas, sin distinguir mayúsculas) no se despliegan: se ven como nodo y
    /// no llevan sus llamadas. AExpandibles devuelve las plegadas que tienen llamadas, para mostrarles el botón de expandir.
    /// </summary>
    class function ArbolPlegado(ATrabajoId: Integer; const ANombre: string; AProfundidad: Integer;
      const ACerradas: TArray<string>; out AExpandibles: TArray<string>): TArray<TArista>; static;
    /// <summary>
    /// Rutinas que llaman a ANombre, hacia atrás y con el mismo tope de profundidad que Arbol. Cada arista va de la que llama a
    /// la llamada (igual que en Arbol), así se dibuja a la izquierda de la raíz con las mismas flechas.
    /// </summary>
    class function Llamadores(ATrabajoId: Integer; const ANombre: string; AProfundidad: Integer): TArray<TArista>; static;
    /// <summary>
    /// Valor de cada rutina de ANombres: 1 si no tiene llamadas, y si no, 1 más la suma de los valores de sus llamadas, hasta
    /// AProfundidadMaxima niveles desde ARaiz (el nivel es la distancia más corta a la raíz). Una llamada que no baja de nivel
    /// (vuelve a una rutina anterior o queda a su misma altura) no suma: así los ciclos se ignoran. Las rutinas que llaman
    /// hacia atrás son las mismas que se dibujan en rojo.
    /// </summary>
    class function Valores(ATrabajoId: Integer; const ARaiz: string; const ANombres: TArray<string>;
      AProfundidadMaxima: Integer): TArray<Int64>; static;
    /// <summary>Texto Mermaid (flowchart) con las aristas. Sin aristas, un diagrama vacío con la rutina sola.</summary>
    class function Mermaid(const ARaiz: string; const AAristas: TArray<TArista>): string; static;
    /// <summary>Unidades Pascal del trabajo, por nombre y sin repetir.</summary>
    class function Unidades(ATrabajoId: Integer): TArray<string>; static;
    /// <summary>Rutinas de una unidad, con clase si la tienen ('TClase.Metodo'), sin repetir.</summary>
    class function Rutinas(ATrabajoId: Integer; const AUnidad: string): TArray<string>; static;
    /// <summary>
    /// Unidad que define la rutina ('TClase.Metodo' o solo el nombre), o vacío si no se encuentra. Sirve para que cada nodo
    /// del árbol enlace a la unidad donde vive, y para abrir /llamadas con solo la rutina.
    /// </summary>
    class function UnidadDe(ATrabajoId: Integer; const AEtiqueta: string): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Math,
  System.StrUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

const
  TiposRutina = '(''procedure'', ''function'', ''constructor'', ''destructor'')';
  // Tope de entradas en la memoria del cálculo de valores: por encima, se recalcula en vez de guardar.
  MaxMemo = 20000;
  // Llamadas que aparecen en casi todo el código y no dicen nada del flujo.
  NombresComunes: array[0..11] of string = ('create', 'destroy', 'free', 'inherited', 'format', 'showmessage',
    'assigned', 'length', 'setlength', 'inc', 'dec', 'exit');

type
  TPendiente = record
    Nombre: string;
    Nivel: Integer;
  end;

function EsComun(const ANombre: string): Boolean;
begin
  Result := MatchText(LowerCase(ANombre), NombresComunes);
end;

/// <summary>Última parte de 'Clase.Metodo': el nombre por el que se busca en el índice.</summary>
function NombreBuscado(const AEtiqueta: string): string;
var
  LPunto: Integer;
begin
  LPunto := LastDelimiter('.', AEtiqueta);
  if LPunto > 0 then
    Result := LowerCase(Copy(AEtiqueta, LPunto + 1, MaxInt))
  else
    Result := LowerCase(AEtiqueta);
end;

/// <summary>Etiqueta de una rutina del índice: 'Clase.Metodo' o solo el nombre. Vacía si no es una rutina de ese trabajo.</summary>
function EtiquetaDeRutina(ATrabajoId: Integer; const ANombre: string): string;
var
  LConsulta: TFDQuery;
begin
  Result := '';
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT COALESCE(s.padre, ''''), s.nombre FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
      'WHERE a.trabajo_id = ? AND s.nombre_minusculas = ? AND s.tipo IN ' + TiposRutina + ' LIMIT 1',
      [ATrabajoId, LowerCase(ANombre)]);
    if not LConsulta.Eof then
    begin
      if LConsulta.Fields[0].AsString <> '' then
        Result := LConsulta.Fields[0].AsString + '.' + LConsulta.Fields[1].AsString
      else
        Result := LConsulta.Fields[1].AsString;
    end;
    LConsulta.Close;
  finally
    LConsulta.Free;
  end;
end;

/// <summary>Nombres (en minúsculas) de las rutinas a las que llama el cuerpo de la rutina ANombre.</summary>
function LlamadasDe(ATrabajoId: Integer; const ANombre: string): TArray<string>;
var
  LConsulta, LLineas: TFDQuery;
  LLista: TList<string>;
  LLlamada: string;
  LInicio, LFin: Integer;
begin
  LLista := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  LLineas := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LLineas.Connection := TFabricaConexiones.Conexion;
    // Cada definición de la rutina (puede haber varias con el mismo nombre en distintas clases): máximo tres.
    LConsulta.Open('SELECT s.archivo_id, s.linea_inicio, s.linea_fin FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
      'WHERE a.trabajo_id = ? AND s.nombre_minusculas = ? AND s.tipo IN ' + TiposRutina +
      ' AND s.linea_fin > s.linea_inicio LIMIT 3', [ATrabajoId, ANombre]);
    while not LConsulta.Eof do
    begin
      LInicio := LConsulta.Fields[1].AsInteger;
      LFin := LConsulta.Fields[2].AsInteger;
      LLineas.Open('SELECT DISTINCT nombre FROM referencias WHERE archivo_id = ? AND linea BETWEEN ? AND ?',
        [LConsulta.Fields[0].AsInteger, LInicio, LFin]);
      while not LLineas.Eof do
      begin
        LLlamada := LLineas.Fields[0].AsString;
        if (LLlamada <> ANombre) and not EsComun(LLlamada) and not LLista.Contains(LLlamada) then
          LLista.Add(LLlamada);
        LLineas.Next;
      end;
      LLineas.Close;
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    LLineas.Free;
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TSecuencia.Unidades(ATrabajoId: Integer): TArray<string>;
var
  LConsulta: TFDQuery;
  LLista: TList<string>;
  LNombre: string;
begin
  LLista := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  // Solo lee, pero la página llama aquí sin tener el cerrojo: el indexador escribe por la conexión compartida a la vez.
  TFabricaConexiones.BloquearLectura;
  try
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT s.nombre FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
        'WHERE a.trabajo_id = ? AND s.tipo = ''unit'' ORDER BY s.nombre_minusculas', [ATrabajoId]);
      while not LConsulta.Eof do
      begin
        LNombre := LConsulta.Fields[0].AsString;
        if not LLista.Contains(LNombre) then
          LLista.Add(LNombre);
        LConsulta.Next;
      end;
      LConsulta.Close;
      Result := LLista.ToArray;
    finally
      LConsulta.Free;
      LLista.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TSecuencia.Rutinas(ATrabajoId: Integer; const AUnidad: string): TArray<string>;
var
  LConsulta: TFDQuery;
  LLista: TList<string>;
  LNombre: string;
begin
  LLista := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  // Solo lee, con el cerrojo de lectura (la página llama aquí sin el cerrojo compartido).
  TFabricaConexiones.BloquearLectura;
  try
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      // La rutina está en el mismo archivo que la unidad. Si tiene clase, el padre va delante.
      LConsulta.Open('SELECT s.padre, s.nombre FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
        'JOIN simbolos u ON u.archivo_id = s.archivo_id AND u.tipo = ''unit'' AND u.nombre_minusculas = ? ' +
        'WHERE a.trabajo_id = ? AND s.tipo IN ' + TiposRutina + ' ORDER BY s.nombre_minusculas',
        [LowerCase(AUnidad), ATrabajoId]);
      while not LConsulta.Eof do
      begin
        LNombre := LConsulta.Fields[1].AsString;
        if LConsulta.Fields[0].AsString <> '' then
          LNombre := LConsulta.Fields[0].AsString + '.' + LNombre;
        if not LLista.Contains(LNombre) then
          LLista.Add(LNombre);
        LConsulta.Next;
      end;
      LConsulta.Close;
      Result := LLista.ToArray;
    finally
      LConsulta.Free;
      LLista.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TSecuencia.UnidadDe(ATrabajoId: Integer; const AEtiqueta: string): string;
var
  LConsulta: TFDQuery;
  LPadre, LNombre: string;
  LPunto: Integer;
begin
  Result := '';
  // 'TClase.Metodo' se busca por clase y método; un nombre suelto, solo entre las rutinas sin clase.
  LPunto := LastDelimiter('.', AEtiqueta);
  if LPunto > 0 then
  begin
    LPadre := LowerCase(Copy(AEtiqueta, 1, LPunto - 1));
    LNombre := LowerCase(Copy(AEtiqueta, LPunto + 1, MaxInt));
  end
  else
  begin
    LPadre := '';
    LNombre := LowerCase(AEtiqueta);
  end;
  if LNombre = '' then
    Exit;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT u.nombre FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
        'JOIN simbolos u ON u.archivo_id = s.archivo_id AND u.tipo = ''unit'' ' +
        'WHERE a.trabajo_id = ? AND s.nombre_minusculas = ? AND s.tipo IN ' + TiposRutina +
        ' AND LOWER(COALESCE(s.padre, '''')) = ? ORDER BY a.ruta_minusculas LIMIT 1',
        [ATrabajoId, LNombre, LPadre]);
      if not LConsulta.Eof then
        Result := LConsulta.Fields[0].AsString;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;

/// <summary>Etiquetas de las rutinas a las que llama AEtiqueta (la que tiene el nombre de la llamada), sin repetir.</summary>
function CallesDe(ATrabajoId: Integer; const AEtiqueta: string): TArray<string>;
var
  LLista: TList<string>;
  LNombre, LEtiqueta: string;
begin
  LLista := TList<string>.Create;
  try
    for LNombre in LlamadasDe(ATrabajoId, NombreBuscado(AEtiqueta)) do
    begin
      LEtiqueta := EtiquetaDeRutina(ATrabajoId, LNombre);
      if (LEtiqueta <> '') and not LLista.Contains(LEtiqueta) then
        LLista.Add(LEtiqueta);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

/// <summary>
/// Distancia más corta desde la raíz hasta cada rutina, hasta AMaximo niveles. Las claves van en minúsculas. Quien llama
/// libera el diccionario.
/// </summary>
function NivelesDelCalculo(ATrabajoId: Integer; const ARaiz: string; AMaximo: Integer): TDictionary<string, Integer>;
var
  LCola: TQueue<TPendiente>;
  LActual, LPendiente: TPendiente;
  LLlamada: string;
begin
  Result := TDictionary<string, Integer>.Create;
  LCola := TQueue<TPendiente>.Create;
  try
    Result.Add(LowerCase(ARaiz), 0);
    LActual.Nombre := ARaiz;
    LActual.Nivel := 0;
    LCola.Enqueue(LActual);
    while LCola.Count > 0 do
    begin
      LActual := LCola.Dequeue;
      if LActual.Nivel >= AMaximo then
        Continue;
      for LLlamada in CallesDe(ATrabajoId, LActual.Nombre) do
        if not Result.ContainsKey(LowerCase(LLlamada)) then
        begin
          Result.Add(LowerCase(LLlamada), LActual.Nivel + 1);
          LPendiente.Nombre := LLlamada;
          LPendiente.Nivel := LActual.Nivel + 1;
          LCola.Enqueue(LPendiente);
        end;
    end;
  finally
    LCola.Free;
  end;
end;

/// <summary>Nivel de una rutina en el cálculo; las que no aparecen dentro del tope quedan por debajo de él.</summary>
function NivelDe(const AEtiqueta: string; ANiveles: TDictionary<string, Integer>; AMaximo: Integer): Integer;
begin
  if not ANiveles.TryGetValue(LowerCase(AEtiqueta), Result) then
    Result := AMaximo + 1;
end;

/// <summary>
/// Valor de una rutina con ARestantes niveles por contar: 1 si no tiene llamadas, y si no, 1 más la suma de sus llamadas.
/// Una llamada que no baja de nivel (vuelve a una rutina anterior, o queda a la misma altura) no suma: así no hay ciclos.
/// AMemo guarda el valor por rutina y niveles que quedan.
/// </summary>
function ValorRec(ATrabajoId: Integer; const AEtiqueta: string; ARestantes: Integer; ANiveles: TDictionary<string, Integer>;
  AMaximo: Integer; AMemo: TDictionary<string, Int64>): Int64;
var
  LClave, LLlamada: string;
  LNivel: Integer;
begin
  if ARestantes <= 0 then
    Exit(1);
  LClave := LowerCase(AEtiqueta) + '#' + IntToStr(ARestantes);
  if AMemo.TryGetValue(LClave, Result) then
    Exit;
  LNivel := NivelDe(AEtiqueta, ANiveles, AMaximo);
  Result := 1;
  for LLlamada in CallesDe(ATrabajoId, AEtiqueta) do
    if NivelDe(LLlamada, ANiveles, AMaximo) > LNivel then
      Result := Result + ValorRec(ATrabajoId, LLlamada, ARestantes - 1, ANiveles, AMaximo, AMemo);
  if AMemo.Count < MaxMemo then
    AMemo.Add(LClave, Result);
end;

class function TSecuencia.Valores(ATrabajoId: Integer; const ARaiz: string; const ANombres: TArray<string>;
  AProfundidadMaxima: Integer): TArray<Int64>;
var
  LNiveles: TDictionary<string, Integer>;
  LMemo: TDictionary<string, Int64>;
  LIdx: Integer;
  LNivel: Integer;
begin
  SetLength(Result, Length(ANombres));
  LNiveles := NivelesDelCalculo(ATrabajoId, ARaiz, AProfundidadMaxima);
  LMemo := TDictionary<string, Int64>.Create;
  try
    TFabricaConexiones.Bloquear;
    try
      for LIdx := 0 to Integer(High(ANombres)) do
      begin
        LNivel := NivelDe(ANombres[LIdx], LNiveles, AProfundidadMaxima);
        Result[LIdx] := ValorRec(ATrabajoId, ANombres[LIdx], AProfundidadMaxima - LNivel, LNiveles, AProfundidadMaxima, LMemo);
      end;
    finally
      TFabricaConexiones.Desbloquear;
    end;
  finally
    LMemo.Free;
    LNiveles.Free;
  end;
end;

/// <summary>Etiquetas de las rutinas que llaman a ANombre (en minúsculas), sin repetir. Una llamada cuenta si cae dentro del cuerpo de la rutina.</summary>
function LlamadoresDe(ATrabajoId: Integer; const ANombre: string): TArray<string>;
var
  LConsulta: TFDQuery;
  LLista: TList<string>;
  LEtiqueta, LNombreLlamador: string;
begin
  LLista := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT DISTINCT COALESCE(s.padre, ''''), s.nombre FROM referencias r JOIN archivos a ON a.id = r.archivo_id ' +
      'JOIN simbolos s ON s.archivo_id = r.archivo_id AND r.linea BETWEEN s.linea_inicio AND s.linea_fin ' +
      'WHERE a.trabajo_id = ? AND r.nombre = ? AND s.tipo IN ' + TiposRutina + ' AND s.linea_fin > s.linea_inicio LIMIT 200',
      [ATrabajoId, LowerCase(ANombre)]);
    while not LConsulta.Eof do
    begin
      LNombreLlamador := LConsulta.Fields[1].AsString;
      LEtiqueta := LNombreLlamador;
      if LConsulta.Fields[0].AsString <> '' then
        LEtiqueta := LConsulta.Fields[0].AsString + '.' + LNombreLlamador;
      if not LLista.Contains(LEtiqueta) then
        LLista.Add(LEtiqueta);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TSecuencia.Llamadores(ATrabajoId: Integer; const ANombre: string; AProfundidad: Integer): TArray<TArista>;
var
  LProfundidad: Integer;
  LCola: TQueue<TPendiente>;
  LVisitados: TDictionary<string, Boolean>;
  LAristas: TList<TArista>;
  LActual, LPendiente: TPendiente;
  LLlamador: string;
  LArista: TArista;
begin
  LProfundidad := EnsureRange(AProfundidad, 1, MaxProfundidad);
  LCola := TQueue<TPendiente>.Create;
  LVisitados := TDictionary<string, Boolean>.Create;
  LAristas := TList<TArista>.Create;
  try
    TFabricaConexiones.BloquearLectura;
    try
      LVisitados.Add(LowerCase(ANombre), True);
      LActual.Nombre := ANombre;
      LActual.Nivel := 0;
      LCola.Enqueue(LActual);
      while (LCola.Count > 0) and (LAristas.Count < MaxAristas) do
      begin
        LActual := LCola.Dequeue;
        if LActual.Nivel >= LProfundidad then
          Continue;
        for LLlamador in LlamadoresDe(ATrabajoId, NombreBuscado(LActual.Nombre)) do
        begin
          // Una rutina que se llama a sí misma (recursión) no añade nada al diagrama.
          if SameText(LLlamador, LActual.Nombre) then
            Continue;
          if not LVisitados.ContainsKey(LowerCase(LLlamador)) then
          begin
            if LVisitados.Count >= MaxNodos then
              Continue;
            LVisitados.Add(LowerCase(LLlamador), True);
            LPendiente.Nombre := LLlamador;
            LPendiente.Nivel := LActual.Nivel + 1;
            LCola.Enqueue(LPendiente);
          end;
          LArista.Desde := LLlamador;
          LArista.Hacia := LActual.Nombre;
          LAristas.Add(LArista);
          if LAristas.Count >= MaxAristas then
            Break;
        end;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LAristas.ToArray;
  finally
    LAristas.Free;
    LVisitados.Free;
    LCola.Free;
  end;
end;

class function TSecuencia.Arbol(ATrabajoId: Integer; const ANombre: string; AProfundidad: Integer): TArray<TArista>;
var
  LNinguna: TArray<string>;
  LExpandibles: TArray<string>;
begin
  LNinguna := nil;
  Result := ArbolPlegado(ATrabajoId, ANombre, AProfundidad, LNinguna, LExpandibles);
end;

class function TSecuencia.ArbolPlegado(ATrabajoId: Integer; const ANombre: string; AProfundidad: Integer;
  const ACerradas: TArray<string>; out AExpandibles: TArray<string>): TArray<TArista>;
var
  LProfundidad: Integer;
  LCola: TQueue<TPendiente>;
  LVisitados: TDictionary<string, string>;
  LCerradas: TDictionary<string, Boolean>;
  LExpandibles: TList<string>;
  LAristas: TList<TArista>;
  LActual, LPendiente: TPendiente;
  LLlamada, LCerrada: string;
  LArista: TArista;
  LEtiqueta: string;
begin
  LProfundidad := EnsureRange(AProfundidad, 1, MaxProfundidad);
  LCola := TQueue<TPendiente>.Create;
  LVisitados := TDictionary<string, string>.Create;
  LCerradas := TDictionary<string, Boolean>.Create;
  LExpandibles := TList<string>.Create;
  LAristas := TList<TArista>.Create;
  try
    for LCerrada in ACerradas do
      if not LCerradas.ContainsKey(LowerCase(LCerrada)) then
        LCerradas.Add(LowerCase(LCerrada), True);
    TFabricaConexiones.Bloquear;
    try
      // La raíz se visita en primer lugar, con la etiqueta que escribió quien pregunta.
      LVisitados.Add(NombreBuscado(ANombre), ANombre);
      LActual.Nombre := ANombre;
      LActual.Nivel := 0;
      LCola.Enqueue(LActual);
      while (LCola.Count > 0) and (LAristas.Count < MaxAristas) do
      begin
        LActual := LCola.Dequeue;
        if LActual.Nivel >= LProfundidad then
          Continue;
        if LCerradas.ContainsKey(LowerCase(LActual.Nombre)) then
        begin
          // Plegada: se ve como nodo, sin sus llamadas. Se anota si tiene alguna, para ofrecer expandirla.
          for LLlamada in LlamadasDe(ATrabajoId, NombreBuscado(LActual.Nombre)) do
            if EtiquetaDeRutina(ATrabajoId, LLlamada) <> '' then
            begin
              LExpandibles.Add(LActual.Nombre);
              Break;
            end;
          Continue;
        end;
        for LLlamada in LlamadasDe(ATrabajoId, NombreBuscado(LActual.Nombre)) do
        begin
          if not LVisitados.TryGetValue(LLlamada, LEtiqueta) then
          begin
            LEtiqueta := EtiquetaDeRutina(ATrabajoId, LLlamada);
            if LEtiqueta = '' then
              Continue;
            if LVisitados.Count >= MaxNodos then
              Continue;
            LVisitados.Add(LLlamada, LEtiqueta);
            LPendiente.Nombre := LEtiqueta;
            LPendiente.Nivel := LActual.Nivel + 1;
            LCola.Enqueue(LPendiente);
          end;
          LArista.Desde := LActual.Nombre;
          LArista.Hacia := LEtiqueta;
          LAristas.Add(LArista);
          if LAristas.Count >= MaxAristas then
            Break;
        end;
      end;
    finally
      TFabricaConexiones.Desbloquear;
    end;
    Result := LAristas.ToArray;
    AExpandibles := LExpandibles.ToArray;
  finally
    LAristas.Free;
    LExpandibles.Free;
    LCerradas.Free;
    LVisitados.Free;
    LCola.Free;
  end;
end;

class function TSecuencia.Mermaid(const ARaiz: string; const AAristas: TArray<TArista>): string;
var
  LIds: TDictionary<string, string>;
  LEtiquetas: TList<string>;
  LTexto: TStringBuilder;
  LArista: TArista;
  LEtiqueta: string;

  function IdDe(const AEtiqueta: string): string;
  begin
    if not LIds.TryGetValue(AEtiqueta, Result) then
    begin
      Result := 'n' + IntToStr(LIds.Count + 1);
      LIds.Add(AEtiqueta, Result);
      LEtiquetas.Add(AEtiqueta);
    end;
  end;

  function Limpia(const ATexto: string): string;
  begin
    // Las comillas y las barras verticales rompen la sintaxis de Mermaid dentro de un nodo.
    Result := StringReplace(StringReplace(ATexto, '"', '''', [rfReplaceAll]), '|', '/', [rfReplaceAll]);
  end;

begin
  LIds := TDictionary<string, string>.Create;
  LEtiquetas := TList<string>.Create;
  LTexto := TStringBuilder.Create;
  try
    IdDe(ARaiz);
    for LArista in AAristas do
      LTexto.Append('  ').Append(IdDe(LArista.Desde)).Append(' --> ').AppendLine(IdDe(LArista.Hacia));
    // Cada identificador se declara con su texto visible, al final del diagrama.
    for LEtiqueta in LEtiquetas do
      LTexto.Append('  ').Append(LIds[LEtiqueta]).Append('["').Append(Limpia(LEtiqueta)).AppendLine('"]');
    Result := 'flowchart TD' + sLineBreak + LTexto.ToString;
  finally
    LTexto.Free;
    LEtiquetas.Free;
    LIds.Free;
  end;
end;

end.
