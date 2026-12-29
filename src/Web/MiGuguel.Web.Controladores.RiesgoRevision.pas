// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.RiesgoRevision;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Dos vistas de análisis de un trabajo de código: el mapa de riesgo de cambio por carpeta (/riesgo) y el borrador
  /// de revisión de la última indexación, en Markdown (/revision).
  /// </summary>
  TControladorRiesgoRevision = class sealed
  public
    class procedure Riesgo(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Revision(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Math,
  System.SysUtils,
  MiGuguel.Busqueda.BorradorRevision,
  MiGuguel.Busqueda.DatosRiesgo,
  MiGuguel.Busqueda.Riesgo,
  MiGuguel.Busqueda.Ruta,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorProyecto = '<!--PROYECTO-->';
  VentanaDias = 90;
  MaximoNiveles = 64;

type
  TFilaRiesgo = record
    Ruta: string;
    Senales: TSenalesCarpeta;
    Puntuacion: Integer;
  end;

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

function PaginaAnalisis(const ACuerpo: string): string;
begin
  Result := TPlantillas.Renderizar('proyecto.html').Replace(MarcadorProyecto, ACuerpo);
end;

function ListaTrabajosCodigo(const APagina: string): string;
var
  LTrabajo: TTrabajo;
begin
  Result := '<p class="resumen">' + Tr('Elige un trabajo de código:') + '</p><ul class="lista-trabajos">';
  for LTrabajo in TRepositorioTrabajos.ListarPorNombre(TFabricaConexiones.Conexion, False) do
    if LTrabajo.Tipo <> TipoTrabajoParcelas then
      Result := Result + '<li><a href="' + APagina + '?trabajo=' + IntToStr(LTrabajo.Id) + '">' + Esc(LTrabajo.Nombre) + '</a></li>';
  Result := Result + '</ul>';
end;

class procedure TControladorRiesgoRevision.Riesgo(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId, I: Integer;
  LDesde, LCuerpo, LBarra: string;
  LCarpetas, LDependientes, LDerivas: TArray<TArray<string>>;
  LFila: TArray<string>;
  LCambios: TArray<TArray<string>>;
  LPorRuta: TDictionary<string, Integer>;
  LRutas: TDictionary<Integer, string>;
  LSenales: TDictionary<Integer, TSenalesCarpeta>;
  LSenal: TSenalesCarpeta;
  LMaximos, LSenalesCarpeta: TSenalesCarpeta;
  LFilas: TList<TFilaRiesgo>;
  LFilaRiesgo: TFilaRiesgo;
  LCarpetaId, LNivel: Integer;
  LDir, LPadre: string;
begin
  LId := StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0);
  LCuerpo := '<h2>' + Tr('Mapa de riesgo de cambio') + '</h2><p class="resumen">' + TrF('Qué carpetas conviene revisar ' +
    'antes de tocar algo: cuántas unidades dependen de ellas, cuántas veces han cambiado y cuánto ha derivado su ' +
    'significado (últimos %d días). Puntuación de 0 a 100.', [VentanaDias]) + '</p>';
  if LId <= 0 then
    LCuerpo := LCuerpo + ListaTrabajosCodigo('/riesgo')
  else
  begin
    LDesde := FormatDateTime('yyyy-mm-dd', Now - VentanaDias);
    LCarpetas := TDatosRiesgo.Carpetas(LId);
    LDependientes := TDatosRiesgo.DependientesPorCarpeta(LId);
    LCambios := TDatosRiesgo.CambiosDesde(LId, LDesde);
    LDerivas := TDatosRiesgo.DerivasDesde(LId, LDesde);

    LPorRuta := TDictionary<string, Integer>.Create;
    LRutas := TDictionary<Integer, string>.Create;
    LSenales := TDictionary<Integer, TSenalesCarpeta>.Create;
    LFilas := TList<TFilaRiesgo>.Create;
    try
      for LFila in LCarpetas do
      begin
        LPorRuta.AddOrSetValue(LowerCase(LFila[1]), StrToInt(LFila[0]));
        LRutas.AddOrSetValue(StrToInt(LFila[0]), LFila[1]);
        LSenal := Default(TSenalesCarpeta);
        LSenal.Ruta := LFila[1];
        LSenales.AddOrSetValue(StrToInt(LFila[0]), LSenal);
      end;
      for LFila in LDependientes do
        if LSenales.TryGetValue(StrToInt(LFila[0]), LSenal) then
        begin
          LSenal.Dependientes := StrToIntDef(LFila[1], 0);
          LSenales.AddOrSetValue(StrToInt(LFila[0]), LSenal);
        end;
      for LFila in LDerivas do
        if LSenales.TryGetValue(StrToInt(LFila[0]), LSenal) then
        begin
          LSenal.Derivas := StrToIntDef(LFila[1], 0);
          LSenales.AddOrSetValue(StrToInt(LFila[0]), LSenal);
        end;
      // Cada cambio cuenta en su carpeta y en todas las de arriba, hasta la raíz del trabajo.
      for LFila in LCambios do
      begin
        LDir := ExtractFileDir(LFila[0]);
        for LNivel := 1 to MaximoNiveles do
        begin
          if LPorRuta.TryGetValue(LowerCase(LDir), LCarpetaId) and LSenales.TryGetValue(LCarpetaId, LSenal) then
          begin
            Inc(LSenal.Cambios);
            LSenales.AddOrSetValue(LCarpetaId, LSenal);
          end;
          LPadre := ExtractFileDir(LDir);
          if (LPadre = LDir) or (LPadre = '') then
            Break;
          LDir := LPadre;
        end;
      end;

      LMaximos := Default(TSenalesCarpeta);
      for LSenalesCarpeta in LSenales.Values do
      begin
        LMaximos.Dependientes := Max(LMaximos.Dependientes, LSenalesCarpeta.Dependientes);
        LMaximos.Cambios := Max(LMaximos.Cambios, LSenalesCarpeta.Cambios);
        LMaximos.Derivas := Max(LMaximos.Derivas, LSenalesCarpeta.Derivas);
      end;

      for LCarpetaId in LSenales.Keys do
      begin
        LFilaRiesgo.Senales := LSenales[LCarpetaId];
        LFilaRiesgo.Ruta := LRutas[LCarpetaId];
        LFilaRiesgo.Puntuacion := TRiesgoCarpeta.Puntuar(LFilaRiesgo.Senales, LMaximos);
        LFilas.Add(LFilaRiesgo);
      end;
      LFilas.Sort(TComparer<TFilaRiesgo>.Construct(
        function(const A, B: TFilaRiesgo): Integer
        begin
          if A.Puntuacion <> B.Puntuacion then
            Result := B.Puntuacion - A.Puntuacion
          else
            Result := CompareStr(A.Ruta, B.Ruta);
        end));

      if LFilas.Count = 0 then
        LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Este trabajo no tiene carpetas indexadas.') + '</p>'
      else
      begin
        LCuerpo := LCuerpo + '<div class="tabla-ancha"><table class="tabla"><thead><tr><th>' + Tr('Riesgo') + '</th><th>' +
          Tr('Carpeta') + '</th><th>' + Tr('Dependientes') + '</th><th>' + Tr('Cambios') + '</th><th>' + Tr('Derivas') +
          '</th></tr></thead><tbody>';
        for I := 0 to Integer(LFilas.Count) - 1 do
        begin
          LFilaRiesgo := LFilas[I];
          LBarra := '<progress value="' + IntToStr(LFilaRiesgo.Puntuacion) + '" max="100"></progress> ' +
            IntToStr(LFilaRiesgo.Puntuacion);
          LCuerpo := LCuerpo + '<tr><td>' + LBarra + '</td><td class="ruta">' + Esc(LFilaRiesgo.Ruta) + '</td><td>' +
            IntToStr(LFilaRiesgo.Senales.Dependientes) + '</td><td>' + IntToStr(LFilaRiesgo.Senales.Cambios) + '</td><td>' +
            IntToStr(LFilaRiesgo.Senales.Derivas) + '</td></tr>';
        end;
        LCuerpo := LCuerpo + '</tbody></table></div>';
      end;
    finally
      LFilas.Free;
      LSenales.Free;
      LRutas.Free;
      LPorRuta.Free;
    end;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaAnalisis(LCuerpo);
end;

class procedure TControladorRiesgoRevision.Revision(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId, I: Integer;
  LNombre: string;
  LFilas, LDependencias, LAristasFilas: TArray<TArray<string>>;
  LFila: TArray<string>;
  LCambios: TArray<TCambioRevision>;
  LDependientes: TArray<TDependienteRevision>;
  LAristas: TArray<TArista>;
  LNodos, LOrden: TArray<string>;
  LArchivosCambiados, LUnidadesCambiadas: TDictionary<string, Boolean>;
  LNombres: TList<string>;
begin
  LId := StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0);
  LNombre := '';
  if LId > 0 then
    LNombre := TDatosRiesgo.NombreSiEsDeCodigo(LId);
  if LNombre = '' then
  begin
    AResponse.StatusCode := 404;
    AResponse.ContentType := TipoHtml;
    AResponse.Content := PaginaAnalisis('<h2>' + Tr('Borrador de revisión') + '</h2><p class="vacio">' +
      Tr('Elige un trabajo de código:') + '</p>' + ListaTrabajosCodigo('/borrador-revision'));
    Exit;
  end;

  // Archivos cambiados en la última indexación, con su unidad y los resúmenes que la explican.
  LFilas := TDatosRiesgo.CambiadosEnLaUltima(LId);

  LArchivosCambiados := TDictionary<string, Boolean>.Create;
  LUnidadesCambiadas := TDictionary<string, Boolean>.Create;
  LNombres := TList<string>.Create;
  try
    SetLength(LCambios, Length(LFilas));
    for I := 0 to Integer(High(LFilas)) do
    begin
      LFila := LFilas[I];
      LCambios[I].Ruta := LFila[0];
      LCambios[I].Unidad := LFila[2];
      LCambios[I].Resumen := LFila[3];
      LCambios[I].CarpetaRuta := LFila[4];
      LCambios[I].CarpetaResumen := LFila[5];
      LArchivosCambiados.AddOrSetValue(LowerCase(LFila[0]), True);
      if not LUnidadesCambiadas.ContainsKey(LFila[1]) then
      begin
        LUnidadesCambiadas.Add(LFila[1], True);
        LNombres.Add(LFila[1]);
      end;
    end;

    // Archivos que usan una unidad cambiada y que no han cambiado: lo que conviene revisar.
    LDependencias := TDatosRiesgo.Dependencias(LId);
    SetLength(LDependientes, 0);
    for LFila in LDependencias do
      if LUnidadesCambiadas.ContainsKey(LowerCase(LFila[1])) and not LArchivosCambiados.ContainsKey(LowerCase(LFila[0])) then
      begin
        SetLength(LDependientes, Length(LDependientes) + 1);
        LDependientes[High(LDependientes)].Ruta := LFila[0];
        LDependientes[High(LDependientes)].Unidad := LFila[1];
      end;

    // Orden de lectura de las unidades cambiadas, según cuáles usan a cuáles.
    LAristasFilas := TDatosRiesgo.Aristas(LId);
    SetLength(LAristas, Length(LAristasFilas));
    for I := 0 to Integer(High(LAristasFilas)) do
      LAristas[I] := TArista.Create(LAristasFilas[I][0], LAristasFilas[I][1]);
    SetLength(LNodos, LNombres.Count);
    for I := 0 to Integer(LNombres.Count) - 1 do
      LNodos[I] := LowerCase(LNombres[I]);
    LOrden := TRutaLectura.Ordenar(LNodos, LAristas);
  finally
    LNombres.Free;
    LUnidadesCambiadas.Free;
    LArchivosCambiados.Free;
  end;

  AResponse.StatusCode := 200;
  AResponse.ContentType := 'text/markdown; charset=utf-8';
  AResponse.SetCustomHeader('Content-Disposition', 'attachment; filename="revision.md"');
  AResponse.Content := TRevision.Markdown(LNombre, LCambios, LDependientes, LOrden);
end;

end.
