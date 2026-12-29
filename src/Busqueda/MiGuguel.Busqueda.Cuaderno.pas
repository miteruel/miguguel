// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Cuaderno;

interface

type
  /// <summary>
  /// Cuaderno de una sesión de trabajo: qué archivos cambiaron desde una fecha, qué decisiones se tomaron y qué
  /// preguntas quedan abiertas. Pensado para cerrar una sesión de un agente o de una persona con un resumen.
  /// </summary>
  TCuaderno = class sealed
  public const
    /// <summary>Cuántos archivos distintos se leen como mucho de la base.</summary>
    MaxArchivos = 5000;
    /// <summary>Hasta aquí se listan los archivos uno a uno; con más se agrupan por carpeta.</summary>
    MaxArchivosListados = 40;
    MaxCarpetas = 15;
    MaxPreguntas = 15;
  public
    /// <summary>
    /// Líneas «- ...» de los archivos cambiados. Hasta MaxArchivosListados, una por archivo; con más, una por carpeta
    /// (relativa a ARaiz) con cuántos archivos cambiaron en ella, las MaxCarpetas con más cambios.
    /// </summary>
    class function ListarArchivos(const ARutas: TArray<string>; const ARaiz: string): string; static;
    /// <summary>ADesde en formato yyyy-mm-dd hh:nn:ss. Vacío: las últimas 24 horas.</summary>
    class function Construir(ATrabajoId: Integer; const ANombre, ARaiz, ADesde: string): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.StrUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Busqueda.Revision,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Decisiones,
  MiGuguel.Nucleo.Idioma;

class function TCuaderno.ListarArchivos(const ARutas: TArray<string>; const ARaiz: string): string;
var
  LRaiz, LRuta, LCarpeta: string;
  LCuentas: TDictionary<string, Integer>;
  LCarpetas: TList<string>;
  LTexto: TStringBuilder;
  I, LRestantes: Integer;
begin
  LTexto := TStringBuilder.Create;
  try
    if Length(ARutas) <= MaxArchivosListados then
    begin
      for LRuta in ARutas do
        LTexto.Append('- ').AppendLine(LRuta);
      Exit(LTexto.ToString);
    end;
    LRaiz := IncludeTrailingPathDelimiter(ARaiz);
    LCuentas := TDictionary<string, Integer>.Create;
    LCarpetas := TList<string>.Create;
    try
      for LRuta in ARutas do
      begin
        LCarpeta := ExtractFilePath(LRuta);
        if LCarpeta.StartsWith(LRaiz, True) then
          LCarpeta := Copy(LCarpeta, Length(LRaiz) + 1, MaxInt);
        if LCarpeta = '' then
          LCarpeta := '.';
        if LCuentas.ContainsKey(LCarpeta) then
          LCuentas[LCarpeta] := LCuentas[LCarpeta] + 1
        else
        begin
          LCuentas.Add(LCarpeta, 1);
          LCarpetas.Add(LCarpeta);
        end;
      end;
      LCarpetas.Sort(TComparer<string>.Construct(
        function(const A, B: string): Integer
        begin
          Result := LCuentas[B] - LCuentas[A];
          if Result = 0 then
            Result := CompareText(A, B);
        end));
      for I := 0 to Integer(LCarpetas.Count) - 1 do
      begin
        if I >= MaxCarpetas then
          Break;
        LTexto.AppendLine(TrF('- %s · %d archivos', [LCarpetas[I], LCuentas[LCarpetas[I]]]));
      end;
      LRestantes := Integer(LCarpetas.Count) - MaxCarpetas;
      if LRestantes > 0 then
        LTexto.AppendLine(TrF('- … y %d carpetas más', [LRestantes]));
    finally
      LCarpetas.Free;
      LCuentas.Free;
    end;
    Result := LTexto.ToString;
  finally
    LTexto.Free;
  end;
end;

class function TCuaderno.Construir(ATrabajoId: Integer; const ANombre, ARaiz, ADesde: string): string;
var
  LDesde: string;
  LConsulta: TFDQuery;
  LArchivos: TList<string>;
  LDecisiones: TArray<TDecision>;
  LDecision: TDecision;
  LPreguntas: TArray<string>;
  LPregunta: string;
  LHayDecision: Boolean;
  LTexto: TStringBuilder;
begin
  LDesde := Trim(ADesde);
  if LDesde = '' then
    LDesde := FormatDateTime('yyyy-mm-dd hh:nn:ss', Now - 1);

  LArchivos := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  LTexto := TStringBuilder.Create;
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT DISTINCT ruta FROM cambios_historial WHERE trabajo_id = ? AND fecha >= ? ' +
        'ORDER BY ruta LIMIT ?', [ATrabajoId, LDesde, MaxArchivos]);
      while not LConsulta.Eof do
      begin
        LArchivos.Add(LConsulta.Fields[0].AsString);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.Desbloquear;
    end;

    LTexto.AppendLine(TrF('# Cuaderno de sesión: %s', [ANombre]));
    LTexto.AppendLine(TrF('Desde %s', [LDesde]));
    LTexto.AppendLine;

    if LArchivos.Count >= MaxArchivos then
      LTexto.AppendLine(TrF('## Archivos cambiados (%d o más)', [LArchivos.Count]))
    else
      LTexto.AppendLine(TrF('## Archivos cambiados (%d)', [LArchivos.Count]));
    if LArchivos.Count = 0 then
      LTexto.AppendLine(Tr('- Ninguno desde esa fecha. Si cambiaste algo, reindexa el trabajo y vuelve a pedir el ' +
          'cuaderno.'))
    else
      LTexto.Append(ListarArchivos(LArchivos.ToArray, ARaiz));
    LTexto.AppendLine;

    // Decisiones registradas desde la fecha pedida. Las fechas tienen el mismo formato: se comparan como texto.
    LDecisiones := TDecisiones.DeRaiz(ARaiz, 200);
    LTexto.AppendLine(Tr('## Decisiones'));
    LHayDecision := False;
    for LDecision in LDecisiones do
      if LDecision.Creada >= LDesde then
      begin
        LTexto.Append('- ').Append(LDecision.Creada).Append(' · ').Append(LDecision.Ruta).Append(': ')
          .AppendLine(LDecision.Texto);
        LHayDecision := True;
      end;
    if not LHayDecision then
      LTexto.AppendLine(Tr('- Ninguna decisión desde esa fecha.'));
    LTexto.AppendLine;

    // Preguntas abiertas de lo cambiado en la última indexación.
    LPreguntas := TPreguntasRevision.DeCambios(ATrabajoId, MaxPreguntas);
    LTexto.AppendLine(Tr('## Preguntas abiertas (de la última indexación)'));
    if Length(LPreguntas) = 0 then
      LTexto.AppendLine(Tr('- Ninguna.'))
    else
      for LPregunta in LPreguntas do
        LTexto.Append('- ').AppendLine(LPregunta);

    Result := LTexto.ToString;
  finally
    LTexto.Free;
    LConsulta.Free;
    LArchivos.Free;
  end;
end;

end.
