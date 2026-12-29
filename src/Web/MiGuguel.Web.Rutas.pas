// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Rutas;

interface

uses
  Web.HTTPApp;

type
  TRutaWeb = (rwNoEncontrada, rwInicio, rwEstadisticas, rwCambiosRecientes, rwTrabajosPagina, rwTrabajosLista, rwTrabajosPausarTodos,
    rwTrabajosReanudarTodos, rwLog, rwTrabajoInforme,
    rwTrabajoFormularioNuevo, rwTrabajoFormularioEditar, rwTrabajoCrear, rwTrabajoGuardar, rwTrabajoIndexar,
    rwTrabajoPausar, rwTrabajoReanudar, rwTrabajoCancelar, rwTrabajoVaciar, rwTrabajoPararVaciado, rwTrabajoEliminar,
    rwTrabajoRegenerar, rwTrabajoExportar, rwTrabajoImportar, rwBuscar, rwExportar, rwCarpetasSugerir,
    rwArchivoAbrir, rwCarpetaAbrir, rwArchivoVer, rwAsistente, rwAsistenteGuardar, rwRecetas, rwRecetasEditar, rwRecetasGuardar, rwRecetasBorrar, rwRecetasEjecutar, rwRecetasInforme, rwRecetasPaso, rwIdiomaJs, rwMultimedia, rwMultimediaArchivo, rwArchivoEditar, rwManualIndice, rwManual, rwManualImagen, rwAyudaDelphi, rwAyudaDelphiNombre, rwAyudaDelphiImagen, rwEstado, rwOllamaModeloChat, rwProcesos, rwProcesosConsulta, rwPromptsEditar, rwPromptsGuardar, rwPromptsRestaurar, rwPromptsNuevo, rwPromptsCrear, rwConsejo, rwMover, rwMoverConfirmar, rwEstadoAjuste, rwEstadoModelos, rwEstadoGuardar, rwEstadoConfiguracion, rwEstadoRafagas, rwA2ATarjeta, rwA2AMensaje,
    rwDependencias, rwDependenciasExportar, rwDuplicados, rwGemelas, rwGemelasPareja, rwGemelasComparar, rwGemelasParche, rwGemelasEliminar, rwReglas, rwCapas, rwArbolClases, rwRelaciones, rwSemantica, rwRepetidos, rwSuma, rwSumaFusionar, rwLlamadas, rwRamas, rwRamasConfirmar, rwRamasQuitar, rwRamasIncluir, rwTablas, rwTablasExportar, rwTablasBorrar, rwTablasEditarForm, rwTablasGuardar, rwEsquema, rwGlosario, rwIncorporacion, rwCalidad, rwMigracion, rwReglasArquitectura, rwSentenciasWith, rwDiff, rwTrabajoSoloLectura, rwTrabajoInformePdf, rwEstilo, rwComparar, rwExplicar, rwCsv, rwCsvVer, rwCsvPreguntar, rwPublicar, rwPublicarCrear, rwBasesCambiar, rwBasesCrear, rwCalor, rwEvolucion, rwImpactoArchivo, rwDocumentacion, rwZombis, rwZombisArchivar, rwArchivados, rwArchivadosRestaurar, rwComprobaciones, rwComprobacionesCancelar, rwParcelas, rwParcelasEliminar, rwParcelasVacias, rwParcelasVaciasEliminar, rwParcelasCubiertas, rwParcelasCubiertasEliminar, rwResumen, rwErrores, rwCompartido, rwRutaLectura, rwResumenHistoria, rwCarpetasSemanticas, rwBoletin, rwResumenSuscribir, rwResumenDesuscribir, rwRiesgo, rwRevisionBorrador, rwCalibracion, rwCalibracionEjecutar, rwNotas, rwNotasArchivo,
    rwNotasGuardar, rwNotasEliminar, rwMuertas, rwSalud, rwCambios, rwProyectos, rwHerramientas, rwHerramientaWeb, rwHerramientaWebEjecutar, rwResultadoPendiente, rwEnlaces, rwEnlacesGuardar, rwEnlacesBorrar, rwEnlacesIndexar, rwExplorar,
    rwExplorarHijos, rwExplorarTipo, rwFicha, rwFichaEjecutar, rwDescargaPaquete, rwParejas, rwParejasCodigo, rwParejasNueva, rwParejasEstado, rwParejasBorrar, rwParejasAjustes, rwParejasAjustesGuardar, rwParejasConectar, rwParejasRdc,
    rwGuguEmparejar, rwGuguEstado, rwTrabajoProgreso, rwTrabajoProgresoFragmento, rwTrabajoProgresoTipo, rwDecisiones, rwDecisionesNueva, rwDecisionesEliminar,
    rwMapa, rwCoCambios, rwParejasBuscar, rwGuguBuscar, rwGuguConsulta, rwGuguRepo, rwTareas, rwTareasAprobar, rwTareasRechazar, rwTareasCancelar, rwTareasBorrarAntiguas, rwTareasPedir, rwHallazgos, rwHallazgosMarcar, rwHallazgosAnalizar, rwHallazgosModelo, rwHallazgosParar, rwHallazgosReanalizar, rwHallazgosClasificar, rwHallazgosTipo, rwHallazgosSarif, rwAntesDelCommit, rwPlanificar, rwAsistentesSeccion, rwSeguridad, rwSeguridadSeccion, rwSeguridadBomCorregir, rwMapas, rwHistoria, rwMantenimiento, rwAsistentesAccion, rwEvaluar, rwEvaluarLanzar, rwEvaluarParar, rwEvaluarBorrar, rwInforme, rwRevisionCompartida, rwPendientes, rwSugerirSimbolos, rwCopias, rwCopiasCrear, rwCopiasEliminar,
    rwCopiasDescargar, rwCopiasCompactar, rwCopiasDiaria, rwCopiasDiariaVer, rwCopiasDiariaRecuperar, rwApiIndice, rwApiTrabajos, rwApiBuscar, rwApiUsos, rwApiDependencias, rwApiSimbolos, rwApiEstado, rwApiArchivo, rwPerfil, rwPerfilReiniciar, rwPerfilExportar, rwPerfilInforme, rwOllamaProbar, rwProyectosWeb, rwProyectosWebConfirmar, rwProyectosWebEstado, rwProyectosWebTraer, rwProyectosWebDejar, rwRepos, rwReposDetalle, rwReposConfirmar, rwReposIniciar, rwReposActualizar,
    rwMcpMensaje, rwMcpNoPermitido, rwAnalisis, rwEntidades, rwAyuda, rwTuGuguel, rwTuGuguelCrear, rwTuGuguelCompilar, rwTuGuguelEstado, rwMinimoInicio, rwMinimoEstado, rwConsultaAbrir, rwTuGuguelAbrir, rwCustomBuscar, rwUtilidades, rwUtilidadesIndexar, rwCustomArchivo, rwCustomDependencias, rwCustomApiBuscar, rwCustomApiUsos, rwCustomApiDependencias, rwCustomMcp, rwCustomMcpGet, rwAuditoriaGugu, rwAuditoriaGuguExportar,
    rwSobresGugu, rwSobresGuguSesion, rwSobresGuguCrear, rwSobresGuguUnirse, rwSobresGuguEnviar, rwSobresGuguCerrar,
    rwSobresGuguClave, rwSobresGuguToken, rwUsoMcp, rwComprobacionesLanzar, rwUsosCompilador, rwEvaluarContinuar, rwAtlas, rwAtlasRevisar, rwPastree, rwPastreeConsultar, rwBitacora, rwBitacoraExportar, rwBitacoraEvento,
    rwEncargos, rwEncargo, rwEncargoCambios, rwEncargoDeshacer, rwEncargoDeshacerLineas, rwEncargoDecision, rwEncargosBorrar, rwEncargosEvento, rwEncargosRevisado, rwAtencion, rwAtencionContenido, rwAtencionResumen, rwAtencionNumero, rwMisReglas, rwMisReglasEditar, rwMisReglasGuardar, rwMisReglasBorrar, rwMisReglasResultado, rwMisReglasVisto, rwMiDia, rwMiDiaExportar, rwFallosRepetidos, rwArchivosConflictivos, rwArchivoLinea, rwRegistrarAgentes, rwRegistrarAgentesHacer, rwArchivoHistoria, rwBuscarTodo, rwBuscarTodoFuente,
    rwIdeUnidad, rwIdeRecoger, rwIdeVer,
    rwIdeUsos, rwIdeBuscar, rwIdeCambios, rwIdeHoy, rwIdeToque, rwIdeNota, rwIdeHallazgo,
    rwIdeMarcas, rwIdeLinea, rwIdeRevision, rwIdeLlamadas, rwIdeEjemplos, rwIdeError, rwIdePruebas, rwIdePruebasEstado, rwIdeExplicar, rwIdeExplicarEstado,
    rwDialogos, rwDialogo, rwDialogosArchivar);

  TDefinicionRuta = record
    Metodo: string;
    Patron: string;
    Ruta: TRutaWeb;
  end;

  /// <summary>
  /// Comparación de rutas con parámetros: '/trabajos/{id}/pausar' coincide con '/trabajos/3/pausar'
  /// y devuelve ['3']. Los segmentos literales se comparan exactos.
  /// </summary>
  TPatronRuta = class sealed
  public
    class function Coincide(const APatron, ARuta: string; out AParametros: TArray<string>): Boolean; static;
  end;

