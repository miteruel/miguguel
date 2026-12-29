// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.DireccionLocal;

// Si una petición va dirigida a esta máquina y viene de ella: la defensa contra DNS rebinding y contra páginas web que intenten
// hablar con el servidor desde el navegador. Antes había tres copias (TServidorMcp, TSeguridadWeb y el MCP de los proyectos
// custom) y una cuarta a medias en el enrutador mínimo; ahora todas llaman a esta. Está en Nucleo para que la usen también los
// proyectos de TuGuguel sin enlazar la web de MiGuguel.

interface

type
  TDireccionLocal = class sealed
  public
    /// <summary>
    /// True si un valor de Host («localhost:8080») u Origin («http://localhost:8080») apunta a esta máquina: localhost,
    /// 127.0.0.1 o [::1], con o sin puerto. Vacío vale: la cabecera no ha llegado.
    /// </summary>
    class function EsLocal(const AValor: string): Boolean; static;
    /// <summary>
    /// True si la dirección es de este ordenador o de la red de la persona: una IP privada, un nombre sin puntos o uno .local o
    /// .lan. Vacía no vale: no se sabe a dónde va.
    /// </summary>
    class function EsDeCasa(const AUrl: string): Boolean; static;
    /// <summary>
    /// True si una petición que cambia algo (POST...) es aceptable: Host local y sin Origin (curl, scripts, algunos
    /// navegadores en navegación directa) o con un Origin cuyo servidor y puerto son los de Host. «null» no vale (iframes
    /// aislados). Se ignora el esquema (http/https).
    /// </summary>
    class function OrigenPermitido(const AHost, AOrigin: string): Boolean; static;
  end;

implementation

uses
  System.StrUtils,
  System.SysUtils;

/// <summary>Quita el esquema («http://») y la ruta («/mcp»): queda «servidor:puerto».</summary>
function ServidorYPuerto(const AValor: string): string;
var
  LPosicion: Integer;
begin
  Result := LowerCase(Trim(AValor));
  LPosicion := Pos('://', Result);
  if LPosicion > 0 then
    Result := Copy(Result, LPosicion + 3, MaxInt);
  LPosicion := Pos('/', Result);
  if LPosicion > 0 then
    Result := Copy(Result, 1, LPosicion - 1);
end;

class function TDireccionLocal.EsLocal(const AValor: string): Boolean;
var
  LHost: string;
  LPosicion: Integer;
begin
  LHost := ServidorYPuerto(AValor);
  if LHost = '' then
    Exit(True);
  if LHost.StartsWith('[') then
    // IPv6: «[::1]:8080».
    LHost := Copy(LHost, 1, Pos(']', LHost))
  else
  begin
    LPosicion := Pos(':', LHost);
    if LPosicion > 0 then
      LHost := Copy(LHost, 1, LPosicion - 1);
  end;
  Result := (LHost = 'localhost') or (LHost = '127.0.0.1') or (LHost = '[::1]');
end;

class function TDireccionLocal.EsDeCasa(const AUrl: string): Boolean;
var
  LHost: string;
  LPartes: TArray<string>;
  LNumero, I: Integer;
begin
  LHost := ServidorYPuerto(AUrl);
  if LHost = '' then
    Exit(False);
  if EsLocal(LHost) then
    Exit(True);
  // Con usuario («http://192.168.1.2@fuera.com»), el servidor es lo de detrás: no se adivina.
  if LHost.Contains('@') or LHost.StartsWith('[') then
    Exit(False);
  LHost := LHost.Split([':'])[0];
  LPartes := LHost.Split(['.']);
  if Length(LPartes) = 1 then
    // Un número solo también es una IP para Windows.
    Exit(not TryStrToInt(LHost, LNumero) and not LHost.StartsWith('0x'));
  if EndsStr('.local', LHost) or EndsStr('.lan', LHost) then
    Exit(True);
  if Length(LPartes) <> 4 then
    Exit(False);
  for I := 0 to 3 do
    if not TryStrToInt(LPartes[I], LNumero) or (LNumero < 0) or (LNumero > 255) or (IntToStr(LNumero) <> LPartes[I]) then
      Exit(False);
  LNumero := StrToInt(LPartes[1]);
  Result := (LPartes[0] = '10') or (LPartes[0] = '127') or ((LPartes[0] = '192') and (LNumero = 168)) or
    ((LPartes[0] = '172') and (LNumero >= 16) and (LNumero <= 31)) or ((LPartes[0] = '169') and (LNumero = 254));
end;

class function TDireccionLocal.OrigenPermitido(const AHost, AOrigin: string): Boolean;
var
  LOrigen: string;
begin
  if not EsLocal(AHost) then
    Exit(False);
  LOrigen := LowerCase(Trim(AOrigin));
  if LOrigen = '' then
    Exit(True);
  if LOrigen = 'null' then
    Exit(False);
  Result := ServidorYPuerto(LOrigen) = LowerCase(Trim(AHost));
end;

end.
