// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Semantica.Trozos;

interface

const
  /// <summary>Caracteres por trozo. Un fragmento más largo se divide en varios trozos, cada uno con su vector.</summary>
  TamanoTrozo = 1200;
  /// <summary>Caracteres que comparten dos trozos seguidos, para no partir una idea justo por la mitad.</summary>
  SolapeTrozo = 200;

/// <summary>
/// Divide un texto en trozos de TamanoTrozo caracteres con SolapeTrozo de solape. Un texto corto es un único trozo.
/// Es determinista: el mismo texto da siempre los mismos trozos, así que el buscador puede recuperar el
/// trozo de un índice sin guardar su texto.
/// </summary>
function TrozosDeTexto(const ATexto: string): TArray<string>;

implementation

uses
  System.Math;

function TrozosDeTexto(const ATexto: string): TArray<string>;
var
  LInicio, LCuenta: Integer;
  LLista: TArray<string>;
begin
  if Length(ATexto) <= TamanoTrozo then
  begin
    SetLength(Result, 1);
    Result[0] := ATexto;
    Exit;
  end;

  LLista := nil;
  LInicio := 1;
  while True do
  begin
    LCuenta := Min(TamanoTrozo, Length(ATexto) - LInicio + 1);
    SetLength(LLista, Length(LLista) + 1);
    LLista[High(LLista)] := Copy(ATexto, LInicio, LCuenta);
    if LInicio + LCuenta > Length(ATexto) then
      Break;
    LInicio := LInicio + TamanoTrozo - SolapeTrozo;
  end;
  Result := LLista;
end;

end.
