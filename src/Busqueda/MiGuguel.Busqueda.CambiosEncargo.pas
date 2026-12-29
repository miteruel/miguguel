// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.CambiosEncargo;

interface

uses
  System.SysUtils,
  MiGuguel.Datos.Encargos;

type
  /// <summary>De dónde sale lo que se enseña, de más a menos seguro.</summary>
  TOrigenCambio = (
    /// <summary>De lo que se guardó al empezar y al acabar: es exacto (EncargosFotosDias).</summary>
    ocGuardado,
    /// <summary>De los commits que se hicieron dentro del encargo.</summary>
    ocSusCommits,
    /// <summary>Del primer commit posterior que tocó el archivo: puede llevar algo de otros encargos.</summary>
    ocCommitPosterior,
    /// <summary>De lo que hay ahora sin confirmar: puede llevar cambios de después.</summary>
    ocSinConfirmar,
    ocNinguno);

  TTipoLineaCambio = (tcIgual, tcQuitada, tcAnadida, tcTramo, tcCommit);

  TLineaCambio = record
    Tipo: TTipoLineaCambio;
    Texto: string;
    /// <summary>Número de línea antes y después; 0 si no tiene.</summary>
    Antes: Integer;
    Despues: Integer;
  end;

  TCambioArchivo = record
    Origen: TOrigenCambio;
    Lineas: TArray<TLineaCambio>;
    /// <summary>True si había más de MaxLineas.</summary>
    Recortado: Boolean;
    /// <summary>git dice que no es texto: no hay líneas que enseñar.</summary>
    Binario: Boolean;
  end;

  /// <summary>
  /// Qué líneas cambiaron en un archivo de un encargo. No se guarda nada: se le pregunta a git cuando la persona lo abre. A git
  /// se le da la raíz del trabajo que está en la base y la ruta que se anotó en el encargo, nunca una que venga de la petición web.
  /// </summary>
  TCambiosEncargo = class sealed
  public const
    MaxLineas = 2000;
  public
    class function DeArchivo(const AEncargo: TEncargo; const AArchivo: TArchivoEncargo): TCambioArchivo; static;
    /// <summary>
    /// Lo que hay en el disco frente al último commit, sea de quien sea. ARuta tiene que venir de la base. AConGit: False si el
    /// archivo no está en un repositorio.
    /// </summary>
    class function DesdeElCommit(const ARuta: string; out AConGit: Boolean): TCambioArchivo; static;
    /// <summary>Las líneas que cambian entre dos contenidos. Los fines de línea no cuentan.</summary>
    class function Entre(const AAntes, ADespues: TBytes): TCambioArchivo; static;
    /// <summary>True si la ruta anotada está dentro de su trabajo, que sigue existiendo. Sin esto no se abre.</summary>
    class function EstaEnSuTrabajo(const AArchivo: TArchivoEncargo): Boolean; static;
    /// <summary>Las líneas de un parche de git. Cada commit empieza con una línea que lleva MarcaCommit.</summary>
    class function LeerParche(const AParche: string): TCambioArchivo; static;
  end;

implementation

uses
  System.DateUtils,
  System.Generics.Collections,
  System.IOUtils,
  System.StrUtils,
  MiGuguel.Nucleo.Git,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.FotosEncargo,
  MiGuguel.Datos.Trabajos;

const
  MarcaCommit = '@commit ';
  Formato = '--format=' + MarcaCommit + '%h %s';

function Linea(ATipo: TTipoLineaCambio; const ATexto: string; AAntes, ADespues: Integer): TLineaCambio;
begin
  Result.Tipo := ATipo;
  Result.Texto := ATexto;
  Result.Antes := AAntes;
  Result.Despues := ADespues;
end;

/// <summary>El primer número detrás de ASigno en «@@ -12,3 +14,5 @@».</summary>
function NumeroTras(const ATexto: string; ASigno: Char): Integer;
var
  I: Integer;
begin
  Result := 0;
  I := Pos(ASigno, ATexto) + 1;
  while (I > 1) and (I <= Length(ATexto)) and CharInSet(ATexto[I], ['0'..'9']) do
  begin
    Result := Result * 10 + Ord(ATexto[I]) - Ord('0');
    Inc(I);
  end;
end;

class function TCambiosEncargo.LeerParche(const AParche: string): TCambioArchivo;
var
  LLista: TList<TLineaCambio>;
  LEntrada, LTexto: string;
  LEnTramo: Boolean;
  LAntes, LDespues: Integer;
