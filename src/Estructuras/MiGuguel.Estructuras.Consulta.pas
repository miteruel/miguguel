// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Estructuras.Consulta;

// Consultas sobre un CSV. El modelo propone una consulta en JSON (operación, columna, agrupación y un filtro); aquí se
// valida contra el perfil de las columnas y se ejecuta con código fijo. El modelo nunca ejecuta nada.

interface

uses
  System.SysUtils,
  MiGuguel.Estructuras.Perfil;

const
  /// <summary>Filas de la tabla de resultados que se devuelven como máximo.</summary>
  MaximoFilasTabla = 50;

type
  TConsultaCsv = record
    /// <summary>contar, sumar, media, minimo o maximo.</summary>
    Operacion: string;
    /// <summary>Columna a operar (vacía para contar). Es el nombre exacto de una columna del perfil.</summary>
    Columna: string;
    /// <summary>Columna por la que agrupar, o vacía para un solo total.</summary>
    AgruparPor: string;
    /// <summary>Columna del filtro, o vacía si no hay filtro.</summary>
    FiltroColumna: string;
    /// <summary>igual, distinto, mayor, menor o contiene.</summary>
    FiltroOperador: string;
    FiltroValor: string;
    /// <summary>Tipo de la columna del filtro, tomado del perfil (numérico, fecha, categórico...).</summary>
    FiltroTipo: string;
  end;

  TTablaCsv = record
    Columnas: TArray<string>;
    Filas: TArray<TArray<string>>;
    /// <summary>True si hubo más filas que MaximoFilasTabla y solo se devuelven las primeras.</summary>
    Truncada: Boolean;
  end;

  TConsultasCsv = class sealed
  public
    /// <summary>Esquema JSON que el modelo debe cumplir: operación, columna, agrupación y filtro (cadenas vacías si no se usan).</summary>
    class function EsquemaJson: string; static;
    /// <summary>
    /// Lee el JSON del modelo y lo valida contra el perfil: operación conocida, columnas existentes, columna numérica para las
    /// operaciones que suman o comparan, y operador de filtro conocido. False con AError si algo no cuadra.
    /// </summary>
    class function Parsear(const AJson: string; const APerfil: TInformePerfil; out AConsulta: TConsultaCsv;
      out AError: string): Boolean; static;
    /// <summary>Aplica la consulta a las filas de datos (sin la cabecera).</summary>
    class function Ejecutar(const ACabecera: TArray<string>; const AFilas: TArray<TArray<string>>;
      const AConsulta: TConsultaCsv): TTablaCsv; static;
    /// <summary>Frase corta que describe la consulta, para mostrarla junto al resultado.</summary>
    class function Describir(const AConsulta: TConsultaCsv): string; static;
    /// <summary>Columnas del perfil con su tipo y algunos valores, para que el modelo sepa qué hay. Acotado en tamaño.</summary>
    class function DescribirPerfil(const APerfil: TInformePerfil): string; static;
    /// <summary>La tabla de resultados como texto, para que el modelo la comente.</summary>
    class function TablaComoTexto(const ATabla: TTablaCsv): string; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.JSON,
  System.Math,
  System.StrUtils;

const
  LimiteDescripcion = 4000;

function Texto(AObjeto: TJSONObject; const ANombre: string): string;
var
  LValor: TJSONValue;
begin
  LValor := AObjeto.GetValue(ANombre);
  if LValor = nil then
    Result := ''
  else
    Result := Trim(LValor.Value);
end;

/// <summary>Índice de la columna por nombre, sin distinguir mayúsculas ni espacios sobrantes; -1 si no existe.</summary>
function IndiceColumna(const ACabecera: TArray<string>; const ANombre: string): Integer;
var
  I: Integer;
begin
  Result := -1;
  if ANombre = '' then
    Exit;
  for I := 0 to Integer(High(ACabecera)) do
    if SameText(Trim(ACabecera[I]), Trim(ANombre)) then
      Exit(I);
end;

/// <summary>Nombre canónico de una columna del perfil, o vacío si no existe.</summary>
function NombreEnPerfil(const APerfil: TInformePerfil; const ANombre: string): string;
var
  LColumna: TColumnaPerfil;
