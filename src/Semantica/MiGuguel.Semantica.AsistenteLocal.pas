// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Semantica.AsistenteLocal;

// Usos acotados del modelo de chat local: tareas pequeñas con una salida que se puede comprobar o que se revisa de un vistazo.
// Cada una manda poco texto (una lista de cambios, un hallazgo con su entorno, unos candidatos) y espera una respuesta
// con formato sencillo, que se lee con funciones puras: si el modelo no cumple el formato, la función devuelve un resultado
// neutro (sin términos, sin cambios en el orden, «dudoso») en vez de inventarse algo. Los prompts salen de TCatalogoPrompts.
//
//   1. Mensaje de commit a partir de los cambios.
//   2. Triaje de un hallazgo: real, falso positivo o dudoso. Es una propuesta; marcar el hallazgo sigue siendo decisión de quien lo lee.
//   3. Resumen de lo que ha cambiado en un periodo, a partir de los asuntos de los commits.
//   4. Expansión de una consulta con identificadores probables.
//   5. Reordenación de unos candidatos de búsqueda por relevancia.
//
// Nada de esto se llama solo: lo piden las herramientas MCP con SemanticaActiva=1 y un modelo de chat.

interface

uses
  System.SysUtils,
  MiGuguel.Datos.Hallazgos,
  MiGuguel.Semantica.Interfaces;

type
  TVeredictoTriaje = record
    /// <summary>real, falso_positivo o dudoso.</summary>
    Veredicto: string;
    Motivo: string;
  end;

  TAsistenteLocal = class sealed
  public const
    VeredictoReal = 'real';
    VeredictoFalso = 'falso_positivo';
    VeredictoDudoso = 'dudoso';
    /// <summary>Tope de términos que se añaden a una consulta.</summary>
    MaxTerminos = 6;
    /// <summary>Tope de caracteres de un mensaje de commit (la primera línea se corta a 72).</summary>
    MaxMensajeCommit = 1500;
    /// <summary>Líneas como mucho de un mensaje de commit: asunto, línea en blanco y las viñetas. Un modelo pequeño tiende a enumerar.</summary>
    MaxLineasCommit = 8;
    MaxPrimeraLinea = 72;
    /// <summary>Tope de caracteres que se mandan al modelo en cada petición.</summary>
    MaxEntrada = 6000;
  public
    /// <summary>
    /// Mensaje de commit. ACambios es la lista de lo que cambia; AEstilo, los asuntos de los últimos commits (para imitar el tono).
    /// </summary>
    class function MensajeDeCommit(const AChat: IProveedorChat; const ACambios, AEstilo: string): string; static;
    /// <summary>Quita lo que los modelos suelen añadir (vallas de código, comillas, «Mensaje:») y recorta la primera línea.</summary>
    class function LimpiarMensajeDeCommit(const ARespuesta: string): string; static;

    /// <summary>Pide el veredicto de un hallazgo. AContexto es el código que rodea la línea.</summary>
    class function Triar(const AChat: IProveedorChat; const AHallazgo: THallazgoRegistro;
      const AContexto: string): TVeredictoTriaje; static;
    /// <summary>Lee «REAL», «FALSO» o «DUDOSO» en la primera línea y el motivo en el resto. Si no entiende, «dudoso».</summary>
    class function LeerVeredicto(const ARespuesta: string): TVeredictoTriaje; static;

    /// <summary>Resume en pocas frases la lista de asuntos de commit y de archivos tocados que se le pasa.</summary>
    class function ResumenDeCambios(const AChat: IProveedorChat; const ALista: string): string; static;

    /// <summary>Identificadores que podrían aparecer en el código para esa consulta, sin los que ya lleva.</summary>
    class function ExpandirConsulta(const AChat: IProveedorChat; const AConsulta: string): TArray<string>; static;
    /// <summary>Extrae identificadores de la respuesta: sin repetir, sin los de la consulta, solo con forma de identificador.</summary>
    class function LeerTerminos(const ARespuesta, AConsulta: string): TArray<string>; static;

    /// <summary>
    /// Orden de relevancia de unos candidatos (cada uno, una línea de texto), como posiciones desde 0. Siempre devuelve una
    /// permutación completa: lo que el modelo no nombra va detrás, en su orden original.
    /// </summary>
    class function Reordenar(const AChat: IProveedorChat; const AConsulta: string;
      const ACandidatos: TArray<string>): TArray<Integer>; static;
    /// <summary>Lee los números de la respuesta (de 1 a ACuantos) y devuelve la permutación completa desde 0.</summary>
    class function LeerOrden(const ARespuesta: string; ACuantos: Integer): TArray<Integer>; static;
  end;

