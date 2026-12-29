// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Parsers.JavaScript;

interface

uses
  MiGuguel.Parsers.Interfaz;

type
  /// <summary>
  /// Analizador heurístico de JavaScript y TypeScript por líneas. Símbolos: function (y async, función*,
  /// const f = () => y const f = function), class (clase), interface (interfaz), enum y type (type),
  /// namespace o module (unit), métodos de clase (function; constructor; get/set como property), y constantes
  /// de nivel superior (const). El fin de un bloque lo dan las llaves equilibradas, sin contar las de cadenas,
  /// plantillas, comentarios ni literales regex.
  /// Cada archivo es un módulo (símbolo unit, como en Python): su ruta desde la raíz sin extensión («src/util»), con la marca
  /// «módulo JavaScript v1» en la firma. Dependencias: import ... from, import '...', export ... from, require() e import(),
  /// resueltas contra el disco (./a, ../b, una carpeta con index); un paquete queda con su nombre. Referencias: en «q.nombre»,
  /// el tipo de q si se sabe (this, const x = new T, o un nombre de clase), para distinguir métodos homónimos.
  /// </summary>
  TAnalizadorJavaScript = class(TInterfacedObject, IAnalizadorArchivo, IAnalizadorConModulo)
  public
    function Extensiones: TArray<string>;
    function Analizar(const ATexto: string): TResultadoAnalisis;
    procedure CompletarModulo(const ARuta, ARaiz: string; var AResultado: TResultadoAnalisis);
  end;

implementation

uses
  System.Character,
  System.Generics.Collections,
  System.IOUtils,
  System.Math,
  System.RegularExpressions,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Parsers.Lexico;

const
  PalabrasReservadasJs: array[0..51] of string = ('break', 'case', 'catch', 'class', 'const', 'continue',
    'debugger', 'default', 'delete', 'do', 'else', 'enum', 'export', 'extends', 'false', 'finally', 'for',
    'function', 'if', 'import', 'in', 'instanceof', 'new', 'null', 'return', 'super', 'switch', 'this', 'throw',
    'true', 'try', 'typeof', 'var', 'void', 'while', 'with', 'yield', 'let', 'static', 'implements', 'interface',
    'package', 'private', 'protected', 'public', 'await', 'of', 'async', 'get', 'set', 'undefined', 'arguments');

function EsReservadaJs(const APalabra: string): Boolean;
var
  LPalabra: string;
begin
  Result := False;
  for LPalabra in PalabrasReservadasJs do
    if APalabra = LPalabra then
      Exit(True);
end;

function EsInicioIdentificador(C: Char): Boolean;
begin
  Result := C.IsLetter or (C = '_') or (C = '$');
end;

function EsCaracterIdentificador(C: Char): Boolean;
begin
  Result := C.IsLetterOrDigit or (C = '_') or (C = '$');
end;

/// <summary>Identificador que empieza exactamente en APos. AFin apunta al carácter siguiente.</summary>
function LeerIdentificador(const ATexto: string; APos: Integer; out AFin: Integer): string;
begin
  AFin := APos;
  Result := '';
  if (APos < 1) or (APos > Length(ATexto)) or not EsInicioIdentificador(ATexto[APos]) then
    Exit;
  while (AFin <= Length(ATexto)) and EsCaracterIdentificador(ATexto[AFin]) do
    Inc(AFin);
  Result := Copy(ATexto, APos, AFin - APos);
end;

/// <summary>Quita la palabra del principio si está completa (el carácter siguiente no es parte de un identificador).</summary>
function QuitarPalabra(var ATexto: string; const APalabra: string): Boolean;
var
  LLargo: Integer;
begin
  LLargo := Length(APalabra);
  Result := (Length(ATexto) >= LLargo) and (Copy(ATexto, 1, LLargo) = APalabra) and
    ((Length(ATexto) = LLargo) or not EsCaracterIdentificador(ATexto[LLargo + 1]));
  if Result then
    ATexto := Trim(Copy(ATexto, LLargo + 1, MaxInt));