begin
  Result := '';
  if ANombre = '' then
    Exit;
  for LColumna in APerfil.Perfiles do
    if SameText(LColumna.Nombre, Trim(ANombre)) then
      Exit(LColumna.Nombre);
end;

function TipoDeColumna(const APerfil: TInformePerfil; const ANombre: string): string;
var
  LColumna: TColumnaPerfil;
begin
  Result := '';
  for LColumna in APerfil.Perfiles do
    if SameText(LColumna.Nombre, ANombre) then
      Exit(LColumna.Tipo);
end;

function EsNumero(const AValor: string; out ANumero: Double): Boolean;
var
  LFormato: TFormatSettings;
begin
  LFormato := TFormatSettings.Invariant;
  Result := TryStrToFloat(StringReplace(Trim(AValor), ',', '.', [rfReplaceAll]), ANumero, LFormato);
end;

function Cumple(const AValor: string; const AOperador, AFiltro: string): Boolean;
var
  LValor, LFiltro: Double;
  LNumerico: Boolean;
begin
  LNumerico := EsNumero(AValor, LValor) and EsNumero(AFiltro, LFiltro);
  if AOperador = 'contiene' then
    Result := ContainsText(AValor, AFiltro)
  else if AOperador = 'igual' then
  begin
    if LNumerico then
      Result := SameValue(LValor, LFiltro)
    else
      Result := SameText(Trim(AValor), Trim(AFiltro));
  end
  else if AOperador = 'distinto' then
    Result := not Cumple(AValor, 'igual', AFiltro)
  else if AOperador = 'mayor' then
  begin
    if LNumerico then
      Result := LValor > LFiltro
    else
      Result := CompareText(Trim(AValor), Trim(AFiltro)) > 0;
  end
  else if AOperador = 'menor' then
  begin
    if LNumerico then
      Result := LValor < LFiltro
    else
      Result := CompareText(Trim(AValor), Trim(AFiltro)) < 0;
  end
  else
    Result := False;
end;

/// <summary>
/// Compara dos fechas por su forma normalizada aaaa-mm-dd, que ordena bien como texto. Una fila sin fecha válida no cumple.
/// </summary>
function CumpleFecha(const AValor, AOperador, AFiltro: string): Boolean;
var
  LValor, LFiltro: string;
begin
  LValor := TPerfilCsv.FechaIso(AValor);
  LFiltro := TPerfilCsv.FechaIso(AFiltro);
  if (LValor = '') or (LFiltro = '') then
    Exit(False);
  if AOperador = 'igual' then
    Result := LValor = LFiltro
  else if AOperador = 'distinto' then
    Result := LValor <> LFiltro
  else if AOperador = 'mayor' then
    Result := LValor > LFiltro
  else if AOperador = 'menor' then
    Result := LValor < LFiltro
  else
    Result := Cumple(AValor, AOperador, AFiltro);
end;

function CumpleFiltro(const AValor: string; const AConsulta: TConsultaCsv): Boolean;
begin
  if AConsulta.FiltroTipo = 'fecha' then
    Result := CumpleFecha(AValor, AConsulta.FiltroOperador, AConsulta.FiltroValor)
  else
    Result := Cumple(AValor, AConsulta.FiltroOperador, AConsulta.FiltroValor);
end;

function Formato(AValor: Double): string;
begin
  Result := FormatFloat('0.####', AValor, TFormatSettings.Invariant);
end;

function Fila2(const A, B: string): TArray<string>;
begin
  SetLength(Result, 2);
  Result[0] := A;
  Result[1] := B;
end;

class function TConsultasCsv.EsquemaJson: string;
begin
  Result := '{"type":"object","properties":{' +
    '"operacion":{"type":"string","enum":["contar","sumar","media","minimo","maximo"]},' +
    '"columna":{"type":"string"},' +
    '"agrupar_por":{"type":"string"},' +
    '"filtro_columna":{"type":"string"},' +
    '"filtro_operador":{"type":"string","enum":["igual","distinto","mayor","menor","contiene"]},' +
    '"filtro_valor":{"type":"string"}},' +
    '"required":["operacion","columna","agrupar_por","filtro_columna","filtro_operador","filtro_valor"]}';
end;

