// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Mcp.Basico;

// Las herramientas MCP del grupo básico: buscar, usos, dependencias, impacto, camino, leer un archivo o una rutina, la ficha
// de una unidad, las notas, reindexar y controlar un trabajo, compactar la base, buscar por firma, el estado del índice y
// los resultados pendientes. Aquí está lo que hacen; su anuncio (ListaHerramientas) y su despacho (LlamarHerramienta) están
// en MiGuguel.Web.Mcp, con el protocolo. Se separó de allí, que pasaba de 2800 líneas.

interface

uses
  System.JSON;

function HerramientaBuscar(AArgumentos: TJSONObject): TJSONObject;
function HerramientaImpacto(AArgumentos: TJSONObject): TJSONObject;
function HerramientaCamino(AArgumentos: TJSONObject): TJSONObject;
/// <summary>El resultado guardado de una llamada que pasó del límite de tiempo (TResultadosPendientes).</summary>
function HerramientaResultadoPendiente(AArgumentos: TJSONObject): TJSONObject;
function HerramientaEstadoIndice(AArgumentos: TJSONObject): TJSONObject;
function HerramientaUsos(AArgumentos: TJSONObject): TJSONObject;
function HerramientaDependencias(AArgumentos: TJSONObject): TJSONObject;
function HerramientaLeerArchivo(AArgumentos: TJSONObject): TJSONObject;
function HerramientaLeerRutina(AArgumentos: TJSONObject): TJSONObject;
function HerramientaFichaUnidad(AArgumentos: TJSONObject): TJSONObject;
function HerramientaNotasCodigo(AArgumentos: TJSONObject): TJSONObject;
function HerramientaReindexar(AArgumentos: TJSONObject): TJSONObject;
function HerramientaControlarTrabajo(AArgumentos: TJSONObject): TJSONObject;
function HerramientaCompactarBase(AArgumentos: TJSONObject): TJSONObject;
function HerramientaBuscarFirma(AArgumentos: TJSONObject): TJSONObject;

implementation

uses
  MiGuguel.Datos.Errores,
  MiGuguel.Nucleo.Avance,
  MiGuguel.Nucleo.Registro,
  MiGuguel.Nucleo.Perfil,
  MiGuguel.Web.Mcp.Trazado,
  MiGuguel.Web.Mcp.Comun,
  System.Classes,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.IOUtils,
  System.Math,
  System.StrUtils,
  System.SyncObjs,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Firmas,
  MiGuguel.Datos.Mantenimiento,
  MiGuguel.Aplicacion.Bases,
  MiGuguel.Busqueda.Lectura,
  MiGuguel.Indexador.Gestor,
  MiGuguel.Busqueda.Grafo,
  MiGuguel.Busqueda.Asistencia,
  MiGuguel.Datos.Ambito,
  MiGuguel.Busqueda.Vision,
  MiGuguel.Busqueda.Consulta,
  MiGuguel.Datos.UsoMcp,
  MiGuguel.Datos.AuditoriaMcp,
  MiGuguel.Nucleo.Redaccion,
  MiGuguel.Nucleo.Herramientas,
  MiGuguel.Nucleo.ErroresMcp,
  MiGuguel.Nucleo.ResultadosPendientes,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.PerfilesTrabajo,
  System.Diagnostics,
  MiGuguel.Nucleo.Modulos,
  MiGuguel.Busqueda.Dependencias,
  MiGuguel.Busqueda.Impacto,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Notas,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Datos.Vaciado,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Semantica.Buscador,
  MiGuguel.Semantica.Interfaces,
  MiGuguel.Semantica.Ollama;

/// <summary>
/// Error si el argumento root nombra un trabajo que no existe; nil si no hay root o existe. Sin esto, un root mal escrito
/// filtraba por un trabajo inexistente y la herramienta decía «no hay usos»: el agente lo tomaba por código muerto.
/// </summary>
function RaizInexistente(AArgumentos: TJSONObject): TJSONObject;
var
  LRaiz: string;
  LTrabajo: TTrabajo;
begin
  Result := nil;
  LRaiz := ArgumentoTexto(AArgumentos, 'root');
  if (LRaiz <> '') and not TrabajoPorNombre(LRaiz, LTrabajo) then
    Result := ResultadoTexto(TrF('No hay ningún trabajo llamado «%s». estado_indice lista los trabajos.', [LRaiz]), True);
end;

/// <summary>Líneas de un resultado como array {linea, texto, rutina}, para structuredContent.</summary>
function LineasJson(const ALineas: TArray<TLineaEncontrada>): TJSONArray;
var
  LLinea: TLineaEncontrada;
  LObjeto: TJSONObject;
begin
  Result := TJSONArray.Create;
  for LLinea in ALineas do
  begin
    LObjeto := TJSONObject.Create;
    LObjeto.AddPair('linea', TJSONNumber.Create(LLinea.Numero));
    LObjeto.AddPair('texto', Trim(LLinea.Texto));
    LObjeto.AddPair('rutina', LLinea.Contexto);
    Result.AddElement(LObjeto);
  end;
end;

function HerramientaBuscar(AArgumentos: TJSONObject): TJSONObject;
var
  LItems: TJSONArray;
  LItem: TJSONObject;
  LQuery, LModo: string;
  LConsulta: TConsulta;
  LArchivos, LPagina: TArray<TArchivoEncontrado>;
  LCarpetas: TArray<TCarpetaEncontrada>;
  LSemanticos: TArray<TResultadoSemantico>;
  LBuscador: IBuscadorSemantico;
  LAmbito: TAmbitoBusqueda;
  LSalida: TStringBuilder;
  LTotal, LLimite, LNumero: Integer;
  LArchivo: TArchivoEncontrado;
  LCarpeta: TCarpetaEncontrada;
  LFuente: TResultadoSemantico;
  LSimbolos: TArray<TSimboloEncontrado>;
  LSimbolo: TSimboloEncontrado;

  /// <summary>structuredContent de la búsqueda con lo acumulado en LItems (que pasa a ser suyo).</summary>
  function Estructura(const AModoSalida: string; ATotalSalida: Integer): TJSONObject;
  begin
    Result := TJSONObject.Create;
    Result.AddPair('modo', AModoSalida);
    Result.AddPair('total', TJSONNumber.Create(ATotalSalida));
    Result.AddPair('mostrados', TJSONNumber.Create(LItems.Count));
    Result.AddPair('resultados', LItems);
    LItems := nil;
  end;