end;

/// <summary>Palabra seguida de un espacio (class, interface, enum...), sin quitarla.</summary>
function EmpiezaPor(const ATexto: string; const APalabra: string): Boolean;
begin
  Result := Copy(ATexto, 1, Length(APalabra) + 1) = APalabra + ' ';
end;

/// <summary>La palabra aparece al principio como palabra completa (no como parte de un identificador).</summary>
function EmpiezaPorPalabra(const ATexto: string; const APalabra: string): Boolean;
begin
  Result := (Copy(ATexto, 1, Length(APalabra)) = APalabra) and
    ((Length(ATexto) = Length(APalabra)) or not EsCaracterIdentificador(ATexto[Length(APalabra) + 1]));
end;

/// <summary>Quita una palabra de exportación o de TypeScript (export, default, declare, abstract). True si quitó alguna.</summary>
function QuitarExportacion(var ATexto: string): Boolean;
begin
  Result := QuitarPalabra(ATexto, 'export') or QuitarPalabra(ATexto, 'default') or
    QuitarPalabra(ATexto, 'declare') or QuitarPalabra(ATexto, 'abstract');
end;

/// <summary>Quita un modificador de miembro (public, static, async...). get y set solo si van seguidos de espacio.</summary>
function QuitarModificador(var ATexto: string; var AAccesor: Boolean): Boolean;
begin
  if (Copy(ATexto, 1, 4) = 'get ') or (Copy(ATexto, 1, 4) = 'set ') then
  begin
    AAccesor := True;
    ATexto := Trim(Copy(ATexto, 5, MaxInt));
    Exit(True);
  end;
  if ATexto.StartsWith('*') then
  begin
    ATexto := Trim(Copy(ATexto, 2, MaxInt));
    Exit(True);
  end;
  Result := QuitarPalabra(ATexto, 'public') or QuitarPalabra(ATexto, 'private') or
    QuitarPalabra(ATexto, 'protected') or QuitarPalabra(ATexto, 'static') or QuitarPalabra(ATexto, 'async') or
    QuitarPalabra(ATexto, 'readonly') or QuitarPalabra(ATexto, 'override') or QuitarPalabra(ATexto, 'abstract') or
    QuitarPalabra(ATexto, 'declare');
end;

/// <summary>Indica si la expresión es una función flecha: (...) => o (...): tipo => o x =>.</summary>
function EsFlecha(const AExpresion: string): Boolean;
var
  LTexto, LId: string;
  I, LProfundidad, LCierre, LFin: Integer;
begin
  Result := False;
  LTexto := Trim(AExpresion);
  if LTexto.StartsWith('async ') then
    LTexto := Trim(Copy(LTexto, 7, MaxInt));
  if LTexto = '' then
    Exit;
  if LTexto[1] = '(' then
  begin
    LProfundidad := 0;
    LCierre := 0;
    for I := 1 to Length(LTexto) do
    begin
      if LTexto[I] = '(' then
        Inc(LProfundidad)
      else if LTexto[I] = ')' then
      begin
        Dec(LProfundidad);
        if LProfundidad = 0 then
        begin
          LCierre := I;
          Break;
        end;
      end;
    end;
    if LCierre = 0 then
      Exit;
    LTexto := Trim(Copy(LTexto, LCierre + 1, MaxInt));
    Result := LTexto.StartsWith('=>') or LTexto.StartsWith(':');
  end
  else
  begin
    LId := LeerIdentificador(LTexto, 1, LFin);
    if LId = '' then
      Exit;
    LTexto := Trim(Copy(LTexto, LFin, MaxInt));
    Result := LTexto.StartsWith('=>');
  end;
end;

/// <summary>Miembro de una clase o interfaz: [modificadores] nombre(... o nombre = (...) => ...</summary>
function DetectarMiembro(const ATrim: string; out ANombre, ATipo: string): Boolean;
var
  LTexto, LId: string;
  LAccesor: Boolean;
  LFin, LPos: Integer;
