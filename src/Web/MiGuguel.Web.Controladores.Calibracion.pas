// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Calibracion;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Página /calibracion: el usuario escribe consultas con el resultado esperado y se mide la calidad de la búsqueda
  /// por palabras clave, la semántica y la híbrida (precision@K, recall@K y MRR). Las consultas se guardan en
  /// datos\calibracion.txt al ejecutar. GET muestra el formulario y POST ejecuta.
  /// </summary>
  TControladorCalibracion = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Generics.Collections,
  System.IOUtils,
  System.Math,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Calibracion,
  MiGuguel.Busqueda.Consulta,
  MiGuguel.Busqueda.Fusion,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Semantica.Buscador,
  MiGuguel.Semantica.Interfaces,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Semantica.Ollama,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorCalibracion = '<!--CALIBRACION-->';
  KPorDefecto = 5;
  MaxCasos = 100;
  MaxTexto = 20000;
  Ejemplo =
    '# Una consulta por línea: consulta => archivo o símbolo esperado (varios, separados por |)' + sLineBreak +
    '# Ejemplos:' + sLineBreak +
    '# calcular iva => facturas.pas' + sLineBreak +
    '# guardar cliente => TCliente.Guardar | uCliente.pas' + sLineBreak;

function Esc(const ATexto: string): string;
begin
  Result := TBuscador.EscaparHtml(ATexto);
end;

function YaEsta(const AIds: TArray<Integer>; AId: Integer): Boolean;
var
  LId: Integer;
begin
  for LId in AIds do
    if LId = AId then
      Exit(True);
  Result := False;
end;

function RutaGuardado: string;
begin
  Result := TPath.Combine(TPath.Combine(TAplicacion.RutaBase, 'datos'), 'calibracion.txt');
end;

function LeerGuardado: string;
begin
  Result := '';
  try
    if TFile.Exists(RutaGuardado) then
      Result := TFile.ReadAllText(RutaGuardado, TEncoding.UTF8);
  except
    Result := '';
  end;
  if Trim(Result) = '' then
    Result := Ejemplo;
end;

/// <summary>Guarda el texto de las consultas; si no se puede (carpeta de solo lectura) devuelve el motivo.</summary>
function Guardar(const ATexto: string): string;
begin
  Result := '';
  try
    TDirectory.CreateDirectory(TPath.GetDirectoryName(RutaGuardado));
    TFile.WriteAllText(RutaGuardado, ATexto, TEncoding.UTF8);
  except
    on E: Exception do
      Result := E.Message;
  end;
end;

function Formulario(const ACasos: string; AK: Integer): string;
var
  LOpciones, LValor: string;
begin
  LOpciones := '';
  for LValor in ['1', '3', '5', '10', '20'] do
    LOpciones := LOpciones + '<option value="' + LValor + '"' + IfThen(StrToInt(LValor) = AK, ' selected', '') + '>' +
      TrF('Top %s', [LValor]) + '</option>';
  Result := '<form class="calibracion" action="/calibracion" method="post">' +
    '<label for="casos">' + Tr('Consultas y resultados esperados') + '</label>' +
    '<textarea id="casos" name="casos" rows="10" spellcheck="false">' + Esc(ACasos) + '</textarea>' +
    '<div class="botones"><select name="k" aria-label="' + Tr('Posiciones evaluadas') + '">' + LOpciones + '</select>' +
    '<button type="submit">' + Tr('Medir la calidad de la búsqueda') + '</button></div></form>';
end;

