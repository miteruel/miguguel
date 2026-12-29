// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Archivos;

// Consultas sobre los archivos indexados que necesitan las páginas y las herramientas: archivos de un trabajo para elegir un lote y
// los CSV o TSV indexados (con la conexión de lectura), y la única escritura, marcar archivos para volver a analizarlos.

interface

type
  /// <summary>Un archivo indexado: su id y su ruta completa.</summary>
  TArchivoRuta = record
    Id: Integer;
    Ruta: string;
  end;

  /// <summary>Un CSV o TSV indexado, con el nombre de su trabajo.</summary>
  TArchivoCsv = record
    Id: Integer;
    Ruta: string;
    Tamano: Int64;
    Trabajo: string;
  end;

  TRepositorioArchivos = class sealed
  public const
    MaxRutasPorConsulta = 500;
  public
    /// <summary>
    /// Los archivos .pas de un trabajo cuya ruta contiene AFiltro (sin distinguir mayúsculas; vacío = todos), por ruta y hasta
    /// ALimite.
    /// </summary>
    class function PasDelTrabajo(ATrabajoId: Integer; const AFiltro: string; ALimite: Integer): TArray<TArchivoRuta>; static;
    /// <summary>Los archivos de ese trabajo con alguno de esos ids. Un id que no es del trabajo no sale.</summary>
    class function PorIds(ATrabajoId: Integer; const AIds: TArray<Integer>): TArray<TArchivoRuta>; static;
    /// <summary>
    /// Los archivos indexados (de cualquier trabajo) con alguna de esas rutas, sin distinguir mayúsculas, en una sola
    /// consulta con la conexión de lectura: no espera al indexador. Una ruta que no está en el índice no sale. Como
    /// mucho MaxRutasPorConsulta rutas; las que pasen se ignoran.
    /// </summary>
    class function PorRutas(const ARutas: TArray<string>): TArray<TArchivoRuta>; static;
    /// <summary>La ruta de un CSV o TSV indexado por su id. False si no existe o es de otro tipo.</summary>
    class function RutaDeCsv(AId: Integer; out ARuta: string): Boolean; static;
    /// <summary>Los CSV y TSV indexados, por trabajo y ruta, hasta ALimite.</summary>
    class function ListarCsv(ALimite: Integer): TArray<TArchivoCsv>; static;
    /// <summary>
    /// Marca los archivos de código (.pas, .dpr, .dproj, .dfm) del trabajo para que el indexador los vuelva a leer: les vacía la fecha
    /// de modificación y el contenido (hash) no cambia, así que los resúmenes y entidades ya calculados se conservan. Devuelve cuántos.
    /// Escribe: toma el cerrojo de la conexión compartida.
    /// </summary>
    class function MarcarCodigoParaReanalizar(ATrabajoId: Integer): Integer; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Rutas,
  System.Generics.Collections,
  System.StrUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

/// <summary>Pares (id, ruta) de una consulta. El llamador tiene el lock de lectura.</summary>
function LeerRutas(const ASql: string; const AValores: array of Variant): TArray<TArchivoRuta>;
var
  LConsulta: TFDQuery;
  LLista: TList<TArchivoRuta>;
  LArchivo: TArchivoRuta;
begin
  LLista := TList<TArchivoRuta>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open(ASql, AValores);
    while not LConsulta.Eof do
    begin
      LArchivo.Id := LConsulta.Fields[0].AsInteger;
      LArchivo.Ruta := LConsulta.Fields[1].AsString;
      LLista.Add(LArchivo);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TRepositorioArchivos.PasDelTrabajo(ATrabajoId: Integer; const AFiltro: string;
  ALimite: Integer): TArray<TArchivoRuta>;
