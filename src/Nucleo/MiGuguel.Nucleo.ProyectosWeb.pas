// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.ProyectosWeb;

// Proyectos Pascal publicados en GitHub: qué se pide a su API, cómo se lee lo que responde y qué se saca del zip de un
// proyecto. Lo que llega de fuera no es de fiar: del zip solo salen archivos de texto que se indexan, dentro del destino,
// y nada de ello se ejecuta. No abre la red (eso es MiGuguel.Busqueda.ProyectosWeb).

interface

uses
  System.SysUtils;

type
  EProyectosWeb = class(Exception);

  TProyectoWeb = record
    /// <summary>dueño/repositorio.</summary>
    Nombre: string;
    Descripcion: string;
    /// <summary>Identificador SPDX, o vacío si GitHub no reconoce ninguna.</summary>
    Licencia: string;
    /// <summary>Fecha del último cambio, aaaa-mm-dd.</summary>
    Cambio: string;
    Estrellas: Integer;
    /// <summary>Tamaño del repositorio con toda su historia, en KB: lo que se baja suele ser menos.</summary>
    TamanoKB: Int64;
    Archivado: Boolean;
    function Url: string;
  end;

  TOrdenProyectos = (opRelevancia, opEstrellas, opRecientes);

  TProyectosWeb = class sealed
  public const
    PorPagina = 20;
    /// <summary>GitHub no enseña más de 1000 resultados de una búsqueda.</summary>
    MaximoResultados = 1000;
    MaximoTexto = 200;
    MaximoPorArchivo = 20 * 1024 * 1024;
    MaximoExtraido = Int64(1024) * 1024 * 1024;
    MaximoArchivos = 100000;
    Extensiones: array[0..10] of string = ('pas', 'dpr', 'dpk', 'inc', 'pp', 'lpr', 'lpk', 'dfm', 'fmx', 'lfm', 'dproj');
  public
    /// <summary>True si es dueño/repositorio con los caracteres que GitHub admite, y vale como carpeta de Windows.</summary>
    class function NombreValido(const ANombre: string): Boolean; static;
    class function DireccionBusqueda(const ATexto: string; AOrden: TOrdenProyectos; APagina: Integer): string; static;
    class function DireccionProyecto(const ANombre: string): string; static;
    class function DireccionZip(const ANombre: string): string; static;
    /// <summary>Lee la respuesta de una búsqueda. EProyectosWeb si no es la que se espera.</summary>
    class function LeerLista(const AJson: string; out ATotal: Integer): TArray<TProyectoWeb>; static;
    class function LeerProyecto(const AJson: string): TProyectoWeb; static;
    /// <summary>Carpeta de un proyecto: ACarpeta\dueño\repositorio.</summary>
    class function Ruta(const ACarpeta, ANombre: string): string; static;
    /// <summary>
    /// Qué ruta relativa toca a una entrada del zip (sin su carpeta de raíz), o vacío si no se saca: no es de texto que
    /// se indexe, ni licencia o léame, o su nombre intenta salir de la carpeta o no vale en Windows.
    /// </summary>
    class function Destino(const AEntrada: string): string; static;
    /// <summary>
    /// Saca de AZip lo que Destino admite, en ACarpeta. Devuelve cuántos archivos de código salieron; ASaltados son los
    /// que se admitían pero eran enormes o tenían una ruta demasiado larga. ACancelado puede ser nil.
    /// </summary>
    class function Extraer(const AZip, ACarpeta: string; const ACancelado: TFunc<Boolean>;
      out ASaltados: Integer): Integer; static;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.JSON,
  System.NetEncoding,
  System.RegularExpressions,
  System.StrUtils,
  System.Zip,
  MiGuguel.Nucleo.Idioma;

const
  MaximoRuta = 240;
  Reservados: array[0..5] of string = ('con', 'prn', 'aux', 'nul', 'conin$', 'conout$');

/// <summary>True si AParte vale como nombre de archivo o carpeta en Windows y no sube de carpeta.</summary>
function ParteValida(const AParte: string): Boolean;
var
  LBase: string;
  LCaracter: Char;
