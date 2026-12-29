// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Estructura;

// Tipos de archivo de una carpeta por la estructura de sus datos: los CSV y TSV se agrupan por sus columnas, aunque
// los nombres no digan nada. Solo lee el disco; no cambia ningún archivo.

interface

uses
  System.SysUtils,
  MiGuguel.Estructuras.Cabeceras;

type
  /// <summary>Un archivo que no se pudo agrupar, con el motivo.</summary>
  TFalloEstructura = record
    Ruta: string;
    Motivo: string;
  end;

  /// <summary>Resultado del análisis: los grupos de archivos con la misma estructura y los que no se pudieron leer.</summary>
  TInformeEstructura = record
    Total: Integer;
    Grupos: TArray<TGrupoEstructura>;
    Fallos: TArray<TFalloEstructura>;
  end;

  TEstructuras = class sealed
  public const
    /// <summary>Parecido por defecto: el 70 % de las columnas tiene que coincidir para contar como la misma estructura.</summary>
    UmbralPorDefecto = 0.7;
  public
    /// <summary>Rutas de los CSV, TSV y XLSX indexados de un trabajo, por nombre de ruta.</summary>
    class function DelTrabajo(ATrabajoId: Integer): TArray<string>; static;
    /// <summary>Solo los CSV, TSV y XLSX de la lista, en su orden. Los XLS quedan fuera.</summary>
    class function Filtrar(const ARutas: TArray<string>): TArray<string>; static;
    /// <summary>
    /// Lee la cabecera de cada archivo y los agrupa por estructura. Un archivo que no se puede leer, o que no tiene
    /// cabecera, va a Fallos: no detiene el análisis.
    /// </summary>
    class function Analizar(const ARutas: TArray<string>; AUmbral: Double): TInformeEstructura; static;
    /// <summary>Texto del informe: grupos del más grande al más pequeño, con sus columnas y algunos nombres.</summary>
    class function Texto(const AInforme: TInformeEstructura): string; static;
  end;

implementation

uses
  System.Classes,
  System.Generics.Collections,
  System.Math,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

const
  // Cuántos nombres de archivo se listan por grupo en el texto; el resto se resume.
  NombresPorGrupo = 5;

class function TEstructuras.DelTrabajo(ATrabajoId: Integer): TArray<string>;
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
      LConsulta.Open('SELECT ruta FROM archivos WHERE trabajo_id = ? AND LOWER(extension) IN (''csv'', ''tsv'', ''xlsx'') ' +
        'ORDER BY ruta', [ATrabajoId]);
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

class function TEstructuras.Filtrar(const ARutas: TArray<string>): TArray<string>;
var
  LLista: TList<string>;
  LRuta, LExtension: string;
begin
  LLista := TList<string>.Create;
  try
    for LRuta in ARutas do
    begin
      LExtension := LowerCase(ExtractFileExt(LRuta));
      if (LExtension = '.csv') or (LExtension = '.tsv') or (LExtension = '.xlsx') then
        LLista.Add(LRuta);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TEstructuras.Analizar(const ARutas: TArray<string>; AUmbral: Double): TInformeEstructura;
var
  LCandidatos: TArray<string>;
  LValidas: TList<string>;
  LColumnas: TList<TArray<string>>;
  LFallos: TList<TFalloEstructura>;
  LFallo: TFalloEstructura;
  LRuta, LMotivo: string;
  LCols: TArray<string>;
begin
  LCandidatos := Filtrar(ARutas);
  LValidas := TList<string>.Create;
  LColumnas := TList<TArray<string>>.Create;
  LFallos := TList<TFalloEstructura>.Create;
  try
    for LRuta in LCandidatos do
    begin
      LMotivo := '';
      LCols := nil;
      try
        LCols := TCabeceras.ColumnasDeArchivo(LRuta);
      except
        on E: Exception do
          LMotivo := E.Message;
      end;
      if (LMotivo = '') and (Length(LCols) = 0) then
        LMotivo := 'sin cabecera';

      if LMotivo <> '' then
      begin
        LFallo.Ruta := LRuta;
        LFallo.Motivo := LMotivo;
        LFallos.Add(LFallo);
      end
      else
      begin
        LValidas.Add(LRuta);
        LColumnas.Add(LCols);
      end;
    end;

    Result.Total := Integer(Length(LCandidatos));
    Result.Grupos := TCabeceras.AgruparPorEstructura(LValidas.ToArray, LColumnas.ToArray, AUmbral);
    Result.Fallos := LFallos.ToArray;
  finally
    LFallos.Free;
    LColumnas.Free;
    LValidas.Free;
  end;
end;

class function TEstructuras.Texto(const AInforme: TInformeEstructura): string;
var
  LTexto: TStringBuilder;
  LGrupo: TGrupoEstructura;
  I, J: Integer;
begin
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(Format('%d archivo(s) CSV, TSV o XLSX: %d estructura(s) distinta(s), %d sin leer.',
      [AInforme.Total, Length(AInforme.Grupos), Length(AInforme.Fallos)]));
    for I := 0 to Integer(High(AInforme.Grupos)) do
    begin
      LGrupo := AInforme.Grupos[I];
      LTexto.AppendLine('');
      LTexto.AppendLine(Format('Estructura %d: %d archivo(s). Columnas: %s', [I + 1, Length(LGrupo.Archivos),
        string.Join(';', LGrupo.Columnas)]));
      for J := 0 to Min(Integer(High(LGrupo.Archivos)), NombresPorGrupo - 1) do
        LTexto.AppendLine('  - ' + ExtractFileName(LGrupo.Archivos[J]));
      if Length(LGrupo.Archivos) > NombresPorGrupo then
        LTexto.AppendLine(Format('  … y %d más', [Length(LGrupo.Archivos) - NombresPorGrupo]));
    end;
    if Length(AInforme.Fallos) > 0 then
    begin
      LTexto.AppendLine('');
      LTexto.AppendLine('Sin leer:');
      for I := 0 to Integer(High(AInforme.Fallos)) do
        LTexto.AppendLine('  - ' + ExtractFileName(AInforme.Fallos[I].Ruta) + ': ' + AInforme.Fallos[I].Motivo);
    end;
    Result := LTexto.ToString;
  finally
    LTexto.Free;
  end;
end;

end.
