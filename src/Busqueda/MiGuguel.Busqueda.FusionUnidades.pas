// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.FusionUnidades;

// Fusiona varias unidades (.pas) del mismo trabajo en una nueva que las contiene: los usos de interface y de
// implementation se unen (sin las propias unidades del grupo), y los cuerpos se concatenan en su sección. Solo se fusiona
// si la valoración de TSumaUnidades no encuentra problemas. Crea el fichero nuevo junto a la primera unidad; no toca las
// originales ni las unidades que las usan. El texto se genera con reglas simples: compila la unidad fusionada antes de
// usarla.

interface

type
  TFusionUnidades = class sealed
  public
    /// <summary>
    /// Escribe ANombre.pas con las unidades AIds fusionadas. Devuelve False y explica por qué en AMensaje si no se puede:
    /// nombre no válido o ya usado, problemas de la valoración, unidades con initialization/finalization o directivas de
    /// fichero, o un fichero que ya existe. ARutaNueva es la ruta del fichero creado.
    /// </summary>
    class function Fusionar(ATrabajo: Integer; const AIds: TArray<Integer>; const ANombre: string;
      out ARutaNueva, AMensaje: string): Boolean; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.IOUtils,
  System.RegularExpressions,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Busqueda.SumaUnidades,
  MiGuguel.Datos.Conexion,
  MiGuguel.Nucleo.Idioma;

type
  /// <summary>Lo que la fusión necesita de una unidad: su nombre, sus usos y el texto de sus dos secciones.</summary>
  TFuenteUnidad = record
    Nombre: string;
    Ruta: string;
    UsosInterface: TArray<string>;
    UsosImplementation: TArray<string>;
    CuerpoInterface: string;
    CuerpoImplementation: string;
  end;

function Escalar(const ASql: string; const AValores: array of Variant): string;
var
  LConsulta: TFDQuery;
begin
  Result := '';
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open(ASql, AValores);
    if not LConsulta.Eof then
      Result := LConsulta.Fields[0].AsString;
    LConsulta.Close;
  finally
    LConsulta.Free;
  end;
end;

/// <summary>El texto del fichero: UTF-8 si lo es (con o sin BOM), y ANSI si no.</summary>
function TextoDeFichero(const ARuta: string): string;
var
  LBytes, LVuelta: TBytes;
  LTexto: string;
