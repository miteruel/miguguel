// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Vision;

interface

type
  /// <summary>
  /// Textos de resumen para que un modelo entienda el índice sin leerlo entero: estado de los trabajos, reglas del
  /// proyecto, capas y la ficha de una carpeta. Cada texto va ordenado y acotado; si hay más de lo que cabe, lo dice.
  /// Las cifras son las del índice tal como está: si un archivo ha cambiado, usa frescura.
  /// </summary>
  TVision = class sealed
  public const
    MaximoReglas = 100;
    /// <summary>Líneas de detalle que da la herramienta MCP «reglas»: el recuento por regla ya va arriba.</summary>
    MaximoReglasMcp = 30;
    MaximoInfracciones = 50;
    MaximoAcopladas = 5;
  public
    class function EstadoIndice: string; static;
    /// <summary>Infracciones de las reglas; con ATrabajoId > 0, solo de ese trabajo. Como mucho AMaximo líneas de detalle.</summary>
    class function Reglas(ATrabajoId: Integer = 0; AMaximo: Integer = MaximoReglas): string; static;
    /// <summary>Arquitectura por capas; con ATrabajoId > 0, solo de ese trabajo.</summary>
    class function Capas(ATrabajoId: Integer = 0): string; static;
    /// <summary>Ficha de una carpeta indexada, con las unidades más acopladas de su trabajo. AEncontrado False si no está en el índice.</summary>
    class function ProyectoResumen(const ARuta: string; out AEncontrado: Boolean): string; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Rutas,
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.StrUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Busqueda.Capas,
  MiGuguel.Datos.Fases,
  MiGuguel.Busqueda.Grafo,
  MiGuguel.Busqueda.Reglas,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.FichaProyecto;

const
  // Códigos de las reglas del proyecto, con su nombre para la cabecera del resumen.
  CodigosReglas: array[0..2] of string = ('R1', 'R2', 'R3');

/// <summary>Nombre de la regla I (0 a 2) para la cabecera del resumen, en el idioma del hilo.</summary>
function TituloRegla(I: Integer): string;
begin
  case I of
    0: Result := Tr('unidad sin registrar en el .dpr o .dproj');
    1: Result := Tr('SQL armado con +');
  else
    Result := Tr('acentos sin BOM UTF-8');
  end;
end;

/// <summary>Hace cuánto fue el último avance de una fase, en texto corto.</summary>
function EdadAvance(AInstante: TDateTime): string;
var
  LMinutos: Integer;
begin
  if AInstante <= 0 then
    Exit(Tr('sin marca de tiempo (anterior a la v50)'));
  LMinutos := Integer(Trunc((Now - AInstante) * 1440));
  if LMinutos < 1 then
    Result := Tr('hace menos de un minuto')
  else if LMinutos < 60 then
    Result := TrF('hace %d min', [LMinutos])
  else
    Result := TrF('hace %d h %d min', [LMinutos div 60, LMinutos mod 60]);
end;

class function TVision.EstadoIndice: string;
var
  LTrabajos: TArray<TTrabajo>;
  LTrabajo: TTrabajo;
  LFases: TArray<TFaseTrabajo>;
  LFase: TFaseTrabajo;
  LLinea: string;
  LTexto: TStringBuilder;