type
  /// <summary>Tabla de rutas de un grupo y su despachador. Cada grupo se registra al cargar su unidad.</summary>
  TDefinicionesRutaFn = function: TArray<TDefinicionRuta>;
  TDespacharRutaFn = function(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse): Boolean;

  /// <summary>
  /// Rutas de los grupos compilados en este binario. Cada unidad de grupo se registra en su initialization: el
  /// enrutador no importa los grupos, solo consulta este registro.
  /// </summary>
  TRegistroRutas = class sealed
  public
    class procedure Registrar(ADefiniciones: TDefinicionesRutaFn; ADespachar: TDespacharRutaFn); static;
    class function Definiciones: TArray<TDefinicionRuta>; static;
    class function Despachar(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse): Boolean; static;
  end;

function Definir(const AMetodo, APatron: string; ARuta: TRutaWeb): TDefinicionRuta;

implementation

uses
  System.Generics.Collections,
  System.SysUtils;

type
  TGrupoRutas = record
    Definiciones: TDefinicionesRutaFn;
    Despachar: TDespacharRutaFn;
  end;

var
  GGrupos: TList<TGrupoRutas>;

function Definir(const AMetodo, APatron: string; ARuta: TRutaWeb): TDefinicionRuta;
begin
  Result.Metodo := AMetodo;
  Result.Patron := APatron;
  Result.Ruta := ARuta;
