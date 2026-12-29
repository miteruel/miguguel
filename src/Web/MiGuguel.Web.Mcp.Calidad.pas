// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Mcp.Calidad;

interface

uses
  System.JSON,
  System.SysUtils;

procedure RegistrarHerramientasCalidad(ALista: TJSONArray);
function DespacharCalidad(const ANombre: string; AArgumentos: TJSONObject; AListaHerramientas: TFunc<TJSONObject>): TJSONObject;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.RegularExpressions,
  System.StrUtils,
  MiGuguel.Nucleo.Avance,
  MiGuguel.Nucleo.Registro,
  MiGuguel.Datos.Ramas,
  MiGuguel.Indexador.Exclusiones,
  MiGuguel.Nucleo.Listas,
  MiGuguel.Busqueda.Asistencia,
  MiGuguel.Busqueda.AuditarSesion,
  MiGuguel.Web.Mcp.Bitacora,
  MiGuguel.Datos.Buzon,
  MiGuguel.Datos.Archivos,
  MiGuguel.Datos.Resumenes,
  MiGuguel.Datos.Errores,
  FireDAC.Comp.Client,
  MiGuguel.Busqueda.ArbolClases,
  MiGuguel.Busqueda.Dificil,
  MiGuguel.Busqueda.Confianza,
  MiGuguel.Datos.Red,
  MiGuguel.Web.Mcp.Comun,
  MiGuguel.Busqueda.Firmas,
  MiGuguel.Busqueda.Incorporacion,
  MiGuguel.Busqueda.ReglasPropias,
  MiGuguel.Busqueda.InventarioMigracion,
  MiGuguel.Busqueda.Consenso,
  MiGuguel.Busqueda.Secretos,
  MiGuguel.Busqueda.PlantillaTest,
  MiGuguel.Busqueda.ExplicarRutina,
  MiGuguel.Busqueda.SumaUnidades,
  MiGuguel.Busqueda.MismosUsos,
  MiGuguel.Semantica.Prompts,
  MiGuguel.Busqueda.Lectura,
  System.Classes,
  System.Generics.Collections,
  System.Math,
  MiGuguel.Busqueda.Cambio,
  MiGuguel.Busqueda.Grafo,
  MiGuguel.Datos.Parejas,
  MiGuguel.Nucleo.GuguCliente,
  MiGuguel.Busqueda.Comparar,
  MiGuguel.Datos.UsoMcp,
  MiGuguel.Datos.Verificacion,
  MiGuguel.Busqueda.TablasSql,
  MiGuguel.Busqueda.Aridad,
  MiGuguel.Busqueda.HallazgosEstaticos,
  MiGuguel.Busqueda.Sarif,
  MiGuguel.Datos.Hallazgos,
  MiGuguel.Datos.Evaluaciones,
  MiGuguel.Datos.AuditoriaMcp,
  MiGuguel.Semantica.HallazgosIA,
  MiGuguel.Semantica.ClasificadorHallazgos,
  MiGuguel.Semantica.PurezaRutinas,
  MiGuguel.Datos.Pureza,
  MiGuguel.Busqueda.UsesSinUsar,
  MiGuguel.Nucleo.TipologiaHallazgos,
  MiGuguel.Semantica.EvaluadorModelos,
  MiGuguel.Busqueda.Calidad,
  System.IOUtils,
  MiGuguel.Busqueda.Estilo,
  MiGuguel.Busqueda.Etiquetas,
  MiGuguel.Busqueda.Prediccion,
  MiGuguel.Busqueda.Pantallas,
  MiGuguel.Busqueda.Diagnostico,
  MiGuguel.Busqueda.Informes,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Instantaneas,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.ClavesIni,
  MiGuguel.Nucleo.Configuracion,
  MiGuguel.Datos.Esquema,
  MiGuguel.Nucleo.EstadoDeCambios,
  MiGuguel.Nucleo.Herramientas,
  MiGuguel.Semantica.Buscador,
  MiGuguel.Semantica.FueraDeLugar,
  MiGuguel.Semantica.Ollama;

function TextoNoIndexado: string;
begin
  Result := Tr('El archivo no está en ningún trabajo visible del índice. Solo se comprueban archivos indexados.');
end;

function HerramientaAcoplamiento(AArgumentos: TJSONObject): TJSONObject;
const
  LimitePorDefecto = 20;
  LimiteMaximo = 50;
var
  LLimite, I: Integer;
  LRaiz: string;
  LGrafo: TGrafoUnidades;
  LLista: TArray<TAcoplamiento>;
  LTexto: TStringBuilder;
begin
  LLimite := StrToIntDef(ArgumentoTexto(AArgumentos, 'limit'), LimitePorDefecto);
  if LLimite < 1 then
    LLimite := 1;
  if LLimite > LimiteMaximo then
    LLimite := LimiteMaximo;
  LRaiz := ArgumentoTexto(AArgumentos, 'root');

  LGrafo := TGrafoUnidades.Cargar(LRaiz);
  try
    LLista := LGrafo.MasAcopladas(LLimite);
  finally
    LGrafo.Free;
  end;
  if Length(LLista) = 0 then
    Exit(ResultadoTexto(Tr('No hay dependencias indexadas. Indexa un trabajo con archivos .pas.'), False));

  LTexto := TStringBuilder.Create;
  try
    for I := 0 to Integer(High(LLista)) do
      LTexto.AppendLine(TrF('%d. %s: la usan %d, usa %d', [I + 1, LLista[I].Nombre, LLista[I].Entrada,
        LLista[I].Salida]));
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


function HerramientaTendencias(AArgumentos: TJSONObject): TJSONObject;
var
  LRaiz: string;
begin
  Result := Obligatorio(AArgumentos, 'root', LRaiz);
  if Result = nil then
    Result := ResultadoTexto(TAsistencia.Tendencias(LRaiz), False);
end;


function HerramientaEsqueletoTests(AArgumentos: TJSONObject): TJSONObject;
var
  LUnidad: string;
begin
  Result := Obligatorio(AArgumentos, 'unit', LUnidad);
  if Result = nil then
    Result := ResultadoTexto(TAsistencia.EsqueletoTests(LUnidad), False);
end;


function HerramientaFrescura(AArgumentos: TJSONObject): TJSONObject;
var
  LFrescura: TFrescura;
  LRuta: string;
begin
  LRuta := ArgumentoTexto(AArgumentos, 'path');
  if LRuta = '' then
    Exit(ResultadoTexto(Tr('Falta el argumento «path».'), True));
  LFrescura := TComprobacionCambio.Frescura(LRuta);
  if not LFrescura.Indexado then
    Exit(ResultadoTexto(TextoNoIndexado, True));
  Result := ResultadoTexto(TextoFrescura(LFrescura), False);
end;


function HerramientaComprobarCambio(AArgumentos: TJSONObject): TJSONObject;
var
  LFrescura: TFrescura;
  LHallazgos: TArray<THallazgoCambio>;
  LHallazgo: THallazgoCambio;
  LRuta: string;
  LTexto: TStringBuilder;
begin
  LRuta := ArgumentoTexto(AArgumentos, 'path');
  if LRuta = '' then
    Exit(ResultadoTexto(Tr('Falta el argumento «path».'), True));
  LHallazgos := TComprobacionCambio.Comprobar(LRuta, LFrescura);
  if not LFrescura.Indexado then
    Exit(ResultadoTexto(TextoNoIndexado, True));

  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TextoFrescura(LFrescura));
    if Length(LHallazgos) = 0 then
      LTexto.AppendLine(Tr('Sin hallazgos en el contenido actual del archivo.'))
    else
      for LHallazgo in LHallazgos do
        LTexto.AppendLine('[' + LHallazgo.Codigo + '] ' + LHallazgo.Severidad +
          IfThen(LHallazgo.Linea > 0, ' ' + TrF('línea %d', [LHallazgo.Linea]), '') + ': ' + LHallazgo.Detalle);
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


