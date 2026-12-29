// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Parsers.Pascal.Cadena;

// Lo que hay delante del punto de un nombre: en «Memo1.Lines.Add», para Add, la cadena «Memo1.Lines» y el tipo de Memo1 si se
// declara en el archivo. Función pura, sobre el lexer y TTiposCalificador. No sabe de qué tipo es Lines: eso lo dice quien
// conozca TMemo (MiGuguel.Busqueda.AyudaDelphi, con la ayuda de Delphi). Dentro de un with no se responde.

interface

uses
  MiGuguel.Parsers.Pascal.Lexer;

type
  TPasoCadena = record
    /// <summary>Un miembro, o Elemento para los corchetes que piden la propiedad por defecto.</summary>
    Nombre: string;
    /// <summary>Lleva corchetes: «Items[0]».</summary>
    Indice: Boolean;
  end;

  TCadenaPunto = record
    /// <summary>False si no hay punto, si no se entiende o si está dentro de un with.</summary>
    Valida: Boolean;
    /// <summary>La cadena para enseñarla: «Memo1.Lines», «Items[…]».</summary>
    Texto: string;
    /// <summary>
    /// Tipo del principio, en minúsculas y con «&lt;» al final si es genérico. Vacío si el primer nombre no se declara en el
    /// archivo: entonces es el primero de Pasos y puede ser un miembro heredado de Clase o un nombre de otra unidad.
    /// </summary>
    Tipo: string;
    /// <summary>Clase de la rutina que lo contiene, en minúsculas, o vacía.</summary>
    Clase: string;
    Pasos: TArray<TPasoCadena>;
  end;

  /// <summary>Una clase, interfaz o record del archivo.</summary>
  TTipoLocal = record
    Nombre: string;
    /// <summary>Con «&lt;» al final si es genérico; vacío si no lo dice.</summary>
    Antecesor: string;
    EsClase: Boolean;
    /// <summary>Todos los nombres que aparecen en su cuerpo, en minúsculas: sobran, pero no falta ninguno.</summary>
    Nombres: TArray<string>;
  end;

  /// <summary>Qué dice una declaración suelta, como las de la ayuda.</summary>
  TDeclaracionSuelta = record
    /// <summary>Declara un tipo («TFoo = class...»).</summary>
    EsTipo: Boolean;
    Generica: Boolean;
    EsClase: Boolean;
    EsConstructor: Boolean;
    /// <summary>La propiedad lleva índice («Items[Index: Integer]»).</summary>
    Indice: Boolean;
    /// <summary>Es la propiedad por defecto.</summary>
    PorDefecto: Boolean;
    /// <summary>
    /// Tipo del dato o de lo que devuelve la rutina; si es un alias, el tipo al que equivale. Vacío si no tiene o si unas
    /// versiones de la rutina devuelven uno y otras otro.
    /// </summary>
    Tipo: string;
  end;

  TCadenaPascal = class sealed
  public const
    Elemento = '[]';
  public
    /// <summary>
    /// Lo que va delante de ANombre en la línea ALinea; AVez, qué aparición es si hay varias (0, la primera), sin contar
    /// comentarios ni cadenas.
    /// </summary>
    class function Delante(const ATexto, ANombre: string; ALinea, AVez: Integer): TCadenaPunto; static;
    class function TiposDe(const ATexto: string): TArray<TTipoLocal>; static;
    class function LeerDeclaracion(const ATexto: string): TDeclaracionSuelta; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Parsers.Pascal.SentenciasWith,
  MiGuguel.Parsers.Pascal.Tipos;

type
  TCodigo = record
    Tokens: TArray<TToken>;
    function Ultimo: Integer;
    function Palabra(I: Integer; const APalabra: string): Boolean;
    function Simbolo(I: Integer; const ASimbolo: string): Boolean;
    function Nombre(I: Integer): Boolean;
    function Cierre(I: Integer; const AAbre, ACierra: string): Integer;
    function Apertura(I: Integer; const AAbre, ACierra: string): Integer;
  end;

function CodigoDe(const ATexto: string): TCodigo;
var
  LToken: TToken;
  LLista: TList<TToken>;
begin
  LLista := TList<TToken>.Create;
  try
    for LToken in TLexerPascal.Tokenizar(ATexto) do
      if not (LToken.Tipo in [ttComentario, ttDirectiva]) then
        LLista.Add(LToken);
    Result.Tokens := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

