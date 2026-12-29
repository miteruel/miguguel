// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.TablasSql;

interface

type
  /// <summary>Una tabla nombrada en una línea de código, y si la línea la lee o la escribe.</summary>
  TAccesoTabla = record
    Tabla: string;
    Escribe: Boolean;
  end;

  /// <summary>Resumen de una tabla: cuántas lecturas y escrituras hay en el código y algunos sitios donde ocurren.</summary>
  TResumenTabla = record
    Tabla: string;
    Lecturas: Integer;
    Escrituras: Integer;
    Lugares: string;
  end;

  /// <summary>
  /// Mapa de tablas SQL: qué tablas nombra el código Pascal (en las cadenas SQL de FireDAC) y qué partes las leen o las
  /// escriben. Detecta los nombres a partir del texto de las consultas, así que sirve para cualquier proyecto. Los
  /// nombres dinámicos (armados en tiempo de ejecución) no se ven.
  /// </summary>
  TTablasSql = class sealed
  public const
    MaxResumen = 60;
    MaxLugares = 4;
  public
    class function Accesos(const ALinea: string): TArray<TAccesoTabla>; static;
    class function Resumen(ATrabajoId: Integer): TArray<TResumenTabla>; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.RegularExpressions,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Estilo;

const
  // Palabras que pueden seguir a FROM o JOIN sin ser una tabla.
  NoTablas: array[0..5] of string = ('select', 'where', 'values', 'set', 'dual', 'the');

class function TTablasSql.Accesos(const ALinea: string): TArray<TAccesoTabla>;
var
  LLista: TList<TAccesoTabla>;
  LRegistro: TAccesoTabla;
  LCoincidencias: TMatchCollection;
  LCoincidencia: TMatch;
  LTabla: string;
begin
  LLista := TList<TAccesoTabla>.Create;
  try
    // DELETE FROM y las demás escrituras van antes que FROM, y el FROM de un DELETE se excluye con (?<!delete\s).
    LCoincidencias := TRegEx.Matches(ALinea, '\bdelete\s+from\s+([A-Za-z_][A-Za-z0-9_]*)', [roIgnoreCase]);
    for LCoincidencia in LCoincidencias do
    begin
      LRegistro.Tabla := LowerCase(LCoincidencia.Groups[1].Value);
      LRegistro.Escribe := True;
      LLista.Add(LRegistro);
    end;

    LCoincidencias := TRegEx.Matches(ALinea,
      '(?<!delete\s)\b(from|join|into|update|table)\s+([A-Za-z_][A-Za-z0-9_]*)', [roIgnoreCase]);
    for LCoincidencia in LCoincidencias do
    begin
      LTabla := LowerCase(LCoincidencia.Groups[2].Value);
      if MatchText(LTabla, NoTablas) then
        Continue;
      LRegistro.Tabla := LTabla;
      LRegistro.Escribe := MatchText(LowerCase(LCoincidencia.Groups[1].Value), ['into', 'update', 'table']);
      LLista.Add(LRegistro);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TTablasSql.Resumen(ATrabajoId: Integer): TArray<TResumenTabla>;
var
  LArchivos: TArray<TArchivoLineas>;
  LArchivo: TArchivoLineas;
  LAcceso: TAccesoTabla;
  LLinea: Integer;
  LMapa: TDictionary<string, TResumenTabla>;
  LResumen: TResumenTabla;
  LLista: TList<TResumenTabla>;
  LClave: string;
  LSitio: string;
  LAccesos: TArray<TAccesoTabla>;
begin
  LMapa := TDictionary<string, TResumenTabla>.Create;
  LLista := TList<TResumenTabla>.Create;
  try
    LArchivos := TEstilo.Archivos(ATrabajoId);
    for LArchivo in LArchivos do
      for LLinea := 0 to Integer(High(LArchivo.Lineas)) do
      begin
        LAccesos := Accesos(LArchivo.Lineas[LLinea]);
        for LAcceso in LAccesos do
        begin
          if not LMapa.TryGetValue(LAcceso.Tabla, LResumen) then
          begin
            LResumen.Tabla := LAcceso.Tabla;
            LResumen.Lecturas := 0;
            LResumen.Escrituras := 0;
            LResumen.Lugares := '';
          end;
          if LAcceso.Escribe then
            Inc(LResumen.Escrituras)
          else
            Inc(LResumen.Lecturas);
          LSitio := LArchivo.Ruta + ':' + IntToStr(LLinea + 1);
          // Solo se guardan los primeros sitios: basta para saber dónde mirar.
          if (Length(LResumen.Lugares) < 200) and (Pos(LSitio, LResumen.Lugares) = 0) then
          begin
            if LResumen.Lugares <> '' then
              LResumen.Lugares := LResumen.Lugares + '; ';
            LResumen.Lugares := LResumen.Lugares + LSitio;
          end;
          LMapa.AddOrSetValue(LAcceso.Tabla, LResumen);
        end;
      end;
    for LClave in LMapa.Keys do
      LLista.Add(LMapa[LClave]);
    LLista.Sort(TComparer<TResumenTabla>.Construct(
      function(const A, B: TResumenTabla): Integer
      begin
        Result := (B.Lecturas + B.Escrituras) - (A.Lecturas + A.Escrituras);
        if Result = 0 then
          Result := CompareText(A.Tabla, B.Tabla);
      end));
    if LLista.Count > MaxResumen then
      LLista.Count := MaxResumen;
    Result := LLista.ToArray;
  finally
    LLista.Free;
    LMapa.Free;
  end;
end;

end.
