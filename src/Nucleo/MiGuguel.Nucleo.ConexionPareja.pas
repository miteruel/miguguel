// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.ConexionPareja;

// Abre el escritorio remoto (mstsc) o una consola (ssh) hacia el ordenador de una pareja, con los programas de Windows y en
// la sesión de la persona. El anfitrión sale de la dirección guardada de la pareja; nunca del cliente. No guarda ni recibe
// contraseñas: las piden mstsc y ssh.

interface

uses
  System.SysUtils;

type
  EConexionPareja = class(Exception);

  TModoConexion = (mcVentana, mcConsola);

  TConexionPareja = class sealed
  public const
    PuertoVentana = 3389;
    PuertoConsola = 22;
    MaximoUsuario = 64;
  public
    /// <summary>«ventana» o «consola». False con otra cosa.</summary>
    class function LeerModo(const ATexto: string; out AModo: TModoConexion): Boolean; static;
    /// <summary>Nombre o IP de la dirección de una pareja (http://192.168.1.20:8081). EConexionPareja si no vale.</summary>
    class function Anfitrion(const AUrl: string): string; static;
    /// <summary>
    /// True si está vacío o es un nombre de usuario de Windows o de SSH: letras, números, espacio, punto, guion, guion bajo, @
    /// y \. Lo demás no se admite porque va en la línea de órdenes de cmd.
    /// </summary>
    class function UsuarioValido(const AUsuario: string): Boolean; static;
    /// <summary>Puerto que escribe la persona; vacío es el habitual del modo. EConexionPareja si no está entre 1 y 65535.</summary>
    class function LeerPuerto(const ATexto: string; AModo: TModoConexion): Integer; static;
    /// <summary>Programa y argumentos. EConexionPareja si algún dato no vale.</summary>
    class procedure Orden(AModo: TModoConexion; const AUrl, AUsuario: string; APuerto: Integer;
      out APrograma, AArgumentos: string); static;
    /// <summary>Abre la ventana y vuelve sin esperar a que conecte. EConexionPareja si no se pudo abrir.</summary>
    class procedure Abrir(AModo: TModoConexion; const AUrl, AUsuario: string; APuerto: Integer); static;
    /// <summary>Abre AArchivo con el RDCManagerX.exe elegido por la persona. EConexionPareja si no es ese programa o no está.</summary>
    class procedure AbrirLista(const AEjecutable, AArchivo: string); static;
  end;

implementation

uses
  System.Character,
  System.IOUtils,
  System.Net.URLClient,
  Winapi.ShellAPI,
  Winapi.Windows,
  MiGuguel.Nucleo.Idioma;

function EnSistema(const ANombre: string): string;
begin
  Result := TPath.Combine(TPath.Combine(GetEnvironmentVariable('SystemRoot'), 'System32'), ANombre);
end;

/// <summary>Solo letras sin acento, números, punto, guion y guion bajo, sin empezar por guion (sería una opción de ssh); o IPv6.</summary>
function AnfitrionValido(const AAnfitrion: string): Boolean;
var
  LLetra: Char;
begin
  Result := (AAnfitrion <> '') and (Length(AAnfitrion) <= 253) and (AAnfitrion[1] <> '-');
  if Result then
    for LLetra in AAnfitrion do
      if not CharInSet(LLetra, ['a'..'z', 'A'..'Z', '0'..'9', '.', '-', '_', ':']) then
        Exit(False);
end;

class function TConexionPareja.LeerModo(const ATexto: string; out AModo: TModoConexion): Boolean;
begin
  AModo := mcVentana;
  Result := (ATexto = 'ventana') or (ATexto = 'consola');
  if ATexto = 'consola' then
    AModo := mcConsola;
end;

class function TConexionPareja.Anfitrion(const AUrl: string): string;
begin
  try
    Result := TURI.Create(AUrl).Host;
  except
    on E: ENetURIException do
      Result := '';
  end;
  if Result.StartsWith('[') and Result.EndsWith(']') then
    Result := Copy(Result, 2, Length(Result) - 2);
  if not AnfitrionValido(Result) then
    raise EConexionPareja.Create(TrF('La dirección de la pareja no vale para conectar: %s', [AUrl]));
end;

