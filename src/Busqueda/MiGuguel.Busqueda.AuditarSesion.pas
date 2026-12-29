// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.AuditarSesion;

// Análisis de las llamadas MCP de una sesión (un cliente) a partir de la auditoría. Es una función pura: recibe los
// eventos ya leídos, en orden cronológico, y devuelve el texto del informe. Así se prueba sin base de datos.
//
// Clasifica cada llamada en consulta (riesgo bajo), cambio (riesgo medio o superior y resultado ok) o comprobación
// (una lista cerrada: comprobar_proyecto, puerta_de_commit...). Marca dos cosas: un cambio sin una consulta anterior del
// mismo trabajo, y un cambio sin una comprobación posterior. Solo ve lo que pasó por el MCP: las ediciones que el agente
// hace con sus propias herramientas no aparecen.

interface

uses
  MiGuguel.Datos.AuditoriaMcp;

type
  TAnalisisSesion = class sealed
  public
    /// <summary>Informe en texto. AHoras solo se usa para el encabezado; los eventos ya vienen filtrados.</summary>
    class function Analizar(const AEventos: TArray<TEventoAuditoria>; const ACliente: string; AHoras: Integer): string; static;
    class function EsComprobacion(const AHerramienta: string): Boolean; static;
    class function EsConsulta(const AEvento: TEventoAuditoria): Boolean; static;
    class function EsCambio(const AEvento: TEventoAuditoria): Boolean; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.StrUtils,
  System.SysUtils;

const
  Comprobaciones: array[0..5] of string = ('comprobar_proyecto', 'estado_comprobacion', 'puerta_de_commit',
    'comprobar_cambio', 'ejecutar_script', 'tuguguel_compilar');
  Resultados: array[0..4] of string = ('ok', 'error', 'rechazada', 'tiempo_agotado', 'desconocida');
  MaxCambiosListados = 20;

class function TAnalisisSesion.EsComprobacion(const AHerramienta: string): Boolean;
var
  LNombre: string;
begin
  Result := False;
  for LNombre in Comprobaciones do
    if LNombre = AHerramienta then
      Exit(True);
end;

class function TAnalisisSesion.EsConsulta(const AEvento: TEventoAuditoria): Boolean;
begin
  // Una comprobación también tiene riesgo bajo, pero cuenta como comprobación, no como consulta.
  Result := (AEvento.Riesgo = 'low') and (AEvento.Resultado = 'ok') and not EsComprobacion(AEvento.Herramienta);
end;

class function TAnalisisSesion.EsCambio(const AEvento: TEventoAuditoria): Boolean;
begin
  Result := (AEvento.Resultado = 'ok') and
    ((AEvento.Riesgo = 'medium') or (AEvento.Riesgo = 'high') or (AEvento.Riesgo = 'critical'));
end;

class function TAnalisisSesion.Analizar(const AEventos: TArray<TEventoAuditoria>; const ACliente: string;
  AHoras: Integer): string;
var
  LSalida: TStringBuilder;
  LTotales, LTrabajo, LLinea, LMarcas: string;
  LTrabajos: TList<string>;
  LEvento, LOtro: TEventoAuditoria;
  LResultado: string;
  LCuenta, LConsultas, LCambios, LComprobaciones, LListados: Integer;
  LI, LJ, LSinConsulta, LSinComprobar: Integer;
  LTieneConsulta, LTieneComprobacion: Boolean;
