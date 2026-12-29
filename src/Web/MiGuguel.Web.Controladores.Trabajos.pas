// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Trabajos;

interface

uses
  System.Classes,
  Web.HTTPApp,
  MiGuguel.Datos.Trabajos;

type
  TAccionTrabajo = (atIndexar, atPausar, atReanudar, atCancelar, atVaciar, atPararVaciado, atEliminar, atRegenerar,
    atSoloLectura, atPermitirCambios);

  /// <summary>Datos de una fila de la lista (plantilla parciales\trabajo_fila.html).</summary>
  TVistaTrabajo = class(TComponent)
  strict private
    FId: Integer;
    FNombre: string;
    FRutaRaiz: string;
    FEstado: string;
    FEstadoTexto: string;
    FUltimoError: string;
    FAcciones: string;
    FProgreso: Integer;
    FArchivosProcesados: Integer;
    FArchivosTotales: Integer;
    FUnidad: string;
    FClase: string;
  published
    property Id: Integer read FId write FId;
    property Nombre: string read FNombre write FNombre;
    property RutaRaiz: string read FRutaRaiz write FRutaRaiz;
    property Estado: string read FEstado write FEstado;
    property EstadoTexto: string read FEstadoTexto write FEstadoTexto;
    property UltimoError: string read FUltimoError write FUltimoError;
    property Acciones: string read FAcciones write FAcciones;
    property Progreso: Integer read FProgreso write FProgreso;
    property ArchivosProcesados: Integer read FArchivosProcesados write FArchivosProcesados;
    property ArchivosTotales: Integer read FArchivosTotales write FArchivosTotales;
    /// <summary>Texto que va detrás del contador: vacío para archivos, ' fragmentos' en la fase de embeddings.</summary>
    property Unidad: string read FUnidad write FUnidad;
    /// <summary>
    /// Clases de la fila: «oculta» si el trabajo no sale en las búsquedas y «sin-resumenes» si no tiene ninguno guardado. Las
    /// casillas «Ver solo visibles» y «Ver solo con resúmenes» esconden esas filas.
    /// </summary>
    property Clase: string read FClase write FClase;
  end;

  /// <summary>Datos del formulario de trabajo (plantilla parciales\formulario_trabajo.html).</summary>
  TFormularioTrabajo = class(TComponent)
  strict private
    FAccion: string;
    FNombre: string;
    FRutaRaiz: string;
    FExtensiones: string;
    FExclusiones: string;
    FTamanoMB: string;
    FEmbeddings: string;
    FResumenes: string;
    FEntidades: string;
    FVigilar: string;
    FVisible: string;
    FTipoCodigo: string;
    FTipoParcelas: string;
    FTipoDeshabilitado: string;
  published
    property Accion: string read FAccion write FAccion;
    /// <summary>' selected' si el tipo es código; vacío si no.</summary>
    property TipoCodigo: string read FTipoCodigo write FTipoCodigo;
    /// <summary>' selected' si el tipo es parcelas; vacío si no.</summary>
    property TipoParcelas: string read FTipoParcelas write FTipoParcelas;
    /// <summary>' disabled' al editar (el tipo no cambia después); vacío al crear.</summary>
    property TipoDeshabilitado: string read FTipoDeshabilitado write FTipoDeshabilitado;
    property Nombre: string read FNombre write FNombre;
    property RutaRaiz: string read FRutaRaiz write FRutaRaiz;
    property Extensiones: string read FExtensiones write FExtensiones;
    property Exclusiones: string read FExclusiones write FExclusiones;
    property TamanoMB: string read FTamanoMB write FTamanoMB;
    /// <summary>' checked' si la casilla de embeddings va marcada; vacío si no.</summary>
    property Embeddings: string read FEmbeddings write FEmbeddings;
    /// <summary>' checked' si la casilla de resúmenes va marcada; vacío si no.</summary>
    property Resumenes: string read FResumenes write FResumenes;
    /// <summary>' checked' si la casilla de entidades va marcada; vacío si no.</summary>
    property Entidades: string read FEntidades write FEntidades;
    property Vigilar: string read FVigilar write FVigilar;
    /// <summary>' checked' si la casilla de visibilidad va marcada; vacío si no.</summary>
    property Visible: string read FVisible write FVisible;
  end;

  /// <summary>
  /// Panel de trabajos. Las respuestas de la lista llevan el polling (cada segundo) solo
  /// mientras hay trabajos activos; sin activos, la lista deja de refrescarse sola.
  /// </summary>
  TControladorTrabajos = class sealed
  strict private
    class function EstadoTexto(const AEstado: string): string; static;
    /// <summary>La celda de acciones: una fila con los botones, que hacen algo, y otra con los enlaces a sus páginas.</summary>
    class function AccionesDe(const ATrabajo: TTrabajo): string; static;
    /// <summary>
    /// True si la petición escribe sobre un trabajo de solo lectura. El trabajo sale del id de la ruta (/trabajos/ID/...),
    /// o de los parámetros trabajo. Sin trabajo, False.
    /// </summary>
  public
    class function SoloLecturaPeticion(ARequest: TWebRequest): Boolean; static;
  private
    class function RenderizarLista(const AAviso: string): string; static;
    class procedure RespuestaLista(AResponse: TWebResponse; const AAviso: string); static;
    class procedure RespuestaError(AResponse: TWebResponse; const AMensaje: string); static;
  public
    class procedure Pagina(AResponse: TWebResponse); static;
    class procedure Lista(AResponse: TWebResponse); static;
    /// <summary>GET /trabajos/informe?id=N: informe HTML autocontenido de un trabajo, para descargar y compartir.</summary>
    class procedure InformeHtml(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /trabajos/pausar-todos: pausa todos los trabajos activos y vuelve a la lista.</summary>
    class procedure PausarTodos(AResponse: TWebResponse); static;
    /// <summary>POST /trabajos/reanudar-todos: reanuda los trabajos pausados y vuelve a la lista.</summary>
    class procedure ReanudarTodos(AResponse: TWebResponse); static;
    class procedure Formulario(AResponse: TWebResponse; AId: Integer); static;
    /// <summary>Crea (AId = 0) o actualiza un trabajo con los campos del formulario.</summary>
    class procedure Guardar(ARequest: TWebRequest; AResponse: TWebResponse; AId: Integer); static;
    class procedure Ejecutar(AResponse: TWebResponse; AId: Integer; AAccion: TAccionTrabajo); static;
    /// <summary>Descarga la configuración de los trabajos como miguguel-trabajos.json (GET /trabajos/exportar).</summary>
    class procedure Exportar(AResponse: TWebResponse); static;
    /// <summary>Importa los trabajos del campo «datos» del formulario y responde con el informe (POST /trabajos/importar).</summary>
    class procedure Importar(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Generics.Collections,
  System.StrUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Errores,
  MiGuguel.Datos.Fases,
  MiGuguel.Datos.Resumenes,
  MiGuguel.Datos.TrabajosJson,
  MiGuguel.Datos.Vaciado,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Listas,
  MiGuguel.Nucleo.Modulos,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MegaBytes = 1024 * 1024;
  AtributosAccion = ' hx-target="#lista-trabajos" hx-swap="outerHTML"';
  /// <summary>Tamaño máximo del cuerpo de una importación (caracteres recibidos).</summary>
  MaximoCuerpoImportacion = 1024 * 1024;

/// <summary>
/// Marca el selector de tipo del formulario. Las opciones y el HTML van en la plantilla: WebStencils escapa el texto
/// de las variables, así que aquí solo se pasan atributos sueltos. Al editar el selector va deshabilitado, porque el
/// tipo no cambia después (el navegador no envía un campo deshabilitado y Guardar lo ignora al editar).
/// </summary>
procedure AsignarTipo(AFormulario: TFormularioTrabajo; const ATipo: string; AEditable: Boolean);
begin
  if ATipo = TipoTrabajoParcelas then
  begin
    AFormulario.TipoCodigo := '';
    AFormulario.TipoParcelas := ' selected';
  end
  else
  begin
    AFormulario.TipoCodigo := ' selected';
    AFormulario.TipoParcelas := '';
  end;
  if AEditable then
    AFormulario.TipoDeshabilitado := ''
  else
    AFormulario.TipoDeshabilitado := ' disabled';
end;

class function TControladorTrabajos.EstadoTexto(const AEstado: string): string;
begin
  if AEstado = EstadoEnCola then Result := Tr('En cola')
  else if AEstado = EstadoEjecutando then Result := Tr('Ejecutando')
  else if AEstado = EstadoPausado then Result := Tr('Pausado')
  else if AEstado = EstadoCancelado then Result := Tr('Cancelado')
  else if AEstado = EstadoTerminado then Result := Tr('Terminado')
  else if AEstado = EstadoInterrumpido then Result := Tr('Interrumpido')
  else if AEstado = EstadoError then Result := Tr('Error')
  else Result := Tr('Inactivo');
end;

class function TControladorTrabajos.SoloLecturaPeticion(ARequest: TWebRequest): Boolean;
var
  LRuta, LSegmento: string;
  LId: Integer;
  LTrabajo: TTrabajo;
begin
  Result := False;
  LId := 0;
  LRuta := ARequest.PathInfo;
  if StartsStr('/trabajos/', LRuta) then
  begin
    LSegmento := Copy(LRuta, Length('/trabajos/') + 1, MaxInt);
    if Pos('/', LSegmento) > 0 then
      LSegmento := Copy(LSegmento, 1, Pos('/', LSegmento) - 1);
    LId := StrToIntDef(LSegmento, 0);
  end;
  if LId = 0 then
    LId := StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0);
  if LId = 0 then
    LId := StrToIntDef(ParametroCuerpo(ARequest, 'trabajo'), 0);
  if LId <= 0 then
    Exit;
  TFabricaConexiones.BloquearLectura;
  try
    LTrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, LId);
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
  Result := LTrabajo.SoloLectura;
