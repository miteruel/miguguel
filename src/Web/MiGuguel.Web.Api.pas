// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Api;

interface

uses
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Dependencias,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Semantica.Interfaces;

type
  /// <summary>Un símbolo de un archivo (clase, rutina, constante...), para /api/archivo.</summary>
  TSimboloApi = record
    Nombre: string;
    Tipo: string;
    Padre: string;
    Firma: string;
    LineaInicio: Integer;
    LineaFin: Integer;
  end;

  /// <summary>
  /// Construcción del JSON de la API de solo lectura (/api/...). Cada función recibe los datos ya consultados
  /// y devuelve el texto JSON (UTF-8 sin BOM, con los textos escapados). No accede a la base de datos.
  /// </summary>
  TApiJson = class sealed
  public
    /// <summary>{"error": mensaje}: la forma de todos los errores de la API.</summary>
    class function Error(const AMensaje: string): string; static;
    /// <summary>Índice de los endpoints con sus parámetros.</summary>
    class function Indice: string; static;
    class function Trabajos(const ATrabajos: TArray<TTrabajo>): string; static;
    /// <summary>Resultados de la búsqueda por contenido: líneas coincidentes de cada archivo.</summary>
    class function BusquedaContenido(const AConsulta: string; APagina, ATotal: Integer;
      const AArchivos: TArray<TArchivoEncontrado>): string; static;
    class function BusquedaArchivos(const AConsulta: string; APagina, ATotal: Integer;
      const AArchivos: TArray<TArchivoEncontrado>): string; static;
    class function BusquedaCarpetas(const AConsulta: string; APagina, ATotal: Integer;
      const ACarpetas: TArray<TCarpetaEncontrada>): string; static;
    class function BusquedaSemantica(const AConsulta: string; APagina, ATotal: Integer;
      const AFragmentos: TArray<TResultadoSemantico>): string; static;
    /// <summary>Archivos que usan un identificador.</summary>
    class function Usos(const ANombre: string; APagina, ATotal: Integer;
      const AArchivos: TArray<TArchivoEncontrado>): string; static;
    /// <summary>Dependencias de una unidad: qué usa, quién la usa y las circulares directas.</summary>
    class function Dependencias(const AUnidad: string; const AUsa, AUsadaPor: TArray<TRelacionUnidad>;
      const ACirculares: TArray<string>): string; static;
    /// <summary>Símbolos (clases, rutinas, unidades...) que coinciden con un nombre, con su archivo y línea.</summary>
    class function Simbolos(const ANombre, ATipo: string; APagina, ATotal: Integer;
      const ASimbolos: TArray<TSimboloEncontrado>): string; static;
    /// <summary>Versión, esquema y recuentos del servidor, para comprobar que responde y qué trae.</summary>
    class function Estado(const AVersion: string; AEsquema: Integer; ASemantica: Boolean;
      ATrabajos, AArchivos: Integer): string; static;
    /// <summary>Metadatos de un archivo y sus símbolos. Sin contenido del archivo.</summary>
    class function Archivo(const AArchivo: TArchivoEncontrado; const ASimbolos: TArray<TSimboloApi>): string; static;
  end;

implementation

uses
  System.JSON,
  System.SysUtils;

function NumeroInt64(AValor: Int64): TJSONNumber;
begin
  Result := TJSONNumber.Create(IntToStr(AValor));
end;

function NumeroSimilitud(AValor: Single): TJSONNumber;
begin
  // Punto decimal siempre, con independencia de la configuración regional del equipo.
  Result := TJSONNumber.Create(FormatFloat('0.######', AValor, TFormatSettings.Invariant));
end;

/// <summary>Cabecera común de las búsquedas: modo, consulta, total, página y tamaño de página.</summary>
function Envoltorio(const AModo, AConsulta: string; APagina, ATotal: Integer): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('modo', AModo);
  Result.AddPair('q', AConsulta);
  Result.AddPair('total', TJSONNumber.Create(ATotal));
  Result.AddPair('pagina', TJSONNumber.Create(APagina));
  Result.AddPair('por_pagina', TJSONNumber.Create(TamanoPagina));
end;

function ArrayLineas(const ALineas: TArray<TLineaEncontrada>): TJSONArray;
var
  LLinea: TLineaEncontrada;
  LObjeto: TJSONObject;