implementation

uses
  System.Character,
  System.Generics.Collections,
  System.StrUtils,
  MiGuguel.Semantica.Prompts;

function Recortar(const ATexto: string; AMaximo: Integer): string;
begin
  if Length(ATexto) <= AMaximo then
    Result := ATexto
  else
    Result := Copy(ATexto, 1, AMaximo) + sLineBreak + '[... recortado]';
end;

class function TAsistenteLocal.MensajeDeCommit(const AChat: IProveedorChat; const ACambios, AEstilo: string): string;
var
  LPeticion: string;
begin
  LPeticion := 'Cambios:' + sLineBreak + Recortar(ACambios, MaxEntrada);
  if Trim(AEstilo) <> '' then
    LPeticion := LPeticion + sLineBreak + sLineBreak + 'Asuntos de commits anteriores (solo para imitar el tono):' +
      sLineBreak + Recortar(AEstilo, 1200);
  Result := LimpiarMensajeDeCommit(AChat.Responder(TCatalogoPrompts.Texto(TCatalogoPrompts.CommitMensaje), LPeticion));
end;

/// <summary>
/// Las líneas sin las que repiten otra anterior (sin contar las vacías): los modelos pequeños escriben a veces la misma
/// viñeta dos veces.
/// </summary>
function QuitarLineasRepetidas(const ALineas: TArray<string>): TArray<string>;
var
  LVistas: TDictionary<string, Boolean>;
  LLista: TList<string>;
  LLinea, LClave: string;
begin
  LVistas := TDictionary<string, Boolean>.Create;
  LLista := TList<string>.Create;
  try
    for LLinea in ALineas do
    begin
      LClave := LowerCase(Trim(LLinea));
      if LClave <> '' then
      begin
        if LVistas.ContainsKey(LClave) then
          Continue;
        LVistas.Add(LClave, True);
      end;
      LLista.Add(LLinea);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
    LVistas.Free;
  end;
end;

class function TAsistenteLocal.LimpiarMensajeDeCommit(const ARespuesta: string): string;
var
  LLineas: TArray<string>;
  LLinea, LPrimera: string;
  LSalida: TStringBuilder;
  I, LCorte: Integer;
