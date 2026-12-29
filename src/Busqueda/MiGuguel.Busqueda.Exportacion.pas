// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Exportacion;

interface

uses
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Semantica.Interfaces;

const
  /// <summary>Máximo de resultados que se escriben en un fichero exportado.</summary>
  MaximoResultadosExportacion = 200;

/// <summary>
/// Texto para una frase de Markdown: los caracteres con significado se escapan con barra invertida y los
/// saltos de línea pasan a espacio, así el texto se ve tal cual.
/// </summary>
function EscaparMarkdown(const ATexto: string): string;

/// <summary>
/// Texto como código en línea. El delimitador tiene una comilla invertida más que la secuencia más larga del
/// texto, así el código puede contener comillas invertidas. Cadena vacía si el texto está vacío.
/// </summary>
function CodigoEnLinea(const ATexto: string): string;

/// <summary>Bloque de código delimitado por una valla más larga que cualquier secuencia de comillas del texto.</summary>
function BloqueCodigo(const ATexto: string): string;

/// <summary>Markdown de una búsqueda de contenido: cada archivo con sus líneas coincidentes.</summary>
/// <param name="ATotal">Número total de resultados de la búsqueda, si es mayor que la lista. -1 = el de la lista.</param>
function ExportarContenidoMarkdown(const AConsulta: string; const AArchivos: TArray<TArchivoEncontrado>;
  ATotal: Integer = -1): string;

/// <summary>Markdown de una búsqueda de archivos por nombre.</summary>
function ExportarArchivosMarkdown(const AConsulta: string; const AArchivos: TArray<TArchivoEncontrado>;
  ATotal: Integer = -1): string;

/// <summary>Markdown de una búsqueda de carpetas por nombre.</summary>
function ExportarCarpetasMarkdown(const AConsulta: string; const ACarpetas: TArray<TCarpetaEncontrada>;
  ATotal: Integer = -1): string;

/// <summary>Markdown de una búsqueda semántica: cada fragmento con su texto.</summary>
function ExportarSemanticoMarkdown(const AConsulta: string; const AResultados: TArray<TResultadoSemantico>;
  ATotal: Integer = -1): string;

implementation

uses
  System.Math,
  System.StrUtils,
  MiGuguel.Nucleo.Idioma;

/// <summary>Longitud de la secuencia más larga de ACaracter en el texto.</summary>
function SecuenciaMasLarga(const ATexto: string; ACaracter: Char): Integer;
var
  LActual, I: Integer;
begin
  Result := 0;
  LActual := 0;
  for I := 1 to Length(ATexto) do
  begin
    if ATexto[I] = ACaracter then
    begin
      Inc(LActual);
      if LActual > Result then
        Result := LActual;
    end
    else
      LActual := 0;
  end;
end;

