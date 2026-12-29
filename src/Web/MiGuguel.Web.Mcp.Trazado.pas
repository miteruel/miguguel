// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Mcp.Trazado;

interface

uses
  System.JSON;

/// <summary>Añade las herramientas de trazado a la lista MCP: perfil y bloqueos. Solo lectura.</summary>
procedure RegistrarHerramientasTrazado(ALista: TJSONArray);

/// <summary>Ejecuta una herramienta de trazado. Nil si el nombre no es de este grupo.</summary>
function DespacharTrazado(const ANombre: string; AArgumentos: TJSONObject): TJSONObject;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.DateUtils,
  System.Generics.Collections,
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.PorQueLento,
  MiGuguel.Datos.Bloqueos,
  MiGuguel.Datos.TareasPerfil,
  MiGuguel.Nucleo.Perfil,
  MiGuguel.Nucleo.Registro,
  MiGuguel.Web.Mcp.Comun;

function Ms(AValor: Double): string;
begin
  Result := FormatFloat('0.0', AValor) + ' ms';
end;

function EstadoTrazado: string;
begin
  if TBloqueos.Activo then
    Result := 'activo'
  else
    Result := 'desactivado';
end;

function Entre(ACondicion: Boolean; const ASi, ANo: string): string;
begin
  if ACondicion then
    Result := ASi
  else
    Result := ANo;
end;

function Divisor(ACantidad: Int64): Double;
begin
  if ACantidad > 0 then
    Result := ACantidad
  else
    Result := 1;
end;

function HerramientaPerfil(AArgumentos: TJSONObject): TJSONObject;
var
  LEstadisticas: TArray<TEstadisticaPerfil>;
  LTareas: TArray<TTareaRegistrada>;
  LEstadistica: TEstadisticaPerfil;
  LTarea: TTareaRegistrada;
  LLimite, I: Integer;
  LTexto: string;
begin
  LLimite := ArgumentoEnteroEntre(AArgumentos, 'limit', 20, 1, 100);
  LTexto := TrF('Trazado de tiempos: %s', [EstadoTrazado]) + sLineBreak + sLineBreak +
    Tr('Rutinas (por tiempo total, desde el último arranque o reinicio):') + sLineBreak;
  LEstadisticas := TPerfil.Estadisticas;
  if Length(LEstadisticas) = 0 then
    LTexto := LTexto + '  ' + Tr('(todavía no se ha medido nada)') + sLineBreak;
  for I := 0 to Integer(Length(LEstadisticas)) - 1 do
  begin
    if I >= LLimite then
      Break;
    LEstadistica := LEstadisticas[I];
    LTexto := LTexto + '  ' + TrF('%s: %d llamadas, total %s, media %s, máximo %s, última %s', [LEstadistica.Clave,
      LEstadistica.Llamadas, Ms(LEstadistica.TotalMs), Ms(LEstadistica.MediaMs), Ms(LEstadistica.MaximoMs),
      Ms(LEstadistica.UltimaMs)]) + sLineBreak;
  end;

  LTareas := TTareasPerfil.Listar(LLimite);
  LTexto := LTexto + sLineBreak + Tr('Tareas recientes (más nuevas primero):') + sLineBreak;
  if Length(LTareas) = 0 then
    LTexto := LTexto + '  ' + Tr('(ninguna)') + sLineBreak;
  for LTarea in LTareas do
  begin
    LTexto := LTexto + Format('  %s  %s  %s%s' + sLineBreak,
      [LTarea.Inicio, LTarea.Nombre, Ms(LTarea.DuracionMs),
      Entre(LTarea.Trabajo <> '', '  [' + LTarea.Trabajo + ']', '')]);
  end;
  Result := ResultadoTexto(LTexto, False);
end;

function HerramientaPorQueLento(AArgumentos: TJSONObject): TJSONObject;
const
  MaxLineasLista = 10;