function HerramientaBloquesComentados(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result = nil then
    Result := HallazgosTexto(Tr('Bloques comentados con pinta de código'), TEstilo.Bloques(LTrabajo.Id));
end;


function HerramientaExcepcionesVacias(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result = nil then
    Result := HallazgosTexto(Tr('Excepciones que se tragan sin registrar'), TEstilo.Excepciones(LTrabajo.Id));
end;


function HerramientaCadenasHeredadas(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result = nil then
    Result := HallazgosTexto(Tr('Tipos de cadena heredados (AnsiString, WideString, AnsiChar)'), TEstilo.Heredadas(LTrabajo.Id));
end;


function HerramientaAnidamiento(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LRutinas: TArray<TProfundidadRutina>;
  LRutina: TProfundidadRutina;
  LTexto: TStringBuilder;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  LRutinas := TEstilo.Profundidades(LTrabajo.Id);
  if Length(LRutinas) = 0 then
    Exit(ResultadoTexto(TrF('Ninguna rutina pasa de %d niveles de sangría.', [TEstilo.NivelesAlerta]), False));
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(Tr('Rutinas muy anidadas (niveles de sangría, de más a menos):'));
    for LRutina in LRutinas do
      LTexto.Append('- ').AppendLine(TrF('%d niveles · %s · %s (%d líneas)', [LRutina.Profundidad, LRutina.Nombre,
        LRutina.Ruta, LRutina.Lineas]));
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


function HerramientaAridad(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LLlamadas: TArray<TLlamadaDescuadrada>;
  LLlamada: TLlamadaDescuadrada;
  LTexto: TStringBuilder;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  LLlamadas := TAridad.Descuadradas(LTrabajo.Id);
  if Length(LLlamadas) = 0 then
    Exit(ResultadoTexto(Tr('Ninguna llamada tiene distinto número de argumentos que su firma.'), False));
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(Tr('Llamadas con distinto número de argumentos que la firma actual (posible cambio sin ' +
        'propagar):'));
    for LLlamada in LLlamadas do
      LTexto.Append('- ').AppendLine(TrF('%s:%d · %s: espera %d, recibe %d', [LLlamada.Ruta, LLlamada.Linea,
        LLlamada.Nombre, LLlamada.Esperados, LLlamada.Recibidos]));
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


function HerramientaMezclaIndentacion(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LMezclas: TArray<TMezclaIndentacion>;
  LMezcla: TMezclaIndentacion;
  LTexto: TStringBuilder;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  LMezclas := TEstilo.Mezclas(LTrabajo.Id);
  if Length(LMezclas) = 0 then
    Exit(ResultadoTexto(Tr('Ningún archivo mezcla tabuladores y espacios en la sangría.'), False));
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(Tr('Archivos con sangría mezclada (tabuladores y espacios):'));
    for LMezcla in LMezclas do
      LTexto.Append('- ').AppendLine(TrF('%s · tabuladores: %d, espacios: %d', [LMezcla.Ruta, LMezcla.Tabuladores,
        LMezcla.Espacios]));
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


function HerramientaPrediccion(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result = nil then
    Result := ResultadoTexto(TPrediccion.Texto(LTrabajo.Id), False);
end;



function HerramientaTablasSql(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LTablas: TArray<TResumenTabla>;
  LTabla: TResumenTabla;
  LTexto: TStringBuilder;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  LTablas := TTablasSql.Resumen(LTrabajo.Id);
  if Length(LTablas) = 0 then
    Exit(ResultadoTexto(Tr('No se encuentran nombres de tabla en las consultas SQL del código.'), False));
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(Tr('Tablas nombradas en el código (lecturas y escrituras):'));
    for LTabla in LTablas do
      LTexto.Append('- ').AppendLine(TrF('%s: %d lecturas, %d escrituras · %s', [LTabla.Tabla, LTabla.Lecturas,
        LTabla.Escrituras, LTabla.Lugares]));
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


function HerramientaVerificarEsquema(AArgumentos: TJSONObject): TJSONObject;
var
  LDiferencias: TArray<string>;
  LTexto: TStringBuilder;
  LLinea: string;
begin
  try
    LDiferencias := TVerificacionEsquema.Verificar;
  except
    on E: Exception do
      Exit(ResultadoTexto(TrF('No se pudo verificar el esquema: %s', [ErrorMcp(E)]), True));
  end;
  if Length(LDiferencias) = 0 then
    Exit(ResultadoTexto(Tr('La base de datos coincide con las migraciones (tablas y columnas).'), False));
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(Tr('La base de datos no coincide con las migraciones. Revisa si una versión se ha saltado ' +
        'o editado:'));
    for LLinea in LDiferencias do
      LTexto.Append('- ').AppendLine(LLinea);
    Result := ResultadoTexto(LTexto.ToString, True);
  finally
    LTexto.Free;
  end;
end;


function HerramientaUnidadesFueraDeLugar(AArgumentos: TJSONObject): TJSONObject;
const
  MinimoPorDefecto = 4;
var
  LTrabajo: TTrabajo;
  LModelo: string;
  LLimite: Integer;
  LFuera: TArray<TUnidadFueraDeLugar>;
  LUnidad: TUnidadFueraDeLugar;
  LTexto: TStringBuilder;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  LModelo := TAplicacion.Configuracion.OllamaModelo;
  if LModelo = '' then
    Exit(ResultadoTexto(Tr('Hace falta el modelo de embeddings: pon SemanticaActiva=1 y OllamaModelo en ' +
        'MiGuguel.ini.'), True));
  LLimite := ArgumentoEnteroEntre(AArgumentos, 'limit', 20, 1, 100);
  LFuera := TFueraDeLugar.Buscar(TFabricaConexiones.Conexion, LModelo, LTrabajo.Id, MinimoPorDefecto, LLimite);
  if Length(LFuera) = 0 then
    Exit(ResultadoTexto(TrF('No hay unidades que se aparten de su carpeta (o la carpeta tiene menos de %d ' +
        'unidades con resumen vectorizado).', [MinimoPorDefecto]), False));
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(Tr('Unidades que se parecen poco al resto de su carpeta (la más extraña primero):'));
    for LUnidad in LFuera do
    begin
      LTexto.Append('- ').Append(TrF('%s · parecido con su carpeta %s', [LUnidad.Ruta, FormatFloat('0.00',
        LUnidad.Similitud, TFormatSettings.Invariant)]));
      if LUnidad.MejorCarpeta <> '' then
        LTexto.Append(' · ').Append(TrF('encaja mejor en %s (%s)', [LUnidad.MejorCarpeta, FormatFloat('0.00',
          LUnidad.SimilitudMejor, TFormatSettings.Invariant)]))
      else
        LTexto.Append(' · ').Append(Tr('ninguna carpeta le encaja mejor'));
      LTexto.AppendLine;
    end;
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;

/// <summary>Marca de 0/1 que el cliente puede mandar como número o como texto.</summary>
function MarcaActiva(AArgumentos: TJSONObject; const ANombre: string): Boolean;
begin
  Result := (ArgumentoEnteroEntre(AArgumentos, ANombre, 0, 0, 1) = 1) or (ArgumentoTexto(AArgumentos, ANombre) = '1');
end;

/// <summary>Número acotado que el cliente puede mandar como número o como texto (los esquemas lo declaran texto).</summary>
function NumeroArgumento(AArgumentos: TJSONObject; const ANombre: string; APorDefecto, AMinimo, AMaximo: Integer): Integer;
begin
  if ArgumentoTexto(AArgumentos, ANombre) <> '' then
    Result := EnsureRange(StrToIntDef(ArgumentoTexto(AArgumentos, ANombre), APorDefecto), AMinimo, AMaximo)
  else
    Result := ArgumentoEnteroEntre(AArgumentos, ANombre, APorDefecto, AMinimo, AMaximo);
end;

/// <summary>DecisionConfianzaMinima (en %), o su valor por defecto si no hay configuración cargada (las pruebas).</summary>
function ConfianzaMinimaDecision: Integer;
begin
  if Assigned(TAplicacion.Configuracion) then
    Result := TAplicacion.Configuracion.DecisionConfianzaMinima
  else
    Result := 55;
end;

/// <summary>« · tipo fuga_recurso (82 %)» si el hallazgo está clasificado; «, dudoso» si la confianza no llega a la mínima.</summary>
function TextoCategoria(const AHallazgo: THallazgoRegistro): string;
var
  LPorcentaje: Integer;
begin
  if AHallazgo.Categoria = '' then
    Exit('');
  LPorcentaje := Integer(Round(AHallazgo.CategoriaConfianza * 100));
  if LPorcentaje < ConfianzaMinimaDecision then
    Result := ' · ' + TrF('tipo %s (%d %%, dudoso)', [AHallazgo.Categoria, LPorcentaje])
  else
    Result := ' · ' + TrF('tipo %s (%d %%)', [AHallazgo.Categoria, LPorcentaje]);
end;

/// <summary>Un hallazgo en varias líneas: dónde, qué, y la cita literal para poder comprobarlo.</summary>
function TextoDeHallazgo(const AHallazgo: THallazgoRegistro): string;
begin
  // Severidad, confianza, estado, tipo y fuente son valores guardados: van tal cual, solo se traducen las etiquetas.
  if AHallazgo.Vigente then
    Result := TrF('#%d [%s, confianza %s, %s] %s:%d %s (%s)', [AHallazgo.Id, AHallazgo.Severidad, AHallazgo.Confianza,
      AHallazgo.Estado, AHallazgo.Unidad, AHallazgo.Linea, AHallazgo.Tipo, AHallazgo.Fuente])
  else
    Result := TrF('#%d [%s, confianza %s, %s, ya no se detecta] %s:%d %s (%s)', [AHallazgo.Id, AHallazgo.Severidad,
      AHallazgo.Confianza, AHallazgo.Estado, AHallazgo.Unidad, AHallazgo.Linea, AHallazgo.Tipo, AHallazgo.Fuente]);
  Result := Result + TextoCategoria(AHallazgo) + sLineBreak + '    ' +
    THallazgosEstaticos.TextoParaMostrar(AHallazgo.Familia, AHallazgo.Texto) + sLineBreak + '    ' +
    TrF('cita: %s', [AHallazgo.Cita]);
  if AHallazgo.Nota <> '' then
    Result := Result + sLineBreak + '    ' + TrF('nota: %s', [AHallazgo.Nota]);
end;

/// <summary>Los tipos de la tipología separados por coma, para los mensajes.</summary>
function NombresTipologia: string;
var
  LTipo: TTipoHallazgo;
begin
  Result := '';
  for LTipo in TTipologiaHallazgos.Todos do
    Result := Result + IfThen(Result <> '', ', ', '') + LTipo.Id;
end;

function HerramientaHallazgos(AArgumentos: TJSONObject): TJSONObject;

  function Aviso: string;
  begin
    Result := Tr('Son pistas para revisar, no veredictos: lee la cita en su sitio antes de fiarte. Marca cada una con ' +
      'marcar_hallazgo.');
  end;

var
  LTrabajo: TTrabajo;
  LFiltro: TFiltroHallazgos;
  LLista: TArray<THallazgoRegistro>;
  LResumen: TArray<TResumenUnidadHallazgos>;
  LFila: TResumenUnidadHallazgos;
  LCategorias: TArray<TCuentaCategoria>;
  LCategoria: TCuentaCategoria;
  LSinClasificar: Integer;
  LHallazgo: THallazgoRegistro;
  LTexto: TStringBuilder;
  LLineaUnidad: string;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  LTexto := TStringBuilder.Create;
  try
    if MarcaActiva(AArgumentos, 'resumen') then
    begin
      LResumen := THallazgos.ResumenPorUnidad(LTrabajo.Id);
      if Length(LResumen) = 0 then
        Exit(ResultadoTexto(TrF('«%s» no tiene hallazgos anotados. Si nunca se ha analizado, usa ' +
            'analizar_hallazgos con modo=estatico (o HallazgosAlIndexar=1 en MiGuguel.ini).', [LTrabajo.Nombre]), False));
      LTexto.AppendLine(TrF('Índice de hallazgos de «%s» por unidad (graves, pendientes, confirmados, falsos ' +
          'positivos):', [LTrabajo.Nombre]));
      // Dos espacios delante de cada unidad: tools\hook-contexto.ps1 reconoce así que hay hallazgos.
      for LFila in LResumen do
      begin
        LLineaUnidad := TrF('%s: %d graves, %d pendientes, %d confirmados, %d falsos positivos', [LFila.Unidad,
          LFila.Graves, LFila.Pendientes, LFila.Confirmados, LFila.FalsosPositivos]);
        if LFila.Arreglados > 0 then
          LLineaUnidad := LLineaUnidad + ', ' + TrF('%d arreglados', [LFila.Arreglados]);
        if LFila.SinDetectar > 0 then
          LLineaUnidad := LLineaUnidad + ', ' + TrF('%d que ya no se detectan', [LFila.SinDetectar]);
        LTexto.AppendLine('  ' + LLineaUnidad);
      end;
      LCategorias := THallazgos.ResumenCategorias(LTrabajo.Id, ConfianzaMinimaDecision / 100);
      LSinClasificar := THallazgos.CuantosPorClasificar(LTrabajo.Id);
      if Length(LCategorias) > 0 then
      begin
        LTexto.AppendLine(Tr('Por tipo (los vigentes que ha clasificado un modelo de decisión):'));
        for LCategoria in LCategorias do
          LTexto.AppendLine('  ' + LCategoria.Categoria + ': ' + IntToStr(LCategoria.Cuenta) +
            IfThen(LCategoria.Dudosos > 0, ' ' + TrF('(%d dudosos)', [LCategoria.Dudosos]), ''));
      end;
      if LSinClasificar > 0 then
        LTexto.AppendLine(TrF('%d vigentes sin clasificar por tipo: analizar_hallazgos modo=clasificar.',
          [LSinClasificar]));
      LTexto.AppendLine(Aviso);
      Exit(ResultadoTexto(LTexto.ToString, False));
    end;

    LFiltro := Default(TFiltroHallazgos);
    LFiltro.TrabajoId := LTrabajo.Id;
    LFiltro.Unidad := ArgumentoTexto(AArgumentos, 'unidad');
    LFiltro.Severidad := LowerCase(ArgumentoTexto(AArgumentos, 'severidad'));
    LFiltro.Estado := LowerCase(ArgumentoTexto(AArgumentos, 'estado'));
    LFiltro.Familia := LowerCase(ArgumentoTexto(AArgumentos, 'familia'));
    LFiltro.SoloVigentes := MarcaActiva(AArgumentos, 'solo_vigentes');
    LFiltro.Categoria := LowerCase(Trim(ArgumentoTexto(AArgumentos, 'categoria')));
    LFiltro.Limite := NumeroArgumento(AArgumentos, 'limite', 50, 1, THallazgos.MaxListado);
    if (LFiltro.Categoria <> '') and (LFiltro.Categoria <> THallazgos.SinClasificar) and
      not TTipologiaHallazgos.Existe(LFiltro.Categoria) then
      Exit(ResultadoTexto(TrF('categoria debe ser un tipo de la tipología (%s) o %s.', [NombresTipologia,
        THallazgos.SinClasificar]), True));
    if (LFiltro.Estado <> '') and not THallazgos.EstadoValido(LFiltro.Estado) then
      Exit(ResultadoTexto(Tr('estado debe ser pendiente, confirmado, falso_positivo o arreglado.'), True));
    if (LFiltro.Familia <> '') and not THallazgos.FamiliaValida(LFiltro.Familia) then
      Exit(ResultadoTexto(TrF('familia debe ser estatico, ia o la de un SARIF importado (sarif:atlas...): en ' +
          'este trabajo hay %s.', [string.Join(', ', THallazgos.FamiliasDelTrabajo(LTrabajo.Id))]), True));
    LLista := THallazgos.Listar(LFiltro);
    if Length(LLista) = 0 then
      Exit(ResultadoTexto(TrF('Sin hallazgos con ese filtro en «%s». Por defecto solo salen los pendientes y los ' +
          'confirmados. Si nunca se ha analizado, usa analizar_hallazgos.', [LTrabajo.Nombre]), False));
    LTexto.AppendLine(TrF('%d hallazgos en «%s», los más graves primero:', [Length(LLista), LTrabajo.Nombre]));
    for LHallazgo in LLista do
      LTexto.AppendLine(TextoDeHallazgo(LHallazgo));
    LTexto.AppendLine(Aviso);
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;

function HerramientaMarcarHallazgo(AArgumentos: TJSONObject): TJSONObject;
var
  LId: Integer;
  LError: string;
  LHallazgo: THallazgoRegistro;
begin
  LId := NumeroArgumento(AArgumentos, 'id', 0, 0, MaxInt);
  if LId <= 0 then
    Exit(ResultadoTexto(Tr('Falta el id del hallazgo (el número tras # en la lista de hallazgos).'), True));
  if not THallazgos.Marcar(LId, LowerCase(ArgumentoTexto(AArgumentos, 'estado')), ArgumentoTexto(AArgumentos, 'nota'), LError) then
    Exit(ResultadoTexto(LError, True));
  THallazgos.Obtener(LId, LHallazgo);
  Result := ResultadoTexto(TrF('Hallazgo #%d marcado como %s. Mientras el código no cambie, un reanálisis no lo ' +
      'devuelve a pendiente.', [LId, LHallazgo.Estado]), False);
end;

function TextoProcesoHallazgosIA(const AInfo: TInfoProcesoHallazgosIA): string;
begin
  if (AInfo.Estado = '') or (AInfo.Estado = 'inactivo') then
    Exit(Tr('No se ha lanzado ningún análisis con modelo desde que arrancó MiGuguel.'));
  Result := TrF('Análisis con modelo (%s) de «%s»: %s. %d de %d unidades, %d omitidas, %d hallazgos guardados y ' +
      '%d descartados por citar código que no está en el archivo.', [AInfo.Modelo, AInfo.Trabajo, AInfo.Estado,
    AInfo.Hechas, AInfo.Previstas, AInfo.Omitidas, AInfo.Guardados, AInfo.Descartados]);
  if AInfo.Error <> '' then
    Result := Result + ' ' + TrF('Error: %s', [AInfo.Error]);
end;

function TextoClasificacion(const AInfo: TInfoClasificacion): string;
begin
  if (AInfo.Estado = '') or (AInfo.Estado = 'inactivo') then
    Exit(Tr('No se ha lanzado ninguna clasificación por tipo desde que arrancó MiGuguel.'));
  Result := TrF('Clasificación por tipo (%s) de «%s»: %s. %d de %d hallazgos, %d con confianza baja (dudosos).',
    [AInfo.Modelo, AInfo.Trabajo, AInfo.Estado, AInfo.Hechos, AInfo.Previstos, AInfo.Dudosos]);
  if AInfo.Error <> '' then
    Result := Result + ' ' + TrF('Error: %s', [AInfo.Error]);
end;

/// <summary>modo=clasificar: pone un tipo de la tipología a los hallazgos vigentes que no lo tienen, con un modelo de decisión.</summary>
function ClasificarHallazgos(AArgumentos: TJSONObject; const ATrabajo: TTrabajo): TJSONObject;
var
  LMaximo, LPendientes: Integer;
  LMotivo, LDetector: string;
begin
  if not (SemanticaDisponible and Assigned(TAplicacion.Configuracion) and TAplicacion.Configuracion.DecisionActiva) then
    Exit(ResultadoTexto(Tr('Clasificar por tipo exige SemanticaActiva=1 y DecisionActiva=1 en MiGuguel.ini, y ' +
        'un modelo de decisión en Ollama (DecisionModelo, d1:3b por defecto).'), True));
  LMaximo := NumeroArgumento(AArgumentos, 'max_hallazgos', 200, 1, THallazgos.MaxListado);
  // detector: solo los hallazgos de ese detector (su tipo, p. ej. excepcion_vacia). Vacío: todos.
  LDetector := Trim(ArgumentoTexto(AArgumentos, 'detector'));
  LPendientes := THallazgos.CuantosPorClasificar(ATrabajo.Id, LDetector);
  if (LPendientes = 0) and (LDetector <> '') then
    Exit(ResultadoTexto(TrF('No hay hallazgos vigentes sin clasificar de «%s» en «%s».', [LDetector, ATrabajo.Nombre]),
      False));
  if LPendientes = 0 then
    Exit(ResultadoTexto(TrF('No hay hallazgos vigentes sin clasificar en «%s».', [ATrabajo.Nombre]), False));
  if (not MarcaActiva(AArgumentos, 'confirmar')) and (LDetector <> '') then
    Exit(ResultadoTexto(TrF('Se clasificarían %d de los %d hallazgos vigentes sin tipo de «%s» de «%s» con el modelo ' +
      'de decisión %s, uno por llamada y en segundo plano. Al modelo solo le llegan la descripción y la cita de cada ' +
      'hallazgo. No cambia su estado ni su triaje. Repite con confirmar=1 para lanzarlo.', [Min(LMaximo, LPendientes),
      LPendientes, LDetector, ATrabajo.Nombre, TAplicacion.ProveedorDecision.NombreModelo]), False));
  if not MarcaActiva(AArgumentos, 'confirmar') then
    Exit(ResultadoTexto(TrF('Se clasificarían %d de los %d hallazgos vigentes sin tipo de «%s» con el modelo de ' +
      'decisión %s, uno por llamada y en segundo plano. Al modelo solo le llegan la descripción y la cita de cada ' +
      'hallazgo. No cambia su estado ni su triaje. Repite con confirmar=1 para lanzarlo.', [Min(LMaximo, LPendientes),
      LPendientes, ATrabajo.Nombre, TAplicacion.ProveedorDecision.NombreModelo]), False));
  if not TClasificadorHallazgos.IniciarPorDetector(ATrabajo.Id, ATrabajo.Nombre, TAplicacion.ProveedorDecision, LMaximo,
    ConfianzaMinimaDecision / 100, LDetector, LMotivo) then
    Exit(ResultadoTexto(LMotivo, True));
  Result := ResultadoTexto(TrF('Clasificación por tipo lanzada en segundo plano sobre «%s». Sigue su avance con ' +
      'analizar_hallazgos modo=estado; hallazgos enseña el tipo de cada uno y filtra con categoria=<tipo>.',
    [ATrabajo.Nombre]), False);
end;

/// <summary>
/// importar_hallazgos: lee un SARIF de la carpeta de entrega (solo su nombre: la ruta la pone MiGuguel) y lo guarda como
/// hallazgos del trabajo. Sin confirmar=1 es una vista previa con las cuentas; sin nombre, lista los archivos que hay.
/// </summary>
function HerramientaImportarHallazgos(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LNombre, LRuta, LError, LNivel, LCarpeta: string;
  LResumen: TResumenSarif;
  LTexto: TStringBuilder;
  LArchivos: TArray<string>;
begin
  LCarpeta := TImportadorSarif.Carpeta;
  LNombre := ArgumentoTexto(AArgumentos, 'archivo');
  if LNombre = '' then
  begin
    LArchivos := TImportadorSarif.ArchivosDe(LCarpeta);
    if Length(LArchivos) = 0 then
      Exit(ResultadoTexto(TrF('No hay ningún .sarif ni .json en %s. Deja ahí el informe del analizador ' +
          '(StaticCodeAnalyser: --report-sarif; Atlas: --check <proyecto> --format sarif --output <archivo>) y ' +
          'pásalo por su nombre en archivo.', [LCarpeta]), False));
    Exit(ResultadoTexto(TrF('Informes en %s: %s. Pasa uno en archivo.', [LCarpeta, string.Join(', ', LArchivos)]), False));
  end;
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  if not TImportadorSarif.RutaDeNombre(LCarpeta, LNombre, LRuta, LError) then
    Exit(ResultadoTexto(LError, True));
  LNivel := LowerCase(ArgumentoTexto(AArgumentos, 'nivel_minimo'));
  if LNivel = '' then
    LNivel := TImportadorSarif.NivelPorDefecto;
  try
    LResumen := TImportadorSarif.Importar(LTrabajo.Id, LTrabajo.RutaRaiz, TFile.ReadAllText(LRuta, TEncoding.UTF8), LNivel,
      MarcaActiva(AArgumentos, 'confirmar'));
  except
    on E: EArgumentException do
      Exit(ResultadoTexto(ErrorMcp(E), True));
  end;
  LTexto := TStringBuilder.Create;
  try
    if LResumen.Guardado then
      LTexto.AppendLine(TrF('Importado en «%s»: %s, familia %s.', [LTrabajo.Nombre, LResumen.Herramientas,
        LResumen.Familias]))
    else
      LTexto.AppendLine(TrF('Vista previa (no se ha guardado nada; pon confirmar=1) para «%s»: %s, familia %s.',
        [LTrabajo.Nombre, LResumen.Herramientas, LResumen.Familias]));
    LTexto.AppendLine(TrF('%d resultados; %d hallazgos en %d archivos (%d graves, %d avisos, %d info).',
      [LResumen.Resultados, LResumen.Hallazgos, LResumen.Archivos, LResumen.Graves, LResumen.Avisos, LResumen.Infos]));
    LTexto.AppendLine(TrF('Fuera: %d por debajo de %s, %d de archivos que no están en el índice, %d sin archivo.',
      [LResumen.PorDebajo, LNivel, LResumen.FueraDelIndice, LResumen.SinUbicacion]));
    if Length(LResumen.EjemplosFuera) > 0 then
      LTexto.AppendLine(TrF('No están en el índice, por ejemplo: %s', [string.Join('; ', LResumen.EjemplosFuera)]));
    if LResumen.Cerrados > 0 then
      LTexto.AppendLine(TrF('%d archivos que tenían hallazgos de esta herramienta ya no salen: pasan a no vigentes.',
        [LResumen.Cerrados]));
    LTexto.Append(TrF('Míralos con hallazgos familia=%s. Son la opinión de otra herramienta: pistas, no veredictos.',
      [LResumen.Familias]));
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;

function HerramientaAnalizarHallazgos(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LModo, LMotivo: string;
  LResultado: TResultadoEstatico;
  LMaxUnidades: Integer;
begin
  LModo := LowerCase(ArgumentoTexto(AArgumentos, 'modo'));
  if LModo = '' then
    LModo := 'estatico';
  if LModo = 'estado' then
    Exit(ResultadoTexto(TextoProcesoHallazgosIA(THallazgosIA.Info) + sLineBreak +
      TextoClasificacion(TClasificadorHallazgos.Info), False));
  if LModo = 'parar' then
  begin
    THallazgosIA.Parar;
    TClasificadorHallazgos.Parar;
    Exit(ResultadoTexto(Tr('Parada pedida: el análisis con modelo y la clasificación por tipo terminan al ' +
        'acabar lo que tengan en curso y conservan lo guardado.'), False));
  end;
  if (LModo <> 'estatico') and (LModo <> 'ia') and (LModo <> 'clasificar') then
    Exit(ResultadoTexto(Tr('modo debe ser estatico, ia, clasificar, estado o parar.'), True));
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  if LModo = 'clasificar' then
    Exit(ClasificarHallazgos(AArgumentos, LTrabajo));
  if LModo = 'estatico' then
  begin
    LResultado := THallazgosEstaticos.Recalcular(LTrabajo.Id);
    Exit(ResultadoTexto(TrF('Detectores estáticos sobre «%s»: %d unidades revisadas (%d sin cambios desde la ' +
        'última vez, %d no se pudieron leer), %d hallazgos, %d vigentes antes y %d ahora, en %d ms. Mira el ' +
        'resultado con hallazgos.', [LTrabajo.Nombre, LResultado.Archivos, LResultado.SinCambios, LResultado.NoLeidos,
      LResultado.Hallazgos, LResultado.VigentesAntes, LResultado.VigentesDespues, LResultado.Milisegundos]), False));
  end;

  // Con modelo: llama a Ollama o al proveedor de chat, así que pide confirmar y exige la búsqueda semántica.
  if not SemanticaDisponible then
    Exit(ResultadoTexto(Tr('El análisis con modelo exige SemanticaActiva=1 en MiGuguel.ini.'), True));
  if TAplicacion.ProveedorChat = nil then
    Exit(ResultadoTexto(Tr('No hay un modelo de chat configurado.'), True));
  LMaxUnidades := NumeroArgumento(AArgumentos, 'max_unidades', TAplicacion.Configuracion.HallazgosIAMaxUnidades, 1, 500);
  if not MarcaActiva(AArgumentos, 'confirmar') then
  begin
    if MarcaActiva(AArgumentos, 'desde_cero') then
      Exit(ResultadoTexto(TrF('Se mandarían al modelo %s hasta %d unidades de «%s» tras olvidar lo que ya se analizó ' +
        'con modelo en este trabajo (los hallazgos y su triaje se conservan), una a una y en segundo plano. Tarda y ' +
        'gasta modelo. Repite con confirmar=1 para lanzarlo.', [TAplicacion.ProveedorChat.NombreModelo, LMaxUnidades,
        LTrabajo.Nombre]), False));
    Exit(ResultadoTexto(TrF('Se mandarían al modelo %s hasta %d unidades de «%s» cuyo contenido haya cambiado desde la ' +
      'última vez, una a una y en segundo plano. Tarda y gasta modelo. Repite con confirmar=1 para lanzarlo.',
      [TAplicacion.ProveedorChat.NombreModelo, LMaxUnidades, LTrabajo.Nombre]), False));
  end;
  if THallazgosIA.EnMarcha then
    Exit(ResultadoTexto(TrF('Ya hay un análisis de IA en marcha (%s).', [THallazgosIA.Info.Trabajo]), True));
  // Lo ya analizado no se repite mientras el archivo no cambie: desde_cero lo olvida para revisarlo todo otra vez.
  if MarcaActiva(AArgumentos, 'desde_cero') then
    THallazgos.OlvidarAnalisis(LTrabajo.Id, THallazgos.FamiliaIa);
  if not THallazgosIA.Iniciar(LTrabajo.Id, LTrabajo.Nombre, TAplicacion.ProveedorChat, LMaxUnidades,
    TAplicacion.Configuracion.HallazgosIAMaxCaracteres, LMotivo) then
    Exit(ResultadoTexto(LMotivo, True));
  Result := ResultadoTexto(TrF('Análisis lanzado en segundo plano sobre «%s». Sigue su avance con ' +
      'analizar_hallazgos modo=estado y para con modo=parar. Un hallazgo solo se guarda si su cita está de ' +
      'verdad en el archivo.', [LTrabajo.Nombre]), False);
end;

function TextoPureza(const AInfo: TInfoPureza): string;
begin
  if AInfo.Estado = 'inactivo' then
    Exit(Tr('No se ha lanzado ninguna clasificación de pureza desde que arrancó MiGuguel.'));
  Result := TrF('Pureza de rutinas (%s) de «%s»: %s.', [AInfo.Modelo, AInfo.Trabajo, AInfo.Estado]) + ' ';
  if AInfo.Estado = 'buscando' then
    Exit(Result + Tr('Buscando las rutinas que faltan por clasificar.'));
  Result := Result +
    TrF('%d de %d rutinas clasificadas, %d dudosas, %d reutilizadas (solo se movieron) y %d saltadas ' +
      '(muy largas, ilegibles o sin respuesta válida).', [AInfo.Hechas, AInfo.Previstas, AInfo.Dudosas,
    AInfo.Reutilizadas, AInfo.Omitidas]);
  if AInfo.Error <> '' then
    Result := Result + ' ' + TrF('Error: %s', [AInfo.Error]);
end;

function HerramientaPurezaRutinas(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LModo, LClase, LMotivo, LUnidad: string;
  LResumen: TArray<TCuentaPureza>;
  LCuenta: TCuentaPureza;
  LLista: TArray<TPurezaRutina>;
  LRutina: TPurezaRutina;
  LTexto: TStringBuilder;
  LMaximo, LTotal, LPorcentaje: Integer;
begin
  LModo := LowerCase(ArgumentoTexto(AArgumentos, 'modo'));
  if LModo = '' then
    LModo := 'resumen';
  if LModo = 'estado' then
    Exit(ResultadoTexto(TextoPureza(TClasificadorPureza.Info), False));
  if LModo = 'parar' then
  begin
    TClasificadorPureza.Parar;
    Exit(ResultadoTexto(Tr('Parada pedida: la clasificación de pureza termina al acabar la rutina en curso y ' +
        'conserva lo hecho.'),
      False));
  end;
  if (LModo <> 'resumen') and (LModo <> 'listar') and (LModo <> 'lanzar') then
    Exit(ResultadoTexto(Tr('modo debe ser resumen, listar, lanzar, estado o parar.'), True));
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;

  if LModo = 'lanzar' then
  begin
    if not (SemanticaDisponible and Assigned(TAplicacion.Configuracion) and TAplicacion.Configuracion.DecisionActiva) then
      Exit(ResultadoTexto(Tr('Clasificar la pureza exige SemanticaActiva=1 y DecisionActiva=1 en MiGuguel.ini, ' +
          'y un modelo de decisión en Ollama (DecisionModelo, d1:3b por defecto).'), True));
    LMaximo := NumeroArgumento(AArgumentos, 'max_rutinas', 300, 1, 5000);
    if not MarcaActiva(AArgumentos, 'confirmar') then
      Exit(ResultadoTexto(TrF('Se mandarían al modelo de decisión %s hasta %d rutinas de «%s» que no estén ' +
          'clasificadas con su código actual, una a una y en segundo plano (con d1:3b, alrededor de medio ' +
          'segundo cada una). Las que solo se movieron reutilizan su clase sin llamar al modelo. Repite con ' +
          'confirmar=1 para lanzarlo.', [TAplicacion.ProveedorDecision.NombreModelo, LMaximo, LTrabajo.Nombre]), False));
    if not TClasificadorPureza.Iniciar(LTrabajo.Id, LTrabajo.Nombre, TAplicacion.ProveedorDecision, LMaximo,
      ConfianzaMinimaDecision / 100, LMotivo) then
      Exit(ResultadoTexto(LMotivo, True));
    Exit(ResultadoTexto(TrF('Clasificación de pureza lanzada en segundo plano sobre «%s». Sigue su avance con ' +
        'pureza_rutinas modo=estado y mira el resultado con modo=resumen o modo=listar.', [LTrabajo.Nombre]), False));
  end;

  LTexto := TStringBuilder.Create;
  try
    if LModo = 'resumen' then
    begin
      LResumen := TPurezaRutinas.Resumen(LTrabajo.Id, ConfianzaMinimaDecision / 100);
      if Length(LResumen) = 0 then
        Exit(ResultadoTexto(TrF('«%s» no tiene rutinas clasificadas por pureza. Lánzalo con pureza_rutinas ' +
            'modo=lanzar confirmar=1.', [LTrabajo.Nombre]), False));
      LTotal := 0;
      for LCuenta in LResumen do
        Inc(LTotal, LCuenta.Cuenta);
      LTexto.AppendLine(TrF('Pureza de las rutinas de «%s» (%d clasificadas):', [LTrabajo.Nombre, LTotal]));
      for LCuenta in LResumen do
        LTexto.AppendLine('  ' + LCuenta.Clase + ': ' + IntToStr(LCuenta.Cuenta) +
          IfThen(LCuenta.Dudosas > 0, ' ' + TrF('(%d dudosas)', [LCuenta.Dudosas]), ''));
      LTexto.AppendLine(Tr('Es una pista de un modelo de decisión, no una prueba: mira el código antes de ' +
          'fiarte. Detalle con modo=listar.'));
      Exit(ResultadoTexto(LTexto.ToString, False));
    end;

    LClase := LowerCase(Trim(ArgumentoTexto(AArgumentos, 'clase')));
    if (LClase <> '') and not TPurezaRutinas.ClaseValida(LClase) then
      Exit(ResultadoTexto(Tr('clase debe ser pura, lee_estado o efectos.'), True));
    LUnidad := Trim(ArgumentoTexto(AArgumentos, 'unidad'));
    LLista := TPurezaRutinas.Listar(LTrabajo.Id, LClase, LUnidad,
      NumeroArgumento(AArgumentos, 'limite', 50, 1, TPurezaRutinas.MaxListado));
    if Length(LLista) = 0 then
      Exit(ResultadoTexto(TrF('Ninguna rutina clasificada con ese filtro en «%s».', [LTrabajo.Nombre]), False));
    LTexto.AppendLine(TrF('%d rutinas de «%s», por unidad y línea:', [Length(LLista), LTrabajo.Nombre]));
    for LRutina in LLista do
    begin
      LPorcentaje := Integer(Round(LRutina.Confianza * 100));
      LTexto.AppendLine('  ' + ChangeFileExt(ExtractFileName(LRutina.Ruta), '') + ':' + IntToStr(LRutina.Linea) + ' ' +
        LRutina.Rutina + ' · ' + LRutina.Clase + ' (' + IntToStr(LPorcentaje) + ' %' +
        IfThen(LPorcentaje < ConfianzaMinimaDecision, ', ' + Tr('dudosa'), '') + ')');
    end;
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;

function Segundos(AValor: Double): string;
begin
  Result := FormatFloat('0.0', AValor, TFormatSettings.Invariant) + ' s';
end;

function TextoEvaluacion(const AEvaluacion: TEvaluacion; const AModeloRespuesta, APromptRespuesta: string): string;
const
  MaxCaracteresRespuesta = 4000;
  MaxGrupos = 12;
var
  LResultados: TArray<TResultadoEvaluacion>;
  LResultado: TResultadoEvaluacion;
  LGrupos: TArray<TGrupoConsenso>;
  LGrupo: TGrupoConsenso;
  LSalida: TStringBuilder;
  LPrompt, LUltimo: string;
  LPrompts: TArray<string>;
  LRapidez: string;
  LMostrados, LSueltos: Integer;
begin
  LResultados := TEvaluaciones.Resultados(AEvaluacion.Id);
  LSalida := TStringBuilder.Create;
  try
    if AEvaluacion.Fin <> '' then
      LSalida.AppendLine(TrF('Evaluación #%d de %s: %s. Inicio %s, fin %s. Contexto %d.', [AEvaluacion.Id,
        ExtractFileName(AEvaluacion.Ruta), AEvaluacion.Estado, AEvaluacion.Inicio, AEvaluacion.Fin, AEvaluacion.Contexto]))
    else
      LSalida.AppendLine(TrF('Evaluación #%d de %s: %s. Inicio %s. Contexto %d.', [AEvaluacion.Id,
        ExtractFileName(AEvaluacion.Ruta), AEvaluacion.Estado, AEvaluacion.Inicio, AEvaluacion.Contexto]));
    LSalida.AppendLine(TrF('Modelos: %s. Prompts: %s.', [AEvaluacion.Modelos, AEvaluacion.Prompts]));
    if AEvaluacion.Error <> '' then
      LSalida.AppendLine(TrF('Error: %s', [AEvaluacion.Error]));
    LSalida.AppendLine('');
    LUltimo := '';
    for LResultado in LResultados do
    begin
      if LResultado.Modelo <> LUltimo then
      begin
        LUltimo := LResultado.Modelo;
        LSalida.AppendLine(LResultado.Modelo + ':');
      end;
      if LResultado.Tipo = 'hola' then
      begin
        if LResultado.Error <> '' then
          LSalida.AppendLine('  ' + TrF('hola: FALLÓ (%s); no se le hicieron preguntas.', [LResultado.Error]))
        else
          LSalida.AppendLine('  ' + TrF('hola: %s (carga del modelo %s).', [Segundos(LResultado.EsperaS),
            Segundos(LResultado.CargaS)]));
        Continue;
      end;
      LRapidez := '';
      if LResultado.SalidaS > 0 then
        LRapidez := ', ' + FormatFloat('0.0', LResultado.SalidaTok / LResultado.SalidaS, TFormatSettings.Invariant) + ' tok/s';
      LSalida.Append('  ' + LResultado.Prompt + ': ' + Segundos(LResultado.EsperaS));
      if LResultado.Tramos > 1 then
        LSalida.Append(' ' + TrF('en %d tramos', [LResultado.Tramos]));
      LSalida.Append(TrF('%s, %d tok leídos, %d generados', [LRapidez, LResultado.EntradaTok, LResultado.SalidaTok]));
      if LResultado.RazonFin <> '' then
        LSalida.Append(TrF(', fin %s', [LResultado.RazonFin]));
      if LResultado.Pensamiento > 0 then
        LSalida.Append(TrF(', razonó %d caracteres', [LResultado.Pensamiento]));
      if LResultado.Vacias > 0 then
        LSalida.Append(TrF(', %d respuesta(s) VACÍA(S)', [LResultado.Vacias]));
      if TEvaluadorModelos.EsDeHallazgos(LResultado.Prompt) then
        LSalida.Append(TrF(', %d hallazgos (%d con cita válida, %d con cita inventada)', [LResultado.Hallazgos,
          LResultado.Validos, LResultado.Inventados]));
      if LResultado.Error <> '' then
        LSalida.Append(TrF('. FALLÓ: %s', [LResultado.Error]));
      LSalida.AppendLine('.');
    end;

    LGrupos := TEvaluadorModelos.Consenso(TEvaluaciones.Hallazgos(AEvaluacion.Id));
    LPrompts := nil;
    for LGrupo in LGrupos do
    begin
      LPrompt := LGrupo.Prompt;
      if (Length(LPrompts) = 0) or (LPrompts[Length(LPrompts) - 1] <> LPrompt) then
        LPrompts := LPrompts + [LPrompt];
    end;
    for LPrompt in LPrompts do
    begin
      LSalida.AppendLine('');
      LSalida.AppendLine(TrF('Consenso de %s (líneas con cita válida, las más respaldadas primero):', [LPrompt]));
      LMostrados := 0;
      LSueltos := 0;
      for LGrupo in LGrupos do
      begin
        if LGrupo.Prompt <> LPrompt then
          Continue;
        if (Length(LGrupo.Modelos) < 2) and (LMostrados >= MaxGrupos) then
        begin
          Inc(LSueltos);
          Continue;
        end;
        Inc(LMostrados);
        LSalida.AppendLine(TrF('- línea %d (%d modelo(s): %s): %s > %s', [LGrupo.Linea, Length(LGrupo.Modelos),
          string.Join(', ', LGrupo.Modelos), LGrupo.Texto, Copy(LGrupo.Cita, 1, 100)]));
      end;
      if LSueltos > 0 then
        LSalida.AppendLine(TrF('(y %d líneas más señaladas por un solo modelo)', [LSueltos]));
    end;

    if AModeloRespuesta <> '' then
      for LResultado in LResultados do
        if (LResultado.Tipo = 'pregunta') and SameText(LResultado.Modelo, AModeloRespuesta) and
          ((APromptRespuesta = '') or SameText(LResultado.Prompt, APromptRespuesta)) then
        begin
          LSalida.AppendLine('');
          LSalida.AppendLine(TrF('Respuesta de %s a %s:', [LResultado.Modelo, LResultado.Prompt]));
          LSalida.AppendLine(Copy(LResultado.Respuesta, 1, MaxCaracteresRespuesta));
          if Length(LResultado.Respuesta) > MaxCaracteresRespuesta then
            LSalida.AppendLine(TrF('(recortada a %d caracteres)', [MaxCaracteresRespuesta]));
        end;
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

function TextoEstadoEvaluacion(const AInfo: TInfoEvaluacion): string;
begin
  if AInfo.Estado = 'inactivo' then
    Exit(Tr('No se ha lanzado ninguna evaluación de modelos desde que arrancó MiGuguel.'));
  Result := TrF('Evaluación #%d de %s: %s. %d modelo(s), %d de %d llamadas hechas.', [AInfo.EvaluacionId,
    AInfo.Archivo, AInfo.Estado, AInfo.ModelosTotal, AInfo.Hechas, AInfo.Previstas]);
  if AInfo.Modelo <> '' then
    Result := Result + ' ' + TrF('Ahora: %s (%s).', [AInfo.Modelo, AInfo.Fase]);
  if AInfo.Error <> '' then
    Result := Result + ' ' + TrF('Error: %s', [AInfo.Error]);
  Result := Result + ' ' + Tr('Resultado con evaluar_modelos modo=resultado.');
end;

function HerramientaAuditarSesion(AArgumentos: TJSONObject): TJSONObject;
var
  LCliente: string;
  LHoras: Integer;
  LEventos: TArray<TEventoAuditoria>;
begin
  LCliente := Trim(ArgumentoTexto(AArgumentos, 'cliente'));
  LHoras := NumeroArgumento(AArgumentos, 'horas', 8, 1, 720);
  // La ventana se mide hacia atrás desde ahora, con el mismo formato de fecha con que se guarda la auditoría.
  LEventos := TAuditoriaMcp.Desde(LCliente, FormatDateTime('yyyy-mm-dd hh:nn:ss', Now - LHoras / 24),
    TAuditoriaMcp.MaxListado);
  Result := ResultadoTexto(TAnalisisSesion.Analizar(LEventos, LCliente, LHoras), False);
end;

function HerramientaAuditoriaMcp(AArgumentos: TJSONObject): TJSONObject;
var
  LOrigen: TOrigenAuditoria;
  LEventos: TArray<TEventoAuditoria>;
  LEvento: TEventoAuditoria;
  LSalida: TStringBuilder;
  LResultado: string;
begin
  LResultado := LowerCase(ArgumentoTexto(AArgumentos, 'resultado'));
  if (LResultado <> '') and (LResultado <> 'ok') and (LResultado <> 'error') and (LResultado <> 'rechazada') and
    (LResultado <> 'tiempo_agotado') and (LResultado <> 'desconocida') then
    Exit(ResultadoTexto(Tr('resultado debe ser ok, error, rechazada, tiempo_agotado o desconocida.'), True));
  if not TAuditoriaMcp.OrigenDeTexto(ArgumentoTexto(AArgumentos, 'origen'), oaAgentes, LOrigen) then
    Exit(ResultadoTexto(Tr('origen debe ser agentes, web, a2a o todos.'), True));
  LEventos := TAuditoriaMcp.Listar(ArgumentoTexto(AArgumentos, 'herramienta'), LResultado,
    NumeroArgumento(AArgumentos, 'limite', 30, 1, TAuditoriaMcp.MaxListado), LOrigen);
  if Length(LEventos) = 0 then
    Exit(ResultadoTexto(TrF('No hay llamadas anotadas con ese filtro (%d en total).', [TAuditoriaMcp.Total]), False));
  LSalida := TStringBuilder.Create;
  try
    LSalida.AppendLine(TrF('Auditoría de las llamadas al MCP, las más recientes primero (%d de %d). Cada una guarda ' +
      'un hash y un resumen redactado de los argumentos, no la respuesta.', [Length(LEventos), TAuditoriaMcp.Total]) +
      IfThen(LOrigen = oaAgentes, ' ' + Tr('Solo las de los agentes; origen=todos añade las de las páginas web y A2A.'),
      ''));
    for LEvento in LEventos do
    begin
      LSalida.Append(LEvento.Fecha + ' ' + LEvento.Herramienta + ' [' + IfThen(LEvento.Riesgo <> '', LEvento.Riesgo, '?') +
        '] ' + LEvento.Resultado + ' ' + IntToStr(LEvento.Ms) + ' ms');
      if LEvento.Trabajo <> '' then
        LSalida.Append(' · ' + TrF('trabajo %s', [LEvento.Trabajo]));
      if LEvento.Cliente <> '' then
        LSalida.Append(' · ' + LEvento.Cliente);
      if LEvento.Resumen <> '' then
        LSalida.Append(' · ' + LEvento.Resumen);
      if LEvento.Motivo <> '' then
        LSalida.Append(' · ' + LEvento.Motivo);
      LSalida.AppendLine('');
    end;
    Result := ResultadoTexto(LSalida.ToString, False);
  finally
    LSalida.Free;
  end;
end;

function HerramientaIncorporacion(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result = nil then
    Result := ResultadoTexto(TIncorporacion.Documento(LTrabajo), False);
end;
function HerramientaSecretos(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result = nil then
    Result := ResultadoTexto(TBusquedaSecretos.Informe(LTrabajo), False);
end;
function HerramientaExplicarRutina(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LNombre, LFuente, LError, LRespuesta: string;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'name', LNombre);
  if Result <> nil then
    Exit;
  if not SemanticaDisponible then
    Exit(ResultadoTexto(Tr('Explicar una rutina necesita SemanticaActiva=1 en MiGuguel.ini.'), True));
  if TAplicacion.ProveedorChat = nil then
    Exit(ResultadoTexto(Tr('Explicar una rutina necesita un modelo de chat: pon OllamaModeloChat en ' +
        'MiGuguel.ini.'), True));
  if not TExplicarRutina.Fuente(LTrabajo.Id, LNombre, LFuente, LError) then
    Exit(ResultadoTexto(LError, True));
  LRespuesta := TAplicacion.ProveedorChat.Responder(TCatalogoPrompts.Texto(TCatalogoPrompts.ExplicarRutina), LFuente);
  Result := ResultadoTexto(LRespuesta + sLineBreak + sLineBreak +
    Tr('Es una explicación del modelo: compárala con el código antes de fiarte.'), False);
end;
/// <summary>Los ids de archivo del argumento «ids», separados por comas, espacios o punto y coma. Lo que no es número se ignora.</summary>
function IdsDeArgumento(AArgumentos: TJSONObject): TArray<Integer>;
var
  LLista: TList<Integer>;
  LParte: string;
  LNumero: Integer;
begin
  LLista := TList<Integer>.Create;
  try
    for LParte in ArgumentoTexto(AArgumentos, 'ids').Split([',', ';', ' ']) do
      if TryStrToInt(Trim(LParte), LNumero) then
        LLista.Add(LNumero);
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

function HerramientaEstadoDeCambios(AArgumentos: TJSONObject): TJSONObject;
const
  MaxFuentes = 8;
var
  LRaiz, LRutaIni, LProblema, LValor: string;
  LDatos: TDatosCambios;
  LCambio: TCambioIni;
  LClave: TClaveIni;
  LTexto: TStringBuilder;
  LProblemas: TArray<string>;
  LFuente: string;
  LArbol: TArbolGit;
  I: Integer;

  // Un secreto no se escribe en la respuesta, ni antes ni ahora: solo que cambió.
  function Mostrar(const ANombre, AValor: string): string;
  begin
    if TClavesIni.Buscar(ANombre, LClave) and (LClave.Tipo = tcSecreto) then
      Result := Tr('(secreto)')
    else if AValor = '' then
      Result := Tr('(vacío)')
    else
      Result := AValor;
  end;

begin
  // Mira el programa en marcha y su carpeta (la del ejecutable): nada de lo que se lee viene del cliente.
  LRaiz := ExcludeTrailingPathDelimiter(TAplicacion.RutaBase);
  LRutaIni := TPath.Combine(LRaiz, TConfiguracion.NombreArchivoIni);
  LDatos := TEstadoDeCambios.Recoger(LRaiz, LRutaIni, MaxFuentes);
  LProblemas := TEstadoDeCambios.Problemas(LDatos);

  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('Programa en marcha: %s en %s', [ExtractFileName(ParamStr(0)), LRaiz]));
    LTexto.Append('  ').AppendLine(TrF('arrancó el %s', [FormatDateTime('yyyy-mm-dd hh:nn:ss', LDatos.ProcesoInicio)]));
    LTexto.Append('  ').AppendLine(TrF('ejecutable en disco compilado el %s', [FormatDateTime('yyyy-mm-dd hh:nn:ss',
      LDatos.EjecutableFecha)]));
    if LDatos.Git.Valida then
      LTexto.AppendLine(TrF('Último movimiento de HEAD: %s · %s · %s', [FormatDateTime('yyyy-mm-dd hh:nn:ss',
        LDatos.Git.Fecha), LDatos.Git.Hash, LDatos.Git.Mensaje]))
    else
      LTexto.AppendLine(Tr('Último movimiento de HEAD: no hay repositorio git legible en esa carpeta.'));
    if LDatos.FuentesTotal > 0 then
    begin
      LTexto.AppendLine(TrF('Fuentes más nuevos que el ejecutable: %d (los más recientes primero):', [LDatos.FuentesTotal]));
      for LFuente in LDatos.FuentesNuevos do
        LTexto.Append('  ').AppendLine(LFuente);
      if LDatos.FuentesTotal > Length(LDatos.FuentesNuevos) then
        LTexto.Append('  ').AppendLine(TrF('... y %d más.', [LDatos.FuentesTotal - Length(LDatos.FuentesNuevos)]));
    end
    else
      LTexto.AppendLine(Tr('Fuentes más nuevos que el ejecutable: ninguno.'));
    if not LDatos.HayInstantanea then
      LTexto.AppendLine(Tr('MiGuguel.ini: este programa no guardó cómo estaba el .ini al arrancar, así que no ' +
          'se pueden comparar sus claves.'))
    else if Length(LDatos.CambiosIni) = 0 then
      LTexto.AppendLine(Tr('MiGuguel.ini: sin claves distintas de las del arranque.'))
    else
    begin
      LTexto.AppendLine(Tr('MiGuguel.ini: claves distintas de las del arranque (valen al reiniciar):'));
      for LCambio in LDatos.CambiosIni do
      begin
        LTexto.Append('  ').Append(LCambio.Clave).Append(': ');
        case LCambio.Tipo of
          tciCambiada:
            LTexto.Append(Mostrar(LCambio.Clave, LCambio.Antes)).Append(' -> ').AppendLine(Mostrar(LCambio.Clave, LCambio.Ahora));
          tciAnadida:
            LTexto.AppendLine(TrF('añadida: %s', [Mostrar(LCambio.Clave, LCambio.Ahora)]));
        else
          LTexto.AppendLine(TrF('quitada (valía %s)', [Mostrar(LCambio.Clave, LCambio.Antes)]));
        end;
      end;
    end;

    // Las líneas «clave: valor» (git, herramientas, esquema) son lo que toma el hook de arranque (tools\hook-contexto.ps1): no cambies sus nombres.
    LArbol := TEstadoDeCambios.ArbolGit(LRaiz, 5);
    LTexto.AppendLine(Tr('Estado real ahora (no te fíes de notas viejas):'));
    if not LArbol.Valido then
      LTexto.Append('git: ').AppendLine(Tr('no se pudo leer el árbol (sin repositorio o git no responde).'))
    else if LArbol.Total = 0 then
      LTexto.Append('git: ').AppendLine(Tr('árbol limpio, todo lo hecho está en commits.'))
    else
      LTexto.Append('git: ').AppendLine(TrF('%d archivo(s) con cambios sin commit (los primeros: %s).', [LArbol.Total,
        string.Join(', ', LArbol.Primeros)]));
    LTexto.Append('herramientas: ').AppendLine(TrF('%d en el catálogo de esta compilación.',
      [Integer(Length(TCatalogoHerramientas.Todas))]));
    LTexto.Append('esquema: ').AppendLine(TrF('v%d es el que espera este programa; aplicación %s', [VersionEsquemaActual,
      TAplicacion.VersionAplicacion]));

    if Length(LProblemas) = 0 then
      LTexto.Append('RESULTADO: ').Append(Tr('al día. El ejecutable no es anterior a ningún fuente, el proceso corre el ' +
        'ejecutable que hay en disco y el .ini no ha cambiado desde el arranque.'))
    else
    begin
      LTexto.Append('RESULTADO: ').AppendLine(Tr('NO está al día.'));
      for I := 0 to Integer(Length(LProblemas)) - 1 do
      begin
        LProblema := LProblemas[I];
        LTexto.Append(I + 1).Append('. ').AppendLine(LProblema);
      end;
    end;
    LValor := LTexto.ToString;
    Result := ResultadoTexto(LValor.TrimRight, False);
  finally
    LTexto.Free;
  end;
end;
/// <summary>
/// uso_herramientas con por=semana o por=cliente: las llamadas de la auditoría agrupadas por semana y agente, o solo por
/// agente, con la fecha desde la que hay datos.
/// </summary>
function UsoDeLaAuditoria(const APor: string): TJSONObject;
var
  LResumenes: TArray<TResumenUso>;
  LResumen: TResumenUso;
  LPrimera: string;
  LTexto: TStringBuilder;
begin
  LPrimera := TAuditoriaMcp.PrimeraLlamada;
  if LPrimera = '' then
    Exit(ResultadoTexto(Tr('Todavía no hay llamadas anotadas en la auditoría.'), False));
  LResumenes := TAuditoriaMcp.Resumir(TAuditoriaMcp.UsoAgrupado, APor = 'semana');
  LTexto := TStringBuilder.Create;
  try
    if APor = 'semana' then
      LTexto.AppendLine(TrF('Llamadas por semana (lunes) y agente, según la auditoría, desde %s:', [LPrimera]))
    else
      LTexto.AppendLine(TrF('Llamadas por agente, según la auditoría, desde %s:', [LPrimera]));
    for LResumen in LResumenes do
    begin
      LTexto.Append('- ');
      if APor = 'semana' then
        LTexto.Append(LResumen.Semana).Append(' · ');
      if APor <> 'semana' then
        LTexto.Append(TrF('%s: %d llamadas, %d herramientas distintas, %d con error (de %s a %s)', [LResumen.Agente,
          LResumen.Llamadas, LResumen.Herramientas, LResumen.Errores, LResumen.Primera, LResumen.Ultima]))
      else
        LTexto.Append(TrF('%s: %d llamadas, %d herramientas distintas, %d con error', [LResumen.Agente,
          LResumen.Llamadas, LResumen.Herramientas, LResumen.Errores]));
      LTexto.AppendLine;
    end;
    Result := ResultadoTexto(LTexto.ToString.TrimRight, False);
  finally
    LTexto.Free;
  end;
end;

function HerramientaUsoHerramientas(AArgumentos: TJSONObject; AListaHerramientas: TFunc<TJSONObject>): TJSONObject;
var
  LPor: string;
  LUsos: TArray<TUsoHerramienta>;
  LUso: TUsoHerramienta;
  LLista: TJSONObject;
  LHerramientas: TJSONArray;
  LTexto: TStringBuilder;
  LNombre: string;
  LUsadas: TDictionary<string, Boolean>;
  LOtros: TArray<TUsoHerramienta>;
  LOrigen: TOrigenUso;
  I: Integer;
begin
  LPor := LowerCase(Trim(ArgumentoTexto(AArgumentos, 'por')));
  if (LPor = 'agente') then
    LPor := 'cliente';
  if LPor <> '' then
  begin
    if (LPor <> 'semana') and (LPor <> 'cliente') then
      Exit(ResultadoTexto(Tr('El argumento «por» debe ser semana o cliente (o no ponerse).'), True));
    Exit(UsoDeLaAuditoria(LPor));
  end;
  LUsos := TUsoMcp.Listar;
  LUsadas := TDictionary<string, Boolean>.Create;
  LTexto := TStringBuilder.Create;
  LLista := AListaHerramientas();
  try
    LTexto.AppendLine(Tr('Herramientas usadas, de más a menos:'));
    for LUso in LUsos do
    begin
      LUsadas.AddOrSetValue(LUso.Nombre, True);
      LTexto.Append('- ').AppendLine(TrF('%s: %d llamadas (última: %s)', [LUso.Nombre, LUso.Llamadas, LUso.Ultimo]));
    end;
    if Length(LUsos) = 0 then
      LTexto.AppendLine(Tr('- Ninguna todavía.'));
    LTexto.AppendLine;
    LTexto.AppendLine(Tr('Herramientas sin usar desde que se mide:'));
    LHerramientas := LLista.GetValue('tools') as TJSONArray;
    for I := 0 to LHerramientas.Count - 1 do
    begin
      LNombre := (LHerramientas.Items[I] as TJSONObject).GetValue('name').Value;
      if not LUsadas.ContainsKey(LNombre) then
        LTexto.Append('- ').AppendLine(LNombre);
    end;
    // Lo de la web y A2A va aparte: no hace pasar por usada una herramienta que ningún agente pide.
    LOtros := TUsoMcp.ListarOrigen(ouWeb) + TUsoMcp.ListarOrigen(ouA2A);
    if Length(LOtros) > 0 then
    begin
      LTexto.AppendLine;
      LTexto.AppendLine(Tr('Llamadas desde la web y por A2A (no cuentan arriba):'));
      for LOrigen in [ouWeb, ouA2A] do
        for LUso in TUsoMcp.ListarOrigen(LOrigen) do
          LTexto.Append('- ').Append(TUsoMcp.NombreOrigen(LOrigen)).Append(' ').Append(LUso.Nombre).Append(': ')
            .AppendLine(TrF('%d llamadas', [LUso.Llamadas]));
    end;
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LLista.Free;
    LTexto.Free;
    LUsadas.Free;
  end;
end;


function HerramientaPantallas(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LEnlaces: TArray<TEnlacePantalla>;
  LEnlace: TEnlacePantalla;
  LFormulario: string;
  LTexto: TStringBuilder;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  LEnlaces := TPantallas.Mapa(LTrabajo.Id);
  if Length(LEnlaces) = 0 then
    Exit(ResultadoTexto(TrF('No hay formularios con eventos indexados en «%s».', [LTrabajo.Nombre]), False));
  LTexto := TStringBuilder.Create;
  try
    LFormulario := '';
    for LEnlace in LEnlaces do
    begin
      if LEnlace.Formulario <> LFormulario then
      begin
        LFormulario := LEnlace.Formulario;
        LTexto.Append('## ').AppendLine(LFormulario);
      end;
      LTexto.Append('- ').Append(LEnlace.Evento).Append(' → ');
      if LEnlace.Unidad = '' then
        LTexto.AppendLine(Tr('(sin manejador: el evento apunta a código que no existe)'))
      else
        LTexto.Append(LEnlace.Unidad).Append(':').Append(LEnlace.Linea).AppendLine;
    end;
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


function HerramientaSinPrueba(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LUnidades: TArray<TSinPrueba>;
  LUnidad: TSinPrueba;
  LTexto: TStringBuilder;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  LUnidades := TCalidad.SinPrueba(LTrabajo.Id);
  if Length(LUnidades) = 0 then
    Exit(ResultadoTexto(Tr('Todas las unidades con rutinas tienen algún test que las nombra.'), False));
  LTexto := TStringBuilder.Create;
  try
    if AvisoIndice(LTrabajo.Nombre) <> '' then
      LTexto.AppendLine(AvisoIndice(LTrabajo.Nombre)).AppendLine;
    LTexto.AppendLine(Tr('Unidades sin ningún test que nombre sus rutinas (una pista, no un veredicto):'));
    for LUnidad in LUnidades do
      LTexto.Append('- ').Append(LUnidad.Ruta).Append(' · ').AppendLine(TrF('%d símbolos', [LUnidad.Simbolos]));
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


function HerramientaConstantes(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LRepetidos: TArray<TLiteralRepetido>;
  LRepetido: TLiteralRepetido;
  LTexto: TStringBuilder;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  LRepetidos := TCalidad.Repetidos(LTrabajo.Id, LTrabajo.RutaRaiz);
  if Length(LRepetidos) = 0 then
    Exit(ResultadoTexto(Tr('No hay números ni textos repetidos en varias unidades.'), False));
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(Tr('Valores repetidos en varias unidades: candidatos a constante con nombre:'));
    for LRepetido in LRepetidos do
      LTexto.Append('- ').AppendLine(TrF('%s · %d apariciones en %d unidades', [LRepetido.Valor, LRepetido.Apariciones,
        LRepetido.Unidades]));
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


function HerramientaCopiasProyectos(AArgumentos: TJSONObject): TJSONObject;
var
  LCopias: TArray<TCopiaEntreProyectos>;
  LCopia: TCopiaEntreProyectos;
  LTexto: TStringBuilder;
begin
  LCopias := TCalidad.CopiasEntreProyectos(ArgumentoEnteroEntre(AArgumentos, 'limit', 20, 1, 100));
  if Length(LCopias) = 0 then
    Exit(ResultadoTexto(Tr('No hay rutinas idénticas en proyectos distintos.'), False));
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(Tr('Pares de archivos de proyectos distintos con rutinas idénticas en forma (nombre, ' +
        'firma y longitud), de más a menos rutinas iguales:'));
    for LCopia in LCopias do
    begin
      if LCopia.Cantidad = 1 then
        LTexto.Append('- ').Append(Tr('1 rutina igual'))
      else
        LTexto.Append('- ').Append(TrF('%d rutinas iguales', [LCopia.Cantidad]));
      LTexto.Append(' · ').Append(LCopia.RutaA).Append(' ↔ ').Append(LCopia.RutaB).Append(' (').Append(LCopia.Nombres)
        .AppendLine(')');
    end;
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


function HerramientaAtajos(AArgumentos: TJSONObject): TJSONObject;
var
  LAtajos: TArray<TAtajo>;
  LAtajo: TAtajo;
  LTexto: TStringBuilder;
begin
  LAtajos := TCalidad.Atajos(ArgumentoEnteroEntre(AArgumentos, 'limit', 20, 1, 100));
  if Length(LAtajos) = 0 then
    Exit(ResultadoTexto(Tr('Todavía no hay búsquedas con clic registrado.'), False));
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(Tr('Búsquedas que llevaron a un archivo, de más a menos abiertas:'));
    for LAtajo in LAtajos do
      LTexto.Append('- «').Append(LAtajo.Consulta).Append('» → ').Append(LAtajo.Ruta).Append(' ')
        .AppendLine(TrF('(%d veces)', [LAtajo.Veces]));
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


function HerramientaUnidadesDios(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LUnidades: TArray<TUnidadDios>;
  LUnidad: TUnidadDios;
  LTexto: TStringBuilder;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  LUnidades := TDiagnostico.Dioses(LTrabajo.Id);
  if Length(LUnidades) = 0 then
    Exit(ResultadoTexto(Tr('Ninguna unidad tiene tantas rutinas y de tantos tipos como para llamarla «dios».'), False));
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(Tr('Unidades con demasiadas responsabilidades, de más a menos:'));
    for LUnidad in LUnidades do
      LTexto.Append('- [').Append(LUnidad.Puntuacion).Append('] ').Append(LUnidad.Ruta).Append(' · ')
        .AppendLine(TrF('%d rutinas en %d grupos de nombres', [LUnidad.Rutinas, LUnidad.Prefijos]));
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


/// <summary>
/// Impacto de archivos .pas editados que aún no están indexados. Las rutas deben ser absolutas, existir y estar dentro
/// de la raíz del trabajo: el servidor no lee nada fuera de él.
/// </summary>
function HerramientaNombresMejorables(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LNombres: TArray<TNombreMejorable>;
  LNombre: TNombreMejorable;
  LTexto: TStringBuilder;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  LNombres := TDiagnostico.Mejorables(LTrabajo.Id);
  if Length(LNombres) = 0 then
    Exit(ResultadoTexto(Tr('No hay nombres genéricos muy usados.'), False));
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(Tr('Nombres poco claros que se usan mucho. Un nombre que diga qué representa ayuda a ' +
        'quien llega:'));
    for LNombre in LNombres do
      LTexto.Append('- ').Append(LNombre.Nombre).Append(' · ').Append(LNombre.Ruta).Append(' · ')
        .AppendLine(TrF('usos: %d', [LNombre.Usos]));
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


function HerramientaCoberturaTests(AArgumentos: TJSONObject): TJSONObject;
var
  LNombreTrabajo: string;
  LTrabajo: TTrabajo;
  LPuntos: TArray<TPuntoCobertura>;
  LPunto: TPuntoCobertura;
  LTexto: TStringBuilder;
  LPorcentaje: Integer;
begin
  Result := Obligatorio(AArgumentos, 'root', LNombreTrabajo);
  if Result <> nil then
    Exit;
  if not TrabajoPorNombre(LNombreTrabajo, LTrabajo) then
    Exit(ResultadoTexto(TrF('No hay ningún trabajo llamado «%s».', [LNombreTrabajo]), True));
  LPuntos := TInstantaneas.Cobertura(LTrabajo.Id, EnsureRange(ArgumentoEntero(AArgumentos, 'limit', 10), 1, 30));
  if Length(LPuntos) = 0 then
    Exit(ResultadoTexto(TrF('Sin indexaciones guardadas para «%s».', [LNombreTrabajo]), False));
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(Tr('Rutinas llamadas desde algún test, por indexación (aproximación de cobertura):'));
    for LPunto in LPuntos do
    begin
      LPorcentaje := 0;
      if LPunto.Total > 0 then
        LPorcentaje := Integer(Round(100 * LPunto.ConTest / LPunto.Total));
      LTexto.Append('- ').Append(LPunto.Corrida).Append(': ')
        .AppendLine(TrF('%d de %d (%d%%)', [LPunto.ConTest, LPunto.Total, LPorcentaje]));
    end;
    LTexto.AppendLine(Tr('Es una aproximación: cuenta llamadas desde archivos de tests, no líneas ejecutadas.'));
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


function HerramientaCodigoDificil(AArgumentos: TJSONObject): TJSONObject;
var
  LNombreTrabajo: string;
  LTrabajo: TTrabajo;
  LRutinas: TArray<TRutinaDificil>;
  LRutina: TRutinaDificil;
  LTexto: TStringBuilder;
begin
  Result := Obligatorio(AArgumentos, 'root', LNombreTrabajo);
  if Result <> nil then
    Exit;
  if not TrabajoPorNombre(LNombreTrabajo, LTrabajo) then
    Exit(ResultadoTexto(TrF('No hay ningún trabajo llamado «%s».', [LNombreTrabajo]), True));
  LRutinas := TCodigoDificil.Ranking(LTrabajo.Id, ArgumentoEnteroEntre(AArgumentos, 'limit', 20, 1, 100));
  if Length(LRutinas) = 0 then
    Exit(ResultadoTexto(TrF('No hay rutinas indexadas en «%s».', [LNombreTrabajo]), False));
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(Tr('Puntuación: 1 por cada 10 líneas (máx. 10), 1 por cada 5 usos (máx. 5) y 5 si es ' +
        'larga y nadie la ha anotado.'));
    for LRutina in LRutinas do
      LTexto.Append('- [').Append(LRutina.Puntuacion).Append('] ').Append(LRutina.Nombre).Append(' · ')
        .Append(LRutina.Ruta).Append(' · ').AppendLine(TrF('%d líneas, %d usos, %d notas', [LRutina.Lineas,
        LRutina.Usos, LRutina.Notas]));
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


function HerramientaCompararTrabajos(AArgumentos: TJSONObject): TJSONObject;
const
  MaximoLineas = 40;

  procedure Listar(const ATitulo: string; const AEntradas: TArray<string>; ATexto: TStringBuilder);
  var
    I: Integer;
  begin
    if Length(AEntradas) = 0 then
      Exit;
    ATexto.AppendLine(ATitulo);
    for I := 0 to Integer(Length(AEntradas)) - 1 do
    begin
      if I >= MaximoLineas then
      begin
        ATexto.Append('  … (+').Append(Integer(Length(AEntradas)) - MaximoLineas).AppendLine(')');
        Break;
      end;
      ATexto.Append('  ').AppendLine(AEntradas[I]);
    end;
  end;

  // Fecha corta para mostrar: sin milisegundos. Sin fecha, lo dice.
  function FechaVista(const AFecha: string): string;
  begin
    if AFecha = '' then
      Result := Tr('sin fecha')
    else
      Result := Copy(AFecha, 1, 16);
  end;

  // Cada ruta con la fecha de su lado, si la tiene.
  function ConFechas(const ARutas, AFechas: TArray<string>): TArray<string>;
  var
    J: Integer;
  begin
    SetLength(Result, Length(ARutas));
    for J := 0 to Integer(High(ARutas)) do
    begin
      Result[J] := ARutas[J];
      if (J < Length(AFechas)) and (AFechas[J] <> '') then
        Result[J] := TrF('%s (modificado %s)', [Result[J], FechaVista(AFechas[J])]);
    end;
  end;

var
  LNombreA, LNombreB: string;
  LA, LB: TTrabajo;
  LComparacion: TComparacionTrabajos;
  LDistintos: TArray<string>;
  LDiferencia: TDiferencia;
  LTexto: TStringBuilder;
  I: Integer;
begin
  Result := Obligatorio(AArgumentos, 'root_a', LNombreA);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'root_b', LNombreB);
  if Result <> nil then
    Exit;
  if not TrabajoPorNombre(LNombreA, LA) then
    Exit(ResultadoTexto(TrF('No hay ningún trabajo llamado «%s».', [LNombreA]), True));
  if not TrabajoPorNombre(LNombreB, LB) then
    Exit(ResultadoTexto(TrF('No hay ningún trabajo llamado «%s».', [LNombreB]), True));
  LComparacion := TComparador.Comparar(TComparador.Archivos(LA.Id, LA.RutaRaiz), TComparador.Archivos(LB.Id, LB.RutaRaiz));
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('Iguales: %d. Solo en «%s»: %d. Solo en «%s»: %d. Distintos: %d.', [LComparacion.Iguales,
      LNombreA, Length(LComparacion.SoloA), LNombreB, Length(LComparacion.SoloB), Length(LComparacion.Distintos)]));
    Listar(TrF('Solo en %s:', [LNombreA]), ConFechas(LComparacion.SoloA, LComparacion.FechasSoloA), LTexto);
    Listar(TrF('Solo en %s:', [LNombreB]), ConFechas(LComparacion.SoloB, LComparacion.FechasSoloB), LTexto);
    SetLength(LDistintos, Length(LComparacion.Distintos));
    for I := 0 to Integer(Length(LComparacion.Distintos)) - 1 do
    begin
      LDiferencia := LComparacion.Distintos[I];
      LDistintos[I] := TrF('%s (%d / %d bytes; modificado %s / %s)', [LDiferencia.Ruta, LDiferencia.TamanoA,
        LDiferencia.TamanoB, FechaVista(LDiferencia.FechaA), FechaVista(LDiferencia.FechaB)]);
    end;
    Listar(TrF('Distintos (tamaño y fecha en %s / %s):', [LNombreA, LNombreB]), LDistintos, LTexto);
    if LComparacion.MasRecientesA + LComparacion.MasRecientesB = 0 then
      LTexto.AppendLine(Tr('No hay fechas que comparar entre los archivos distintos.'))
    else
      LTexto.AppendLine(TrF('Fecha más reciente en los archivos distintos: «%s» en %d, «%s» en %d.', [LNombreA,
        LComparacion.MasRecientesA, LNombreB, LComparacion.MasRecientesB]));
    LTexto.AppendLine(Tr('La fecha es la del disco cuando se indexó. Una fecha más reciente no garantiza que el ' +
        'contenido sea el correcto: revisa los archivos que te importen.'));
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


function HerramientaMuertasConfianza(AArgumentos: TJSONObject): TJSONObject;
const
  MaximoLineas = 50;
  /// <summary>Rutinas de TInformes.SinUsos que se miran como mucho, las más largas primero.</summary>
  MaximoRutinas = 1000;
var
  LRaiz, LNivel: string;
  LRutinas: TArray<TRutinaSinUsos>;
  LRutina: TRutinaSinUsos;
  LTotal, LMostradas: Integer;
  LTexto: TStringBuilder;
begin
  LRaiz := ArgumentoTexto(AArgumentos, 'root');
  // SinUsos ordena por longitud, y las primeras pueden ser casi todas de confianza baja (métodos de pruebas largos): se
  // leen MaximoRutinas de una vez y se muestran primero las de confianza más alta, para que la lista empiece por algo útil.
  LRutinas := TInformes.SinUsos(LRaiz, '', 1, LTotal, MaximoRutinas);
  if Length(LRutinas) = 0 then
    Exit(ResultadoTexto(Tr('No hay rutinas sin usos aparentes.'), False));
  LTexto := TStringBuilder.Create;
  try
    if AvisoIndice(LRaiz) <> '' then
      LTexto.AppendLine(AvisoIndice(LRaiz)).AppendLine;
    LTexto.AppendLine(TrF('%d rutinas sin usos aparentes (se muestran de la confianza más alta a la más baja):',
      [LTotal]));
    LMostradas := 0;
    // Primero las de confianza alta: son las que más probablemente se pueden borrar.
    for LNivel in ['alta', 'media', 'baja'] do
      for LRutina in LRutinas do
      begin
        if (LMostradas >= MaximoLineas) or (TConfianzaMuerta.Nivel(LRutina.Nombre, LRutina.Ruta) <> LNivel) then
          Continue;
        Inc(LMostradas);
        LTexto.Append('- [').Append(LNivel).Append('] ').Append(LRutina.Nombre).Append(' · ').Append(LRutina.Ruta)
          .Append(':').Append(LRutina.LineaInicio).AppendLine;
      end;
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


function HerramientaPuntosEntrada(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LPuntos: TArray<TPuntoEntrada>;
  LPunto: TPuntoEntrada;
  LTexto: TStringBuilder;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  LPuntos := TFirmas.PuntosEntrada(LTrabajo.Id, ArgumentoEnteroEntre(AArgumentos, 'limit', TFirmas.ResultadosPorDefecto, 1, TFirmas.MaxResultados));
  if Length(LPuntos) = 0 then
    Exit(ResultadoTexto(Tr('No hay rutinas públicas sin usos fuera de su unidad.'), False));
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(Tr('Rutinas públicas que ningún otro archivo usa (candidatas a punto de entrada o a API ' +
        'sobrante):'));
    for LPunto in LPuntos do
      LTexto.Append('- ').Append(LPunto.Nombre).Append(' · ').Append(LPunto.Ruta).Append(':')
        .AppendLine(IntToStr(LPunto.Linea));
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;

function HerramientaPruebasDeUnidad(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LUnidad: string;
  LArchivo: TArchivoIndexado;
  LFicha: TFichaUnidad;
  LSalida: TStringBuilder;
  LRuta: string;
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
    if Length(LFicha.Pruebas) = 0 then
      LSalida.AppendLine(TrF('Ninguna prueba del índice usa «%s».', [LFicha.Nombre]))
    else
    begin
      LSalida.AppendLine(TrF('Pruebas que usan «%s»:', [LFicha.Nombre]));
      for LRuta in LFicha.Pruebas do
        LSalida.Append('- ').AppendLine(LRuta);
      LSalida.AppendLine(Tr('MiGuguel no guarda el resultado de las pruebas: para saber si pasan, ejecuta ' +
          'probar.cmd.'));
    end;
    LSalida.Append(TrF('Unidades que la usan en total: %d', [Length(LFicha.UsadaPor)]));
    Result := ResultadoTexto(LSalida.ToString, False);
  finally
    LSalida.Free;
  end;
end;

procedure RegistrarHerramientasCalidad(ALista: TJSONArray);
begin
  RegistrarHerramientasBitacora(ALista);
  ALista.AddElement(Herramienta('frescura',
    Tr('Dice si un archivo indexado ha cambiado en disco desde la última indexación (compara el hash). Úsalo antes de ' +
    'fiarte de lo que devuelven las demás herramientas sobre ese archivo. Solo acepta archivos del índice.'),
    Esquema([
      'path|string|' + Tr('Ruta absoluta del archivo, tal como aparece en los resultados de search_code.')], ['path'])));
  ALista.AddElement(Herramienta('comprobar_cambio',
    Tr('Revisa el contenido actual de un archivo indexado con las reglas del proyecto: BOM y acentos, SQL armado con +, ' +
    'capas, dependencias circulares directas y registro en el .dpr o .dproj. Úsalo después de editar un archivo. ' +
    'Analiza el disco; las demás herramientas siguen el índice, así que si frescura dice que cambió, reindexa.'),
    Esquema([
      'path|string|' + Tr('Ruta absoluta del archivo indexado.')], ['path'])));
  ALista.AddElement(Herramienta('acoplamiento',
    Tr('Las unidades más acopladas del código indexado: cuántas unidades las usan y cuántas usan ellas. Son el sitio ' +
    'donde un cambio se propaga más. Ordenadas de más a menos acopladas.'),
    Esquema([
      'root|string|' + Tr('Nombre de la raíz (trabajo). Opcional.'),
      'limit|integer|' + Tr('Cuántas unidades devolver, de 1 a 50 (por defecto 20).')], [])));
  ALista.AddElement(Herramienta('tendencias',
    Tr('Cómo cambian archivos, unidades y rutinas de un trabajo entre sus indexaciones: si el código crece, se simplifica ' +
    'o se fragmenta. Úsalo para contestar «¿ha empeorado el proyecto?».'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('esqueleto_tests',
    Tr('Esqueleto de pruebas DUnitX para las clases y rutinas de una unidad indexada. Los nombres vienen del código, ' +
    'no de su comportamiento: hay que escribir cada prueba.'),
    Esquema([
      'unit|string|' + Tr('Nombre de la unidad, por ejemplo MiGuguel.Datos.Conexion.')], ['unit'])));
  ALista.AddElement(Herramienta('tablas_sql',
    Tr('Tablas nombradas en las consultas SQL del código, con cuántas lecturas y escrituras hay y dónde.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('verificar_esquema',
    Tr('Compara la base de datos real con la que crean las migraciones desde cero y avisa de tablas o columnas que no coinciden.'),
    Esquema([], [])));
  ALista.AddElement(Herramienta('unidades_fuera_de_lugar',
    Tr('Unidades de una carpeta cuyo resumen no se parece al de las demás (embeddings), con la carpeta del trabajo que mejor encaja. Solo lectura.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('hallazgos',
    Tr('Índice de hallazgos por unidad: lo que los detectores estáticos y los de modelo han visto en cada unidad, con gravedad, confianza, línea, la cita literal del código y, si se ha clasificado, su tipo de la tipología (con «dudoso» si la confianza es baja). Por defecto lista los pendientes y confirmados, los más graves primero. Con resumen=1 da el recuento por unidad y por tipo. Son pistas, no veredictos.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'unidad|string|' + Tr('Solo esa unidad (sin distinguir mayúsculas).'),
      'severidad|string|' + Tr('info, aviso o grave.'),
      'estado|string|' + Tr('pendiente, confirmado, falso_positivo o arreglado. Vacío: pendientes y confirmados.'),
      'familia|string|' + Tr('estatico, ia o la de un SARIF importado (sarif:atlas, sarif:staticcodeanalyser...).'),
      'solo_vigentes|string|' + Tr('Pon 1 para ocultar los que ya no se detectan.'),
      'categoria|string|' + Tr('Solo ese tipo de la tipología (fuga_recurso, sql_concatenado, estilo...) o sin_clasificar.'),
      'limite|string|' + Tr('Cuántos como máximo (1 a 500, 50 por defecto).'),
      'resumen|string|' + Tr('Pon 1 para ver el recuento por unidad en vez de la lista.')], ['root'])));
  ALista.AddElement(Herramienta('importar_hallazgos',
    Tr('Importa los avisos de un analizador externo en formato SARIF 2.1.0 (StaticCodeAnalyser, Atlas o cualquiera que lo exporte) como hallazgos del trabajo, en una familia propia por herramienta (sarif:atlas): no se mezclan con los propios y se filtran aparte. El archivo se deja en la carpeta sarif junto a la base de datos y se pasa por su nombre; sin archivo, lista los que hay. Solo lee el archivo, no ejecuta nada. Sin confirmar=1 es una vista previa con las cuentas. Los que ya existían conservan su triaje; los que esa herramienta ya no da pasan a no vigentes.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo donde importar.'),
      'archivo|string|' + Tr('Nombre del .sarif o .json en la carpeta de entrega (sin carpetas). Vacío: lista los que hay.'),
      'nivel_minimo|string|' + Tr('error, warning (por defecto: sin las notas) o note.'),
      'confirmar|string|' + Tr('Pon 1 para guardar; sin él, vista previa.')], [])));
  ALista.AddElement(Herramienta('marcar_hallazgo',
    Tr('Marca un hallazgo del índice tras revisarlo: confirmado, falso_positivo o arreglado (o pendiente para deshacerlo), con una nota opcional. Un falso positivo no vuelve como pendiente mientras el código siga igual.'),
    Esquema([
      'id|string|' + Tr('Número del hallazgo (el que sale tras # en hallazgos).'),
      'estado|string|' + Tr('pendiente, confirmado, falso_positivo o arreglado.'),
      'nota|string|' + Tr('Opcional: por qué.')], ['id', 'estado'])));
  ALista.AddElement(Herramienta('analizar_hallazgos',
    Tr('Pone al día el índice de hallazgos. modo=estatico (por defecto): detectores sin modelo, rápido. modo=ia: pide a un modelo que revise las unidades cambiadas, en segundo plano y con tope; exige SemanticaActiva=1 y confirmar=1, y solo guarda lo que cite código que existe en el archivo; con desde_cero=1 olvida antes lo ya analizado y revisa todas las unidades otra vez. modo=clasificar: pone a cada hallazgo vigente sin tipo uno de la tipología (fuga_recurso, sql_concatenado, estilo...) con un modelo de decisión de Ollama, leyendo solo su descripción y su cita; en segundo plano, exige SemanticaActiva=1, DecisionActiva=1 y confirmar=1, y no cambia el estado ni el triaje. modo=estado: cómo van el análisis con modelo y la clasificación. modo=parar: los detiene.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo (no hace falta con estado ni parar).'),
      'modo|string|' + Tr('estatico, ia, clasificar, estado o parar.'),
      'max_unidades|string|' + Tr('Con modo=ia: unidades como máximo (1 a 500).'),
      'max_hallazgos|string|' + Tr('Con modo=clasificar: hallazgos como máximo (1 a 500, 200 por defecto).'),
      'detector|string|' + Tr('Con modo=clasificar: solo los hallazgos de este detector (su tipo: excepcion_vacia, uses_sin_usar, bloque_comentado, aridad...). Vacío: todos.'),
      'confirmar|string|' + Tr('Con modo=ia o clasificar: pon 1 para lanzarlo de verdad.'),
      'desde_cero|string|' + Tr('Con modo=ia: pon 1 para olvidar antes lo ya analizado con modelo y revisar todas las unidades otra vez.')], [])));
  ALista.AddElement(Herramienta('pureza_rutinas',
    Tr('Dice si cada rutina de los .pas de un trabajo es pura (solo usa sus parámetros), lee_estado (lee campos, globales, reloj, ficheros o la base sin cambiarlos) o efectos (cambia algo de fuera). Úsala para saber qué rutinas se pueden probar o reutilizar sin preparar nada, o cuáles tocan estado. La etiqueta la pone un modelo de decisión de Ollama leyendo el código de la rutina; es una pista, no una prueba. modo=resumen (por defecto): recuento por clase; listar: las rutinas, con clase, unidad o limite; lanzar: clasifica en segundo plano las que faltan o cambiaron (exige SemanticaActiva=1, DecisionActiva=1 y confirmar=1); estado; parar.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo (no hace falta con estado ni parar).'),
      'modo|string|' + Tr('resumen (por defecto), listar, lanzar, estado o parar.'),
      'clase|string|' + Tr('Con listar: pura, lee_estado o efectos.'),
      'unidad|string|' + Tr('Con listar: solo esa unidad (nombre sin extensión).'),
      'limite|string|' + Tr('Con listar: cuántas como máximo (1 a 500, 50 por defecto).'),
      'max_rutinas|string|' + Tr('Con lanzar: rutinas como máximo que se mandan al modelo (1 a 5000, 300 por defecto).'),
      'confirmar|string|' + Tr('Con lanzar: pon 1 para lanzarlo de verdad.')], [])));
  ALista.AddElement(Herramienta('auditoria_mcp',
    Tr('Auditoría de las llamadas al servidor MCP, siempre activa: qué herramienta se llamó, su riesgo, cómo acabó (ok, error, rechazada, tiempo agotado o desconocida), cuánto tardó, quién llamó y un resumen redactado de los argumentos (sin secretos y sin la respuesta). Lo más reciente primero. Solo lectura: ninguna herramienta puede borrarla ni apagarla.'),
    Esquema([
      'limite|string|' + Tr('Cuántas llamadas como máximo (1 a 200, 30 por defecto).'),
      'herramienta|string|' + Tr('Solo las llamadas a esa herramienta.'),
      'resultado|string|' + Tr('ok, error, rechazada, tiempo_agotado o desconocida.'),
      'origen|string|' + Tr('De quién: agentes (por defecto: los clientes MCP), web (las páginas de MiGuguel), a2a o todos.')], [])));
  ALista.AddElement(Herramienta('auditar_sesion',
    Tr('Informe de lo que hizo un agente por MCP en las últimas horas: llamadas por resultado, consultas y cambios por trabajo, y los cambios sin una consulta previa del mismo trabajo o sin una comprobación después. Úsala al cerrar una sesión o para revisar lo que hizo otro agente. Solo ve lo que pasó por el MCP.'),
    Esquema([
      'cliente|string|' + Tr('Cliente tal como lo anota la auditoría (el User-Agent del cliente, por ejemplo claude-code/2.1.316 (cli)). Vacío: todos los clientes.'),
      'horas|string|' + Tr('Cuántas horas hacia atrás mirar (1 a 720, 8 por defecto).')], [])));
  ALista.AddElement(Herramienta('incorporacion',
    Tr('Documento de incorporación a un proyecto ajeno: tamaño, puntos de entrada, capas y por dónde empezar. Úsalo la primera vez que se abre un trabajo.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('secretos',
    Tr('Busca claves de API, de AWS y contraseñas escritas en los archivos de texto del trabajo: archivo, línea y tipo, sin mostrar el valor. Úsalo antes de publicar o compartir un proyecto.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('explicar_rutina',
    Tr('Explica en lenguaje llano una rutina indexada, a partir de su código, con el modelo de chat. Necesita SemanticaActiva=1 y un modelo de chat. Es una explicación del modelo: compárala con el código.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'name|string|' + Tr('Nombre de la rutina, sin clase (por ejemplo Calcular).')], ['root', 'name'])));
  ALista.AddElement(Herramienta('estado_de_cambios',
    Tr('Dice si el MiGuguel en marcha está al día con el disco: si su ejecutable es anterior a algún fuente de src o al último movimiento de HEAD, si el ejecutable en disco es más nuevo que el proceso, y qué claves de MiGuguel.ini han cambiado desde el arranque (la configuración solo se lee al arrancar). Sin argumentos. Solo lectura. Úsala antes de afirmar que un cambio ya funciona en el servidor.'),
    Esquema([], [])));
  ALista.AddElement(Herramienta('uso_herramientas',
    Tr('Cuántas veces se ha llamado a cada herramienta MCP y cuáles no se han usado nunca desde que se mide. Con por=semana o por=cliente da en cambio las llamadas de la auditoría por semana y agente, o por agente, con la fecha desde la que hay datos: sirve para saber si los agentes usan MiGuguel.'),
    Esquema(['por|string|' + Tr('semana o cliente. Sin él, el total por herramienta.')], [])));
  ALista.AddElement(Herramienta('bloques_comentados',
    Tr('Bloques de código dentro de comentarios { } o (* *): código apartado que nadie borró.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('excepciones_vacias',
    Tr('Except que no registran ni relanzan el error: los fallos se tragan sin dejar rastro. Úsala al revisar el manejo de errores de una unidad o de todo el trabajo.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('anidamiento',
    Tr('Rutinas con mucha sangría (niveles de anidamiento), que suelen ser las más difíciles de seguir.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('aridad_llamadas',
    Tr('Llamadas a rutinas con distinto número de argumentos que su firma actual: un cambio de firma que no se propagó. ' +
    'Solo rutinas con un único nombre en el trabajo.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('cadenas_heredadas',
    Tr('Usos de AnsiString, WideString o AnsiChar: tipos de cadena antiguos a revisar al migrar.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('mezcla_indentacion',
    Tr('Archivos que mezclan tabuladores y espacios en la sangría.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('prever_indexacion',
    Tr('Cuánto tardará reindexar un trabajo, según lo que tardó la última indexación completa por archivo.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('pantallas',
    Tr('Mapa de pantallas: cada formulario con sus eventos (OnClick...) y la unidad donde está el manejador. Avisa de eventos ' +
    'sin código.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('sin_prueba',
    Tr('Unidades con rutinas o clases que ningún test nombra. Es una pista: la unidad puede probarse de otra forma.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('constantes_repetidas',
    Tr('Números y textos repetidos en varias unidades, candidatos a constante con nombre. Lee los archivos del disco. Úsala para limpiar literales antes de un refactor; es una pista, no una orden.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('copias_entre_proyectos',
    Tr('Pares de archivos de dos trabajos visibles distintos con rutinas idénticas en nombre, firma y longitud: copias de ' +
    'librerías propias. Ordenados de más a menos rutinas iguales; puede tardar con índices grandes.'),
    Esquema(['limit|integer|' + Tr('Cuántos pares de archivos mostrar (1 a 100). Por defecto 20.')], [])));
  ALista.AddElement(Herramienta('atajos_busqueda',
    Tr('Búsquedas que llevaron a un archivo, según los clics registrados, de más a menos abiertas. Sirven de atajos.'),
    Esquema([
      'limit|integer|' + Tr('Cuántos atajos mostrar (1 a 100). Por defecto 20.')], [])));
  ALista.AddElement(Herramienta('unidades_dios',
    Tr('Unidades con demasiadas rutinas que no se parecen entre sí (muchos grupos de nombres distintos).'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('nombres_mejorables',
    Tr('Nombres genéricos (Datos, Util, Aux, Valor...) usados muchas veces. Señala dónde un nombre claro ayudaría.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('cobertura_tests',
    Tr('Qué parte de las rutinas tiene alguna llamada desde los tests, en las últimas indexaciones. Es una aproximación: ' +
    'cuenta llamadas, no líneas ejecutadas.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'limit|integer|' + Tr('Cuántas indexaciones mirar (1 a 30). Por defecto 10.')], ['root'])));
  ALista.AddElement(Herramienta('pruebas_de_unidad',
    Tr('Pruebas del índice que usan una unidad. MiGuguel no guarda si pasan: eso lo dice la suite.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'unidad|string|' + Tr('Nombre de la unidad o de su archivo.')], ['root', 'unidad'])));
  ALista.AddElement(Herramienta('puntos_entrada',
    Tr('Rutinas públicas (declaradas en interface) que ningún otro archivo usa. Sirven para ver la API que de verdad se consume y qué queda sin usar fuera de su unidad. Son pistas: una rutina usada por una ruta web o un evento puede aparecer aunque sí se use.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'limit|integer|' + Tr('Cuántos resultados mostrar (1 a 200). Por defecto 20.')], ['root'])));
  ALista.AddElement(Herramienta('codigo_dificil',
    Tr('Rutinas más difíciles de tocar: largas, muy usadas y sin notas ni decisiones en su archivo. Con la puntuación desglosada.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'limit|integer|' + Tr('Cuántas rutinas mostrar (1 a 100). Por defecto 20.')], ['root'])));
  ALista.AddElement(Herramienta('comparar_trabajos',
    Tr('Compara dos copias de un proyecto (por ejemplo producción y desarrollo): archivos que solo están en una, y los que ' +
    'difieren en tamaño, con la fecha de modificación de cada lado y cuál tiene más archivos distintos más recientes. ' +
    'Usa rutas relativas a cada carpeta raíz.'),
    Esquema([
      'root_a|string|' + Tr('Nombre del primer trabajo.'),
      'root_b|string|' + Tr('Nombre del segundo trabajo.')], ['root_a', 'root_b'])));
  ALista.AddElement(Herramienta('configuracion_trabajo',
    Tr('Qué acepta un trabajo: extensiones, tamaño máximo, carpetas excluidas por nombre y ramas quitadas del índice. Con ruta, dice si esa carpeta queda fuera y por qué regla.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'ruta|string|' + Tr('Opcional: una carpeta absoluta para comprobar si queda excluida.')], ['root'])));
  ALista.AddElement(Herramienta('traspaso',
    Tr('Paquete para que otra sesión retome un trabajo: cambios sin confirmar, errores recientes, si hay indexación en curso y los pasos para retomar.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('siguiente_paso',
    Tr('A partir del estado del trabajo (indexación, errores recientes, mensajes sin leer, cambios por confirmar), dice qué conviene hacer ahora.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('pedir_revision',
    Tr('Pide a otra sesión que revise los cambios de un trabajo, por el buzón. Ella responde con OK o con los problemas.'),
    Esquema([
      'name|string|' + Tr('Tu nombre de sesión.'),
      'to|string|' + Tr('Sesión que debe revisar.'),
      'root|string|' + Tr('Nombre del trabajo cuyos cambios se revisan.'),
      'token|string|' + Tr('Tu token, si tu sesión lo tiene.'),
      'mensaje|string|' + Tr('Opcional: qué quieres que mire.')], ['name', 'to', 'root'])));
  ALista.AddElement(Herramienta('explicar_error',
    Tr('A partir de una línea de error del compilador o de una traza (con ruta.pas(línea), o ruta.pas(línea,columna) como la dan el IDE y MSBuild), dice la rutina donde ocurre y si ya hay casos parecidos registrados. Vale la salida de dcc64 de cualquier origen, también la del compilar_proyecto de un MCP del IDE.'),
    Esquema([
      'texto|string|' + Tr('La salida del compilador o la traza.')], ['texto'])));
  ALista.AddElement(Herramienta('limpiar_historial_resumenes',
    Tr('Borra del historial de resúmenes de carpetas las versiones anteriores repetidas: las que tienen el mismo texto que una versión más reciente de la misma carpeta. Sin confirmar=1 solo cuenta lo que borraría.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'confirmar|string|' + Tr('Pon 1 para borrar de verdad.')], ['root'])));
  ALista.AddElement(Herramienta('reanalizar_codigo',
    Tr('Marca los archivos de código (.pas, .dpr, .dproj, .dfm) de un trabajo para que el indexador los vuelva a analizar, sin tocar los resúmenes ni las entidades. Sirve para rellenar datos que el analizador añadió después, como el padre de cada clase. Encola la reindexación.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('arbol_clases',
    Tr('Árbol de herencia de las clases de un trabajo, leído del índice: cada clase con su archivo y su línea, bajo su padre. Una clase cuyo padre no está indexado sale como raíz. Requiere haber reindexado con un analizador que guarde el padre.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('auditoria_completa',
    Tr('Auditoría de un trabajo: ejecuta en serie las comprobaciones de calidad (código muerto, código difícil, excepciones vacías, cadenas heredadas, unidades con demasiadas responsabilidades, unidades sin pruebas, bloques comentados, aridad, anidamiento, constantes repetidas, mezcla de indentación y nombres), guarda el informe completo en Markdown en datos\auditorias\ y devuelve su ruta con el resumen de cada apartado. Úsalo para revisar un proyecto de punta a punta; después lee el informe (o llama al apartado que interese) y prioriza.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('muertas_confianza',
    Tr('Rutinas sin usos aparentes, con confianza alta (rutina suelta), media (método) o baja (método de evento o nombre ' +
    'común, que puede llamarse desde fuera del índice). Revisa las de confianza alta primero.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo. Opcional.')], [])));
end;

function AuditoriaCompleta(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LTexto, LResumen: TStringBuilder;
  LRespuesta: TJSONObject;
  LContenido: TJSONValue;
  LRuta, LSalida, LPrimera: string;
  LLineas: TArray<string>;
  I: Integer;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  LTexto := TStringBuilder.Create;
  LResumen := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('# Auditoría de %s', [LTrabajo.Nombre]));
    LTexto.AppendLine;
    LTexto.AppendLine(TrF('Generada: %s. Cada apartado es la salida de la herramienta que lleva su nombre.',
      [FormatDateTime('yyyy-mm-dd hh:nn', Now)]));
    for I := 0 to High(InformesDeCalidad) do
    begin
      // Cada apartado es un tramo del avance: lo que informe su herramienta se encaja en él.
      TAvance.ComprobarCancelado;
      TAvance.Entrar(I, Length(InformesDeCalidad), TrF('%s (%d de %d)', [InformesDeCalidad[I], I + 1,
        Length(InformesDeCalidad)]));
      try
        LRespuesta := DespacharCalidad(InformesDeCalidad[I], AArgumentos, nil);
      finally
        TAvance.Salir;
      end;
      LTexto.AppendLine;
      LTexto.AppendLine('## ' + InformesDeCalidad[I]);
      LTexto.AppendLine;
      LSalida := Tr('(sin salida)');
      if LRespuesta = nil then
        LSalida := Tr('(herramienta no disponible)')
      else
      try
        LContenido := LRespuesta.GetValue('content');
        if (LContenido is TJSONArray) and (TJSONArray(LContenido).Count > 0) then
          LSalida := (TJSONArray(LContenido).Items[0] as TJSONObject).GetValue('text').Value;
      finally
        LRespuesta.Free;
      end;
      LTexto.AppendLine(LSalida);
      // Resumen: la primera línea de cada apartado y cuántas líneas tiene, sin el detalle.
      LLineas := Trim(LSalida).Replace(#13, '').Split([#10]);
      LPrimera := '';
      if Length(LLineas) > 0 then
        LPrimera := Trim(LLineas[0]);
      if Length(LPrimera) > 160 then
        LPrimera := Copy(LPrimera, 1, 157) + '...';
      LResumen.Append('- ').Append(InformesDeCalidad[I]).Append(': ').Append(LPrimera);
      if Length(LLineas) > 1 then
        LResumen.Append(' ').Append(TrF('(%d líneas más)', [Length(LLineas) - 1]));
      LResumen.AppendLine;
    end;
    LRuta := ExtractFilePath(ParamStr(0)) + 'datos\auditorias\auditoria-' + IntToStr(LTrabajo.Id) + '-' +
      FormatDateTime('yyyymmdd-hhnnss', Now) + '.md';
    ForceDirectories(ExtractFilePath(LRuta));
    TFile.WriteAllText(LRuta, LTexto.ToString, TEncoding.UTF8);
    Result := ResultadoTexto(TrF('# Auditoría de %s', [LTrabajo.Nombre]) + sLineBreak + sLineBreak +
      TrF('Informe completo (%d caracteres) guardado en: %s', [LTexto.Length, LRuta]) + sLineBreak +
      Tr('Léelo por partes, o llama a la herramienta de un apartado para ver solo ese.') + sLineBreak + sLineBreak +
      LResumen.ToString, False);
  finally
    LResumen.Free;
    LTexto.Free;
  end;
end;

function HerramientaArbolClases(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result = nil then
    Result := ResultadoTexto(TArbolClases.Texto(LTrabajo.Id, 400, True), False);
end;

function HerramientaReanalizarCodigo(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LFilas: Integer;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  if TAplicacion.Gestor = nil then
    Exit(ResultadoTexto(Tr('El indexador no está disponible en este momento.'), True));
  if TAplicacion.Gestor.EstaActivo(LTrabajo.Id) then
    Exit(ResultadoTexto(TrF('El trabajo «%s» se está indexando: vuelve a intentarlo cuando termine.', [LTrabajo.Nombre]), True));
  // Una fecha vacía hace que el indexador vuelva a leer el archivo; el contenido (hash) no cambia, así que los
  // resúmenes y las entidades ya calculados se conservan.
  LFilas := TRepositorioArchivos.MarcarCodigoParaReanalizar(LTrabajo.Id);
  if not TAplicacion.Gestor.EnCola(LTrabajo.Id) then
    TAplicacion.Gestor.Encolar(LTrabajo.Id);
  Result := ResultadoTexto(TrF('%d archivos de código marcados para volver a analizar en «%s». Reindexación ' +
      'encolada.', [LFilas, LTrabajo.Nombre]), False);
end;

function HerramientaLimpiarHistorialResumenes(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LCuenta: Integer;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  if not MarcaActiva(AArgumentos, 'confirmar') then
  begin
    LCuenta := TRepositorioResumenes.ContarHistorialRepetido(LTrabajo.Id);
    Exit(ResultadoTexto(TrF('Se borrarían %d versiones anteriores repetidas del historial de «%s». Sin ' +
        'confirmar=1 no se borra nada.', [LCuenta, LTrabajo.Nombre]), False));
  end;
  LCuenta := TRepositorioResumenes.BorrarHistorialRepetido(LTrabajo.Id);
  Result := ResultadoTexto(TrF('Borradas %d versiones anteriores repetidas del historial de «%s».', [LCuenta,
    LTrabajo.Nombre]), False);
end;

function HerramientaTraspaso(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LTexto: TStringBuilder;
  LErrores: TArray<TErrorRegistrado>;
  LError: TErrorRegistrado;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('# Traspaso de %s', [LTrabajo.Nombre]));
    LTexto.AppendLine;
    LTexto.AppendLine(Tr('## Cambios en disco sin confirmar'));
    LTexto.AppendLine(TAsistencia.CambiosPendientes(LTrabajo.Nombre));
    LTexto.AppendLine(Tr('## Errores recientes'));
    LErrores := TErrores.Listar('', LTrabajo.Id, 5);
    if Length(LErrores) = 0 then
      LTexto.AppendLine(Tr('Ninguno registrado.'))
    else
      for LError in LErrores do
        LTexto.Append('- ').Append(LError.Fecha).Append(' · ').Append(LError.Origen).Append(' · ').Append(LError.Ruta)
          .Append(': ').AppendLine(LError.Mensaje);
    LTexto.AppendLine(Tr('## Indexación'));
    if Assigned(TAplicacion.Gestor) and TAplicacion.Gestor.EstaActivo(LTrabajo.Id) then
      LTexto.AppendLine(Tr('Se está indexando ahora: espera a que termine antes de confiar en los resultados.'))
    else
      LTexto.AppendLine(Tr('Sin indexación en curso.'));
    LTexto.AppendLine;
    LTexto.AppendLine(Tr('## Para retomar'));
    LTexto.AppendLine(Tr('Reclama con reclamar cada archivo que vayas a tocar. Antes de editar, ' +
        'antes_de_cambiar. Al terminar, comprobar_cambio sobre cada archivo y puerta_de_commit antes del commit.'));
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;

function HerramientaSiguientePaso(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LTexto: TStringBuilder;
  LErrores: TArray<TErrorRegistrado>;
  LParticipantes: TArray<TParticipanteBuzon>;
  LParticipante: TParticipanteBuzon;
  LSinLeer: Integer;
  LHayPasos: Boolean;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  LTexto := TStringBuilder.Create;
  try
    LHayPasos := False;
    if Assigned(TAplicacion.Gestor) and TAplicacion.Gestor.EstaActivo(LTrabajo.Id) then
    begin
      LTexto.AppendLine(TrF('1. Espera: «%s» se está indexando. Consulta estado_indice.', [LTrabajo.Nombre]));
      LHayPasos := True;
    end;
    LErrores := TErrores.Listar('', LTrabajo.Id, 5);
    if Length(LErrores) > 0 then
    begin
      LTexto.AppendLine(TrF('- Hay %d errores recientes: mira errores_recientes y explicar_error con el primero.',
        [Length(LErrores)]));
      LHayPasos := True;
    end;
    LSinLeer := 0;
    LParticipantes := TBuzon.Resumen;
    for LParticipante in LParticipantes do
      Inc(LSinLeer, LParticipante.SinLeer);
    if LSinLeer > 0 then
    begin
      LTexto.AppendLine(TrF('- Hay %d mensajes sin leer en el buzón: leer_buzon.', [LSinLeer]));
      LHayPasos := True;
    end;
    LTexto.AppendLine(Tr('- Antes de dar algo por terminado: comprobar_cambio sobre cada archivo editado y ' +
        'puerta_de_commit antes del commit.'));
    if not LHayPasos then
      LTexto.Insert(0, TrF('Nada urgente en «%s».', [LTrabajo.Nombre]) + ' ');
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;

function HerramientaPedirRevision(AArgumentos: TJSONObject): TJSONObject;
var
  LDe, LPara, LToken, LRaiz, LMensaje, LCuerpo, LCambios: string;
  LTrabajo: TTrabajo;
begin
  Result := Obligatorio(AArgumentos, 'name', LDe);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'to', LPara);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'root', LRaiz);
  if Result <> nil then
    Exit;
  LToken := ArgumentoTexto(AArgumentos, 'token');
  if not TBuzon.Autoriza(LDe, LToken) then
    Exit(ResultadoTexto(TrF('Tu sesión «%s» tiene token: pásalo en token.', [LDe]), True));
  if not TrabajoPorNombre(LRaiz, LTrabajo) then
    Exit(ResultadoTexto(TrF('No hay ningún trabajo llamado «%s».', [LRaiz]), True));
  LMensaje := ArgumentoTexto(AArgumentos, 'mensaje');
  LCambios := TAsistencia.CambiosPendientes(LTrabajo.Nombre);
  LCuerpo := TrF('Pido revisión de los cambios de «%s». %s', [LTrabajo.Nombre, LMensaje]) + sLineBreak + LCambios +
    sLineBreak + Tr('Responde por el buzón con OK o con los problemas que veas.');
  if Length(LCuerpo) > TBuzon.MaximoCaracteres then
    SetLength(LCuerpo, TBuzon.MaximoCaracteres);
  try
    TBuzon.Enviar(LDe, LPara, LCuerpo);
  except
    on E: EArgumentException do
      Exit(ResultadoTexto(TrF('No se envió: %s', [ErrorMcp(E)]), True));
  end;
  Result := ResultadoTexto(TrF('Revisión pedida a «%s» por el buzón.', [LPara]), False);
end;

function HerramientaExplicarError(AArgumentos: TJSONObject): TJSONObject;
var
  LTexto, LClave, LRuta, LRutaTraza, LNombreArchivo, LRutina: string;
  LCoincidencia: TMatch;
  LLinea, LArchivoId: Integer;
  LErrores: TArray<TErrorRegistrado>;
  LError: TErrorRegistrado;
  LSalida: TStringBuilder;
  LParecidos: Integer;
begin
  LTexto := ArgumentoTexto(AArgumentos, 'texto');
  if LTexto = '' then
    Exit(ResultadoTexto(Tr('Falta el argumento «texto» (la salida del compilador o la traza).'), True));
  // dcc64 da «ruta.pas(123)»; el IDE y MSBuild, «ruta.pas(123,5)». La columna no se usa.
  LCoincidencia := TRegEx.Match(LTexto, '([A-Za-z]:\\[^(\r\n]*?\.pas|[^\s(\r\n]+\.pas)\((\d+)(?:,\d+)?\)', [roIgnoreCase]);
  if not LCoincidencia.Success then
    Exit(ResultadoTexto(Tr('No encuentro un archivo .pas con su línea (formato «ruta.pas(123)» o ' +
        '«ruta.pas(123,5)») en el texto.'), True));
  LRuta := LCoincidencia.Groups[1].Value;
  LLinea := StrToIntDef(LCoincidencia.Groups[2].Value, 0);
  LNombreArchivo := ExtractFileName(LRuta);
  LArchivoId := 0;
  LSalida := TStringBuilder.Create;
  try
    // La ruta de la traza decide entre varios archivos con el mismo nombre; ARuta sale con la del índice.
    LRutaTraza := LRuta;
    TLectura.ArchivoPorNombre(LNombreArchivo, LRutaTraza, LArchivoId, LRuta);
    LRutina := '';
    if LArchivoId > 0 then
      LRutina := TLectura.RutinaEnLinea(LArchivoId, LLinea);

    LSalida.AppendLine(TrF('Error en %s:%d.', [LRuta, LLinea]));
    if LArchivoId = 0 then
      LSalida.AppendLine(Tr('El archivo no está en el índice: reindexa su trabajo para ver la rutina.'))
    else if LRutina <> '' then
      LSalida.AppendLine(TrF('Rutina: %s', [LRutina]))
    else
      LSalida.AppendLine(Tr('La línea no cae dentro de una rutina indexada (puede ser una declaración de tipo o ' +
          'una variable).'));

    // Casos parecidos: errores ya registrados cuyo mensaje contiene el comienzo del mensaje de este.
    LClave := Copy(LTexto, LCoincidencia.Index + LCoincidencia.Length, MaxInt);
    if Pos(sLineBreak, LClave) > 0 then
      LClave := Copy(LClave, 1, Pos(sLineBreak, LClave) - 1);
    LClave := Trim(LClave.Replace('Error:', '').Replace('error:', ''));
    if Length(LClave) > 40 then
      SetLength(LClave, 40);
    LParecidos := 0;
    if LClave <> '' then
    begin
      LErrores := TErrores.Listar('', 0, 200);
      for LError in LErrores do
        if (LParecidos < 5) and (Pos(LowerCase(LClave), LowerCase(LError.Mensaje)) > 0) then
        begin
          Inc(LParecidos);
          if LParecidos = 1 then
            LSalida.AppendLine(Tr('Casos parecidos ya registrados:'));
          LSalida.Append('- ').Append(LError.Fecha).Append(' · ').Append(LError.Ruta).Append(': ')
            .AppendLine(LError.Mensaje);
        end;
    end;
    if LParecidos = 0 then
      LSalida.AppendLine(Tr('No hay casos parecidos registrados.'));
    Result := ResultadoTexto(LSalida.ToString, False);
  finally
    LSalida.Free;
  end;
end;

function HerramientaConfiguracionTrabajo(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LRamas: TArray<string>;
  LRuta, LRama: string;
  LTexto: TStringBuilder;
  LExcluida: Boolean;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  TFabricaConexiones.Bloquear;
  try
    LRamas := TRamas.Excluidas(TFabricaConexiones.Conexion, LTrabajo.Id);
  finally
    TFabricaConexiones.Desbloquear;
  end;
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('Trabajo «%s» (%s)', [LTrabajo.Nombre, LTrabajo.Tipo]) +
      IfThen(LTrabajo.Visible, '', ', ' + Tr('oculto')) + IfThen(LTrabajo.Vigilar, ', ' + Tr('vigilado'), ''));
    LTexto.AppendLine(TrF('Raíz: %s', [LTrabajo.RutaRaiz]));
    LTexto.AppendLine(TrF('Extensiones que acepta: %s', [TListas.Unir(LTrabajo.Extensiones)]));
    LTexto.AppendLine(TrF('Tamaño máximo por archivo: %d MB', [LTrabajo.TamanoMax div (1024 * 1024)]));
    LTexto.AppendLine(TrF('Carpetas excluidas por nombre, en cualquier nivel: %s', [TListas.Unir(LTrabajo.Exclusiones)]));
    if Length(LRamas) = 0 then
      LTexto.AppendLine(Tr('Ramas quitadas del índice: ninguna.'))
    else
    begin
      LTexto.AppendLine(Tr('Ramas quitadas del índice:'));
      for LRama in LRamas do
        LTexto.AppendLine('  - ' + LRama);
    end;
    LTexto.AppendLine(Tr('Los informes de calidad dejan fuera vendor\ salvo incluir_vendor=true; eso es un ' +
        'filtro de consulta, no del indexado.'));

    LRuta := ArgumentoTexto(AArgumentos, 'ruta');
    if LRuta <> '' then
    begin
      LExcluida := TRamas.EstaExcluida(LRuta, LRamas) or
        TExclusiones.EsExcluidaCarpeta(LRuta, LTrabajo.RutaRaiz, LTrabajo.Exclusiones);
      if LExcluida then
        LTexto.AppendLine(TrF('«%s» queda FUERA del índice.', [LRuta]))
      else
        LTexto.AppendLine(TrF('«%s» entra en el índice.', [LRuta]));
    end;
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;

function DespacharCalidad(const ANombre: string; AArgumentos: TJSONObject; AListaHerramientas: TFunc<TJSONObject>): TJSONObject;
begin
  Result := DespacharBitacora(ANombre, AArgumentos);
  if Result <> nil then
    Exit;
  if ANombre = 'configuracion_trabajo' then
    Result := HerramientaConfiguracionTrabajo(AArgumentos)
  else if ANombre = 'traspaso' then
    Result := HerramientaTraspaso(AArgumentos)
  else if ANombre = 'siguiente_paso' then
    Result := HerramientaSiguientePaso(AArgumentos)
  else if ANombre = 'pedir_revision' then
    Result := HerramientaPedirRevision(AArgumentos)
  else if ANombre = 'explicar_error' then
    Result := HerramientaExplicarError(AArgumentos)
  else if ANombre = 'limpiar_historial_resumenes' then
    Result := HerramientaLimpiarHistorialResumenes(AArgumentos)
  else if ANombre = 'reanalizar_codigo' then
    Result := HerramientaReanalizarCodigo(AArgumentos)
  else if ANombre = 'arbol_clases' then
    Result := HerramientaArbolClases(AArgumentos)
  else if ANombre = 'auditoria_completa' then
    Result := AuditoriaCompleta(AArgumentos)
  else if ANombre = 'pruebas_de_unidad' then

    Result := HerramientaPruebasDeUnidad(AArgumentos)
  else if ANombre = 'puntos_entrada' then
    Result := HerramientaPuntosEntrada(AArgumentos)
  else if ANombre = 'codigo_dificil' then
    Result := HerramientaCodigoDificil(AArgumentos)
  else if ANombre = 'unidades_dios' then
    Result := HerramientaUnidadesDios(AArgumentos)
  else if ANombre = 'nombres_mejorables' then
    Result := HerramientaNombresMejorables(AArgumentos)
  else if ANombre = 'bloques_comentados' then
    Result := HerramientaBloquesComentados(AArgumentos)
  else if ANombre = 'excepciones_vacias' then
    Result := HerramientaExcepcionesVacias(AArgumentos)
  else if ANombre = 'anidamiento' then
    Result := HerramientaAnidamiento(AArgumentos)
  else if ANombre = 'aridad_llamadas' then
    Result := HerramientaAridad(AArgumentos)
  else if ANombre = 'cadenas_heredadas' then
    Result := HerramientaCadenasHeredadas(AArgumentos)
  else if ANombre = 'mezcla_indentacion' then
    Result := HerramientaMezclaIndentacion(AArgumentos)
  else if ANombre = 'constantes_repetidas' then
    Result := HerramientaConstantes(AArgumentos)
  else if ANombre = 'sin_prueba' then
    Result := HerramientaSinPrueba(AArgumentos)
  else if ANombre = 'copias_entre_proyectos' then
    Result := HerramientaCopiasProyectos(AArgumentos)
  else if ANombre = 'tablas_sql' then
    Result := HerramientaTablasSql(AArgumentos)
  else if ANombre = 'pantallas' then
    Result := HerramientaPantallas(AArgumentos)
  else if ANombre = 'cobertura_tests' then
    Result := HerramientaCoberturaTests(AArgumentos)
  else if ANombre = 'comparar_trabajos' then
    Result := HerramientaCompararTrabajos(AArgumentos)
  else if ANombre = 'prever_indexacion' then
    Result := HerramientaPrediccion(AArgumentos)
  else if ANombre = 'verificar_esquema' then
    Result := HerramientaVerificarEsquema(AArgumentos)
  else if ANombre = 'muertas_confianza' then
    Result := HerramientaMuertasConfianza(AArgumentos)
  else if ANombre = 'atajos_busqueda' then
    Result := HerramientaAtajos(AArgumentos)
  else if ANombre = 'unidades_fuera_de_lugar' then
    Result := HerramientaUnidadesFueraDeLugar(AArgumentos)
  else if ANombre = 'hallazgos' then
    Result := HerramientaHallazgos(AArgumentos)
  else if ANombre = 'marcar_hallazgo' then
    Result := HerramientaMarcarHallazgo(AArgumentos)
  else if ANombre = 'importar_hallazgos' then
    Result := HerramientaImportarHallazgos(AArgumentos)
  else if ANombre = 'analizar_hallazgos' then
    Result := HerramientaAnalizarHallazgos(AArgumentos)
  else if ANombre = 'pureza_rutinas' then
    Result := HerramientaPurezaRutinas(AArgumentos)
  else if ANombre = 'incorporacion' then
    Result := HerramientaIncorporacion(AArgumentos)
  else if ANombre = 'secretos' then
    Result := HerramientaSecretos(AArgumentos)
  else if ANombre = 'explicar_rutina' then
    Result := HerramientaExplicarRutina(AArgumentos)
  else if ANombre = 'estado_de_cambios' then
    Result := HerramientaEstadoDeCambios(AArgumentos)
  else if ANombre = 'uso_herramientas' then
    Result := HerramientaUsoHerramientas(AArgumentos, AListaHerramientas)
  else if ANombre = 'auditoria_mcp' then
    Result := HerramientaAuditoriaMcp(AArgumentos)
  else if ANombre = 'auditar_sesion' then
    Result := HerramientaAuditarSesion(AArgumentos)
  else if ANombre = 'acoplamiento' then
    Result := HerramientaAcoplamiento(AArgumentos)
  else if ANombre = 'comprobar_cambio' then
    Result := HerramientaComprobarCambio(AArgumentos)
  else if ANombre = 'tendencias' then
    Result := HerramientaTendencias(AArgumentos)
  else if ANombre = 'frescura' then
    Result := HerramientaFrescura(AArgumentos)
  else if ANombre = 'esqueleto_tests' then
    Result := HerramientaEsqueletoTests(AArgumentos);
end;

initialization
  TRegistroMcp.Registrar(RegistrarHerramientasCalidad,
    function(const ANombre: string; AArgumentos: TJSONObject): TJSONObject
    begin
      Result := DespacharCalidad(ANombre, AArgumentos, TRegistroMcp.Listado);
    end);

end.
