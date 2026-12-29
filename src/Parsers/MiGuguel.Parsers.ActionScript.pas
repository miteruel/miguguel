// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Parsers.ActionScript;

interface

uses
  MiGuguel.Parsers.Interfaz;

type
  /// <summary>
  /// Analizador heurístico de ActionScript 3 (Flash, Flex y Apache Royale) por líneas. Símbolos: class (clase), interface
  /// (interfaz), métodos y funciones de paquete (function; void, procedure), constructores (constructor, con el nombre de su
  /// clase), get/set (property) y constantes de miembro (const). Los metadatos [Bindable] y los modificadores de las líneas
  /// previas forman parte del símbolo. Los bloques de compilación condicional (COMPILE::JS { ... }) no cuentan como bloque:
  /// lo de dentro es miembro de su clase, y si un método está en los dos perfiles salen los dos.
  /// Cada archivo es un módulo (símbolo unit) con el nombre completo de su clase, «paquete.Clase», y la marca «módulo
  /// ActionScript v1» en la firma. Dependencias: los import, los include y las clases del mismo paquete o de un import con
  /// asterisco, que no se importan por su nombre: se buscan en el disco. Referencias: en «q.nombre», el tipo de q si se sabe
  /// (this, var x:T, un parámetro, un get, o un nombre de clase), para distinguir métodos homónimos.
  /// </summary>
  TAnalizadorActionScript = class(TInterfacedObject, IAnalizadorArchivo, IAnalizadorConModulo)
  public
    function Extensiones: TArray<string>;
    function Analizar(const ATexto: string): TResultadoAnalisis;
    procedure CompletarModulo(const ARuta, ARaiz: string; var AResultado: TResultadoAnalisis);
  end;

implementation

uses
  System.Generics.Collections,
  System.IOUtils,
  System.Math,
  System.RegularExpressions,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Parsers.Lexico;

const
  /// <summary>Marca de la firma del módulo: un .as sin ella se vuelve a analizar una vez (ver el motor de indexado).</summary>
  MarcaModuloAs = 'módulo ActionScript v1 ';
  /// <summary>Hasta cuántas líneas se busca el final de una declaración partida.</summary>
  MaxLineasDeclaracion = 40;
  /// <summary>Delante puede ir cualquier palabra: además de public o static, un namespace propio (mx_internal function f).</summary>
  Modificadores = '^(?:[A-Za-z_$][\w$]*\s+)*?';
  PalabrasReservadasAs: array[0..53] of string = ('as', 'boolean', 'break', 'case', 'catch', 'class', 'const', 'continue',
    'default', 'delete', 'do', 'each', 'else', 'extends', 'false', 'final', 'finally', 'for', 'function', 'get', 'if',
    'implements', 'import', 'in', 'include', 'instanceof', 'int', 'interface', 'internal', 'is', 'namespace', 'new', 'null',
    'number', 'override', 'package', 'private', 'protected', 'public', 'return', 'set', 'static', 'string', 'super', 'switch',
    'this', 'throw', 'true', 'try', 'typeof', 'uint', 'var', 'void', 'while');

function LimpiarAs(const ALineas: TArray<string>): TArray<string>;
var
  LOpciones: TOpcionesLexicas;
begin
  LOpciones := Default(TOpcionesLexicas);
  LOpciones.ComentarioLinea := '//';
  LOpciones.ComentarioBloque := True;
  LOpciones.Regex := True;
  Result := TLexicoCodigo.Limpiar(ALineas, LOpciones);
end;

/// <summary>
/// Deja en blanco los «COMPILE::JS» y, si abren un bloque, también sus dos llaves: así su contenido queda donde estaría sin la
/// condición. Conserva la longitud de cada línea.
/// </summary>
procedure QuitarCondicionales(var ALineas: TArray<string>);
var
  LCondicion: TRegEx;
  LCoincidencia: TMatch;
  LLlaves: TStack<Boolean>;
  LLinea: string;
  LEspera: Boolean;
  I, J, K: Integer;
