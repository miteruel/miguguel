// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Publicar;

// Página /publicar: elige las partes de MiGuguel y el nombre, y crea un repositorio nuevo y limpio. /publicar/crear hace
// la copia y muestra el informe. La lógica está en MiGuguel.Nucleo.Publicar; aquí solo se presenta y se leen los datos.

interface

uses
  Web.HTTPApp;

type
  TControladorPublicar = class sealed
  public
    /// <summary>GET /publicar: formulario con las partes, su tamaño y el nombre del repositorio.</summary>
    class procedure Formulario(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /publicar/crear: crea el repositorio con las partes elegidas y muestra el informe.</summary>
    class procedure Crear(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Generics.Collections,
  System.SysUtils,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Publicar,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorContenido = '<!--CONTENIDO-->';
  MarcadorTitulo = '<!--TITULO-->';
  MaximoSospechososMostrados = 50;
  EstiloPublicar =
    '<style>' +
    '.pub-panel{background:var(--superficie);border:1px solid var(--borde);border-radius:var(--radio);padding:14px 16px;margin:10px 0;min-width:0}' +
    '.pub-parte{display:grid;grid-template-columns:auto minmax(0,1fr) auto;gap:10px;align-items:start;padding:8px 0;border-bottom:1px dashed var(--borde)}' +
    '.pub-parte:last-child{border-bottom:0}' +
    '.pub-parte small{color:var(--secundario)}' +
    '.pub-num{text-align:right;font-variant-numeric:tabular-nums;color:var(--secundario);white-space:nowrap}' +
    '.pub-campo{display:flex;flex-direction:column;gap:4px;margin:8px 0;max-width:420px}' +
    '.pub-campo input[type=text]{padding:8px;border:1px solid var(--borde);border-radius:8px;background:var(--fondo);color:var(--texto);font:inherit}' +
    '.pub-boton{padding:9px 16px;border:0;border-radius:8px;background:var(--acento);color:var(--acento-texto);font:inherit;font-weight:600;cursor:pointer}' +
    '.pub-aviso{background:var(--aviso-fondo);color:var(--aviso-texto);border-radius:var(--radio);padding:10px 14px;margin:10px 0}' +
    '.pub-ayuda{color:var(--secundario);font-size:13px}' +
    '.pub-codigo{word-break:break-all}' +
    '</style>';

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

function Miles(AValor: Int64): string;
begin
  Result := FormatFloat('#,##0', AValor);
end;

function Megas(ABytes: Int64): string;
begin
  Result := FormatFloat('#,##0.0', ABytes / (1024 * 1024)) + ' MB';
end;

function Pagina(const ATitulo, ACuerpo: string): string;
begin
  Result := TPlantillas.Renderizar('informe.html').Replace(MarcadorTitulo, Esc(ATitulo)).Replace(MarcadorContenido,
    EstiloPublicar + ACuerpo);
end;

function AvisoHtml(const ATexto: string): string;
begin
  Result := '<p class="pub-aviso">' + Esc(ATexto) + '</p>';
end;

class procedure TControladorPublicar.Formulario(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LRaiz: string;
  LExcluidos: Integer;
  LArchivos: TArray<TArchivoRepo>;
  LArchivo: TArchivoRepo;
  LParte: TParteRepo;
  LCuenta, LBytes: TDictionary<string, Int64>;
  LCuerpo, LMarca: string;
  LTotal: Int64;
  LLista: TList<string>;
begin
  LRaiz := ExtractFilePath(ParamStr(0));
  LLista := TList<string>.Create;
  try
    for LParte in TPublicarRepo.Partes do
      LLista.Add(LParte.Nombre);
    LArchivos := TPublicarRepo.Planificar(LRaiz, LLista.ToArray, LExcluidos);
  finally
    LLista.Free;
  end;
  LCuenta := TDictionary<string, Int64>.Create;
  LBytes := TDictionary<string, Int64>.Create;
  try
    for LParte in TPublicarRepo.Partes do
    begin
      LCuenta.Add(LParte.Nombre, 0);
      LBytes.Add(LParte.Nombre, 0);
    end;
    for LArchivo in LArchivos do
    begin
      LCuenta[LArchivo.Parte] := LCuenta[LArchivo.Parte] + 1;
      LBytes[LArchivo.Parte] := LBytes[LArchivo.Parte] + LArchivo.Tamano;
    end;

    LCuerpo := '<p class="pub-ayuda">' + TrF('Crea en <code class="pub-codigo">%s</code> una carpeta nueva con solo ' +
      'las partes que elijas. No copia datos, compilación, binarios, la configuración personal (MiGuguel.ini), la ' +
      'revista (docs\revista) ni la carpeta vendor (MakerAI). Al final ejecuta <code>iniciar-repo.cmd</code> dentro para crear el repositorio git con ' +
      'su primer commit.', [Esc(TPublicarRepo.Carpeta)]) + '</p>';

    LCuerpo := LCuerpo + '<form method="post" action="/publicar/crear"><div class="pub-panel">' +
      '<div class="pub-campo"><label for="nombre">' + Tr('Nombre del repositorio') + '</label>' +
      '<input type="text" id="nombre" name="nombre" required maxlength="40" placeholder="miguguel-publico"></div>' +
      '<p class="pub-ayuda">' + Tr('Letras, números, guion y guion bajo. Sin espacios.') + '</p></div>';

    LCuerpo := LCuerpo + '<div class="pub-panel"><h2>' + Tr('Partes') + '</h2>';
    LTotal := 0;
    for LParte in TPublicarRepo.Partes do
    begin
      LMarca := '';
      if LParte.Obligatoria then
        LMarca := ' checked disabled';
      LCuerpo := LCuerpo + '<label class="pub-parte"><input type="checkbox" name="parte_' + LParte.Nombre + '"' + LMarca +
        '><span><strong>' + Esc(LParte.Nombre) + '</strong><br><small>' + Esc(LParte.Descripcion) + '</small></span>' +
        '<span class="pub-num">' + TrF('%s archivos', [Miles(LCuenta[LParte.Nombre])]) + '<br>' +
        Megas(LBytes[LParte.Nombre]) + '</span></label>';
      LTotal := LTotal + LBytes[LParte.Nombre];
    end;
    LCuerpo := LCuerpo + '</div>';
    if LExcluidos > 0 then
      LCuerpo := LCuerpo + '<p class="pub-ayuda">' + TrF('%s archivos o carpetas quedan fuera por norma o por no ser ' +
        'de ninguna parte.', [Miles(LExcluidos)]) + '</p>';
    LCuerpo := LCuerpo + '<p><button class="pub-boton" type="submit">' + Tr('Crear repositorio') + '</button></p></form>';

    AResponse.StatusCode := 200;
    AResponse.ContentType := TipoHtml;
    AResponse.Content := Pagina(Tr('Publicar repositorio'), LCuerpo);
  finally
    LBytes.Free;
    LCuenta.Free;
  end;
end;

class procedure TControladorPublicar.Crear(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LNombre, LCuerpo: string;
  LSeleccion: TList<string>;
  LParte: TParteRepo;
  LInforme: TInformePublicacion;
  LError, LSospechoso: string;
  I: Integer;
begin
  LNombre := Trim(ParametroCuerpo(ARequest, 'nombre'));
  LSeleccion := TList<string>.Create;
  try
    for LParte in TPublicarRepo.Partes do
      if LParte.Obligatoria or (ParametroCuerpo(ARequest, 'parte_' + LParte.Nombre) = 'on') then
        LSeleccion.Add(LParte.Nombre);

    if TPublicarRepo.Crear(ExtractFilePath(ParamStr(0)), LNombre, LSeleccion.ToArray, LInforme, LError) then
    begin
      LCuerpo := '<div class="pub-panel"><h2>' + Tr('Repositorio creado') + '</h2>' +
        '<p>' + TrF('Carpeta: <code class="pub-codigo">%s</code>', [Esc(LInforme.Destino)]) + '</p>' +
        '<p>' + TrF('%s archivos · %s · %s excluidos', [Miles(LInforme.Archivos), Megas(LInforme.Bytes),
        Miles(LInforme.Excluidos)]) + '</p>' +
        '<p class="pub-ayuda">' + Tr('Próximo paso: abre esa carpeta y ejecuta <code>iniciar-repo.cmd</code>. Crea el ' +
        'repositorio git con su primer commit. No hace push.') + '</p></div>';

      if Length(LInforme.Sospechosos) > 0 then
      begin
        LCuerpo := LCuerpo + AvisoHtml(TrF('Revisión de secretos: %d posible(s) clave(s) en los archivos copiados. ' +
          'Revísalos antes de publicar. No se muestran los valores.', [Length(LInforme.Sospechosos)]));
        LCuerpo := LCuerpo + '<div class="pub-panel"><ul>';
        for I := 0 to Integer(High(LInforme.Sospechosos)) do
        begin
          if I >= MaximoSospechososMostrados then
            Break;
          LSospechoso := LInforme.Sospechosos[I];
          LCuerpo := LCuerpo + '<li><code class="pub-codigo">' + Esc(LSospechoso) + '</code></li>';
        end;
        LCuerpo := LCuerpo + '</ul></div>';
      end
      else
        LCuerpo := LCuerpo + '<p class="pub-ayuda">' +
          Tr('La revisión de secretos no encontró claves en los archivos copiados.') + '</p>';
    end
    else
      LCuerpo := AvisoHtml(LError);

    LCuerpo := LCuerpo + '<p><a href="/publicar">' + Tr('Volver al formulario') + '</a></p>';
  finally
    LSeleccion.Free;
  end;

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := Pagina(Tr('Publicar repositorio'), LCuerpo);
end;

end.