begin
  TFabricaConexiones.BloquearLectura;
  try
    Result := LeerRutas('SELECT id, ruta FROM archivos WHERE trabajo_id = ? AND LOWER(extension) = ''pas'' ' +
      'AND ruta_minusculas LIKE ? ORDER BY ruta_minusculas LIMIT ' + IntToStr(ALimite),
      [ATrabajoId, '%' + TRutas.Minusculas(AFiltro) + '%']);
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TRepositorioArchivos.PorIds(ATrabajoId: Integer; const AIds: TArray<Integer>): TArray<TArchivoRuta>;
var
  LLista: string;
  LId: Integer;
begin
  Result := nil;
  if Length(AIds) = 0 then
    Exit;
  // Los ids son enteros, no texto del cliente: pueden ir literales en la consulta.
  LLista := '';
  for LId in AIds do
    LLista := LLista + IfThen(LLista = '', '', ',') + IntToStr(LId);
  TFabricaConexiones.BloquearLectura;
  try
    Result := LeerRutas('SELECT id, ruta FROM archivos WHERE trabajo_id = ? AND id IN (' + LLista + ')', [ATrabajoId]);
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TRepositorioArchivos.PorRutas(const ARutas: TArray<string>): TArray<TArchivoRuta>;
var
  LValores: TArray<Variant>;
  LMarcas: string;
  I, N: Integer;
begin
  Result := nil;
  N := Integer(Length(ARutas));
  if N > MaxRutasPorConsulta then
    N := MaxRutasPorConsulta;
  if N = 0 then
    Exit;
  // Las rutas son texto: van como parámetros, una marca por ruta.
  SetLength(LValores, N);
  LMarcas := '';
  for I := 0 to N - 1 do
  begin
    LValores[I] := TRutas.Minusculas(ARutas[I]);
    LMarcas := LMarcas + IfThen(I > 0, ',', '') + '?';
  end;
  TFabricaConexiones.BloquearLectura;
  try
    Result := LeerRutas('SELECT id, ruta FROM archivos WHERE ruta_minusculas IN (' + LMarcas + ')', LValores);
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TRepositorioArchivos.RutaDeCsv(AId: Integer; out ARuta: string): Boolean;
var
  LConsulta: TFDQuery;
begin
  Result := False;
  ARuta := '';
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT ruta FROM archivos WHERE id = ? AND LOWER(extension) IN (''csv'', ''tsv'')', [AId]);
      if not LConsulta.Eof then
      begin
        ARuta := LConsulta.Fields[0].AsString;
        Result := True;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;

class function TRepositorioArchivos.ListarCsv(ALimite: Integer): TArray<TArchivoCsv>;
var
  LConsulta: TFDQuery;
  LLista: TList<TArchivoCsv>;
  LArchivo: TArchivoCsv;
begin
  LLista := TList<TArchivoCsv>.Create;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      TFabricaConexiones.BloquearLectura;
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LConsulta.Open('SELECT a.id, a.ruta, a.tamano, t.nombre FROM archivos a JOIN trabajos t ON t.id = a.trabajo_id ' +
          'WHERE LOWER(a.extension) IN (''csv'', ''tsv'') ORDER BY t.nombre, a.ruta LIMIT ' + IntToStr(ALimite));
        while not LConsulta.Eof do
        begin
          LArchivo.Id := LConsulta.Fields[0].AsInteger;
          LArchivo.Ruta := LConsulta.Fields[1].AsString;
          LArchivo.Tamano := LConsulta.Fields[2].AsLargeInt;
          LArchivo.Trabajo := LConsulta.Fields[3].AsString;
          LLista.Add(LArchivo);
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        TFabricaConexiones.DesbloquearLectura;
      end;
    finally
      LConsulta.Free;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TRepositorioArchivos.MarcarCodigoParaReanalizar(ATrabajoId: Integer): Integer;
begin
  TFabricaConexiones.Bloquear;
  try
    Result := TFabricaConexiones.Conexion.ExecSQL('UPDATE archivos SET fecha_modificacion = '''' ' +
      'WHERE trabajo_id = ? AND LOWER(extension) IN (''pas'', ''dpr'', ''dproj'', ''dfm'')', [ATrabajoId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;
end.