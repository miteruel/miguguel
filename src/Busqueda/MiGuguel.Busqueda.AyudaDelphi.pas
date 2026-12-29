// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.AyudaDelphi;

// La ayuda de Delphi que hay instalada en este equipo (Help\Doc\*.chm). Se lee al pedirla: ni se copia ni se guarda nada de
// ella en la base ni en memoria.

interface

uses
  System.SysUtils,
  MiGuguel.Nucleo.AyudaDelphi;

type
  TResultadoAyuda = record
    /// <summary>«libro:pagina», lo que piden Leer y la web.</summary>
    Id: string;
    Nombre: string;
    Puntos: Integer;
  end;

  TCandidataAyuda = record
    Id: string;
    Pagina: TPaginaAyuda;
  end;

  TEstadoMiembro = (
    /// No se sabe de qué tipo es lo que va delante del punto.
    emSinTipo,
    /// Es de un tipo del proyecto, o lo declara él: no es cosa de la ayuda de Delphi.
    emOtroTipo,
    /// El tipo está en la ayuda, pero no ese miembro.
    emNoEsta,
    emHallado);

  /// <summary>Lo que se sabe de un nombre que va detrás de un punto.</summary>
  TMiembroAyuda = record
    Estado: TEstadoMiembro;
    /// <summary>Lo que lleva delante: «Memo1.Lines».</summary>
    Delante: string;
    /// <summary>Su tipo, si se sabe.</summary>
    Tipo: string;
    Candidata: TCandidataAyuda;
  end;

  TAyudaDelphi = class sealed
  public
    /// <summary>Carpeta de la ayuda del Delphi más reciente instalado, o vacía si no hay ayuda.</summary>
    class function Carpeta: string; static;
    /// <summary>Lee una página. False si no existe o la ayuda no se puede abrir.</summary>
    class function Leer(const ACarpeta, AId: string; out APagina: TPaginaAyuda): Boolean; static;
    class function Imagen(const ACarpeta, AId: string; out ABytes: TBytes): Boolean; static;
    /// <summary>
    /// Páginas de un nombre en las unidades que se dan, en el orden del uses, y en System. Primero las de la última
    /// unidad, que es la que manda en Delphi; con AGenerico, antes las de System.Generics. No mira en otras unidades.
    /// </summary>
    class function DeNombre(const ACarpeta, ANombre: string; const AUnidades: TArray<string>;
      AGenerico: Boolean): TArray<TCandidataAyuda>; static;
    /// <summary>
    /// La página de un miembro («Lines.Add»): el tipo del principio sale del archivo, y el de cada paso, de la propia
    /// ayuda. ALinea y AVez, como en TCadenaPascal.Delante. Si algo no se sabe, no se adivina.
    /// </summary>
    class function DeMiembro(const ACarpeta, ATexto, ANombre: string; ALinea, AVez: Integer;
      const AUnidades: TArray<string>): TMiembroAyuda; static;
    class function DeMiembroEnArchivo(const ACarpeta: string; AArchivoId: Integer; const ANombre: string;
      ALinea, AVez: Integer): TMiembroAyuda; static;
    /// <summary>Unidades del uses de un archivo indexado, en su orden.</summary>
    class function UnidadesDe(AArchivoId: Integer): TArray<string>; static;
    /// <summary>Las ALimite páginas que mejor encajan con el texto; ATotal, cuántas encajan.</summary>
    class function Buscar(const ACarpeta, ATexto: string; ALimite: Integer; out ATotal: Integer): TArray<TResultadoAyuda>; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Classes,
  System.IOUtils,
  System.StrUtils,
  FireDAC.Comp.Client,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Datos.Conexion,
  MiGuguel.Indexador.Codificacion,
  MiGuguel.Nucleo.Chm,
  MiGuguel.Nucleo.Editor,
  MiGuguel.Nucleo.RutaLarga,
  MiGuguel.Parsers.Pascal.Cadena;

function RutaLibro(const ACarpeta, ALibro: string): string;
begin
  Result := TPath.Combine(ACarpeta, ALibro + '.chm');
end;

/// <summary>Abre un libro, o nil si no está o Windows no puede con él: los demás siguen sirviendo.</summary>
function Abrir(const ACarpeta, ALibro: string): TArchivoChm;
begin
  Result := nil;
  if (ACarpeta <> '') and TFile.Exists(RutaLibro(ACarpeta, ALibro)) then
    try
      Result := TArchivoChm.Create(RutaLibro(ACarpeta, ALibro));
    except
      on EChm do; // Dañado o bloqueado.
    end;
