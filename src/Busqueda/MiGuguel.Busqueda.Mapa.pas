// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Mapa;

interface

uses
  MiGuguel.Busqueda.Grafo;

type
  /// <summary>Una unidad del mapa. Capa 0 son las que nadie usa; cada capa depende de las anteriores.</summary>
  TNodoMapa = record
    Nombre: string;
    Capa: Integer;
    /// <summary>True si la unidad forma parte de un ciclo de dependencias.</summary>
    EnCiclo: Boolean;
    Grado: Integer;
  end;

  /// <summary>Una dependencia del mapa: Desde usa a Hacia.</summary>
  TAristaMapa = record
    Desde: string;
    Hacia: string;
    /// <summary>True si cierra un ciclo: Desde y Hacia dependen una de otra a través de otras unidades.</summary>
    EnCiclo: Boolean;
  end;

  TMapaCapas = record
    Nodos: TArray<TNodoMapa>;
    Aristas: TArray<TAristaMapa>;
    /// <summary>Unidades del grafo completo, antes de recortar a MaxNodos.</summary>
    TotalNodos: Integer;
    /// <summary>Dependencias del grafo completo, antes de recortar.</summary>
    TotalAristas: Integer;
    /// <summary>Número de grupos de unidades que dependen unas de otras en círculo.</summary>
    Ciclos: Integer;
  end;

  /// <summary>
  /// Mapa de capas de un proyecto: cada unidad en la capa que le corresponde por sus dependencias, y los ciclos
  /// marcados. Calcular no toca la base de datos; Construir lee el grafo de un trabajo.
  /// </summary>
  TMapa = class sealed
  public const
    /// <summary>Tope de unidades dibujadas: se muestran las más acopladas.</summary>
    MaxNodos = 150;
  public
    class function Calcular(AGrafo: TGrafoUnidades): TMapaCapas; static;
    /// <summary>Mapa de un trabajo, por su nombre (el mismo criterio que TGrafoUnidades.Cargar).</summary>
    class function Construir(const ANombreTrabajo: string): TMapaCapas; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.SysUtils;

function Mayor(A, B: Integer): Integer;
begin
  if A > B then
    Result := A
  else
    Result := B;
end;

function Menor(A, B: Integer): Integer;
begin
  if A < B then
    Result := A
  else
    Result := B;
end;

class function TMapa.Calcular(AGrafo: TGrafoUnidades): TMapaCapas;
var
  LNombres: TArray<string>;
  LIndice: TDictionary<string, Integer>;
  LAdyacencia: TArray<TList<Integer>>;
  LMiembros: TArray<TList<Integer>>;
  LGrado, LIdx, LBajo, LComp, LTamano, LCapa: TArray<Integer>;
  LEnPila: TArray<Boolean>;
  LPila: TStack<Integer>;
  LContador, LCompCount, LTotalAristas, LCiclos, LTope, I, J, K, V, W: Integer;
  LArista: TAristaUnidad;
  LElegidos: TArray<Boolean>;
  LOrden: TList<Integer>;
  LNodos: TList<TNodoMapa>;
  LAristas: TList<TAristaMapa>;
  LNodo: TNodoMapa;
  LAristaMapa: TAristaMapa;

  // Tarjan: encuentra los componentes fuertemente conexos. Un componente con más de una unidad es un ciclo.
  // Tarjan emite primero los componentes que nadie usa desde dentro (los más hondos), así que el índice de
  // componente crece hacia arriba: recorrido de mayor a menor índice, las unidades que usan van antes que las usadas.
  procedure Fuerte(AVertice: Integer);
  var
    LW, LX: Integer;
  begin
    LIdx[AVertice] := LContador;
    LBajo[AVertice] := LContador;
    Inc(LContador);
    LPila.Push(AVertice);
    LEnPila[AVertice] := True;
    for LW in LAdyacencia[AVertice] do
    begin
      if LIdx[LW] < 0 then
      begin
        Fuerte(LW);
        LBajo[AVertice] := Menor(LBajo[AVertice], LBajo[LW]);
      end
      else if LEnPila[LW] then
        LBajo[AVertice] := Menor(LBajo[AVertice], LIdx[LW]);
    end;
    if LBajo[AVertice] = LIdx[AVertice] then
    begin
      repeat
        LX := LPila.Pop;
        LEnPila[LX] := False;
        LComp[LX] := LCompCount;
      until LX = AVertice;
      Inc(LCompCount);
    end;
  end;

