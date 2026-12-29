// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.TrabajosJson;

interface

uses
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Trabajos;

const
  /// <summary>Valor del campo «formato» de un archivo de trabajos exportado.</summary>
  FormatoTrabajosJson = 'miguguel-trabajos';
  /// <summary>Versión del formato. Un archivo de otra versión se rechaza.</summary>
  VersionTrabajosJson = 1;
  BytesPorMegabyte = 1024 * 1024;
  MinimoTamanoMB = 1;
  MaximoTamanoMB = 1024;

type
  /// <summary>Un trabajo leído de un JSON. Error vacío = válido; si no, el motivo por el que se omite.</summary>
  TTrabajoImportado = record
    Nombre: string;
    RutaRaiz: string;
    Extensiones: TArray<string>;
    Exclusiones: TArray<string>;
    TamanoMB: Integer;
    GenerarEmbeddings: Boolean;
    Vigilar: Boolean;
    Visible: Boolean;
    Error: string;
  end;

  /// <summary>Resultado de un trabajo tras intentar importarlo. Motivo vacío = importado.</summary>
  TResultadoImportacion = record
    Nombre: string;
    Motivo: string;
  end;

  /// <summary>Informe de una importación. Si ErrorGeneral no está vacío, el JSON no se pudo leer y no se importó nada.</summary>
  TInformeImportacion = record
    ErrorGeneral: string;
    Importados: TArray<TResultadoImportacion>;
    Omitidos: TArray<TResultadoImportacion>;
  end;

/// <summary>Configuración de los trabajos como JSON (solo configuración: sin estado, progreso ni ids).</summary>
function TrabajosAJson(const ATrabajos: TArray<TTrabajo>): string;

/// <summary>
/// Lee un JSON de trabajos. Un error del documento entero (JSON roto, formato o versión distintos) va en AErrores
/// y el resultado queda vacío. Un error de un elemento va en su campo Error; los demás se devuelven igualmente.
/// </summary>
function JsonATrabajos(const AJson: string; out AErrores: TArray<string>): TArray<TTrabajoImportado>;

/// <summary>
/// Importa los trabajos de un JSON creando cada uno con TRepositorioTrabajos.Crear. Omite con motivo los que
/// tienen un nombre repetido, una carpeta inexistente o solapada, o datos no válidos. No indexa nada.
/// </summary>
function ImportarTrabajosJson(AConexion: TFDConnection; const AJson: string): TInformeImportacion;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.JSON;

function TextoJson(const ATexto: string): TJSONString;
begin
  Result := TJSONString.Create(ATexto);
end;

function ListaTextosJson(const AElementos: TArray<string>): TJSONArray;
var
  LTexto: string;
begin
  Result := TJSONArray.Create;
  for LTexto in AElementos do
    Result.AddElement(TextoJson(LTexto));
end;

function TrabajosAJson(const ATrabajos: TArray<TTrabajo>): string;
var
  LRaiz: TJSONObject;
  LLista: TJSONArray;
  LObjeto: TJSONObject;
  LTrabajo: TTrabajo;
begin
  LRaiz := TJSONObject.Create;
  try
    LRaiz.AddPair('formato', TextoJson(FormatoTrabajosJson));
    LRaiz.AddPair('version', TJSONNumber.Create(IntToStr(VersionTrabajosJson)));
    LLista := TJSONArray.Create;
    LRaiz.AddPair('trabajos', LLista);
    for LTrabajo in ATrabajos do
    begin
      LObjeto := TJSONObject.Create;
      LObjeto.AddPair('nombre', TextoJson(LTrabajo.Nombre));
      LObjeto.AddPair('ruta_raiz', TextoJson(LTrabajo.RutaRaiz));
      LObjeto.AddPair('extensiones', ListaTextosJson(LTrabajo.Extensiones));
      LObjeto.AddPair('exclusiones', ListaTextosJson(LTrabajo.Exclusiones));
      LObjeto.AddPair('tamano_max_mb', TJSONNumber.Create(IntToStr(LTrabajo.TamanoMax div BytesPorMegabyte)));
      LObjeto.AddPair('generar_embeddings', TJSONBool.Create(LTrabajo.GenerarEmbeddings));
      LObjeto.AddPair('vigilar', TJSONBool.Create(LTrabajo.Vigilar));
      LObjeto.AddPair('visible', TJSONBool.Create(LTrabajo.Visible));
      LLista.AddElement(LObjeto);
    end;
    Result := LRaiz.ToJSON;
  finally
    LRaiz.Free;
  end;