end;

class function TAyudaDelphi.Carpeta: string;
begin
  Result := TEditorExterno.DelphiInstalado;
  if Result = '' then
    Exit;
  Result := TPath.GetFullPath(TPath.Combine(ExtractFilePath(Result), '..\Help\Doc'));
  if not TFile.Exists(RutaLibro(Result, 'system')) then
    Result := '';
end;

function LeerBytes(const ACarpeta, AId: string; out ALibro, APagina: string; out ABytes: TBytes): Boolean;
var
  LChm: TArchivoChm;
begin
  ABytes := nil;
  if not TNombresAyuda.Partir(AId, ALibro, APagina) then
    Exit(False);
  LChm := Abrir(ACarpeta, ALibro);
  try
    Result := (LChm <> nil) and LChm.Leer(APagina, ABytes);
  finally
    LChm.Free;
  end;
end;

class function TAyudaDelphi.Leer(const ACarpeta, AId: string; out APagina: TPaginaAyuda): Boolean;
var
  LLibro, LPagina: string;
  LBytes: TBytes;
begin
  APagina := Default(TPaginaAyuda);
  Result := LeerBytes(ACarpeta, AId, LLibro, LPagina, LBytes) and not TNombresAyuda.EsImagen(LPagina);
  if Result then
    APagina := TPaginasAyuda.Leer(TPaginasAyuda.Texto(LBytes), LLibro);
end;

class function TAyudaDelphi.Imagen(const ACarpeta, AId: string; out ABytes: TBytes): Boolean;
var
  LLibro, LPagina: string;
begin
  Result := LeerBytes(ACarpeta, AId, LLibro, LPagina, ABytes) and TNombresAyuda.EsImagen(LPagina);
end;

type
  /// <summary>Los libros con páginas de código, abiertos a la vez. Los que faltan se saltan.</summary>
  TLibrosAbiertos = class
  strict private
    FLibros: array[0..TNombresAyuda.LibrosDeCodigo - 1] of TArchivoChm;
  public
    constructor Create(const ACarpeta: string);
    destructor Destroy; override;
    /// <summary>Libro que trae una unidad, o -1.</summary>
    function DeUnidad(const AUnidad: string): Integer;
    /// <summary>El HTML de la página de un nombre completo en un libro.</summary>
    function Leer(ALibro: Integer; const ANombre: string; out AHtml: string): Boolean;
  end;

constructor TLibrosAbiertos.Create(const ACarpeta: string);
var
  I: Integer;
begin
  inherited Create;
  for I := Low(FLibros) to High(FLibros) do
    FLibros[I] := Abrir(ACarpeta, TNombresAyuda.Libros[I]);
end;

destructor TLibrosAbiertos.Destroy;
var
  I: Integer;
begin
  for I := Low(FLibros) to High(FLibros) do
    FLibros[I].Free;
  inherited;
end;

function TLibrosAbiertos.DeUnidad(const AUnidad: string): Integer;
begin
  for Result := Low(FLibros) to High(FLibros) do
    if (FLibros[Result] <> nil) and FLibros[Result].Existe(TNombresAyuda.PaginaDe(AUnidad)) then
      Exit;
  Result := -1;
end;

function TLibrosAbiertos.Leer(ALibro: Integer; const ANombre: string; out AHtml: string): Boolean;
var
  LBytes: TBytes;
begin
  Result := (ALibro >= 0) and (FLibros[ALibro] <> nil) and FLibros[ALibro].Leer(TNombresAyuda.PaginaDe(ANombre), LBytes);
  if Result then
    AHtml := TPaginasAyuda.Texto(LBytes);
end;

function CandidataDe(ALibro: Integer; const ANombre, AHtml: string): TCandidataAyuda;
begin
  Result.Id := TNombresAyuda.Libros[ALibro] + ':' + TNombresAyuda.PaginaDe(ANombre);
  Result.Pagina := TPaginasAyuda.Leer(AHtml, TNombresAyuda.Libros[ALibro]);
end;

