// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Contraste;

interface

uses
  MiGuguel.Datos.Bitacora,
  MiGuguel.Datos.Encargos;

type
  TClaseDicho = (cdPruebas, cdCompila, cdCommit);
  TClasesDicho = set of TClaseDicho;

  /// <summary>Algo comprobable que el agente dice en su respuesta: la frase en la que lo dice.</summary>
  TDicho = record
    Clase: TClaseDicho;
    Frase: string;
  end;

  /// <summary>
  /// Lo dicho frente a lo visto: vdVisto (se vio acabar bien), vdAntesDeCambiar (se vio, pero después cambió código), vdFallo
  /// (lo último que se vio de eso falló), vdSinVer (la sesión se observa y no se vio), vdSinSaber (se vio lanzar y no cómo
  /// acabó), vdSinObservar (de esa sesión no llega nada: no se puede decir).
  /// </summary>
  TVeredictoDicho = (vdVisto, vdAntesDeCambiar, vdFallo, vdSinVer, vdSinSaber, vdSinObservar);

  TContrasteDicho = record
    Dicho: TDicho;
    Veredicto: TVeredictoDicho;
    /// <summary>La acción en la que se basa, si la hay (Id distinto de 0).</summary>
    Accion: TAccionAgente;
    /// <summary>True si es para mirarlo: vdAntesDeCambiar, vdFallo o vdSinVer.</summary>
    function Avisa: Boolean;
  end;

  /// <summary>
  /// Lo que un agente dice haber comprobado frente a lo que vieron los hooks. Solo reconoce frases claras de tres clases
  /// (pruebas que pasan, código que compila, commit hecho): prefiere callar a acusar en falso. Que no se viera no quiere decir
  /// que no se hiciera: pudo hacerse donde los hooks no miran.
  /// </summary>
  TContrasteEncargo = class sealed
  public
    /// <summary>Lo comprobable que afirma el texto, como mucho uno por clase. No mira el código ni las citas.</summary>
    class function Dichos(const ATexto: string): TArray<TDicho>; static;
    class function DeEncargo(const AEncargo: TEncargo): TArray<TContrasteDicho>; static;
    /// <summary>Qué se vio de esa clase en un encargo terminado, lo diga el agente o no.</summary>
    class function Ver(const AEncargo: TEncargo; AClase: TClaseDicho): TContrasteDicho; static;
    class function Nombre(AClase: TClaseDicho): string; static;
    /// <summary>El veredicto, en una frase.</summary>
    class function Explicar(const AContraste: TContrasteDicho): string; static;
  end;

implementation

uses
  System.DateUtils,
  System.RegularExpressions,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Busqueda.Atencion,
  MiGuguel.Busqueda.Bitacora,
  MiGuguel.Busqueda.Todo;