begin
  // Los métodos de TRepositorioTrabajos toman el lock por su cuenta.
  LTrabajos := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
  if Length(LTrabajos) = 0 then
    Exit(Tr('No hay trabajos en el índice.'));

  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('Trabajos: %d. Los de estado distinto de terminado pueden tener resultados incompletos.',
      [Integer(Length(LTrabajos))]));
    for LTrabajo in LTrabajos do
    begin
      LLinea := '- ' + LTrabajo.Nombre + ': ' + LTrabajo.Estado;
      if LTrabajo.Fase <> '' then
        LLinea := LLinea + ' (' + LTrabajo.Fase + ')';
      LLinea := LLinea + ', ' + TrF('%d/%d archivos', [LTrabajo.ArchivosProcesados, LTrabajo.ArchivosTotales]);
      // Una fase con progreso propio (resúmenes, embeddings...) dice cuánto le queda y qué trata ahora.
      if LTrabajo.Fase <> '' then
      begin
        TFabricaConexiones.Bloquear;
        try
          LFases := TFasesTrabajo.Listar(TFabricaConexiones.Conexion, LTrabajo.Id);
        finally
          TFabricaConexiones.Desbloquear;
        end;
        for LFase in LFases do
          if (LFase.Fase = LTrabajo.Fase) and (LFase.Total > 0) then
            if LFase.Elemento <> '' then
              LLinea := LLinea + ' ' + TrF('· fase %s %d/%d (ahora: %s)', [LFase.Fase, LFase.Procesados, LFase.Total,
                LFase.Elemento])
            else
              LLinea := LLinea + ' ' + TrF('· fase %s %d/%d', [LFase.Fase, LFase.Procesados, LFase.Total]);
      end;
      if not LTrabajo.Visible then
        LLinea := LLinea + ' ' + Tr('· oculto');
      if LTrabajo.Vigilar then
        LLinea := LLinea + ' ' + Tr('· vigilado');
      if LTrabajo.FechaFin <> '' then
        LLinea := LLinea + ' ' + TrF('· última indexación terminada: %s', [LTrabajo.FechaFin])
      else
        LLinea := LLinea + ' ' + Tr('· nunca terminada');
      if LTrabajo.UltimoError <> '' then
        LLinea := LLinea + ' ' + TrF('· último error: %s', [LTrabajo.UltimoError]);
      // Pendientes en el trabajo (embeddings, resúmenes...): sin esto un trabajo pausado parece terminado.
      if (LTrabajo.Estado <> 'terminado') and (LTrabajo.EmbeddingsTotales > LTrabajo.EmbeddingsProcesados) then
        LLinea := LLinea + ' · ' + TrF('embeddings %d/%d', [LTrabajo.EmbeddingsProcesados,
          LTrabajo.EmbeddingsTotales]);
      LTexto.AppendLine(LLinea);
      // Fases en curso o paradas: en qué van, cuántas unidades llevan y desde cuándo no avanzan.
      LFases := TFasesTrabajo.Listar(TFabricaConexiones.Conexion, LTrabajo.Id);
      for LFase in LFases do
      begin
        if LFase.Estado = TFasesTrabajo.EstadoEnCurso then
        begin
          if LFase.Elemento <> '' then
            LTexto.AppendLine('  ' + TrF('· en curso: %s %d/%d (ahora: %s), último avance %s', [LFase.Fase,
              LFase.Procesados, LFase.Total, LFase.Elemento, EdadAvance(LFase.Actualizado)]))
          else
            LTexto.AppendLine('  ' + TrF('· en curso: %s %d/%d, último avance %s', [LFase.Fase, LFase.Procesados,
              LFase.Total, EdadAvance(LFase.Actualizado)]));
        end
        else if (LFase.Estado = TFasesTrabajo.EstadoPendiente) and (LFase.Procesados > 0) and
          (LTrabajo.Estado <> 'terminado') then
          LTexto.AppendLine('  ' + TrF('· parada en %s %d/%d, último avance %s', [LFase.Fase, LFase.Procesados,
            LFase.Total, EdadAvance(LFase.Actualizado)]));
      end;
    end;
    Result := LTexto.ToString;
  finally
    LTexto.Free;
  end;
end;

class function TVision.Reglas(ATrabajoId, AMaximo: Integer): string;
var
  LInfracciones: TArray<TInfraccion>;
  LInfraccion: TInfraccion;
  LCuenta: array[0..2] of Integer;
  LTexto: TStringBuilder;
  I, LMostradas: Integer;
  LTotal: Integer;
