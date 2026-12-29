// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Rutas;

interface

type
  /// <summary>
  /// Normalización y comparación de rutas. Normalizadas: absolutas, con '\',
  /// sin barra final (salvo la raíz de unidad) y comparadas en minúsculas.
  /// </summary>
  TRutas = class sealed
  public
    class function Normalizar(const ARuta: string): string; static;
    /// <summary>
    /// La forma con la que se guarda y se busca una ruta (columnas ruta_minusculas y absoluta). Usa siempre esta: LowerCase y
    /// LOWER() de SQLite solo bajan de la A a la Z y dejan «Í» como está, y ToLower depende del idioma de Windows (la i turca).
    /// </summary>
    class function Minusculas(const ARuta: string): string; static;
    class function EsDentroDe(const ARuta, ACarpeta: string): Boolean; static;
    class function Solapan(const ARuta1, ARuta2: string): Boolean; static;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils;

class function TRutas.Normalizar(const ARuta: string): string;
begin
  Result := TPath.GetFullPath(Trim(ARuta)).Replace('/', '\');
  while (Length(Result) > 3) and (Result[Length(Result)] = '\') do
    SetLength(Result, Length(Result) - 1);
end;

class function TRutas.Minusculas(const ARuta: string): string;
begin
  Result := ARuta.ToLowerInvariant;
end;

class function TRutas.EsDentroDe(const ARuta, ACarpeta: string): Boolean;
var
  LRuta, LCarpeta: string;
begin
  LRuta := Minusculas(Normalizar(ARuta));
  LCarpeta := Minusculas(Normalizar(ACarpeta));
  // El límite es el separador: 'C:\a\b' no contiene a 'C:\a\bb'.
  if LCarpeta[Length(LCarpeta)] = '\' then
    Result := LRuta.StartsWith(LCarpeta)
  else
    Result := (LRuta = LCarpeta) or LRuta.StartsWith(LCarpeta + '\');
end;

class function TRutas.Solapan(const ARuta1, ARuta2: string): Boolean;
begin
  Result := EsDentroDe(ARuta1, ARuta2) or EsDentroDe(ARuta2, ARuta1);
end;

end.
