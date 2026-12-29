// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.IdeEditor;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Lo que la extensión de Delphi pide de una línea, una rutina o el proyecto entero, en JSON. Con las mismas condiciones que
  /// TControladorIde, y tampoco va por MCP.
  /// </summary>
  TControladorIdeEditor = class sealed
  public
    /// <summary>GET /ide/marcas?ruta=R: las líneas que hay que marcar en el margen.</summary>
    class procedure Marcas(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>GET /ide/linea?ruta=R&amp;linea=N&amp;texto=T: por qué está así. T es la línea del editor, que puede no estar guardada.</summary>
    class procedure Linea(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>GET /ide/revision?ruta=R: lo que hay sin commit en su repositorio.</summary>
    class procedure Revision(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Llamadas(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Ejemplos(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>GET /ide/error?texto=T: un mensaje del compilador.</summary>
    class procedure Error(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>
    /// POST /ide/pruebas (ruta): ejecuta las pruebas que nombran la unidad. Con el mismo permiso que pruebas_de
    /// (ComprobacionTrabajos). Responde ya; el resultado se pide en /ide/pruebas/estado.
    /// </summary>
    class procedure Pruebas(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure PruebasEstado(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>
    /// POST /ide/explicar (ruta, linea, texto): la rutina, explicada por el modelo de chat, solo si está en este ordenador o en
    /// la red de la persona. Responde ya; la explicación se pide en /ide/explicar/estado.
    /// </summary>
    class procedure Explicar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure ExplicarEstado(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.AsistenteConfig,
  MiGuguel.Nucleo.Comprobaciones,
  MiGuguel.Nucleo.DireccionLocal,
  MiGuguel.Nucleo.Git,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.ResultadosPendientes,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Semantica.Interfaces,
  MiGuguel.Semantica.Prompts,
  MiGuguel.Busqueda.EditorIde,
  MiGuguel.Busqueda.FichaIde,
  MiGuguel.Busqueda.Lectura,
  MiGuguel.Busqueda.PruebasDe,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Web.Controladores.Ide,
  MiGuguel.Web.Parametros;

const
  MarcaExplicar = 'ide_explicar';
  MaxTextoError = 2000;
  MaxLogPruebas = 5 * 1024 * 1024;

procedure Dar(AResponse: TWebResponse; ABien: Boolean; const AJson, AError: string);
begin
  if ABien then
    ResponderIde(AResponse, 200, AJson)
  else
    FalloIde(AResponse, 404, AError);
end;

function RutaDe(ARequest: TWebRequest): string;
begin
  Result := Trim(ParametroConsulta(ARequest, 'ruta'));
end;

function LineaDe(ARequest: TWebRequest): Integer;
begin
  Result := StrToIntDef(ParametroConsulta(ARequest, 'linea'), 0);
end;

class procedure TControladorIdeEditor.Marcas(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LJson: string;
begin
  if PermitidoIde(ARequest, AResponse) then
    Dar(AResponse, TEditorIde.Marcas(RutaDe(ARequest), LJson), LJson, Tr('Este archivo no está en ningún trabajo de MiGuguel.'));
end;

class procedure TControladorIdeEditor.Linea(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LJson, LError: string;
  LBien: Boolean;
begin
  if not PermitidoIde(ARequest, AResponse) then
    Exit;
  LBien := TEditorIde.PorQue(RutaDe(ARequest), LineaDe(ARequest), ParametroConsulta(ARequest, 'texto'), LJson, LError);
  Dar(AResponse, LBien, LJson, LError);
end;

class procedure TControladorIdeEditor.Revision(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LJson, LError: string;
  LBien: Boolean;
begin
  if not PermitidoIde(ARequest, AResponse) then
    Exit;
  LBien := TEditorIde.Revision(RutaDe(ARequest), LJson, LError);
  Dar(AResponse, LBien, LJson, LError);
end;

class procedure TControladorIdeEditor.Llamadas(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LJson, LError: string;
  LBien: Boolean;
begin
  if not PermitidoIde(ARequest, AResponse) then
    Exit;
  LBien := TEditorIde.Llamadas(RutaDe(ARequest), LineaDe(ARequest), ParametroConsulta(ARequest, 'texto'), LJson, LError);
  Dar(AResponse, LBien, LJson, LError);
end;

class procedure TControladorIdeEditor.Ejemplos(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LJson, LError: string;
  LBien: Boolean;
begin
  if not PermitidoIde(ARequest, AResponse) then
    Exit;
  LBien := TEditorIde.Ejemplos(ParametroConsulta(ARequest, 'nombre'), RutaDe(ARequest), LJson, LError);
  Dar(AResponse, LBien, LJson, LError);
end;

class procedure TControladorIdeEditor.Error(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LJson, LError: string;
  LBien: Boolean;
begin
  if not PermitidoIde(ARequest, AResponse) then
    Exit;
  LBien := TEditorIde.Error(Copy(Trim(ParametroConsulta(ARequest, 'texto')), 1, MaxTextoError), LJson, LError);
  Dar(AResponse, LBien, LJson, LError);
end;

function TrabajoDe(ATrabajoId: Integer; out ATrabajo: TTrabajo): Boolean;
begin
  TFabricaConexiones.BloquearLectura;
  try
    ATrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, ATrabajoId);
    Result := ATrabajo.Id = ATrabajoId;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

function CarpetaLogs: string;
begin
  Result := TPath.Combine(TPath.Combine(TAplicacion.RutaBase, 'datos'), 'comprobaciones');
end;

class procedure TControladorIdeEditor.Pruebas(ARequest: TWebRequest; AResponse: TWebResponse);
const
  MinutosMax = 10;
var
  LArchivo: TArchivoIndexado;
  LTrabajoId: Integer;
  LNombre, LCarpeta, LEjecutable, LFiltro, LId, LMotivo: string;
  LTrabajo: TTrabajo;
  LEncontrado: TArchivoDePruebas;
  LFixtures: TArray<TFixturePrueba>;
begin
  if not PermitidoIde(ARequest, AResponse) then
    Exit;
  if not TFichasIde.Localizar(Trim(ParametroCuerpo(ARequest, 'ruta')), LArchivo, LTrabajoId, LNombre) or
    not TrabajoDe(LTrabajoId, LTrabajo) then
  begin
    FalloIde(AResponse, 404, Tr('Este archivo no está en ningún trabajo de MiGuguel.'));
    Exit;
  end;
  if TAplicacion.Configuracion.SoloLectura then
  begin
    FalloIde(AResponse, 403, Tr('Servidor en modo solo lectura (clave SoloLectura): no se ejecutan las pruebas.'));
    Exit;
  end;
  if not TAplicacion.Configuracion.TrabajoAutorizadoParaComprobar(LTrabajo.Nombre) then
  begin
    FalloIde(AResponse, 403, TrF('Falta tu permiso para ejecutar programas de «%s»: pon su nombre en ComprobacionTrabajos, en ' +
      'Estado, y reinicia el servidor.', [LTrabajo.Nombre]));
    Exit;
  end;
  LCarpeta := TPath.Combine(LTrabajo.RutaRaiz, 'tests');
  LFixtures := nil;
  for LEncontrado in TPruebasDe.Buscar(LCarpeta, ChangeFileExt(ExtractFileName(LArchivo.Ruta), '')) do
    LFixtures := LFixtures + LEncontrado.Fixtures;
  LFiltro := TPruebasDe.Filtro(LFixtures);
  LEjecutable := TPruebasDe.Ejecutable(LCarpeta);
  if LFiltro = '' then
    FalloIde(AResponse, 404, TrF('Ninguna prueba de «%s» nombra esta unidad.', [LCarpeta]))
  else if LEjecutable = '' then
    FalloIde(AResponse, 404, TrF('No hay ningún *Tests.exe en %s: compila antes las pruebas.', [LCarpeta]))
  else if not TComprobaciones.IniciarScript(LTrabajo.Nombre, LTrabajo.RutaRaiz, CarpetaLogs, 'delphi', 'pruebas_de',
    LEjecutable, 'ejecutable', '--run:' + LFiltro + ' -b', False, MinutosMax, 0, LId, LMotivo) then
    FalloIde(AResponse, 409, TrF('No se ejecutan: %s', [LMotivo]))
  else
    ResponderIde(AResponse, 200, TEditorIde.EnMarcha(TrF('Pruebas de %s', [ExtractFileName(LArchivo.Ruta)]), Tr('En marcha…'),
      '/ide/pruebas/estado?id=' + LId + '&ruta=' + TFichasIde.Codificar(LArchivo.Ruta)));
end;

/// <summary>Dónde está una prueba «Unidad.Clase.Metodo(datos)».</summary>
function SitioDePrueba(ATrabajoId: Integer; const ANombre: string; out ARutina: TRutinaRef): Boolean;
var
  LPartes: TArray<string>;
  LUnidad: string;
  LUna: TRutinaRef;
  LTotal: Integer;
begin
  Result := False;
  LPartes := ANombre.Split(['('])[0].Split(['.']);
  LTotal := Integer(Length(LPartes));
  if LTotal < 3 then
    Exit;
  LUnidad := string.Join('.', Copy(LPartes, 0, LTotal - 2));
  for LUna in TLectura.Rutinas(ATrabajoId, LPartes[LTotal - 1]) do
    if SameText(ChangeFileExt(ExtractFileName(LUna.Ruta), ''), LUnidad) and
      (not Result or (LUna.LineaFin - LUna.LineaInicio > ARutina.LineaFin - ARutina.LineaInicio)) then
    begin
      ARutina := LUna;
      Result := True;
    end;
end;

function SalidaDe(const ARutaLog: string): string;
begin
  Result := '';
  try
    if TFile.Exists(ARutaLog) and (TFile.GetSize(ARutaLog) <= MaxLogPruebas) then
      Result := TGit.Texto(TFile.ReadAllBytes(ARutaLog));
  except
    // El log es un detalle: sin él queda el recuento.
    on EInOutError do
      Result := '';
    on EFOpenError do
      Result := '';
  end;
end;

class procedure TControladorIdeEditor.PruebasEstado(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LArchivo: TArchivoIndexado;
  LTrabajoId: Integer;
  LNombre, LId, LSubtitulo, LTitulo, LLinea: string;
  LInfo: TInfoComprobacion;
  LTrabajo: TTrabajo;
  LSalida: TArmadorFicha;
  LFallidas: TArray<TPruebaFallida>;
  LFallida: TPruebaFallida;
  LSitio: TRutinaRef;
begin
  if not PermitidoIde(ARequest, AResponse) then
    Exit;
  LId := ParametroConsulta(ARequest, 'id');
  if not TFichasIde.Localizar(RutaDe(ARequest), LArchivo, LTrabajoId, LNombre) or not TrabajoDe(LTrabajoId, LTrabajo) or
    not TComprobaciones.IdValido(LId) or not TComprobaciones.Estado(LId, LInfo) or not SameText(LInfo.Trabajo, LTrabajo.Nombre) then
  begin
    FalloIde(AResponse, 404, Tr('Esas pruebas ya no están: vuelve a lanzarlas.'));
    Exit;
  end;
  LTitulo := TrF('Pruebas de %s', [ExtractFileName(LArchivo.Ruta)]);
  if LInfo.Estado = ecEnMarcha then
  begin
    LSubtitulo := TrF('En marcha desde hace %s', [TComprobaciones.TextoDuracion(LInfo.DuracionSeg)]);
    if LInfo.Ahora <> '' then
      LSubtitulo := LSubtitulo + ' · ' + LInfo.Ahora;
    ResponderIde(AResponse, 200, TEditorIde.EnMarcha(LTitulo, LSubtitulo, '/ide/pruebas/estado?id=' + LId + '&ruta=' +
      TFichasIde.Codificar(LArchivo.Ruta)));
    Exit;
  end;
  LSubtitulo := TComprobaciones.NombreEstado(LInfo.Estado);
  if LInfo.PruebasEncontradas >= 0 then
    LSubtitulo := LSubtitulo + ' · ' + TrF('%d pruebas, %d fallan', [LInfo.PruebasEncontradas, LInfo.PruebasFalladas]);
  LSalida := TArmadorFicha.Create(LTitulo, LSubtitulo, '');
  try
    LFallidas := TEditorIde.Fallidas(SalidaDe(LInfo.RutaLog));
    if Length(LFallidas) > 0 then
      LSalida.Grupo(Tr('Las que fallan (doble clic para ir)'));
    for LFallida in LFallidas do
    begin
      if SitioDePrueba(LTrabajoId, LFallida.Nombre, LSitio) then
        LSalida.Poner(LFallida.Nombre, '', LSitio.Ruta, LSitio.LineaInicio)
      else
        LSalida.Poner(LFallida.Nombre, '');
      if LFallida.Mensaje <> '' then
        LSalida.Poner('    ' + LFallida.Mensaje, '');
    end;
    if (LInfo.Estado <> ecOk) and (Length(LFallidas) = 0) then
    begin
      LSalida.Grupo(Tr('Lo último que dijo'));
      if LInfo.Detalle <> '' then
        LSalida.Poner(LInfo.Detalle, '');
      for LLinea in LInfo.Cola.Replace(#13, '').Split([#10]) do
        if Trim(LLinea) <> '' then
          LSalida.Poner(LLinea, '');
    end;
    if Length(TPruebasDe.MasNuevosQueElEjecutable(TPruebasDe.Ejecutable(TPath.Combine(LTrabajo.RutaRaiz, 'tests')),
      [LArchivo.Ruta])) > 0 then
    begin
      LSalida.Grupo(Tr('Ojo'));
      LSalida.Poner(Tr('Has cambiado la unidad después de compilar las pruebas: este resultado es de antes de tu cambio.'), '');
    end;
    ResponderIde(AResponse, 200, LSalida.Json);
  finally
    LSalida.Free;
  end;
end;

/// <summary>Por qué no se puede explicar aquí, o vacío. Lo que importa es que el código no salga de la red de la persona.</summary>
function MotivoSinModelo: string;
begin
  Result := '';
  if not TAplicacion.Configuracion.SemanticaActiva then
    Result := Tr('Falta activar la IA local: pon SemanticaActiva=1 en Estado.')
  else if (TAplicacion.ProveedorChat = nil) or (TAplicacion.ModeloChat = '') then
    Result := Tr('Falta un modelo de chat: elige uno en Estado (OllamaModeloChat).')
  else if not TDireccionLocal.EsDeCasa(TAplicacion.UrlChat) or TAsistenteConfig.EsDeNube(TAplicacion.ModeloChat) then
    Result := Tr('El modelo de chat elegido no está en tu red, y esta función no manda tu código fuera.');
end;

class procedure TControladorIdeEditor.Explicar(ARequest: TWebRequest; AResponse: TWebResponse);
const
  MaxCodigo = 6000;
var
  LNombre, LCodigo, LError, LTitulo, LModelo, LPrompt: string;
  LChat: IProveedorChat;
  LId: Integer;
begin
  if not PermitidoIde(ARequest, AResponse) then
    Exit;
  LError := MotivoSinModelo;
  if LError <> '' then
  begin
    FalloIde(AResponse, 409, LError);
    Exit;
  end;
  if not TEditorIde.Rutina(Trim(ParametroCuerpo(ARequest, 'ruta')), StrToIntDef(ParametroCuerpo(ARequest, 'linea'), 0),
    ParametroCuerpo(ARequest, 'texto'), LNombre, LCodigo, LError) then
  begin
    FalloIde(AResponse, 404, LError);
    Exit;
  end;
  if Length(LCodigo) > MaxCodigo then
    LCodigo := Copy(LCodigo, 1, MaxCodigo) + sLineBreak + '… (rutina cortada: es más larga de lo que se manda al modelo)';
  LCodigo := 'Rutina ' + LNombre + sLineBreak + sLineBreak + LCodigo;
  LTitulo := TrF('Qué hace %s', [LNombre]);
  // El proveedor que se acaba de comprobar es el que se usa, aunque alguien lo cambie mientras tanto.
  LChat := TAplicacion.ProveedorChat;
  LModelo := TAplicacion.ModeloChat;
  LPrompt := TCatalogoPrompts.Texto(TCatalogoPrompts.ExplicarRutina);
  LId := TResultadosPendientes.Registrar(MarcaExplicar);
  TThread.CreateAnonymousThread(TIdioma.ConElActual(
    procedure
    var
      LSalida: TArmadorFicha;
      LTexto, LSubtitulo: string;
    begin
      LSubtitulo := TrF('Lo dice %s, sin salir de tu red: compáralo con el código', [LModelo]);
      try
        LTexto := LChat.Responder(LPrompt, LCodigo);
      except
        on E: Exception do
        begin
          LSubtitulo := Tr('El modelo no ha respondido');
          LTexto := E.Message;
        end;
      end;
      LSalida := TArmadorFicha.Create(LTitulo, LSubtitulo, '');
      try
        LSalida.Cuerpo(Trim(LTexto));
        TResultadosPendientes.Completar(LId, LSalida.Json);
      finally
        LSalida.Free;
      end;
    end)).Start;
  ResponderIde(AResponse, 200, TEditorIde.EnMarcha(LTitulo, TrF('Preguntando a %s…', [LModelo]), '/ide/explicar/estado?id=' +
    IntToStr(LId)));
end;

class procedure TControladorIdeEditor.ExplicarEstado(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId, LSegundos: Integer;
  LMarca, LJson: string;
  LEstado: TEstadoPendiente;
begin
  if not PermitidoIde(ARequest, AResponse) then
    Exit;
  LId := StrToIntDef(ParametroConsulta(ARequest, 'id'), 0);
  LEstado := TResultadosPendientes.Consultar(LId, LMarca, LJson, LSegundos, MarcaExplicar);
  case LEstado of
    epTerminado:
      ResponderIde(AResponse, 200, LJson);
    epEnMarcha:
      ResponderIde(AResponse, 200, TEditorIde.EnMarcha(Tr('Explicando la rutina'), TrF('Pensando desde hace %s',
        [TComprobaciones.TextoDuracion(LSegundos)]), '/ide/explicar/estado?id=' + IntToStr(LId)));
  else
    FalloIde(AResponse, 404, Tr('Esa explicación ya no está: vuelve a pedirla.'));
  end;
end;

end.
