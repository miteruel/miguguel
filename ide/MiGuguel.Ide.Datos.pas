// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Ide.Datos;

// Lo que responde MiGuguel, leído a registros. Sin ToolsAPI ni VCL: se prueba con las pruebas de MiGuguel.

interface

uses
  System.SysUtils,
  System.Generics.Collections;

type
  TElementoIde = record
    Texto: string;
    /// <summary>Página de MiGuguel, relativa («/encargo?id=3»), o vacía.</summary>
    Url: string;
    /// <summary>Archivo que abrir en el editor, o vacío.</summary>
    Ruta: string;
    Linea: Integer;
    /// <summary>El id del hallazgo, que se puede marcar desde aquí, o 0.</summary>
    Hallazgo: Integer;
  end;

  TGrupoIde = record
    Titulo: string;
    /// <summary>Si el grupo es un archivo por revisar: cuál y una marca que cambia cuando cambia. Vacías si no.</summary>
    Ruta: string;
    Huella: string;
    Elementos: TArray<TElementoIde>;
  end;

  TFichaIde = record
    Titulo: string;
    Subtitulo: string;
    Url: string;
    /// <summary>Un texto largo en lugar de los grupos, o vacío.</summary>
    Cuerpo: string;
    /// <summary>No ha terminado: dónde volver a preguntar, o vacío.</summary>
    Seguir: string;
    Grupos: TArray<TGrupoIde>;
  end;

  /// <summary>Lo que se enseña en la ventana. viUnidad y viCambios siguen al archivo del editor.</summary>
  TVistaIde = (viUnidad, viCambios, viUsos, viBuscar, viHoy, viPorQue, viRevision, viLlamadas, viEjemplos, viError, viPruebas,
    viExplicar);

  /// <summary>Lo que la persona puede apagar en «Funciones…». Plantillas y Encargar no preguntan nada a MiGuguel.</summary>
  TFuncionIde = (fuMarcas, fuPorQue, fuRevision, fuLlamadas, fuError, fuPruebas, fuPlantillas, fuEjemplos, fuEncargar, fuExplicar,
    fuAvisos, fuConflictos);
  TFuncionesIde = set of TFuncionIde;

  TPeticionIde = record
    Vista: TVistaIde;
    /// <summary>El nombre (viUsos, viEjemplos), la consulta (viBuscar), el mensaje (viError) o la línea del cursor.</summary>
    Texto: string;
    /// <summary>El archivo del editor.</summary>
    Ruta: string;
    Linea: Integer;
    /// <summary>Se está esperando a que termine: se pregunta aquí en vez de volver a empezar.</summary>
    Seguir: string;
    class function Nueva(AVista: TVistaIde; const ARuta: string; const ATexto: string = ''; ALinea: Integer = 0): TPeticionIde;
      static;
    /// <summary>¿Es la misma petición? Seguir esperando no la cambia.</summary>
    function Igual(const AOtra: TPeticionIde): Boolean;
    /// <summary>Lo que se le pide a MiGuguel: camino y parámetros.</summary>
    function Url: string;
    /// <summary>Lo que se manda por POST, o vacío si es una consulta. Ejecutar y explicar no son consultas.</summary>
    function Cuerpo: string;
  end;

  /// <summary>El último cambio de un agente en un archivo. Clave vacía: no hay.</summary>
  TToqueIde = record
    Ruta: string;
    Clave: string;
    Texto: string;
    Url: string;
  end;

  /// <summary>Qué se pinta junto a una línea. Son varios si coinciden.</summary>
  TMarcaIde = (maCambio, maQuitada, maHallazgo);
  TMarcasDeLinea = set of TMarcaIde;

  /// <summary>
  /// Las marcas de un archivo. Son de lo que hay en el disco: con cambios sin guardar las líneas se mueven, y una marca solo sale
  /// si el texto de la línea es el suyo.
  /// </summary>
  TMarcasIde = class
  strict private
    FMarcas: TDictionary<Integer, TMarcasDeLinea>;
    FTextos: TDictionary<Integer, string>;
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>False si la respuesta no se entiende; entonces se quedan las que había.</summary>
    function Leer(const AJson: string): Boolean;
    procedure Vaciar;
    function Cuantas: Integer;
    /// <summary>AMovidas: cuántas líneas tiene el editor de más (o de menos) que cuando estaba guardado.</summary>
    function De(ALinea: Integer; const ATexto: string; AMovidas: Integer): TMarcasDeLinea;
  end;

  TLectorIde = class sealed
  public
    /// <summary>False si no es la ficha que se espera.</summary>
    class function Ficha(const AJson: string; out AFicha: TFichaIde): Boolean; static;
    /// <summary>True si hay algo que abrir.</summary>
    class function Pedido(const AJson: string; out ARuta: string; out ALinea: Integer): Boolean; static;
    /// <summary>False si la respuesta no se entiende; sin cambios de nadie, True con la clave vacía.</summary>
    class function Toque(const AJson: string; out AToque: TToqueIde): Boolean; static;
    /// <summary>
    /// El nombre que hay en una línea (UTF-8, como la da el editor) alrededor de AByte, los bytes que hay antes del cursor. Vale
    /// justo detrás del nombre. Vacío si no hay ninguno.
    /// </summary>
    class function NombreEn(const ALinea: TBytes; AByte: Integer): string; static;
    /// <summary>
    /// Lo seleccionado como consulta: su primera línea con algo, y entre comillas si no es una sola palabra, para buscarlo tal cual.
    /// </summary>
    class function ConsultaDe(const ASeleccion: string): string; static;
    /// <summary>De un texto copiado, la línea que parece un mensaje del compilador; vacío si ninguna.</summary>
    class function ErrorDe(const ATexto: string): string; static;
    /// <summary>Lo que se pega en Claude o Codex: qué se quiere, dónde y el código.</summary>
    class function EncargoDe(const APeticion, ARuta: string; ADesde, AHasta: Integer; const ACodigo, AAviso: string): string; static;
    /// <summary>Texto para la parte de parámetros de una dirección o para el cuerpo de un formulario.</summary>
    class function Codificar(const ATexto: string): string; static;
    /// <summary>El texto de {"error": "..."}, o vacío.</summary>
    class function Error(const AJson: string): string; static;
    /// <summary>True si es una página de MiGuguel: empieza por una sola «/» y no lleva a otro sitio.</summary>
    class function UrlValida(const AUrl: string): Boolean; static;
    /// <summary>
    /// True si la extensión abre ese archivo: una ruta completa a un .pas o .inc. Un .dpr o .dpk cambiaría el proyecto abierto.
    /// </summary>
    class function RutaValida(const ARuta: string): Boolean; static;
    /// <summary>La página de MiGuguel que lleva al visor de un archivo.</summary>
    class function UrlDeVer(const ARuta: string): string; static;
    /// <summary>La dirección de MiGuguel ya limpia. False si no es http en este ordenador.</summary>
    class function DireccionValida(const ATexto: string; out ALimpia: string): Boolean; static;
  end;

