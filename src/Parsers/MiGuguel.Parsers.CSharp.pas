// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Parsers.CSharp;

interface

uses
  MiGuguel.Parsers.Interfaz;

type
  /// <summary>
  /// Analizador heurístico de C# por líneas. Símbolos: namespace (unit), class (clase), struct y record
  /// (record), interface (interfaz), enum (type), métodos (function; void, procedure), constructores
  /// (constructor, con el nombre de su clase), destructores (destructor), propiedades (property) y constantes
  /// de miembro (const). Los atributos [...] de la línea previa forman parte del símbolo. El fin de un bloque lo
  /// dan las llaves equilibradas, sin contar las de cadenas (normales, @"", """), comentarios ni caracteres.
  /// Dependencias: los using de nivel superior (no los using static, los alias ni los using de una sentencia). Referencias:
  /// en «q.Nombre», el tipo de q (this, campos, propiedades, locales y parámetros declarados con su tipo, var x = new T, o un
  /// nombre de clase), para distinguir métodos homónimos. La firma del namespace lleva la marca «espacio C# v2».
  /// </summary>
  TAnalizadorCSharp = class(TInterfacedObject, IAnalizadorArchivo)
  public
    function Extensiones: TArray<string>;
    function Analizar(const ATexto: string): TResultadoAnalisis;
  end;

implementation

uses
  System.Character,
  System.Generics.Collections,
  System.RegularExpressions,
  System.SysUtils,
  MiGuguel.Parsers.Lexico;

const
  /// <summary>Marca de la firma del namespace: un .cs con otra se vuelve a analizar una vez (referencias con tipo, using).</summary>
  MarcaCSharp = 'espacio C# v2 ';

/// <summary>
/// Nombre → tipo de lo que se declara con su tipo en el archivo: «Tipo nombre» seguido de =, ;, ,, ) o { (campos, propiedades,
/// locales y parámetros) y «var nombre = new Tipo». Un nombre declarado con dos tipos queda sin tipo.
/// </summary>
function TiposDeclarados(const ALineas: TArray<string>): TDictionary<string, string>;
var
  LLinea: string;
  LCoincidencia: TMatch;
begin
  Result := TDictionary<string, string>.Create;
  for LLinea in ALineas do
  begin
    for LCoincidencia in TRegEx.Matches(LLinea,
      '\b([A-Z][A-Za-z0-9_]*)(?:\s*<[^;=(){}]*>)?(?:\s*\[\s*\])?\??\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?=[=;,){]|$)') do
      TLexicoCodigo.AgregarTipo(Result, LCoincidencia.Groups[2].Value, LCoincidencia.Groups[1].Value);
    for LCoincidencia in TRegEx.Matches(LLinea, '\bvar\s+([A-Za-z_][A-Za-z0-9_]*)\s*=\s*new\s+([A-Z][A-Za-z0-9_]*)') do
      TLexicoCodigo.AgregarTipo(Result, LCoincidencia.Groups[1].Value, LCoincidencia.Groups[2].Value);
  end;
end;

/// <summary>El namespace de «using X.Y;» o «global using X.Y;». Vacío si es un using static, un alias o una sentencia.</summary>
function NamespaceDeUsing(const ALinea: string): string;
var
  LCoincidencia: TMatch;
begin
  Result := '';
  LCoincidencia := TRegEx.Match(ALinea, '^\s*(?:global\s+)?using\s+([A-Za-z_][A-Za-z0-9_.]*)\s*;\s*$');
  if LCoincidencia.Success then
    Result := LCoincidencia.Groups[1].Value;
end;

const
  ModificadoresCs: array[0..19] of string = ('public', 'private', 'protected', 'internal', 'static', 'abstract',
    'sealed', 'partial', 'readonly', 'virtual', 'override', 'async', 'extern', 'unsafe', 'new', 'const', 'volatile',
    'file', 'required', 'ref');

function EsCaracterIdentificador(C: Char): Boolean;
begin
  Result := C.IsLetterOrDigit or (C = '_');
end;

function EsInicioIdentificador(C: Char): Boolean;
begin
  Result := C.IsLetter or (C = '_');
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

/// <summary>Quita la palabra del principio si está completa.</summary>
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