end;

class function TControladorTrabajos.AccionesDe(const ATrabajo: TTrabajo): string;
var
  LRuta, LEnlaces, LSoloLectura: string;
begin
  LRuta := '/trabajos/' + IntToStr(ATrabajo.Id);
  if ATrabajo.SoloLectura then
    LSoloLectura := Format('<button hx-post="%s/solo-lectura?valor=0"%s>%s</button>',
      [LRuta, AtributosAccion, Tr('Permitir cambios')])
  else
    LSoloLectura := Format('<button hx-post="%s/solo-lectura?valor=1"%s>%s</button>',
      [LRuta, AtributosAccion, Tr('Solo lectura')]);
  if ATrabajo.Fase = FaseVaciando then
    // Mientras se vacía solo se puede parar: el progreso va en la misma fila.
    Result := Format('<button class="peligro" hx-post="%s/parar-vaciado"%s>%s</button>',
      [LRuta, AtributosAccion, Tr('Parar vaciado')]) + LSoloLectura
  else if ATrabajo.Estado = EstadoEnCola then
    Result := Format('<button hx-post="%s/cancelar"%s>%s</button>', [LRuta, AtributosAccion, Tr('Cancelar')]) + LSoloLectura
  else if ATrabajo.Estado = EstadoEjecutando then
    Result := Format('<button hx-post="%s/pausar"%s>%s</button>', [LRuta, AtributosAccion, Tr('Pausar')]) +
      Format('<button hx-post="%s/cancelar"%s>%s</button>', [LRuta, AtributosAccion, Tr('Cancelar')]) + LSoloLectura
  else if ATrabajo.Estado = EstadoPausado then
    Result := Format('<button hx-post="%s/reanudar"%s>%s</button>', [LRuta, AtributosAccion, Tr('Reanudar')]) +
      Format('<button hx-post="%s/cancelar"%s>%s</button>', [LRuta, AtributosAccion, Tr('Cancelar')]) + LSoloLectura
  else
    Result :=
      Format('<button hx-post="%s/indexar"%s>%s</button>', [LRuta, AtributosAccion,
        IfThen(ATrabajo.FechaFin <> '', Tr('Reindexar'), Tr('Indexar'))]) +
      Format('<button hx-get="%s/editar" hx-target="#formulario" hx-swap="innerHTML">%s</button>', [LRuta, Tr('Editar')]) +
      Format('<button hx-post="%s/regenerar"%s>%s</button>', [LRuta, AtributosAccion, Tr('Regenerar embeddings')]) +
      LSoloLectura +
      Format('<button hx-post="%s/vaciar" hx-confirm="%s"%s>%s</button>',
        [LRuta, Tr('¿Vaciar el índice de este trabajo?'), AtributosAccion, Tr('Vaciar')]) +
      Format('<button class="peligro" hx-post="%s/eliminar" hx-confirm="%s"%s>%s</button>',
        [LRuta, Tr('¿Eliminar el trabajo y su índice?'), AtributosAccion, Tr('Eliminar')]);
  LEnlaces := Format('<a href="/trabajos/progreso?id=%d">%s</a>', [ATrabajo.Id, Tr('Detalle')]);
  // Enlaces normales (no htmx). Un trabajo de parcelas no tiene código: su enlace lleva a los duplicados.
  if ATrabajo.Tipo = TipoTrabajoParcelas then
  begin
    if TModulos.Disponible('calidad', TAplicacion.Configuracion.Modulos) then
      LEnlaces := LEnlaces + Format('<a href="/parcelas?trabajo=%d">%s</a>', [ATrabajo.Id, Tr('Duplicados')]);
  end
  else if TModulos.Disponible('documentacion', TAplicacion.Configuracion.Modulos) then
    LEnlaces := LEnlaces + Format('<a href="/documentacion?trabajo=%d">%s</a>', [ATrabajo.Id, Tr('Documentación')]);
  if (ATrabajo.Tipo <> TipoTrabajoParcelas) and TModulos.Disponible('calidad', TAplicacion.Configuracion.Modulos) then
    LEnlaces := LEnlaces + Format('<a href="/mantenimiento?trabajo=%d">%s</a>', [ATrabajo.Id, Tr('Mantenimiento')]) +
      Format('<a href="/registrar-agentes?trabajo=%d">%s</a>', [ATrabajo.Id, Tr('Registrar agentes')]);
  LEnlaces := LEnlaces + Format('<a href="/trabajos/informe.pdf?id=%d">%s</a>', [ATrabajo.Id, Tr('Informe PDF')]);
  Result := '<div class="acciones-trabajo">' + Result + '</div><div class="enlaces-trabajo">' + LEnlaces + '</div>';
