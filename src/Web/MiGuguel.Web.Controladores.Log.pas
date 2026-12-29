// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Log;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Página /log: las últimas líneas de datos\miguguel.log, filtrables por nivel (INFO, AVISO, ERROR) y por texto.
  /// Solo lectura. Las más recientes primero.
  /// </summary>
  TControladorLog = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Classes,
  System.Generics.Collections,
  System.IOUtils,
  System.Math,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Registro,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  LineasMostradas = 400;

function LeerCola(const ARuta: string; AMaxBytes: Int64): TArray<string>;
var
  LFlujo: TFileStream;
  LBytes: TBytes;
  LInicio: Int64;
  LLineas: TArray<string>;
begin
  // Solo la cola del archivo: el registro llega a 1 MB y leerlo entero en cada carga era caro.
  LFlujo := TFileStream.Create(ARuta, fmOpenRead or fmShareDenyNone);
  try
    LInicio := LFlujo.Size - AMaxBytes;
    if LInicio < 0 then
      LInicio := 0;
    LFlujo.Position := LInicio;
    SetLength(LBytes, LFlujo.Size - LInicio);
    if Length(LBytes) > 0 then
      LFlujo.ReadBuffer(LBytes[0], Length(LBytes));
  finally
    LFlujo.Free;
  end;
  LLineas := TEncoding.UTF8.GetString(LBytes).Replace(#13, '').Split([#10]);
  // Si empezamos a mitad de línea, la primera es un fragmento: se descarta.
  if (LInicio > 0) and (Length(LLineas) > 1) then
    Result := Copy(LLineas, 1, Length(LLineas) - 1)
  else
    Result := LLineas;
end;
class procedure TControladorLog.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LNivel, LBuscar, LCuerpo, LFilas, LLinea, LClase: string;
  LLineas: TArray<string>;
  LFiltradas: TList<string>;
  I: Integer;
begin
  LNivel := UpperCase(Trim(ParametroConsulta(ARequest, 'nivel')));
  LBuscar := Trim(ParametroConsulta(ARequest, 'buscar'));

  LCuerpo := '<form method="get" action="/log" class="ambito"><select name="nivel" aria-label="' +
    Tr('Nivel') + '">' +
    '<option value="">' + Tr('Todos') + '</option>' +
    '<option value="INFO"' + IfThen(LNivel = 'INFO', ' selected', '') + '>INFO</option>' +
    '<option value="AVISO"' + IfThen(LNivel = 'AVISO', ' selected', '') + '>AVISO</option>' +
    '<option value="ERROR"' + IfThen(LNivel = 'ERROR', ' selected', '') + '>ERROR</option></select> ' +
    '<input type="search" name="buscar" value="' + TPlantillas.Escapar(LBuscar) + '" placeholder="' + Tr('Texto') +
    '" aria-label="' + Tr('Texto') + '"> ' +
    '<button type="submit">' + Tr('Filtrar') + '</button></form>';

  if not TFile.Exists(TRegistro.Ruta) then
    LCuerpo := LCuerpo + '<p class="resumen">' + Tr('Todavía no hay registro: el log aparece al arrancar MiGuguel.') +
      '</p>'
  else
  begin
    LLineas := LeerCola(TRegistro.Ruta, 512 * 1024);
    LFiltradas := TList<string>.Create;
    try
      for I := 0 to Integer(Length(LLineas)) - 1 do
      begin
        LLinea := LLineas[I];
        if (LNivel <> '') and not ContainsText(LLinea, '[' + LNivel + ']') then
          Continue;
        if (LBuscar <> '') and not ContainsText(LLinea, LBuscar) then
          Continue;
        LFiltradas.Add(LLinea);
      end;

      LFilas := '';
      for I := Integer(LFiltradas.Count) - 1 downto Max(0, Integer(LFiltradas.Count) - LineasMostradas) do
      begin
        LLinea := LFiltradas[I];
        LClase := '';
        if ContainsText(LLinea, '[ERROR]') then
          LClase := ' class="peligro"'
        else if ContainsText(LLinea, '[AVISO]') then
          LClase := ' class="aviso"';
        LFilas := LFilas + '<tr' + LClase + '><td><code>' + TPlantillas.Escapar(LLinea) + '</code></td></tr>';
      end;
      LCuerpo := LCuerpo + '<p class="resumen">' + TrF('%d líneas coinciden; se muestran las %d más recientes.',
        [LFiltradas.Count, Min(Integer(LFiltradas.Count), LineasMostradas)]) + '</p>' +
        '<table class="tabla"><tbody>' + LFilas + '</tbody></table>';
    finally
      LFiltradas.Free;
    end;
  end;

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', TPlantillas.Escapar(Tr('Registro')))
    .Replace('<!--CONTENIDO-->', LCuerpo);
end;

end.
