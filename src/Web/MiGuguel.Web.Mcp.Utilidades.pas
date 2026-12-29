// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Mcp.Utilidades;

{ Herramientas MCP de utilidades y de IA sobre archivos: impacto de los cambios en disco, BOM de los .pas, prompts,
  consultas por lotes (hilo y grafo), modelos de MakerAI y unidades repetidas. Salieron de MiGuguel.Web.Mcp.Calidad,
  que habÃ­a crecido demasiado; siguen en el grupo calidad (ver su ficha en MiGuguel.Nucleo.Herramientas). }

interface

uses
  System.JSON,
  System.SysUtils;

procedure RegistrarHerramientasUtilidades(ALista: TJSONArray);
/// <summary>Resultado de la herramienta, o nil si no es de esta unidad.</summary>
function DespacharUtilidades(const ANombre: string; AArgumentos: TJSONObject): TJSONObject;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.Generics.Collections,
  System.IOUtils,
  System.Net.HttpClient,
  System.Net.URLClient,
  System.Math,
  System.StrUtils,
  MiGuguel.Nucleo.Registro,
  MiGuguel.Busqueda.PlanArchivado,
  MiGuguel.Nucleo.Archivado,
  MiGuguel.Aplicacion.Bases,
  MiGuguel.Busqueda.Bom,
  MiGuguel.Busqueda.CodificacionDe,
  MiGuguel.Busqueda.Estructura,
  MiGuguel.Busqueda.ImpactoCambios,
  MiGuguel.Busqueda.Lectura,
  MiGuguel.Busqueda.PerfilesAfectados,
  MiGuguel.Busqueda.Refactor,
  MiGuguel.Busqueda.ReproducirLlamada,
  MiGuguel.Busqueda.PruebasDe,
  MiGuguel.Busqueda.UnidadesRepetidas,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Codificacion,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.Comprobaciones,
  MiGuguel.Nucleo.CopiaAislada,
  MiGuguel.Nucleo.Rutas,
  MiGuguel.Nucleo.ScriptsProyecto,
  MiGuguel.Semantica.Consultas,
  MiGuguel.Semantica.ConsultasGrafo,
  MiGuguel.Semantica.Interfaces,
  MiGuguel.Semantica.MakerAi,
  MiGuguel.Semantica.Prompts,
  MiGuguel.Web.Mcp.Comun;
function HerramientaImpactoCambios(AArgumentos: TJSONObject): TJSONObject;
const
  MaxArchivos = 50;
var
  LTrabajo: TTrabajo;
  LListaTexto, LRuta, LRutaPas, LRaiz: string;
  LPartes: TArray<string>;
  LValidas: TList<string>;
  LRutinas: TArray<TRutinaCambiada>;
  LRutina: TRutinaCambiada;
  LTexto: TStringBuilder;
  LNuevas, LSinTests, LOmitidos: Integer;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'archivos', LListaTexto);
  if Result <> nil then
    Exit;

  LRaiz := IncludeTrailingPathDelimiter(TRutas.Normalizar(LTrabajo.RutaRaiz));
  LValidas := TList<string>.Create;
  try
    LOmitidos := 0;
    LPartes := LListaTexto.Split([';']);
    for LRuta in LPartes do
    begin
      if Trim(LRuta) = '' then
        Continue;
      if not TPath.IsPathRooted(Trim(LRuta)) then
        Exit(ResultadoTexto(TrF('La ruta «%s» no es absoluta. Pasa rutas completas separadas por «;».', [Trim(LRuta)]), True));
      LRutaPas := TRutas.Normalizar(Trim(LRuta));
      if not StartsText(LRaiz, LRutaPas) then
        Exit(ResultadoTexto(TrF('«%s» está fuera de la raíz del trabajo «%s».', [LRutaPas, LTrabajo.Nombre]), True));
      if not SameText(ExtractFileExt(LRutaPas), '.pas') then
      begin
        Inc(LOmitidos);
        Continue;
      end;
      if not TFile.Exists(LRutaPas) then
        Exit(ResultadoTexto(TrF('No existe el archivo «%s».', [LRutaPas]), True));
      LValidas.Add(LRutaPas);
      if LValidas.Count > MaxArchivos then
        Exit(ResultadoTexto(TrF('Como máximo %d archivos por llamada.', [MaxArchivos]), True));
    end;
    if LValidas.Count = 0 then
      Exit(ResultadoTexto(Tr('Ningún archivo .pas en la lista.'), True));

    LRutinas := TImpactoCambios.Calcular(LValidas.ToArray);
  finally
    LValidas.Free;
  end;

  LTexto := TStringBuilder.Create;
  try
    LNuevas := 0;
    LSinTests := 0;
    if Length(LRutinas) = 0 then
      LTexto.AppendLine(Tr('Los archivos no tienen rutinas (procedure, function, constructor o destructor).'))
    else
    begin
      LTexto.AppendLine(TrF('Impacto de los cambios en «%s» (cifras de la última indexación):', [LTrabajo.Nombre]));
      for LRutina in LRutinas do
      begin
        LTexto.Append('- ').Append(LRutina.Nombre).Append(' · ').Append(ExtractFileName(LRutina.Archivo))
          .Append(':').Append(LRutina.Linea);
        if LRutina.Impacto.Definiciones = 0 then
        begin
          Inc(LNuevas);
          LTexto.Append(' · ').Append(Tr('nueva (no está en el índice)'));
        end
        else
          LTexto.Append(' · ').Append(TrF('riesgo %s', [LRutina.Impacto.Riesgo]));
        LTexto.AppendLine;
        LTexto.Append('    ').Append(TrF('usos en código: %d · en tests: %d', [LRutina.Impacto.UsosCodigo,
          LRutina.Impacto.UsosTests]));
        if Length(LRutina.Tests) > 0 then
        begin
          LTexto.Append(' · ').Append(TrF('tests: %s', [String.Join(', ', LRutina.Tests)]));
          LTexto.AppendLine;
        end
        else
        begin
          LTexto.AppendLine;
          if LRutina.Impacto.UsosCodigo > 0 then
          begin
            Inc(LSinTests);
            LTexto.AppendLine('    ' + Tr('ningún test la nombra'));
          end;
        end;
      end;
      LTexto.AppendLine('');
      LTexto.AppendLine(TrF('%d rutina(s), %d nueva(s), %d usada(s) sin test.', [Length(LRutinas), LNuevas,
        LSinTests]));
      if LOmitidos > 0 then
        LTexto.AppendLine(TrF('%d archivo(s) que no son .pas se han omitido.', [LOmitidos]));
      LTexto.Append(Tr('Las referencias del archivo editado pueden estar desfasadas hasta reindexar.'));
    end;
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;

/// <summary>
/// Rutas de una lista separada por «;» dentro de la raíz del trabajo: absolutas, existentes y .pas. Devuelve el
/// motivo del rechazo, o vacío si todas valen. Nunca lee ni escribe fuera de la raíz.
/// </summary>
function RutasDelTrabajo(const ARaiz, ATexto: string; const AMaximo: Integer; out ARutas: TArray<string>;
  AConProyectos: Boolean = False): string;
var
  LPartes: TArray<string>;
  LParte, LRuta: string;
  LValidas: TList<string>;
begin
  ARutas := nil;
  LValidas := TList<string>.Create;
  try
    LPartes := ATexto.Split([';']);
    for LParte in LPartes do
    begin
      LRuta := Trim(LParte);
      if LRuta = '' then
        Continue;
      if not TPath.IsPathRooted(LRuta) then
        Exit(TrF('La ruta «%s» no es absoluta. Pasa rutas completas separadas por «;».', [LRuta]));
      LRuta := TRutas.Normalizar(LRuta);
      if not StartsText(IncludeTrailingPathDelimiter(ARaiz), LRuta) then
        Exit(TrF('«%s» está fuera de la raíz del trabajo.', [LRuta]));
      if not (SameText(ExtractFileExt(LRuta), '.pas') or
        (AConProyectos and (SameText(ExtractFileExt(LRuta), '.dpr') or SameText(ExtractFileExt(LRuta), '.dpk') or
        SameText(ExtractFileExt(LRuta), '.groupproj')))) then
        Continue;
      if not TFile.Exists(LRuta) then
        Exit(TrF('No existe el archivo «%s».', [LRuta]));
      LValidas.Add(LRuta);
      if LValidas.Count > AMaximo then
        Exit(TrF('Como máximo %d archivos por llamada.', [AMaximo]));
    end;
    if LValidas.Count = 0 then
      Exit(Tr('Ningún archivo .pas en la lista.'));
    ARutas := LValidas.ToArray;
    Result := '';
  finally
    LValidas.Free;
  end;
end;

/// <summary>Una línea por movimiento: «mover» o «rechazado» con su motivo. Cuenta en ANoRechazados los que se harían.</summary>
function TextoMovimientos(const AMovimientos: TArray<TMovimientoArchivo>; out ANoRechazados: Integer): string;
var
  LMovimiento: TMovimientoArchivo;
  LTexto: TStringBuilder;
begin
  ANoRechazados := 0;
  LTexto := TStringBuilder.Create;
  try
    for LMovimiento in AMovimientos do
      if LMovimiento.Motivo <> '' then
        LTexto.Append('- ').AppendLine(TrF('rechazado %s: %s', [LMovimiento.Desde, LMovimiento.Motivo]))
      else
      begin
        Inc(ANoRechazados);
        LTexto.Append('- ').AppendLine(TrF('mover %s -> %s', [LMovimiento.Desde, LMovimiento.Hacia]));
      end;
    Result := LTexto.ToString;
  finally
    LTexto.Free;
  end;
end;

/// <summary>Rutas absolutas dentro de la raíz, separadas por «;». No exige que existan (al restaurar ya no están).</summary>
function RutasEnRaiz(const ARaiz, ATexto: string; const AMaximo: Integer; out ARutas: TArray<string>): string;
var
  LParte, LRuta: string;
  LValidas: TList<string>;
begin
  ARutas := nil;
  LValidas := TList<string>.Create;
  try
    for LParte in ATexto.Split([';']) do
    begin
      LRuta := Trim(LParte);
      if LRuta = '' then
        Continue;
      if not TPath.IsPathRooted(LRuta) then
        Exit(TrF('La ruta «%s» no es absoluta. Pasa rutas completas separadas por «;».', [LRuta]));
      LRuta := TRutas.Normalizar(LRuta);
      if not StartsText(IncludeTrailingPathDelimiter(ARaiz), LRuta) then
        Exit(TrF('«%s» está fuera de la raíz del trabajo.', [LRuta]));
      LValidas.Add(LRuta);
      if LValidas.Count > AMaximo then
        Exit(TrF('Como máximo %d archivos por llamada.', [AMaximo]));
    end;
    if LValidas.Count = 0 then
      Exit(Tr('Ninguna ruta en la lista.'));
    ARutas := LValidas.ToArray;
    Result := '';
  finally
    LValidas.Free;
  end;
end;

function HerramientaArchivarArchivos(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LListaTexto, LMotivo, LRaiz, LDetalle: string;
  LRutas: TArray<string>;
  LPlan: TArray<TMovimientoArchivo>;
  LNoRechazados, LMovidos: Integer;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'archivos', LListaTexto);
  if Result <> nil then
    Exit;
  LRaiz := TRutas.Normalizar(LTrabajo.RutaRaiz);
  LMotivo := RutasDelTrabajo(LRaiz, LListaTexto, TPlanArchivado.MaxArchivos, LRutas, True);
  if LMotivo <> '' then
    Exit(ResultadoTexto(LMotivo, True));

  // incluir_grupos: los .groupproj que nombran a los proyectos van con ellos, en vez de bloquearlos.
  LPlan := TPlanArchivado.Planificar(LTrabajo.Id, LRaiz, LRutas, SameText(ArgumentoTexto(AArgumentos, 'incluir_grupos'), 'true'));
  LDetalle := TextoMovimientos(LPlan, LNoRechazados);

  // Sin confirmar, no se mueve nada: se enseña el plan completo, con lo que se rechaza y por qué.
  if ArgumentoTexto(AArgumentos, 'confirmar') <> '1' then
    Exit(ResultadoTexto(TrF('Vista previa, no se ha movido nada. Se moverían %d archivo(s) a %s:', [LNoRechazados,
      TPath.Combine(LRaiz, NombreCarpetaArchivo)]) + sLineBreak + LDetalle + IfThen(LNoRechazados > 0,
      Tr('Para aplicarlo, repite con confirmar=1.'), Tr('No hay nada que mover: todos se han rechazado.')),
      False));

  if LNoRechazados = 0 then
    Exit(ResultadoTexto(Tr('No se mueve nada: todos los archivos se han rechazado.') + sLineBreak + LDetalle, True));
  // Igual que el archivado de /zombis: con una indexación en curso el índice no es fiable.
  if TBases.HayTrabajosActivos then
    Exit(ResultadoTexto(Tr('No se archiva mientras haya indexaciones o vaciados en curso. Inténtalo cuando ' +
        'acaben.'), True));
  try
    LMovidos := TPlanArchivado.Aplicar(LRaiz, 'archivado', LPlan);
  except
    on E: Exception do
      Exit(ResultadoTexto(TrF('El movimiento se ha interrumpido: %s Revisa %s para ver qué se llegó a mover.',
        [ErrorMcp(E), TPath.Combine(TPath.Combine(LRaiz, NombreCarpetaArchivo), TPlanArchivado.Registro)]), True));
  end;
  Result := ResultadoTexto(TrF('Archivados %d archivo(s) en %s (registro: %s). Para deshacerlo: ' +
      'desarchivar_archivos con las rutas originales. Reindexa el trabajo para quitarlos del índice.', [LMovidos,
    TPath.Combine(LRaiz, NombreCarpetaArchivo), TPlanArchivado.Registro]) + sLineBreak + LDetalle, False);
