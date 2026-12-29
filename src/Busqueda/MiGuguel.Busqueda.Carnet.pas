// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Carnet;

interface

type
  /// <summary>
  /// Carnet visual de un proyecto en Markdown: tamaño, edad del código, los archivos más antiguos, los más discutidos
  /// (decisiones) y quién decide más. Es una vista para presentar el proyecto, no un análisis de calidad.
  /// </summary>
  TCarnet = class sealed
  public const
    MaxRanking = 5;
  public
    class function Construir(ATrabajoId: Integer; const ANombre, ARaiz: string): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.SysUtils,
  Data.DB,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Decisiones,
  MiGuguel.Nucleo.Idioma;

const
  /// <summary>Deja fuera la copia de terceros (vendor\): no es el proyecto y desvirtuaba los totales y los más antiguos.</summary>
  SinVendor = ' AND ruta_minusculas NOT LIKE ''%\vendor\%''';

type
  TConteo = record
    Clave: string;
    Veces: Integer;
  end;

/// <summary>Fecha yyyy-mm-dd hh:nn:ss leída campo a campo (sin depender de la configuración regional). 0 si no es válida.</summary>
function FechaIso(const ATexto: string): TDateTime;
var
  LAnio, LMes, LDia: Integer;
begin
  Result := 0;
  if Length(ATexto) < 10 then
    Exit;
  LAnio := StrToIntDef(Copy(ATexto, 1, 4), 0);
  LMes := StrToIntDef(Copy(ATexto, 6, 2), 0);
  LDia := StrToIntDef(Copy(ATexto, 9, 2), 0);
  if (LAnio < 1900) or (LMes < 1) or (LMes > 12) or (LDia < 1) or (LDia > 31) then
    Exit;
  try
    Result := EncodeDate(Word(LAnio), Word(LMes), Word(LDia));
  except
    Result := 0;
  end;
end;

/// <summary>Los primeros de una lista de conteos, de mayor a menor.</summary>
function Ranking(ACuentas: TDictionary<string, Integer>): TArray<TConteo>;
var
  LLista: TList<TConteo>;
  LPar: TPair<string, Integer>;
  LConteo: TConteo;
begin
  LLista := TList<TConteo>.Create;
  try
    for LPar in ACuentas do
    begin
      LConteo.Clave := LPar.Key;
      LConteo.Veces := LPar.Value;
      LLista.Add(LConteo);
    end;
    LLista.Sort(TComparer<TConteo>.Construct(
      function(const A, B: TConteo): Integer
      begin
        Result := B.Veces - A.Veces;
        if Result = 0 then
          Result := CompareText(A.Clave, B.Clave);
      end));
    if LLista.Count > TCarnet.MaxRanking then
      LLista.Count := TCarnet.MaxRanking;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TCarnet.Construir(ATrabajoId: Integer; const ANombre, ARaiz: string): string;
var
  LResumen, LAntiguos: TFDQuery;
  LTexto: TStringBuilder;
  LPrimera, LUltima: string;
  LCantidad: Integer;
  LTamano: Int64;
  LCuentaArchivos: TDictionary<string, Integer>;
  LCuentaAutores: TDictionary<string, Integer>;
  LDecisiones: TArray<TDecision>;
  LDecision: TDecision;
  LRanking: TArray<TConteo>;
  LConteo: TConteo;
  LFechaPrimera: TDateTime;
  LCantidadPy: Integer;
  LPython: TFDQuery;