/// <summary>Quita los modificadores (public, static, async...) de delante. AConst indica si había «const».</summary>
procedure QuitarModificadores(var ATexto: string; out AConst: Boolean);
var
  LModificador: string;
  LAvance: Boolean;
begin
  AConst := False;
  repeat
    LAvance := False;
    for LModificador in ModificadoresCs do
      if QuitarPalabra(ATexto, LModificador) then
      begin
        LAvance := True;
        if LModificador = 'const' then
          AConst := True;
        Break;
      end;
  until not LAvance;
end;

/// <summary>Quita los atributos [...] del principio. Si no queda nada, la línea es solo de atributos.</summary>
function QuitarAtributos(var ATexto: string): Boolean;
var
  LCierre: Integer;
begin
  Result := False;
  while ATexto.StartsWith('[') do
  begin
    Result := True;
    LCierre := Pos(']', ATexto);
    if LCierre = 0 then
    begin
      ATexto := '';
      Exit;
    end;
    ATexto := Trim(Copy(ATexto, LCierre + 1, MaxInt));
  end;
end;

/// <summary>Última palabra (identificador) de un texto, o vacío.</summary>
function UltimaPalabra(const ATexto: string): string;
var
  I: Integer;
begin
  I := Length(ATexto);
  while (I >= 1) and EsCaracterIdentificador(ATexto[I]) do
    Dec(I);
  Result := Copy(ATexto, I + 1, Length(ATexto) - I);
end;

/// <summary>Declaración de tipo: namespace, class, struct, record, interface o enum.</summary>
function DetectarTipo(const ATexto: string; out ANombre, ATipo: string): Boolean;
var
  LTexto, LParte: string;
  LFin, LFinParte: Integer;
begin
  Result := False;
  ANombre := '';
  ATipo := '';
  LTexto := ATexto;
  if QuitarPalabra(LTexto, 'namespace') then
  begin
    ATipo := 'unit';
    ANombre := LeerIdentificador(LTexto, 1, LFin);
    // Espacios de nombres con puntos: A.B.C
    while (ANombre <> '') and (LFin <= Length(LTexto)) and (LTexto[LFin] = '.') do
    begin
      LParte := LeerIdentificador(LTexto, LFin + 1, LFinParte);
      if LParte = '' then
        Break;
      ANombre := ANombre + '.' + LParte;
      LFin := LFinParte;
    end;
  end
  else if QuitarPalabra(LTexto, 'class') then
    ATipo := 'clase'
  else if QuitarPalabra(LTexto, 'struct') then
    ATipo := 'record'
  else if QuitarPalabra(LTexto, 'interface') then
    ATipo := 'interfaz'
  else if QuitarPalabra(LTexto, 'enum') then
    ATipo := 'type'
  else if QuitarPalabra(LTexto, 'record') then
  begin
    // record, record struct, record class: el tipo es record en todos los casos.
    if not QuitarPalabra(LTexto, 'struct') then
      QuitarPalabra(LTexto, 'class');
    ATipo := 'record';
  end
  else
    Exit;

  if ATipo <> 'unit' then
    ANombre := LeerIdentificador(LTexto, 1, LFin);
  Result := ANombre <> '';
end;

/// <summary>
/// Miembro de una clase, registro o interfaz (ya sin atributos ni modificadores). Devuelve el tipo: function,
/// procedure, constructor, destructor, property o const.
/// </summary>
function DetectarMiembro(const ATexto, ANombreClase: string; AConst: Boolean; AReservadas: THashSet<string>;
  out ANombre, ATipo: string): Boolean;
var
  LHead, LAntes: string;
  P, Q, QB, QA, QS, E, HP, LCorte, LFin: Integer;