end;

function HerramientaDesarchivarArchivos(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LListaTexto, LMotivo, LRaiz, LDetalle: string;
  LRutas: TArray<string>;
  LPlan: TArray<TMovimientoArchivo>;
  LNoRechazados, LMovidos: Integer;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  LRaiz := TRutas.Normalizar(LTrabajo.RutaRaiz);
  if SameText(ArgumentoTexto(AArgumentos, 'ultima'), 'true') or (ArgumentoTexto(AArgumentos, 'ultima') = '1') then
  begin
    // Deshace la última operación de archivado entera, sin que haya que repetir sus rutas.
    LPlan := TPlanArchivado.PlanificarDeshacer(LRaiz);
    if Length(LPlan) = 0 then
      Exit(ResultadoTexto(Tr('No hay nada que deshacer: la última operación del registro no fue un archivado, o ' +
          'sus archivos ya no están archivados.'), False));
  end
  else
  begin
    Result := Obligatorio(AArgumentos, 'archivos', LListaTexto);
    if Result <> nil then
      Exit;
    LMotivo := RutasEnRaiz(LRaiz, LListaTexto, TPlanArchivado.MaxArchivos, LRutas);
    if LMotivo <> '' then
      Exit(ResultadoTexto(LMotivo, True));
    LPlan := TPlanArchivado.PlanificarRestauracion(LRaiz, LRutas);
  end;
  LDetalle := TextoMovimientos(LPlan, LNoRechazados);
  if ArgumentoTexto(AArgumentos, 'confirmar') <> '1' then
    Exit(ResultadoTexto(TrF('Vista previa, no se ha movido nada. Se restaurarían %d archivo(s):', [LNoRechazados]) +
      sLineBreak + LDetalle + IfThen(LNoRechazados > 0, Tr('Para aplicarlo, repite con confirmar=1.'),
      Tr('No hay nada que restaurar: todos se han rechazado.')),
      False));
  if LNoRechazados = 0 then
    Exit(ResultadoTexto(Tr('No se restaura nada.') + sLineBreak + LDetalle, True));
  if TBases.HayTrabajosActivos then
    Exit(ResultadoTexto(Tr('No se restaura mientras haya indexaciones o vaciados en curso. Inténtalo cuando ' +
        'acaben.'), True));
  try
    LMovidos := TPlanArchivado.Aplicar(LRaiz, 'restaurado', LPlan);
  except
    on E: Exception do
      Exit(ResultadoTexto(TrF('La restauración se ha interrumpido: %s', [ErrorMcp(E)]), True));
  end;
  Result := ResultadoTexto(TrF('Restaurados %d archivo(s).', [LMovidos]) + sLineBreak + LDetalle, False);
end;

function HerramientaBomRevisar(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LEstados: TArray<TEstadoBom>;
  LEstado: TEstadoBom;
  LTexto: TStringBuilder;
  I: Integer;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  LEstados := TBomArchivos.Revisar(TBomArchivos.DelTrabajo(LTrabajo.Id));
  if Length(LEstados) = 0 then
    Exit(ResultadoTexto(TrF('Ningún .pas de «%s» tiene acentos fuera de UTF-8 con BOM.', [LTrabajo.Nombre]), False));

  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('%d .pas con acentos que Delphi no lee bien en «%s»:', [Length(LEstados), LTrabajo.Nombre]));
    for I := 0 to Integer(Length(LEstados)) - 1 do
    begin
      if I >= TBomArchivos.MaxArchivos then
      begin
        LTexto.AppendLine(TrF('… y %d más.', [Length(LEstados) - I]));
        Break;
      end;
      LEstado := LEstados[I];
      LTexto.Append('- ').Append(LEstado.Ruta).Append(' · ').AppendLine(LEstado.Estado);
    end;
    LTexto.Append(Tr('Para corregirlos: bom_corregir con archivos (rutas separadas por «;»), modo «utf8» (BOM) o ' +
      '«ansi», y confirmar=1. Antes de escribir, la herramienta copia cada original.'));
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;

{ Comprobación completa (tools\comprobar-todo.ps1) lanzada desde MCP. Ver MiGuguel.Nucleo.Comprobaciones. }

function CarpetaLogsComprobacion: string;
begin
  Result := TPath.Combine(TPath.Combine(TAplicacion.RutaBase, 'datos'), 'comprobaciones');
end;

/// <summary>True si el nombre del trabajo está en la lista ComprobacionTrabajos del ini (sin distinguir mayúsculas).</summary>
function ComprobacionPermitida(const ATrabajo: string): Boolean;
begin
  Result := (TAplicacion.Configuracion <> nil) and TAplicacion.Configuracion.TrabajoAutorizadoParaComprobar(ATrabajo);
end;

function TextoComprobacion(const AInfo: TInfoComprobacion; AConCola: Boolean): string;
var
  LTexto: TStringBuilder;
  LFallo: string;
begin
  LTexto := TStringBuilder.Create;
  try
    if AInfo.Script <> '' then
    begin
      LTexto.AppendLine(TrF('Script «%s» %s de «%s»: %s', [AInfo.Script, AInfo.Id, AInfo.Trabajo,
        TComprobaciones.NombreEstado(AInfo.Estado)]));
      LTexto.AppendLine(TrF('%d s · pedido por %s', [AInfo.DuracionSeg, AInfo.Agente]));
    end
    else
    begin
      LTexto.AppendLine(TrF('Comprobación %s de «%s»: %s', [AInfo.Id, AInfo.Trabajo,
        TComprobaciones.NombreEstado(AInfo.Estado)]));
      LTexto.AppendLine(TrF('%d s · pedida por %s', [AInfo.DuracionSeg, AInfo.Agente]));
    end;
    for LFallo in TComprobaciones.Seguimiento(AInfo) do
      LTexto.AppendLine(LFallo);
    if TComprobaciones.AvisoInactividad(AInfo) <> '' then
      LTexto.AppendLine(TrF('AVISO: %s', [TComprobaciones.AvisoInactividad(AInfo)]));
    if AInfo.PruebasEncontradas >= 0 then
      LTexto.AppendLine(TrF('Pruebas: %d encontradas, %d pasadas, %d falladas.', [AInfo.PruebasEncontradas,
        AInfo.PruebasPasadas, AInfo.PruebasFalladas]));
    if AInfo.Estado <> ecEnMarcha then
      LTexto.AppendLine(TrF('Código de salida: %d', [AInfo.CodigoSalida]));
    if Length(AInfo.Fallos) > 0 then
    begin
      LTexto.AppendLine('Fallos:');
      for LFallo in AInfo.Fallos do
        LTexto.Append('  ').AppendLine(LFallo);
    end;
    if AInfo.Detalle <> '' then
      LTexto.AppendLine(AInfo.Detalle);
    if AConCola and (AInfo.Cola <> '') then
    begin
      LTexto.AppendLine(Tr('Final de la salida:'));
      LTexto.AppendLine(AInfo.Cola);
    end;
    LTexto.Append(TrF('Log completo: %s', [AInfo.RutaLog]));
    if AInfo.Estado = ecEnMarcha then
      LTexto.AppendLine.Append(Tr('Sigue en marcha: consulta de nuevo con estado_comprobacion.'));
    Result := LTexto.ToString;
  finally
    LTexto.Free;
  end;
end;

function HerramientaComprobarProyecto(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LId, LMotivo, LAgente: string;
  LUltima: TInfoComprobacion;
  LMinutos, LEnfriamiento: Integer;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  if not ComprobacionPermitida(LTrabajo.Nombre) then
    Exit(ResultadoTexto(TrF('La comprobación completa desde MCP está apagada para «%s». La activa la persona que ' +
        'usa MiGuguel poniendo el nombre del trabajo en ComprobacionTrabajos de MiGuguel.ini (reinicia después). ' +
        'Mientras tanto, puerta_de_commit mira el código y el índice sin compilar.', [LTrabajo.Nombre]), True));
  LMinutos := TAplicacion.Configuracion.ComprobacionMinutosMax;
  LEnfriamiento := TAplicacion.Configuracion.ComprobacionEnfriamientoSeg;
  if ArgumentoTexto(AArgumentos, 'confirmar') <> '1' then
  begin
    LMotivo := TrF('Vista previa, no se ha lanzado nada. Con confirmar=1 se ejecutaría tools\comprobar-todo.ps1 ' +
        'en la raíz de «%s» (pruebas, compilación sin avisos en los dos perfiles, BOM, rutas web, documentación ' +
        'MCP y ciclos) en modo SoloVerificar: no modifica ningún archivo del proyecto. Tarda unos minutos y se ' +
        'mata a los %d minutos; entre dos lanzamientos del mismo trabajo pasan al menos %d s.', [LTrabajo.Nombre,
      LMinutos, LEnfriamiento]);
    if TComprobaciones.UltimaDe(LTrabajo.Nombre, LUltima) then
      LMotivo := LMotivo + sLineBreak + TrF('La última fue %s (%d s).', [TComprobaciones.NombreEstado(LUltima.Estado),
        LUltima.DuracionSeg]);
    Exit(ResultadoTexto(LMotivo, False));
  end;
  if TAplicacion.Configuracion.SoloLectura then
    Exit(ResultadoTexto(Tr('Servidor en modo solo lectura (clave SoloLectura): no se lanza la comprobación.'), True));
  if TBases.OcupadoParaLanzar(LMotivo) then
    Exit(ResultadoTexto(LMotivo, True));
  LAgente := Trim(ArgumentoTexto(AArgumentos, 'sesion'));
  if LAgente = '' then
    LAgente := 'mcp';
  if not TComprobaciones.Iniciar(LTrabajo.Nombre, LTrabajo.RutaRaiz, CarpetaLogsComprobacion, Copy(LAgente, 1, 60),
    LMinutos, LEnfriamiento, LId, LMotivo) then
    Exit(ResultadoTexto(TrF('No se lanza: %s', [LMotivo]), True));
  Result := ResultadoTexto(TrF('Comprobación lanzada: id %s. Consulta su avance con estado_comprobacion (id=%s) ' +
      'y espera a que diga PASA o NO PASA; si hace falta, cancélala con cancelar_comprobacion.', [LId, LId]), False);
end;

function HerramientaEjecutarScript(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LScript: TScriptProyecto;
  LNombre, LArgumento, LMotivo, LId, LAgente, LLinea: string;
  LTexto: TStringBuilder;
  LMinutosEnfriamiento: Integer;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  // El mismo permiso que comprobar_proyecto: la persona nombra los trabajos en los que se pueden lanzar scripts.
  if not ComprobacionPermitida(LTrabajo.Nombre) then
    Exit(ResultadoTexto(TrF('Lanzar scripts desde MCP está apagado para «%s». Lo activa la persona que usa ' +
        'MiGuguel poniendo el nombre del trabajo en ComprobacionTrabajos de MiGuguel.ini (reinicia después).',
      [LTrabajo.Nombre]), True));
  LNombre := Trim(ArgumentoTexto(AArgumentos, 'script'));
  if (LNombre = '') or not TScriptsProyecto.Buscar(LNombre, LScript) then
  begin
    LTexto := TStringBuilder.Create;
    try
      if LNombre <> '' then
        LTexto.AppendLine(TrF('No hay ningún script llamado «%s».', [LNombre]));
      LTexto.AppendLine(Tr('Scripts que se pueden lanzar (lista cerrada; no se ejecuta nada más):'));
      for LScript in TScriptsProyecto.Todos do
      begin
        LTexto.Append('- ').Append(LScript.Nombre).Append(': ').AppendLine(LScript.Descripcion);
        LTexto.Append('    ').AppendLine(TrF('escribe: %s · tiempo máximo %d min', [LScript.Escribe,
          LScript.MinutosMax]));
      end;
      LTexto.Append(Tr('Pasa script=<nombre>. Sin confirmar=1 solo muestra lo que haría.'));
      Result := ResultadoTexto(LTexto.ToString, LNombre <> '');
    finally
      LTexto.Free;
    end;
    Exit;
  end;
  if not TScriptsProyecto.Argumento(LScript, ArgumentoTexto(AArgumentos, 'opcion'), LArgumento, LMotivo) then
    Exit(ResultadoTexto(LMotivo, True));
  LLinea := LScript.Interprete + ' ' + LScript.Ruta;
  if LArgumento <> '' then
    LLinea := LLinea + ' ' + LArgumento;
  if ArgumentoTexto(AArgumentos, 'confirmar') <> '1' then
    Exit(ResultadoTexto(TrF('Vista previa, no se ha lanzado nada. Con confirmar=1 se ejecutaría `%s` en la raíz ' +
        'de «%s». Escribe: %s. Se mata a los %d minutos. Una cosa a la vez (también cuenta comprobar_proyecto), ' +
        'y entre dos lanzamientos del mismo trabajo pasan al menos %d s.', [LLinea, LTrabajo.Nombre, LScript.Escribe,
      LScript.MinutosMax, TAplicacion.Configuracion.ComprobacionEnfriamientoSeg]) + sLineBreak +
      TComprobaciones.DescribirInterprete(LScript.Interprete), False));
  if TAplicacion.Configuracion.SoloLectura then
    Exit(ResultadoTexto(Tr('Servidor en modo solo lectura (clave SoloLectura): no se lanza el script.'), True));
  if TBases.OcupadoParaLanzar(LMotivo) then
    Exit(ResultadoTexto(LMotivo, True));
  LAgente := Trim(ArgumentoTexto(AArgumentos, 'sesion'));
  if LAgente = '' then
    LAgente := 'mcp';
  LMinutosEnfriamiento := TAplicacion.Configuracion.ComprobacionEnfriamientoSeg;
  if not TComprobaciones.IniciarScript(LTrabajo.Nombre, LTrabajo.RutaRaiz, CarpetaLogsComprobacion, Copy(LAgente, 1, 60),
    LScript.Nombre, LScript.Ruta, LScript.Interprete, LArgumento, False, LScript.MinutosMax, LMinutosEnfriamiento, LId,
    LMotivo) then
    Exit(ResultadoTexto(TrF('No se lanza: %s', [LMotivo]), True));
  Result := ResultadoTexto(TrF('Script «%s» lanzado: id %s. Consulta su avance con estado_comprobacion (id=%s); ' +
      'termina en PASA (código 0) o NO PASA, con el final de su salida. Si hace falta, cancélalo con ' +
      'cancelar_comprobacion.', [LScript.Nombre, LId, LId]), False);
end;

function HerramientaPruebasDe(AArgumentos: TJSONObject): TJSONObject;
const
  MinutosMax = 10;
  MaxListadas = 40;
var
  LTrabajo: TTrabajo;
  LArchivo: TArchivoIndexado;
  LUnidad, LNombre, LCarpeta, LEjecutable, LFiltro, LMotivo, LId, LAgente: string;
  LEncontrados: TArray<TArchivoDePruebas>;
  LEncontrado: TArchivoDePruebas;
  LFixture: TFixturePrueba;
  LFixtures: TList<TFixturePrueba>;
  LRutas: TList<string>;
  LViejos: TArray<string>;
  LViejo: string;
  LTexto: TStringBuilder;
  LListadas: Integer;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'unidad', LUnidad);
  if Result <> nil then
    Exit;
  if not TLectura.ResolverUnidad(LTrabajo.Id, LUnidad, LArchivo) then
    Exit(ResultadoTexto(TrF('No encuentro la unidad «%s» en el índice de este trabajo.', [LUnidad]), True));
  LNombre := ChangeFileExt(ExtractFileName(LArchivo.Ruta), '');
  LCarpeta := TPath.Combine(LTrabajo.RutaRaiz, 'tests');
  LEncontrados := TPruebasDe.Buscar(LCarpeta, LNombre);
  if Length(LEncontrados) = 0 then
    Exit(ResultadoTexto(TrF('Ninguna prueba de «%s» menciona «%s» (se busca su nombre completo en los .pas de ' +
        'esa carpeta y que declaren alguna fixture con [TestFixture]). Puede que la unidad no tenga pruebas, o ' +
        'que se ejerciten sin nombrarla.', [LCarpeta, LNombre]), False));

  LFixtures := TList<TFixturePrueba>.Create;
  LRutas := TList<string>.Create;
  LTexto := TStringBuilder.Create;
  try
    LRutas.Add(LArchivo.Ruta);
    for LEncontrado in LEncontrados do
    begin
      LRutas.Add(LEncontrado.Ruta);
      for LFixture in LEncontrado.Fixtures do
        LFixtures.Add(LFixture);
    end;
    LFiltro := TPruebasDe.Filtro(LFixtures.ToArray);
    LEjecutable := TPruebasDe.Ejecutable(LCarpeta);

    LTexto.AppendLine(TrF('Pruebas que ejercitan «%s» (por nombre, en %s):', [LNombre, LCarpeta]));
    LListadas := 0;
    for LEncontrado in LEncontrados do
      for LFixture in LEncontrado.Fixtures do
      begin
        Inc(LListadas);
        if LListadas <= MaxListadas then
          LTexto.Append('- ').Append(LFixture.NombreCompleto).Append('  (').Append(ExtractFileName(LEncontrado.Ruta))
            .AppendLine(')');
      end;
    if LListadas > MaxListadas then
      LTexto.AppendLine(TrF('... y %d más.', [LListadas - MaxListadas]));
    LTexto.AppendLine(Tr('Es una aproximación: cuenta las pruebas que nombran la unidad, no las que la ' +
        'ejercitan sin nombrarla.'));

    if LEjecutable = '' then
    begin
      LTexto.Append(TrF('No hay ningún *Tests.exe en %s: compila las pruebas (probar.cmd) antes de poder ejecutarlas.',
        [LCarpeta]));
      Exit(ResultadoTexto(LTexto.ToString, False));
    end;
    LTexto.AppendLine(TrF('Ejecutable de pruebas: %s, compilado el %s', [ExtractFileName(LEjecutable),
      FormatDateTime('yyyy-mm-dd hh:nn', TFile.GetLastWriteTime(LEjecutable))]));
    LViejos := TPruebasDe.MasNuevosQueElEjecutable(LEjecutable, LRutas.ToArray);
    if Length(LViejos) > 0 then
    begin
      LTexto.AppendLine(Tr('AVISO: estos archivos son más nuevos que el ejecutable; sus cambios pueden no estar ' +
          'en él (vuelve a compilar con probar.cmd):'));
      for LViejo in LViejos do
        LTexto.Append('  ').AppendLine(ExtractFileName(LViejo));
    end;

    if ArgumentoTexto(AArgumentos, 'confirmar') <> '1' then
    begin
      LTexto.Append(TrF('Vista previa, no se ha ejecutado nada. Con confirmar=1 se ejecutaría `%s --run:%s` en la ' +
        'carpeta de pruebas de «%s». Se mata a los %d minutos.', [ExtractFileName(LEjecutable), LFiltro, LTrabajo.Nombre,
        MinutosMax]));
      Exit(ResultadoTexto(LTexto.ToString, False));
    end;

    // El mismo permiso que comprobar_proyecto: la persona nombra los trabajos en los que se pueden lanzar procesos.
    if not ComprobacionPermitida(LTrabajo.Nombre) then
      Exit(ResultadoTexto(TrF('Ejecutar pruebas desde MCP está apagado para «%s». Lo activa la persona que usa ' +
          'MiGuguel poniendo el nombre del trabajo en ComprobacionTrabajos de MiGuguel.ini (reinicia después).',
        [LTrabajo.Nombre]), True));
    if TAplicacion.Configuracion.SoloLectura then
      Exit(ResultadoTexto(Tr('Servidor en modo solo lectura (clave SoloLectura): no se ejecutan las pruebas.'), True));
    if LFiltro = '' then
      Exit(ResultadoTexto(Tr('Las fixtures encontradas no tienen nombres válidos para DUnitX: no se ejecuta ' +
          'nada.'), True));
    LAgente := Trim(ArgumentoTexto(AArgumentos, 'sesion'));
    if LAgente = '' then
      LAgente := 'mcp';
    // Sin enfriamiento (0 s): son pruebas de segundos y se repiten a menudo. Sigue valiendo «una cosa a la vez».
    if not TComprobaciones.IniciarScript(LTrabajo.Nombre, LTrabajo.RutaRaiz, CarpetaLogsComprobacion, Copy(LAgente, 1, 60),
      'pruebas_de', 'tools\ejecutar-pruebas.ps1', 'powershell', '-Filtro "' + LFiltro + '"', True, MinutosMax, 0, LId,
      LMotivo) then
      Exit(ResultadoTexto(TrF('No se ejecutan: %s', [LMotivo]), True));
    LTexto.Append(TrF('Pruebas lanzadas: id %0:s. Consulta el resultado con estado_comprobacion (id=%0:s): termina en ' +
      'PASA (código 0) o NO PASA, con las pruebas encontradas, pasadas y falladas.', [LId]));
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
    LRutas.Free;
    LFixtures.Free;
  end;
end;

function HerramientaReproducirLlamada(AArgumentos: TJSONObject): TJSONObject;
var
  LAccion, LCarpeta, LId, LMotivo, LRespuesta, LDetalle: string;
  LLlamadas: TArray<TLlamadaGuardada>;
  LLlamada: TLlamadaGuardada;
  LTexto: TStringBuilder;
  LCliente: THTTPClient;
  LCuerpo: TStringStream;
  LRespuestaHttp: IHTTPResponse;
  LInicio: Cardinal;
  LIgual: Boolean;
begin
  if not TAplicacion.Configuracion.McpRegistro then
    Exit(ResultadoTexto(Tr('El registro MCP está apagado (McpRegistro=0): solo se guarda un resumen redactado ' +
        'de cada llamada (auditoria_mcp) y no hay argumentos completos que repetir. Actívalo con McpRegistro=1 ' +
        'en MiGuguel.ini y reinicia.'), False));
  LCarpeta := TPath.Combine(TPath.Combine(TAplicacion.RutaBase, 'datos'), 'mcp');
  LAccion := LowerCase(Trim(ArgumentoTexto(AArgumentos, 'accion')));
  if LAccion = '' then
    LAccion := 'listar';
  if (LAccion <> 'listar') and (LAccion <> 'repetir') then
    Exit(ResultadoTexto(Tr('accion debe ser listar o repetir.'), True));

  LTexto := TStringBuilder.Create;
  try
    if LAccion = 'listar' then
    begin
      LLlamadas := TReproducirLlamada.Listar(LCarpeta, ArgumentoEnteroEntre(AArgumentos, 'dias', 2, 1, 30),
        ArgumentoEnteroEntre(AArgumentos, 'limit', 15, 1, 50), Now);
      if Length(LLlamadas) = 0 then
        Exit(ResultadoTexto(TrF('No hay llamadas guardadas en %s en esos días.', [LCarpeta]), False));
      LTexto.AppendLine(TrF('%d llamadas guardadas (la más reciente primero):', [Length(LLlamadas)]));
      for LLlamada in LLlamadas do
      begin
        LMotivo := TReproducirLlamada.MotivoNoReproducible(LLlamada);
        LTexto.Append('- ').Append(LLlamada.Id).Append(' · ').Append(Copy(LLlamada.Momento, 12, 8)).Append(' · ')
          .Append(LLlamada.Herramienta).Append(' · ').Append(LLlamada.Milisegundos).Append(' ms · ');
        if LMotivo = '' then
          LTexto.AppendLine(Tr('se puede repetir'))
        else
          LTexto.AppendLine(TrF('no se puede repetir: %s', [LMotivo]));
      end;
      LTexto.Append(Tr('Repite una con accion=repetir e id=<id>. Solo se repiten herramientas de lectura con la ' +
          'entrada completa.'));
      Exit(ResultadoTexto(LTexto.ToString, False));
    end;

    Result := Obligatorio(AArgumentos, 'id', LId);
    if Result <> nil then
      Exit;
    if not TReproducirLlamada.Buscar(LCarpeta, Trim(LId), LLlamada) then
      Exit(ResultadoTexto(TrF('No encuentro la llamada «%s» (o no es una llamada de herramienta).', [LId]), True));
    LMotivo := TReproducirLlamada.MotivoNoReproducible(LLlamada);
    if LMotivo <> '' then
      Exit(ResultadoTexto(TrF('No repito «%s» (%s): %s.', [LLlamada.Herramienta, LLlamada.Id, LMotivo]), False));

    // Se repite contra este mismo servidor, como lo haría cualquier cliente: pasa también por la auditoría.
    LCliente := THTTPClient.Create;
    LCuerpo := TStringStream.Create(LLlamada.Entrada, TEncoding.UTF8);
    try
      LCliente.ConnectionTimeout := 5000;
      LCliente.ResponseTimeout := 120000;
      LInicio := TThread.GetTickCount;
      try
        LRespuestaHttp := LCliente.Post('http://127.0.0.1:' + IntToStr(TAplicacion.Configuracion.Puerto) + '/mcp', LCuerpo, nil,
          [TNameValuePair.Create('Content-Type', 'application/json')]);
        LRespuesta := LRespuestaHttp.ContentAsString(TEncoding.UTF8);
      except
        on E: Exception do
          Exit(ResultadoTexto(TrF('No se pudo repetir la llamada: %s', [E.Message]), True));
      end;
      LTexto.AppendLine(TrF('Llamada %s · %s (guardada a las %s):', [LLlamada.Id, LLlamada.Herramienta,
        Copy(LLlamada.Momento, 12, 8)]));
      LTexto.Append('- ').AppendLine(TrF('Antes: HTTP %d, %d ms.', [LLlamada.Estado, LLlamada.Milisegundos]));
      LTexto.Append('- ').AppendLine(TrF('Ahora: HTTP %d, %d ms.', [LRespuestaHttp.StatusCode,
        Integer(TThread.GetTickCount - LInicio)]));
      LIgual := TReproducirLlamada.Comparar(LLlamada.Salida, LRespuesta, LDetalle);
      if LIgual then
        LTexto.Append(Tr('Resultado: IGUAL'))
      else
        LTexto.Append(TrF('Resultado: DISTINTO · %s', [LDetalle]));
      if LDetalle <> '' then
        if LIgual then
          LTexto.Append(' (').Append(LDetalle).Append(')');
      LTexto.AppendLine('.');
      if not LIgual then
        LTexto.Append(Tr('Distinto no es un fallo: muchas herramientas devuelven datos vivos (hora, estado, ' +
            'índice) que cambian entre llamadas.'));
    finally
      LCuerpo.Free;
      LCliente.Free;
    end;
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;

function HerramientaFugasDe(AArgumentos: TJSONObject): TJSONObject;
const
  MinutosMax = 10;
var
  LTrabajo: TTrabajo;
  LFixture, LUnidad, LClase, LCarpeta, LRuta, LEjecutable, LMotivo, LId, LAgente: string;
  LTexto: TStringBuilder;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'fixture', LFixture);
  if Result <> nil then
    Exit;
  LFixture := Trim(LFixture);
  if not TPruebasDe.EsNombreDeFixture(LFixture) then
    Exit(ResultadoTexto(Tr('fixture debe tener la forma Unidad.Clase (por ejemplo ' +
        'MiGuguel.Tests.Busqueda.TTestsBuscador).'), True));
  LUnidad := Copy(LFixture, 1, LastDelimiter('.', LFixture) - 1);
  LClase := Copy(LFixture, LastDelimiter('.', LFixture) + 1, MaxInt);
  LCarpeta := TPath.Combine(LTrabajo.RutaRaiz, 'tests');
  LRuta := TPath.Combine(LCarpeta, LUnidad + '.pas');
  if not TFile.Exists(LRuta) then
    Exit(ResultadoTexto(TrF('No encuentro %s.pas en %s.', [LUnidad, LCarpeta]), True));
  if not TPruebasDe.DeclaraLaClase(TFile.ReadAllText(LRuta), LClase) then
    Exit(ResultadoTexto(TrF('«%s» no declara la clase %s.', [LRuta, LClase]), True));
  LEjecutable := TPruebasDe.Ejecutable(LCarpeta);
  if LEjecutable = '' then
    Exit(ResultadoTexto(TrF('No hay ningún *Tests.exe en %s: compila las pruebas (probar.cmd, en depuración) ' +
        'antes de buscar fugas.', [LCarpeta]), True));

  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('Fixture %s · ejecutable %s (compilado el %s).', [LFixture, ExtractFileName(LEjecutable),
      FormatDateTime('yyyy-mm-dd hh:nn', TFile.GetLastWriteTime(LEjecutable))]));
    if Length(TPruebasDe.MasNuevosQueElEjecutable(LEjecutable, [LRuta])) > 0 then
      LTexto.AppendLine(Tr('AVISO: el archivo de la fixture es más nuevo que el ejecutable; vuelve a compilar ' +
          'con probar.cmd o se medirá una versión anterior.'));
    if ArgumentoTexto(AArgumentos, 'confirmar') <> '1' then
    begin
      LTexto.Append(TrF('Vista previa, no se ha ejecutado nada. Con confirmar=1 se ejecuta la fixture con el informe de ' +
        'fugas del gestor de memoria (solo en un ejecutable compilado en depuración) y, si deja fugas, se repite por ' +
        'mitades hasta aislar cada método que las deja. Se mata a los %d minutos.', [MinutosMax]));
      Exit(ResultadoTexto(LTexto.ToString, False));
    end;
    if not ComprobacionPermitida(LTrabajo.Nombre) then
      Exit(ResultadoTexto(TrF('Buscar fugas desde MCP está apagado para «%s». Lo activa la persona que usa ' +
          'MiGuguel poniendo el nombre del trabajo en ComprobacionTrabajos de MiGuguel.ini (reinicia después).',
        [LTrabajo.Nombre]), True));
    if TAplicacion.Configuracion.SoloLectura then
      Exit(ResultadoTexto(Tr('Servidor en modo solo lectura (clave SoloLectura): no se ejecuta nada.'), True));
    LAgente := Trim(ArgumentoTexto(AArgumentos, 'sesion'));
    if LAgente = '' then
      LAgente := 'mcp';
    if not TComprobaciones.IniciarScript(LTrabajo.Nombre, LTrabajo.RutaRaiz, CarpetaLogsComprobacion, Copy(LAgente, 1, 60),
      'fugas_de', 'tools\fugas-de.ps1', 'powershell', '-Fixture ' + LFixture, True, MinutosMax, 0, LId, LMotivo) then
      Exit(ResultadoTexto(TrF('No se ejecuta: %s', [LMotivo]), True));
    LTexto.Append(TrF('Búsqueda de fugas lanzada: id %0:s. Consulta el resultado con estado_comprobacion (id=%0:s): ' +
      'termina en PASA (sin fugas) o NO PASA, con el método que deja la fuga y las clases que quedan vivas.', [LId]));
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;

