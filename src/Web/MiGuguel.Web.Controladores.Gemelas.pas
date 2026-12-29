// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Gemelas;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Página /gemelas: parejas de carpetas con archivos del mismo nombre, iguales o muy parecidos. El cálculo solo se
  /// hace con go=1, porque leer el contenido de muchos archivos puede tardar.
  /// </summary>
  TControladorGemelas = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Archivos con el mismo nombre en dos carpetas gemelas (parámetros a y b: ids de carpeta).</summary>
    class procedure Pareja(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Diferencias línea a línea entre dos archivos (parámetros a y b: ids de archivo).</summary>
    class procedure Comparar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Las mismas diferencias como texto descargable.</summary>
    class procedure Parche(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Carpetas marcadas: primero las revisa; con confirmar=1 las envía a la Papelera de reciclaje.</summary>
    class procedure Eliminar(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Diagnostics,
  System.IOUtils,
  System.Math,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Diferencias,
  MiGuguel.Busqueda.Gemelas,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Papelera,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorGemelas = '<!--GEMELAS-->';
  UmbralPorDefecto = 90;
  MinimoPorDefecto = 80;
  MaximoResultados = 200;

function Esc(const ATexto: string): string;
begin
  Result := TBuscador.EscaparHtml(ATexto);
end;

function Marcado(AActivo: Boolean): string;
begin
  if AActivo then
    Result := ' checked'
  else
    Result := '';
end;

function Formulario(const ACriterios: TCriteriosGemelas): string;
begin
  Result := '<form class="filtros-gemelas" method="get" action="/gemelas">' +
    '<fieldset><legend>' + Tr('Un par de archivos con el mismo nombre cuenta si cumple:') + '</legend>' +
    '<label class="casilla"><input type="checkbox" name="fecha" value="1"' + Marcado(ACriterios.Fecha) +
    '> ' + Tr('La misma fecha de modificación') + '</label>' +
    '<label class="casilla"><input type="checkbox" name="tamano" value="1"' + Marcado(ACriterios.Tamano) +
    '> ' + Tr('El mismo tamaño') + '</label>' +
    '<label class="casilla"><input type="checkbox" name="contenido" value="1"' + Marcado(ACriterios.Contenido) +
    '> ' + Tr('El mismo contenido (idéntico)') + '</label>' +
    '<label class="casilla"><input type="checkbox" name="parecido" value="1"' + Marcado(ACriterios.Parecido) +
    '> ' + TrF('Contenido parecido, desde %s %% de líneas en común', ['<input type="number" name="umbral" min="1" ' +
    'max="100" value="' + IntToStr(ACriterios.UmbralParecido) + '" class="pequeno">']) + '</label>' +
    '<p class="meta">' + Tr('Sin ningún criterio, cuenta solo que tengan el mismo nombre.') + '</p></fieldset>' +
    '<label>' + Tr('Coincidencia mínima de la pareja de carpetas') +
    ' <input type="number" name="minimo" min="1" max="100" value="' +
    IntToStr(ACriterios.MinimoPorcentaje) + '" class="pequeno"> %</label>' +
    '<input type="hidden" name="go" value="1"> <button type="submit">' + Tr('Buscar carpetas gemelas') + '</button>' +
    '</form>';
end;

function FilaCarpeta(AId: Integer; const ATrabajo, ARuta: string; AArchivos: Integer): string;
begin
  Result := '<li><label class="casilla"><input type="checkbox" name="carpeta" value="' + IntToStr(AId) +
    '"> ' + Tr('Marcar para eliminar') + '</label> <strong>' + Esc(ATrabajo) + '</strong> · <code>' + Esc(ARuta) +
    '</code> · ' + TrF('%d archivos', [AArchivos]) + '</li>';
end;

function Resultados(const ACriterios: TCriteriosGemelas): string;
var
  LParejas: TArray<TPareja>;
  LPareja: TPareja;
  LTotal: Integer;
  LTruncado: Boolean;
begin
  LParejas := TGemelas.Buscar(ACriterios, MaximoResultados, LTotal, LTruncado);
  Result := '';
  if LTruncado then
    Result := Result + '<p class="aviso">' + Tr('Hay más carpetas con nombres en común de las que se comparan. ' +
      'Acota el resultado con los filtros de visibilidad de los trabajos.') + '</p>';
  if LTotal > MaximoResultados then
    Result := Result + '<p class="resumen">' + TrF('%d parejas de carpetas con al menos %d %% de coincidencia; se ' +
      'muestran las %d primeras.', [LTotal, ACriterios.MinimoPorcentaje, MaximoResultados]) + '</p>'
  else
    Result := Result + '<p class="resumen">' + TrF('%d parejas de carpetas con al menos %d %% de coincidencia.',
      [LTotal, ACriterios.MinimoPorcentaje]) + '</p>';
  if Length(LParejas) = 0 then
    Exit(Result + '<p class="vacio">' + Tr('No hay carpetas gemelas con esos criterios.') + '</p>');

  for LPareja in LParejas do
    Result := Result + '<article class="resultado"><h3>' + TrF('%d %% de coincidencia', [LPareja.Porcentaje]) +
      '</h3>' +
      IfThen(LPareja.PocaEvidencia, '<p class="aviso">' + Tr('Pocos archivos en una de las carpetas: el parecido no ' +
      'es concluyente.') + '</p>', '') +
      '<p class="meta">' + TrF('Nombres en común: %d · coinciden: %d · misma fecha: %d · mismo tamaño: %d · mismo ' +
      'contenido: %d · similitud media del contenido: %d %%', [LPareja.ArchivosComunes, LPareja.Coincidentes,
      LPareja.MismaFecha, LPareja.MismoTamano, LPareja.MismoContenido, LPareja.SimilitudMedia]) + '</p>' +
      '<ul class="duplicados">' + FilaCarpeta(LPareja.CarpetaA, LPareja.TrabajoA, LPareja.RutaA, LPareja.ArchivosA) +
      FilaCarpeta(LPareja.CarpetaB, LPareja.TrabajoB, LPareja.RutaB, LPareja.ArchivosB) + '</ul>' +
      '<p class="acciones"><a href="/gemelas/pareja?a=' + IntToStr(LPareja.CarpetaA) + '&amp;b=' +
      IntToStr(LPareja.CarpetaB) + '">' + Tr('Ver los archivos en común') + '</a></p></article>';
end;

class procedure TControladorGemelas.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LCriterios: TCriteriosGemelas;
  LCuerpo: string;
  LReloj: TStopwatch;
begin
  LCriterios.Fecha := ParametroConsulta(ARequest, 'fecha') = '1';
  LCriterios.Tamano := ParametroConsulta(ARequest, 'tamano') = '1';
  // La primera visita (sin el envío del formulario) sale con «mismo contenido» marcado: es lo que evita confundir
  // dos carpetas parecidas con copias. Al enviar el formulario, manda lo que el usuario dejó marcado.
  if ParametroConsulta(ARequest, 'go') = '1' then
    LCriterios.Contenido := ParametroConsulta(ARequest, 'contenido') = '1'
  else
    LCriterios.Contenido := True;
  LCriterios.Parecido := ParametroConsulta(ARequest, 'parecido') = '1';
  LCriterios.UmbralParecido := EnsureRange(StrToIntDef(Trim(ParametroConsulta(ARequest, 'umbral')), UmbralPorDefecto),
    1, 100);
  LCriterios.MinimoPorcentaje := EnsureRange(StrToIntDef(Trim(ParametroConsulta(ARequest, 'minimo')),
    MinimoPorDefecto), 1, 100);

  LCuerpo := Formulario(LCriterios);
  if ParametroConsulta(ARequest, 'go') = '1' then
  begin
    LReloj := TStopwatch.StartNew;
    // Las parejas van en un formulario: marcar carpetas y revisarlas para eliminar (ver Eliminar).
    LCuerpo := LCuerpo + '<form method="post" action="/gemelas/eliminar" onsubmit="return confirm(''' +
      Tr('¿Eliminar las carpetas gemelas marcadas?') + ''');" class="eliminar-gemelas">' +
      Resultados(LCriterios) + '<p><button type="submit" class="peligro">' + Tr('Revisar las carpetas marcadas') +
      '</button></p></form>' +
      '<p class="meta">' + TrF('Calculado en %s s',
      [FormatFloat('0.0', LReloj.Elapsed.TotalSeconds, TFormatSettings.Create('es-ES'))]) + '</p>';
  end
  else
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Busca carpetas con archivos del mismo nombre que sean iguales o ' +
      'muy parecidos. Elige qué debe cumplir cada par de archivos y el porcentaje mínimo de la pareja.') + '</p>';

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('gemelas.html').Replace(MarcadorGemelas, LCuerpo);
end;

/// <summary>Página con cuerpo HTML dentro de la plantilla de carpetas gemelas.</summary>
function PaginaGemelas(const ACuerpo: string): string;
begin
  Result := TPlantillas.Renderizar('gemelas.html').Replace(MarcadorGemelas, ACuerpo);
end;

function IdParametro(ARequest: TWebRequest; const ANombre: string): Integer;
begin
  Result := StrToIntDef(ParametroConsulta(ARequest, ANombre), 0);
end;

class procedure TControladorGemelas.Pareja(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LArchivos: TArray<TArchivoComun>;
  LArchivo: TArchivoComun;
  LCuerpo, LEstado: string;
begin
  LArchivos := TGemelas.ArchivosEnComun(IdParametro(ARequest, 'a'), IdParametro(ARequest, 'b'));
  LCuerpo := '<p><a href="/gemelas">' + Tr('← Volver a las carpetas gemelas') + '</a></p><h2>' +
    Tr('Archivos en común') + '</h2>';
  if Length(LArchivos) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No hay archivos con el mismo nombre en estas carpetas.') + '</p>'
  else
  begin
    LCuerpo := LCuerpo + '<table class="tabla"><thead><tr><th>' + Tr('Archivo') + '</th><th>' + Tr('Contenido') +
      '</th><th></th></tr></thead><tbody>';
    for LArchivo in LArchivos do
    begin
      if LArchivo.Identico then
        LEstado := Tr('idéntico')
      else
        LEstado := Tr('distinto');
      LCuerpo := LCuerpo + '<tr><td>' + Esc(LArchivo.Nombre) + '</td><td>' + LEstado +
        '</td><td><a href="/gemelas/comparar?a=' + IntToStr(LArchivo.IdA) + '&amp;b=' + IntToStr(LArchivo.IdB) +
        '">' + Tr('Comparar') + '</a></td></tr>';
    end;
    LCuerpo := LCuerpo + '</tbody></table>';
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaGemelas(LCuerpo);
end;

/// <summary>Lee las dos versiones de los archivos pedidos y calcula sus diferencias. Solo usa ids: la ruta sale de la base.</summary>
function CargarDiferencias(ARequest: TWebRequest; out ARutaA, ARutaB: string; out ALineas: TArray<TLineaDiff>;
  out AMensaje: string): Boolean;
var
  LTextoA, LTextoB: string;
  LDemasiado: Boolean;
begin
  Result := False;
  ARutaA := TGemelas.RutaVisible(IdParametro(ARequest, 'a'));
  ARutaB := TGemelas.RutaVisible(IdParametro(ARequest, 'b'));
  if (ARutaA = '') or (ARutaB = '') then
  begin
    AMensaje := Tr('No se encuentra alguno de los archivos, o su trabajo está oculto.');
    Exit;
  end;
  try
    LTextoA := TFile.ReadAllText(ARutaA);
    LTextoB := TFile.ReadAllText(ARutaB);
  except
    on E: Exception do
    begin
      AMensaje := TrF('No se puede leer el archivo: %s', [E.Message]);
      Exit;
    end;
  end;
  ALineas := TDiferencias.Comparar(LTextoA.Replace(#13#10, #10).Split([#10]),
    LTextoB.Replace(#13#10, #10).Split([#10]), LDemasiado);
  if LDemasiado then
  begin
    AMensaje := TrF('Alguno de los archivos tiene más de %d líneas: no se compara.', [TDiferencias.MaxLineas]);
    Exit;
  end;
  Result := True;
end;

class procedure TControladorGemelas.Comparar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LRutaA, LRutaB, LMensaje: string;
  LLineas: TArray<TLineaDiff>;
  LLinea: TLineaDiff;
  LCuerpo, LFondo: string;
  LQuitadas, LAnadidas, LIguales: Integer;
begin
  LCuerpo := '<p><a href="/gemelas">' + Tr('← Volver a las carpetas gemelas') + '</a></p>';
  if not CargarDiferencias(ARequest, LRutaA, LRutaB, LLineas, LMensaje) then
    LCuerpo := LCuerpo + '<p class="vacio">' + Esc(LMensaje) + '</p>'
  else
  begin
    LQuitadas := 0;
    LAnadidas := 0;
    LIguales := 0;
    for LLinea in LLineas do
      case LLinea.Tipo of
        tlQuitada: Inc(LQuitadas);
        tlAnadida: Inc(LAnadidas);
        tlIgual: Inc(LIguales);
      end;
    LCuerpo := LCuerpo + '<h2>' + TrF('%s frente a %s', [Esc(ExtractFileName(LRutaA)), Esc(ExtractFileName(LRutaB))]) +
      '</h2>' +
      '<p class="resumen">' + TrF('Quitadas de la primera: %d · añadidas en la segunda: %d · iguales: %d',
      [LQuitadas, LAnadidas, LIguales]) + '</p>' +
      '<p><a href="/gemelas/parche?a=' + IntToStr(IdParametro(ARequest, 'a')) + '&amp;b=' +
      IntToStr(IdParametro(ARequest, 'b')) + '">' + Tr('Descargar las diferencias como texto') + '</a></p>' +
      '<table class="tabla diferencias"><tbody>';
    for LLinea in LLineas do
    begin
      case LLinea.Tipo of
        tlQuitada: LFondo := ' class="quitada"';
        tlAnadida: LFondo := ' class="anadida"';
      else
        LFondo := '';
      end;
      LCuerpo := LCuerpo + '<tr' + LFondo + '><td class="meta">' +
        IfThen(LLinea.NumeroA > 0, IntToStr(LLinea.NumeroA), '') + '</td><td class="meta">' +
        IfThen(LLinea.NumeroB > 0, IntToStr(LLinea.NumeroB), '') + '</td><td><code>' +
        Esc(LLinea.Texto) + '</code></td></tr>';
    end;
    LCuerpo := LCuerpo + '</tbody></table>';
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaGemelas(LCuerpo);
end;

class procedure TControladorGemelas.Parche(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LRutaA, LRutaB, LMensaje: string;
  LLineas: TArray<TLineaDiff>;
begin
  if not CargarDiferencias(ARequest, LRutaA, LRutaB, LLineas, LMensaje) then
  begin
    AResponse.StatusCode := 404;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := LMensaje;
    Exit;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := 'text/plain; charset=utf-8';
  AResponse.SetCustomHeader('Content-Disposition', 'attachment; filename="diferencias.txt"');
  AResponse.Content := TDiferencias.Texto(LRutaA, LRutaB, LLineas);
end;

/// <summary>Ids de las carpetas marcadas en el formulario, sin repetir y sin valores no válidos.</summary>
function IdsMarcados(ARequest: TWebRequest): TArray<Integer>;
var
  LTexto: string;
  LId: Integer;
  LLista: TArray<Integer>;
  I: Integer;
  LRepetido: Boolean;
begin
  LLista := nil;
  for LTexto in ParametrosCuerpo(ARequest, 'carpeta') do
  begin
    LId := StrToIntDef(LTexto, 0);
    if LId < 1 then
      Continue;
    LRepetido := False;
    for I := 0 to Integer(High(LLista)) do
      if LLista[I] = LId then
        LRepetido := True;
    if not LRepetido then
    begin
      SetLength(LLista, Length(LLista) + 1);
      LLista[High(LLista)] := LId;
    end;
  end;
  Result := LLista;
end;

class procedure TControladorGemelas.Eliminar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LIds: TArray<Integer>;
  LElegibles: TArray<TCarpetaEliminable>;
  LElegible: TCarpetaEliminable;
  LCuerpo, LOcultos, LEstado, LError: string;
  LCuenta: Integer;
  LConfirmado: Boolean;
begin
  LCuerpo := '<p><a href="/gemelas">' + Tr('← Volver a las carpetas gemelas') + '</a></p>';
  LIds := IdsMarcados(ARequest);
  if Length(LIds) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No has marcado ninguna carpeta.') + '</p>'
  else
  begin
    LElegibles := TGemelas.CarpetasEliminables(LIds);
    LConfirmado := ParametroCuerpo(ARequest, 'confirmar') = '1';
    if not LConfirmado then
    begin
      LCuenta := 0;
      LOcultos := '';
      LCuerpo := LCuerpo + '<h2>' + Tr('Carpetas a eliminar') + '</h2><p class="aviso">' + Tr('Se enviarán a la ' +
        'Papelera de reciclaje: podrás recuperarlas desde allí.') + '</p><table class="tabla"><thead><tr><th>' +
        Tr('Carpeta') + '</th><th>' + Tr('Estado') + '</th></tr></thead><tbody>';
      for LElegible in LElegibles do
      begin
        if LElegible.Motivo = '' then
        begin
          Inc(LCuenta);
          LEstado := Tr('se enviará');
          LOcultos := LOcultos + '<input type="hidden" name="carpeta" value="' + IntToStr(LElegible.Id) + '">';
        end
        else
          LEstado := TrF('no se puede: %s', [LElegible.Motivo]);
        LCuerpo := LCuerpo + '<tr><td><code>' + Esc(LElegible.Ruta) + '</code></td><td>' + Esc(LEstado) + '</td></tr>';
      end;
      LCuerpo := LCuerpo + '</tbody></table>';
      if LCuenta > 0 then
        LCuerpo := LCuerpo + '<form method="post" action="/gemelas/eliminar" onsubmit="return confirm(''' +
          Tr('¿Eliminar las carpetas gemelas marcadas?') + ''');">' + LOcultos +
          '<input type="hidden" name="confirmar" value="1"><button type="submit" class="peligro">' +
          TrF('Enviar %d carpeta(s) a la Papelera', [LCuenta]) + '</button> <a href="/gemelas">' + Tr('Cancelar') +
          '</a></form>'
      else
        LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Ninguna de las carpetas marcadas se puede eliminar.') + '</p>';
    end
    else
    begin
      LCuerpo := LCuerpo + '<h2>' + Tr('Resultado') + '</h2><ul>';
      for LElegible in LElegibles do
        if LElegible.Motivo <> '' then
          LCuerpo := LCuerpo + '<li>' + TrF('No eliminada %s: %s', ['<code>' + Esc(LElegible.Ruta) + '</code>',
            Esc(LElegible.Motivo)]) + '</li>'
        else if TPapelera.Enviar(LElegible.Ruta, LError) then
          LCuerpo := LCuerpo + '<li>' + TrF('Enviada a la Papelera: %s', ['<code>' + Esc(LElegible.Ruta) + '</code>']) +
            '</li>'
        else
          LCuerpo := LCuerpo + '<li>' + TrF('Error con %s: %s', ['<code>' + Esc(LElegible.Ruta) + '</code>',
            Esc(LError)]) + '</li>';
      LCuerpo := LCuerpo + '</ul><p class="aviso">' + Tr('Vuelve a indexar el trabajo (Trabajos → Indexar) para quitar ' +
        'estas carpetas del índice.') + '</p>';
    end;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaGemelas(LCuerpo);
end;

end.
