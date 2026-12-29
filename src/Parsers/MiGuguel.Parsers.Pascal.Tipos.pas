// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Parsers.Pascal.Tipos;

// El tipo de lo que va delante de un punto, para distinguir métodos homónimos sin compilador. En «LBuzon.Leer» la referencia a
// Leer es de la clase de LBuzon; si el índice solo guardara «Leer», contaría como usado cualquier Leer que el archivo vea.
//
// Una pasada por los tokens de una unidad que sigue, de forma aproximada y prudente, dónde se declara cada nombre:
// - los campos y propiedades de las clases y records de la unidad («FBuzon: TBuzon»);
// - las variables globales de la unidad;
// - en cada rutina, sus parámetros, sus variables locales y las variables en línea («var LX: T», «var LX := T.Create»), y
//   Self, que es la clase de la rutina («procedure TFoo.Bar»).
// Un nombre que empieza por T o E y una mayúscula (TFoo.Create, EError.Create) es un tipo. Lo demás queda sin resolver: una
// cadena A.B.C (el tipo de B pediría los miembros de A), with, las rutinas anónimas, los campos heredados de otra unidad.
// Sin resolver no se pierde nada: el recuento de usos hace lo de siempre. Por eso conviene fallar por no saber y no por saber
// mal.

interface

uses
  MiGuguel.Parsers.Interfaz,
  MiGuguel.Parsers.Pascal.Lexer;

type
  TTiposCalificador = class sealed
  public const
    /// <summary>Tipo de las referencias que son partes de un nombre de unidad. Empieza por «:», que no puede ser un tipo.</summary>
    MarcaUnidad = ':unidad';
    /// <summary>En Nombres: declarado en el archivo, con un tipo que no se sabe leer.</summary>
    SinTipo = ':sintipo';
    /// <summary>En Nombres: no se declara en el archivo. Le sigue la clase de la rutina, si la tiene.</summary>
    Libre = ':libre:';
  public
    /// <summary>
    /// Para cada token de ATokens (sin comentarios ni directivas): si es un identificador precedido de «Q.», el tipo de Q en
    /// minúsculas y sin unidad ni genéricos («tbuzon»); si no, o si no se sabe, vacío. Los nombres de unidad (la cabecera unit
    /// o program y las cláusulas uses) llevan MarcaUnidad: «uses A.B.Exportar» no es una llamada a ningún Exportar.
    /// </summary>
    class function Resolver(const ATokens: TArray<TToken>): TArray<string>; overload; static;
    /// <summary>
    /// Lo mismo, y además los campos de las clases y records de la unidad con su tipo, en la misma pasada. Las propiedades,
    /// los parámetros de los métodos y las variables locales no son campos. Un campo cuyo tipo no tiene identificador
    /// principal («F: record ... end», «P: ^TFoo») no sale.
    /// </summary>
    class function Resolver(const ATokens: TArray<TToken>; out ACampos: TArray<TCampoAnalizado>): TArray<string>;
      overload; static;
    /// <summary>El identificador principal de una expresión de tipo: «Unidad.TFoo<TBar>» da «tfoo»; «array of X» o «^X», vacío.</summary>
    class function TipoPrincipal(const ATokens: TArray<TToken>; ADesde, AHasta: Integer): string; overload; static;
    /// <summary>Lo mismo, y con AGenerico termina en «&lt;» si lleva parámetros de tipo: «tfoo&lt;».</summary>
    class function TipoPrincipal(const ATokens: TArray<TToken>; ADesde, AHasta: Integer; AGenerico: Boolean): string;
      overload; static;
    /// <summary>
    /// El tipo de cada nombre suelto (que no va detrás de un punto) dentro de una rutina, como TipoPrincipal con AGenerico,
    /// SinTipo o Libre. No es lo que guarda el índice: además conoce Result, los «on E: Exception» y los métodos anónimos.
    /// </summary>
    class function Nombres(const ATokens: TArray<TToken>): TArray<string>; static;
  end;

implementation

uses
  System.Character,
  System.Generics.Collections,
  System.SysUtils;