function HerramientaRefactorSeguro(AArgumentos: TJSONObject): TJSONObject;
const
  MinutosMax = 20;
  MaxLineasVista = 25;
var
  LTrabajo: TTrabajo;
  LArchivo: TArchivoIndexado;
  LUnidad, LSimbolo, LNuevo, LAccion, LRuta, LRaiz, LTextoArchivo, LCarpetaRespaldo, LRespaldo, LMotivo, LId, LAgente: string;
  LBytes, LNuevosBytes: TBytes;
  LCodificacion: TCodificacion;
  LResultado: TResultadoRenombrar;
  LCambio: TCambioDeLinea;
  LTexto: TStringBuilder;
  LNumero: Integer;
  LFaltan, LHuella, LHuellaPedida: string;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'unidad', LUnidad);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'simbolo', LSimbolo);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'nuevo_nombre', LNuevo);
  if Result <> nil then
    Exit;
  LAccion := LowerCase(Trim(ArgumentoTexto(AArgumentos, 'accion')));
  if (LAccion <> '') and (LAccion <> 'renombrar') then
    Exit(ResultadoTexto(Tr('Por ahora solo se sabe renombrar un símbolo privado de una unidad ' +
        '(accion=renombrar).'), True));
  LSimbolo := Trim(LSimbolo);
  LNuevo := Trim(LNuevo);

  if not TLectura.ResolverUnidad(LTrabajo.Id, LUnidad, LArchivo) then
    Exit(ResultadoTexto(TrF('No encuentro la unidad «%s» en el índice de este trabajo.', [LUnidad]), True));
  LRuta := TPath.GetFullPath(LArchivo.Ruta);
  LRaiz := IncludeTrailingPathDelimiter(TPath.GetFullPath(LTrabajo.RutaRaiz));
  if not StartsText(LRaiz, LRuta) then
    Exit(ResultadoTexto(Tr('El archivo de la unidad no está dentro de la raíz del trabajo: no lo toco.'), True));
  if not SameText(ExtractFileExt(LRuta), '.pas') then
    Exit(ResultadoTexto(Tr('Solo se renombra en archivos .pas.'), True));
  if not TFile.Exists(LRuta) then
    Exit(ResultadoTexto(TrF('El archivo ya no existe en disco: %s', [LRuta]), True));

  LBytes := TFile.ReadAllBytes(LRuta);
  LCodificacion := TDetectorCodificacion.Detectar(LBytes, LTextoArchivo);
  if not (LCodificacion in [cdUtf8Bom, cdUtf8, cdAnsi]) then
    Exit(ResultadoTexto(Tr('La codificación del archivo no es UTF-8 ni ANSI: no lo toco.'), True));
  LHuella := TRefactor.Huella(LBytes);
  LResultado := TRefactor.Renombrar(LTextoArchivo, LSimbolo, LNuevo);
  if not LResultado.Posible then
    Exit(ResultadoTexto(TrF('No se puede renombrar: %s', [LResultado.Motivo]), False));

  // Sin los scripts que verifican y revierten no se escribe nada: no habría manera de garantizar la vuelta atrás.
  LFaltan := '';
  for LMotivo in ['tools\compilar-unidad.ps1', 'tools\resumen-compilacion.ps1', 'tools\refactor-verificar.ps1'] do
    if not TFile.Exists(TPath.Combine(LTrabajo.RutaRaiz, LMotivo)) then
      LFaltan := LFaltan + IfThen(LFaltan <> '', ', ', '') + LMotivo;

  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('Renombrar «%s» a «%s» en %s: %d apariciones en %d líneas.', [LSimbolo, LNuevo,
      ExtractFileName(LRuta), LResultado.Apariciones, Length(LResultado.Cambios)]));
    LNumero := 0;
    for LCambio in LResultado.Cambios do
    begin
      Inc(LNumero);
      if LNumero > MaxLineasVista then
        Break;
      LTexto.Append('  l.').Append(LCambio.Linea).Append(': ').Append(LCambio.Antes).Append('  →  ').AppendLine(LCambio.Despues);
    end;
    if Length(LResultado.Cambios) > MaxLineasVista then
      LTexto.Append('  ').AppendLine(TrF('... y %d líneas más.', [Length(LResultado.Cambios) - MaxLineasVista]));
    LTexto.AppendLine(Tr('Se renombran todas las apariciones del identificador en el código de la unidad (fuera ' +
        'de comentarios, directivas y cadenas); si hay otro símbolo con el mismo nombre, por ejemplo una ' +
        'variable local, también cambia, y el compilador y las pruebas lo dirán.'));
    if LFaltan <> '' then
    begin
      LTexto.Append(TrF('NO SE PUEDE APLICAR: faltan en la raíz del trabajo %s, y sin ellos no se puede verificar ni ' +
        'revertir el cambio.', [LFaltan]));
      Exit(ResultadoTexto(LTexto.ToString, False));
    end;
    if ArgumentoTexto(AArgumentos, 'confirmar') <> '1' then
    begin
      LTexto.AppendLine(TrF('Vista previa, no se ha cambiado nada. Con confirmar=1: copia de seguridad en ' +
        'datos\refactor, cambio en el archivo, compilación de la unidad en los dos perfiles y pruebas completas; si algo ' +
        'falla, el archivo vuelve solo a como estaba. Se mata a los %d minutos.', [MinutosMax]));
      LTexto.Append(TrF('Huella del archivo: %s. Pásala como huella junto con confirmar=1 para que el cambio solo se ' +
        'aplique si el archivo sigue igual que en esta vista previa.', [LHuella]));
      Exit(ResultadoTexto(LTexto.ToString, False));
    end;

    // Con huella, solo se aplica lo que se vio: si alguien editó el archivo entre la vista previa y la confirmación, se para.
    LHuellaPedida := Trim(ArgumentoTexto(AArgumentos, 'huella'));
    if (LHuellaPedida <> '') and not SameText(LHuellaPedida, LHuella) then
      Exit(ResultadoTexto(TrF('No se aplica: el archivo ha cambiado desde la vista previa (huella %s, se ' +
          'esperaba %s). Pide la vista previa otra vez.', [LHuella, LHuellaPedida]), True));

    if not ComprobacionPermitida(LTrabajo.Nombre) then
      Exit(ResultadoTexto(TrF('Refactorizar desde MCP está apagado para «%s». Lo activa la persona que usa ' +
          'MiGuguel poniendo el nombre del trabajo en ComprobacionTrabajos de MiGuguel.ini (reinicia después).',
        [LTrabajo.Nombre]), True));
    if TAplicacion.Configuracion.SoloLectura then
      Exit(ResultadoTexto(Tr('Servidor en modo solo lectura (clave SoloLectura): no se escribe nada.'), True));

    // Copia de seguridad antes de tocar nada.
    LCarpetaRespaldo := TPath.Combine(TPath.Combine(TAplicacion.RutaBase, 'datos'), 'refactor');
    TDirectory.CreateDirectory(LCarpetaRespaldo);
    LRespaldo := TPath.Combine(LCarpetaRespaldo, ChangeFileExt(ExtractFileName(LRuta), '') + '-' +
      FormatDateTime('yyyymmdd-hhnnss', Now) + '.bak');
    TFile.WriteAllBytes(LRespaldo, LBytes);

    // El texto nuevo, con la misma codificación y BOM que tenía el archivo.
    case LCodificacion of
      cdUtf8Bom: LNuevosBytes := TEncoding.UTF8.GetPreamble + TEncoding.UTF8.GetBytes(LResultado.Texto);
      cdAnsi: LNuevosBytes := TEncoding.GetEncoding(1252).GetBytes(LResultado.Texto);
    else
      LNuevosBytes := TEncoding.UTF8.GetBytes(LResultado.Texto);
    end;
    TFile.WriteAllBytes(LRuta, LNuevosBytes);

    LAgente := Trim(ArgumentoTexto(AArgumentos, 'sesion'));
    if LAgente = '' then
      LAgente := 'mcp';
    if not TComprobaciones.IniciarScript(LTrabajo.Nombre, LTrabajo.RutaRaiz, CarpetaLogsComprobacion, Copy(LAgente, 1, 60),
      'refactor_seguro', 'tools\refactor-verificar.ps1', 'powershell',
      '-Unidad ' + ChangeFileExt(ExtractFileName(LRuta), '') + ' -Archivo "' + LRuta + '" -Respaldo "' + LRespaldo + '"', True,
      MinutosMax, 0, LId, LMotivo) then
    begin
      // No se pudo lanzar la verificación: el archivo vuelve a como estaba.
      TFile.WriteAllBytes(LRuta, LBytes);
      Exit(ResultadoTexto(TrF('No se aplica el cambio: %s. El archivo queda como estaba.', [LMotivo]), True));
    end;
    LTexto.Clear;
    LTexto.AppendLine(TrF('Renombrado «%s» a «%s» en %s (%d apariciones).', [LSimbolo, LNuevo, ExtractFileName(LRuta),
      LResultado.Apariciones]));
    LTexto.AppendLine(TrF('Copia de seguridad: %s', [LRespaldo]));
    LTexto.Append(TrF('Verificación lanzada: id %0:s. Compila la unidad en los dos perfiles y ejecuta las pruebas; si ' +
      'algo falla, el archivo vuelve solo a como estaba. Sigue el resultado con estado_comprobacion (id=%0:s): APLICADO Y ' +
      'VERIFICADO en la salida si todo va bien, REVERTIDO si no. Reindexa el trabajo después para que el índice vea el ' +
      'nombre nuevo.', [LId]));
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;