end;

class procedure TRegistroRutas.Registrar(ADefiniciones: TDefinicionesRutaFn; ADespachar: TDespacharRutaFn);
var
  LGrupo: TGrupoRutas;
begin
  LGrupo.Definiciones := ADefiniciones;
  LGrupo.Despachar := ADespachar;
  GGrupos.Add(LGrupo);
end;

class function TRegistroRutas.Definiciones: TArray<TDefinicionRuta>;
var
  LGrupo: TGrupoRutas;
  LLista: TList<TDefinicionRuta>;
begin
  LLista := TList<TDefinicionRuta>.Create;
  try
    for LGrupo in GGrupos do
      LLista.AddRange(LGrupo.Definiciones());
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TRegistroRutas.Despachar(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse): Boolean;
var
  LGrupo: TGrupoRutas;
begin
  for LGrupo in GGrupos do
    if LGrupo.Despachar(ARuta, ARequest, AResponse) then
      Exit(True);
  Result := False;
end;

function Segmentos(const ATexto: string): TArray<string>;
var
  LLista: TList<string>;
  LParte: string;
begin
  LLista := TList<string>.Create;
  try
    for LParte in ATexto.Split(['/']) do
      if LParte <> '' then
        LLista.Add(LParte);
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TPatronRuta.Coincide(const APatron, ARuta: string; out AParametros: TArray<string>): Boolean;
var
  LPatron, LRuta: TArray<string>;
  LParametros: TList<string>;
  I: Integer;
begin
  AParametros := nil;
  LPatron := Segmentos(APatron);
  LRuta := Segmentos(ARuta);
  if Length(LPatron) <> Length(LRuta) then
    Exit(False);

  LParametros := TList<string>.Create;
  try
    for I := 0 to Integer(Length(LPatron)) - 1 do
      if LPatron[I].StartsWith('{') and LPatron[I].EndsWith('}') then
        LParametros.Add(LRuta[I])
      else if LPatron[I] <> LRuta[I] then
        Exit(False);
    AParametros := LParametros.ToArray;
    Result := True;
  finally
    LParametros.Free;
  end;
end;

initialization
  GGrupos := TList<TGrupoRutas>.Create;

finalization
  GGrupos.Free;

end.