begin
  Result := Default(TCambioArchivo);
  LLista := TList<TLineaCambio>.Create;
  try
    LEnTramo := False;
    LAntes := 0;
    LDespues := 0;
    for LEntrada in AParche.Split([#10]) do
    begin
      if LLista.Count >= MaxLineas then
      begin
        Result.Recortado := True;
        Break;
      end;
      LTexto := LEntrada.TrimRight([#13]);
      // Dentro de un tramo, toda línea del archivo lleva delante un espacio, + o -: lo demás es de git.
      if LTexto.StartsWith(MarcaCommit) then
      begin
        LEnTramo := False;
        LLista.Add(Linea(tcCommit, Copy(LTexto, Length(MarcaCommit) + 1, MaxInt), 0, 0));
      end
      else if LTexto.StartsWith('diff --git ') then
        LEnTramo := False
      else if LTexto.StartsWith('@@ ') then
      begin
        LEnTramo := True;
        LAntes := NumeroTras(LTexto, '-');
        LDespues := NumeroTras(LTexto, '+');
        LLista.Add(Linea(tcTramo, LTexto, 0, 0));
      end
      else if not LEnTramo then
        Result.Binario := Result.Binario or LTexto.StartsWith('Binary files ')
      else if LTexto.StartsWith('+') then
      begin
        LLista.Add(Linea(tcAnadida, Copy(LTexto, 2, MaxInt), 0, LDespues));
        Inc(LDespues);
      end
      else if LTexto.StartsWith('-') then
      begin
        LLista.Add(Linea(tcQuitada, Copy(LTexto, 2, MaxInt), LAntes, 0));
        Inc(LAntes);
      end
      else if LTexto.StartsWith(' ') then
      begin
        LLista.Add(Linea(tcIgual, Copy(LTexto, 2, MaxInt), LAntes, LDespues));
        Inc(LAntes);
        Inc(LDespues);
      end;
    end;
    Result.Lineas := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

function TieneAlgo(const ACambio: TCambioArchivo): Boolean;
var
  LLinea: TLineaCambio;
begin
  Result := ACambio.Binario;
  for LLinea in ACambio.Lineas do
    if LLinea.Tipo in [tcQuitada, tcAnadida] then
      Exit(True);
end;

/// <summary>Lo que cambian esos commits en el archivo. False si no lo tocan o git ya no los tiene.</summary>
function DeCommits(const ARaiz, ARuta: string; const ACommits: TArray<string>; out ACambio: TCambioArchivo): Boolean;
var
  LArgumentos: TArray<string>;
  LResultado: TResultadoGit;
  LTexto, LCommit: string;
begin
  ACambio := Default(TCambioArchivo);
  if (Length(ACommits) = 0) or (ACommits[0] = '') then
    Exit(False);
  // Con estos parámetros el parche sale igual tenga lo que tenga la persona en su configuración de git.
  LArgumentos := ['show', '-m', '--first-parent', Formato, '--no-color', '--no-ext-diff', '--no-textconv', '--no-renames', '-p',
    '-U3', '--src-prefix=a/', '--dst-prefix=b/'];
  LResultado := TGit.Ejecutar(ARaiz, LArgumentos + ACommits + ['--', ARuta]);
  if not LResultado.Correcto and (Length(ACommits) > 1) then
  begin
    // Uno que ya no está, o que es de otro repositorio del mismo trabajo, hace fallar a todos: de uno en uno.
    LTexto := '';
    for LCommit in ACommits do
    begin
      LResultado := TGit.Ejecutar(ARaiz, LArgumentos + [LCommit, '--', ARuta]);
      if LResultado.Correcto then
        LTexto := LTexto + LResultado.Salida + #10;
    end;
    ACambio := TCambiosEncargo.LeerParche(LTexto);
    Exit(TieneAlgo(ACambio));
  end;
  Result := LResultado.Correcto;
  if Result then
  begin
    ACambio := TCambiosEncargo.LeerParche(LResultado.Salida);
    Result := TieneAlgo(ACambio);
  end;
end;

/// <summary>El primer commit que tocó el archivo después de esa fecha, o vacío.</summary>
function PrimerCommitTras(const ARaiz, ARuta, AFecha: string): string;
var
  LResultado: TResultadoGit;
  LFecha: TDateTime;
begin
  Result := '';
  if not TryISO8601ToDate(AFecha.Replace(' ', 'T'), LFecha) then
    Exit;
  // Git cuenta por segundos e incluye el de --since: uno hecho en ese mismo segundo puede ser de antes del encargo.
  LResultado := TGit.Ejecutar(ARaiz, ['log', '--reverse', '--format=%H',
    '--since=' + FormatDateTime('yyyy-mm-dd hh:nn:ss', IncSecond(LFecha)), '--', ARuta]);
  if LResultado.Correcto then
    Result := Trim(Copy(LResultado.Salida, 1, 40));
end;

/// <summary>Un archivo que git todavía no sigue: entero, como añadido. Los que ignora (configuración, claves) no se leen.</summary>
function SinSeguir(const ARaiz, ARuta, ACompleta: string; out ACambio: TCambioArchivo): Boolean;
var
  LResultado: TResultadoGit;
  LTexto: string;
  LTrozos: TArray<string>;
  I: Integer;
begin
  ACambio := Default(TCambioArchivo);
  LResultado := TGit.Ejecutar(ARaiz, ['ls-files', '--others', '--exclude-standard', '-z', '--', ARuta]);
  Result := LResultado.Correcto and (LResultado.Salida.Trim([#0, ' ', #13, #10]) <> '') and TFile.Exists(ACompleta);
  if not Result then
    Exit;
  LTexto := TGit.Texto(TFile.ReadAllBytes(ACompleta));
  if Pos(#0, LTexto) > 0 then
  begin
    ACambio.Binario := True;
    Exit;
  end;
  LTrozos := LTexto.Replace(#13#10, #10).TrimRight([#10]).Split([#10]);
  ACambio.Recortado := Integer(Length(LTrozos)) > TCambiosEncargo.MaxLineas;
  if ACambio.Recortado then
    SetLength(LTrozos, TCambiosEncargo.MaxLineas);
  SetLength(ACambio.Lineas, Length(LTrozos));
  for I := 0 to Integer(High(LTrozos)) do
    ACambio.Lineas[I] := Linea(tcAnadida, LTrozos[I], 0, I + 1);
end;

function RaizDe(const ATrabajo: string): string;
var
  LTrabajo: TTrabajo;
begin
  Result := '';
  TFabricaConexiones.BloquearLectura;
  try
    for LTrabajo in TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion) do
      if SameText(LTrabajo.Nombre, ATrabajo) then
        Exit(LTrabajo.RutaRaiz);
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

/// <summary>La carpeta en la que ejecutar git y la ruta del archivo para él. False si no está en un repositorio.</summary>
function Situar(const ACarpeta, ACompleta: string; out ARuta: string): Boolean;
var
  LResultado: TResultadoGit;
  LRaizGit: string;
begin
  ARuta := '';
  LResultado := TGit.Ejecutar(ACarpeta, ['rev-parse', '--show-toplevel']);
  if not LResultado.Correcto then
    Exit(False);
  LRaizGit := IncludeTrailingPathDelimiter(Trim(LResultado.Salida).Replace('/', '\'));
  Result := StartsText(LRaizGit, ACompleta);
  if Result then
    // literal: un corchete o un asterisco del nombre no son comodines.
    ARuta := ':(top,literal)' + Copy(ACompleta, Length(LRaizGit) + 1, MaxInt).Replace('\', '/');
end;

/// <summary>Lo que hay ahora sin confirmar en el archivo. False si no hay nada.</summary>
function SinConfirmar(const ACarpeta, ARuta, ACompleta: string; out ACambio: TCambioArchivo): Boolean;
var
  LResultado: TResultadoGit;
begin
  ACambio := Default(TCambioArchivo);
  LResultado := TGit.Ejecutar(ACarpeta, ['--no-optional-locks', 'diff', '--no-color', '--no-ext-diff', '--no-textconv',
    '--no-renames', '-U3', 'HEAD', '--', ARuta]);
  if LResultado.Correcto then
    ACambio := TCambiosEncargo.LeerParche(LResultado.Salida);
  Result := (LResultado.Correcto and TieneAlgo(ACambio)) or SinSeguir(ACarpeta, ARuta, ACompleta, ACambio);
  if Result then
    ACambio.Origen := ocSinConfirmar
  else
  begin
    ACambio := Default(TCambioArchivo);
    ACambio.Origen := ocNinguno;
  end;
end;

class function TCambiosEncargo.DesdeElCommit(const ARuta: string; out AConGit: Boolean): TCambioArchivo;
var
  LCarpeta, LRuta: string;
begin
  Result := Default(TCambioArchivo);
  Result.Origen := ocNinguno;
  LCarpeta := ExtractFileDir(ARuta);
  AConGit := TDirectory.Exists(LCarpeta) and Situar(LCarpeta, ARuta, LRuta);
  if AConGit then
    SinConfirmar(LCarpeta, LRuta, ARuta, Result);
end;

class function TCambiosEncargo.EstaEnSuTrabajo(const AArchivo: TArchivoEncargo): Boolean;
var
  LRaiz: string;
begin
  LRaiz := RaizDe(AArchivo.Trabajo);
  Result := (LRaiz <> '') and StartsText(IncludeTrailingPathDelimiter(LRaiz), AArchivo.Ruta) and not AArchivo.Ruta.Contains('\..\');
end;

class function TCambiosEncargo.Entre(const AAntes, ADespues: TBytes): TCambioArchivo;
var
  LCarpeta: string;
  LSalida: TBytes;
begin
  LCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-lineas-' + TGUID.NewGuid.ToString.Trim(['{', '}']));
  TDirectory.CreateDirectory(LCarpeta);
  try
    TFile.WriteAllBytes(TPath.Combine(LCarpeta, 'antes'), AAntes);
    TFile.WriteAllBytes(TPath.Combine(LCarpeta, 'despues'), ADespues);
    // Sale con 1 si son distintos.
    TGit.EjecutarBytes(LCarpeta, ['-c', 'core.autocrlf=false', 'diff', '--no-index', '--no-color', '--no-ext-diff', '--no-textconv',
      '--ignore-cr-at-eol', '-U3', 'antes', 'despues'], LSalida);
    Result := LeerParche(TGit.Texto(LSalida));
    Result.Origen := ocGuardado;
  finally
    TDirectory.Delete(LCarpeta, True);
  end;
end;

class function TCambiosEncargo.DeArchivo(const AEncargo: TEncargo; const AArchivo: TArchivoEncargo): TCambioArchivo;
var
  LRaiz, LCarpeta, LRuta: string;
  LCommit: TCommitEncargo;
  LCommits: TArray<string>;
  LAntes, LDespues: TBytes;
begin
  Result := Default(TCambioArchivo);
  Result.Origen := ocNinguno;
  if (AArchivo.Antes <> '') and (AArchivo.Despues <> '') and TFotosEncargo.Leer(AArchivo.Antes, LAntes) and
    TFotosEncargo.Leer(AArchivo.Despues, LDespues) then
    Exit(Entre(LAntes, LDespues));
  if not EstaEnSuTrabajo(AArchivo) then
    Exit;
  LRaiz := RaizDe(AArchivo.Trabajo);
  // Se le pregunta al repositorio en el que está el archivo, que puede estar dentro del del trabajo. Su carpeta puede haberse borrado.
  LCarpeta := ExcludeTrailingPathDelimiter(ExtractFilePath(ExcludeTrailingPathDelimiter(AArchivo.Ruta)));
  while (Length(LCarpeta) > Length(ExcludeTrailingPathDelimiter(LRaiz))) and not TDirectory.Exists(LCarpeta) do
    LCarpeta := ExtractFileDir(LCarpeta);
  if not TDirectory.Exists(LCarpeta) then
    Exit;
  LRaiz := LCarpeta;
  if not Situar(LRaiz, AArchivo.Ruta, LRuta) then
    Exit;

  for LCommit in TEncargos.Commits(AEncargo.Id) do
    if SameText(LCommit.Trabajo, AArchivo.Trabajo) then
      LCommits := LCommits + [LCommit.CommitGit];
  if DeCommits(LRaiz, LRuta, LCommits, Result) then
  begin
    Result.Origen := ocSusCommits;
    Exit;
  end;

  if AArchivo.SinConfirmar and (AEncargo.Fin <> '') then
  begin
    if DeCommits(LRaiz, LRuta, [PrimerCommitTras(LRaiz, LRuta, AEncargo.Fin)], Result) then
    begin
      Result.Origen := ocCommitPosterior;
      Exit;
    end;
    if SinConfirmar(LRaiz, LRuta, AArchivo.Ruta, Result) then
      Exit;
  end;
  Result := Default(TCambioArchivo);
  Result.Origen := ocNinguno;
end;

end.