begin
  LNombres := AGrafo.Nodos;
  SetLength(LAdyacencia, Integer(Length(LNombres)));
  SetLength(LGrado, Integer(Length(LNombres)));
  LIndice := TDictionary<string, Integer>.Create;
  LPila := TStack<Integer>.Create;
  LNodos := TList<TNodoMapa>.Create;
  LAristas := TList<TAristaMapa>.Create;
  try
    for I := 0 to Integer(High(LNombres)) do
    begin
      LIndice.Add(LowerCase(LNombres[I]), I);
      LAdyacencia[I] := TList<Integer>.Create;
    end;

    LTotalAristas := 0;
    for LArista in AGrafo.Aristas do
      if LIndice.TryGetValue(LowerCase(LArista.Desde), I) and LIndice.TryGetValue(LowerCase(LArista.Hacia), J) and (I <> J) then
      begin
        LAdyacencia[I].Add(J);
        Inc(LGrado[I]);
        Inc(LGrado[J]);
        Inc(LTotalAristas);
      end;

    SetLength(LIdx, Integer(Length(LNombres)));
    SetLength(LBajo, Integer(Length(LNombres)));
    SetLength(LComp, Integer(Length(LNombres)));
    SetLength(LEnPila, Integer(Length(LNombres)));
    for I := 0 to Integer(High(LNombres)) do
    begin
      LIdx[I] := -1;
      LEnPila[I] := False;
    end;
    LContador := 0;
    LCompCount := 0;
    for I := 0 to Integer(High(LNombres)) do
      if LIdx[I] < 0 then
        Fuerte(I);

    // Miembros de cada componente y su tamaño.
    SetLength(LTamano, LCompCount);
    SetLength(LMiembros, LCompCount);
    for I := 0 to LCompCount - 1 do
      LMiembros[I] := TList<Integer>.Create;
    try
      LCiclos := 0;
      for I := 0 to Integer(High(LNombres)) do
      begin
        LMiembros[LComp[I]].Add(I);
        Inc(LTamano[LComp[I]]);
      end;
      for I := 0 to LCompCount - 1 do
        if LTamano[I] > 1 then
          Inc(LCiclos);

      // Capas: de los componentes que nadie usa hacia los que usan a otros. Mayor índice = más arriba.
      SetLength(LCapa, LCompCount);
      for I := LCompCount - 1 downto 0 do
        for V in LMiembros[I] do
          for W in LAdyacencia[V] do
            if LComp[W] <> I then
              LCapa[LComp[W]] := Mayor(LCapa[LComp[W]], LCapa[I] + 1);

      // Elegir las unidades a dibujar: las más acopladas primero.
      LOrden := TList<Integer>.Create;
      try
        for I := 0 to Integer(High(LNombres)) do
          LOrden.Add(I);
        LOrden.Sort(TComparer<Integer>.Construct(
          function(const A, B: Integer): Integer
          begin
            Result := LGrado[B] - LGrado[A];
            if Result = 0 then
              Result := CompareText(LNombres[A], LNombres[B]);
          end));
        SetLength(LElegidos, Integer(Length(LNombres)));
        LTope := Menor(Integer(LOrden.Count), TMapa.MaxNodos);
        for K := 0 to LTope - 1 do
          LElegidos[LOrden[K]] := True;
      finally
        LOrden.Free;
      end;

      for I := 0 to Integer(High(LNombres)) do
        if LElegidos[I] then
        begin
          LNodo.Nombre := LNombres[I];
          LNodo.Capa := LCapa[LComp[I]];
          LNodo.EnCiclo := LTamano[LComp[I]] > 1;
          LNodo.Grado := LGrado[I];
          LNodos.Add(LNodo);
        end;
      LNodos.Sort(TComparer<TNodoMapa>.Construct(
        function(const A, B: TNodoMapa): Integer
        begin
          Result := A.Capa - B.Capa;
          if Result = 0 then
            Result := CompareText(A.Nombre, B.Nombre);
        end));

      for I := 0 to Integer(High(LNombres)) do
        for W in LAdyacencia[I] do
          if LElegidos[I] and LElegidos[W] then
          begin
            LAristaMapa.Desde := LNombres[I];
            LAristaMapa.Hacia := LNombres[W];
            LAristaMapa.EnCiclo := LComp[I] = LComp[W];
            LAristas.Add(LAristaMapa);
          end;

      Result.Nodos := LNodos.ToArray;
      Result.Aristas := LAristas.ToArray;
      Result.TotalNodos := Integer(Length(LNombres));
      Result.TotalAristas := LTotalAristas;
      Result.Ciclos := LCiclos;
    finally
      for I := 0 to LCompCount - 1 do
        LMiembros[I].Free;
    end;
  finally
    for I := 0 to Integer(High(LNombres)) do
      LAdyacencia[I].Free;
    LAristas.Free;
    LNodos.Free;
    LPila.Free;
    LIndice.Free;
  end;
end;

class function TMapa.Construir(const ANombreTrabajo: string): TMapaCapas;
var
  LGrafo: TGrafoUnidades;
begin
  LGrafo := TGrafoUnidades.Cargar(ANombreTrabajo);
  try
    Result := Calcular(LGrafo);
  finally
    LGrafo.Free;
  end;
end;

end.
