// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.UsesSinUsar;

// Unidades que están en una cláusula uses y que el archivo no usa. Una unidad indexada se considera usada si el archivo
// referencia algún símbolo público (declarado en su interface) de esa unidad. Es una pista: un identificador que coincide por
// nombre cuenta como uso, así que puede dejar pasar alguna unidad sin uso; y una unidad sin símbolos públicos puede servir
// igualmente por su initialization/finalization (se avisa aparte). Las unidades que no están indexadas (RTL, terceros) no se
// comprueban.
//
// Se revisa archivo a archivo, y el cerrojo de lectura se suelta entre uno y otro. Antes era una sola consulta con seis
// subconsultas correlacionadas por cada cláusula uses: en un trabajo de 3219 unidades y 52 959 cláusulas tardaba unos 38
// minutos con el cerrojo de lectura tomado, y como ese cerrojo es único paraba todas las lecturas de la web y del MCP.
// Ahora los nombres se cruzan en memoria: el mismo trabajo, unos segundos, y ningún archivo retiene el cerrojo más que
// unas decenas de milisegundos.

interface

uses
  System.SysUtils;

type
  TUsoSinUsar = record
    Ruta: string;
    /// <summary>Nombre de la unidad de la cláusula uses.</summary>
    Unidad: string;
    /// <summary>interface o implementation: en qué sección aparece el uses.</summary>
    Seccion: string;
    /// <summary>sin_uso: no hay ninguna referencia a sus símbolos públicos. sin_simbolos_publicos: la unidad no declara nada en su interface.</summary>
    Motivo: string;
  end;

  TUsesSinUsar = class sealed
  public const
    MotivoSinUso = 'sin_uso';
    MotivoSinSimbolos = 'sin_simbolos_publicos';
  public
    /// <summary>
    /// Cláusulas uses de los .pas del trabajo (sin vendor) cuya unidad indexada no se usa. Con AIncluirSinSimbolos, también las
    /// unidades que no declaran nada público (pueden servir por su initialization). Hasta ALimite resultados, por orden de
    /// ruta y de nombre de unidad. ACancelar se pregunta antes de cada archivo (nil: no para); si para, devuelve lo que lleva.
    /// </summary>
    class function Revisar(ATrabajoId: Integer; AIncluirSinSimbolos: Boolean; ALimite: Integer;
      ACancelar: TFunc<Boolean> = nil): TArray<TUsoSinUsar>; static;
  end;

implementation

uses
  System.Generics.Collections,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Ambito,
  MiGuguel.Datos.Bloqueos,
  MiGuguel.Datos.Conexion;

type
  TArchivoPas = record
    Id: Integer;
    Ruta: string;
  end;

  TClausula = record
    Nombre: string;
    Seccion: string;
    Unidad: string;
  end;

  /// <summary>Lo que se va sabiendo del trabajo durante una revisión. Vive lo que dura la llamada.</summary>
  TRevision = class
  strict private
    /// <summary>Nombre en minúsculas de cada unidad indexada del trabajo -> id de su archivo.</summary>
    FUnidades: TDictionary<string, Integer>;
    /// <summary>Símbolos públicos de cada unidad ya consultada (id de su archivo -> nombres en minúsculas).</summary>
    FPublicos: TDictionary<Integer, TArray<string>>;
    function PublicosDe(AArchivoUnidad: Integer): TArray<string>;
  public
    constructor Create;
    destructor Destroy; override;
    function Archivos(ATrabajoId: Integer): TArray<TArchivoPas>;
    procedure CargarUnidades(ATrabajoId: Integer);
    /// <summary>Añade a ALista las cláusulas sin usar del archivo, hasta ALimite elementos en la lista.</summary>
    procedure RevisarArchivo(const AArchivo: TArchivoPas; AIncluirSinSimbolos: Boolean; ALimite: Integer;
      ALista: TList<TUsoSinUsar>);
  end;

constructor TRevision.Create;
begin
  inherited Create;
  FUnidades := TDictionary<string, Integer>.Create;
  FPublicos := TDictionary<Integer, TArray<string>>.Create;
end;

destructor TRevision.Destroy;
begin
  FPublicos.Free;
  FUnidades.Free;
  inherited;
end;

function TRevision.Archivos(ATrabajoId: Integer): TArray<TArchivoPas>;
var
  LConsulta: TFDQuery;
  LLista: TList<TArchivoPas>;
  LArchivo: TArchivoPas;
begin
  LLista := TList<TArchivoPas>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT a.id, a.ruta FROM archivos a WHERE a.trabajo_id = ? AND LOWER(a.extension) = ''pas''' +
        TAmbito.SqlSinVendor('a') + ' ORDER BY a.ruta', [ATrabajoId]);
      while not LConsulta.Eof do
      begin
        LArchivo.Id := LConsulta.Fields[0].AsInteger;
        LArchivo.Ruta := LConsulta.Fields[1].AsString;
        LLista.Add(LArchivo);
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

procedure TRevision.CargarUnidades(ATrabajoId: Integer);
var
  LConsulta: TFDQuery;
begin
  FUnidades.Clear;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      // Si dos archivos del trabajo declaran la misma unidad, vale el de id más bajo: siempre el mismo.
      LConsulta.Open('SELECT su.nombre_minusculas, MIN(ua.id) FROM archivos ua JOIN simbolos su ON su.archivo_id = ua.id ' +
        'WHERE ua.trabajo_id = ? AND su.tipo = ''unit'' GROUP BY su.nombre_minusculas', [ATrabajoId]);
      while not LConsulta.Eof do
      begin
        FUnidades.AddOrSetValue(LConsulta.Fields[0].AsString, LConsulta.Fields[1].AsInteger);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;

/// <summary>Símbolos públicos de la unidad, sin el propio símbolo unit. El llamador tiene el cerrojo de lectura.</summary>
function TRevision.PublicosDe(AArchivoUnidad: Integer): TArray<string>;
var
  LConsulta: TFDQuery;
  LLista: TList<string>;
begin
  if FPublicos.TryGetValue(AArchivoUnidad, Result) then
    Exit;
  LLista := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT DISTINCT nombre_minusculas FROM simbolos WHERE archivo_id = ? AND publico = 1 AND tipo <> ''unit''',
      [AArchivoUnidad]);
    while not LConsulta.Eof do
    begin
      LLista.Add(LConsulta.Fields[0].AsString);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
    FPublicos.Add(AArchivoUnidad, Result);
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

