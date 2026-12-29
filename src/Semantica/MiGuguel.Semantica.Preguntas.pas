// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Semantica.Preguntas;

interface

uses
  System.SysUtils,
  MiGuguel.Semantica.Interfaces;

type
  /// <summary>Una pregunta anterior de la conversación con su respuesta (las fuentes se guardan como «archivo:líneas»).</summary>
  TTurnoPregunta = record
    Pregunta: string;
    Respuesta: string;
    Fuentes: TArray<string>;
  end;

  /// <summary>Respuesta a una pregunta: el texto del modelo y los fragmentos que se le dieron como contexto.</summary>
  TRespuestaPregunta = record
    /// <summary>Respuesta del modelo. Vacía si no había fragmentos y no se consultó al modelo.</summary>
    Texto: string;
    /// <summary>Fragmentos numerados desde 1 en el mismo orden que el prompt: [1] es Fuentes[0].</summary>
    Fuentes: TArray<TResultadoSemantico>;
  end;

  /// <summary>
  /// «Preguntar al código»: recupera los fragmentos más parecidos a la pregunta (búsqueda semántica) y se los
  /// da a un modelo de chat para que responda solo con ellos, citando las fuentes como [1], [2]...
  /// </summary>
  TPreguntador = class sealed
  public const
    /// <summary>Fragmentos que se pasan al modelo. Más contexto da respuestas más completas, pero más lentas.</summary>
    MaxFuentes = 6;
    /// <summary>Turnos anteriores que se pasan al modelo.</summary>
    MaxTurnos = 4;
    /// <summary>Longitud máxima de cada respuesta anterior dentro del prompt.</summary>
    MaxRespuestaPrevia = 600;
  public
    /// <summary>Instrucciones fijas del modelo: responder en el idioma de la petición, solo con los fragmentos, y
    /// citarlos.</summary>
    class function PromptSistema: string; static;
    /// <summary>Texto que se envía como mensaje del usuario: los fragmentos numerados y la pregunta.</summary>
    class function ConstruirPrompt(const APregunta: string; const AFuentes: TArray<TResultadoSemantico>): string; overload; static;
    /// <summary>
    /// Igual, con la conversación anterior: se incluyen las últimas MaxTurnos preguntas y respuestas (recortadas)
    /// para que el modelo entienda «¿y dónde se usa?». Las citas [n] antiguas no valen: se avisa de ello.
    /// </summary>
    class function ConstruirPrompt(const APregunta: string; const AFuentes: TArray<TResultadoSemantico>;
      const AHistorial: TArray<TTurnoPregunta>): string; overload; static;
    /// <summary>
    /// Texto con el que se buscan los fragmentos. Una pregunta de seguimiento suele ser corta y ambigua, así que
    /// se le antepone la pregunta anterior.
    /// </summary>
    class function ConsultaDeBusqueda(const APregunta: string; const AHistorial: TArray<TTurnoPregunta>): string; static;
    /// <summary>
    /// Recupera las fuentes y consulta al modelo. Sin fuentes no se llama al modelo: no tendría con qué responder.
    /// </summary>
    class function Preguntar(ABuscador: IBuscadorSemantico; AChat: IProveedorChat; const APregunta: string;
      const AAmbito: TAmbitoBusqueda): TRespuestaPregunta; overload; static;
    /// <summary>Pregunta dentro de una conversación: el historial da contexto a la pregunta.</summary>
    class function Preguntar(ABuscador: IBuscadorSemantico; AChat: IProveedorChat; const APregunta: string;
      const AAmbito: TAmbitoBusqueda; const AHistorial: TArray<TTurnoPregunta>): TRespuestaPregunta; overload; static;
    /// <summary>
    /// Como Preguntar, pero antes da al modelo los ultraresúmenes de las carpetas más parecidas a la pregunta: el
    /// contexto general de los módulos, y después los fragmentos concretos. Si no hay carpetas, no cambia nada.
    /// </summary>
    class function PreguntarConCarpetas(ABuscador: IBuscadorSemantico; AChat: IProveedorChat;
      AEmbeddings: IProveedorEmbeddings; const APregunta: string; const AAmbito: TAmbitoBusqueda;
      const AHistorial: TArray<TTurnoPregunta>): TRespuestaPregunta; static;
    /// <summary>
    /// Cuántas líneas de los bloques de código (```) de la respuesta no aparecen en ninguno de los fragmentos que vio el
    /// modelo. Solo cuentan las de 8 caracteres o más que no son palabras sueltas (begin, end;, try...). Un modelo pequeño
    /// inventa a veces el cuerpo de una rutina citando el archivo bueno; esto lo delata. ATotal: líneas que se miraron.
    /// </summary>
    class function LineasDeCodigoInventadas(const ARespuesta: string; const AFuentes: TArray<TResultadoSemantico>;
      out ATotal: Integer): Integer; static;
    /// <summary>Aviso para añadir a la respuesta si más de la mitad de su código no está en los fragmentos; si no, vacío.</summary>
    class function AvisoCodigoInventado(const ARespuesta: string; const AFuentes: TArray<TResultadoSemantico>): string; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  MiGuguel.Semantica.Prompts,
  MiGuguel.Datos.Conexion,
  MiGuguel.Semantica.CarpetasVectores;