function EsPal(const ATokens: TArray<TToken>; I: Integer; const APalabra: string): Boolean;
begin
  Result := (I >= 0) and (I < Length(ATokens)) and (ATokens[I].Tipo = ttPalabraReservada) and
    SameText(ATokens[I].Texto, APalabra);
end;

function EsSim(const ATokens: TArray<TToken>; I: Integer; const ASimbolo: string): Boolean;
begin
  Result := (I >= 0) and (I < Length(ATokens)) and (ATokens[I].Tipo = ttSimbolo) and (ATokens[I].Texto = ASimbolo);
end;

function EsId(const ATokens: TArray<TToken>; I: Integer): Boolean;
begin
  Result := (I >= 0) and (I < Length(ATokens)) and (ATokens[I].Tipo = ttIdentificador);
end;

/// <summary>True si el nombre parece un tipo por convención de Delphi: T o E seguida de mayúscula (TFoo, EError).</summary>
function PareceTipo(const ANombre: string): Boolean;
begin
  Result := (Length(ANombre) >= 2) and CharInSet(ANombre[1], ['T', 'E']) and ANombre[2].IsUpper;
end;

class function TTiposCalificador.TipoPrincipal(const ATokens: TArray<TToken>; ADesde, AHasta: Integer): string;
begin
  Result := TipoPrincipal(ATokens, ADesde, AHasta, False);
end;

class function TTiposCalificador.TipoPrincipal(const ATokens: TArray<TToken>; ADesde, AHasta: Integer;
  AGenerico: Boolean): string;
var
  I: Integer;
begin
  Result := '';
  I := ADesde;
  // Modificadores que no cambian el tipo.
  while (I <= AHasta) and (EsPal(ATokens, I, 'const') or EsPal(ATokens, I, 'var') or EsPal(ATokens, I, 'out')) do
    Inc(I);
  if (I > AHasta) or not EsId(ATokens, I) then
    Exit;
  // Unidad.Tipo: el último nombre de la cadena de puntos, antes de < o del final.
  Result := ATokens[I].Texto;
  while (I + 2 <= AHasta) and EsSim(ATokens, I + 1, '.') and EsId(ATokens, I + 2) do
  begin
    Inc(I, 2);
    Result := ATokens[I].Texto;
  end;
  Result := LowerCase(Result);
  if AGenerico and (I < AHasta) and EsSim(ATokens, I + 1, '<') then
    Result := Result + '<';
end;

type
  /// <summary>Nombres declarados en un ámbito, con su tipo en minúsculas.</summary>
  TAmbito = TDictionary<string, string>;

  TResolvedor = class
  strict private
    FTokens: TArray<TToken>;
    FResultado: TArray<string>;
    FGlobales: TAmbito;
    /// <summary>Campos y propiedades por clase (en minúsculas).</summary>
    FMiembros: TObjectDictionary<string, TAmbito>;
    /// <summary>Tipos declarados en la unidad (en minúsculas).</summary>
    FTiposUnidad: TDictionary<string, Boolean>;
    FLocales: TAmbito;
    FClaseActual: string;
    FCampos: TList<TCampoAnalizado>;
    /// <summary>Para Nombres; el índice va sin ello.</summary>
    FAmpliado: Boolean;
    function Total: Integer;
    /// <summary>Lee «A, B: Tipo» desde I (hasta ; o el cierre AFin) y lo anota en AAmbito. Devuelve el índice del ; o del final.</summary>
    function LeerDeclaracion(I, AFin: Integer; AAmbito: TAmbito): Integer;
    procedure LeerParametros(AAbre: Integer; out ACierra: Integer);
    function BuscarCierre(AAbre: Integer; const AAbreSim, ACierraSim: string): Integer;
    procedure LeerTipos(var I: Integer);
    /// <summary>Apunta en FCampos los campos de la declaración «A, B: Tipo» que empieza en K, del tipo AClase. No avanza.</summary>
    procedure AnotarCampos(K: Integer; const AClase: string);
    procedure LeerSeccionVar(var I: Integer; AAmbito: TAmbito);
    procedure LeerRutina(var I: Integer; AAnidada: Boolean);
    procedure LeerCuerpo(var I: Integer);
    function Declarado(const ANombre: string; out ATipo: string): Boolean;
    function TipoDe(const ANombre, AOriginal: string): string;
    function TipoDeSuelto(I: Integer): string;
    /// <summary>Parámetros y variables del método anónimo que empieza en I; deja I en el último token leído.</summary>
    procedure LeerAnonimo(var I: Integer);
    /// <summary>True si el class/interface de K abre un cuerpo con end: no «class of», ni «class;», ni «class(TBase);».</summary>
    function AbreCuerpo(K: Integer): Boolean;
    procedure Anotar(I: Integer);
  public
    constructor Create(const ATokens: TArray<TToken>; AAmpliado: Boolean = False);
    destructor Destroy; override;
    function Ejecutar: TArray<string>;
    property Campos: TList<TCampoAnalizado> read FCampos;
  end;

