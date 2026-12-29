unit MiGuguel.Busqueda.CarpetasCubiertas;

// Copyright: Antonio Alcazar Ruiz 2026
// Carpetas cubiertas de un trabajo de parcelas: aquellas cuyos archivos tienen todos otra copia (el mismo hash) fuera de
// la carpeta, aunque esas copias estén repartidas en sitios distintos. Se pueden quitar sin perder nada. Las carpetas
// duplicadas de /parcelas son el caso particular en que todas las copias están juntas en otra carpeta igual.

interface

uses
  System.SysUtils;

type
  /// <summary>Una carpeta donde hay copias de los archivos de una cubierta, y cuántos de ellos.</summary>
  TCopiaEn = record
    Carpeta: string;
    Archivos: Integer;
  end;

  TCarpetaCubierta = record
    Id: Integer;
    Ruta: string;
    /// <summary>Archivos y bytes de toda su rama.</summary>
    Archivos: Integer;
    Tamano: Int64;
    /// <summary>Las carpetas que más copias tienen (hasta tres), de más a menos.</summary>
    CopiasEn: TArray<TCopiaEn>;
  end;

  /// <summary>Lo que se puede hacer con una carpeta marcada para quitar: Motivo vacío si se puede.</summary>
  TDecisionCubierta = record
    Id: Integer;
    Ruta: string;
    Motivo: string;
  end;

  TCarpetasCubiertas = class sealed
  public const
    /// <summary>Carpetas que se listan como mucho, las más grandes primero.</summary>
    MaxListado = 200;
  public
    /// <summary>
    /// Las carpetas cubiertas más altas del trabajo: si una lo está, sus subcarpetas también, y no se repiten. No cuenta
    /// la raíz del trabajo. Según el índice de la última indexación.
    /// </summary>
    class function Listar(ATrabajoId: Integer): TArray<TCarpetaCubierta>; static;
    /// <summary>
    /// True si todos los archivos de la rama ARuta tienen otra copia fuera de ella y fuera de las ramas AExcluidas (las
    /// que ya se van a quitar). Según el índice.
    /// </summary>
    class function Cubierta(ATrabajoId: Integer; const ARuta: string; const AExcluidas: TArray<string>): Boolean; static;
    /// <summary>
    /// Para quitar: cada carpeta, en orden, tiene que seguir en el índice, ser de un trabajo de parcelas y estar dentro
    /// de su raíz, existir en el disco, estar cubierta sin contar las que ya se aprobaron antes en la lista (dos carpetas
    /// que se cubren una a la otra no se quitan las dos) y tener en el disco, con el mismo tamaño, la copia de cada uno de
    /// sus archivos.
    /// </summary>
    class function Valorar(const AIds: TArray<Integer>): TArray<TDecisionCubierta>; static;
    /// <summary>Condición SQL «el archivo f (o g) está en la rama ARuta»: dos valores, la ruta con '\' y con ']'.</summary>
    class function EnRama(const AAlias: string): string; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.IOUtils,
  System.StrUtils,
  MiGuguel.Datos.Filas;

const
  TipoParcelas = 'parcelas';

class function TCarpetasCubiertas.EnRama(const AAlias: string): string;
begin
  // ']' es el carácter siguiente a '\': [ruta\, ruta]) son justo las rutas que empiezan por «ruta\». Así se usa el índice
  // (trabajo_id, carpeta, nombre) en vez de un LIKE, y '%' o '_' en un nombre de carpeta no estorban.
  Result := '(' + AAlias + '.carpeta = ? OR (' + AAlias + '.carpeta >= ? AND ' + AAlias + '.carpeta < ?))';
end;

/// <summary>Los valores de una consulta: así [a] + b se arma como array dinámico antes de pasarlo a TFilasDeTexto.</summary>
function Parametros(const AValores: TArray<Variant>): TArray<Variant>;
begin
  Result := AValores;
end;

function ValoresDeRama(const ARuta: string): TArray<Variant>;
begin
  Result := [ARuta, ARuta + '\', ARuta + ']'];
end;