end;

/// <summary>Lee un campo de texto obligatorio. Devuelve el motivo del error o '' si es válido.</summary>
function TextoObligatorio(AObjeto: TJSONObject; const ACampo: string; out ATexto: string): string;
var
  LValor: TJSONValue;
begin
  ATexto := '';
  LValor := AObjeto.GetValue(ACampo);
  if LValor = nil then
    Exit(TrF('falta el campo «%s».', [ACampo]));
  if not (LValor is TJSONString) then
    Exit(TrF('«%s» debe ser texto.', [ACampo]));
  ATexto := TJSONString(LValor).Value.Trim;
  if ATexto = '' then
    Exit(TrF('«%s» está vacío.', [ACampo]));
  Result := '';
end;

/// <summary>Lee una lista de textos obligatoria. Descarta los textos vacíos y rechaza las comas.</summary>
function ListaObligatoria(AObjeto: TJSONObject; const ACampo: string; out AElementos: TArray<string>): string;
var
  LValor: TJSONValue;
  LArray: TJSONArray;
  LLista: TList<string>;
  LTexto: string;
  I: Integer;
begin
  AElementos := nil;
  LValor := AObjeto.GetValue(ACampo);
  if LValor = nil then
    Exit(TrF('falta el campo «%s».', [ACampo]));
  if not (LValor is TJSONArray) then
    Exit(TrF('«%s» debe ser una lista.', [ACampo]));
  LArray := TJSONArray(LValor);
  LLista := TList<string>.Create;
  try
    for I := 0 to Integer(LArray.Count) - 1 do
    begin
      if not (LArray.Items[I] is TJSONString) then
        Exit(TrF('«%s» solo admite textos.', [ACampo]));
      LTexto := TJSONString(LArray.Items[I]).Value.Trim;
      if LTexto.Contains(',') then
        Exit(TrF('«%s» no admite comas («%s»).', [ACampo, LTexto]));
      if LTexto <> '' then
        LLista.Add(LTexto);
    end;
    AElementos := LLista.ToArray;
  finally
    LLista.Free;
  end;
  Result := '';
end;

/// <summary>Lee un número entero obligatorio. Devuelve el motivo del error o '' si es válido.</summary>
function EnteroObligatorio(AObjeto: TJSONObject; const ACampo: string; out AValor: Integer): string;
var
  LValor: TJSONValue;
  LTexto: string;
begin
  AValor := 0;
  LValor := AObjeto.GetValue(ACampo);
  if LValor = nil then
    Exit(TrF('falta el campo «%s».', [ACampo]));
  if not (LValor is TJSONNumber) then
    Exit(TrF('«%s» debe ser un número entero.', [ACampo]));
  LTexto := TJSONNumber(LValor).Value;
  if (LTexto.IndexOfAny(['.', 'e', 'E']) >= 0) or not TryStrToInt(LTexto, AValor) then
    Exit(TrF('«%s» debe ser un número entero.', [ACampo]));
  Result := '';
end;

/// <summary>Lee un booleano obligatorio. Devuelve el motivo del error o '' si es válido.</summary>
function BooleanoObligatorio(AObjeto: TJSONObject; const ACampo: string; out AValor: Boolean): string;
var
  LValor: TJSONValue;
begin
  AValor := False;
  LValor := AObjeto.GetValue(ACampo);
  if LValor = nil then
    Exit(TrF('falta el campo «%s».', [ACampo]));
  if not (LValor is TJSONBool) then
    Exit(TrF('«%s» debe ser true o false.', [ACampo]));
  AValor := TJSONBool(LValor).AsBoolean;
  Result := '';
end;

