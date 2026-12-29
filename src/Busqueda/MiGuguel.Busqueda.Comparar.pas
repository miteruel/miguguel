// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Comparar;

interface

type
  /// <summary>
  /// Un archivo de un trabajo. Ruta es relativa a la carpeta del trabajo, para comparar copias de un mismo proyecto.
  /// Fecha es la fecha de modificación guardada al indexar (yyyy-mm-dd hh:nn:ss.zzz); vacía si no se conoce.
  /// </summary>
  TArchivoComparado = record
    Ruta: string;
    Tamano: Int64;
    Fecha: string;
  end;

  /// <summary>Un archivo que está en los dos trabajos pero con distinto tamaño, con la fecha de cada lado.</summary>
  TDiferencia = record
    Ruta: string;
    TamanoA: Int64;
    TamanoB: Int64;
    FechaA: string;
    FechaB: string;
  end;

  TComparacionTrabajos = record
    SoloA: TArray<string>;
    SoloB: TArray<string>;
    /// <summary>Fecha de modificación de cada archivo de SoloA, en el mismo orden.</summary>
    FechasSoloA: TArray<string>;
    /// <summary>Fecha de modificación de cada archivo de SoloB, en el mismo orden.</summary>
    FechasSoloB: TArray<string>;
    Distintos: TArray<TDiferencia>;
    Iguales: Integer;
    /// <summary>En cuántos archivos distintos el lado A tiene la fecha más reciente.</summary>
    MasRecientesA: Integer;
    /// <summary>En cuántos archivos distintos el lado B tiene la fecha más reciente.</summary>
    MasRecientesB: Integer;
  end;

  /// <summary>
  /// Compara dos copias de un proyecto (por ejemplo producción y desarrollo) por rutas relativas y tamaño. El tamaño
  /// es una aproximación rápida: dos archivos del mismo tamaño pueden diferir, y por eso la fecha solo se compara en los
  /// archivos que ya difieren en tamaño. Las rutas se comparan sin distinguir mayúsculas.
  /// </summary>
  TComparador = class sealed
  public
    class function Comparar(const AA, AB: TArray<TArchivoComparado>): TComparacionTrabajos; static;
    /// <summary>Archivos de un trabajo con la ruta relativa a su carpeta raíz y su fecha de modificación.</summary>
    class function Archivos(ATrabajo: Integer; const ARaiz: string): TArray<TArchivoComparado>; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

/// <summary>Fecha ISO sin milisegundos: basta para ordenar y para mostrarla. Vacía si no hay fecha.</summary>
function FechaCorta(const AFecha: string): string;
begin
  Result := Copy(AFecha, 1, 19);
end;

class function TComparador.Comparar(const AA, AB: TArray<TArchivoComparado>): TComparacionTrabajos;
var
  LB: TDictionary<string, TArchivoComparado>;
  LVistos: TDictionary<string, Boolean>;
  LSoloA, LSoloB: TList<TArchivoComparado>;
  LDistintos: TList<TDiferencia>;
  LArchivo: TArchivoComparado;
  LDiferencia: TDiferencia;
  LClave: string;
  LIguales, LMasA, LMasB: Integer;
  I: Integer;
  LComparador: IComparer<TArchivoComparado>;