begin
  Result := TJSONArray.Create;
  for LLinea in ALineas do
  begin
    LObjeto := TJSONObject.Create;
    LObjeto.AddPair('numero', TJSONNumber.Create(LLinea.Numero));
    LObjeto.AddPair('texto', LLinea.Texto);
    LObjeto.AddPair('contexto', LLinea.Contexto);
    Result.AddElement(LObjeto);
  end;
end;

function ArchivoContenido(const AArchivo: TArchivoEncontrado): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('id', TJSONNumber.Create(AArchivo.Id));
  Result.AddPair('ruta', AArchivo.Ruta);
  Result.AddPair('nombre', AArchivo.Nombre);
  Result.AddPair('resumen', AArchivo.Resumen);
  Result.AddPair('lineas', ArrayLineas(AArchivo.Lineas));
  Result.AddPair('total_lineas', TJSONNumber.Create(AArchivo.TotalLineas));
end;

function ArchivoLista(const AArchivo: TArchivoEncontrado): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('id', TJSONNumber.Create(AArchivo.Id));
  Result.AddPair('ruta', AArchivo.Ruta);
  Result.AddPair('nombre', AArchivo.Nombre);
  Result.AddPair('tamano', NumeroInt64(AArchivo.Tamano));
  Result.AddPair('fecha_modificacion', AArchivo.FechaModificacion);
end;

function Parametro(const ANombre, ADescripcion: string; AObligatorio: Boolean): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('nombre', ANombre);
  Result.AddPair('obligatorio', TJSONBool.Create(AObligatorio));
  Result.AddPair('descripcion', ADescripcion);
end;

/// <summary>Añade un endpoint al índice. Los parámetros se pasan como «nombre|obligatorio|descripción».</summary>
procedure AgregarEndpoint(AEndpoints: TJSONArray; const ARuta, ADescripcion: string;
  const AParametros: array of string);
var
  LEndpoint: TJSONObject;
  LLista: TJSONArray;
  LPartes: TArray<string>;
  I: Integer;
begin
  LEndpoint := TJSONObject.Create;
  LEndpoint.AddPair('ruta', ARuta);
  LEndpoint.AddPair('descripcion', ADescripcion);
  LLista := TJSONArray.Create;
  for I := 0 to Integer(Length(AParametros)) - 1 do
  begin
    LPartes := AParametros[I].Split(['|']);
    LLista.AddElement(Parametro(LPartes[0], LPartes[2], LPartes[1] = 'si'));
  end;
  LEndpoint.AddPair('parametros', LLista);
  AEndpoints.AddElement(LEndpoint);
end;

function RelacionJson(const ARelacion: TRelacionUnidad): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('nombre', ARelacion.Nombre);
  Result.AddPair('seccion', ARelacion.Seccion);
  Result.AddPair('archivo_id', TJSONNumber.Create(ARelacion.ArchivoId));
end;

function RelacionesJson(const ARelaciones: TArray<TRelacionUnidad>): TJSONArray;
var
  LRelacion: TRelacionUnidad;
begin
  Result := TJSONArray.Create;
  for LRelacion in ARelaciones do
    Result.AddElement(RelacionJson(LRelacion));
end;

function SimboloJson(const ASimbolo: TSimboloApi): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('nombre', ASimbolo.Nombre);
  Result.AddPair('tipo', ASimbolo.Tipo);
  Result.AddPair('padre', ASimbolo.Padre);
  Result.AddPair('firma', ASimbolo.Firma);
  Result.AddPair('linea_inicio', TJSONNumber.Create(ASimbolo.LineaInicio));
  Result.AddPair('linea_fin', TJSONNumber.Create(ASimbolo.LineaFin));
end;

{ TApiJson }

class function TApiJson.Error(const AMensaje: string): string;
var
  LRaiz: TJSONObject;
begin
  LRaiz := TJSONObject.Create;
  try
    LRaiz.AddPair('error', AMensaje);
    Result := LRaiz.ToJSON;
  finally
    LRaiz.Free;
  end;
end;

class function TApiJson.Indice: string;
var
  LRaiz: TJSONObject;
  LEndpoints: TJSONArray;