begin
  LInfracciones := TReglas.Evaluar(ATrabajoId);
  if Length(LInfracciones) = 0 then
    Exit(Tr('Ninguna infracción de las reglas de CLAUDE.md en el índice.'));

  for I := 0 to High(CodigosReglas) do
    LCuenta[I] := 0;
  for LInfraccion in LInfracciones do
    for I := 0 to High(CodigosReglas) do
      if LInfraccion.Codigo = CodigosReglas[I] then
        Inc(LCuenta[I]);

  LTexto := TStringBuilder.Create;
  try
    LTotal := Integer(Length(LInfracciones));
    LTexto.AppendLine(TrF('Infracciones de las reglas de CLAUDE.md: %d. R2 es una heurística: puede dar falsos ' +
        'positivos.', [LTotal]));
    for I := 0 to High(CodigosReglas) do
      LTexto.AppendLine('- ' + CodigosReglas[I] + ' (' + TituloRegla(I) + '): ' + IntToStr(LCuenta[I]));

    LMostradas := 0;
    for LInfraccion in LInfracciones do
    begin
      if LMostradas >= AMaximo then
        Break;
      LTexto.Append('[' + LInfraccion.Codigo + '] ' + LInfraccion.Severidad + ' ' + LInfraccion.Ruta);
      if LInfraccion.Linea > 0 then
        LTexto.Append(':' + IntToStr(LInfraccion.Linea));
      LTexto.AppendLine(': ' + LInfraccion.Detalle);
      Inc(LMostradas);
    end;
    if LTotal > LMostradas then
      LTexto.AppendLine(TrF('… y %d más.', [LTotal - LMostradas]));
    Result := LTexto.ToString;
  finally
    LTexto.Free;
  end;
end;

class function TVision.Capas(ATrabajoId: Integer): string;
var
  LResumen: TResumenCapas;
  LArco: TArcoCapas;
  LInfraccion: TInfraccionCapas;
  LTexto: TStringBuilder;
  I: Integer;
begin
  LResumen := TCapas.Analizar(ATrabajoId);
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('Orden de capas (de la superior a la inferior): %s.', [string.Join(' > ', LResumen.Orden)]));
    LTexto.AppendLine(Tr('Una capa puede usar las que están por debajo, nunca al revés.'));
    LTexto.AppendLine(Tr('Dependencias entre capas:'));
    if Length(LResumen.Arcos) = 0 then
      LTexto.AppendLine(Tr('- ninguna entre capas indexadas.'));
    for LArco in LResumen.Arcos do
      LTexto.AppendLine('- ' + LArco.Desde + ' → ' + LArco.Hacia + ': ' + IntToStr(LArco.Cuenta));

    LTexto.AppendLine(TrF('Infracciones: %d.', [LResumen.TotalInfracciones]));
    for I := 0 to Integer(High(LResumen.Infracciones)) do
    begin
      if I >= MaximoInfracciones then
        Break;
      LInfraccion := LResumen.Infracciones[I];
      LTexto.AppendLine('- ' + TrF('%s (%s) usa %s (%s)', [LInfraccion.UnidadDesde, LInfraccion.CapaDesde,
        LInfraccion.UnidadHacia, LInfraccion.CapaHacia]));
    end;
    if LResumen.TotalInfracciones > MaximoInfracciones then
      LTexto.AppendLine(TrF('… y %d más.', [LResumen.TotalInfracciones - MaximoInfracciones]));
    Result := LTexto.ToString;
  finally
    LTexto.Free;
  end;
end;

class function TVision.ProyectoResumen(const ARuta: string; out AEncontrado: Boolean): string;
var
  LRuta, LTrabajo: string;
  LConsulta: TFDQuery;
  LFicha: TFichaProyecto;
  LGrafo: TGrafoUnidades;
  LAcopladas: TArray<TAcoplamiento>;
  LAcoplamiento: TAcoplamiento;
  LComando: TComandoProyecto;
  LTexto: TStringBuilder;
  LRequisito, LAviso: string;
