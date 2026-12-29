// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Estructuras.Cabeceras;

// Cabecera (nombres de columna) de los CSV, TSV y XLSX, y agrupación de los archivos con la misma estructura.
// Solo lee: no cambia ningún archivo.

interface

uses
  System.SysUtils;

type
  /// <summary>Un grupo de archivos con la misma estructura. Columnas: las del primer archivo, con sus nombres originales.</summary>
  TGrupoEstructura = record
    Columnas: TArray<string>;
    Archivos: TArray<string>;
  end;

  TCabeceras = class sealed
  public
    /// <summary>Minúsculas, sin tildes ni espacios sobrantes: así «Fecha Alta» y «fecha alta » cuentan igual.</summary>
    class function Normalizar(const ANombre: string): string; static;
    /// <summary>Nombres normalizados, sin repetir, sin vacíos y ordenados.</summary>
    class function Conjunto(const AColumnas: TArray<string>): TArray<string>; static;
    /// <summary>Parecido de dos estructuras: columnas en común entre las columnas de las dos (de 0 a 1).</summary>
    class function Similitud(const A, B: TArray<string>): Double; static;
    /// <summary>
    /// Agrupa los archivos (ARutas[i] tiene las columnas AColumnas[i]). Un archivo entra en el primer grupo cuya
    /// estructura se parece al menos AUmbral; si no, abre un grupo nuevo. Los archivos sin cabecera se dejan fuera.
    /// Los grupos salen del más grande al más pequeño.
    /// </summary>
    class function AgruparPorEstructura(const ARutas: TArray<string>; const AColumnas: TArray<TArray<string>>;
      AUmbral: Double): TArray<TGrupoEstructura>; static;
    /// <summary>Cabecera de un CSV o TSV: su primera línea no vacía, separada por el delimitador más frecuente.</summary>
    class function CabeceraTexto(const ATexto: string; const ATabulador: Boolean): TArray<string>; static;
    /// <summary>
    /// Columnas de un archivo .csv, .tsv o .xlsx (la primera fila de la primera hoja). Si no se puede leer, lanza
    /// EAdaptadorError con el motivo.
    /// </summary>
    class function ColumnasDeArchivo(const ARuta: string): TArray<string>; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Math,
  MiGuguel.Adaptadores.Formatos,
  MiGuguel.Adaptadores.Interfaz,
  MiGuguel.Adaptadores.Xml,
  MiGuguel.Indexador.Codificacion;

const
  // Tamaño máximo que se lee de un CSV para sacar su cabecera: la cabecera está al principio.
  BytesCabecera = 65536;

function QuitarTildes(const ATexto: string): string;
const
  Con = 'áéíóúüñàèìòùâêîôûäëïöü';
  Sin = 'aeiouunaeiouaeiouaeiou';
var
  I, P: Integer;
begin
  Result := ATexto;
  for I := 1 to Length(Result) do
  begin
    P := Pos(Result[I], Con);
    if P > 0 then
      Result[I] := Sin[P];
  end;
end;

class function TCabeceras.Normalizar(const ANombre: string): string;
var
  LTexto: string;
begin
  LTexto := QuitarTildes(LowerCase(Trim(ANombre)));
  // Espacios repetidos o tabuladores dentro del nombre cuentan como uno.
  while Pos('  ', LTexto) > 0 do
    LTexto := LTexto.Replace('  ', ' ');
  Result := LTexto;
end;

class function TCabeceras.Conjunto(const AColumnas: TArray<string>): TArray<string>;
var
  LVistos: TDictionary<string, Boolean>;
  LLista: TList<string>;
  LColumna, LNormal: string;
begin
  LVistos := TDictionary<string, Boolean>.Create;
  LLista := TList<string>.Create;
  try
    for LColumna in AColumnas do
    begin
      LNormal := Normalizar(LColumna);
      if (LNormal <> '') and not LVistos.ContainsKey(LNormal) then
      begin
        LVistos.Add(LNormal, True);
        LLista.Add(LNormal);
      end;
    end;
    LLista.Sort;
    Result := LLista.ToArray;
  finally
    LLista.Free;
    LVistos.Free;
  end;
