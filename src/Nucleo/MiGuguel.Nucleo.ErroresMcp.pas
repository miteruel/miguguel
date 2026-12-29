unit MiGuguel.Nucleo.ErroresMcp;

// Copyright: Antonio Alcazar Ruiz 2026

/// <summary>
/// Códigos de error de las herramientas MCP (regla R8 de la auditoría MCP-first): un conjunto pequeño y común, la lista
/// que cada herramienta declara según su ficha (en el _meta de tools/list) y la clasificación de un resultado con
/// isError por su texto. El texto sigue siendo la explicación para el agente; el código es para que un cliente decida
/// sin leer frases (reintentar si «ocupado», pedir confirmación si «confirmacion_requerida»...).
/// </summary>

interface

uses
  MiGuguel.Nucleo.Herramientas;

const
  ErrorArgumentoInvalido = 'argumento_invalido';
  ErrorNoEncontrado = 'no_encontrado';
  ErrorConfirmacionRequerida = 'confirmacion_requerida';
  ErrorSoloLectura = 'solo_lectura';
  ErrorModuloApagado = 'modulo_apagado';
  ErrorOcupado = 'ocupado';
  ErrorTiempoAgotado = 'tiempo_agotado';
  ErrorInterno = 'interno';
  /// <summary>Un fallo propio de la herramienta que no encaja en los demás: el texto lo explica.</summary>
  ErrorFallo = 'fallo';

type
  TErroresMcp = class
  public
    /// <summary>
    /// Los códigos que puede dar una herramienta: los comunes a todas y, según su ficha, ocupado (lee el índice),
    /// solo_lectura (escribe) y confirmacion_requerida (pide confirmar). Sin ficha, solo los comunes.
    /// </summary>
    class function Declarados(const ANombre: string): TArray<string>; static;
    /// <summary>
    /// El código de un resultado con error, por su texto. ErrorFallo si no encaja en ninguno. Reconoce el texto en
    /// español y, si viene traducido, por las traducciones del catálogo del idioma activo: cada una cuyo texto en
    /// español da un código cuenta como patrón de ese código.
    /// </summary>
    class function Clasificar(const ATexto: string): string; static;
    /// <summary>La clasificación por las frases en español, sin mirar las traducciones.</summary>
    class function ClasificarEspanol(const ATexto: string): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.RegularExpressions,
  System.StrUtils,
  System.SyncObjs,
  System.SysUtils,
  MiGuguel.Nucleo.Idioma;

type
  /// <summary>Una traducción que, en español, da un código: su patrón (los %s, %d... valen cualquier texto).</summary>
  TPatronError = record
    Patron: TRegEx;
    Codigo: string;
  end;

  /// <summary>Los patrones de un idioma, con la generación de los catálogos con la que se hicieron.</summary>
  TPatronesIdioma = record
    Generacion: Integer;
    Patrones: TArray<TPatronError>;
  end;

var
  GCerrojoPatrones: TCriticalSection;
  GPatrones: TDictionary<string, TPatronesIdioma>;

const
  /// <summary>Mínimo de letras fijas de una traducción para usarla de patrón: «%s.» casaría con cualquier texto.</summary>
  MinimoLetrasPatron = 8;
  /// <summary>El orden en que se prueban los códigos: el mismo que en español, las marcas del servidor primero.</summary>
  OrdenCodigos: array[0..7] of string = (ErrorModuloApagado, ErrorSoloLectura, ErrorTiempoAgotado, ErrorOcupado,
    ErrorConfirmacionRequerida, ErrorInterno, ErrorArgumentoInvalido, ErrorNoEncontrado);

/// <summary>
/// El patrón de una traducción: el texto fijo, escapado, y cada marcador de Format (%s, %d, %0:s, %.2f...) como un
/// texto cualquiera. %% es un %. Devuelve cuántas letras fijas tiene, para descartar los patrones que casan con todo.
/// </summary>
function PatronDe(const ATraduccion: string; out ALetras: Integer): string;
var
  LMarca: TMatch;
  LDesde: Integer;
  LFijo: string;
