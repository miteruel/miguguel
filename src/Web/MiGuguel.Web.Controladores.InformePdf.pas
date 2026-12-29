// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.InformePdf;

// Página /trabajos/informe.pdf?id=N: el informe HTML de un trabajo impreso a PDF con Microsoft Edge en modo sin ventana.
// No hay librería PDF: Edge ya está en Windows. Si no está instalado, lo dice y el informe HTML sigue disponible.

interface

uses
  Web.HTTPApp;

type
  TInformePdf = class sealed
  public
    /// <summary>Comando de Edge que imprime el HTML a PDF. Función pura: no lo ejecuta.</summary>
    class function Comando(const AEdge, AHtml, APdf: string): string; static;
    /// <summary>Ruta de msedge.exe, o vacía si no está instalado.</summary>
    class function EdgeRuta: string; static;
  end;

  TControladorInformePdf = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.SysUtils,
  Winapi.Windows,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Controladores.Trabajos,
  MiGuguel.Web.Parametros;

const
  // Tiempo máximo para imprimir: un informe grande tarda unos segundos; si pasa de esto, algo va mal.
  TiempoMaximoMs = 120000;
  RutasEdge: array[0..1] of string = (
    'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe',
    'C:\Program Files\Microsoft\Edge\Application\msedge.exe');

class function TInformePdf.Comando(const AEdge, AHtml, APdf: string): string;
begin
  Result := '"' + AEdge + '" --headless --disable-gpu --no-pdf-header-footer --allow-file-access-from-files ' +
    '--print-to-pdf="' + APdf + '" "file:///' + StringReplace(AHtml, '\', '/', [rfReplaceAll]) + '"';
end;

class function TInformePdf.EdgeRuta: string;
var
  I: Integer;
begin
  Result := '';
  for I := Low(RutasEdge) to High(RutasEdge) do
    if FileExists(RutasEdge[I]) then
      Exit(RutasEdge[I]);
end;

/// <summary>Ejecuta Edge y espera a que termine. Devuelve el código de salida; -1 si no arranca, -2 si se pasa del tiempo.</summary>
function EjecutarEdge(const AComando: string): Integer;
var
  LInfo: TStartupInfo;
  LProceso: TProcessInformation;
  LCodigo: DWORD;
  LComando: string;
begin
  Result := -1;
  LComando := AComando;
  UniqueString(LComando);
  FillChar(LInfo, SizeOf(LInfo), 0);
  LInfo.cb := SizeOf(LInfo);
  FillChar(LProceso, SizeOf(LProceso), 0);
  if not CreateProcessW(nil, PChar(LComando), nil, nil, False, CREATE_NO_WINDOW, nil, nil, LInfo, LProceso) then
    Exit;
  try
    if WaitForSingleObject(LProceso.hProcess, TiempoMaximoMs) = WAIT_TIMEOUT then
    begin
      TerminateProcess(LProceso.hProcess, 1);
      Exit(-2);
    end;
    GetExitCodeProcess(LProceso.hProcess, LCodigo);
    Result := Integer(LCodigo);
  finally
    CloseHandle(LProceso.hThread);
    CloseHandle(LProceso.hProcess);
  end;
end;

class procedure TControladorInformePdf.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LCarpeta, LHtml, LPdf, LEdge, LNombre: string;
  LCodigo: Integer;
  LId: string;
begin
  // El id se convierte a número: va al nombre del archivo.
  LId := IntToStr(StrToIntDef(ParametroConsulta(ARequest, 'id'), 0));
  // El informe HTML se genera con su propio controlador: aquí solo se convierte.
  TControladorTrabajos.InformeHtml(ARequest, AResponse);
  if AResponse.StatusCode <> 200 then
    Exit;
  LEdge := TInformePdf.EdgeRuta;
  if LEdge = '' then
  begin
    AResponse.StatusCode := 503;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := Tr('No encuentro Microsoft Edge: el PDF se imprime con Edge. El informe HTML sigue disponible.');
    Exit;
  end;

  LCarpeta := TPath.Combine(ExtractFilePath(ParamStr(0)), 'datos\informes');
  TDirectory.CreateDirectory(LCarpeta);
  LNombre := 'informe-' + LId;
  LHtml := TPath.Combine(LCarpeta, LNombre + '.html');
  LPdf := TPath.Combine(LCarpeta, LNombre + '.pdf');
  TFile.WriteAllText(LHtml, AResponse.Content, TEncoding.UTF8);
  if FileExists(LPdf) then
    DeleteFile(PChar(LPdf));

  LCodigo := EjecutarEdge(TInformePdf.Comando(LEdge, LHtml, LPdf));
  if (LCodigo <> 0) or not FileExists(LPdf) then
  begin
    AResponse.StatusCode := 500;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := TrF('Edge no generó el PDF (código %d).', [LCodigo]);
    Exit;
  end;

  AResponse.StatusCode := 200;
  AResponse.ContentType := 'application/pdf';
  AResponse.SetCustomHeader('Content-Disposition', 'attachment; filename="' + LNombre + '.pdf"');
  AResponse.ContentStream := TFileStream.Create(LPdf, fmOpenRead or fmShareDenyNone);
  AResponse.FreeContentStream := True;
end;

end.