end;

class function TCabeceras.Similitud(const A, B: TArray<string>): Double;
var
  LEnComun, I, J, LUnion: Integer;
begin
  // A y B son conjuntos ordenados y sin repetir (salen de Conjunto).
  LEnComun := 0;
  I := 0;
  J := 0;
  while (I < Length(A)) and (J < Length(B)) do
  begin
    if A[I] = B[J] then
    begin
      Inc(LEnComun);
      Inc(I);
      Inc(J);
    end
    else if A[I] < B[J] then
      Inc(I)
    else
      Inc(J);
  end;
  LUnion := Integer(Length(A)) + Integer(Length(B)) - LEnComun;
  if LUnion = 0 then
    Result := 0
  else
    Result := LEnComun / LUnion;
end;

class function TCabeceras.AgruparPorEstructura(const ARutas: TArray<string>; const AColumnas: TArray<TArray<string>>;
  AUmbral: Double): TArray<TGrupoEstructura>;
var
  LConjuntos: TArray<TArray<string>>;
  LGrupos: TList<TGrupoEstructura>;
  LGrupo: TGrupoEstructura;
  LConjunto, LRepresentante: TArray<string>;
  I, G, LMejor: Integer;
  LEncontrado: Boolean;
begin
  if Length(ARutas) <> Length(AColumnas) then
    raise EArgumentException.Create(TrF('Hay %d archivos y %d cabeceras: tiene que haber una cabecera por archivo.',
      [Length(ARutas), Length(AColumnas)]));
  SetLength(LConjuntos, Length(AColumnas));
  for I := 0 to Integer(High(AColumnas)) do
    LConjuntos[I] := Conjunto(AColumnas[I]);

  LGrupos := TList<TGrupoEstructura>.Create;
  try
    // Cada grupo guarda su estructura representativa y sus archivos; los archivos se reparten en orden.
    for I := 0 to Integer(High(ARutas)) do
    begin
      LConjunto := LConjuntos[I];
      if Length(LConjunto) = 0 then
        Continue;
      LEncontrado := False;
      LMejor := -1;
      for G := 0 to Integer(LGrupos.Count) - 1 do
      begin
        LRepresentante := Conjunto(LGrupos[G].Columnas);
        if Similitud(LConjunto, LRepresentante) >= AUmbral then
        begin
          LMejor := G;
          LEncontrado := True;
          Break;
        end;
      end;
      if not LEncontrado then
      begin
        LGrupo.Columnas := AColumnas[I];
        LGrupo.Archivos := nil;
        LGrupos.Add(LGrupo);
        LMejor := Integer(LGrupos.Count) - 1;
      end;
      LGrupo := LGrupos[LMejor];
      SetLength(LGrupo.Archivos, Length(LGrupo.Archivos) + 1);
      LGrupo.Archivos[High(LGrupo.Archivos)] := ARutas[I];
      LGrupos[LMejor] := LGrupo;
    end;

    // El más grande primero; a igualdad de tamaño, el de más columnas.
    LGrupos.Sort(TComparer<TGrupoEstructura>.Construct(
      function(const A, B: TGrupoEstructura): Integer
      begin
        Result := CompareValue(Length(B.Archivos), Length(A.Archivos));
        if Result = 0 then
          Result := CompareValue(Length(B.Columnas), Length(A.Columnas));
      end));
    Result := LGrupos.ToArray;
  finally
    LGrupos.Free;
  end;
end;

class function TCabeceras.CabeceraTexto(const ATexto: string; const ATabulador: Boolean): TArray<string>;
var
  LLinea: string;
  LLineas: TArray<string>;
  LDelimitador: Char;
  LCampos: TList<string>;
  LCampo: string;
  I, N: Integer;
  LEnComillas: Boolean;
  LPuntoComa, LComa, LTab: Integer;