function HerramientaCompilarUnidad(AArgumentos: TJSONObject): TJSONObject;
const
  MinutosMax = 5;
var
  LTrabajo: TTrabajo;
  LArchivo: TArchivoIndexado;
  LUnidad, LPerfil, LNombre, LAgente, LMotivo, LId: string;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'unidad', LUnidad);
  if Result <> nil then
    Exit;
  LPerfil := LowerCase(Trim(ArgumentoTexto(AArgumentos, 'perfil')));
  if LPerfil = '' then
    LPerfil := 'completo';
  if (LPerfil <> 'completo') and (LPerfil <> 'basico') then
    Exit(ResultadoTexto(Tr('perfil debe ser completo o basico.'), True));
  if not TLectura.ResolverUnidad(LTrabajo.Id, LUnidad, LArchivo) then
    Exit(ResultadoTexto(TrF('No encuentro la unidad «%s» en el índice de este trabajo.', [LUnidad]), True));
  LNombre := ChangeFileExt(ExtractFileName(LArchivo.Ruta), '');

  if ArgumentoTexto(AArgumentos, 'confirmar') <> '1' then
    Exit(ResultadoTexto(TrF('Vista previa, no se ha compilado nada. Con confirmar=1 se compila «%s» en el perfil ' +
        '%s con dcc64, en dcu\compilar-unidad (no toca el ejecutable en marcha ni dcu\Win64). Se mata a los %d ' +
        'minutos.', [LNombre, LPerfil, MinutosMax]), False));
  // Compilar lanza un proceso: mismo permiso que pruebas_de y comprobar_proyecto.
  if not ComprobacionPermitida(LTrabajo.Nombre) then
    Exit(ResultadoTexto(TrF('Compilar desde MCP está apagado para «%s». Lo activa la persona que usa MiGuguel ' +
        'poniendo el nombre del trabajo en ComprobacionTrabajos de MiGuguel.ini (reinicia después).', [LTrabajo.Nombre]), True));
  if TAplicacion.Configuracion.SoloLectura then
    Exit(ResultadoTexto(Tr('Servidor en modo solo lectura (clave SoloLectura): no se compila nada.'), True));
  LAgente := Trim(ArgumentoTexto(AArgumentos, 'sesion'));
  if LAgente = '' then
    LAgente := 'mcp';
  if not TComprobaciones.IniciarScript(LTrabajo.Nombre, LTrabajo.RutaRaiz, CarpetaLogsComprobacion, Copy(LAgente, 1, 60),
    'compilar_unidad', 'tools\compilar-unidad.ps1', 'powershell', '-Unidad ' + LNombre + ' -Perfil ' + LPerfil, True,
    MinutosMax, 0, LId, LMotivo) then
    Exit(ResultadoTexto(TrF('No se compila: %s', [LMotivo]), True));
  Result := ResultadoTexto(TrF('Compilación lanzada: id %s. Consulta el resultado con estado_comprobacion ' +
      '(id=%s): termina en PASA (código 0) o NO PASA, con los errores y avisos de la unidad.', [LId, LId]), False);