class function TAyudaDelphi.DeNombre(const ACarpeta, ANombre: string; const AUnidades: TArray<string>;
  AGenerico: Boolean): TArray<TCandidataAyuda>;
var
  LLibros: TLibrosAbiertos;
  LVistas: TList<string>;
  LCompleta: string;
  I: Integer;
  LGenericas, LResto: TArray<TCandidataAyuda>;

  /// Busca la unidad en los libros y, si está, la página del nombre en ella. True si la unidad está en la ayuda.
  function Mirar(const AUnidad: string): Boolean;
  var
    LLibro: Integer;
    LHtml: string;
  begin
    LLibro := LLibros.DeUnidad(AUnidad);
    Result := LLibro >= 0;
    if not Result or LVistas.Contains(LowerCase(AUnidad)) or not LLibros.Leer(LLibro, AUnidad + '.' + ANombre, LHtml) then
      Exit;
    LVistas.Add(LowerCase(AUnidad));
    if AGenerico and AUnidad.StartsWith('System.Generics', True) then
      LGenericas := LGenericas + [CandidataDe(LLibro, AUnidad + '.' + ANombre, LHtml)]
    else
      LResto := LResto + [CandidataDe(LLibro, AUnidad + '.' + ANombre, LHtml)];
  end;

begin
  Result := nil;
  if not IsValidIdent(ANombre) then
    Exit;
  LLibros := nil;
  LVistas := TList<string>.Create;
  try
    LLibros := TLibrosAbiertos.Create(ACarpeta);
    for I := Integer(High(AUnidades)) downto 0 do
      for LCompleta in TNombresAyuda.ConAmbito(AUnidades[I]) do
        if Mirar(LCompleta) then
          Break;
    Mirar('System');
  finally
    LLibros.Free;
    LVistas.Free;
  end;
  Result := LGenericas + LResto;
end;

type
  /// <summary>Un tipo encontrado: del archivo (Local &gt;= 0) o de la ayuda.</summary>
  TTipoSeguido = record
    Local: Integer;
    Libro: Integer;
    /// <summary>Unidad y nombre, con las mayúsculas de la ayuda si se conocen.</summary>
    Nombre: string;
    EsClase: Boolean;
    /// <summary>«libro:pagina» de sus antecesores.</summary>
    Antecesores: TArray<string>;
  end;

  /// <summary>Sigue una cadena de miembros por la ayuda: el tipo de cada paso dice dónde buscar el siguiente.</summary>
  TSeguidor = class
  strict private const
    MaximoSaltos = 8;
  strict private
    FLibros: TLibrosAbiertos;
    FUnidades: TArray<string>;
    FLocales: TArray<TTipoLocal>;
    function EnUnidad(const AUnidad, ATipo: string; AGenerico: Boolean; const AContexto: TArray<string>; ASaltos: Integer;
      out AHallado: TTipoSeguido; out AUnidadEsta: Boolean): Boolean;
    function MiembroEn(ALibro: Integer; const ATipo, AMiembro: string; AConTipo: Boolean; out AHtml, ANombre: string): Boolean;
    function PorDefecto(const ATipo: TTipoSeguido; out AHtml, ANombre: string; out ALibro: Integer): Boolean;
  public
    constructor Create(const ACarpeta: string; const AUnidades: TArray<string>; const ALocales: TArray<TTipoLocal>);
    destructor Destroy; override;
    /// <summary>Busca un tipo («tlist&lt;» si es genérico) en el archivo y en AContexto, donde manda la última unidad.</summary>
    function Buscar(const ATipo: string; const AContexto: TArray<string>; out AHallado: TTipoSeguido;
      ASaltos: Integer = 0): Boolean;
    /// <summary>
    /// La página de un miembro, en el tipo o en sus antecesores; con AConTipo, la primera que diga de qué tipo es.
    /// APropio: lo declara el archivo.
    /// </summary>
    function Miembro(ATipo: TTipoSeguido; const AMiembro: string; AConTipo: Boolean; out AHtml, ANombre: string;
      out ALibro: Integer; out APropio: Boolean): Boolean;
    /// <summary>El tipo que da un paso de la cadena.</summary>
    function Paso(const ATipo: TTipoSeguido; const APaso: TPasoCadena; out ASiguiente: TTipoSeguido): Boolean;
    /// <summary>El tipo de una variable o el tipo mismo, por su nombre en las unidades del archivo: Application, Exception.</summary>
    function DeOtraUnidad(const ANombre: string; out AHallado: TTipoSeguido): Boolean;
    property Unidades: TArray<string> read FUnidades;
  end;

