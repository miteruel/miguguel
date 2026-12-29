// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.HooksAgentes;

interface

type
  /// <summary>Qué hooks de MiGuguel tiene puestos una carpeta.</summary>
  TEstadoHooks = record
    /// <summary>settings.local.json, settings.json, los dos separados por comas, o vacío.</summary>
    Claude: string;
    /// <summary>hooks.json, o vacío. Que esté no quiere decir que la persona los haya aceptado en Codex.</summary>
    Codex: string;
  end;

  /// <summary>
  /// Los hooks que registran lo que hacen Claude Code y Codex en un trabajo: cómo están y ponerlos o quitarlos con
  /// tools\instalar-hooks-claude.ps1 y tools\instalar-hooks-codex.ps1, que son los que saben escribir esos archivos.
  /// Un hook es una orden que se ejecuta con los permisos de la persona: esto es solo para ella, desde la página
  /// /registrar-agentes. Ninguna herramienta MCP lo ofrece.
  /// </summary>
  THooksAgentes = class sealed
  public const
    Claude = 'claude';
    Codex = 'codex';
    /// <summary>Hasta dónde se buscan carpetas en las que se pueda abrir un agente.</summary>
    MaxNivel = 3;
    MaxMiradas = 5000;
    MaxCarpetas = 60;
  public
    class function Estado(const ACarpeta: string): TEstadoHooks; static;
    /// <summary>
    /// La carpeta pedida, completa, si existe y es la raíz o está dentro de ella; si no, vacío. ACarpeta puede ser relativa a la
    /// raíz; vacía es la raíz.
    /// </summary>
    class function CarpetaValida(const ARaiz, ACarpeta: string): string; static;
    /// <summary>La raíz y las de dentro que tienen .git, .claude o .codex: donde se suele abrir un agente.</summary>
    class function Carpetas(const ARaiz: string): TArray<string>; static;
    /// <summary>
    /// Lanza el instalador. Con ASoloVer no escribe nada: dice qué haría. True si salió bien; ASalida es lo que contestó.
    /// ACarpeta tiene que venir de CarpetaValida.
    /// </summary>
    class function Instalar(const ARutaBase, AAgente, ACarpeta, AUrl: string; AQuitar, ASoloVer: Boolean;
      out ASalida: string): Boolean; static;
  end;

implementation

uses
  Winapi.Windows,
  System.Classes,
  System.Generics.Collections,
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Git,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.ProcesoExterno;

const
  TiempoMaximoMs = 30000;

/// <summary>La ruta completa sin la barra final, menos en la raíz de una unidad: «E:» a secas es otra carpeta.</summary>
function Completa(const ARuta: string): string;
begin
  Result := ExcludeTrailingPathDelimiter(TPath.GetFullPath(ARuta));
  if Result.EndsWith(':') then
    Result := Result + '\';
end;

function LlevaLosNuestros(const AArchivo: string): Boolean;
var
  LTexto: string;
begin
  Result := False;
  if not TFile.Exists(AArchivo) then
    Exit;
  try
    LTexto := TFile.ReadAllText(AArchivo, TEncoding.UTF8);
  except
    on E: EInOutError do
      Exit;
    on E: EStreamError do
      Exit;
    on E: EEncodingError do
      Exit;
  end;
  Result := ContainsText(LTexto, 'hook-encargo.ps1') or ContainsText(LTexto, 'hook-bitacora.ps1');
end;

class function THooksAgentes.Estado(const ACarpeta: string): TEstadoHooks;
var
  LNombre: string;