end;

function HerramientaPerfilesAfectados(AArgumentos: TJSONObject): TJSONObject;
const
  MaxAvisos = 40;
var
  LTrabajo: TTrabajo;
  LArchivo: TArchivoIndexado;
  LUnidad, LRutina, LFuente: string;
  LDecls: TArray<TDeclaracionPerfil>;
  LDecl, LOtra: TDeclaracionPerfil;
  LTotal, LAvisos, LIncluidas, LExcluidas, LCondicionales, I, J: Integer;
  LTexto: TStringBuilder;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'unidad', LUnidad);
  if Result <> nil then
    Exit;
  LRutina := Trim(ArgumentoTexto(AArgumentos, 'rutina'));
  if not TLectura.ResolverUnidad(LTrabajo.Id, LUnidad, LArchivo) then
    Exit(ResultadoTexto(TrF('No encuentro la unidad «%s» en el índice de este trabajo.', [LUnidad]), True));
  try
    LFuente := TFile.ReadAllText(LArchivo.Ruta, TEncoding.UTF8);
  except
    on Exception do
      Exit(ResultadoTexto(TrF('No se puede leer %s.', [LArchivo.Ruta]), True));
  end;
  LDecls := TPerfilesAfectados.Analizar(LFuente, LRutina);
  LTotal := Integer(Length(LDecls));
  if (LRutina <> '') and (LTotal = 0) then
    Exit(ResultadoTexto(TrF('La unidad no declara ninguna rutina llamada «%s».', [LRutina]), True));

  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('Perfiles de %s (perfil básico: todos los SIN_*):', [ExtractFileName(LArchivo.Ruta)]));
    if LRutina <> '' then
      for LDecl in LDecls do
      begin
        LTexto.Append('- ').Append(LDecl.Seccion).Append(' l.').Append(LDecl.Linea).Append(': ')
          .Append(TPerfilesAfectados.Nombre(LDecl.Estado));
        if LDecl.Condiciones <> '' then
          LTexto.Append(' · ').Append(LDecl.Condiciones);
        LTexto.AppendLine;
      end;

    // Avisos: una declaración en la interface que compila en el básico sin su implementación (o al revés).
    LAvisos := 0;
    for I := 0 to LTotal - 1 do
      for J := 0 to LTotal - 1 do
      begin
        LDecl := LDecls[I];
        LOtra := LDecls[J];
        if (LDecl.Seccion <> 'interface') or (LOtra.Seccion <> 'implementation') or not SameText(LDecl.Nombre, LOtra.Nombre) then
          Continue;
        if (LDecl.Estado = epIncluido) and (LOtra.Estado = epExcluido) then
        begin
          Inc(LAvisos);
          if LAvisos <= MaxAvisos then
            LTexto.AppendLine(TrF('AVISO: «%s» se declara (l.%d) en el básico, pero su implementación (l.%d) no ' +
              'compila ahí: el compilador da E2065 (declaración sin implementación).', [LDecl.Nombre, LDecl.Linea,
              LOtra.Linea]));
        end
        else if (LDecl.Estado = epExcluido) and (LOtra.Estado = epIncluido) then
        begin
          Inc(LAvisos);
          if LAvisos <= MaxAvisos then
            LTexto.AppendLine(TrF('AVISO: «%s» se implementa (l.%d) en el básico, pero su declaración (l.%d) no ' +
              'compila ahí: la implementación queda sin declaración.', [LDecl.Nombre, LOtra.Linea, LDecl.Linea]));
        end;
      end;
    if LAvisos > MaxAvisos then
      LTexto.AppendLine(TrF('... y %d avisos más.', [LAvisos - MaxAvisos]));

    LIncluidas := 0;
    LExcluidas := 0;
    LCondicionales := 0;
    for LDecl in LDecls do
      case LDecl.Estado of
        epIncluido: Inc(LIncluidas);
        epExcluido: Inc(LExcluidas);
      else
        Inc(LCondicionales);
      end;
    LTexto.Append(TrF('Declaraciones: %d · compilan en el básico: %d · no compilan: %d · condicionales: %d · ' +
      'avisos: %d.', [LTotal, LIncluidas, LExcluidas, LCondicionales, LAvisos]));
    if LRutina = '' then
      LTexto.AppendLine.Append(Tr('Pon rutina=<nombre> para ver cada declaración con sus condiciones.'));
    Result := ResultadoTexto(Trim(LTexto.ToString), False);
  finally
    LTexto.Free;
  end;
end;

