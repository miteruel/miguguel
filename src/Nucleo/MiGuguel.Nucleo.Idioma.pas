// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Idioma;

interface

uses
  System.Generics.Collections,
  System.SyncObjs,
  System.SysUtils;

type
  /// <summary>
  /// Traducción de los textos de MiGuguel. El español es la base: el texto en español es la clave, y cada idioma es
  /// un catálogo idioma\&lt;código&gt;.json junto al programa ({"idioma": "en", "nombre": "English", "textos": {...}}).
  /// Un texto sin traducir (o sin catálogo) sale en español. El idioma del proceso lo fija MiGuguel.ini (Idioma); una
  /// petición web puede usar otro solo para su hilo (FijarHilo), y el enrutador lo deja limpio en cada petición.
  /// Los catálogos son de confianza, como las plantillas: la traducción se usa igual que el texto original.
  /// tools\extraer-textos.py saca los textos de Tr/TrF y de las marcas {{t:...}} de las plantillas a los catálogos.
  /// </summary>
  TIdioma = class sealed
  public const
    /// <summary>Idioma de los textos del código: no tiene catálogo.</summary>
    Base = 'es';
    /// <summary>Valor de la clave Idioma que deja elegir a cada petición web por su cabecera Accept-Language.</summary>
    Automatico = 'auto';
    MarcaInicio = '{{t:';
    MarcaFin = '}}';
  strict private
    class var FCerrojo: TCriticalSection;
    class var FCatalogos: TObjectDictionary<string, TDictionary<string, string>>;
    class var FCarpeta: string;
    class var FDefecto: string;
    class var FGeneracion: Integer;
    class function Catalogo(const AIdioma: string): TDictionary<string, string>; static;
    class function Cargar(const AIdioma: string): TDictionary<string, string>; static;
  public
    class constructor Create;
    class destructor Destroy;
    /// <summary>Carpeta de los catálogos: idioma\ junto al ejecutable, salvo que se fije otra (las pruebas).</summary>
    class function Carpeta: string; static;
    class procedure FijarCarpeta(const ACarpeta: string); static;
    /// <summary>Código válido: dos o tres letras minúsculas (es, en, cat). Así nunca forma una ruta fuera de idioma\.</summary>
    class function CodigoValido(const AIdioma: string): Boolean; static;
    /// <summary>Valor válido para la clave Idioma: un código válido o auto.</summary>
    class function ValorClaveValido(const AValor: string): Boolean; static;
    /// <summary>Idioma del proceso (la clave Idioma; con auto, el español). Un valor no válido deja el español.</summary>
    class procedure FijarDefecto(const AIdioma: string); static;
    class function Defecto: string; static;
    /// <summary>Idioma solo para el hilo actual (una petición web). Vacío vuelve al del proceso.</summary>
    class procedure FijarHilo(const AIdioma: string); static;
    /// <summary>Idioma con el que se traduce en este hilo.</summary>
    class function Actual: string; static;
    /// <summary>
    /// AProc envuelto para ejecutarlo en otro hilo con el idioma de este hilo (el de la petición): el idioma de un hilo no
    /// pasa solo a los hilos que crea. Al acabar, el hilo vuelve al idioma del proceso.
    /// </summary>
    class function ConElActual(const AProc: TProc): TProc; static;
    /// <summary>Idiomas que hay: el español y cada catálogo de la carpeta.</summary>
    class function Disponibles: TArray<string>; static;
    /// <summary>¿Hay catálogo para el idioma (o es el español)?</summary>
    class function Disponible(const AIdioma: string): Boolean; static;
    /// <summary>
    /// Primer idioma disponible de una cabecera Accept-Language («en-US,en;q=0.9,es;q=0.8» da en), o vacío si
    /// ninguno lo está. Se sigue el orden de la cabecera, que es el de preferencia en los navegadores.
    /// </summary>
    class function DeCabecera(const AAcceptLanguage: string): string; static;
    /// <summary>ATexto en el idioma AIdioma, o el propio ATexto si no hay traducción.</summary>
    class function Traducir(const ATexto, AIdioma: string): string; overload; static;
    /// <summary>ATexto en el idioma actual del hilo.</summary>
    class function Traducir(const ATexto: string): string; overload; static;
    /// <summary>Cambia cada marca {{t:texto}} de un HTML por su traducción al idioma actual (en español, por el texto).</summary>
    class function TraducirMarcas(const AHtml: string): string; static;
    /// <summary>
    /// Prepara un prompt para el modelo: cambia la marca {idioma} por el nombre en español del idioma actual del hilo
    /// («español», «inglés»...). Los prompts se escriben en español y piden la respuesta «en {idioma}»: el modelo
    /// contesta en el idioma de la petición, y lo que se genera en segundo plano (resúmenes al indexar), en el del
    /// proceso. Un texto sin la marca sale tal cual.
    /// </summary>
    class function ParaModelo(const APrompt: string): string; static;
    /// <summary>
    /// Traduce un texto que se formó en español con uno de AFormatos («Llamada a %s con %d argumentos.») y se guardó así:
    /// reconoce el formato, saca los datos y los pone en la traducción del formato, en el orden de sus marcadores (o en
    /// el que digan, %1:s). Un texto que no casa con ningún formato se traduce entero (TIdioma.Traducir) o sale tal cual.
    /// Los formatos se marcan con TrClave para que tools\extraer-textos.py los recoja.
    /// </summary>
    class function TraducirSegunFormato(const ATexto: string; const AFormatos: array of string): string; static;
    /// <summary>Olvida los catálogos cargados: el siguiente texto los vuelve a leer del disco.</summary>
    class procedure Recargar; static;
    /// <summary>
    /// Los textos traducidos de un idioma, como pares (texto en español, traducción). Es una copia: vacía para el
    /// español o sin catálogo. Para quien tenga que reconocer un texto ya traducido (TErroresMcp.Clasificar).
    /// </summary>
    class function Pares(const AIdioma: string): TArray<TPair<string, string>>; static;
    /// <summary>Cambia cada vez que se olvidan los catálogos (Recargar, FijarCarpeta): quien guarde algo sacado de
    /// Pares sabe así que tiene que rehacerlo.</summary>
    class function Generacion: Integer; static;
    /// <summary>
    /// Un documento en un idioma: su traducción en una subcarpeta con el código del idioma junto al original
    /// (docs\en\MANUAL_USUARIO.md para docs\MANUAL_USUARIO.md) si existe; si no, o en español, o con un código no
    /// válido, el original. Lo usan /manual y el recurso MCP del manual de usuario.
    /// </summary>
    class function ArchivoTraducido(const ARuta, AIdioma: string): string; static;
  end;

