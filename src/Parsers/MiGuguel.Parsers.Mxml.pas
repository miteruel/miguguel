// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Parsers.Mxml;

interface

uses
  MiGuguel.Parsers.Interfaz;

type
  /// <summary>
  /// Analizador de MXML (Flex y Apache Royale). Un .mxml es una clase: se llama como el archivo y su padre es la etiqueta raíz.
  /// El código de sus fx:Script lo lee el analizador de ActionScript, sobre una copia del texto en la que todo lo demás son
  /// espacios, así que los números de línea son los del archivo.
  /// Dependencias: los import, las clases del mismo paquete que nombra el código, los fx:Script source="..." y los componentes
  /// que se usan como etiqueta desde un espacio de nombres de paquete (xmlns:p="com.app.*"). Los de una librería
  /// («library://...») son del SDK y no se siguen. Referencias: además de las del código, los componentes de las etiquetas, los
  /// manejadores (click="guardar()") y los enlaces ({modelo.total}). El id de una etiqueta es una variable de su tipo.
  /// </summary>
  TAnalizadorMxml = class(TInterfacedObject, IAnalizadorArchivo, IAnalizadorConModulo)
  strict private
    FActionScript: IAnalizadorArchivo;
  public
    constructor Create;
    function Extensiones: TArray<string>;
    /// <summary>Sin la ruta no se sabe el nombre de la clase: sale con ClaseSinNombre. CompletarModulo pone el suyo.</summary>
    function Analizar(const ATexto: string): TResultadoAnalisis;
    procedure CompletarModulo(const ARuta, ARaiz: string; var AResultado: TResultadoAnalisis);
  end;

const
  /// <summary>Nombre de la clase de un .mxml analizado sin su ruta.</summary>
  ClaseSinNombre = 'mxml';

implementation

uses
  System.Character,
  System.Generics.Collections,
  System.IOUtils,
  System.Math,
  System.RegularExpressions,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Parsers.ActionScript,
  MiGuguel.Parsers.Lexico;

const
  /// <summary>Marca de la firma del módulo: un .mxml sin ella se vuelve a analizar una vez (ver el motor de indexado).</summary>
  MarcaModuloMxml = 'módulo MXML v1 ';

type
  TAtributo = record
    Nombre: string;
    Valor: string;
    /// <summary>Posición del valor en el texto, sin las comillas.</summary>
    Posicion: Integer;
  end;

  /// <summary>Un componente usado como etiqueta. Paquete vacío: xmlns="*", el paquete raíz.</summary>
  TComponenteMxml = record
    Paquete: string;
    Nombre: string;
  end;

  /// <summary>
  /// Recorre el XML de una pasada, sin exigir que esté bien formado: comentarios, CDATA, etiquetas y sus atributos. Deja en
  /// Codigo el texto con todo lo que no es código en blanco, con las mismas líneas y columnas.
  /// </summary>
  TLectorMxml = class
  strict private
    FTexto: string;
    FCodigo: string;
    FEspacios: TDictionary<string, string>;
    FComponentes: TList<TComponenteMxml>;
    FIncluidos: TList<string>;
    FVariables: string;
    FPadre: string;
    FInterfaces: string;
    FLineaRaiz: Integer;
    FHayRaiz: Boolean;
    procedure Copiar(ADesde, AHasta: Integer);
    procedure CopiarExpresion(ADesde, AHasta: Integer);
    procedure CopiarAtributo(const AAtributo: TAtributo);
    function LeerAtributos(var APosicion: Integer; out ACerrada: Boolean): TArray<TAtributo>;
    procedure Etiqueta(var APosicion: Integer);
    procedure CuerpoDeScript(const ANombre: string; var APosicion: Integer);
    function Buscar(const AQue: string; ADesde: Integer): Integer;
  public
    constructor Create(const ATexto: string);
    destructor Destroy; override;
    procedure Leer;
    property Codigo: string read FCodigo;
    property Componentes: TList<TComponenteMxml> read FComponentes;
    /// <summary>Los archivos de fx:Script source="...", sin ruta ni extensión.</summary>
    property Incluidos: TList<string> read FIncluidos;
    /// <summary>«var id:Tipo;» de cada etiqueta con id.</summary>
    property Variables: string read FVariables;
    /// <summary>La clase de la etiqueta raíz, con su paquete si se sabe.</summary>
    property Padre: string read FPadre;
    property Interfaces: string read FInterfaces;
    property LineaRaiz: Integer read FLineaRaiz;
    property HayRaiz: Boolean read FHayRaiz;
  end;

