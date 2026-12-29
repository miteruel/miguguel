// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Mcp.Documentacion;

interface

uses
  System.JSON;

procedure RegistrarHerramientasDocumentacion(ALista: TJSONArray);
function DespacharDocumentacion(const ANombre: string; AArgumentos: TJSONObject): TJSONObject;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.SysUtils,
  System.IOUtils,
  MiGuguel.Datos.Errores,
  MiGuguel.Semantica.Ultraresumen,
  MiGuguel.Web.Mcp.Comun,
  System.Classes,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Math,
  MiGuguel.Busqueda.Proyecto,
  MiGuguel.Busqueda.Diagnostico,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Semantica.Buscador,
  MiGuguel.Semantica.Ollama;

/// <summary>
/// Comentarios que citan identificadores que ya no existen, agrupados por archivo (de más a menos) para no repetir la
/// ruta en cada línea: como mucho «limit» archivos y MaximoCitasPorArchivo citas de cada uno.
/// </summary>
function HerramientaDocHuerfana(AArgumentos: TJSONObject): TJSONObject;
const
  MaximoCitasPorArchivo = 10;
var
  LTrabajo: TTrabajo;
  LHallazgos: TArray<TDocHuerfana>;
  LHallazgo: TDocHuerfana;
  LTexto: TStringBuilder;
  LPorArchivo: TObjectDictionary<string, TList<TDocHuerfana>>;
  LLista: TList<TDocHuerfana>;
  LArchivos: TArray<string>;
  LLimite, LMostrados, LCitasFuera, I, J: Integer;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  LHallazgos := TDiagnostico.DocHuerfana(LTrabajo.Id);
  if Length(LHallazgos) = 0 then
    Exit(ResultadoTexto(Tr('Ningún comentario cita identificadores que ya no existan.'), False));
  LLimite := ArgumentoEnteroEntre(AArgumentos, 'limit', 40, 1, 500);
  LPorArchivo := TObjectDictionary<string, TList<TDocHuerfana>>.Create([doOwnsValues]);
  LTexto := TStringBuilder.Create;
  try
    for LHallazgo in LHallazgos do
    begin
      if not LPorArchivo.TryGetValue(LHallazgo.Ruta, LLista) then
      begin
        LLista := TList<TDocHuerfana>.Create;
        LPorArchivo.Add(LHallazgo.Ruta, LLista);
      end;
      LLista.Add(LHallazgo);
    end;
    LArchivos := LPorArchivo.Keys.ToArray;
    TArray.Sort<string>(LArchivos, TComparer<string>.Construct(
      function(const A, B: string): Integer
      begin
        Result := Integer(LPorArchivo[B].Count - LPorArchivo[A].Count);
        if Result = 0 then
          Result := CompareText(A, B);
      end));

    LTexto.AppendLine(TrF('Comentarios que citan algo que ya no está en el código (puede ser una clase de otra ' +
        'librería): %d en %d archivos, de más a menos.', [Length(LHallazgos), Length(LArchivos)]));
    LMostrados := Min(LLimite, Integer(Length(LArchivos)));
    for I := 0 to LMostrados - 1 do
    begin
      LLista := LPorArchivo[LArchivos[I]];
      LTexto.Append('- ').Append(LArchivos[I]).Append(' (').Append(LLista.Count).Append('): ');
      for J := 0 to Min(Integer(LLista.Count), MaximoCitasPorArchivo) - 1 do
      begin
        if J > 0 then
          LTexto.Append(', ');
        LTexto.Append(LLista[J].Identificador).Append(' (l.').Append(LLista[J].Linea).Append(')');
      end;
      if LLista.Count > MaximoCitasPorArchivo then
        LTexto.Append(' y ').Append(LLista.Count - MaximoCitasPorArchivo).Append(' más');
      LTexto.AppendLine;
    end;
    if Length(LArchivos) > LMostrados then
    begin
      LCitasFuera := 0;
      for I := LMostrados to Integer(High(LArchivos)) do
        Inc(LCitasFuera, LPorArchivo[LArchivos[I]].Count);
      LTexto.AppendLine(TrF('… y %d archivos más (%d citas). Usa limit para ver más archivos.',
        [Length(LArchivos) - LMostrados, LCitasFuera]));
    end;
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
    LPorArchivo.Free;
  end;
end;