class function TConsultasCsv.Parsear(const AJson: string; const APerfil: TInformePerfil; out AConsulta: TConsultaCsv;
  out AError: string): Boolean;
var
  LObjeto: TJSONObject;
  LValor: TJSONValue;
  LTipo: string;
begin
  AConsulta := Default(TConsultaCsv);
  AError := '';
  Result := False;
  LValor := TJSONObject.ParseJSONValue(AJson);
  try
    if not (LValor is TJSONObject) then
    begin
      AError := Tr('la respuesta del modelo no es un objeto JSON');
      Exit;
    end;
    LObjeto := TJSONObject(LValor);
    AConsulta.Operacion := LowerCase(Texto(LObjeto, 'operacion'));
    if not MatchText(AConsulta.Operacion, ['contar', 'sumar', 'media', 'minimo', 'maximo']) then
    begin
      AError := TrF('operación no válida: «%s»', [AConsulta.Operacion]);
      Exit;
    end;

    if AConsulta.Operacion <> 'contar' then
    begin
      AConsulta.Columna := NombreEnPerfil(APerfil, Texto(LObjeto, 'columna'));
      if AConsulta.Columna = '' then
      begin
        AError := TrF('la columna «%s» no existe', [Texto(LObjeto, 'columna')]);
        Exit;
      end;
      LTipo := TipoDeColumna(APerfil, AConsulta.Columna);
      if LTipo <> 'numérico' then
      begin
        AError := TrF('la columna «%s» no es numérica (%s)', [AConsulta.Columna, LTipo]);
        Exit;
      end;
    end;

    if Texto(LObjeto, 'agrupar_por') <> '' then
    begin
      AConsulta.AgruparPor := NombreEnPerfil(APerfil, Texto(LObjeto, 'agrupar_por'));
      if AConsulta.AgruparPor = '' then
      begin
        AError := TrF('la columna de agrupación «%s» no existe', [Texto(LObjeto, 'agrupar_por')]);
        Exit;
      end;
    end;

    if Texto(LObjeto, 'filtro_columna') <> '' then
    begin
      AConsulta.FiltroColumna := NombreEnPerfil(APerfil, Texto(LObjeto, 'filtro_columna'));
      if AConsulta.FiltroColumna = '' then
      begin
        AError := TrF('la columna del filtro «%s» no existe', [Texto(LObjeto, 'filtro_columna')]);
        Exit;
      end;
      AConsulta.FiltroOperador := LowerCase(Texto(LObjeto, 'filtro_operador'));
      if not MatchText(AConsulta.FiltroOperador, ['igual', 'distinto', 'mayor', 'menor', 'contiene']) then
      begin
        AError := TrF('operador de filtro no válido: «%s»', [AConsulta.FiltroOperador]);
        Exit;
      end;
      AConsulta.FiltroValor := Texto(LObjeto, 'filtro_valor');
      AConsulta.FiltroTipo := TipoDeColumna(APerfil, AConsulta.FiltroColumna);
      if (AConsulta.FiltroTipo = 'fecha') and (TPerfilCsv.FechaIso(AConsulta.FiltroValor) = '') then
      begin
        AError := TrF('el valor del filtro «%s» no es una fecha (usa aaaa-mm-dd o dd/mm/aaaa)', [AConsulta.FiltroValor]);
        Exit;
      end;
    end;
    Result := True;
  finally
    LValor.Free;
  end;
end;

class function TConsultasCsv.Ejecutar(const ACabecera: TArray<string>; const AFilas: TArray<TArray<string>>;
  const AConsulta: TConsultaCsv): TTablaCsv;
type
  TAcumulado = record
    Cantidad: Integer;
    Suma: Double;
    Minimo, Maximo: Double;
    Numeros: Integer;
  end;