function HerramientaCopiaAislada(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LAccion, LNombre, LMotivo, LRutaBase, LTexto: string;
  LPuerto: Integer;
  LCopias: TArray<TCopiaAislada>;
  LCopia: TCopiaAislada;
begin
  LAccion := LowerCase(Trim(ArgumentoTexto(AArgumentos, 'accion')));
  if LAccion = 'listar' then
  begin
    LCopias := TCopiasAisladas.Listar;
    if Length(LCopias) = 0 then
      Exit(ResultadoTexto(Tr('No hay copias creadas desde que arrancó este MiGuguel.'), False));
    LTexto := '';
    for LCopia in LCopias do
      LTexto := LTexto + '- ' + LCopia.Nombre + ' · ' + TrF('puerto %d', [LCopia.Puerto]) + ' · ' +
        IfThen(LCopia.Activa, Tr('arrancada'), Tr('parada')) + sLineBreak;
    Exit(ResultadoTexto(Trim(LTexto), False));
  end;
  if (LAccion <> 'crear') and (LAccion <> 'arrancar') and (LAccion <> 'estado') and (LAccion <> 'parar') then
    Exit(ResultadoTexto(Tr('accion debe ser crear, arrancar, estado, parar o listar.'), True));
  LNombre := LowerCase(Trim(ArgumentoTexto(AArgumentos, 'nombre')));
  if LNombre = '' then
    Exit(ResultadoTexto(Tr('Falta el nombre de la copia (letras minúsculas, cifras y guion).'), True));
  if LAccion = 'estado' then
    Exit(ResultadoTexto(TCopiasAisladas.Estado(LNombre), False));

  // Crear, arrancar y parar escriben en disco o lanzan procesos: mismo permiso que pruebas_de y comprobar_proyecto.
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  if not ComprobacionPermitida(LTrabajo.Nombre) then
    Exit(ResultadoTexto(TrF('Lanzar copias desde MCP está apagado para «%s». Lo activa la persona que usa ' +
        'MiGuguel poniendo el nombre del trabajo en ComprobacionTrabajos de MiGuguel.ini (reinicia después).',
      [LTrabajo.Nombre]), True));
  if TAplicacion.Configuracion.SoloLectura then
    Exit(ResultadoTexto(Tr('Servidor en modo solo lectura (clave SoloLectura): no se crean ni arrancan copias.'), True));
  if ArgumentoTexto(AArgumentos, 'confirmar') <> '1' then
    Exit(ResultadoTexto(TrF('Vista previa, no se ha hecho nada. Con confirmar=1 se %s la copia «%s» en ' +
        'datos\copias-prueba\%s, con su puerto y su base propios (nunca el 8080 ni la base del servidor).', [LAccion,
      LNombre, LNombre]), False));

  LRutaBase := ExcludeTrailingPathDelimiter(TAplicacion.RutaBase);
  if LAccion = 'crear' then
  begin
    if not TCopiasAisladas.Crear(LRutaBase, LNombre, LPuerto, LMotivo) then
      Exit(ResultadoTexto(TrF('No se crea: %s', [LMotivo]), True));
    Exit(ResultadoTexto(TrF('Copia «%s» creada en datos\copias-prueba\%s, puerto %d. Sin arrancar: usa ' +
        'accion=arrancar para ponerla en marcha.', [LNombre, LNombre, LPuerto]), False));
  end;
  if LAccion = 'arrancar' then
  begin
    if not TCopiasAisladas.Arrancar(LRutaBase, LNombre, LMotivo) then
      Exit(ResultadoTexto(TrF('No se arranca: %s', [LMotivo]), True));
    Exit(ResultadoTexto(TrF('Copia «%s» arrancada. Consulta con accion=estado si responde; accion=parar la ' +
        'detiene y mata todo su árbol de procesos.', [LNombre]), False));
  end;
  if not TCopiasAisladas.Parar(LNombre, LMotivo) then
    Exit(ResultadoTexto(TrF('No se para: %s', [LMotivo]), True));
  Result := ResultadoTexto(TrF('Copia «%s» parada.', [LNombre]), False);
end;

function HerramientaEstadoComprobacion(AArgumentos: TJSONObject): TJSONObject;
var
  LId: string;
  LInfo: TInfoComprobacion;
  LHistorial: TArray<TInfoComprobacion>;
  LTexto: TStringBuilder;
  I: Integer;
begin
  LId := Trim(ArgumentoTexto(AArgumentos, 'id'));
  if LId <> '' then
  begin
    if not TComprobaciones.Estado(LId, LInfo) and not TComprobaciones.DelDisco(CarpetaLogsComprobacion, LId, LInfo) then
      Exit(ResultadoTexto(TrF('No hay una comprobación con id «%s» ni en memoria ni en %s.', [LId,
        CarpetaLogsComprobacion]), True));
    Exit(ResultadoTexto(TextoComprobacion(LInfo, True), False));
  end;
  // Las de esta sesión y, detrás, las que quedan en disco de sesiones anteriores.
  LHistorial := TComprobaciones.Historial;
  LHistorial := LHistorial + TComprobaciones.Anteriores(CarpetaLogsComprobacion, 8);
  if Length(LHistorial) = 0 then
    Exit(ResultadoTexto(Tr('Todavía no se ha lanzado ninguna comprobación.'), False));
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(Tr('Comprobaciones recientes (la primera es la más nueva):'));
    for I := 0 to Min(7, Integer(Length(LHistorial)) - 1) do
      LTexto.Append('- ').Append(LHistorial[I].Id).Append(' · ').Append(LHistorial[I].Trabajo).Append(' · ')
        .Append(IfThen(LHistorial[I].Script <> '', LHistorial[I].Script, Tr('comprobación completa'))).Append(' · ')
        .Append(TComprobaciones.NombreEstado(LHistorial[I].Estado)).Append(' · ').Append(LHistorial[I].DuracionSeg)
        .AppendLine(' s');
    LTexto.Append(Tr('Pasa un id para ver el detalle.'));
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;

function HerramientaCancelarComprobacion(AArgumentos: TJSONObject): TJSONObject;
var
  LId: string;
begin
  Result := Obligatorio(AArgumentos, 'id', LId);
  if Result <> nil then
    Exit;
  if TComprobaciones.Cancelar(Trim(LId)) then
    Result := ResultadoTexto(Tr('Cancelación pedida: se mata el árbol de procesos en unos segundos. Mira ' +
        'estado_comprobacion.'), False)
  else
    Result := ResultadoTexto(TrF('No hay una comprobación en marcha con id «%s».', [LId]), True);
end;

function HerramientaBomCorregir(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LListaTexto, LModo, LMotivo, LCopias, LRuta: string;
  LRutas: TArray<string>;
  LResultados: TArray<TResultadoBom>;
  LResultado: TResultadoBom;
  LModoBom: TModoBom;
  LTexto: TStringBuilder;
  LCorregidos, LOmitidos: Integer;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'archivos', LListaTexto);
  if Result <> nil then
    Exit;

  LModo := LowerCase(ArgumentoTexto(AArgumentos, 'modo'));
  if LModo = '' then
    LModo := 'utf8';
  if (LModo <> 'utf8') and (LModo <> 'ansi') then
    Exit(ResultadoTexto(Tr('El modo debe ser «utf8» (con BOM) o «ansi».'), True));
  if LModo = 'ansi' then
    LModoBom := mbAnsi
  else
    LModoBom := mbUtf8Bom;

  LMotivo := RutasDelTrabajo(LTrabajo.RutaRaiz, LListaTexto, TBomArchivos.MaxArchivos, LRutas);
  if LMotivo <> '' then
    Exit(ResultadoTexto(LMotivo, True));

  // Sin confirmar, no se escribe nada: se enseña qué archivos se tocarían y en qué modo.
  if ArgumentoTexto(AArgumentos, 'confirmar') <> '1' then
  begin
    LTexto := TStringBuilder.Create;
    try
      LTexto.AppendLine(TrF('Vista previa, no se ha escrito nada. Pasaría a «%s» %d archivo(s):', [LModo,
        Length(LRutas)]));
      for LRuta in LRutas do
        LTexto.Append('- ').AppendLine(LRuta);
      LTexto.Append(Tr('Con modo «ansi», los que tengan caracteres que ANSI no tiene se quedan como están. Para ' +
        'aplicarlo, repite con confirmar=1.'));
      Result := ResultadoTexto(LTexto.ToString, False);
    finally
      LTexto.Free;
    end;
    Exit;
  end;

  // Copias de los originales en la carpeta de datos, con fecha y hora de esta corrección.
  LCopias := ExtractFilePath(ParamStr(0)) + 'datos\copias-bom\' + FormatDateTime('yyyymmdd-hhnnss', Now);
  LResultados := TBomArchivos.Corregir(LRutas, LModoBom, LCopias);
  LCorregidos := 0;
  LOmitidos := 0;
  LTexto := TStringBuilder.Create;
  try
    for LResultado in LResultados do
      if LResultado.Corregido then
        Inc(LCorregidos)
      else
      begin
        Inc(LOmitidos);
        LTexto.Append('- ').AppendLine(TrF('omitido %s: %s', [ExtractFileName(LResultado.Ruta), LResultado.Motivo]));
      end;
    Result := ResultadoTexto(TrF('Corregidos %d archivo(s) a «%s». Omitidos %d.', [LCorregidos, LModo, LOmitidos]) +
      sLineBreak + LTexto.ToString + TrF('Copias de los originales: %s', [LCopias]), False);
  finally
    LTexto.Free;
  end;
end;

function HerramientaModelosMakerAi(AArgumentos: TJSONObject): TJSONObject;
var
  LDriver, LUrl, LError: string;
  LModelos: TArray<string>;
  LTexto: TStringBuilder;
  LModelo: string;
begin
  LDriver := ArgumentoTexto(AArgumentos, 'driver');
  LUrl := ArgumentoTexto(AArgumentos, 'url');
  if DriverMakerAi(LDriver) = '' then
    Exit(ResultadoTexto(Tr('Driver no válido: usa lmstudio, ollama, openai, claude, gemini, groq, mistral, ' +
        'deepseek o generic.'), True));
  if not ListarModelosMakerAi(LDriver, LUrl, LModelos, LError) then
    Exit(ResultadoTexto(TrF('No se pudieron listar los modelos de «%s»: %s', [LDriver, LError]), True));
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('Modelos del driver %s (%d):', [LDriver, Length(LModelos)]));
    for LModelo in LModelos do
    begin
      LTexto.Append('- ').Append(LModelo);
      if EsModeloDeEmbeddings(LModelo) then
        LTexto.Append(' ' + Tr('(embeddings: no sirve para chat)'));
      LTexto.AppendLine;
    end;
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;

function HerramientaPromptsListar: TJSONObject;
var
  LId: string;
  LTexto: TStringBuilder;
begin
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('Prompts (carpeta %s):', [TCatalogoPrompts.Carpeta]));
    for LId in TCatalogoPrompts.Ids do
    begin
      LTexto.Append('- ').Append(LId).Append(' · ');
      if TCatalogoPrompts.Personalizado(LId) then
        LTexto.AppendLine(TrF('archivo %s.txt de la carpeta', [LId]))
      else
        LTexto.AppendLine(Tr('por defecto'));
    end;
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;

/// <summary>Prompt de una consulta: el texto escrito a mano, o el del catálogo (o de prompts\). Nil si es válido.</summary>
function PromptDeConsulta(AArgumentos: TJSONObject; out APrompt, AId: string): TJSONObject;
var
  LTextoPrompt, LConocido: string;
  LCatalogo: TArray<string>;
  LEncontrado: Boolean;
begin
  Result := nil;
  // Un texto escrito a mano tiene prioridad sobre el identificador del catálogo.
  LTextoPrompt := ArgumentoTexto(AArgumentos, 'texto');
  AId := ArgumentoTexto(AArgumentos, 'prompt');
  if LTextoPrompt <> '' then
  begin
    APrompt := LTextoPrompt;
    Exit;
  end;
  if AId = '' then
    AId := TCatalogoPrompts.VariablesGlobales;
  LEncontrado := False;
  LCatalogo := TCatalogoPrompts.Ids;
  for LConocido in LCatalogo do
    if LConocido = AId then
      LEncontrado := True;
  if not LEncontrado then
    Exit(ResultadoTexto(TrF('No hay ningún prompt llamado «%s». Mira prompts_listar.', [AId]), True));
  APrompt := TCatalogoPrompts.Texto(AId);
end;

