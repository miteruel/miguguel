// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Modulos;

interface

type
  /// <summary>
  /// Grupos de funcionalidad del panel y de MCP. El perfil (MiGuguel.ini, clave Modulos) dice qué grupos están activos.
  /// «basico» está siempre activo: buscar, navegar y el inicio. «todos» (por defecto) activa todos los grupos.
  /// Las rutas y herramientas de un grupo inactivo no se registran en la respuesta: se responde como no incluidas.
  /// </summary>
  TModulos = class sealed
  public const
    Basico = 'basico';
    Todos = 'todos';
  public
    /// <summary>Cadena vacía si AConfig es válida (todos, o una lista de grupos conocidos). Si no, el motivo.</summary>
    class function ErrorConfiguracion(const AConfig: string): string; static;
    /// <summary>True si el grupo está activo en la configuración dada. «basico» siempre lo está.</summary>
    class function Activo(const AGrupo, AConfig: string): Boolean; static;
    /// <summary>True si el grupo está compilado y activo en la configuración dada. Para enlaces y acciones de la interfaz.</summary>
    class function Disponible(const AGrupo, AConfig: string): Boolean; static;
    /// <summary>Grupo de una ruta del enrutador, por el nombre del valor de TRutaWeb (rwDecisiones...).</summary>
    class function GrupoDeRuta(const ANombreRuta: string): string; static;
    /// <summary>Grupo de una herramienta MCP, por su nombre (search_code...).</summary>
    class function GrupoDeHerramienta(const ANombre: string): string; static;
    /// <summary>True si el grupo está compilado en este binario. «basico» siempre lo está.</summary>
    class function Compilado(const AGrupo: string): Boolean; static;
    /// <summary>Todos los grupos conocidos, con «basico» el primero.</summary>
    class function Grupos: TArray<string>; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Herramientas;

const
  // «pastree» y «makerai» son plugins sin rutas web: sus herramientas (pastree) o su proveedor de chat (makerai) solo existen si
  // el grupo está compilado y activo. «atlas» tiene la página /atlas y su herramienta.
  GruposConocidos: array[0..9] of string = ('revision', 'calidad', 'equipo', 'coordinacion', 'ia', 'documentacion',
    'gugullm', 'pastree', 'makerai', 'atlas');

  RutasRevision: array[0..6] of string = ('rwDecisiones', 'rwDecisionesNueva', 'rwDecisionesEliminar', 'rwMapa',
    'rwCoCambios', 'rwInforme', 'rwRevisionCompartida');
  RutasCalidad: array[0..124] of string = ('rwDependencias', 'rwDependenciasExportar', 'rwDuplicados', 'rwGemelas',
    'rwGemelasPareja', 'rwGemelasComparar', 'rwGemelasParche', 'rwGemelasEliminar', 'rwReglas', 'rwCapas', 'rwCalor',
    'rwEvolucion', 'rwImpactoArchivo', 'rwZombis', 'rwZombisArchivar', 'rwArchivados', 'rwArchivadosRestaurar', 'rwComprobaciones', 'rwComprobacionesCancelar', 'rwParcelas', 'rwParcelasEliminar',
    'rwParcelasVacias', 'rwParcelasVaciasEliminar', 'rwResumen', 'rwErrores', 'rwCompartido', 'rwRutaLectura', 'rwResumenHistoria', 'rwCarpetasSemanticas', 'rwBoletin', 'rwResumenSuscribir', 'rwResumenDesuscribir', 'rwRiesgo', 'rwRevisionBorrador', 'rwMuertas', 'rwAnalisis',
    'rwPendientes', 'rwHallazgos', 'rwHallazgosMarcar', 'rwHallazgosAnalizar', 'rwHallazgosTipo',
    'rwAntesDelCommit', 'rwPlanificar', 'rwAsistentesSeccion', 'rwSeguridad', 'rwSeguridadSeccion', 'rwSeguridadBomCorregir',
    'rwMapas', 'rwHistoria', 'rwMantenimiento', 'rwAsistentesAccion', 'rwSemantica',
    'rwSuma', 'rwSumaFusionar', 'rwArbolClases', 'rwRelaciones', 'rwRepetidos', 'rwLlamadas', 'rwComprobacionesLanzar',
    'rwUsosCompilador', 'rwParcelasCubiertas', 'rwParcelasCubiertasEliminar', 'rwHallazgosModelo', 'rwHallazgosParar',
    'rwHallazgosReanalizar', 'rwHallazgosClasificar', 'rwHallazgosSarif', 'rwEvaluar', 'rwEvaluarLanzar', 'rwEvaluarParar',
    'rwEvaluarBorrar', 'rwEvaluarContinuar', 'rwUsoMcp', 'rwBitacora', 'rwBitacoraExportar', 'rwBitacoraEvento',
    'rwEncargos', 'rwEncargo', 'rwEncargoCambios', 'rwEncargoDeshacer', 'rwEncargoDeshacerLineas', 'rwEncargoDecision', 'rwEncargosBorrar', 'rwEncargosEvento', 'rwEncargosRevisado', 'rwAtencion', 'rwAtencionContenido', 'rwAtencionResumen', 'rwAtencionNumero', 'rwMisReglas', 'rwMisReglasEditar', 'rwMisReglasGuardar', 'rwMisReglasBorrar', 'rwMisReglasResultado', 'rwMisReglasVisto', 'rwMiDia', 'rwMiDiaExportar', 'rwFallosRepetidos', 'rwArchivosConflictivos', 'rwArchivoLinea', 'rwRegistrarAgentes', 'rwRegistrarAgentesHacer', 'rwArchivoHistoria', 'rwBuscarTodo', 'rwBuscarTodoFuente',
    'rwIdeUnidad', 'rwIdeRecoger', 'rwIdeVer',
    'rwIdeUsos', 'rwIdeBuscar', 'rwIdeCambios', 'rwIdeHoy', 'rwIdeToque', 'rwIdeNota', 'rwIdeHallazgo',
    'rwIdeMarcas', 'rwIdeLinea', 'rwIdeRevision', 'rwIdeLlamadas', 'rwIdeEjemplos', 'rwIdeError', 'rwIdePruebas', 'rwIdePruebasEstado', 'rwIdeExplicar', 'rwIdeExplicarEstado');
  RutasEquipo: array[0..20] of string = ('rwParejas', 'rwGuguConsulta', 'rwParejasCodigo', 'rwParejasNueva', 'rwParejasEstado',
    'rwParejasBorrar', 'rwParejasAjustes', 'rwParejasAjustesGuardar', 'rwParejasConectar', 'rwParejasRdc', 'rwParejasBuscar', 'rwGuguEmparejar', 'rwGuguEstado', 'rwGuguBuscar',
    'rwGuguRepo', 'rwTareas', 'rwTareasAprobar', 'rwTareasRechazar', 'rwTareasCancelar', 'rwTareasBorrarAntiguas', 'rwTareasPedir');
  RutasIa: array[0..2] of string = ('rwEntidades', 'rwCalibracion', 'rwCalibracionEjecutar');

  RutasDocumentacion: array[0..0] of string = ('rwDocumentacion');
  RutasGuguLlm: array[0..12] of string = ('rwAuditoriaGugu', 'rwAuditoriaGuguExportar', 'rwSobresGugu', 'rwSobresGuguSesion',
    'rwSobresGuguCrear', 'rwSobresGuguUnirse', 'rwSobresGuguEnviar', 'rwSobresGuguCerrar', 'rwSobresGuguClave',
    'rwSobresGuguToken', 'rwDialogos', 'rwDialogo', 'rwDialogosArchivar');
  RutasAtlas: array[0..1] of string = ('rwAtlas', 'rwAtlasRevisar');
  RutasPastree: array[0..1] of string = ('rwPastree', 'rwPastreeConsultar');
  // El grupo de cada herramienta MCP está en su ficha de MiGuguel.Nucleo.Herramientas.

