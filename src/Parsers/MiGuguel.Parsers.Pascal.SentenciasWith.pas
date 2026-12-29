// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Parsers.Pascal.SentenciasWith;

// Encuentra las sentencias «with» de un texto en Object Pascal: qué objetos abre cada una, en qué rutina está, hasta qué línea
// llega y cuántas la rodean. Función pura: no toca la base ni el disco. Trabaja sobre el lexer, así que un «with» dentro de un
// comentario o de una cadena no cuenta. No resuelve de quién es cada nombre: para eso haría falta el compilador.
// Límite: las dos ramas de un {$IFDEF} se leen seguidas; si cada una abre su propio begin, el final puede salir largo.

interface

type
  TSentenciaWith = record
    Linea: Integer;
    /// <summary>Última línea de lo que gobierna el with.</summary>
    LineaFin: Integer;
    /// <summary>Lo que hay entre with y do: «Cliente, Factura.Lineas[I]».</summary>
    Objetos: string;
    /// <summary>Cuántos objetos abre. Con más de uno, manda el último que tenga el nombre.</summary>
    Cuantos: Integer;
    /// <summary>1 si no está dentro de otro with; 2 si está dentro de uno; etc.</summary>
    Nivel: Integer;
    /// <summary>La rutina que lo contiene, o vacío fuera de una (el programa principal, initialization).</summary>
    Rutina: string;
    function Lineas: Integer;
    /// <summary>True si un nombre de dentro puede ser de más de un objeto abierto con with.</summary>
    function Mezcla: Boolean;
  end;

  TDetectorWith = class sealed
  public
    /// <summary>Las sentencias with del texto, en el orden en que aparecen.</summary>
    class function Buscar(const ATexto: string): TArray<TSentenciaWith>; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Parsers.Pascal.Lexer;

type
  /// <summary>Recorre los tokens de código (sin comentarios ni directivas) y sabe dónde acaba una sentencia.</summary>
  TRecorrido = record
    Tokens: TArray<TToken>;
    function Ultimo: Integer;
    function Es(AIndice: Integer; const APalabra: string): Boolean;
    function Simbolo(AIndice: Integer; const ASimbolo: string): Boolean;
    function AbreBloque(AIndice: Integer): Boolean;
    function FinDeBloque(AIndice: Integer): Integer;
    function Hasta(AIndice: Integer; const APalabra: string): Integer;
    function FinDeSimple(AIndice: Integer): Integer;
    function FinDeRepeat(AIndice: Integer): Integer;
    function FinDeSentencia(AIndice: Integer): Integer;
  end;

function TSentenciaWith.Lineas: Integer;
begin
  Result := LineaFin - Linea + 1;
end;

function TSentenciaWith.Mezcla: Boolean;
begin
  Result := (Nivel > 1) or (Cuantos > 1);
end;

function TRecorrido.Ultimo: Integer;
begin
  Result := Integer(High(Tokens));
end;

function TRecorrido.Es(AIndice: Integer; const APalabra: string): Boolean;
begin
  Result := (AIndice >= 0) and (AIndice <= Ultimo) and (Tokens[AIndice].Tipo = ttPalabraReservada) and
    SameText(Tokens[AIndice].Texto, APalabra);
end;

function TRecorrido.Simbolo(AIndice: Integer; const ASimbolo: string): Boolean;
begin
  Result := (AIndice >= 0) and (AIndice <= Ultimo) and (Tokens[AIndice].Tipo = ttSimbolo) and
    (Tokens[AIndice].Texto = ASimbolo);
end;

function TRecorrido.AbreBloque(AIndice: Integer): Boolean;
begin
  Result := Es(AIndice, 'begin') or Es(AIndice, 'try') or Es(AIndice, 'case') or Es(AIndice, 'asm');
end;

/// <summary>El end que cierra el bloque que se abre en AIndice, o el último token si no se cierra.</summary>
function TRecorrido.FinDeBloque(AIndice: Integer): Integer;
var
  LAbiertos: Integer;
begin
  LAbiertos := 0;
  for Result := AIndice to Ultimo do
    if AbreBloque(Result) then
      Inc(LAbiertos)
    else if Es(Result, 'end') then
    begin
      Dec(LAbiertos);
      if LAbiertos = 0 then
        Exit;
    end;
  Result := Ultimo;
end;

/// <summary>El primer APalabra (do, then) desde AIndice, fuera de paréntesis, o -1 si antes llega un punto y coma.</summary>
function TRecorrido.Hasta(AIndice: Integer; const APalabra: string): Integer;
var
  LDentro: Integer;
