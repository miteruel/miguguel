// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Parsers.Pascal.Lexer;

interface

type
  TTipoToken = (ttIdentificador, ttPalabraReservada, ttNumero, ttCadena, ttComentario, ttDirectiva, ttSimbolo);

  TToken = record
    Tipo: TTipoToken;
    Texto: string;
    Linea: Integer;
  end;

  /// <summary>
  /// Lexer de Object Pascal. Devuelve todos los tokens, también comentarios, directivas y cadenas,
  /// porque el indexado cubre todo el texto. El analizador filtra lo que no es código.
  /// </summary>
  TLexerPascal = class sealed
  public
    class function Tokenizar(const ATexto: string): TArray<TToken>; static;
    class function EsPalabraReservada(const APalabra: string): Boolean; static;
  end;

implementation

uses
  System.Character,
  System.Generics.Collections,
  System.Math,
  System.StrUtils,
  System.SysUtils;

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

class function TLexerPascal.EsPalabraReservada(const APalabra: string): Boolean;
begin
  Result := MatchText(APalabra, [
    'and', 'array', 'as', 'asm', 'begin', 'case', 'class', 'const', 'constructor',
    'destructor', 'dispinterface', 'div', 'do', 'downto', 'else', 'end', 'except',
    'exports', 'finalization', 'finally', 'for', 'function', 'goto', 'if',
    'implementation', 'in', 'inherited', 'initialization', 'inline', 'interface',
    'is', 'label', 'library', 'mod', 'nil', 'not', 'object', 'of', 'or', 'packed',
    'procedure', 'program', 'property', 'raise', 'record', 'repeat', 'resourcestring',
    'set', 'shl', 'shr', 'then', 'threadvar', 'to', 'try', 'type', 'unit', 'until',
    'uses', 'var', 'while', 'with', 'xor']);
end;

