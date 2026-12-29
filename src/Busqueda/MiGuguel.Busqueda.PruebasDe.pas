// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.PruebasDe;

// Qué fixtures de DUnitX ejercitan una unidad, para lanzarlas solas con --run en vez de toda la suite.
// El índice no sirve aquí: un trabajo suele excluir tests\ de la indexación (el de MiGuguel lo hace). Se cruza por
// nombre sobre los .pas de la carpeta de pruebas, como tools\unidades-sin-prueba.ps1: una prueba «ejercita» una unidad si
// su texto menciona el nombre completo de la unidad. Es una aproximación: un comentario también cuenta. Sin base de datos.

interface

uses
  System.SysUtils;

type
  /// <summary>Una fixture de DUnitX: la unidad de pruebas que la declara y su clase.</summary>
  TFixturePrueba = record
    Unidad: string;
    Clase: string;
    /// <summary>El nombre con el que se pide a DUnitX (--run:): «Unidad.Clase».</summary>
    function NombreCompleto: string;
  end;

  /// <summary>Un archivo de pruebas que menciona la unidad, con sus fixtures.</summary>
  TArchivoDePruebas = record
    Ruta: string;
    Fixtures: TArray<TFixturePrueba>;
  end;

  TPruebasDe = class sealed
  public
    /// <summary>True si el texto menciona la unidad con su nombre completo, y no como parte de otro nombre.</summary>
    class function Menciona(const ATexto, AUnidad: string): Boolean; static;
    /// <summary>
    /// Las fixtures de un archivo de pruebas: las clases que llevan [TestFixture]. El nombre de su unidad sale de la
    /// cláusula «unit»; si no se encuentra, se usa ANombreArchivo (sin extensión).
    /// </summary>
    class function Fixtures(const ATexto, ANombreArchivo: string): TArray<TFixturePrueba>; static;
    /// <summary>True si solo lleva letras, cifras, guion bajo y puntos: lo único que puede ir en un nombre de DUnitX.</summary>
    class function NombreValido(const ANombre: string): Boolean; static;
    /// <summary>Los nombres completos separados por comas, para --run:. Se salta los que no sean válidos.</summary>
    class function Filtro(const AFixtures: TArray<TFixturePrueba>): string; static;
    /// <summary>
    /// Los .pas de ACarpetaPruebas que mencionan la unidad y declaran alguna fixture, por orden de nombre. Vacío si la
    /// carpeta no existe.
    /// </summary>
    class function Buscar(const ACarpetaPruebas, AUnidad: string): TArray<TArchivoDePruebas>; static;
    /// <summary>True si es un nombre de fixture de DUnitX con la forma Unidad.Clase: solo letras, cifras y guion bajo, con al menos un punto.</summary>
    class function EsNombreDeFixture(const ANombre: string): Boolean; static;
    /// <summary>True si el texto declara la clase (Clase = class ...). Para comprobar que una fixture existe antes de lanzarla.</summary>
    class function DeclaraLaClase(const ATexto, AClase: string): Boolean; static;
    /// <summary>El ejecutable de pruebas de la carpeta (*Tests.exe), o vacío si no hay.</summary>
    class function Ejecutable(const ACarpetaPruebas: string): string; static;
    /// <summary>
    /// De ARutas, las que se modificaron después que el ejecutable: ese ejecutable puede no llevar sus cambios. Vacío si
    /// está al día.
    /// </summary>
    class function MasNuevosQueElEjecutable(const AEjecutable: string; const ARutas: TArray<string>): TArray<string>;
      static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.IOUtils,
  System.RegularExpressions,
  System.StrUtils;

function TFixturePrueba.NombreCompleto: string;
begin
  Result := Unidad + '.' + Clase;
end;

function Lineas(const ATexto: string): TArray<string>;
begin
  Result := ATexto.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
end;

class function TPruebasDe.Menciona(const ATexto, AUnidad: string): Boolean;
begin
  if (Trim(AUnidad) = '') or (ATexto = '') then
    Exit(False);
  Result := TRegEx.IsMatch(ATexto, '(?<![\w.])' + TRegEx.Escape(Trim(AUnidad)) + '(?![\w.])', [roIgnoreCase]);
end;

class function TPruebasDe.Fixtures(const ATexto, ANombreArchivo: string): TArray<TFixturePrueba>;
var
  LLista: TList<TFixturePrueba>;
  LLinea, LLimpia, LUnidad: string;
  LCoincidencia: TMatch;
  LPendiente: Boolean;
  LFixture: TFixturePrueba;