begin
  LRaiz := TJSONObject.Create;
  try
    LEndpoints := TJSONArray.Create;
    LRaiz.AddPair('nota', 'API de solo lectura. Todas las respuestas son JSON en UTF-8; los errores tienen la forma ' +
      '{"error": "..."}.');
    LRaiz.AddPair('endpoints', LEndpoints);
    AgregarEndpoint(LEndpoints, '/api', 'Este índice.', []);
    AgregarEndpoint(LEndpoints, '/api/trabajos', 'Trabajos (raíces indexadas) con su estado.', []);
    AgregarEndpoint(LEndpoints, '/api/buscar',
      'Búsqueda en el índice. modo=semantica solo con SemanticaActiva=1 (si no, 404).',
      ['q|si|Consulta con la misma sintaxis que la página de búsqueda.',
       'modo|no|contenido (por defecto), archivos, carpetas o semantica.',
       'raiz|no|Nombre del trabajo donde buscar.',
       'carpeta|no|Limitar a una carpeta.',
       'pagina|no|Página de resultados, entero desde 1.']);
    AgregarEndpoint(LEndpoints, '/api/usos',
      'Archivos que usan un identificador (quién llama a una rutina o usa una clase).',
      ['nombre|si|Identificador, por ejemplo CalcularImpuestoIVA.',
       'raiz|no|Nombre del trabajo donde buscar.',
       'carpeta|no|Limitar a una carpeta.',
       'pagina|no|Página de resultados, entero desde 1.']);
    AgregarEndpoint(LEndpoints, '/api/dependencias',
      'Unidades que usa una unidad Pascal y unidades que la usan. Avisa de dependencias circulares directas.',
      ['unidad|si|Nombre de la unidad, por ejemplo MiGuguel.Datos.Conexion.',
       'raiz|no|Nombre del trabajo donde buscar.']);
    AgregarEndpoint(LEndpoints, '/api/simbolos',
      'Dónde se define una clase, rutina o unidad: símbolos que coinciden con un nombre, con archivo y línea.',
      ['nombre|si|Nombre o parte del nombre del símbolo, por ejemplo TBuscador.',
       'tipo|no|unit, clase, record, interfaz, procedure, function, constructor, destructor, property, const o type.',
       'raiz|no|Nombre del trabajo donde buscar.',
       'carpeta|no|Limitar a una carpeta.',
       'pagina|no|Página de resultados, entero desde 1.']);
    AgregarEndpoint(LEndpoints, '/api/estado',
      'Versión de MiGuguel, versión del esquema y recuentos de trabajos y archivos.', []);
    AgregarEndpoint(LEndpoints, '/api/archivo',
      'Metadatos de un archivo indexado y sus símbolos. No devuelve el contenido del archivo.',
      ['id|si|Identificador del archivo (el que aparece en los resultados).']);
    Result := LRaiz.ToJSON;
  finally
    LRaiz.Free;
  end;
end;

class function TApiJson.Trabajos(const ATrabajos: TArray<TTrabajo>): string;
var
  LRaiz: TJSONObject;
  LLista: TJSONArray;
  LTrabajo: TTrabajo;
  LObjeto: TJSONObject;
begin
  LRaiz := TJSONObject.Create;
  try
    LLista := TJSONArray.Create;
    LRaiz.AddPair('trabajos', LLista);
    for LTrabajo in ATrabajos do
    begin
      LObjeto := TJSONObject.Create;
      LObjeto.AddPair('id', TJSONNumber.Create(LTrabajo.Id));
      LObjeto.AddPair('nombre', LTrabajo.Nombre);
      LObjeto.AddPair('ruta_raiz', LTrabajo.RutaRaiz);
      LObjeto.AddPair('estado', LTrabajo.Estado);
      LObjeto.AddPair('archivos_totales', TJSONNumber.Create(LTrabajo.ArchivosTotales));
      LObjeto.AddPair('vigilar', TJSONBool.Create(LTrabajo.Vigilar));
      LObjeto.AddPair('visible', TJSONBool.Create(LTrabajo.Visible));
      LLista.AddElement(LObjeto);
    end;
    Result := LRaiz.ToJSON;
  finally
    LRaiz.Free;
  end;
end;

class function TApiJson.BusquedaContenido(const AConsulta: string; APagina, ATotal: Integer;
  const AArchivos: TArray<TArchivoEncontrado>): string;
var
  LRaiz: TJSONObject;
  LResultados: TJSONArray;
  LArchivo: TArchivoEncontrado;
begin
  LRaiz := Envoltorio('contenido', AConsulta, APagina, ATotal);
  try
    LResultados := TJSONArray.Create;
    LRaiz.AddPair('resultados', LResultados);
    for LArchivo in AArchivos do
      LResultados.AddElement(ArchivoContenido(LArchivo));
    Result := LRaiz.ToJSON;
  finally
    LRaiz.Free;
  end;
