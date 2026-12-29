// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Lectura;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Tres vistas de lectura sobre lo indexado: código compartido entre trabajos de parcelas (/compartido), ruta de
  /// lectura de un trabajo de código (/ruta) e historia de los ultraresúmenes de una carpeta (/resumen/historia).
  /// </summary>
  TControladorLectura = class sealed
  public
    class procedure Compartido(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Ruta(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Historia(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure CarpetasPorSignificado(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Boletín en Markdown de los cambios de los ultraresúmenes de un trabajo en los últimos días.</summary>
    class procedure Boletin(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Suscribe una sesión del buzón a la deriva del ultraresumen de una carpeta.</summary>
    class procedure Suscribir(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Quita la suscripción de una sesión a una carpeta.</summary>
    class procedure Desuscribir(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Hash,
  System.Math,
  System.SysUtils,
  MiGuguel.Busqueda.Boletin,
  MiGuguel.Busqueda.Ruta,
  MiGuguel.Datos.Buzon,
  MiGuguel.Busqueda.DatosLectura,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Suscripciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Semantica.CarpetasVectores,
  MiGuguel.Semantica.Ollama,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorProyecto = '<!--PROYECTO-->';
  LimiteGrupos = 200;
  LimiteUnidades = 1000;
  LimiteVersiones = 200;

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

function PaginaLectura(const ACuerpo: string): string;
begin
  Result := TPlantillas.Renderizar('proyecto.html').Replace(MarcadorProyecto, ACuerpo);
end;

function ListaTrabajos(const APagina: string; ASoloCodigo: Boolean): string;
var
  LTrabajo: TTrabajo;
begin
  Result := '<p class="resumen">' + Tr('Elige un trabajo:') + '</p><ul class="lista-trabajos">';
  for LTrabajo in TRepositorioTrabajos.ListarPorNombre(TFabricaConexiones.Conexion, False) do
    if not ASoloCodigo or (LTrabajo.Tipo <> TipoTrabajoParcelas) then
      Result := Result + '<li><a href="' + APagina + '?trabajo=' + IntToStr(LTrabajo.Id) + '">' + Esc(LTrabajo.Nombre) + '</a></li>';
  Result := Result + '</ul>';
end;

/// <summary>
/// Carpetas de los trabajos de código con el mismo contenido que otra carpeta de otro trabajo: la firma es el hash de
/// sus archivos directos (nombre y contenido). Mismo formato que las filas de parcelas: firma, trabajo, ruta, archivos,
/// tamaño.
/// </summary>
function FilasCompartidasDeCodigo: TArray<TArray<string>>;
var
  LArchivos: TArray<TArray<string>>;
  LFila: TArray<string>;
  LDatos: TObjectDictionary<Integer, TStringBuilder>;
  LInfo: TDictionary<Integer, TArray<string>>;
  LTamanos: TDictionary<Integer, Int64>;
  LCuentas: TDictionary<Integer, Integer>;
  LFirmas: TDictionary<string, TList<Integer>>;
  LCarpeta, LRepetidas: TList<Integer>;
  LCarpetaId: Integer;
  LFirma, LTrabajo: string;
  LSalida: TList<TArray<string>>;
  LClave: string;
  LDistintos: Integer;
  I: Integer;
begin
  LArchivos := TDatosLectura.ArchivosDeCodigoConHash;
  LDatos := TObjectDictionary<Integer, TStringBuilder>.Create([doOwnsValues]);
  LInfo := TDictionary<Integer, TArray<string>>.Create;
  LTamanos := TDictionary<Integer, Int64>.Create;
  LCuentas := TDictionary<Integer, Integer>.Create;
  LFirmas := TObjectDictionary<string, TList<Integer>>.Create([doOwnsValues]);
  LSalida := TList<TArray<string>>.Create;
  try
    for LFila in LArchivos do
    begin
      LCarpetaId := StrToIntDef(LFila[0], 0);
      if not LDatos.ContainsKey(LCarpetaId) then
      begin
        LDatos.Add(LCarpetaId, TStringBuilder.Create);
        LInfo.Add(LCarpetaId, TArray<string>.Create(LFila[1], LFila[2]));
        LTamanos.Add(LCarpetaId, 0);
        LCuentas.Add(LCarpetaId, 0);
      end;
      LDatos[LCarpetaId].Append(LFila[3]).Append('|').Append(LFila[4]).Append(sLineBreak);
      LTamanos[LCarpetaId] := LTamanos[LCarpetaId] + StrToInt64Def(LFila[5], 0);
      LCuentas[LCarpetaId] := LCuentas[LCarpetaId] + 1;
    end;

    // Cada carpeta con su firma; las firmas repetidas en más de un trabajo son las que interesan.
    for LCarpetaId in LDatos.Keys do
    begin
      LFirma := THashSHA2.GetHashString(LDatos[LCarpetaId].ToString);
      if not LFirmas.TryGetValue(LFirma, LCarpeta) then
      begin
        LCarpeta := TList<Integer>.Create;
        LFirmas.Add(LFirma, LCarpeta);
      end;
      LCarpeta.Add(LCarpetaId);
    end;
    for LFirma in LFirmas.Keys do
    begin
      LRepetidas := LFirmas[LFirma];
      // Cuántos trabajos distintos tienen esa firma: solo cuenta si son al menos dos.
      LClave := '|';
      LDistintos := 0;
      for I := 0 to Integer(LRepetidas.Count) - 1 do
      begin
        LTrabajo := LInfo[LRepetidas[I]][0];
        if Pos('|' + LTrabajo + '|', LClave) = 0 then
        begin
          LClave := LClave + LTrabajo + '|';
          Inc(LDistintos);
        end;
      end;
      if LDistintos < 2 then
        Continue;
      for I := 0 to Integer(LRepetidas.Count) - 1 do
      begin
        LCarpetaId := LRepetidas[I];
        LSalida.Add(TArray<string>.Create(LFirma, LInfo[LCarpetaId][0], LInfo[LCarpetaId][1],
          IntToStr(LCuentas[LCarpetaId]), IntToStr(LTamanos[LCarpetaId])));
      end;
    end;
    Result := LSalida.ToArray;
  finally
    LSalida.Free;
    LFirmas.Free;
    LCuentas.Free;
    LTamanos.Free;
    LInfo.Free;
    LDatos.Free;
  end;
end;

class procedure TControladorLectura.Compartido(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LFilas: TArray<TArray<string>>;
  LFila: TArray<string>;
  LGrupos: TObjectDictionary<string, TList<TArray<string>>>;
  LOrden: TList<string>;
  LMiembros: TList<TArray<string>>;
  LFirma, LCuerpo: string;
  LMostrados, I: Integer;
  LTrabajos: TDictionary<string, Boolean>;
begin
  LCuerpo := '<h2>' + Tr('Código compartido entre trabajos') + '</h2><p class="resumen">' +
    Tr('Carpetas con el mismo contenido en más de un trabajo de código o de parcelas: candidatas a una librería común, ' +
    'o copias que conviene vigilar.') + '</p>';
  // Firma, trabajo, ruta, archivos, tamaño: solo carpetas con archivos y firmas repetidas entre trabajos distintos.
  LFilas := TDatosLectura.CarpetasDeParcelasRepetidas;
  LFilas := LFilas + FilasCompartidasDeCodigo;

  LGrupos := TObjectDictionary<string, TList<TArray<string>>>.Create([doOwnsValues]);
  LOrden := TList<string>.Create;
  try
    for LFila in LFilas do
    begin
      if not LGrupos.TryGetValue(LFila[0], LMiembros) then
      begin
        LMiembros := TList<TArray<string>>.Create;
        LGrupos.Add(LFila[0], LMiembros);
        LOrden.Add(LFila[0]);
      end;
      LMiembros.Add(LFila);
    end;

    if Integer(LOrden.Count) = 0 then
      LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No hay código repetido entre trabajos.') + '</p>';
    LMostrados := 0;
    for LFirma in LOrden do
    begin
      if LMostrados >= LimiteGrupos then
        Break;
      Inc(LMostrados);
      LMiembros := LGrupos[LFirma];
      LTrabajos := TDictionary<string, Boolean>.Create;
      try
        for I := 0 to Integer(LMiembros.Count) - 1 do
          LTrabajos.AddOrSetValue(LMiembros[I][1], True);
        LCuerpo := LCuerpo + '<section class="grupo-duplicados"><h3>' +
          TrF('%d carpetas en %d trabajos · %s archivos cada una', [Integer(LMiembros.Count), Integer(LTrabajos.Count),
          Esc(LMiembros[0][3])]) + '</h3><ul>';
      finally
        LTrabajos.Free;
      end;
      for I := 0 to Integer(LMiembros.Count) - 1 do
        LCuerpo := LCuerpo + '<li><strong>' + Esc(LMiembros[I][1]) + '</strong> · <code>' + Esc(LMiembros[I][2]) +
          '</code></li>';
      LCuerpo := LCuerpo + '</ul></section>';
    end;
  finally
    LOrden.Free;
    LGrupos.Free;
  end;

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaLectura(LCuerpo);
end;

class procedure TControladorLectura.Ruta(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId, I: Integer;
  LCuerpo: string;
  LUnidades: TArray<TArray<string>>;
  LAristas: TArray<TArista>;
  LAristasFilas: TArray<TArray<string>>;
  LAristaFila, LUnidadFila: TArray<string>;
  LNombres: TArray<string>;
  LOrden: TArray<string>;
  LInfo: TDictionary<string, TArray<string>>;
  LClave: string;
  LTrabajo: TTrabajo;
  LSinCodigo: Boolean;
begin
  LId := StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0);
  LCuerpo := '<h2>' + Tr('Ruta de lectura') + '</h2><p class="resumen">' +
    Tr('Orden sugerido para leer un trabajo de código: primero lo que no depende de nada indexado, y después lo que se ' +
    'apoya en ello, con el resumen de cada unidad.') + '</p>';
  if LId <= 0 then
  begin
    LCuerpo := LCuerpo + ListaTrabajos('/ruta', True);
  end
  else
  begin
    try
      LTrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, LId);
    except
      on E: ETrabajoInvalido do
      begin
        AResponse.StatusCode := 404;
        AResponse.ContentType := TipoHtml;
        AResponse.Content := PaginaLectura(LCuerpo + '<p class="vacio">' + Esc(E.Message) + '</p>' +
          ListaTrabajos('/ruta', True));
        Exit;
      end;
    end;
    LSinCodigo := LTrabajo.Tipo = TipoTrabajoParcelas;
    if LSinCodigo then
      LCuerpo := LCuerpo + '<p class="vacio">' + TrF('«%s» es un trabajo de parcelas: no tiene unidades.',
        [Esc(LTrabajo.Nombre)]) + '</p>'
    else
    begin
      // Una fila por unidad: nombre en minúsculas, nombre como está escrito, ruta, identificador del archivo y resumen.
      LUnidades := TDatosLectura.Unidades(LId, LimiteUnidades);
      LAristasFilas := TDatosLectura.AristasDeUnidades(LId);

      LInfo := TDictionary<string, TArray<string>>.Create;
      try
        SetLength(LNombres, 0);
        for LUnidadFila in LUnidades do
          if not LInfo.ContainsKey(LUnidadFila[0]) then
          begin
            LInfo.Add(LUnidadFila[0], LUnidadFila);
            SetLength(LNombres, Length(LNombres) + 1);
            LNombres[High(LNombres)] := LUnidadFila[0];
          end;

        SetLength(LAristas, Length(LAristasFilas));
        for I := 0 to Integer(High(LAristasFilas)) do
          LAristas[I] := TArista.Create(LAristasFilas[I][0], LAristasFilas[I][1]);
        LOrden := TRutaLectura.Ordenar(LNombres, LAristas);

        if Length(LOrden) = 0 then
          LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No hay unidades indexadas en este trabajo.') + '</p>'
        else
        begin
          LCuerpo := LCuerpo + '<h3>' + Esc(LTrabajo.Nombre) + '</h3><ol class="ruta-lectura">';
          for I := 0 to Integer(High(LOrden)) do
          begin
            LClave := LOrden[I];
            LAristaFila := LInfo[LClave];
            LCuerpo := LCuerpo + '<li><strong><a href="/archivo/ver?id=' + LAristaFila[3] + '">' + Esc(LAristaFila[1]) +
              '</a></strong> · <code>' + Esc(LAristaFila[2]) + '</code>';
            if LAristaFila[4] = '' then
              LCuerpo := LCuerpo + '<p class="meta">' + Tr('Sin resumen.') + '</p>'
            else
              LCuerpo := LCuerpo + '<p>' + Esc(LAristaFila[4]) + '</p>';
            LCuerpo := LCuerpo + '</li>';
          end;
          LCuerpo := LCuerpo + '</ol>';
        end;
      finally
        LInfo.Free;
      end;
    end;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaLectura(LCuerpo);
end;

class procedure TControladorLectura.Historia(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LCarpeta: Integer;
  LRuta: TArray<TArray<string>>;
  LActual, LVersiones, LSuscriptores: TArray<TArray<string>>;
  LFila, LSuscriptor: TArray<string>;
  LCuerpo: string;
  I: Integer;
begin
  LCarpeta := StrToIntDef(ParametroConsulta(ARequest, 'carpeta'), 0);
  LCuerpo := '<h2>' + Tr('Historia del ultraresumen') + '</h2>';
  LRuta := TDatosLectura.RutaDeCarpeta(LCarpeta);
  if Length(LRuta) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No existe esa carpeta.') + '</p>'
  else
  begin
    LCuerpo := LCuerpo + '<p><code>' + Esc(LRuta[0][0]) + '</code></p>' +
      '<section class="suscripciones-carpeta"><h3>' + Tr('Avisos de cambio') + '</h3><p class="resumen">' +
      Tr('Te avisa en el buzón cuando cambie lo que hace esta carpeta.') + '</p>' +
      '<form method="post" action="/resumen/suscribir"><input type="hidden" name="carpeta" value="' + IntToStr(LCarpeta) +
      '"><input name="sesion" placeholder="' + Esc(Tr('Nombre de tu sesión')) + '" required> <button type="submit">' +
      Tr('Suscribirme') + '</button></form>';
    LSuscriptores := TDatosLectura.Suscriptores(LCarpeta);
    if Length(LSuscriptores) > 0 then
    begin
      LCuerpo := LCuerpo + '<ul class="suscriptores">';
      for LSuscriptor in LSuscriptores do
        LCuerpo := LCuerpo + '<li>' + Esc(LSuscriptor[0]) + ' <form method="post" action="/resumen/desuscribir" class="inline">' +
          '<input type="hidden" name="carpeta" value="' + IntToStr(LCarpeta) + '"><input type="hidden" name="sesion" value="' +
          Esc(LSuscriptor[0]) + '"><button type="submit">' + Tr('Quitar') + '</button></form></li>';
      LCuerpo := LCuerpo + '</ul>';
    end;
    LCuerpo := LCuerpo + '</section>';
    LActual := TDatosLectura.UltraresumenActual(LCarpeta);
    if Length(LActual) = 0 then
      LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Esta carpeta no tiene ultraresumen.') + '</p>'
    else
      LCuerpo := LCuerpo + '<section class="ultraresumen-trabajo"><h3>' + Tr('Versión actual') + '</h3><p>' +
        Esc(LActual[0][0]) + '</p><p class="meta">' + TrF('Generado el %s', [Esc(LActual[0][1])]) + '</p></section>';

    LVersiones := TDatosLectura.VersionesAnteriores(LCarpeta, LimiteVersiones);
    if Length(LVersiones) = 0 then
      LCuerpo := LCuerpo + '<p class="meta">' +
        Tr('Todavía no hay versiones anteriores: el resumen no ha cambiado desde que se generó.') + '</p>'
    else
    begin
      LCuerpo := LCuerpo + '<h3>' + Tr('Versiones anteriores') + '</h3><ul class="historia-resumen">';
      for I := 0 to Integer(High(LVersiones)) do
      begin
        LFila := LVersiones[I];
        LCuerpo := LCuerpo + '<li><p class="meta">' + Esc(LFila[2]) + '</p><p>' + Esc(LFila[0]) + '</p>';
        if LFila[1] <> '' then
          LCuerpo := LCuerpo + '<p class="meta">' + TrF('Cambió a la versión siguiente: %s', [Esc(LFila[1])]) + '</p>';
        LCuerpo := LCuerpo + '</li>';
      end;
      LCuerpo := LCuerpo + '</ul>';
    end;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaLectura(LCuerpo);
end;

class procedure TControladorLectura.CarpetasPorSignificado(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LConsulta, LCuerpo: string;
  LResultados: TArray<TCarpetaSemejante>;
  LResultado: TCarpetaSemejante;
begin
  LConsulta := Trim(ParametroConsulta(ARequest, 'q'));
  LCuerpo := '<h2>' + Tr('Carpetas por significado') + '</h2><p class="resumen">' +
    Tr('Busca por lo que hace cada carpeta, según su ultraresumen. Escribe lo que buscas con tus palabras, no solo el ' +
    'nombre.') + '</p>' +
    '<form method="get" action="/carpetas/buscar" class="buscar-unidad"><input type="search" name="q" value="' +
    Esc(LConsulta) + '" placeholder="' + Esc(Tr('Por ejemplo: dónde se gestionan los pagos')) + '" autofocus>' +
    '<button type="submit">' + Tr('Buscar') + '</button></form>';

  if not TAplicacion.Configuracion.SemanticaActiva then
    LCuerpo := LCuerpo + '<p class="vacio">' +
      Tr('La búsqueda por significado necesita SemanticaActiva=1 y el modelo de embeddings de Ollama.') + '</p>'
  else if LConsulta <> '' then
  begin
    try
      LResultados := TVectoresCarpetas.Buscar(TFabricaConexiones.Conexion, TAplicacion.Proveedor, LConsulta, 20);
      if Length(LResultados) = 0 then
        LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Todavía no hay carpetas con ultraresumen vectorizado. Se ' +
          'generan al indexar con los resúmenes y los embeddings activados.') + '</p>'
      else
        for LResultado in LResultados do
          LCuerpo := LCuerpo + '<article class="resultado"><h3>' + Esc(LResultado.Ruta) + '</h3><div class="meta">' +
            Esc(LResultado.Trabajo) + ' · ' + TrF('%d %% parecido', [Round(LResultado.Similitud * 100)]) + '</div><p>' +
            Esc(LResultado.Texto) + '</p><p><a href="/resumen/historia?carpeta=' + IntToStr(LResultado.CarpetaId) +
            '">' + Tr('Ver historia') + '</a></p></article>';
    except
      on E: EProveedorOllama do
        LCuerpo := LCuerpo + '<p class="vacio">' + TrF('No se puede hablar con Ollama: %s', [Esc(E.Message)]) + '</p>';
    end;
  end;

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaLectura(LCuerpo);
end;

/// <summary>Lista de trabajos con su enlace de descarga. Sin trabajo elegido, es lo que se ve en /boletin.</summary>
function SelectorBoletin: string;
var
  LTrabajo: TTrabajo;
  LTrabajos: TArray<TTrabajo>;
begin
  LTrabajos := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
  if Length(LTrabajos) = 0 then
    Exit('<p class="vacio">' + Tr('No hay trabajos indexados.') + '</p>');
  Result := '<p class="meta">' + Tr('Elige un trabajo para descargar su boletín de cambios (Markdown, últimos 7 días; ' +
    'se puede cambiar con <code>&amp;dias=N</code>).') + '</p><ul>';
  for LTrabajo in LTrabajos do
    Result := Result + '<li><a href="/boletin?trabajo=' + IntToStr(LTrabajo.Id) + '">' +
      TPlantillas.Escapar(LTrabajo.Nombre) + '</a></li>';
  Result := Result + '</ul>';
end;

class procedure TControladorLectura.Boletin(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId, LDias, I: Integer;
  LDesde: string;
  LFilas: TArray<TArray<string>>;
  LCambios: TArray<TCambioCarpeta>;
  LTrabajo: TArray<TArray<string>>;
begin
  LId := StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0);
  if LId <= 0 then
  begin
    AResponse.StatusCode := 200;
    AResponse.ContentType := TipoHtml;
    AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Tr('Boletín de cambios'))
      .Replace('<!--CONTENIDO-->', SelectorBoletin);
    Exit;
  end;
  LDias := EnsureRange(StrToIntDef(ParametroConsulta(ARequest, 'dias'), 7), 1, 365);
  LDesde := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now - LDias);
  LTrabajo := TDatosLectura.NombreDelTrabajo(LId);
  if Length(LTrabajo) = 0 then
  begin
    AResponse.StatusCode := 404;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := Tr('No existe ese trabajo.');
    Exit;
  end;

  // El boletín lo escribe TBoletin (capa Busqueda) y todavía sale en español.
  // Cambios de la historia desde la fecha, por carpeta y de más reciente a más antiguo.
  LFilas := TDatosLectura.CambiosDelHistorial(LId, LDesde, LimiteVersiones * 10);
  SetLength(LCambios, Length(LFilas));
  for I := 0 to Integer(High(LFilas)) do
  begin
    LCambios[I].Ruta := LFilas[I][0];
    LCambios[I].Fecha := LFilas[I][1];
    LCambios[I].Cambio := LFilas[I][2];
  end;

  AResponse.StatusCode := 200;
  AResponse.ContentType := 'text/markdown; charset=utf-8';
  AResponse.SetCustomHeader('Content-Disposition', 'attachment; filename="boletin.md"');
  AResponse.Content := TBoletin.Markdown(LTrabajo[0][0], LDesde, LCambios);
end;

class procedure TControladorLectura.Suscribir(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LCarpeta: Integer;
  LSesion: string;
begin
  LCarpeta := StrToIntDef(ParametroCuerpo(ARequest, 'carpeta'), 0);
  LSesion := TBuzon.Normalizar(Trim(ParametroCuerpo(ARequest, 'sesion')));
  if (LCarpeta <= 0) or not TBuzon.NombreValido(LSesion) then
  begin
    AResponse.StatusCode := 400;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := Tr('Datos no válidos: la sesión usa de 1 a 40 letras sin acento, números, guiones, puntos o ' +
      'guiones bajos.');
    Exit;
  end;
  if Length(TDatosLectura.ExisteCarpeta(LCarpeta)) = 0 then
  begin
    AResponse.StatusCode := 404;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := Tr('No existe esa carpeta.');
    Exit;
  end;
  TSuscripcionesCarpeta.Suscribir(LSesion, LCarpeta);
  AResponse.StatusCode := 303;
  AResponse.ContentType := 'text/plain; charset=utf-8';
  AResponse.SetCustomHeader('Location', '/resumen/historia?carpeta=' + IntToStr(LCarpeta));
  AResponse.Content := '';
end;

class procedure TControladorLectura.Desuscribir(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LCarpeta: Integer;
  LSesion: string;
begin
  LCarpeta := StrToIntDef(ParametroCuerpo(ARequest, 'carpeta'), 0);
  LSesion := TBuzon.Normalizar(Trim(ParametroCuerpo(ARequest, 'sesion')));
  TSuscripcionesCarpeta.Desuscribir(LSesion, LCarpeta);
  AResponse.StatusCode := 303;
  AResponse.ContentType := 'text/plain; charset=utf-8';
  AResponse.SetCustomHeader('Location', '/resumen/historia?carpeta=' + IntToStr(LCarpeta));
  AResponse.Content := '';
end;

end.
