// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Bom;

interface

uses
  System.SysUtils;

type
  /// <summary>Codificación a la que se pasa un .pas al corregirlo.</summary>
  TModoBom = (mbUtf8Bom, mbAnsi);

  /// <summary>Un .pas con acentos que no está en la codificación que Delphi necesita.</summary>
  TEstadoBom = record
    Ruta: string;
    /// <summary>«UTF-8 sin BOM» o «ANSI (Windows-1252)».</summary>
    Estado: string;
  end;

  /// <summary>Resultado de corregir un archivo: corregido, o omitido con el motivo.</summary>
  TResultadoBom = record
    Ruta: string;
    Corregido: Boolean;
    Motivo: string;
  end;

  /// <summary>
  /// Archivos .pas con acentos (o ñ) que Delphi lee mal: sin BOM UTF-8, Delphi los toma como ANSI y los textos salen
  /// rotos. Revisar solo lee. Corregir escribe: antes copia cada original a la carpeta de copias, y solo toca los
  /// archivos que puede pasar a la codificación pedida sin perder caracteres.
  /// </summary>
  TBomArchivos = class sealed
  public const
    MaxArchivos = 500;
  public
    /// <summary>Rutas de los .pas indexados de un trabajo.</summary>
    class function DelTrabajo(ATrabajoId: Integer): TArray<string>; static;
    /// <summary>Solo los que tienen acentos y no se leen bien: UTF-8 sin BOM o ANSI.</summary>
    class function Revisar(const ARutas: TArray<string>): TArray<TEstadoBom>; static;
    /// <summary>ACopias: carpeta donde guardar el original de cada archivo antes de tocarlo.</summary>
    class function Corregir(const ARutas: TArray<string>; AModo: TModoBom; const ACopias: string): TArray<TResultadoBom>; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.Generics.Collections,
  System.Hash,
  System.IOUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Indexador.Codificacion,
  MiGuguel.Nucleo.RutaLarga;

/// <summary>True si hay algún byte fuera de ASCII (acentos, ñ, símbolos).</summary>
function HayNoAscii(const ABytes: TBytes): Boolean;
var
  LByte: Byte;
begin
  Result := False;
  for LByte in ABytes do
    if LByte > 127 then
      Exit(True);
end;

/// <summary>True si el archivo empieza por el BOM UTF-8 (EF BB BF).</summary>
function TieneBom(const ABytes: TBytes): Boolean;
begin
  Result := (Length(ABytes) >= 3) and (ABytes[0] = $EF) and (ABytes[1] = $BB) and (ABytes[2] = $BF);
end;

/// <summary>Nombre seguro para la copia: la ruta completa con separadores cambiados, para no mezclar archivos iguales.</summary>
/// <summary>
/// Nombre de la copia de un original: su nombre con un resumen de su ruta (Calculo.1a2b3c4d.pas). La ruta entera aplanada
/// pasaba de 260 caracteres dentro de datos\copias-bom\<fecha>\ con trabajos algo hondos, y la copia fallaba.
/// De dónde viene cada copia lo dice originales.txt, en la misma carpeta.
/// </summary>
function NombreCopia(const ARuta: string): string;
begin
  Result := TPath.GetFileNameWithoutExtension(ARuta) + '.' + LowerCase(THashFNV1a32.GetHashString(LowerCase(ARuta))) +
    TPath.GetExtension(ARuta);
end;

class function TBomArchivos.DelTrabajo(ATrabajoId: Integer): TArray<string>;
var
  LConsulta: TFDQuery;
  LLista: TList<string>;
begin
  LLista := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      // Sin vendor\: es código de terceros y arreglarle el BOM sería modificar una copia ajena.
      LConsulta.Open('SELECT ruta FROM archivos WHERE trabajo_id = ? AND LOWER(extension) = ''pas'' ' +
        'AND ruta_minusculas NOT LIKE ''%\vendor\%'' ORDER BY ruta', [ATrabajoId]);
      while not LConsulta.Eof do
      begin
        LLista.Add(LConsulta.Fields[0].AsString);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TBomArchivos.Revisar(const ARutas: TArray<string>): TArray<TEstadoBom>;