begin
  LTexto := TStringBuilder.Create;
  // Una consulta, un TFDQuery: reutilizar uno para consultas distintas dejó la lista de campos vacía.
  LResumen := TFDQuery.Create(nil);
  LAntiguos := TFDQuery.Create(nil);
  LCuentaArchivos := TDictionary<string, Integer>.Create;
  LCuentaAutores := TDictionary<string, Integer>.Create;
  try
    TFabricaConexiones.BloquearLectura;
    try
      LResumen.Connection := TFabricaConexiones.Conexion;
      LResumen.Open('SELECT COUNT(*), COALESCE(SUM(tamano), 0), MIN(fecha_modificacion), MAX(fecha_modificacion) ' +
        'FROM archivos WHERE trabajo_id = ? AND LOWER(extension) = ''pas''' + SinVendor, [ATrabajoId]);
      LCantidad := Integer(LResumen.Fields[0].AsLargeInt);
      LTamano := LResumen.Fields[1].AsLargeInt;
      LPrimera := LResumen.Fields[2].AsString;
      LUltima := LResumen.Fields[3].AsString;
      LResumen.Close;
      // Otra consulta, otro TFDQuery: reutilizar LResumen dejó la lista de campos vacía.
      LPython := TFDQuery.Create(nil);
      try
        LPython.Connection := TFabricaConexiones.Conexion;
        LPython.Open('SELECT COUNT(*), COALESCE(SUM(tamano), 0) FROM archivos WHERE trabajo_id = ? ' +
          'AND LOWER(extension) IN (''py'', ''pyw'')' + SinVendor, [ATrabajoId]);
        LCantidadPy := Integer(LPython.Fields[0].AsLargeInt);
        // El tamaño del carnet suma también los módulos Python: si no, un trabajo de Python salía con 0,0 MB.
        LTamano := LTamano + LPython.Fields[1].AsLargeInt;
      finally
        LPython.Free;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;

    LTexto.AppendLine(TrF('# Carnet: %s', [ANombre]));
    LTexto.AppendLine;
    // La línea de Pascal sale si hay unidades, o si tampoco hay módulos Python (un proyecto vacío sigue mostrando «0»).
    if (LCantidad > 0) or (LCantidadPy = 0) then
      LTexto.AppendLine(TrF('- Unidades Pascal: %d', [LCantidad]));
    if LCantidadPy > 0 then
      LTexto.AppendLine(TrF('- Módulos Python: %d', [LCantidadPy]));
    LTexto.AppendLine(TrF('- Tamaño: %s MB', [FormatFloat('0.0', LTamano / (1024 * 1024))]));
    LFechaPrimera := FechaIso(LPrimera);
    if LFechaPrimera > 0 then
      LTexto.AppendLine(TrF('- Código más antiguo: %s (%d días)', [FormatDateTime('yyyy-mm-dd', LFechaPrimera),
        Trunc(Now - LFechaPrimera)]));
    if LUltima <> '' then
      LTexto.AppendLine(TrF('- Última modificación: %s', [Copy(LUltima, 1, 10)]));
    LTexto.AppendLine;

    // Los archivos más antiguos, que suelen ser los que nadie ha tocado en años. Otra consulta, otro TFDQuery.
    TFabricaConexiones.BloquearLectura;
    try
      LAntiguos.Connection := TFabricaConexiones.Conexion;
      LAntiguos.Open('SELECT ruta, fecha_modificacion FROM archivos WHERE trabajo_id = ? AND LOWER(extension) IN (''pas'', ''py'', ''pyw'')' +
        SinVendor + ' ORDER BY fecha_modificacion LIMIT ' + IntToStr(MaxRanking), [ATrabajoId]);
      LTexto.AppendLine(Tr('## Los más antiguos'));
      if LAntiguos.IsEmpty then
        LTexto.AppendLine(Tr('- Ninguna unidad indexada todavía.'));
      while not LAntiguos.Eof do
      begin
        LTexto.Append('- ').Append(Copy(LAntiguos.Fields[1].AsString, 1, 10)).Append(' · ')
          .AppendLine(LAntiguos.Fields[0].AsString);
        LAntiguos.Next;
      end;
      LAntiguos.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    LTexto.AppendLine;

    // Lo más discutido y quién decide más, a partir de las decisiones del proyecto.
    LDecisiones := TDecisiones.DeRaiz(ARaiz, 500);
    for LDecision in LDecisiones do
    begin
      if LCuentaArchivos.ContainsKey(LDecision.Ruta) then
        LCuentaArchivos[LDecision.Ruta] := LCuentaArchivos[LDecision.Ruta] + 1
      else
        LCuentaArchivos.Add(LDecision.Ruta, 1);
      if LDecision.Autor <> '' then
      begin
        if LCuentaAutores.ContainsKey(LDecision.Autor) then
          LCuentaAutores[LDecision.Autor] := LCuentaAutores[LDecision.Autor] + 1
        else
          LCuentaAutores.Add(LDecision.Autor, 1);
      end;
    end;

    LTexto.AppendLine(Tr('## Lo más discutido'));
    LRanking := Ranking(LCuentaArchivos);
    if Length(LRanking) = 0 then
      LTexto.AppendLine(Tr('- Ninguna decisión registrada todavía.'))
    else
      for LConteo in LRanking do
        LTexto.AppendLine(TrF('- %d decisiones · %s', [LConteo.Veces, LConteo.Clave]));
    LTexto.AppendLine;

    LTexto.AppendLine(Tr('## Quién decide más'));
    LRanking := Ranking(LCuentaAutores);
    if Length(LRanking) = 0 then
      LTexto.AppendLine(Tr('- Nadie ha firmado una decisión todavía.'))
    else
      for LConteo in LRanking do
        LTexto.AppendLine(TrF('- %s: %d decisiones', [LConteo.Clave, LConteo.Veces]));

    Result := LTexto.ToString;
  finally
    LCuentaAutores.Free;
    LCuentaArchivos.Free;
    LAntiguos.Free;
    LResumen.Free;
    LTexto.Free;
  end;
end;

end.