begin
  Result := nil;
  LLineas := ATexto.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
  LLinea := '';
  for I := 0 to Integer(High(LLineas)) do
    if Trim(LLineas[I]) <> '' then
    begin
      LLinea := LLineas[I];
      Break;
    end;
  if LLinea = '' then
    Exit;

  // Delimitador: el que más aparece fuera de comillas; si es un TSV, el tabulador.
  LPuntoComa := 0;
  LComa := 0;
  LTab := 0;
  LEnComillas := False;
  for I := 1 to Length(LLinea) do
  begin
    if LLinea[I] = '"' then
      LEnComillas := not LEnComillas
    else if not LEnComillas then
      case LLinea[I] of
        ';': Inc(LPuntoComa);
        ',': Inc(LComa);
        #9: Inc(LTab);
      end;
  end;
  if ATabulador then
    LDelimitador := #9
  else if (LPuntoComa >= LComa) and (LPuntoComa >= LTab) then
    LDelimitador := ';'
  else if LComa >= LTab then
    LDelimitador := ','
  else
    LDelimitador := #9;

  LCampos := TList<string>.Create;
  try
    LCampo := '';
    LEnComillas := False;
    N := Length(LLinea);
    I := 1;
    while I <= N do
    begin
      if LLinea[I] = '"' then
      begin
        // Dos comillas seguidas dentro de un campo entrecomillado son una comilla literal.
        if LEnComillas and (I < N) and (LLinea[I + 1] = '"') then
        begin
          LCampo := LCampo + '"';
          Inc(I);
        end
        else
          LEnComillas := not LEnComillas;
      end
      else if (LLinea[I] = LDelimitador) and not LEnComillas then
      begin
        LCampos.Add(Trim(LCampo));
        LCampo := '';
      end
      else
        LCampo := LCampo + LLinea[I];
      Inc(I);
    end;
    LCampos.Add(Trim(LCampo));
    Result := LCampos.ToArray;
  finally
    LCampos.Free;
  end;
end;