/// <summary>Texto fijo que explica para qué sirve la calibración: los modos, cómo escribir los casos y qué significa cada medida.</summary>
function Explicacion(AAbierta: Boolean): string;
begin
  Result := '<details class="explicacion"' + IfThen(AAbierta, ' open', '') + '><summary><strong>' +
    Tr('Para qué sirve esta página') + '</strong></summary>' +
    '<p>' + Tr('Mide si la búsqueda encuentra lo que esperas. Escribes preguntas como las harías al buscar, con el archivo o el símbolo que deberían aparecer, y MiGuguel ejecuta cada una con sus modos de búsqueda. Así ves en qué posición sale lo esperado, sin fiarte de la impresión de una sola prueba.') + '</p>' +
    '<p><strong>' + Tr('Modos que compara') + '</strong></p><ul>' +
    '<li>' + Tr('<strong>Palabras clave</strong>: busca las palabras de la consulta en el contenido de los archivos. No usa IA.') + '</li>' +
    '<li>' + Tr('<strong>Semántica</strong>: busca por significado, con los vectores de embeddings. Solo aparece con <code>SemanticaActiva=1</code>; si Ollama no responde, sale una nota y esos modos no son fiables.') + '</li>' +
    '<li>' + Tr('<strong>Híbrida</strong>: combina los dos rankings anteriores en uno.') + '</li></ul>' +
    '<p>' + Tr('<strong>Cómo escribir los casos.</strong> Una línea por caso: <code>consulta =&gt; esperado</code>. Si hay varios resultados válidos, sepáralos con <code>|</code>. Lo esperado puede ser el nombre de un archivo (con o sin extensión), el final de su ruta (<code>src\u.pas</code>) o un símbolo que define (<code>TCliente.Guardar</code> o solo <code>Guardar</code>). No distingue mayúsculas. Las líneas que empiezan por # se ignoran.') + '</p>' +
    '<p>' + Tr('Ejemplo: <code>guardar cliente =&gt; TCliente.Guardar | uCliente.pas</code> da por bueno que aparezca el método o el archivo.') + '</p>' +
    '<p><strong>' + Tr('Qué significan las medidas') + '</strong></p><ul>' +
    '<li>' + Tr('<strong>Precisión@K</strong>: de los K primeros resultados, qué parte es correcta. Con K=5, un acierto da 20 %.') + '</li>' +
    '<li>' + Tr('<strong>Recall@K</strong>: de lo que esperabas, qué parte aparece entre los K primeros.') + '</li>' +
    '<li>' + Tr('<strong>MRR</strong>: media de 1 dividido por la posición del primer acierto. 1,000 significa que siempre sale en primer lugar; 0,500, que de media sale segundo.') + '</li>' +
    '<li>' + Tr('<strong>Acierto en 1.º</strong>: consultas que tienen un resultado correcto en primera posición.') + '</li>' +
    '<li>' + Tr('En la tabla por consulta, <em>no aparece</em> significa que ninguno de lo esperado está entre los K primeros. Si hay un número, es la posición del primer acierto y cuántos de lo esperado se encontraron.') + '</li></ul>' +
    '<p>' + Tr('<strong>Para qué usarla.</strong> Para comparar modos y elegir el que mejor encuentra tu código. Y para medir el efecto de cambiar el modelo de embeddings o el troceo: mide antes, cambia, y vuelve a medir con la misma lista de casos.') + '</p>' +
    '<p>' + Tr('<strong>Qué no hace.</strong> No cambia el índice ni ningún archivo del proyecto. Solo mide las consultas que escribas, así que con pocas el resultado es poco fiable. Las consultas se guardan en <code>datos\calibracion.txt</code> para la siguiente vez. Se evalúan como máximo 100 casos y 20.000 caracteres.') + '</p>' +
    '<p>' + Tr('<strong>Consejo.</strong> Empieza con 10 o 20 búsquedas reales de tu trabajo, con el archivo que de verdad necesitabas, y repítelas cada vez que cambies algo de la búsqueda.') + '</p>' +
    '</details>';
end;
function Porcentaje(AValor: Double): string;
begin
  Result := FormatFloat('0.0', AValor * 100, TFormatSettings.Create('es-ES')) + ' %';
end;

function Decimal(AValor: Double): string;
begin
  Result := FormatFloat('0.000', AValor, TFormatSettings.Create('es-ES'));
end;

function TablaResumen(const AModos: TArray<TMetricasModo>; const ANoDisponibles: TArray<string>; AK: Integer): string;
var
  LModo: TMetricasModo;
  LNota: string;