begin
  LQuery := ArgumentoTexto(AArgumentos, 'query');
  if LQuery = '' then
    Exit(ResultadoTexto(Tr('Falta el argumento «query».'), True));
  Result := RaizInexistente(AArgumentos);
  if Result <> nil then
    Exit;
  LModo := LowerCase(ArgumentoTexto(AArgumentos, 'mode'));
  LLimite := ArgumentoEntero(AArgumentos, 'limit', 10);
  LItems := TJSONArray.Create;

  LConsulta := TParserConsulta.Analizar(LQuery);
  LConsulta.AplicarAmbito(ArgumentoTexto(AArgumentos, 'root'), ArgumentoTexto(AArgumentos, 'folder'));
  LSalida := TStringBuilder.Create;
  try
    // Solo «sym:» y/o «tipo:», sin texto libre: el modo contenido busca texto y no daría nada. Se listan los símbolos que
    // cumplen los dos filtros a la vez, con su tipo y su línea (mode=archivos sigue dando solo los archivos).
    if TBuscador.SoloSimbolos(LConsulta) and ((LModo = '') or (LModo = 'contenido')) then
    begin
      LSimbolos := TBuscador.Simbolos(LConsulta, 1, LLimite, LTotal);
      if Length(LSimbolos) = 0 then
        Exit(ConEstructura(ResultadoTexto(TrF('Sin símbolos para «%s». Los tipos son unit, clase, record, ' +
            'interfaz, procedure, function, constructor, destructor, property, const y type.', [LQuery]), False),
          Estructura('simbolos', 0)));
      if LTotal > Length(LSimbolos) then
        LSalida.Append(TrF('%d símbolos (los %d primeros por nombre; sube limit o afina sym:)', [LTotal,
          Length(LSimbolos)]))
      else
        LSalida.Append(TrF('%d símbolos', [LTotal]));
      LSalida.AppendLine(':');
      for LSimbolo in LSimbolos do
      begin
        LSalida.Append(LSimbolo.Ruta).Append(':').Append(LSimbolo.Linea).Append(' · ').Append(LSimbolo.Tipo).Append(' ')
          .Append(LSimbolo.Nombre);
        if (LSimbolo.Firma <> '') and not SameText(LSimbolo.Firma, LSimbolo.Nombre) then
          LSalida.Append(' — ').Append(LSimbolo.Firma);
        LSalida.AppendLine;
        LItem := TJSONObject.Create;
        LItem.AddPair('ruta', LSimbolo.Ruta);
        LItem.AddPair('linea', TJSONNumber.Create(LSimbolo.Linea));
        LItem.AddPair('tipo', LSimbolo.Tipo);
        LItem.AddPair('nombre', LSimbolo.Nombre);
        LItem.AddPair('firma', LSimbolo.Firma);
        LItems.AddElement(LItem);
      end;
      Exit(ConEstructura(ResultadoTexto(LSalida.ToString, False), Estructura('simbolos', LTotal)));
    end;
    if (LModo = '') or (LModo = 'contenido') then
    begin
      // Las páginas del buscador son de TamanoPagina resultados: se piden las que hagan falta para el límite.
      LNumero := 1;
      LArchivos := nil;
      repeat
        LPagina := TBuscador.Contenido(LConsulta, LNumero, LTotal);
        LArchivos := UnirPaginas(LArchivos, LPagina);
        Inc(LNumero);
      until (Integer(Length(LArchivos)) >= LLimite) or (Length(LPagina) = 0) or
        (Integer(Length(LArchivos)) >= LTotal);
      if Integer(Length(LArchivos)) > LLimite then
        SetLength(LArchivos, LLimite);
      if Length(LArchivos) = 0 then
        Exit(ConEstructura(ResultadoTexto(TrF('Sin resultados para «%s».', [LQuery]), False), Estructura('contenido', 0)));
      LSalida.AppendLine(TrF('%d archivos con coincidencias:', [LTotal])).Append(FormatearArchivos(LArchivos));
      for LArchivo in LArchivos do
      begin
        LItem := TJSONObject.Create;
        LItem.AddPair('ruta', LArchivo.Ruta);
        LItem.AddPair('lineas', LineasJson(LArchivo.Lineas));
        LItems.AddElement(LItem);
      end;
      LModo := 'contenido';
    end
    else if LModo = 'archivos' then
    begin
      LArchivos := TBuscador.Archivos(LConsulta, 1, LTotal);
      if Length(LArchivos) = 0 then
        Exit(ConEstructura(ResultadoTexto(TrF('Sin archivos para «%s».', [LQuery]), False), Estructura('archivos', 0)));
      LSalida.Append(LTotal).AppendLine(' archivos:');
      for LArchivo in LArchivos do
      begin
        LSalida.AppendLine(LArchivo.Ruta);
        LItem := TJSONObject.Create;
        LItem.AddPair('ruta', LArchivo.Ruta);
        LItems.AddElement(LItem);
      end;
    end
    else if LModo = 'carpetas' then
    begin
      LCarpetas := TBuscador.Carpetas(LConsulta, 1, LTotal);
      if Length(LCarpetas) = 0 then
        Exit(ConEstructura(ResultadoTexto(TrF('Sin carpetas para «%s».', [LQuery]), False), Estructura('carpetas', 0)));
      LSalida.Append(LTotal).AppendLine(' carpetas:');
      for LCarpeta in LCarpetas do
      begin
        LSalida.AppendLine(LCarpeta.Ruta);
        LItem := TJSONObject.Create;
        LItem.AddPair('ruta', LCarpeta.Ruta);
        LItems.AddElement(LItem);
      end;
    end
    else if LModo = 'semantica' then
    begin
      if not SemanticaDisponible then
        Exit(ResultadoTexto(Tr('La búsqueda semántica está desactivada (SemanticaActiva=0 en MiGuguel.ini).'), True));
      LAmbito.Raiz := ArgumentoTexto(AArgumentos, 'root');
      LAmbito.Dentro := ArgumentoTexto(AArgumentos, 'folder');
      LBuscador := TBuscadorSemantico.Create(TAplicacion.Proveedor);
      LSemanticos := LBuscador.Buscar(LQuery, LAmbito, 0, LLimite, LTotal);
      if Length(LSemanticos) = 0 then
        Exit(ConEstructura(ResultadoTexto(Tr('No hay fragmentos parecidos.'), False), Estructura('semantica', 0)));
      for LFuente in LSemanticos do
      begin
        LItem := TJSONObject.Create;
        LItem.AddPair('ruta', LFuente.Ruta);
        LItem.AddPair('linea', TJSONNumber.Create(LFuente.LineaInicio));
        LItem.AddPair('linea_fin', TJSONNumber.Create(LFuente.LineaFin));
        LItem.AddPair('simbolo', LFuente.Simbolo);
        LItems.AddElement(LItem);
        LSalida.Append(LFuente.Ruta).Append(':').Append(LFuente.LineaInicio).Append('-').Append(LFuente.LineaFin);
        if LFuente.Simbolo <> '' then
          LSalida.Append('   (en ').Append(LFuente.Simbolo).Append(')');
        LSalida.AppendLine.AppendLine(LFuente.Texto).AppendLine;
      end;
    end
    else
      Exit(ResultadoTexto(TrF('Modo desconocido «%s». Usa contenido, archivos, carpetas o semantica.', [LModo]), True));
    if LModo = '' then
      LModo := 'contenido';
    Result := ConEstructura(ResultadoTexto(LSalida.ToString, False), Estructura(LModo, LTotal));
  finally
    LItems.Free;
    LSalida.Free;
  end;
end;

function HerramientaImpacto(AArgumentos: TJSONObject): TJSONObject;
var
  LImpacto: TImpacto;
  LTexto: TStringBuilder;
  LRuta: string;