class function TConexionPareja.UsuarioValido(const AUsuario: string): Boolean;
var
  LLetra: Char;
begin
  if AUsuario = '' then
    Exit(True);
  // Una barra al final se comería la comilla que cierra el argumento.
  Result := (Length(AUsuario) <= MaximoUsuario) and (AUsuario[1] <> '-') and not AUsuario.EndsWith('\');
  if Result then
    for LLetra in AUsuario do
      if not (LLetra.IsLetterOrDigit or CharInSet(LLetra, [' ', '.', '-', '_', '@', '\'])) then
        Exit(False);
end;

class function TConexionPareja.LeerPuerto(const ATexto: string; AModo: TModoConexion): Integer;
begin
  if Trim(ATexto) = '' then
  begin
    if AModo = mcVentana then
      Exit(PuertoVentana);
    Exit(PuertoConsola);
  end;
  if not TryStrToInt(Trim(ATexto), Result) or (Result < 1) or (Result > 65535) then
    raise EConexionPareja.Create(Tr('El puerto tiene que ser un número entre 1 y 65535.'));
end;

class procedure TConexionPareja.Orden(AModo: TModoConexion; const AUrl, AUsuario: string; APuerto: Integer;
  out APrograma, AArgumentos: string);
var
  LAnfitrion, LUsuario: string;
begin
  LAnfitrion := Anfitrion(AUrl);
  if not UsuarioValido(AUsuario) then
    raise EConexionPareja.Create(Tr('Ese nombre de usuario no vale.'));
  if (APuerto < 1) or (APuerto > 65535) then
    raise EConexionPareja.Create(Tr('El puerto tiene que ser un número entre 1 y 65535.'));
  if AModo = mcVentana then
  begin
    if LAnfitrion.Contains(':') then
      LAnfitrion := '[' + LAnfitrion + ']';
    APrograma := EnSistema('mstsc.exe');
    AArgumentos := '/v:' + LAnfitrion + ':' + IntToStr(APuerto);
    Exit;
  end;
  LUsuario := '';
  if AUsuario <> '' then
    LUsuario := '-l "' + AUsuario + '" ';
  // Va dentro de cmd solo para que, si ssh falla, la ventana no se cierre antes de poder leer por qué.
  APrograma := EnSistema('cmd.exe');
  AArgumentos := '/d /s /c ""' + EnSistema('OpenSSH\ssh.exe') + '" -p ' + IntToStr(APuerto) + ' ' + LUsuario + LAnfitrion +
    ' & echo. & pause"';
end;

procedure Lanzar(const APrograma, AArgumentos: string);
var
  LSesion: DWORD;
begin
  if ProcessIdToSessionId(GetCurrentProcessId, LSesion) and (LSesion = 0) then
    raise EConexionPareja.Create(Tr('MiGuguel está funcionando como servicio y no puede abrir ventanas en tu escritorio.'));
  if ShellExecute(0, 'open', PChar(APrograma), PChar(AArgumentos), nil, SW_SHOWNORMAL) <= 32 then
    raise EConexionPareja.Create(TrF('Windows no pudo abrir %s.', [APrograma]));
end;

class procedure TConexionPareja.Abrir(AModo: TModoConexion; const AUrl, AUsuario: string; APuerto: Integer);
var
  LPrograma, LArgumentos: string;
begin
  Orden(AModo, AUrl, AUsuario, APuerto, LPrograma, LArgumentos);
  if (AModo = mcConsola) and not TFile.Exists(EnSistema('OpenSSH\ssh.exe')) then
    raise EConexionPareja.Create(Tr('Falta el cliente OpenSSH de Windows. Se añade en Configuración, en las características ' +
      'opcionales.'));
  Lanzar(LPrograma, LArgumentos);
end;

class procedure TConexionPareja.AbrirLista(const AEjecutable, AArchivo: string);
begin
  if not SameText(ExtractFileName(AEjecutable), 'RDCManagerX.exe') or not TFile.Exists(AEjecutable) then
    raise EConexionPareja.Create(TrF('No está RDCManagerX.exe en %s. Corrige RdcManagerXExe en Estado.', [AEjecutable]));
  Lanzar(AEjecutable, '"' + AArchivo + '"');
end;

end.
