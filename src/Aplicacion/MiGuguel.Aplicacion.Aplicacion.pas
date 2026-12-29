// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Aplicacion.Aplicacion;

interface

uses
  MiGuguel.Indexador.Gestor,
  MiGuguel.Nucleo.Configuracion,
  MiGuguel.Nucleo.RutasPropias,
  MiGuguel.Indexador.Vigilancia,
  MiGuguel.Semantica.Conversaciones,
  MiGuguel.Semantica.Interfaces;

type
  /// <summary>
  /// Estado global de la aplicación: configuración, rutas de trabajo (relativas a la carpeta
  /// del ejecutable), el proveedor de embeddings y el gestor de trabajos en segundo plano.
  /// </summary>
  TAplicacion = class sealed
  public const
    /// <summary>Versión de MiGuguel que anuncian el servidor MCP y la web. Debe coincidir con el VerInfo de MiGuguel.dproj.</summary>
    VersionAplicacion = '1.3.0.0';
  strict private
    class var FConfiguracion: TConfiguracion;
    class var FRutaBase: string;
    class var FRutaBaseDatos: string;
    class var FGestor: TGestorTrabajos;
    class var FChatBase: IProveedorChat;
    class var FSaneador: ISaneadorTexto;
    class var FNombreProveedorChat: string;
    class var FDriverChat: string;
    class var FUrlChat: string;
    class var FConversaciones: TAlmacenConversaciones;
    class var FVigilancia: TVigilancia;
  public
    class procedure Inicializar;
    /// <summary>Detiene el gestor (cancela y espera a los hilos) y libera la configuración.</summary>
    class procedure Finalizar;
    class function RutaPlantillas: string; static;
    class function RutaEstaticos: string; static;
    class property Configuracion: TConfiguracion read FConfiguracion;
    /// <summary>Proveedor de chat en uso: ollama o makerai. Puede cambiar en caliente (CambiarProveedorChat).</summary>
    class function ProveedorChatNombre: string; static;
    /// <summary>Driver de MakerAI en uso; vacío con Ollama.</summary>
    class function DriverChat: string; static;
    /// <summary>URL del proveedor de chat en uso.</summary>
    class function UrlChat: string; static;
    /// <summary>
    /// Cambia el proveedor de chat sin reiniciar. Con ollama, AModelo es el modelo de Ollama (vacío: el de MiGuguel.ini).
    /// Con makerai, ADriver es el driver, AUrl la URL (vacía: la del driver) y AModelo el modelo. Los procesos que
    /// ya están en marcha terminan la unidad en curso con el proveedor anterior.
    /// </summary>
    class procedure CambiarProveedorChat(const ANombre, ADriver, AUrl, AModelo: string); static;
    /// <summary>
    /// True si el programa corre bajo un depurador (el del IDE, por ejemplo). Ahí cada petición web tarda ~100 ms de más
    /// porque el depurador se detiene en las excepciones internas de Indy: no es un fallo del programa.
    /// </summary>
    class function BajoDepurador: Boolean; static;
    class property RutaBase: string read FRutaBase;
    /// <summary>Fija la base activa y la comunica a los adaptadores (ver MiGuguel.Nucleo.RutasPropias).</summary>
    class procedure FijarRutaBaseDatos(const AValor: string); static;
    /// <summary>Base de datos activa. Cambia con TBases.Cambiar; MiGuguel.ini solo da la de arranque.</summary>
    class property RutaBaseDatos: string read FRutaBaseDatos write FijarRutaBaseDatos;
    class property Gestor: TGestorTrabajos read FGestor write FGestor;
    /// <summary>Proveedor de embeddings. Si SemanticaActiva=0 existe pero no hace ninguna petición.</summary>
    class function Proveedor: IProveedorEmbeddings; static;
    /// <summary>Modelo de chat para «Preguntar al código». Con SemanticaActiva=0 existe pero no hace ninguna petición.</summary>
    class function ProveedorChat: IProveedorChat; static;
    /// <summary>
    /// Modelo de decisión (clasificar hallazgos por tipo). Existe siempre; sin SemanticaActiva=1 y DecisionActiva=1 no hace
    /// ninguna petición.
    /// </summary>
    class function ProveedorDecision: IProveedorDecision; static;
    /// <summary>Modelo de chat que se usa ahora: el del proveedor, que puede haber cambiado desde MiGuguel.ini.</summary>
    class function ModeloChat: string; static;
    /// <summary>Cambia el modelo de chat sin reiniciar. Hasta el siguiente arranque; MiGuguel.ini no se toca.</summary>
    class procedure CambiarModeloChat(const AModelo: string); static;
    /// <summary>Conversaciones de «Preguntar al código» (en memoria).</summary>
    class property Conversaciones: TAlmacenConversaciones read FConversaciones;
    /// <summary>Vigilantes de carpetas de los trabajos con «vigilar». Se crea tras el gestor; puede ser nil.</summary>
    class property Vigilancia: TVigilancia read FVigilancia write FVigilancia;
  end;