begin
  LCondicion := TRegEx.Create('\b[A-Z][A-Z0-9_]*::[A-Za-z_]\w*');
  // Una entrada por llave abierta: True si es de una condición y su cierre también se borra.
  LLlaves := TStack<Boolean>.Create;
  try
    LEspera := False;
    for I := 0 to Integer(Length(ALineas)) - 1 do
    begin
      LLinea := ALineas[I];
      if Pos('::', LLinea) > 0 then
        for LCoincidencia in LCondicion.Matches(LLinea) do
        begin
          for K := LCoincidencia.Index to LCoincidencia.Index + LCoincidencia.Length - 1 do
            LLinea[K] := ' ';
          // Marca en el sitio: lo siguiente que haya, si es una llave, es la suya.
          LLinea[LCoincidencia.Index] := #1;
        end;
      for J := 1 to Length(LLinea) do
        case LLinea[J] of
          #1:
            begin
              LLinea[J] := ' ';
              LEspera := True;
            end;
          ' ', #9: ;
          '{':
            begin
              LLlaves.Push(LEspera);
              if LEspera then
                LLinea[J] := ' ';
              LEspera := False;
            end;
          '}':
            begin
              if (LLlaves.Count > 0) and LLlaves.Pop then
                LLinea[J] := ' ';
              LEspera := False;
            end;
        else
          LEspera := False;
        end;
      ALineas[I] := LLinea;
    end;
  finally
    LLlaves.Free;
  end;
end;

/// <summary>
/// Quita los metadatos [...] del principio. ADentro: siguen abiertos de una línea anterior; al volver, si siguen abiertos en la
/// siguiente. Devuelve True si quitó algo.
/// </summary>
function QuitarMetadatos(var ATexto: string; var ADentro: Boolean): Boolean;
var
  LCierre: Integer;
begin
  Result := False;
  while ADentro or ATexto.StartsWith('[') do
  begin
    Result := True;
    LCierre := Pos(']', ATexto);
    ADentro := LCierre = 0;
    if ADentro then
    begin
      ATexto := '';
      Exit;
    end;
    ATexto := Trim(Copy(ATexto, LCierre + 1, MaxInt));
  end;
end;

/// <summary>La cabecera de una clase en una sola línea, hasta su llave: los padres pueden ir en las líneas siguientes.</summary>
function CabeceraDeClase(const ALineas: TArray<string>; ADesde: Integer): string;
var
  I, LLlave: Integer;
begin
  Result := '';
  for I := ADesde to Min(ADesde + MaxLineasDeclaracion, Integer(Length(ALineas))) - 1 do
  begin
    LLlave := Pos('{', ALineas[I]);
    if LLlave > 0 then
    begin
      Result := Result + ' ' + Copy(ALineas[I], 1, LLlave - 1);
      Break;
    end;
    Result := Result + ' ' + ALineas[I];
  end;
  Result := Trim(TRegEx.Replace(Result, '\s+', ' '));
end;

/// <summary>True si la función que empieza en ADesde devuelve void: el tipo va tras el paréntesis que cierra los parámetros.</summary>
function DevuelveVoid(const ALineas: TArray<string>; ADesde: Integer): Boolean;
var
  LTexto: string;
  I, J, LNivel: Integer;
begin
  LTexto := '';
  LNivel := 0;
  for I := ADesde to Min(ADesde + MaxLineasDeclaracion, Integer(Length(ALineas))) - 1 do
  begin
    LTexto := ALineas[I];
    for J := 1 to Length(LTexto) do
      if LTexto[J] = '(' then
        Inc(LNivel)
      else if LTexto[J] = ')' then
      begin
        Dec(LNivel);
        if LNivel = 0 then
        begin
          LTexto := Copy(LTexto, J + 1, MaxInt);
          // «:void» puede ir en la línea siguiente.
          if (Trim(LTexto) = '') and (I + 1 < Integer(Length(ALineas))) then
            LTexto := ALineas[I + 1];
          Exit(TRegEx.IsMatch(LTexto, '^\s*:\s*void\b'));
        end;
      end;
  end;
  Result := False;
end;

/// <summary>class o interface, con lo que lleve delante.</summary>
function DetectarTipo(const ATexto: string; out ANombre, ATipo: string): Boolean;
var
  LCoincidencia: TMatch;
begin
  LCoincidencia := TRegEx.Match(ATexto, Modificadores + '(class|interface)\s+([A-Za-z_$][\w$]*)');
  Result := LCoincidencia.Success;
  if not Result then
    Exit;
  ANombre := LCoincidencia.Groups[2].Value;
  ATipo := IfThen(LCoincidencia.Groups[1].Value = 'class', 'clase', 'interfaz');