constructor TSeguidor.Create(const ACarpeta: string; const AUnidades: TArray<string>; const ALocales: TArray<TTipoLocal>);
begin
  inherited Create;
  FLibros := TLibrosAbiertos.Create(ACarpeta);
  FUnidades := ['System'] + AUnidades;
  FLocales := ALocales;
end;

destructor TSeguidor.Destroy;
begin
  FLibros.Free;
  inherited;
end;

/// <summary>El ayudante que da miembros a un tipo básico («S.Trim»), o vacío.</summary>
function AyudanteDe(const ATipo: string): string;
const
  Basicos: array[0..15] of string = ('string', 'unicodestring', 'char', 'widechar', 'integer', 'cardinal', 'int64', 'uint64',
    'byte', 'shortint', 'smallint', 'word', 'boolean', 'single', 'double', 'extended');
begin
  if not MatchStr(ATipo, Basicos) then
    Result := ''
  else if ATipo = 'unicodestring' then
    Result := 'tstringhelper'
  else if ATipo = 'widechar' then
    Result := 'tcharhelper'
  else
    Result := 't' + ATipo + 'helper';
end;

function UnidadDe(const ANombre: string): string;
begin
  Result := Copy(ANombre, 1, ANombre.LastIndexOf('.'));
end;

function TSeguidor.EnUnidad(const AUnidad, ATipo: string; AGenerico: Boolean; const AContexto: TArray<string>;
  ASaltos: Integer; out AHallado: TTipoSeguido; out AUnidadEsta: Boolean): Boolean;
var
  LHtml: string;
  LPagina: TPaginaAyuda;
  LDeclaracion: TDeclaracionSuelta;
begin
  AHallado := Default(TTipoSeguido);
  AHallado.Local := -1;
  AHallado.Libro := FLibros.DeUnidad(AUnidad);
  AUnidadEsta := AHallado.Libro >= 0;
  if not FLibros.Leer(AHallado.Libro, AUnidad + '.' + ATipo, LHtml) then
    Exit(False);
  LPagina := TPaginasAyuda.Leer(LHtml, TNombresAyuda.Libros[AHallado.Libro]);
  LDeclaracion := TCadenaPascal.LeerDeclaracion(LPagina.Declaracion);
  if not LDeclaracion.EsTipo or (LDeclaracion.Generica <> AGenerico) then
    Exit(False);
  if LDeclaracion.Tipo <> '' then
    // Otro nombre para un tipo: «TCaption = type string».
    Exit(Buscar(LDeclaracion.Tipo, AContexto + [AUnidad], AHallado, ASaltos + 1));
  AHallado.Nombre := LPagina.Titulo;
  AHallado.EsClase := LDeclaracion.EsClase;
  AHallado.Antecesores := TPaginasAyuda.Antecesores(LHtml, TNombresAyuda.Libros[AHallado.Libro]);
  Result := True;
end;

function TSeguidor.Buscar(const ATipo: string; const AContexto: TArray<string>; out AHallado: TTipoSeguido;
  ASaltos: Integer): Boolean;
var
  LTipo, LCompleta: string;
  LEsta: Boolean;
  I: Integer;
begin
  AHallado := Default(TTipoSeguido);
  AHallado.Local := -1;
  if (ATipo = '') or (ASaltos > MaximoSaltos) then
    Exit(False);
  LTipo := ATipo.TrimRight(['<']);
  for I := 0 to Integer(High(FLocales)) do
    if SameText(FLocales[I].Nombre, LTipo) then
    begin
      AHallado.Local := I;
      AHallado.Nombre := FLocales[I].Nombre;
      Exit(True);
    end;
  if AyudanteDe(LTipo) <> '' then
    Exit(Buscar(AyudanteDe(LTipo), FUnidades, AHallado, ASaltos + 1));
  for I := Integer(High(AContexto)) downto 0 do
    for LCompleta in TNombresAyuda.ConAmbito(AContexto[I]) do
    begin
      if EnUnidad(LCompleta, LTipo, ATipo.EndsWith('<'), AContexto, ASaltos, AHallado, LEsta) then
        Exit(True);
      if LEsta then
        Break;
    end;
  Result := False;