/// <summary>Número de fila de una referencia de celda: «AB12» da «12».</summary>
function FilaDeReferencia(const AReferencia: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(AReferencia) do
    if CharInSet(AReferencia[I], ['0'..'9']) then
      Result := Result + AReferencia[I];
end;

/// <summary>Valor de una celda de XLSX: texto compartido, texto en línea o valor directo.</summary>
function ValorCelda(const ACelda: TElementoXml; const ACadenas: TArray<string>): string;
var
  LTipo: string;
  LValores, LTextos: TArray<TElementoXml>;
  LIndice: Integer;
begin
  Result := '';
  LTipo := TXmlMinimo.Atributo(ACelda.Etiqueta, 't');
  if LTipo = 'inlineStr' then
  begin
    LTextos := TXmlMinimo.Elementos(ACelda.Interior, 't');
    if Length(LTextos) > 0 then
      Result := TXmlMinimo.Decodificar(LTextos[0].Interior);
    Exit;
  end;
  LValores := TXmlMinimo.Elementos(ACelda.Interior, 'v');
  if Length(LValores) = 0 then
    Exit;
  if LTipo = 's' then
  begin
    LIndice := StrToIntDef(LValores[0].Interior, -1);
    if (LIndice >= 0) and (LIndice < Length(ACadenas)) then
      Result := ACadenas[LIndice];
  end
  else
    Result := TXmlMinimo.Decodificar(LValores[0].Interior);
end;

class function TCabeceras.ColumnasDeArchivo(const ARuta: string): TArray<string>;
var
  LExtension, LTexto, LLibro, LRelaciones, LRuta, LRid, LSstTexto: string;
  LBytes: TBytes;
  LFlujo: TFileStream;
  LHojas, LRels, LSi, LTs, LCeldas: TArray<TElementoXml>;
  LCadenas: TArray<string>;
  LMapa: TDictionary<string, string>;
  LCelda: TElementoXml;
  LRef: string;
  I, J, LLongitud: Integer;
  LLista: TList<string>;
begin
  Result := nil;
  LExtension := LowerCase(ExtractFileExt(ARuta));
  if (LExtension = '.csv') or (LExtension = '.tsv') then
  begin
    // Solo los primeros bytes: la cabecera está al principio del archivo.
    LFlujo := TFileStream.Create(ARuta, fmOpenRead or fmShareDenyNone);
    try
      LLongitud := Integer(Min(LFlujo.Size, BytesCabecera));
      SetLength(LBytes, LLongitud);
      if LLongitud > 0 then
        LFlujo.ReadBuffer(LBytes[0], LLongitud);
    finally
      LFlujo.Free;
    end;
    TDetectorCodificacion.Detectar(LBytes, LTexto);
    Result := CabeceraTexto(LTexto, LExtension = '.tsv');
    Exit;
  end;

  if LExtension <> '.xlsx' then
    raise EAdaptadorError.Create(TrF('Formato sin lector de cabecera: %s', [LExtension]));
  if not EntradaExiste(ARuta, 'xl/workbook.xml') then
    raise EAdaptadorError.Create(Tr('No es un XLSX: falta xl/workbook.xml.'));

  LLibro := TextoEntrada(ARuta, 'xl/workbook.xml');
  LRelaciones := TextoEntrada(ARuta, 'xl/_rels/workbook.xml.rels');
  LMapa := TDictionary<string, string>.Create;
  try
    LRels := TXmlMinimo.Elementos(LRelaciones, 'Relationship');
    for I := 0 to Integer(High(LRels)) do
      LMapa.AddOrSetValue(TXmlMinimo.Atributo(LRels[I].Etiqueta, 'Id'), TXmlMinimo.Atributo(LRels[I].Etiqueta, 'Target'));

    LCadenas := nil;
    if EntradaExiste(ARuta, 'xl/sharedStrings.xml') then
    begin
      LSstTexto := TextoEntrada(ARuta, 'xl/sharedStrings.xml');
      LSi := TXmlMinimo.Elementos(LSstTexto, 'si');
      SetLength(LCadenas, Length(LSi));
      for I := 0 to Integer(High(LSi)) do
      begin
        LTs := TXmlMinimo.Elementos(LSi[I].Interior, 't');
        LCadenas[I] := '';
        for J := 0 to Integer(High(LTs)) do
          LCadenas[I] := LCadenas[I] + TXmlMinimo.Decodificar(LTs[J].Interior);
      end;
    end;

    // La primera hoja del libro.
    LHojas := TXmlMinimo.Elementos(LLibro, 'sheet');
    if Length(LHojas) = 0 then
      raise EAdaptadorError.Create(Tr('El libro no tiene hojas.'));
    LRid := TXmlMinimo.Atributo(LHojas[0].Etiqueta, 'r:id');
    if not LMapa.ContainsKey(LRid) then
      raise EAdaptadorError.Create(Tr('La primera hoja no tiene su archivo en el libro.'));
    LRuta := LMapa[LRid];
    if LRuta.StartsWith('/') then
      LRuta := Copy(LRuta, 2, MaxInt)
    else
      LRuta := 'xl/' + LRuta;
    if not EntradaExiste(ARuta, LRuta) then
      raise EAdaptadorError.Create(TrF('Falta la hoja %s dentro del XLSX.', [LRuta]));

    // Las celdas de la fila 1, en el orden en que aparecen (de izquierda a derecha).
    LCeldas := TXmlMinimo.Elementos(TextoEntrada(ARuta, LRuta), 'c');
    LLista := TList<string>.Create;
    try
      for LCelda in LCeldas do
      begin
        LRef := TXmlMinimo.Atributo(LCelda.Etiqueta, 'r');
        // «A1», «B1»...: la fila es lo que sigue a las letras.
        if FilaDeReferencia(LRef) = '1' then
          LLista.Add(ValorCelda(LCelda, LCadenas));
      end;
      Result := LLista.ToArray;
    finally
      LLista.Free;
    end;
  finally
    LMapa.Free;
  end;
end;

end.
