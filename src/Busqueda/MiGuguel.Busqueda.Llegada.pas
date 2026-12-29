// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Llegada;

interface

uses
  MiGuguel.Datos.Decisiones,
  MiGuguel.Datos.Encargos,
  MiGuguel.Datos.Notas,
  MiGuguel.Busqueda.Experimentos;

type
  /// <summary>
  /// Cuánto se sabe de qué encargo salió un commit: laEste (se hizo dentro de él y ningún otro había tocado el archivo desde
  /// el commit anterior), laAntes (lo cambió un solo encargo, y se confirmó después), laVarios (lo tocaron varios: no se
  /// elige), laEnMarcha (hay un encargo sin terminar: se sabrá al acabar), laSoloCommit (nada capturado).
  /// </summary>
  TLlegadaDeCommit = (laEste, laAntes, laVarios, laEnMarcha, laSoloCommit);

  TCommitArchivo = record
    CommitGit: string;
    /// <summary>yyyy-mm-dd hh:nn:ss, hora local.</summary>
    Fecha: string;
    Autor: string;
    Asunto: string;
    Llegada: TLlegadaDeCommit;
    /// <summary>Los ids de los encargos de los que pudo salir.</summary>
    Encargos: TArray<Integer>;
  end;

  /// <summary>De dónde sale una línea de un archivo, según git blame.</summary>
  TLineaArchivo = record
    /// <summary>False si el archivo no está en un repositorio git o no tiene esa línea.</summary>
    ConGit: Boolean;
    /// <summary>La línea no está en ningún commit: Commit solo lleva Llegada y Encargos, los que pudieron escribirla.</summary>
    SinConfirmar: Boolean;
    /// <summary>El último commit que cambió la línea.</summary>
    Commit: TCommitArchivo;
  end;

  THistoriaArchivo = record
    /// <summary>Del más reciente al más antiguo.</summary>
    Commits: TArray<TCommitArchivo>;
    /// <summary>Hay más commits que los que se dan.</summary>
    HayMasCommits: Boolean;
    /// <summary>False si el archivo no está en un repositorio git o git no respondió.</summary>
    ConGit: Boolean;
    Encargos: TArray<TToqueArchivo>;
    Decisiones: TArray<TDecision>;
    Notas: TArray<TNota>;
    /// <summary>Los experimentos fallidos del proyecto que nombran el archivo.</summary>
    Experimentos: TArray<TExperimento>;
  end;

  /// <summary>
  /// «Cómo se llegó aquí»: los encargos, los commits, las decisiones, las notas y los experimentos de un archivo. La ruta tiene
  /// que venir de la base, nunca del cliente: con su carpeta se llama a git.
  /// </summary>
  TLlegada = class sealed
  public const
    MaxCommits = 40;
    MaxEncargos = 60;
  public
    class function DeArchivo(const ARuta: string): THistoriaArchivo; static;
    /// <summary>El commit que cambió por última vez esa línea (desde 1) del archivo del disco, y sus encargos.</summary>
    class function DeLinea(const ARuta: string; ALinea: Integer): TLineaArchivo; static;
    /// <summary>
    /// Pone Llegada y Encargos en ACommits (los del archivo, del más reciente al más antiguo) según los encargos que lo
    /// tocaron. AFechaAnterior es la del commit que va detrás del último, o vacía si no hay más. AAbiertoDesde,
    /// TEncargos.AbiertoDesde.
    /// </summary>
    class procedure Atribuir(var ACommits: TArray<TCommitArchivo>; const AToques: TArray<TToqueArchivo>;
      const AFechaAnterior, AAbiertoDesde: string); static;
  end;

implementation

uses
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Git,
  MiGuguel.Busqueda.Bitacora;

const
  SeparadorCampo = #31;
  FormatoFecha = '--date=format-local:%Y-%m-%d %H:%M:%S';
  FormatoCommits = '--format=%H%x1f%cd%x1f%an%x1f%s';

class procedure TLlegada.Atribuir(var ACommits: TArray<TCommitArchivo>; const AToques: TArray<TToqueArchivo>;
  const AFechaAnterior, AAbiertoDesde: string);
var
  I: Integer;
  LAnterior: string;
  LToque: TToqueArchivo;
  LDentro: Boolean;