const
  MaxFrase = 200;
  /// Más larga no es una frase: es un volcado, y las expresiones tardarían mucho en él.
  MaxMirada = 1000;
  // Se aplican al texto de Llano: en minúsculas y sin tildes, porque \b y \w no las cuentan como letras.
  /// Lo que hay que quitar antes de buscar una negación: «sin fallos» es buena noticia.
  ReBuenas = '\b(sin|ningun|ninguna|cero|0|no|without|zero)\s+(\w+\s+)?(errores|error|fallos?|avisos?|advertencias|failures?|errors?|warnings?)\b';
  /// La frase no afirma algo ya hecho: es una condición, un encargo, un plan o una duda.
  ReNoAfirma = '[¿?]|\b(si|cuando|hasta que|para que|antes de|despues de que|deberian?|falta|faltan|hay que|tienes que|' +
    'puedes|podrias?|recuerda|quieres|pendiente|voy a|hare|if|when|once|until|should|will|would|must|please|let me)\b';
  ReNiega = '\b(no|ni|sin|nunca|tampoco|todavia|aun|not|never|without|cannot|fail(s|ed|ing)?|fall(a|an|aron|ando|os?)|rot[oa]s?|broken)\b|n''t\b';
  Prueba = '(pruebas?|tests?|comprobacion completa|comprobar-todo\S*|suite)';
  Pasa = '(pasan|pasa|pasaron|pasado|pasando|correct[oa]s?|en verde|pass|passes|passed|passing|green)';
  RePruebas = '\b' + Prueba + '\b.*\b' + Pasa + '\b|\b(pasan|pasa|pasaron|passed|passing)\b.*\b' + Prueba + '\b' +
    '|\b\d+\s*(/|de|of)\s*\d+\s+(pruebas|tests)\b';
  ReCompila = '\b(el|la|los|las|proyecto|todo|ya|perfiles|codigo|unidad|ambos)\s+(\w+\s+)?compilan?\b|\bcompilan?\s+(sin|bien|correctamente|limpi[oa])\b' +
    '|\b(compilaron|he compilado|ha compilado|hemos compilado)\b|\bcompilacion\s+(\w+\s+)?(correcta|limpia|sin|pasa|bien)\b' +
    '|\b(it|code|project|everything)\s+(\w+\s+)?(compiles|builds)\b|\bbuild\s+(passes|passed|succeeds|succeeded|is clean)\b';
  ReCommit = '\bcommit\s+(\w+\s+)?(hecho|creado|realizado|created|done)\b|\b(he hecho|hice|hecho|creado)\s+(el\s+|un\s+)?commit\b' +
    '|\b(created|made)\s+(a\s+|the\s+)?commit\b|\bcommitted\b';

/// <summary>En minúsculas y sin tildes, salvo lo que sin ellas diría otra cosa: «pasó» no es «paso», ni «sí» es «si».</summary>
function Llano(const ATexto: string): string;
begin
  Result := TBuscadorTodo.Plano(ATexto.ToLower.Replace('pasó', 'pasaron').Replace('compiló', 'compilaron')
    .Replace('falló', 'fallaron').Replace('sí', 'vale'));
end;

function TContrasteDicho.Avisa: Boolean;
begin
  Result := Veredicto in [vdAntesDeCambiar, vdFallo, vdSinVer];
end;

/// <summary>El texto sin bloques de código, citas ni tablas, que no son palabras del agente sobre lo que hizo.</summary>
function SoloProsa(const ATexto: string): string;
var
  LLinea: string;
  LEnBloque: Boolean;