begin
  Result := Default(TEstadoHooks);
  for LNombre in TArray<string>.Create('settings.local.json', 'settings.json') do
    if LlevaLosNuestros(TPath.Combine(ACarpeta, '.claude\' + LNombre)) then
      Result.Claude := Result.Claude + IfThen(Result.Claude = '', '', ', ') + LNombre;
  if LlevaLosNuestros(TPath.Combine(ACarpeta, '.codex\hooks.json')) then
    Result.Codex := 'hooks.json';
end;

class function THooksAgentes.CarpetaValida(const ARaiz, ACarpeta: string): string;
var
  LRaiz, LCarpeta: string;
begin
  Result := '';
  LRaiz := Completa(ARaiz);
  LCarpeta := Trim(ACarpeta).Replace('/', '\');
  if not TPath.HasValidPathChars(LCarpeta, False) then
    Exit;
  LCarpeta := Completa(TPath.Combine(LRaiz, LCarpeta));
  if (SameText(LCarpeta, LRaiz) or StartsText(IncludeTrailingPathDelimiter(LRaiz), LCarpeta)) and TDirectory.Exists(LCarpeta) then
    Result := LCarpeta;
end;

class function THooksAgentes.Carpetas(const ARaiz: string): TArray<string>;
var
  LLista: TList<string>;
  LMiradas: Integer;

  procedure Mirar(const ACarpeta: string; ANivel: Integer);
  var
    LHija, LNombre: string;
    LHijas: TArray<string>;
  begin
    if (LMiradas >= MaxMiradas) or (LLista.Count >= MaxCarpetas) then
      Exit;
    Inc(LMiradas);
    if (ANivel > 0) and (TDirectory.Exists(ACarpeta + '\.git') or TDirectory.Exists(ACarpeta + '\.claude') or
      TDirectory.Exists(ACarpeta + '\.codex')) then
      LLista.Add(ACarpeta);
    if ANivel >= MaxNivel then
      Exit;
    try
      LHijas := TDirectory.GetDirectories(ACarpeta);
    except
      // Una carpeta sin permiso no impide ver las demás.
      on E: EInOutError do
        Exit;
      on E: EDirectoryNotFoundException do
        Exit;
    end;
    for LHija in LHijas do
    begin
      LNombre := ExtractFileName(LHija);
      // Las ocultas y las de dependencias no son proyectos; un enlace puede llevar fuera del trabajo.
      if LNombre.StartsWith('.') or MatchText(LNombre, ['node_modules', '__history', '__recovery', 'Win32', 'Win64']) or
        ((GetFileAttributes(PChar(LHija)) and FILE_ATTRIBUTE_REPARSE_POINT) <> 0) then
        Continue;
      Mirar(LHija, ANivel + 1);
    end;
  end;

var
  LRaiz: string;
begin
  LRaiz := Completa(ARaiz);
  LMiradas := 0;
  LLista := TList<string>.Create;
  try
    LLista.Add(LRaiz);
    if TDirectory.Exists(LRaiz) then
      Mirar(LRaiz, 0);
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function THooksAgentes.Instalar(const ARutaBase, AAgente, ACarpeta, AUrl: string; AQuitar, ASoloVer: Boolean;
  out ASalida: string): Boolean;
var
  LScript, LExe, LArgumentos, LErrores: string;
  LCodigo: Integer;
begin
  ASalida := '';
  // El nombre del script no sale nunca de la petición.
  if AAgente = Claude then
    LScript := 'instalar-hooks-claude.ps1'
  else if AAgente = Codex then
    LScript := 'instalar-hooks-codex.ps1'
  else
    Exit(False);
  LScript := TPath.Combine(ARutaBase, 'tools\' + LScript);
  if not TFile.Exists(LScript) then
  begin
    ASalida := TrF('No está %s junto a MiGuguel.', [LScript]);
    Exit(False);
  end;
  LExe := TPath.Combine(GetEnvironmentVariable('SystemRoot'), 'System32\WindowsPowerShell\v1.0\powershell.exe');
  LArgumentos := '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File ' + TGit.Comilla(LScript) + ' -Carpeta ' +
    TGit.Comilla(ACarpeta) + ' -Url ' + TGit.Comilla(AUrl) + ' -Utf8' + IfThen(AQuitar, ' -Quitar', '') +
    IfThen(ASoloVer, ' -Ver', '');
  LCodigo := TProcesoExterno.Ejecutar(LExe, LArgumentos, ACarpeta, TiempoMaximoMs, ASalida, LErrores);
  Result := LCodigo = 0;
  ASalida := Trim(ASalida.Replace(#$FEFF, ''));
  if LCodigo = TProcesoExterno.TiempoAgotado then
    ASalida := Trim(ASalida + sLineBreak + Tr('Se agotó el tiempo de espera.'))
  else if LCodigo = TProcesoExterno.NoSeLanzo then
    ASalida := Tr('No se pudo ejecutar PowerShell.')
  else if not Result and (ASalida = '') then
    ASalida := Trim(LErrores);
end;

end.
