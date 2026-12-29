// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Rutas.Calidad;

interface

uses
  Web.HTTPApp,
  MiGuguel.Web.Rutas;

function DefinicionesCalidad: TArray<TDefinicionRuta>;
function DespacharCalidad(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse): Boolean;

implementation

uses
  MiGuguel.Web.Controladores.Analisis,
  MiGuguel.Web.Controladores.ArbolClases,
  MiGuguel.Web.Controladores.Relaciones,
  MiGuguel.Web.Controladores.Semantica,
  MiGuguel.Web.Controladores.Repetidos,
  MiGuguel.Web.Controladores.Suma,
  MiGuguel.Web.Controladores.UsosCompilador,
  MiGuguel.Web.Controladores.Llamadas,
  MiGuguel.Web.Controladores.Capas,
  MiGuguel.Web.Controladores.Dependencias,
  MiGuguel.Web.Controladores.Duplicados,
  MiGuguel.Web.Controladores.Gemelas,
  MiGuguel.Web.Controladores.Asistentes,
  MiGuguel.Web.Controladores.Hallazgos,
  MiGuguel.Web.Controladores.Evaluar,
  MiGuguel.Web.Controladores.Informes,
  MiGuguel.Web.Controladores.Parcelas,
  MiGuguel.Web.Controladores.Errores,
  MiGuguel.Web.Controladores.Lectura,
  MiGuguel.Web.Controladores.RiesgoRevision,
  MiGuguel.Web.Controladores.Ultraresumen,
  MiGuguel.Web.Controladores.Pendientes,
  MiGuguel.Web.Controladores.Comprobaciones,
  MiGuguel.Web.Controladores.Proyecto,
  MiGuguel.Web.Controladores.Reglas,
  MiGuguel.Web.Controladores.UsoMcp,
  MiGuguel.Web.Controladores.Bitacora,
  MiGuguel.Web.Controladores.DeshacerEncargo,
  MiGuguel.Web.Controladores.Encargos,
  MiGuguel.Web.Controladores.Atencion,
  MiGuguel.Web.Controladores.MisReglas,
  MiGuguel.Web.Controladores.Jornada,
  MiGuguel.Web.Controladores.Reincidencias,
  MiGuguel.Web.Controladores.RegistrarAgentes,
  MiGuguel.Web.Controladores.Ide,
  MiGuguel.Web.Controladores.IdeEditor,
  MiGuguel.Web.Controladores.Llegada,
  MiGuguel.Web.Controladores.BuscarTodo;