end;

class function TApiJson.BusquedaArchivos(const AConsulta: string; APagina, ATotal: Integer;
  const AArchivos: TArray<TArchivoEncontrado>): string;
var
  LRaiz: TJSONObject;
  LResultados: TJSONArray;
  LArchivo: TArchivoEncontrado;
begin
  LRaiz := Envoltorio('archivos', AConsulta, APagina, ATotal);
  try
    LResultados := TJSONArray.Create;
    LRaiz.AddPair('resultados', LResultados);
    for LArchivo in AArchivos do
      LResultados.AddElement(ArchivoLista(LArchivo));
    Result := LRaiz.ToJSON;
  finally
    LRaiz.Free;
  end;
end;

class function TApiJson.BusquedaCarpetas(const AConsulta: string; APagina, ATotal: Integer;
  const ACarpetas: TArray<TCarpetaEncontrada>): string;
var
  LRaiz, LObjeto: TJSONObject;
  LResultados: TJSONArray;
  LCarpeta: TCarpetaEncontrada;
begin
  LRaiz := Envoltorio('carpetas', AConsulta, APagina, ATotal);
  try
    LResultados := TJSONArray.Create;
    LRaiz.AddPair('resultados', LResultados);
    for LCarpeta in ACarpetas do
    begin
      LObjeto := TJSONObject.Create;
      LObjeto.AddPair('id', TJSONNumber.Create(LCarpeta.Id));
      LObjeto.AddPair('ruta', LCarpeta.Ruta);
      LObjeto.AddPair('nombre', LCarpeta.Nombre);
      LObjeto.AddPair('num_archivos', TJSONNumber.Create(LCarpeta.NumArchivos));
      LResultados.AddElement(LObjeto);
    end;
    Result := LRaiz.ToJSON;
  finally
    LRaiz.Free;
  end;
end;

class function TApiJson.BusquedaSemantica(const AConsulta: string; APagina, ATotal: Integer;
  const AFragmentos: TArray<TResultadoSemantico>): string;
var
  LRaiz, LObjeto: TJSONObject;
  LResultados: TJSONArray;
  LFragmento: TResultadoSemantico;
begin
  LRaiz := Envoltorio('semantica', AConsulta, APagina, ATotal);
  try
    LResultados := TJSONArray.Create;
    LRaiz.AddPair('resultados', LResultados);
    for LFragmento in AFragmentos do
    begin
      LObjeto := TJSONObject.Create;
      LObjeto.AddPair('archivo_id', TJSONNumber.Create(LFragmento.ArchivoId));
      LObjeto.AddPair('ruta', LFragmento.Ruta);
      LObjeto.AddPair('simbolo', LFragmento.Simbolo);
      LObjeto.AddPair('linea_inicio', TJSONNumber.Create(LFragmento.LineaInicio));
      LObjeto.AddPair('linea_fin', TJSONNumber.Create(LFragmento.LineaFin));
      LObjeto.AddPair('similitud', NumeroSimilitud(LFragmento.Similitud));
      LObjeto.AddPair('texto', LFragmento.Texto);
      LResultados.AddElement(LObjeto);
    end;
    Result := LRaiz.ToJSON;
  finally
    LRaiz.Free;
  end;
end;

class function TApiJson.Usos(const ANombre: string; APagina, ATotal: Integer;
  const AArchivos: TArray<TArchivoEncontrado>): string;
var
  LRaiz: TJSONObject;
  LResultados: TJSONArray;
  LArchivo: TArchivoEncontrado;
begin
  LRaiz := TJSONObject.Create;
  try
    LRaiz.AddPair('nombre', ANombre);
    LRaiz.AddPair('total', TJSONNumber.Create(ATotal));
    LRaiz.AddPair('pagina', TJSONNumber.Create(APagina));
    LRaiz.AddPair('por_pagina', TJSONNumber.Create(TamanoPagina));
    LResultados := TJSONArray.Create;
    LRaiz.AddPair('resultados', LResultados);
    for LArchivo in AArchivos do
      LResultados.AddElement(ArchivoContenido(LArchivo));
    Result := LRaiz.ToJSON;
  finally
    LRaiz.Free;
  end;
end;

