// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Parsers.Python;

interface

uses
  MiGuguel.Parsers.Interfaz;

type
  /// <summary>
  /// Analizador heurístico de Python por líneas. Símbolos: class (clase), def y async def (function; __init__
  /// es constructor; -> None, procedure; propiedades con @property o .setter, property) y constantes de módulo
  /// (NOMBRE = valor, const). El fin de un bloque lo da la sangría. Los decoradores de la línea previa forman
  /// parte del símbolo. Comentarios y cadenas (también las triples) no producen símbolos ni referencias.
  /// Módulos: cada archivo es un módulo con el nombre de su paquete (harness2.core.report; un __init__.py es su paquete).
  /// Analizar deja los import como están escritos y CompletarModulo, que conoce la ruta, los resuelve contra el disco:
  /// los relativos (from ..core import x) desde la carpeta del archivo, los absolutos buscando hacia arriba, y lo que
  /// no es del proyecto queda por su paquete de primer nivel (os, json). Público: lo que no empieza por «_», salvo los
  /// __dunder__.
  /// </summary>
  TAnalizadorPython = class(TInterfacedObject, IAnalizadorArchivo, IAnalizadorConModulo)
  public
    function Extensiones: TArray<string>;
    function Analizar(const ATexto: string): TResultadoAnalisis;
    /// <summary>Añade el símbolo «unit» del módulo y resuelve sus dependencias contra el disco.</summary>
    procedure CompletarModulo(const ARuta, ARaiz: string; var AResultado: TResultadoAnalisis);
    /// <summary>
    /// Nombre del módulo de un archivo .py: el de su paquete más su nombre (harness2.core.report), subiendo mientras las
    /// carpetas tengan __init__.py. Un script sin paquete se nombra con su carpeta relativa a ARaiz (scripts.alta), para
    /// que dos scripts con el mismo nombre en carpetas distintas no se confundan. Un __init__.py, su paquete.
    /// </summary>
    class function ModuloDeRuta(const ARuta, ARaiz: string): string; static;
  end;

implementation

uses
  System.Character,
  System.Generics.Collections,
  System.IOUtils,
  System.Math,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Parsers.Lexico;

type
  /// <summary>Un bloque abierto (clase o función) con la sangría de su cabecera.</summary>
  TBloquePython = record
    Simbolo: Integer;
    Sangria: Integer;
  end;

/// <summary>Identificador que empieza en APos (saltando espacios). Vacío si no hay.</summary>
function IdentificadorTras(const ATexto: string; APos: Integer): string;
var
  I: Integer;
begin
  Result := '';
  I := APos;
  while (I <= Length(ATexto)) and (ATexto[I] = ' ') do
    Inc(I);
  while (I <= Length(ATexto)) and (ATexto[I].IsLetterOrDigit or (ATexto[I] = '_')) do
  begin
    Result := Result + ATexto[I];
    Inc(I);
  end;
end;

/// <summary>NOMBRE = valor a nivel de módulo: identificador en mayúsculas (con dígitos o «_») y asignación simple.</summary>
function EsConstantePython(const ATrim: string; out ANombre: string): Boolean;
var
  C: Char;
  LTieneLetra: Boolean;
  LResto: string;
begin
  Result := False;
  ANombre := IdentificadorTras(ATrim, 1);
  if ANombre = '' then
    Exit;
  LTieneLetra := False;
  for C in ANombre do
  begin
    if CharInSet(C, ['A' .. 'Z']) then
      LTieneLetra := True
    else if not CharInSet(C, ['0' .. '9', '_']) then
      Exit;
  end;
  if not LTieneLetra then
    Exit;
  LResto := Trim(Copy(ATrim, Length(ANombre) + 1, MaxInt));
  Result := (LResto <> '') and (LResto[1] = '=') and ((Length(LResto) < 2) or (LResto[2] <> '='));
end;

/// <summary>Un decorador indica propiedad: @property, @x.setter, @x.getter, @x.deleter, @cached_property.</summary>
function EsPropiedadPython(const ADecoradores: string): Boolean;
begin
  Result := ContainsText(ADecoradores, '@property') or ContainsText(ADecoradores, '.setter') or
    ContainsText(ADecoradores, '.getter') or ContainsText(ADecoradores, '.deleter') or
    ContainsText(ADecoradores, 'cached_property');
