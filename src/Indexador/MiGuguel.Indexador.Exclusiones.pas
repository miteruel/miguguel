// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Indexador.Exclusiones;

interface

type
  /// <summary>Exclusiones por nombre de carpeta o archivo, con comodines '*' y '?' (sin distinguir mayúsculas).</summary>
  TExclusiones = class sealed
  public
    class function Coincide(const ANombre, APatron: string): Boolean; static;
    class function EsExcluido(const ANombre: string; const APatrones: TArray<string>): Boolean; static;
    /// <summary>
    /// Carpeta excluida: un patrón que empieza por «\» es una ruta desde la raíz del trabajo (solo esa carpeta); el
    /// resto se compara con el nombre de la carpeta, en cualquier nivel, como hasta ahora.
    /// </summary>
    class function EsExcluidaCarpeta(const ARuta, ARaiz: string; const APatrones: TArray<string>): Boolean; static;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Nucleo.Archivado;

class function TExclusiones.Coincide(const ANombre, APatron: string): Boolean;
var
  N, P: string;
  I, J, Estrella, Marca: Integer;
begin
  N := ANombre.ToLower;
  P := APatron.ToLower;
  I := 1;
  J := 1;
  Estrella := 0;
  Marca := 0;
  while I <= Length(N) do
  begin
    if (J <= Length(P)) and ((P[J] = '?') or (P[J] = N[I])) then
    begin
      Inc(I);
      Inc(J);
    end
    else if (J <= Length(P)) and (P[J] = '*') then
    begin
      Estrella := J;
      Marca := I;
      Inc(J);
    end
    else if Estrella <> 0 then
    begin
      J := Estrella + 1;
      Inc(Marca);
      I := Marca;
    end
    else
      Exit(False);
  end;
  while (J <= Length(P)) and (P[J] = '*') do
    Inc(J);
  Result := J > Length(P);
end;

class function TExclusiones.EsExcluido(const ANombre: string; const APatrones: TArray<string>): Boolean;
var
  LPatron: string;
begin
  // Los archivos movidos a _Archivados no deben volver a indexarse como si siguieran en uso.
  if SameText(ANombre, NombreCarpetaArchivo) then
    Exit(True);
  for LPatron in APatrones do
    if Coincide(ANombre, LPatron) then
      Exit(True);
  Result := False;
end;


class function TExclusiones.EsExcluidaCarpeta(const ARuta, ARaiz: string; const APatrones: TArray<string>): Boolean;
var
  LRelativa, LPatron: string;
begin
  if SameText(ExtractFileName(ARuta), NombreCarpetaArchivo) then
    Exit(True);
  // Ruta relativa a la raíz del trabajo, para los patrones que empiezan por «\».
  LRelativa := '';
  if SameText(Copy(ARuta, 1, Length(ExcludeTrailingPathDelimiter(ARaiz))), ExcludeTrailingPathDelimiter(ARaiz)) then
    LRelativa := Copy(ARuta, Length(ExcludeTrailingPathDelimiter(ARaiz)) + 2, MaxInt);
  for LPatron in APatrones do
  begin
    if (LPatron <> '') and (LPatron[1] = '\') then
    begin
      if (LRelativa <> '') and Coincide(LRelativa, Copy(LPatron, 2, MaxInt)) then
        Exit(True);
    end
    else if Coincide(ExtractFileName(ARuta), LPatron) then
      Exit(True);
  end;
  Result := False;
end;

end.