end;

class function TControladorTrabajos.RenderizarLista(const AAviso: string): string;
var
  LTrabajos: TArray<TTrabajo>;
  LTrabajo: TTrabajo;
  LVista: TVistaTrabajo;
  LSalida: TStringBuilder;
  LActivos: Boolean;
  LConResumenes: TArray<Integer>;
  LIndice: Integer;
begin
  LTrabajos := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
  LConResumenes := TRepositorioResumenes.TrabajosConResumenes;
  LActivos := Assigned(TAplicacion.Gestor) and TAplicacion.Gestor.HayActivos;
  // Un vaciado en curso también necesita sondeo para actualizar la barra.
  for LTrabajo in LTrabajos do
    if LTrabajo.Fase = FaseVaciando then
      LActivos := True;

  LSalida := TStringBuilder.Create;
  try
    LSalida.Append('<div id="lista-trabajos" hx-target="this" hx-swap="outerHTML"');
    if LActivos then
      LSalida.Append(' hx-get="/trabajos/lista" hx-trigger="every 1s"');
    LSalida.Append('>');

    if AAviso <> '' then
      LSalida.Append('<p class="aviso">' + TPlantillas.Escapar(AAviso) + '</p>');

    if Length(LTrabajos) = 0 then
      LSalida.Append('<p class="vacio">' + Tr('No hay trabajos. Crea uno con «Nuevo trabajo».') + '</p>')
    else
    begin
      // El envoltorio deja desplazar la tabla si la ventana es estrecha; las columnas tienen un ancho mínimo (app.css).
      LSalida.Append('<div class="tabla-envoltura"><table class="tabla trabajos"><thead><tr><th>' + Tr('Trabajo') +
        '</th><th>' + Tr('Estado') + '</th><th>' + Tr('Progreso') + '</th><th>' + Tr('Archivos') + '</th><th>' +
        Tr('Último error') + '</th><th></th></tr></thead><tbody>');
      for LTrabajo in LTrabajos do
      begin
        LVista := TVistaTrabajo.Create(nil);
        try
          LVista.Id := LTrabajo.Id;
          LVista.Clase := IfThen(LTrabajo.Visible, '', 'oculta');
          if not TArray.BinarySearch<Integer>(LConResumenes, LTrabajo.Id, LIndice) then
            LVista.Clase := Trim(LVista.Clase + ' sin-resumenes');
          LVista.Nombre := TPlantillas.Escapar(LTrabajo.Nombre);
          LVista.RutaRaiz := TPlantillas.Escapar(LTrabajo.RutaRaiz);
          LVista.Estado := LTrabajo.Estado;
          if (LTrabajo.Estado = EstadoEjecutando) and (LTrabajo.Fase = FaseResumenes) then
            LVista.EstadoTexto := Tr('Resumiendo unidades')
          else if (LTrabajo.Estado = EstadoEjecutando) and (LTrabajo.Fase = FaseEmbeddings) then
            LVista.EstadoTexto := Tr('Generando embeddings')
          else
            LVista.EstadoTexto := EstadoTexto(LTrabajo.Estado);
          if LTrabajo.Vigilar then
            LVista.EstadoTexto := LVista.EstadoTexto + ' · ' + Tr('vigilada');
          if not LTrabajo.Visible then
            LVista.EstadoTexto := LVista.EstadoTexto + ' · ' + Tr('oculta en búsquedas');
          LVista.UltimoError := TPlantillas.Escapar(LTrabajo.UltimoError);
          // El detalle (fases, progreso y tiempos) es común a todos los trabajos; los botones dependen del estado.
          LVista.Acciones := AccionesDe(LTrabajo);
          if LTrabajo.Fase = FaseVaciando then
          begin
            LVista.EstadoTexto := Tr('Vaciando');
            if LTrabajo.ArchivosTotales > 0 then
              LVista.Progreso := LTrabajo.ArchivosProcesados * 100 div LTrabajo.ArchivosTotales
            else
              LVista.Progreso := 100;
            LVista.ArchivosProcesados := LTrabajo.ArchivosProcesados;
            LVista.ArchivosTotales := LTrabajo.ArchivosTotales;
            LVista.Unidad := ' ' + Tr('archivos');
          end
          else if (LTrabajo.Fase = FaseEmbeddings) or (LTrabajo.Fase = FaseResumenes) then
          begin
            // Durante los embeddings, la barra y el contador muestran fragmentos, no archivos.
            LVista.ArchivosProcesados := LTrabajo.EmbeddingsProcesados;
            LVista.ArchivosTotales := LTrabajo.EmbeddingsTotales;
            LVista.Unidad := ' ' + IfThen(LTrabajo.Fase = FaseResumenes, Tr('unidades'), Tr('fragmentos'));
            if LTrabajo.EmbeddingsTotales > 0 then
              LVista.Progreso := LTrabajo.EmbeddingsProcesados * 100 div LTrabajo.EmbeddingsTotales
            else
              LVista.Progreso := 0;
          end
          else
          begin
            LVista.Progreso := LTrabajo.Progreso;
            LVista.ArchivosProcesados := LTrabajo.ArchivosProcesados;
            LVista.ArchivosTotales := LTrabajo.ArchivosTotales;
            LVista.Unidad := '';
          end;
          // El HTML de las acciones es nuestro: va sin pasar por la plantilla, que escaparía las etiquetas.
          LSalida.Append(TPlantillas.Renderizar('parciales\trabajo_fila.html', 'Trabajo', LVista) + LVista.Acciones + '</td></tr>');
        finally
          LVista.Free;
        end;
      end;
      LSalida.Append('</tbody></table></div>');
      // Escondido salvo que las casillas de la página dejen la tabla sin filas (app.css).
      LSalida.Append('<p class="vacio sin-filas">' + Tr('Ningún trabajo cumple lo que has marcado arriba.') + '</p>');
    end;

    LSalida.Append('</div>');
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