begin
  LLineas := StringReplace(ARespuesta, #13#10, #10, [rfReplaceAll]).Split([#10]);
  LSalida := TStringBuilder.Create;
  try
    for I := 0 to Integer(Length(LLineas)) - 1 do
    begin
      LLinea := TrimRight(LLineas[I]);
      if StartsText('```', Trim(LLinea)) then
        Continue;
      LSalida.AppendLine(LLinea);
    end;
    Result := Trim(LSalida.ToString);
  finally
    LSalida.Free;
  end;
  // «Mensaje de commit:» o «Commit:» delante del asunto.
  if StartsText('mensaje de commit:', Result) then
    Result := Trim(Copy(Result, Length('mensaje de commit:') + 1, MaxInt))
  else if StartsText('commit:', Result) then
    Result := Trim(Copy(Result, Length('commit:') + 1, MaxInt));
  // Comillas que envuelven todo el mensaje.
  if (Length(Result) > 2) and (Result[1] = '"') and (Result[Length(Result)] = '"') then
    Result := Trim(Copy(Result, 2, Length(Result) - 2));
  if Result = '' then
    Exit;
  LLineas := QuitarLineasRepetidas(StringReplace(Result, #13#10, #10, [rfReplaceAll]).Split([#10]));
  LPrimera := Trim(LLineas[0]);
  if Length(LPrimera) > MaxPrimeraLinea then
  begin
    // Se corta en el último espacio que quepa, no a media palabra («…y se han modificados archi…»).
    LCorte := LastDelimiter(' ', Copy(LPrimera, 1, MaxPrimeraLinea - 1));
    if LCorte < MaxPrimeraLinea div 2 then
      LCorte := MaxPrimeraLinea - 1;
    LPrimera := TrimRight(Copy(LPrimera, 1, LCorte)) + '…';
  end;
  LLineas[0] := LPrimera;
  if Length(LLineas) > MaxLineasCommit then
    SetLength(LLineas, MaxLineasCommit);
  Result := Trim(string.Join(sLineBreak, LLineas));
  if Length(Result) > MaxMensajeCommit then
    Result := TrimRight(Copy(Result, 1, MaxMensajeCommit));
end;

class function TAsistenteLocal.Triar(const AChat: IProveedorChat; const AHallazgo: THallazgoRegistro;
  const AContexto: string): TVeredictoTriaje;
var
  LPeticion: string;
begin
  LPeticion := 'Detector: ' + AHallazgo.Tipo + sLineBreak +
    'Lo que dice el detector: ' + AHallazgo.Texto + sLineBreak +
    'Línea ' + IntToStr(AHallazgo.Linea) + ': ' + AHallazgo.Cita + sLineBreak + sLineBreak +
    'Código alrededor:' + sLineBreak + Recortar(AContexto, 3000);
  Result := LeerVeredicto(AChat.Responder(TCatalogoPrompts.Texto(TCatalogoPrompts.HallazgoTriaje), LPeticion));
end;

class function TAsistenteLocal.LeerVeredicto(const ARespuesta: string): TVeredictoTriaje;
var
  LLineas: TArray<string>;
  LPrimera, LMotivo, LPalabra: string;
  I: Integer;
begin
  Result.Veredicto := VeredictoDudoso;
  Result.Motivo := '';
  LLineas := StringReplace(Trim(ARespuesta), #13#10, #10, [rfReplaceAll]).Split([#10]);
  if Length(LLineas) = 0 then
    Exit;
  LPrimera := LowerCase(Trim(LLineas[0]));
  // La palabra puede venir con asteriscos, puntos o dos puntos («**REAL**», «Veredicto: FALSO»).
  LPrimera := StringReplace(StringReplace(LPrimera, '*', '', [rfReplaceAll]), '`', '', [rfReplaceAll]);
  if StartsText('veredicto:', LPrimera) then
    LPrimera := Trim(Copy(LPrimera, Length('veredicto:') + 1, MaxInt));
  // Solo vale la primera palabra entera: «Realmente...» no es «REAL».
  LPalabra := '';
  for I := 1 to Length(LPrimera) do
    if LPrimera[I].IsLetter then
      LPalabra := LPalabra + LPrimera[I]
    else
      Break;
  if (LPalabra = 'falso') or (LPalabra = 'falsa') then
    Result.Veredicto := VeredictoFalso
  else if LPalabra = 'real' then
    Result.Veredicto := VeredictoReal
  else if LPalabra = 'dudoso' then
    Result.Veredicto := VeredictoDudoso
  else
    Exit;
  LMotivo := '';
  for I := 1 to Integer(Length(LLineas)) - 1 do
    if Trim(LLineas[I]) <> '' then
      LMotivo := LMotivo + IfThen(LMotivo = '', '', ' ') + Trim(LLineas[I]);
  // Si el modelo puso veredicto y motivo en la misma línea («FALSO: es una constante»).
  if (LMotivo = '') and (Pos(':', LLineas[0]) > 0) and not StartsText('veredicto', Trim(LLineas[0])) then
    LMotivo := Trim(Copy(LLineas[0], Pos(':', LLineas[0]) + 1, MaxInt));
  Result.Motivo := Copy(LMotivo, 1, 400);
end;

class function TAsistenteLocal.ResumenDeCambios(const AChat: IProveedorChat; const ALista: string): string;
begin
  Result := Trim(AChat.Responder(TCatalogoPrompts.Texto(TCatalogoPrompts.CambiosResumen), Recortar(ALista, MaxEntrada)));
end;

class function TAsistenteLocal.ExpandirConsulta(const AChat: IProveedorChat; const AConsulta: string): TArray<string>;
begin
  Result := LeerTerminos(AChat.Responder(TCatalogoPrompts.Texto(TCatalogoPrompts.ConsultaExpandir), AConsulta), AConsulta);
end;

class function TAsistenteLocal.LeerTerminos(const ARespuesta, AConsulta: string): TArray<string>;
var
  LVistos: TDictionary<string, Boolean>;
  LLista: TList<string>;
  LTrozo, LTermino: string;
  LPalabra: string;
  LValido, LTipoIdentificador: Boolean;
  I: Integer;
begin
  LVistos := TDictionary<string, Boolean>.Create;
  LLista := TList<string>.Create;
  try
    // Lo que ya está en la consulta no aporta nada.
    for LPalabra in AConsulta.Split([' ', ',', ';', #9, #10, #13]) do
      if Trim(LPalabra) <> '' then
        LVistos.AddOrSetValue(LowerCase(Trim(LPalabra)), True);
    for LTrozo in ARespuesta.Split([',', ';', ' ', #9, #10, #13, '|']) do
    begin
      LTermino := Trim(LTrozo);
      // Viñetas, comillas y puntos finales.
      LTermino := LTermino.Trim(['-', '*', '•', '"', '''', '`', '.', ':', '(', ')', '[', ']']);
      if (Length(LTermino) < 3) or (Length(LTermino) > 60) then
        Continue;
      LValido := LTermino[1].IsLetter or (LTermino[1] = '_');
      for I := 1 to Length(LTermino) do
        if not (LTermino[I].IsLetterOrDigit or (LTermino[I] = '_') or (LTermino[I] = '.')) then
          LValido := False;
      if not LValido then
        Continue;
      // Una palabra corriente («validar», «Cliente») no es un identificador: hace falta una mayúscula en medio, un guion bajo
      // o un punto (Unidad.Rutina). Así la prosa que se cuele en la respuesta no entra en la búsqueda.
      LTipoIdentificador := (Pos('_', LTermino) > 0) or (Pos('.', LTermino) > 0);
      for I := 2 to Length(LTermino) do
        if LTermino[I].IsUpper then
          LTipoIdentificador := True;
      if not LTipoIdentificador then
        Continue;
      if LVistos.ContainsKey(LowerCase(LTermino)) then
        Continue;
      LVistos.Add(LowerCase(LTermino), True);
      LLista.Add(LTermino);
      if LLista.Count >= MaxTerminos then
        Break;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
    LVistos.Free;
  end;
end;

class function TAsistenteLocal.Reordenar(const AChat: IProveedorChat; const AConsulta: string;
  const ACandidatos: TArray<string>): TArray<Integer>;
var
  LPeticion: TStringBuilder;
  I: Integer;
begin
  LPeticion := TStringBuilder.Create;
  try
    LPeticion.Append('Consulta: ').AppendLine(AConsulta).AppendLine.AppendLine('Candidatos:');
    for I := 0 to Integer(Length(ACandidatos)) - 1 do
      LPeticion.Append(I + 1).Append('. ').AppendLine(ACandidatos[I]);
    Result := LeerOrden(AChat.Responder(TCatalogoPrompts.Texto(TCatalogoPrompts.BusquedaReordenar),
      Recortar(LPeticion.ToString, MaxEntrada)), Integer(Length(ACandidatos)));
  finally
    LPeticion.Free;
  end;
end;

class function TAsistenteLocal.LeerOrden(const ARespuesta: string; ACuantos: Integer): TArray<Integer>;
var
  LUsado: TArray<Boolean>;
  LLista: TList<Integer>;
  LNumero, I, LInicio: Integer;
  LTexto: string;
begin
  SetLength(LUsado, ACuantos);
  LLista := TList<Integer>.Create;
  try
    LTexto := ARespuesta;
    I := 1;
    while I <= Length(LTexto) do
    begin
      if CharInSet(LTexto[I], ['0'..'9']) then
      begin
        LInicio := I;
        while (I <= Length(LTexto)) and CharInSet(LTexto[I], ['0'..'9']) do
          Inc(I);
        if (I - LInicio <= 4) and TryStrToInt(Copy(LTexto, LInicio, I - LInicio), LNumero) and
          (LNumero >= 1) and (LNumero <= ACuantos) and not LUsado[LNumero - 1] then
        begin
          LUsado[LNumero - 1] := True;
          LLista.Add(LNumero - 1);
        end;
      end
      else
        Inc(I);
    end;
    // Lo que el modelo no nombra va al final, en su orden de siempre.
    for I := 0 to ACuantos - 1 do
      if not LUsado[I] then
        LLista.Add(I);
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

end.
