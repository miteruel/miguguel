// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Adaptadores.Formatos;

interface

uses
  MiGuguel.Adaptadores.Interfaz;

type
  /// <summary>CSV y TSV: una fila por fragmento, con su número de fila.</summary>
  TAdaptadorCsv = class(TInterfacedObject, IAdaptadorFormato)
  public
    function Extensiones: TArray<string>;
    function Extraer(const ARuta: string): TArray<TFragmentoExtraido>;
  end;

  /// <summary>DOCX: el texto de cada párrafo de word/document.xml.</summary>
  TAdaptadorDocx = class(TInterfacedObject, IAdaptadorFormato)
  public
    function Extensiones: TArray<string>;
    function Extraer(const ARuta: string): TArray<TFragmentoExtraido>;
  end;

  /// <summary>XLSX: el valor de cada celda con texto o número, como «Hoja!A1».</summary>
  TAdaptadorXlsx = class(TInterfacedObject, IAdaptadorFormato)
  public
    function Extensiones: TArray<string>;
    function Extraer(const ARuta: string): TArray<TFragmentoExtraido>;
  end;

  /// <summary>ZIP: lista las entradas y extrae el texto de las que son de texto, dentro de los límites.</summary>
  TAdaptadorZip = class(TInterfacedObject, IAdaptadorFormato)
  public
    function Extensiones: TArray<string>;
    function Extraer(const ARuta: string): TArray<TFragmentoExtraido>;
  end;

const
  MaximoFragmentos = 50000;
  MaximoEntradasTexto = 300;
  ExtensionesTextoZip: array[0..13] of string = ('txt', 'md', 'csv', 'tsv', 'pas', 'dfm', 'dpr', 'dproj', 'ini', 'json',
    'xml', 'sql', 'log', 'html');

function EntradaExiste(const ARuta, ANombre: string): Boolean;
function TextoEntrada(const ARuta, ANombre: string): string;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Adaptadores.Xml,
  MiGuguel.Adaptadores.Zip,
  MiGuguel.Indexador.Codificacion;

function EntradaExiste(const ARuta, ANombre: string): Boolean;
var
  LEntrada: TEntradaZip;
begin
  Result := False;
  for LEntrada in TZipSeguro.Entradas(ARuta) do
    if SameText(LEntrada.Nombre, ANombre) then
      Exit(True);
end;

function TextoEntrada(const ARuta, ANombre: string): string;
begin
  Result := TEncoding.UTF8.GetString(TZipSeguro.Leer(ARuta, ANombre));
end;

function TextoDeElemento(const AXml, ANombre: string): string;
var
  LElemento: TElementoXml;
begin
  Result := '';
  for LElemento in TXmlMinimo.Elementos(AXml, ANombre) do
    Result := Result + TXmlMinimo.Decodificar(LElemento.Interior);
end;

procedure Agregar(var ALista: TArray<TFragmentoExtraido>; var ANumero: Integer; const AUbicacion, ATexto: string);
begin
  if (ANumero >= MaximoFragmentos) or (Trim(ATexto) = '') then
    Exit;
  SetLength(ALista, ANumero + 1);
  ALista[ANumero].Ubicacion := AUbicacion;
  ALista[ANumero].Texto := ATexto;
  Inc(ANumero);
end;

{ TAdaptadorCsv }

function TAdaptadorCsv.Extensiones: TArray<string>;
begin
  Result := ['csv', 'tsv'];
end;

function TAdaptadorCsv.Extraer(const ARuta: string): TArray<TFragmentoExtraido>;
var
  LBytes: TBytes;
  LTexto: string;
  LLineas: TArray<string>;
  LNumero, I: Integer;
begin
  LBytes := TFile.ReadAllBytes(ARuta);
  TDetectorCodificacion.Detectar(LBytes, LTexto);
  LLineas := LTexto.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
  Result := nil;
  LNumero := 0;
  for I := 0 to Integer(High(LLineas)) do
    Agregar(Result, LNumero, 'fila ' + IntToStr(I + 1), LLineas[I]);
  SetLength(Result, LNumero);
end;

{ TAdaptadorDocx }

function TAdaptadorDocx.Extensiones: TArray<string>;
begin
  Result := ['docx'];
end;

function TAdaptadorDocx.Extraer(const ARuta: string): TArray<TFragmentoExtraido>;
var
  LXml: string;
  LParrafos: TArray<TElementoXml>;
  LNumero, I: Integer;
begin
  if not EntradaExiste(ARuta, 'word/document.xml') then
    raise EAdaptadorError.Create(Tr('No es un DOCX: falta word/document.xml.'));
  LXml := TextoEntrada(ARuta, 'word/document.xml');
  LParrafos := TXmlMinimo.Elementos(LXml, 'w:p');
  Result := nil;
  LNumero := 0;
  for I := 0 to Integer(High(LParrafos)) do
    Agregar(Result, LNumero, 'párrafo ' + IntToStr(I + 1), TextoDeElemento(LParrafos[I].Interior, 'w:t'));
  SetLength(Result, LNumero);
end;

{ TAdaptadorXlsx }

function TAdaptadorXlsx.Extensiones: TArray<string>;
begin
  Result := ['xlsx'];
end;