end;

/// <summary>Una función con nombre, un get/set o una constante. El tipo de una función queda en function: void se mira aparte.</summary>
function DetectarMiembro(const ATexto, AClase: string; out ANombre, ATipo: string): Boolean;
var
  LCoincidencia: TMatch;
begin
  ANombre := '';
  ATipo := '';
  LCoincidencia := TRegEx.Match(ATexto, Modificadores + 'function\s+(?:(get|set)\s+)?([A-Za-z_$][\w$]*)\s*(?:\(|$)');
  if LCoincidencia.Success then
  begin
    ANombre := LCoincidencia.Groups[2].Value;
    if LCoincidencia.Groups[1].Value <> '' then
      ATipo := 'property'
    else if ANombre = AClase then
      ATipo := 'constructor'
    else
      ATipo := 'function';
    Exit(True);
  end;
  LCoincidencia := TRegEx.Match(ATexto, Modificadores + 'const\s+([A-Za-z_$][\w$]*)');
  Result := LCoincidencia.Success;
  if Result then
  begin
    ANombre := LCoincidencia.Groups[1].Value;
    ATipo := 'const';
  end;
end;

/// <summary>
/// Nombre → tipo de lo que se declara con su tipo: «var x:T», «const x:T», los parámetros y «function get x():T». De un tipo
/// con paquete o de Vector.&lt;T&gt;, su nombre. Un nombre con dos tipos queda sin tipo.
/// </summary>
function TiposDeclaradosAs(const ALineas: TArray<string>): TDictionary<string, string>;
const
  TipoAs = '\s*:\s*(?:[a-z_][\w$]*\.)*([A-Za-z_$][\w$]*)';
var
  LVariables, LAccesores: TRegEx;
  LLinea: string;
  LCoincidencia: TMatch;
begin
  LVariables := TRegEx.Create('(?:\b(?:var|const)\s+|[(,]\s*)([A-Za-z_$][\w$]*)' + TipoAs);
  LAccesores := TRegEx.Create('\bfunction\s+get\s+([A-Za-z_$][\w$]*)\s*\(\s*\)' + TipoAs);
  Result := TDictionary<string, string>.Create;
  for LLinea in ALineas do
    if Pos(':', LLinea) > 0 then
    begin
      for LCoincidencia in LVariables.Matches(LLinea) do
        TLexicoCodigo.AgregarTipo(Result, LCoincidencia.Groups[1].Value, LCoincidencia.Groups[2].Value);
      for LCoincidencia in LAccesores.Matches(LLinea) do
        TLexicoCodigo.AgregarTipo(Result, LCoincidencia.Groups[1].Value, LCoincidencia.Groups[2].Value);
    end;
end;

function Dependencia(const ANombre, ASeccion: string): TDependenciaAnalizada;
begin
  Result.Nombre := ANombre;
  Result.Seccion := ASeccion;
end;

function TAnalizadorActionScript.Extensiones: TArray<string>;
begin
  Result := ['as'];
end;

procedure TAnalizadorActionScript.CompletarModulo(const ARuta, ARaiz: string; var AResultado: TResultadoAnalisis);
var
  LModulo: TSimboloAnalizado;
  LDependencias: TList<TDependenciaAnalizada>;
  LVistos, LNombres: THashSet<string>;
  LOriginales, LLimpias: TArray<string>;
  LDependencia: TDependenciaAnalizada;
  LCoincidencia: TMatch;
  LLinea, LNombre, LPaquete, LCarpeta, LFuentes, LSufijo: string;
  I: Integer;

  procedure Agregar(const ADependencia: TDependenciaAnalizada);
  begin
    if (ADependencia.Nombre <> '') and LVistos.Add(LowerCase(ADependencia.Nombre)) then
      LDependencias.Add(ADependencia);
  end;

  /// Las clases de una carpeta (.as y .mxml) que el archivo nombra tal cual, con sus mayúsculas.
  procedure AgregarDeCarpeta(const ACarpeta, APaquete, ASeccion: string);
  var
    LArchivo, LExtension, LClase: string;
  begin
    if not TDirectory.Exists(ACarpeta) then
      Exit;
    for LArchivo in TDirectory.GetFiles(ACarpeta) do
    begin
      LExtension := LowerCase(ExtractFileExt(LArchivo));
      if (LExtension <> '.as') and (LExtension <> '.mxml') then
        Continue;
      LClase := ChangeFileExt(ExtractFileName(LArchivo), '');
      if LNombres.Contains(LClase) then
        Agregar(Dependencia(IfThen(APaquete = '', '', APaquete + '.') + LClase, ASeccion));
    end;
  end;

