// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Confianza;

interface

type
  /// <summary>
  /// Qué confianza merece una rutina «sin usos». Una rutina suelta sin referencias es alta: probablemente muerta.
  /// Un método puede llamarse por virtual, por un evento o por una interfaz que el índice no ve, así que baja la
  /// confianza. Los nombres comunes (Create, Execute...) se confunden con otros tipos: también baja.
  /// </summary>
  TConfianzaMuerta = class sealed
  public
    /// <summary>alta, media o baja. ANombre puede ser 'TClase.Metodo' o solo el nombre de una rutina.</summary>
    class function Nivel(const ANombre: string): string; overload; static;
    /// <summary>
    /// Igual, sabiendo el archivo: un método de una clase de una carpeta tests\ es baja, porque DUnitX llama los
    /// [Test], [Setup] y [TearDown] por RTTI y el índice no ve esas llamadas (encabezaban la lista con confianza media).
    /// </summary>
    class function Nivel(const ANombre, ARuta: string): string; overload; static;
  end;

implementation

uses
  System.StrUtils,
  System.SysUtils;

const
  NombresComunes: array[0..15] of string = ('create', 'destroy', 'free', 'execute', 'run', 'init', 'initialize',
    'finalize', 'main', 'get', 'set', 'clone', 'tostring', 'start', 'stop', 'notify');

class function TConfianzaMuerta.Nivel(const ANombre: string): string;
var
  LSoloNombre: string;
  LPunto: Integer;
begin
  LPunto := LastDelimiter('.', ANombre);
  if LPunto > 0 then
    LSoloNombre := Copy(ANombre, LPunto + 1, MaxInt)
  else
    LSoloNombre := ANombre;
  if MatchText(LowerCase(LSoloNombre), NombresComunes) then
    Exit('baja');
  if LPunto = 0 then
    Exit('alta');
  // Un método de clase: los manejadores de eventos (OnClick, HandleX) se llaman desde fuera del índice.
  if StartsText('On', LSoloNombre) or StartsText('Handle', LSoloNombre) then
    Exit('baja');
  Result := 'media';
end;

class function TConfianzaMuerta.Nivel(const ANombre, ARuta: string): string;
begin
  if (Pos('.', ANombre) > 0) and ContainsText(ARuta, '\tests\') then
    Exit('baja');
  Result := Nivel(ANombre);
end;

end.