/// <summary>Una línea de código comparable: sin espacios a los lados, con los de dentro reducidos a uno y en minúsculas.</summary>
function Normalizar(const ALinea: string): string;
var
  LPartes: TArray<string>;
begin
  LPartes := LowerCase(Trim(ALinea)).Split([' ', #9], TStringSplitOptions.ExcludeEmpty);
  Result := string.Join(' ', LPartes);
end;

class function TPreguntador.LineasDeCodigoInventadas(const ARespuesta: string;
  const AFuentes: TArray<TResultadoSemantico>; out ATotal: Integer): Integer;
var
  LConocidas: TDictionary<string, Boolean>;
  LFuente: TResultadoSemantico;
  LLinea, LNormal: string;
  LEnBloque: Boolean;
begin
  Result := 0;
  ATotal := 0;
  LConocidas := TDictionary<string, Boolean>.Create;
  try
    for LFuente in AFuentes do
      for LLinea in LFuente.Texto.Replace(#13#10, #10).Split([#10]) do
        LConocidas.AddOrSetValue(Normalizar(LLinea), True);
    LEnBloque := False;
    for LLinea in ARespuesta.Replace(#13#10, #10).Split([#10]) do
    begin
      if Trim(LLinea).StartsWith('```') then
      begin
        LEnBloque := not LEnBloque;
        Continue;
      end;
      if not LEnBloque then
        Continue;
      LNormal := Normalizar(LLinea);
      // Las palabras sueltas (begin, end;, try, finally...) están en cualquier sitio: no dicen nada.
      if (Length(LNormal) < 8) or not LNormal.Contains(' ') and not LNormal.Contains('(') and not LNormal.Contains(':') then
        Continue;
      Inc(ATotal);
      if not LConocidas.ContainsKey(LNormal) then
        Inc(Result);
    end;
  finally
    LConocidas.Free;
  end;
end;

class function TPreguntador.AvisoCodigoInventado(const ARespuesta: string;
  const AFuentes: TArray<TResultadoSemantico>): string;
var
  LInventadas, LTotal: Integer;
begin
  Result := '';
  LInventadas := LineasDeCodigoInventadas(ARespuesta, AFuentes, LTotal);
  if (LInventadas >= 2) and (LInventadas * 2 > LTotal) then
    Result := sLineBreak + sLineBreak + TrF('Aviso: %d de las %d líneas de código de esta respuesta no están en los ' +
      'fragmentos que vio el modelo: puede haberlas inventado. Compáralas con el código real (leer_rutina o leer_archivo) ' +
      'antes de fiarte.', [LInventadas, LTotal]);
end;

class function TPreguntador.PromptSistema: string;
begin
  Result := MiGuguel.Semantica.Prompts.TCatalogoPrompts.Texto(TCatalogoPrompts.Preguntas);
end;

class function TPreguntador.ConstruirPrompt(const APregunta: string;
  const AFuentes: TArray<TResultadoSemantico>): string;
begin
  Result := ConstruirPrompt(APregunta, AFuentes, nil);
end;

class function TPreguntador.ConsultaDeBusqueda(const APregunta: string; const AHistorial: TArray<TTurnoPregunta>): string;
begin
  if Length(AHistorial) = 0 then
    Exit(APregunta);
  Result := AHistorial[High(AHistorial)].Pregunta + ' ' + APregunta;
end;

class function TPreguntador.ConstruirPrompt(const APregunta: string;
  const AFuentes: TArray<TResultadoSemantico>; const AHistorial: TArray<TTurnoPregunta>): string;
var
  LDesde, J: Integer;
  LRespuesta: string;
  LSalida: TStringBuilder;
  I: Integer;
begin
  LSalida := TStringBuilder.Create;
  try
    if Length(AHistorial) > 0 then
    begin
      LSalida.AppendLine('Conversación anterior (sus citas [n] ya no valen; usa solo los fragmentos de abajo):');
      LDesde := Integer(Length(AHistorial)) - MaxTurnos;
      if LDesde < 0 then
        LDesde := 0;
      for J := LDesde to Integer(Length(AHistorial)) - 1 do
      begin
        LRespuesta := AHistorial[J].Respuesta;
        if Length(LRespuesta) > MaxRespuestaPrevia then
          LRespuesta := Copy(LRespuesta, 1, MaxRespuestaPrevia) + '…';
        LSalida.Append('Pregunta: ').AppendLine(AHistorial[J].Pregunta);
        LSalida.Append('Respuesta: ').AppendLine(LRespuesta);
      end;
      LSalida.AppendLine;
    end;
    LSalida.Append('Fragmentos de código:').AppendLine.AppendLine;
    for I := 0 to Integer(Length(AFuentes)) - 1 do
    begin
      LSalida.Append('[').Append(I + 1).Append('] ').Append(ExtractFileName(AFuentes[I].Ruta));
      if AFuentes[I].Simbolo <> '' then
        LSalida.Append(' · rutina ').Append(AFuentes[I].Simbolo);
      LSalida.Append(' · líneas ').Append(AFuentes[I].LineaInicio).Append('-').Append(AFuentes[I].LineaFin).AppendLine;
      LSalida.Append('```pascal').AppendLine;
      LSalida.Append(AFuentes[I].Texto).AppendLine;
      LSalida.Append('```').AppendLine.AppendLine;
    end;
    LSalida.Append('Pregunta: ').Append(APregunta);
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

class function TPreguntador.Preguntar(ABuscador: IBuscadorSemantico; AChat: IProveedorChat;
  const APregunta: string; const AAmbito: TAmbitoBusqueda): TRespuestaPregunta;
begin
  Result := Preguntar(ABuscador, AChat, APregunta, AAmbito, nil);
end;

class function TPreguntador.Preguntar(ABuscador: IBuscadorSemantico; AChat: IProveedorChat;
  const APregunta: string; const AAmbito: TAmbitoBusqueda; const AHistorial: TArray<TTurnoPregunta>): TRespuestaPregunta;
var
  LTotal: Integer;
begin
  Result := Default(TRespuestaPregunta);
  Result.Fuentes := ABuscador.Buscar(ConsultaDeBusqueda(APregunta, AHistorial), AAmbito, 0, MaxFuentes, LTotal);
  if Length(Result.Fuentes) = 0 then
    Exit;
  Result.Texto := AChat.Responder(PromptSistema, ConstruirPrompt(APregunta, Result.Fuentes, AHistorial));
  Result.Texto := Result.Texto + AvisoCodigoInventado(Result.Texto, Result.Fuentes);
end;

class function TPreguntador.PreguntarConCarpetas(ABuscador: IBuscadorSemantico; AChat: IProveedorChat;
  AEmbeddings: IProveedorEmbeddings; const APregunta: string; const AAmbito: TAmbitoBusqueda;
  const AHistorial: TArray<TTurnoPregunta>): TRespuestaPregunta;
var
  LTotal, I: Integer;
  LCarpetas: TArray<TCarpetaSemejante>;
  LContexto: string;
begin
  Result := Default(TRespuestaPregunta);
  Result.Fuentes := ABuscador.Buscar(ConsultaDeBusqueda(APregunta, AHistorial), AAmbito, 0, MaxFuentes, LTotal);

  // Las carpetas son contexto extra: si su búsqueda falla (Ollama caído, sin vectores), la pregunta sigue igual.
  LContexto := '';
  try
    LCarpetas := TVectoresCarpetas.Buscar(TFabricaConexiones.Conexion, AEmbeddings, APregunta, 3);
    for I := 0 to Integer(High(LCarpetas)) do
      if LCarpetas[I].Texto <> '' then
        LContexto := LContexto + 'Carpeta ' + LCarpetas[I].Ruta + ' (' + LCarpetas[I].Trabajo + '): ' +
          LCarpetas[I].Texto + sLineBreak;
  except
    on E: Exception do
      LContexto := '';
  end;

  if (Length(Result.Fuentes) = 0) and (LContexto = '') then
    Exit;
  if LContexto <> '' then
    LContexto := 'Resúmenes de las carpetas relevantes:' + sLineBreak + LContexto + sLineBreak;
  Result.Texto := AChat.Responder(PromptSistema, LContexto + ConstruirPrompt(APregunta, Result.Fuentes, AHistorial));
  Result.Texto := Result.Texto + AvisoCodigoInventado(Result.Texto, Result.Fuentes);
end;

end.
