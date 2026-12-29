// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Entidades;

interface

type
  /// <summary>Una entidad extraída de un documento, con el archivo en el que aparece.</summary>
  TEntidadEncontrada = record
    Id: Integer;
    Nombre: string;
    Tipo: string;
    ArchivoId: Integer;
    Ruta: string;
  end;

  /// <summary>Una relación de una entidad con otra. Saliente: la entidad consultada es el origen.</summary>
  TRelacionEntidad = record
    Saliente: Boolean;
    Relacion: string;
    Otra: string;
  end;

  /// <summary>Consultas sobre las entidades extraídas de los documentos. Solo cuentan los trabajos visibles.</summary>
  TEntidades = class sealed
  public const
    MaxResultados = 200;
    MaxRelaciones = 5;
  public
    /// <summary>Entidades cuyo nombre contiene AConsulta (sin distinguir mayúsculas). Vacía: todas, hasta el máximo.</summary>
    class function Buscar(const AConsulta: string): TArray<TEntidadEncontrada>; static;
    /// <summary>Hasta MaxRelaciones relaciones de la entidad, en ambos sentidos.</summary>
    class function Relaciones(AEntidadId: Integer): TArray<TRelacionEntidad>; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos;

class function TEntidades.Buscar(const AConsulta: string): TArray<TEntidadEncontrada>;
var
  LConsulta: TFDQuery;
  LLista: TList<TEntidadEncontrada>;
  LFila: TEntidadEncontrada;
  LSql, LPatron: string;
begin
  LPatron := LowerCase(Trim(AConsulta));
  LSql := 'SELECT e.id, e.nombre, e.tipo, e.archivo_id, a.ruta FROM entidades e ' +
    'JOIN archivos a ON a.id = e.archivo_id WHERE ' + CondicionTrabajoVisible('a.trabajo_id');
  LLista := TList<TEntidadEncontrada>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    if LPatron = '' then
    begin
      LSql := LSql + ' ORDER BY e.nombre_minusculas, a.ruta_minusculas LIMIT ' + IntToStr(MaxResultados);
      LConsulta.Open(LSql);
    end
    else
    begin
      LSql := LSql + ' AND e.nombre_minusculas LIKE ? ORDER BY e.nombre_minusculas, a.ruta_minusculas LIMIT ' +
        IntToStr(MaxResultados);
      LConsulta.Open(LSql, ['%' + LPatron + '%']);
    end;
    while not LConsulta.Eof do
    begin
      LFila.Id := LConsulta.Fields[0].AsInteger;
      LFila.Nombre := LConsulta.Fields[1].AsString;
      LFila.Tipo := LConsulta.Fields[2].AsString;
      LFila.ArchivoId := LConsulta.Fields[3].AsInteger;
      LFila.Ruta := LConsulta.Fields[4].AsString;
      LLista.Add(LFila);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TEntidades.Relaciones(AEntidadId: Integer): TArray<TRelacionEntidad>;
var
  LConsulta: TFDQuery;
  LLista: TList<TRelacionEntidad>;
  LFila: TRelacionEntidad;
begin
  LLista := TList<TRelacionEntidad>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT 1, r.relacion, d.nombre FROM entidades_relaciones r ' +
      'JOIN entidades d ON d.id = r.destino_id WHERE r.origen_id = ? ' +
      'UNION ALL ' +
      'SELECT 0, r.relacion, o.nombre FROM entidades_relaciones r ' +
      'JOIN entidades o ON o.id = r.origen_id WHERE r.destino_id = ? ' +
      'LIMIT ' + IntToStr(MaxRelaciones), [AEntidadId, AEntidadId]);
    while not LConsulta.Eof do
    begin
      LFila.Saliente := LConsulta.Fields[0].AsInteger = 1;
      LFila.Relacion := LConsulta.Fields[1].AsString;
      LFila.Otra := LConsulta.Fields[2].AsString;
      LLista.Add(LFila);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
    LLista.Free;
  end;
end;

end.
