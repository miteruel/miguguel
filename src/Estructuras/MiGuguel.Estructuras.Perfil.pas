// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Estructuras.Perfil;

// Perfil de un CSV o TSV: por cada columna, su tipo (numérico, fecha, booleano, categórico o texto), los vacíos, los
// valores distintos, estadísticas para los numéricos (con atípicos por el método IQR), fechas extremas y los valores
// más frecuentes. Es cálculo puro sobre el texto del archivo: no lee disco ni base de datos.

interface

uses
  System.SysUtils;

const
  /// <summary>Filas de datos que se analizan como máximo; más allá, el perfil se marca como truncado.</summary>
  MaximoFilasPerfil = 100000;
  /// <summary>Valores frecuentes que se listan por columna.</summary>
  ValoresFrecuentesPorColumna = 10;

type
  TValorFrecuente = record
    Valor: string;
    Cantidad: Integer;
  end;

  TColumnaPerfil = record
    Nombre: string;
    /// <summary>numérico, fecha, booleano, categórico, texto o vacía (sin ningún valor).</summary>
    Tipo: string;
    Total: Integer;
    Vacios: Integer;
    Distintos: Integer;
    /// <summary>Solo numéricos.</summary>
    Minimo, Maximo, Media, Mediana, Desviacion: Double;
    /// <summary>Solo numéricos: valores fuera de Q1 - 1,5·IQR o Q3 + 1,5·IQR.</summary>
    Atipicos: Integer;
    /// <summary>Solo fechas, en formato aaaa-mm-dd.</summary>
    FechaMinima, FechaMaxima: string;
    /// <summary>Valores más frecuentes (no se calcula para numéricos ni fechas).</summary>
    MasFrecuentes: TArray<TValorFrecuente>;
  end;

  TInformePerfil = record
    /// <summary>Filas de datos, sin la cabecera.</summary>
    Filas: Integer;
    Columnas: Integer;
    /// <summary>Filas repetidas exactamente (cuentan desde la segunda aparición).</summary>
    FilasDuplicadas: Integer;
    /// <summary>Carácter separador detectado: coma, punto y coma o tabulador.</summary>
    Separador: Char;
    /// <summary>True si el archivo tiene más filas que MaximoFilasPerfil y solo se analizaron las primeras.</summary>
    Truncado: Boolean;
    Perfiles: TArray<TColumnaPerfil>;
  end;

  TPerfilCsv = class sealed
  public
    /// <summary>Separa el texto en filas y campos (comillas, comillas dobles escapadas, saltos de línea dentro de comillas).</summary>
    class function Filas(const ATexto: string; ASeparador: Char; AMaximo: Integer; out ATruncado: Boolean): TArray<TArray<string>>; static;
    /// <summary>Delimitador: el que más aparece fuera de comillas en la primera línea no vacía. Por defecto, la coma.</summary>
    class function DetectarSeparador(const ATexto: string): Char; static;
    /// <summary>Fecha en aaaa-mm-dd si el valor es aaaa-mm-dd o dd/mm/aaaa; si no, vacío.</summary>
    class function FechaIso(const AValor: string): string; static;
    /// <summary>Perfil completo. La primera fila son los nombres de las columnas.</summary>
    class function Analizar(const ATexto: string): TInformePerfil; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Math,
  System.RegularExpressions,
  System.StrUtils;

function EsNumerico(const AValor: string): Boolean;
begin
  Result := TRegEx.IsMatch(Trim(AValor), '^[+-]?\d+([.,]\d+)?$');
end;

function ANumero(const AValor: string): Double;
var
  LFormato: TFormatSettings;
begin
  LFormato := TFormatSettings.Invariant;
  Result := StrToFloat(StringReplace(Trim(AValor), ',', '.', [rfReplaceAll]), LFormato);
end;

/// <summary>Fecha en aaaa-mm-dd si el valor es aaaa-mm-dd o dd/mm/aaaa; si no, vacío.</summary>
function FechaNormalizada(const AValor: string): string;
var
  LValor: string;
begin
  LValor := Trim(AValor);
  if TRegEx.IsMatch(LValor, '^\d{4}-\d{2}-\d{2}$') then
    Result := LValor
  else if TRegEx.IsMatch(LValor, '^\d{2}/\d{2}/\d{4}$') then
    Result := Copy(LValor, 7, 4) + '-' + Copy(LValor, 4, 2) + '-' + Copy(LValor, 1, 2)
  else
    Result := '';