begin
  if ArgumentoTexto(AArgumentos, 'name') = '' then
    Exit(ResultadoTexto(Tr('Falta el argumento «name».'), True));
  LImpacto := TAnalisisImpacto.Calcular(ArgumentoTexto(AArgumentos, 'name'));
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('Identificador: %s', [ArgumentoTexto(AArgumentos, 'name')]));
    LTexto.AppendLine('Riesgo: ' + LImpacto.Riesgo);
    LTexto.AppendLine(LImpacto.Motivo);
    LTexto.AppendLine('Definiciones: ' + IntToStr(LImpacto.Definiciones));
    LTexto.AppendLine(TrF('Archivos de código que lo usan: %d', [LImpacto.UsosCodigo]));
    LTexto.AppendLine(TrF('Archivos de tests que lo usan: %d', [LImpacto.UsosTests]));
    for LRuta in LImpacto.EjemplosCodigo do
      LTexto.AppendLine('  - ' + LRuta);
    if Length(LImpacto.Proyectos) = 0 then
      LTexto.AppendLine(Tr('Proyectos que la compilan: ninguno indexado (o no está registrada en un .dpr o ' +
          '.dproj indexado).'))
    else
    begin
      LTexto.AppendLine(Tr('Proyectos que la compilan:'));
      for LRuta in LImpacto.Proyectos do
        LTexto.AppendLine('  - ' + LRuta);
    end;
    LTexto.AppendLine(Tr('Aviso: los usos se buscan por nombre; dos símbolos con el mismo nombre en unidades ' +
        'distintas se cuentan juntos.'));
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;

function HerramientaCamino(AArgumentos: TJSONObject): TJSONObject;
var
  LDesde, LHasta, LRaiz, LUnidad: string;
  LGrafo: TGrafoUnidades;
  LCamino: TArray<string>;
  LEstructura: TJSONObject;
  LUnidades: TJSONArray;
begin
  LDesde := ArgumentoTexto(AArgumentos, 'from');
  LHasta := ArgumentoTexto(AArgumentos, 'to');
  LRaiz := ArgumentoTexto(AArgumentos, 'root');
  if (LDesde = '') or (LHasta = '') then
    Exit(ResultadoTexto(Tr('Faltan los argumentos «from» y «to».'), True));

  LGrafo := TGrafoUnidades.Cargar(LRaiz);
  try
    LCamino := LGrafo.CaminoMasCorto(LDesde, LHasta);
    LEstructura := TJSONObject.Create;
    LEstructura.AddPair('desde', LDesde);
    LEstructura.AddPair('hasta', LHasta);
    LEstructura.AddPair('existe', TJSONBool.Create(Length(LCamino) > 0));
    LEstructura.AddPair('saltos', TJSONNumber.Create(Max(0, Integer(Length(LCamino)) - 1)));
    LUnidades := TJSONArray.Create;
    for LUnidad in LCamino do
      LUnidades.Add(LUnidad);
    LEstructura.AddPair('camino', LUnidades);
    if Length(LCamino) = 0 then
      Exit(ConEstructura(ResultadoTexto(TrF('No hay camino de dependencias de %s a %s. Puede que alguna unidad ' +
          'no esté indexada o que no dependan una de la otra.', [LDesde, LHasta]), False), LEstructura));
    Result := ConEstructura(ResultadoTexto(TrF('Camino de %d saltos: %s', [Integer(Length(LCamino)) - 1,
      string.Join(' → ', LCamino)]), False), LEstructura);
  finally
    LGrafo.Free;
  end;
end;

/// <summary>Estado de un trabajo tal como está ahora en la base, para decirlo en las respuestas.</summary>
function EstadoActualDe(AId: Integer): string;
begin
  Result := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, AId).Estado;
end;

/// <summary>
/// Segundos que el cliente pide esperar (argumento esperar), de 0 a 50. Queda por debajo del límite de tiempo de una
/// herramienta (McpTiempoMaximoSeg) para que la espera no la corte ese límite.
/// </summary>
function SegundosDeEspera(AArgumentos: TJSONObject): Integer;
var
  LTope: Integer;
begin
  LTope := 50;
  if (TAplicacion.Configuracion <> nil) and (TAplicacion.Configuracion.McpTiempoMaximoSeg > 0) and
    (TAplicacion.Configuracion.McpTiempoMaximoSeg - 5 < LTope) then
    LTope := Max(0, TAplicacion.Configuracion.McpTiempoMaximoSeg - 5);
  if ArgumentoTexto(AArgumentos, 'esperar') <> '' then
    Result := StrToIntDef(ArgumentoTexto(AArgumentos, 'esperar'), 0)
  else
    Result := ArgumentoEnteroEntre(AArgumentos, 'esperar', 0, 0, 50);
  Result := Max(0, Min(Result, LTope));
end;

/// <summary>
/// Espera hasta ASegundos a que el trabajo AId no esté activo ni en cola (con AId = 0, a que no quede ninguno). True si
/// terminó antes del plazo. Un trabajo pausado cuenta como activo.
/// </summary>
function EsperarIndexacion(AId, ASegundos: Integer): Boolean;
var
  LFin: TDateTime;

  function EnReposo: Boolean;
  begin
    if TAplicacion.Gestor = nil then
      Exit(True);
    if AId > 0 then
      Result := not (TAplicacion.Gestor.EstaActivo(AId) or TAplicacion.Gestor.EnCola(AId))
    else
      Result := TAplicacion.Gestor.Carga = 0;
  end;

begin
  LFin := Now + ASegundos / 86400;
  while (not EnReposo) and (Now < LFin) do
    TThread.Sleep(300);
  Result := EnReposo;
end;

/// <summary>El resultado guardado de una llamada que pasó del límite de tiempo (TResultadosPendientes).</summary>
function HerramientaResultadoPendiente(AArgumentos: TJSONObject): TJSONObject;
var
  LId, LSegundos: Integer;
  LHerramienta, LJson: string;
  LValor: TJSONValue;
  LContenido: TJSONValue;
  LBloque: TJSONObject;
begin
  // No es un recuento: ArgumentoEntero lo recortaría a MaximoResultadosMcp y daría el resultado de otra llamada.
  LId := ArgumentoEnteroEntre(AArgumentos, 'id', 0, 0, MaxInt);
  if LId <= 0 then
    Exit(ResultadoTexto(Tr('Falta el argumento «id»: el que dio la respuesta de tiempo agotado.'), True));
  case TResultadosPendientes.Consultar(LId, LHerramienta, LJson, LSegundos) of
    epEnMarcha:
      Exit(ResultadoTexto(TrF('«%s» (id %d) sigue en marcha: lleva %d s. Vuelve a preguntar más tarde.',
        [LHerramienta, LId, LSegundos]), False));
    epTerminado:
      begin
        LValor := TJSONObject.ParseJSONValue(LJson);
        if not (LValor is TJSONObject) then
        begin
          LValor.Free;
          Exit(ResultadoTexto(TrF('El resultado guardado de «%s» no se pudo leer.', [LHerramienta]), True));
        end;
        Result := TJSONObject(LValor);
        // Una línea al final para que se sepa de qué llamada es.
        LContenido := Result.GetValue('content');
        if LContenido is TJSONArray then
        begin
          LBloque := TJSONObject.Create;
          LBloque.AddPair('type', 'text');
          LBloque.AddPair('text', TrF('(Resultado de «%s», id %d, que tardó %d s.)', [LHerramienta, LId, LSegundos]));
          TJSONArray(LContenido).AddElement(LBloque);
        end;
      end;
  else
    Result := ResultadoTexto(TrF('No hay ningún resultado pendiente con id %d: ya se entregó, caducó (se guardan ' +
        '%d min) o el servidor se reinició.', [LId, TResultadosPendientes.MinutosDeVida]), True);
  end;
