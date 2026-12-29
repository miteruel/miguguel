// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.BancoBusqueda;

interface

type
  /// <summary>Una consulta del banco y el archivo que debe devolver entre los primeros resultados.</summary>
  TCasoBanco = record
    Consulta: string;
    Esperado: string;
  end;

  TResultadoCaso = record
    Consulta: string;
    Esperado: string;
    /// <summary>Puesto del archivo esperado (1 es el primero); 0 si no sale entre los primeros.</summary>
    Puesto: Integer;
    Primero: string;
  end;

  /// <summary>Acierto y MRR de una pasada del banco.</summary>
  TMedidaBanco = record
    Fecha: string;
    Trabajo: string;
    Casos: Integer;
    Acierto1: Double;
    Acierto5: Double;
    MRR: Double;
  end;

  /// <summary>
  /// El banco de consultas de la búsqueda (tools\banco-busqueda.json) como herramienta: ejecuta cada consulta contra el
  /// buscador del programa, mide en qué puesto sale su archivo esperado y calcula el acierto en el puesto 1, en los cinco
  /// primeros y el MRR (media de 1/puesto). Guarda cada medida con su fecha en un historial para ver la tendencia.
  /// El nombre de cada resultado es el del archivo, sin etiquetas de resaltado: con ellas una medida dio un 17 % falso.
  /// </summary>
  TBancoBusqueda = class sealed
  public
    /// <summary>Los casos de un archivo JSON (lista de {consulta, esperado}). AError dice por qué falla; vacío si va bien.</summary>
    class function Cargar(const ARuta: string; out AError: string): TArray<TCasoBanco>; static;
    /// <summary>Acierto y MRR a partir de los puestos de cada caso (0 = no salió). Función pura.</summary>
    class function Calcular(const APuestos: TArray<Integer>): TMedidaBanco; static;
    /// <summary>Ejecuta el banco en el trabajo (por su nombre) mirando los primeros ATop resultados de cada consulta.</summary>
    class function Medir(const ANombreTrabajo: string; const ACasos: TArray<TCasoBanco>; ATop: Integer;
      out AResultados: TArray<TResultadoCaso>): TMedidaBanco; static;
    /// <summary>La medida como una línea JSON para el historial.</summary>
    class function LineaHistorial(const AMedida: TMedidaBanco): string; static;
    /// <summary>Añade una línea al historial, creando su carpeta si falta.</summary>
    class procedure Guardar(const ARutaHistorial: string; const AMedida: TMedidaBanco); static;
    /// <summary>Las últimas AMaximo medidas del historial, de la más antigua a la más reciente; vacío si no hay.</summary>
    class function LeerHistorial(const ARutaHistorial, ATrabajo: string; AMaximo: Integer): TArray<TMedidaBanco>; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.IOUtils,
  System.JSON,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Consulta;

class function TBancoBusqueda.Cargar(const ARuta: string; out AError: string): TArray<TCasoBanco>;
var
  LJson: TJSONValue;
  LLista: TJSONArray;
  LElemento: TJSONValue;
  LCasos: TList<TCasoBanco>;
  LCaso: TCasoBanco;
begin
  AError := '';
  Result := nil;
  if not TFile.Exists(ARuta) then
  begin
    AError := TrF('No existe el banco de consultas «%s».', [ARuta]);
    Exit;
  end;
  LJson := TJSONObject.ParseJSONValue(TFile.ReadAllText(ARuta, TEncoding.UTF8));
  try
    if not (LJson is TJSONArray) then
    begin
      AError := Tr('El banco debe ser una lista JSON de objetos {consulta, esperado}.');
      Exit;
    end;
    LLista := TJSONArray(LJson);
    LCasos := TList<TCasoBanco>.Create;
    try
      for LElemento in LLista do
      begin
        LCaso.Consulta := Trim(LElemento.GetValue<string>('consulta', ''));
        LCaso.Esperado := Trim(LElemento.GetValue<string>('esperado', ''));
        if (LCaso.Consulta <> '') and (LCaso.Esperado <> '') then
          LCasos.Add(LCaso);
      end;
      if LCasos.Count = 0 then
        AError := Tr('El banco no tiene ninguna consulta con «consulta» y «esperado».');
      Result := LCasos.ToArray;
    finally
      LCasos.Free;
    end;
  finally
    LJson.Free;
  end;
end;

class function TBancoBusqueda.Calcular(const APuestos: TArray<Integer>): TMedidaBanco;
var
  LPuesto, N, LEnUno, LEnCinco: Integer;
  LSuma: Double;
begin
  Result := Default(TMedidaBanco);
  N := Integer(Length(APuestos));
  Result.Casos := N;
  if N = 0 then
    Exit;
  LEnUno := 0;
  LEnCinco := 0;
  LSuma := 0;
  for LPuesto in APuestos do
  begin
    if LPuesto = 1 then
      Inc(LEnUno);
    if (LPuesto >= 1) and (LPuesto <= 5) then
      Inc(LEnCinco);
    if LPuesto >= 1 then
      LSuma := LSuma + 1 / LPuesto;
  end;
  Result.Acierto1 := LEnUno / N;
  Result.Acierto5 := LEnCinco / N;
  Result.MRR := LSuma / N;
end;

class function TBancoBusqueda.Medir(const ANombreTrabajo: string; const ACasos: TArray<TCasoBanco>; ATop: Integer;
  out AResultados: TArray<TResultadoCaso>): TMedidaBanco;