var
  LIndiceAgrupar, LIndiceOperar, LIndiceFiltro, LFila, I, LLimite: Integer;
  LAcumulados: TDictionary<string, TAcumulado>;
  LOrden: TList<string>;
  LClave: string;
  LAc: TAcumulado;
  LNumero: Double;
  LFilaDatos: TArray<string>;
  LValorFila: string;
  LResultados: TList<TPair<string, Double>>;
  LFilasSalida: TList<TArray<string>>;
  LCabeceraSalida: string;
  LSinAgrupar: Boolean;

  function Valor(const AFila: TArray<string>; AIndice: Integer): string;
  begin
    if (AIndice >= 0) and (AIndice < Length(AFila)) then
      Result := Trim(AFila[AIndice])
    else
      Result := '';
  end;

  function ValorDe(const AAc: TAcumulado): Double;
  begin
    if AConsulta.Operacion = 'contar' then
      Result := AAc.Cantidad
    else if AConsulta.Operacion = 'sumar' then
      Result := AAc.Suma
    else if AConsulta.Operacion = 'media' then
    begin
      if AAc.Numeros > 0 then
        Result := AAc.Suma / AAc.Numeros
      else
        Result := 0;
    end
    else if AConsulta.Operacion = 'minimo' then
      Result := AAc.Minimo
    else
      Result := AAc.Maximo;
  end;

begin
  Result := Default(TTablaCsv);
  LIndiceAgrupar := IndiceColumna(ACabecera, AConsulta.AgruparPor);
  LIndiceOperar := IndiceColumna(ACabecera, AConsulta.Columna);
  LIndiceFiltro := IndiceColumna(ACabecera, AConsulta.FiltroColumna);
  LSinAgrupar := AConsulta.AgruparPor = '';

  LAcumulados := TDictionary<string, TAcumulado>.Create;
  LOrden := TList<string>.Create;
  try
    // Una pasada: filtra, agrupa y acumula.
    for LFila := 0 to Integer(High(AFilas)) do
    begin
      LFilaDatos := AFilas[LFila];
      if (LIndiceFiltro >= 0) and not CumpleFiltro(Valor(LFilaDatos, LIndiceFiltro), AConsulta) then
        Continue;
      if LSinAgrupar then
        LClave := Tr('todas las filas')
      else
      begin
        LClave := Valor(LFilaDatos, LIndiceAgrupar);
        if LClave = '' then
          LClave := Tr('(vacío)');
      end;
      if not LAcumulados.TryGetValue(LClave, LAc) then
      begin
        LAc := Default(TAcumulado);
        LAc.Minimo := Infinity;
        LAc.Maximo := NegInfinity;
        LOrden.Add(LClave);
      end;
      Inc(LAc.Cantidad);
      if LIndiceOperar >= 0 then
      begin
        LValorFila := Valor(LFilaDatos, LIndiceOperar);
        if EsNumero(LValorFila, LNumero) then
        begin
          LAc.Suma := LAc.Suma + LNumero;
          Inc(LAc.Numeros);
          LAc.Minimo := Min(LAc.Minimo, LNumero);
          LAc.Maximo := Max(LAc.Maximo, LNumero);
        end;
      end;
      LAcumulados.AddOrSetValue(LClave, LAc);
    end;

    // Resultados por grupo, del valor más alto al más bajo.
    LResultados := TList<TPair<string, Double>>.Create;
    try
      for LClave in LOrden do
        LResultados.Add(TPair<string, Double>.Create(LClave, ValorDe(LAcumulados[LClave])));
      LResultados.Sort(TComparer<TPair<string, Double>>.Construct(
        function(const A, B: TPair<string, Double>): Integer
        begin
          if A.Value > B.Value then
            Result := -1
          else if A.Value < B.Value then
            Result := 1
          else
            Result := CompareText(A.Key, B.Key);
        end));

      if AConsulta.Operacion = 'contar' then
        LCabeceraSalida := Tr('cantidad')
      else if AConsulta.Operacion = 'sumar' then
        LCabeceraSalida := TrF('suma de %s', [AConsulta.Columna])
      else if AConsulta.Operacion = 'media' then
        LCabeceraSalida := TrF('media de %s', [AConsulta.Columna])
      else if AConsulta.Operacion = 'minimo' then
        LCabeceraSalida := TrF('mínimo de %s', [AConsulta.Columna])
      else
        LCabeceraSalida := TrF('máximo de %s', [AConsulta.Columna]);

      LLimite := Min(Integer(LResultados.Count), MaximoFilasTabla);
      LFilasSalida := TList<TArray<string>>.Create;
      try
        for I := 0 to LLimite - 1 do
          LFilasSalida.Add(Fila2(LResultados[I].Key, Formato(LResultados[I].Value)));
        SetLength(Result.Filas, LFilasSalida.Count);
        for I := 0 to Integer(LFilasSalida.Count) - 1 do
          Result.Filas[I] := LFilasSalida[I];
      finally
        LFilasSalida.Free;
      end;
      if LSinAgrupar then
        Result.Columnas := Fila2('', LCabeceraSalida)
      else
        Result.Columnas := Fila2(ACabecera[LIndiceAgrupar], LCabeceraSalida);
      Result.Truncada := LResultados.Count > LLimite;
    finally
      LResultados.Free;
    end;
  finally
    LOrden.Free;
    LAcumulados.Free;
  end;
