// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Proyecto;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Páginas de análisis del proyecto: mapa de calor de cambios (/calor), evolución por fotografías (/evolucion),
  /// impacto de un archivo (/impacto/archivo), documento de arquitectura (/documentacion) y archivos zombi (/zombis).
  /// </summary>
  TControladorProyecto = class sealed
  public
    class procedure Calor(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Evolucion(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure ImpactoArchivo(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Documentacion(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Zombis(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure ZombisArchivar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>GET /archivados: lo que se ha archivado, por trabajo, con el historial del registro y casillas para restaurar.</summary>
    class procedure Archivados(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /archivados/restaurar: plan y, con confirmar=1, devolución a su sitio de lo marcado (trabajo:línea).</summary>
    class procedure ArchivadosRestaurar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    // El HTML de cada página, sin la plantilla: así se puede comprobar en las pruebas sin arrancar la aplicación.
    class function ContenidoZombisArchivar(ARequest: TWebRequest): string; static;
    class function ContenidoArchivados: string; static;
    class function ContenidoRestaurar(ARequest: TWebRequest): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Math,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Diagnostico,
  MiGuguel.Busqueda.PlanArchivado,
  MiGuguel.Busqueda.Proyecto,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Fotos,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Archivado,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Aplicacion.Bases,
  MiGuguel.Nucleo.Rutas,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorProyecto = '<!--PROYECTO-->';
  DiasCalorPorDefecto = 30;
  DiasZombiPorDefecto = 180;
  LimiteCalor = 200;
  LimiteZombis = 300;
  AnchoGrafica = 600;
  AltoGrafica = 120;

function Esc(const ATexto: string): string;
begin
  Result := TBuscador.EscaparHtml(ATexto);
end;

function PaginaProyecto(const ACuerpo: string): string;
begin
  Result := TPlantillas.Renderizar('proyecto.html').Replace(MarcadorProyecto, ACuerpo);
end;

function Dias(ARequest: TWebRequest; APorDefecto: Integer): Integer;
begin
  Result := EnsureRange(StrToIntDef(Trim(ParametroConsulta(ARequest, 'dias')), APorDefecto), 1, 3650);
end;

function Id(ARequest: TWebRequest; const ANombre: string): Integer;
begin
  Result := StrToIntDef(Trim(ParametroConsulta(ARequest, ANombre)), 0);
end;

class procedure TControladorProyecto.Calor(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LDias, LMaximo, LAncho, I: Integer;
  LMapa: TArray<TCarpetaCalor>;
  LCuerpo: string;
begin
  LDias := Dias(ARequest, DiasCalorPorDefecto);
  LMapa := TCalor.Mapa(LDias, LimiteCalor);
  LCuerpo := '<h2>' + Tr('Mapa de calor de cambios') + '</h2><p class="meta">' + TrF('Carpetas con más archivos cambiados ' +
    'en la última indexación de cada trabajo, en los últimos %d días. Cuanto más larga la barra, más cambios.', [LDias]) +
    '</p>' +
    '<form method="get" action="/calor">' + Tr('Días') + ' <input name="dias" value="' + IntToStr(LDias) + '" size="4"> ' +
    '<button type="submit">' + Tr('Ver') + '</button></form>';
  if Length(LMapa) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No hay cambios en ese periodo.') + '</p>'
  else
  begin
    LMaximo := 1;
    for I := 0 to Integer(High(LMapa)) do
      LMaximo := Max(LMaximo, LMapa[I].Cambios);
    LCuerpo := LCuerpo + '<table class="tabla"><thead><tr><th>' + Tr('Trabajo') + '</th><th>' + Tr('Carpeta') + '</th><th>' +
      Tr('Cambios') + '</th><th></th></tr></thead><tbody>';
    for I := 0 to Integer(High(LMapa)) do
    begin
      LAncho := LMapa[I].Cambios * 100 div LMaximo;
      LCuerpo := LCuerpo + '<tr><td>' + Esc(LMapa[I].Trabajo) + '</td><td><code>' + Esc(LMapa[I].Ruta) +
        '</code></td><td>' + IntToStr(LMapa[I].Cambios) + '</td><td><div style="background:hsl(' +
        IntToStr(120 - LAncho * 120 div 100) + ',70%,50%);height:12px;width:' + IntToStr(Max(2, LAncho)) +
        '%;border-radius:3px"></div></td></tr>';
    end;
    LCuerpo := LCuerpo + '</tbody></table>';
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaProyecto(LCuerpo);
end;

class procedure TControladorProyecto.Evolucion(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajos: TArray<TTrabajo>;
  LTrabajo: TTrabajo;
  LFotos: TArray<TFoto>;
  LFoto: TFoto;
  LSeleccionado, LMaximo, I: Integer;
  LPuntos: string;
  LCuerpo: string;
begin
  LSeleccionado := Id(ARequest, 'trabajo');
  LTrabajos := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
  LCuerpo := '<h2>' + Tr('Evolución por fotografías') + '</h2><p class="meta">' + Tr('Se toma una fotografía al terminar ' +
    'cada indexación completa. Elige un trabajo:') + '</p><ul class="lista-trabajos">';
  for LTrabajo in LTrabajos do
    LCuerpo := LCuerpo + '<li><a href="/evolucion?trabajo=' + IntToStr(LTrabajo.Id) + '">' + Esc(LTrabajo.Nombre) +
      '</a></li>';
  LCuerpo := LCuerpo + '</ul>';

  if LSeleccionado > 0 then
  begin
    LFotos := TFotos.Historial(TFabricaConexiones.Conexion, LSeleccionado);
    if Length(LFotos) = 0 then
      LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Todavía no hay fotografías de este trabajo: se toman al indexarlo.') +
        '</p>'
    else
    begin
      LMaximo := 1;
      for LFoto in LFotos do
        LMaximo := Max(LMaximo, LFoto.Archivos);
      // Gráfica de archivos por fotografía: una línea con un punto por indexación.
      LPuntos := '';
      for I := 0 to Integer(High(LFotos)) do
      begin
        LPuntos := LPuntos + IntToStr(IfThen(Length(LFotos) > 1, I * AnchoGrafica div (Length(LFotos) - 1), AnchoGrafica div 2)) +
          ',' + IntToStr(AltoGrafica - LFotos[I].Archivos * (AltoGrafica - 10) div LMaximo) + ' ';
      end;
      LCuerpo := LCuerpo + '<svg width="' + IntToStr(AnchoGrafica) + '" height="' + IntToStr(AltoGrafica) +
        '" role="img" aria-label="' + Tr('Archivos por fotografía') + '"><polyline fill="none" stroke="#4f46e5" stroke-width="2" points="' +
        LPuntos + '"/></svg>';
      LCuerpo := LCuerpo + '<table class="tabla"><thead><tr><th>' + Tr('Fecha') + '</th><th>' + Tr('Archivos') + '</th><th>' +
        Tr('Unidades') + '</th><th>' + Tr('Rutinas') + '</th></tr></thead><tbody>';
      for LFoto in LFotos do
        LCuerpo := LCuerpo + '<tr><td>' + Esc(LFoto.Fecha) + '</td><td>' + IntToStr(LFoto.Archivos) + '</td><td>' +
          IntToStr(LFoto.Unidades) + '</td><td>' + IntToStr(LFoto.Rutinas) + '</td></tr>';
      LCuerpo := LCuerpo + '</tbody></table>';
    end;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaProyecto(LCuerpo);
end;

class procedure TControladorProyecto.ImpactoArchivo(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
  LImpacto: TImpactoArchivo;
  LRuta: string;
  LCuerpo: string;
begin
  LId := Id(ARequest, 'id');
  LCuerpo := '<h2>' + Tr('Impacto de un archivo') + '</h2><p class="meta">' + Tr('Qué archivos usan las unidades de este ' +
    'archivo, y cuáles son tests. Pon el id que aparece en los resultados de búsqueda.') + '</p>' +
    '<form method="get" action="/impacto/archivo">' + Tr('Id del archivo') + ' <input name="id" value="' +
    IntToStr(LId) + '" size="8"> <button type="submit">' + Tr('Ver') + '</button></form>';
  if LId > 0 then
  begin
    LImpacto := TImpactoArchivos.Calcular(LId);
    if LImpacto.Ruta = '' then
      LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No hay ningún archivo con ese id en un trabajo visible.') + '</p>'
    else
    begin
      LCuerpo := LCuerpo + '<p>' + TrF('Archivo: %s', ['<a href="/archivo/ver?id=' + IntToStr(LId) + '"><code>' +
        Esc(LImpacto.Ruta) + '</code></a>']) + '</p><p>' + TrF('Unidades: %d · usado por %d archivos de código y %d tests.',
        [Length(LImpacto.Unidades), Length(LImpacto.Usuarios), Length(LImpacto.UsuariosTests)]) + '</p>';
      LCuerpo := LCuerpo + '<h3>' + Tr('Archivos de código que dependen de él') + '</h3>';
      if Length(LImpacto.Usuarios) = 0 then
        LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Ninguno.') + '</p>'
      else
      begin
        LCuerpo := LCuerpo + '<ul>';
        for LRuta in LImpacto.Usuarios do
          LCuerpo := LCuerpo + '<li><code>' + Esc(LRuta) + '</code></li>';
        LCuerpo := LCuerpo + '</ul>';
      end;
      LCuerpo := LCuerpo + '<h3>' + Tr('Tests que lo usan') + '</h3>';
      if Length(LImpacto.UsuariosTests) = 0 then
        LCuerpo := LCuerpo + '<p class="aviso">' + Tr('Ningún test lo usa: cambiarlo no tiene red de seguridad.') + '</p>'
      else
      begin
        LCuerpo := LCuerpo + '<ul>';
        for LRuta in LImpacto.UsuariosTests do
          LCuerpo := LCuerpo + '<li><code>' + Esc(LRuta) + '</code></li>';
        LCuerpo := LCuerpo + '</ul>';
      end;
    end;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaProyecto(LCuerpo);
end;

class procedure TControladorProyecto.Documentacion(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
  LTrabajos: TArray<TTrabajo>;
  LTrabajo: TTrabajo;
  LCuerpo: string;
  LHuerfanas: TArray<TDocHuerfana>;
  LHuerfana: TDocHuerfana;
begin
  LId := Id(ARequest, 'trabajo');
  if LId <= 0 then
  begin
    LTrabajos := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
    LCuerpo := '<h2>' + Tr('Documentación de arquitectura') + '</h2><p class="meta">' + Tr('Se genera un Markdown por ' +
      'trabajo, con sus capas. Elige un trabajo:') + '</p><ul class="lista-trabajos">';
    for LTrabajo in LTrabajos do
      LCuerpo := LCuerpo + '<li><a href="/documentacion?trabajo=' + IntToStr(LTrabajo.Id) + '">' + Esc(LTrabajo.Nombre) +
        '</a> · <a href="/documentacion?trabajo=' + IntToStr(LTrabajo.Id) + '&amp;vista=huerfanos">' + Tr('Comentarios huérfanos') + '</a></li>';
    LCuerpo := LCuerpo + '</ul>';
    AResponse.StatusCode := 200;
    AResponse.ContentType := TipoHtml;
    AResponse.Content := PaginaProyecto(LCuerpo);
    Exit;
  end;
  if ParametroConsulta(ARequest, 'vista') = 'huerfanos' then
  begin
    LHuerfanas := TDiagnostico.DocHuerfana(LId);
    LCuerpo := '<h2>' + Tr('Comentarios huérfanos') + '</h2><p class="meta">' + Tr('Comentarios que citan código que ya no ' +
      'existe en el trabajo. Corrígelos o bórralos para que la documentación no engañe a quien la lee.') + '</p>';
    if Length(LHuerfanas) = 0 then
      LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No hay comentarios huérfanos en este trabajo.') + '</p>'
    else
    begin
      LCuerpo := LCuerpo + '<div class="tabla-envoltura"><table class="tabla"><thead><tr><th>' + Tr('Archivo') + '</th><th>' +
        Tr('Línea') + '</th><th>' + Tr('Identificador citado') + '</th></tr></thead><tbody>';
      for LHuerfana in LHuerfanas do
        LCuerpo := LCuerpo + '<tr><td><code>' + Esc(LHuerfana.Ruta) + '</code></td><td>' + IntToStr(LHuerfana.Linea) +
          '</td><td><code>' + Esc(LHuerfana.Identificador) + '</code></td></tr>';
      LCuerpo := LCuerpo + '</tbody></table></div>';
    end;
    AResponse.StatusCode := 200;
    AResponse.ContentType := TipoHtml;
    AResponse.Content := PaginaProyecto(LCuerpo);
    Exit;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := 'text/markdown; charset=utf-8';
  AResponse.SetCustomHeader('Content-Disposition', 'attachment; filename="arquitectura.md"');
  AResponse.Content := TDocumentacion.Markdown(LId);
end;

/// <summary>Rutinas sin usos de un zombi. Un proyecto no tiene rutinas: se muestra un guion.</summary>
function TextoRutinas(const AZombi: TZombi): string;
begin
  if AZombi.Proyecto then
    Result := '—'
  else
    Result := TrF('%d de %d', [AZombi.RutinasSinUsos, AZombi.Rutinas]);
end;

class procedure TControladorProyecto.Zombis(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LDias, I: Integer;
  LZombis: TArray<TZombi>;
  LCuerpo: string;
begin
  LDias := Dias(ARequest, DiasZombiPorDefecto);
  LZombis := TZombis.Lista(LDias, LimiteZombis);
  LCuerpo := '<h2>' + Tr('Archivos zombi') + '</h2><p class="meta">' + TrF('Archivos sin cambios desde hace más de %d días. ' +
    'Los .pas que no usa ningún test y tienen rutinas que nadie llama; los proyectos .dpr y .dpk, solo por su antigüedad. ' +
    'Son candidatos a revisar, no a borrar: algunas rutinas se llaman por RTTI o desde fuera del índice.', [LDias]) + '</p>' +
    '<form method="get" action="/zombis">' + Tr('Días sin cambios') + ' <input name="dias" value="' + IntToStr(LDias) +
    '" size="5"> <button type="submit">' + Tr('Ver') + '</button></form>';
  if Length(LZombis) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No hay archivos zombi con esos criterios.') + '</p>'
  else
  begin
    // Marcar archivos y revisarlos: el archivado se confirma en /zombis/archivar, como las carpetas gemelas.
    LCuerpo := LCuerpo + '<form method="post" action="/zombis/archivar"><table class="tabla"><thead><tr>' +
      '<th>' + Tr('Archivar') + '</th><th>' + Tr('Trabajo') + '</th><th>' + Tr('Archivo') + '</th><th>' +
      Tr('Días sin cambio') + '</th><th>' + Tr('Rutinas sin usos') + '</th></tr></thead><tbody>';
    for I := 0 to Integer(High(LZombis)) do
      LCuerpo := LCuerpo + '<tr><td><input type="checkbox" name="archivo" value="' + IntToStr(LZombis[I].Id) +
        '" aria-label="' + TrF('Archivar %s', [Esc(LZombis[I].Ruta)]) + '"></td><td>' + Esc(LZombis[I].Trabajo) +
        '</td><td><a href="/archivo/ver?id=' + IntToStr(LZombis[I].Id) + '"><code>' + Esc(LZombis[I].Ruta) +
        '</code></a></td><td>' + IntToStr(LZombis[I].DiasSinCambio) + '</td><td>' +
        TextoRutinas(LZombis[I]) + '</td></tr>';
    LCuerpo := LCuerpo + '</tbody></table><p class="resumen">' + Tr('Los archivos marcados se mueven a ' +
      '<code>_Archivados</code>, dentro de la raíz de su trabajo, con su misma ruta relativa. Se pueden devolver desde ' +
      '<a href="/archivados">Archivado</a>.') + '</p>' +
      '<button type="submit">' + Tr('Revisar archivos marcados') + '</button></form>';
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaProyecto(LCuerpo);
end;

/// <summary>Ids de archivo marcados en el formulario de /zombis; los que no son números positivos se descartan.</summary>
function IdsArchivo(ARequest: TWebRequest): TArray<Integer>;
var
  LTexto: string;
  LId: Integer;
  LLista: TArray<Integer>;
begin
  LLista := nil;
  for LTexto in ParametrosCuerpo(ARequest, 'archivo') do
  begin
    LId := StrToIntDef(LTexto, 0);
    if LId > 0 then
    begin
      SetLength(LLista, Length(LLista) + 1);
      LLista[High(LLista)] := LId;
    end;
  end;
  Result := LLista;
end;

class procedure TControladorProyecto.ZombisArchivar(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaProyecto(ContenidoZombisArchivar(ARequest));
end;

class function TControladorProyecto.ContenidoZombisArchivar(ARequest: TWebRequest): string;
var
  LIds: TArray<Integer>;
  LId: Integer;
  LPlanes: TArray<TPlanDeTrabajo>;
  LPlan: TPlanDeTrabajo;
  LMovimiento: TMovimientoArchivo;
  LEstado, LFilas, LOcultos, LCuerpo, LIncluidos, LNombre: string;
  LCuenta: Integer;
  LConGrupos: Boolean;
  LForzar: Boolean;
begin
  // Se viene de proyectos, de dependencias o de los zombis: cada uno tiene su vuelta.
  LCuerpo := '<p><a href="/zombis">' + Tr('← Volver a los archivos zombi') + '</a> · <a href="/proyectos">' +
    Tr('← Volver a proyectos') + '</a> · <a href="/dependencias">' + Tr('← Volver a dependencias') + '</a></p>';
  LIds := IdsArchivo(ARequest);
  if TBases.HayTrabajosActivos then
    LCuerpo := LCuerpo + '<p class="aviso">' + Tr('No se puede archivar mientras haya indexaciones o vaciados en curso.') +
      '</p>'
  else if Length(LIds) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No has marcado ningún archivo.') + '</p>'
  else
  begin
    // El plan se calcula siempre desde los ids: las rutas y la raíz salen de la base, nunca de la petición. Si los
    // archivos van juntos (un proyecto y sus unidades), lo que se va a la vez no se estorba; lo que se rechaza se
    // queda, y con él lo que usa. Es el mismo cálculo que la herramienta archivar_archivos del MCP.
    // con_grupos=1: los .groupproj que nombran a los proyectos van con ellos (los busca el servidor en el disco).
    LConGrupos := ParametroCuerpo(ARequest, 'con_grupos') = '1';
    LForzar := ParametroCuerpo(ARequest, 'forzar') = '1';
    LPlanes := TPlanArchivado.PlanificarIds(LIds, LConGrupos, LForzar);
    if ParametroCuerpo(ARequest, 'confirmar') <> '1' then
    begin
      LCuenta := 0;
      LFilas := '';
      for LPlan in LPlanes do
        for LMovimiento in LPlan.Movimientos do
        begin
          if LMovimiento.Motivo = '' then
          begin
            Inc(LCuenta);
            LEstado := Tr('se archivará');
          end
          else
            LEstado := TrF('no se puede: %s', [LMovimiento.Motivo]);
          LFilas := LFilas + '<tr><td><code>' + Esc(LMovimiento.Desde) + '</code></td><td><code>' +
            Esc(LMovimiento.Hacia) + '</code></td><td>' + Esc(LEstado) + '</td></tr>';
        end;
      LCuerpo := LCuerpo + '<h2>' + Tr('Archivos a archivar') + '</h2><table class="tabla"><thead><tr><th>' + Tr('Origen') +
        '</th><th>' + Tr('Destino') + '</th><th>' + Tr('Estado') + '</th></tr></thead><tbody>' + LFilas + '</tbody></table>';
      // Si se archiva un grupo, se dice qué proyectos incluye: los que no van en la lista se quedan sin su grupo.
      for LPlan in LPlanes do
        for LMovimiento in LPlan.Movimientos do
          if (LMovimiento.Motivo = '') and SameText(ExtractFileExt(LMovimiento.Desde), '.groupproj') then
          begin
            LIncluidos := '';
            for LNombre in TPlanArchivado.ProyectosDelGrupo(LMovimiento.Desde) do
              LIncluidos := LIncluidos + IfThen(LIncluidos = '', '', ', ') + LNombre;
            LCuerpo := LCuerpo + '<p class="aviso">' + TrF('El grupo <code>%s</code> incluye: %s. Los proyectos que no van ' +
              'en esta lista se quedan donde están, sin su grupo.', [Esc(ExtractFileName(LMovimiento.Desde)),
              Esc(LIncluidos)]) + '</p>';
          end;
      if LForzar then
        LCuerpo := LCuerpo + '<p class="aviso">' + Tr('Archivado forzado: se archivan también las unidades que usan otras, y ' +
          'esas quedan sin su proyecto o sin usar. Revisa la lista antes de confirmar.') + '</p>';
      if LCuenta > 0 then
      begin
        LOcultos := '';
        for LId in LIds do
          LOcultos := LOcultos + '<input type="hidden" name="archivo" value="' + IntToStr(LId) + '">';
        if LConGrupos then
          LOcultos := LOcultos + '<input type="hidden" name="con_grupos" value="1">';
        if LForzar then
          LOcultos := LOcultos + '<input type="hidden" name="forzar" value="1">';
        LCuerpo := LCuerpo + TPlantillas.AbrirFormulario('/zombis/archivar', '', '') + LOcultos +
          '<input type="hidden" name="confirmar" value="1"><button type="submit" class="peligro">' +
          TrF('Archivar %d archivo(s)', [LCuenta]) + '</button> <a href="/zombis">' + Tr('Cancelar') + '</a></form>' +
          '<p class="meta">' + Tr('Los complementos del proyecto (.dproj, .res...) o de una unidad (.dfm) van con ella. ' +
          'Todo queda anotado en _Archivados\movimientos.txt y se puede devolver con la herramienta ' +
          'desarchivar_archivos.') + '</p>';
      end
      else
        LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Ninguno de los archivos marcados se puede archivar.') + '</p>';
    end
    else
    begin
      // Confirmado: el plan se acaba de recalcular, así que lo que cambió desde la vista previa ya está contado.
      LFilas := '';
      for LPlan in LPlanes do
      begin
        try
          TPlanArchivado.AplicarPlan(LPlan);
        except
          on E: Exception do
          begin
            LFilas := LFilas + '<li>' + TrF('Se interrumpió: %s Revisa _Archivados\movimientos.txt para ver qué se llegó a ' +
              'mover.', [Esc(E.Message)]) + '</li>';
            Continue;
          end;
        end;
        for LMovimiento in LPlan.Movimientos do
          if LMovimiento.Motivo = '' then
            LFilas := LFilas + '<li>' + TrF('Archivado en <code>%s</code>', [Esc(LMovimiento.Hacia)]) + '</li>'
          else
            LFilas := LFilas + '<li>' + TrF('No archivado <code>%s</code>: %s', [Esc(LMovimiento.Desde),
              Esc(LMovimiento.Motivo)]) + '</li>';
      end;
      LCuerpo := LCuerpo + '<h2>' + Tr('Resultado') + '</h2><ul>' + LFilas + '</ul><p class="aviso">' + Tr('Vuelve a indexar ' +
        'el trabajo (Trabajos → Indexar) para quitar estos archivos del índice. Para deshacerlo, usa la herramienta ' +
        'desarchivar_archivos con las rutas originales.') + '</p>';
    end;
  end;
  Result := '<h2>' + Tr('Archivar archivos sin uso') + '</h2>' + LCuerpo;
end;

type
  /// <summary>Un trabajo visible con su raíz, para leer su registro de archivado.</summary>
  TTrabajoArchivado = record
    Id: Integer;
    Nombre: string;
    Raiz: string;
  end;

  /// <summary>Lo que se ha marcado para restaurar en un trabajo: las rutas originales, tal como están en su registro.</summary>
  TSeleccion = record
    Trabajo: TTrabajoArchivado;
    Origenes: TArray<string>;
  end;

function TrabajosVisibles: TArray<TTrabajoArchivado>;
var
  LTrabajos: TArray<TTrabajo>;
  I: Integer;
begin
  LTrabajos := TRepositorioTrabajos.ListarPorNombre(TFabricaConexiones.Conexion, True);
  SetLength(Result, Length(LTrabajos));
  for I := 0 to Integer(Length(LTrabajos)) - 1 do
  begin
    Result[I].Id := LTrabajos[I].Id;
    Result[I].Nombre := LTrabajos[I].Nombre;
    Result[I].Raiz := TRutas.Normalizar(LTrabajos[I].RutaRaiz);
  end;
end;

function TrabajoPorId(AId: Integer; out ATrabajo: TTrabajoArchivado): Boolean;
var
  LTrabajo: TTrabajoArchivado;
begin
  for LTrabajo in TrabajosVisibles do
    if LTrabajo.Id = AId then
    begin
      ATrabajo := LTrabajo;
      Exit(True);
    end;
  Result := False;
end;

class procedure TControladorProyecto.Archivados(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaProyecto(ContenidoArchivados);
end;

class function TControladorProyecto.ContenidoArchivados: string;
var
  LTrabajo: TTrabajoArchivado;
  LHistorial: TArray<TEntradaArchivado>;
  LEntrada: TEntradaArchivado;
  LUltima: TArray<TEntradaArchivado>;
  LCuerpo, LFilas, LEstado, LCasilla: string;
  LHay, LVigentes, I: Integer;
begin
  LCuerpo := '<h2>' + Tr('Archivado') + '</h2><p class="meta">' + Tr('Lo que se ha movido a <code>_Archivados</code> desde ' +
    'MiGuguel, según <code>_Archivados\movimientos.txt</code> de cada trabajo. Marca lo que quieras devolver a su sitio: ' +
    'antes de moverlo verás el plan completo, con sus complementos.') + '</p>';
  LHay := 0;
  for LTrabajo in TrabajosVisibles do
  begin
    LHistorial := TPlanArchivado.Historial(LTrabajo.Raiz);
    if Length(LHistorial) = 0 then
      Continue;
    Inc(LHay);
    LVigentes := 0;
    LFilas := '';
    // Lo último primero: es lo que suele interesar.
    for I := Integer(High(LHistorial)) downto 0 do
    begin
      LEntrada := LHistorial[I];
      if LEntrada.Vigente and LEntrada.Presente then
      begin
        Inc(LVigentes);
        LEstado := Tr('archivado');
        LCasilla := '<input type="checkbox" name="n" value="' + IntToStr(LTrabajo.Id) + ':' + IntToStr(LEntrada.Linea) +
          '" aria-label="' + TrF('Restaurar %s', [Esc(LEntrada.Origen)]) + '">';
      end
      else if LEntrada.Vigente then
      begin
        LEstado := Tr('archivado, pero ya no está en su destino');
        LCasilla := '';
      end
      else if LEntrada.Accion = 'restaurado' then
      begin
        LEstado := Tr('restaurado');
        LCasilla := '';
      end
      else
      begin
        LEstado := Tr('archivado (después se restauró)');
        LCasilla := '';
      end;
      LFilas := LFilas + '<tr><td>' + LCasilla + '</td><td>' + Esc(LEntrada.Fecha) + '</td><td>' + Esc(LEstado) +
        '</td><td><code>' + Esc(LEntrada.Origen) + '</code></td><td><code>' + Esc(LEntrada.Destino) + '</code></td></tr>';
    end;
    LCuerpo := LCuerpo + '<h3>' + Esc(LTrabajo.Nombre) + ' <span class="meta">' + TrF('(%d archivado(s) que se pueden ' +
      'restaurar)', [LVigentes]) + '</span></h3>';
    LUltima := TPlanArchivado.UltimaOperacion(LTrabajo.Raiz);
    if Length(LUltima) > 0 then
      LCuerpo := LCuerpo + '<form method="post" action="/archivados/restaurar" class="deshacer"><p>' +
        TrF('Última operación: %d archivo(s) archivados el %s.', [Length(LUltima), Esc(LUltima[0].Fecha)]) +
        ' <input type="hidden" name="ultima" value="' + IntToStr(LTrabajo.Id) +
        '"><button type="submit">' + Tr('Deshacer la última operación') + '</button></p></form>';
    LCuerpo := LCuerpo + '<form method="post" action="/archivados/restaurar">' +
      '<table class="tabla"><thead><tr><th>' + Tr('Restaurar') + '</th><th>' + Tr('Fecha') + '</th><th>' + Tr('Estado') +
      '</th><th>' + Tr('Origen') + '</th><th>' + Tr('Destino') + '</th></tr></thead><tbody>' + LFilas + '</tbody></table>';
    if LVigentes > 0 then
      LCuerpo := LCuerpo + '<button type="submit">' + Tr('Revisar lo marcado') + '</button>';
    LCuerpo := LCuerpo + '</form>';
  end;
  if LHay = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Todavía no se ha archivado nada desde MiGuguel.') + '</p>';
  Result := LCuerpo;
end;

class procedure TControladorProyecto.ArchivadosRestaurar(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaProyecto(ContenidoRestaurar(ARequest));
end;

class function TControladorProyecto.ContenidoRestaurar(ARequest: TWebRequest): string;
var
  LMarcas: TArray<string>;
  LMarca, LCuerpo, LFilas, LOcultos, LEstado: string;
  LPartes: TArray<string>;
  LTrabajoId, LLinea, I, LCuenta: Integer;
  LTrabajo: TTrabajoArchivado;
  LHistorial: TArray<TEntradaArchivado>;
  LEntrada: TEntradaArchivado;
  LSelecciones: TList<TSeleccion>;
  LSeleccion: TSeleccion;
  LMovimientos: TArray<TMovimientoArchivo>;
  LMovimiento: TMovimientoArchivo;
  LEncontrada, LConfirmado: Boolean;
begin
  LCuerpo := '<p><a href="/archivados">' + Tr('← Volver a lo archivado') + '</a></p>';
  LMarcas := ParametrosCuerpo(ARequest, 'n');
  // «Deshacer la última operación»: llega el id del trabajo, no rutas. Sus entradas salen del registro, y se tratan
  // como si se hubieran marcado una a una (así comparten la vista previa, la confirmación y las comprobaciones).
  if TryStrToInt(ParametroCuerpo(ARequest, 'ultima'), LTrabajoId) and TrabajoPorId(LTrabajoId, LTrabajo) then
    for LEntrada in TPlanArchivado.UltimaOperacion(LTrabajo.Raiz) do
    begin
      SetLength(LMarcas, Length(LMarcas) + 1);
      LMarcas[High(LMarcas)] := IntToStr(LTrabajo.Id) + ':' + IntToStr(LEntrada.Linea);
    end;
  LConfirmado := ParametroCuerpo(ARequest, 'confirmar') = '1';
  LSelecciones := TList<TSeleccion>.Create;
  try
    if TBases.HayTrabajosActivos then
      LCuerpo := LCuerpo + '<p class="aviso">' + Tr('No se puede restaurar mientras haya indexaciones o vaciados en curso.') +
        '</p>'
    else if Length(LMarcas) = 0 then
      LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No has marcado nada.') + '</p>'
    else
    begin
      // Cada marca es «trabajo:línea del registro». La ruta no viene de la petición: sale del registro del trabajo, y se
      // comprueba otra vez que la entrada sigue vigente y que su destino sigue en _Archivados.
      for LMarca in LMarcas do
      begin
        LPartes := LMarca.Split([':']);
        if (Length(LPartes) <> 2) or not TryStrToInt(LPartes[0], LTrabajoId) or not TryStrToInt(LPartes[1], LLinea) then
          Continue;
        if not TrabajoPorId(LTrabajoId, LTrabajo) then
          Continue;
        LHistorial := TPlanArchivado.Historial(LTrabajo.Raiz);
        LEncontrada := False;
        for LEntrada in LHistorial do
          if (LEntrada.Linea = LLinea) and LEntrada.Vigente and LEntrada.Presente and
            (TArchivado.Destino(LTrabajo.Raiz, LEntrada.Origen) <> '') then
          begin
            LEncontrada := True;
            Break;
          end;
        if not LEncontrada then
          Continue;
        // Se agrupa por trabajo.
        I := 0;
        while (I < LSelecciones.Count) and (LSelecciones[I].Trabajo.Id <> LTrabajo.Id) do
          Inc(I);
        if I = LSelecciones.Count then
        begin
          LSeleccion.Trabajo := LTrabajo;
          LSeleccion.Origenes := nil;
          LSelecciones.Add(LSeleccion);
        end;
        LSeleccion := LSelecciones[I];
        SetLength(LSeleccion.Origenes, Length(LSeleccion.Origenes) + 1);
        LSeleccion.Origenes[High(LSeleccion.Origenes)] := LEntrada.Origen;
        LSelecciones[I] := LSeleccion;
      end;

      if LSelecciones.Count = 0 then
        LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Nada de lo marcado se puede restaurar ya (cambió desde que viste la ' +
          'lista).') + '</p>'
      else if not LConfirmado then
      begin
        LCuenta := 0;
        LFilas := '';
        LOcultos := '';
        for LSeleccion in LSelecciones do
        begin
          LMovimientos := TPlanArchivado.PlanificarRestauracion(LSeleccion.Trabajo.Raiz, LSeleccion.Origenes);
          for LMovimiento in LMovimientos do
          begin
            if LMovimiento.Motivo = '' then
            begin
              Inc(LCuenta);
              LEstado := Tr('se restaurará');
            end
            else
              LEstado := TrF('no se puede: %s', [LMovimiento.Motivo]);
            LFilas := LFilas + '<tr><td><code>' + Esc(LMovimiento.Desde) + '</code></td><td><code>' +
              Esc(LMovimiento.Hacia) + '</code></td><td>' + Esc(LEstado) + '</td></tr>';
          end;
        end;
        for LMarca in LMarcas do
          LOcultos := LOcultos + '<input type="hidden" name="n" value="' + Esc(LMarca) + '">';
        LCuerpo := LCuerpo + '<h2>' + Tr('Archivos a restaurar') + '</h2><table class="tabla"><thead><tr><th>' +
          Tr('Ahora está en') + '</th><th>' + Tr('Vuelve a') + '</th><th>' + Tr('Estado') + '</th></tr></thead><tbody>' +
          LFilas + '</tbody></table>';
        if LCuenta > 0 then
          LCuerpo := LCuerpo + '<form method="post" action="/archivados/restaurar">' + LOcultos +
            '<input type="hidden" name="confirmar" value="1"><button type="submit">' + TrF('Restaurar %d archivo(s)', [LCuenta]) +
            '</button> <a href="/archivados">' + Tr('Cancelar') + '</a></form>' +
            '<p class="meta">' + Tr('No se sobrescribe nada: si en la ruta original ya hay un archivo, ese no se restaura. ' +
            'Después, vuelve a indexar el trabajo para que el índice los recupere.') + '</p>'
        else
          LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Ninguno de los archivos marcados se puede restaurar.') + '</p>';
      end
      else
      begin
        LFilas := '';
        for LSeleccion in LSelecciones do
        begin
          LMovimientos := TPlanArchivado.PlanificarRestauracion(LSeleccion.Trabajo.Raiz, LSeleccion.Origenes);
          try
            TPlanArchivado.Aplicar(LSeleccion.Trabajo.Raiz, 'restaurado', LMovimientos);
          except
            on E: Exception do
              LFilas := LFilas + '<li>' + TrF('Se interrumpió: %s', [Esc(E.Message)]) + '</li>';
          end;
          for LMovimiento in LMovimientos do
            if LMovimiento.Motivo = '' then
              LFilas := LFilas + '<li>' + TrF('Restaurado en <code>%s</code>', [Esc(LMovimiento.Hacia)]) + '</li>'
            else
              LFilas := LFilas + '<li>' + TrF('No restaurado <code>%s</code>: %s', [Esc(LMovimiento.Desde),
                Esc(LMovimiento.Motivo)]) + '</li>';
        end;
        LCuerpo := LCuerpo + '<h2>' + Tr('Resultado') + '</h2><ul>' + LFilas + '</ul><p class="aviso">' + Tr('Vuelve a ' +
          'indexar el trabajo (Trabajos → Indexar) para que el índice recupere estos archivos.') + '</p>';
      end;
    end;
  finally
    LSelecciones.Free;
  end;
  Result := LCuerpo;
end;

end.
