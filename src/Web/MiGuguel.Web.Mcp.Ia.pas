// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Mcp.Ia;

interface

uses
  System.JSON;

procedure RegistrarHerramientasIa(ALista: TJSONArray);
function DespacharIa(const ANombre: string; AArgumentos: TJSONObject): TJSONObject;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Registro,
  MiGuguel.Web.Mcp.Comun,
  System.Classes,
  System.Generics.Collections,
  System.Math,
  System.StrUtils,
  System.SysUtils,
//  MiGuguel.Busqueda.Cambio,
 // MiGuguel.Datos.Parejas,
 // MiGuguel.Busqueda.Consulta,
 // MiGuguel.Busqueda.Conocimiento,
//  MiGuguel.Busqueda.CoCambios,
 // MiGuguel.Busqueda.Capsula,
//  MiGuguel.Nucleo.Modulos,
//  MiGuguel.Datos.Verificacion,
  MiGuguel.Busqueda.Auditor,
 // MiGuguel.Busqueda.TablasSql,
//  MiGuguel.Nucleo.EnlaceRevision,
//  MiGuguel.Busqueda.Aridad,
///  MiGuguel.Busqueda.Calidad,
 // MiGuguel.Busqueda.Estilo,
 // MiGuguel.Busqueda.Etiquetas,
 // MiGuguel.Busqueda.Carnet,
  // MiGuguel.Busqueda.Cuaderno,
 // MiGuguel.Busqueda.Diagnostico,
//  MiGuguel.Busqueda.Recorrido,
 // MiGuguel.Busqueda.Secuencia,
 // MiGuguel.Busqueda.Dependencias,
  //MiGuguel.Busqueda.Glosario,
  //MiGuguel.Busqueda.Impacto,
 // MiGuguel.Busqueda.Informe,
//  MiGuguel.Busqueda.Informes,
  MiGuguel.Busqueda.DiffSemantico,
  MiGuguel.Busqueda.Intencion,
  MiGuguel.Datos.Hallazgos,
  MiGuguel.Datos.Resumenes,
  MiGuguel.Nucleo.Git,
  MiGuguel.Semantica.AsistenteLocal,
  System.IOUtils,
//  MiGuguel.Busqueda.Mapa,
 // MiGuguel.Datos.Decisiones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Semantica.Buscador,
  MiGuguel.Semantica.Interfaces,
  MiGuguel.Semantica.Ollama,
  MiGuguel.Semantica.Preguntas;

function HerramientaPreguntar(AArgumentos: TJSONObject): TJSONObject;
var
  LPregunta: string;
  LBuscador: IBuscadorSemantico;
  LAmbito: TAmbitoBusqueda;
  LRespuesta: TRespuestaPregunta;
  LSalida: TStringBuilder;
  I: Integer;
begin
  LPregunta := ArgumentoTexto(AArgumentos, 'question');
  if LPregunta = '' then
    Exit(ResultadoTexto(Tr('Falta el argumento «question».'), True));
  if not SemanticaDisponible then
    Exit(ResultadoTexto(Tr('Preguntar necesita SemanticaActiva=1 en MiGuguel.ini.'), True));
  if TAplicacion.ProveedorChat = nil then
    Exit(ResultadoTexto(Tr('Preguntar necesita un modelo de chat: pon OllamaModeloChat en MiGuguel.ini.'), True));
  LAmbito.Raiz := ArgumentoTexto(AArgumentos, 'root');
  LAmbito.Dentro := ArgumentoTexto(AArgumentos, 'folder');
  LBuscador := TBuscadorSemantico.Create(TAplicacion.Proveedor);
  LRespuesta := TPreguntador.PreguntarConCarpetas(LBuscador, TAplicacion.ProveedorChat, TAplicacion.Proveedor,
    LPregunta, LAmbito, nil);
  if Length(LRespuesta.Fuentes) = 0 then
    Exit(ResultadoTexto(Tr('No hay fragmentos relacionados con la pregunta. ¿Hay embeddings generados?'), False));
  LSalida := TStringBuilder.Create;
  try
    LSalida.AppendLine(LRespuesta.Texto).AppendLine.AppendLine('Fuentes:');
    for I := 0 to Integer(Length(LRespuesta.Fuentes)) - 1 do
      LSalida.Append('[').Append(I + 1).Append('] ').Append(LRespuesta.Fuentes[I].Ruta).Append(':')
        .Append(LRespuesta.Fuentes[I].LineaInicio).Append('-').Append(LRespuesta.Fuentes[I].LineaFin).AppendLine;
    Result := ResultadoTexto(LSalida.ToString, False);
  finally
    LSalida.Free;
  end;