begin
  LBytes := TFile.ReadAllBytes(ARuta);
  LTexto := TEncoding.UTF8.GetString(LBytes);
  LVuelta := TEncoding.UTF8.GetBytes(LTexto);
  if (Length(LVuelta) = Length(LBytes)) and CompareMem(@LVuelta[0], @LBytes[0], Length(LBytes)) then
  begin
    if (Length(LTexto) > 0) and (LTexto[1] = #$FEFF) then
      Delete(LTexto, 1, 1);
    Result := LTexto;
  end
  else
    Result := TEncoding.ANSI.GetString(LBytes);
end;

/// <summary>Los nombres de unidad de una cláusula uses, sin comentarios ni «in 'ruta'».</summary>
function NombresDeUsos(const ATexto: string): TArray<string>;
var
  LLimpio: string;
  LParte: string;
  LLista: TList<string>;
begin
  LLista := TList<string>.Create;
  try
    LLimpio := TRegEx.Replace(ATexto, '(?s)\{.*?\}|\(\*.*?\*\)|//[^\r\n]*|\s+in\s+''[^'']*''', ' ');
    for LParte in LLimpio.Split([',']) do
      if Trim(LParte) <> '' then
        LLista.Add(Trim(LParte));
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

/// <summary>Quita de la sección la cláusula uses que empieza en ella (si la hay) y devuelve sus nombres.</summary>
function QuitarUses(var ACuerpo: string): TArray<string>;
var
  LCoincidencia: TMatch;
begin
  Result := nil;
  LCoincidencia := TRegEx.Match(ACuerpo, '^(\s|//[^\r\n]*|\{.*?\}|\(\*.*?\*\))*uses\b(.*?);', [roSingleLine]);
  if LCoincidencia.Success then
  begin
    Result := NombresDeUsos(LCoincidencia.Groups[2].Value);
    Delete(ACuerpo, LCoincidencia.Index, LCoincidencia.Length);
  end;
end;

/// <summary>Lee las secciones de una unidad. False si el texto no tiene la forma esperada.</summary>
function LeerFuente(const ARuta, ANombre: string; out AFuente: TFuenteUnidad; out AMensaje: string): Boolean;
var
  LTexto, LCuerpo: string;
  LIface, LImpl, LFin: TMatch;
  LFinales: TMatchCollection;
begin
  Result := False;
  AFuente := Default(TFuenteUnidad);
  AFuente.Nombre := ANombre;
  AFuente.Ruta := ARuta;
  LTexto := TextoDeFichero(ARuta);
  if TRegEx.IsMatch(LTexto, '(?im)^\s*(initialization|finalization)\b') then
  begin
    AMensaje := TrF('%s tiene initialization o finalization: no se fusiona (decide cuál queda).',
      [ExtractFileName(ARuta)]);
    Exit;
  end;
  if TRegEx.IsMatch(LTexto, '\{\$(I|R|L|LINK|INCLUDE)\b', [roIgnoreCase]) then
  begin
    AMensaje := TrF('%s tiene directivas de fichero ({$I}, {$R} o {$L}): no se fusiona.', [ExtractFileName(ARuta)]);
    Exit;
  end;
  LIface := TRegEx.Match(LTexto, '(?im)^\s*interface\b');
  LImpl := TRegEx.Match(LTexto, '(?im)^\s*implementation\b');
  LFinales := TRegEx.Matches(LTexto, '(?im)^\s*end\.');
  if (not LIface.Success) or (not LImpl.Success) or (LFinales.Count = 0) then
  begin
    AMensaje := TrF('No encuentro las secciones interface, implementation y end. de %s.', [ExtractFileName(ARuta)]);
    Exit;
  end;
  LFin := LFinales[LFinales.Count - 1];

  LCuerpo := Copy(LTexto, LIface.Index + LIface.Length, LImpl.Index - (LIface.Index + LIface.Length));
  AFuente.UsosInterface := QuitarUses(LCuerpo);
  AFuente.CuerpoInterface := LCuerpo;

  LCuerpo := Copy(LTexto, LImpl.Index + LImpl.Length, LFin.Index - (LImpl.Index + LImpl.Length));
  AFuente.UsosImplementation := QuitarUses(LCuerpo);
  AFuente.CuerpoImplementation := LCuerpo;

  Result := True;
end;

/// <summary>Une nombres sin repetir (sin distinguir mayúsculas), dejando fuera los de AExcluir.</summary>
function UnirNombres(const AListas: TArray<TArray<string>>; const AExcluir: TArray<string>): TArray<string>;
var
  LLista: TList<string>;
  LMinusculas: TDictionary<string, Boolean>;
  LNombre, LLower: string;
  LLista2: TArray<string>;
  LExcluido: string;
  LLeer: Boolean;
begin
  LLista := TList<string>.Create;
  LMinusculas := TDictionary<string, Boolean>.Create;
  try
    for LLista2 in AListas do
      for LNombre in LLista2 do
      begin
        LLower := LowerCase(LNombre);
        LLeer := False;
        for LExcluido in AExcluir do
          if LowerCase(LExcluido) = LLower then
            LLeer := True;
        if LLeer or LMinusculas.ContainsKey(LLower) then
          Continue;
        LMinusculas.Add(LLower, True);
        LLista.Add(LNombre);
      end;
    Result := LLista.ToArray;
  finally
    LMinusculas.Free;
    LLista.Free;
  end;
end;

function ListaUses(const ANombres: TArray<string>): string;
begin
  Result := string.Join(', ', ANombres);
end;

function Concatenar(const A, B: TArray<string>): TArray<string>;
var
  I: Integer;
begin
  SetLength(Result, Integer(Length(A)) + Integer(Length(B)));
  for I := 0 to Integer(High(A)) do
    Result[I] := A[I];
  for I := 0 to Integer(High(B)) do
    Result[Integer(Length(A)) + I] := B[I];
end;

function NombreValido(const ANombre: string): Boolean;
begin
  Result := TRegEx.IsMatch(ANombre, '^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)*$');
end;

function UnidadIndexada(ATrabajo: Integer; const ANombre: string): Boolean;
begin
  Result := StrToIntDef(Escalar(
    'SELECT COUNT(*) FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
    'WHERE s.tipo = ''unit'' AND s.nombre_minusculas = ? AND a.trabajo_id = ?',
    [LowerCase(ANombre), ATrabajo]), 0) > 0;
end;

class function TFusionUnidades.Fusionar(ATrabajo: Integer; const AIds: TArray<Integer>; const ANombre: string;
  out ARutaNueva, AMensaje: string): Boolean;
var
  LValoracion: TValoracionSuma;
  LProblema: TProblemaSuma;
  LFuentes: TArray<TFuenteUnidad>;
  LFuente: TFuenteUnidad;
  LId: Integer;
  LRuta, LNombre, LTexto, LDirectorio: string;
  LTextoNuevo: TStringBuilder;
  LUsosInterface, LUsosImplementation: TArray<TArray<string>>;
  LMiembros: TArray<string>;
  LVistos: TDictionary<string, Boolean>;
  LIfaceUses, LTodosUsos: TArray<string>;
  I: Integer;
  LLista: TList<TFuenteUnidad>;
begin
  Result := False;
  ARutaNueva := '';
  AMensaje := '';

  if not NombreValido(ANombre) then
  begin
    AMensaje := TrF('El nombre «%s» no vale: letras, cifras, guion bajo y puntos, sin empezar por cifra.', [ANombre]);
    Exit;
  end;
  if UnidadIndexada(ATrabajo, ANombre) then
  begin
    AMensaje := TrF('Ya hay una unidad indexada llamada %s en este trabajo: elige otro nombre.', [ANombre]);
    Exit;
  end;

  LValoracion := TSumaUnidades.Valorar(AIds);
  for LProblema in LValoracion.Problemas do
    if LProblema.Tipo = 'entrada' then
    begin
      AMensaje := LProblema.Detalle;
      Exit;
    end;
  if not LValoracion.Puede then
  begin
    AMensaje := TrF('No se fusiona: la valoración encuentra %d problema(s). Revísalos en la valoración antes de ' +
        'fusionar.', [Length(LValoracion.Problemas)]);
    Exit;
  end;

  // Las unidades del grupo, con sus rutas y su texto, en el orden en que se pidieron.
  LVistos := TDictionary<string, Boolean>.Create;
  LLista := TList<TFuenteUnidad>.Create;
  try
    for LId in AIds do
    begin
      LRuta := Escalar('SELECT ruta FROM archivos WHERE id = ?', [LId]);
      LNombre := Escalar('SELECT nombre FROM simbolos WHERE archivo_id = ? AND tipo = ''unit'' LIMIT 1', [LId]);
      if (LRuta = '') or (LNombre = '') then
        Continue;
      // Un id repetido, o una unidad ya tomada por su nombre, cuenta una vez.
      if LVistos.ContainsKey(LowerCase(LNombre)) then
        Continue;
      LVistos.Add(LowerCase(LNombre), True);
      if not TFile.Exists(LRuta) then
      begin
        AMensaje := TrF('No encuentro el fichero %s en el disco.', [LRuta]);
        Exit;
      end;
      if not LeerFuente(LRuta, LNombre, LFuente, AMensaje) then
        Exit;
      LLista.Add(LFuente);
    end;
    LFuentes := LLista.ToArray;
  finally
    LLista.Free;
    LVistos.Free;
  end;

  if Length(LFuentes) < 2 then
  begin
    AMensaje := Tr('Hacen falta al menos dos unidades para fusionar.');
    Exit;
  end;

  LDirectorio := ExtractFilePath(LFuentes[0].Ruta);
  ARutaNueva := TPath.Combine(LDirectorio, ANombre + '.pas');
  if TFile.Exists(ARutaNueva) then
  begin
    AMensaje := TrF('Ya existe %s: no sobrescribo ningún fichero. Elige otro nombre.', [ARutaNueva]);
    ARutaNueva := '';
    Exit;
  end;

  SetLength(LMiembros, Length(LFuentes));
  SetLength(LUsosInterface, Length(LFuentes));
  SetLength(LUsosImplementation, Length(LFuentes));
  for I := 0 to Integer(High(LFuentes)) do
  begin
    LMiembros[I] := LFuentes[I].Nombre;
    LUsosInterface[I] := LFuentes[I].UsosInterface;
    LUsosImplementation[I] := LFuentes[I].UsosImplementation;
  end;

  LTextoNuevo := TStringBuilder.Create;
  try
    LTextoNuevo.AppendLine(TrF('// Unidad fusionada por MiGuguel a partir de: %s.', [ListaUses(LMiembros)]));
    LTextoNuevo.AppendLine(Tr('// Generada con reglas de texto: compílala y revisa su contenido antes de usarla.'));
    LTextoNuevo.AppendLine('unit ' + ANombre + ';');
    LTextoNuevo.AppendLine('');
    LTextoNuevo.AppendLine('interface');
    LTextoNuevo.AppendLine('');
    LIfaceUses := UnirNombres(LUsosInterface, LMiembros);
    LTexto := ListaUses(LIfaceUses);
    if LTexto <> '' then
    begin
      LTextoNuevo.AppendLine('uses');
      LTextoNuevo.AppendLine('  ' + LTexto + ';');
      LTextoNuevo.AppendLine('');
    end;
    for LFuente in LFuentes do
    begin
      LTextoNuevo.AppendLine('// ---- ' + LFuente.Nombre + ' ----');
      LTextoNuevo.Append(LFuente.CuerpoInterface);
    end;
    LTextoNuevo.AppendLine('');
    LTextoNuevo.AppendLine('implementation');
    LTextoNuevo.AppendLine('');
    // En implementation no se repite lo que ya usa la interface.
    LTodosUsos := Concatenar(LMiembros, LIfaceUses);
    LTexto := ListaUses(UnirNombres(LUsosImplementation, LTodosUsos));
    if LTexto <> '' then
    begin
      LTextoNuevo.AppendLine('uses');
      LTextoNuevo.AppendLine('  ' + LTexto + ';');
      LTextoNuevo.AppendLine('');
    end;
    for LFuente in LFuentes do
    begin
      LTextoNuevo.AppendLine('// ---- ' + LFuente.Nombre + ' ----');
      LTextoNuevo.Append(LFuente.CuerpoImplementation);
    end;
    LTextoNuevo.AppendLine('');
    LTextoNuevo.AppendLine('end.');
    TFile.WriteAllText(ARutaNueva, LTextoNuevo.ToString, TEncoding.UTF8);
  finally
    LTextoNuevo.Free;
  end;

  AMensaje := TrF('Fusionadas %d unidades en %s. Las originales no se han tocado.', [Length(LFuentes), ARutaNueva]);
  Result := True;
end;

end.