begin
  LB := TDictionary<string, TArchivoComparado>.Create;
  LVistos := TDictionary<string, Boolean>.Create;
  LSoloA := TList<TArchivoComparado>.Create;
  LSoloB := TList<TArchivoComparado>.Create;
  LDistintos := TList<TDiferencia>.Create;
  try
    for LArchivo in AB do
      LB.AddOrSetValue(LowerCase(LArchivo.Ruta), LArchivo);

    LIguales := 0;
    LMasA := 0;
    LMasB := 0;
    for LArchivo in AA do
    begin
      LClave := LowerCase(LArchivo.Ruta);
      LVistos.AddOrSetValue(LClave, True);
      if not LB.ContainsKey(LClave) then
        LSoloA.Add(LArchivo)
      else if LB[LClave].Tamano <> LArchivo.Tamano then
      begin
        LDiferencia.Ruta := LArchivo.Ruta;
        LDiferencia.TamanoA := LArchivo.Tamano;
        LDiferencia.TamanoB := LB[LClave].Tamano;
        LDiferencia.FechaA := LArchivo.Fecha;
        LDiferencia.FechaB := LB[LClave].Fecha;
        LDistintos.Add(LDiferencia);
        // Sin fecha en un lado no hay comparación: no cuenta para ninguno.
        if (FechaCorta(LArchivo.Fecha) <> '') and (FechaCorta(LB[LClave].Fecha) <> '') then
        begin
          if CompareStr(FechaCorta(LArchivo.Fecha), FechaCorta(LB[LClave].Fecha)) > 0 then
            Inc(LMasA)
          else if CompareStr(FechaCorta(LArchivo.Fecha), FechaCorta(LB[LClave].Fecha)) < 0 then
            Inc(LMasB);
        end;
      end
      else
        Inc(LIguales);
    end;
    for LArchivo in AB do
      if not LVistos.ContainsKey(LowerCase(LArchivo.Ruta)) then
        LSoloB.Add(LArchivo);

    LComparador := TComparer<TArchivoComparado>.Construct(
      function(const A, B: TArchivoComparado): Integer
      begin
        Result := CompareText(A.Ruta, B.Ruta);
      end);
    LSoloA.Sort(LComparador);
    LSoloB.Sort(LComparador);
    LDistintos.Sort(TComparer<TDiferencia>.Construct(
      function(const A, B: TDiferencia): Integer
      begin
        Result := CompareText(A.Ruta, B.Ruta);
      end));

    SetLength(Result.SoloA, LSoloA.Count);
    SetLength(Result.FechasSoloA, LSoloA.Count);
    for I := 0 to Integer(LSoloA.Count) - 1 do
    begin
      Result.SoloA[I] := LSoloA[I].Ruta;
      Result.FechasSoloA[I] := LSoloA[I].Fecha;
    end;
    SetLength(Result.SoloB, LSoloB.Count);
    SetLength(Result.FechasSoloB, LSoloB.Count);
    for I := 0 to Integer(LSoloB.Count) - 1 do
    begin
      Result.SoloB[I] := LSoloB[I].Ruta;
      Result.FechasSoloB[I] := LSoloB[I].Fecha;
    end;
    Result.Distintos := LDistintos.ToArray;
    Result.Iguales := LIguales;
    Result.MasRecientesA := LMasA;
    Result.MasRecientesB := LMasB;
  finally
    LDistintos.Free;
    LSoloB.Free;
    LSoloA.Free;
    LVistos.Free;
    LB.Free;
  end;
end;

class function TComparador.Archivos(ATrabajo: Integer; const ARaiz: string): TArray<TArchivoComparado>;
var
  LConsulta: TFDQuery;
  LLista: TList<TArchivoComparado>;
  LArchivo: TArchivoComparado;
  LBase: string;
begin
  LBase := IncludeTrailingPathDelimiter(ARaiz);
  LLista := TList<TArchivoComparado>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT ruta, tamano, fecha_modificacion FROM archivos WHERE trabajo_id = ? ORDER BY ruta', [ATrabajo]);
      while not LConsulta.Eof do
      begin
        if SameText(Copy(LConsulta.Fields[0].AsString, 1, Length(LBase)), LBase) then
        begin
          LArchivo.Ruta := Copy(LConsulta.Fields[0].AsString, Length(LBase) + 1, MaxInt);
          LArchivo.Tamano := LConsulta.Fields[1].AsLargeInt;
          LArchivo.Fecha := LConsulta.Fields[2].AsString;
          LLista.Add(LArchivo);
        end;
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.Desbloquear;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

end.