end;

function HerramientaEstadoIndice(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LId, LEspera: Integer;
  LTexto: string;
begin
  LId := 0;
  if ArgumentoTexto(AArgumentos, 'root') <> '' then
  begin
    Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
    if Result <> nil then
      Exit;
    LId := LTrabajo.Id;
  end;
  LTexto := '';
  LEspera := SegundosDeEspera(AArgumentos);
  if LEspera > 0 then
    if EsperarIndexacion(LId, LEspera) then
      LTexto := Tr('La indexación ha terminado.') + sLineBreak
    else
      LTexto := TrF('Tras esperar %d s la indexación sigue en marcha.', [LEspera]) + sLineBreak;
  Result := ResultadoTexto(LTexto + TVision.EstadoIndice, False);
end;

/// <summary>Tipo de uso según el archivo: test (carpeta tests o nombre con .Tests.), formulario (.dfm/.fmx) o código.</summary>
function TipoDeUso(const ARuta: string): string;
var
  LMinusculas: string;
begin
  LMinusculas := LowerCase(ARuta);
  if (Pos('\tests\', LMinusculas) > 0) or (Pos('.tests.', LowerCase(ExtractFileName(ARuta))) > 0) then
    Result := 'test'
  else if (LowerCase(ExtractFileExt(ARuta)) = '.dfm') or (LowerCase(ExtractFileExt(ARuta)) = '.fmx') then
    Result := 'formulario'
  else
    Result := 'código';
end;

/// <summary>
/// Añade a AEstructura la lista «archivos» de una página de usos y devuelve su texto, archivo por archivo con su tipo de uso
/// (código, test o formulario). En AResumen deja la cuenta por tipo, que dice si es solo una página.
/// </summary>
function ListadoUsos(const AArchivos: TArray<TArchivoEncontrado>; ATotal, ADesde, ALimite: Integer; AEstructura: TJSONObject;
  out AResumen: string): string;
var
  LArchivo: TArchivoEncontrado;
  LLinea: TLineaEncontrada;
  LTexto: TStringBuilder;
  LListaJson, LLineasJson: TJSONArray;
  LArchivoJson, LLineaJson: TJSONObject;
  LTipo, LCuenta: string;
  LCodigo, LTests, LFormularios: Integer;
begin
  LCodigo := 0;
  LTests := 0;
  LFormularios := 0;
  LListaJson := TJSONArray.Create;
  AEstructura.AddPair('archivos', LListaJson);
  LTexto := TStringBuilder.Create;
  try
    for LArchivo in AArchivos do
    begin
      LTipo := TipoDeUso(LArchivo.Ruta);
      LArchivoJson := TJSONObject.Create;
      LArchivoJson.AddPair('ruta', LArchivo.Ruta);
      LArchivoJson.AddPair('tipo', LTipo);
      LLineasJson := TJSONArray.Create;
      for LLinea in LArchivo.Lineas do
      begin
        LLineaJson := TJSONObject.Create;
        LLineaJson.AddPair('linea', TJSONNumber.Create(LLinea.Numero));
        LLineaJson.AddPair('texto', Trim(LLinea.Texto));
        LLineaJson.AddPair('rutina', LLinea.Contexto);
        LLineasJson.AddElement(LLineaJson);
      end;
      LArchivoJson.AddPair('lineas', LLineasJson);
      LListaJson.AddElement(LArchivoJson);
      if LTipo = 'test' then
        Inc(LTests)
      else if LTipo = 'formulario' then
        Inc(LFormularios)
      else
        Inc(LCodigo);
      LTexto.Append('[').Append(LTipo).Append('] ')
        .Append(FormatearArchivos(TArray<TArchivoEncontrado>.Create(LArchivo)));
    end;
    // Los tipos se cuentan sobre los archivos mostrados: si no son todos, se dice, para que no parezca el total.
    LCuenta := TrF('%d código, %d tests, %d formularios.', [LCodigo, LTests, LFormularios]);
    if (ADesde > 0) or (Length(AArchivos) < ATotal) then
    begin
      if ADesde + Length(AArchivos) < ATotal then
        AResumen := TrF('En los %d mostrados (limit=%d, offset=%d; para seguir, offset=%d): %s', [Length(AArchivos),
          ALimite, ADesde, ADesde + Length(AArchivos), LCuenta])
      else
        AResumen := TrF('En los %d mostrados (limit=%d, offset=%d): %s', [Length(AArchivos), ALimite, ADesde, LCuenta]);
    end
    else
      AResumen := TrF('Por tipo: %s', [LCuenta]);
    Result := LTexto.ToString;
  finally
    LTexto.Free;
  end;
end;

/// <summary>La respuesta de find_usages con los usos que dio pastree, por identidad resuelta: una página, más lo sin resolver.</summary>
function RespuestaUsosPastree(const ANombre: string; const AUsos: TUsosExternos; ADesde, ALimite: Integer): TJSONObject;
var
  LEstructura, LObjeto: TJSONObject;
  LSinResolverJson: TJSONArray;
  LPagina: TArray<TArchivoEncontrado>;
  LUso: TUsoSinResolver;
  LTexto: TStringBuilder;
  LTotal: Integer;
  LResumen, LListado: string;
begin
  LTotal := Integer(Length(AUsos.Archivos));
  LPagina := Copy(AUsos.Archivos, Min(ADesde, LTotal), ALimite);
  LTexto := TStringBuilder.Create;
  LEstructura := TJSONObject.Create;
  try
    LEstructura.AddPair('nombre', ANombre);
    LEstructura.AddPair('motor', 'pastree');
    LEstructura.AddPair('declaracion', AUsos.Declaracion);
    LEstructura.AddPair('total_archivos', TJSONNumber.Create(LTotal));
    LEstructura.AddPair('mostrados', TJSONNumber.Create(Length(LPagina)));
    LEstructura.AddPair('offset', TJSONNumber.Create(ADesde));
    LListado := ListadoUsos(LPagina, LTotal, ADesde, ALimite, LEstructura, LResumen);
    LTexto.AppendLine(TrF('%d archivos usan «%s», según pastree: por identidad resuelta, sin homónimos, ' +
        'comentarios ni cadenas (motor=nativo para el índice de MiGuguel).', [LTotal, ANombre]));
    LTexto.AppendLine(TrF('Declarado: %s', [AUsos.Declaracion]));
    if LTotal = 0 then
      LTexto.AppendLine(Tr('Ninguna referencia resuelta.'))
    else if Length(LPagina) = 0 then
      LTexto.AppendLine(TrF('No quedan usos desde offset=%d.', [ADesde]))
    else
      LTexto.AppendLine(LResumen).Append(LListado);
    LSinResolverJson := TJSONArray.Create;
    LEstructura.AddPair('sin_resolver', LSinResolverJson);
    if Length(AUsos.SinResolver) > 0 then
    begin
      LTexto.AppendLine.AppendLine(TrF('Sin resolver (la palabra en %d líneas de archivos que el proyecto no ' +
          'compila; pueden ser homónimos o comentarios):', [Length(AUsos.SinResolver)]));
      for LUso in AUsos.SinResolver do
      begin
        LObjeto := TJSONObject.Create;
        LObjeto.AddPair('ruta', LUso.Ruta);
        LObjeto.AddPair('linea', TJSONNumber.Create(LUso.Linea));
        LObjeto.AddPair('texto', LUso.Texto);
        LSinResolverJson.AddElement(LObjeto);
        LTexto.AppendLine('  ' + LUso.Ruta + ':' + IntToStr(LUso.Linea) + '  ' + LUso.Texto);
      end;
    end;
    if AUsos.Notas <> '' then
      LTexto.AppendLine.AppendLine(TrF('pastree dice: %s', [AUsos.Notas]));
    Result := ConEstructura(ResultadoTexto(TrimRight(LTexto.ToString), False), LEstructura);
    LEstructura := nil;
  finally
    LEstructura.Free;
    LTexto.Free;
  end;
end;

/// <summary>find_usages con motor=pastree sin confirmar=1: lo que se lanzaría, sin usos (vista_previa=true).</summary>
function VistaPreviaUsosPastree(const ANombre, ATexto: string): TJSONObject;
var
  LEstructura: TJSONObject;
begin
  LEstructura := TJSONObject.Create;
  LEstructura.AddPair('nombre', ANombre);
  LEstructura.AddPair('motor', 'pastree');
  LEstructura.AddPair('vista_previa', TJSONBool.Create(True));
  LEstructura.AddPair('total_archivos', TJSONNumber.Create(0));
  LEstructura.AddPair('mostrados', TJSONNumber.Create(0));
  LEstructura.AddPair('archivos', TJSONArray.Create);
  Result := ConEstructura(ResultadoTexto(ATexto, False), LEstructura);
end;

function HerramientaUsos(AArgumentos: TJSONObject): TJSONObject;
var
  LNombre, LMotor, LRaiz, LCarpeta: string;
  LConfirmado: Boolean;
  LExternos: TUsosExternos;
  LConsulta: TConsulta;
  LArchivos, LPagina: TArray<TArchivoEncontrado>;
  LTotal, LLimite, LNumero, LDesde: Integer;
  LTotalSinClase: Integer;
  LClase, LMetodo, LNota, LResumen, LListado: string;
  LEstructura: TJSONObject;
begin
  LNombre := ArgumentoTexto(AArgumentos, 'name');
  if LNombre = '' then
    Exit(ResultadoTexto(Tr('Falta el argumento «name».'), True));
  Result := RaizInexistente(AArgumentos);
  if Result <> nil then
    Exit;
  LLimite := ArgumentoEntero(AArgumentos, 'limit', 10);
  LDesde := ArgumentoEnteroEntre(AArgumentos, 'offset', 0, 0, 1000000);

  // motor: nativo (por defecto) es el índice de MiGuguel; pastree, el plugin, solo si se pide, con confirmar=1 y si está
  // encendido y su ejecutable existe. Así find_usages no depende de pastree: sin él, o compilado sin él, responde el índice.
  LMotor := LowerCase(Trim(ArgumentoTexto(AArgumentos, 'motor')));
  if LMotor = '' then
    LMotor := 'nativo';
  if not MatchStr(LMotor, ['nativo', 'pastree']) then
    Exit(ResultadoTexto(Tr('motor debe ser nativo (por defecto, el índice de MiGuguel) o pastree.'), True));
  LRaiz := Trim(ArgumentoTexto(AArgumentos, 'root'));
  LCarpeta := Trim(ArgumentoTexto(AArgumentos, 'folder'));
  if LMotor = 'pastree' then
  begin
    if not TRegistroMcp.HayMotorUsos then
      Exit(ResultadoTexto(Tr('Este MiGuguel se compiló sin el plugin pastree (SIN_PASTREE): usa motor=nativo.'), True));
    if LRaiz = '' then
      Exit(ResultadoTexto(Tr('motor=pastree necesita root: el trabajo cuyo proyecto analiza pastree.'), True));
    if LCarpeta <> '' then
      Exit(ResultadoTexto(Tr('folder solo vale con motor=nativo: pastree analiza el proyecto entero.'), True));
    LConfirmado := ArgumentoTexto(AArgumentos, 'confirmar') = '1';
    LExternos := TRegistroMcp.UsosExternos(LRaiz, LNombre, LConfirmado);
    if not LExternos.Disponible then
      Exit(ResultadoTexto(TrF('pastree no se puede usar: %s Sin pastree, motor=nativo.', [LExternos.Motivo]), True));
    if not LConfirmado then
      Exit(VistaPreviaUsosPastree(LNombre, TrF('Vista previa, no se ha lanzado nada. %s', [LExternos.Motivo])));
    if not LExternos.Correcto then
      Exit(ResultadoTexto(TrF('pastree no dio los usos de «%s»: %s', [LNombre, LExternos.Motivo]), True));
    Exit(RespuestaUsosPastree(LNombre, LExternos, LDesde, LLimite));
  end;

  LConsulta := TParserConsulta.Analizar('');
  LConsulta.AplicarAmbito(LRaiz, LCarpeta);
  // Con la clase delante, TBuscador.Usos filtra por ella: se dice, con lo que daría el nombre suelto, para que el agente
  // sepa que hay más y por qué no salen.
  LClase := TBuscador.ClaseDeUso(LNombre);
  LNota := '';
  LTotalSinClase := 0;
  if LClase <> '' then
  begin
    LMetodo := Trim(Copy(LNombre, LastDelimiter('.', LNombre) + 1, MaxInt));
    LTotalSinClase := TBuscador.ContarUsos(LMetodo, LConsulta, True);
    LNota := sLineBreak +
      TrF('Solo los archivos que nombran también «%s»: %d usan «%s» si se cuentan los de cualquier clase. ' +
        'Puede faltar un uso a través de una variable cuyo tipo se declara en otro archivo o de una clase hija: ' +
        'para verlos todos, name=%s (con los homónimos).', [LClase, LTotalSinClase, LMetodo, LMetodo]);
  end;

  // Solo usos: sin las líneas donde se declara (el forward, la del tipo, la implementación), como dice la respuesta. Un
  // manejador enganchado en un .dfm o .fmx sí sale: el enganche es un uso.
  LNumero := 1;
  LArchivos := nil;
  repeat
    LPagina := TBuscador.Usos(LNombre, LConsulta, LNumero, LTotal, 0, True);
    LArchivos := UnirPaginas(LArchivos, LPagina);
    Inc(LNumero);
  until (Integer(Length(LArchivos)) >= LDesde + LLimite) or (Length(LPagina) = 0) or
    (Integer(Length(LArchivos)) >= LTotal);
  // offset: se descartan los primeros archivos y se corta en limit.
  if LDesde > 0 then
    Delete(LArchivos, 0, LDesde);
  if Integer(Length(LArchivos)) > LLimite then
    SetLength(LArchivos, LLimite);
  LEstructura := TJSONObject.Create;
  try
    LEstructura.AddPair('nombre', LNombre);
    LEstructura.AddPair('motor', 'nativo');
    LEstructura.AddPair('total_archivos', TJSONNumber.Create(LTotal));
    LEstructura.AddPair('mostrados', TJSONNumber.Create(Length(LArchivos)));
    LEstructura.AddPair('offset', TJSONNumber.Create(LDesde));
    if LClase <> '' then
    begin
      LEstructura.AddPair('filtro_clase', LClase);
      LEstructura.AddPair('total_sin_filtro', TJSONNumber.Create(LTotalSinClase));
    end;
    LListado := ListadoUsos(LArchivos, LTotal, LDesde, LLimite, LEstructura, LResumen);
    if (Length(LArchivos) = 0) and (LDesde > 0) then
      Result := ResultadoTexto(TrF('No quedan usos de «%s» desde offset=%d (total_archivos=%d).%s', [LNombre, LDesde,
        LTotal, LNota]), False)
    else if Length(LArchivos) = 0 then
      Result := ResultadoTexto(TrF('No hay usos de «%s» fuera de sus declaraciones. Si el trabajo se indexó con ' +
          'una versión anterior, reindexa para completar las referencias.%s', [LNombre, LNota]), False)
    else
      Result := ResultadoTexto(TrF('%d archivos usan «%s» (solo usos: las declaraciones no cuentan).%s', [LTotal,
        LNombre, LNota]) + sLineBreak + LResumen + sLineBreak + LListado, False);
    Result := ConEstructura(Result, LEstructura);
    LEstructura := nil;
  finally
    LEstructura.Free;
  end;
end;

/// <summary>Relaciones de unidad como array JSON {unidad, seccion}, para structuredContent.</summary>
function RelacionesJson(const ARelaciones: TArray<TRelacionUnidad>): TJSONArray;
var
  LRelacion: TRelacionUnidad;
  LObjeto: TJSONObject;
begin
  Result := TJSONArray.Create;
  for LRelacion in ARelaciones do
  begin
    LObjeto := TJSONObject.Create;
    LObjeto.AddPair('unidad', LRelacion.Nombre);
    LObjeto.AddPair('seccion', LRelacion.Seccion);
    Result.AddElement(LObjeto);
  end;
end;

function HerramientaDependencias(AArgumentos: TJSONObject): TJSONObject;
var
  LUnidad, LRaiz, LTexto, LMutua: string;
  LUsa, LUsadaPor: TArray<TRelacionUnidad>;
  LMutuas: TArray<string>;
  LEstructura: TJSONObject;
  LCirculares: TJSONArray;
begin
  LUnidad := ArgumentoTexto(AArgumentos, 'unit');
  if LUnidad = '' then
    Exit(ResultadoTexto(Tr('Falta el argumento «unit».'), True));
  LRaiz := ArgumentoTexto(AArgumentos, 'root');
  LUsa := TDependencias.Usa(LUnidad, LRaiz);
  LUsadaPor := TDependencias.UsadaPor(LUnidad, LRaiz);
  LMutuas := TDependencias.Mutuas(LUsa, LUsadaPor);
  LEstructura := TJSONObject.Create;
  LEstructura.AddPair('unidad', LUnidad);
  LEstructura.AddPair('usa', RelacionesJson(LUsa));
  LEstructura.AddPair('usada_por', RelacionesJson(LUsadaPor));
  LCirculares := TJSONArray.Create;
  for LMutua in LMutuas do
    LCirculares.Add(LMutua);
  LEstructura.AddPair('circulares', LCirculares);
  if (Length(LUsa) = 0) and (Length(LUsadaPor) = 0) then
    Exit(ConEstructura(ResultadoTexto(TrF('No hay dependencias de «%s». Si el trabajo se indexó con una versión ' +
        'anterior, reindexa para completarlas.', [LUnidad]), False), LEstructura));
  LTexto := TrF('%s usa:', [LUnidad]) + sLineBreak + ListaNombres(LUsa) + sLineBreak + Tr('La usan:') + sLineBreak +
    ListaNombres(LUsadaPor);
  for LMutua in LMutuas do
    LTexto := LTexto + sLineBreak + TrF('Dependencia circular directa con %s.', [LMutua]);
  Result := ConEstructura(ResultadoTexto(LTexto, False), LEstructura);
end;

function HerramientaLeerArchivo(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LRuta, LModo: string;
  LArchivo: TArchivoIndexado;
  LDesde, LHasta, LTotal, LImplementacion, LSiguiente: Integer;
  LCuerpo: string;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'ruta', LRuta);
  if Result <> nil then
    Exit;
  if not TLectura.ResolverArchivo(LTrabajo.Id, LRuta, LArchivo) then
    Exit(ResultadoTexto(TrF('«%s» no está en el índice de este trabajo, o la ruta no es válida.', [LRuta]), True));
  LModo := LowerCase(ArgumentoTexto(AArgumentos, 'modo'));
  if (LModo <> '') and (LModo <> 'texto') and (LModo <> 'interfaz') then
    Exit(ResultadoTexto(Tr('modo debe ser texto o interfaz.'), True));
  LDesde := ArgumentoEnteroEntre(AArgumentos, 'desde', 1, 1, MaxInt);
  if LModo = 'interfaz' then
  begin
    if not SameText(ExtractFileExt(LArchivo.Ruta), '.pas') then
      Exit(ResultadoTexto(TrF('modo=interfaz es para unidades .pas; «%s» no lo es. Léelo sin modo.', [LRuta]), True));
    LCuerpo := TLectura.LeerInterfaz(LArchivo.Ruta, LDesde, LTotal, LImplementacion, LSiguiente);
    if LImplementacion = 0 then
      Exit(ResultadoTexto(TrF('«%s» no tiene sección implementation (o no se pudo leer): léelo sin modo.', [LRuta]), False));
    Result := ResultadoTexto(TrF('%s (%d líneas; interface hasta la %d, sin las líneas en blanco)', [LRuta, LTotal,
      LImplementacion - 1]) + sLineBreak + LCuerpo +
      IfThen(LSiguiente > 0, TrF('(Sigue con modo=interfaz desde=%d.)', [LSiguiente]) + sLineBreak, '') +
      TrF('Los cuerpos están desde la línea %d: léelos con leer_rutina o con desde/hasta.', [LImplementacion]), False);
    Exit;
  end;
  LHasta := ArgumentoEnteroEntre(AArgumentos, 'hasta', LDesde + TLectura.LineasPorDefecto - 1, 1, MaxInt);
  LCuerpo := TLectura.LeerRango(LArchivo.Ruta, LDesde, LHasta, LTotal);
  Result := ResultadoTexto(TrF('%s (%d líneas)', [LRuta, LTotal]) + sLineBreak + LCuerpo, False);
end;

function HerramientaLeerRutina(AArgumentos: TJSONObject): TJSONObject;
const
  MaximoRutinas = 3;
var
  LTrabajo: TTrabajo;
  LNombre: string;
  LRutinas: TArray<TRutinaRef>;
  LRutina: TRutinaRef;
  LSalida: TStringBuilder;
  LTotal, I: Integer;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'nombre', LNombre);
  if Result <> nil then
    Exit;
  LRutinas := TLectura.Rutinas(LTrabajo.Id, LNombre);
  if Length(LRutinas) = 0 then
    Exit(ResultadoTexto(TrF('No hay ninguna rutina llamada «%s» en el índice.', [LNombre]), False));
  LSalida := TStringBuilder.Create;
  try
    for I := 0 to Integer(High(LRutinas)) do
    begin
      if I >= MaximoRutinas then
        Break;
      LRutina := LRutinas[I];
      LSalida.Append('--- ').Append(LRutina.Ruta).Append(':').Append(IntToStr(LRutina.LineaInicio))
        .Append(' · ').AppendLine(LRutina.Firma);
      LSalida.Append(TLectura.LeerRango(LRutina.Ruta, LRutina.LineaInicio, LRutina.LineaFin, LTotal));
    end;
    if Length(LRutinas) > MaximoRutinas then
      LSalida.AppendLine(TrF('(Hay %d coincidencias; muestro las primeras.)', [Length(LRutinas)]));
    Result := ResultadoTexto(LSalida.ToString, False);
  finally
    LSalida.Free;
  end;
end;

function HerramientaFichaUnidad(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LUnidad: string;
  LArchivo: TArchivoIndexado;
  LFicha: TFichaUnidad;
  LSalida: TStringBuilder;
  LRutaUso: string;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'unidad', LUnidad);
  if Result <> nil then
    Exit;
  if not TLectura.ResolverUnidad(LTrabajo.Id, LUnidad, LArchivo) then
    Exit(ResultadoTexto(TrF('No encuentro la unidad «%s» en el índice de este trabajo.', [LUnidad]), True));
  LFicha := TLectura.Ficha(LTrabajo.Id, LArchivo);
  LSalida := TStringBuilder.Create;
  try
    LSalida.AppendLine('Unidad: ' + LFicha.Nombre);
    LSalida.AppendLine('Ruta: ' + LFicha.Ruta);
    LSalida.AppendLine(TrF('Tamaño: %d bytes · indexado: %s', [LFicha.Tamano, LFicha.FechaIndexado]));
    LSalida.AppendLine(TrF('Rutinas: %d implementadas, %d públicas', [LFicha.RutinasImplementadas,
      LFicha.RutinasPublicas]));
    LSalida.AppendLine('Usa (' + IntToStr(Length(LFicha.Usa)) + '): ' + string.Join(', ', LFicha.Usa));
    LSalida.AppendLine(TrF('Usada por (%d):', [Length(LFicha.UsadaPor)]));
    for LRutaUso in LFicha.UsadaPor do
      LSalida.Append('- ').AppendLine(LRutaUso);
    if Length(LFicha.Pruebas) > 0 then
      LSalida.AppendLine(TrF('Pruebas que la usan: %s', [string.Join(', ', LFicha.Pruebas)]))
    else
      LSalida.AppendLine(Tr('Pruebas que la usan: ninguna detectada en el índice.'));
    Result := ResultadoTexto(LSalida.ToString, False);
  finally
    LSalida.Free;
  end;
end;

/// <summary>Las notas anclan a la ruta del archivo, no al trabajo: se queda con las de archivos bajo la raíz dada.</summary>
function NotasDelTrabajo(const ARutaRaiz, AEtiqueta: string): TArray<TNota>;
var
  LRaiz: string;
  LPagina, LTotal: Integer;
  LLote: TArray<TNota>;
  LNota: TNota;
  LNotas: TList<TNota>;
begin
  LRaiz := IncludeTrailingPathDelimiter(ARutaRaiz);
  LNotas := TList<TNota>.Create;
  try
    LPagina := 1;
    repeat
      LLote := TNotas.Buscar('', AEtiqueta, LPagina, LTotal);
      for LNota in LLote do
        if LNota.Ruta.StartsWith(LRaiz, True) then
          LNotas.Add(LNota);
      Inc(LPagina);
    until (Length(LLote) = 0) or ((LPagina - 1) * TNotas.PorPagina >= LTotal);
    Result := LNotas.ToArray;
  finally
    LNotas.Free;
  end;
end;

function HerramientaNotasCodigo(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LRuta, LSimbolo, LEtiqueta: string;
  LArchivo: TArchivoIndexado;
  LNotas: TArray<TNota>;
  LNota: TNota;
  LSalida: TStringBuilder;
  LCuenta: Integer;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  LRuta := ArgumentoTexto(AArgumentos, 'ruta');
  LSimbolo := ArgumentoTexto(AArgumentos, 'simbolo');
  LEtiqueta := ArgumentoTexto(AArgumentos, 'etiqueta');
  if LRuta <> '' then
  begin
    if not TLectura.ResolverArchivo(LTrabajo.Id, LRuta, LArchivo) then
      Exit(ResultadoTexto(TrF('«%s» no está en el índice de este trabajo.', [LRuta]), True));
    LNotas := TNotas.DeArchivo(LArchivo.Ruta);
  end
  else
    LNotas := NotasDelTrabajo(LTrabajo.RutaRaiz, LEtiqueta);
  LSalida := TStringBuilder.Create;
  try
    LCuenta := 0;
    for LNota in LNotas do
    begin
      if (LSimbolo <> '') and not SameText(LNota.Simbolo, LSimbolo) then
        Continue;
      Inc(LCuenta);
      LSalida.Append('- ').Append(LNota.Ruta);
      if LNota.Simbolo <> '' then
        LSalida.Append(' · ').Append(LNota.Simbolo);
      LSalida.Append(': ').Append(LNota.Texto);
      if Length(LNota.Etiquetas) > 0 then
        LSalida.Append(' [').Append(string.Join(', ', LNota.Etiquetas)).Append(']');
      LSalida.AppendLine;
    end;
    if LCuenta = 0 then
      Exit(ResultadoTexto(Tr('No hay notas que coincidan.'), False));
    Result := ResultadoTexto(LSalida.ToString, False);
  finally
    LSalida.Free;
  end;
end;

function HerramientaReindexar(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LEspera: Integer;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  if TAplicacion.Gestor = nil then
    Exit(ResultadoTexto(Tr('El indexador no está disponible en este momento.'), True));
  if TAplicacion.Gestor.EstaActivo(LTrabajo.Id) then
    Exit(ResultadoTexto(TrF('El trabajo «%s» ya se está indexando.', [LTrabajo.Nombre]), False));
  if TAplicacion.Gestor.EnCola(LTrabajo.Id) then
    Exit(ResultadoTexto(TrF('El trabajo «%s» ya está en cola.', [LTrabajo.Nombre]), False));
  TAplicacion.Gestor.Encolar(LTrabajo.Id);
  LEspera := SegundosDeEspera(AArgumentos);
  if LEspera = 0 then
    Exit(ResultadoTexto(TrF('Reindexación de «%s» encolada.', [LTrabajo.Nombre]), False));
  if EsperarIndexacion(LTrabajo.Id, LEspera) then
    Result := ResultadoTexto(TrF('Reindexación de «%s» terminada. Estado: %s.', [LTrabajo.Nombre,
      EstadoActualDe(LTrabajo.Id)]),
      False)
  else
    Result := ResultadoTexto(TrF('Reindexación de «%s» encolada; sigue en marcha tras %d s. Vuelve a preguntar ' +
        'con estado_indice y esperar.', [LTrabajo.Nombre, LEspera]), False);
end;

function HerramientaControlarTrabajo(AArgumentos: TJSONObject): TJSONObject;
var
  LAccion, LEstado, LSujeto: string;
  LTrabajo: TTrabajo;
  LGlobal, LConfirmada: Boolean;
begin
  LAccion := LowerCase(Trim(ArgumentoTexto(AArgumentos, 'accion')));
  if (LAccion <> 'pausar') and (LAccion <> 'reanudar') and (LAccion <> 'cancelar') and (LAccion <> 'pausar_todos') and
    (LAccion <> 'reanudar_todos') and (LAccion <> 'parar_vaciado') then
    Exit(ResultadoTexto(TrF('Acción «%s» desconocida. Usa pausar, reanudar, cancelar, pausar_todos, reanudar_todos ' +
      'o parar_vaciado.', [LAccion]), True));
  LGlobal := (LAccion = 'pausar_todos') or (LAccion = 'reanudar_todos');
  LTrabajo := Default(TTrabajo);
  if not LGlobal then
  begin
    Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
    if Result <> nil then
      Exit;
    LSujeto := TrF('el trabajo «%s» (ahora: %s)', [LTrabajo.Nombre, LTrabajo.Estado]);
  end
  else
    LSujeto := Tr('todos los trabajos activos');
  // Cancelar tira el avance de esa pasada y parar un vaciado lo deja a medias: piden confirmar=1. Pausar y reanudar se
  // deshacen solos y no lo piden.
  LConfirmada := ArgumentoEnteroEntre(AArgumentos, 'confirmar', 0, 0, 1) = 1;
  if ((LAccion = 'cancelar') or (LAccion = 'parar_vaciado')) and not LConfirmada then
    Exit(ResultadoTexto(TrF('Se haría «%s» sobre %s. No se ha hecho nada todavía: vuelve a llamar con ' +
        'confirmar=1.', [LAccion, LSujeto]),
      False));
  if TAplicacion.Gestor = nil then
    Exit(ResultadoTexto(Tr('El indexador no está disponible en este momento.'), True));
  try
    if LAccion = 'pausar' then
      TAplicacion.Gestor.Pausar(LTrabajo.Id)
    else if LAccion = 'reanudar' then
      TAplicacion.Gestor.Reanudar(LTrabajo.Id)
    else if LAccion = 'cancelar' then
      TAplicacion.Gestor.Cancelar(LTrabajo.Id)
    else if LAccion = 'pausar_todos' then
      TAplicacion.Gestor.PausarTodos
    else if LAccion = 'reanudar_todos' then
      TAplicacion.Gestor.ReanudarTodos
    else
    begin
      if not TVaciados.Activo(LTrabajo.Id) then
        Exit(ResultadoTexto(TrF('El trabajo «%s» no se está vaciando.', [LTrabajo.Nombre]), True));
      TVaciados.Parar(LTrabajo.Id);
    end;
  except
    on E: Exception do
      Exit(ResultadoTexto(ErrorMcp(E), True));
  end;
  if LGlobal then
    Exit(ResultadoTexto(TrF('Hecho: «%s» sobre %s. Mira estado_indice.', [LAccion, LSujeto]), False));
  LEstado := EstadoActualDe(LTrabajo.Id);
  if (LAccion = 'cancelar') or (LAccion = 'parar_vaciado') then
    Result := ResultadoTexto(TrF('Se ha pedido «%s» para «%s»: el motor se detiene en cuanto puede y el estado ' +
        'pasa a «cancelado» (ahora: %s). Compruébalo con estado_indice.', [LAccion, LTrabajo.Nombre, LEstado]), False)
  else
    Result := ResultadoTexto(TrF('Trabajo «%s»: %s hecho (ahora: %s).', [LTrabajo.Nombre, LAccion, LEstado]), False);
end;

/// <summary>Bytes como texto legible: «12.3 MB».</summary>
function TextoMegabytes(ABytes: Int64): string;
begin
  Result := FormatFloat('0.0', ABytes / (1024 * 1024)) + ' MB';
end;

function HerramientaCompactarBase(AArgumentos: TJSONObject): TJSONObject;
var
  LLiberado: Int64;
begin
  if ArgumentoEnteroEntre(AArgumentos, 'confirmar', 0, 0, 1) <> 1 then
    Exit(ResultadoTexto(TrF('Espacio libre en la base: %s. Pasa confirmar=1 para compactarla (VACUUM).',
      [TextoMegabytes(TMantenimientoBase.EspacioRecuperable)]), False));
  if TBases.HayTrabajosActivos then
    Exit(ResultadoTexto(Tr('Hay trabajos de indexación en curso. Compacta cuando terminen.'), True));
  LLiberado := TMantenimientoBase.Compactar;
  Result := ResultadoTexto(TrF('Base compactada. Espacio liberado: %s.', [TextoMegabytes(LLiberado)]), False);
end;

function HerramientaBuscarFirma(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LTexto, LTipo: string;
  LPagina: Integer;
  LResultados: TArray<TFirmaEncontrada>;
  LFirma: TFirmaEncontrada;
  LSalida: TStringBuilder;
  LEstructura, LItem: TJSONObject;
  LLista: TJSONArray;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'texto', LTexto);
  if Result <> nil then
    Exit;
  LTipo := LowerCase(ArgumentoTexto(AArgumentos, 'tipo'));
  if (LTipo <> '') and (not MatchText(LTipo, ['rutina', 'procedure', 'function', 'constructor', 'destructor', 'clase',
    'record', 'interfaz', 'property', 'const', 'type'])) then
    Exit(ResultadoTexto(TrF('Tipo desconocido «%s». Usa rutina, procedure, function, constructor, destructor, ' +
        'clase, record, interfaz, property, const o type.', [LTipo]), True));
  if LTipo = 'rutina' then
    LTipo := '';
  LPagina := ArgumentoEnteroEntre(AArgumentos, 'pagina', 1, 1, 100000);
  LResultados := TFirmas.Buscar(LTrabajo.Id, LTexto, ArgumentoEnteroEntre(AArgumentos, 'limit', TFirmas.ResultadosPorDefecto, 1, TFirmas.MaxResultados),
    LTipo, LPagina);
  LEstructura := TJSONObject.Create;
  LEstructura.AddPair('texto', LTexto);
  LEstructura.AddPair('pagina', TJSONNumber.Create(LPagina));
  LLista := TJSONArray.Create;
  LEstructura.AddPair('resultados', LLista);
  if Length(LResultados) = 0 then
  begin
    if LPagina > 1 then
      Exit(ConEstructura(ResultadoTexto(TrF('Ninguna rutina tiene una firma que contenga «%s» en la página %d.',
        [LTexto, LPagina]), False), LEstructura));
    Exit(ConEstructura(ResultadoTexto(TrF('Ninguna rutina tiene una firma que contenga «%s».', [LTexto]), False),
      LEstructura));
  end;
  LSalida := TStringBuilder.Create;
  try
    for LFirma in LResultados do
    begin
      LSalida.Append('- ').Append(LFirma.Ruta).Append(':').Append(IntToStr(LFirma.Linea)).Append(' · ')
        .AppendLine(LFirma.Firma);
      LItem := TJSONObject.Create;
      LItem.AddPair('ruta', LFirma.Ruta);
      LItem.AddPair('linea', TJSONNumber.Create(LFirma.Linea));
      LItem.AddPair('firma', LFirma.Firma);
      LLista.AddElement(LItem);
    end;
    Result := ConEstructura(ResultadoTexto(LSalida.ToString, False), LEstructura);
  finally
    LSalida.Free;
  end;
end;

end.