/// <summary>Una ruta importada debe ser absoluta: con unidad (C:\...) o de red (\\servidor\...).</summary>
function EsRutaAbsoluta(const ARuta: string): Boolean;
begin
  Result := ((Length(ARuta) >= 3) and CharInSet(ARuta[1], ['A'..'Z', 'a'..'z']) and (ARuta[2] = ':') and
    ((ARuta[3] = '\') or (ARuta[3] = '/'))) or ARuta.StartsWith('\\');
end;

/// <summary>Valida un elemento del array y lo convierte. El campo Error queda vacío si es válido.</summary>
function LeerTrabajo(AValor: TJSONValue; ANumero: Integer): TTrabajoImportado;
var
  LObjeto: TJSONObject;
  LError: string;
  LNombre: string;
  LRuta: string;
  LTamano: Integer;
begin
  Result.Nombre := Format('trabajo nº %d', [ANumero]);
  Result.RutaRaiz := '';
  Result.Extensiones := nil;
  Result.Exclusiones := nil;
  Result.TamanoMB := 0;
  Result.GenerarEmbeddings := False;
  Result.Vigilar := False;
  Result.Visible := True;
  Result.Error := '';

  if not (AValor is TJSONObject) then
  begin
    Result.Error := Tr('el elemento no es un objeto.');
    Exit;
  end;
  LObjeto := TJSONObject(AValor);

  LError := TextoObligatorio(LObjeto, 'nombre', LNombre);
  if LError = '' then
    Result.Nombre := LNombre;
  if LError = '' then
  begin
    LError := TextoObligatorio(LObjeto, 'ruta_raiz', LRuta);
    if (LError = '') and not EsRutaAbsoluta(LRuta) then
      LError := Tr('la ruta debe ser absoluta, como C:\Proyectos\MiApp.');
    Result.RutaRaiz := LRuta;
  end;
  if LError = '' then
  begin
    LError := ListaObligatoria(LObjeto, 'extensiones', Result.Extensiones);
    if (LError = '') and (Length(Result.Extensiones) = 0) then
      LError := Tr('«extensiones» está vacío.');
  end;
  if LError = '' then
    LError := ListaObligatoria(LObjeto, 'exclusiones', Result.Exclusiones);
  if LError = '' then
  begin
    LError := EnteroObligatorio(LObjeto, 'tamano_max_mb', LTamano);
    if (LError = '') and ((LTamano < MinimoTamanoMB) or (LTamano > MaximoTamanoMB)) then
      LError := TrF('«tamano_max_mb» debe estar entre %d y %d MB.', [MinimoTamanoMB, MaximoTamanoMB]);
    Result.TamanoMB := LTamano;
  end;
  if LError = '' then
    LError := BooleanoObligatorio(LObjeto, 'generar_embeddings', Result.GenerarEmbeddings);
  if LError = '' then
    LError := BooleanoObligatorio(LObjeto, 'vigilar', Result.Vigilar);
  // Los ficheros exportados antes de la versión 10 no traen «visible»: sin el campo, el trabajo es visible.
  if (LError = '') and (LObjeto.GetValue('visible') <> nil) then
    LError := BooleanoObligatorio(LObjeto, 'visible', Result.Visible);

  Result.Error := LError;
end;

function JsonATrabajos(const AJson: string; out AErrores: TArray<string>): TArray<TTrabajoImportado>;
var
  LRaiz: TJSONValue;
  LObjeto: TJSONObject;
  LTrabajos: TJSONArray;
  LFormato: TJSONValue;
  LVersion: Integer;
  LLista: TList<TTrabajoImportado>;
  I: Integer;
  LError: string;
begin
  Result := nil;
  AErrores := nil;
  try
    LRaiz := TJSONObject.ParseJSONValue(AJson);
  except
    LRaiz := nil;
  end;
  if LRaiz = nil then
  begin
    AErrores := [Tr('El texto no es JSON válido: revisa comas, llaves y comillas.')];
    Exit;
  end;

  try
    if not (LRaiz is TJSONObject) then
    begin
      AErrores := [Tr('El JSON debe ser un objeto con los campos «formato», «version» y «trabajos».')];
      Exit;
    end;
    LObjeto := TJSONObject(LRaiz);

    LFormato := LObjeto.GetValue('formato');
    if not ((LFormato is TJSONString) and (TJSONString(LFormato).Value = FormatoTrabajosJson)) then
    begin
      AErrores := [TrF('No es un archivo de trabajos de MiGuguel (el campo «formato» debe ser «%s»).',
        [FormatoTrabajosJson])];
      Exit;
    end;

    LError := EnteroObligatorio(LObjeto, 'version', LVersion);
    if LError <> '' then
    begin
      AErrores := [TrF('Versión del formato: %s', [LError])];
      Exit;
    end;
    if LVersion <> VersionTrabajosJson then
    begin
      AErrores := [TrF('Versión de formato no soportada: %d (esta versión de MiGuguel entiende la %d).',
        [LVersion, VersionTrabajosJson])];
      Exit;
    end;

    if not (LObjeto.GetValue('trabajos') is TJSONArray) then
    begin
      AErrores := [Tr('«trabajos» debe ser una lista.')];
      Exit;
    end;
    LTrabajos := TJSONArray(LObjeto.GetValue('trabajos'));

    LLista := TList<TTrabajoImportado>.Create;
    try
      for I := 0 to Integer(LTrabajos.Count) - 1 do
        LLista.Add(LeerTrabajo(LTrabajos.Items[I], I + 1));
      Result := LLista.ToArray;
    finally
      LLista.Free;
    end;
  finally
    LRaiz.Free;
  end;
end;

function ImportarTrabajosJson(AConexion: TFDConnection; const AJson: string): TInformeImportacion;
var
  LErrores: TArray<string>;
  LTrabajos: TArray<TTrabajoImportado>;
  LTrabajo: TTrabajoImportado;
  LExistente: TTrabajo;
  LExistentes: TDictionary<string, Boolean>;
  LImportados: TList<TResultadoImportacion>;
  LOmitidos: TList<TResultadoImportacion>;
  LResultado: TResultadoImportacion;
begin
  LTrabajos := JsonATrabajos(AJson, LErrores);
  if Length(LErrores) > 0 then
  begin
    Result.ErrorGeneral := LErrores[0];
    Exit;
  end;

  LExistentes := TDictionary<string, Boolean>.Create;
  LImportados := TList<TResultadoImportacion>.Create;
  LOmitidos := TList<TResultadoImportacion>.Create;
  try
    for LExistente in TRepositorioTrabajos.Listar(AConexion) do
      LExistentes.AddOrSetValue(LExistente.Nombre.ToLower, True);

    for LTrabajo in LTrabajos do
    begin
      LResultado.Nombre := LTrabajo.Nombre;
      LResultado.Motivo := '';
      if LTrabajo.Error <> '' then
        LResultado.Motivo := LTrabajo.Error
      else if LExistentes.ContainsKey(LTrabajo.Nombre.ToLower) then
        LResultado.Motivo := Tr('ya existe un trabajo con ese nombre.')
      else
        try
          TRepositorioTrabajos.Crear(AConexion, LTrabajo.Nombre, LTrabajo.RutaRaiz, LTrabajo.Extensiones,
            LTrabajo.Exclusiones, Int64(LTrabajo.TamanoMB) * BytesPorMegabyte, LTrabajo.GenerarEmbeddings,
            LTrabajo.Vigilar, LTrabajo.Visible);
          LExistentes.AddOrSetValue(LTrabajo.Nombre.ToLower, True);
        except
          on E: ETrabajoInvalido do
            LResultado.Motivo := E.Message;
          on E: Exception do
            LResultado.Motivo := TrF('no se pudo guardar: %s', [E.Message]);
        end;

      if LResultado.Motivo = '' then
        LImportados.Add(LResultado)
      else
        LOmitidos.Add(LResultado);
    end;

    Result.Importados := LImportados.ToArray;
    Result.Omitidos := LOmitidos.ToArray;
  finally
    LOmitidos.Free;
    LImportados.Free;
    LExistentes.Free;
  end;
end;

end.