class function TApiJson.Dependencias(const AUnidad: string; const AUsa, AUsadaPor: TArray<TRelacionUnidad>;
  const ACirculares: TArray<string>): string;
var
  LRaiz: TJSONObject;
  LCirculares: TJSONArray;
  LNombre: string;
begin
  LRaiz := TJSONObject.Create;
  try
    LRaiz.AddPair('unidad', AUnidad);
    LRaiz.AddPair('usa', RelacionesJson(AUsa));
    LRaiz.AddPair('usada_por', RelacionesJson(AUsadaPor));
    LCirculares := TJSONArray.Create;
    LRaiz.AddPair('circulares', LCirculares);
    for LNombre in ACirculares do
      LCirculares.Add(LNombre);
    Result := LRaiz.ToJSON;
  finally
    LRaiz.Free;
  end;
end;

class function TApiJson.Simbolos(const ANombre, ATipo: string; APagina, ATotal: Integer;
  const ASimbolos: TArray<TSimboloEncontrado>): string;
var
  LRaiz, LObjeto: TJSONObject;
  LResultados: TJSONArray;
  LSimbolo: TSimboloEncontrado;
begin
  LRaiz := TJSONObject.Create;
  try
    LRaiz.AddPair('nombre', ANombre);
    LRaiz.AddPair('tipo', ATipo);
    LRaiz.AddPair('total', TJSONNumber.Create(ATotal));
    LRaiz.AddPair('pagina', TJSONNumber.Create(APagina));
    LRaiz.AddPair('por_pagina', TJSONNumber.Create(TamanoPagina));
    LResultados := TJSONArray.Create;
    LRaiz.AddPair('resultados', LResultados);
    for LSimbolo in ASimbolos do
    begin
      LObjeto := TJSONObject.Create;
      LObjeto.AddPair('archivo_id', TJSONNumber.Create(LSimbolo.ArchivoId));
      LObjeto.AddPair('ruta', LSimbolo.Ruta);
      LObjeto.AddPair('nombre', LSimbolo.Nombre);
      LObjeto.AddPair('tipo', LSimbolo.Tipo);
      LObjeto.AddPair('firma', LSimbolo.Firma);
      LObjeto.AddPair('linea', TJSONNumber.Create(LSimbolo.Linea));
      LResultados.AddElement(LObjeto);
    end;
    Result := LRaiz.ToJSON;
  finally
    LRaiz.Free;
  end;
end;

class function TApiJson.Estado(const AVersion: string; AEsquema: Integer; ASemantica: Boolean;
  ATrabajos, AArchivos: Integer): string;
var
  LRaiz: TJSONObject;
begin
  LRaiz := TJSONObject.Create;
  try
    LRaiz.AddPair('version', AVersion);
    LRaiz.AddPair('esquema', TJSONNumber.Create(AEsquema));
    LRaiz.AddPair('semantica_activa', TJSONBool.Create(ASemantica));
    LRaiz.AddPair('trabajos', TJSONNumber.Create(ATrabajos));
    LRaiz.AddPair('archivos', TJSONNumber.Create(AArchivos));
    Result := LRaiz.ToJSON;
  finally
    LRaiz.Free;
  end;
end;

class function TApiJson.Archivo(const AArchivo: TArchivoEncontrado; const ASimbolos: TArray<TSimboloApi>): string;
var
  LRaiz: TJSONObject;
  LSimbolos: TJSONArray;
  LSimbolo: TSimboloApi;
begin
  LRaiz := TJSONObject.Create;
  try
    LRaiz.AddPair('id', TJSONNumber.Create(AArchivo.Id));
    LRaiz.AddPair('ruta', AArchivo.Ruta);
    LRaiz.AddPair('nombre', AArchivo.Nombre);
    LRaiz.AddPair('extension', AArchivo.Extension);
    LRaiz.AddPair('tamano', NumeroInt64(AArchivo.Tamano));
    LRaiz.AddPair('fecha_modificacion', AArchivo.FechaModificacion);
    LRaiz.AddPair('raiz', AArchivo.Raiz);
    LRaiz.AddPair('resumen', AArchivo.Resumen);
    LSimbolos := TJSONArray.Create;
    LRaiz.AddPair('simbolos', LSimbolos);
    for LSimbolo in ASimbolos do
      LSimbolos.AddElement(SimboloJson(LSimbolo));
    Result := LRaiz.ToJSON;
  finally
    LRaiz.Free;
  end;
end;

end.