end;

function TSeguidor.MiembroEn(ALibro: Integer; const ATipo, AMiembro: string; AConTipo: Boolean;
  out AHtml, ANombre: string): Boolean;
var
  LDeclaracion: TDeclaracionSuelta;
begin
  ANombre := ATipo + '.' + AMiembro;
  Result := FLibros.Leer(ALibro, ANombre, AHtml);
  if Result and AConTipo then
  begin
    LDeclaracion := TCadenaPascal.LeerDeclaracion(TPaginasAyuda.Leer(AHtml, TNombresAyuda.Libros[ALibro]).Declaracion);
    Result := (LDeclaracion.Tipo <> '') or LDeclaracion.EsConstructor;
  end;
end;

function TSeguidor.Miembro(ATipo: TTipoSeguido; const AMiembro: string; AConTipo: Boolean; out AHtml, ANombre: string;
  out ALibro: Integer; out APropio: Boolean): Boolean;
var
  LAntecesor, LLibro, LPagina: string;
  LSaltos: Integer;
begin
  APropio := False;
  LSaltos := 0;
  while ATipo.Local >= 0 do
  begin
    APropio := MatchStr(LowerCase(AMiembro), FLocales[ATipo.Local].Nombres);
    Inc(LSaltos);
    if APropio or (LSaltos > MaximoSaltos) then
      Exit(False);
    LAntecesor := FLocales[ATipo.Local].Antecesor;
    if (LAntecesor = '') and FLocales[ATipo.Local].EsClase then
      LAntecesor := 'tobject';
    if not Buscar(LAntecesor, FUnidades, ATipo) then
      Exit(False);
  end;
  ALibro := ATipo.Libro;
  if MiembroEn(ALibro, ATipo.Nombre, AMiembro, AConTipo, AHtml, ANombre) then
    Exit(True);
  for LAntecesor in ATipo.Antecesores do
  begin
    TNombresAyuda.Partir(LAntecesor, LLibro, LPagina);
    ALibro := IndexStr(LLibro, TNombresAyuda.Libros);
    if (ALibro < TNombresAyuda.LibrosDeCodigo) and
      MiembroEn(ALibro, TNombresAyuda.NombreDe(LLibro, LPagina), AMiembro, AConTipo, AHtml, ANombre) then
      Exit(True);
  end;
  // El dibujo de los antecesores puede quedarse corto; TObject no falta nunca.
  ALibro := 0;
  Result := ATipo.EsClase and MiembroEn(ALibro, 'System.TObject', AMiembro, AConTipo, AHtml, ANombre);
end;

function TSeguidor.PorDefecto(const ATipo: TTipoSeguido; out AHtml, ANombre: string; out ALibro: Integer): Boolean;
const
  // Los nombres que llevan en la práctica las propiedades por defecto: la ayuda no tiene una lista.
  Usuales: array[0..8] of string = ('Items', 'Strings', 'Fields', 'Params', 'Columns', 'Chars', 'Values', 'Nodes', 'Item');
var
  LNombre: string;
  LPropio: Boolean;
begin
  for LNombre in Usuales do
    if Miembro(ATipo, LNombre, True, AHtml, ANombre, ALibro, LPropio) and
      TCadenaPascal.LeerDeclaracion(TPaginasAyuda.Leer(AHtml, TNombresAyuda.Libros[ALibro]).Declaracion).PorDefecto then
      Exit(True);
  Result := False;
end;

function TSeguidor.Paso(const ATipo: TTipoSeguido; const APaso: TPasoCadena; out ASiguiente: TTipoSeguido): Boolean;
const
  // Donde están los tipos que devuelven los miembros de la VCL y la RTL, si no son de la unidad del miembro.
  Comunes: array[0..5] of string = ('Data.DB', 'System.UITypes', 'System.Types', 'Vcl.Controls', 'Vcl.Graphics',
    'System.Classes');
var
  LHtml, LNombre, LAntecesor, LLibroAntecesor, LPagina: string;
  LLibro, I: Integer;
  LPropio: Boolean;
  LDeclaracion: TDeclaracionSuelta;
  LContexto: TArray<string>;
  LElemento: TPasoCadena;
  LTipo: TTipoSeguido;
