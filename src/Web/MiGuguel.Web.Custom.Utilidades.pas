// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Custom.Utilidades;

// Utilidades de los proyectos custom: indexar una carpeta, ver los trabajos y el estado de la indexación. Se registra
// sola en el enrutador mínimo (TRegistroRutas). La indexación va en segundo plano, por el gestor del arranque.

interface

uses
  Web.HTTPApp,
  MiGuguel.Web.Rutas;

function DefinicionesUtilidades: TArray<TDefinicionRuta>;
function DespacharUtilidades(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse): Boolean;

implementation

uses
  System.NetEncoding,
  System.IOUtils,
  System.Math,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Web.Custom.Arranque,
  MiGuguel.Web.Custom.Pagina,
  MiGuguel.Web.Parametros;

procedure Redirigir(AResponse: TWebResponse; const AAviso: string);
begin
  AResponse.StatusCode := 303;
  AResponse.SetCustomHeader('Location', '/utilidades?aviso=' + TNetEncoding.URL.Encode(AAviso));
end;

/// <summary>Texto en español para el estado que guarda el trabajo.</summary>
function EtiquetaEstado(const AEstado: string): string;
begin
  if AEstado = 'terminado' then
    Result := 'Terminado'
  else if AEstado = 'ejecutando' then
    Result := 'Indexando'
  else if AEstado = 'en_cola' then
    Result := 'En cola'
  else if AEstado = 'pausado' then
    Result := 'Pausado'
  else if AEstado = 'cancelado' then
    Result := 'Cancelado'
  else if AEstado = 'interrumpido' then
    Result := 'Interrumpido'
  else if AEstado = 'error' then
    Result := 'Error'
  else if AEstado = 'inactivo' then
    Result := 'Sin indexar'
  else
    Result := AEstado;
end;

/// <summary>Clase de la insignia según el estado: ok, en-curso, error o neutra.</summary>
function ClaseEstado(const AEstado: string): string;
begin
  if AEstado = 'terminado' then
    Result := 'ok'
  else if (AEstado = 'ejecutando') or (AEstado = 'en_cola') then
    Result := 'en-curso'
  else if (AEstado = 'error') or (AEstado = 'interrumpido') then
    Result := 'error'
  else
    Result := 'neutra';
end;

function BarraProgreso(AProgreso: Integer): string;
var
  LPorcentaje: Integer;
begin
  LPorcentaje := EnsureRange(AProgreso, 0, 100);
  Result := '<div class="barra-progreso" role="img" aria-label="Progreso ' + IntToStr(LPorcentaje) + ' %">' +
    '<span class="pista"><span class="relleno" style="width:' + IntToStr(LPorcentaje) + '%"></span></span>' +
    '<small>' + IntToStr(LPorcentaje) + ' %</small></div>';
end;

