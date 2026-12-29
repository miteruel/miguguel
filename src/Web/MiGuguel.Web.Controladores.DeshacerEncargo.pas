// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.DeshacerEncargo;

interface

uses
  Web.HTTPApp,
  MiGuguel.Datos.Encargos;

type
  /// <summary>
  /// GET /encargo/deshacer?id= y /encargo/deshacer/lineas?id=&amp;ruta=: qué pasaría si se deshiciera un encargo. Solo enseña: no hay
  /// ninguna ruta que lo haga, y nada de esto va por MCP.
  /// </summary>
  TControladorDeshacerEncargo = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Lineas(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Datos.FotosEncargo,
  MiGuguel.Busqueda.CambiosEncargo,
  MiGuguel.Busqueda.DeshacerEncargo,
  MiGuguel.Web.Controladores.Encargos,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

procedure Responder(AResponse: TWebResponse; const ACuerpo: string; AEstado: Integer);
begin
  AResponse.StatusCode := AEstado;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('proyecto.html').Replace('<!--PROYECTO-->', ACuerpo);
end;

function NoExiste: string;
begin
  Result := '<h2>' + Tr('Encargo') + '</h2><p class="vacio">' + Tr('Ese encargo no existe o ya se borró.') + '</p><p><a href="/encargos">' +
    Tr('Todos los encargos') + '</a></p>';
end;

function EnlaceEncargo(AId: Integer): string;
begin
  Result := '<a href="/encargo?id=' + IntToStr(AId) + '">' + TrF('Encargo %d', [AId]) + '</a>';
end;

/// <summary>Lo que le pasaría al archivo si se deshace sin problemas.</summary>
function QuePasaria(const AArchivo: TArchivoEncargo): string;
begin
  if AArchivo.Antes = TFotosEncargo.Borrado then
    Result := Tr('Se borraría: lo creó este encargo.')
  else if AArchivo.Despues = TFotosEncargo.Borrado then
    Result := Tr('Volvería: lo borró este encargo.')
  else
    Result := Tr('Volvería a como estaba antes.');
end;

function Explicacion(const AUno: TArchivoDeshacer): string;
var
  LId: Integer;
  LOtros: string;
begin
  case AUno.Estado of
    edLimpio:
      Result := QuePasaria(AUno.Archivo);
    edMezcla:
      Result := Tr('Cambió después en otras líneas: se quitaría solo lo de este encargo y lo demás se quedaría.');
    edChoque:
      Result := Tr('Cambió después donde también cambió este encargo: tendrías que decidir tú.');
    edYaEsta:
      Result := Tr('No queda nada de este encargo: no hay que tocarlo.');
    edDuda:
      Result := Tr('Parece nuevo, pero el archivo es anterior al encargo: quizá Git lo ignoraba o tenía otro nombre. Míralo antes de borrarlo.');
  else
    Result := Tr('No se guardó cómo estaba, o ya caducó.');
  end;
  for LId in AUno.Posteriores do
    LOtros := LOtros + IfThen(LOtros = '', '', ', ') + EnlaceEncargo(LId);
  Result := Esc(Result);
  if LOtros <> '' then
    Result := Result + '<br><span class="meta">' + TrF('Lo cambiaron después: %s.', [LOtros]) + '</span>'
  else if AUno.Estado in [edMezcla, edChoque] then
    Result := Result + '<br><span class="meta">' + Tr('Ningún encargo posterior consta: pudiste ser tú, u otro programa.') + '</span>';
end;

class procedure TControladorDeshacerEncargo.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
const
  Clases: array[TEstadoDeshacer] of string = ('ok', 'ok', 'error', '', 'aviso', 'aviso');
var
  LEncargo: TEncargo;
  LPlan: TArray<TArchivoDeshacer>;
  LUno: TArchivoDeshacer;
  LEstado: TEstadoDeshacer;
  LCuantos: array[TEstadoDeshacer] of Integer;
  LNombres: array[TEstadoDeshacer] of string;
  LTotal: Integer;
  LCuerpo, LTabla, LRuta, LResumen: string;
begin
  if not TEncargos.Obtener(StrToIntDef(ParametroConsulta(ARequest, 'id'), 0), LEncargo) then
  begin
    Responder(AResponse, NoExiste, 404);
    Exit;
  end;
  LCuerpo := '<p>' + EnlaceEncargo(LEncargo.Id) + '</p><h2>' + TrF('Qué pasaría si se deshace el encargo %d', [LEncargo.Id]) + '</h2>';
  if LEncargo.Fin = '' then
  begin
    Responder(AResponse, LCuerpo + '<p class="vacio">' + Tr('Se sabrá cuando el agente termine o le pidas otra cosa.') + '</p>', 200);
    Exit;
  end;
  LPlan := TDeshacerEncargo.Plan(LEncargo, LTotal);
  LCuerpo := LCuerpo + '<p class="resumen">' + Tr('Esta página solo mira: no cambia ningún archivo. Compara cómo estaba cada uno antes ' +
    'del encargo, cómo lo dejó y cómo está ahora en el disco. Lo que tengas sin guardar en Delphi no se ve.') + '</p>';
  if LEncargo.Avisos <> '' then
    LCuerpo := LCuerpo + '<p class="aviso">' + Esc(LEncargo.Avisos).Replace(#10, '<br>') + '</p>';
  if LEncargo.Estado = TEncargos.Interrumpido then
    LCuerpo := LCuerpo + '<p class="aviso">' + Tr('El encargo se cortó: su final se miró al pedir lo siguiente. Si entre medias ' +
      'cambiaste algo a mano, cuenta como suyo.') + '</p>';
  if LEncargo.TotalCommits > 0 then
    LCuerpo := LCuerpo + '<p class="aviso">' + Tr('Este encargo hizo commits. Deshacerlo cambiaría los archivos, pero los commits ' +
      'seguirían en Git.') + '</p>';
  if LTotal = 0 then
  begin
    Responder(AResponse, LCuerpo + '<p class="vacio">' + Tr('No cambió ningún archivo.') + '</p>', 200);
    Exit;
  end;

  LNombres[edLimpio] := Tr('se puede deshacer');
  LNombres[edMezcla] := Tr('se puede, conservando lo de después');
  LNombres[edChoque] := Tr('choca con algo de después');
  LNombres[edYaEsta] := Tr('ya está deshecho');
  LNombres[edDuda] := Tr('míralo antes');
  LNombres[edSinGuardar] := Tr('no se sabe');
  for LEstado := Low(TEstadoDeshacer) to High(TEstadoDeshacer) do
    LCuantos[LEstado] := 0;
  for LUno in LPlan do
  begin
    Inc(LCuantos[LUno.Estado]);
    LTabla := LTabla + '<tr><td>' + Esc(LUno.Archivo.Ruta) + '</td><td class="' + Clases[LUno.Estado] + '">' +
      Esc(LNombres[LUno.Estado]) + '</td><td>' + Explicacion(LUno) + '</td></tr>';
    if LUno.Estado in [edYaEsta, edSinGuardar] then
      Continue;
    LRuta := Esc('/encargo/deshacer/lineas?id=' + IntToStr(LEncargo.Id) + '&ruta=' + TNetEncoding.URL.Encode(LUno.Archivo.Ruta));
    LTabla := LTabla + '<tr class="fila-cambios"><td colspan="3"><details hx-get="' + LRuta + '" hx-trigger="toggle once" ' +
      'hx-target="find .cambios-cuerpo"><summary>' + Tr('Ver las líneas') + '</summary><div class="cambios-cuerpo"><p class="meta"><a href="' +
      LRuta + '">' + Tr('Abrir los cambios') + '</a></p></div></details></td></tr>';
  end;
  for LEstado := Low(TEstadoDeshacer) to High(TEstadoDeshacer) do
    if LCuantos[LEstado] > 0 then
      LResumen := LResumen + IfThen(LResumen = '', '', ' · ') + Esc(LNombres[LEstado]) + ': <strong>' + IntToStr(LCuantos[LEstado]) + '</strong>';
  LCuerpo := LCuerpo + '<p>' + LResumen + '</p>';
  if LTotal > Integer(Length(LPlan)) then
    LCuerpo := LCuerpo + '<p class="aviso">' + TrF('Son %d archivos: solo se miran los primeros %d.', [LTotal, Length(LPlan)]) + '</p>';
  LCuerpo := LCuerpo + '<div class="tabla-ancha"><table class="tabla"><thead><tr><th>' + Tr('Archivo') + '</th><th>' + Tr('Estado') +
    '</th><th>' + Tr('Qué pasaría') + '</th></tr></thead><tbody>' + LTabla + '</tbody></table></div><p class="meta">' +
    Tr('Lo que Git ignora (compilados, configuración propia) no se vigila: si el encargo lo cambió, aquí no sale.') + '</p>';
  Responder(AResponse, LCuerpo, 200);
end;

class procedure TControladorDeshacerEncargo.Lineas(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LEncargo: TEncargo;
  LArchivo: TArchivoEncargo;
  LCambio: TCambioArchivo;
  LEstado: TEstadoDeshacer;
  LRuta, LCuerpo: string;
  LCodigo: Integer;
begin
  LCodigo := 404;
  LCuerpo := '<p class="vacio">' + Tr('Ese archivo no es de este encargo, o el encargo ya se borró.') + '</p>';
  LRuta := ParametroConsulta(ARequest, 'ruta');
  if TEncargos.Obtener(StrToIntDef(ParametroConsulta(ARequest, 'id'), 0), LEncargo) then
    // La ruta de la petición solo elige entre las del encargo.
    for LArchivo in TEncargos.Archivos(LEncargo.Id) do
      if LArchivo.Ruta = LRuta then
      begin
        LCodigo := 200;
        if not TDeshacerEncargo.Lineas(LEncargo, LArchivo, LEstado, LCambio) then
          LCuerpo := '<p class="vacio">' + Tr('No se guardó cómo estaba, o ya caducó.') + '</p>'
        else
          LCuerpo := '<p class="meta">' + IfThen(LEstado = edChoque, Tr('Lo que hizo este encargo. No se puede quitar solo: ' +
            'esas líneas ya no están como las dejó.'), Tr('Lo que cambiaría en el archivo de ahora al deshacer: en rojo lo que se ' +
            'quitaría y en verde lo que volvería.')) + '</p>' + TControladorEncargos.TablaDeLineas(LCambio);
        Break;
      end;
  if ARequest.GetFieldByName('HX-Request') <> '' then
  begin
    AResponse.StatusCode := LCodigo;
    AResponse.ContentType := TipoHtml;
    AResponse.Content := LCuerpo;
  end
  else
    Responder(AResponse, IfThen(LCodigo = 200, '<p>' + EnlaceEncargo(LEncargo.Id) + '</p><h2>' + Esc(ExtractFileName(LRuta)) + '</h2>', '') +
      LCuerpo, LCodigo);
end;

end.
