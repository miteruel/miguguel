// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Federada;

interface

uses
  System.JSON;

type
  TLineaFederada = record
    Numero: Integer;
    Texto: string;
  end;

  /// <summary>Un archivo con coincidencias. Ruta es relativa a la carpeta del trabajo: nunca una ruta absoluta del otro equipo.</summary>
  TArchivoFederado = record
    Trabajo: string;
    Ruta: string;
    Lineas: TArray<TLineaFederada>;
  end;

  /// <summary>Lo que devuelve una pareja: sus resultados, o el motivo por el que no respondió.</summary>
  TRespuestaPareja = record
    Pareja: string;
    Error: string;
    Archivos: TArray<TArchivoFederado>;
  end;

  /// <summary>
  /// Búsqueda de código en los trabajos visibles de este ordenador y en los de las parejas («gugu»). Solo se busca
  /// en trabajos visibles, y cada resultado lleva el nombre del trabajo y la ruta relativa. Las consultas a parejas
  /// no mantienen ningún lock: cada una tiene su tiempo máximo.
  /// </summary>
  TBusquedaFederada = class sealed
  public const
    MaxArchivos = 10;
    MaxLineasPorArchivo = 3;
    MaxConsulta = 200;
  public
    /// <summary>Resultados de este ordenador: solo trabajos visibles.</summary>
    class function Locales(const AConsulta: string): TArray<TArchivoFederado>; static;
    /// <summary>Resultados como JSON (lo que responde /gugu/buscar). El llamador libera el objeto.</summary>
    class function ComoJson(const AArchivos: TArray<TArchivoFederado>): TJSONArray; static;
    /// <summary>Lee la respuesta JSON de una pareja. Lanza EArgumentException si no tiene el formato esperado.</summary>
    class function Leer(const AJson: string): TArray<TArchivoFederado>; static;
    /// <summary>Consulta cada pareja, una a una. Una pareja que falla aparece con su motivo y no para a las demás.</summary>
    class function Parejas(const ANombreLocal, AConsulta: string): TArray<TRespuestaPareja>; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Consulta,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Parejas,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.GuguCliente;

function RutaRelativa(const ARuta, ARaiz: string): string;
var
  LBase: string;