/// <summary>Texto traducido al idioma actual. El texto en español es la clave: escribe la frase entera, sin trocearla.</summary>
function Tr(const ATexto: string): string;
/// <summary>
/// Format sobre la traducción: TrF('%d archivos en %s', [N, Ruta]). Si la traducción tiene mal los marcadores, se
/// formatea el texto en español en lugar de fallar.
/// </summary>
function TrF(const ATexto: string; const AArgs: array of const): string;
/// <summary>
/// Marca de un texto que se guarda tal cual, en español, y se traduce al mostrarlo con TIdioma.Traducir: la semilla
/// de una base o un texto que después se reconoce por su valor. Devuelve ATexto sin tocarlo; solo sirve para que
/// tools\extraer-textos.py recoja la clave.
/// </summary>
function TrClave(const ATexto: string): string; inline;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.JSON,
  System.RegularExpressions;

threadvar
  GIdiomaHilo: string;

function Tr(const ATexto: string): string;
begin
  Result := TIdioma.Traducir(ATexto);
end;

function TrF(const ATexto: string; const AArgs: array of const): string;
var
  LTraduccion: string;
begin
  LTraduccion := TIdioma.Traducir(ATexto);
  if LTraduccion <> ATexto then
    try
      Exit(Format(LTraduccion, AArgs));
    except
      on EConvertError do
        ; // Marcadores que no casan con los argumentos: se usa el original.
    end;
  Result := Format(ATexto, AArgs);
end;

function TrClave(const ATexto: string): string;
begin
  Result := ATexto;
end;

