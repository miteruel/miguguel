// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.CodificacionDe;

interface

uses
  System.SysUtils,
  System.Generics.Collections;

type
  /// <summary>Qué le pasa a un archivo con su codificación para el compilador de Delphi.</summary>
  TProblemaCodificacion = (pcNinguno, pcBomConAnsi, pcUtf8SinBom, pcAnsiSinBom, pcIlegible);

  /// <summary>Un archivo que no tiene la codificación que pide la regla del proyecto (UTF-8 con BOM o solo ASCII).</summary>
  TArchivoCodificacion = record
    Ruta: string;
    Problema: TProblemaCodificacion;
  end;

  /// <summary>
  /// Detecta los archivos de un trabajo cuya codificación hace que Delphi lea mal los acentos. La regla del proyecto
  /// es UTF-8 con BOM (AGENTS.md). Solo mira los bytes: el indexador ya guarda la codificación final, pero no conserva
  /// que un BOM UTF-8 venga seguido de bytes ANSI.
  /// </summary>
  TCodificacionDe = class sealed
  public
    /// <summary>Clasifica los bytes de un archivo. Sin bytes altos (solo ASCII) o UTF-16 con BOM: pcNinguno.</summary>
    class function Clasificar(const ABytes: TBytes): TProblemaCodificacion; static;
    /// <summary>Texto corto para la salida de la herramienta.</summary>
    class function Nombre(AProblema: TProblemaCodificacion): string; static;
    /// <summary>
    /// Revisa los .pas, .dpr, .dpk e .inc del trabajo. ATotal recibe cuántos archivos se han mirado; el resultado solo
    /// trae los que tienen problema. Lee los archivos fuera del cerrojo de lectura.
    /// </summary>
    class function Revisar(ATrabajoId: Integer; out ATotal: Integer): TArray<TArchivoCodificacion>; static;
  end;

implementation

uses
  System.IOUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Indexador.Codificacion;

class function TCodificacionDe.Clasificar(const ABytes: TBytes): TProblemaCodificacion;
var
  N, I: Integer;
  HayAlto: Boolean;
  LResto: TBytes;
begin
  N := Integer(Length(ABytes));
  // UTF-16 con BOM: Delphi lo reconoce por su cuenta.
  if (N >= 2) and (((ABytes[0] = $FF) and (ABytes[1] = $FE)) or ((ABytes[0] = $FE) and (ABytes[1] = $FF))) then
    Exit(pcNinguno);
  HayAlto := False;
  for I := 0 to N - 1 do
    if ABytes[I] >= $80 then
    begin
      HayAlto := True;
      Break;
    end;
  if not HayAlto then
    Exit(pcNinguno);

  if (N >= 3) and (ABytes[0] = $EF) and (ABytes[1] = $BB) and (ABytes[2] = $BF) then
  begin
    LResto := Copy(ABytes, 3, N - 3);
    if TDetectorCodificacion.EsUtf8Valido(LResto) then
      Exit(pcNinguno);
    Exit(pcBomConAnsi);
  end;
  if TDetectorCodificacion.EsUtf8Valido(ABytes) then
    Exit(pcUtf8SinBom);
  Result := pcAnsiSinBom;
end;

class function TCodificacionDe.Nombre(AProblema: TProblemaCodificacion): string;
begin
  case AProblema of
    pcBomConAnsi: Result := 'BOM UTF-8 pero bytes ANSI: mezclado, los acentos salen rotos';
    pcUtf8SinBom: Result := 'UTF-8 sin BOM: Delphi lo lee como ANSI';
    pcAnsiSinBom: Result := 'ANSI sin BOM: la regla del proyecto pide UTF-8 con BOM';
    pcIlegible: Result := 'no se puede leer';
  else
    Result := 'correcto';
  end;
end;

class function TCodificacionDe.Revisar(ATrabajoId: Integer; out ATotal: Integer): TArray<TArchivoCodificacion>;
var
  LConsulta: TFDQuery;
  LRutas: TList<string>;
  LLista: TList<TArchivoCodificacion>;
  LRuta: string;
  LItem: TArchivoCodificacion;
begin
  LRutas := TList<string>.Create;
  LLista := TList<TArchivoCodificacion>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT ruta FROM archivos WHERE trabajo_id = ? AND extension IN (''pas'', ''dpr'', ''dpk'', ''inc'') ' +
        'ORDER BY ruta_minusculas', [ATrabajoId]);
      while not LConsulta.Eof do
      begin
        LRutas.Add(LConsulta.Fields[0].AsString);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;

    // Fuera del cerrojo: leer archivos puede tardar.
    for LRuta in LRutas do
    begin
      LItem.Ruta := LRuta;
      LItem.Problema := pcNinguno;
      try
        LItem.Problema := Clasificar(TFile.ReadAllBytes(LRuta));
      except
        on Exception do
          LItem.Problema := pcIlegible;
      end;
      if LItem.Problema <> pcNinguno then
        LLista.Add(LItem);
    end;
    ATotal := Integer(LRutas.Count);
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
    LRutas.Free;
  end;
end;

end.