begin
  Result := False;
  ANombre := '';
  ATipo := '';
  if ATexto = '' then
    Exit;

  // Destructor: ~Clase()
  if ATexto[1] = '~' then
  begin
    ANombre := LeerIdentificador(ATexto, 2, LFin);
    if (ANombre <> '') and (Pos('(', ATexto) > 0) then
    begin
      ATipo := 'destructor';
      Exit(True);
    end;
    Exit;
  end;

  P := Pos('(', ATexto);
  E := Pos('=', ATexto);
  QB := Pos('{', ATexto);
  QA := Pos('=>', ATexto);
  QS := Pos(';', ATexto);

  // Método o constructor: nombre(...) antes de cualquier «=» (si hay «=» antes del paréntesis es un campo).
  if (P > 0) and ((E = 0) or (E > P)) and not ATexto.StartsWith('delegate') and (Pos(' delegate ', ATexto) = 0) and
    (Pos(' event ', ATexto) = 0) and not ATexto.StartsWith('event ') then
  begin
    LHead := Trim(Copy(ATexto, 1, P - 1));
    if LHead.EndsWith('>') then
    begin
      Q := LastDelimiter('<', LHead);
      if Q > 0 then
        LHead := Trim(Copy(LHead, 1, Q - 1));
    end;
    ANombre := UltimaPalabra(LHead);
    if ANombre = '' then
    begin
      ANombre := '';
      Exit;
    end;
    LAntes := Trim(Copy(LHead, 1, Length(LHead) - Length(ANombre)));
    if AReservadas.Contains(LowerCase(ANombre)) then
    begin
      ANombre := '';
      Exit;
    end;
    if LAntes = '' then
    begin
      if ANombre <> ANombreClase then
      begin
        ANombre := '';
        Exit;
      end;
      ATipo := 'constructor';
    end
    else if UltimaPalabra(LAntes) = 'void' then
      ATipo := 'procedure'
    else
      ATipo := 'function';
    Exit(True);
  end;

  // Propiedad: tipo nombre { ... }, tipo nombre => expr; o tipo nombre con la llave en la línea siguiente.
  // El cuerpo => puede contener paréntesis; por eso se mira si la flecha va antes del primer paréntesis.
  if (P = 0) or ((QB > 0) and (QB < P)) or ((QA > 0) and (QA < P)) then
  begin
    HP := 0;
    if QB > 0 then
      HP := QB;
    if (QA > 0) and ((HP = 0) or (QA < HP)) then
      HP := QA;
    if (HP > 0) or ((QS = 0) and (E = 0)) then
    begin
      if (E > 0) and (HP > 0) and (E < HP) then
        Exit;
      if HP > 0 then
        LCorte := HP - 1
      else
        LCorte := Length(ATexto);
      LHead := Trim(Copy(ATexto, 1, LCorte));
      if (LHead <> '') and (Pos(' ', LHead) > 0) then
      begin
        ANombre := UltimaPalabra(LHead);
        if (ANombre <> '') and not AReservadas.Contains(LowerCase(ANombre)) then
        begin
          ATipo := 'property';
          Exit(True);
        end;
      end;
    end;
  end;

  // Campo constante: const tipo NOMBRE = valor;
  if AConst and (E > 0) and ((P = 0) or (E < P)) then
  begin
    LHead := Trim(Copy(ATexto, 1, E - 1));
    ANombre := UltimaPalabra(LHead);
    if (ANombre <> '') and (Pos(' ', LHead) > 0) then
    begin
      ATipo := 'const';
      Exit(True);
    end;
  end;
  ANombre := '';
  ATipo := '';
end;

function TAnalizadorCSharp.Extensiones: TArray<string>;
begin
  Result := ['cs'];
end;

function TAnalizadorCSharp.Analizar(const ATexto: string): TResultadoAnalisis;
var
  LOriginales, LLimpias: TArray<string>;
  LSimbolos: TList<TSimboloAnalizado>;
  LEscaner: TEscanerLlaves;
  LReservadas, LVistas: THashSet<string>;
  LReferencias: TList<TReferenciaAnalizada>;
  LOpciones: TOpcionesLexicas;
  LSimbolo: TSimboloAnalizado;
  I, L, N, LIndice, LInicio, LInicioPendiente, LUltima, LAmbito: Integer;
  LTexto, LTrim, LResto, LNombre, LTipo, LPadre, LClase, LUsing: string;
  LConst, LEsDeclaracion: Boolean;
  LTipos: TDictionary<string, string>;
  LDependencias: TList<TDependenciaAnalizada>;
  LDependencia: TDependenciaAnalizada;