begin
  for I := 0 to Integer(High(ACommits)) do
  begin
    if I < Integer(High(ACommits)) then
      LAnterior := ACommits[I + 1].Fecha
    else
      LAnterior := AFechaAnterior;
    ACommits[I].Encargos := [];
    LDentro := False;
    for LToque in AToques do
    begin
      // «confirmado»: no lo cambió, solo hizo el commit.
      if (LToque.Cambio = 'confirmado') or (LToque.Encargo.Inicio > ACommits[I].Fecha) or
        (LToque.Encargo.Fin < LAnterior) then
        Continue;
      // Al acabar no dejó nada sin confirmar: un commit posterior no puede llevar nada suyo.
      if not LToque.SinConfirmar and (ACommits[I].Fecha > LToque.Encargo.Fin) then
        Continue;
      ACommits[I].Encargos := ACommits[I].Encargos + [LToque.Encargo.Id];
      LDentro := LDentro or MatchText(ACommits[I].CommitGit, LToque.Commits);
    end;
    if Length(ACommits[I].Encargos) > 1 then
      ACommits[I].Llegada := laVarios
    else if Length(ACommits[I].Encargos) = 1 then
    begin
      if LDentro then
        ACommits[I].Llegada := laEste
      else
        ACommits[I].Llegada := laAntes;
    end
    else if (AAbiertoDesde <> '') and (ACommits[I].Fecha >= AAbiertoDesde) then
      ACommits[I].Llegada := laEnMarcha
    else
      ACommits[I].Llegada := laSoloCommit;
  end;
end;

/// <summary>Los commits de la salida de git log con FormatoCommits.</summary>
function LeerCommits(const ASalida: string): TArray<TCommitArchivo>;
var
  LEntrada: string;
  LCampos: TArray<string>;
  LCommit: TCommitArchivo;