class constructor TIdioma.Create;
begin
  FCerrojo := TCriticalSection.Create;
  FCatalogos := TObjectDictionary<string, TDictionary<string, string>>.Create([doOwnsValues]);
  FDefecto := Base;
end;

class destructor TIdioma.Destroy;
begin
  FCatalogos.Free;
  FCerrojo.Free;
end;

class function TIdioma.Carpeta: string;
begin
  if FCarpeta <> '' then
    Result := FCarpeta
  else
    Result := ExtractFilePath(ParamStr(0)) + 'idioma\';
end;

class procedure TIdioma.FijarCarpeta(const ACarpeta: string);
begin
  FCerrojo.Enter;
  try
    FCarpeta := ACarpeta;
    if (FCarpeta <> '') and (FCarpeta[High(FCarpeta)] <> '\') then
      FCarpeta := FCarpeta + '\';
    FCatalogos.Clear;
    Inc(FGeneracion);
  finally
    FCerrojo.Leave;
  end;
end;

class function TIdioma.CodigoValido(const AIdioma: string): Boolean;
var
  LCaracter: Char;
begin
  Result := (Length(AIdioma) >= 2) and (Length(AIdioma) <= 3);
  if Result then
    for LCaracter in AIdioma do
      if not CharInSet(LCaracter, ['a'..'z']) then
        Exit(False);
end;

class function TIdioma.ValorClaveValido(const AValor: string): Boolean;
begin
  Result := (AValor = Automatico) or CodigoValido(AValor);
end;

class procedure TIdioma.FijarDefecto(const AIdioma: string);
var
  LIdioma: string;
begin
  LIdioma := LowerCase(Trim(AIdioma));
  if not CodigoValido(LIdioma) then
    LIdioma := Base;
  FCerrojo.Enter;
  try
    FDefecto := LIdioma;
  finally
    FCerrojo.Leave;
  end;
end;

class function TIdioma.Defecto: string;
begin
  FCerrojo.Enter;
  try
    Result := FDefecto;
  finally
    FCerrojo.Leave;
  end;
end;

class procedure TIdioma.FijarHilo(const AIdioma: string);
begin
  if CodigoValido(AIdioma) then
    GIdiomaHilo := AIdioma
  else
    GIdiomaHilo := '';
end;

class function TIdioma.Actual: string;
begin
  Result := GIdiomaHilo;
  if Result = '' then
    Result := Defecto;
end;

class function TIdioma.ConElActual(const AProc: TProc): TProc;
var
  LIdioma: string;
begin
  LIdioma := GIdiomaHilo;
  Result :=
    procedure
    begin
      FijarHilo(LIdioma);
      try
        AProc();
      finally
        FijarHilo('');
      end;
    end;
end;

class function TIdioma.Disponibles: TArray<string>;
var
  LLista: TList<string>;
  LArchivo, LCodigo: string;
begin
  LLista := TList<string>.Create;
  try
    LLista.Add(Base);
    if TDirectory.Exists(Carpeta) then
      for LArchivo in TDirectory.GetFiles(Carpeta, '*.json') do
      begin
        LCodigo := LowerCase(TPath.GetFileNameWithoutExtension(LArchivo));
        if CodigoValido(LCodigo) and (LCodigo <> Base) and not LLista.Contains(LCodigo) then
          LLista.Add(LCodigo);
      end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TIdioma.Disponible(const AIdioma: string): Boolean;
begin
  Result := (AIdioma = Base) or (CodigoValido(AIdioma) and TFile.Exists(Carpeta + AIdioma + '.json'));
end;

class function TIdioma.DeCabecera(const AAcceptLanguage: string): string;
var
  LParte, LCodigo: string;
  LCorte: Integer;
begin
  Result := '';
  for LParte in AAcceptLanguage.Split([',']) do
  begin
    // «en-US;q=0.9» → en: la parte principal, antes del guion o del punto y coma.
    LCodigo := LowerCase(Trim(LParte));
    LCorte := LCodigo.IndexOfAny(['-', ';', '_']);
    if LCorte >= 0 then
      LCodigo := Copy(LCodigo, 1, LCorte);
    if Disponible(LCodigo) then
      Exit(LCodigo);
  end;
end;

class function TIdioma.Cargar(const AIdioma: string): TDictionary<string, string>;
var
  LRaiz: TJSONValue;
  LTextos: TJSONObject;
  LPar: TJSONPair;
  LRuta: string;
begin
  Result := TDictionary<string, string>.Create;
  try
    LRuta := Carpeta + AIdioma + '.json';
    if not TFile.Exists(LRuta) then
      Exit;
    LRaiz := TJSONObject.ParseJSONValue(TFile.ReadAllText(LRuta, TEncoding.UTF8));
    try
      // Un catálogo roto no rompe la página: sus textos salen en español.
      if (LRaiz is TJSONObject) and (TJSONObject(LRaiz).Values['textos'] is TJSONObject) then
      begin
        LTextos := TJSONObject(TJSONObject(LRaiz).Values['textos']);
        for LPar in LTextos do
          if (LPar.JsonValue is TJSONString) and (LPar.JsonValue.Value <> '') then
            Result.AddOrSetValue(LPar.JsonString.Value, LPar.JsonValue.Value);
      end;
    finally
      LRaiz.Free;
    end;
  except
    Result.Free;
    raise;
  end;
end;

class function TIdioma.Catalogo(const AIdioma: string): TDictionary<string, string>;
begin
  // Se llama con el cerrojo tomado.
  if not FCatalogos.TryGetValue(AIdioma, Result) then
  begin
    try
      Result := Cargar(AIdioma);
    except
      // Un catálogo que no se puede leer cuenta como vacío hasta Recargar: no se reintenta en cada texto.
      Result := TDictionary<string, string>.Create;
    end;
    FCatalogos.Add(AIdioma, Result);
  end;
end;

class function TIdioma.Traducir(const ATexto, AIdioma: string): string;
begin
  Result := ATexto;
  if (AIdioma = Base) or (ATexto = '') or not CodigoValido(AIdioma) then
    Exit;
  FCerrojo.Enter;
  try
    if not Catalogo(AIdioma).TryGetValue(ATexto, Result) then
      Result := ATexto;
  finally
    FCerrojo.Leave;
  end;
end;

class function TIdioma.Traducir(const ATexto: string): string;
begin
  Result := Traducir(ATexto, Actual);
end;

/// <summary>El nombre del idioma en español, como lo escribe un prompt («responde en inglés»). Uno sin nombre conocido
/// va por su código, que los modelos también entienden.</summary>
function NombreParaModelo(const AIdioma: string): string;
begin
  if AIdioma = 'es' then
    Result := 'español'
  else if AIdioma = 'en' then
    Result := 'inglés'
  else if AIdioma = 'fr' then
    Result := 'francés'
  else if AIdioma = 'de' then
    Result := 'alemán'
  else if AIdioma = 'it' then
    Result := 'italiano'
  else if AIdioma = 'pt' then
    Result := 'portugués'
  else if AIdioma = 'ca' then
    Result := 'catalán'
  else
    Result := 'el idioma de código ' + AIdioma;
end;

class function TIdioma.TraducirSegunFormato(const ATexto: string; const AFormatos: array of string): string;
const
  Marcador = '%%|%(\d+:)?-?\d*(\.\d+)?[a-zA-Z]';
var
  LFormato, LPatron, LTraduccion: string;
  LMarca, LCoincidencia, LPosicion: TMatch;
  LDatos: TArray<string>;
  LDesde, LIndice, LSiguiente: Integer;
begin
  for LFormato in AFormatos do
  begin
    // El formato en español como expresión regular: cada marcador, un hueco que se queda con su dato.
    LPatron := '';
    LDesde := 1;
    for LMarca in TRegEx.Matches(LFormato, Marcador) do
    begin
      LPatron := LPatron + TRegEx.Escape(Copy(LFormato, LDesde, LMarca.Index - LDesde));
      if LMarca.Value = '%%' then
        LPatron := LPatron + '%'
      else
        LPatron := LPatron + '([\s\S]*?)';
      LDesde := LMarca.Index + LMarca.Length;
    end;
    LCoincidencia := TRegEx.Match(ATexto, '^' + LPatron + TRegEx.Escape(Copy(LFormato, LDesde, MaxInt)) + '$');
    if not LCoincidencia.Success then
      Continue;
    LTraduccion := Traducir(LFormato);
    if LTraduccion = LFormato then
      Exit(ATexto);
    SetLength(LDatos, LCoincidencia.Groups.Count - 1);
    for LIndice := 1 to LCoincidencia.Groups.Count - 1 do
      LDatos[LIndice - 1] := LCoincidencia.Groups[LIndice].Value;
    // Los datos, en la traducción: por orden, o en la posición que diga el marcador (como Format).
    Result := '';
    LDesde := 1;
    LSiguiente := 0;
    for LMarca in TRegEx.Matches(LTraduccion, Marcador) do
    begin
      Result := Result + Copy(LTraduccion, LDesde, LMarca.Index - LDesde);
      if LMarca.Value = '%%' then
        Result := Result + '%'
      else
      begin
        LPosicion := TRegEx.Match(LMarca.Value, '^%(\d+):');
        if LPosicion.Success then
          LIndice := StrToInt(LPosicion.Groups[1].Value)
        else
          LIndice := LSiguiente;
        // Una traducción que pide más datos de los que hay no se usa: mejor el español que un texto roto.
        if LIndice >= Length(LDatos) then
          Exit(ATexto);
        Result := Result + LDatos[LIndice];
        LSiguiente := LIndice + 1;
      end;
      LDesde := LMarca.Index + LMarca.Length;
    end;
    Exit(Result + Copy(LTraduccion, LDesde, MaxInt));
  end;
  Result := Traducir(ATexto);
end;

class function TIdioma.ArchivoTraducido(const ARuta, AIdioma: string): string;
var
  LTraducido: string;
begin
  Result := ARuta;
  if SameText(AIdioma, Base) or not CodigoValido(AIdioma) then
    Exit;
  LTraducido := TPath.Combine(TPath.Combine(TPath.GetDirectoryName(ARuta), AIdioma.ToLower), TPath.GetFileName(ARuta));
  if TFile.Exists(LTraducido) then
    Result := LTraducido;
end;

class function TIdioma.ParaModelo(const APrompt: string): string;
const
  Marca = '{idioma}';
begin
  if not APrompt.Contains(Marca) then
    Exit(APrompt);
  Result := APrompt.Replace(Marca, NombreParaModelo(Actual));
end;

class function TIdioma.TraducirMarcas(const AHtml: string): string;
var
  LSalida: TStringBuilder;
  LIdioma: string;
  LPos, LInicio, LFin: Integer;
begin
  LInicio := Pos(MarcaInicio, AHtml);
  if LInicio = 0 then
    Exit(AHtml);
  LIdioma := Actual;
  LSalida := TStringBuilder.Create(Length(AHtml));
  try
    LPos := 1;
    while LInicio > 0 do
    begin
      LFin := Pos(MarcaFin, AHtml, LInicio + Length(MarcaInicio));
      if LFin = 0 then
        Break; // Marca sin cerrar: el resto se deja tal cual.
      LSalida.Append(AHtml, LPos - 1, LInicio - LPos);
      LSalida.Append(Traducir(Copy(AHtml, LInicio + Length(MarcaInicio), LFin - LInicio - Length(MarcaInicio)), LIdioma));
      LPos := LFin + Length(MarcaFin);
      LInicio := Pos(MarcaInicio, AHtml, LPos);
    end;
    LSalida.Append(AHtml, LPos - 1, Length(AHtml) - LPos + 1);
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

class procedure TIdioma.Recargar;
begin
  FCerrojo.Enter;
  try
    FCatalogos.Clear;
    Inc(FGeneracion);
  finally
    FCerrojo.Leave;
  end;
end;

class function TIdioma.Pares(const AIdioma: string): TArray<TPair<string, string>>;
begin
  Result := nil;
  if (AIdioma = Base) or not CodigoValido(AIdioma) then
    Exit;
  FCerrojo.Enter;
  try
    Result := Catalogo(AIdioma).ToArray;
  finally
    FCerrojo.Leave;
  end;
end;

class function TIdioma.Generacion: Integer;
begin
  FCerrojo.Enter;
  try
    Result := FGeneracion;
  finally
    FCerrojo.Leave;
  end;
end;

end.