implementation

uses
  MiGuguel.Datos.Buzon,
  MiGuguel.Nucleo.Entorno,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.EstadoDeCambios,
  MiGuguel.Nucleo.GuguAvisos,
  MiGuguel.Nucleo.Modulos,
  MiGuguel.Nucleo.Rafagas,
  MiGuguel.Nucleo.Registro,
  MiGuguel.Nucleo.RegistroMcp,
  System.IOUtils,
  System.SysUtils,
  Winapi.Windows,
  MiGuguel.Semantica.Decision,
  MiGuguel.Semantica.Ollama,
  MiGuguel.Semantica.OllamaChat,
  MiGuguel.Semantica.Proveedores,
  MiGuguel.Semantica.Resumenes,
  MiGuguel.Semantica.MakerAi,
  MiGuguel.Semantica.Saneador;

class function TAplicacion.BajoDepurador: Boolean;
begin
  Result := IsDebuggerPresent;
end;

class procedure TAplicacion.FijarRutaBaseDatos(const AValor: string);
begin
  FRutaBaseDatos := AValor;
  TRutasPropias.Fijar(FRutaBaseDatos, FRutaBase);
end;

class procedure TAplicacion.Inicializar;
begin
  FRutaBase := ExtractFilePath(ParamStr(0));
  TRutasPropias.Fijar(FRutaBaseDatos, FRutaBase);
  // Cómo está el .ini al arrancar, antes de leerlo: estado_de_cambios compara con esto qué claves han cambiado después.
  TEstadoDeCambios.MarcarArranque(TPath.Combine(FRutaBase, TConfiguracion.NombreArchivoIni));
  FConfiguracion := TConfiguracion.Create(TPath.Combine(FRutaBase, TConfiguracion.NombreArchivoIni));
  TEntorno.FijarConfiguracion(FConfiguracion);
  // Con auto, el proceso queda en español y cada petición web elige por su cabecera (TEnrutadorWeb.Procesar).
  TIdioma.FijarDefecto(FConfiguracion.Idioma);
  TGuguAvisos.NombreLocal := FConfiguracion.NombreGugu;
  TRegistroMcp.Configurar(FConfiguracion.McpRegistro, TPath.Combine(TPath.Combine(FRutaBase, 'datos'), 'mcp'),
    FConfiguracion.McpRegistroDias, FConfiguracion.McpRegistroMaxCaracteres);
  if BajoDepurador then
    TRegistro.Info('Aviso: el programa corre bajo un depurador. Las peticiones web irán ~100 ms más lentas de lo normal; ' +
      'para medir o usarlo de verdad, ejecútalo sin depurar.');
  TGeneradorResumenes.FijarIncluirDocumentos(FConfiguracion.ResumenesDocumentos);
  TGeneradorResumenes.FijarTramos(FConfiguracion.ResumenesPorTramos, FConfiguracion.ResumenesMaxTramos,
    FConfiguracion.ResumenesTamanoTramo);
  TGeneradorResumenes.FijarMaxCaracteres(FConfiguracion.ResumenesMaxCaracteres);
  TBuzon.FijarTokens(FConfiguracion.BuzonTokens);
  TRafagas.Configurar(FConfiguracion.ResumenesRafaga, FConfiguracion.ResumenesDescansoSeg * 1000,
    FConfiguracion.EmbeddingsRafaga, FConfiguracion.EmbeddingsDescansoSeg * 1000);
  TProveedoresActuales.FijarEmbeddings(TProveedorOllama.Create(FConfiguracion.OllamaUrl, FConfiguracion.OllamaModelo,
    FConfiguracion.SemanticaActiva));
  FDriverChat := '';
  // MakerAI es un plugin: sin el grupo «makerai» (compilado y en Modulos) se usa Ollama aunque el .ini diga makerai.
  if (FConfiguracion.ProveedorChat = 'makerai') and not TModulos.Disponible('makerai', FConfiguracion.Modulos) then
  begin
    TRegistro.Aviso('ProveedorChat=makerai, pero el grupo «makerai» no está disponible (no compilado o fuera de Modulos): se usa Ollama.');
    FNombreProveedorChat := 'ollama';
  end
  else
    FNombreProveedorChat := FConfiguracion.ProveedorChat;
  if FNombreProveedorChat = 'makerai' then
  begin
    FDriverChat := FConfiguracion.MakerAiDriver;
    FUrlChat := FConfiguracion.MakerAiUrl;
    FChatBase := CrearProveedorMakerAi(FConfiguracion.MakerAiDriver, FConfiguracion.MakerAiUrl,
      FConfiguracion.MakerAiModeloChat, FConfiguracion.SemanticaActiva, FConfiguracion.OllamaContextoChat);
  end
  else
  begin
    FUrlChat := FConfiguracion.OllamaUrl;
    FChatBase := TProveedorOllamaChat.Create(FConfiguracion.OllamaUrl, FConfiguracion.OllamaModeloChat,
      FConfiguracion.SemanticaActiva, FConfiguracion.OllamaTiempoChatSegundos * 1000, FConfiguracion.OllamaContextoChat);
  end;
  // El chat va envuelto por el saneador. La base queda aparte: CambiarModeloChat necesita el proveedor real.
  if MakerAiDisponible then
    FSaneador := CrearSaneadorMakerAi
  else
    FSaneador := TSaneadorSinFiltro.Create;
  TProveedoresActuales.FijarChat(TProveedorSaneado.Create(FChatBase, FSaneador));
  // Va siempre a Ollama (el contrato /v1/systemone es suyo), aunque el chat sea de MakerAI.
  TProveedoresActuales.FijarDecision(TProveedorDecisionOllama.Create(FConfiguracion.OllamaUrl, FConfiguracion.DecisionModelo,
    FConfiguracion.SemanticaActiva and FConfiguracion.DecisionActiva, FConfiguracion.OllamaTiempoChatSegundos * 1000));
  FConversaciones := TAlmacenConversaciones.Create;