end;

/// <summary>Línea que solo puede empezar una declaración (nunca una continuación entre paréntesis).</summary>
function EsInicioDeclaracion(const ATrim: string): Boolean;
begin
  Result := ATrim.StartsWith('def ') or ATrim.StartsWith('async def ') or ATrim.StartsWith('class ') or
    ATrim.StartsWith('@');
end;

/// <summary>Convención de Python: lo que empieza por «_» es privado, salvo los nombres especiales __x__.</summary>
function EsPublicoPython(const ANombre: string): Boolean;
begin
  Result := not ANombre.StartsWith('_') or
    ((Length(ANombre) > 4) and ANombre.StartsWith('__') and ANombre.EndsWith('__'));
end;

/// <summary>True si ANombre es un identificador de Python.</summary>
function EsIdentificadorPython(const ANombre: string): Boolean;
var
  C: Char;
begin
  Result := ANombre <> '';
  for C in ANombre do
    if not (C.IsLetterOrDigit or (C = '_')) then
      Exit(False);
end;

/// <summary>Nombre de módulo con puntos (a.b.c) sin alias, paréntesis ni espacios. Vacío si no es un nombre válido.</summary>
function NombreDeModulo(const ANombre: string): string;
var
  LNombre, LParte: string;
  LPosicion: Integer;
begin
  LNombre := Trim(ANombre);
  LPosicion := Pos(' as ', LNombre);
  if LPosicion > 0 then
    LNombre := Trim(Copy(LNombre, 1, LPosicion - 1));
  Result := Trim(LNombre.Replace('(', '').Replace(')', ''));
  if Result = '' then
    Exit;
  for LParte in Result.Split(['.']) do
    if not EsIdentificadorPython(LParte) then
      Exit('');
end;

/// <summary>
/// Especificaciones de módulo de una línea import o from ... import (ya sin comentarios ni cadenas), tal como están
/// escritas: «a.b.c», «.hermano», «..nucleo.x». Un «?» delante marca un candidato: en from x import y, «y» puede ser un
/// submódulo o un nombre dentro de x, y solo cuenta si resulta ser un archivo del proyecto (ver CompletarModulo).
/// </summary>
procedure EspecificacionesDeImport(const ATrim: string; AEspecs: TList<string>);
var
  LResto, LOrigen, LNombres, LParte, LNombre, LPuntos, LRaiz: string;
  LPosicion: Integer;
begin
  if ATrim.StartsWith('import ') then
  begin
    for LParte in Copy(ATrim, 8, MaxInt).Split([',']) do
    begin
      LNombre := NombreDeModulo(LParte);
      if LNombre <> '' then
        AEspecs.Add(LNombre);
    end;
  end
  else if ATrim.StartsWith('from ') then
  begin
    LResto := Copy(ATrim, 6, MaxInt);
    LPosicion := Pos(' import ', LResto);
    if LPosicion = 0 then
      Exit;
    LOrigen := Trim(Copy(LResto, 1, LPosicion - 1));
    LNombres := Trim(Copy(LResto, LPosicion + 8, MaxInt));
    LRaiz := LOrigen.TrimLeft(['.']);
    LPuntos := StringOfChar('.', Length(LOrigen) - Length(LRaiz));
    if LRaiz <> '' then
    begin
      LRaiz := NombreDeModulo(LRaiz);
      if (LRaiz = '') or (LRaiz = '__future__') then
        Exit;
      AEspecs.Add(LPuntos + LRaiz);
    end;
    for LParte in LNombres.Split([',']) do
    begin
      LNombre := NombreDeModulo(LParte);
      if (LNombre = '') or (Pos('.', LNombre) > 0) then
        Continue;
      if LRaiz <> '' then
        AEspecs.Add('?' + LPuntos + LRaiz + '.' + LNombre)
      else
        AEspecs.Add('?' + LPuntos + LNombre);
    end;
  end;
end;

const
  /// <summary>Carpetas que se suben buscando la raíz de un import absoluto (la del proyecto, o la de un paquete).</summary>
  MaxNivelesBusqueda = 6;