class procedure TControladorTrabajos.RespuestaLista(AResponse: TWebResponse; const AAviso: string);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := RenderizarLista(AAviso);
end;

class procedure TControladorTrabajos.RespuestaError(AResponse: TWebResponse; const AMensaje: string);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := '<div class="error">' + TPlantillas.Escapar(AMensaje) + '</div>';
end;

class procedure TControladorTrabajos.Pagina(AResponse: TWebResponse);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('trabajos.html');
end;

class procedure TControladorTrabajos.Lista(AResponse: TWebResponse);
begin
  RespuestaLista(AResponse, '');
end;

/// <summary>Duración de una fase en texto, o vacío si no ha terminado.</summary>
function DuracionFase(const AFase: TFaseTrabajo): string;
begin
  if (AFase.Inicio > 0) and (AFase.Fin > 0) then
    Result := FormatFloat('0.0', (AFase.Fin - AFase.Inicio) * 86400) + ' s'
  else
    Result := '';
end;

class procedure TControladorTrabajos.InformeHtml(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
  LTrabajo: TTrabajo;
  LFases: TArray<TFaseTrabajo>;
  LErrores: TArray<TErrorRegistrado>;
  LFase: TFaseTrabajo;
  LError: TErrorRegistrado;
  LFilas, LCuerpo: string;
  LEncontrado: Boolean;
begin
  LId := StrToIntDef(ParametroConsulta(ARequest, 'id'), 0);
  LEncontrado := True;
  // Solo lee: por la conexión de lectura, así el detalle no espera al indexador.
  TFabricaConexiones.BloquearLectura;
  try
    try
      LTrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, LId);
    except
      on ETrabajoInvalido do
        LEncontrado := False;
    end;
    if LEncontrado then
    begin
      LFases := TFasesTrabajo.Listar(TFabricaConexiones.Conexion, LId);
      LErrores := TErrores.Listar('', LId, 20);
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;

  if not LEncontrado then
  begin
    AResponse.StatusCode := 404;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := Tr('Ese trabajo no existe.');
    Exit;
  end;

  LFilas := '';
  for LFase in LFases do
    LFilas := LFilas + '<tr><td>' + TPlantillas.Escapar(LFase.Fase) + '</td><td>' + TPlantillas.Escapar(LFase.Estado) +
      '</td><td>' + IntToStr(LFase.Procesados) + ' / ' + IntToStr(LFase.Total) + '</td><td>' +
      TPlantillas.Escapar(DuracionFase(LFase)) + '</td></tr>';
  LCuerpo := '<h2>' + Tr('Fases') + '</h2><table><thead><tr><th>' + Tr('Fase') + '</th><th>' + Tr('Estado') +
    '</th><th>' + Tr('Procesados') + '</th><th>' + Tr('Duración') + '</th></tr></thead><tbody>' + LFilas + '</tbody></table>';

  LFilas := '';
  for LError in LErrores do
    LFilas := LFilas + '<tr><td>' + TPlantillas.Escapar(LError.Fecha) + '</td><td>' +
      TPlantillas.Escapar(LError.Origen) + '</td><td>' + TPlantillas.Escapar(LError.Ruta) + '</td><td>' +
      TPlantillas.Escapar(LError.Mensaje) + '</td></tr>';
  if LFilas = '' then
    LCuerpo := LCuerpo + '<h2>' + Tr('Errores recientes') + '</h2><p>' + Tr('Ninguno registrado.') + '</p>'
  else
    LCuerpo := LCuerpo + '<h2>' + Tr('Errores recientes') + '</h2><table><thead><tr><th>' + Tr('Fecha') + '</th><th>' +
      Tr('Origen') + '</th><th>' + Tr('Ruta') + '</th><th>' + Tr('Mensaje') + '</th></tr></thead><tbody>' + LFilas +
      '</tbody></table>';

  // Documento autocontenido: estilos en línea, sin scripts ni recursos externos.
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.SetCustomHeader('Content-Disposition', 'attachment; filename="informe-trabajo-' + IntToStr(LId) + '.html"');
  AResponse.Content :=
    '<!doctype html><html lang="' + TIdioma.Actual + '"><head><meta charset="utf-8"><title>' +
    TrF('Informe: %s', [TPlantillas.Escapar(LTrabajo.Nombre)]) + '</title><style>' +
    'body{font-family:system-ui,sans-serif;margin:2rem;color:#111;max-width:60rem}' +
    'table{border-collapse:collapse;width:100%;margin:.5rem 0 1.5rem}' +
    'th,td{border:1px solid #d1d5db;padding:.35rem .5rem;text-align:left;vertical-align:top;font-size:.9rem}' +
    'th{background:#f3f4f6}code{font-size:.85rem}</style></head><body>' +
    '<h1>' + TrF('Informe del trabajo «%s»', [TPlantillas.Escapar(LTrabajo.Nombre)]) + '</h1>' +
    '<p><strong>' + Tr('Carpeta:') + '</strong> <code>' + TPlantillas.Escapar(LTrabajo.RutaRaiz) + '</code><br>' +
    '<strong>' + Tr('Tipo:') + '</strong> ' + TPlantillas.Escapar(LTrabajo.Tipo) + '<br>' +
    '<strong>' + Tr('Estado:') + '</strong> ' + TPlantillas.Escapar(LTrabajo.Estado) + '<br>' +
    '<strong>' + Tr('Último error:') + '</strong> ' + TPlantillas.Escapar(LTrabajo.UltimoError) + '</p>' +
    LCuerpo +
    '<p style="color:#6b7280;font-size:.8rem">' + TrF('Generado el %s por MiGuguel. Instantánea de solo lectura.',
    [FormatDateTime('yyyy-mm-dd hh:nn', Now)]) + '</p></body></html>';