function HerramientaConsultaLote(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LChat: IProveedorChat;
  LListaTexto, LId, LNombre, LMotivo, LCarpeta, LPrompt: string;
  LRutas: TArray<string>;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  Result := Obligatorio(AArgumentos, 'archivos', LListaTexto);
  if Result <> nil then
    Exit;
  LChat := TAplicacion.ProveedorChat;
  if not Assigned(LChat) then
    Exit(ResultadoTexto(Tr('La consulta necesita el modelo de chat: pon SemanticaActiva=1 y OllamaModeloChat en ' +
        'MiGuguel.ini.'), True));

  Result := PromptDeConsulta(AArgumentos, LPrompt, LId);
  if Result <> nil then
    Exit;

  LMotivo := RutasDelTrabajo(LTrabajo.RutaRaiz, LListaTexto, 30, LRutas);
  if LMotivo <> '' then
    Exit(ResultadoTexto(LMotivo, True));

  LNombre := ArgumentoTexto(AArgumentos, 'nombre');
  if LNombre = '' then
    LNombre := LTrabajo.Nombre + '-' + IfThen(LId = '', 'texto', LId);
  LCarpeta := TConsultasLote.Lanzar(LChat, LNombre, LPrompt, LRutas);
  Result := ResultadoTexto(TrF('Consulta lanzada en segundo plano sobre %d archivo(s). Carpeta: %s', [Length(LRutas),
    LCarpeta]) + sLineBreak + Tr('Cada respuesta se guarda como .md en esa carpeta; el progreso está en estado.txt.'), False);
end;

function HerramientaConsultaVigencia(AArgumentos: TJSONObject): TJSONObject;
var
  LNombre, LCarpeta: string;
  LCambios: TArray<string>;
  LTiene: Boolean;
  LTexto: TStringBuilder;
  LCambio: string;
begin
  LNombre := ArgumentoTexto(AArgumentos, 'nombre');
  if LNombre = '' then
    Exit(ResultadoTexto(Tr('Falta el argumento «nombre» (una carpeta de consultas\).'), True));
  // Solo el nombre de una carpeta de consultas\: nada de rutas.
  if ExtractFileName(LNombre) <> LNombre then
    Exit(ResultadoTexto(Tr('«nombre» debe ser el nombre de una carpeta de consultas, sin rutas.'), True));
  LCarpeta := TPath.Combine(TConsultasLote.Carpeta, LNombre);
  if not TDirectory.Exists(LCarpeta) then
    Exit(ResultadoTexto(TrF('No hay ninguna consulta llamada «%s».', [LNombre]), True));
  LCambios := TConsultasLote.Vigencia(LCarpeta, LTiene);
  if not LTiene then
    Exit(ResultadoTexto(TrF('La consulta «%s» es anterior a procedencia.txt: no se sabe con qué archivos se hizo.',
      [LNombre]),
      False));
  if Length(LCambios) = 0 then
    Exit(ResultadoTexto(TrF('La consulta «%s» sigue vigente: los archivos son los mismos que cuando se lanzó.',
      [LNombre]),
      False));
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('La consulta «%s» ya no refleja el código: %d archivo(s) distinto(s).', [LNombre,
      Length(LCambios)]));
    for LCambio in LCambios do
      LTexto.Append('- ').AppendLine(LCambio);
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;

function HerramientaUnidadesRepetidas(AArgumentos: TJSONObject): TJSONObject;
var
  LRaiz: string;
  LTrabajo: TTrabajo;
  LUnidades: TArray<TUnidadRepetida>;
  LUnidad: TUnidadRepetida;
  LRuta: string;
  LTexto: TStringBuilder;
begin
  LRaiz := ArgumentoTexto(AArgumentos, 'root');
  if (LRaiz <> '') and not TrabajoPorNombre(LRaiz, LTrabajo) then
    Exit(ResultadoTexto(TrF('No hay ningún trabajo llamado «%s».', [LRaiz]), True));
  LUnidades := TUnidadesRepetidas.Buscar(LRaiz);
  if Length(LUnidades) = 0 then
    Exit(ResultadoTexto(Tr('Ninguna unidad aparece con el mismo nombre en dos rutas del mismo trabajo.'), False));
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(Tr('Unidades con el mismo nombre en rutas distintas del mismo trabajo:'));
    for LUnidad in LUnidades do
    begin
      LTexto.Append('- ').Append(LUnidad.Nombre).Append(' · ').AppendLine(TrF('trabajo %s · %d rutas:',
        [LUnidad.Trabajo, Length(LUnidad.Rutas)]));
      for LRuta in LUnidad.Rutas do
        LTexto.Append('  · ').AppendLine(LRuta);
    end;
    Result := ResultadoTexto(LTexto.ToString, False);
  finally
    LTexto.Free;
  end;
end;


