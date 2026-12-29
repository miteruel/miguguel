// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Semantica.Interfaces;

interface

uses
  System.SysUtils;

type
  /// <summary>Se lanza al usar un proveedor de embeddings que la configuración tiene desactivado.</summary>
  EProveedorDesactivado = class(Exception);

  /// <summary>El proveedor de chat no puede responder con un formato JSON (solo lo hace Ollama).</summary>
  EChatSinJson = class(Exception);

  /// <summary>Ámbito de una búsqueda semántica: la misma idea que el de la búsqueda normal.</summary>
  TAmbitoBusqueda = record
    Raiz: string;
    Dentro: string;
  end;

  /// <summary>Un fragmento (función o sección) encontrado por similitud.</summary>
  TResultadoSemantico = record
    FragmentoId: Integer;
    ArchivoId: Integer;
    Ruta: string;
    LineaInicio: Integer;
    LineaFin: Integer;
    /// <summary>Rutina a la que pertenece el fragmento ('TCliente.Guardar'), o vacío si es código de sección.</summary>
    Simbolo: string;
    /// <summary>Principio del texto del fragmento, para mostrarlo en los resultados.</summary>
    Texto: string;
    /// <summary>Coseno entre la consulta y el fragmento: de -1 a 1, más alto es más parecido.</summary>
    Similitud: Single;
  end;

  /// <summary>Genera un vector por texto. Cada modelo tiene una dimensión fija.</summary>
  IProveedorEmbeddings = interface
    ['{6B2F9C1E-4A7D-4E3B-9F18-2D5C8A7E1B40}']
    function NombreModelo: string;
    function Dimension: Integer;
    function GenerarEmbeddings(const ATextos: TArray<string>): TArray<TArray<Single>>;
  end;

  /// <summary>Modelo de lenguaje que responde una pregunta a partir de un contexto ya preparado.</summary>
  IProveedorChat = interface
    ['{7E3A9D52-1B64-4F08-9C2D-5A8E6B1F3C47}']
    function NombreModelo: string;
    /// <summary>ASistema fija el comportamiento del modelo; APregunta lleva el contexto y la pregunta.</summary>
    function Responder(const ASistema, APregunta: string): string;
  end;

  /// <summary>
  /// Sanea un texto de datos no fiables antes de mandarlo al modelo (páginas, archivos, mensajes de otras sesiones). Devuelve
  /// el texto listo para el modelo; AOrigen dice de dónde viene. No bloquea: el texto sospechoso va envuelto y se avisa.
  /// </summary>
  ISaneadorTexto = interface
    ['{EA9BBAD8-0F0D-4B67-B176-5E813073140B}']
    function Sanear(const ATexto, AOrigen: string): string;
  end;

  /// <summary>Lo que Ollama dice haber hecho en una llamada de chat y cuánto tardó (tiempos en segundos).</summary>
  TMedidasChat = record
    /// <summary>Tiempo de reloj de la llamada entera.</summary>
    EsperaS: Double;
    /// <summary>Carga del modelo en memoria (0 si ya estaba cargado).</summary>
    CargaS: Double;
    EntradaTok: Integer;
    EntradaS: Double;
    SalidaTok: Integer;
    SalidaS: Double;
    /// <summary>stop (terminó), length (se quedó sin contexto o sin tokens)...</summary>
    RazonFin: string;
    /// <summary>Caracteres de razonamiento que el modelo devolvió aparte de la respuesta.</summary>
    CaracteresPensamiento: Integer;
  end;

  /// <summary>
  /// Chat que además mide cada llamada y puede descargar el modelo de memoria. A diferencia de Responder, ResponderMedido no
  /// lanza error si la respuesta llega vacía: quien evalúa quiere verlo, con su RazonFin.
  /// </summary>
  IProveedorChatMedido = interface(IProveedorChat)
    ['{3D8F2A64-9B17-4C5E-8A03-6E1D4B7C9F25}']
    /// <summary>AMaxTokens &gt; 0 limita lo que genera el modelo.</summary>
    function ResponderMedido(const ASistema, APregunta: string; AMaxTokens: Integer; out AMedidas: TMedidasChat): string;
    /// <summary>Saca el modelo de memoria. No falla si no se puede.</summary>
    procedure Descargar;
  end;

  /// <summary>
  /// Chat que responde con un texto JSON ajustado a un esquema: Ollama lo fuerza al generar. El texto de la respuesta es el
  /// JSON, sin bloques de razonamiento.
  /// </summary>
  IProveedorChatJson = interface(IProveedorChat)
    ['{B5E1A7D3-2C94-4F68-9A11-7D3E8C2B6F40}']
    /// <summary>AEsquemaJson: esquema JSON (texto) de la respuesta.</summary>
    function ResponderJson(const ASistema, APregunta, AEsquemaJson: string): string;
  end;

  /// <summary>Una de las opciones de una elección: su identificador y la descripción que lee el modelo.</summary>
  TOpcionDecision = record
    Id: string;
    Descripcion: string;
  end;

  /// <summary>Lo que eligió un modelo de decisión y con cuánta confianza (0 a 1: lo concentradas que están las probabilidades).</summary>
  TEleccionDecision = record
    Opcion: string;
    Confianza: Double;
  end;

  /// <summary>
  /// Modelo de decisión: no genera texto, elige entre opciones cerradas a partir de un texto (el «estado») en un solo paso.
  /// </summary>
  IProveedorDecision = interface
    ['{5C2E8B71-3D94-4A6F-B1E8-9F0A7D2C4E63}']
    function NombreModelo: string;
    function Elegir(const AEstado, AInstrucciones: string; const AOpciones: TArray<TOpcionDecision>): TEleccionDecision;
  end;

  /// <summary>Busca los fragmentos más parecidos a una consulta en lenguaje natural.</summary>
  IBuscadorSemantico = interface
    ['{C1D4E7A2-8B3F-4C6D-A5E9-7F0B2D9C3E61}']
    /// <summary>
    /// Devuelve los fragmentos del rango [AInicio, AInicio + ACuenta) ordenados por similitud, y en ATotal
    /// cuántos fragmentos parecidos hay en total (todos los que tienen vector en el ámbito).
    /// </summary>
    function Buscar(const AConsulta: string; const AAmbito: TAmbitoBusqueda; AInicio, ACuenta: Integer;
      out ATotal: Integer): TArray<TResultadoSemantico>;
  end;

implementation

end.
