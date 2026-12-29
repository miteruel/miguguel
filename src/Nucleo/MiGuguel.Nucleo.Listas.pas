// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Listas;

interface

type
  /// <summary>Conversión entre listas separadas por comas (exclusiones, extensiones) y arrays.</summary>
  TListas = class sealed
  public
    /// <summary>Separa por comas, quita espacios y descarta elementos vacíos.</summary>
    class function Partir(const ATexto: string): TArray<string>; static;
    class function Unir(const AElementos: TArray<string>): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.SysUtils;

class function TListas.Partir(const ATexto: string): TArray<string>;
var
  LLista: TList<string>;
  LParte: string;
begin
  LLista := TList<string>.Create;
  try
    for LParte in ATexto.Split([',']) do
      if Trim(LParte) <> '' then
        LLista.Add(Trim(LParte));
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TListas.Unir(const AElementos: TArray<string>): string;
begin
  Result := string.Join(',', AElementos);
end;

end.