constructor TResolvedor.Create(const ATokens: TArray<TToken>; AAmpliado: Boolean);
begin
  inherited Create;
  FAmpliado := AAmpliado;
  FTokens := ATokens;
  SetLength(FResultado, Length(ATokens));
  FGlobales := TAmbito.Create;
  FMiembros := TObjectDictionary<string, TAmbito>.Create([doOwnsValues]);
  FTiposUnidad := TDictionary<string, Boolean>.Create;
  FLocales := TAmbito.Create;
  FCampos := TList<TCampoAnalizado>.Create;
end;

destructor TResolvedor.Destroy;
begin
  FCampos.Free;
  FLocales.Free;
  FTiposUnidad.Free;
  FMiembros.Free;
  FGlobales.Free;
  inherited;
end;

function TResolvedor.Total: Integer;
begin
  Result := Integer(Length(FTokens));
end;

function TResolvedor.BuscarCierre(AAbre: Integer; const AAbreSim, ACierraSim: string): Integer;
var
  LNivel: Integer;
begin
  LNivel := 0;
  Result := AAbre;
  while Result < Total do
  begin
    if EsSim(FTokens, Result, AAbreSim) then
      Inc(LNivel)
    else if EsSim(FTokens, Result, ACierraSim) then
    begin
      Dec(LNivel);
      if LNivel = 0 then
        Exit;
    end;
    Inc(Result);
  end;
end;

function TResolvedor.LeerDeclaracion(I, AFin: Integer; AAmbito: TAmbito): Integer;
var
  LNombres: TList<string>;
  LNombre, LTipo: string;
  J, LInicioTipo: Integer;
begin
  LNombres := TList<string>.Create;
  try
    // A, B, C
    while (I <= AFin) and EsId(FTokens, I) do
    begin
      LNombres.Add(LowerCase(FTokens[I].Texto));
      Inc(I);
      if EsSim(FTokens, I, ',') then
        Inc(I)
      else
        Break;
    end;
    if (LNombres.Count = 0) or not EsSim(FTokens, I, ':') then
    begin
      // No es una declaración: hasta el siguiente ;.
      while (I <= AFin) and not EsSim(FTokens, I, ';') do
        Inc(I);
      Exit(I);
    end;
    Inc(I);
    LInicioTipo := I;
    // El tipo llega hasta ;, = (valor por defecto) o el cierre; los <> de un genérico se saltan enteros.
    J := I;
    while (J <= AFin) and not EsSim(FTokens, J, ';') and not EsSim(FTokens, J, '=') and not EsSim(FTokens, J, ')') do
    begin
      if EsSim(FTokens, J, '<') then
        J := BuscarCierre(J, '<', '>');
      Inc(J);
    end;
    LTipo := TTiposCalificador.TipoPrincipal(FTokens, LInicioTipo, J - 1, FAmpliado);
    for LNombre in LNombres do
      AAmbito.AddOrSetValue(LNombre, LTipo);
    // Lo que quede (un valor por defecto, una directiva como «absolute»), hasta el ;.
    while (J <= AFin) and not EsSim(FTokens, J, ';') do
      Inc(J);
    Result := J;
  finally
    LNombres.Free;
  end;
