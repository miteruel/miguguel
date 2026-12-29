// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Sugerencias;

interface

/// <summary>
/// Distancia de Levenshtein entre dos textos (inserción, borrado y sustitución cuestan 1). No distingue mayúsculas.
/// Usa dos filas en lugar de una matriz completa. Una transposición ('ab' -> 'ba') cuesta 2.
/// </summary>
function DistanciaLevenshtein(const A, B: string): Integer;

/// <summary>
/// Hasta AMax candidatos parecidos a ATermino: distancia menor o igual que ADistanciaMax. Ordenados por distancia
/// y después alfabéticamente. Sin repetidos (sin distinguir mayúsculas), sin el propio término y sin vacíos.
/// Con un término vacío, o AMax &lt;= 0, no devuelve nada.
/// </summary>
function MejoresSugerencias(const ATermino: string; const ACandidatos: TArray<string>; AMax: Integer;
  ADistanciaMax: Integer = 2): TArray<string>;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Math,
  System.SysUtils;

type
  TSugerencia = record
    Texto: string;
    Distancia: Integer;
  end;

function DistanciaLevenshtein(const A, B: string): Integer;
var
  LA, LB: string;
  LAnterior, LActual, LTemporal: TArray<Integer>;
  I, J, LCosto: Integer;
begin
  LA := LowerCase(A);
  LB := LowerCase(B);
  if LA = LB then
    Exit(0);
  if LA = '' then
    Exit(Integer(Length(LB)));
  if LB = '' then
    Exit(Integer(Length(LA)));

  SetLength(LAnterior, Integer(Length(LB)) + 1);
  SetLength(LActual, Integer(Length(LB)) + 1);
  for J := 0 to Integer(Length(LB)) do
    LAnterior[J] := J;

  for I := 1 to Integer(Length(LA)) do
  begin
    LActual[0] := I;
    for J := 1 to Integer(Length(LB)) do
    begin
      if LA[I] = LB[J] then
        LCosto := 0
      else
        LCosto := 1;
      // Mínimo de: borrar (fila anterior), insertar (celda izquierda) y sustituir (diagonal).
      LActual[J] := Min(Min(LActual[J - 1] + 1, LAnterior[J] + 1), LAnterior[J - 1] + LCosto);
    end;
    LTemporal := LAnterior;
    LAnterior := LActual;
    LActual := LTemporal;
  end;
  Result := LAnterior[Integer(Length(LB))];
end;

function MejoresSugerencias(const ATermino: string; const ACandidatos: TArray<string>; AMax: Integer;
  ADistanciaMax: Integer): TArray<string>;
var
  LTermino, LCandidato, LClave: string;
  LLista: TList<TSugerencia>;
  LVistos: TDictionary<string, Boolean>;
  LSugerencia: TSugerencia;
  LDistancia, I: Integer;
begin
  Result := nil;
  LTermino := Trim(ATermino);
  if (LTermino = '') or (AMax <= 0) then
    Exit;

  LLista := TList<TSugerencia>.Create;
  LVistos := TDictionary<string, Boolean>.Create;
  try
    LVistos.Add(LowerCase(LTermino), True);
    for LCandidato in ACandidatos do
    begin
      LClave := LowerCase(Trim(LCandidato));
      if (LClave = '') or LVistos.ContainsKey(LClave) then
        Continue;
      LVistos.Add(LClave, True);
      LDistancia := DistanciaLevenshtein(LTermino, LCandidato);
      if LDistancia <= ADistanciaMax then
      begin
        LSugerencia.Texto := Trim(LCandidato);
        LSugerencia.Distancia := LDistancia;
        LLista.Add(LSugerencia);
      end;
    end;

    LLista.Sort(TComparer<TSugerencia>.Construct(
      function(const A, B: TSugerencia): Integer
      begin
        Result := A.Distancia - B.Distancia;
        if Result = 0 then
          Result := CompareText(A.Texto, B.Texto);
      end));

    SetLength(Result, Min(AMax, LLista.Count));
    for I := 0 to Integer(Length(Result)) - 1 do
      Result[I] := LLista[I].Texto;
  finally
    LVistos.Free;
    LLista.Free;
  end;
end;

end.