function TCodigo.Ultimo: Integer;
begin
  Result := Integer(High(Tokens));
end;

function TCodigo.Palabra(I: Integer; const APalabra: string): Boolean;
begin
  Result := (I >= 0) and (I <= Ultimo) and (Tokens[I].Tipo = ttPalabraReservada) and SameText(Tokens[I].Texto, APalabra);
end;

function TCodigo.Simbolo(I: Integer; const ASimbolo: string): Boolean;
begin
  Result := (I >= 0) and (I <= Ultimo) and (Tokens[I].Tipo = ttSimbolo) and (Tokens[I].Texto = ASimbolo);
end;

function TCodigo.Nombre(I: Integer): Boolean;
begin
  Result := (I >= 0) and (I <= Ultimo) and (Tokens[I].Tipo = ttIdentificador);
end;

/// <summary>El símbolo que cierra el que se abre en I, o Ultimo + 1.</summary>
function TCodigo.Cierre(I: Integer; const AAbre, ACierra: string): Integer;
var
  LNivel: Integer;
begin
  LNivel := 0;
  for Result := I to Ultimo do
    if Simbolo(Result, AAbre) then
      Inc(LNivel)
    else if Simbolo(Result, ACierra) then
    begin
      Dec(LNivel);
      if LNivel = 0 then
        Exit;
    end;
  Result := Ultimo + 1;
end;

/// <summary>El símbolo que abre el que se cierra en I, o -1.</summary>
function TCodigo.Apertura(I: Integer; const AAbre, ACierra: string): Integer;
var
  LNivel: Integer;
begin
  LNivel := 0;
  for Result := I downto 0 do
    if Simbolo(Result, ACierra) then
      Inc(LNivel)
    else if Simbolo(Result, AAbre) then
    begin
      Dec(LNivel);
      if LNivel = 0 then
        Exit;
    end
    else if Simbolo(Result, ';') then
      Break;
  Result := -1;
end;

function EnWith(const ATexto: string; ALinea: Integer): Boolean;
var
  LSentencia: TSentenciaWith;
begin
  for LSentencia in TDetectorWith.Buscar(ATexto) do
    if (ALinea >= LSentencia.Linea) and (ALinea <= LSentencia.LineaFin) then
      Exit(True);
  Result := False;
end;

class function TCadenaPascal.Delante(const ATexto, ANombre: string; ALinea, AVez: Integer): TCadenaPunto;
var
  LCodigo: TCodigo;
  LPaso: TPasoCadena;
  I, J, LAbre: Integer;
  LLlamada, LGenerico: Boolean;
  LSufijo, LTexto, LTipo: string;

  procedure Anteponer(const ANombrePaso: string; AIndice: Boolean);
  begin
    LPaso.Nombre := ANombrePaso;
    LPaso.Indice := AIndice;
    Result.Pasos := [LPaso] + Result.Pasos;
  end;