begin
  ASiguiente := Default(TTipoSeguido);
  if APaso.Nombre = TCadenaPascal.Elemento then
    Result := PorDefecto(ATipo, LHtml, LNombre, LLibro)
  else
    Result := Miembro(ATipo, APaso.Nombre, True, LHtml, LNombre, LLibro, LPropio);
  if not Result then
    Exit;
  LDeclaracion := TCadenaPascal.LeerDeclaracion(TPaginasAyuda.Leer(LHtml, TNombresAyuda.Libros[LLibro]).Declaracion);
  if LDeclaracion.EsConstructor then
  begin
    ASiguiente := ATipo;
    Exit(True);
  end;
  LContexto := FUnidades;
  for LPagina in Comunes do
    LContexto := LContexto + [LPagina];
  for I := Integer(High(ATipo.Antecesores)) downto 0 do
  begin
    TNombresAyuda.Partir(ATipo.Antecesores[I], LLibroAntecesor, LAntecesor);
    LContexto := LContexto + [UnidadDe(TNombresAyuda.NombreDe(LLibroAntecesor, LAntecesor))];
  end;
  LContexto := LContexto + [UnidadDe(UnidadDe(LNombre))];
  Result := Buscar(LDeclaracion.Tipo, LContexto, LTipo);
  // «Fields[0]» cuando Fields no lleva índice: el elemento lo da la propiedad por defecto de su tipo.
  if Result and APaso.Indice and not LDeclaracion.Indice then
  begin
    LElemento.Nombre := TCadenaPascal.Elemento;
    LElemento.Indice := False;
    Result := Paso(LTipo, LElemento, ASiguiente);
  end
  else
    ASiguiente := LTipo;
end;

function TSeguidor.DeOtraUnidad(const ANombre: string; out AHallado: TTipoSeguido): Boolean;
var
  LCompleta, LHtml: string;
  LLibro, I: Integer;
  LDeclaracion: TDeclaracionSuelta;
begin
  AHallado := Default(TTipoSeguido);
  for I := Integer(High(FUnidades)) downto 0 do
    for LCompleta in TNombresAyuda.ConAmbito(FUnidades[I]) do
    begin
      LLibro := FLibros.DeUnidad(LCompleta);
      if LLibro < 0 then
        Continue;
      if FLibros.Leer(LLibro, LCompleta + '.' + ANombre, LHtml) then
      begin
        LDeclaracion := TCadenaPascal.LeerDeclaracion(TPaginasAyuda.Leer(LHtml, TNombresAyuda.Libros[LLibro]).Declaracion);
        if LDeclaracion.EsTipo then
          Exit(Buscar(LowerCase(ANombre), FUnidades, AHallado));
        Exit(Buscar(LDeclaracion.Tipo, FUnidades + [LCompleta], AHallado));
      end;
      Break;
    end;
  Result := False;
end;

class function TAyudaDelphi.DeMiembro(const ACarpeta, ATexto, ANombre: string; ALinea, AVez: Integer;
  const AUnidades: TArray<string>): TMiembroAyuda;
var
  LCadena: TCadenaPunto;
  LSeguidor: TSeguidor;
  LTipo, LSiguiente: TTipoSeguido;
  LPasos: TArray<TPasoCadena>;
  LHtml, LNombre: string;
  LLibro, I: Integer;
  LPropio: Boolean;