begin
  LDentro := 0;
  Result := AIndice;
  while Result <= Ultimo do
  begin
    if Simbolo(Result, '(') or Simbolo(Result, '[') then
      Inc(LDentro)
    else if Simbolo(Result, ')') or Simbolo(Result, ']') then
      Dec(LDentro)
    else if AbreBloque(Result) then
      // Un método anónimo dentro de la expresión.
      Result := FinDeBloque(Result)
    else if LDentro <= 0 then
    begin
      if Es(Result, APalabra) then
        Exit;
      if Simbolo(Result, ';') then
        Exit(-1);
    end;
    Inc(Result);
  end;
  Result := -1;
end;

/// <summary>El último token de una sentencia sin estructura (una asignación, una llamada...).</summary>
function TRecorrido.FinDeSimple(AIndice: Integer): Integer;
var
  LDentro: Integer;
begin
  LDentro := 0;
  Result := AIndice;
  while Result <= Ultimo do
  begin
    if Simbolo(Result, '(') or Simbolo(Result, '[') then
      Inc(LDentro)
    else if Simbolo(Result, ')') or Simbolo(Result, ']') then
      Dec(LDentro)
    else if AbreBloque(Result) then
      Result := FinDeBloque(Result)
    else if (LDentro <= 0) and (Simbolo(Result, ';') or Es(Result, 'end') or Es(Result, 'else') or Es(Result, 'until') or
      Es(Result, 'except') or Es(Result, 'finally')) then
      Exit(Result - 1);
    Inc(Result);
  end;
  Result := Ultimo;
end;

function TRecorrido.FinDeRepeat(AIndice: Integer): Integer;
var
  I, LAbiertos: Integer;
begin
  LAbiertos := 0;
  for I := AIndice to Ultimo do
    if Es(I, 'repeat') then
      Inc(LAbiertos)
    else if Es(I, 'until') then
    begin
      Dec(LAbiertos);
      if LAbiertos = 0 then
        Exit(FinDeSimple(I + 1));
    end;
  Result := Ultimo;
end;

/// <summary>El último token de la sentencia que empieza en AIndice, sin su punto y coma.</summary>
function TRecorrido.FinDeSentencia(AIndice: Integer): Integer;
var
  LMarca: Integer;
begin
  if AIndice > Ultimo then
    Exit(Ultimo);
  if AbreBloque(AIndice) then
    Exit(FinDeBloque(AIndice));
  if Es(AIndice, 'repeat') then
    Exit(FinDeRepeat(AIndice));
  if Es(AIndice, 'with') or Es(AIndice, 'while') or Es(AIndice, 'for') then
  begin
    LMarca := Hasta(AIndice + 1, 'do');
    if LMarca > 0 then
      Exit(FinDeSentencia(LMarca + 1));
  end
  else if Es(AIndice, 'if') then
  begin
    LMarca := Hasta(AIndice + 1, 'then');
    if LMarca > 0 then
    begin
      Result := FinDeSentencia(LMarca + 1);
      if Es(Result + 1, 'else') then
        Result := FinDeSentencia(Result + 2);
      Exit;
    end;
  end;
  Result := FinDeSimple(AIndice);
end;

/// <summary>El texto entre dos tokens, con espacios solo donde hacen falta para leerlo.</summary>
function TextoDe(const ATokens: TArray<TToken>; ADesde, AHasta: Integer): string;
var
  I: Integer;
  LPalabra, LAnterior: Boolean;
begin
  Result := '';
  LAnterior := False;
  for I := ADesde to AHasta do
  begin
    LPalabra := ATokens[I].Tipo <> ttSimbolo;
    if (Result <> '') and ((LPalabra and (LAnterior or Result.EndsWith(')') or Result.EndsWith(']'))) or Result.EndsWith(',')) then
      Result := Result + ' ';
    Result := Result + ATokens[I].Texto;
    LAnterior := LPalabra;
  end;
end;

function CuantosObjetos(const ARecorrido: TRecorrido; ADesde, AHasta: Integer): Integer;
var
  I, LDentro: Integer;
begin
  Result := 1;
  LDentro := 0;
  for I := ADesde to AHasta do
    if ARecorrido.Simbolo(I, '(') or ARecorrido.Simbolo(I, '[') then
      Inc(LDentro)
    else if ARecorrido.Simbolo(I, ')') or ARecorrido.Simbolo(I, ']') then
      Dec(LDentro)
    else if (LDentro = 0) and ARecorrido.Simbolo(I, ',') then
      Inc(Result);
end;