end;

function EsBooleano(const AValor: string): Boolean;
begin
  Result := MatchText(LowerCase(Trim(AValor)), ['true', 'false', 'sí', 'si', 'no', 'yes']);
end;

class function TPerfilCsv.Filas(const ATexto: string; ASeparador: Char; AMaximo: Integer; out ATruncado: Boolean): TArray<TArray<string>>;
var
  LLista: TList<TArray<string>>;
  LFila: TList<string>;
  LCampo: TStringBuilder;
  LTexto: string;
  I, N: Integer;
  C: Char;
  LEnComillas, LParar: Boolean;

  procedure CerrarFila;
  begin
    LFila.Add(LCampo.ToString);
    LCampo.Clear;
    // Una línea en blanco no es una fila de datos.
    if not ((LFila.Count = 1) and (LFila[0] = '')) then
      LLista.Add(LFila.ToArray);
    LFila.Clear;
  end;

begin
  ATruncado := False;
  LTexto := ATexto;
  if (Length(LTexto) > 0) and (LTexto[1] = #$FEFF) then
    Delete(LTexto, 1, 1);
  LLista := TList<TArray<string>>.Create;
  LFila := TList<string>.Create;
  LCampo := TStringBuilder.Create;
  try
    N := Length(LTexto);
    I := 1;
    LEnComillas := False;
    LParar := False;
    while (I <= N) and not LParar do
    begin
      C := LTexto[I];
      if LEnComillas then
      begin
        if C = '"' then
        begin
          if (I < N) and (LTexto[I + 1] = '"') then
          begin
            LCampo.Append('"');
            Inc(I);
          end
          else
            LEnComillas := False;
        end
        else
          LCampo.Append(C);
      end
      else if C = '"' then
        LEnComillas := True
      else if C = ASeparador then
      begin
        LFila.Add(LCampo.ToString);
        LCampo.Clear;
      end
      else if (C = #10) or (C = #13) then
      begin
        if (C = #13) and (I < N) and (LTexto[I + 1] = #10) then
          Inc(I);
        CerrarFila;
        if LLista.Count >= AMaximo then
        begin
          // Si queda texto por leer, el resultado es parcial.
          ATruncado := I < N;
          LParar := True;
        end;
      end
      else
        LCampo.Append(C);
      Inc(I);
    end;
    if not LParar and ((LCampo.Length > 0) or (LFila.Count > 0)) then
      CerrarFila;
    Result := LLista.ToArray;
  finally
    LCampo.Free;
    LFila.Free;
    LLista.Free;
  end;
end;

class function TPerfilCsv.FechaIso(const AValor: string): string;
begin
  Result := FechaNormalizada(AValor);
end;

class function TPerfilCsv.DetectarSeparador(const ATexto: string): Char;
var
  LLinea: string;
  LLineas: TArray<string>;
  I, LPuntoComa, LComa, LTab: Integer;
  LEnComillas: Boolean;
begin
  LLineas := ATexto.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
  LLinea := '';
  for I := 0 to Integer(High(LLineas)) do
    if Trim(LLineas[I]) <> '' then
    begin
      LLinea := LLineas[I];
      Break;
    end;
  LPuntoComa := 0;
  LComa := 0;
  LTab := 0;
  LEnComillas := False;
  for I := 1 to Length(LLinea) do
    if LLinea[I] = '"' then
      LEnComillas := not LEnComillas
    else if not LEnComillas then
      case LLinea[I] of
        ';': Inc(LPuntoComa);
        ',': Inc(LComa);
        #9: Inc(LTab);
      end;
  if (LPuntoComa > LComa) and (LPuntoComa >= LTab) then
    Result := ';'
  else if (LTab > LComa) and (LTab > LPuntoComa) then
    Result := #9
  else
    Result := ',';
end;

class function TPerfilCsv.Analizar(const ATexto: string): TInformePerfil;
var
  LFilas: TArray<TArray<string>>;
  LTruncado: Boolean;
  LCabecera, LFilaDatos: TArray<string>;
  LNumColumnas, LFila, LCol, LNumFilas, LDuplicadas, LNoVacios, K, LPos, LLimite: Integer;
  LValores, LFechas: TArray<string>;
  LNumeros, LOrdenados: TArray<Double>;
  LPerfil: TColumnaPerfil;
  LTodosNumericos, LTodasFechas, LTodosBooleanos: Boolean;
  LFrecuencias: TDictionary<string, Integer>;
  LVistas: TDictionary<string, Boolean>;
  LClave, LValor: string;
  LFrecuente: TValorFrecuente;
  LListaFrec: TList<TValorFrecuente>;
  LMedia, LSumaCuadrados, LDesv, LQ1, LQ3, LIqr: Double;
begin
  Result := Default(TInformePerfil);
  Result.Separador := TPerfilCsv.DetectarSeparador(ATexto);
  LFilas := Filas(ATexto, Result.Separador, MaximoFilasPerfil + 1, LTruncado);
  if Length(LFilas) = 0 then
    Exit;

  LCabecera := LFilas[0];
  LNumColumnas := Integer(Length(LCabecera));
  LNumFilas := Integer(Length(LFilas)) - 1;
  if LNumFilas > MaximoFilasPerfil then
    LNumFilas := MaximoFilasPerfil;
  Result.Truncado := LTruncado;
  Result.Filas := LNumFilas;
  Result.Columnas := LNumColumnas;

  // Filas repetidas: la clave de una fila son sus campos unidos con un separador que no aparece en los datos.
  LVistas := TDictionary<string, Boolean>.Create;
  try
    LDuplicadas := 0;
    for LFila := 1 to LNumFilas do
    begin
      LFilaDatos := LFilas[LFila];
      LClave := '';
      for LCol := 0 to LNumColumnas - 1 do
      begin
        if LCol < Length(LFilaDatos) then
          LClave := LClave + Trim(LFilaDatos[LCol]);
        LClave := LClave + #31;
      end;
      if LVistas.ContainsKey(LClave) then
        Inc(LDuplicadas)
      else
        LVistas.Add(LClave, True);
    end;
    Result.FilasDuplicadas := LDuplicadas;
  finally
    LVistas.Free;
  end;

  SetLength(Result.Perfiles, LNumColumnas);
  for LCol := 0 to LNumColumnas - 1 do
  begin
    LPerfil := Default(TColumnaPerfil);
    LPerfil.Nombre := Trim(LCabecera[LCol]);
    if LPerfil.Nombre = '' then
      LPerfil.Nombre := 'columna ' + IntToStr(LCol + 1);
    LPerfil.Total := LNumFilas;

    // Valores de la columna; una fila corta cuenta sus campos que faltan como vacíos.
    SetLength(LValores, LNumFilas);
    LNoVacios := 0;
    for LFila := 1 to LNumFilas do
    begin
      LFilaDatos := LFilas[LFila];
      if LCol < Length(LFilaDatos) then
        LValor := Trim(LFilaDatos[LCol])
      else
        LValor := '';
      LValores[LFila - 1] := LValor;
      if LValor = '' then
        Inc(LPerfil.Vacios)
      else
        Inc(LNoVacios);
    end;

    LFrecuencias := TDictionary<string, Integer>.Create;
    try
      for LValor in LValores do
        if LValor <> '' then
          if LFrecuencias.ContainsKey(LValor) then
            LFrecuencias[LValor] := LFrecuencias[LValor] + 1
          else
            LFrecuencias.Add(LValor, 1);
      LPerfil.Distintos := Integer(LFrecuencias.Count);

      // Tipo: el primero que cubra todos los no vacíos.
      LTodosNumericos := LNoVacios > 0;
      LTodasFechas := LNoVacios > 0;
      LTodosBooleanos := LNoVacios > 0;
      for LValor in LValores do
        if LValor <> '' then
        begin
          if not EsNumerico(LValor) then
            LTodosNumericos := False;
          if FechaNormalizada(LValor) = '' then
            LTodasFechas := False;
          if not EsBooleano(LValor) then
            LTodosBooleanos := False;
        end;

      if LNoVacios = 0 then
        LPerfil.Tipo := 'vacía'
      else if LTodosNumericos then
        LPerfil.Tipo := 'numérico'
      else if LTodasFechas then
        LPerfil.Tipo := 'fecha'
      else if LTodosBooleanos then
        LPerfil.Tipo := 'booleano'
      else if (LPerfil.Distintos <= 50) and (LPerfil.Distintos * 2 <= LNoVacios) then
        LPerfil.Tipo := 'categórico'
      else
        LPerfil.Tipo := 'texto';

      if LPerfil.Tipo = 'numérico' then
      begin
        SetLength(LNumeros, LNoVacios);
        K := 0;
        for LValor in LValores do
          if LValor <> '' then
          begin
            LNumeros[K] := ANumero(LValor);
            Inc(K);
          end;
        SetLength(LOrdenados, Length(LNumeros));
        for K := 0 to Integer(High(LNumeros)) do
          LOrdenados[K] := LNumeros[K];
        TArray.Sort<Double>(LOrdenados);

        LPerfil.Minimo := LOrdenados[0];
        LPerfil.Maximo := LOrdenados[High(LOrdenados)];
        LMedia := 0;
        for K := 0 to Integer(High(LNumeros)) do
          LMedia := LMedia + LNumeros[K];
        LMedia := LMedia / Length(LNumeros);
        LSumaCuadrados := 0;
        for K := 0 to Integer(High(LNumeros)) do
          LSumaCuadrados := LSumaCuadrados + Sqr(LNumeros[K] - LMedia);
        if Length(LNumeros) > 1 then
          LDesv := Sqrt(LSumaCuadrados / (Length(LNumeros) - 1))
        else
          LDesv := 0;
        LPerfil.Media := LMedia;
        LPerfil.Desviacion := LDesv;

        LPos := Integer(Length(LOrdenados)) div 2;
        if Odd(Length(LOrdenados)) then
          LPerfil.Mediana := LOrdenados[LPos]
        else
          LPerfil.Mediana := (LOrdenados[LPos - 1] + LOrdenados[LPos]) / 2;

        // Cuartiles aproximados por posición; atípico es lo que queda fuera de 1,5 veces el rango intercuartil.
        LQ1 := LOrdenados[Min(High(LOrdenados), Length(LOrdenados) div 4)];
        LQ3 := LOrdenados[Min(High(LOrdenados), (3 * Length(LOrdenados)) div 4)];
        LIqr := LQ3 - LQ1;
        for K := 0 to Integer(High(LOrdenados)) do
          if (LOrdenados[K] < LQ1 - 1.5 * LIqr) or (LOrdenados[K] > LQ3 + 1.5 * LIqr) then
            Inc(LPerfil.Atipicos);
      end
      else if LPerfil.Tipo = 'fecha' then
      begin
        SetLength(LFechas, LNoVacios);
        K := 0;
        for LValor in LValores do
          if LValor <> '' then
          begin
            LFechas[K] := FechaNormalizada(LValor);
            Inc(K);
          end;
        // Las fechas en aaaa-mm-dd se ordenan como texto.
        TArray.Sort<string>(LFechas);
        LPerfil.FechaMinima := LFechas[0];
        LPerfil.FechaMaxima := LFechas[High(LFechas)];
      end
      else
      begin
        // Valores más frecuentes (categórico, booleano y texto).
        LListaFrec := TList<TValorFrecuente>.Create;
        try
          for LClave in LFrecuencias.Keys do
          begin
            LFrecuente.Valor := LClave;
            LFrecuente.Cantidad := LFrecuencias[LClave];
            LListaFrec.Add(LFrecuente);
          end;
          LListaFrec.Sort(TComparer<TValorFrecuente>.Construct(
            function(const A, B: TValorFrecuente): Integer
            begin
              if A.Cantidad <> B.Cantidad then
                Result := B.Cantidad - A.Cantidad
              else
                Result := CompareStr(A.Valor, B.Valor);
            end));
          LLimite := Min(Integer(LListaFrec.Count), ValoresFrecuentesPorColumna);
          SetLength(LPerfil.MasFrecuentes, LLimite);
          for K := 0 to LLimite - 1 do
            LPerfil.MasFrecuentes[K] := LListaFrec[K];
        finally
          LListaFrec.Free;
        end;
      end;
    finally
      LFrecuencias.Free;
    end;
    Result.Perfiles[LCol] := LPerfil;
  end;
end;

end.