implementation

uses
  System.IOUtils,
  System.JSON,
  System.Net.URLClient,
  System.RegularExpressions,
  System.StrUtils;

{ TPeticionIde }

class function TPeticionIde.Nueva(AVista: TVistaIde; const ARuta, ATexto: string; ALinea: Integer): TPeticionIde;
begin
  Result := Default(TPeticionIde);
  Result.Linea := ALinea;
  Result.Vista := AVista;
  Result.Ruta := ARuta;
  Result.Texto := ATexto;
end;

function TPeticionIde.Igual(const AOtra: TPeticionIde): Boolean;
begin
  Result := (Vista = AOtra.Vista) and (Texto = AOtra.Texto) and (Linea = AOtra.Linea) and SameText(Ruta, AOtra.Ruta);
end;

function TPeticionIde.Cuerpo: string;
begin
  Result := '';
  if Seguir <> '' then
    Exit;
  if Vista = viPruebas then
    Result := 'ruta=' + TLectorIde.Codificar(Ruta)
  else if Vista = viExplicar then
    Result := 'ruta=' + TLectorIde.Codificar(Ruta) + '&linea=' + IntToStr(Linea) + '&texto=' + TLectorIde.Codificar(Texto);
end;

function TPeticionIde.Url: string;

  function DeLinea(const ACamino: string): string;
  begin
    Result := ACamino + '?ruta=' + TLectorIde.Codificar(Ruta) + '&linea=' + IntToStr(Linea) + '&texto=' +
      TLectorIde.Codificar(Texto);
  end;

