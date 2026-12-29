// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.UnidadesRepetidas;

interface

uses
  System.SysUtils;

type
  /// <summary>Un nombre de unidad que aparece en dos o más rutas dentro del mismo trabajo.</summary>
  TUnidadRepetida = record
    /// <summary>Nombre del trabajo al que pertenecen las rutas.</summary>
    Trabajo: string;
    /// <summary>Nombre de la unidad sin extensión, tal como aparece en el primer archivo.</summary>
    Nombre: string;
    /// <summary>Rutas de los archivos con ese nombre, ordenadas.</summary>
    Rutas: TArray<string>;
  end;

  /// <summary>
  /// Unidades con el mismo nombre en rutas distintas dentro de un mismo trabajo: copias sueltas, o unidades que se
  /// pisan al compilar con rutas de búsqueda. Solo lee la base. Es una pista: a veces la copia es intencionada.
  /// </summary>
  TUnidadesRepetidas = class sealed
  public const
    MaxResultados = 100;
  public
    /// <summary>ARaiz opcional: nombre de un trabajo. Vacío para mirar todos los trabajos visibles.</summary>
    class function Buscar(const ARaiz: string): TArray<TUnidadRepetida>; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos;

class function TUnidadesRepetidas.Buscar(const ARaiz: string): TArray<TUnidadRepetida>;
var
  LConsulta: TFDQuery;
  LLista: TList<TUnidadRepetida>;
  LRegistro: TUnidadRepetida;
  LSql: string;
  LValores: TArray<Variant>;
begin
  LLista := TList<TUnidadRepetida>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    // Un grupo es un nombre sin extensión dentro de un trabajo. GROUP_CONCAT junta las rutas con '|', que Windows
    // no admite en nombres de archivo.
    LSql := 'SELECT t.nombre, MIN(SUBSTR(a.nombre, 1, LENGTH(a.nombre) - 4)), GROUP_CONCAT(a.ruta, ''|'') ' +
      'FROM archivos a JOIN trabajos t ON t.id = a.trabajo_id ' +
      'WHERE LOWER(a.extension) = ''pas'' AND ' + CondicionTrabajoVisible('a.trabajo_id');
    if ARaiz <> '' then
    begin
      LSql := LSql + ' AND t.nombre = ? COLLATE NOCASE';
      SetLength(LValores, 1);
      LValores[0] := ARaiz;
    end;
    LSql := LSql + ' GROUP BY a.trabajo_id, LOWER(SUBSTR(a.nombre, 1, LENGTH(a.nombre) - 4)) ' +
      'HAVING COUNT(*) > 1 ORDER BY t.nombre, 2 LIMIT ' + IntToStr(MaxResultados);

    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open(LSql, LValores);
      while not LConsulta.Eof do
      begin
        LRegistro.Trabajo := LConsulta.Fields[0].AsString;
        LRegistro.Nombre := LConsulta.Fields[1].AsString;
        LRegistro.Rutas := LConsulta.Fields[2].AsString.Split(['|']);
        TArray.Sort<string>(LRegistro.Rutas, TComparer<string>.Construct(
          function(const A, B: string): Integer
          begin
            Result := CompareText(A, B);
          end));
        LLista.Add(LRegistro);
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

end.