begin
  LOriginales := TLineas.Dividir(ATexto);
  LOpciones := Default(TOpcionesLexicas);
  LOpciones.ComentarioLinea := '//';
  LOpciones.ComentarioBloque := True;
  LOpciones.TriplesComillas := True;
  LOpciones.Verbatim := True;
  LLimpias := TLexicoCodigo.Limpiar(LOriginales, LOpciones);

  LSimbolos := TList<TSimboloAnalizado>.Create;
  LEscaner := TEscanerLlaves.Create(LSimbolos);
  LReferencias := TList<TReferenciaAnalizada>.Create;
  LReservadas := TLexicoCodigo.Conjunto(['abstract', 'as', 'base', 'bool', 'break', 'byte', 'case', 'catch', 'char',
    'checked', 'class', 'const', 'continue', 'decimal', 'default', 'delegate', 'do', 'double', 'else', 'enum', 'event',
    'explicit', 'extern', 'false', 'finally', 'fixed', 'float', 'for', 'foreach', 'goto', 'if', 'implicit', 'in', 'int',
    'interface', 'internal', 'is', 'lock', 'long', 'namespace', 'new', 'null', 'object', 'operator', 'out', 'override',
    'params', 'private', 'protected', 'public', 'readonly', 'ref', 'return', 'sbyte', 'sealed', 'short', 'sizeof',
    'stackalloc', 'static', 'string', 'struct', 'switch', 'this', 'throw', 'true', 'try', 'typeof', 'uint', 'ulong',
    'unchecked', 'unsafe', 'ushort', 'using', 'virtual', 'void', 'volatile', 'while']);
  LVistas := THashSet<string>.Create;
  LTipos := TiposDeclarados(LLimpias);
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
      // La clase en la que está la línea: es el tipo de «this».
      LClase := '';
      if LEscaner.ClaseEnvolvente >= 0 then
        LClase := LSimbolos[LEscaner.ClaseEnvolvente].Nombre;
      TLexicoCodigo.AgregarReferenciasConTipo(LTexto, L, LReservadas, LVistas, LReferencias, LClase, LTipos, True);
      if LTrim = '' then
        Continue;
      // using de nivel superior (fuera de clases): una dependencia del archivo.
      if (LEscaner.AmbitoClase < 0) and LTrim.Contains('using') then
      begin
        LUsing := NamespaceDeUsing(LTrim);
        if LUsing <> '' then
        begin
          LDependencia.Nombre := LUsing;
          LDependencia.Seccion := 'using';
          LDependencias.Add(LDependencia);
        end;
      end;

      LResto := LTrim;
      if LResto.StartsWith('[') then
      begin
        QuitarAtributos(LResto);
        if LResto = '' then
        begin
          // Línea solo de atributos: el símbolo que sigue empieza aquí.
          if LInicioPendiente = 0 then
            LInicioPendiente := L;
          LEscaner.ProcesarLinea(L, LTexto);
          LUltima := L;
          Continue;
        end;
      end;

      LAmbito := LEscaner.AmbitoClase;
      LInicio := L;
      if LInicioPendiente > 0 then
        LInicio := LInicioPendiente;
      QuitarModificadores(LResto, LConst);
      LNombre := '';
      LTipo := '';
      LPadre := '';
      LEsDeclaracion := False;
      if DetectarTipo(LResto, LNombre, LTipo) then
      begin
        LEsDeclaracion := True;
        if LAmbito >= 0 then
          LPadre := LSimbolos[LAmbito].Nombre;
      end
      else if LAmbito >= 0 then
      begin
        LEsDeclaracion := DetectarMiembro(LResto, LSimbolos[LAmbito].Nombre, LConst, LReservadas, LNombre, LTipo);
        if LEsDeclaracion then
          LPadre := LSimbolos[LAmbito].Nombre;
      end;

      if LEsDeclaracion and (LNombre <> '') then
      begin
        LSimbolo := Default(TSimboloAnalizado);
        LSimbolo.Nombre := LNombre;
        LSimbolo.Tipo := LTipo;
        LSimbolo.Padre := LPadre;
        LSimbolo.Firma := TLexicoCodigo.Firma(LOriginales[I], LTexto);
        if LTipo = 'unit' then
          LSimbolo.Firma := MarcaCSharp + LSimbolo.Firma;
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