begin
  if Seguir <> '' then
    Exit(Seguir);
  case Vista of
    viPorQue:
      Result := DeLinea('/ide/linea');
    viLlamadas:
      Result := DeLinea('/ide/llamadas');
    viRevision:
      Result := '/ide/revision?ruta=' + TLectorIde.Codificar(Ruta);
    viEjemplos:
      Result := '/ide/ejemplos?nombre=' + TLectorIde.Codificar(Texto) + '&ruta=' + TLectorIde.Codificar(Ruta);
    viError:
      Result := '/ide/error?texto=' + TLectorIde.Codificar(Texto);
    viPruebas:
      Result := '/ide/pruebas';
    viExplicar:
      Result := '/ide/explicar';
    viUnidad:
      Result := '/ide/unidad?ruta=' + TLectorIde.Codificar(Ruta);
    viCambios:
      Result := '/ide/cambios?ruta=' + TLectorIde.Codificar(Ruta);
    viUsos:
      Result := '/ide/usos?nombre=' + TLectorIde.Codificar(Texto) + '&ruta=' + TLectorIde.Codificar(Ruta);
    viBuscar:
      Result := '/ide/buscar?q=' + TLectorIde.Codificar(Texto);
  else
    Result := '/ide/hoy';
  end;
end;

/// <summary>El objeto de la raíz, o nil. Quien llama lo libera.</summary>
function Raiz(const AJson: string): TJSONObject;
var
  LValor: TJSONValue;
begin
  Result := nil;
  LValor := TJSONObject.ParseJSONValue(AJson);
  if LValor is TJSONObject then
    Result := TJSONObject(LValor)
  else
    LValor.Free;
end;

{ TMarcasIde }

constructor TMarcasIde.Create;
begin
  inherited Create;
  FMarcas := TDictionary<Integer, TMarcasDeLinea>.Create;
  FTextos := TDictionary<Integer, string>.Create;
end;

destructor TMarcasIde.Destroy;
begin
  FTextos.Free;
  FMarcas.Free;
  inherited;
end;

procedure TMarcasIde.Vaciar;
begin
  FMarcas.Clear;
  FTextos.Clear;
end;

function TMarcasIde.Cuantas: Integer;
begin
  Result := Integer(FMarcas.Count);
end;

function TMarcasIde.Leer(const AJson: string): Boolean;
var
  LRaiz: TJSONObject;
  LLista: TJSONArray;
  LLinea, LTipo, I: Integer;
  LNombre, LTexto: string;
  LSuyas: TMarcasDeLinea;
begin
  LRaiz := Raiz(AJson);
  if LRaiz = nil then
    Exit(False);
  try
    Result := LRaiz.TryGetValue<TJSONArray>('marcas', LLista);
    if not Result then
      Exit;
    Vaciar;
    for I := 0 to LLista.Count - 1 do
      if LLista[I].TryGetValue<Integer>('linea', LLinea) and LLista[I].TryGetValue<string>('tipo', LNombre) and
        LLista[I].TryGetValue<string>('texto', LTexto) then
      begin
        LTipo := IndexStr(LNombre, ['cambio', 'quitada', 'hallazgo']);
        if LTipo < 0 then
          Continue;
        if not FMarcas.TryGetValue(LLinea, LSuyas) then
          LSuyas := [];
        Include(LSuyas, TMarcaIde(LTipo));
        FMarcas.AddOrSetValue(LLinea, LSuyas);
        FTextos.AddOrSetValue(LLinea, LTexto);
      end;
  finally
    LRaiz.Free;
  end;
end;

function TMarcasIde.De(ALinea: Integer; const ATexto: string; AMovidas: Integer): TMarcasDeLinea;
var
  LTexto, LSuyo: string;
begin
  Result := [];
  if FMarcas.Count = 0 then
    Exit;
  // El servidor corta el texto igual.
  LTexto := Copy(Trim(ATexto), 1, 200);
  if FTextos.TryGetValue(ALinea, LSuyo) and (LSuyo = LTexto) then
    Result := FMarcas[ALinea]
  else if (AMovidas <> 0) and FTextos.TryGetValue(ALinea - AMovidas, LSuyo) and (LSuyo = LTexto) then
    Result := FMarcas[ALinea - AMovidas];
end;

{ TLectorIde }

class function TLectorIde.ErrorDe(const ATexto: string): string;
var
  LLinea: string;