end;

procedure TResolvedor.LeerParametros(AAbre: Integer; out ACierra: Integer);
var
  I: Integer;
begin
  ACierra := BuscarCierre(AAbre, '(', ')');
  I := AAbre + 1;
  while I < ACierra do
  begin
    while (I < ACierra) and (EsPal(FTokens, I, 'const') or EsPal(FTokens, I, 'var') or EsPal(FTokens, I, 'out') or
      (EsId(FTokens, I) and SameText(FTokens[I].Texto, 'constref'))) do
      Inc(I);
    I := LeerDeclaracion(I, ACierra - 1, FLocales) + 1;
  end;
end;

procedure TResolvedor.LeerSeccionVar(var I: Integer; AAmbito: TAmbito);
begin
  // Tras var (o threadvar): declaraciones hasta la siguiente palabra que abra otra cosa.
  Inc(I);
  while (I < Total) and EsId(FTokens, I) do
    I := LeerDeclaracion(I, Total - 1, AAmbito) + 1;
end;

procedure TResolvedor.AnotarCampos(K: Integer; const AClase: string);
var
  LNombres: TList<Integer>;
  LCampo: TCampoAnalizado;
  LInicio, LFin, LNombre: Integer;
begin
  LNombres := TList<Integer>.Create;
  try
    while EsId(FTokens, K) do
    begin
      LNombres.Add(K);
      Inc(K);
      if EsSim(FTokens, K, ',') then
        Inc(K)
      else
        Break;
    end;
    if (LNombres.Count = 0) or not EsSim(FTokens, K, ':') then
      Exit;
    LInicio := K + 1;
    // El tipo llega hasta ;, = (valor por defecto) o ) (la parte variante de un record); los <> se saltan enteros.
    LFin := LInicio;
    while (LFin < Total) and not EsSim(FTokens, LFin, ';') and not EsSim(FTokens, LFin, '=') and
      not EsSim(FTokens, LFin, ')') do
    begin
      if EsSim(FTokens, LFin, '<') then
        LFin := BuscarCierre(LFin, '<', '>');
      Inc(LFin);
    end;
    Dec(LFin);
    LCampo.Forma := 'directo';
    if EsPal(FTokens, LInicio, 'array') then
    begin
      // «array of T» o «array[0..2] of T»: el tipo es el de los elementos. «array of array of T» no sale.
      LCampo.Forma := 'array';
      while (LInicio <= LFin) and not EsPal(FTokens, LInicio, 'of') do
        Inc(LInicio);
      Inc(LInicio);
    end;
    LCampo.Tipo := TTiposCalificador.TipoPrincipal(FTokens, LInicio, LFin);
    if LCampo.Tipo = '' then
      Exit;
    LCampo.Clase := AClase;
    for LNombre in LNombres do
    begin
      LCampo.Nombre := FTokens[LNombre].Texto;
      LCampo.Linea := FTokens[LNombre].Linea;
      FCampos.Add(LCampo);
    end;
  finally
    LNombres.Free;
  end;
end;

procedure TResolvedor.LeerTipos(var I: Integer);
var
  LNombre, LClase: string;
  K, LNivel: Integer;
  LMiembros: TAmbito;