begin
  Result := '<h2>' + Tr('Resumen') + '</h2><table class="tabla"><thead><tr><th>' + Tr('Modo') + '</th><th>' +
    TrF('Precisión@%d', [AK]) + '</th><th>Recall@' + IntToStr(AK) + '</th><th>MRR</th><th>' + Tr('Acierto en 1.º') +
    '</th></tr></thead><tbody>';
  for LModo in AModos do
    Result := Result + '<tr><td>' + Esc(LModo.Nombre) + '</td><td>' + Porcentaje(LModo.Precision) + '</td><td>' +
      Porcentaje(LModo.Recall) + '</td><td>' + Decimal(LModo.MRR) + '</td><td>' + Porcentaje(LModo.Acierto1) +
      '</td></tr>';
  Result := Result + '</tbody></table>';
  for LNota in ANoDisponibles do
    Result := Result + '<p class="meta">' + Esc(LNota) + '</p>';
  Result := Result + '<p class="meta">' + Tr('<strong>Precisión@K</strong>: resultados correctos entre los K primeros, ' +
    'dividido por K. <strong>Recall@K</strong>: esperados encontrados entre los K primeros. <strong>MRR</strong>: media ' +
    'de 1/posición del primer acierto. <strong>Acierto en 1.º</strong>: consultas con un resultado correcto en primer ' +
    'lugar.') + '</p>';
end;

function CeldaCaso(const ACaso: TMetricasCaso): string;
begin
  if ACaso.Rango = 0 then
    Result := '<td class="fallo">' + Tr('no aparece') + '</td>'
  else
    Result := '<td class="acierto">' + IntToStr(ACaso.Rango) + '.º · ' + IntToStr(ACaso.Encontrados) + '/' +
      IntToStr(ACaso.Esperados) + '</td>';
end;

function TablaDetalle(const ACasos: TArray<TCasoCalibracion>; const AModos: TArray<TMetricasModo>): string;
var
  LModo: TMetricasModo;
  I: Integer;
begin
  Result := '<h2>' + Tr('Por consulta') + '</h2><table class="tabla"><thead><tr><th>' + Tr('Consulta') + '</th><th>' +
    Tr('Esperado') + '</th>';
  for LModo in AModos do
    Result := Result + '<th>' + Esc(LModo.Nombre) + '</th>';
  Result := Result + '</tr></thead><tbody>';
  for I := 0 to Integer(Length(ACasos)) - 1 do
  begin
    Result := Result + '<tr><td>' + Esc(ACasos[I].Consulta) + '</td><td>' + Esc(string.Join(' | ', ACasos[I].Esperados)) +
      '</td>';
    for LModo in AModos do
      Result := Result + CeldaCaso(LModo.Casos[I]);
    Result := Result + '</tr>';
  end;
  Result := Result + '</tbody></table>';
end;

function Ejecutar(const ACasos: TArray<TCasoCalibracion>; AK: Integer): string;
var
  LCachePalabras, LCacheSemantica: TDictionary<string, TArray<Integer>>;
  LModos: TList<TMetricasModo>;
  LNoDisponibles: TList<string>;
  LBuscador: IBuscadorSemantico;
  LDatos: TFunc<Integer, TResultadoRanking>;
  LPalabras, LSemantica, LHibrida: TFunc<string, TArray<Integer>>;
  LSemanticaDisponible: Boolean;
  LMotivo: string;
