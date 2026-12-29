// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Paquete;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// GET /descargas/paquete: descarga el paquete instalable más reciente de la carpeta descargas\ (lo deja ahí
  /// empaquetar.ps1). Solo desde esta máquina. El archivo se elige del disco: el cliente no envía ningún nombre.
  /// </summary>
  TControladorPaquete = class sealed
  public
    /// <summary>Ruta del MiGuguel-*.zip más reciente de descargas\ bajo ARutaBase. False si no hay ninguno.</summary>
    class function RutaUltimoPaquete(const ARutaBase: string; out ARuta: string): Boolean; static;
    class procedure Descargar(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Mcp;

class function TControladorPaquete.RutaUltimoPaquete(const ARutaBase: string; out ARuta: string): Boolean;
var
  LCarpeta, LArchivo: string;
  LArchivos: TArray<string>;
  LFecha, LMejorFecha: TDateTime;
begin
  Result := False;
  ARuta := '';
  LCarpeta := TPath.Combine(ARutaBase, 'descargas');
  if not TDirectory.Exists(LCarpeta) then
    Exit;

  LArchivos := TDirectory.GetFiles(LCarpeta, 'MiGuguel-*.zip');
  LMejorFecha := 0;
  for LArchivo in LArchivos do
  begin
    LFecha := TFile.GetLastWriteTime(LArchivo);
    if LFecha > LMejorFecha then
    begin
      LMejorFecha := LFecha;
      ARuta := LArchivo;
      Result := True;
    end;
  end;
end;

class procedure TControladorPaquete.Descargar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LRuta: string;
  LFlujo: TFileStream;
begin
  // Misma comprobación que el resto de rutas de escritura y descarga: Host y Origin deben ser locales.
  if not (TServidorMcp.HostLocal(ARequest.GetFieldByName('Host')) and
    TServidorMcp.HostLocal(ARequest.GetFieldByName('Origin'))) then
  begin
    AResponse.StatusCode := 403;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := Tr('Origen no permitido.');
    Exit;
  end;

  if not RutaUltimoPaquete(TAplicacion.RutaBase, LRuta) then
  begin
    AResponse.StatusCode := 404;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := Tr('Todavía no hay un paquete publicado. Genéralo con empaquetar.ps1.');
    Exit;
  end;

  // El flujo lo libera el enrutador (FreeContentStream).
  try
    LFlujo := TFileStream.Create(LRuta, fmOpenRead or fmShareDenyNone);
  except
    on EFOpenError do
    begin
      AResponse.StatusCode := 404;
      AResponse.ContentType := 'text/plain; charset=utf-8';
      AResponse.Content := Tr('El paquete ya no está disponible. Vuelve a generarlo con empaquetar.ps1.');
      Exit;
    end;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := 'application/zip';
  AResponse.SetCustomHeader('Content-Disposition', 'attachment; filename="' + ExtractFileName(LRuta) + '"');
  AResponse.ContentStream := LFlujo;
  AResponse.FreeContentStream := True;
end;

end.