end;

class function TConsultasCsv.Describir(const AConsulta: TConsultaCsv): string;
begin
  if AConsulta.Operacion = 'contar' then
    Result := Tr('número de filas')
  else if AConsulta.Operacion = 'sumar' then
    Result := TrF('suma de %s', [AConsulta.Columna])
  else if AConsulta.Operacion = 'media' then
    Result := TrF('media de %s', [AConsulta.Columna])
  else if AConsulta.Operacion = 'minimo' then
    Result := TrF('mínimo de %s', [AConsulta.Columna])
  else
    Result := TrF('máximo de %s', [AConsulta.Columna]);
  if AConsulta.AgruparPor <> '' then
    Result := TrF('%s, agrupado por %s', [Result, AConsulta.AgruparPor]);
  if AConsulta.FiltroColumna <> '' then
    Result := TrF('%s, con el filtro %s %s «%s»', [Result, AConsulta.FiltroColumna, AConsulta.FiltroOperador,
      AConsulta.FiltroValor]);
end;

class function TConsultasCsv.DescribirPerfil(const APerfil: TInformePerfil): string;
var
  LSb: TStringBuilder;
  LColumna: TColumnaPerfil;
  LFrec: TValorFrecuente;
  LTexto: string;
  LEnFrecuentes: Integer;
begin
  LSb := TStringBuilder.Create;
  try
    LSb.Append('Filas: ' + IntToStr(APerfil.Filas) + '. Columnas (nombre exacto, tipo):' + sLineBreak);
    for LColumna in APerfil.Perfiles do
    begin
      LSb.Append('- ' + LColumna.Nombre + ' (' + LColumna.Tipo + ', ' + IntToStr(LColumna.Distintos) + ' distintos');
      if LColumna.Tipo = 'numérico' then
        LSb.Append(', de ' + Formato(LColumna.Minimo) + ' a ' + Formato(LColumna.Maximo))
      else if LColumna.Tipo = 'fecha' then
        LSb.Append(', de ' + LColumna.FechaMinima + ' a ' + LColumna.FechaMaxima);
      LSb.Append(')');
      if (LColumna.Tipo <> 'numérico') and (LColumna.Tipo <> 'fecha') and (Length(LColumna.MasFrecuentes) > 0) then
      begin
        LTexto := '';
        LEnFrecuentes := 0;
        for LFrec in LColumna.MasFrecuentes do
        begin
          if LEnFrecuentes >= 5 then
            Break;
          if LTexto <> '' then
            LTexto := LTexto + ', ';
          LTexto := LTexto + '«' + LeftStr(LFrec.Valor, 40) + '»';
          Inc(LEnFrecuentes);
        end;
        LSb.Append(': valores frecuentes ' + LTexto);
      end;
      LSb.Append(sLineBreak);
      if LSb.Length > LimiteDescripcion then
        Break;
    end;
    Result := LeftStr(LSb.ToString, LimiteDescripcion);
  finally
    LSb.Free;
  end;
end;

class function TConsultasCsv.TablaComoTexto(const ATabla: TTablaCsv): string;
var
  LSb: TStringBuilder;
  LFila: TArray<string>;
begin
  LSb := TStringBuilder.Create;
  try
    LSb.Append(string.Join(' | ', ATabla.Columnas) + sLineBreak);
    for LFila in ATabla.Filas do
      LSb.Append(string.Join(' | ', LFila) + sLineBreak);
    if ATabla.Truncada then
      LSb.Append('(tabla recortada)' + sLineBreak);
    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

end.
