// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Reincidencias;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Lo que se repite en el trabajo de los agentes: GET /fallos-repetidos (los mismos errores, y qué se hizo la última vez que
  /// dejaron de salir) y GET /archivos-conflictivos (los archivos que se tocan una y otra vez). Con trabajo= y dias=.
  /// </summary>
  TControladorReincidencias = class sealed
  public
    class procedure Fallos(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Archivos(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.DateUtils,
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Datos.Archivos,
  MiGuguel.Datos.Bitacora,
  MiGuguel.Busqueda.Repetidos,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  DiasPorDefecto = 30;

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

procedure Responder(AResponse: TWebResponse; const ACuerpo: string);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('proyecto.html').Replace('<!--PROYECTO-->', ACuerpo);
end;

function LeerDias(ARequest: TWebRequest): Integer;
begin
  if not TryStrToInt(ParametroConsulta(ARequest, 'dias'), Result) or (Result < 1) or (Result > 3650) then
    Result := DiasPorDefecto;
end;

function Desde(ADias: Integer): string;
begin
  Result := FormatDateTime('yyyy-mm-dd hh:nn:ss', IncDay(Now, -ADias));
end;

function Formulario(const ARuta, ATrabajo: string; ADias: Integer; const AExtra: string): string;
begin
  Result := '<form method="get" action="' + ARuta + '" class="ambito"><input type="text" name="trabajo" value="' + Esc(ATrabajo) +
    '" placeholder="' + Esc(Tr('Trabajo')) + '" aria-label="' + Esc(Tr('Trabajo')) + '" maxlength="120"><input type="number" ' +
    'name="dias" min="1" max="3650" value="' + IntToStr(ADias) + '" aria-label="' + Esc(Tr('Días')) + '" title="' +
    Esc(Tr('Días hacia atrás')) + '">' + AExtra + ' <button type="submit">' + Tr('Ver') + '</button></form>';
end;

function EnlaceSesion(const AAccion: TAccionAgente): string;
begin
  Result := '<a href="' + Esc('/bitacora?sesion=' + TNetEncoding.URL.Encode(AAccion.Sesion) + '&dias=3650') + '">' +
    Tr('ver la sesión') + '</a>';
end;

function Arreglo(const AFallo: TFalloRepetido): string;
var
  LPaso: TAccionAgente;
begin
  if not AFallo.Arreglado then
    Exit('<span class="meta">' + Tr('No se vio salir bien después.') + '</span>');
  Result := '<div>' + TrF('Volvió a salir bien el %s:', [Esc(AFallo.Buena.Fecha)]) + ' ' + Esc(AFallo.Buena.Resumen) + ' · ' +
    EnlaceSesion(AFallo.Buena) + '</div>';
  if Length(AFallo.Entremedias) = 0 then
    Exit(Result + '<div class="meta">' + Tr('Sin nada entre medias: bastó con repetirlo o con cambiar la orden.') + '</div>');
  Result := Result + '<details><summary>' + TrF('Qué se hizo antes (%d)', [Length(AFallo.Entremedias)]) + '</summary><ol>';
  for LPaso in AFallo.Entremedias do
    Result := Result + '<li>' + Esc(LPaso.Resumen) + IfThen(LPaso.Resultado = 'fallo', ' <span class="error">' + Tr('(falló)') +
      '</span>', '') + '</li>';
  Result := Result + '</ol></details>';
end;

class procedure TControladorReincidencias.Fallos(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LDias: Integer;
  LTrabajo, LCuerpo: string;
  LFallos: TArray<TFalloRepetido>;
  LUno: TFalloRepetido;
begin
  LDias := LeerDias(ARequest);
  LTrabajo := Copy(Trim(ParametroConsulta(ARequest, 'trabajo')), 1, 120);
  LCuerpo := '<h2>' + Tr('Lo que siempre falla') + '</h2><p class="resumen">' + Tr('Los errores que los agentes han visto más de una ' +
    'vez, primero los que salen en más sesiones, y qué se hizo la última vez que dejaron de salir.') + '</p>' +
    Formulario('/fallos-repetidos', LTrabajo, LDias, '');
  LFallos := TRepetidos.Fallos(Desde(LDias), LTrabajo);
  if Length(LFallos) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Ningún error repetido con esos filtros.') + '</p>'
  else
  begin
    LCuerpo := LCuerpo + '<div class="tabla-ancha"><table class="tabla"><thead><tr><th>' + Tr('Error') + '</th><th>' + Tr('Trabajo') +
      '</th><th>' + Tr('Veces') + '</th><th>' + Tr('Sesiones') + '</th><th>' + Tr('Última vez') + '</th><th>' +
      Tr('Qué vino después') + '</th></tr></thead><tbody>';
    for LUno in LFallos do
      LCuerpo := LCuerpo + '<tr><td><code>' + Esc(LUno.Firma) + '</code><details><summary>' + Tr('La última vez, entero') +
        '</summary><pre style="white-space:pre-wrap;overflow-wrap:anywhere">' + Esc(LUno.Ultima.Detalle) + '</pre></details></td><td>' +
        Esc(LUno.Trabajo) + '</td><td>' + IntToStr(LUno.Veces) + '</td><td>' + IntToStr(LUno.Sesiones) + '</td><td>' +
        Esc(LUno.Ultima.Fecha) + '<br>' + EnlaceSesion(LUno.Ultima) + '</td><td>' + Arreglo(LUno) + '</td></tr>';
    LCuerpo := LCuerpo + '</tbody></table></div>';
  end;
  Responder(AResponse, LCuerpo + '<p class="meta">' + Tr('Lo que se hizo antes de que saliera bien no tiene por qué ser lo que lo ' +
    'arregló. No cuentan los comandos que solo devolvieron un código, sin mensaje: casi siempre son búsquedas sin resultados.') + '</p>');
end;

function EnlacesEncargos(const AIds: TArray<Integer>): string;
const
  Maximo = 5;
var
  I: Integer;
begin
  Result := '';
  // Los más recientes, que son los que se recuerdan.
  for I := Integer(High(AIds)) downto 0 do
    if Integer(High(AIds)) - I < Maximo then
      Result := Result + IfThen(Result = '', '', ', ') + '<a href="/encargo?id=' + IntToStr(AIds[I]) + '">' + IntToStr(AIds[I]) + '</a>';
  if Length(AIds) > Maximo then
    Result := Result + ' ' + TrF('y %d más', [Integer(Length(AIds)) - Maximo]);
end;

class procedure TControladorReincidencias.Archivos(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LDias: Integer;
  LTrabajo, LCuerpo, LNombre: string;
  LTodos: Boolean;
  LArchivos: TArray<TArchivoConflictivo>;
  LUno: TArchivoConflictivo;
  LRutas: TArray<string>;
  LIndexados: TArray<TArchivoRuta>;
  LIndexado: TArchivoRuta;
begin
  LDias := LeerDias(ARequest);
  LTrabajo := Copy(Trim(ParametroConsulta(ARequest, 'trabajo')), 1, 120);
  LTodos := ParametroConsulta(ARequest, 'todos') = '1';
  LCuerpo := '<h2>' + Tr('Archivos conflictivos') + '</h2><p class="resumen">' + Tr('Los que los agentes tocan una y otra vez, y los ' +
    'que se arreglaron y volvieron a fallar: buenos candidatos para que los mires tú.') + '</p>' +
    Formulario('/archivos-conflictivos', LTrabajo, LDias, ' <label><input type="checkbox" name="todos" value="1"' +
    IfThen(LTodos, ' checked', '') + '> ' + Tr('También documentos y datos') + '</label>');
  LArchivos := TRepetidos.Archivos(Desde(LDias), LTrabajo, LTodos);
  if Length(LArchivos) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + TrF('Ningún archivo cambiado en %d encargos o más con esos filtros.',
      [TRepetidos.MinEncargos]) + '</p>'
  else
  begin
    for LUno in LArchivos do
      LRutas := LRutas + [LUno.Ruta];
    LIndexados := TRepositorioArchivos.PorRutas(LRutas);
    LCuerpo := LCuerpo + '<div class="tabla-ancha"><table class="tabla"><thead><tr><th>' + Tr('Archivo') + '</th><th>' + Tr('Trabajo') +
      '</th><th>' + Tr('Volvió a fallar') + '</th><th>' + Tr('Encargos') + '</th><th>' + Tr('Con fallos') + '</th><th>' +
      Tr('Última vez') + '</th><th>' + Tr('Los últimos') + '</th></tr></thead><tbody>';
    for LUno in LArchivos do
    begin
      LNombre := Esc(LUno.Ruta);
      for LIndexado in LIndexados do
        if SameText(LIndexado.Ruta, LUno.Ruta) then
        begin
          LNombre := '<a href="/archivo/ver?id=' + IntToStr(LIndexado.Id) + '">' + LNombre + '</a>';
          Break;
        end;
      LCuerpo := LCuerpo + '<tr><td>' + LNombre + '</td><td>' + Esc(LUno.Trabajo) + '</td><td' + IfThen(LUno.Recaidas > 0,
        ' class="error"', '') + '>' + IntToStr(LUno.Recaidas) + '</td><td>' + IntToStr(Length(LUno.Encargos)) + '</td><td>' +
        IntToStr(LUno.ConFallos) + '</td><td>' + Esc(LUno.Ultimo) + '</td><td>' + EnlacesEncargos(LUno.Encargos) + '</td></tr>';
    end;
    LCuerpo := LCuerpo + '</tbody></table></div>';
  end;
  Responder(AResponse, LCuerpo + '<p class="meta">' + Tr('«Volvió a fallar»: un encargo que lo cambió acabó con las pruebas o la ' +
    'compilación bien, y en otro posterior que también lo cambió se vio fallar alguna. No dice que fuera por este archivo. Los que ' +
    'hay que tocar con cada novedad, como las listas de rutas o de textos, salen arriba sin tener ningún problema.') + '</p>');
end;

end.