function DefinicionesCalidad: TArray<TDefinicionRuta>;
begin
  Result := [
    Definir('GET', '/analisis', rwAnalisis),
    Definir('GET', '/dependencias', rwDependencias),
    Definir('GET', '/dependencias/exportar', rwDependenciasExportar),
    Definir('GET', '/duplicados', rwDuplicados),
    Definir('GET', '/suma', rwSuma),
    Definir('POST', '/suma/fusionar', rwSumaFusionar),
    Definir('GET', '/gemelas', rwGemelas),
    Definir('GET', '/gemelas/pareja', rwGemelasPareja),
    Definir('GET', '/gemelas/comparar', rwGemelasComparar),
    Definir('GET', '/gemelas/parche', rwGemelasParche),
    Definir('POST', '/gemelas/eliminar', rwGemelasEliminar),
    Definir('GET', '/reglas', rwReglas),
    Definir('GET', '/capas', rwCapas),
    Definir('GET', '/arbol-clases', rwArbolClases),
    Definir('GET', '/relaciones', rwRelaciones),
    Definir('GET', '/semantica', rwSemantica),
    Definir('GET', '/repetidos', rwRepetidos),
    Definir('GET', '/llamadas', rwLlamadas),
    Definir('GET', '/calor', rwCalor),
    Definir('GET', '/evolucion', rwEvolucion),
    Definir('GET', '/impacto/archivo', rwImpactoArchivo),
    Definir('GET', '/zombis', rwZombis),
    Definir('POST', '/zombis/archivar', rwZombisArchivar),
    Definir('GET', '/archivados', rwArchivados),
    Definir('POST', '/archivados/restaurar', rwArchivadosRestaurar),
    Definir('GET', '/comprobaciones', rwComprobaciones),
    Definir('POST', '/comprobaciones/cancelar', rwComprobacionesCancelar),
    Definir('POST', '/comprobaciones/lanzar', rwComprobacionesLanzar),
    Definir('GET', '/usos-compilador', rwUsosCompilador),
    Definir('GET', '/parcelas', rwParcelas),
    Definir('POST', '/parcelas/eliminar', rwParcelasEliminar),
    Definir('GET', '/parcelas/vacias', rwParcelasVacias),
    Definir('POST', '/parcelas/vacias/eliminar', rwParcelasVaciasEliminar),
    Definir('GET', '/parcelas/cubiertas', rwParcelasCubiertas),
    Definir('POST', '/parcelas/cubiertas/eliminar', rwParcelasCubiertasEliminar),
    Definir('GET', '/resumen', rwResumen),
    Definir('GET', '/errores', rwErrores),
    Definir('GET', '/compartido', rwCompartido),
    Definir('GET', '/ruta', rwRutaLectura),
    Definir('GET', '/resumen/historia', rwResumenHistoria),
    Definir('GET', '/carpetas/buscar', rwCarpetasSemanticas),
    Definir('GET', '/boletin', rwBoletin),
    Definir('POST', '/resumen/suscribir', rwResumenSuscribir),
    Definir('POST', '/resumen/desuscribir', rwResumenDesuscribir),
    Definir('GET', '/riesgo', rwRiesgo),
    Definir('GET', '/borrador-revision', rwRevisionBorrador),
    Definir('GET', '/muertas', rwMuertas),
    Definir('GET', '/pendientes', rwPendientes),
    Definir('GET', '/hallazgos', rwHallazgos),
    Definir('POST', '/hallazgos/marcar', rwHallazgosMarcar),
    Definir('POST', '/hallazgos/analizar', rwHallazgosAnalizar),
    Definir('POST', '/hallazgos/modelo', rwHallazgosModelo),
    Definir('POST', '/hallazgos/parar', rwHallazgosParar),
    Definir('POST', '/hallazgos/reanalizar', rwHallazgosReanalizar),
    Definir('POST', '/hallazgos/clasificar', rwHallazgosClasificar),
    Definir('POST', '/hallazgos/tipo', rwHallazgosTipo),
    Definir('POST', '/hallazgos/sarif', rwHallazgosSarif),
    Definir('GET', '/antes-del-commit', rwAntesDelCommit),
    Definir('GET', '/planificar', rwPlanificar),
    Definir('GET', '/asistentes/seccion', rwAsistentesSeccion),
    Definir('GET', '/seguridad', rwSeguridad),
    Definir('GET', '/seguridad/seccion', rwSeguridadSeccion),
    Definir('POST', '/seguridad/bom-corregir', rwSeguridadBomCorregir),
    Definir('GET', '/mapas', rwMapas),
    Definir('GET', '/historia', rwHistoria),
    Definir('GET', '/mantenimiento', rwMantenimiento),
    Definir('POST', '/asistentes/accion', rwAsistentesAccion),
    Definir('GET', '/evaluar', rwEvaluar),
    Definir('POST', '/evaluar/lanzar', rwEvaluarLanzar),
    Definir('POST', '/evaluar/parar', rwEvaluarParar),
    Definir('POST', '/evaluar/borrar', rwEvaluarBorrar),
    Definir('POST', '/evaluar/continuar', rwEvaluarContinuar),
    Definir('GET', '/uso-mcp', rwUsoMcp),
    Definir('GET', '/bitacora', rwBitacora),
    Definir('GET', '/bitacora/exportar', rwBitacoraExportar),
    Definir('POST', '/bitacora/evento', rwBitacoraEvento),
    Definir('GET', '/encargos', rwEncargos),
    Definir('GET', '/encargo', rwEncargo),
    Definir('GET', '/encargo/cambios', rwEncargoCambios),
    Definir('GET', '/encargo/deshacer', rwEncargoDeshacer),
    Definir('GET', '/encargo/deshacer/lineas', rwEncargoDeshacerLineas),
    Definir('POST', '/encargo/decision', rwEncargoDecision),
    Definir('POST', '/encargos/borrar', rwEncargosBorrar),
    Definir('POST', '/encargos/evento', rwEncargosEvento),
    Definir('POST', '/encargos/revisado', rwEncargosRevisado),
    Definir('GET', '/atencion', rwAtencion),
    Definir('GET', '/atencion/contenido', rwAtencionContenido),
    Definir('GET', '/atencion/resumen', rwAtencionResumen),
    Definir('GET', '/atencion/numero', rwAtencionNumero),
    Definir('GET', '/mis-reglas', rwMisReglas),
    Definir('GET', '/mis-reglas/editar', rwMisReglasEditar),
    Definir('GET', '/mis-reglas/resultado', rwMisReglasResultado),
    Definir('POST', '/mis-reglas/guardar', rwMisReglasGuardar),
    Definir('POST', '/mis-reglas/borrar', rwMisReglasBorrar),
    Definir('POST', '/mis-reglas/visto', rwMisReglasVisto),
    Definir('GET', '/mi-dia', rwMiDia),
    Definir('GET', '/mi-dia/exportar', rwMiDiaExportar),
    Definir('GET', '/fallos-repetidos', rwFallosRepetidos),
    Definir('GET', '/archivos-conflictivos', rwArchivosConflictivos),
    Definir('GET', '/archivo/linea', rwArchivoLinea),
    Definir('GET', '/registrar-agentes', rwRegistrarAgentes),
    Definir('POST', '/registrar-agentes/hacer', rwRegistrarAgentesHacer),
    Definir('GET', '/archivo/historia', rwArchivoHistoria),
    Definir('GET', '/ide/unidad', rwIdeUnidad),
    Definir('POST', '/ide/recoger', rwIdeRecoger),
    Definir('GET', '/ide/ver', rwIdeVer),
    Definir('GET', '/ide/usos', rwIdeUsos),
    Definir('GET', '/ide/buscar', rwIdeBuscar),
    Definir('GET', '/ide/cambios', rwIdeCambios),
    Definir('GET', '/ide/hoy', rwIdeHoy),
    Definir('GET', '/ide/toque', rwIdeToque),
    Definir('POST', '/ide/nota', rwIdeNota),
    Definir('POST', '/ide/hallazgo', rwIdeHallazgo),
    Definir('GET', '/ide/marcas', rwIdeMarcas),
    Definir('GET', '/ide/linea', rwIdeLinea),
    Definir('GET', '/ide/revision', rwIdeRevision),
    Definir('GET', '/ide/llamadas', rwIdeLlamadas),
    Definir('GET', '/ide/ejemplos', rwIdeEjemplos),
    Definir('GET', '/ide/error', rwIdeError),
    Definir('POST', '/ide/pruebas', rwIdePruebas),
    Definir('GET', '/ide/pruebas/estado', rwIdePruebasEstado),
    Definir('POST', '/ide/explicar', rwIdeExplicar),
    Definir('GET', '/ide/explicar/estado', rwIdeExplicarEstado),
    Definir('GET', '/buscar-todo', rwBuscarTodo),
    Definir('GET', '/buscar-todo/fuente', rwBuscarTodoFuente)
  ];