/// <summary>Lista de grupos de una configuración, en minúsculas y sin espacios. «todos» o vacía significa todos.</summary>
function Lista(const AConfig: string): TArray<string>;
var
  LPartes: TArray<string>;
  I: Integer;
begin
  LPartes := LowerCase(Trim(AConfig)).Split([',']);
  SetLength(Result, Length(LPartes));
  for I := 0 to Integer(High(LPartes)) do
    Result[I] := Trim(LPartes[I]);
end;

class function TModulos.ErrorConfiguracion(const AConfig: string): string;
var
  LGrupo: string;
begin
  Result := '';
  if (Trim(AConfig) = '') or SameText(Trim(AConfig), Todos) then
    Exit;
  for LGrupo in Lista(AConfig) do
  begin
    if LGrupo = '' then
      Continue;
    {$IFDEF SIN_REVISION}
    if LGrupo = 'revision' then
      Exit(TrF('El grupo «%s» no está incluido en este MiGuguel (se compiló con el perfil basico). Quítalo de Modulos.', ['revision']));
    {$ENDIF}
    {$IFDEF SIN_CALIDAD}
    if LGrupo = 'calidad' then
      Exit(TrF('El grupo «%s» no está incluido en este MiGuguel (se compiló con el perfil basico). Quítalo de Modulos.', ['calidad']));
    {$ENDIF}
    {$IFDEF SIN_EQUIPO}
    if LGrupo = 'equipo' then
      Exit(TrF('El grupo «%s» no está incluido en este MiGuguel (se compiló con el perfil basico). Quítalo de Modulos.', ['equipo']));
    {$ENDIF}
    {$IFDEF SIN_COORDINACION}
    if LGrupo = 'coordinacion' then
      Exit(TrF('El grupo «%s» no está incluido en este MiGuguel (se compiló con el perfil basico). Quítalo de Modulos.', ['coordinacion']));
    {$ENDIF}
    {$IFDEF SIN_IA}
    if LGrupo = 'ia' then
      Exit(TrF('El grupo «%s» no está incluido en este MiGuguel (se compiló con el perfil basico). Quítalo de Modulos.', ['ia']));
    {$ENDIF}
    {$IFDEF SIN_DOCUMENTACION}
    if LGrupo = 'documentacion' then
      Exit(TrF('El grupo «%s» no está incluido en este MiGuguel (se compiló con el perfil basico). Quítalo de Modulos.', ['documentacion']));
    {$ENDIF}
    {$IFDEF SIN_GUGULLM}
    if LGrupo = 'gugullm' then
      Exit(TrF('El grupo «%s» no está incluido en este MiGuguel (se compiló con el perfil basico). Quítalo de Modulos.', ['gugullm']));
    {$ENDIF}
    {$IFDEF SIN_PASTREE}
    if LGrupo = 'pastree' then
      Exit(TrF('El grupo «%s» no está incluido en este MiGuguel (se compiló con el perfil basico). Quítalo de Modulos.', ['pastree']));
    {$ENDIF}
    {$IFDEF SIN_ATLAS}
    if LGrupo = 'atlas' then
      Exit(TrF('El grupo «%s» no está incluido en este MiGuguel (se compiló con el perfil basico). Quítalo de Modulos.', ['atlas']));
    {$ENDIF}
    {$IFDEF SIN_MAKERAI}
    if LGrupo = 'makerai' then
      Exit(TrF('El grupo «%s» no está incluido en este MiGuguel (se compiló con el perfil basico). Quítalo de Modulos.', ['makerai']));
    {$ENDIF}
    if (LGrupo = Basico) or MatchText(LGrupo, GruposConocidos) then
      Continue;
    Exit(TrF('El grupo «%s» no existe en Modulos. Grupos: basico, %s, o todos.', [LGrupo, string.Join(', ', GruposConocidos)]));
  end;