begin
  Result := '';
  ALetras := 0;
  LDesde := 1;
  for LMarca in TRegEx.Matches(ATraduccion, '%%|%(\d+:)?-?\d*(\.\d+)?[a-zA-Z]') do
  begin
    LFijo := Copy(ATraduccion, LDesde, LMarca.Index - LDesde);
    Result := Result + TRegEx.Escape(LFijo);
    Inc(ALetras, Length(Trim(LFijo)));
    if LMarca.Value = '%%' then
      Result := Result + '%'
    else
      Result := Result + '[\s\S]*?';
    LDesde := LMarca.Index + LMarca.Length;
  end;
  LFijo := Copy(ATraduccion, LDesde, MaxInt);
  Result := Result + TRegEx.Escape(LFijo);
  Inc(ALetras, Length(Trim(LFijo)));
end;

class function TErroresMcp.Declarados(const ANombre: string): TArray<string>;
var
  LFicha: TFichaHerramienta;
  LPermiso: string;
  LLee, LEscribe: Boolean;
begin
  Result := [ErrorArgumentoInvalido, ErrorNoEncontrado, ErrorModuloApagado, ErrorTiempoAgotado, ErrorInterno,
    ErrorFallo];
  if not TCatalogoHerramientas.Buscar(ANombre, LFicha) then
    Exit;
  LLee := False;
  LEscribe := False;
  for LPermiso in LFicha.Permisos.Split([',']) do
  begin
    if StartsText('indice:', Trim(LPermiso)) then
      LLee := True;
    if EndsText(':escribir', Trim(LPermiso)) or EndsText(':ejecutar', Trim(LPermiso)) then
      LEscribe := True;
  end;
  if LLee then
    Result := Result + [ErrorOcupado];
  if LEscribe then
    Result := Result + [ErrorSoloLectura];
  if LFicha.Confirmacion <> cfNinguna then
    Result := Result + [ErrorConfirmacionRequerida];
end;

/// <summary>
/// Los patrones del catálogo de un idioma: los de cada traducción cuyo texto en español da un código distinto de
/// ErrorFallo, en el orden de OrdenCodigos. Se hacen una vez por idioma y se rehacen si los catálogos se recargan.
/// </summary>
function PatronesDe(const AIdioma: string): TArray<TPatronError>;
var
  LGuardados: TPatronesIdioma;
  LGeneracion, LLetras: Integer;
  LPar: TPair<string, string>;
  LPorCodigo: TObjectDictionary<string, TList<TPatronError>>;
  LLista: TList<TPatronError>;
  LPatron: TPatronError;
  LCodigo, LTexto: string;
begin
  LGeneracion := TIdioma.Generacion;
  GCerrojoPatrones.Enter;
  try
    if GPatrones.TryGetValue(AIdioma, LGuardados) and (LGuardados.Generacion = LGeneracion) then
      Exit(LGuardados.Patrones);
  finally
    GCerrojoPatrones.Leave;
  end;

  LPorCodigo := TObjectDictionary<string, TList<TPatronError>>.Create([doOwnsValues]);
  try
    for LPar in TIdioma.Pares(AIdioma) do
    begin
      if (LPar.Value = '') or (LPar.Value = LPar.Key) then
        Continue;
      LCodigo := TErroresMcp.ClasificarEspanol(LPar.Key);
      if LCodigo = ErrorFallo then
        Continue;
      LTexto := PatronDe(LPar.Value, LLetras);
      if LLetras < MinimoLetrasPatron then
        Continue;
      LPatron.Patron := TRegEx.Create(LTexto, [roIgnoreCase]);
      LPatron.Codigo := LCodigo;
      if not LPorCodigo.TryGetValue(LCodigo, LLista) then
      begin
        LLista := TList<TPatronError>.Create;
        LPorCodigo.Add(LCodigo, LLista);
      end;
      LLista.Add(LPatron);
    end;
    Result := nil;
    for LCodigo in OrdenCodigos do
      if LPorCodigo.TryGetValue(LCodigo, LLista) then
        Result := Result + LLista.ToArray;
  finally
    LPorCodigo.Free;
  end;

  LGuardados.Generacion := LGeneracion;
  LGuardados.Patrones := Result;
  GCerrojoPatrones.Enter;
  try
    GPatrones.AddOrSetValue(AIdioma, LGuardados);
  finally
    GCerrojoPatrones.Leave;
  end;
