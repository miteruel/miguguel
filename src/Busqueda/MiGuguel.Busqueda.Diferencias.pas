// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Diferencias;

interface

type
  TTipoLinea = (tlIgual, tlQuitada, tlAnadida);

  /// <summary>Una línea del resultado: igual en las dos versiones, quitada de la A o añadida en la B.</summary>
  TLineaDiff = record
    Tipo: TTipoLinea;
    Texto: string;
    /// <summary>Número de línea en A (0 si es añadida).</summary>
    NumeroA: Integer;
    /// <summary>Número de línea en B (0 si es quitada).</summary>
    NumeroB: Integer;
  end;

  /// <summary>
  /// Diferencias línea a línea entre dos textos (subsecuencia común más larga). Pensado para comparar dos copias de
  /// un mismo archivo: muestra qué se quitaría de A y qué se añadiría para parecerse a B.
  /// </summary>
  TDiferencias = class sealed
  public
    /// <summary>Tope de líneas por archivo: la tabla de la subsecuencia crece como líneas A x líneas B.</summary>
    const MaxLineas = 2000;
    /// <summary>Calcula las diferencias. ADemasiado indica que los textos superan MaxLineas y no se comparan.</summary>
    class function Comparar(const A, B: TArray<string>; out ADemasiado: Boolean): TArray<TLineaDiff>; static;
    /// <summary>Diferencias en texto plano: «  » igual, «- » quitada, «+ » añadida. Legible y descargable.</summary>
    class function Texto(const ANombreA, ANombreB: string; const ALineas: TArray<TLineaDiff>): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Math,
  System.SysUtils;

class function TDiferencias.Comparar(const A, B: TArray<string>; out ADemasiado: Boolean): TArray<TLineaDiff>;
var
  N, M, I, J: Integer;
  LTabla: TArray<Integer>;
  LLista: TList<TLineaDiff>;
  LLinea: TLineaDiff;
begin
  N := Integer(Length(A));
  M := Integer(Length(B));
  ADemasiado := (N > MaxLineas) or (M > MaxLineas);
  if ADemasiado then
    Exit(nil);

  // LTabla[I, J] = longitud de la subsecuencia común de A[I..] y B[J..], aplanada con ancho M + 1.
  SetLength(LTabla, (N + 1) * (M + 1));
  for I := N - 1 downto 0 do
    for J := M - 1 downto 0 do
      if A[I] = B[J] then
        LTabla[I * (M + 1) + J] := LTabla[(I + 1) * (M + 1) + J + 1] + 1
      else
        LTabla[I * (M + 1) + J] := Max(LTabla[(I + 1) * (M + 1) + J], LTabla[I * (M + 1) + J + 1]);

  LLista := TList<TLineaDiff>.Create;
  try
    I := 0;
    J := 0;
    while (I < N) or (J < M) do
    begin
      if (I < N) and (J < M) and (A[I] = B[J]) then
      begin
        LLinea.Tipo := tlIgual;
        LLinea.Texto := A[I];
        LLinea.NumeroA := I + 1;
        LLinea.NumeroB := J + 1;
        Inc(I);
        Inc(J);
      end
      else if (J < M) and ((I >= N) or (LTabla[I * (M + 1) + J + 1] >= LTabla[(I + 1) * (M + 1) + J])) then
      begin
        LLinea.Tipo := tlAnadida;
        LLinea.Texto := B[J];
        LLinea.NumeroA := 0;
        LLinea.NumeroB := J + 1;
        Inc(J);
      end
      else
      begin
        LLinea.Tipo := tlQuitada;
        LLinea.Texto := A[I];
        LLinea.NumeroA := I + 1;
        LLinea.NumeroB := 0;
        Inc(I);
      end;
      LLista.Add(LLinea);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TDiferencias.Texto(const ANombreA, ANombreB: string; const ALineas: TArray<TLineaDiff>): string;
var
  LLinea: TLineaDiff;
  LSalida: TStringBuilder;
begin
  LSalida := TStringBuilder.Create;
  try
    LSalida.AppendLine('--- ' + ANombreA);
    LSalida.AppendLine('+++ ' + ANombreB);
    for LLinea in ALineas do
      case LLinea.Tipo of
        tlIgual: LSalida.AppendLine('  ' + LLinea.Texto);
        tlQuitada: LSalida.AppendLine('- ' + LLinea.Texto);
        tlAnadida: LSalida.AppendLine('+ ' + LLinea.Texto);
      end;
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

end.