begin
  Result := Default(TCadenaPunto);
  LCodigo := CodigoDe(ATexto);
  I := 0;
  while I <= LCodigo.Ultimo do
  begin
    if (LCodigo.Tokens[I].Linea = ALinea) and LCodigo.Nombre(I) and SameText(LCodigo.Tokens[I].Texto, ANombre) then
    begin
      if AVez = 0 then
        Break;
      Dec(AVez);
    end;
    Inc(I);
  end;
  if (I > LCodigo.Ultimo) or not LCodigo.Simbolo(I - 1, '.') then
    Exit;

  J := I - 2;
  while True do
  begin
    // Lo que sigue al nombre: argumentos, corchetes o parámetros de un genérico.
    LPaso.Indice := False;
    LLlamada := False;
    LGenerico := False;
    LSufijo := '';
    if LCodigo.Simbolo(J, ']') then
    begin
      LPaso.Indice := True;
      LSufijo := '[…]';
      J := LCodigo.Apertura(J, '[', ']') - 1;
    end;
    if LCodigo.Simbolo(J, ')') then
    begin
      LAbre := LCodigo.Apertura(J, '(', ')');
      if (LAbre >= 0) and not LCodigo.Nombre(LAbre - 1) and not LCodigo.Simbolo(LAbre - 1, '>') then
      begin
        // «(Sender as TButton).»: el tipo está dentro.
        if LPaso.Indice then
          Exit;
        while (J > LAbre) and not LCodigo.Palabra(J, 'as') do
          Dec(J);
        if J = LAbre then
          Exit;
        Result.Tipo := TTiposCalificador.TipoPrincipal(LCodigo.Tokens, J + 1, LCodigo.Cierre(LAbre, '(', ')') - 1, True);
        Result.Texto := '(… as ' + LCodigo.Tokens[J + 1].Texto + ')' + Result.Texto;
        Result.Valida := Result.Tipo <> '';
        Exit;
      end;
      LLlamada := True;
      LSufijo := '(…)' + LSufijo;
      J := LAbre - 1;
    end;
    if LCodigo.Simbolo(J, '>') then
    begin
      LGenerico := True;
      LSufijo := '<…>' + LSufijo;
      J := LCodigo.Apertura(J, '<', '>') - 1;
    end;
    if not LCodigo.Nombre(J) then
      Exit;
    LTexto := LCodigo.Tokens[J].Texto;
    Result.Texto := LTexto + LSufijo + Result.Texto;
    if not LCodigo.Simbolo(J - 1, '.') then
      Break;
    Anteponer(LTexto, LPaso.Indice);
    Result.Texto := '.' + Result.Texto;
    Dec(J, 2);
  end;

  LTipo := TTiposCalificador.Nombres(LCodigo.Tokens)[J];
  if (LTipo = '') or (LTipo = TTiposCalificador.SinTipo) then
    Exit;
  if LTipo.StartsWith(TTiposCalificador.Libre) then
  begin
    Result.Clase := LTipo.Substring(Length(TTiposCalificador.Libre));
    Anteponer(LTexto, LPaso.Indice);
    Result.Valida := not EnWith(ATexto, ALinea);
    Exit;
  end;
  Result.Tipo := LTipo;
  if SameText(LTipo.TrimRight(['<']), LTexto) then
    // Un nombre de tipo: «TFoo.Create» o «TFoo(X)», que lo convierte. No depende de ningún with.
    Result.Valida := (LLlamada or not LPaso.Indice) and (LGenerico = LTipo.EndsWith('<'))
  else
    Result.Valida := not LLlamada and not LGenerico and (SameText(LTexto, 'Self') or not EnWith(ATexto, ALinea));
  if LPaso.Indice then
    Anteponer(Elemento, True);
end;

class function TCadenaPascal.TiposDe(const ATexto: string): TArray<TTipoLocal>;
var
  LCodigo: TCodigo;
  LTipo: TTipoLocal;
  LNombres: TList<string>;
  I, K, LNivel: Integer;

  /// Tras class, interface... en K: False si no abre cuerpo («class;», «class of», «class(TBase);»).
  function AbreCuerpo(AIndice: Integer): Boolean;
  begin
    Inc(AIndice);
    if LCodigo.Simbolo(AIndice, '(') then
      AIndice := LCodigo.Cierre(AIndice, '(', ')') + 1;
    Result := not LCodigo.Simbolo(AIndice, ';') and not LCodigo.Palabra(AIndice, 'of');
  end;

  function EsEstructura(AIndice: Integer): Boolean;
  begin
    Result := LCodigo.Palabra(AIndice, 'class') or LCodigo.Palabra(AIndice, 'interface') or
      LCodigo.Palabra(AIndice, 'record') or LCodigo.Palabra(AIndice, 'object') or LCodigo.Palabra(AIndice, 'dispinterface');
  end;