begin
  Result := [];
  for LEntrada in ASalida.Split([#0]) do
  begin
    // TrimLeft y no Trim: el separador cuenta como blanco y un asunto vacío se comería su campo.
    LCampos := TrimLeft(LEntrada).Split([SeparadorCampo], 4);
    if Length(LCampos) < 4 then
      Continue;
    LCommit := Default(TCommitArchivo);
    LCommit.CommitGit := LCampos[0];
    LCommit.Fecha := LCampos[1];
    LCommit.Autor := LCampos[2];
    LCommit.Asunto := LCampos[3];
    Result := Result + [LCommit];
  end;
end;

/// <summary>Los que dejaron algo sin confirmar después del último commit del archivo.</summary>
procedure AtribuirSinConfirmar(var ACommit: TCommitArchivo; const AToques: TArray<TToqueArchivo>; const AUltimoCommit,
  AAbiertoDesde: string);
var
  LToque: TToqueArchivo;
begin
  for LToque in AToques do
    if (LToque.Cambio <> 'confirmado') and LToque.SinConfirmar and (LToque.Encargo.Fin >= AUltimoCommit) then
      ACommit.Encargos := ACommit.Encargos + [LToque.Encargo.Id];
  if AAbiertoDesde <> '' then
    ACommit.Llegada := laEnMarcha
  else if Length(ACommit.Encargos) > 1 then
    ACommit.Llegada := laVarios
  else if Length(ACommit.Encargos) = 1 then
    ACommit.Llegada := laEste
  else
    ACommit.Llegada := laSoloCommit;
end;

class function TLlegada.DeLinea(const ARuta: string; ALinea: Integer): TLineaArchivo;
var
  LResultado: TResultadoGit;
  LCarpeta, LNombre, LRaiz, LHash, LEntonces, LEntrada, LAnterior, LAbierto: string;
  LToques: TArray<TToqueArchivo>;
  LCommits: TArray<TCommitArchivo>;
  LUno: TCommitArchivo;
  LUnico: TArray<TCommitArchivo>;
begin
  Result := Default(TLineaArchivo);
  LCarpeta := ExcludeTrailingPathDelimiter(ExtractFilePath(ARuta));
  LNombre := ExtractFileName(ARuta);
  if (ALinea < 1) or not DirectoryExists(LCarpeta) then
    Exit;
  LResultado := TGit.Ejecutar(LCarpeta, ['rev-parse', '--show-toplevel']);
  if not LResultado.Correcto then
    Exit;
  LRaiz := Trim(LResultado.Salida).Replace('/', '\');
  LToques := TEncargos.DeArchivo(ARuta, MaxEncargos);
  LAbierto := TEncargos.AbiertoDesde(TAnalisisBitacora.TrabajoDeRuta(ARuta));
  LResultado := TGit.Ejecutar(LCarpeta, ['--no-optional-locks', '--literal-pathspecs', 'blame', '--porcelain', '-L',
    IntToStr(ALinea) + ',' + IntToStr(ALinea), '--', LNombre]);
  if not LResultado.Correcto then
  begin
    // Un archivo nuevo que git aún no sigue: ninguna línea suya está en un commit.
    LResultado := TGit.Ejecutar(LCarpeta, ['--no-optional-locks', '--literal-pathspecs', 'ls-files', '--others', '--', LNombre]);
    Result.ConGit := LResultado.Correcto and (Trim(LResultado.Salida) <> '');
    Result.SinConfirmar := Result.ConGit;
    if Result.ConGit then
      AtribuirSinConfirmar(Result.Commit, LToques, '', LAbierto);
    Exit;
  end;
  Result.ConGit := True;
  LHash := LResultado.Salida.Split([' '])[0];
  LEntonces := '';
  for LEntrada in LResultado.Salida.Replace(#13, '').Split([#10]) do
    if LEntrada.StartsWith('filename ') then
    begin
      LEntonces := LEntrada.Substring(9);
      Break;
    end;
  Result.SinConfirmar := LHash.Trim(['0']) = '';
  if Result.SinConfirmar then
  begin
    LResultado := TGit.Ejecutar(LCarpeta, ['--no-optional-locks', '--literal-pathspecs', 'log', '-z', '-n', '1', FormatoFecha,
      FormatoCommits, '--', LNombre]);
    LAnterior := '';
    for LUno in LeerCommits(LResultado.Salida) do
      LAnterior := LUno.Fecha;
    AtribuirSinConfirmar(Result.Commit, LToques, LAnterior, LAbierto);
    Exit;
  end;

  LResultado := TGit.Ejecutar(LRaiz, ['log', '-z', '-n', '1', FormatoFecha, FormatoCommits, LHash]);
  LCommits := LeerCommits(LResultado.Salida);
  if Length(LCommits) = 0 then
  begin
    Result := Default(TLineaArchivo);
    Exit;
  end;
  // El anterior del archivo, con el nombre que tenía entonces: antes de él, un encargo no pudo dejar nada para este.
  LAnterior := '';
  LResultado := TGit.Ejecutar(LRaiz, ['--literal-pathspecs', 'log', '--follow', '-z', '-n', '2', FormatoFecha, FormatoCommits, LHash,
    '--', LEntonces]);
  if LResultado.Correcto then
    for LUno in LeerCommits(LResultado.Salida) do
      if (LUno.CommitGit <> LHash) and (LAnterior = '') then
        LAnterior := LUno.Fecha;
  LUnico := [LCommits[0]];
  Atribuir(LUnico, LToques, LAnterior, LAbierto);
  Result.Commit := LUnico[0];
end;

class function TLlegada.DeArchivo(const ARuta: string): THistoriaArchivo;
var
  LResultado: TResultadoGit;
  LCarpeta, LFechaAnterior: string;
  LExperimento: TExperimento;
begin
  Result := Default(THistoriaArchivo);
  Result.Encargos := TEncargos.DeArchivo(ARuta, MaxEncargos);
  Result.Decisiones := TDecisiones.DeArchivo(ARuta);
  Result.Notas := TNotas.DeArchivo(ARuta);

  LCarpeta := ExcludeTrailingPathDelimiter(ExtractFilePath(ARuta));
  if not DirectoryExists(LCarpeta) then
    Exit;
  LResultado := TGit.Ejecutar(LCarpeta, ['rev-parse', '--show-toplevel']);
  if not LResultado.Correcto then
    Exit;
  for LExperimento in TExperimentos.Leer(Trim(LResultado.Salida).Replace('/', '\')) do
    if TExperimentos.Nombra(LExperimento, ARuta) then
      Result.Experimentos := Result.Experimentos + [LExperimento];

  // Uno más de los que se dan: su fecha hace falta para atribuir el último.
  LResultado := TGit.Ejecutar(LCarpeta, ['--no-optional-locks', '--literal-pathspecs', 'log', '--follow', '-z', '-n',
    IntToStr(MaxCommits + 1), FormatoFecha, FormatoCommits, '--',
    ExtractFileName(ARuta)]);
  Result.ConGit := LResultado.Correcto;
  if not Result.ConGit then
    Exit;
  Result.Commits := LeerCommits(LResultado.Salida);
  LFechaAnterior := '';
  Result.HayMasCommits := Length(Result.Commits) > MaxCommits;
  if Result.HayMasCommits then
  begin
    LFechaAnterior := Result.Commits[MaxCommits].Fecha;
    SetLength(Result.Commits, MaxCommits);
  end;
  Atribuir(Result.Commits, Result.Encargos, LFechaAnterior, TEncargos.AbiertoDesde(TAnalisisBitacora.TrabajoDeRuta(ARuta)));
end;

end.