procedure PaginaUtilidades(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LCuerpo, LAviso: string;
  LTrabajos: TArray<TTrabajo>;
  LTrabajo: TTrabajo;
  LEnMarcha, LTerminados: Integer;
begin
  LCuerpo := '';
  LAviso := ParametroConsulta(ARequest, 'aviso');
  if LAviso <> '' then
    LCuerpo := LCuerpo + '<p class="aviso-minimo">' + EscaparHtml(LAviso) + '</p>';

  TFabricaConexiones.BloquearLectura;
  try
    LTrabajos := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;

  LEnMarcha := 0;
  LTerminados := 0;
  for LTrabajo in LTrabajos do
  begin
    if TArranqueCustom.Gestor.EstaActivo(LTrabajo.Id) then
      Inc(LEnMarcha);
    if LTrabajo.Estado = 'terminado' then
      Inc(LTerminados);
  end;

  LCuerpo := LCuerpo + '<div class="kpis-minimos">' +
    '<div class="kpi-minimo"><b>' + IntToStr(Length(LTrabajos)) + '</b><span>trabajos</span></div>' +
    '<div class="kpi-minimo"><b>' + IntToStr(LTerminados) + '</b><span>indexados por completo</span></div>' +
    '<div class="kpi-minimo"><b>' + IntToStr(LEnMarcha) + '</b><span>en marcha ahora</span></div>' +
    '</div>';

  LCuerpo := LCuerpo + '<section class="panel-minimo"><h2>Indexar una carpeta</h2>' +
    '<form class="formulario-minimo" method="post" action="/utilidades/indexar">' +
    '<label>Nombre del trabajo<input type="text" name="nombre" required maxlength="60" placeholder="mi-proyecto"></label>' +
    '<label>Carpeta<input type="text" name="ruta" required placeholder="C:\mi\proyecto"></label>' +
    '<button class="boton-minimo" type="submit">Indexar</button></form>' +
    '<p class="ayuda">Se indexan los archivos .pas, .dfm, .dpr y .dpk. Sin resúmenes ni embeddings. ' +
    'La indexación sigue en segundo plano: actualiza la página para ver el progreso.</p></section>';

  LCuerpo := LCuerpo + '<section class="panel-minimo"><h2>Trabajos y estado</h2>';
  if Length(LTrabajos) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio-minimo">Todavía no hay trabajos. Indexa una carpeta arriba para empezar.</p>'
  else
  begin
    LCuerpo := LCuerpo + '<div class="tabla-envoltura-minima"><table class="tabla-minima"><thead><tr>' +
      '<th>Nombre</th><th>Carpeta</th><th>Estado</th><th>Progreso</th><th>En marcha</th></tr></thead><tbody>';
    for LTrabajo in LTrabajos do
      LCuerpo := LCuerpo + '<tr><td>' + EscaparHtml(LTrabajo.Nombre) + '</td><td><code>' +
        EscaparHtml(LTrabajo.RutaRaiz) + '</code></td><td>' +
        Insignia(EtiquetaEstado(LTrabajo.Estado), ClaseEstado(LTrabajo.Estado)) + '</td><td>' +
        BarraProgreso(LTrabajo.Progreso) + '</td><td>' +
        Insignia(IfThen(TArranqueCustom.Gestor.EstaActivo(LTrabajo.Id), 'Sí', 'No'),
          IfThen(TArranqueCustom.Gestor.EstaActivo(LTrabajo.Id), 'en-curso', 'neutra')) + '</td></tr>';
    LCuerpo := LCuerpo + '</tbody></table></div>';
  end;
  LCuerpo := LCuerpo + '</section>';

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaMinima('Utilidades', LCuerpo, '/utilidades');
end;

procedure IndexarCarpeta(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LNombre, LRuta: string;
  LId: Integer;
begin
  LNombre := Trim(ParametroCuerpo(ARequest, 'nombre'));
  LRuta := Trim(ParametroCuerpo(ARequest, 'ruta'));
  if LNombre = '' then
  begin
    Redirigir(AResponse, 'Pon un nombre para el trabajo.');
    Exit;
  end;
  if not TDirectory.Exists(LRuta) then
  begin
    Redirigir(AResponse, 'La carpeta no existe: ' + LRuta);
    Exit;
  end;
  try
    TFabricaConexiones.Bloquear;
    try
      // Código Pascal y sus proyectos y formularios; sin resúmenes ni embeddings (el proyecto custom no tiene semántica).
      LId := TRepositorioTrabajos.Crear(TFabricaConexiones.Conexion, LNombre, LRuta, ['pas', 'dfm', 'dpr', 'dpk'], [],
        2097152, False, False, True, False, False);
    finally
      TFabricaConexiones.Desbloquear;
    end;
    TArranqueCustom.Gestor.Encolar(LId);
    Redirigir(AResponse, 'Indexando «' + LNombre + '». Actualiza la página para ver el progreso.');
  except
    on E: Exception do
      Redirigir(AResponse, 'No se pudo indexar: ' + E.Message);
  end;
end;

function DefinicionesUtilidades: TArray<TDefinicionRuta>;
begin
  Result := [
    Definir('GET', '/utilidades', rwUtilidades),
    Definir('POST', '/utilidades/indexar', rwUtilidadesIndexar)
  ];
end;

function DespacharUtilidades(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse): Boolean;
begin
  Result := True;
  case ARuta of
    rwUtilidades: PaginaUtilidades(ARequest, AResponse);
    rwUtilidadesIndexar: IndexarCarpeta(ARequest, AResponse);
  else
    Result := False;
  end;
end;

initialization
  TRegistroRutas.Registrar(DefinicionesUtilidades, DespacharUtilidades);

end.