var
  LMinutos, LUmbral, LNumero: Integer;
  LRuta, LCarpeta, LBase, LArchivo, LNombre: string;
  LLineas: TList<string>;
  LAnalisis: TAnalisisLentitud;
  LGrupos: TArray<TGrupoPaso>;
  LGrupo: TGrupoPaso;
  LEvento, LCausa: TEventoLento;
  LCoincidencia: TCoincidencia;
  LResumen: TResumenBloqueos;
  LTexto: TStringBuilder;
  LHay: Boolean;
begin
  LBase := TRegistro.Ruta;
  if LBase = '' then
    Exit(ResultadoTexto(Tr('El registro está desactivado: no hay nada que cruzar.'), True));
  LMinutos := ArgumentoEnteroEntre(AArgumentos, 'minutos', 30, 1, 1440);
  LUmbral := ArgumentoEnteroEntre(AArgumentos, 'umbral_ms', 1000, 1, 3600000);
  LRuta := Trim(ArgumentoTexto(AArgumentos, 'ruta'));

  // Los archivos de registro, del más antiguo al más nuevo: miguguel.2.log, miguguel.1.log, miguguel.log.
  LCarpeta := ExtractFilePath(LBase);
  LNombre := ChangeFileExt(ExtractFileName(LBase), '');
  LLineas := TList<string>.Create;
  LTexto := TStringBuilder.Create;
  try
    for LArchivo in [TPath.Combine(LCarpeta, LNombre + '.2.log'), TPath.Combine(LCarpeta, LNombre + '.1.log'), LBase] do
      if TFile.Exists(LArchivo) then
        try
          LLineas.AddRange(TFile.ReadAllLines(LArchivo, TEncoding.UTF8));
        except
          on Exception do
            ;
        end;
    LAnalisis := TPorQueLento.Analizar(LLineas.ToArray, Now - LMinutos / 1440, Now, LRuta, LUmbral);

    LTexto.AppendLine(TrF('Ventana: los últimos %d minutos (desde %s); %d líneas de registro revisadas.', [LMinutos,
      FormatDateTime('yyyy-mm-dd hh:nn:ss', LAnalisis.Desde), LAnalisis.LineasLeidas]));

    // Lo que ocurre ahora mismo con el cerrojo.
    LResumen := TBloqueos.Resumen;
    if LResumen.PoseedorEtiqueta <> '' then
      LTexto.AppendLine(TrF('Ahora el cerrojo de la base lo retiene «%s» desde hace %d ms (último paso: «%s»).',
        [LResumen.PoseedorEtiqueta, Round(LResumen.PoseedorRetenidoMs), LResumen.PasoPoseedor]))
    else
      LTexto.AppendLine(Tr('Ahora nadie retiene el cerrojo de la base.'));

    if (Length(LAnalisis.Peticiones) = 0) and (LRuta <> '') then
      LTexto.AppendLine(TrF('Ninguna petición de la API pasó de %d ms con «%s».', [LUmbral, LRuta]))
    else if Length(LAnalisis.Peticiones) = 0 then
      LTexto.AppendLine(TrF('Ninguna petición de la API pasó de %d ms.', [LUmbral]))
    else
    begin
      LTexto.AppendLine(TrF('%d peticiones de la API pasaron de %d ms:', [Length(LAnalisis.Peticiones), LUmbral]));
      LNumero := 0;
      for LCoincidencia in LAnalisis.Coincidencias do
      begin
        Inc(LNumero);
        if LNumero > MaxLineasLista then
          Break;
        LTexto.Append('- ').Append(FormatDateTime('hh:nn:ss', LCoincidencia.Peticion.Momento)).Append(' · ')
          .AppendLine(LCoincidencia.Peticion.Texto);
        if Length(LCoincidencia.Causas) = 0 then
          LTexto.AppendLine('    ' + Tr('sin ningún paso lento, bloqueo ni consulta lenta registrados mientras duró: el ' +
              'registro no explica esta lentitud'))
        else
          for LCausa in LCoincidencia.Causas do
            LTexto.Append('    ').AppendLine(TrF('coincide con %s', [LCausa.Texto]));
      end;
    end;

    LGrupos := TPorQueLento.AgruparPasos(LAnalisis.Eventos);
    if Length(LGrupos) > 0 then
    begin
      LTexto.AppendLine(Tr('Pasos lentos en la ventana (veces · máximo · total):'));
      LNumero := 0;
      for LGrupo in LGrupos do
      begin
        Inc(LNumero);
        if LNumero > MaxLineasLista then
          Break;
        LTexto.Append('- ').Append(LGrupo.Clave).Append(' · ').Append(LGrupo.Veces).Append(' · ').Append(LGrupo.MaxMs)
          .Append(' ms · ').Append(LGrupo.TotalMs).AppendLine(' ms');
      end;
    end;
    LHay := False;
    LNumero := 0;
    for LEvento in LAnalisis.Eventos do
      if LEvento.Clase = clBloqueo then
      begin
        if not LHay then
          LTexto.AppendLine(Tr('Bloqueos de la base en la ventana:'));
        LHay := True;
        Inc(LNumero);
        if LNumero <= MaxLineasLista then
          LTexto.Append('- ').Append(FormatDateTime('hh:nn:ss', LEvento.Momento)).Append(' · ').AppendLine(LEvento.Texto);
      end;
    LHay := False;
    LNumero := 0;
    for LEvento in LAnalisis.Eventos do
      if LEvento.Clase = clConsulta then
      begin
        if not LHay then
          LTexto.AppendLine(Tr('Consultas lentas en la ventana:'));
        LHay := True;
        Inc(LNumero);
        if LNumero <= 5 then
          LTexto.Append('- ').Append(FormatDateTime('hh:nn:ss', LEvento.Momento)).Append(' · ').AppendLine(LEvento.Texto);
      end;
    if (Length(LAnalisis.Eventos) = 0) and (Length(LAnalisis.Peticiones) = 0) then
      LTexto.AppendLine(Tr('No hay nada lento registrado en la ventana.'));
    LTexto.Append(Tr('El registro guarda los pasos lentos, los bloqueos de la base, las consultas lentas y las ' +
        'peticiones de la API, pero no las peticiones web normales: una página lenta que no deja ninguna de esas ' +
        'líneas no se puede atribuir con esto. Para ver el estado en este instante usa bloqueos y perfil.'));
    Result := ResultadoTexto(Trim(LTexto.ToString), False);
  finally
    LTexto.Free;
    LLineas.Free;
  end;