/// <summary>Condición «g no está en ninguna de estas ramas» y sus valores.</summary>
procedure FueraDe(const ARamas: TArray<string>; out ASql: string; out AValores: TArray<Variant>);
var
  LRama: string;
begin
  ASql := '';
  AValores := nil;
  for LRama in ARamas do
  begin
    ASql := ASql + ' AND NOT ' + TCarpetasCubiertas.EnRama('g');
    AValores := AValores + ValoresDeRama(LRama);
  end;
end;

class function TCarpetasCubiertas.Cubierta(ATrabajoId: Integer; const ARuta: string;
  const AExcluidas: TArray<string>): Boolean;
var
  LFuera: string;
  LValores: TArray<Variant>;
begin
  FueraDe([ARuta] + AExcluidas, LFuera, LValores);
  // Un archivo de la rama sin ninguna copia fuera: la carpeta no está cubierta.
  Result := Length(TFilasDeTexto.Leer('SELECT 1 FROM parcelas_archivos f WHERE f.trabajo_id = ? AND ' + EnRama('f') +
    ' AND NOT EXISTS (SELECT 1 FROM parcelas_archivos g WHERE g.trabajo_id = f.trabajo_id AND g.hash = f.hash' + LFuera +
    ') LIMIT 1', Parametros([ATrabajoId] + ValoresDeRama(ARuta) + LValores), 1)) = 0;
end;

/// <summary>True si ARuta es la carpeta o está dentro de alguna del conjunto (comparación sin distinguir mayúsculas).</summary>
function DentroDe(const ARuta: string; AConjunto: TDictionary<string, Boolean>): Boolean;
var
  LRuta, LPadre: string;
begin
  LRuta := LowerCase(ARuta);
  while LRuta <> '' do
  begin
    if AConjunto.ContainsKey(LRuta) then
      Exit(True);
    LPadre := ExtractFileDir(LRuta);
    if SameText(LPadre, LRuta) then
      Break;
    LRuta := LPadre;
  end;
  Result := False;
end;

class function TCarpetasCubiertas.Listar(ATrabajoId: Integer): TArray<TCarpetaCubierta>;
var
  LFilas: TArray<TArray<string>>;
  LFila, LFilaCopia: TArray<string>;
  LRaiz, LRuta, LPadre: string;
  LBloqueadas, LCubiertas: TDictionary<string, Boolean>;
  LCandidatas: TList<TArray<string>>;
  LLista: TList<TCarpetaCubierta>;
  LCarpeta: TCarpetaCubierta;
  LCopia: TCopiaEn;
  LFuera: string;
  LValores: TArray<Variant>;