begin
  AEncontrado := False;
  LRuta := '';
  LTrabajo := '';

  // Solo carpetas del índice: la ruta se busca en la base y nunca se lee sin haberla encontrado antes.
  TFabricaConexiones.Bloquear;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT c.ruta, t.nombre FROM carpetas c JOIN trabajos t ON t.id = c.trabajo_id ' +
      'WHERE c.ruta_minusculas = ? AND ' + CondicionTrabajoVisible('c.trabajo_id'),
      [TRutas.Minusculas(ExcludeTrailingPathDelimiter(Trim(ARuta)))]);
    if not LConsulta.Eof then
    begin
      LRuta := LConsulta.Fields[0].AsString;
      LTrabajo := LConsulta.Fields[1].AsString;
    end;
    LConsulta.Close;
  finally
    LConsulta.Free;
    TFabricaConexiones.Desbloquear;
  end;
  if LRuta = '' then
    Exit(Tr('Esa carpeta no está en el índice. Usa una ruta de las que aparecen en los resultados de búsqueda.'));
  AEncontrado := True;

  LFicha := TFichaProyectos.Leer(LRuta);
  LGrafo := TGrafoUnidades.Cargar(LTrabajo);
  try
    LAcopladas := LGrafo.MasAcopladas(MaximoAcopladas);
  finally
    LGrafo.Free;
  end;

  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('Carpeta: %s (trabajo «%s»)', [LRuta, LTrabajo]));
    if not LFicha.Deteccion.Existe then
    begin
      LTexto.AppendLine(Tr('La carpeta ya no existe en disco. Reindexa el trabajo.'));
      Exit(LTexto.ToString);
    end;
    if LFicha.Deteccion.EsProyecto then
      LTexto.AppendLine(TrF('Tipo: %s', [string.Join(', ', LFicha.Deteccion.Tipos)]))
    else if LFicha.Deteccion.EsContenedor then
      LTexto.AppendLine(TrF('Tipo: carpeta de proyectos (contiene al menos %d)', [LFicha.Deteccion.SubProyectos]))
    else
      LTexto.AppendLine(Tr('Tipo: no se detecta un proyecto en esta carpeta.'));
    if LFicha.Deteccion.Repositorio then
      LTexto.AppendLine(Tr('Repositorio git: sí.'));

    LTexto.AppendLine(Tr('Comandos declarados (no se ejecutan desde aquí):'));
    if Length(LFicha.Comandos) = 0 then
      LTexto.AppendLine(Tr('- ninguno.'));
    for LComando in LFicha.Comandos do
      LTexto.AppendLine('- ' + LComando.Etiqueta + ': ' + LComando.Linea);

    LRequisito := string.Join('; ', LFicha.Requisitos);
    if LRequisito = '' then
      LTexto.AppendLine(Tr('Requisitos: ninguno detectado.'))
    else
      LTexto.AppendLine(TrF('Requisitos: %s.', [LRequisito]));
    LTexto.AppendLine(TrF('Licencia: %s.', [LFicha.Licencia]));

    LTexto.AppendLine('Salud:');
    if Length(LFicha.Salud) = 0 then
      LTexto.AppendLine(Tr('- sin avisos.'));
    for LAviso in LFicha.Salud do
      LTexto.AppendLine('- ' + LAviso);

    LTexto.AppendLine(Tr('Unidades más acopladas del trabajo:'));
    if Length(LAcopladas) = 0 then
      LTexto.AppendLine(Tr('- ninguna con dependencias indexadas.'));
    for LAcoplamiento in LAcopladas do
      LTexto.AppendLine('- ' + TrF('%s (la usan %d, usa %d)', [LAcoplamiento.Nombre, LAcoplamiento.Entrada,
        LAcoplamiento.Salida]));
    Result := LTexto.ToString;
  finally
    LTexto.Free;
  end;
end;

end.