{ TLectorMxml }

constructor TLectorMxml.Create(const ATexto: string);
var
  I: Integer;
begin
  inherited Create;
  FTexto := ATexto;
  FCodigo := ATexto;
  for I := 1 to Length(FCodigo) do
    if (FCodigo[I] <> #10) and (FCodigo[I] <> #13) then
      FCodigo[I] := ' ';
  FEspacios := TDictionary<string, string>.Create;
  FComponentes := TList<TComponenteMxml>.Create;
  FIncluidos := TList<string>.Create;
  FLineaRaiz := 1;
end;

destructor TLectorMxml.Destroy;
begin
  FIncluidos.Free;
  FComponentes.Free;
  FEspacios.Free;
  inherited;
end;

/// <summary>Posición de AQue desde ADesde, o una más que el final si no está.</summary>
function TLectorMxml.Buscar(const AQue: string; ADesde: Integer): Integer;
begin
  Result := PosEx(AQue, FTexto, ADesde);
  if Result = 0 then
    Result := Length(FTexto) + 1;
end;

procedure TLectorMxml.Copiar(ADesde, AHasta: Integer);
var
  I: Integer;
begin
  for I := ADesde to Min(AHasta, Length(FTexto)) do
    FCodigo[I] := FTexto[I];
end;

/// <summary>
/// Copia una expresión de un atributo. Entre «;», para que no se junte con lo de al lado, y sin llaves ni entidades
/// (&amp;quot;), que no deben mover el ámbito de la clase ni salir como nombres.
/// </summary>
procedure TLectorMxml.CopiarExpresion(ADesde, AHasta: Integer);
var
  LCoincidencia: TMatch;
  LExpresion: string;
  I, LComillas, LParentesis: Integer;
begin
  LExpresion := Copy(FTexto, ADesde, AHasta - ADesde + 1);
  for LCoincidencia in TRegEx.Matches(LExpresion, '&#?\w+;') do
    for I := LCoincidencia.Index to LCoincidencia.Index + LCoincidencia.Length - 1 do
      LExpresion[I] := ' ';
  LComillas := 0;
  LParentesis := 0;
  for I := 1 to Length(LExpresion) do
    case LExpresion[I] of
      '{', '}':
        LExpresion[I] := ' ';
      '''', '"':
        Inc(LComillas);
      '(':
        Inc(LParentesis);
      ')':
        Dec(LParentesis);
    end;
  // Unas comillas o un paréntesis sin pareja no son código (o está a medias): estropearían lo que viene después.
  if Odd(LComillas) or (LParentesis <> 0) or TRegEx.IsMatch(LExpresion, '\b(?:class|interface|import|include)\b') then
    Exit;
  for I := 1 to Length(LExpresion) do
    if (LExpresion[I] <> #13) and (LExpresion[I] <> #10) then
      FCodigo[ADesde + I - 1] := LExpresion[I];
  if ADesde > 1 then
    FCodigo[ADesde - 1] := ';';
  if AHasta < Length(FCodigo) then
    FCodigo[AHasta + 1] := ';';
end;

procedure TLectorMxml.CopiarAtributo(const AAtributo: TAtributo);
var
  LCoincidencia: TMatch;
  LFin: Integer;
begin
  if AAtributo.Valor = '' then
    Exit;
  LFin := AAtributo.Posicion + Length(AAtributo.Valor) - 1;
  // Un manejador: una llamada o una asignación. Si no lo es, lo que lleve entre llaves son enlaces de datos.
  if TRegEx.IsMatch(AAtributo.Valor, '^\s*(?:if\s*\(|(?:[A-Za-z_$][\w$]*\.)*[A-Za-z_$][\w$]*\s*(?:\(.*\)\s*;?\s*$|=[^=]))',
    [roSingleLine]) then
    CopiarExpresion(AAtributo.Posicion, LFin)
  else if Pos('{', AAtributo.Valor) > 0 then
    for LCoincidencia in TRegEx.Matches(AAtributo.Valor, '\{([^{}]+)\}') do
      CopiarExpresion(AAtributo.Posicion + LCoincidencia.Groups[1].Index - 1,
        AAtributo.Posicion + LCoincidencia.Groups[1].Index + LCoincidencia.Groups[1].Length - 2)
  // itemRenderer="com.app.Celda": una clase por su nombre completo.
  else if TRegEx.IsMatch(AAtributo.Valor, '^(?:[a-z_][\w$]*\.)+[A-Z][\w$]*$') then
    CopiarExpresion(AAtributo.Posicion, LFin);
end;

/// <summary>Los atributos de una etiqueta. APosicion queda detrás de su «>». ACerrada: acaba en «/>».</summary>
function TLectorMxml.LeerAtributos(var APosicion: Integer; out ACerrada: Boolean): TArray<TAtributo>;
var
  LAtributo: TAtributo;
  LInicio, LFin, N: Integer;
begin
  Result := nil;
  ACerrada := False;
  N := Length(FTexto);
  while APosicion <= N do
  begin
    if FTexto[APosicion] = '>' then
    begin
      ACerrada := FTexto[APosicion - 1] = '/';
      Inc(APosicion);
      Exit;
    end;
    // Falta el «>» de esta etiqueta: la siguiente empieza aquí.
    if FTexto[APosicion] = '<' then
      Exit;
    if not (FTexto[APosicion].IsLetter or (FTexto[APosicion] = '_')) then
    begin
      Inc(APosicion);
      Continue;
    end;
    LInicio := APosicion;
    while (APosicion <= N) and (FTexto[APosicion].IsLetterOrDigit or CharInSet(FTexto[APosicion], ['_', '-', '.', ':'])) do
      Inc(APosicion);
    LAtributo.Nombre := Copy(FTexto, LInicio, APosicion - LInicio);
    while (APosicion <= N) and FTexto[APosicion].IsWhiteSpace do
      Inc(APosicion);
    if (APosicion > N) or (FTexto[APosicion] <> '=') then
      Continue;
    Inc(APosicion);
    while (APosicion <= N) and FTexto[APosicion].IsWhiteSpace do
      Inc(APosicion);
    if (APosicion > N) or not CharInSet(FTexto[APosicion], ['"', '''']) then
      Continue;
    LFin := Buscar(FTexto[APosicion], APosicion + 1);
    LAtributo.Posicion := APosicion + 1;
    LAtributo.Valor := Copy(FTexto, LAtributo.Posicion, LFin - LAtributo.Posicion);
    Result := Result + [LAtributo];
    APosicion := LFin + 1;
  end;
end;

/// <summary>El contenido de un fx:Script, con o sin CDATA. APosicion queda detrás de su cierre.</summary>
procedure TLectorMxml.CuerpoDeScript(const ANombre: string; var APosicion: Integer);
var
  LCdata, LCierre: Integer;
begin
  LCdata := Buscar('<![CDATA[', APosicion);
  LCierre := Buscar('</' + ANombre, APosicion);
  if LCdata < LCierre then
  begin
    APosicion := Buscar(']]>', LCdata);
    Copiar(LCdata + Length('<![CDATA['), APosicion - 1);
    LCierre := Buscar('</' + ANombre, APosicion);
  end
  else
    Copiar(APosicion, LCierre - 1);
  APosicion := Buscar('>', LCierre) + 1;
end;

procedure TLectorMxml.Etiqueta(var APosicion: Integer);
var
  LInicio, LSeparador, LPosicionLocal: Integer;
  LNombre, LPrefijo, LLocal, LEspacio, LId: string;
  LAtributos: TArray<TAtributo>;
  LAtributo: TAtributo;
  LComponente: TComponenteMxml;
  LCerrada, LConPaquete, LEsClase: Boolean;
begin
  LInicio := APosicion;
  Inc(APosicion);
  while (APosicion <= Length(FTexto)) and
    (FTexto[APosicion].IsLetterOrDigit or CharInSet(FTexto[APosicion], ['_', '-', '.', ':', '$'])) do
    Inc(APosicion);
  LNombre := Copy(FTexto, LInicio + 1, APosicion - LInicio - 1);
  if LNombre = '' then
    Exit;
  LAtributos := LeerAtributos(APosicion, LCerrada);
  LId := '';
  for LAtributo in LAtributos do
    if LAtributo.Nombre = 'xmlns' then
      FEspacios.AddOrSetValue('', LAtributo.Valor)
    else if LAtributo.Nombre.StartsWith('xmlns:') then
      FEspacios.AddOrSetValue(Copy(LAtributo.Nombre, 7, MaxInt), LAtributo.Valor)
    else if LAtributo.Nombre = 'id' then
      LId := Trim(LAtributo.Valor);

  LSeparador := Pos(':', LNombre);
  LPrefijo := Copy(LNombre, 1, LSeparador - 1);
  LLocal := Copy(LNombre, LSeparador + 1, MaxInt);
  LPosicionLocal := LInicio + 1 + LSeparador;

  if (LLocal = 'Script') or (LLocal = 'Style') then
  begin
    for LAtributo in LAtributos do
      if (LLocal = 'Script') and (LAtributo.Nombre = 'source') then
        FIncluidos.Add(ChangeFileExt(ExtractFileName(LAtributo.Valor.Replace('/', '\')), ''));
    if LCerrada then
      Exit;
    if LLocal = 'Script' then
      CuerpoDeScript(LNombre, APosicion)
    else
      APosicion := Buscar('>', Buscar('</' + LNombre, APosicion)) + 1;
    Exit;
  end;

  // xmlns:p="com.app.*" es un paquete; «*», el raíz. Lo demás es la dirección de una librería.
  if not FEspacios.TryGetValue(LPrefijo, LEspacio) then
    LEspacio := '';
  LEspacio := TRegEx.Replace(LEspacio, '\s+', '');
  LConPaquete := (LEspacio = '*') or TRegEx.IsMatch(LEspacio, '^[A-Za-z_$][\w$]*(?:\.[\w$]+)*\.\*$');
  LComponente.Paquete := '';
  if LConPaquete and (LEspacio <> '*') then
    LComponente.Paquete := Copy(LEspacio, 1, Length(LEspacio) - 2);
  LComponente.Nombre := LLocal;
  // <p:columnas> puede ser una propiedad de la etiqueta de fuera: en minúscula solo es una clase si existe su archivo.
  LEsClase := (LLocal <> '') and LLocal[1].IsUpper;

  if not FHayRaiz then
  begin
    FHayRaiz := True;
    LEsClase := True;
    FLineaRaiz := Integer(Length(TLineas.Dividir(Copy(FTexto, 1, LInicio))));
    FPadre := IfThen(LComponente.Paquete = '', '', LComponente.Paquete + '.') + LLocal;
    for LAtributo in LAtributos do
      if LAtributo.Nombre = 'implements' then
        FInterfaces := Trim(LAtributo.Valor);
  end;
  if LConPaquete then
    FComponentes.Add(LComponente);
  if (LEsClase or LConPaquete) and (LPrefijo <> 'fx') and TRegEx.IsMatch(LLocal, '^[A-Za-z_$][\w$]*$') then
  begin
    Copiar(LPosicionLocal, LPosicionLocal + Length(LLocal) - 1);
    FCodigo[LPosicionLocal - 1] := ';';
    if LPosicionLocal + Length(LLocal) <= Length(FCodigo) then
      if not CharInSet(FCodigo[LPosicionLocal + Length(LLocal)], [#10, #13]) then
        FCodigo[LPosicionLocal + Length(LLocal)] := ';';
    if TRegEx.IsMatch(LId, '^[A-Za-z_$][\w$]*$') then
      FVariables := FVariables + ' var ' + LId + ':' + LLocal + ';';
  end;
  for LAtributo in LAtributos do
    if not LAtributo.Nombre.StartsWith('xmlns') then
      CopiarAtributo(LAtributo);
end;

procedure TLectorMxml.Leer;
var
  LPosicion: Integer;
begin
  LPosicion := Buscar('<', 1);
  while LPosicion <= Length(FTexto) do
  begin
    if Copy(FTexto, LPosicion, 4) = '<!--' then
      LPosicion := Buscar('-->', LPosicion + 4)
    else if Copy(FTexto, LPosicion, 9) = '<![CDATA[' then
      LPosicion := Buscar(']]>', LPosicion + 9)
    else if (LPosicion < Length(FTexto)) and CharInSet(FTexto[LPosicion + 1], ['!', '?', '/']) then
      LPosicion := Buscar('>', LPosicion)
    else
      Etiqueta(LPosicion);
    LPosicion := Buscar('<', Max(LPosicion, 1));
  end;
end;

/// <summary>
/// El módulo de un .mxml no está escrito en él: es su carpeta desde la raíz de las fuentes. Se busca un .as en su carpeta o en
/// las de encima y se compara su package con la ruta. Sin ninguno, la raíz es la carpeta src\main\royale, src\main\flex o src.
/// ARaiz: hasta dónde se sube. Devuelve False si no se sabe.
/// </summary>
function BuscarPaquete(const ARuta, ARaiz: string; out APaquete, AFuentes: string): Boolean;
var
  LCarpeta, LActual, LRaiz, LArchivo, LDeclarado: string;
  LCoincidencia: TMatch;

  function PaqueteDesde(const AFuentesPosibles: string): string;
  begin
    Result := Copy(LCarpeta, Length(AFuentesPosibles) + 2, MaxInt).Replace('\', '.');
  end;

begin
  APaquete := '';
  AFuentes := '';
  LCarpeta := ExcludeTrailingPathDelimiter(ExtractFilePath(ARuta));
  LRaiz := ExcludeTrailingPathDelimiter(ARaiz);
  LActual := LCarpeta;
  while (LActual <> '') and TDirectory.Exists(LActual) do
  begin
    for LArchivo in TDirectory.GetFiles(LActual, '*.as') do
    begin
      try
        LCoincidencia := TRegEx.Match(TFile.ReadAllText(LArchivo), '^\s*package\b[ \t]*([\w$.]*)', [roMultiLine]);
      except
        // Un vecino que no se puede leer no impide analizar este: se prueba con el siguiente.
        on E: Exception do
          Continue;
      end;
      if not LCoincidencia.Success then
        Continue;
      LDeclarado := IfThen(LCoincidencia.Groups[1].Value = '', '', '\' + LCoincidencia.Groups[1].Value.Replace('.', '\'));
      if not EndsText(LDeclarado, LActual) then
        Continue;
      AFuentes := Copy(LActual, 1, Length(LActual) - Length(LDeclarado));
      APaquete := PaqueteDesde(AFuentes);
      Exit(True);
    end;
    // No se sale del trabajo. Sin su raíz (o fuera de ella) solo se mira la carpeta del archivo.
    if (LRaiz = '') or SameText(LActual, LRaiz) or not StartsText(LRaiz + '\', LActual) then
      Break;
    LActual := ExcludeTrailingPathDelimiter(ExtractFilePath(LActual));
  end;
  LCoincidencia := TRegEx.Match(LCarpeta + '\', '^(.*?\\src(?:\\main\\(?:royale|flex))?)\\', [roIgnoreCase]);
  Result := LCoincidencia.Success;
  if Result then
  begin
    AFuentes := LCoincidencia.Groups[1].Value;
    APaquete := PaqueteDesde(AFuentes);
  end;
end;

/// <summary>
/// Analiza el texto como la clase AClase. AMascara: las líneas de código que se analizaron, sin la cabecera añadida.
/// AComponentes: lo que se usa como etiqueta, para las dependencias.
/// </summary>
function AnalizarComo(const AActionScript: IAnalizadorArchivo; const ATexto, AClase: string; out AMascara: TArray<string>;
  out AComponentes: TArray<TComponenteMxml>): TResultadoAnalisis;
var
  LLector: TLectorMxml;
  LOriginales: TArray<string>;
  LReferencias: TList<TReferenciaAnalizada>;
  LReferencia: TReferenciaAnalizada;
  LDependencia: TDependenciaAnalizada;
  LCabecera, LIncluido: string;
  I, LTotal, LUltima: Integer;
begin
  LOriginales := TLineas.Dividir(ATexto);
  LTotal := Integer(Length(LOriginales));
  LLector := TLectorMxml.Create(ATexto);
  LReferencias := TList<TReferenciaAnalizada>.Create;
  try
    LLector.Leer;
    AMascara := TLineas.Dividir(LLector.Codigo);
    AComponentes := LLector.Componentes.ToArray;
    // Una línea más, la 0, con lo que en el .mxml no está escrito: la declaración de la clase y las variables de los id.
    LCabecera := 'public class ' + AClase +
      IfThen(LLector.Padre = '', '', ' extends ' + LLector.Padre) +
      IfThen(LLector.Interfaces = '', '', ' implements ' + LLector.Interfaces) + ' {' + LLector.Variables;
    Result := AActionScript.Analizar(LCabecera + #10 + string.Join(#10, AMascara) + #10 + '}');

    LUltima := LTotal;
    while (LUltima > 1) and (Trim(LOriginales[LUltima - 1]) = '') do
      Dec(LUltima);
    for I := 0 to Integer(Length(Result.Simbolos)) - 1 do
    begin
      Result.Simbolos[I].LineaInicio := EnsureRange(Result.Simbolos[I].LineaInicio - 1, 1, Max(1, LTotal));
      Result.Simbolos[I].LineaFin := EnsureRange(Result.Simbolos[I].LineaFin - 1, 1, Max(1, LTotal));
    end;
    if not LLector.HayRaiz then
      Result.Simbolos := nil;
    if (Length(Result.Simbolos) > 0) and (Result.Simbolos[0].Tipo = 'clase') then
    begin
      Result.Simbolos[0].LineaInicio := Min(LLector.LineaRaiz, Max(1, LTotal));
      Result.Simbolos[0].LineaFin := Max(1, LUltima);
    end;

    for LReferencia in Result.Referencias do
      if LReferencia.Linea > 1 then
      begin
        LReferencias.Add(LReferencia);
        LReferencias.List[LReferencias.Count - 1].Linea := LReferencia.Linea - 1;
      end;
    Result.Referencias := LReferencias.ToArray;
    for LIncluido in LLector.Incluidos do
    begin
      LDependencia.Nombre := LIncluido;
      LDependencia.Seccion := 'include';
      Result.Dependencias := Result.Dependencias + [LDependencia];
    end;
    Result.Lineas := TLineas.Construir(LOriginales);
    Result.Fragmentos := TLexicoCodigo.Fragmentos(LOriginales, Result.Simbolos);
  finally
    LReferencias.Free;
    LLector.Free;
  end;
end;

{ TAnalizadorMxml }

constructor TAnalizadorMxml.Create;
begin
  inherited Create;
  FActionScript := TAnalizadorActionScript.Create;
end;

function TAnalizadorMxml.Extensiones: TArray<string>;
begin
  Result := ['mxml'];
end;

function TAnalizadorMxml.Analizar(const ATexto: string): TResultadoAnalisis;
var
  LMascara: TArray<string>;
  LComponentes: TArray<TComponenteMxml>;
begin
  Result := AnalizarComo(FActionScript, ATexto, ClaseSinNombre, LMascara, LComponentes);
end;

procedure TAnalizadorMxml.CompletarModulo(const ARuta, ARaiz: string; var AResultado: TResultadoAnalisis);
var
  LTextos, LMascara: TArray<string>;
  LLineas: TArray<TLineaAnalizada>;
  LComponentes: TArray<TComponenteMxml>;
  LComponente: TComponenteMxml;
  LDependencia: TDependenciaAnalizada;
  LVistos: THashSet<string>;
  LConModulo: IAnalizadorConModulo;
  LClase, LPaquete, LFuentes, LArchivo, LPropio: string;
  I, LUnidad: Integer;
begin
  LClase := ChangeFileExt(ExtractFileName(ARuta), '');
  if LClase = '' then
    Exit;
  SetLength(LTextos, Length(AResultado.Lineas));
  for I := 0 to Integer(Length(LTextos)) - 1 do
    LTextos[I] := AResultado.Lineas[I].Texto;
  AResultado := AnalizarComo(FActionScript, string.Join(#10, LTextos), LClase, LMascara, LComponentes);
  BuscarPaquete(ARuta, ARaiz, LPaquete, LFuentes);

  // Los import con asterisco y las clases del mismo paquete los resuelve el de ActionScript, con el package que aquí falta.
  LLineas := AResultado.Lineas;
  AResultado.Lineas := TLineas.Construir(['package ' + LPaquete] + LMascara);
  Supports(FActionScript, IAnalizadorConModulo, LConModulo);
  LConModulo.CompletarModulo(ARuta, ARaiz, AResultado);
  AResultado.Lineas := LLineas;
  LUnidad := Integer(High(AResultado.Simbolos));
  LPropio := AResultado.Simbolos[LUnidad].Nombre;
  AResultado.Simbolos[LUnidad].Firma := MarcaModuloMxml + LPropio;
  AResultado.Simbolos[LUnidad].LineaFin := Max(1, Integer(Length(LLineas)));

  LVistos := THashSet<string>.Create;
  try
    LVistos.Add(LowerCase(LPropio));
    for LDependencia in AResultado.Dependencias do
      LVistos.Add(LowerCase(LDependencia.Nombre));
    for LComponente in LComponentes do
    begin
      LDependencia.Nombre := IfThen(LComponente.Paquete = '', '', LComponente.Paquete + '.') + LComponente.Nombre;
      LDependencia.Seccion := 'etiqueta';
      if LVistos.Contains(LowerCase(LDependencia.Nombre)) then
        Continue;
      if not LComponente.Nombre[1].IsUpper then
      begin
        // En minúscula: una clase solo si está su archivo; si no, una propiedad de la etiqueta de fuera.
        LArchivo := LFuentes + '\' + LDependencia.Nombre.Replace('.', '\');
        if (LFuentes = '') or not (FileExists(LArchivo + '.as') or FileExists(LArchivo + '.mxml')) then
          Continue;
      end;
      LVistos.Add(LowerCase(LDependencia.Nombre));
      AResultado.Dependencias := AResultado.Dependencias + [LDependencia];
    end;
  finally
    LVistos.Free;
  end;
end;

end.
