// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Pantallas;

interface

type
  /// <summary>Un evento de un formulario (OnClick = Button1Click) y la unidad donde está su manejador.</summary>
  TEnlacePantalla = record
    Formulario: string;
    Evento: string;
    /// <summary>Unidad .pas del manejador, o vacío si no se encuentra: el evento apunta a código que no existe.</summary>
    Unidad: string;
    Linea: Integer;
  end;

  /// <summary>
  /// Mapa de pantallas: cada formulario (.dfm/.fmx) con sus eventos y el código que los atiende. Sirve para saber qué
  /// hay detrás de un botón antes de tocarlo. Depende de cómo el analizador de formularios guarda los eventos.
  /// </summary>
  TPantallas = class sealed
  public const
    MaxEnlaces = 500;
  public
    class function Mapa(ATrabajoId: Integer): TArray<TEnlacePantalla>; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

class function TPantallas.Mapa(ATrabajoId: Integer): TArray<TEnlacePantalla>;
var
  LConsulta: TFDQuery;
  LLista: TList<TEnlacePantalla>;
  LEnlace: TEnlacePantalla;
begin
  LLista := TList<TEnlacePantalla>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      // El manejador se busca solo entre los .pas del mismo trabajo, nunca entre los formularios.
      LConsulta.Open('SELECT d.ruta, s.nombre, COALESCE(p.ruta, ''''), COALESCE(h.linea_inicio, 0) ' +
        'FROM simbolos s JOIN archivos d ON d.id = s.archivo_id ' +
        'LEFT JOIN simbolos h ON h.nombre_minusculas = LOWER(s.nombre) AND h.tipo IN (''procedure'', ''function'') ' +
        'AND h.archivo_id IN (SELECT id FROM archivos WHERE trabajo_id = ? AND LOWER(extension) = ''pas'') ' +
        'LEFT JOIN archivos p ON p.id = h.archivo_id ' +
        'WHERE d.trabajo_id = ? AND LOWER(d.extension) IN (''dfm'', ''fmx'') AND s.tipo = ''procedure'' ' +
        'GROUP BY d.ruta, s.nombre ORDER BY d.ruta, s.nombre LIMIT ?',
        [ATrabajoId, ATrabajoId, MaxEnlaces]);
      while not LConsulta.Eof do
      begin
        LEnlace.Formulario := LConsulta.Fields[0].AsString;
        LEnlace.Evento := LConsulta.Fields[1].AsString;
        LEnlace.Unidad := LConsulta.Fields[2].AsString;
        LEnlace.Linea := LConsulta.Fields[3].AsInteger;
        LLista.Add(LEnlace);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.Desbloquear;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

end.