var
  LLista: TList<TEstadoBom>;
  LRuta, LTexto: string;
  LBytes: TBytes;
  LEstado: TEstadoBom;
  LCodificacion: TCodificacion;
begin
  LLista := TList<TEstadoBom>.Create;
  try
    for LRuta in ARutas do
    begin
      LBytes := TFile.ReadAllBytes(LRuta);
      if TieneBom(LBytes) or (not HayNoAscii(LBytes)) then
        Continue;
      LCodificacion := TDetectorCodificacion.Detectar(LBytes, LTexto);
      LEstado := Default(TEstadoBom);
      LEstado.Ruta := LRuta;
      case LCodificacion of
        cdUtf8: LEstado.Estado := 'UTF-8 sin BOM';
        cdAnsi: LEstado.Estado := 'ANSI (Windows-1252)';
      else
        Continue; // UTF-16 y binarios no entran en esta revisión.
      end;
      LLista.Add(LEstado);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TBomArchivos.Corregir(const ARutas: TArray<string>; AModo: TModoBom; const ACopias: string): TArray<TResultadoBom>;
var
  LLista: TList<TResultadoBom>;
  LRuta, LTexto, LCopia: string;
  LBytes, LNuevos, LCodificados: TBytes;
  LResultado: TResultadoBom;
  LCodificacion: TCodificacion;
  LCodec: TEncoding;
begin
  LLista := TList<TResultadoBom>.Create;
  try
    for LRuta in ARutas do
    begin
      LResultado := Default(TResultadoBom);
      LResultado.Ruta := LRuta;
      LBytes := TFile.ReadAllBytes(LRuta);
      LCodificacion := TDetectorCodificacion.Detectar(LBytes, LTexto);

      if LCodificacion in [cdUtf16Le, cdUtf16Be, cdBinario] then
        LResultado.Motivo := Tr('codificación no tratada (UTF-16 o binario)')
      else if not HayNoAscii(LBytes) then
        LResultado.Motivo := Tr('solo ASCII: no hace falta cambiarlo')
      else if AModo = mbUtf8Bom then
      begin
        if LCodificacion = cdUtf8Bom then
          LResultado.Motivo := Tr('ya tiene BOM')
        else
          LNuevos := TEncoding.UTF8.GetPreamble + TEncoding.UTF8.GetBytes(LTexto);
      end
      else
      begin
        // ANSI: solo si el texto cabe entero en Windows-1252. Si no, se deja como está y se dice por qué.
        if LCodificacion = cdAnsi then
          LResultado.Motivo := 'ya es ANSI'
        else
        begin
          LCodec := TEncoding.GetEncoding(1252);
          try
            LCodificados := LCodec.GetBytes(LTexto);
            if LCodec.GetString(LCodificados) <> LTexto then
              LResultado.Motivo := Tr('hay caracteres que ANSI no tiene: se queda en UTF-8')
            else
              LNuevos := LCodificados;
          finally
            LCodec.Free;
          end;
        end;
      end;

      if LResultado.Motivo = '' then
        // Copia del original antes de escribir. Si no se puede copiar, no se toca el archivo. Un archivo que falla no
        // para a los demás: queda omitido con el motivo.
        try
          TDirectory.CreateDirectory(ACopias);
          LCopia := TPath.Combine(ACopias, NombreCopia(LRuta));
          TRutaLarga.Copiar(LRuta, LCopia, True);
          TFile.AppendAllText(TPath.Combine(ACopias, 'originales.txt'), ExtractFileName(LCopia) + #9 + LRuta + sLineBreak,
            TEncoding.UTF8);
          TFile.WriteAllBytes(LRuta, LNuevos);
          LResultado.Corregido := True;
        except
          on E: Exception do
            LResultado.Motivo := TrF('no se pudo copiar o escribir: %s', [E.Message]);
        end;
      LLista.Add(LResultado);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

end.