end;

class function TModulos.Activo(const AGrupo, AConfig: string): Boolean;
var
  LGrupo: string;
begin
  if AGrupo = Basico then
    Exit(True);
  if (Trim(AConfig) = '') or SameText(Trim(AConfig), Todos) then
    Exit(True);
  Result := False;
  for LGrupo in Lista(AConfig) do
    if LGrupo = AGrupo then
      Exit(True);
end;

class function TModulos.Disponible(const AGrupo, AConfig: string): Boolean;
begin
  Result := Compilado(AGrupo) and Activo(AGrupo, AConfig);
end;

class function TModulos.GrupoDeRuta(const ANombreRuta: string): string;
begin
  if MatchText(ANombreRuta, RutasRevision) then
    Result := 'revision'
  else if MatchText(ANombreRuta, RutasCalidad) then
    Result := 'calidad'
  else if MatchText(ANombreRuta, RutasEquipo) then
    Result := 'equipo'
  else if MatchText(ANombreRuta, RutasIa) then
    Result := 'ia'
  else if MatchText(ANombreRuta, RutasDocumentacion) then
    Result := 'documentacion'
  else if MatchText(ANombreRuta, RutasGuguLlm) then
    Result := 'gugullm'
  else if MatchText(ANombreRuta, RutasAtlas) then
    Result := 'atlas'
  else if MatchText(ANombreRuta, RutasPastree) then
    Result := 'pastree'
  else
    Result := Basico;
end;

class function TModulos.GrupoDeHerramienta(const ANombre: string): string;
begin
  Result := TCatalogoHerramientas.Grupo(ANombre);
end;

class function TModulos.Compilado(const AGrupo: string): Boolean;
begin
  Result := (AGrupo = Basico);
  if AGrupo = 'revision' then
{$IFNDEF SIN_REVISION}
    Result := True
{$ENDIF}
  ;
  if AGrupo = 'calidad' then
{$IFNDEF SIN_CALIDAD}
    Result := True
{$ENDIF}
  ;
  if AGrupo = 'equipo' then
{$IFNDEF SIN_EQUIPO}
    Result := True
{$ENDIF}
  ;
  if AGrupo = 'coordinacion' then
{$IFNDEF SIN_COORDINACION}
    Result := True
{$ENDIF}
  ;
  if AGrupo = 'ia' then
{$IFNDEF SIN_IA}
    Result := True
{$ENDIF}
  ;
  if AGrupo = 'documentacion' then
{$IFNDEF SIN_DOCUMENTACION}
    Result := True
{$ENDIF}
  ;
  if AGrupo = 'gugullm' then
{$IFNDEF SIN_GUGULLM}
    Result := True
{$ENDIF}
  ;
  if AGrupo = 'pastree' then
{$IFNDEF SIN_PASTREE}
    Result := True
{$ENDIF}
  ;
  if AGrupo = 'makerai' then
{$IFNDEF SIN_MAKERAI}
    Result := True
{$ENDIF}
  ;
  if AGrupo = 'atlas' then
{$IFNDEF SIN_ATLAS}
    Result := True
{$ENDIF}
  ;
end;

class function TModulos.Grupos: TArray<string>;
var
  I: Integer;
begin
  SetLength(Result, Integer(Length(GruposConocidos)) + 1);
  Result[0] := Basico;
  for I := 0 to Integer(High(GruposConocidos)) do
    Result[I + 1] := GruposConocidos[I];
end;

end.