var
  LCaso: TCasoBanco;
  LConsulta: TConsulta;
  LPagina: TArray<TArchivoEncontrado>;
  LNombres: TList<string>;
  LResultados: TList<TResultadoCaso>;
  LFila: TResultadoCaso;
  LPuestos: TArray<Integer>;
  LArchivo: TArchivoEncontrado;
  LNombre: string;
  LNumero, LTotal, I: Integer;
begin
  LResultados := TList<TResultadoCaso>.Create;
  try
    SetLength(LPuestos, Length(ACasos));
    I := 0;
    for LCaso in ACasos do
    begin
      LConsulta := TParserConsulta.Analizar(LCaso.Consulta);
      LConsulta.AplicarAmbito(ANombreTrabajo, '');
      LNombres := TList<string>.Create;
      try
        LNumero := 1;
        LTotal := 0;
        repeat
          LPagina := TBuscador.Contenido(LConsulta, LNumero, LTotal);
          for LArchivo in LPagina do
          begin
            LNombre := ExtractFileName(LArchivo.Ruta);
            if (not LNombres.Contains(LNombre)) and (Integer(LNombres.Count) < ATop) then
              LNombres.Add(LNombre);
          end;
          Inc(LNumero);
        until (Integer(LNombres.Count) >= ATop) or (Length(LPagina) = 0) or (LNumero > 20);
        LFila.Consulta := LCaso.Consulta;
        LFila.Esperado := LCaso.Esperado;
        LFila.Puesto := 0;
        for LNumero := 0 to Integer(LNombres.Count) - 1 do
          if SameText(LNombres[LNumero], LCaso.Esperado) then
          begin
            LFila.Puesto := LNumero + 1;
            Break;
          end;
        if LNombres.Count > 0 then
          LFila.Primero := LNombres[0]
        else
          LFila.Primero := '(ninguno)';
        LResultados.Add(LFila);
        LPuestos[I] := LFila.Puesto;
        Inc(I);
      finally
        LNombres.Free;
      end;
    end;
    AResultados := LResultados.ToArray;
    Result := Calcular(LPuestos);
    Result.Trabajo := ANombreTrabajo;
    Result.Fecha := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now);
  finally
    LResultados.Free;
  end;
end;

class function TBancoBusqueda.LineaHistorial(const AMedida: TMedidaBanco): string;
var
  LObjeto: TJSONObject;
begin
  LObjeto := TJSONObject.Create;
  try
    LObjeto.AddPair('fecha', AMedida.Fecha);
    LObjeto.AddPair('trabajo', AMedida.Trabajo);
    LObjeto.AddPair('casos', TJSONNumber.Create(AMedida.Casos));
    LObjeto.AddPair('acierto1', TJSONNumber.Create(Round(AMedida.Acierto1 * 10000) / 10000));
    LObjeto.AddPair('acierto5', TJSONNumber.Create(Round(AMedida.Acierto5 * 10000) / 10000));
    LObjeto.AddPair('mrr', TJSONNumber.Create(Round(AMedida.MRR * 10000) / 10000));
    Result := LObjeto.ToJSON;
  finally
    LObjeto.Free;
  end;
end;

class procedure TBancoBusqueda.Guardar(const ARutaHistorial: string; const AMedida: TMedidaBanco);
begin
  TDirectory.CreateDirectory(ExtractFilePath(ARutaHistorial));
  TFile.AppendAllText(ARutaHistorial, LineaHistorial(AMedida) + sLineBreak, TEncoding.UTF8);
end;

class function TBancoBusqueda.LeerHistorial(const ARutaHistorial, ATrabajo: string; AMaximo: Integer): TArray<TMedidaBanco>;
var
  LLineas: TArray<string>;
  LLinea: string;
  LJson: TJSONValue;
  LLista: TList<TMedidaBanco>;
  LMedida: TMedidaBanco;
  LDesde: Integer;
begin
  Result := nil;
  if not TFile.Exists(ARutaHistorial) then
    Exit;
  LLineas := TFile.ReadAllLines(ARutaHistorial, TEncoding.UTF8);
  LLista := TList<TMedidaBanco>.Create;
  try
    for LLinea in LLineas do
    begin
      if Trim(LLinea) = '' then
        Continue;
      LJson := TJSONObject.ParseJSONValue(LLinea);
      if LJson = nil then
        Continue;
      try
        if not (LJson is TJSONObject) then
          Continue;
        LMedida := Default(TMedidaBanco);
        LMedida.Fecha := LJson.GetValue<string>('fecha', '');
        LMedida.Trabajo := LJson.GetValue<string>('trabajo', '');
        if (ATrabajo <> '') and not SameText(LMedida.Trabajo, ATrabajo) then
          Continue;
        LMedida.Casos := LJson.GetValue<Integer>('casos', 0);
        LMedida.Acierto1 := LJson.GetValue<Double>('acierto1', 0);
        LMedida.Acierto5 := LJson.GetValue<Double>('acierto5', 0);
        LMedida.MRR := LJson.GetValue<Double>('mrr', 0);
        LLista.Add(LMedida);
      finally
        LJson.Free;
      end;
    end;
    LDesde := Integer(LLista.Count) - AMaximo;
    if LDesde < 0 then
      LDesde := 0;
    Result := LLista.ToArray;
    if LDesde > 0 then
      Result := Copy(Result, LDesde, Length(Result) - LDesde);
  finally
    LLista.Free;
  end;
end;

end.