end;

class procedure TControladorTrabajos.PausarTodos(AResponse: TWebResponse);
begin
  if TAplicacion.Gestor <> nil then
    TAplicacion.Gestor.PausarTodos;
  AResponse.StatusCode := 303;
  AResponse.SetCustomHeader('Location', '/trabajos');
end;

class procedure TControladorTrabajos.ReanudarTodos(AResponse: TWebResponse);
begin
  if TAplicacion.Gestor <> nil then
    TAplicacion.Gestor.ReanudarTodos;
  AResponse.StatusCode := 303;
  AResponse.SetCustomHeader('Location', '/trabajos');
end;

class procedure TControladorTrabajos.Formulario(AResponse: TWebResponse; AId: Integer);
var
  LFormulario: TFormularioTrabajo;
  LTrabajo: TTrabajo;
begin
  LFormulario := TFormularioTrabajo.Create(nil);
  try
    if AId = 0 then
    begin
      LFormulario.Accion := '/trabajos';
      LFormulario.Extensiones := 'pas,dfm,dpr,dpk';
      LFormulario.Exclusiones := TListas.Unir(TAplicacion.Configuracion.ExclusionesPorDefecto);
      LFormulario.TamanoMB := IntToStr(TAplicacion.Configuracion.TamanoMaximoMB);
      LFormulario.Embeddings := ' checked';
      // Optativo al crear: los resúmenes y ultraresúmenes llevan tiempo y se piden a propósito.
      LFormulario.Resumenes := '';
      LFormulario.Entidades := ' checked';
      LFormulario.Visible := ' checked';
      AsignarTipo(LFormulario, TipoTrabajoCodigo, True);
    end
    else
    begin
      try
        LTrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, AId);
      except
        on E: ETrabajoInvalido do
        begin
          RespuestaLista(AResponse, E.Message);
          Exit;
        end;
      end;
      if EsEstadoActivo(LTrabajo.Estado) then
      begin
        RespuestaLista(AResponse, Tr('Un trabajo activo no se puede editar. Pausa o cancela antes.'));
        Exit;
      end;
      LFormulario.Accion := '/trabajos/' + IntToStr(AId) + '/guardar';
      LFormulario.Nombre := TPlantillas.Escapar(LTrabajo.Nombre);
      LFormulario.RutaRaiz := TPlantillas.Escapar(LTrabajo.RutaRaiz);
      LFormulario.Extensiones := TPlantillas.Escapar(TListas.Unir(LTrabajo.Extensiones));
      LFormulario.Exclusiones := TPlantillas.Escapar(TListas.Unir(LTrabajo.Exclusiones));
      LFormulario.TamanoMB := IntToStr(LTrabajo.TamanoMax div MegaBytes);
      if LTrabajo.GenerarEmbeddings then
        LFormulario.Embeddings := ' checked'
      else
        LFormulario.Embeddings := '';
      if LTrabajo.GenerarResumenes then
        LFormulario.Resumenes := ' checked'
      else
        LFormulario.Resumenes := '';
      if LTrabajo.ExtraerEntidades then
        LFormulario.Entidades := ' checked'
      else
        LFormulario.Entidades := '';
      if LTrabajo.Vigilar then
        LFormulario.Vigilar := ' checked'
      else
        LFormulario.Vigilar := '';
      if LTrabajo.Visible then
        LFormulario.Visible := ' checked'
      else
        LFormulario.Visible := '';
      AsignarTipo(LFormulario, LTrabajo.Tipo, False);
    end;

    AResponse.StatusCode := 200;
    AResponse.ContentType := TipoHtml;
    AResponse.Content := TPlantillas.Renderizar('parciales\formulario_trabajo.html', 'Formulario', LFormulario);
  finally
    LFormulario.Free;
  end;