begin
  LNombre := ChangeFileExt(ExtractFileName(ARuta), '');
  if LNombre = '' then
    Exit;
  SetLength(LOriginales, Length(AResultado.Lineas));
  for I := 0 to Integer(Length(LOriginales)) - 1 do
    LOriginales[I] := AResultado.Lineas[I].Texto;
  LLimpias := LimpiarAs(LOriginales);
  LPaquete := '';
  for LLinea in LLimpias do
  begin
    LCoincidencia := TRegEx.Match(LLinea, '^\s*package\b\s*([\w$.]*)');
    if LCoincidencia.Success then
    begin
      LPaquete := LCoincidencia.Groups[1].Value;
      Break;
    end;
  end;

  LModulo := Default(TSimboloAnalizado);
  LModulo.Nombre := IfThen(LPaquete = '', '', LPaquete + '.') + LNombre;
  LModulo.Tipo := 'unit';
  LModulo.Firma := MarcaModuloAs + LModulo.Nombre;
  LModulo.LineaInicio := 1;
  LModulo.LineaFin := Max(1, Integer(Length(AResultado.Lineas)));
  LModulo.Publico := True;
  // Al final: los fragmentos apuntan a los símbolos por su índice.
  AResultado.Simbolos := AResultado.Simbolos + [LModulo];

  LDependencias := TList<TDependenciaAnalizada>.Create;
  LVistos := THashSet<string>.Create;
  LNombres := THashSet<string>.Create;
  try
    // Un archivo no depende de sí mismo.
    LVistos.Add(LowerCase(LModulo.Nombre));
    for LLinea in LLimpias do
      for LNombre in TLexicoCodigo.Identificadores(LLinea) do
        LNombres.Add(LNombre);

    // La carpeta de la que cuelgan los paquetes: la del archivo sin la parte de su paquete. Vacía si no coinciden.
    LCarpeta := ExcludeTrailingPathDelimiter(ExtractFilePath(ARuta));
    LSufijo := IfThen(LPaquete = '', '', '\' + LPaquete.Replace('.', '\'));
    LFuentes := '';
    if EndsText(LSufijo, LCarpeta) then
      LFuentes := Copy(LCarpeta, 1, Length(LCarpeta) - Length(LSufijo));

    for LDependencia in AResultado.Dependencias do
      if not LDependencia.Nombre.EndsWith('.*') then
        Agregar(LDependencia)
      else if LFuentes <> '' then
      begin
        LNombre := Copy(LDependencia.Nombre, 1, Length(LDependencia.Nombre) - 2);
        AgregarDeCarpeta(LFuentes + '\' + LNombre.Replace('.', '\'), LNombre, 'import');
      end;
    // Las del mismo paquete se usan sin import.
    if LPaquete <> '' then
      AgregarDeCarpeta(LCarpeta, LPaquete, 'paquete');
    AResultado.Dependencias := LDependencias.ToArray;
  finally
    LNombres.Free;
    LVistos.Free;
    LDependencias.Free;
  end;
end;

function TAnalizadorActionScript.Analizar(const ATexto: string): TResultadoAnalisis;
var
  LOriginales, LLimpias: TArray<string>;
  LSimbolos: TList<TSimboloAnalizado>;
  LEscaner: TEscanerLlaves;
  LReservadas, LVistas: THashSet<string>;
  LReferencias: TList<TReferenciaAnalizada>;
  LSimbolo: TSimboloAnalizado;
  I, L, LIndice, LInicio, LInicioPendiente, LUltima, LAmbito: Integer;
  LTexto, LResto, LNombre, LTipo, LPadre, LClase: string;
  LTipos: TDictionary<string, string>;
  LDependencias: TList<TDependenciaAnalizada>;
  LCoincidencia: TMatch;
  LFueraDeClase, LEnMetadatos, LHayMetadatos: Boolean;
begin
  LOriginales := TLineas.Dividir(ATexto);
  LLimpias := LimpiarAs(LOriginales);
  QuitarCondicionales(LLimpias);

  LSimbolos := TList<TSimboloAnalizado>.Create;
  LEscaner := TEscanerLlaves.Create(LSimbolos);
  LReferencias := TList<TReferenciaAnalizada>.Create;
  LReservadas := TLexicoCodigo.Conjunto(PalabrasReservadasAs);
  LVistas := THashSet<string>.Create;
  LTipos := TiposDeclaradosAs(LLimpias);
  LDependencias := TList<TDependenciaAnalizada>.Create;
  try
    LInicioPendiente := 0;
    LUltima := 0;
    LEnMetadatos := False;
    for I := 0 to Integer(Length(LOriginales)) - 1 do
    begin
      L := I + 1;
      LTexto := LLimpias[I];
      LResto := Trim(LTexto);
      LAmbito := LEscaner.AmbitoClase;
      // La clase en la que está la línea: es el tipo de «this».
      LClase := '';
      LFueraDeClase := LEscaner.ClaseEnvolvente < 0;
      if not LFueraDeClase then
        LClase := LSimbolos[LEscaner.ClaseEnvolvente].Nombre;
      TLexicoCodigo.AgregarReferenciasConTipo(LTexto, L, LReservadas, LVistas, LReferencias, LClase, LTipos, True);
      if LResto = '' then
        Continue;
      LUltima := L;

      if LResto.Contains('import') then
        for LCoincidencia in TRegEx.Matches(LResto, '(?:^|;)\s*import\s+([A-Za-z_$][\w$]*(?:\.[\w$]+)*(?:\.\*)?)') do
          LDependencias.Add(Dependencia(LCoincidencia.Groups[1].Value, 'import'));
      // include "../comun/Version.as": la ruta es una cadena, borrada en la línea limpia.
      if LResto.StartsWith('include') then
      begin
        LCoincidencia := TRegEx.Match(LOriginales[I], '\binclude\s*[''"]([^''"]+)[''"]');
        if LCoincidencia.Success then
          LDependencias.Add(Dependencia(
            ChangeFileExt(ExtractFileName(LCoincidencia.Groups[1].Value.Replace('/', '\')), ''), 'include'));
      end;

      // Dentro de un método no hay declaraciones que interesen, y un «[» es un array.
      LNombre := '';
      LTipo := '';
      LPadre := '';
      if (LAmbito >= 0) or LFueraDeClase then
      begin
        LHayMetadatos := QuitarMetadatos(LResto, LEnMetadatos);
        // Solo metadatos o solo modificadores: el símbolo que sigue empieza aquí.
        if (LHayMetadatos and (LResto = '')) or
          TRegEx.IsMatch(LResto, '^(?:(?:public|private|protected|internal|static|final|dynamic|override|native)\s*)+$') then
        begin
          if LInicioPendiente = 0 then
            LInicioPendiente := L;
          LEscaner.ProcesarLinea(L, LTexto);
          Continue;
        end;
        if LFueraDeClase and DetectarTipo(LResto, LNombre, LTipo) then
          LClase := ''
        else if DetectarMiembro(LResto, LClase, LNombre, LTipo) then
        begin
          if LAmbito >= 0 then
            LPadre := LSimbolos[LAmbito].Nombre;
          if (LTipo = 'function') and DevuelveVoid(LLimpias, I) then
            LTipo := 'procedure';
        end;
      end;

      if LNombre <> '' then
      begin
        LInicio := L;
        if LInicioPendiente > 0 then
          LInicio := LInicioPendiente;
        LSimbolo := Default(TSimboloAnalizado);
        LSimbolo.Nombre := LNombre;
        LSimbolo.Tipo := LTipo;
        LSimbolo.Padre := LPadre;
        if (LTipo = 'clase') or (LTipo = 'interfaz') then
          LSimbolo.Firma := CabeceraDeClase(LLimpias, I)
        else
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
    end;
    LEscaner.Finalizar(LUltima);
    // Un método de interfaz sin «;» se cierra al llegar el siguiente: fuera las líneas vacías y los comentarios de en medio.
    for I := 0 to Integer(LSimbolos.Count) - 1 do
    begin
      LSimbolo := LSimbolos[I];
      while (LSimbolo.LineaFin > LSimbolo.LineaInicio) and (Trim(LLimpias[LSimbolo.LineaFin - 1]) = '') do
        Dec(LSimbolo.LineaFin);
      LSimbolos[I] := LSimbolo;
    end;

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
