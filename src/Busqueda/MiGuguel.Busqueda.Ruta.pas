// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Ruta;

interface

type
  /// <summary>Una dependencia: la unidad Desde usa la unidad Hasta (nombres en minúsculas o no, da igual).</summary>
  TArista = record
    Desde: string;
    Hasta: string;
    constructor Create(const ADesde, AHasta: string);
  end;

  /// <summary>
  /// Orden de lectura de las unidades de un trabajo: primero las que no se apoyan en ninguna otra indexada, y después
  /// las que se apoyan en ellas. Es determinista: a igualdad de condiciones, gana el nombre menor. Las unidades de un
  /// ciclo de dependencias quedan al final, en orden de nombre.
  /// </summary>
  TRutaLectura = class sealed
  public
    /// <summary>Nombres de unidad en minúsculas, en orden de lectura. Ignora aristas con unidades fuera de ANodos.</summary>
    class function Ordenar(const ANodos: TArray<string>; const AAristas: TArray<TArista>): TArray<string>; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.SysUtils;

constructor TArista.Create(const ADesde, AHasta: string);
begin
  Desde := ADesde;
  Hasta := AHasta;
end;

class function TRutaLectura.Ordenar(const ANodos: TArray<string>; const AAristas: TArray<TArista>): TArray<string>;
var
  LIndice: TDictionary<string, Integer>;
  LNombres: TList<string>;
  LVistos: TDictionary<string, Boolean>;
  LAristas: TList<TPair<Integer, Integer>>;
  LDependencias: TArray<Integer>;
  LHecho: TArray<Boolean>;
  LArista: TPair<Integer, Integer>;
  LArista0: TArista;
  LNombre, LClave: string;
  I, J, K, N, LElegido: Integer;
  LResultado: TList<string>;
begin
  LIndice := TDictionary<string, Integer>.Create;
  LNombres := TList<string>.Create;
  LVistos := TDictionary<string, Boolean>.Create;
  LAristas := TList<TPair<Integer, Integer>>.Create;
  LResultado := TList<string>.Create;
  try
    for LNombre in ANodos do
    begin
      LClave := LowerCase(LNombre);
      if not LIndice.ContainsKey(LClave) then
      begin
        LIndice.Add(LClave, Integer(LNombres.Count));
        LNombres.Add(LClave);
      end;
    end;
    N := Integer(LNombres.Count);
    SetLength(LDependencias, N);
    SetLength(LHecho, N);

    // Aristas entre unidades conocidas, sin duplicados ni autorreferencias. Cada una cuenta como una dependencia pendiente.
    for LArista0 in AAristas do
    begin
      if not (LIndice.ContainsKey(LowerCase(LArista0.Desde)) and LIndice.ContainsKey(LowerCase(LArista0.Hasta))) then
        Continue;
      I := LIndice[LowerCase(LArista0.Desde)];
      J := LIndice[LowerCase(LArista0.Hasta)];
      if (I = J) or LVistos.ContainsKey(IntToStr(I) + '|' + IntToStr(J)) then
        Continue;
      LVistos.Add(IntToStr(I) + '|' + IntToStr(J), True);
      LAristas.Add(TPair<Integer, Integer>.Create(I, J));
      Inc(LDependencias[I]);
    end;

    for K := 1 to N do
    begin
      // La unidad sin dependencias pendientes más pequeña; si todas las que quedan forman un ciclo, la más pequeña.
      LElegido := -1;
      for I := 0 to N - 1 do
        if not LHecho[I] and (LDependencias[I] = 0) and
          ((LElegido < 0) or (CompareStr(LNombres[I], LNombres[LElegido]) < 0)) then
          LElegido := I;
      if LElegido < 0 then
        for I := 0 to N - 1 do
          if not LHecho[I] and ((LElegido < 0) or (CompareStr(LNombres[I], LNombres[LElegido]) < 0)) then
            LElegido := I;

      LHecho[LElegido] := True;
      LResultado.Add(LNombres[LElegido]);
      // Las unidades que usaban la elegida tienen una dependencia menos pendiente.
      for LArista in LAristas do
        if LArista.Value = LElegido then
          Dec(LDependencias[LArista.Key]);
    end;
    Result := LResultado.ToArray;
  finally
    LResultado.Free;
    LAristas.Free;
    LVistos.Free;
    LNombres.Free;
    LIndice.Free;
  end;
end;

end.