/// <summary>
/// Documento de arquitectura: se guarda entero en datos\documentacion\ y se devuelve su índice (capas y unidades por
/// capa) con la ruta; con «capa», solo esa sección. El documento entero de un proyecto mediano pasa de 150 000 caracteres.
/// </summary>
function HerramientaDocArquitectura(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LMarkdown, LRuta, LCapa, LLinea: string;
  LCapas: TList<string>;
  LUnidades: TList<Integer>;
  LSeccion: TStringBuilder;
  LEnCapa: Boolean;
  LTotal, I: Integer;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  // Un trabajo de parcelas no tiene código ni capas: el documento sería solo un encabezado.
  if LTrabajo.Tipo = TipoTrabajoParcelas then
    Exit(ResultadoTexto(TrF('«%s» es un trabajo de parcelas: no tiene arquitectura de código. Sus carpetas ' +
        'duplicadas están en /parcelas.', [LTrabajo.Nombre]), False));
  LMarkdown := TDocumentacion.Markdown(LTrabajo.Id);
  LRuta := ExtractFilePath(ParamStr(0)) + 'datos\documentacion\arquitectura-' + IntToStr(LTrabajo.Id) + '-' +
    FormatDateTime('yyyymmdd-hhnnss', Now) + '.md';
  ForceDirectories(ExtractFilePath(LRuta));
  TFile.WriteAllText(LRuta, LMarkdown, TEncoding.UTF8);

  // Capas del documento: cada «## » abre una y cada «### » es una unidad suya.
  LCapas := TList<string>.Create;
  LUnidades := TList<Integer>.Create;
  LSeccion := TStringBuilder.Create;
  try
    LCapa := Trim(ArgumentoTexto(AArgumentos, 'capa'));
    LEnCapa := False;
    LTotal := 0;
    for LLinea in LMarkdown.Replace(#13, '').Split([#10]) do
    begin
      if LLinea.StartsWith('## ') then
      begin
        LCapas.Add(Trim(Copy(LLinea, 4, MaxInt)));
        LUnidades.Add(0);
        LEnCapa := SameText(LCapas.Last, LCapa);
      end
      else if LLinea.StartsWith('### ') and (LCapas.Count > 0) then
      begin
        LUnidades[LUnidades.Count - 1] := LUnidades.Last + 1;
        Inc(LTotal);
      end;
      if LEnCapa then
        LSeccion.AppendLine(LLinea);
    end;

    if LCapa <> '' then
    begin
      if LSeccion.Length = 0 then
        Exit(ResultadoTexto(TrF('El documento de «%s» no tiene la capa «%s». Capas: %s.', [LTrabajo.Nombre, LCapa,
          string.Join(', ', LCapas.ToArray)]), True));
      Exit(ResultadoTexto(LSeccion.ToString + sLineBreak + TrF('Documento completo: %s', [LRuta]), False));
    end;

    LSeccion.AppendLine(TrF('# Arquitectura de %s', [LTrabajo.Nombre]));
    LSeccion.AppendLine;
    LSeccion.AppendLine(TrF('Documento completo (%d unidades, %d caracteres) guardado en: %s', [LTotal,
      Length(LMarkdown), LRuta]));
    LSeccion.AppendLine(Tr('Léelo por partes, o pide una capa con capa=<nombre>.'));
    LSeccion.AppendLine;
    for I := 0 to Integer(LCapas.Count) - 1 do
      LSeccion.AppendLine('- ' + TrF('%s: %d unidades', [LCapas[I], LUnidades[I]]));
    Result := ResultadoTexto(LSeccion.ToString, False);
  finally
    LSeccion.Free;
    LUnidades.Free;
    LCapas.Free;
  end;
end;

/// <summary>Ultraresumen de una carpeta, o del trabajo entero si no se indica carpeta. Solo lectura.</summary>
function HerramientaResumenCarpeta(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LRuta, LTexto: string;
  LId: Integer;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  LRuta := Trim(ArgumentoTexto(AArgumentos, 'carpeta'));
  if LRuta = '' then
    LRuta := LTrabajo.RutaRaiz
  else if not TPath.IsPathRooted(LRuta) then
    LRuta := TPath.Combine(LTrabajo.RutaRaiz, LRuta);
  LId := TGeneradorUltraresumen.IdCarpeta(LTrabajo.Id, LRuta);
  if LId = 0 then
    Exit(ResultadoTexto(TrF('No hay ninguna carpeta «%s» en el trabajo «%s».', [LRuta, LTrabajo.Nombre]), True));
  LTexto := TGeneradorUltraresumen.Texto(LId);
  if LTexto = '' then
    Exit(ResultadoTexto(Tr('La carpeta no tiene ultraresumen. Puede que no tenga resúmenes debajo, o que el ' +
        'trabajo se indexara sin la casilla de resúmenes.'), False));
  Result := ResultadoTexto(LTexto + sLineBreak + sLineBreak + TrF('Generado el %s.',
    [TGeneradorUltraresumen.Fecha(LId)]), False);
end;

/// <summary>Últimos errores registrados, con filtros opcionales por trabajo y por origen. Solo lectura.</summary>
function HerramientaErroresRecientes(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LTrabajoId, LLimite: Integer;
  LOrigen: string;
  LErrores: TArray<TErrorRegistrado>;
  LError: TErrorRegistrado;
  LTexto: TStringBuilder;
begin
  LTrabajoId := 0;
  if ArgumentoTexto(AArgumentos, 'root') <> '' then
  begin
    Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
    if Result <> nil then
      Exit;
    LTrabajoId := LTrabajo.Id;
  end;
  LOrigen := LowerCase(Trim(ArgumentoTexto(AArgumentos, 'origen')));
  LLimite := ArgumentoEnteroEntre(AArgumentos, 'limit', 20, 1, 100);
  LErrores := TErrores.Listar(LOrigen, LTrabajoId, LLimite);
  if Length(LErrores) = 0 then
    Exit(ResultadoTexto(Tr('No hay errores registrados con esos filtros.'), False));

  LTexto := TStringBuilder.Create;
  try
    for LError in LErrores do
    begin
      LTexto.Append('- ').Append(LError.Fecha).Append(' · ').Append(LError.Origen);
      if LError.Trabajo <> '' then
        LTexto.Append(' · ').Append(LError.Trabajo);
      if LError.Ruta <> '' then
        LTexto.Append(' · ').Append(LError.Ruta);
      LTexto.Append(': ').AppendLine(LError.Mensaje);
    end;
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;

procedure RegistrarHerramientasDocumentacion(ALista: TJSONArray);
begin
  ALista.AddElement(Herramienta('resumen_carpeta',
    Tr('Ultraresumen de una carpeta de un trabajo, a partir de los resúmenes de sus unidades y subcarpetas. Sin carpeta, ' +
    'da el resumen del trabajo entero. Solo lectura: se genera al indexar con los resúmenes activados.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'carpeta|string|' + Tr('Ruta de la carpeta, absoluta o relativa a la raíz del trabajo. Vacío para el trabajo entero.')],
      ['root'])));
  ALista.AddElement(Herramienta('errores_recientes',
    Tr('Últimos errores registrados: timeouts de Ollama, archivos ilegibles o dañados, fallos de la web. Solo lectura.'),
    Esquema([
      'root|string|' + Tr('Trabajo (opcional).'),
      'origen|string|' + Tr('indexado, ollama, parcelas, ultraresumen o web (opcional).'),
      'limit|integer|' + Tr('Cuántos errores mostrar (1 a 100). Por defecto 20.')], [])));
  ALista.AddElement(Herramienta('documentacion_huerfana',
    Tr('Comentarios que citan identificadores que ya no existen en el código indexado, agrupados por archivo (los que ' +
    'más tienen, primero). Heurística: también puede señalar clases de otras librerías.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'limit|integer|' + Tr('Cuántos archivos mostrar (1 a 500). Por defecto 40.')], ['root'])));
  ALista.AddElement(Herramienta('documentacion_arquitectura',
    Tr('Documento de arquitectura de un trabajo en Markdown: sus unidades agrupadas por capa, con su resumen y sus ' +
    'símbolos. Lo guarda entero en datos\documentacion\ y devuelve la ruta y el índice de capas; con capa, solo esa capa.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'capa|string|' + Tr('Devolver solo esta capa del documento (por ejemplo Web). Opcional.')], ['root'])));
end;

function DespacharDocumentacion(const ANombre: string; AArgumentos: TJSONObject): TJSONObject;
begin
  Result := nil;
  if ANombre = 'documentacion_huerfana' then
    Result := HerramientaDocHuerfana(AArgumentos)
  else if ANombre = 'documentacion_arquitectura' then
    Result := HerramientaDocArquitectura(AArgumentos)
  else if ANombre = 'resumen_carpeta' then
    Result := HerramientaResumenCarpeta(AArgumentos)
  else if ANombre = 'errores_recientes' then
    Result := HerramientaErroresRecientes(AArgumentos);
end;

initialization
  TRegistroMcp.Registrar(RegistrarHerramientasDocumentacion, DespacharDocumentacion);

end.