end;

function HerramientaBloqueos(AArgumentos: TJSONObject): TJSONObject;
var
  LResumen: TResumenBloqueos;
  LEventos: TArray<TEventoBloqueo>;
  LEvento: TEventoBloqueo;
  LEstancado: string;
  LTexto: string;
  LLimite: Integer;
begin
  LLimite := ArgumentoEnteroEntre(AArgumentos, 'limit', 20, 1, 100);
  LResumen := TBloqueos.Resumen;
  LTexto := TrF('Cerrojo de la base (trazado %s):', [EstadoTrazado]) + sLineBreak;
  LTexto := LTexto + '  ' + TrF('adquisiciones: %d', [LResumen.Adquisiciones]) + sLineBreak;
  LTexto := LTexto + '  ' + TrF('espera: media %s, máxima %s',
    [Ms(LResumen.EsperaTotalMs / Divisor(LResumen.Adquisiciones)), Ms(LResumen.EsperaMaximaMs)]) + sLineBreak;
  LTexto := LTexto + '  ' + TrF('retención: máxima %s; esperas >= %d ms: %d; retenciones >= %d ms: %d',
    [Ms(LResumen.RetencionMaximaMs), TBloqueos.UmbralMs, LResumen.EsperasLentas, TBloqueos.UmbralMs,
    LResumen.RetencionesLargas]) + sLineBreak;
  if LResumen.PoseedorEtiqueta <> '' then
    LTexto := LTexto + '  ' + TrF('ahora lo retiene «%s» desde hace %s; último paso «%s» hace %s',
      [LResumen.PoseedorEtiqueta, Ms(LResumen.PoseedorRetenidoMs), LResumen.PasoPoseedor,
      Ms(LResumen.PasoPoseedorHaceMs)]) + sLineBreak
  else
    LTexto := LTexto + '  ' + Tr('ahora nadie lo retiene') + sLineBreak;
  if LResumen.EnEsperaAhora > 0 then
    LTexto := LTexto + '  ' + TrF('en espera: %d, la más larga %s («%s»)', [LResumen.EnEsperaAhora,
      Ms(LResumen.EsperaMasLargaAhoraMs), LResumen.EtiquetaEsperaAhora]) + sLineBreak;
  if TBloqueos.Estancado(LEstancado) then
    LTexto := LTexto + '  ESTANCADO: ' + LEstancado + sLineBreak;

  LEventos := TBloqueos.Eventos(LLimite);
  LTexto := LTexto + sLineBreak + Tr('Casos lentos recientes (más nuevos primero):') + sLineBreak;
  if Length(LEventos) = 0 then
    LTexto := LTexto + '  ' + Tr('(ninguno)') + sLineBreak;
  for LEvento in LEventos do
    LTexto := LTexto + '  ' + TrF('%s  «%s»  espera %s, retención %s', [FormatDateTime('hh:nn:ss', LEvento.Momento),
      LEvento.Etiqueta, Ms(LEvento.EsperaMs), Ms(LEvento.RetencionMs)]) + sLineBreak;
  Result := ResultadoTexto(LTexto, False);
