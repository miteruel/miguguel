// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Fusion;

interface

/// <summary>
/// Fusiona varias listas ordenadas de ids (la mejor primero) con Reciprocal Rank Fusion:
/// cada id suma 1 / (AConstante + posición) en cada lista en la que aparece. Un id que aparece
/// alto en varias listas gana, aunque no sea el primero de ninguna. Empates: menor id primero.
/// La constante AConstante (60 por defecto, valor habitual de la literatura) suaviza el peso de los primeros puestos.
/// </summary>
function FusionarRankings(const ARankings: array of TArray<Integer>; AConstante: Integer = 60): TArray<Integer>;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Math;

function FusionarRankings(const ARankings: array of TArray<Integer>; AConstante: Integer): TArray<Integer>;
type
  TPuntuacion = record
    Id: Integer;
    Valor: Double;
  end;
var
  LPuntos: TDictionary<Integer, Double>;
  LLista: TList<TPuntuacion>;
  LRanking: TArray<Integer>;
  LId: Integer;
  I: Integer;
  LPar: TPair<Integer, Double>;
  LPuntuacion: TPuntuacion;
  LValor: Double;
begin
  LPuntos := TDictionary<Integer, Double>.Create;
  LLista := TList<TPuntuacion>.Create;
  try
    for LRanking in ARankings do
      for I := 0 to Integer(Length(LRanking)) - 1 do
      begin
        LId := LRanking[I];
        if LPuntos.TryGetValue(LId, LValor) then
          LPuntos[LId] := LValor + 1 / (AConstante + I + 1)
        else
          LPuntos.Add(LId, 1 / (AConstante + I + 1));
      end;

    for LPar in LPuntos do
    begin
      LPuntuacion.Id := LPar.Key;
      LPuntuacion.Valor := LPar.Value;
      LLista.Add(LPuntuacion);
    end;

    LLista.Sort(TComparer<TPuntuacion>.Construct(
      function(const A, B: TPuntuacion): Integer
      begin
        Result := CompareValue(B.Valor, A.Valor);
        if Result = 0 then
          Result := CompareValue(A.Id, B.Id);
      end));

    SetLength(Result, LLista.Count);
    for I := 0 to Integer(LLista.Count) - 1 do
      Result[I] := LLista[I].Id;
  finally
    LLista.Free;
    LPuntos.Free;
  end;
end;

end.