/// <summary>Archivo del módulo ADirectorio\partes: nombre.py o nombre\__init__.py. Vacío si no existe.</summary>
function ArchivoDeModulo(const ADirectorio: string; const APartes: TArray<string>): string;
var
  LBase: string;
  I: Integer;
begin
  LBase := ADirectorio;
  for I := 0 to Integer(High(APartes)) do
    LBase := TPath.Combine(LBase, APartes[I]);
  if TFile.Exists(LBase + '.py') then
    Exit(LBase + '.py');
  if TFile.Exists(TPath.Combine(LBase, '__init__.py')) then
    Exit(TPath.Combine(LBase, '__init__.py'));
  Result := '';
end;

function CarpetaPadre(const ADirectorio: string): string;
begin
  Result := ExcludeTrailingPathDelimiter(ExtractFilePath(ExcludeTrailingPathDelimiter(ADirectorio)));
end;

/// <summary>
/// Carpeta relativa a la raíz del trabajo como nombre con puntos («pk\otro» → «pk.otro»). Vacía si es la propia raíz,
/// está fuera de ella o no hay raíz. Distingue los scripts sin __init__.py que se llaman igual.
/// </summary>
function CarpetaComoModulo(const ARaiz, ADirectorio: string): string;
var
  LRelativa: string;
