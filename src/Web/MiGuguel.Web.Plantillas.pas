// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Plantillas;

interface

type
  /// <summary>Renderiza las plantillas WebStencils de la carpeta plantillas\.</summary>
  TPlantillas = class sealed
  public
    /// <summary>Escapa texto de usuario para incluirlo en HTML.</summary>
    class function Escapar(const ATexto: string): string; static;
    /// <summary>
    /// Devuelve el HTML de la plantilla ANombre (relativa a plantillas\).
    /// Si AObjeto no es nil, queda accesible en la plantilla con el nombre ANombreObjeto.
    /// El objeto no se libera aquí: lo libera quien lo creó.
    /// </summary>
    class function Renderizar(const ANombre: string; const ANombreObjeto: string = '';
      AObjeto: TObject = nil): string; static;
    /// <summary>Selector de recarga automática («Actualizar sola»), con 10 s por defecto. Lo maneja estaticos/refresco.js.</summary>
    class function SelectorRefresco: string; static;
    /// <summary>Enlaces «Anterior» y «Siguiente» de una lista paginada. ABase es la URL sin el parámetro pagina.</summary>
    class function Paginador(const ABase: string; APagina: Integer; AHayMas: Boolean): string; static;
    /// <summary>Apertura de un formulario POST: acción, clase CSS opcional y texto de confirmación opcional antes de enviar.</summary>
    class function AbrirFormulario(const AAccion, AClase, AConfirmacion: string): string; static;
    /// <summary>
    /// Texto de una plantilla tal como lo lee WebStencils: sus marcas {{t:texto}} traducidas al idioma actual y
    /// __IDIOMA__ cambiado por su código. Se aplica al leer cada archivo (la página, su @LayoutPage y sus @Import),
    /// antes de que entren los datos: un «{{t:» que venga del índice se muestra tal cual.
    /// </summary>
    class function PrepararTexto(const ATexto: string): string; static;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  Web.Stencils,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Modulos;

type
  /// <summary>Lector de archivos para WebStencils (OnFile): lee la plantilla y la prepara con TPlantillas.PrepararTexto.</summary>
  TLectorPlantillas = class sealed
  public
    class procedure Leer(Sender: TObject; const AFilename: string; var AText: string; var AHandled: Boolean);
  end;

class procedure TLectorPlantillas.Leer(Sender: TObject; const AFilename: string; var AText: string; var AHandled: Boolean);
var
  LRuta: string;
begin
  // Los nombres de @LayoutPage e @Import son relativos a plantillas\; si no existe, WebStencils da su error de siempre.
  if TPath.IsPathRooted(AFilename) then
    LRuta := AFilename
  else
    LRuta := TPath.Combine(TAplicacion.RutaPlantillas, AFilename);
  AHandled := TFile.Exists(LRuta);
  if AHandled then
    AText := TPlantillas.PrepararTexto(TFile.ReadAllText(LRuta, TEncoding.UTF8));
end;

class function TPlantillas.PrepararTexto(const ATexto: string): string;
begin
  Result := TIdioma.TraducirMarcas(ATexto).Replace('__IDIOMA__', TIdioma.Actual);
end;

/// <summary>Enlace a la portada de atención con los encargos por revisar, o vacío si el grupo calidad no está disponible.</summary>
function EnlaceAtencion: string;
begin
  if TModulos.Disponible('calidad', TAplicacion.Configuracion.Modulos) then
    Result := '<a href="/atencion">' + Tr('Atención') + ' <span hx-get="/atencion/numero" hx-trigger="load"></span></a>'
  else
    Result := '';
end;

/// <summary>El apartado de atención del inicio, que se pide aparte, o vacío si el grupo calidad no está disponible.</summary>
function ResumenAtencion: string;
begin
  if TModulos.Disponible('calidad', TAplicacion.Configuracion.Modulos) then
    Result := '<section id="resumen-atencion" hx-get="/atencion/resumen" hx-trigger="load"><p class="cargando">' +
      Tr('Mirando qué hay pendiente…') + '</p></section>'
  else
    Result := '';
end;