begin
  // Tras type: «TFoo = class(...) ... end;», «TBar = record ... end;» u otro tipo.
  Inc(I);
  while (I < Total) and EsId(FTokens, I) and (EsSim(FTokens, I + 1, '=') or EsSim(FTokens, I + 1, '<')) do
  begin
    LNombre := LowerCase(FTokens[I].Texto);
    LClase := FTokens[I].Texto;
    FTiposUnidad.AddOrSetValue(LNombre, True);
    K := I + 1;
    if EsSim(FTokens, K, '<') then
      K := BuscarCierre(K, '<', '>') + 1;
    Inc(K);
    if EsPal(FTokens, K, 'packed') then
      Inc(K);
    if (EsPal(FTokens, K, 'class') or EsPal(FTokens, K, 'record') or EsPal(FTokens, K, 'object') or
      EsPal(FTokens, K, 'interface') or EsPal(FTokens, K, 'dispinterface')) and
      not EsPal(FTokens, K + 1, 'of') and not EsSim(FTokens, K + 1, ';') then
    begin
      // Los campos y propiedades de la clase o del record, hasta su end. Los métodos se saltan (sus parámetros no son campos).
      if not FMiembros.TryGetValue(LNombre, LMiembros) then
      begin
        LMiembros := TAmbito.Create;
        FMiembros.Add(LNombre, LMiembros);
      end;
      Inc(K);
      if EsSim(FTokens, K, '(') then
        K := BuscarCierre(K, '(', ')') + 1;
      // «EError = class(Exception);»: una clase completa sin cuerpo, no abre bloque (si no, se tragaría lo que sigue).
      if EsSim(FTokens, K, ';') then
        LNivel := 0
      else
        LNivel := 1;
      while (K < Total) and (LNivel > 0) do
      begin
        // Red de seguridad: un tipo no llega nunca a la implementación; si un end faltara, no se la come.
        if EsPal(FTokens, K, 'implementation') then
          Break;
        if EsPal(FTokens, K, 'end') then
        begin
          Dec(LNivel);
          Inc(K);
          Continue;
        end;
        // Abre bloque: un record (también de un campo: «F: record ... end») o un tipo anidado («TInner = class(...)»). El case
        // de un record variante no tiene end propio: lo cierra el del record.
        if EsPal(FTokens, K, 'record') or ((EsPal(FTokens, K, 'class') or EsPal(FTokens, K, 'interface')) and
          EsSim(FTokens, K - 1, '=') and AbreCuerpo(K)) then
          Inc(LNivel);
        if EsPal(FTokens, K, 'procedure') or EsPal(FTokens, K, 'function') or EsPal(FTokens, K, 'constructor') or
          EsPal(FTokens, K, 'destructor') or EsPal(FTokens, K, 'operator') then
        begin
          // Hasta el ; de la cabecera (los paréntesis se saltan enteros), y sus directivas.
          while (K < Total) and not EsSim(FTokens, K, ';') do
          begin
            if EsSim(FTokens, K, '(') then
              K := BuscarCierre(K, '(', ')');
            Inc(K);
          end;
          Inc(K);
          Continue;
        end;
        if EsPal(FTokens, K, 'property') and EsId(FTokens, K + 1) then
        begin
          // property Nombre[...]: Tipo read ...
          LNombre := LowerCase(FTokens[K + 1].Texto);
          Inc(K, 2);
          if EsSim(FTokens, K, '[') then
            K := BuscarCierre(K, '[', ']') + 1;
          if EsSim(FTokens, K, ':') then
            LMiembros.AddOrSetValue(LNombre, TTiposCalificador.TipoPrincipal(FTokens, K + 1, K + 6, FAmpliado));
          while (K < Total) and not EsSim(FTokens, K, ';') do
            Inc(K);
          Inc(K);
          Continue;
        end;
        if EsId(FTokens, K) and (EsSim(FTokens, K + 1, ':') or EsSim(FTokens, K + 1, ',')) then
        begin
          // Los campos de un tipo anidado cuentan como del tipo de fuera, igual que sus miembros.
          AnotarCampos(K, LClase);
          K := LeerDeclaracion(K, Total - 1, LMiembros) + 1;
          Continue;
        end;
        Inc(K);
      end;
      I := K;
      // Tras el end viene el ; del tipo.
      if EsSim(FTokens, I, ';') then
        Inc(I);
      Continue;
    end;
    // Otro tipo (alias, enumerado, conjunto, «class of», puntero...): hasta su ;.
    while (K < Total) and not EsSim(FTokens, K, ';') do
    begin
      if EsSim(FTokens, K, '(') then
        K := BuscarCierre(K, '(', ')');
      Inc(K);
    end;
    I := K + 1;
  end;
end;