function HerramientaAnalizarEstructuras(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LRutas: TArray<string>;
  LUmbral: Integer;
begin
  Result := TrabajoDeArgumento(AArgumentos, LTrabajo);
  if Result <> nil then
    Exit;
  LRutas := TEstructuras.DelTrabajo(LTrabajo.Id);
  if Length(LRutas) = 0 then
    Exit(ResultadoTexto(TrF('«%s» no tiene CSV, TSV ni XLSX indexados. Indexa la carpeta con la extensión csv o ' +
        'xlsx.', [LTrabajo.Nombre]),
      False));
  LUmbral := ArgumentoEnteroEntre(AArgumentos, 'umbral', 70, 10, 100);
  Result := ResultadoTexto(TEstructuras.Texto(TEstructuras.Analizar(LRutas, LUmbral / 100)), False);
end;

procedure RegistrarHerramientasUtilidades(ALista: TJSONArray);
begin
  ALista.AddElement(Herramienta('analizar_estructuras',
    Tr('Agrupa los CSV, TSV y XLSX indexados de un trabajo por la estructura de sus columnas: qué tipos de archivo distintos hay ' +
    'aunque los nombres no digan nada. Lee solo la cabecera de cada archivo; no cambia nada.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'umbral|integer|' + Tr('Parecido mínimo en porcentaje (10 a 100) para contar dos cabeceras como la misma estructura. Por defecto, 70.')],
      ['root'])));
  ALista.AddElement(Herramienta('modelos_makerai',
    Tr('Modelos que devuelve un driver de MakerAI (lmstudio, ollama, openai, claude, gemini, groq, mistral, deepseek o generic). Consulta el servidor del driver; en la nube necesita la clave en el entorno.'),
    Esquema([
      'driver|string|' + Tr('Nombre corto del driver: lmstudio, ollama, openai, claude, gemini, groq, mistral, deepseek o generic.'),
      'url|string|' + Tr('Opcional: URL del servidor. Vacía: la del driver.')], ['driver'])));
  ALista.AddElement(Herramienta('prompts_listar',
    Tr('Prompts que usa MiGuguel con los modelos (resúmenes, entidades, preguntas, auditor y consultas), y si cada uno está personalizado en la carpeta prompts\.'),
    Esquema([], [])));
  ALista.AddElement(Herramienta('consulta_lote',
    Tr('Aplica un prompt del modelo a varios archivos .pas de un trabajo, en segundo plano, y guarda cada respuesta en una carpeta consultas\. Por ejemplo: variables globales de cada módulo.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'archivos|string|' + Tr('Rutas absolutas de los .pas, separadas por «;». Máximo 30.'),
      'prompt|string|' + Tr('Identificador de un prompt del catálogo (por defecto consulta.variables_globales).'),
      'texto|string|' + Tr('Opcional: un prompt escrito a mano. Tiene prioridad sobre prompt.'),
      'nombre|string|' + Tr('Opcional: nombre de la carpeta de la consulta.')], ['root', 'archivos'])));
  ALista.AddElement(Herramienta('consulta_vigencia',
    Tr('Dice si una consulta por lotes sigue valiendo: compara los archivos que se usaron (procedencia.txt) con los de ahora y lista los que cambiaron, desaparecieron o aparecieron. Solo lee el disco.'),
    Esquema([
      'nombre|string|' + Tr('Nombre de la carpeta de la consulta dentro de consultas\ (lo que devolvió consulta_lote), sin rutas.')],
      ['nombre'])));
  ALista.AddElement(Herramienta('bom_revisar',
    Tr('Archivos .pas con acentos o ñ que Delphi no lee bien (sin BOM UTF-8, o en ANSI). Solo lee el disco; no cambia nada.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.')], ['root'])));
  ALista.AddElement(Herramienta('bom_corregir',
    Tr('Pasa a UTF-8 con BOM (modo utf8) o a ANSI (modo ansi) los .pas indicados. Sin confirmar=1 solo muestra la vista previa; con él escribe, tras copiar cada original.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'archivos|string|' + Tr('Rutas absolutas de los .pas, separadas por «;».'),
      'modo|string|' + Tr('utf8 (con BOM, por defecto) o ansi.'),
      'confirmar|string|' + Tr('Pon 1 para escribir. Sin él, solo vista previa.')], ['root', 'archivos'])));
  ALista.AddElement(Herramienta('archivar_archivos',
    Tr('Archiva unidades .pas, proyectos .dpr/.dpk y grupos .groupproj que nadie usa: los mueve a _Archivados\ dentro de la raíz del trabajo, con su estructura, y lo anota en movimientos.txt. Rechaza las unidades que otra usa o que un proyecto que se queda registra; y los proyectos que un .groupproj o .dpk que se queda nombra, con compilado de menos de 90 días o que dejarían unidades suyas sin proyecto. Para archivar una librería entera, pasa en la misma llamada el .groupproj, sus proyectos y sus unidades: lo que se va a la vez no se estorba, y lo que se rechaza retiene lo que usa. Se deshace con desarchivar_archivos. También rechaza vendor\ y lo no indexado. Nunca borra ni sobrescribe. Sin confirmar=1 solo muestra el plan.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'archivos|string|' + Tr('Rutas absolutas de .pas, .dpr, .dpk o .groupproj, separadas por «;». Van con sus complementos: .dfm/.fmx con un .pas; con un proyecto, sus .dproj, .dproj.local, .bdsproj, .bdsproj.local, .res, .dsk, .dof, .cfg, .identcache y .stat.'),
      'incluir_grupos|string|' + Tr('Pon true para que los .groupproj que nombran a los proyectos de la lista se archiven con ellos. Los otros proyectos del grupo se quedan donde están, sin su grupo.'),
      'confirmar|string|' + Tr('Pon 1 para mover. Sin él, solo vista previa.')], ['root', 'archivos'])));
  ALista.AddElement(Herramienta('desarchivar_archivos',
    Tr('Devuelve a su sitio unidades archivadas con archivar_archivos, según movimientos.txt. Se pasan las rutas originales, o ultima=true para deshacer entera la última operación de archivado. Sin confirmar=1 solo muestra el plan.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'archivos|string|' + Tr('Rutas originales (donde estaban antes de archivarlas), separadas por «;». No hace falta con ultima=true.'),
      'ultima|string|' + Tr('Pon true para deshacer la última operación de archivado completa (todos sus archivos y complementos).'),
      'confirmar|string|' + Tr('Pon 1 para mover. Sin él, solo vista previa.')], ['root'])));
  ALista.AddElement(Herramienta('comprobar_proyecto',
    Tr('Lanza la comprobación completa del proyecto (pruebas, compilación sin avisos, BOM, rutas web, documentación MCP y ciclos) en segundo plano y devuelve un id. No modifica ningún archivo. Tarda minutos: sigue su avance con estado_comprobacion. Solo funciona en los trabajos que la persona haya autorizado en ComprobacionTrabajos; una a la vez, con tiempo máximo y enfriamiento. Sin confirmar=1 solo muestra lo que haría.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'sesion|string|' + Tr('Tu nombre de sesión del buzón, para que conste quién la pidió. Opcional.'),
      'confirmar|string|' + Tr('Pon 1 para lanzarla. Sin él, solo vista previa.')], ['root'])));
  ALista.AddElement(Herramienta('ejecutar_script',
    Tr('Lanza en segundo plano uno de los scripts de tools\ de una lista cerrada (generar_libro, generar_imagenes_libro, inventario_libro, generar_material_libro, generar_docs_mcp, prueba_gugullm, comprobar_usos, experimento_tipologia, experimento_decision, experimento_pureza) y devuelve un id. Sin script lista los que hay y lo que escribe cada uno. No admite rutas ni texto libre: solo el nombre y, como mucho, una opción (el formato de generar_libro: a4 o a5). Mismo permiso que comprobar_proyecto (ComprobacionTrabajos), una cosa a la vez, con tiempo máximo y enfriamiento. Sigue su avance con estado_comprobacion. Sin confirmar=1 solo muestra lo que haría.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo (el de la raíz que contiene tools\).'),
      'script|string|' + Tr('Nombre del script. Vacío: lista los disponibles.'),
      'opcion|string|' + Tr('Opción del script (solo generar_libro: a4 o a5). Opcional.'),
      'sesion|string|' + Tr('Tu nombre de sesión del buzón, para que conste quién lo pidió. Opcional.'),
      'confirmar|string|' + Tr('Pon 1 para lanzarlo. Sin él, solo vista previa.')], ['root'])));
  ALista.AddElement(Herramienta('reproducir_llamada',
    Tr('Repite contra este servidor una llamada de herramienta guardada por el registro MCP (McpRegistro=1) y compara la respuesta con la guardada. accion=listar enseña las últimas llamadas y cuáles se pueden repetir; accion=repetir con id repite una. Solo repite herramientas de lectura de riesgo bajo, y nunca una llamada recortada o con datos redactados. La auditoría solo guarda un resumen: sin McpRegistro no hay nada que repetir. Una respuesta distinta no es un fallo: muchas herramientas devuelven datos vivos.'),
    Esquema([
      'accion|string|' + Tr('listar (por defecto) o repetir.'),
      'id|string|' + Tr('Con accion=repetir: el id que sale en el listado, con la forma AAAAMMDD#N.'),
      'dias|integer|' + Tr('Con accion=listar: cuántos días atrás mirar (1 a 30). Por defecto 2.'),
      'limit|integer|' + Tr('Con accion=listar: cuántas llamadas mostrar (1 a 50). Por defecto 15.')], [])));
  ALista.AddElement(Herramienta('fugas_de',
    Tr('Busca qué prueba de una fixture de DUnitX deja memoria sin liberar. Ejecuta la fixture con el ejecutable de pruebas ya compilado en depuración (no compila) y, si el gestor de memoria avisa de fugas al cerrar, la repite por mitades hasta aislar cada método que fuga, con las clases que quedan vivas. Solo funciona en los trabajos autorizados en ComprobacionTrabajos; el resultado se sigue con estado_comprobacion. Sin confirmar=1 solo comprueba que la fixture existe.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo (el de la raíz que contiene tests\ y tools\).'),
      'fixture|string|' + Tr('La fixture, con la forma Unidad.Clase, por ejemplo MiGuguel.Tests.Busqueda.TTestsBuscador.'),
      'sesion|string|' + Tr('Tu nombre de sesión del buzón, para que conste quién la pidió. Opcional.'),
      'confirmar|string|' + Tr('Pon 1 para ejecutarla. Sin él, solo la comprueba.')], ['root', 'fixture'])));
  ALista.AddElement(Herramienta('refactor_seguro',
    Tr('Renombra un símbolo privado de una unidad Pascal (accion=renombrar): todas sus apariciones en el código de la unidad, fuera de comentarios, directivas y cadenas. Solo vale para lo que no sale de la unidad: si el nombre aparece en la interface lo rechaza. Sin confirmar=1 enseña las líneas que cambiarían. Con confirmar=1 guarda una copia de seguridad, cambia el archivo, compila la unidad en los dos perfiles y ejecuta las pruebas, y si algo falla el archivo vuelve solo a como estaba. Escribe en disco: solo funciona en los trabajos autorizados en ComprobacionTrabajos y que tengan tools\compilar-unidad.ps1, tools\resumen-compilacion.ps1 y tools\refactor-verificar.ps1; el resultado se sigue con estado_comprobacion.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo (el de la raíz que contiene tools\).'),
      'unidad|string|' + Tr('Nombre de la unidad o de su archivo, por ejemplo MiGuguel.Busqueda.Buscador.'),
      'simbolo|string|' + Tr('El nombre actual del símbolo privado (una rutina, tipo o constante que no está en la interface).'),
      'nuevo_nombre|string|' + Tr('El nombre nuevo: un identificador válido que no exista ya en la unidad.'),
      'accion|string|' + Tr('Por ahora solo renombrar (por defecto).'),
      'sesion|string|' + Tr('Tu nombre de sesión del buzón, para que conste quién lo pidió. Opcional.'),
      'huella|string|' + Tr('La huella que dio la vista previa. Con confirmar=1, el cambio solo se aplica si el archivo sigue igual. Opcional.'),
      'confirmar|string|' + Tr('Pon 1 para aplicarlo. Sin él, solo la vista previa.')], ['root', 'unidad', 'simbolo', 'nuevo_nombre'])));
  ALista.AddElement(Herramienta('compilar_unidad',
    Tr('Compila una sola unidad de src con dcc64 en el perfil completo o en el básico (SIN_*), y devuelve sus errores y avisos con línea. Usa dcu\compilar-unidad: no toca el ejecutable en marcha ni dcu\Win64. Sirve para ver un W1072 o un E2065 sin esperar a la comprobación completa. Solo funciona en los trabajos autorizados en ComprobacionTrabajos; el resultado se sigue con estado_comprobacion. Sin confirmar=1 solo resuelve la unidad.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo (el de la raíz que contiene tools\).'),
      'unidad|string|' + Tr('Nombre de la unidad o de su archivo, por ejemplo MiGuguel.Busqueda.Buscador.'),
      'perfil|string|' + Tr('completo (por defecto) o basico.'),
      'sesion|string|' + Tr('Tu nombre de sesión del buzón, para que conste quién la pidió. Opcional.'),
      'confirmar|string|' + Tr('Pon 1 para compilar. Sin él, solo resuelve la unidad.')], ['root', 'unidad'])));
  ALista.AddElement(Herramienta('perfiles_afectados',
    Tr('En qué perfiles compila una unidad o una rutina: el completo y el básico (todos los SIN_*). Avisa de una rutina declarada en la interface que compila en el básico pero cuya implementación queda dentro de un IFNDEF que el básico no cumple (el compilador da E2065). Con rutina=<nombre> lista cada declaración con sus {$IF} envolventes. Solo lee el texto de la unidad: no compila nada.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'unidad|string|' + Tr('Nombre de la unidad o de su archivo, por ejemplo MiGuguel.Web.Mcp.Calidad.'),
      'rutina|string|' + Tr('Nombre de la rutina a detallar (sin la clase). Opcional: sin él, solo avisos y recuento.')], ['root', 'unidad'])));
  ALista.AddElement(Herramienta('pruebas_de',
    Tr('Qué fixtures de DUnitX ejercitan una unidad y, con confirmar=1, las ejecuta solas en segundos con el ejecutable de pruebas ya compilado (no compila nada). Cruza por nombre sobre los .pas de tests\ del trabajo, no sobre el índice, que suele excluir esa carpeta. Avisa si el ejecutable es anterior a la unidad o a sus pruebas. Solo funciona en los trabajos autorizados en ComprobacionTrabajos; el resultado se sigue con estado_comprobacion.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo (el de la raíz que contiene tests\).'),
      'unidad|string|' + Tr('Nombre de la unidad o de su archivo, por ejemplo MiGuguel.Busqueda.Buscador.'),
      'sesion|string|' + Tr('Tu nombre de sesión del buzón, para que conste quién la pidió. Opcional.'),
      'confirmar|string|' + Tr('Pon 1 para ejecutarlas. Sin él, solo las lista.')], ['root', 'unidad'])));
  ALista.AddElement(Herramienta('copia_aislada',
    Tr('Crea, arranca, consulta o para un MiGuguel de pruebas en su propia carpeta (datos\copias-prueba\<nombre>), con su puerto (8100 a 8199) y su base de datos, para probar en vivo sin tocar el servidor del usuario. Nunca usa el 8080 ni la base del servidor. Accion: crear, arrancar, estado, parar o listar. Crear, arrancar y parar piden root (un trabajo autorizado en ComprobacionTrabajos) y confirmar=1.'),
    Esquema([
      'accion|string|' + Tr('crear, arrancar, estado, parar o listar.'),
      'nombre|string|' + Tr('Nombre de la copia: letras minúsculas, cifras y guion, hasta 30 caracteres. No hace falta con listar.'),
      'root|string|' + Tr('Nombre del trabajo autorizado (solo para crear, arrancar y parar).'),
      'sesion|string|' + Tr('Tu nombre de sesión del buzón, para que conste quién la pidió. Opcional.'),
      'confirmar|string|' + Tr('Pon 1 para crear, arrancar o parar. Sin él, solo muestra lo que haría.')], ['accion'])));
  ALista.AddElement(Herramienta('estado_comprobacion',
    Tr('Estado de una comprobación lanzada con comprobar_proyecto: PASA o NO PASA, el paso en que va, las pruebas, los fallos y el final de la salida. Sin id, lista las recientes. Solo lectura.'),
    Esquema([
      'id|string|' + Tr('Id que devolvió comprobar_proyecto. Opcional.')], [])));
  ALista.AddElement(Herramienta('cancelar_comprobacion',
    Tr('Cancela una comprobación en marcha: mata todos sus procesos. Úsalo si lleva demasiado o ya no hace falta.'),
    Esquema([
      'id|string|' + Tr('Id de la comprobación.')], ['id'])));
  ALista.AddElement(Herramienta('impacto_cambios',
    Tr('Impacto de archivos .pas editados que aún no están indexados: sus rutinas, quién las usa y qué tests las nombran. Úsalo tras editar, antes de reindexar.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo.'),
      'archivos|string|' + Tr('Rutas absolutas de los .pas cambiados, separadas por «;».')], ['root', 'archivos'])));
  ALista.AddElement(Herramienta('unidades_repetidas',
    Tr('Unidades con el mismo nombre (sin extensión) en dos o más rutas del mismo trabajo: copias sueltas, o unidades que se pisan al compilar. Es una pista: a veces la copia es intencionada. Úsala al revisar copias sueltas del trabajo.'),
    Esquema([
      'root|string|' + Tr('Nombre del trabajo. Opcional: sin él, mira todos los trabajos visibles.')], [])));
end;

function DespacharUtilidades(const ANombre: string; AArgumentos: TJSONObject): TJSONObject;
begin
  Result := nil;
  if ANombre = 'unidades_repetidas' then
    Result := HerramientaUnidadesRepetidas(AArgumentos)
  else if ANombre = 'analizar_estructuras' then
    Result := HerramientaAnalizarEstructuras(AArgumentos)
  else if ANombre = 'impacto_cambios' then
    Result := HerramientaImpactoCambios(AArgumentos)
  else if ANombre = 'modelos_makerai' then
    Result := HerramientaModelosMakerAi(AArgumentos)
  else if ANombre = 'prompts_listar' then
    Result := HerramientaPromptsListar
  else if ANombre = 'consulta_lote' then
    Result := HerramientaConsultaLote(AArgumentos)
  else if ANombre = 'consulta_vigencia' then
    Result := HerramientaConsultaVigencia(AArgumentos)
  else if ANombre = 'bom_revisar' then
    Result := HerramientaBomRevisar(AArgumentos)
  else if ANombre = 'archivar_archivos' then
    Result := HerramientaArchivarArchivos(AArgumentos)
  else if ANombre = 'desarchivar_archivos' then
    Result := HerramientaDesarchivarArchivos(AArgumentos)
  else if ANombre = 'comprobar_proyecto' then
    Result := HerramientaComprobarProyecto(AArgumentos)
  else if ANombre = 'ejecutar_script' then
    Result := HerramientaEjecutarScript(AArgumentos)
  else if ANombre = 'pruebas_de' then
    Result := HerramientaPruebasDe(AArgumentos)
  else if ANombre = 'reproducir_llamada' then
    Result := HerramientaReproducirLlamada(AArgumentos)
  else if ANombre = 'fugas_de' then
    Result := HerramientaFugasDe(AArgumentos)
  else if ANombre = 'refactor_seguro' then
    Result := HerramientaRefactorSeguro(AArgumentos)
  else if ANombre = 'compilar_unidad' then
    Result := HerramientaCompilarUnidad(AArgumentos)
  else if ANombre = 'perfiles_afectados' then
    Result := HerramientaPerfilesAfectados(AArgumentos)
  else if ANombre = 'copia_aislada' then
    Result := HerramientaCopiaAislada(AArgumentos)
  else if ANombre = 'estado_comprobacion' then
    Result := HerramientaEstadoComprobacion(AArgumentos)
  else if ANombre = 'cancelar_comprobacion' then
    Result := HerramientaCancelarComprobacion(AArgumentos)
  else if ANombre = 'bom_corregir' then
    Result := HerramientaBomCorregir(AArgumentos);
end;

initialization
  TRegistroMcp.Registrar(RegistrarHerramientasUtilidades, DespacharUtilidades);

end.