class function TLexerPascal.Tokenizar(const ATexto: string): TArray<TToken>;
var
  LTokens: TList<TToken>;
  S: string;
  N, I, J, K, Linea, LineaInicio, Fin: Integer;
  C: Char;
  Token: TToken;
  Tipo: TTipoToken;

  function Siguiente(APos: Integer): Char;
  begin
    if APos <= N then
      Result := S[APos]
    else
      Result := #0;
  end;

  // Cadena multilínea (Delphi 10.6+): ''' seguido solo de blancos hasta el fin de la línea.
  function EsAperturaMultilinea(APos: Integer): Boolean;
  var
    K: Integer;
  begin
    Result := (Siguiente(APos) = '''') and (Siguiente(APos + 1) = '''') and (Siguiente(APos + 2) = '''');
    if not Result then
      Exit;
    K := APos + 3;
    while CharInSet(Siguiente(K), [' ', #9]) do
      Inc(K);
    Result := CharInSet(Siguiente(K), [#0, #10, #13]);
  end;

  procedure Agregar(ATipo: TTipoToken; AInicio, AFin, ALinea: Integer);
  begin
    Token.Tipo := ATipo;
    Token.Texto := Copy(S, AInicio, AFin - AInicio + 1);
    Token.Linea := ALinea;
    LTokens.Add(Token);
  end;

begin
  S := ATexto;
  N := Length(S);
  LTokens := TList<TToken>.Create;
  try
    I := 1;
    Linea := 1;
    while I <= N do
    begin
      C := S[I];

      if C = #10 then
      begin
        Inc(Linea);
        Inc(I);
      end
      else if C = #13 then
      begin
        // CRLF cuenta una línea: el LF lo contará la siguiente vuelta.
        if Siguiente(I + 1) <> #10 then
          Inc(Linea);
        Inc(I);
      end
      else if C <= ' ' then
        Inc(I)
      else if (C = '/') and (Siguiente(I + 1) = '/') then
      begin
        J := I;
        while (J <= N) and (S[J] <> #10) and (S[J] <> #13) do
          Inc(J);
        Agregar(ttComentario, I, J - 1, Linea);
        I := J;
      end
      else if C = '{' then
      begin
        // En Pascal '{ }' no anida: termina en la primera '}'.
        LineaInicio := Linea;
        J := I + 1;
        while (J <= N) and (S[J] <> '}') do
        begin
          if S[J] = #10 then
            Inc(Linea);
          Inc(J);
        end;
        if Siguiente(I + 1) = '$' then
          Tipo := ttDirectiva
        else
          Tipo := ttComentario;
        Agregar(Tipo, I, Min(J, N), LineaInicio);
        I := J + 1;
      end
      else if (C = '(') and (Siguiente(I + 1) = '*') then
      begin
        // '(* *)' tampoco anida; con '$' justo después es una directiva.
        LineaInicio := Linea;
        J := I + 2;
        while (J < N) and not ((S[J] = '*') and (S[J + 1] = ')')) do
        begin
          if S[J] = #10 then
            Inc(Linea);
          Inc(J);
        end;
        Fin := Min(J + 1, N);
        if Siguiente(I + 2) = '$' then
          Tipo := ttDirectiva
        else
          Tipo := ttComentario;
        Agregar(Tipo, I, Fin, LineaInicio);
        I := Fin + 1;
      end
      else if (C = '''') and EsAperturaMultilinea(I) then
      begin
        // Termina en la línea que empieza (tras blancos) con '''. Dentro vale todo: comillas sueltas, llaves y comentarios.
        // Si no se reconoce, las llaves y comillas del contenido se leen como código y desplazan lo que viene después.
        LineaInicio := Linea;
        J := I + 3;
        Fin := N;
        while (J <= N) and (S[J] <> #10) do
          Inc(J);
        while J <= N do
        begin
          Inc(Linea);
          Inc(J);
          K := J;
          while CharInSet(Siguiente(K), [' ', #9]) do
            Inc(K);
          if (Siguiente(K) = '''') and (Siguiente(K + 1) = '''') and (Siguiente(K + 2) = '''') then
          begin
            Fin := K + 2;
            Break;
          end;
          while (J <= N) and (S[J] <> #10) do
            Inc(J);
        end;
        Agregar(ttCadena, I, Fin, LineaInicio);
        I := Fin + 1;
      end
      else if C = '''' then
      begin
        // Cadena: '' dentro de la cadena es una comilla escapada.
        LineaInicio := Linea;
        J := I + 1;
        while J <= N do
        begin
          if S[J] = '''' then
          begin
            if Siguiente(J + 1) = '''' then
              Inc(J, 2)
            else
              Break;
          end
          else
          begin
            if S[J] = #10 then
              Inc(Linea);
            Inc(J);
          end;
        end;
        Fin := Min(J, N);
        Agregar(ttCadena, I, Fin, LineaInicio);
        I := Fin + 1;
      end
      else if C = '#' then
      begin
        // Carácter literal: #13, #$0D.
        J := I + 1;
        if Siguiente(J) = '$' then
        begin
          Inc(J);
          while (J <= N) and EsHexadecimal(S[J]) do
            Inc(J);
        end
        else
          while (J <= N) and CharInSet(S[J], ['0'..'9']) do
            Inc(J);
        Agregar(ttCadena, I, J - 1, Linea);
        I := J;
      end
      else if (C = '&') and EsLetraIdentificador(Siguiente(I + 1)) then
      begin
        // Identificador escapado: &begin no es palabra reservada.
        J := I + 1;
        while (J <= N) and EsCaracterIdentificador(S[J]) do
          Inc(J);
        Agregar(ttIdentificador, I, J - 1, Linea);
        I := J;
      end
      else if EsLetraIdentificador(C) then
      begin
        J := I;
        while (J <= N) and EsCaracterIdentificador(S[J]) do
          Inc(J);
        if EsPalabraReservada(Copy(S, I, J - I)) then
          Tipo := ttPalabraReservada
        else
          Tipo := ttIdentificador;
        Agregar(Tipo, I, J - 1, Linea);
        I := J;
      end
      else if CharInSet(C, ['0'..'9']) or ((C = '$') and EsHexadecimal(Siguiente(I + 1))) then
      begin
        J := I + 1;
        while J <= N do
        begin
          if CharInSet(S[J], ['0'..'9', 'A'..'F', 'a'..'f', '$', '_']) then
            Inc(J)
          else if (S[J] = '.') and CharInSet(Siguiente(J + 1), ['0'..'9']) then
            Inc(J)
          else
            Break;
        end;
        Agregar(ttNumero, I, J - 1, Linea);
        I := J;
      end
      else
      begin
        // Operadores de dos caracteres; el resto, de uno.
        if (I < N) and MatchStr(Copy(S, I, 2), [':=', '<=', '>=', '<>', '..', '**']) then
        begin
          Agregar(ttSimbolo, I, I + 1, Linea);
          Inc(I, 2);
        end
        else
        begin
          Agregar(ttSimbolo, I, I, Linea);
          Inc(I);
        end;
      end;
    end;
    Result := LTokens.ToArray;
  finally
    LTokens.Free;
  end;
end;

end.
