// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.ResaltadoPascal;

interface

/// <summary>
/// Resaltado de sintaxis de Object Pascal para el visor de archivos. Todo el texto se escapa y cada
/// carácter lleva como mucho una clase: pas-kw (palabras reservadas), pas-cm (comentarios), pas-st
/// (cadenas y caracteres #), pas-nm (números) y pas-dr (directivas {$...}). Quitar las etiquetas y
/// desescapar da el texto original, con sus saltos de línea.
/// </summary>
/// <remarks>
/// Cada línea queda HTML bien formado: un tramo que cruza un salto de línea (un comentario de varias
/// líneas, por ejemplo) se cierra al final de la línea y se vuelve a abrir en la siguiente.
/// </remarks>
function ResaltarPascalHtml(const ATexto: string): string;

/// <summary>
/// Filas del visor: una por línea, con su número y el código resaltado. La fila ALineaActiva (si existe)
/// lleva la clase linea-activa. Cada fila tiene id="L&lt;n&gt;" para enlazarla con #L&lt;n&gt;.
/// </summary>
function LineasPascalHtml(const ATexto: string; ALineaActiva: Integer): string;

/// <summary>
/// Una línea de código (sin saltos de línea) con la sintaxis resaltada y, dentro, los términos marcados con
/// &lt;mark&gt; (sin distinguir mayúsculas). Cada coincidencia se parte en los límites de los spans: un
/// &lt;mark&gt; nunca cruza un span, así que las etiquetas quedan bien anidadas (span &gt; mark).
/// </summary>
/// <remarks>
/// Una línea suelta no conoce el estado multilínea: un comentario `{` o una cadena que empieza en una
/// línea anterior se resalta como código. Con ATerminos vacío el resultado es igual que ResaltarPascalHtml.
/// </remarks>
function ResaltarLineaConTerminos(const ALinea: string; const ATerminos: TArray<string>): string;

implementation

uses
  System.Character,
  System.Generics.Collections,
  System.Math,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Parsers.Pascal.Lexer;

const
  // Índice 0 = texto sin clase.
  NombresClase: array[0..5] of string = ('', 'pas-kw', 'pas-cm', 'pas-st', 'pas-nm', 'pas-dr');
  ClaseNinguna = 0;
  ClaseKw = 1;
  ClaseCm = 2;
  ClaseSt = 3;
  ClaseNm = 4;
  ClaseDr = 5;

type
  TLineaHtml = record
    Html: string;
    Terminador: string;
  end;