begin
  Result := False;
  ANombre := '';
  ATipo := '';
  LTexto := ATrim;
  LAccesor := False;
  while QuitarModificador(LTexto, LAccesor) do
    ;
  LId := LeerIdentificador(LTexto, 1, LFin);
  if LId = '' then
    Exit;
  LPos := LFin;
  while (LPos <= Length(LTexto)) and (LTexto[LPos] = ' ') do
    Inc(LPos);
  if LPos > Length(LTexto) then
    Exit;

  if (LTexto[LPos] = '=') and ((LPos + 1 > Length(LTexto)) or (LTexto[LPos + 1] <> '=')) then
  begin
    // Campo con función flecha: manejador = (e) => { ... }
    if not EsFlecha(Copy(LTexto, LPos + 1, MaxInt)) then
      Exit;
    ANombre := LId;
    ATipo := 'function';
    Exit(True);
  end;

  if not CharInSet(LTexto[LPos], ['(', '<']) then
    Exit;
  if EsReservadaJs(LId) then
    Exit;
  ANombre := LId;
  if LId = 'constructor' then
    ATipo := 'constructor'
  else if LAccesor then
    ATipo := 'property'
  else if Pos(': void', LTexto) > 0 then
    ATipo := 'procedure'
  else
    ATipo := 'function';
  Result := True;
end;

/// <summary>Declaración fuera de un cuerpo de clase: function, class, interface, enum, type, namespace, const.</summary>
function DetectarDeclaracion(const ATrim: string; AEnRaiz: Boolean; out ANombre, ATipo: string): Boolean;
var
  LTexto, LId, LResto, LExpresion, LTipoExpresion: string;
  LFin, I: Integer;
  LConst: Boolean;
begin
  Result := False;
  ANombre := '';
  ATipo := '';
  LTexto := ATrim;
  while QuitarExportacion(LTexto) do
    ;
  QuitarPalabra(LTexto, 'async');

  if QuitarPalabra(LTexto, 'function') then
  begin
    if LTexto.StartsWith('*') then
      LTexto := Trim(Copy(LTexto, 2, MaxInt));
    LId := LeerIdentificador(LTexto, 1, LFin);
    if LId = '' then
      Exit;
    ANombre := LId;
    if Pos(': void', LTexto) > 0 then
      ATipo := 'procedure'
    else
      ATipo := 'function';
    Exit(True);
  end;

  if EmpiezaPor(LTexto, 'class') or EmpiezaPor(LTexto, 'interface') or EmpiezaPor(LTexto, 'enum') or
    EmpiezaPor(LTexto, 'const enum') or EmpiezaPor(LTexto, 'namespace') or EmpiezaPor(LTexto, 'module') or
    EmpiezaPor(LTexto, 'type') then
  begin
    if EmpiezaPor(LTexto, 'const enum') then
      LTexto := Trim(Copy(LTexto, 7, MaxInt));
    I := Pos(' ', LTexto);
    LResto := Trim(Copy(LTexto, I + 1, MaxInt));
    LId := LeerIdentificador(LResto, 1, LFin);
    if LId = '' then
      Exit;
    ANombre := LId;
    if LTexto.StartsWith('class') then
      ATipo := 'clase'
    else if LTexto.StartsWith('interface') then
      ATipo := 'interfaz'
    else if LTexto.StartsWith('enum') or LTexto.StartsWith('const enum') then
      ATipo := 'type'
    else if LTexto.StartsWith('type') then
    begin
      // Alias de tipo: type Nombre = ... o type Nombre<T> = ...
      LResto := Trim(Copy(LResto, LFin, MaxInt));
      if not (LResto.StartsWith('=') or LResto.StartsWith('<')) then
      begin
        // Sin alias no hay símbolo: el nombre ya asignado no debe salir con tipo vacío.
        ANombre := '';
        Exit(False);
      end;
      ATipo := 'type';
    end
    else
      ATipo := 'unit';
    Result := True;
    Exit;
  end;

  LConst := EmpiezaPor(LTexto, 'const');
  if LConst or EmpiezaPor(LTexto, 'let') or EmpiezaPor(LTexto, 'var') then
  begin
    LResto := Trim(Copy(LTexto, Pos(' ', LTexto) + 1, MaxInt));
    LId := LeerIdentificador(LResto, 1, LFin);
    if LId = '' then
      Exit;
    LResto := Trim(Copy(LResto, LFin, MaxInt));
    // Anotación de tipo de TypeScript: const f: Manejador = ...
    if LResto.StartsWith(':') then
    begin
      I := Pos('=', LResto);
      if I = 0 then
        Exit;
      LResto := Copy(LResto, I, MaxInt);
    end;
    if not LResto.StartsWith('=') or LResto.StartsWith('==') then
      Exit;
    LExpresion := Trim(Copy(LResto, 2, MaxInt));
    ANombre := LId;
    LTipoExpresion := LExpresion;
    QuitarPalabra(LTipoExpresion, 'async');
    if EmpiezaPorPalabra(LTipoExpresion, 'function') or EsFlecha(LExpresion) then
      ATipo := 'function'
    else if LConst and AEnRaiz then
      ATipo := 'const'
    else
    begin
      ANombre := '';
      Exit;
    end;
    Result := True;
  end;
