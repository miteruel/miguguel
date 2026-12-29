// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.FichaIde;

interface

uses
  System.JSON,
  MiGuguel.Busqueda.Llegada,
  MiGuguel.Busqueda.Lectura,
  MiGuguel.Datos.Hallazgos;

type
  /// <summary>Lo que pinta la ventana de la extensión de Delphi: un título, un enlace y grupos de elementos, en JSON.</summary>
  TArmadorFicha = class
  strict private
    FRaiz: TJSONObject;
    FGrupos: TJSONArray;
    FElementos: TJSONArray;
  public const
    MaxTexto = 200;
  public
    /// <summary>AUrl: la página de MiGuguel con lo mismo, o vacía.</summary>
    constructor Create(const ATitulo, ASubtitulo, AUrl: string);
    destructor Destroy; override;
    /// <summary>Lo que se ponga después va en este grupo.</summary>
    procedure Grupo(const ATitulo: string); overload;
    /// <summary>
    /// Con cuántos hay, que pueden ser más de los que se dan. ATope es lo máximo que devuelve la consulta: al llegar a él no se
    /// sabe el total y se dice «60+».
    /// </summary>
    procedure Grupo(const ATitulo: string; ATotal, ATope: Integer); overload;
    /// <summary>Un grupo que es un archivo cambiado. AHuella cambia cuando cambia lo que hay que revisar.</summary>
    procedure Archivo(const ATitulo, ARuta, AHuella: string);
    procedure Subtitulo(const ATexto: string);
    /// <summary>Un texto largo, que se enseña entero.</summary>
    procedure Cuerpo(const ATexto: string);
    /// <summary>No ha terminado: la extensión vuelve a preguntar en AUrl.</summary>
    procedure Seguir(const AUrl: string);
    /// <summary>
    /// AUrl abre una página de MiGuguel; ARuta y ALinea, un sitio del editor. AHallazgo es su id, para poder marcarlo desde allí.
    /// </summary>
    procedure Poner(const ATexto, AUrl: string; const ARuta: string = ''; ALinea: Integer = 0; AHallazgo: Integer = 0);
    function Json: string;
    /// <summary>En una línea y recortado a MaxTexto.</summary>
    class function EnCorto(const ATexto: string): string; static;
  end;

  /// <summary>
  /// Lo que la extensión de Delphi (carpeta ide\) enseña del archivo abierto, ya en grupos y traducido: allí solo se pinta. Para
  /// la persona: lleva encargos, así que ninguna herramienta MCP debe devolverlo.
  /// </summary>
  TFichasIde = class sealed
  public const
    MaxPorGrupo = 8;
    MaxHallazgos = 30;
    MaxUnidades = 30;
  public
    /// <summary>
    /// El archivo del índice con esa ruta y su trabajo. ARuta puede venir del cliente: solo se compara. False si no está en ninguno.
    /// </summary>
    class function Localizar(const ARuta: string; out AArchivo: TArchivoIndexado; out ATrabajoId: Integer;
      out ATrabajo: string): Boolean; static;
    /// <summary>Los hallazgos por mirar de ese archivo.</summary>
    class function Hallazgos(ATrabajoId: Integer; const ARuta: string): TArray<THallazgoRegistro>; static;
    /// <summary>Texto para la parte de parámetros de una dirección.</summary>
    class function Codificar(const ATexto: string): string; static;
    /// <summary>La página que lleva al visor de un archivo.</summary>
    class function UrlDeVer(const ARuta: string): string; static;
    /// <summary>
    /// La ficha en JSON del archivo que tiene abierto el IDE. ARuta solo se compara con las del índice: nunca se abre nada con
    /// ella; lo que se lee del disco (git) sale de la ruta guardada. False si no está en ningún trabajo.
    /// </summary>
    class function PorRuta(const ARuta: string; out AJson: string): Boolean; static;
    /// <summary>El JSON a partir de los datos ya leídos (para las pruebas).</summary>
    class function Componer(AArchivoId: Integer; const ATrabajo: string; const AFicha: TFichaUnidad;
      const AHistoria: THistoriaArchivo; const AHallazgos: TArray<THallazgoRegistro>): string; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Rutas,
  System.Generics.Collections,
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Decisiones,
  MiGuguel.Datos.Encargos,
  MiGuguel.Datos.Notas,
  MiGuguel.Nucleo.Idioma;

const
  // El LIMIT de las listas de unidades de TLectura.Ficha.
  TopeUnidades = 60;

{ TArmadorFicha }

constructor TArmadorFicha.Create(const ATitulo, ASubtitulo, AUrl: string);
begin
  inherited Create;
  FRaiz := TJSONObject.Create;
  FRaiz.AddPair('titulo', EnCorto(ATitulo));
  FRaiz.AddPair('subtitulo', ASubtitulo);
  FRaiz.AddPair('url', AUrl);
  FGrupos := TJSONArray.Create;
  FRaiz.AddPair('grupos', FGrupos);