end;



/// <summary>Marca de 0/1 que el cliente puede mandar como número o como texto.</summary>
function MarcaActiva(AArgumentos: TJSONObject; const ANombre: string): Boolean;
begin
  Result := (ArgumentoEnteroEntre(AArgumentos, ANombre, 0, 0, 1) = 1) or (ArgumentoTexto(AArgumentos, ANombre) = '1');
end;

/// <summary>Mensaje de error si falta lo que necesita el modelo local; vacío si se puede usar.</summary>
function FaltaModelo(const AQue: string): string;
begin
  Result := '';
  if not SemanticaDisponible then
    Result := TrF('%s necesita SemanticaActiva=1 en MiGuguel.ini.', [AQue])
  else if TAplicacion.ProveedorChat = nil then
    Result := TrF('%s necesita un modelo de chat: pon OllamaModeloChat en MiGuguel.ini.', [AQue]);
end;

/// <summary>
/// Lo que el archivo dice de sí mismo: los comentarios «//» de su cabecera, antes del primer código. Casi todas las unidades del
/// proyecto empiezan explicando qué hacen, y eso orienta al modelo mucho más que el nombre del archivo.
/// </summary>
function ComentarioDeCabecera(const ARuta: string): string;
var
  LLineas: TArray<string>;
  LLinea: string;
  I: Integer;
begin
  Result := '';
  if not TFile.Exists(ARuta) then
    Exit;
  try
    LLineas := TFile.ReadAllLines(ARuta);
  except
    Exit;
  end;
  for I := 0 to Min(Integer(Length(LLineas)), 40) - 1 do
  begin
    LLinea := Trim(LLineas[I]);
    if not StartsStr('//', LLinea) then
      Continue;
    LLinea := Trim(StringReplace(StringReplace(LLinea, '///', '', []), '//', '', []));
    if (LLinea = '') or StartsText('Copyright', LLinea) then
      Continue;
    Result := Result + IfThen(Result = '', '', ' ') + LLinea;
    if Length(Result) >= 260 then
      Break;
  end;
  Result := Copy(Result, 1, 260);
end;

/// <summary>Una línea por candidato para que el modelo los ordene: archivo, rutina y lo que dice la cabecera del archivo o su resumen.</summary>
function TextoCandidato(const AResultado: TResultadoIntencion): string;
var
  LResumen: string;