begin
  LCachePalabras := TDictionary<string, TArray<Integer>>.Create;
  LCacheSemantica := TDictionary<string, TArray<Integer>>.Create;
  LModos := TList<TMetricasModo>.Create;
  LNoDisponibles := TList<string>.Create;
  try
    LSemanticaDisponible := TAplicacion.Configuracion.SemanticaActiva;
    LMotivo := '';
    if LSemanticaDisponible then
      LBuscador := TBuscadorSemantico.Create(TAplicacion.Proveedor);

    LDatos := function(AId: Integer): TResultadoRanking
      begin
        Result := TCalibracion.DatosDeArchivo(AId);
      end;

    LPalabras := function(AConsulta: string): TArray<Integer>
      begin
        if not LCachePalabras.TryGetValue(AConsulta, Result) then
        begin
          Result := TBuscador.IdsContenido(TParserConsulta.Analizar(AConsulta));
          LCachePalabras.Add(AConsulta, Result);
        end;
      end;

    LSemantica := function(AConsulta: string): TArray<Integer>
      var
        LResultados: TArray<TResultadoSemantico>;
        LResultado: TResultadoSemantico;
        LTotal: Integer;
        LAmbito: TAmbitoBusqueda;
      begin
        if LCacheSemantica.TryGetValue(AConsulta, Result) then
          Exit;
        Result := nil;
        // Un fallo de Ollama deja el modo sin datos; no se reintenta en cada consulta.
        if LMotivo = '' then
          try
            LAmbito := Default(TAmbitoBusqueda);
            LResultados := LBuscador.Buscar(AConsulta, LAmbito, 0, AK * 5, LTotal);
            // Un archivo cuenta una vez, en la posición de su mejor fragmento.
            for LResultado in LResultados do
              if not YaEsta(Result, LResultado.ArchivoId) then
                Result := Result + [LResultado.ArchivoId];
          except
            on E: EProveedorOllama do
              LMotivo := E.Message;
          end;
        LCacheSemantica.Add(AConsulta, Result);
      end;

    LHibrida := function(AConsulta: string): TArray<Integer>
      begin
        Result := FusionarRankings([LPalabras(AConsulta), LSemantica(AConsulta)]);
      end;

    LModos.Add(TCalibracion.Evaluar(Tr('Palabras clave'), ACasos, AK, LPalabras, LDatos));
    if LSemanticaDisponible then
    begin
      LModos.Add(TCalibracion.Evaluar(Tr('Semántica'), ACasos, AK, LSemantica, LDatos));
      LModos.Add(TCalibracion.Evaluar(Tr('Híbrida'), ACasos, AK, LHibrida, LDatos));
      if LMotivo <> '' then
        LNoDisponibles.Add(TrF('Ollama no respondió (%s): los modos semántica e híbrida no son fiables.', [LMotivo]));
    end
    else
      LNoDisponibles.Add(Tr('La búsqueda semántica está desactivada (SemanticaActiva=0): solo se mide palabras clave.'));

    Result := TablaResumen(LModos.ToArray, LNoDisponibles.ToArray, AK) + TablaDetalle(ACasos, LModos.ToArray);
  finally
    LNoDisponibles.Free;
    LModos.Free;
    LCacheSemantica.Free;
    LCachePalabras.Free;
  end;
end;

class procedure TControladorCalibracion.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTexto, LCuerpo, LErrorGuardado: string;
  LCasos: TArray<TCasoCalibracion>;
  LK: Integer;
begin
  LK := KPorDefecto;
  if SameText(ARequest.Method, 'POST') then
  begin
    LTexto := Copy(ParametroCuerpo(ARequest, 'casos'), 1, MaxTexto);
    LK := EnsureRange(StrToIntDef(ParametroCuerpo(ARequest, 'k'), KPorDefecto), 1, 20);
    LCuerpo := Formulario(LTexto, LK);
    LCasos := TCalibracion.ParsearCasos(LTexto);
    if Length(LCasos) > MaxCasos then
      SetLength(LCasos, MaxCasos);
    if Length(LCasos) = 0 then
      LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No hay ninguna consulta válida. Cada línea debe ser «consulta => ' +
        'esperado».') + '</p>'
    else
    begin
      LErrorGuardado := Guardar(LTexto);
      LCuerpo := LCuerpo + Ejecutar(LCasos, LK);
      if LErrorGuardado <> '' then
        LCuerpo := LCuerpo + '<p class="meta">' + TrF('No se pudieron guardar las consultas: %s', [Esc(LErrorGuardado)]) +
          '</p>';
    end;
  end
  else
    LCuerpo := Formulario(LeerGuardado, LK) + Explicacion(True);

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  if SameText(ARequest.Method, 'POST') then
    LCuerpo := LCuerpo + Explicacion(False);
  AResponse.Content := TPlantillas.Renderizar('calibracion.html').Replace(MarcadorCalibracion, LCuerpo);
end;

end.