begin
  Result := '';
  // Un texto enorme en el portapapeles no es un mensaje.
  for LLinea in Copy(ATexto, 1, 20000).Replace(#13, #10).Split([#10]) do
    if TRegEx.IsMatch(LLinea, '\b[EF]\d{4}\b') then
      Exit(Copy(Trim(LLinea), 1, 1000));
end;

class function TLectorIde.EncargoDe(const APeticion, ARuta: string; ADesde, AHasta: Integer; const ACodigo, AAviso: string): string;
var
  LSitio: string;
begin
  LSitio := ARuta + ':' + IntToStr(ADesde);
  if AHasta > ADesde then
    LSitio := LSitio + '-' + IntToStr(AHasta);
  Result := Trim(APeticion) + #13#10#13#10 + LSitio + #13#10;
  if AAviso <> '' then
    Result := Result + AAviso + #13#10;
  Result := Result + #13#10'```pascal'#13#10 + ACodigo.TrimRight + #13#10'```'#13#10;
end;

class function TLectorIde.Ficha(const AJson: string; out AFicha: TFichaIde): Boolean;
var
  LRaiz: TJSONObject;
  LGrupos, LElementos: TJSONArray;
  LGrupo: TGrupoIde;
  LUno: TElementoIde;
  I, J: Integer;
begin
  AFicha := Default(TFichaIde);
  LRaiz := Raiz(AJson);
  if LRaiz = nil then
    Exit(False);
  try
    Result := LRaiz.TryGetValue<string>('titulo', AFicha.Titulo) and LRaiz.TryGetValue<TJSONArray>('grupos', LGrupos);
    if not Result then
      Exit;
    LRaiz.TryGetValue<string>('subtitulo', AFicha.Subtitulo);
    LRaiz.TryGetValue<string>('url', AFicha.Url);
    LRaiz.TryGetValue<string>('cuerpo', AFicha.Cuerpo);
    LRaiz.TryGetValue<string>('seguir', AFicha.Seguir);
    if not UrlValida(AFicha.Seguir) or not AFicha.Seguir.StartsWith('/ide/') then
      AFicha.Seguir := '';
    for I := 0 to LGrupos.Count - 1 do
    begin
      LGrupo := Default(TGrupoIde);
      LGrupos[I].TryGetValue<string>('titulo', LGrupo.Titulo);
      LGrupos[I].TryGetValue<string>('ruta', LGrupo.Ruta);
      LGrupos[I].TryGetValue<string>('huella', LGrupo.Huella);
      if LGrupos[I].TryGetValue<TJSONArray>('elementos', LElementos) then
        for J := 0 to LElementos.Count - 1 do
        begin
          LUno := Default(TElementoIde);
          LElementos[J].TryGetValue<string>('texto', LUno.Texto);
          LElementos[J].TryGetValue<string>('url', LUno.Url);
          LElementos[J].TryGetValue<string>('ruta', LUno.Ruta);
          LElementos[J].TryGetValue<Integer>('linea', LUno.Linea);
          LElementos[J].TryGetValue<Integer>('hallazgo', LUno.Hallazgo);
          LGrupo.Elementos := LGrupo.Elementos + [LUno];
        end;
      AFicha.Grupos := AFicha.Grupos + [LGrupo];
    end;
  finally
    LRaiz.Free;
  end;
end;

class function TLectorIde.Pedido(const AJson: string; out ARuta: string; out ALinea: Integer): Boolean;
var
  LRaiz, LAbrir: TJSONObject;
begin
  ARuta := '';
  ALinea := 1;
  LRaiz := Raiz(AJson);
  if LRaiz = nil then
    Exit(False);
  try
    Result := LRaiz.TryGetValue<TJSONObject>('abrir', LAbrir) and LAbrir.TryGetValue<string>('ruta', ARuta) and
      RutaValida(ARuta);
    if Result then
      LAbrir.TryGetValue<Integer>('linea', ALinea);
    if ALinea < 1 then
      ALinea := 1;
  finally
    LRaiz.Free;
  end;
end;

class function TLectorIde.Toque(const AJson: string; out AToque: TToqueIde): Boolean;
var
  LRaiz, LToque: TJSONObject;
begin
  AToque := Default(TToqueIde);
  LRaiz := Raiz(AJson);
  if LRaiz = nil then
    Exit(False);
  try
    Result := LRaiz.GetValue('toque') <> nil;
    if LRaiz.TryGetValue<TJSONObject>('toque', LToque) then
    begin
      LToque.TryGetValue<string>('clave', AToque.Clave);
      LToque.TryGetValue<string>('texto', AToque.Texto);
      LToque.TryGetValue<string>('url', AToque.Url);
    end;
  finally
    LRaiz.Free;
  end;
end;

/// <summary>Letras, cifras y guion bajo de ASCII, y todo byte de una letra con acento: en Pascal valen en un nombre.</summary>
function EsDeNombre(AByte: Byte): Boolean;
begin
  Result := (AByte >= $80) or CharInSet(Char(AByte), ['a'..'z', 'A'..'Z', '0'..'9', '_']);
end;

class function TLectorIde.NombreEn(const ALinea: TBytes; AByte: Integer): string;
var
  LDesde, LHasta, LTotal: Integer;
begin
  Result := '';
  LTotal := Integer(Length(ALinea));
  if (AByte < 0) or (AByte > LTotal) then
    Exit;
  LDesde := AByte;
  while (LDesde > 0) and EsDeNombre(ALinea[LDesde - 1]) do
    Dec(LDesde);
  LHasta := AByte;
  while (LHasta < LTotal) and EsDeNombre(ALinea[LHasta]) do
    Inc(LHasta);
  if (LHasta = LDesde) or CharInSet(Char(ALinea[LDesde]), ['0'..'9']) then
    Exit;
  try
    Result := TEncoding.UTF8.GetString(ALinea, LDesde, LHasta - LDesde);
  except
    on EEncodingError do
      Result := '';
  end;
end;

class function TLectorIde.ConsultaDe(const ASeleccion: string): string;
var
  LLinea: string;
  LCaracter: Char;
  LUnaPalabra: Boolean;
begin
  Result := '';
  for LLinea in ASeleccion.Replace(#13, #10).Split([#10]) do
    if Trim(LLinea) <> '' then
    begin
      Result := Trim(LLinea.Replace('"', ' ').Replace(#9, ' '));
      Break;
    end;
  Result := Trim(Copy(Result, 1, 200));
  if Result = '' then
    Exit;
  LUnaPalabra := True;
  for LCaracter in Result do
    LUnaPalabra := LUnaPalabra and ((LCaracter >= #$80) or EsDeNombre(Byte(Ord(LCaracter))));
  if not LUnaPalabra then
    Result := '"' + Result + '"';
end;

class function TLectorIde.Codificar(const ATexto: string): string;
var
  LByte: Byte;
begin
  Result := '';
  for LByte in TEncoding.UTF8.GetBytes(ATexto) do
    if CharInSet(Char(LByte), ['a'..'z', 'A'..'Z', '0'..'9', '-', '_', '.', '~']) then
      Result := Result + Char(LByte)
    else
      Result := Result + '%' + IntToHex(LByte, 2);
end;

class function TLectorIde.Error(const AJson: string): string;
var
  LRaiz: TJSONObject;
begin
  Result := '';
  LRaiz := Raiz(AJson);
  if LRaiz <> nil then
    try
      LRaiz.TryGetValue<string>('error', Result);
    finally
      LRaiz.Free;
    end;
end;

class function TLectorIde.UrlValida(const AUrl: string): Boolean;
var
  LCaracter: Char;
begin
  Result := AUrl.StartsWith('/') and not AUrl.StartsWith('//');
  for LCaracter in AUrl do
    if (LCaracter <= ' ') or CharInSet(LCaracter, ['"', '\', '<', '>']) then
      Exit(False);
end;

class function TLectorIde.RutaValida(const ARuta: string): Boolean;
begin
  Result := TPath.HasValidPathChars(ARuta, False) and not TPath.IsRelativePath(ARuta) and
    MatchText(TPath.GetExtension(ARuta), ['.pas', '.inc']);
end;

class function TLectorIde.UrlDeVer(const ARuta: string): string;
begin
  Result := '/ide/ver?ruta=' + Codificar(ARuta);
end;

class function TLectorIde.DireccionValida(const ATexto: string; out ALimpia: string): Boolean;
var
  LUri: TURI;
begin
  ALimpia := '';
  Result := False;
  try
    LUri := TURI.Create(Trim(ATexto));
  except
    on ENetURIException do
      Exit;
  end;
  if not SameText(LUri.Scheme, 'http') or not MatchText(LUri.Host, ['127.0.0.1', 'localhost']) or (LUri.Username <> '') then
    Exit;
  ALimpia := 'http://' + LowerCase(LUri.Host) + ':' + IntToStr(LUri.Port);
  Result := True;
end;

end.