function TResolvedor.AbreCuerpo(K: Integer): Boolean;
begin
  if EsPal(FTokens, K + 1, 'of') or EsSim(FTokens, K + 1, ';') then
    Exit(False);
  if EsSim(FTokens, K + 1, '(') then
    Exit(not EsSim(FTokens, BuscarCierre(K + 1, '(', ')') + 1, ';'));
  Result := True;
end;

function TResolvedor.Declarado(const ANombre: string; out ATipo: string): Boolean;
var
  LMiembros: TAmbito;
begin
  Result := FLocales.TryGetValue(ANombre, ATipo) or
    ((FClaseActual <> '') and FMiembros.TryGetValue(FClaseActual, LMiembros) and LMiembros.TryGetValue(ANombre, ATipo)) or
    FGlobales.TryGetValue(ANombre, ATipo);
end;

function TResolvedor.TipoDeSuelto(I: Integer): string;
var
  LNombre: string;
begin
  LNombre := LowerCase(FTokens[I].Texto);
  if LNombre = 'self' then
    Result := FClaseActual
  else if Declarado(LNombre, Result) then
  begin
    if Result = '' then
      Result := TTiposCalificador.SinTipo;
  end
  else if FTiposUnidad.ContainsKey(LNombre) or PareceTipo(FTokens[I].Texto) then
  begin
    Result := LNombre;
    if EsSim(FTokens, I + 1, '<') then
      Result := Result + '<';
  end
  else
    Result := TTiposCalificador.Libre + FClaseActual;
end;

procedure TResolvedor.LeerAnonimo(var I: Integer);
var
  K: Integer;
begin
  if EsSim(FTokens, I + 1, '(') then
  begin
    LeerParametros(I + 1, K);
    I := K;
  end;
  // Lo que devuelve y, quizá, sus variables.
  K := I + 1;
  while (K < Total) and (EsSim(FTokens, K, ':') or EsSim(FTokens, K, '.') or EsId(FTokens, K)) do
    Inc(K);
  if EsPal(FTokens, K, 'var') then
  begin
    LeerSeccionVar(K, FLocales);
    I := K - 1;
  end;
end;

function TResolvedor.TipoDe(const ANombre, AOriginal: string): string;
begin
  Result := '';
  if ANombre = 'self' then
    Exit(FClaseActual);
  if Declarado(ANombre, Result) then
    Exit;
  if FTiposUnidad.ContainsKey(ANombre) or PareceTipo(AOriginal) then
    Exit(ANombre);
  Result := '';
end;

procedure TResolvedor.Anotar(I: Integer);
begin
  if FAmpliado then
  begin
    if EsId(FTokens, I) and not EsSim(FTokens, I - 1, '.') then
      FResultado[I] := TipoDeSuelto(I);
    Exit;
  end;
  // «Q.Nombre»: el tipo de Q. Solo el calificador inmediato y solo si Q es un nombre suelto (no el final de otra cadena).
  if EsId(FTokens, I) and EsSim(FTokens, I - 1, '.') and EsId(FTokens, I - 2) and not EsSim(FTokens, I - 3, '.') then
    FResultado[I] := TipoDe(LowerCase(FTokens[I - 2].Texto), FTokens[I - 2].Texto)
  else if EsId(FTokens, I) and EsSim(FTokens, I - 1, '.') and EsPal(FTokens, I - 2, 'inherited') then
    FResultado[I] := '';
end;

procedure TResolvedor.LeerCuerpo(var I: Integer);
var
  LNivel, K: Integer;
  LNombre, LTipo: string;