end;

class procedure TControladorTrabajos.Guardar(ARequest: TWebRequest; AResponse: TWebResponse; AId: Integer);
var
  LNombre, LRaiz, LExtensiones, LExclusiones, LTamanoTexto: string;
  LTamanoMB: Integer;
  LGenerarEmbeddings, LGenerarResumenes, LExtraerEntidades, LVigilar, LVisible, LEsParcelas: Boolean;
  LTrabajo: TTrabajo;
  LId: Integer;
begin
  LNombre := ParametroCuerpo(ARequest, 'nombre').Trim;
  LRaiz := ParametroCuerpo(ARequest, 'raiz').Trim;
  LExtensiones := ParametroCuerpo(ARequest, 'extensiones');
  LExclusiones := ParametroCuerpo(ARequest, 'exclusiones');
  LTamanoTexto := ParametroCuerpo(ARequest, 'tamano');
  // Una casilla desmarcada no envía nada: solo '1' cuenta como activada.
  LGenerarEmbeddings := ParametroCuerpo(ARequest, 'embeddings') = '1';
  // Las fases con modelo se eligen por trabajo: una casilla desmarcada no envía nada.
  LGenerarResumenes := ParametroCuerpo(ARequest, 'resumenes') = '1';
  LExtraerEntidades := ParametroCuerpo(ARequest, 'entidades') = '1';
  LVigilar := ParametroCuerpo(ARequest, 'vigilar') = '1';
  // Una casilla desmarcada no envía nada: solo '1' cuenta como visible.
  LVisible := ParametroCuerpo(ARequest, 'visible') = '1';
  // El tipo se elige al crear el trabajo y no cambia después. Un trabajo de parcelas no usa las fases de modelo.
  LEsParcelas := (AId = 0) and (ParametroCuerpo(ARequest, 'tipo') = TipoTrabajoParcelas);

  if LNombre = '' then
  begin
    RespuestaError(AResponse, Tr('El nombre es obligatorio.'));
    Exit;
  end;
  LTamanoMB := StrToIntDef(LTamanoTexto, 0);
  if (LTamanoMB < 1) or (LTamanoMB > 1024) then
  begin
    RespuestaError(AResponse, Tr('El tamaño máximo debe estar entre 1 y 1024 MB.'));
    Exit;
  end;

  LTrabajo.Id := AId;
  LTrabajo.Nombre := LNombre;
  LTrabajo.RutaRaiz := LRaiz;
  LTrabajo.Extensiones := TListas.Partir(LExtensiones);
  if Length(LTrabajo.Extensiones) = 0 then
    LTrabajo.Extensiones := ['pas'];
  LTrabajo.Exclusiones := TListas.Partir(LExclusiones);
  LTrabajo.TamanoMax := Int64(LTamanoMB) * MegaBytes;
  LTrabajo.GenerarEmbeddings := LGenerarEmbeddings and not LEsParcelas;
  LTrabajo.GenerarResumenes := LGenerarResumenes and not LEsParcelas;
  LTrabajo.ExtraerEntidades := LExtraerEntidades and not LEsParcelas;
  LTrabajo.Vigilar := LVigilar;
  LTrabajo.Visible := LVisible;

  try
    if AId = 0 then
    begin
      LId := TRepositorioTrabajos.Crear(TFabricaConexiones.Conexion, LNombre, LRaiz,
        LTrabajo.Extensiones, LTrabajo.Exclusiones, LTrabajo.TamanoMax, LTrabajo.GenerarEmbeddings,
        LTrabajo.Vigilar, LTrabajo.Visible,
        LTrabajo.GenerarResumenes, LTrabajo.ExtraerEntidades);
      if LEsParcelas then
        TRepositorioTrabajos.FijarTipo(TFabricaConexiones.Conexion, LId, TipoTrabajoParcelas);
    end
    else
    begin
      if TAplicacion.Gestor.EstaActivo(AId) then
        raise ETrabajoInvalido.Create(Tr('Un trabajo activo no se puede editar. Pausa o cancela antes.'));
      TRepositorioTrabajos.Actualizar(TFabricaConexiones.Conexion, LTrabajo);
    end;
    // Arranca o para el vigilante de esta carpeta según la casilla.
    if Assigned(TAplicacion.Vigilancia) then
      TAplicacion.Vigilancia.Sincronizar(TFabricaConexiones.Conexion);
  except
    on E: Exception do
    begin
      RespuestaError(AResponse, E.Message);
      Exit;
    end;
  end;

  // Éxito: htmx recarga la página de trabajos para mostrar el nuevo estado.
  AResponse.SetCustomHeader('HX-Redirect', '/trabajos');
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := '';
end;