begin
  LBase := ExcludeTrailingPathDelimiter(ARaiz);
  if SameText(Copy(ARuta, 1, Length(LBase)), LBase) then
    Result := Copy(ARuta, Length(LBase) + 1, MaxInt).TrimLeft(['\', '/'])
  else
    Result := ExtractFileName(ARuta);
end;

function Campo(AObjeto: TJSONObject; const AClave: string): string;
var
  LValor: TJSONValue;
begin
  LValor := AObjeto.GetValue(AClave);
  if Assigned(LValor) then
    Result := LValor.Value
  else
    Result := '';
end;

class function TBusquedaFederada.Locales(const AConsulta: string): TArray<TArchivoFederado>;
var
  LTexto, LNombre: string;
  LRaices: TDictionary<string, string>;
  LTrabajo: TTrabajo;
  LConsulta: TConsulta;
  LPagina: TArray<TArchivoEncontrado>;
  LArchivo: TArchivoEncontrado;
  LFederado: TArchivoFederado;
  LLista: TList<TArchivoFederado>;
  LTotal, I, LLineas: Integer;
begin
  LTexto := Trim(AConsulta);
  if LTexto = '' then
    Exit(nil);
  if Length(LTexto) > MaxConsulta then
    LTexto := Copy(LTexto, 1, MaxConsulta);

  LRaices := TDictionary<string, string>.Create;
  LLista := TList<TArchivoFederado>.Create;
  try
    for LTrabajo in TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion) do
      if LTrabajo.Visible then
        LRaices.AddOrSetValue(LowerCase(ExcludeTrailingPathDelimiter(LTrabajo.RutaRaiz)), LTrabajo.Nombre);

    LConsulta := TParserConsulta.Analizar(LTexto);
    LPagina := TBuscador.Contenido(LConsulta, 1, LTotal);
    for LArchivo in LPagina do
    begin
      if LLista.Count >= MaxArchivos then
        Break;
      // Un archivo de un trabajo no visible no sale, aunque coincida.
      if not LRaices.TryGetValue(LowerCase(ExcludeTrailingPathDelimiter(LArchivo.Raiz)), LNombre) then
        Continue;
      LFederado.Trabajo := LNombre;
      LFederado.Ruta := RutaRelativa(LArchivo.Ruta, LArchivo.Raiz);
      LLineas := Integer(Length(LArchivo.Lineas));
      if LLineas > MaxLineasPorArchivo then
        LLineas := MaxLineasPorArchivo;
      SetLength(LFederado.Lineas, LLineas);
      for I := 0 to LLineas - 1 do
      begin
        LFederado.Lineas[I].Numero := LArchivo.Lineas[I].Numero;
        LFederado.Lineas[I].Texto := LArchivo.Lineas[I].Texto;
      end;
      LLista.Add(LFederado);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
    LRaices.Free;
  end;
end;

class function TBusquedaFederada.ComoJson(const AArchivos: TArray<TArchivoFederado>): TJSONArray;
var
  LArchivo: TArchivoFederado;
  LLinea: TLineaFederada;
  LObjeto: TJSONObject;
  LLineas: TJSONArray;
begin
  Result := TJSONArray.Create;
  for LArchivo in AArchivos do
  begin
    LObjeto := TJSONObject.Create;
    LObjeto.AddPair('trabajo', LArchivo.Trabajo);
    LObjeto.AddPair('ruta', LArchivo.Ruta);
    LLineas := TJSONArray.Create;
    for LLinea in LArchivo.Lineas do
      LLineas.AddElement(TJSONObject.Create
        .AddPair('numero', TJSONNumber.Create(LLinea.Numero))
        .AddPair('texto', LLinea.Texto));
    LObjeto.AddPair('lineas', LLineas);
    Result.AddElement(LObjeto);
  end;
end;

class function TBusquedaFederada.Leer(const AJson: string): TArray<TArchivoFederado>;
var
  LValor: TJSONValue;
  LRaiz: TJSONObject;
  LArchivos, LLineas: TJSONArray;
  LItem, LLinea: TJSONValue;
  LFederado: TArchivoFederado;
  I, J: Integer;
begin
  LValor := TJSONObject.ParseJSONValue(AJson);
  try
    if not (LValor is TJSONObject) then
      raise EArgumentException.Create(Tr('La respuesta no tiene el formato esperado.'));
    LRaiz := TJSONObject(LValor);
    if not (LRaiz.GetValue('archivos') is TJSONArray) then
      raise EArgumentException.Create(Tr('La respuesta no tiene el formato esperado.'));
    LArchivos := TJSONArray(LRaiz.GetValue('archivos'));

    SetLength(Result, 0);
    for I := 0 to LArchivos.Count - 1 do
    begin
      if I >= MaxArchivos then
        Break;
      LItem := LArchivos.Items[I];
      if not (LItem is TJSONObject) then
        Continue;
      LFederado.Trabajo := Campo(TJSONObject(LItem), 'trabajo');
      LFederado.Ruta := Campo(TJSONObject(LItem), 'ruta');
      LFederado.Lineas := nil;
      if TJSONObject(LItem).GetValue('lineas') is TJSONArray then
      begin
        LLineas := TJSONArray(TJSONObject(LItem).GetValue('lineas'));
        for J := 0 to LLineas.Count - 1 do
        begin
          if J >= MaxLineasPorArchivo then
            Break;
          LLinea := LLineas.Items[J];
          if not (LLinea is TJSONObject) then
            Continue;
          SetLength(LFederado.Lineas, Length(LFederado.Lineas) + 1);
          LFederado.Lineas[High(LFederado.Lineas)].Numero := StrToIntDef(Campo(TJSONObject(LLinea), 'numero'), 0);
          LFederado.Lineas[High(LFederado.Lineas)].Texto := Campo(TJSONObject(LLinea), 'texto');
        end;
      end;
      Result := Result + [LFederado];
    end;
  finally
    LValor.Free;
  end;
end;

class function TBusquedaFederada.Parejas(const ANombreLocal, AConsulta: string): TArray<TRespuestaPareja>;
var
  LParejas: TArray<TPareja>;
  LLista: TList<TRespuestaPareja>;
  LRespuesta: TRespuestaPareja;
  LPareja: TPareja;
begin
  LLista := TList<TRespuestaPareja>.Create;
  try
    LParejas := TParejas.Listar;
    for LPareja in LParejas do
    begin
      LRespuesta.Pareja := LPareja.Nombre;
      LRespuesta.Error := '';
      LRespuesta.Archivos := nil;
      try
        LRespuesta.Archivos := Leer(TGuguCliente.Buscar(LPareja, ANombreLocal, AConsulta));
      except
        on E: Exception do
          LRespuesta.Error := E.Message;
      end;
      LLista.Add(LRespuesta);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

end.