begin
  // Desde el begin de la rutina hasta su end: begin/case/try/asm abren, end cierra.
  LNivel := 0;
  while I < Total do
  begin
    if EsPal(FTokens, I, 'begin') or EsPal(FTokens, I, 'case') or EsPal(FTokens, I, 'try') or EsPal(FTokens, I, 'asm') then
      Inc(LNivel)
    else if EsPal(FTokens, I, 'end') then
    begin
      Dec(LNivel);
      if LNivel <= 0 then
      begin
        Inc(I);
        Exit;
      end;
    end
    else if EsPal(FTokens, I, 'var') and EsId(FTokens, I + 1) then
    begin
      // Variable en línea: «var LX: T := ...» o «var LX := T.Create(...)» / «var LX := T(...)».
      LNombre := LowerCase(FTokens[I + 1].Texto);
      if EsSim(FTokens, I + 2, ':') then
      begin
        K := I + 3;
        while (K < Total) and not EsSim(FTokens, K, ':=') and not EsSim(FTokens, K, ';') do
          Inc(K);
        FLocales.AddOrSetValue(LNombre, TTiposCalificador.TipoPrincipal(FTokens, I + 3, K - 1, FAmpliado));
      end
      else if EsSim(FTokens, I + 2, ':=') and EsId(FTokens, I + 3) and PareceTipo(FTokens[I + 3].Texto) and
        (EsSim(FTokens, I + 4, '.') or EsSim(FTokens, I + 4, '(') or EsSim(FTokens, I + 4, '<')) then
      begin
        LTipo := LowerCase(FTokens[I + 3].Texto);
        if FAmpliado and EsSim(FTokens, I + 4, '<') then
          LTipo := LTipo + '<';
        FLocales.AddOrSetValue(LNombre, LTipo);
      end
      else if FAmpliado then
        FLocales.AddOrSetValue(LNombre, '');
    end
    else if FAmpliado and (EsPal(FTokens, I, 'procedure') or EsPal(FTokens, I, 'function')) then
      LeerAnonimo(I)
    else if FAmpliado and EsId(FTokens, I) and SameText(FTokens[I].Texto, 'on') and EsId(FTokens, I + 1) and
      EsSim(FTokens, I + 2, ':') then
    begin
      K := I + 3;
      while (K < Total) and not EsPal(FTokens, K, 'do') do
        Inc(K);
      FLocales.AddOrSetValue(LowerCase(FTokens[I + 1].Texto), TTiposCalificador.TipoPrincipal(FTokens, I + 3, K - 1, True));
    end;
    Anotar(I);
    Inc(I);
  end;
end;

procedure TResolvedor.LeerRutina(var I: Integer; AAnidada: Boolean);
var
  K, LCierre, LUltimo: Integer;
  LDevuelve: string;
begin
  // procedure|function|constructor|destructor [Clase.]Nombre[(params)][: Tipo]; directivas; [var/const/type...] begin ... end;
  // Una rutina anidada comparte el ámbito y la clase de la de fuera (aproximación prudente: sus nombres se suman).
  if not AAnidada then
  begin
    FLocales.Clear;
    FClaseActual := '';
  end;
  K := I + 1;
  LUltimo := -1;
  // El nombre, quizá calificado: la clase es lo que hay antes del último punto (sin genéricos).
  while EsId(FTokens, K) do
  begin
    if (LUltimo >= 0) and not AAnidada then
      FClaseActual := LowerCase(FTokens[LUltimo].Texto);
    LUltimo := K;
    Inc(K);
    if EsSim(FTokens, K, '<') then
      K := BuscarCierre(K, '<', '>') + 1;
    if EsSim(FTokens, K, '.') then
      Inc(K)
    else
      Break;
  end;
  if EsSim(FTokens, K, '(') then
  begin
    LeerParametros(K, LCierre);
    K := LCierre + 1;
  end;
  LDevuelve := '';
  if FAmpliado and EsSim(FTokens, K, ':') then
    LDevuelve := TTiposCalificador.TipoPrincipal(FTokens, K + 1, K + 6, True);
  // Tipo de retorno y directivas, hasta el ; de la cabecera.
  while (K < Total) and not EsSim(FTokens, K, ';') do
    Inc(K);
  Inc(K);
  // Una declaración sin cuerpo (forward, external, en la interface) acaba aquí: lo que sigue no es suyo.
  while (K < Total) and EsId(FTokens, K) and (EsSim(FTokens, K + 1, ';') or EsId(FTokens, K + 1)) and
    not EsPal(FTokens, K, 'begin') do
  begin
    // Directivas sueltas: «overload; virtual; stdcall;».
    if SameText(FTokens[K].Texto, 'forward') or SameText(FTokens[K].Texto, 'external') then
    begin
      I := K;
      Exit;
    end;
    while (K < Total) and not EsSim(FTokens, K, ';') do
      Inc(K);
    Inc(K);
  end;
  // Secciones locales hasta el begin. Las rutinas anidadas comparten el ámbito (aproximación prudente).
  while K < Total do
  begin
    if EsPal(FTokens, K, 'var') or EsPal(FTokens, K, 'threadvar') then
      LeerSeccionVar(K, FLocales)
    else if EsPal(FTokens, K, 'procedure') or EsPal(FTokens, K, 'function') then
      LeerRutina(K, True)
    else if EsPal(FTokens, K, 'begin') or EsPal(FTokens, K, 'asm') then
    begin
      // Aquí, y no en la cabecera: una rutina anidada ya ha dejado el suyo.
      if FAmpliado then
        FLocales.AddOrSetValue('result', LDevuelve);
      LeerCuerpo(K);
      Break;
    end
    else if EsPal(FTokens, K, 'implementation') or EsPal(FTokens, K, 'interface') then
      Break
    else
    begin
      Anotar(K);
      Inc(K);
    end;
  end;
  I := K;