end;

destructor TArmadorFicha.Destroy;
begin
  FRaiz.Free;
  inherited;
end;

class function TArmadorFicha.EnCorto(const ATexto: string): string;
begin
  Result := Trim(ATexto.Replace(#13, ' ').Replace(#10, ' ').Replace(#9, ' '));
  if Length(Result) > MaxTexto then
    Result := Copy(Result, 1, MaxTexto - 1) + '…';
end;

procedure TArmadorFicha.Grupo(const ATitulo: string);
var
  LGrupo: TJSONObject;
begin
  LGrupo := TJSONObject.Create;
  FGrupos.AddElement(LGrupo);
  LGrupo.AddPair('titulo', EnCorto(ATitulo));
  FElementos := TJSONArray.Create;
  LGrupo.AddPair('elementos', FElementos);
end;

procedure TArmadorFicha.Archivo(const ATitulo, ARuta, AHuella: string);
var
  LGrupo: TJSONObject;
begin
  Grupo(ATitulo);
  LGrupo := FGrupos[FGrupos.Count - 1] as TJSONObject;
  LGrupo.AddPair('ruta', ARuta);
  LGrupo.AddPair('huella', AHuella);
end;

procedure TArmadorFicha.Subtitulo(const ATexto: string);
begin
  FRaiz.RemovePair('subtitulo').Free;
  FRaiz.AddPair('subtitulo', ATexto);
end;

procedure TArmadorFicha.Cuerpo(const ATexto: string);
begin
  FRaiz.AddPair('cuerpo', ATexto);
end;

procedure TArmadorFicha.Seguir(const AUrl: string);
begin
  FRaiz.AddPair('seguir', AUrl);
end;

procedure TArmadorFicha.Grupo(const ATitulo: string; ATotal, ATope: Integer);
begin
  Grupo(ATitulo + ' (' + IntToStr(ATotal) + IfThen(ATotal >= ATope, '+', '') + ')');
end;

procedure TArmadorFicha.Poner(const ATexto, AUrl, ARuta: string; ALinea, AHallazgo: Integer);
var
  LUno: TJSONObject;
begin
  LUno := TJSONObject.Create;
  FElementos.AddElement(LUno);
  LUno.AddPair('texto', EnCorto(ATexto));
  if AUrl <> '' then
    LUno.AddPair('url', AUrl);
  if ARuta <> '' then
    LUno.AddPair('ruta', ARuta);
  if ALinea > 0 then
    LUno.AddPair('linea', TJSONNumber.Create(ALinea));
  if AHallazgo > 0 then
    LUno.AddPair('hallazgo', TJSONNumber.Create(AHallazgo));
end;

function TArmadorFicha.Json: string;
begin
  Result := FRaiz.ToJSON;
end;

procedure PonerUnidades(AFicha: TArmadorFicha; const ATitulo: string; const ARutas: TArray<string>);
var
  I: Integer;
begin
  if Length(ARutas) = 0 then
    Exit;
  AFicha.Grupo(ATitulo, Integer(Length(ARutas)), TopeUnidades);
  for I := 0 to Integer(Length(ARutas)) - 1 do
    if I < TFichasIde.MaxUnidades then
      AFicha.Poner(ExtractFileName(ARutas[I]), '', ARutas[I]);
end;

class function TFichasIde.Componer(AArchivoId: Integer; const ATrabajo: string; const AFicha: TFichaUnidad;
  const AHistoria: THistoriaArchivo; const AHallazgos: TArray<THallazgoRegistro>): string;
var
  LSalida: TArmadorFicha;
  LHallazgo: THallazgoRegistro;
  LCommit: TCommitArchivo;
  I: Integer;
begin
  LSalida := TArmadorFicha.Create(ExtractFileName(AFicha.Ruta), ATrabajo, '/archivo/ver?id=' + IntToStr(AArchivoId));
  try
    if Length(AHistoria.Encargos) > 0 then
    begin
      LSalida.Grupo(Tr('Qué pediste'), Integer(Length(AHistoria.Encargos)), TLlegada.MaxEncargos);
      for I := 0 to Integer(Length(AHistoria.Encargos)) - 1 do
        if I < MaxPorGrupo then
          LSalida.Poner(Copy(AHistoria.Encargos[I].Encargo.Fin, 1, 16) + ' · ' + AHistoria.Encargos[I].Encargo.Peticion,
            '/encargo?id=' + IntToStr(AHistoria.Encargos[I].Encargo.Id));
    end;
    if Length(AHistoria.Commits) > 0 then
    begin
      LSalida.Grupo(Tr('Commits'), Integer(Length(AHistoria.Commits)), TLlegada.MaxCommits);
      for I := 0 to Integer(Length(AHistoria.Commits)) - 1 do
        if I < MaxPorGrupo then
        begin
          LCommit := AHistoria.Commits[I];
          LSalida.Poner(Copy(LCommit.Fecha, 1, 10) + ' · ' + LCommit.Asunto, '/archivo/historia?id=' + IntToStr(AArchivoId));
        end;
    end;
    if Length(AHistoria.Decisiones) > 0 then
    begin
      LSalida.Grupo(Tr('Decisiones'), Integer(Length(AHistoria.Decisiones)), MaxInt);
      for I := 0 to Integer(Length(AHistoria.Decisiones)) - 1 do
        if I < MaxPorGrupo then
          LSalida.Poner(Copy(AHistoria.Decisiones[I].Creada, 1, 10) + ' · ' + AHistoria.Decisiones[I].Texto,
            '/archivo/historia?id=' + IntToStr(AArchivoId));
    end;
    if Length(AHistoria.Notas) > 0 then
    begin
      LSalida.Grupo(Tr('Notas'), Integer(Length(AHistoria.Notas)), MaxInt);
      for I := 0 to Integer(Length(AHistoria.Notas)) - 1 do
        if I < MaxPorGrupo then
          LSalida.Poner(AHistoria.Notas[I].Texto, '/archivo/ver?id=' + IntToStr(AArchivoId));
    end;
    if Length(AHallazgos) > 0 then
    begin
      LSalida.Grupo(Tr('Hallazgos por mirar'), Integer(Length(AHallazgos)), THallazgos.MaxListado);
      for I := 0 to Integer(Length(AHallazgos)) - 1 do
        if I < MaxHallazgos then
        begin
          LHallazgo := AHallazgos[I];
          LSalida.Poner(IntToStr(LHallazgo.Linea) + ' · ' + LHallazgo.Severidad + ' · ' + LHallazgo.Texto, '', AFicha.Ruta,
            LHallazgo.Linea, LHallazgo.Id);
        end;
    end;
    PonerUnidades(LSalida, Tr('Pruebas'), AFicha.Pruebas);
    PonerUnidades(LSalida, Tr('Quién la usa'), AFicha.UsadaPor);
    Result := LSalida.Json;
  finally
    LSalida.Free;
  end;
end;

class function TFichasIde.Localizar(const ARuta: string; out AArchivo: TArchivoIndexado; out ATrabajoId: Integer;
  out ATrabajo: string): Boolean;
var
  LConsulta: TFDQuery;
begin
  AArchivo := Default(TArchivoIndexado);
  ATrabajoId := 0;
  ATrabajo := '';
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT a.id, a.ruta, t.id, t.nombre FROM archivos a JOIN trabajos t ON t.id = a.trabajo_id ' +
      'WHERE a.ruta_minusculas = ? ORDER BY a.id LIMIT 1', [TRutas.Minusculas(ARuta)]);
    Result := not LConsulta.Eof;
    if Result then
    begin
      AArchivo.Id := LConsulta.Fields[0].AsInteger;
      AArchivo.Ruta := LConsulta.Fields[1].AsString;
      ATrabajoId := LConsulta.Fields[2].AsInteger;
      ATrabajo := LConsulta.Fields[3].AsString;
    end;
    LConsulta.Close;
  finally
    TFabricaConexiones.DesbloquearLectura;
    LConsulta.Free;
  end;
end;

class function TFichasIde.Codificar(const ATexto: string): string;
begin
  Result := TNetEncoding.URL.Encode(ATexto);
end;

class function TFichasIde.UrlDeVer(const ARuta: string): string;
begin
  Result := '/ide/ver?ruta=' + Codificar(ARuta);
end;

class function TFichasIde.Hallazgos(ATrabajoId: Integer; const ARuta: string): TArray<THallazgoRegistro>;
var
  LFiltro: TFiltroHallazgos;
  LUno: THallazgoRegistro;
begin
  Result := nil;
  LFiltro := Default(TFiltroHallazgos);
  LFiltro.TrabajoId := ATrabajoId;
  LFiltro.Unidad := THallazgos.UnidadDe(ARuta);
  LFiltro.SoloVigentes := True;
  // El filtro va por nombre de unidad y puede haber dos con el mismo en carpetas distintas.
  for LUno in THallazgos.Listar(LFiltro) do
    if SameText(LUno.Ruta, ARuta) then
      Result := Result + [LUno];
end;

class function TFichasIde.PorRuta(const ARuta: string; out AJson: string): Boolean;
var
  LArchivo: TArchivoIndexado;
  LTrabajoId: Integer;
  LTrabajo: string;
begin
  AJson := '';
  Result := Localizar(ARuta, LArchivo, LTrabajoId, LTrabajo);
  if not Result then
    Exit;
  AJson := Componer(LArchivo.Id, LTrabajo, TLectura.Ficha(LTrabajoId, LArchivo), TLlegada.DeArchivo(LArchivo.Ruta),
    Hallazgos(LTrabajoId, LArchivo.Ruta));
end;

end.