procedure TRevision.RevisarArchivo(const AArchivo: TArchivoPas; AIncluirSinSimbolos: Boolean; ALimite: Integer;
  ALista: TList<TUsoSinUsar>);
var
  LConsulta, LConsultaReferencias: TFDQuery;
  LClausulas: TList<TClausula>;
  LClausula: TClausula;
  LReferencias: TDictionary<string, Boolean>;
  LReferenciasCargadas, LUsada: Boolean;
  LArchivoUnidad: Integer;
  LPublicos: TArray<string>;
  LNombre: string;
  LFila: TUsoSinUsar;
begin
  LClausulas := TList<TClausula>.Create;
  LReferencias := TDictionary<string, Boolean>.Create;
  LConsulta := TFDQuery.Create(nil);
  LConsultaReferencias := TFDQuery.Create(nil);
  try
    // Una sección de lectura por archivo: son tres consultas por índice y se suelta el cerrojo antes del siguiente.
    TFabricaConexiones.BloquearLectura;
    try
      TBloqueos.Paso('uses sin usar: ' + AArchivo.Ruta);
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT d.nombre, d.seccion, d.unidad FROM dependencias d WHERE d.archivo_id = ? ORDER BY d.nombre',
        [AArchivo.Id]);
      while not LConsulta.Eof do
      begin
        LClausula.Nombre := LConsulta.Fields[0].AsString;
        LClausula.Seccion := LConsulta.Fields[1].AsString;
        LClausula.Unidad := LConsulta.Fields[2].AsString;
        LClausulas.Add(LClausula);
        LConsulta.Next;
      end;
      LConsulta.Close;

      LReferenciasCargadas := False;
      for LClausula in LClausulas do
      begin
        if ALista.Count >= ALimite then
          Break;
        // Sin unidad indexada no hay nada que comprobar (RTL o terceros).
        if not FUnidades.TryGetValue(LClausula.Unidad, LArchivoUnidad) then
          Continue;
        LPublicos := PublicosDe(LArchivoUnidad);
        LFila := Default(TUsoSinUsar);
        LFila.Ruta := AArchivo.Ruta;
        LFila.Unidad := LClausula.Nombre;
        LFila.Seccion := LClausula.Seccion;
        if Length(LPublicos) = 0 then
        begin
          if AIncluirSinSimbolos then
          begin
            LFila.Motivo := TUsesSinUsar.MotivoSinSimbolos;
            ALista.Add(LFila);
          end;
          Continue;
        end;
        // Los identificadores del archivo se leen una vez, y solo si alguna de sus unidades está indexada.
        if not LReferenciasCargadas then
        begin
          LConsultaReferencias.Connection := TFabricaConexiones.Conexion;
          LConsultaReferencias.Open('SELECT DISTINCT nombre FROM referencias WHERE archivo_id = ?', [AArchivo.Id]);
          while not LConsultaReferencias.Eof do
          begin
            LReferencias.AddOrSetValue(LConsultaReferencias.Fields[0].AsString, True);
            LConsultaReferencias.Next;
          end;
          LConsultaReferencias.Close;
          LReferenciasCargadas := True;
        end;
        // La comparación es exacta, como la hacía SQLite: las referencias y nombre_minusculas ya van en minúsculas.
        LUsada := False;
        for LNombre in LPublicos do
          if LReferencias.ContainsKey(LNombre) then
          begin
            LUsada := True;
            Break;
          end;
        if not LUsada then
        begin
          LFila.Motivo := TUsesSinUsar.MotivoSinUso;
          ALista.Add(LFila);
        end;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsultaReferencias.Free;
    LConsulta.Free;
    LReferencias.Free;
    LClausulas.Free;
  end;
end;

class function TUsesSinUsar.Revisar(ATrabajoId: Integer; AIncluirSinSimbolos: Boolean; ALimite: Integer;
  ACancelar: TFunc<Boolean>): TArray<TUsoSinUsar>;
var
  LRevision: TRevision;
  LLista: TList<TUsoSinUsar>;
  LArchivo: TArchivoPas;
begin
  if ALimite < 1 then
    ALimite := 100;
  LLista := TList<TUsoSinUsar>.Create;
  LRevision := TRevision.Create;
  try
    LRevision.CargarUnidades(ATrabajoId);
    for LArchivo in LRevision.Archivos(ATrabajoId) do
    begin
      if LLista.Count >= ALimite then
        Break;
      if Assigned(ACancelar) and ACancelar() then
        Break;
      LRevision.RevisarArchivo(LArchivo, AIncluirSinSimbolos, ALimite, LLista);
    end;
    Result := LLista.ToArray;
  finally
    LRevision.Free;
    LLista.Free;
  end;
end;

end.