/// <summary>Enlace «Dependencias» de la barra de navegación, o vacío si el grupo calidad no está disponible.</summary>
function EnlaceDependencias: string;
begin
  if TModulos.Disponible('calidad', TAplicacion.Configuracion.Modulos) then
    Result := '<a href="/dependencias">' + Tr('Dependencias') + '</a> · '
  else
    Result := '';
end;

class function TPlantillas.Escapar(const ATexto: string): string;
begin
  // El '&' va primero para no escapar dos veces los demás.
  Result := StringReplace(ATexto, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);
  Result := StringReplace(Result, '''', '&#39;', [rfReplaceAll]);
end;

class function TPlantillas.AbrirFormulario(const AAccion, AClase, AConfirmacion: string): string;
begin
  Result := '<form method="post" action="' + AAccion + '"';
  if AClase <> '' then
    Result := Result + ' class="' + AClase + '"';
  if AConfirmacion <> '' then
    Result := Result + ' onsubmit="return confirm(''' + AConfirmacion + ''');"';
  Result := Result + '>';
end;

class function TPlantillas.Paginador(const ABase: string; APagina: Integer; AHayMas: Boolean): string;
var
  LEnlaces: string;
begin
  LEnlaces := '';
  if APagina > 1 then
    LEnlaces := LEnlaces + '<a href="' + Escapar(ABase + '&pagina=' + IntToStr(APagina - 1)) + '">« ' + Tr('Anterior') +
      '</a> ';
  LEnlaces := LEnlaces + TrF('Página %d', [APagina]);
  if AHayMas then
    LEnlaces := LEnlaces + ' <a href="' + Escapar(ABase + '&pagina=' + IntToStr(APagina + 1)) + '">' + Tr('Siguiente') +
      ' »</a>';
  if (APagina > 1) or AHayMas then
    Result := '<p class="paginador meta">' + LEnlaces + '</p>'
  else
    Result := '';
end;

class function TPlantillas.SelectorRefresco: string;
begin
  Result := '<div class="refresco meta"><label>' + Tr('Actualizar sola') + ' ' +
    '<select data-refresco-select><option value="0">' + Tr('no') + '</option><option value="5">' + TrF('cada %d s', [5]) +
    '</option><option value="10" selected>' + TrF('cada %d s', [10]) + '</option><option value="30">' + TrF('cada %d s', [30]) +
    '</option><option value="60">' + Tr('cada minuto') + '</option></select></label> ' +
    '<span>' + Tr('La página se recarga sola; no lo hace mientras escribes o eliges algo.') + '</span></div>';
end;
class function TPlantillas.Renderizar(const ANombre, ANombreObjeto: string;
  AObjeto: TObject): string;
var
  LMotor: TWebStencilsEngine;
  LProcesador: TWebStencilsProcessor;
  LAtencion: string;
begin
  LMotor := TWebStencilsEngine.Create(nil);
  LProcesador := TWebStencilsProcessor.Create(nil);
  try
    // Las plantillas (y los @LayoutPage) se resuelven respecto a plantillas\, no al .exe.
    LMotor.RootDirectory := TAplicacion.RutaPlantillas;
    LProcesador.Engine := LMotor;
    LProcesador.OnFile := TLectorPlantillas.Leer;
    LProcesador.InputFileName := TPath.Combine(TAplicacion.RutaPlantillas, ANombre);
    if AObjeto <> nil then
      LProcesador.AddVar(ANombreObjeto, AObjeto, False);
    // El tema por defecto lo fija MiGuguel.ini (Tema); el layout lo lee al cargar la página.
    Result := LProcesador.Content.Replace('__TEMA_DEFECTO__', TAplicacion.Configuracion.Tema);
    // Los enlaces a páginas de un grupo desactivado no se muestran.
    Result := Result.Replace('<!--ENLACE_DEPENDENCIAS-->', EnlaceDependencias);
    LAtencion := EnlaceAtencion;
    Result := Result.Replace('<!--INICIO_ATENCION-->', LAtencion).Replace('<!--RESUMEN_ATENCION-->', ResumenAtencion);
    if LAtencion <> '' then
      LAtencion := LAtencion + ' · ';
    Result := Result.Replace('<!--ENLACE_ATENCION-->', LAtencion);
  finally
    LProcesador.Free;
    LMotor.Free;
  end;
end;

end.
