// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Repositorios;

// Repositorios que se comparten con las parejas: se comprimen en un zip (con el árbol de trabajo tal como está, sin
// .git ni binarios ni datos del usuario) y el receptor lo descomprime en su carpeta de recepción.

interface

uses
  System.SysUtils,
  MiGuguel.Nucleo.Configuracion;

type
  TRepositorios = class sealed
  public const
    /// <summary>Carpetas que no viajan: control de versiones, salidas de compilación y datos del usuario.</summary>
    CarpetasExcluidas: array[0..11] of string = ('.git', 'dcu', '__history', '__recovery', 'datos', 'consultas',
      'descargas', 'salida', 'salida-instalador', 'salida-minimo', 'release', 'Win32');
  public
    /// <summary>Comprime la carpeta ARaiz en AZip, sin las carpetas excluidas. Devuelve el número de archivos.</summary>
    class function Comprimir(const ARaiz, AZip: string): Integer; static;
    /// <summary>Descomprime AZip en ADestino (se crea). Devuelve el número de archivos extraídos.</summary>
    class function Descomprimir(const AZip, ADestino: string): Integer; static;
    /// <summary>Busca un repositorio compartido por su nombre.</summary>
    class function Buscar(const ARepos: TArray<TRepoGugu>; const ANombre: string; out ARuta: string): Boolean; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.IOUtils,
  System.Zip;

class function TRepositorios.Buscar(const ARepos: TArray<TRepoGugu>; const ANombre: string; out ARuta: string): Boolean;
var
  LRepo: TRepoGugu;
begin
  Result := False;
  ARuta := '';
  for LRepo in ARepos do
    if SameText(LRepo.Nombre, ANombre) then
    begin
      ARuta := LRepo.Ruta;
      Exit(True);
    end;
end;

function Excluida(const ANombre: string): Boolean;
var
  LCarpeta: string;
begin
  Result := False;
  for LCarpeta in TRepositorios.CarpetasExcluidas do
    if SameText(LCarpeta, ANombre) then
      Exit(True);
end;

procedure RecorrerArchivos(const ARaiz, AActual: string; const ALista: TList<string>);
var
  LCarpeta, LArchivo: string;
begin
  for LArchivo in TDirectory.GetFiles(AActual) do
    // La configuración personal no viaja: cualquier .ini se queda en su máquina.
    if not SameText(ExtractFileExt(LArchivo), '.ini') then
      ALista.Add(LArchivo);
  for LCarpeta in TDirectory.GetDirectories(AActual) do
    if not Excluida(ExtractFileName(LCarpeta)) then
      RecorrerArchivos(ARaiz, LCarpeta, ALista);
end;

class function TRepositorios.Comprimir(const ARaiz, AZip: string): Integer;
var
  LArchivos: TList<string>;
  LZip: TZipFile;
  LArchivo, LRelativa: string;
begin
  if not TDirectory.Exists(ARaiz) then
    raise Exception.Create(TrF('No existe la carpeta del repositorio: %s', [ARaiz]));
  ForceDirectories(ExtractFilePath(AZip));
  if TFile.Exists(AZip) then
    TFile.Delete(AZip);
  LArchivos := TList<string>.Create;
  LZip := TZipFile.Create;
  try
    RecorrerArchivos(ARaiz, ARaiz, LArchivos);
    LZip.Open(AZip, zmWrite);
    for LArchivo in LArchivos do
    begin
      LRelativa := ExtractRelativePath(IncludeTrailingPathDelimiter(ARaiz), LArchivo);
      LZip.Add(LArchivo, LRelativa);
    end;
    LZip.Close;
    Result := Integer(LArchivos.Count);
  finally
    LZip.Free;
    LArchivos.Free;
  end;
end;

class function TRepositorios.Descomprimir(const AZip, ADestino: string): Integer;
var
  LZip: TZipFile;
begin
  if not TFile.Exists(AZip) then
    raise Exception.Create(TrF('No existe el zip: %s', [AZip]));
  ForceDirectories(ADestino);
  LZip := TZipFile.Create;
  try
    LZip.Open(AZip, zmRead);
    Result := Integer(LZip.FileCount);
    LZip.ExtractAll(ADestino);
    LZip.Close;
  finally
    LZip.Free;
  end;
end;

end.