begin
  Result := False;
  if (AParte = '') or AParte.EndsWith('.') or AParte.EndsWith(' ') then
    Exit;
  for LCaracter in AParte do
    if (Ord(LCaracter) < 32) or CharInSet(LCaracter, ['<', '>', ':', '"', '/', '\', '|', '?', '*']) then
      Exit;
  LBase := LowerCase(AParte.Split(['.'])[0].Trim);
  Result := not MatchStr(LBase, Reservados) and not TRegEx.IsMatch(LBase, '^(com|lpt)[0-9]$');
end;

function TProyectoWeb.Url: string;
begin
  Result := 'https://github.com/' + Nombre;
end;

class function TProyectosWeb.NombreValido(const ANombre: string): Boolean;
var
  LPartes: TArray<string>;
begin
  // \z y no $: $ también casa antes de un salto de línea final.
  Result := TRegEx.IsMatch(ANombre, '\A[A-Za-z0-9][A-Za-z0-9_-]{0,38}/[A-Za-z0-9._-]{1,100}\z');
  if not Result then
    Exit;
  LPartes := ANombre.Split(['/']);
  Result := ParteValida(LPartes[0]) and ParteValida(LPartes[1]);
end;

procedure ExigirNombre(const ANombre: string);
begin
  if not TProyectosWeb.NombreValido(ANombre) then
    raise EProyectosWeb.Create(Tr('Ese nombre de proyecto no vale: tiene que ser dueño/repositorio.'));
end;

class function TProyectosWeb.DireccionBusqueda(const ATexto: string; AOrden: TOrdenProyectos; APagina: Integer): string;
begin
  if Trim(ATexto) = '' then
    raise EProyectosWeb.Create(Tr('Escribe qué buscar.'));
  if Length(Trim(ATexto)) > MaximoTexto then
    raise EProyectosWeb.Create(TrF('El texto es demasiado largo: como mucho %d caracteres.', [MaximoTexto]));
  if APagina < 1 then
    APagina := 1;
  // Encode y no EncodeQuery, que deja pasar el «&» y cortaría ahí lo buscado.
  Result := 'https://api.github.com/search/repositories?q=' +
    TNetEncoding.URL.Encode(Trim(ATexto) + ' language:pascal');
  case AOrden of
    opEstrellas: Result := Result + '&sort=stars';
    opRecientes: Result := Result + '&sort=updated';
  end;
  Result := Result + '&per_page=' + IntToStr(PorPagina) + '&page=' + IntToStr(APagina);
end;

class function TProyectosWeb.DireccionProyecto(const ANombre: string): string;
begin
  ExigirNombre(ANombre);
  Result := 'https://api.github.com/repos/' + ANombre;
end;

class function TProyectosWeb.DireccionZip(const ANombre: string): string;
begin
  ExigirNombre(ANombre);
  Result := 'https://codeload.github.com/' + ANombre + '/zip/HEAD';
end;

function DeJson(AObjeto: TJSONObject): TProyectoWeb;
var
  LValor: TJSONValue;
begin
  Result := Default(TProyectoWeb);
  Result.Nombre := AObjeto.GetValue<string>('full_name', '');
  // Un campo que llega como null no es una cadena: GetValue daría «null».
  LValor := AObjeto.GetValue('description');
  if LValor is TJSONString then
    Result.Descripcion := LValor.Value;
  LValor := AObjeto.GetValue('license');
  if LValor is TJSONObject then
    Result.Licencia := TJSONObject(LValor).GetValue<string>('spdx_id', '');
  if SameText(Result.Licencia, 'NOASSERTION') or SameText(Result.Licencia, 'null') then
    Result.Licencia := '';
  Result.Cambio := Copy(AObjeto.GetValue<string>('pushed_at', ''), 1, 10);
  Result.Estrellas := AObjeto.GetValue<Integer>('stargazers_count', 0);
  Result.TamanoKB := AObjeto.GetValue<Int64>('size', 0);
  Result.Archivado := AObjeto.GetValue<Boolean>('archived', False);
end;

function Interpretar(const AJson: string): TJSONObject;
var
  LValor: TJSONValue;
begin
  LValor := TJSONObject.ParseJSONValue(AJson);
  if not (LValor is TJSONObject) then
  begin
    LValor.Free;
    raise EProyectosWeb.Create(Tr('GitHub respondió algo que no se entiende.'));
  end;
  Result := TJSONObject(LValor);
end;

class function TProyectosWeb.LeerLista(const AJson: string; out ATotal: Integer): TArray<TProyectoWeb>;
var
  LRaiz: TJSONObject;
  LLista, LUno: TJSONValue;
  LProyecto: TProyectoWeb;
begin
  Result := nil;
  LRaiz := Interpretar(AJson);
  try
    LLista := LRaiz.GetValue('items');
    if not (LLista is TJSONArray) then
      raise EProyectosWeb.Create(Tr('GitHub respondió algo que no se entiende.'));
    ATotal := LRaiz.GetValue<Integer>('total_count', 0);
    for LUno in TJSONArray(LLista) do
      if LUno is TJSONObject then
      begin
        LProyecto := DeJson(TJSONObject(LUno));
        if NombreValido(LProyecto.Nombre) then
          Result := Result + [LProyecto];
      end;
  finally
    LRaiz.Free;
  end;
end;

class function TProyectosWeb.LeerProyecto(const AJson: string): TProyectoWeb;
var
  LRaiz: TJSONObject;
begin
  LRaiz := Interpretar(AJson);
  try
    Result := DeJson(LRaiz);
  finally
    LRaiz.Free;
  end;
  if not NombreValido(Result.Nombre) then
    raise EProyectosWeb.Create(Tr('GitHub respondió algo que no se entiende.'));
end;

class function TProyectosWeb.Ruta(const ACarpeta, ANombre: string): string;
begin
  ExigirNombre(ANombre);
  Result := TPath.Combine(ACarpeta, ANombre.Replace('/', '\'));
end;

class function TProyectosWeb.Destino(const AEntrada: string): string;
var
  LPartes: TArray<string>;
  LNombre, LExtension: string;
  I: Integer;
begin
  Result := '';
  LPartes := AEntrada.Replace('\', '/').Split(['/']);
  // La primera parte es la carpeta que GitHub pone de raíz; una carpeta acaba en «/», con la última parte vacía.
  if Length(LPartes) < 2 then
    Exit;
  for I := 0 to Integer(High(LPartes)) do
    if not ParteValida(LPartes[I]) then
      Exit;
  LNombre := LowerCase(LPartes[High(LPartes)]);
  LExtension := TPath.GetExtension(LNombre).TrimLeft(['.']);
  if not MatchStr(LExtension, Extensiones) and not TRegEx.IsMatch(LNombre, '^(license|licence|copying|readme)(\.(txt|md))?$') then
    Exit;
  Result := string.Join('\', Copy(LPartes, 1, Length(LPartes) - 1));
end;

/// <summary>Copia AOrigen en ARuta, como mucho AMaximo bytes. False si había más: el tamaño que declara el zip no es de fiar.</summary>
function CopiarHasta(AOrigen: TStream; const ARuta: string; AMaximo: Int64; out ABytes: Int64): Boolean;
var
  LDestino: TFileStream;
  LBufer: TBytes;
  LLeidos: Integer;
begin
  Result := False;
  ABytes := 0;
  SetLength(LBufer, 65536);
  LDestino := TFileStream.Create(ARuta, fmCreate);
  try
    repeat
      LLeidos := AOrigen.Read(LBufer[0], Integer(Length(LBufer)));
      if LLeidos > 0 then
      begin
        Inc(ABytes, LLeidos);
        if ABytes > AMaximo then
          Exit;
        LDestino.WriteBuffer(LBufer[0], LLeidos);
      end;
    until LLeidos <= 0;
    Result := True;
  finally
    LDestino.Free;
  end;
end;

class function TProyectosWeb.Extraer(const AZip, ACarpeta: string; const ACancelado: TFunc<Boolean>;
  out ASaltados: Integer): Integer;
var
  LZip: TZipFile;
  LFlujo: TStream;
  LCabecera: TZipHeader;
  LRelativa, LRuta, LBase: string;
  LBytes, LTotal: Int64;
  LEntero: Boolean;
  I, LSacados: Integer;
begin
  Result := 0;
  ASaltados := 0;
  LTotal := 0;
  LSacados := 0;
  LBase := IncludeTrailingPathDelimiter(TPath.GetFullPath(ACarpeta));
  LZip := TZipFile.Create;
  try
    LZip.Open(AZip, zmRead);
    for I := 0 to LZip.FileCount - 1 do
    begin
      if Assigned(ACancelado) and ACancelado() then
        Exit;
      LRelativa := Destino(LZip.FileName[I]);
      if LRelativa = '' then
        Continue;
      LRuta := LBase + LRelativa;
      if (Length(LRuta) > MaximoRuta) or TFile.Exists(LRuta) then
      begin
        Inc(ASaltados);
        Continue;
      end;
      if LSacados >= MaximoArchivos then
        raise EProyectosWeb.Create(TrF('El proyecto tiene más de %d archivos de código: no se trae.', [MaximoArchivos]));
      ForceDirectories(ExtractFilePath(LRuta));
      LZip.Read(I, LFlujo, LCabecera);
      try
        LEntero := CopiarHasta(LFlujo, LRuta, MaximoPorArchivo, LBytes);
      finally
        LFlujo.Free;
      end;
      Inc(LTotal, LBytes);
      if LTotal > MaximoExtraido then
        raise EProyectosWeb.Create(Tr('El proyecto ocupa más de 1 GB una vez descomprimido: no se trae.'));
      if not LEntero then
      begin
        TFile.Delete(LRuta);
        Inc(ASaltados);
        Continue;
      end;
      Inc(LSacados);
      if MatchStr(LowerCase(TPath.GetExtension(LRuta)).TrimLeft(['.']), Extensiones) then
        Inc(Result);
    end;
  finally
    LZip.Free;
  end;
end;

end.