begin
  if Length(AEventos) = 0 then
  begin
    if ACliente = '' then
      Exit(TrF('No hay llamadas de todos los clientes en las últimas %d horas.', [AHoras]));
    Exit(TrF('No hay llamadas de «%s» en las últimas %d horas.', [ACliente, AHoras]));
  end;

  LTotales := '';
  for LResultado in Resultados do
  begin
    LCuenta := 0;
    for LEvento in AEventos do
      if LEvento.Resultado = LResultado then
        Inc(LCuenta);
    if LCuenta > 0 then
      LTotales := LTotales + IfThen(LTotales = '', '', ', ') + LResultado + ' ' + IntToStr(LCuenta);
  end;

  LSalida := TStringBuilder.Create;
  LTrabajos := TList<string>.Create;
  try
    if ACliente = '' then
      LSalida.AppendLine(TrF('Sesión de todos los clientes en las últimas %d horas: %d llamadas (%s).', [AHoras,
        Length(AEventos), LTotales]))
    else
      LSalida.AppendLine(TrF('Sesión de «%s» en las últimas %d horas: %d llamadas (%s).', [ACliente, AHoras,
        Length(AEventos), LTotales]));

    // Trabajos que aparecen, en el orden en que se usaron por primera vez.
    for LEvento in AEventos do
      if (LEvento.Trabajo <> '') and not LTrabajos.Contains(LEvento.Trabajo) then
        LTrabajos.Add(LEvento.Trabajo);

    if LTrabajos.Count > 0 then
    begin
      LSalida.AppendLine('');
      LSalida.AppendLine(Tr('Por trabajo:'));
      for LTrabajo in LTrabajos do
      begin
        LConsultas := 0;
        LCambios := 0;
        LComprobaciones := 0;
        for LEvento in AEventos do
        begin
          if LEvento.Trabajo <> LTrabajo then
            Continue;
          if EsConsulta(LEvento) then
            Inc(LConsultas)
          else if EsCambio(LEvento) then
            Inc(LCambios)
          else if EsComprobacion(LEvento.Herramienta) and (LEvento.Resultado = 'ok') then
            Inc(LComprobaciones);
        end;
        LSalida.AppendLine('- ' + LTrabajo + ': ' + IntToStr(LConsultas) + ' consultas, ' + IntToStr(LCambios) +
          ' cambios, ' + IntToStr(LComprobaciones) + ' comprobaciones');
      end;
    end;

    // Cambios, con sus marcas. Se cuentan todos; se listan los primeros.
    LSinConsulta := 0;
    LSinComprobar := 0;
    LListados := 0;
    LMarcas := '';
    for LI := 0 to Integer(High(AEventos)) do
    begin
      LEvento := AEventos[LI];
      if not EsCambio(LEvento) then
        Continue;
      LTieneConsulta := False;
      for LJ := 0 to LI - 1 do
        if (AEventos[LJ].Trabajo = LEvento.Trabajo) and EsConsulta(AEventos[LJ]) then
        begin
          LTieneConsulta := True;
          Break;
        end;
      LTieneComprobacion := False;
      for LJ := LI + 1 to Integer(High(AEventos)) do
      begin
        LOtro := AEventos[LJ];
        if (LOtro.Trabajo = LEvento.Trabajo) and EsComprobacion(LOtro.Herramienta) and (LOtro.Resultado = 'ok') then
        begin
          LTieneComprobacion := True;
          Break;
        end;
      end;
      // Un cambio sin trabajo indicado no tiene con qué compararse: no cuenta en los avisos.
      if (LEvento.Trabajo <> '') and not LTieneConsulta then
        Inc(LSinConsulta);
      if (LEvento.Trabajo <> '') and not LTieneComprobacion then
        Inc(LSinComprobar);
      Inc(LListados);
      if LListados <= MaxCambiosListados then
      begin
        LLinea := '- ' + Copy(LEvento.Fecha, 12, 5) + ' ' + LEvento.Herramienta;
        if LEvento.Trabajo = '' then
          LLinea := LLinea + ' ' + Tr('· sin trabajo indicado')
        else
        begin
          LLinea := TrF('%s en %s', [LLinea, LEvento.Trabajo]);
          if not LTieneConsulta then
            LLinea := LLinea + ' ' + Tr('· sin consulta previa del mismo trabajo');
          if not LTieneComprobacion then
            LLinea := LLinea + ' ' + Tr('· sin comprobación después');
        end;
        LMarcas := LMarcas + LLinea + sLineBreak;
      end;
    end;

    if LListados > 0 then
    begin
      LSalida.AppendLine('');
      LSalida.AppendLine(TrF('Cambios (%d):', [LListados]));
      LSalida.Append(LMarcas);
      if LListados > MaxCambiosListados then
        LSalida.AppendLine(TrF('- … y %d más', [LListados - MaxCambiosListados]));
    end;

    LSalida.AppendLine('');
    if (LSinConsulta = 0) and (LSinComprobar = 0) then
      LSalida.AppendLine(Tr('Avisos: ninguno.'))
    else
    begin
      LSalida.AppendLine('Avisos:');
      if LSinConsulta > 0 then
        LSalida.AppendLine(TrF('- %d cambio(s) sin consulta previa del mismo trabajo. Puede ser que la consulta ' +
            'quedara fuera de la ventana de tiempo.', [LSinConsulta]));
      if LSinComprobar > 0 then
        LSalida.AppendLine(TrF('- %d cambio(s) sin comprobación posterior (puerta_de_commit, ' +
            'comprobar_proyecto...).', [LSinComprobar]));
    end;
    LSalida.AppendLine(Tr('Solo cuenta lo que pasó por el MCP; las ediciones hechas con las herramientas propias del ' +
        'agente no aparecen.'));
    Result := LSalida.ToString.TrimRight;
  finally
    LTrabajos.Free;
    LSalida.Free;
  end;
end;

end.