function TAdaptadorXlsx.Extraer(const ARuta: string): TArray<TFragmentoExtraido>;
var
  LLibro, LRelaciones, LSharedStrings, LHoja, LRuta, LValor, LTipo, LRef, LRid: string;
  LMapa: TDictionary<string, string>;
  LCadenas: TArray<string>;
  LSheets, LRels, LSi, LCeldas, LValores: TArray<TElementoXml>;
  LSheet, LRel, LCelda: TElementoXml;
  LNumero, I, LIndice: Integer;
begin
  if not EntradaExiste(ARuta, 'xl/workbook.xml') then
    raise EAdaptadorError.Create(Tr('No es un XLSX: falta xl/workbook.xml.'));
  LLibro := TextoEntrada(ARuta, 'xl/workbook.xml');
  LRelaciones := TextoEntrada(ARuta, 'xl/_rels/workbook.xml.rels');

  LMapa := TDictionary<string, string>.Create;
  try
    LRels := TXmlMinimo.Elementos(LRelaciones, 'Relationship');
    for LRel in LRels do
      LMapa.AddOrSetValue(TXmlMinimo.Atributo(LRel.Etiqueta, 'Id'), TXmlMinimo.Atributo(LRel.Etiqueta, 'Target'));

    // Cadenas compartidas: las celdas de texto las referencian por posición.
    LCadenas := nil;
    if EntradaExiste(ARuta, 'xl/sharedStrings.xml') then
    begin
      LSharedStrings := TextoEntrada(ARuta, 'xl/sharedStrings.xml');
      LSi := TXmlMinimo.Elementos(LSharedStrings, 'si');
      SetLength(LCadenas, Length(LSi));
      for I := 0 to Integer(High(LSi)) do
        LCadenas[I] := TextoDeElemento(LSi[I].Interior, 't');
    end;

    LSheets := TXmlMinimo.Elementos(LLibro, 'sheet');
    Result := nil;
    LNumero := 0;
    for LSheet in LSheets do
    begin
      LHoja := TXmlMinimo.Atributo(LSheet.Etiqueta, 'name');
      LRid := TXmlMinimo.Atributo(LSheet.Etiqueta, 'r:id');
      if not LMapa.ContainsKey(LRid) then
        Continue;
      LRuta := LMapa[LRid];
      if LRuta.StartsWith('/') then
        LRuta := Copy(LRuta, 2, MaxInt)
      else
        LRuta := 'xl/' + LRuta;
      if not EntradaExiste(ARuta, LRuta) then
        Continue;
      LCeldas := TXmlMinimo.Elementos(TextoEntrada(ARuta, LRuta), 'c');
      for LCelda in LCeldas do
      begin
        LRef := TXmlMinimo.Atributo(LCelda.Etiqueta, 'r');
        LTipo := TXmlMinimo.Atributo(LCelda.Etiqueta, 't');
        LValor := '';
        if LTipo = 's' then
        begin
          LValores := TXmlMinimo.Elementos(LCelda.Interior, 'v');
          if Length(LValores) > 0 then
          begin
            LIndice := StrToIntDef(LValores[0].Interior, -1);
            if (LIndice >= 0) and (LIndice < Length(LCadenas)) then
              LValor := LCadenas[LIndice];
          end;
        end
        else if LTipo = 'inlineStr' then
          LValor := TextoDeElemento(LCelda.Interior, 't')
        else
        begin
          LValores := TXmlMinimo.Elementos(LCelda.Interior, 'v');
          if Length(LValores) > 0 then
            LValor := TXmlMinimo.Decodificar(LValores[0].Interior);
        end;
        Agregar(Result, LNumero, LHoja + '!' + LRef, LValor);
      end;
    end;
    SetLength(Result, LNumero);
  finally
    LMapa.Free;
  end;
end;

{ TAdaptadorZip }

function TAdaptadorZip.Extensiones: TArray<string>;
begin
  Result := ['zip'];
end;

function TAdaptadorZip.Extraer(const ARuta: string): TArray<TFragmentoExtraido>;
var
  LEntradas: TArray<TEntradaZip>;
  LEntrada: TEntradaZip;
  LExtension, LTexto, LListado: string;
  LBytes: TBytes;
  LLineas: TArray<string>;
  LNumero, I, LTextos: Integer;
begin
  LEntradas := TZipSeguro.Entradas(ARuta);
  Result := nil;
  LNumero := 0;
  LListado := '';
  for LEntrada in LEntradas do
    LListado := LListado + LEntrada.Nombre + sLineBreak;
  Agregar(Result, LNumero, 'contenido', LListado);

  LTextos := 0;
  for LEntrada in LEntradas do
  begin
    LExtension := LowerCase(ExtractFileExt(LEntrada.Nombre));
    Delete(LExtension, 1, 1);
    if (LTextos >= MaximoEntradasTexto) or (LEntrada.Descomprimido = 0) or
      not MatchText(LExtension, ExtensionesTextoZip) then
      Continue;
    Inc(LTextos);
    LBytes := TZipSeguro.Leer(ARuta, LEntrada.Nombre);
    TDetectorCodificacion.Detectar(LBytes, LTexto);
    LLineas := LTexto.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
    for I := 0 to Integer(High(LLineas)) do
      Agregar(Result, LNumero, LEntrada.Nombre + ':' + IntToStr(I + 1), LLineas[I]);
  end;
  SetLength(Result, LNumero);
end;

end.