end;

function TAnalizadorJavaScript.Extensiones: TArray<string>;
begin
  Result := ['js', 'jsx', 'mjs', 'ts', 'tsx'];
end;

const
  MarcaModuloJs = 'módulo JavaScript v1 ';
  ExtensionesModulo: array[0..5] of string = ('.js', '.jsx', '.mjs', '.cjs', '.ts', '.tsx');

/// <summary>«const x = new T(...)» (también let, var y await new): x es de tipo T. Un nombre con dos tipos queda sin tipo.</summary>
function TiposDeclaradosJs(const ALineas: TArray<string>): TDictionary<string, string>;
var
  LLinea: string;
  LCoincidencia: TMatch;
begin
  Result := TDictionary<string, string>.Create;
  for LLinea in ALineas do
    for LCoincidencia in TRegEx.Matches(LLinea,
      '\b(?:const|let|var)\s+([A-Za-z_$][\w$]*)\s*=\s*(?:await\s+)?new\s+([A-Z][\w$]*)') do
      TLexicoCodigo.AgregarTipo(Result, LCoincidencia.Groups[1].Value, LCoincidencia.Groups[2].Value);
end;

/// <summary>Los módulos que importa una línea (tal como se escribieron), en import, export ... from, require() e import().</summary>
function ImportsDeLinea(const AOriginal: string): TArray<string>;
var
  LCoincidencia: TMatch;
begin
  Result := nil;
  for LCoincidencia in TRegEx.Matches(AOriginal,
    '(?:\bfrom\s*|^\s*import\s*|\brequire\s*\(\s*|\bimport\s*\(\s*)[''"]([^''"]+)[''"]') do
    Result := Result + [LCoincidencia.Groups[1].Value];
end;

/// <summary>El módulo de un archivo: su ruta desde ARaiz, sin extensión, con «/». Sin raíz, el nombre del archivo.</summary>
function ModuloJsDeRuta(const ARuta, ARaiz: string): string;
var
  LRelativa: string;