/// <summary>El texto con todos los saltos de línea convertidos en espacios.</summary>
function SinSaltos(const ATexto: string): string;
begin
  Result := StringReplace(ATexto, #13#10, ' ', [rfReplaceAll]);
  Result := StringReplace(Result, #13, ' ', [rfReplaceAll]);
  Result := StringReplace(Result, #10, ' ', [rfReplaceAll]);
end;

/// <summary>Añade una línea (con su salto) a la salida.</summary>
procedure Linea(ASalida: TStringBuilder; const ATexto: string = '');
begin
  ASalida.Append(ATexto).Append(sLineBreak);
end;

/// <summary>Total real de la búsqueda: el de la lista, salvo que el llamador indique uno mayor.</summary>
function TotalReal(AEnLista, ATotal: Integer): Integer;
begin
  if ATotal > AEnLista then
    Result := ATotal
  else
    Result := AEnLista;
end;

/// <summary>Cuántos resultados se escriben en el fichero.</summary>
function Exportados(AEnLista: Integer): Integer;
begin
  Result := Min(AEnLista, MaximoResultadosExportacion);
end;

/// <summary>Título, consulta, fecha y, si hay recorte, la nota que lo dice.</summary>
function Cabecera(const AModo, AConsulta: string; AExportados, ATotal: Integer): string;
var
  LSalida: TStringBuilder;
begin
  LSalida := TStringBuilder.Create;
  try
    Linea(LSalida, TrF('# Búsqueda: %s', [CodigoEnLinea(AConsulta)]));
    Linea(LSalida);
    if AExportados = 1 then
      Linea(LSalida, TrF('Exportado el %s · modo %s · %d resultado.', [FormatDateTime('yyyy-mm-dd hh:nn', Now),
        AModo, AExportados]))
    else
      Linea(LSalida, TrF('Exportado el %s · modo %s · %d resultados.', [FormatDateTime('yyyy-mm-dd hh:nn', Now),
        AModo, AExportados]));
    if ATotal > AExportados then
    begin
      Linea(LSalida);
      Linea(LSalida, TrF('Se exportan los primeros %d de %d resultados (límite de exportación: %d).', [AExportados,
        ATotal, MaximoResultadosExportacion]));
    end;
    Linea(LSalida);
    if AExportados = 0 then
      Linea(LSalida, Tr('No hay resultados para esta búsqueda.'));
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

function EscaparMarkdown(const ATexto: string): string;
var
  LTexto: string;
  LSalida: TStringBuilder;
  C: Char;
  I: Integer;
begin
  LTexto := SinSaltos(ATexto);
  LSalida := TStringBuilder.Create;
  try
    for I := 1 to Length(LTexto) do
    begin
      C := LTexto[I];
      if CharInSet(C, ['\', '`', '*', '_', '[', ']', '<', '>', '|', '~', '&']) then
        LSalida.Append('\');
      LSalida.Append(C);
    end;
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

function CodigoEnLinea(const ATexto: string): string;
var
  LTexto, LDelimitador: string;
begin
  LTexto := SinSaltos(ATexto);
  if LTexto = '' then
    Exit('');
  LDelimitador := StringOfChar('`', SecuenciaMasLarga(LTexto, '`') + 1);
  // Con espacios de relleno, el Markdown quita solo ese espacio y el texto sale intacto.
  if CharInSet(LTexto[1], ['`', ' ']) or CharInSet(LTexto[Length(LTexto)], ['`', ' ']) then
    LTexto := ' ' + LTexto + ' ';
  Result := LDelimitador + LTexto + LDelimitador;
end;

function BloqueCodigo(const ATexto: string): string;
var
  LValla, LTexto: string;
begin
  // Ninguna línea del texto puede cerrar el bloque: la valla es más larga que cualquier secuencia de comillas.
  LValla := StringOfChar('`', Max(3, SecuenciaMasLarga(ATexto, '`') + 1));
  LTexto := StringReplace(ATexto, #13#10, #10, [rfReplaceAll]);
  LTexto := StringReplace(LTexto, #13, #10, [rfReplaceAll]);
  LTexto := StringReplace(LTexto, #10, sLineBreak, [rfReplaceAll]);
  Result := LValla + sLineBreak + LTexto + sLineBreak + LValla;
end;

function ExportarContenidoMarkdown(const AConsulta: string; const AArchivos: TArray<TArchivoEncontrado>;
  ATotal: Integer): string;
var
  LSalida: TStringBuilder;
  LArchivo: TArchivoEncontrado;
  LLinea: TLineaEncontrada;
  LLineaTexto: string;
  LCuenta, I: Integer;
begin
  LCuenta := Exportados(Integer(Length(AArchivos)));
  LSalida := TStringBuilder.Create;
  try
    LSalida.Append(Cabecera('contenido', AConsulta, LCuenta, TotalReal(Integer(Length(AArchivos)), ATotal)));
    for I := 0 to LCuenta - 1 do
    begin
      LArchivo := AArchivos[I];
      Linea(LSalida, '## ' + EscaparMarkdown(LArchivo.Nombre));
      Linea(LSalida);
      Linea(LSalida, CodigoEnLinea(LArchivo.Ruta));
      Linea(LSalida);
      for LLinea in LArchivo.Lineas do
      begin
        if LLinea.Contexto <> '' then
          LLineaTexto := TrF('- línea %d (en %s):', [LLinea.Numero, EscaparMarkdown(LLinea.Contexto)])
        else
          LLineaTexto := TrF('- línea %d:', [LLinea.Numero]);
        if LLinea.Texto <> '' then
          LLineaTexto := LLineaTexto + ' ' + CodigoEnLinea(LLinea.Texto);
        Linea(LSalida, LLineaTexto);
      end;
      if LArchivo.TotalLineas > Length(LArchivo.Lineas) then
        Linea(LSalida, TrF('- Coincidencias en este archivo: %d (se muestran %d).', [LArchivo.TotalLineas,
          Integer(Length(LArchivo.Lineas))]));
      Linea(LSalida);
    end;
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

function ExportarArchivosMarkdown(const AConsulta: string; const AArchivos: TArray<TArchivoEncontrado>;
  ATotal: Integer): string;
var
  LSalida: TStringBuilder;
  LArchivo: TArchivoEncontrado;
  LCuenta, I: Integer;
begin
  LCuenta := Exportados(Integer(Length(AArchivos)));
  LSalida := TStringBuilder.Create;
  try
    LSalida.Append(Cabecera('archivos', AConsulta, LCuenta, TotalReal(Integer(Length(AArchivos)), ATotal)));
    for I := 0 to LCuenta - 1 do
    begin
      LArchivo := AArchivos[I];
      Linea(LSalida, '## ' + EscaparMarkdown(LArchivo.Nombre));
      Linea(LSalida);
      Linea(LSalida, CodigoEnLinea(LArchivo.Ruta));
      Linea(LSalida);
      Linea(LSalida, TrF('- Raíz: %s', [EscaparMarkdown(LArchivo.Raiz)]));
      Linea(LSalida, TrF('- Tamaño: %d KB', [(LArchivo.Tamano + 1023) div 1024]));
      Linea(LSalida, TrF('- Modificado: %s', [EscaparMarkdown(LArchivo.FechaModificacion)]));
      Linea(LSalida);
    end;
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

function ExportarCarpetasMarkdown(const AConsulta: string; const ACarpetas: TArray<TCarpetaEncontrada>;
  ATotal: Integer): string;
var
  LSalida: TStringBuilder;
  LCarpeta: TCarpetaEncontrada;
  LCuenta, I: Integer;
begin
  LCuenta := Exportados(Integer(Length(ACarpetas)));
  LSalida := TStringBuilder.Create;
  try
    LSalida.Append(Cabecera('carpetas', AConsulta, LCuenta, TotalReal(Integer(Length(ACarpetas)), ATotal)));
    for I := 0 to LCuenta - 1 do
    begin
      LCarpeta := ACarpetas[I];
      Linea(LSalida, '## ' + EscaparMarkdown(LCarpeta.Nombre));
      Linea(LSalida);
      Linea(LSalida, CodigoEnLinea(LCarpeta.Ruta));
      Linea(LSalida);
      Linea(LSalida, TrF('- Raíz: %s', [EscaparMarkdown(LCarpeta.Raiz)]));
      Linea(LSalida, TrF('- Archivos indexados: %d', [LCarpeta.NumArchivos]));
      Linea(LSalida);
    end;
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

function ExportarSemanticoMarkdown(const AConsulta: string; const AResultados: TArray<TResultadoSemantico>;
  ATotal: Integer): string;
var
  LSalida: TStringBuilder;
  LResultado: TResultadoSemantico;
  LFormato: TFormatSettings;
  LDescripcion: string;
  LCuenta, I: Integer;
begin
  LFormato := TFormatSettings.Create('es-ES');
  LCuenta := Exportados(Integer(Length(AResultados)));
  LSalida := TStringBuilder.Create;
  try
    LSalida.Append(Cabecera('semántica', AConsulta, LCuenta, TotalReal(Integer(Length(AResultados)), ATotal)));
    for I := 0 to LCuenta - 1 do
    begin
      LResultado := AResultados[I];
      Linea(LSalida, '## ' + EscaparMarkdown(ExtractFileName(LResultado.Ruta)));
      Linea(LSalida);
      Linea(LSalida, CodigoEnLinea(LResultado.Ruta));
      Linea(LSalida);
      if LResultado.Simbolo <> '' then
        LDescripcion := TrF('Líneas %d–%d (en %s)', [LResultado.LineaInicio, LResultado.LineaFin,
          EscaparMarkdown(LResultado.Simbolo)])
      else
        LDescripcion := TrF('Líneas %d–%d', [LResultado.LineaInicio, LResultado.LineaFin]);
      Linea(LSalida, TrF('- %s · similitud %s', [LDescripcion, FormatFloat('0.00', LResultado.Similitud,
        LFormato)]));
      Linea(LSalida);
      if LResultado.Texto <> '' then
      begin
        Linea(LSalida, BloqueCodigo(LResultado.Texto));
        Linea(LSalida);
      end;
    end;
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

end.