end;

class procedure TAplicacion.Finalizar;
begin
  // Los vigilantes llaman al gestor: se paran antes que él.
  FreeAndNil(FVigilancia);
  FreeAndNil(FGestor);
  TProveedoresActuales.Limpiar;
  FChatBase := nil;
  FSaneador := nil;
  FreeAndNil(FConversaciones);
  TEntorno.FijarConfiguracion(nil);
  FreeAndNil(FConfiguracion);
end;

class function TAplicacion.Proveedor: IProveedorEmbeddings;
begin
  Result := TProveedoresActuales.Embeddings;
end;

class function TAplicacion.ProveedorChat: IProveedorChat;
begin
  Result := TProveedoresActuales.Chat;
end;

class function TAplicacion.ProveedorDecision: IProveedorDecision;
begin
  Result := TProveedoresActuales.Decision;
end;

class function TAplicacion.ProveedorChatNombre: string;
begin
  Result := FNombreProveedorChat;
end;

class function TAplicacion.DriverChat: string;
begin
  Result := FDriverChat;
end;

class function TAplicacion.UrlChat: string;
begin
  Result := FUrlChat;
end;

class procedure TAplicacion.CambiarProveedorChat(const ANombre, ADriver, AUrl, AModelo: string);
var
  LNuevo: IProveedorChat;
begin
  if ANombre = 'makerai' then
  begin
    LNuevo := CrearProveedorMakerAi(ADriver, AUrl, AModelo, FConfiguracion.SemanticaActiva, FConfiguracion.OllamaContextoChat);
    FDriverChat := ADriver;
    FUrlChat := AUrl;
  end
  else
  begin
    if AModelo <> '' then
      LNuevo := TProveedorOllamaChat.Create(FConfiguracion.OllamaUrl, AModelo, FConfiguracion.SemanticaActiva,
        FConfiguracion.OllamaTiempoChatSegundos * 1000, FConfiguracion.OllamaContextoChat)
    else
      LNuevo := TProveedorOllamaChat.Create(FConfiguracion.OllamaUrl, FConfiguracion.OllamaModeloChat,
        FConfiguracion.SemanticaActiva, FConfiguracion.OllamaTiempoChatSegundos * 1000,
        FConfiguracion.OllamaContextoChat);
    FDriverChat := '';
    FUrlChat := FConfiguracion.OllamaUrl;
  end;
  FNombreProveedorChat := ANombre;
  FChatBase := LNuevo;
  TProveedoresActuales.FijarChat(TProveedorSaneado.Create(LNuevo, FSaneador));
  // El gestor usa el mismo proveedor para resúmenes y entidades: si esas opciones están activas, se actualizan.
  if Assigned(FGestor) then
  begin
    if Assigned(FGestor.ProveedorChat) then
      FGestor.ProveedorChat := TProveedoresActuales.Chat;
    if Assigned(FGestor.ProveedorEntidades) then
      FGestor.ProveedorEntidades := TProveedoresActuales.Chat;
  end;
end;

class function TAplicacion.ModeloChat: string;
begin
  if TProveedoresActuales.Chat <> nil then
    Result := TProveedoresActuales.Chat.NombreModelo
  else if FConfiguracion <> nil then
    Result := FConfiguracion.OllamaModeloChat
  else
    Result := '';
end;

class procedure TAplicacion.CambiarModeloChat(const AModelo: string);
begin
  if (FChatBase <> nil) and ((FChatBase as TObject) is TProveedorOllamaChat) then
    TProveedorOllamaChat(FChatBase as TObject).FijarModelo(AModelo);
end;

class function TAplicacion.RutaPlantillas: string;
begin
  Result := TPath.Combine(FRutaBase, 'plantillas');
end;

class function TAplicacion.RutaEstaticos: string;
begin
  Result := TPath.Combine(FRutaBase, 'estaticos');
end;

end.