begin
  LRelativa := ARuta;
  if (ARaiz <> '') and StartsText(IncludeTrailingPathDelimiter(ARaiz), ARuta) then
    LRelativa := Copy(ARuta, Length(IncludeTrailingPathDelimiter(ARaiz)) + 1, MaxInt)
  else
    LRelativa := ExtractFileName(ARuta);
  Result := ChangeFileExt(LRelativa, '').Replace('\', '/');
end;

procedure TAnalizadorJavaScript.CompletarModulo(const ARuta, ARaiz: string; var AResultado: TResultadoAnalisis);
var
  LModulo: TSimboloAnalizado;
  LDependencias: TList<TDependenciaAnalizada>;
  LVistos: THashSet<string>;
  LDependencia, LResuelta: TDependenciaAnalizada;
  LBase, LNombre, LExtension: string;
  LEncontrado: Boolean;
begin
  LModulo := Default(TSimboloAnalizado);
  LModulo.Nombre := ModuloJsDeRuta(ARuta, ARaiz);
  if LModulo.Nombre = '' then
    Exit;
  LModulo.Tipo := 'unit';
  LModulo.Firma := MarcaModuloJs + LModulo.Nombre;
  LModulo.LineaInicio := 1;
  LModulo.LineaFin := Max(1, Integer(Length(AResultado.Lineas)));
  LModulo.Publico := True;
  // Al final: los fragmentos apuntan a los símbolos por su índice.
  AResultado.Simbolos := AResultado.Simbolos + [LModulo];

  // Las dependencias llegan como se escribieron; las relativas se resuelven contra el disco.
  LDependencias := TList<TDependenciaAnalizada>.Create;
  LVistos := THashSet<string>.Create;
  try
    for LDependencia in AResultado.Dependencias do
    begin
      LNombre := LDependencia.Nombre;
      if LNombre.StartsWith('./') or LNombre.StartsWith('../') or (LNombre = '.') or (LNombre = '..') then
      begin
        LBase := TPath.GetFullPath(TPath.Combine(ExtractFilePath(ARuta), LNombre.Replace('/', '\')));
        LEncontrado := False;
        // Tal cual (ya con extensión), con cada extensión, o una carpeta con su index.
        if TFile.Exists(LBase) then
        begin
          LNombre := ModuloJsDeRuta(LBase, ARaiz);
          LEncontrado := True;
        end;
        if not LEncontrado then
          for LExtension in ExtensionesModulo do
            if not LEncontrado and TFile.Exists(LBase + LExtension) then
            begin
              LNombre := ModuloJsDeRuta(LBase + LExtension, ARaiz);
              LEncontrado := True;
            end;
        if not LEncontrado then
          for LExtension in ExtensionesModulo do
            if not LEncontrado and TFile.Exists(TPath.Combine(LBase, 'index' + LExtension)) then
            begin
              LNombre := ModuloJsDeRuta(TPath.Combine(LBase, 'index' + LExtension), ARaiz);
              LEncontrado := True;
            end;
        // No está en el disco: el nombre que tendría, para que la dependencia se vea igual.
        if not LEncontrado then
          LNombre := ModuloJsDeRuta(LBase, ARaiz);
      end;
      if (LNombre <> '') and LVistos.Add(LowerCase(LNombre)) then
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

function TAnalizadorJavaScript.Analizar(const ATexto: string): TResultadoAnalisis;
var
  LOriginales, LLimpias: TArray<string>;
  LSimbolos: TList<TSimboloAnalizado>;
  LEscaner: TEscanerLlaves;
  LReservadas, LVistas: THashSet<string>;
  LReferencias: TList<TReferenciaAnalizada>;
  LOpciones: TOpcionesLexicas;
  LSimbolo: TSimboloAnalizado;
  I, L, N, LIndice, LInicio, LInicioPendiente, LUltima, LAmbito: Integer;
  LTexto, LTrim, LNombre, LTipo, LPadre, LClase, LImport: string;
  LTipos: TDictionary<string, string>;
  LDependencias: TList<TDependenciaAnalizada>;
  LDependencia: TDependenciaAnalizada;
begin
  LOriginales := TLineas.Dividir(ATexto);
  LOpciones := Default(TOpcionesLexicas);
  LOpciones.ComentarioLinea := '//';
  LOpciones.ComentarioBloque := True;
  LOpciones.Plantillas := True;
  LOpciones.Regex := True;
  LLimpias := TLexicoCodigo.Limpiar(LOriginales, LOpciones);

  LSimbolos := TList<TSimboloAnalizado>.Create;
  LEscaner := TEscanerLlaves.Create(LSimbolos);
  LReferencias := TList<TReferenciaAnalizada>.Create;
  LReservadas := TLexicoCodigo.Conjunto(PalabrasReservadasJs);
  LVistas := THashSet<string>.Create;
  LTipos := TiposDeclaradosJs(LLimpias);
  LDependencias := TList<TDependenciaAnalizada>.Create;
  try
    N := Integer(Length(LOriginales));
    LInicioPendiente := 0;
    LUltima := 0;
    for I := 0 to N - 1 do
    begin
      L := I + 1;
      LTexto := LLimpias[I];
      LTrim := Trim(LTexto);
      LClase := '';
      if LEscaner.ClaseEnvolvente >= 0 then
        LClase := LSimbolos[LEscaner.ClaseEnvolvente].Nombre;
      TLexicoCodigo.AgregarReferenciasConTipo(LTexto, L, LReservadas, LVistas, LReferencias, LClase, LTipos, True);
      if LTrim = '' then
        Continue;
      // Los módulos que importa: se miran en la línea original (la limpia borra las cadenas), solo si el código dice
      // import, require o from (así un comentario o una cadena que los nombre no cuentan).
      if LTrim.Contains('import') or LTrim.Contains('require') or LTrim.Contains('from') then
        for LImport in ImportsDeLinea(LOriginales[I]) do
        begin
          LDependencia.Nombre := LImport;
          LDependencia.Seccion := 'import';
          LDependencias.Add(LDependencia);
        end;

      if LTrim.StartsWith('@') then
      begin
        // Decorador (TypeScript): forma parte del símbolo que le sigue.
        if LInicioPendiente = 0 then
          LInicioPendiente := L;
        LEscaner.ProcesarLinea(L, LTexto);
        LUltima := L;
        Continue;
      end;

      LAmbito := LEscaner.AmbitoClase;
      LInicio := L;
      if LInicioPendiente > 0 then
        LInicio := LInicioPendiente;
      LPadre := '';
      LNombre := '';
      if LAmbito >= 0 then
      begin
        if DetectarMiembro(LTrim, LNombre, LTipo) then
          LPadre := LSimbolos[LAmbito].Nombre;
      end
      else
        DetectarDeclaracion(LTrim, LEscaner.Profundidad = 0, LNombre, LTipo);

      if LNombre <> '' then
      begin
        LSimbolo := Default(TSimboloAnalizado);
        LSimbolo.Nombre := LNombre;
        LSimbolo.Tipo := LTipo;
        LSimbolo.Padre := LPadre;
        LSimbolo.Firma := TLexicoCodigo.Firma(LOriginales[I], LTexto);
        LSimbolo.LineaInicio := LInicio;
        LSimbolo.LineaFin := L;
        LSimbolos.Add(LSimbolo);
        LIndice := Integer(LSimbolos.Count) - 1;
        if LTipo = 'const' then
          LEscaner.DeclararSinCuerpo(LIndice, L)
        else
          LEscaner.Declarar(LIndice, L);
      end;
      LInicioPendiente := 0;
      LEscaner.ProcesarLinea(L, LTexto);
      LUltima := L;
    end;
    LEscaner.Finalizar(LUltima);

    Result.Lineas := TLineas.Construir(LOriginales);
    Result.Simbolos := LSimbolos.ToArray;
    Result.Fragmentos := TLexicoCodigo.Fragmentos(LOriginales, Result.Simbolos);
    Result.Referencias := LReferencias.ToArray;
    Result.Dependencias := LDependencias.ToArray;
  finally
    LDependencias.Free;
    LTipos.Free;
    LVistas.Free;
    LReservadas.Free;
    LReferencias.Free;
    LEscaner.Free;
    LSimbolos.Free;
  end;
end;

end.