end;

procedure RegistrarHerramientasTrazado(ALista: TJSONArray);
begin
  ALista.AddElement(Herramienta('perfil',
    Tr('Tiempos de las rutinas medidas (indexación por archivo y por fase, análisis, IA) y tareas recientes con su ' +
    'duración y trabajo. Sirve para ver qué parte de MiGuguel es lenta. Solo lectura.'),
    Esquema(['limit|integer|' + Tr('Cuántas rutinas y tareas mostrar (1 a 100). Por defecto 20.')], [])));
  ALista.AddElement(Herramienta('por_que_lento',
    Tr('Cruza el registro de MiGuguel en una ventana de tiempo y, para cada petición lenta de la API, dice qué pasos lentos, bloqueos de la base y consultas lentas coincidieron con ella, más qué retiene ahora el cerrojo. Solo cuenta con lo que el registro guarda: no están las peticiones web normales, y si no deja nada que coincida lo dice. Solo lee.'),
    Esquema([
      'minutos|integer|' + Tr('Cuántos minutos hacia atrás mirar (1 a 1440). Por defecto 30.'),
      'ruta|string|' + Tr('Texto que debe contener la petición de la API, por ejemplo /api/trabajos. Opcional.'),
      'umbral_ms|integer|' + Tr('Desde cuántos milisegundos una petición de la API se considera lenta. Por defecto 1000.')], [])));
  ALista.AddElement(Herramienta('bloqueos',
    Tr('Estado del cerrojo de la base de datos: quién lo retiene y en qué paso va, esperas, y los casos lentos ' +
    'recientes. Útil cuando la web se queda parada. Solo lectura.'),
    Esquema(['limit|integer|' + Tr('Cuántos casos lentos mostrar (1 a 100). Por defecto 20.')], [])));
end;

function DespacharTrazado(const ANombre: string; AArgumentos: TJSONObject): TJSONObject;
begin
  Result := nil;
  if ANombre = 'perfil' then
    Result := HerramientaPerfil(AArgumentos)
  else if ANombre = 'por_que_lento' then
    Result := HerramientaPorQueLento(AArgumentos)
  else if ANombre = 'bloqueos' then
    Result := HerramientaBloqueos(AArgumentos);
end;

end.