end;

function ClasificarTraducido(const ATexto, AIdioma: string): string;
var
  LPatron: TPatronError;
begin
  for LPatron in PatronesDe(AIdioma) do
    if LPatron.Patron.IsMatch(ATexto) then
      Exit(LPatron.Codigo);
  Result := ErrorFallo;
end;

class function TErroresMcp.Clasificar(const ATexto: string): string;
var
  LIdioma: string;
begin
  Result := ClasificarEspanol(ATexto);
  if Result <> ErrorFallo then
    Exit;
  // El texto puede venir traducido: se busca entre las traducciones del idioma de este hilo y, si es otro, del idioma
  // del proceso (la herramienta corre en su propio hilo, que usa el del proceso).
  LIdioma := TIdioma.Actual;
  if LIdioma <> TIdioma.Base then
    Result := ClasificarTraducido(ATexto, LIdioma);
  if (Result = ErrorFallo) and (TIdioma.Defecto <> LIdioma) and (TIdioma.Defecto <> TIdioma.Base) then
    Result := ClasificarTraducido(ATexto, TIdioma.Defecto);
end;

class function TErroresMcp.ClasificarEspanol(const ATexto: string): string;
begin
  // El orden importa: las marcas del servidor (módulo, solo lectura, tiempo) antes que las frases de las herramientas.
  if ContainsText(ATexto, 'no está incluida en el perfil') or ContainsText(ATexto, 'no está en los módulos que pide') or
    ContainsText(ATexto, 'que no está compilado en este MiGuguel') then
    Exit(ErrorModuloApagado);
  if ContainsText(ATexto, 'modo solo lectura') then
    Exit(ErrorSoloLectura);
  if ContainsText(ATexto, 'se dejó de esperar') then
    Exit(ErrorTiempoAgotado);
  if ContainsText(ATexto, 'base de datos está ocupada') then
    Exit(ErrorOcupado);
  if ContainsText(ATexto, 'confirmar=1') or ContainsText(ATexto, 'confirmar=true') then
    Exit(ErrorConfirmacionRequerida);
  // Una excepción no prevista: ErrorInterno del registro escribe «error interno (código …)».
  if ContainsText(ATexto, 'error interno (código') then
    Exit(ErrorInterno);
  // «Error: » sin «error interno» es una EArgumentException: un argumento que la herramienta no acepta.
  if StartsText('Falta ', ATexto) or StartsText('Error: ', ATexto) or ContainsText(ATexto, 'debe ser') or
    ContainsText(ATexto, 'no es válid') then
    Exit(ErrorArgumentoInvalido);
  if ContainsText(ATexto, 'No hay ningún') or ContainsText(ATexto, 'no existe') or ContainsText(ATexto, 'No existe') or
    ContainsText(ATexto, 'No encuentro') or ContainsText(ATexto, 'no encontrad') or ContainsText(ATexto, 'desconocid') then
    Exit(ErrorNoEncontrado);
  Result := ErrorFallo;
end;

initialization
  GCerrojoPatrones := TCriticalSection.Create;
  GPatrones := TDictionary<string, TPatronesIdioma>.Create;

finalization
  GPatrones.Free;
  GCerrojoPatrones.Free;

end.
