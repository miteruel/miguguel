// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Capsula;

interface

uses
  MiGuguel.Busqueda.CoCambios,
  MiGuguel.Busqueda.Intencion;

type
  /// <summary>Un archivo probable para una tarea, con su puntuación y por qué se propone.</summary>
  TArchivoCapsula = record
    Ruta: string;
    Puntuacion: Integer;
    Motivos: string;
  end;

  /// <summary>
  /// Cápsula de contexto para un ticket: a partir del texto de la tarea, los archivos más probables. Combina dos señales:
  /// la búsqueda por intención (lo que dice el texto) y los cambios juntos (lo que suele tocarse con esos archivos).
  /// </summary>
  TCapsula = class sealed
  public const
    MaxArchivos = 12;
    MaxPorIntencion = 15;
    /// <summary>Cuántos de los primeros archivos se miran para añadir sus parejas de cambios.</summary>
    MaxBase = 5;
    MaxTexto = 1000;
  public
    /// <summary>
    /// Mezcla los resultados de intención (de más a menos relevantes) con las parejas de cambios juntos de los
    /// primeros archivos. Ordena por puntuación y, a igualdad, por ruta. Devuelve hasta ALimite.
    /// </summary>
    class function Combinar(const AIntencion: TArray<TResultadoIntencion>; const APares: TArray<TParCambio>;
      ALimite: Integer): TArray<TArchivoCapsula>; static;
    /// <summary>Archivos probables de un trabajo para un ticket. ASemantica: si el modelo también participa.</summary>
    class function Preparar(const ATicket, ANombreTrabajo: string; ATrabajoId: Integer;
      ASemantica: Boolean): TArray<TArchivoCapsula>; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.SysUtils;

type
  /// <summary>Lo acumulado por archivo mientras se mezclan las dos señales.</summary>
  TAcumulado = record
    Ruta: string;
    Puntuacion: Integer;
    Motivos: TList<string>;
  end;

class function TCapsula.Combinar(const AIntencion: TArray<TResultadoIntencion>; const APares: TArray<TParCambio>;
  ALimite: Integer): TArray<TArchivoCapsula>;
var
  LAcumulado: TDictionary<string, TAcumulado>;
  LLista: TList<TArchivoCapsula>;
  LItem: TAcumulado;
  LCapsula: TArchivoCapsula;
  LBase: TArray<string>;
  LPar: TParCambio;
  LResultado: TResultadoIntencion;
  I, J: Integer;
  LRuta, LOtra, LTexto, LClave: string;

  procedure Sumar(const ARuta, AMotivo: string; APuntos: Integer);
  var
    LActual: TAcumulado;
  begin
    if not LAcumulado.TryGetValue(LowerCase(ARuta), LActual) then
    begin
      LActual.Ruta := ARuta;
      LActual.Puntuacion := 0;
      LActual.Motivos := TList<string>.Create;
    end;
    LActual.Puntuacion := LActual.Puntuacion + APuntos;
    LActual.Motivos.Add(AMotivo);
    LAcumulado.AddOrSetValue(LowerCase(ARuta), LActual);
  end;

begin
  LAcumulado := TDictionary<string, TAcumulado>.Create;
  LLista := TList<TArchivoCapsula>.Create;
  try
    // Relevancia de intención: el primero vale más. El criterio que lo trajo queda en el motivo.
    for I := 0 to Integer(Length(AIntencion)) - 1 do
    begin
      LResultado := AIntencion[I];
      Sumar(LResultado.Ruta, 'intención #' + IntToStr(I + 1) + ' (' + LResultado.Criterios + ')',
        TCapsula.MaxPorIntencion - I);
    end;

    // Cambios juntos: los primeros archivos arrastran a los que suelen cambiar con ellos.
    J := Integer(Length(AIntencion));
    if J > TCapsula.MaxBase then
      J := TCapsula.MaxBase;
    SetLength(LBase, J);
    for I := 0 to J - 1 do
      LBase[I] := AIntencion[I].Ruta;
    for LPar in APares do
      for I := 0 to Integer(High(LBase)) do
      begin
        LRuta := '';
        LOtra := '';
        if SameText(LPar.Ruta1, LBase[I]) then
        begin
          LRuta := LPar.Ruta2;
          LOtra := LPar.Ruta1;
        end
        else if SameText(LPar.Ruta2, LBase[I]) then
        begin
          LRuta := LPar.Ruta1;
          LOtra := LPar.Ruta2;
        end;
        if LRuta <> '' then
          Sumar(LRuta, 'cambia junto con ' + ExtractFileName(LOtra) + ' (' + IntToStr(LPar.Veces) + ' veces)',
            LPar.Veces);
      end;

    // Volcar lo acumulado con la ruta original, unir los motivos y soltar las listas.
    for LClave in LAcumulado.Keys do
    begin
      LItem := LAcumulado[LClave];
      LTexto := '';
      for I := 0 to Integer(LItem.Motivos.Count) - 1 do
      begin
        if I > 0 then
          LTexto := LTexto + '; ';
        LTexto := LTexto + LItem.Motivos[I];
      end;
      LCapsula.Ruta := LItem.Ruta;
      LCapsula.Puntuacion := LItem.Puntuacion;
      LCapsula.Motivos := LTexto;
      LLista.Add(LCapsula);
    end;

    LLista.Sort(TComparer<TArchivoCapsula>.Construct(
      function(const A, B: TArchivoCapsula): Integer
      begin
        Result := B.Puntuacion - A.Puntuacion;
        if Result = 0 then
          Result := CompareText(A.Ruta, B.Ruta);
      end));
    if LLista.Count > ALimite then
      LLista.Count := ALimite;
    Result := LLista.ToArray;
  finally
    for LClave in LAcumulado.Keys do
      LAcumulado[LClave].Motivos.Free;
    LLista.Free;
    LAcumulado.Free;
  end;
end;

class function TCapsula.Preparar(const ATicket, ANombreTrabajo: string; ATrabajoId: Integer;
  ASemantica: Boolean): TArray<TArchivoCapsula>;
var
  LIntencion: TArray<TResultadoIntencion>;
  LPares: TArray<TParCambio>;
  LTexto: string;
begin
  LTexto := Trim(ATicket);
  if Length(LTexto) > MaxTexto then
    LTexto := Copy(LTexto, 1, MaxTexto);
  LIntencion := TIntencion.Buscar(LTexto, ANombreTrabajo, MaxPorIntencion, ASemantica);
  LPares := TCoCambios.Pares(ATrabajoId, ANombreTrabajo);
  Result := Combinar(LIntencion, LPares, MaxArchivos);
end;

end.
