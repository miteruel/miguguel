// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Etiquetas;

interface

type
  TEtiquetasArchivo = record
    Ruta: string;
    /// <summary>Tecnologías del archivo separadas por coma, en orden alfabético. Vacío si no usa ninguna conocida.</summary>
    Etiquetas: string;
  end;

  /// <summary>
  /// Etiqueta cada archivo con las tecnologías de las unidades que usa (VCL, FireDAC, WebBroker...), según el nombre
  /// de la unidad. Es una tabla de prefijos: las unidades no reconocidas no añaden etiqueta.
  /// </summary>
  TEtiquetas = class sealed
  public const
    MaxArchivos = 400;
  public
    /// <summary>Etiqueta de una unidad usada (System.Classes → vacío; Vcl.Forms → VCL), o vacío si no se reconoce.</summary>
    class function Etiqueta(const AUnidad: string): string; static;
    class function DeTrabajo(ATrabajoId: Integer; const AFiltro: string): TArray<TEtiquetasArchivo>; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.StrUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

const
  // Prefijo del nombre de la unidad → etiqueta. El orden no importa: se mira si el nombre empieza por el prefijo.
  Prefijos: array[0..14] of record
    Prefijo: string;
    Etiqueta: string;
  end = (
    (Prefijo: 'Vcl.'; Etiqueta: 'VCL'),
    (Prefijo: 'FireDAC.'; Etiqueta: 'FireDAC'),
    (Prefijo: 'Web.'; Etiqueta: 'WebBroker'),
    (Prefijo: 'Winapi.'; Etiqueta: 'WinAPI'),
    (Prefijo: 'Data.'; Etiqueta: 'Datos'),
    (Prefijo: 'System.Net.'; Etiqueta: 'Red'),
    (Prefijo: 'System.JSON'; Etiqueta: 'JSON'),
    (Prefijo: 'System.Json'; Etiqueta: 'JSON'),
    (Prefijo: 'REST.'; Etiqueta: 'REST'),
    (Prefijo: 'DUnitX.'; Etiqueta: 'Pruebas'),
    (Prefijo: 'FMX.'; Etiqueta: 'FMX'),
    (Prefijo: 'Datasnap.'; Etiqueta: 'DataSnap'),
    (Prefijo: 'Xml.'; Etiqueta: 'XML'),
    (Prefijo: 'System.Threading'; Etiqueta: 'Hilos'),
    (Prefijo: 'System.Win.'; Etiqueta: 'WinAPI'));

class function TEtiquetas.Etiqueta(const AUnidad: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := Low(Prefijos) to High(Prefijos) do
    if StartsText(Prefijos[I].Prefijo, AUnidad) then
      Exit(Prefijos[I].Etiqueta);
end;

class function TEtiquetas.DeTrabajo(ATrabajoId: Integer; const AFiltro: string): TArray<TEtiquetasArchivo>;
var
  LConsulta: TFDQuery;
  LPorArchivo: TDictionary<string, TList<string>>;
  LLista: TList<TEtiquetasArchivo>;
  LRegistro: TEtiquetasArchivo;
  LEtiqueta, LRuta: string;
  LTags: TList<string>;
  LClave: string;
  LEtiquetasUnidad: string;
  LDistintas: TList<string>;
begin
  LPorArchivo := TDictionary<string, TList<string>>.Create;
  LLista := TList<TEtiquetasArchivo>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT a.ruta, d.nombre FROM dependencias d JOIN archivos a ON a.id = d.archivo_id ' +
        'WHERE a.trabajo_id = ? AND LOWER(a.extension) = ''pas'' LIMIT 500000', [ATrabajoId]);
      while not LConsulta.Eof do
      begin
        LRuta := LConsulta.Fields[0].AsString;
        LEtiquetasUnidad := Etiqueta(LConsulta.Fields[1].AsString);
        if not LPorArchivo.TryGetValue(LRuta, LTags) then
        begin
          LTags := TList<string>.Create;
          LPorArchivo.Add(LRuta, LTags);
        end;
        if (LEtiquetasUnidad <> '') and not LTags.Contains(LEtiquetasUnidad) then
          LTags.Add(LEtiquetasUnidad);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.Desbloquear;
    end;

    for LClave in LPorArchivo.Keys do
    begin
      LTags := LPorArchivo[LClave];
      LDistintas := TList<string>.Create;
      try
        for LEtiqueta in LTags do
          LDistintas.Add(LEtiqueta);
        LDistintas.Sort;
        LEtiquetasUnidad := string.Join(', ', LDistintas.ToArray);
      finally
        LDistintas.Free;
      end;
      if (AFiltro = '') or ContainsText(LEtiquetasUnidad, AFiltro) then
      begin
        LRegistro.Ruta := LClave;
        LRegistro.Etiquetas := LEtiquetasUnidad;
        LLista.Add(LRegistro);
      end;
      if LLista.Count >= MaxArchivos then
        Break;
    end;
    LLista.Sort(TComparer<TEtiquetasArchivo>.Construct(
      function(const A, B: TEtiquetasArchivo): Integer
      begin
        Result := CompareText(A.Ruta, B.Ruta);
      end));
    Result := LLista.ToArray;
  finally
    for LClave in LPorArchivo.Keys do
      LPorArchivo[LClave].Free;
    LLista.Free;
    LPorArchivo.Free;
    LConsulta.Free;
  end;
end;

end.