begin
  // El nombre de la unidad sale de su cláusula «unit»; si no se halla, vale el del archivo.
  LCoincidencia := TRegEx.Match(ATexto, '^\s*unit\s+([A-Za-z0-9_.]+)\s*;', [roIgnoreCase, roMultiLine]);
  if LCoincidencia.Success then
    LUnidad := LCoincidencia.Groups[1].Value
  else
    LUnidad := ChangeFileExt(ANombreArchivo, '');
  LPendiente := False;
  LLista := TList<TFixturePrueba>.Create;
  try
    for LLinea in Lineas(ATexto) do
    begin
      LLimpia := Trim(LLinea);
      if LLimpia = '' then
        Continue;
      if StartsText('[TestFixture', LLimpia) then
      begin
        LPendiente := True;
        Continue;
      end;
      if not LPendiente then
        Continue;
      // Entre el atributo y la clase puede haber otros atributos o comentarios.
      if (LLimpia[1] = '[') or (LLimpia[1] = '{') or StartsText('//', LLimpia) or StartsText('(*', LLimpia) then
        Continue;
      LCoincidencia := TRegEx.Match(LLimpia, '^([A-Za-z_][A-Za-z0-9_]*)\s*=\s*class\b', [roIgnoreCase]);
      if LCoincidencia.Success then
      begin
        LFixture.Unidad := LUnidad;
        LFixture.Clase := LCoincidencia.Groups[1].Value;
        LLista.Add(LFixture);
      end;
      LPendiente := False;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TPruebasDe.EsNombreDeFixture(const ANombre: string): Boolean;
begin
  Result := TRegEx.IsMatch(ANombre, '^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$');
end;

class function TPruebasDe.DeclaraLaClase(const ATexto, AClase: string): Boolean;
begin
  Result := (AClase <> '') and TRegEx.IsMatch(ATexto, '(?m)^\s*' + TRegEx.Escape(AClase) + '\s*=\s*class\b');
end;

class function TPruebasDe.NombreValido(const ANombre: string): Boolean;
var
  LCaracter: Char;
begin
  Result := ANombre <> '';
  for LCaracter in ANombre do
    if not (CharInSet(LCaracter, ['A'..'Z', 'a'..'z', '0'..'9', '_', '.'])) then
      Exit(False);
end;

class function TPruebasDe.Filtro(const AFixtures: TArray<TFixturePrueba>): string;
var
  LFixture: TFixturePrueba;
  LNombre: string;
begin
  Result := '';
  for LFixture in AFixtures do
  begin
    LNombre := LFixture.NombreCompleto;
    if not NombreValido(LNombre) then
      Continue;
    if Result <> '' then
      Result := Result + ',';
    Result := Result + LNombre;
  end;
end;

class function TPruebasDe.Buscar(const ACarpetaPruebas, AUnidad: string): TArray<TArchivoDePruebas>;
var
  LLista: TList<TArchivoDePruebas>;
  LRuta, LTexto: string;
  LArchivo: TArchivoDePruebas;
begin
  Result := nil;
  if (Trim(AUnidad) = '') or not TDirectory.Exists(ACarpetaPruebas) then
    Exit;
  LLista := TList<TArchivoDePruebas>.Create;
  try
    for LRuta in TDirectory.GetFiles(ACarpetaPruebas, '*.pas', TSearchOption.soTopDirectoryOnly) do
    begin
      try
        LTexto := TFile.ReadAllText(LRuta, TEncoding.UTF8);
      except
        on Exception do
          try
            LTexto := TFile.ReadAllText(LRuta, TEncoding.ANSI);
          except
            on Exception do
              Continue;
          end;
      end;
      if not Menciona(LTexto, AUnidad) then
        Continue;
      LArchivo.Ruta := LRuta;
      LArchivo.Fixtures := Fixtures(LTexto, ExtractFileName(LRuta));
      if Length(LArchivo.Fixtures) > 0 then
        LLista.Add(LArchivo);
    end;
    LLista.Sort(TComparer<TArchivoDePruebas>.Construct(
      function(const A, B: TArchivoDePruebas): Integer
      begin
        Result := CompareText(A.Ruta, B.Ruta);
      end));
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TPruebasDe.Ejecutable(const ACarpetaPruebas: string): string;
var
  LRutas: TArray<string>;
begin
  Result := '';
  if not TDirectory.Exists(ACarpetaPruebas) then
    Exit;
  LRutas := TDirectory.GetFiles(ACarpetaPruebas, '*Tests.exe', TSearchOption.soTopDirectoryOnly);
  if Length(LRutas) = 0 then
    Exit;
  TArray.Sort<string>(LRutas);
  Result := LRutas[0];
end;

class function TPruebasDe.MasNuevosQueElEjecutable(const AEjecutable: string;
  const ARutas: TArray<string>): TArray<string>;
var
  LLista: TList<string>;
  LRuta: string;
  LFechaEjecutable: TDateTime;
begin
  Result := nil;
  if (AEjecutable = '') or not TFile.Exists(AEjecutable) then
    Exit;
  LFechaEjecutable := TFile.GetLastWriteTime(AEjecutable);
  LLista := TList<string>.Create;
  try
    for LRuta in ARutas do
      if TFile.Exists(LRuta) and (TFile.GetLastWriteTime(LRuta) > LFechaEjecutable) then
        LLista.Add(LRuta);
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

end.