class procedure TControladorTrabajos.Ejecutar(AResponse: TWebResponse; AId: Integer; AAccion: TAccionTrabajo);
var
  LConexion: TFDConnection;
  LAviso: string;
begin
  LAviso := '';
  try
    LConexion := TFabricaConexiones.Conexion;
    case AAccion of
      atIndexar:
        begin
          if TVaciados.Activo(AId) then
            raise ETrabajoInvalido.Create(Tr('Este trabajo se está vaciando. Para antes de indexarlo.'));
          TAplicacion.Gestor.Encolar(AId);
        end;
      atPausar: TAplicacion.Gestor.Pausar(AId);
      atReanudar: TAplicacion.Gestor.Reanudar(AId);
      atCancelar: TAplicacion.Gestor.Cancelar(AId);
      atVaciar:
        begin
          if TAplicacion.Gestor.EstaActivo(AId) then
            raise ETrabajoInvalido.Create(Tr('Un trabajo activo no se puede vaciar. Cancélalo antes.'));
          // En segundo plano, por lotes: la lista muestra el progreso y el botón Parar.
          TVaciados.Iniciar(LConexion, AId);
        end;
      atPararVaciado:
        TVaciados.Parar(AId);
      atRegenerar:
        begin
          if TAplicacion.Gestor.EstaActivo(AId) then
            raise ETrabajoInvalido.Create(Tr('Un trabajo activo no se puede regenerar. Cancélalo antes.'));
          if not TAplicacion.Configuracion.SemanticaActiva then
            raise ETrabajoInvalido.Create(Tr('La búsqueda semántica está desactivada: no hay nada que regenerar.'));
          // Borra los vectores del modelo actual y reindexa: el indexado genera los que faltan.
          TRepositorioTrabajos.BorrarEmbeddings(LConexion, AId, TAplicacion.Configuracion.OllamaModelo);
          TAplicacion.Gestor.Encolar(AId);
        end;
      atSoloLectura:
        TRepositorioTrabajos.FijarSoloLectura(LConexion, AId, True);
      atPermitirCambios:
        TRepositorioTrabajos.FijarSoloLectura(LConexion, AId, False);
      atEliminar:
        begin
          if TAplicacion.Gestor.EstaActivo(AId) then
            raise ETrabajoInvalido.Create(Tr('Un trabajo activo no se puede eliminar. Cancélalo antes.'));
          TRepositorioTrabajos.Eliminar(LConexion, AId);
          if Assigned(TAplicacion.Vigilancia) then
            TAplicacion.Vigilancia.Sincronizar(LConexion);
        end;
    end;
  except
    on E: Exception do
      LAviso := E.Message;
  end;
  RespuestaLista(AResponse, LAviso);