/// <summary>Escapa para HTML, incluidas las comillas. El '&amp;' va primero.</summary>
function EscaparTexto(const ATexto: string): string;
begin
  Result := StringReplace(ATexto, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);
  Result := StringReplace(Result, '''', '&#39;', [rfReplaceAll]);
end;

function EsLetraIdentificador(C: Char): Boolean;
begin
  Result := C.IsLetter or (C = '_');
end;

function EsCaracterIdentificador(C: Char): Boolean;
begin
  Result := C.IsLetterOrDigit or (C = '_');
end;

function EsHexadecimal(C: Char): Boolean;
begin
  Result := CharInSet(C, ['0'..'9', 'A'..'F', 'a'..'f']);
end;

/// <summary>Carácter en APos (base 1), o #0 si está fuera del texto.</summary>
function CaracterEn(const ATexto: string; APos: Integer): Char;
begin
  if (APos >= 1) and (APos <= Length(ATexto)) then
    Result := ATexto[APos]
  else
    Result := #0;
end;

/// <summary>Clase de cada carácter (índices base 1). Los saltos de línea reciben la clase de su contexto.</summary>
function ClasificarCaracteres(const S: string): TArray<Byte>;
var
  LClases: TArray<Byte>;
  N, I, J, Fin: Integer;

  procedure Marcar(AInicio, AFin: Integer; AClase: Byte);
  var
    K: Integer;
  begin
    for K := AInicio to AFin do
      LClases[K] := AClase;
  end;

begin
  N := Length(S);
  SetLength(LClases, N + 2);
  I := 1;
  while I <= N do
  begin
    if (S[I] = '/') and (CaracterEn(S, I + 1) = '/') then
    begin
      // Comentario de línea: hasta el final de la línea.
      J := I;
      while (J <= N) and (S[J] <> #10) and (S[J] <> #13) do
        Inc(J);
      Marcar(I, J - 1, ClaseCm);
      I := J;
    end
    else if S[I] = '{' then
    begin
      // En Pascal '{ }' no anida: termina en la primera '}'.
      J := I + 1;
      while (J <= N) and (S[J] <> '}') do
        Inc(J);
      Fin := Min(J, N);
      if CaracterEn(S, I + 1) = '$' then
        Marcar(I, Fin, ClaseDr)
      else
        Marcar(I, Fin, ClaseCm);
      I := Fin + 1;
    end
    else if (S[I] = '(') and (CaracterEn(S, I + 1) = '*') then
    begin
      // '(* *)' tampoco anida; con '$' justo después es una directiva.
      J := I + 2;
      while (J < N) and not ((S[J] = '*') and (S[J + 1] = ')')) do
        Inc(J);
      Fin := Min(J + 1, N);
      if CaracterEn(S, I + 2) = '$' then
        Marcar(I, Fin, ClaseDr)
      else
        Marcar(I, Fin, ClaseCm);
      I := Fin + 1;
    end
    else if S[I] = '''' then
    begin
      // Cadena: '' dentro de la cadena es una comilla escapada.
      J := I + 1;
      while J <= N do
      begin
        if S[J] = '''' then
        begin
          if CaracterEn(S, J + 1) = '''' then
            Inc(J, 2)
          else
            Break;
        end
        else
          Inc(J);
      end;
      Fin := Min(J, N);
      Marcar(I, Fin, ClaseSt);
      I := Fin + 1;
    end
    else if (S[I] = '#') and (CharInSet(CaracterEn(S, I + 1), ['0'..'9']) or
      ((CaracterEn(S, I + 1) = '$') and EsHexadecimal(CaracterEn(S, I + 2)))) then
    begin
      // Carácter literal: #13, #$0D.
      J := I + 1;
      if S[J] = '$' then
      begin
        Inc(J);
        while (J <= N) and EsHexadecimal(S[J]) do
          Inc(J);
      end
      else
        while (J <= N) and CharInSet(S[J], ['0'..'9']) do
          Inc(J);
      Marcar(I, J - 1, ClaseSt);
      I := J;
    end
    else if (S[I] = '&') and EsLetraIdentificador(CaracterEn(S, I + 1)) then
    begin
      // Identificador escapado: &begin no es palabra reservada, se queda sin clase.
      J := I + 1;
      while (J <= N) and EsCaracterIdentificador(S[J]) do
        Inc(J);
      I := J;
    end
    else if EsLetraIdentificador(S[I]) then
    begin
      J := I;
      while (J <= N) and EsCaracterIdentificador(S[J]) do
        Inc(J);
      if TLexerPascal.EsPalabraReservada(Copy(S, I, J - I)) then
        Marcar(I, J - 1, ClaseKw);
      I := J;
    end
    else if CharInSet(S[I], ['0'..'9']) or ((S[I] = '$') and EsHexadecimal(CaracterEn(S, I + 1))) then
    begin
      J := I + 1;
      while J <= N do
      begin
        if CharInSet(S[J], ['0'..'9', 'A'..'F', 'a'..'f', '$', '_']) then
          Inc(J)
        else if (S[J] = '.') and CharInSet(CaracterEn(S, J + 1), ['0'..'9']) then
          Inc(J)
        else
          Break;
      end;
      Marcar(I, J - 1, ClaseNm);
      I := J;
    end
    else
      Inc(I);
  end;
  Result := LClases;
end;

/// <summary>
/// Parte el texto en líneas ya resaltadas. Cada tramo de la misma clase se escribe como un span propio,
/// y un salto de línea nunca queda dentro de un span, así que cada línea está equilibrada.
/// </summary>
function ConstruirLineas(const S: string): TArray<TLineaHtml>;
var
  LClases: TArray<Byte>;
  LLineas: TList<TLineaHtml>;
  LActual: TStringBuilder;
  LHayContenido: Boolean;
  N, I, A: Integer;
  LClase: Byte;
  LTexto: string;

  procedure Cerrar(const ATerminador: string);
  var
    LLinea: TLineaHtml;
  begin
    LLinea.Html := LActual.ToString;
    LLinea.Terminador := ATerminador;
    LLineas.Add(LLinea);
    LActual.Clear;
    LHayContenido := False;
  end;

begin
  N := Length(S);
  LClases := ClasificarCaracteres(S);
  LLineas := TList<TLineaHtml>.Create;
  LActual := TStringBuilder.Create;
  try
    LHayContenido := False;
    I := 1;
    while I <= N do
    begin
      if S[I] = #13 then
      begin
        if CaracterEn(S, I + 1) = #10 then
        begin
          Cerrar(#13#10);
          Inc(I, 2);
        end
        else
        begin
          Cerrar(#13);
          Inc(I);
        end;
      end
      else if S[I] = #10 then
      begin
        Cerrar(#10);
        Inc(I);
      end
      else
      begin
        A := I;
        LClase := LClases[I];
        while (I <= N) and (S[I] <> #10) and (S[I] <> #13) and (LClases[I] = LClase) do
          Inc(I);
        LTexto := EscaparTexto(Copy(S, A, I - A));
        if LClase = ClaseNinguna then
          LActual.Append(LTexto)
        else
          LActual.Append('<span class="').Append(NombresClase[LClase]).Append('">').Append(LTexto).Append('</span>');
        LHayContenido := True;
      end;
    end;
    // El texto que termina en salto de línea no añade una línea vacía; el texto vacío sí tiene una.
    if LHayContenido or (LLineas.Count = 0) then
      Cerrar('');
    Result := LLineas.ToArray;
  finally
    LActual.Free;
    LLineas.Free;
  end;
end;

function ResaltarPascalHtml(const ATexto: string): string;
var
  LLineas: TArray<TLineaHtml>;
  LLinea: TLineaHtml;
  LSalida: TStringBuilder;
begin
  LLineas := ConstruirLineas(ATexto);
  LSalida := TStringBuilder.Create;
  try
    for LLinea in LLineas do
      LSalida.Append(LLinea.Html).Append(LLinea.Terminador);
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

function LineasPascalHtml(const ATexto: string; ALineaActiva: Integer): string;
var
  LLineas: TArray<TLineaHtml>;
  LSalida: TStringBuilder;
  I, LNumero: Integer;
begin
  LLineas := ConstruirLineas(ATexto);
  LSalida := TStringBuilder.Create;
  try
    for I := 0 to Integer(High(LLineas)) do
    begin
      LNumero := I + 1;
      LSalida.Append('<div class="linea');
      if LNumero = ALineaActiva then
        LSalida.Append(' linea-activa');
      LSalida.Append('" id="L').Append(LNumero).Append('"><span class="num">').Append(LNumero)
        .Append('</span><span class="cod">').Append(LLineas[I].Html).Append('</span></div>');
    end;
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

function ResaltarLineaConTerminos(const ALinea: string; const ATerminos: TArray<string>): string;
var
  LClases: TArray<Byte>;
  LMarcas: TArray<Boolean>;
  LMinusculas, LTermino: string;
  LTerminoActual: string;
  LSalida: TStringBuilder;
  N, I, J, K, A, Fin: Integer;
  LClase: Byte;
begin
  N := Length(ALinea);
  LClases := ClasificarCaracteres(ALinea);
  SetLength(LMarcas, N);
  LMinusculas := LowerCase(ALinea);
  // Marca cada carácter que pertenece a alguna coincidencia (también solapadas).
  for LTerminoActual in ATerminos do
  begin
    LTermino := LowerCase(LTerminoActual);
    if LTermino = '' then
      Continue;
    J := PosEx(LTermino, LMinusculas, 1);
    while J > 0 do
    begin
      for K := J to J + Length(LTermino) - 1 do
        LMarcas[K - 1] := True;
      J := PosEx(LTermino, LMinusculas, J + 1);
    end;
  end;

  LSalida := TStringBuilder.Create;
  try
    I := 1;
    while I <= N do
    begin
      // Tramo de la misma clase de sintaxis: un span (o texto sin clase).
      A := I;
      LClase := LClases[I];
      while (I <= N) and (LClases[I] = LClase) do
        Inc(I);
      Fin := I - 1;
      if LClase <> ClaseNinguna then
        LSalida.Append('<span class="').Append(NombresClase[LClase]).Append('">');
      // Dentro del tramo, subtramos marcados y no marcados: un mark nunca sale del span.
      J := A;
      while J <= Fin do
      begin
        K := J;
        if LMarcas[J - 1] then
        begin
          while (K <= Fin) and LMarcas[K - 1] do
            Inc(K);
          LSalida.Append('<mark>').Append(EscaparTexto(Copy(ALinea, J, K - J))).Append('</mark>');
        end
        else
        begin
          while (K <= Fin) and not LMarcas[K - 1] do
            Inc(K);
          LSalida.Append(EscaparTexto(Copy(ALinea, J, K - J)));
        end;
        J := K;
      end;
      if LClase <> ClaseNinguna then
        LSalida.Append('</span>');
    end;
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

end.