end;

function DespacharCalidad(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse): Boolean;
begin
  Result := True;
  case ARuta of
    rwAnalisis: TControladorAnalisis.Pagina(ARequest, AResponse);
    rwDependencias: TControladorDependencias.Pagina(ARequest, AResponse);
    rwDependenciasExportar: TControladorDependencias.Exportar(ARequest, AResponse);
    rwDuplicados: TControladorDuplicados.Pagina(ARequest, AResponse);
    rwGemelas: TControladorGemelas.Pagina(ARequest, AResponse);
    rwGemelasPareja: TControladorGemelas.Pareja(ARequest, AResponse);
    rwGemelasComparar: TControladorGemelas.Comparar(ARequest, AResponse);
    rwGemelasParche: TControladorGemelas.Parche(ARequest, AResponse);
    rwGemelasEliminar: TControladorGemelas.Eliminar(ARequest, AResponse);
    rwReglas: TControladorReglas.Pagina(ARequest, AResponse);
    rwCapas: TControladorCapas.Pagina(ARequest, AResponse);
    rwArbolClases: TControladorArbolClases.Pagina(ARequest, AResponse);
    rwRelaciones: TControladorRelaciones.Pagina(ARequest, AResponse);
    rwSemantica: TControladorSemantica.Pagina(ARequest, AResponse);
    rwRepetidos: TControladorRepetidos.Pagina(ARequest, AResponse);
    rwSuma: TControladorSuma.Pagina(ARequest, AResponse);
    rwSumaFusionar: TControladorSuma.Fusionar(ARequest, AResponse);
    rwLlamadas: TControladorLlamadas.Pagina(ARequest, AResponse);
    rwCalor: TControladorProyecto.Calor(ARequest, AResponse);
    rwEvolucion: TControladorProyecto.Evolucion(ARequest, AResponse);
    rwImpactoArchivo: TControladorProyecto.ImpactoArchivo(ARequest, AResponse);
    rwZombis: TControladorProyecto.Zombis(ARequest, AResponse);
    rwZombisArchivar: TControladorProyecto.ZombisArchivar(ARequest, AResponse);
    rwArchivados: TControladorProyecto.Archivados(ARequest, AResponse);
    rwArchivadosRestaurar: TControladorProyecto.ArchivadosRestaurar(ARequest, AResponse);
    rwComprobaciones: TControladorComprobaciones.Pagina(ARequest, AResponse);
    rwComprobacionesCancelar: TControladorComprobaciones.Cancelar(ARequest, AResponse);
    rwComprobacionesLanzar: TControladorComprobaciones.Lanzar(ARequest, AResponse);
    rwUsosCompilador: TControladorUsosCompilador.Pagina(ARequest, AResponse);
    rwParcelas: TControladorParcelas.Pagina(ARequest, AResponse);
    rwParcelasEliminar: TControladorParcelas.Eliminar(ARequest, AResponse);
    rwParcelasVacias: TControladorParcelas.Vacias(ARequest, AResponse);
    rwParcelasVaciasEliminar: TControladorParcelas.EliminarVacias(ARequest, AResponse);
    rwParcelasCubiertas: TControladorParcelas.Cubiertas(ARequest, AResponse);
    rwParcelasCubiertasEliminar: TControladorParcelas.EliminarCubiertas(ARequest, AResponse);
    rwResumen: TControladorUltraresumen.Pagina(ARequest, AResponse);
    rwErrores: TControladorErrores.Pagina(ARequest, AResponse);
    rwCompartido: TControladorLectura.Compartido(ARequest, AResponse);
    rwRutaLectura: TControladorLectura.Ruta(ARequest, AResponse);
    rwResumenHistoria: TControladorLectura.Historia(ARequest, AResponse);
    rwCarpetasSemanticas: TControladorLectura.CarpetasPorSignificado(ARequest, AResponse);
    rwBoletin: TControladorLectura.Boletin(ARequest, AResponse);
    rwResumenSuscribir: TControladorLectura.Suscribir(ARequest, AResponse);
    rwResumenDesuscribir: TControladorLectura.Desuscribir(ARequest, AResponse);
    rwRiesgo: TControladorRiesgoRevision.Riesgo(ARequest, AResponse);
    rwRevisionBorrador: TControladorRiesgoRevision.Revision(ARequest, AResponse);
    rwMuertas: TControladorInformes.SinUsos(ARequest, AResponse);
    rwPendientes: TControladorPendientes.Pagina(ARequest, AResponse);
    rwHallazgos: TControladorHallazgos.Pagina(ARequest, AResponse);
    rwHallazgosMarcar: TControladorHallazgos.Marcar(ARequest, AResponse);
    rwHallazgosAnalizar: TControladorHallazgos.Analizar(ARequest, AResponse);
    rwHallazgosModelo: TControladorHallazgos.AnalizarConModelo(ARequest, AResponse);
    rwHallazgosParar: TControladorHallazgos.PararModelo(ARequest, AResponse);
    rwHallazgosReanalizar: TControladorHallazgos.Reanalizar(ARequest, AResponse);
    rwHallazgosClasificar: TControladorHallazgos.Clasificar(ARequest, AResponse);
    rwHallazgosTipo: TControladorHallazgos.MarcarTipo(ARequest, AResponse);
    rwAntesDelCommit: TControladorAsistentes.AntesDelCommit(ARequest, AResponse);
    rwPlanificar: TControladorAsistentes.Planificar(ARequest, AResponse);
    rwAsistentesSeccion: TControladorAsistentes.SeccionRevision(ARequest, AResponse);
    rwSeguridad: TControladorAsistentes.Seguridad(ARequest, AResponse);
    rwSeguridadSeccion: TControladorAsistentes.SeccionSeguridad(ARequest, AResponse);
    rwSeguridadBomCorregir: TControladorAsistentes.CorregirBom(ARequest, AResponse);
    rwMapas: TControladorAsistentes.Mapas(ARequest, AResponse);
    rwHistoria: TControladorAsistentes.Historia(ARequest, AResponse);
    rwMantenimiento: TControladorAsistentes.Mantenimiento(ARequest, AResponse);
    rwAsistentesAccion: TControladorAsistentes.Accion(ARequest, AResponse);
    rwHallazgosSarif: TControladorHallazgos.ImportarSarif(ARequest, AResponse);
    rwEvaluar: TControladorEvaluar.Pagina(ARequest, AResponse);
    rwEvaluarLanzar: TControladorEvaluar.Lanzar(ARequest, AResponse);
    rwEvaluarParar: TControladorEvaluar.Parar(ARequest, AResponse);
    rwEvaluarBorrar: TControladorEvaluar.Borrar(ARequest, AResponse);
    rwEvaluarContinuar: TControladorEvaluar.Continuar(ARequest, AResponse);
    rwUsoMcp: TControladorUsoMcp.Pagina(ARequest, AResponse);
    rwBitacora: TControladorBitacora.Pagina(ARequest, AResponse);
    rwBitacoraExportar: TControladorBitacora.Exportar(ARequest, AResponse);
    rwBitacoraEvento: TControladorBitacora.Evento(ARequest, AResponse);
    rwEncargos: TControladorEncargos.Pagina(ARequest, AResponse);
    rwEncargo: TControladorEncargos.Detalle(ARequest, AResponse);
    rwEncargoCambios: TControladorEncargos.Cambios(ARequest, AResponse);
    rwEncargoDeshacer: TControladorDeshacerEncargo.Pagina(ARequest, AResponse);
    rwEncargoDeshacerLineas: TControladorDeshacerEncargo.Lineas(ARequest, AResponse);
    rwEncargoDecision: TControladorEncargos.GuardarDecision(ARequest, AResponse);
    rwEncargosBorrar: TControladorEncargos.Borrar(ARequest, AResponse);
    rwEncargosEvento: TControladorEncargos.Evento(ARequest, AResponse);
    rwEncargosRevisado: TControladorAtencion.Revisado(ARequest, AResponse);
    rwAtencion: TControladorAtencion.Pagina(ARequest, AResponse);
    rwAtencionContenido: TControladorAtencion.Contenido(ARequest, AResponse);
    rwAtencionResumen: TControladorAtencion.Resumen(ARequest, AResponse);
    rwAtencionNumero: TControladorAtencion.Numero(AResponse);
    rwMisReglas: TControladorMisReglas.Pagina(AResponse);
    rwMisReglasEditar: TControladorMisReglas.Editar(ARequest, AResponse);
    rwMisReglasResultado: TControladorMisReglas.Resultado(ARequest, AResponse);
    rwMisReglasGuardar: TControladorMisReglas.Guardar(ARequest, AResponse);
    rwMisReglasBorrar: TControladorMisReglas.Borrar(ARequest, AResponse);
    rwMisReglasVisto: TControladorMisReglas.Visto(ARequest, AResponse);
    rwMiDia: TControladorJornada.Pagina(ARequest, AResponse);
    rwMiDiaExportar: TControladorJornada.Exportar(ARequest, AResponse);
    rwFallosRepetidos: TControladorReincidencias.Fallos(ARequest, AResponse);
    rwArchivosConflictivos: TControladorReincidencias.Archivos(ARequest, AResponse);
    rwArchivoLinea: TControladorLlegada.Linea(ARequest, AResponse);
    rwRegistrarAgentes: TControladorRegistrarAgentes.Pagina(ARequest, AResponse);
    rwRegistrarAgentesHacer: TControladorRegistrarAgentes.Hacer(ARequest, AResponse);
    rwArchivoHistoria: TControladorLlegada.Pagina(ARequest, AResponse);
    rwIdeUnidad: TControladorIde.Unidad(ARequest, AResponse);
    rwIdeRecoger: TControladorIde.Recoger(ARequest, AResponse);
    rwIdeVer: TControladorIde.Ver(ARequest, AResponse);
    rwIdeUsos: TControladorIde.Usos(ARequest, AResponse);
    rwIdeBuscar: TControladorIde.Buscar(ARequest, AResponse);
    rwIdeCambios: TControladorIde.Cambios(ARequest, AResponse);
    rwIdeHoy: TControladorIde.Hoy(ARequest, AResponse);
    rwIdeToque: TControladorIde.Toque(ARequest, AResponse);
    rwIdeNota: TControladorIde.Nota(ARequest, AResponse);
    rwIdeHallazgo: TControladorIde.Hallazgo(ARequest, AResponse);
    rwIdeMarcas: TControladorIdeEditor.Marcas(ARequest, AResponse);
    rwIdeLinea: TControladorIdeEditor.Linea(ARequest, AResponse);
    rwIdeRevision: TControladorIdeEditor.Revision(ARequest, AResponse);
    rwIdeLlamadas: TControladorIdeEditor.Llamadas(ARequest, AResponse);
    rwIdeEjemplos: TControladorIdeEditor.Ejemplos(ARequest, AResponse);
    rwIdeError: TControladorIdeEditor.Error(ARequest, AResponse);
    rwIdePruebas: TControladorIdeEditor.Pruebas(ARequest, AResponse);
    rwIdePruebasEstado: TControladorIdeEditor.PruebasEstado(ARequest, AResponse);
    rwIdeExplicar: TControladorIdeEditor.Explicar(ARequest, AResponse);
    rwIdeExplicarEstado: TControladorIdeEditor.ExplicarEstado(ARequest, AResponse);
    rwBuscarTodo: TControladorBuscarTodo.Pagina(ARequest, AResponse);
    rwBuscarTodoFuente: TControladorBuscarTodo.Fuente(ARequest, AResponse);
  else
    Result := False;
  end;
end;

initialization
  TRegistroRutas.Registrar(DefinicionesCalidad, DespacharCalidad);

end.