/// <summary>El nombre que sigue a procedure/function (TClase.Metodo, sin genéricos), o vacío si es un tipo o es anónimo.</summary>
function NombreDeRutina(const ARecorrido: TRecorrido; AIndice: Integer): string;
begin
  Result := '';
  while (AIndice <= ARecorrido.Ultimo) and (ARecorrido.Tokens[AIndice].Tipo = ttIdentificador) do
  begin
    Result := Result + ARecorrido.Tokens[AIndice].Texto;
    Inc(AIndice);
    if ARecorrido.Simbolo(AIndice, '<') then
    begin
      while (AIndice <= ARecorrido.Ultimo) and not ARecorrido.Simbolo(AIndice, '>') do
        Inc(AIndice);
      Inc(AIndice);
    end;
    if not ARecorrido.Simbolo(AIndice, '.') then
      Break;
    Result := Result + '.';
    Inc(AIndice);
  end;
end;

class function TDetectorWith.Buscar(const ATexto: string): TArray<TSentenciaWith>;
var
  LRecorrido: TRecorrido;
  LCodigo: TList<TToken>;
  LToken: TToken;
  LLista: TList<TSentenciaWith>;
  LRutinas: TStack<string>;
  LAbiertos: TStack<Integer>;
  LSentencia: TSentenciaWith;
  LDentro, LHacer, LFin, I: Integer;
  LEnCuerpo: Boolean;
  LNombre: string;
begin
  Result := nil;
  if not ContainsText(ATexto, 'with') then
    Exit;
  LCodigo := TList<TToken>.Create;
  LLista := TList<TSentenciaWith>.Create;
  LRutinas := TStack<string>.Create;
  LAbiertos := TStack<Integer>.Create;
  try
    LEnCuerpo := True;
    for LToken in TLexerPascal.Tokenizar(ATexto) do
      if not (LToken.Tipo in [ttComentario, ttDirectiva]) then
      begin
        LCodigo.Add(LToken);
        // En una unidad, las cabeceras de la interface no abren ninguna rutina.
        if (LCodigo.Count = 1) and SameText(LToken.Texto, 'unit') then
          LEnCuerpo := False;
      end;
    LRecorrido.Tokens := LCodigo.ToArray;
    LDentro := 0;
    for I := 0 to LRecorrido.Ultimo do
    begin
      while (LAbiertos.Count > 0) and (LAbiertos.Peek < I) do
        LAbiertos.Pop;
      if LRecorrido.Es(I, 'implementation') then
        LEnCuerpo := True
      else if LRecorrido.Es(I, 'initialization') or LRecorrido.Es(I, 'finalization') then
        LRutinas.Clear
      else if LDentro = 0 then
      begin
        if LEnCuerpo and (LRecorrido.Es(I, 'procedure') or LRecorrido.Es(I, 'function') or LRecorrido.Es(I, 'constructor') or
          LRecorrido.Es(I, 'destructor')) then
        begin
          LNombre := NombreDeRutina(LRecorrido, I + 1);
          if LNombre <> '' then
            LRutinas.Push(LNombre);
        end
        else if (LRutinas.Count > 0) and LRecorrido.Simbolo(I - 1, ';') and
          MatchText(LRecorrido.Tokens[I].Texto, ['forward', 'external']) then
          // Una cabecera sin cuerpo.
          LRutinas.Pop
        else if LRecorrido.Es(I, 'begin') or LRecorrido.Es(I, 'asm') then
          LDentro := 1;
      end
      else if LRecorrido.AbreBloque(I) then
        Inc(LDentro)
      else if LRecorrido.Es(I, 'end') then
      begin
        Dec(LDentro);
        if (LDentro = 0) and (LRutinas.Count > 0) then
          LRutinas.Pop;
      end;
      if not LRecorrido.Es(I, 'with') then
        Continue;
      LHacer := LRecorrido.Hasta(I + 1, 'do');
      if LHacer <= I + 1 then
        Continue;
      LFin := LRecorrido.FinDeSentencia(LHacer + 1);
      LSentencia.Linea := LRecorrido.Tokens[I].Linea;
      LSentencia.LineaFin := LRecorrido.Tokens[LFin].Linea;
      LSentencia.Objetos := TextoDe(LRecorrido.Tokens, I + 1, LHacer - 1);
      LSentencia.Cuantos := CuantosObjetos(LRecorrido, I + 1, LHacer - 1);
      LSentencia.Nivel := Integer(LAbiertos.Count) + 1;
      LSentencia.Rutina := '';
      if LRutinas.Count > 0 then
        LSentencia.Rutina := LRutinas.Peek;
      LLista.Add(LSentencia);
      LAbiertos.Push(LFin);
    end;
    Result := LLista.ToArray;
  finally
    LAbiertos.Free;
    LRutinas.Free;
    LLista.Free;
    LCodigo.Free;
  end;
end;

end.