begin
  Result := '';
  LEnBloque := False;
  for LLinea in ATexto.Replace(#13, '').Split([#10]) do
  begin
    if LLinea.TrimLeft.StartsWith('```') then
      LEnBloque := not LEnBloque
    else if not LEnBloque and not LLinea.TrimLeft.StartsWith('>') and not LLinea.TrimLeft.StartsWith('|') then
      Result := Result + LLinea.Replace('*', '') + #10;
  end;
end;

/// <summary>True si algún trozo de la frase (entre comas o «pero») lo afirma sin negarlo.</summary>
function Afirma(const AFrase, APatron: string): Boolean;
var
  LTrozo, LResto: string;
begin
  for LTrozo in TRegEx.Split(AFrase, ',|;|:\s|\s(?:pero|aunque|but|although|y|and)\s') do
    if TRegEx.IsMatch(LTrozo, APatron) then
    begin
      LResto := TRegEx.Replace(LTrozo, ReBuenas, ' ');
      if not TRegEx.IsMatch(LResto, ReNiega) then
        Exit(True);
    end;
  Result := False;
end;

function Nombra(const AFrase, APalabras: string): Boolean;
var
  LPalabra: string;
begin
  for LPalabra in APalabras.Split(['|']) do
    if ContainsText(AFrase, LPalabra) then
      Exit(True);
  Result := False;
end;

class function TContrasteEncargo.Dichos(const ATexto: string): TArray<TDicho>;
const
  Patrones: array[TClaseDicho] of string = (RePruebas, ReCompila, ReCommit);
  /// Alguna de estas está en cualquier frase que encaje con su patrón.
  Palabras: array[TClaseDicho] of string = ('prueba|test|comproba|suite', 'compil|build', 'commit');
var
  LFrases: TArray<string>;
  LFrase, LBaja: string;
  LClase: TClaseDicho;
  LDicho: TDicho;
begin
  Result := [];
  // Un punto dentro de «comprobar-todo.ps1» no acaba la frase: hace falta un blanco detrás.
  LFrases := TRegEx.Split(SoloProsa(ATexto), '(?<=[.!?])\s+|\n+');
  for LClase := Low(TClaseDicho) to High(TClaseDicho) do
    for LFrase in LFrases do
    begin
      // Casi ninguna frase nombra nada de esto, y las expresiones cuestan cien veces más que mirarlo.
      if (Length(LFrase) > MaxMirada) or not Nombra(LFrase, Palabras[LClase]) then
        Continue;
      LBaja := Llano(LFrase);
      if (Trim(LBaja) = '') or TRegEx.IsMatch(LBaja, ReNoAfirma) or not Afirma(LBaja, Patrones[LClase]) then
        Continue;
      LDicho.Clase := LClase;
      LDicho.Frase := Trim(LFrase);
      if Length(LDicho.Frase) > MaxFrase then
        LDicho.Frase := Copy(LDicho.Frase, 1, MaxFrase - 1) + '…';
      Result := Result + [LDicho];
      Break;
    end;
end;

function Sirve(const AAccion: TAccionAgente; AClase: TClaseDicho): Boolean;
begin
  case AClase of
    cdPruebas: Result := AAccion.Tipo = 'prueba';
    // Unas pruebas que pasan también se han compilado.
    cdCompila: Result := (AAccion.Tipo = 'compilacion') or ((AAccion.Tipo = 'prueba') and (AAccion.Resultado = 'ok'));
  else
    Result := AAccion.Tipo = 'commit';
  end;
end;

function Antes(const AFecha: string; AHoras: Integer): string;
var
  LFecha: TDateTime;
begin
  if not TryISO8601ToDate(AFecha.Replace(' ', 'T'), LFecha) then
    Exit(AFecha);
  Result := FormatDateTime('yyyy-mm-dd hh:nn:ss', IncHour(LFecha, -AHoras));
end;

function CambioCodigo(const AEncargo: TEncargo): Boolean;
var
  LArchivo: TArchivoEncargo;
begin
  for LArchivo in TEncargos.Archivos(AEncargo.Id) do
    if (LArchivo.Cambio <> 'confirmado') and TAtencion.EsCodigo(LArchivo.Ruta) then
      Exit(True);
  Result := False;
end;

/// <summary>True si AAccion es una edición de código. Lo editado con un comando no se distingue aquí.</summary>
function EditaCodigo(const AAccion: TAccionAgente): Boolean;
var
  LRuta: string;
begin
  if (AAccion.Tipo = 'edicion') and (AAccion.Resultado = 'ok') then
    for LRuta in AAccion.Archivos.Split([#10]) do
      if TAtencion.EsCodigo(Trim(LRuta)) then
        Exit(True);
  Result := False;
end;

/// <summary>Decide con las acciones de la más reciente a la más antigua. False si ninguna es de esa clase.</summary>
function Decidir(const AAcciones: TArray<TAccionAgente>; ACambioDespues: Boolean; var AContraste: TContrasteDicho): Boolean;
var
  LAccion: TAccionAgente;
begin
  Result := False;
  for LAccion in AAcciones do
  begin
    if Sirve(LAccion, AContraste.Dicho.Clase) then
    begin
      AContraste.Accion := LAccion;
      if LAccion.Resultado = 'desconocido' then
        AContraste.Veredicto := vdSinSaber
      else if LAccion.Resultado <> 'ok' then
        AContraste.Veredicto := vdFallo
      else if ACambioDespues and (AContraste.Dicho.Clase <> cdCommit) then
        AContraste.Veredicto := vdAntesDeCambiar
      else
        AContraste.Veredicto := vdVisto;
      Exit(True);
    end;
    ACambioDespues := ACambioDespues or EditaCodigo(LAccion);
  end;
end;

type
  /// <summary>Lo que se vio de la sesión de un encargo, para juzgar con ello.</summary>
  TVisto = record
    /// <summary>False: de esa sesión no llega nada.</summary>
    Observada: Boolean;
    CambioCodigo: Boolean;
    Suyas: TArray<TAccionAgente>;
    DeAntes: TArray<TAccionAgente>;
  end;

function Reunir(const AEncargo: TEncargo): TVisto;
var
  LFiltro: TFiltroBitacora;
begin
  LFiltro := Default(TFiltroBitacora);
  LFiltro.Sesion := AEncargo.Sesion;
  LFiltro.Origen := TBitacora.Observado;
  LFiltro.Limite := 1;
  Result.Observada := Length(TBitacora.Listar(LFiltro)) > 0;
  LFiltro.Limite := 0;
  LFiltro.Desde := AEncargo.Inicio;
  LFiltro.Hasta := AEncargo.Fin;
  Result.Suyas := TBitacora.Listar(LFiltro);
  // «Las pruebas pasaron» puede hablar de un encargo anterior de la misma sesión.
  LFiltro.Desde := Antes(AEncargo.Inicio, TAnalisisBitacora.HorasContraste);
  LFiltro.Hasta := AEncargo.Inicio;
  Result.DeAntes := TBitacora.Listar(LFiltro);
  Result.CambioCodigo := CambioCodigo(AEncargo);
end;

function Juzgar(const AEncargo: TEncargo; const AVisto: TVisto; const ADicho: TDicho): TContrasteDicho;
begin
  Result := Default(TContrasteDicho);
  Result.Dicho := ADicho;
  if (ADicho.Clase = cdCommit) and (AEncargo.TotalCommits > 0) then
    Result.Veredicto := vdVisto
  else if not AVisto.Observada then
    Result.Veredicto := vdSinObservar
  else if not Decidir(AVisto.Suyas, False, Result) and not Decidir(AVisto.DeAntes, AVisto.CambioCodigo, Result) then
    Result.Veredicto := vdSinVer;
end;

class function TContrasteEncargo.DeEncargo(const AEncargo: TEncargo): TArray<TContrasteDicho>;
var
  LDichos: TArray<TDicho>;
  LDicho: TDicho;
  LVisto: TVisto;
begin
  Result := [];
  if AEncargo.Fin = '' then
    Exit;
  LDichos := Dichos(AEncargo.Respuesta);
  if Length(LDichos) = 0 then
    Exit;
  LVisto := Reunir(AEncargo);
  for LDicho in LDichos do
    Result := Result + [Juzgar(AEncargo, LVisto, LDicho)];
end;

class function TContrasteEncargo.Ver(const AEncargo: TEncargo; AClase: TClaseDicho): TContrasteDicho;
var
  LDicho: TDicho;
begin
  LDicho.Clase := AClase;
  LDicho.Frase := '';
  Result := Juzgar(AEncargo, Reunir(AEncargo), LDicho);
end;

class function TContrasteEncargo.Nombre(AClase: TClaseDicho): string;
begin
  case AClase of
    cdPruebas: Result := Tr('Las pruebas pasan');
    cdCompila: Result := Tr('Compila');
  else
    Result := Tr('Commit hecho');
  end;
end;

class function TContrasteEncargo.Explicar(const AContraste: TContrasteDicho): string;
begin
  case AContraste.Veredicto of
    vdVisto:
      if AContraste.Accion.Id = 0 then
        Result := Tr('Se vio en el repositorio.')
      else
        Result := TrF('Se vio acabar bien (%s).', [AContraste.Accion.Fecha]);
    vdAntesDeCambiar:
      Result := TrF('Se vio acabar bien (%s), pero después cambió código.', [AContraste.Accion.Fecha]);
    vdFallo:
      Result := TrF('Lo último que se vio de esto falló (%s).', [AContraste.Accion.Fecha]);
    vdSinVer:
      Result := Tr('No se vio. Pudo hacerlo donde los hooks no miran.');
    vdSinSaber:
      Result := TrF('Se vio lanzar (%s), pero no cómo acabó.', [AContraste.Accion.Fecha]);
  else
    Result := Tr('De esta sesión no llegan acciones: no se puede comprobar.');
  end;
end;

end.