begin
  Result := Default(TMiembroAyuda);
  LCadena := TCadenaPascal.Delante(ATexto, ANombre, ALinea, AVez);
  Result.Delante := LCadena.Texto;
  if not LCadena.Valida then
    Exit;
  LPasos := LCadena.Pasos;
  LSeguidor := TSeguidor.Create(ACarpeta, AUnidades, TCadenaPascal.TiposDe(ATexto));
  try
    if LCadena.Tipo <> '' then
    begin
      if not LSeguidor.Buscar(LCadena.Tipo, LSeguidor.Unidades, LTipo) then
      begin
        if Length(LPasos) = 0 then
        begin
          Result.Estado := emOtroTipo;
          Result.Tipo := LCadena.Tipo.TrimRight(['<']);
        end;
        Exit;
      end;
    end
    else
    begin
      // El primer nombre no está en el archivo: un tipo básico, algo heredado por la clase o un nombre de otra unidad.
      if AyudanteDe(LowerCase(LPasos[0].Nombre)) <> '' then
      begin
        if not LSeguidor.Buscar(LowerCase(LPasos[0].Nombre), LSeguidor.Unidades, LTipo) then
          Exit;
      end
      else if LSeguidor.Buscar(LCadena.Clase, LSeguidor.Unidades, LTipo) and
        LSeguidor.Paso(LTipo, LPasos[0], LSiguiente) then
        LTipo := LSiguiente
      else if LPasos[0].Indice or not LSeguidor.DeOtraUnidad(LPasos[0].Nombre, LTipo) then
        Exit;
      Delete(LPasos, 0, 1);
    end;
    for I := 0 to Integer(High(LPasos)) do
    begin
      if not LSeguidor.Paso(LTipo, LPasos[I], LSiguiente) then
        Exit;
      LTipo := LSiguiente;
    end;
    Result.Tipo := LTipo.Nombre;
    if LSeguidor.Miembro(LTipo, ANombre, False, LHtml, LNombre, LLibro, LPropio) then
    begin
      Result.Estado := emHallado;
      Result.Candidata := CandidataDe(LLibro, LNombre, LHtml);
    end
    else if LPropio or (LTipo.Local >= 0) then
      Result.Estado := emOtroTipo
    else
      Result.Estado := emNoEsta;
  finally
    LSeguidor.Free;
  end;
end;

class function TAyudaDelphi.DeMiembroEnArchivo(const ACarpeta: string; AArchivoId: Integer; const ANombre: string;
  ALinea, AVez: Integer): TMiembroAyuda;
var
  LRuta, LTexto: string;
begin
  Result := Default(TMiembroAyuda);
  LRuta := TBuscador.RutaArchivo(AArchivoId);
  if (LRuta = '') or not TRutaLarga.ExisteArchivo(LRuta) then
    Exit;
  try
    if TDetectorCodificacion.DetectarParaLeer(TRutaLarga.LeerBytes(LRuta), LTexto) = cdBinario then
      Exit;
  except
    on E: EStreamError do
      Exit; // Otro programa lo tiene abierto.
  end;
  Result := DeMiembro(ACarpeta, LTexto, ANombre, ALinea, AVez, UnidadesDe(AArchivoId));
end;

class function TAyudaDelphi.UnidadesDe(AArchivoId: Integer): TArray<string>;
var
  LConsulta: TFDQuery;
begin
  Result := nil;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      // El indexador las guarda en el orden del uses.
      LConsulta.Open('SELECT nombre FROM dependencias WHERE archivo_id = ? ORDER BY rowid', [AArchivoId]);
      while not LConsulta.Eof do
      begin
        Result := Result + [LConsulta.Fields[0].AsString];
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;

class function TAyudaDelphi.Buscar(const ACarpeta, ATexto: string; ALimite: Integer;
  out ATotal: Integer): TArray<TResultadoAyuda>;
var
  LHalladas: TList<TResultadoAyuda>;
  LLibro: string;
  LChm: TArchivoChm;
begin
  LHalladas := TList<TResultadoAyuda>.Create;
  try
    for LLibro in TNombresAyuda.Libros do
    begin
      LChm := Abrir(ACarpeta, LLibro);
      if LChm = nil then
        Continue;
      try
        LChm.Recorrer(
          procedure(APagina: string)
          var
            LResultado: TResultadoAyuda;
          begin
            if not TNombresAyuda.SeBusca(APagina) then
              Exit;
            LResultado.Nombre := TNombresAyuda.NombreDe(LLibro, APagina);
            LResultado.Puntos := TNombresAyuda.Puntos(LResultado.Nombre, ATexto);
            if LResultado.Puntos = 0 then
              Exit;
            LResultado.Id := LLibro + ':' + APagina;
            LHalladas.Add(LResultado);
          end);
      finally
        LChm.Free;
      end;
    end;
    LHalladas.Sort(TComparer<TResultadoAyuda>.Construct(
      function(const A, B: TResultadoAyuda): Integer
      begin
        Result := B.Puntos - A.Puntos;
        if Result = 0 then
          Result := CompareText(A.Nombre, B.Nombre);
      end));
    ATotal := Integer(LHalladas.Count);
    if LHalladas.Count > ALimite then
      LHalladas.DeleteRange(ALimite, LHalladas.Count - ALimite);
    Result := LHalladas.ToArray;
  finally
    LHalladas.Free;
  end;
end;

end.