begin
  LFilas := TFilasDeTexto.Leer('SELECT ruta_raiz FROM trabajos WHERE id = ?', [ATrabajoId], 1);
  if Length(LFilas) = 0 then
    Exit(nil);
  LRaiz := LowerCase(ExcludeTrailingPathDelimiter(LFilas[0][0]));
  LBloqueadas := TDictionary<string, Boolean>.Create;
  LCubiertas := TDictionary<string, Boolean>.Create;
  LCandidatas := TList<TArray<string>>.Create;
  LLista := TList<TCarpetaCubierta>.Create;
  try
    // 1. Una carpeta con un archivo que no tiene otra copia en ningún sitio no está cubierta, ni las de encima.
    for LFila in TFilasDeTexto.Leer('SELECT DISTINCT f.carpeta FROM parcelas_archivos f JOIN (SELECT hash FROM ' +
      'parcelas_archivos WHERE trabajo_id = ? GROUP BY hash HAVING COUNT(*) = 1) u ON u.hash = f.hash ' +
      'WHERE f.trabajo_id = ?', [ATrabajoId, ATrabajoId], 1) do
    begin
      LRuta := LowerCase(LFila[0]);
      while (LRuta <> '') and not LBloqueadas.ContainsKey(LRuta) do
      begin
        LBloqueadas.Add(LRuta, True);
        LPadre := ExtractFileDir(LRuta);
        if SameText(LPadre, LRuta) then
          Break;
        LRuta := LPadre;
      end;
    end;

    // 2. Las demás carpetas con archivos, de arriba abajo: la primera cubierta de cada rama tapa a sus subcarpetas.
    for LFila in TFilasDeTexto.Leer('SELECT id, ruta FROM parcelas_carpetas WHERE trabajo_id = ? AND archivos > 0',
      [ATrabajoId], 2) do
      if not LBloqueadas.ContainsKey(LowerCase(LFila[1])) and not SameText(ExcludeTrailingPathDelimiter(LFila[1]), LRaiz) then
        LCandidatas.Add(LFila);
    LCandidatas.Sort(TComparer<TArray<string>>.Construct(
      function(const A, B: TArray<string>): Integer
      begin
        Result := CompareText(A[1], B[1]);
      end));
    for LFila in LCandidatas do
    begin
      if DentroDe(ExtractFileDir(LFila[1]), LCubiertas) or not Cubierta(ATrabajoId, LFila[1], nil) then
        Continue;
      LCubiertas.Add(LowerCase(LFila[1]), True);
      LCarpeta.Id := StrToIntDef(LFila[0], 0);
      LCarpeta.Ruta := LFila[1];
      LFilas := TFilasDeTexto.Leer('SELECT COUNT(*), CAST(COALESCE(SUM(f.tamano), 0) AS TEXT) FROM parcelas_archivos f ' +
        'WHERE f.trabajo_id = ? AND ' + EnRama('f'), Parametros([ATrabajoId] + ValoresDeRama(LFila[1])), 2);
      LCarpeta.Archivos := StrToIntDef(LFilas[0][0], 0);
      LCarpeta.Tamano := StrToInt64Def(LFilas[0][1], 0);
      // Dónde están las copias: las carpetas con más archivos de esta (cada archivo cuenta una vez por carpeta).
      FueraDe([LFila[1]], LFuera, LValores);
      LCarpeta.CopiasEn := nil;
      for LFilaCopia in TFilasDeTexto.Leer('SELECT g.carpeta, COUNT(DISTINCT f.id) FROM parcelas_archivos f JOIN ' +
        'parcelas_archivos g ON g.trabajo_id = f.trabajo_id AND g.hash = f.hash WHERE f.trabajo_id = ? AND ' + EnRama('f') +
        LFuera + ' GROUP BY g.carpeta ORDER BY 2 DESC, 1 LIMIT 3', Parametros([ATrabajoId] + ValoresDeRama(LCarpeta.Ruta) + LValores), 2) do
      begin
        LCopia.Carpeta := LFilaCopia[0];
        LCopia.Archivos := StrToIntDef(LFilaCopia[1], 0);
        LCarpeta.CopiasEn := LCarpeta.CopiasEn + [LCopia];
      end;
      LLista.Add(LCarpeta);
    end;

    LLista.Sort(TComparer<TCarpetaCubierta>.Construct(
      function(const A, B: TCarpetaCubierta): Integer
      begin
        if A.Tamano > B.Tamano then
          Result := -1
        else if A.Tamano < B.Tamano then
          Result := 1
        else
          Result := CompareText(A.Ruta, B.Ruta);
      end));
    while LLista.Count > MaxListado do
      LLista.Delete(LLista.Count - 1);
    Result := LLista.ToArray;
  finally
    LLista.Free;
    LCandidatas.Free;
    LCubiertas.Free;
    LBloqueadas.Free;
  end;
end;

/// <summary>True si ARuta está dentro de alguna de las ramas (o es una de ellas).</summary>
function DentroDeAlguna(const ARuta: string; const ARamas: TArray<string>): Boolean;
var
  LRama: string;
begin
  for LRama in ARamas do
    if SameText(ARuta, LRama) or StartsText(IncludeTrailingPathDelimiter(LRama), ARuta) then
      Exit(True);
  Result := False;
end;