begin
  Result := nil;
  LCodigo := CodigoDe(ATexto);
  LNombres := TList<string>.Create;
  try
    for I := 1 to LCodigo.Ultimo do
    begin
      if not LCodigo.Simbolo(I, '=') then
        Continue;
      K := I + 1;
      if LCodigo.Palabra(K, 'packed') then
        Inc(K);
      if not EsEstructura(K) or LCodigo.Simbolo(K + 1, ';') or LCodigo.Palabra(K + 1, 'of') then
        Continue;
      LTipo := Default(TTipoLocal);
      LTipo.EsClase := LCodigo.Palabra(K, 'class');
      LNivel := I - 1;
      if LCodigo.Simbolo(LNivel, '>') then
        LNivel := LCodigo.Apertura(LNivel, '<', '>') - 1;
      if not LCodigo.Nombre(LNivel) then
        Continue;
      LTipo.Nombre := LCodigo.Tokens[LNivel].Texto;
      LNivel := Ord(AbreCuerpo(K));
      Inc(K);
      while LCodigo.Nombre(K) and MatchText(LCodigo.Tokens[K].Texto, ['abstract', 'sealed']) do
        Inc(K);
      if LCodigo.Simbolo(K, '(') then
        LTipo.Antecesor := TTiposCalificador.TipoPrincipal(LCodigo.Tokens, K + 1, LCodigo.Cierre(K, '(', ')') - 1, True);
      LNombres.Clear;
      while (LNivel > 0) and (K <= LCodigo.Ultimo) and not LCodigo.Palabra(K, 'implementation') do
      begin
        if LCodigo.Palabra(K, 'end') then
          Dec(LNivel)
        else if LCodigo.Palabra(K, 'record') or (LCodigo.Simbolo(K - 1, '=') and EsEstructura(K) and AbreCuerpo(K)) then
          Inc(LNivel)
        else if LCodigo.Nombre(K) then
          LNombres.Add(LowerCase(LCodigo.Tokens[K].Texto));
        Inc(K);
      end;
      LTipo.Nombres := LNombres.ToArray;
      Result := Result + [LTipo];
    end;
  finally
    LNombres.Free;
  end;
end;

class function TCadenaPascal.LeerDeclaracion(const ATexto: string): TDeclaracionSuelta;
var
  LCodigo: TCodigo;
  I, K, LFin: Integer;
  LVistas: Integer;

  procedure Anotar(ADesde, AHasta: Integer);
  var
    LTipo: string;
  begin
    LTipo := TTiposCalificador.TipoPrincipal(LCodigo.Tokens, ADesde, AHasta, True);
    if (LVistas > 0) and (LTipo <> Result.Tipo) then
      LTipo := '';
    Result.Tipo := LTipo;
    Inc(LVistas);
  end;

begin
  Result := Default(TDeclaracionSuelta);
  LCodigo := CodigoDe(ATexto);
  LVistas := 0;
  I := 0;
  while LCodigo.Palabra(I, 'class') or LCodigo.Palabra(I, 'type') or LCodigo.Palabra(I, 'var') do
    Inc(I);
  if LCodigo.Nombre(I) then
  begin
    K := I + 1;
    if LCodigo.Simbolo(K, '<') then
    begin
      Result.Generica := True;
      K := LCodigo.Cierre(K, '<', '>') + 1;
    end;
    if LCodigo.Simbolo(K, ':') then
      Anotar(K + 1, LCodigo.Ultimo)
    else if LCodigo.Simbolo(K, '=') then
    begin
      Result.EsTipo := True;
      Inc(K);
      Result.EsClase := LCodigo.Palabra(K, 'class') and not LCodigo.Palabra(K + 1, 'of');
      if LCodigo.Palabra(K, 'type') then
        Inc(K);
      if LCodigo.Nombre(K) then
        Anotar(K, LCodigo.Ultimo);
    end;
    Exit;
  end;
  while I <= LCodigo.Ultimo do
  begin
    if LCodigo.Palabra(I, 'constructor') then
      Result.EsConstructor := True;
    if LCodigo.Palabra(I, 'property') or LCodigo.Palabra(I, 'function') then
    begin
      Result.Indice := Result.Indice or LCodigo.Simbolo(I + 2, '[');
      K := I + 2;
      if LCodigo.Simbolo(K, '<') then
        K := LCodigo.Cierre(K, '<', '>') + 1;
      if LCodigo.Simbolo(K, '(') then
        K := LCodigo.Cierre(K, '(', ')') + 1
      else if LCodigo.Simbolo(K, '[') then
        K := LCodigo.Cierre(K, '[', ']') + 1;
      LFin := K;
      while (LFin <= LCodigo.Ultimo) and not LCodigo.Simbolo(LFin, ';') do
        Inc(LFin);
      if LCodigo.Simbolo(K, ':') then
        Anotar(K + 1, LFin - 1);
      I := LFin;
      Result.PorDefecto := Result.PorDefecto or
        (LCodigo.Nombre(I + 1) and SameText(LCodigo.Tokens[I + 1].Texto, 'default') and LCodigo.Simbolo(I + 2, ';'));
    end;
    Inc(I);
  end;
end;

end.