end;

function TResolvedor.Ejecutar: TArray<string>;
var
  I: Integer;
  LEnImplementacion: Boolean;
begin
  I := 0;
  LEnImplementacion := False;
  while I < Total do
  begin
    if EsPal(FTokens, I, 'implementation') then
      LEnImplementacion := True;
    // La cabecera (unit, program, library) y las cláusulas uses: nombres de unidad, no usos de nada que se llame igual.
    if EsPal(FTokens, I, 'uses') or EsPal(FTokens, I, 'unit') or EsPal(FTokens, I, 'program') or EsPal(FTokens, I, 'library') then
    begin
      Inc(I);
      while (I < Total) and not EsSim(FTokens, I, ';') do
      begin
        if EsId(FTokens, I) then
          FResultado[I] := TTiposCalificador.MarcaUnidad;
        Inc(I);
      end;
      Continue;
    end;
    if EsPal(FTokens, I, 'type') then
    begin
      LeerTipos(I);
      Continue;
    end;
    if (EsPal(FTokens, I, 'var') or EsPal(FTokens, I, 'threadvar')) then
    begin
      LeerSeccionVar(I, FGlobales);
      Continue;
    end;
    if LEnImplementacion and (EsPal(FTokens, I, 'procedure') or EsPal(FTokens, I, 'function') or
      EsPal(FTokens, I, 'constructor') or EsPal(FTokens, I, 'destructor')) then
    begin
      LeerRutina(I, False);
      FLocales.Clear;
      FClaseActual := '';
      Continue;
    end;
    // El cuerpo del programa (.dpr) y las secciones initialization/finalization: sin rutina ni clase.
    Anotar(I);
    Inc(I);
  end;
  Result := FResultado;
end;

class function TTiposCalificador.Nombres(const ATokens: TArray<TToken>): TArray<string>;
var
  LResolvedor: TResolvedor;
begin
  LResolvedor := TResolvedor.Create(ATokens, True);
  try
    Result := LResolvedor.Ejecutar;
  finally
    LResolvedor.Free;
  end;
end;

class function TTiposCalificador.Resolver(const ATokens: TArray<TToken>): TArray<string>;
var
  LCampos: TArray<TCampoAnalizado>;
begin
  Result := Resolver(ATokens, LCampos);
end;

class function TTiposCalificador.Resolver(const ATokens: TArray<TToken>;
  out ACampos: TArray<TCampoAnalizado>): TArray<string>;
var
  LResolvedor: TResolvedor;
begin
  LResolvedor := TResolvedor.Create(ATokens);
  try
    Result := LResolvedor.Ejecutar;
    ACampos := LResolvedor.Campos.ToArray;
  finally
    LResolvedor.Free;
  end;
end;

end.