class function TCarpetasCubiertas.Valorar(const AIds: TArray<Integer>): TArray<TDecisionCubierta>;
var
  LId, LTrabajo: Integer;
  LFilas: TArray<TArray<string>>;
  LFila: TArray<string>;
  LDecision: TDecisionCubierta;
  LRaiz, LFuera, LCopia: string;
  LValores: TArray<Variant>;
  LAprobadas: TArray<string>;
  LLista: TList<TDecisionCubierta>;
begin
  LLista := TList<TDecisionCubierta>.Create;
  try
    LAprobadas := nil;
    for LId in AIds do
    begin
      LDecision := Default(TDecisionCubierta);
      LDecision.Id := LId;
      LFilas := TFilasDeTexto.Leer('SELECT c.ruta, t.ruta_raiz, t.tipo, c.trabajo_id FROM parcelas_carpetas c ' +
        'JOIN trabajos t ON t.id = c.trabajo_id WHERE c.id = ?', [LId], 4);
      if Length(LFilas) = 0 then
        LDecision.Motivo := Tr('ya no está en el índice')
      else
      begin
        LDecision.Ruta := LFilas[0][0];
        LRaiz := IncludeTrailingPathDelimiter(LFilas[0][1]);
        LTrabajo := StrToIntDef(LFilas[0][3], 0);
        if LFilas[0][2] <> TipoParcelas then
          LDecision.Motivo := Tr('no es un trabajo de parcelas')
        else if SameText(IncludeTrailingPathDelimiter(LDecision.Ruta), LRaiz) or
          not StartsText(LRaiz, LDecision.Ruta) then
          LDecision.Motivo := Tr('no es una carpeta dentro de la raíz del trabajo')
        else if not TDirectory.Exists(LDecision.Ruta) then
          LDecision.Motivo := Tr('no existe en el disco')
        else if DentroDeAlguna(LDecision.Ruta, LAprobadas) then
          LDecision.Motivo := Tr('está dentro de otra carpeta marcada, que ya se quita entera')
        // Un archivo en el disco que el índice no tiene (nuevo, o excluido del trabajo) se perdería: se rechaza.
        else if Length(TDirectory.GetFiles(LDecision.Ruta, '*', TSearchOption.soAllDirectories)) <>
          StrToIntDef(TFilasDeTexto.Leer('SELECT COUNT(*) FROM parcelas_archivos f WHERE f.trabajo_id = ? AND ' + EnRama('f'),
          Parametros([LTrabajo] + ValoresDeRama(LDecision.Ruta)), 1)[0][0], -1) then
          LDecision.Motivo := Tr('tiene archivos que no están en el índice: vuelve a indexar el trabajo')
        else if not Cubierta(LTrabajo, LDecision.Ruta, LAprobadas) then
          LDecision.Motivo := Tr('algún archivo no tiene copia fuera de ella (o la única está en otra de las marcadas)')
        else
        begin
          // La copia de cada archivo, en el disco y con el mismo tamaño: el índice puede ser de antes de un borrado.
          FueraDe([LDecision.Ruta] + LAprobadas, LFuera, LValores);
          for LFila in TFilasDeTexto.Leer('SELECT f.carpeta, f.nombre, CAST(f.tamano AS TEXT), (SELECT g.carpeta || ''\'' || ' +
            'g.nombre FROM parcelas_archivos g WHERE g.trabajo_id = f.trabajo_id AND g.hash = f.hash' + LFuera +
            ' AND g.tamano = f.tamano LIMIT 1) FROM parcelas_archivos f WHERE f.trabajo_id = ? AND ' + EnRama('f'),
            Parametros(LValores + [LTrabajo] + ValoresDeRama(LDecision.Ruta)), 4) do
          begin
            LCopia := LFila[3];
            if (LCopia = '') or not TFile.Exists(LCopia) or (TFile.GetSize(LCopia) <> StrToInt64Def(LFila[2], -1)) then
            begin
              LDecision.Motivo := TrF('la copia de %s ya no está en el disco (reindexa)', [TPath.Combine(LFila[0], LFila[1])]);
              Break;
            end;
          end;
        end;
        if LDecision.Motivo = '' then
          LAprobadas := LAprobadas + [LDecision.Ruta];
      end;
      LLista.Add(LDecision);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

end.