end;

class procedure TControladorTrabajos.Exportar(AResponse: TWebResponse);
begin
  // Solo configuración: sin estado, progreso, ids ni errores (ver TrabajosAJson).
  AResponse.StatusCode := 200;
  AResponse.ContentType := 'application/json; charset=utf-8';
  AResponse.SetCustomHeader('Content-Disposition', 'attachment; filename="miguguel-trabajos.json"');
  AResponse.Content := TrabajosAJson(TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion));
end;

class procedure TControladorTrabajos.Importar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTexto: string;
  LInforme: TInformeImportacion;
  LResultado: TResultadoImportacion;
  LSalida: TStringBuilder;
begin
  if Integer(Length(ARequest.Content)) > MaximoCuerpoImportacion then
  begin
    RespuestaError(AResponse, Tr('El archivo supera el límite de 1 MB. Divídelo en varios o revísalo.'));
    Exit;
  end;
  LTexto := ParametroCuerpo(ARequest, 'datos');
  if LTexto.Trim = '' then
  begin
    RespuestaError(AResponse, Tr('No hay ningún JSON que importar. Pégalo o carga un archivo.'));
    Exit;
  end;

  LInforme := ImportarTrabajosJson(TFabricaConexiones.Conexion, LTexto);
  if LInforme.ErrorGeneral <> '' then
  begin
    RespuestaError(AResponse, TrF('No se ha importado nada. %s', [LInforme.ErrorGeneral]));
    Exit;
  end;
  if Integer(Length(LInforme.Importados)) + Integer(Length(LInforme.Omitidos)) = 0 then
  begin
    RespuestaError(AResponse, Tr('El archivo no contiene ningún trabajo.'));
    Exit;
  end;

  // Igual que al guardar: el vigilante se pone al día con los trabajos nuevos.
  if (Integer(Length(LInforme.Importados)) > 0) and Assigned(TAplicacion.Vigilancia) then
    TAplicacion.Vigilancia.Sincronizar(TFabricaConexiones.Conexion);

  LSalida := TStringBuilder.Create;
  try
    LSalida.Append('<div class="informe-importacion">');
    LSalida.Append('<p><strong>' + TrF('%d importados, %d omitidos.',
      [Integer(Length(LInforme.Importados)), Integer(Length(LInforme.Omitidos))]) + '</strong></p>');
    if Integer(Length(LInforme.Importados)) > 0 then
    begin
      LSalida.Append('<h3>' + Tr('Importados') + '</h3><ul class="importados">');
      for LResultado in LInforme.Importados do
        LSalida.Append('<li>' + TPlantillas.Escapar(LResultado.Nombre) + '</li>');
      LSalida.Append('</ul>');
    end;
    if Integer(Length(LInforme.Omitidos)) > 0 then
    begin
      LSalida.Append('<h3>' + Tr('Omitidos') + '</h3><ul class="omitidos">');
      for LResultado in LInforme.Omitidos do
        LSalida.Append('<li><strong>' + TPlantillas.Escapar(LResultado.Nombre) + '</strong>: ' +
          TPlantillas.Escapar(LResultado.Motivo) + '</li>');
      LSalida.Append('</ul>');
    end;
    // Hay trabajos nuevos: la lista se recarga sola al mostrar el informe.
    if Integer(Length(LInforme.Importados)) > 0 then
      LSalida.Append('<div hx-get="/trabajos/lista" hx-target="#lista-trabajos" hx-swap="outerHTML" ' +
        'hx-trigger="load"></div>');
    LSalida.Append('</div>');

    AResponse.StatusCode := 200;
    AResponse.ContentType := TipoHtml;
    AResponse.Content := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

end.