begin
  Result := ExtractFileName(AResultado.Ruta);
  if AResultado.Simbolo <> '' then
    Result := Result + ' ' + TrF('(rutina %s)', [AResultado.Simbolo]);
  LResumen := Trim(TRepositorioResumenes.DeArchivo(AResultado.ArchivoId));
  LResumen := StringReplace(StringReplace(LResumen, #13, ' ', [rfReplaceAll]), #10, ' ', [rfReplaceAll]);
  if LResumen = '' then
    LResumen := ComentarioDeCabecera(AResultado.Ruta);
  if LResumen <> '' then
    Result := Result + ' — ' + Copy(LResumen, 1, 260);
end;

function HerramientaBuscarPorIntencion(AArgumentos: TJSONObject): TJSONObject;
var
  LConsulta, LRaiz, LFalta, LNota: string;
  LLimite, LPedir, I: Integer;
  LExpandir, LReordenar: Boolean;
  LResultados, LOrdenados: TArray<TResultadoIntencion>;
  LResultado: TResultadoIntencion;
  LTerminos: TArray<string>;
  LTextos: TArray<string>;
  LOrden: TArray<Integer>;
  LTexto: TStringBuilder;
begin
  Result := Obligatorio(AArgumentos, 'query', LConsulta);
  if Result <> nil then
    Exit;
  LRaiz := ArgumentoTexto(AArgumentos, 'root');
  LLimite := EnsureRange(ArgumentoEntero(AArgumentos, 'limit', 10), 1, 50);
  LExpandir := MarcaActiva(AArgumentos, 'expandir');
  LReordenar := MarcaActiva(AArgumentos, 'reordenar');
  LNota := '';
  LTerminos := nil;
  if LExpandir or LReordenar then
  begin
    LFalta := FaltaModelo(Tr('Ampliar o reordenar la búsqueda'));
    if LFalta <> '' then
      Exit(ResultadoTexto(LFalta, True));
  end;
  if LExpandir then
    try
      LTerminos := TAsistenteLocal.ExpandirConsulta(TAplicacion.ProveedorChat, LConsulta);
      if Length(LTerminos) > 0 then
        LNota := TrF('Ampliada con: %s.', [string.Join(', ', LTerminos)])
      else
        LNota := Tr('El modelo no propuso términos útiles: se busca solo con la pregunta.');
    except
      on E: Exception do
        LNota := TrF('No se pudo ampliar la consulta (%s): se busca solo con la pregunta.', [E.Message]);
    end;
  // Al reordenar se piden más candidatos de los que se enseñan: el modelo elige entre ellos los mejores.
  LPedir := LLimite;
  if LReordenar then
    LPedir := Min(Max(LLimite * 2, 20), TIntencion.MaxPorCriterio);
  LResultados := TIntencion.Buscar(LConsulta, LRaiz, LPedir, SemanticaDisponible, LTerminos);
  if Length(LResultados) = 0 then
    Exit(ResultadoTexto(TrF('Sin resultados para «%s».', [LConsulta]) + IfThen(LNota <> '', sLineBreak + LNota, ''),
      False));
  if LReordenar and (Length(LResultados) > 1) then
    try
      SetLength(LTextos, Length(LResultados));
      for I := 0 to Integer(Length(LResultados)) - 1 do
        LTextos[I] := TextoCandidato(LResultados[I]);
      LOrden := TAsistenteLocal.Reordenar(TAplicacion.ProveedorChat, LConsulta, LTextos);
      SetLength(LOrdenados, Length(LResultados));
      for I := 0 to Integer(Length(LOrden)) - 1 do
        LOrdenados[I] := LResultados[LOrden[I]];
      LResultados := LOrdenados;
      LNota := LNota + IfThen(LNota <> '', ' ', '') + TrF('Reordenada por %s.', [TAplicacion.ProveedorChat.NombreModelo]);
    except
      on E: Exception do
        LNota := LNota + IfThen(LNota <> '', ' ', '') + TrF('No se pudo reordenar (%s): se deja el orden por defecto.',
          [E.Message]);
    end;
  if Length(LResultados) > LLimite then
    SetLength(LResultados, LLimite);
  LTexto := TStringBuilder.Create;
  try
    if LNota <> '' then
      LTexto.AppendLine(LNota);
    for LResultado in LResultados do
    begin
      LTexto.Append('- ').Append(LResultado.Ruta).Append(' [').Append(LResultado.Criterios).Append(']');
      if LResultado.Simbolo <> '' then
        LTexto.Append(' (en ').Append(LResultado.Simbolo).Append(')');
      LTexto.AppendLine;
    end;
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;

/// <summary>Lo que cambia respecto a HEAD, en pocas líneas: rutinas tocadas en los .pas y el resto de archivos por nombre.</summary>
function ListaDeCambios(const ARaiz: string; out AError: string): string;
const
  MaxArchivos = 30;
  MaxCambiosPorArchivo = 12;
var
  LArchivos: TArray<TDiffArchivo>;
  LArchivo: TDiffArchivo;
  LGit: TResultadoGit;
  LTexto: TStringBuilder;
  LLinea, LRuta: string;
  I, J: Integer;
begin
  Result := '';
  LArchivos := TDiffSemantico.DeGit(ARaiz, 'HEAD', AError);
  if AError <> '' then
    Exit;
  LTexto := TStringBuilder.Create;
  try
    for I := 0 to Min(Integer(Length(LArchivos)), MaxArchivos) - 1 do
    begin
      LArchivo := LArchivos[I];
      LTexto.Append(ExtractFileName(LArchivo.Ruta)).Append(' (').Append(LArchivo.Estado).Append(')');
      for J := 0 to Min(Integer(Length(LArchivo.Cambios)), MaxCambiosPorArchivo) - 1 do
        LTexto.Append('; ').Append(TDiffSemantico.NombreTipo(LArchivo.Cambios[J].Tipo)).Append(' ')
          .Append(LArchivo.Cambios[J].Nombre);
      LTexto.AppendLine;
    end;
    // Archivos que no son Pascal (manuales, scripts, plantillas): solo por nombre.
    LGit := TGit.Ejecutar(ARaiz, ['status', '--porcelain']);
    if LGit.Correcto then
      for LLinea in LGit.Salida.Split([#10]) do
      begin
        LRuta := Trim(Copy(TrimRight(LLinea), 4, MaxInt));
        if (LRuta = '') or EndsText('.pas', LRuta) or EndsText('.dcu', LRuta) then
          Continue;
        LTexto.AppendLine(TrF('%s (otro archivo)', [ExtractFileName(StringReplace(LRuta, '/', '\', [rfReplaceAll]))]));
      end;
    Result := Trim(LTexto.ToString);
  finally
    LTexto.Free;
  end;
end;

function HerramientaMensajeDeCommit(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LFalta, LError, LCambios, LEstilo, LMensaje: string;
  LGit: TResultadoGit;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  LFalta := FaltaModelo(Tr('El mensaje de commit'));
  if LFalta <> '' then
    Exit(ResultadoTexto(LFalta, True));
  LCambios := ListaDeCambios(LTrabajo.RutaRaiz, LError);
  if LError <> '' then
    Exit(ResultadoTexto(TrF('No se pudieron leer los cambios: %s', [LError]), True));
  if LCambios = '' then
    Exit(ResultadoTexto(TrF('No hay cambios sin confirmar en «%s».', [LTrabajo.Nombre]), False));
  LEstilo := '';
  LGit := TGit.Ejecutar(LTrabajo.RutaRaiz, ['log', '--max-count=6', '--format=%s']);
  if LGit.Correcto then
    LEstilo := Trim(LGit.Salida);
  try
    LMensaje := TAsistenteLocal.MensajeDeCommit(TAplicacion.ProveedorChat, LCambios, LEstilo);
  except
    on E: Exception do
      Exit(ResultadoTexto(TrF('El modelo no respondió: %s', [E.Message]), True));
  end;
  if LMensaje = '' then
    Exit(ResultadoTexto(Tr('El modelo devolvió un mensaje vacío. Prueba otra vez o con otro modelo.'), True));
  Result := ResultadoTexto(TrF('Propuesta de %s (revísala y edítala; no se ha hecho ningún commit):',
    [TAplicacion.ProveedorChat.NombreModelo]) + sLineBreak + sLineBreak + LMensaje + sLineBreak + sLineBreak +
    Tr('Se ha hecho a partir de esto:') + sLineBreak + LCambios, False);
end;

/// <summary>El código que rodea la línea de un hallazgo (ARadio líneas a cada lado), con su número. Vacío si no se puede leer.</summary>
function CodigoAlrededor(const ARuta: string; ALinea, ARadio: Integer): string;
var
  LLineas: TArray<string>;
  LDesde, LHasta, I: Integer;
  LTexto: TStringBuilder;
begin
  Result := '';
  if not TFile.Exists(ARuta) then
    Exit;
  try
    LLineas := TFile.ReadAllLines(ARuta);
  except
    Exit;
  end;
  LDesde := Max(1, ALinea - ARadio);
  LHasta := Min(Integer(Length(LLineas)), ALinea + ARadio);
  LTexto := TStringBuilder.Create;
  try
    for I := LDesde to LHasta do
      LTexto.Append(I).Append(': ').AppendLine(LLineas[I - 1]);
    Result := LTexto.ToString;
  finally
    LTexto.Free;
  end;
end;

procedure RegistrarHerramientasIa(ALista: TJSONArray);
begin
  ALista.AddElement(Herramienta('buscar_por_intencion',
    Tr('Busca una pregunta en lenguaje natural («dónde se valida el NIF») combinando palabras y similitud de significado. ' +
    'Cada resultado indica qué criterio lo trajo. La parte semántica necesita SemanticaActiva=1. Úsala cuando tengas una pregunta y no el nombre exacto; para el texto literal, usa search_code.'),
    Esquema([
      'query|string|' + Tr('La pregunta o lo que se busca.'),
      'root|string|' + Tr('Nombre del trabajo. Opcional.'),
      'limit|integer|' + Tr('Cuántos resultados (1 a 50). Por defecto 10.'),
      'expandir|integer|' + Tr('1: un modelo local propone identificadores relacionados con la pregunta y se buscan también (aparecen como criterio «ampliado»). Necesita SemanticaActiva=1 y un modelo de chat. Por defecto 0.'),
      'reordenar|integer|' + Tr('1: un modelo local reordena los mejores candidatos por relevancia. Necesita SemanticaActiva=1 y un modelo de chat; añade unos segundos. Por defecto 0.')], ['query'])));
  ALista.AddElement(Herramienta('mensaje_de_commit',
    Tr('Propone un mensaje de commit, en el idioma de las respuestas, a partir de los cambios sin confirmar (rutinas tocadas por archivo y el resto de archivos por nombre), imitando el tono de los últimos commits. Lo redacta un modelo local: es un borrador que hay que revisar. No hace ningún commit. Necesita SemanticaActiva=1 y un modelo de chat.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo (su raíz debe estar en un repositorio git).')], ['root'])));
  ALista.AddElement(Herramienta('ask_code',
    Tr('Responde una pregunta en lenguaje natural sobre el código indexado, con un modelo local (Ollama) y citando ' +
    'los fragmentos en los que se basa. Necesita SemanticaActiva=1 y embeddings generados; puede tardar. Úsala cuando quieras una respuesta redactada; si solo necesitas los fragmentos, usa buscar_por_intencion.'),
    Esquema([
      'question|string|' + Tr('Pregunta sobre el código.'),
      'root|string|' + Tr('Nombre de la raíz (trabajo). Opcional.'),
      'folder|string|' + Tr('Limitar a esta carpeta. Opcional.')], ['question'])));
end;

function DespacharIa(const ANombre: string; AArgumentos: TJSONObject): TJSONObject;
begin
  Result := nil;
  if ANombre = 'ask_code' then
    Result := HerramientaPreguntar(AArgumentos)
  else if ANombre = 'buscar_por_intencion' then
    Result := HerramientaBuscarPorIntencion(AArgumentos)
  else if ANombre = 'mensaje_de_commit' then
    Result := HerramientaMensajeDeCommit(AArgumentos)
end;

initialization
  TRegistroMcp.Registrar(RegistrarHerramientasIa, DespacharIa);

end.
