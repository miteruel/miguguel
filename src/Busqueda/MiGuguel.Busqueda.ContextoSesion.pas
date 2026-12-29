// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.ContextoSesion;

interface

type
  /// <summary>
  /// Lo que hace falta saber al empezar una sesión de trabajo: en qué punto está el repositorio y qué trabajos del índice
  /// siguen en marcha. Solo lee: ejecuta git con comandos de consulta (status y log) y consulta la base.
  /// </summary>
  TContextoSesion = class sealed
  public
    /// <summary>
    /// Rama, commit, cambios sin confirmar (con sus primeros archivos) y los últimos ACommits commits del repositorio que
    /// contiene ARaiz. Si no hay repositorio legible, lo dice.
    /// </summary>
    class function Repositorio(const ARaiz: string; ACommits: Integer): string; static;
    /// <summary>Los trabajos que están ejecutando, en cola, pausados, interrumpidos o con error. Vacío: todos en reposo.</summary>
    class function TrabajosEnCurso: string; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Repos,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Git;

const
  MaxArchivosCambiados = 15;
  MaxTrabajos = 15;

/// <summary>Las líneas no vacías de una salida de git.</summary>
function LineasDe(const ASalida: string): TArray<string>;
var
  LPartes: TArray<string>;
  LParte: string;
  LLista: TArray<string>;
  N: Integer;
begin
  LPartes := ASalida.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
  SetLength(LLista, Length(LPartes));
  N := 0;
  for LParte in LPartes do
    if Trim(LParte) <> '' then
    begin
      LLista[N] := TrimRight(LParte);
      Inc(N);
    end;
  SetLength(LLista, N);
  Result := LLista;
end;

class function TContextoSesion.Repositorio(const ARaiz: string; ACommits: Integer): string;
var
  LEstado, LCambios, LHistorial: TResultadoGit;
  LInfo: TRepositorio;
  LTexto: TStringBuilder;
  LLineas: TArray<string>;
  I, LLimite: Integer;
begin
  if not TGit.Disponible then
    Exit(Tr('git no está disponible en este equipo.'));
  // core.fsmonitor puede lanzar un programa del propio repositorio: se apaga, aquí solo se consulta.
  LEstado := TGit.Ejecutar(ARaiz, ['-c', 'core.fsmonitor=false', 'status', '--porcelain=v2', '--branch']);
  if not LEstado.Correcto then
    Exit(Tr('No hay un repositorio git legible en la raíz del trabajo.'));

  LInfo := Default(TRepositorio);
  TRepos.ParsearEstado(LEstado.Salida, LInfo);
  LTexto := TStringBuilder.Create;
  try
    LTexto.Append('Rama ').Append(IfThen(LInfo.Rama <> '', LInfo.Rama, '(desconocida)')).Append(' · commit ')
      .Append(LInfo.Commit);
    if LInfo.Upstream <> '' then
      LTexto.Append(' · ').Append(LInfo.Upstream).Append(': adelantada ').Append(LInfo.Adelantados).Append(', retrasada ')
        .Append(LInfo.Retrasados);
    LTexto.AppendLine;
    LTexto.Append('Cambios sin confirmar: ').Append(LInfo.Cambios).Append(' · sin seguimiento: ')
      .Append(LInfo.SinSeguimiento).AppendLine;

    LCambios := TGit.Ejecutar(ARaiz, ['-c', 'core.fsmonitor=false', 'status', '--short']);
    if LCambios.Correcto then
    begin
      LLineas := LineasDe(LCambios.Salida);
      LLimite := Integer(Length(LLineas));
      if LLimite > MaxArchivosCambiados then
        LLimite := MaxArchivosCambiados;
      for I := 0 to LLimite - 1 do
        LTexto.Append('  ').AppendLine(LLineas[I]);
      if Integer(Length(LLineas)) > MaxArchivosCambiados then
        LTexto.Append('  ... y ').Append(Integer(Length(LLineas)) - MaxArchivosCambiados).AppendLine(' más.');
    end;

    LHistorial := TGit.Ejecutar(ARaiz, ['log', '-n', IntToStr(ACommits), '--date=short', '--pretty=format:%h %ad %s']);
    if LHistorial.Correcto then
    begin
      LLineas := LineasDe(LHistorial.Salida);
      LTexto.AppendLine('Últimos commits:');
      for I := 0 to Integer(Length(LLineas)) - 1 do
        LTexto.Append('  ').AppendLine(LLineas[I]);
    end;
    Result := TrimRight(LTexto.ToString);
  finally
    LTexto.Free;
  end;
end;

class function TContextoSesion.TrabajosEnCurso: string;
var
  LTrabajos: TArray<TTrabajo>;
  LTrabajo: TTrabajo;
  LTexto: TStringBuilder;
  LListados: Integer;
begin
  // Los métodos de TRepositorioTrabajos toman el cerrojo por su cuenta.
  LTrabajos := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
  LTexto := TStringBuilder.Create;
  try
    LListados := 0;
    for LTrabajo in LTrabajos do
    begin
      if not ((LTrabajo.Estado = EstadoEjecutando) or (LTrabajo.Estado = EstadoEnCola) or (LTrabajo.Estado = EstadoPausado) or
        (LTrabajo.Estado = EstadoInterrumpido) or (LTrabajo.Estado = EstadoError)) then
        Continue;
      Inc(LListados);
      if LListados > MaxTrabajos then
        Continue;
      LTexto.Append('- ').Append(LTrabajo.Nombre).Append(': ').Append(LTrabajo.Estado);
      if LTrabajo.Fase <> '' then
        LTexto.Append(' (').Append(LTrabajo.Fase).Append(')');
      LTexto.Append(' · ').Append(LTrabajo.ArchivosProcesados).Append('/').Append(LTrabajo.ArchivosTotales)
        .AppendLine(' archivos');
    end;
    if LListados = 0 then
      Exit('Ninguno: todos los trabajos están terminados, cancelados o inactivos.');
    if LListados > MaxTrabajos then
      LTexto.Append('... y ').Append(LListados - MaxTrabajos).AppendLine(' más.');
    Result := TrimRight(LTexto.ToString);
  finally
    LTexto.Free;
  end;
end;

end.
