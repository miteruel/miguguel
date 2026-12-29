// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Parcelas;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Página /parcelas?trabajo=ID: carpetas duplicadas de un trabajo de parcelas, agrupadas por firma de contenido.
  /// Por defecto solo muestra los grupos más altos: si las carpetas de un grupo están dentro de carpetas que también
  /// son duplicadas, ese grupo se oculta. Con todas=1 se muestran todos. Con min y max, solo los grupos cuyas carpetas
  /// tienen entre min y max archivos (cada copia tiene los mismos); 0 o vacío, sin ese límite.
  /// </summary>
  TControladorParcelas = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>True si AArchivos está entre AMinimo y AMaximo, ambos incluidos. Un límite 0 o negativo no limita.</summary>
    class function EnRango(AArchivos, AMinimo, AMaximo: Integer): Boolean; static;
    /// <summary>
    /// True si un grupo de carpetas iguales (ARutas) se explica porque sus padres son copias unos de otros: todos los
    /// padres tienen la misma firma (AFirmasPadre, vacía si el padre no está indexado), cada carpeta está en un padre
    /// distinto y esa firma de padre tiene ACopiasFirmaPadre copias, al menos dos. Entonces el grupo ya sale dentro
    /// del de los padres y se oculta. Si dos de las carpetas están en el mismo padre, son una copia de verdad
    /// dentro de él y el grupo se sigue mostrando.
    /// </summary>
    class function DentroDeCopiasDelPadre(const ARutas, AFirmasPadre: TArray<string>;
      ACopiasFirmaPadre: Integer): Boolean; static;
    /// <summary>Quita las carpetas marcadas: primero las revisa; con confirmar=1 las envía a la Papelera de reciclaje.</summary>
    class procedure Eliminar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Carpetas vacías de un trabajo de parcelas, agrupadas por rama: cada rama se marca entera con su raíz.</summary>
    class procedure Vacias(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Quita las ramas vacías marcadas: primero las revisa; con confirmar=1 las envía a la Papelera.</summary>
    class procedure EliminarVacias(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>
    /// Carpetas cubiertas de un trabajo de parcelas: todos sus archivos tienen otra copia fuera de ellas, aunque repartida
    /// en varios sitios (TCarpetasCubiertas). Solo la más alta de cada rama.
    /// </summary>
    class procedure Cubiertas(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Quita las carpetas cubiertas marcadas: primero las revisa; con confirmar=1 las envía a la Papelera.</summary>
    class procedure EliminarCubiertas(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.IOUtils,
  System.Math,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.CarpetasCubiertas,
  MiGuguel.Busqueda.DatosParcelas,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Aplicacion.Bases,
  MiGuguel.Nucleo.Formato,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Papelera,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorProyecto = '<!--PROYECTO-->';
  LimiteGrupos = 300;

type
  TCarpetaParcela = record
    Id: Integer;
    Ruta: string;
    Firma: string;
    Archivos: Integer;
    Tamano: Int64;
  end;

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

function PaginaParcelas(const ACuerpo: string): string;
begin
  Result := TPlantillas.Renderizar('proyecto.html').Replace(MarcadorProyecto, ACuerpo);
end;

function ListaTrabajos(const APagina: string): string;
var
  LTrabajo: TTrabajo;
begin
  Result := '<p class="resumen">' + Tr('Elige un trabajo de parcelas:') + '</p><ul class="lista-trabajos">';
  for LTrabajo in TRepositorioTrabajos.ListarPorNombre(TFabricaConexiones.Conexion, False) do
    if LTrabajo.Tipo = TipoTrabajoParcelas then
      Result := Result + '<li><a href="' + APagina + '?trabajo=' + IntToStr(LTrabajo.Id) + '">' + Esc(LTrabajo.Nombre) + '</a></li>';
  Result := Result + '</ul>';
end;

type
  /// <summary>Una porción de la tarta de tamaños: una carpeta directa de la raíz y su tamaño total.</summary>
  TPorcionTarta = record
    Nombre: string;
    Tamano: Int64;
  end;

/// <summary>
/// Tarta de tamaños del trabajo: cada carpeta directa de la raíz con su parte del total. Son las ocho más grandes;
/// el resto va junto. El tamaño de cada carpeta es el de su subárbol, así que no se cuenta nada dos veces.
/// </summary>
function Tarta(AId: Integer): string;
const
  MaximoPorciones = 8;
  Radio = 90;
var
  LRaiz, LRuta, LNombre, LTexto: string;
  LFilas: TArray<TArray<string>>;
  LFila: TArray<string>;
  LPorciones: TList<TPorcionTarta>;
  LPorcion: TPorcionTarta;
  LTotal, LResto: Int64;
  LAngulo, LFraccion, LSiguiente: Double;
  LInicio, LFin: string;
  LSvg, LLeyenda: TStringBuilder;
  I, LRestantes: Integer;

  function Coordenadas(AAngulo: Double): string;
  begin
    Result := FormatFloat('0.00', 100 + Radio * Cos(AAngulo), TFormatSettings.Invariant) + ',' +
      FormatFloat('0.00', 100 + Radio * Sin(AAngulo), TFormatSettings.Invariant);
  end;
begin
  Result := '';
  if not TDatosParcelas.RaizDelTrabajo(AId, LRaiz) then
    Exit;
  LRaiz := ExcludeTrailingPathDelimiter(LRaiz);
  LFilas := TDatosParcelas.CarpetasConTamano(AId);
  LPorciones := TList<TPorcionTarta>.Create;
  LSvg := TStringBuilder.Create;
  LLeyenda := TStringBuilder.Create;
  try
    for LFila in LFilas do
    begin
      LRuta := LFila[0];
      // Solo las carpetas directas de la raíz: la ruta es la raíz, una barra y un nombre sin más barras.
      if not SameText(Copy(LRuta, 1, Length(LRaiz) + 1), LRaiz + '\') then
        Continue;
      LNombre := Copy(LRuta, Length(LRaiz) + 2, MaxInt);
      if (LNombre = '') or (Pos('\', LNombre) > 0) then
        Continue;
      LPorcion.Nombre := LNombre;
      LPorcion.Tamano := StrToInt64Def(LFila[1], 0);
      LPorciones.Add(LPorcion);
    end;
    LTotal := 0;
    for LPorcion in LPorciones do
      Inc(LTotal, LPorcion.Tamano);
    if LTotal <= 0 then
      Exit;
    LPorciones.Sort(TComparer<TPorcionTarta>.Construct(
      function(const A, B: TPorcionTarta): Integer
      begin
        Result := CompareValue(B.Tamano, A.Tamano);
      end));
    if LPorciones.Count > MaximoPorciones then
    begin
      LResto := 0;
      LRestantes := Integer(LPorciones.Count) - MaximoPorciones;
      for I := Integer(LPorciones.Count) - 1 downto MaximoPorciones do
      begin
        Inc(LResto, LPorciones[I].Tamano);
        LPorciones.Delete(I);
      end;
      LPorcion.Nombre := TrF('Resto (%d carpetas)', [LRestantes]);
      LPorcion.Tamano := LResto;
      LPorciones.Add(LPorcion);
    end;

    LSvg.Append('<svg class="tarta-svg" viewBox="0 0 200 200" width="220" height="220" style="max-width:100%;height:auto" ' +
      'role="img" aria-label="' + Tr('Tamaño por carpeta') + '">');
    LAngulo := -Pi / 2;
    for I := 0 to Integer(LPorciones.Count) - 1 do
    begin
      LPorcion := LPorciones[I];
      // Matiz repartido por las porciones; el resto va en gris.
      if I = LPorciones.Count - 1 then
        LInicio := 'hsl(0 0% 70%)'
      else
        LInicio := 'hsl(' + IntToStr(I * 360 div MaximoPorciones) + ' 65% 55%)';
      LFraccion := LPorcion.Tamano / LTotal;
      if LPorciones.Count = 1 then
        LSvg.Append('<circle cx="100" cy="100" r="90" fill="' + LInicio + '"/>')
      else
      begin
        LSiguiente := LAngulo + LFraccion * 2 * Pi;
        LFin := Coordenadas(LAngulo);
        LInicio := Coordenadas(LSiguiente);
        LSvg.Append('<path d="M100,100 L' + LFin + ' A90,90 0 ' + IfThen(LFraccion > 0.5, '1', '0') + ',1 ' +
          LInicio + ' Z" fill="' + IfThen(I = LPorciones.Count - 1, 'hsl(0 0% 70%)',
          'hsl(' + IntToStr(I * 360 div MaximoPorciones) + ' 65% 55%)') + '"/>');
        LAngulo := LSiguiente;
      end;
      LLeyenda.Append('<li><span class="muestra" style="background:' + IfThen(I = LPorciones.Count - 1,
        'hsl(0 0% 70%)', 'hsl(' + IntToStr(I * 360 div MaximoPorciones) + ' 65% 55%)') + '"></span> ' +
        Esc(LPorcion.Nombre) + ' · ' + Esc(TFormato.Tamano(LPorcion.Tamano)) + ' (' +
        IntToStr(Round(100 * LFraccion)) + ' %)</li>');
    end;
    LSvg.Append('</svg>');
    LTexto := '<figure class="tarta" style="display:flex;gap:1rem;flex-wrap:wrap;align-items:center">' +
      LSvg.ToString + '<ul class="leyenda-tarta" style="list-style:none;padding:0;margin:0">' + LLeyenda.ToString +
      '</ul></figure>';
    Result := '<h4>' + Tr('Tamaño por carpeta') + '</h4>' + LTexto;
  finally
    LSvg.Free;
    LLeyenda.Free;
    LPorciones.Free;
  end;
end;

function Resumen(AId: Integer): string;
var
  LTotales: TArray<string>;
  LCarpetas: string;
begin
  LTotales := TDatosParcelas.TotalesDeArchivos(AId);
  LCarpetas := TDatosParcelas.NumeroDeCarpetas(AId);
  Result := '<dl class="datos"><div class="dato"><dt>' + Tr('Carpetas') + '</dt><dd>' + LCarpetas +
    '</dd></div><div class="dato"><dt>' + Tr('Archivos') + '</dt><dd>' + LTotales[0] +
    '</dd></div><div class="dato"><dt>' + Tr('Contenidos distintos (hash)') + '</dt><dd>' + LTotales[2] +
    '</dd></div><div class="dato"><dt>' + Tr('Tamaño total') + '</dt><dd>' +
    Esc(TFormato.Tamano(StrToInt64(LTotales[1]))) + '</dd></div></dl>';
end;

class function TControladorParcelas.DentroDeCopiasDelPadre(const ARutas, AFirmasPadre: TArray<string>;
  ACopiasFirmaPadre: Integer): Boolean;
var
  I, J: Integer;
begin
  Result := False;
  if (Length(ARutas) < 2) or (Length(AFirmasPadre) <> Length(ARutas)) or (ACopiasFirmaPadre < 2) then
    Exit;
  for I := 0 to Integer(High(ARutas)) do
  begin
    if (AFirmasPadre[I] = '') or (AFirmasPadre[I] <> AFirmasPadre[0]) then
      Exit;
    for J := 0 to I - 1 do
      if SameText(ExtractFileDir(ARutas[I]), ExtractFileDir(ARutas[J])) then
        Exit;
  end;
  Result := True;
end;

/// <summary>
/// Grupos de carpetas con la misma firma. Con ATodas = False, solo los más altos: se oculta un grupo cuando sus
/// carpetas están, una en cada una, dentro de carpetas padre que son copias entre sí (DentroDeCopiasDelPadre).
/// </summary>
function Grupos(AId: Integer; ATodas: Boolean; AMinimo, AMaximo: Integer; out AMostrados: Integer): string;
var
  LFilas: TArray<TArray<string>>;
  LFila: TArray<string>;
  LPorFirma: TObjectDictionary<string, TList<TCarpetaParcela>>;
  LFirmasEnOrden: TList<string>;
  LFirmaPorRuta: TDictionary<string, string>;
  LCarpeta: TCarpetaParcela;
  LMiembros: TList<TCarpetaParcela>;
  LFirma, LFirmaPadre: string;
  LAlta: Boolean;
  LRutas, LFirmasPadre: TArray<string>;
  LPadres: TList<TCarpetaParcela>;
  I, LCopiasPadre: Integer;
begin
  AMostrados := 0;
  Result := '';
  LFilas := TDatosParcelas.CarpetasConFirma(AId);

  LFirmaPorRuta := TDictionary<string, string>.Create;
  LPorFirma := TObjectDictionary<string, TList<TCarpetaParcela>>.Create([doOwnsValues]);
  LFirmasEnOrden := TList<string>.Create;
  try
    for LFila in LFilas do
    begin
      LCarpeta.Id := StrToIntDef(LFila[0], 0);
      LCarpeta.Ruta := LFila[1];
      LCarpeta.Firma := LFila[2];
      LCarpeta.Archivos := StrToIntDef(LFila[3], 0);
      LCarpeta.Tamano := StrToInt64Def(LFila[4], 0);
      LFirmaPorRuta.AddOrSetValue(LowerCase(LCarpeta.Ruta), LCarpeta.Firma);
      if not LPorFirma.TryGetValue(LCarpeta.Firma, LMiembros) then
      begin
        LMiembros := TList<TCarpetaParcela>.Create;
        LPorFirma.Add(LCarpeta.Firma, LMiembros);
        LFirmasEnOrden.Add(LCarpeta.Firma);
      end;
      LMiembros.Add(LCarpeta);
    end;

    for LFirma in LFirmasEnOrden do
    begin
      LMiembros := LPorFirma[LFirma];
      if LMiembros.Count < 2 then
        Continue;
      // El filtro de archivos va antes del límite de grupos: así sale lo filtrado aunque no esté entre los más grandes.
      if not TControladorParcelas.EnRango(LMiembros[0].Archivos, AMinimo, AMaximo) then
        Continue;
      // Antes se comparaba la firma del padre con la de la propia carpeta, que nunca coinciden (la del padre incluye
      // la de la hija): todos los grupos salían como altos y las subcarpetas de dos copias se listaban aparte.
      SetLength(LRutas, LMiembros.Count);
      SetLength(LFirmasPadre, LMiembros.Count);
      for I := 0 to Integer(LMiembros.Count) - 1 do
      begin
        LRutas[I] := LMiembros[I].Ruta;
        if not LFirmaPorRuta.TryGetValue(LowerCase(ExtractFileDir(LMiembros[I].Ruta)), LFirmaPadre) then
          LFirmaPadre := '';
        LFirmasPadre[I] := LFirmaPadre;
      end;
      LCopiasPadre := 0;
      if (LFirmasPadre[0] <> '') and LPorFirma.TryGetValue(LFirmasPadre[0], LPadres) then
        LCopiasPadre := Integer(LPadres.Count);
      LAlta := not TControladorParcelas.DentroDeCopiasDelPadre(LRutas, LFirmasPadre, LCopiasPadre);
      if not ATodas and not LAlta then
        Continue;
      if AMostrados >= LimiteGrupos then
        Break;
      Inc(AMostrados);

      Result := Result + '<section class="grupo-duplicados"><h3>' + TrF('%d copias · %d archivos cada una · %s cada una · ' +
        'ahorro posible %s', [LMiembros.Count, LMiembros[0].Archivos, Esc(TFormato.Tamano(LMiembros[0].Tamano)),
        Esc(TFormato.Tamano(LMiembros[0].Tamano * (LMiembros.Count - 1)))]) + '</h3><ul>';
      for I := 0 to Integer(LMiembros.Count) - 1 do
        Result := Result + '<li><label><input type="checkbox" name="carpeta" value="' + IntToStr(LMiembros[I].Id) +
          '"> <code>' + Esc(LMiembros[I].Ruta) + '</code></label></li>';
      Result := Result + '</ul></section>';
    end;
  finally
    LFirmasEnOrden.Free;
    LPorFirma.Free;
    LFirmaPorRuta.Free;
  end;
end;

/// <summary>Envuelve los grupos en el formulario de quitar: marcar carpetas y revisarlas antes de enviarlas a la Papelera.</summary>
function FormularioQuitar(const AGrupos: string): string;
begin
  if AGrupos = '' then
    Exit('');
  // El texto de confirm va en un literal de JavaScript entre comillas simples: la traducción no puede llevar comillas.
  Result := '<form method="post" action="/parcelas/eliminar" onsubmit="return confirm(''' +
    Tr('¿Eliminar las carpetas duplicadas marcadas?') + ''');">' + AGrupos +
    '<p class="resumen">' + Tr('Marca las carpetas que quieras quitar. Se envían a la Papelera de reciclaje, así que se ' +
    'pueden recuperar. Nunca se quita la última copia de un contenido.') + '</p>' +
    '<button type="submit" class="peligro">' + Tr('Revisar carpetas marcadas') + '</button></form>';
end;

class function TControladorParcelas.EnRango(AArchivos, AMinimo, AMaximo: Integer): Boolean;
begin
  Result := ((AMinimo <= 0) or (AArchivos >= AMinimo)) and ((AMaximo <= 0) or (AArchivos <= AMaximo));
end;

/// <summary>Formulario del filtro por archivos por carpeta. Conserva el trabajo y todas=1.</summary>
function FormularioRango(AId: Integer; ATodas: Boolean; AMinimo, AMaximo: Integer): string;

  function Valor(ANumero: Integer): string;
  begin
    if ANumero > 0 then
      Result := IntToStr(ANumero)
    else
      Result := '';
  end;

begin
  Result := '<form method="get" action="/parcelas" class="ambito"><input type="hidden" name="trabajo" value="' +
    IntToStr(AId) + '">';
  if ATodas then
    Result := Result + '<input type="hidden" name="todas" value="1">';
  Result := Result + '<label>' + Tr('Archivos por carpeta, de') + ' <input type="number" name="min" min="0" value="' +
    Valor(AMinimo) + '" placeholder="' + Tr('sin mínimo') + '" aria-label="' + Tr('Mínimo de archivos por carpeta') +
    '" style="width:7em"></label> ' +
    '<label>' + Tr('a') + ' <input type="number" name="max" min="0" value="' + Valor(AMaximo) +
    '" placeholder="' + Tr('sin máximo') + '" aria-label="' + Tr('Máximo de archivos por carpeta') +
    '" style="width:7em"></label> ' +
    '<button type="submit">' + Tr('Filtrar') + '</button>';
  if (AMinimo > 0) or (AMaximo > 0) then
    Result := Result + ' <a href="/parcelas?trabajo=' + IntToStr(AId) + IfThen(ATodas, '&amp;todas=1', '') +
      '">' + Tr('Quitar el filtro') + '</a>';
  Result := Result + '</form>';
end;

/// <summary>Texto del rango para los avisos: «entre 10 y 500», «10 o más», «500 o menos».</summary>
function TextoRango(AMinimo, AMaximo: Integer): string;
begin
  if (AMinimo > 0) and (AMaximo > 0) then
    Result := TrF('entre %d y %d', [AMinimo, AMaximo])
  else if AMinimo > 0 then
    Result := TrF('%d o más', [AMinimo])
  else
    Result := TrF('%d o menos', [AMaximo]);
end;

class procedure TControladorParcelas.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId, LMostrados, LMinimo, LMaximo, LCambio: Integer;
  LTodas, LFiltro: Boolean;
  LTrabajo: TTrabajo;
  LCuerpo, LEnlace, LRango: string;
begin
  LId := StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0);
  LTodas := ParametroConsulta(ARequest, 'todas') = '1';
  LMinimo := Max(0, StrToIntDef(Trim(ParametroConsulta(ARequest, 'min')), 0));
  LMaximo := Max(0, StrToIntDef(Trim(ParametroConsulta(ARequest, 'max')), 0));
  // Un mínimo mayor que el máximo es un descuido al teclear: se dan la vuelta.
  if (LMaximo > 0) and (LMinimo > LMaximo) then
  begin
    LCambio := LMinimo;
    LMinimo := LMaximo;
    LMaximo := LCambio;
  end;
  LFiltro := (LMinimo > 0) or (LMaximo > 0);
  LRango := '';
  if LMinimo > 0 then
    LRango := LRango + '&amp;min=' + IntToStr(LMinimo);
  if LMaximo > 0 then
    LRango := LRango + '&amp;max=' + IntToStr(LMaximo);
  LCuerpo := '<h2>' + Tr('Carpetas duplicadas') + '</h2>';

  if LId <= 0 then
    LCuerpo := LCuerpo + ListaTrabajos('/parcelas')
  else
  begin
    try
      LTrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, LId);
    except
      on E: ETrabajoInvalido do
      begin
        LCuerpo := LCuerpo + '<p class="vacio">' + Esc(E.Message) + '</p>' + ListaTrabajos('/parcelas');
        AResponse.StatusCode := 404;
        AResponse.ContentType := TipoHtml;
        AResponse.Content := PaginaParcelas(LCuerpo);
        Exit;
      end;
    end;

    if LTrabajo.Tipo <> TipoTrabajoParcelas then
      LCuerpo := LCuerpo + '<p class="vacio">' + TrF('«%s» es un trabajo de código. Las carpetas duplicadas se calculan en ' +
        'los trabajos de parcelas.', [Esc(LTrabajo.Nombre)]) + '</p>' + ListaTrabajos('/parcelas')
    else
    begin
      if LTodas then
        LEnlace := '<a href="/parcelas?trabajo=' + IntToStr(LId) + LRango + '">' + Tr('Ver solo los grupos más altos') + '</a>'
      else
        LEnlace := '<a href="/parcelas?trabajo=' + IntToStr(LId) + '&amp;todas=1' + LRango +
          '">' + Tr('Incluir también las subcarpetas duplicadas') + '</a>';
      LCuerpo := LCuerpo + '<h3>' + Esc(LTrabajo.Nombre) + '</h3>' + Resumen(LId) + Tarta(LId) +
        '<p class="resumen">' + Tr('Dos carpetas son copias cuando tienen los mismos archivos, con el mismo nombre, tamaño y ' +
        'contenido, aunque se llamen distinto o estén en otra ruta.') + ' ' + LEnlace + '</p>';
      LCuerpo := LCuerpo + FormularioRango(LId, LTodas, LMinimo, LMaximo);
      LCuerpo := LCuerpo + FormularioQuitar(Grupos(LId, LTodas, LMinimo, LMaximo, LMostrados));
      if (LMostrados = 0) and LFiltro then
        LCuerpo := LCuerpo + '<p class="vacio">' + TrF('No hay carpetas duplicadas con %s archivos por carpeta.',
          [TextoRango(LMinimo, LMaximo)]) + '</p>'
      else if LMostrados = 0 then
        LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No hay carpetas duplicadas en este trabajo.') + '</p>'
      else if LFiltro and (LMostrados < LimiteGrupos) then
        LCuerpo := LCuerpo + '<p class="resumen">' + IfThen(LMostrados = 1, TrF('%d grupo con %s archivos por carpeta.',
          [LMostrados, TextoRango(LMinimo, LMaximo)]), TrF('%d grupos con %s archivos por carpeta.',
          [LMostrados, TextoRango(LMinimo, LMaximo)])) + '</p>'
      else if LMostrados >= LimiteGrupos then
        LCuerpo := LCuerpo + '<p class="aviso">' + TrF('Se muestran los primeros %d grupos.', [LimiteGrupos]) + '</p>';
    end;
  end;

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaParcelas(LCuerpo);
end;

type
  /// <summary>Qué pasa con una carpeta marcada: Motivo vacío significa que se puede quitar.</summary>
  TDecisionParcela = record
    Id: Integer;
    Ruta: string;
    Motivo: string;
  end;

function IdsCarpeta(ARequest: TWebRequest): TArray<Integer>;
var
  LTexto: string;
  LId: Integer;
  LLista: TArray<Integer>;
begin
  LLista := nil;
  for LTexto in ParametrosCuerpo(ARequest, 'carpeta') do
  begin
    LId := StrToIntDef(LTexto, 0);
    if LId > 0 then
    begin
      SetLength(LLista, Length(LLista) + 1);
      LLista[High(LLista)] := LId;
    end;
  end;
  Result := LLista;
end;

/// <summary>
/// Valora cada carpeta marcada con los datos de la base, nunca con la ruta que envía el cliente. Además de los
/// motivos habituales, nunca deja un contenido sin copias: cada trabajo y firma cuenta con una copia menos de las
/// que tiene, y las marcas de más se rechazan.
/// </summary>
function ValorarParcelas(const AIds: TArray<Integer>): TArray<TDecisionParcela>;
var
  LId: Integer;
  LFilas: TArray<TArray<string>>;
  LFila: TArray<string>;
  LDecision: TDecisionParcela;
  LRaiz, LClave: string;
  LRestantes: Integer;
  LQuedan: TDictionary<string, Integer>;
  LLista: TList<TDecisionParcela>;
begin
  LLista := TList<TDecisionParcela>.Create;
  LQuedan := TDictionary<string, Integer>.Create;
  try
    for LId in AIds do
    begin
      LDecision.Id := LId;
      LDecision.Ruta := '';
      LDecision.Motivo := '';
      LFilas := TDatosParcelas.CarpetaConSuTrabajo(LId);
      if Length(LFilas) = 0 then
        LDecision.Motivo := Tr('ya no está en el índice')
      else
      begin
        LFila := LFilas[0];
        LDecision.Ruta := LFila[0];
        LRaiz := IncludeTrailingPathDelimiter(LFila[2]);
        if LFila[3] <> TipoTrabajoParcelas then
          LDecision.Motivo := Tr('no es un trabajo de parcelas')
        else if SameText(LDecision.Ruta, LFila[2]) or
          not SameText(Copy(LDecision.Ruta, 1, Length(LRaiz)), LRaiz) then
          LDecision.Motivo := Tr('no es una carpeta dentro de la raíz del trabajo')
        else if not TDirectory.Exists(LDecision.Ruta) then
          LDecision.Motivo := Tr('no existe en el disco')
        else
        begin
          LClave := LFila[4] + '|' + LFila[1];
          if not LQuedan.TryGetValue(LClave, LRestantes) then
          begin
            LRestantes := StrToIntDef(TDatosParcelas.CopiasConFirma(StrToInt(LFila[4]), LFila[1]), 0) - 1;
          end;
          if LRestantes <= 0 then
            LDecision.Motivo := Tr('es la última copia de este contenido')
          else
            Dec(LRestantes);
          LQuedan.AddOrSetValue(LClave, LRestantes);
        end;
      end;
      LLista.Add(LDecision);
    end;
    Result := LLista.ToArray;
  finally
    LQuedan.Free;
    LLista.Free;
  end;
end;

class procedure TControladorParcelas.Eliminar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LIds: TArray<Integer>;
  LDecisiones: TArray<TDecisionParcela>;
  LDecision: TDecisionParcela;
  LCuerpo, LFilas, LOcultos, LEstado, LError: string;
  LCuenta: Integer;
begin
  LCuerpo := '<p><a href="/parcelas">' + Tr('← Volver a las carpetas duplicadas') + '</a></p>';
  LIds := IdsCarpeta(ARequest);
  if TBases.HayTrabajosActivos then
    LCuerpo := LCuerpo + '<p class="aviso">' + Tr('No se puede quitar mientras haya indexaciones o vaciados en curso.') +
      '</p>'
  else if Length(LIds) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No has marcado ninguna carpeta.') + '</p>'
  else
  begin
    LDecisiones := ValorarParcelas(LIds);
    if ParametroCuerpo(ARequest, 'confirmar') <> '1' then
    begin
      // Primero se revisa. Nada se envía hasta confirmar.
      LCuenta := 0;
      LOcultos := '';
      LFilas := '';
      for LDecision in LDecisiones do
      begin
        if LDecision.Motivo = '' then
        begin
          Inc(LCuenta);
          LOcultos := LOcultos + '<input type="hidden" name="carpeta" value="' + IntToStr(LDecision.Id) + '">';
          LEstado := Tr('se enviará a la Papelera');
        end
        else
          LEstado := TrF('no se puede: %s', [LDecision.Motivo]);
        LFilas := LFilas + '<tr><td><code>' + Esc(LDecision.Ruta) + '</code></td><td>' + Esc(LEstado) + '</td></tr>';
      end;
      LCuerpo := LCuerpo + '<h2>' + Tr('Carpetas a quitar') + '</h2><table class="tabla"><thead><tr><th>' + Tr('Carpeta') +
        '</th><th>' + Tr('Estado') + '</th></tr></thead><tbody>' + LFilas + '</tbody></table>';
      if LCuenta > 0 then
        LCuerpo := LCuerpo + '<form method="post" action="/parcelas/eliminar" onsubmit="return confirm(''' +
          Tr('¿Eliminar las carpetas duplicadas marcadas?') + ''');">' + LOcultos +
          '<input type="hidden" name="confirmar" value="1"><button type="submit" class="peligro">' +
          TrF('Enviar %d carpeta(s) a la Papelera', [LCuenta]) + '</button> <a href="/parcelas">' + Tr('Cancelar') +
          '</a></form>'
      else
        LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Ninguna de las carpetas marcadas se puede quitar.') + '</p>';
    end
    else
    begin
      // Confirmado: las decisiones se recalculan y se aplican solo a las que siguen siendo válidas.
      LFilas := '';
      for LDecision in LDecisiones do
        if LDecision.Motivo <> '' then
          LFilas := LFilas + '<li>' + TrF('No quitada <code>%s</code>: %s', [Esc(LDecision.Ruta), Esc(LDecision.Motivo)]) +
            '</li>'
        else if TPapelera.Enviar(LDecision.Ruta, LError) then
          LFilas := LFilas + '<li>' + TrF('Enviada a la Papelera: <code>%s</code>', [Esc(LDecision.Ruta)]) + '</li>'
        else
          LFilas := LFilas + '<li>' + TrF('Error con <code>%s</code>: %s', [Esc(LDecision.Ruta), Esc(LError)]) + '</li>';
      LCuerpo := LCuerpo + '<h2>' + Tr('Resultado') + '</h2><ul>' + LFilas + '</ul><p class="aviso">' + Tr('Vuelve a indexar ' +
        'el trabajo (Trabajos → Indexar) para actualizar los duplicados.') + '</p>';
    end;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaParcelas('<h2>' + Tr('Quitar carpetas duplicadas') + '</h2>' + LCuerpo);
end;

/// <summary>Cuántas carpetas hay en la rama de ARuta, contando la propia raíz de la rama.</summary>
function TamanoRama(const ARuta: string; const ATodas: TArray<TArray<string>>): Integer;
var
  LPrefijo: string;
  LFila: TArray<string>;
begin
  LPrefijo := LowerCase(ARuta) + '\';
  Result := 0;
  // La propia carpeta cuenta: su ruta + '\' empieza igual que el prefijo.
  for LFila in ATodas do
    if StartsText(LPrefijo, LowerCase(LFila[1]) + '\') then
      Inc(Result);
end;

class procedure TControladorParcelas.Vacias(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
  LTrabajo: TTrabajo;
  LFilas: TArray<TArray<string>>;
  LFila: TArray<string>;
  LVacias: TDictionary<string, Boolean>;
  LRamas, LCarpetas, LTamano: Integer;
  LTablas, LCuerpo: string;
begin
  LId := StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0);
  LCuerpo := '<h2>' + Tr('Carpetas vacías') + '</h2>';
  if LId <= 0 then
    LCuerpo := LCuerpo + ListaTrabajos('/parcelas/vacias')
  else
  begin
    try
      LTrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, LId);
    except
      on E: ETrabajoInvalido do
      begin
        LCuerpo := LCuerpo + '<p class="vacio">' + Esc(E.Message) + '</p>' + ListaTrabajos('/parcelas/vacias');
        AResponse.StatusCode := 404;
        AResponse.ContentType := TipoHtml;
        AResponse.Content := PaginaParcelas(LCuerpo);
        Exit;
      end;
    end;

    if LTrabajo.Tipo <> TipoTrabajoParcelas then
      LCuerpo := LCuerpo + '<p class="vacio">' + TrF('«%s» es un trabajo de código.', [Esc(LTrabajo.Nombre)]) + '</p>' +
        ListaTrabajos('/parcelas/vacias')
    else
    begin
      // Vacías = sin archivos en toda su rama. Solo se muestra la carpeta más alta de cada rama vacía.
      LFilas := TDatosParcelas.CarpetasVacias(LId);
      LVacias := TDictionary<string, Boolean>.Create;
      try
        for LFila in LFilas do
          if not SameText(LFila[1], LTrabajo.RutaRaiz) then
            LVacias.AddOrSetValue(LowerCase(LFila[1]), True);
        LRamas := 0;
        LCarpetas := 0;
        LTablas := '';
        for LFila in LFilas do
        begin
          if SameText(LFila[1], LTrabajo.RutaRaiz) or LVacias.ContainsKey(LowerCase(ExtractFileDir(LFila[1]))) then
            Continue;
          LTamano := TamanoRama(LFila[1], LFilas);
          Inc(LRamas);
          Inc(LCarpetas, LTamano);
          LTablas := LTablas + '<tr><td><input type="checkbox" name="carpeta" value="' + LFila[0] +
            '" aria-label="' + TrF('Quitar la rama %s', [Esc(LFila[1])]) + '"></td><td><code>' + Esc(LFila[1]) + '</code></td><td>' +
            IntToStr(LTamano) + '</td></tr>';
        end;
      finally
        LVacias.Free;
      end;

      LCuerpo := LCuerpo + '<h3>' + Esc(LTrabajo.Nombre) + '</h3>';
      if LRamas = 0 then
        LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No hay carpetas vacías en este trabajo.') + '</p>'
      else
        LCuerpo := LCuerpo + '<p class="resumen">' + TrF('%d ramas vacías, %d carpetas en total. Marca una rama para ' +
          'quitarla entera: se incluyen todas sus subcarpetas.', [LRamas, LCarpetas]) + '</p>' +
          '<form method="post" action="/parcelas/vacias/eliminar" onsubmit="return confirm(''' +
          Tr('¿Quitar las carpetas vacías marcadas?') + ''');"><table class="tabla"><thead><tr><th>' + Tr('Quitar') +
          '</th><th>' + Tr('Rama') + '</th><th>' + Tr('Carpetas') + '</th></tr></thead><tbody>' + LTablas + '</tbody></table>' +
          '<button type="submit" class="peligro">' + Tr('Revisar ramas marcadas') + '</button></form>';
    end;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaParcelas(LCuerpo);
end;

/// <summary>
/// Valora cada rama marcada. Una rama es válida solo si está entera vacía en el disco ahora mismo: si alguien ha
/// añadido algo, o si algún archivo excluido del índice está dentro, se rechaza.
/// </summary>
function ValorarVacias(const AIds: TArray<Integer>): TArray<TDecisionParcela>;
var
  LId, I, J: Integer;
  LFilas: TArray<TArray<string>>;
  LDecision: TDecisionParcela;
  LLista: TList<TDecisionParcela>;
begin
  LLista := TList<TDecisionParcela>.Create;
  try
    for LId in AIds do
    begin
      LDecision.Id := LId;
      LDecision.Ruta := '';
      LDecision.Motivo := '';
      LFilas := TDatosParcelas.VaciaConSuTrabajo(LId);
      if Length(LFilas) = 0 then
        LDecision.Motivo := Tr('ya no está en el índice')
      else
      begin
        LDecision.Ruta := LFilas[0][0];
        if LFilas[0][2] <> TipoTrabajoParcelas then
          LDecision.Motivo := Tr('no es un trabajo de parcelas')
        else if SameText(LDecision.Ruta, LFilas[0][1]) or
          not StartsText(LowerCase(IncludeTrailingPathDelimiter(LFilas[0][1])), LowerCase(LDecision.Ruta)) then
          LDecision.Motivo := Tr('no es una carpeta dentro de la raíz del trabajo')
        else if LFilas[0][3] <> '0' then
          LDecision.Motivo := Tr('tiene archivos según el último índice')
        else if not TDirectory.Exists(LDecision.Ruta) then
          LDecision.Motivo := Tr('no existe en el disco')
        // Las subcarpetas vacías son parte de la rama; un archivo (aunque esté excluido del índice) la hace no vacía.
        else if Length(TDirectory.GetFiles(LDecision.Ruta, '*', TSearchOption.soAllDirectories)) > 0 then
          LDecision.Motivo := Tr('tiene archivos ahora: vuelve a indexar el trabajo');
      end;
      LLista.Add(LDecision);
    end;

    // Dos ramas marcadas, una dentro de la otra: se quita la de arriba, la de dentro no se toca.
    for I := 0 to Integer(LLista.Count) - 1 do
    begin
      if LLista[I].Motivo <> '' then
        Continue;
      for J := 0 to Integer(LLista.Count) - 1 do
        if (I <> J) and (LLista[J].Motivo = '') and
          StartsText(LowerCase(LLista[J].Ruta) + '\', LowerCase(LLista[I].Ruta)) then
        begin
          LDecision := LLista[I];
          LDecision.Motivo := Tr('está dentro de otra rama marcada');
          LLista[I] := LDecision;
          Break;
        end;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

/// <summary>Tamaño legible: B, KB, MB o GB.</summary>
function TamanoLegibleCubierta(ABytes: Int64): string;
begin
  if ABytes >= Int64(1024) * 1024 * 1024 then
    Result := FormatFloat('0.0', ABytes / (1024.0 * 1024 * 1024)) + ' GB'
  else if ABytes >= 1024 * 1024 then
    Result := FormatFloat('0.0', ABytes / (1024.0 * 1024)) + ' MB'
  else if ABytes >= 1024 then
    Result := FormatFloat('0.0', ABytes / 1024.0) + ' KB'
  else
    Result := IntToStr(ABytes) + ' B';
end;

class procedure TControladorParcelas.Cubiertas(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
  LTrabajo: TTrabajo;
  LCubiertas: TArray<TCarpetaCubierta>;
  LCubierta: TCarpetaCubierta;
  LCopia: TCopiaEn;
  LCuerpo, LFilas, LCopias: string;
  LTotal: Int64;
begin
  LId := StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0);
  LCuerpo := '<h2>' + Tr('Carpetas cubiertas') + '</h2><p class="resumen">' + Tr('Una carpeta está cubierta cuando cada ' +
    'uno de sus archivos (también los de sus subcarpetas) tiene otra copia igual fuera de ella, aunque esas copias estén ' +
    'repartidas en sitios distintos: se puede quitar sin perder nada. Solo sale la carpeta más alta de cada rama cubierta. ' +
    'Se calcula con el último índice: antes de quitar nada se vuelve a comprobar, y también en el disco.') + '</p>';
  if LId <= 0 then
    LCuerpo := LCuerpo + ListaTrabajos('/parcelas/cubiertas')
  else
  begin
    try
      LTrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, LId);
    except
      on E: ETrabajoInvalido do
      begin
        AResponse.StatusCode := 404;
        AResponse.ContentType := TipoHtml;
        AResponse.Content := PaginaParcelas(LCuerpo + '<p class="vacio">' + Esc(E.Message) + '</p>' +
          ListaTrabajos('/parcelas/cubiertas'));
        Exit;
      end;
    end;
    if LTrabajo.Tipo <> TipoTrabajoParcelas then
      LCuerpo := LCuerpo + '<p class="vacio">' + TrF('«%s» es un trabajo de código.', [Esc(LTrabajo.Nombre)]) + '</p>' +
        ListaTrabajos('/parcelas/cubiertas')
    else
    begin
      LCubiertas := TCarpetasCubiertas.Listar(LId);
      LCuerpo := LCuerpo + '<h3>' + Esc(LTrabajo.Nombre) + '</h3>';
      if Length(LCubiertas) = 0 then
        LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No hay carpetas cubiertas en este trabajo.') + '</p>'
      else
      begin
        LFilas := '';
        LTotal := 0;
        for LCubierta in LCubiertas do
        begin
          Inc(LTotal, LCubierta.Tamano);
          LCopias := '';
          for LCopia in LCubierta.CopiasEn do
            LCopias := LCopias + '<li><code>' + Esc(LCopia.Carpeta) + '</code> (' + IntToStr(LCopia.Archivos) + ')</li>';
          LFilas := LFilas + '<tr><td><input type="checkbox" name="carpeta" value="' + IntToStr(LCubierta.Id) +
            '" aria-label="' + TrF('Quitar %s', [Esc(LCubierta.Ruta)]) + '"></td><td><code>' + Esc(LCubierta.Ruta) + '</code></td><td>' +
            IntToStr(LCubierta.Archivos) + '</td><td>' + TamanoLegibleCubierta(LCubierta.Tamano) + '</td><td><ul>' +
            LCopias + '</ul></td></tr>';
        end;
        LCuerpo := LCuerpo + '<p class="resumen">' + TrF('%d carpetas cubiertas, %s en total. «Copias en» son las carpetas ' +
          'que más copias tienen de sus archivos (entre paréntesis, cuántos).', [Length(LCubiertas),
          TamanoLegibleCubierta(LTotal)]) + '</p><form method="post" action="/parcelas/cubiertas/eliminar">' +
          '<table class="tabla"><thead><tr><th>' + Tr('Quitar') + '</th><th>' + Tr('Carpeta') + '</th><th>' + Tr('Archivos') +
          '</th><th>' + Tr('Tamaño') + '</th><th>' + Tr('Copias en') + '</th></tr></thead><tbody>' + LFilas +
          '</tbody></table>' +
          '<button type="submit" class="peligro">' + Tr('Revisar las marcadas') + '</button></form>';
      end;
    end;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaParcelas(LCuerpo);
end;

class procedure TControladorParcelas.EliminarCubiertas(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LIds: TArray<Integer>;
  LDecisiones: TArray<TDecisionCubierta>;
  LDecision: TDecisionCubierta;
  LCuerpo, LFilas, LOcultos, LEstado, LError: string;
  LCuenta: Integer;
begin
  LCuerpo := '<p><a href="/parcelas/cubiertas">' + Tr('← Volver a las carpetas cubiertas') + '</a></p>';
  LIds := IdsCarpeta(ARequest);
  if TBases.HayTrabajosActivos then
    LCuerpo := LCuerpo + '<p class="aviso">' + Tr('No se puede quitar mientras haya indexaciones o vaciados en curso.') +
      '</p>'
  else if Length(LIds) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No has marcado ninguna carpeta.') + '</p>'
  else
  begin
    // Se valora en el orden marcado: lo aprobado ya no cuenta como copia para las siguientes.
    LDecisiones := TCarpetasCubiertas.Valorar(LIds);
    if ParametroCuerpo(ARequest, 'confirmar') <> '1' then
    begin
      LCuenta := 0;
      LOcultos := '';
      LFilas := '';
      for LDecision in LDecisiones do
      begin
        if LDecision.Motivo = '' then
        begin
          Inc(LCuenta);
          LOcultos := LOcultos + '<input type="hidden" name="carpeta" value="' + IntToStr(LDecision.Id) + '">';
          LEstado := Tr('se enviará a la Papelera');
        end
        else
          LEstado := TrF('no se puede: %s', [LDecision.Motivo]);
        LFilas := LFilas + '<tr><td><code>' + Esc(LDecision.Ruta) + '</code></td><td>' + Esc(LEstado) + '</td></tr>';
      end;
      LCuerpo := LCuerpo + '<h2>' + Tr('Carpetas a quitar') + '</h2><table class="tabla"><thead><tr><th>' + Tr('Carpeta') +
        '</th><th>' + Tr('Estado') + '</th></tr></thead><tbody>' + LFilas + '</tbody></table>';
      if LCuenta > 0 then
        LCuerpo := LCuerpo + '<form method="post" action="/parcelas/cubiertas/eliminar" onsubmit="return confirm(' +
          '''' + Tr('¿Enviar a la Papelera las carpetas cubiertas marcadas?') + ''');">' + LOcultos +
          '<input type="hidden" name="confirmar" value="1"><button type="submit" class="peligro">' +
          TrF('Enviar %d carpeta(s) a la Papelera', [LCuenta]) + '</button> <a href="/parcelas/cubiertas">' + Tr('Cancelar') +
          '</a></form>'
      else
        LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Ninguna de las carpetas marcadas se puede quitar.') + '</p>';
    end
    else
    begin
      // Confirmado: se vuelve a valorar todo (índice y disco) y solo se quita lo que sigue siendo válido.
      LFilas := '';
      for LDecision in LDecisiones do
        if LDecision.Motivo <> '' then
          LFilas := LFilas + '<li>' + TrF('No quitada <code>%s</code>: %s', [Esc(LDecision.Ruta), Esc(LDecision.Motivo)]) +
            '</li>'
        else if TPapelera.Enviar(LDecision.Ruta, LError) then
          LFilas := LFilas + '<li>' + TrF('Enviada a la Papelera: <code>%s</code>', [Esc(LDecision.Ruta)]) + '</li>'
        else
          LFilas := LFilas + '<li>' + TrF('Error con <code>%s</code>: %s', [Esc(LDecision.Ruta), Esc(LError)]) + '</li>';
      LCuerpo := LCuerpo + '<h2>' + Tr('Resultado') + '</h2><ul>' + LFilas + '</ul><p class="aviso">' + Tr('Vuelve a indexar ' +
        'el trabajo (Trabajos → Indexar) para actualizar las carpetas cubiertas y los duplicados.') + '</p>';
    end;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaParcelas('<h2>' + Tr('Quitar carpetas cubiertas') + '</h2>' + LCuerpo);
end;

class procedure TControladorParcelas.EliminarVacias(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LIds: TArray<Integer>;
  LDecisiones: TArray<TDecisionParcela>;
  LDecision: TDecisionParcela;
  LCuerpo, LFilas, LOcultos, LEstado, LError: string;
  LCuenta: Integer;
begin
  LCuerpo := '<p><a href="/parcelas/vacias">' + Tr('← Volver a las carpetas vacías') + '</a></p>';
  LIds := IdsCarpeta(ARequest);
  if TBases.HayTrabajosActivos then
    LCuerpo := LCuerpo + '<p class="aviso">' + Tr('No se puede quitar mientras haya indexaciones o vaciados en curso.') +
      '</p>'
  else if Length(LIds) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No has marcado ninguna rama.') + '</p>'
  else
  begin
    LDecisiones := ValorarVacias(LIds);
    if ParametroCuerpo(ARequest, 'confirmar') <> '1' then
    begin
      LCuenta := 0;
      LOcultos := '';
      LFilas := '';
      for LDecision in LDecisiones do
      begin
        if LDecision.Motivo = '' then
        begin
          Inc(LCuenta);
          LOcultos := LOcultos + '<input type="hidden" name="carpeta" value="' + IntToStr(LDecision.Id) + '">';
          LEstado := Tr('se enviará a la Papelera con todas sus subcarpetas');
        end
        else
          LEstado := TrF('no se puede: %s', [LDecision.Motivo]);
        LFilas := LFilas + '<tr><td><code>' + Esc(LDecision.Ruta) + '</code></td><td>' + Esc(LEstado) + '</td></tr>';
      end;
      LCuerpo := LCuerpo + '<h2>' + Tr('Ramas a quitar') + '</h2><table class="tabla"><thead><tr><th>' + Tr('Rama') +
        '</th><th>' + Tr('Estado') + '</th></tr></thead><tbody>' + LFilas + '</tbody></table>';
      if LCuenta > 0 then
        LCuerpo := LCuerpo + '<form method="post" action="/parcelas/vacias/eliminar" onsubmit="return confirm(''' +
          Tr('¿Quitar las carpetas vacías marcadas?') + ''');">' + LOcultos +
          '<input type="hidden" name="confirmar" value="1"><button type="submit" class="peligro">' +
          TrF('Enviar %d rama(s) a la Papelera', [LCuenta]) + '</button> <a href="/parcelas/vacias">' + Tr('Cancelar') +
          '</a></form>'
      else
        LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Ninguna de las ramas marcadas se puede quitar.') + '</p>';
    end
    else
    begin
      LFilas := '';
      for LDecision in LDecisiones do
        if LDecision.Motivo <> '' then
          LFilas := LFilas + '<li>' + TrF('No quitada <code>%s</code>: %s', [Esc(LDecision.Ruta), Esc(LDecision.Motivo)]) +
            '</li>'
        else if TPapelera.Enviar(LDecision.Ruta, LError) then
          LFilas := LFilas + '<li>' + TrF('Enviada a la Papelera: <code>%s</code>', [Esc(LDecision.Ruta)]) + '</li>'
        else
          LFilas := LFilas + '<li>' + TrF('Error con <code>%s</code>: %s', [Esc(LDecision.Ruta), Esc(LError)]) + '</li>';
      LCuerpo := LCuerpo + '<h2>' + Tr('Resultado') + '</h2><ul>' + LFilas + '</ul><p class="aviso">' + Tr('Vuelve a indexar ' +
        'el trabajo (Trabajos → Indexar) para actualizar las carpetas vacías.') + '</p>';
    end;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaParcelas('<h2>' + Tr('Quitar carpetas vacías') + '</h2>' + LCuerpo);
end;

end.
