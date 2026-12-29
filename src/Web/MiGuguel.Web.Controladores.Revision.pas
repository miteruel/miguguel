// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Revision;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Rutas del grupo revisión que sirven el informe de un trabajo: la descarga Markdown y el enlace compartido firmado.
  /// </summary>
  TControladorRevision = class sealed
  public
    /// <summary>Informe de revisión de un trabajo (/informe?id=N) como descarga Markdown.</summary>
    class procedure Informe(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Informe compartido (/revision?id=N&amp;hasta=…&amp;firma=…): solo lectura, firmado y con caducidad.</summary>
    class procedure Compartido(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Informe,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.EnlaceRevision,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros;

class procedure TControladorRevision.Informe(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
  LTrabajo: TTrabajo;
  LNombreArchivo: string;
begin
  LId := StrToIntDef(ParametroConsulta(ARequest, 'id'), 0);
  try
    LTrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, LId);
  except
    on E: ETrabajoInvalido do
    begin
      AResponse.StatusCode := 404;
      AResponse.ContentType := 'text/plain; charset=utf-8';
      AResponse.Content := Tr('Ese trabajo no existe.');
      Exit;
    end;
  end;

  // El informe se descarga como Markdown: se adjunta a una revisión o se pega en un chat.
  LNombreArchivo := 'informe-' + TInforme.NombreSeguro(LTrabajo.Nombre) + '.md';
  AResponse.StatusCode := 200;
  AResponse.ContentType := 'text/markdown; charset=utf-8';
  AResponse.SetCustomHeader('Content-Disposition', 'attachment; filename="' + LNombreArchivo + '"');
  AResponse.Content := TInforme.Markdown(LTrabajo.Id, LTrabajo.Nombre, LTrabajo.RutaRaiz);
end;

class procedure TControladorRevision.Compartido(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
  LHasta: Int64;
  LFirma, LVersion: string;
  LTrabajo: TTrabajo;
begin
  LId := StrToIntDef(ParametroConsulta(ARequest, 'id'), 0);
  LHasta := StrToInt64Def(ParametroConsulta(ARequest, 'hasta'), 0);
  LVersion := ParametroConsulta(ARequest, 'ver');
  LFirma := ParametroConsulta(ARequest, 'firma');
  if not TEnlaceRevision.Valido(TEnlaceRevision.Secreto, LId, LHasta, TEnlaceRevision.AhoraUnix, LVersion, LFirma) then
  begin
    AResponse.StatusCode := 403;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := Tr('Enlace no válido o caducado.');
    Exit;
  end;
  try
    LTrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, LId);
  except
    on E: ETrabajoInvalido do
    begin
      AResponse.StatusCode := 404;
      AResponse.ContentType := 'text/plain; charset=utf-8';
      AResponse.Content := Tr('Ese trabajo ya no existe.');
      Exit;
    end;
  end;
  // Si el trabajo se ha reindexado desde que se generó el enlace, el informe ya no es el que se revisó: caduca.
  if LTrabajo.FechaFin <> LVersion then
  begin
    AResponse.StatusCode := 403;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := Tr('Enlace caducado: el trabajo se ha reindexado desde que se generó.');
    Exit;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := '<!doctype html><html lang="' + TIdioma.Actual + '"><head><meta charset="utf-8">' +
    '<meta name="robots" content="noindex,nofollow"><title>' + Tr('Informe compartido') + '</title></head><body>' +
    '<h1>' + TrF('Informe compartido: %s', [TBuscador.EscaparHtml(LTrabajo.Nombre)]) + '</h1>' +
    '<p>' + Tr('Solo lectura. Este enlace caduca.') + '</p><pre>' +
    TBuscador.EscaparHtml(TInforme.Markdown(LTrabajo.Id, LTrabajo.Nombre, LTrabajo.RutaRaiz)) + '</pre></body></html>';
end;

end.