begin
  Result := '';
  if ARaiz = '' then
    Exit;
  LRelativa := ExcludeTrailingPathDelimiter(ExtractRelativePath(IncludeTrailingPathDelimiter(ARaiz),
    IncludeTrailingPathDelimiter(ADirectorio)));
  if (LRelativa = '') or (LRelativa = '.') or LRelativa.StartsWith('..') or (Pos(':', LRelativa) > 0) then
    Exit;
  Result := LRelativa.Replace('\', '.');
end;

class function TAnalizadorPython.ModuloDeRuta(const ARuta, ARaiz: string): string;
var
  LDir, LCadena, LNombre, LPadre: string;
  LEsInit: Boolean;
begin
  LNombre := TPath.GetFileNameWithoutExtension(ARuta);
  LEsInit := SameText(LNombre, '__init__');
  LDir := ExcludeTrailingPathDelimiter(ExtractFilePath(ARuta));
  LCadena := '';
  // Sube mientras la carpeta sea un paquete (tenga __init__.py): su nombre se antepone al del módulo.
  while (LDir <> '') and TFile.Exists(TPath.Combine(LDir, '__init__.py')) do
  begin
    if LCadena = '' then
      LCadena := ExtractFileName(LDir)
    else
      LCadena := ExtractFileName(LDir) + '.' + LCadena;
    LPadre := CarpetaPadre(LDir);
    if (LPadre = '') or SameText(LPadre, LDir) then
      Break;
    LDir := LPadre;
  end;
  if LEsInit then
  begin
    // Un __init__.py es su paquete; si no se puede comprobar en disco, el nombre de su carpeta.
    if LCadena = '' then
      LCadena := ExtractFileName(ExcludeTrailingPathDelimiter(ExtractFilePath(ARuta)));
    Result := LCadena;
  end
  else if LCadena <> '' then
    Result := LCadena + '.' + LNombre
  else
  begin
    // Script sin paquete: su carpeta relativa a la raíz lo distingue de otros con el mismo nombre.
    LCadena := CarpetaComoModulo(ARaiz, ExtractFilePath(ARuta));
    if LCadena = '' then
      Result := LNombre
    else
      Result := LCadena + '.' + LNombre;
  end;
end;

/// <summary>Import relativo (from .x, from ..x.y): sube ANiveles-1 carpetas desde la del archivo. Vacío si no existe.</summary>
function ResolverRelativo(const ADirectorio, ARaiz: string; ANiveles: Integer; const APartes: TArray<string>): string;
var
  LDir, LArchivo: string;
  I: Integer;
begin
  Result := '';
  if Length(APartes) = 0 then
    Exit;
  LDir := ExcludeTrailingPathDelimiter(ADirectorio);
  for I := 2 to ANiveles do
    LDir := CarpetaPadre(LDir);
  LArchivo := ArchivoDeModulo(LDir, APartes);
  if LArchivo <> '' then
    Result := TAnalizadorPython.ModuloDeRuta(LArchivo, ARaiz);
end;

/// <summary>
/// Import absoluto (import a.b.c): busca a/b/c.py o a/b/c/__init__.py en la carpeta del archivo y en las de arriba,
/// porque la raíz desde la que se importa no se conoce (src, la raíz del proyecto...). Vacío si no está en el disco.
/// </summary>
function ResolverAbsoluto(const ADirectorio, ARaiz: string; const APartes: TArray<string>): string;
var
  LDir, LArchivo, LPadre: string;
  I: Integer;
begin
  Result := '';
  LDir := ExcludeTrailingPathDelimiter(ADirectorio);
  for I := 1 to MaxNivelesBusqueda do
  begin
    LArchivo := ArchivoDeModulo(LDir, APartes);
    if LArchivo <> '' then
      Exit(TAnalizadorPython.ModuloDeRuta(LArchivo, ARaiz));
    LPadre := CarpetaPadre(LDir);
    if (LPadre = '') or SameText(LPadre, LDir) then
      Break;
    LDir := LPadre;
  end;
end;

function TAnalizadorPython.Extensiones: TArray<string>;
begin
  Result := ['py', 'pyw'];
end;

procedure TAnalizadorPython.CompletarModulo(const ARuta, ARaiz: string; var AResultado: TResultadoAnalisis);
var
  LModulo: TSimboloAnalizado;
  LDependencias: TList<TDependenciaAnalizada>;
  LVistos: THashSet<string>;
  LDependencia, LResuelta: TDependenciaAnalizada;
  LDirectorio, LEspec, LResto, LNombre: string;
  LPartes: TArray<string>;
  LPuntos: Integer;
  LCandidato: Boolean;
begin
  LModulo := Default(TSimboloAnalizado);
  LModulo.Nombre := ModuloDeRuta(ARuta, ARaiz);
  if LModulo.Nombre = '' then
    Exit;
  LModulo.Tipo := 'unit';
  // «Python» en la firma marca los módulos con nombre de paquete: el motor reanaliza los .py indexados sin ella.
  LModulo.Firma := 'módulo Python v2 ' + LModulo.Nombre;
  LModulo.LineaInicio := 1;
  LModulo.LineaFin := Max(1, Integer(Length(AResultado.Lineas)));
  LModulo.Publico := True;
  // Al final: los fragmentos apuntan a los símbolos por su índice.
  AResultado.Simbolos := AResultado.Simbolos + [LModulo];

  // Las dependencias llegan como se escribieron en el import; aquí se resuelven contra el disco.
  LDirectorio := ExtractFilePath(ARuta);
  LDependencias := TList<TDependenciaAnalizada>.Create;
  LVistos := THashSet<string>.Create;
  try
    for LDependencia in AResultado.Dependencias do
    begin
      LEspec := LDependencia.Nombre;
      LCandidato := LEspec.StartsWith('?');
      if LCandidato then
        LEspec := Copy(LEspec, 2, MaxInt);
      LResto := LEspec.TrimLeft(['.']);
      LPuntos := Length(LEspec) - Length(LResto);
      if LResto = '' then
        Continue;
      LPartes := LResto.Split(['.']);
      if LPuntos > 0 then
        LNombre := ResolverRelativo(LDirectorio, ARaiz, LPuntos, LPartes)
      else
      begin
        LNombre := ResolverAbsoluto(LDirectorio, ARaiz, LPartes);
        // Fuera del proyecto: se queda por su paquete de primer nivel (os, json...). Un candidato que no es archivo
        // del proyecto no es nada (era un nombre dentro del módulo).
        if (LNombre = '') and not LCandidato then
          LNombre := LPartes[0];
      end;
      if (LNombre = '') or SameText(LNombre, LModulo.Nombre) then
        Continue;
      if LVistos.Add(LowerCase(LNombre)) then
      begin
        LResuelta.Nombre := LNombre;
        LResuelta.Seccion := LDependencia.Seccion;
        LDependencias.Add(LResuelta);
      end;
    end;
    AResultado.Dependencias := LDependencias.ToArray;
  finally
    LVistos.Free;
    LDependencias.Free;
  end;
end;

function TAnalizadorPython.Analizar(const ATexto: string): TResultadoAnalisis;
var
  LOriginales, LLimpias: TArray<string>;
  LSimbolos: TList<TSimboloAnalizado>;
  LPila: TList<TBloquePython>;
  LReservadas, LVistas: THashSet<string>;
  LReferencias: TList<TReferenciaAnalizada>;
  LOpciones: TOpcionesLexicas;
  LSimbolo: TSimboloAnalizado;
  LBloque: TBloquePython;
  LModulos: TList<string>;
  LModulosVistos: THashSet<string>;
  LDependencias: TList<TDependenciaAnalizada>;
  LDependencia: TDependenciaAnalizada;
  LModulo: string;
  I, L, N, LSangria, LParentesis, LInicioPendiente, LUltima, LConstante, LIndice, LInicio: Integer;
  LTexto, LTrim, LNombre, LPadre, LDecoradores, LTipo, LFirma: string;

  procedure CerrarTope(ALinea: Integer);
  var
    LBloqueCerrado: TBloquePython;
    LSimboloCerrado: TSimboloAnalizado;
  begin
    LBloqueCerrado := LPila[LPila.Count - 1];
    LPila.Delete(LPila.Count - 1);
    LSimboloCerrado := LSimbolos[LBloqueCerrado.Simbolo];
    LSimboloCerrado.LineaFin := Max(LSimboloCerrado.LineaInicio, ALinea);
    LSimbolos[LBloqueCerrado.Simbolo] := LSimboloCerrado;
  end;

  procedure Agregar(const ANombre, ATipo, APadre, AFirma: string; AInicio, AFin: Integer);
  begin
    LSimbolo := Default(TSimboloAnalizado);
    LSimbolo.Nombre := ANombre;
    LSimbolo.Tipo := ATipo;
    LSimbolo.Padre := APadre;
    LSimbolo.Firma := AFirma;
    LSimbolo.LineaInicio := AInicio;
    LSimbolo.LineaFin := AFin;
    LSimbolo.Publico := EsPublicoPython(ANombre);
    LSimbolos.Add(LSimbolo);
    LIndice := Integer(LSimbolos.Count) - 1;
  end;

begin
  LOriginales := TLineas.Dividir(ATexto);
  LOpciones := Default(TOpcionesLexicas);
  LOpciones.ComentarioLinea := '#';
  LOpciones.TriplesComillas := True;
  LLimpias := TLexicoCodigo.Limpiar(LOriginales, LOpciones);

  LSimbolos := TList<TSimboloAnalizado>.Create;
  LPila := TList<TBloquePython>.Create;
  LReferencias := TList<TReferenciaAnalizada>.Create;
  LReservadas := TLexicoCodigo.Conjunto(['and', 'as', 'assert', 'async', 'await', 'break', 'class', 'continue',
    'def', 'del', 'elif', 'else', 'except', 'False', 'finally', 'for', 'from', 'global', 'if', 'import', 'in', 'is',
    'lambda', 'None', 'nonlocal', 'not', 'or', 'pass', 'raise', 'return', 'True', 'try', 'while', 'with', 'yield']);
  LVistas := THashSet<string>.Create;
  LModulos := TList<string>.Create;
  LModulosVistos := THashSet<string>.Create;
  LDependencias := TList<TDependenciaAnalizada>.Create;
  try
    N := Integer(Length(LOriginales));
    LParentesis := 0;
    LInicioPendiente := 0;
    LUltima := 0;
    LConstante := -1;
    LDecoradores := '';
    for I := 0 to N - 1 do
    begin
      L := I + 1;
      LTexto := LLimpias[I];
      LTrim := Trim(LTexto);
      TLexicoCodigo.AgregarReferencias(LTexto, L, LReservadas, LVistas, LReferencias);
      if LTrim = '' then
        Continue;

      // Dentro de paréntesis abiertos la sangría no cuenta. Si la línea empieza una declaración, el paréntesis
      // anterior estaba mal cerrado y se descarta para no perder el resto del archivo.
      if (LParentesis > 0) and EsInicioDeclaracion(LTrim) then
      begin
        LParentesis := 0;
        LConstante := -1;
      end;
      if LParentesis > 0 then
      begin
        LParentesis := Max(0, LParentesis + TLexicoCodigo.SaldoParentesis(LTexto));
        LUltima := L;
        if LConstante >= 0 then
        begin
          LSimbolo := LSimbolos[LConstante];
          LSimbolo.LineaFin := L;
          LSimbolos[LConstante] := LSimbolo;
          if LParentesis = 0 then
            LConstante := -1;
        end;
        Continue;
      end;

      LSangria := TLexicoCodigo.Sangria(LTexto);
      // Los bloques con una sangría mayor o igual que esta línea han terminado.
      while (LPila.Count > 0) and (LSangria <= LPila[LPila.Count - 1].Sangria) do
        CerrarTope(LUltima);

      if LTrim.StartsWith('@') then
      begin
        if LInicioPendiente = 0 then
          LInicioPendiente := L;
        LDecoradores := LDecoradores + ' ' + LTrim;
        LParentesis := Max(0, TLexicoCodigo.SaldoParentesis(LTexto));
        LUltima := L;
        Continue;
      end;

      LPadre := '';
      if (LPila.Count > 0) and (LSimbolos[LPila[LPila.Count - 1].Simbolo].Tipo = 'clase') then
        LPadre := LSimbolos[LPila[LPila.Count - 1].Simbolo].Nombre;
      LInicio := L;
      if LInicioPendiente > 0 then
        LInicio := LInicioPendiente;
      LFirma := TLexicoCodigo.Firma(LOriginales[I], LTexto);

      // Los import cuentan en cualquier sangría: dentro de funciones, de try o de if TYPE_CHECKING.
      if LTrim.StartsWith('import ') or LTrim.StartsWith('from ') then
        EspecificacionesDeImport(LTrim, LModulos);

      if LTrim.StartsWith('class ') then
      begin
        LNombre := IdentificadorTras(LTrim, 7);
        if LNombre <> '' then
        begin
          Agregar(LNombre, 'clase', LPadre, LFirma, LInicio, L);
          LBloque.Simbolo := LIndice;
          LBloque.Sangria := LSangria;
          LPila.Add(LBloque);
        end;
      end
      else if LTrim.StartsWith('def ') or LTrim.StartsWith('async def ') then
      begin
        if LTrim.StartsWith('async ') then
          LNombre := IdentificadorTras(LTrim, 11)
        else
          LNombre := IdentificadorTras(LTrim, 5);
        if LNombre <> '' then
        begin
          if LNombre = '__init__' then
            LTipo := 'constructor'
          else if LNombre = '__del__' then
            LTipo := 'destructor'
          else if EsPropiedadPython(LDecoradores) then
            LTipo := 'property'
          else if LFirma.EndsWith('-> None') then
            LTipo := 'procedure'
          else
            LTipo := 'function';
          Agregar(LNombre, LTipo, LPadre, LFirma, LInicio, L);
          LBloque.Simbolo := LIndice;
          LBloque.Sangria := LSangria;
          LPila.Add(LBloque);
        end;
      end
      else if (LSangria = 0) and EsConstantePython(LTrim, LNombre) then
      begin
        Agregar(LNombre, 'const', '', LFirma, L, L);
        if TLexicoCodigo.SaldoParentesis(LTexto) > 0 then
          LConstante := LIndice;
      end;

      LInicioPendiente := 0;
      LDecoradores := '';
      LParentesis := Max(0, TLexicoCodigo.SaldoParentesis(LTexto));
      LUltima := L;
    end;

    // Los bloques que siguen abiertos al final del archivo terminan en su última línea de código.
    while LPila.Count > 0 do
      CerrarTope(LUltima);

    Result.Lineas := TLineas.Construir(LOriginales);
    Result.Simbolos := LSimbolos.ToArray;
    Result.Fragmentos := TLexicoCodigo.Fragmentos(LOriginales, Result.Simbolos);
    Result.Referencias := LReferencias.ToArray;
    // Una dependencia por módulo, en el orden en que aparece. La sección «import» no es la interface de Pascal.
    for LModulo in LModulos do
      if LModulosVistos.Add(LowerCase(LModulo)) then
      begin
        LDependencia.Nombre := LModulo;
        LDependencia.Seccion := 'import';
        LDependencias.Add(LDependencia);
      end;
    Result.Dependencias := LDependencias.ToArray;
  finally
    LDependencias.Free;
    LModulosVistos.Free;
    LModulos.Free;
    LVistas.Free;
    LReservadas.Free;
    LReferencias.Free;
    LPila.Free;
    LSimbolos.Free;
  end;
end;

end.
