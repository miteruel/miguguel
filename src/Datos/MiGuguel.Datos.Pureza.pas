// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Pureza;

// Pureza de cada rutina según un modelo de decisión: pura (solo usa sus parámetros), lee_estado (lee algo de fuera sin
// cambiarlo) o efectos (cambia algo de fuera). Se guarda aparte de simbolos, que se rehace al reindexar, anclada a la ruta, el
// nombre y la línea de la rutina, con el hash de su código: si la rutina cambia, hay que reclasificarla; si solo se movió, se
// reutiliza la clase. Las consultas solo enseñan las rutinas que siguen en el índice en esa línea.

interface

uses
  System.SysUtils;

type
  TPurezaRutina = record
    Ruta: string;
    Rutina: string;
    Linea: Integer;
    HashCodigo: string;
    /// <summary>pura, lee_estado o efectos.</summary>
    Clase: string;
    /// <summary>Confianza del modelo de decisión, de 0 a 1.</summary>
    Confianza: Double;
    Modelo: string;
    Fecha: string;
  end;

  /// <summary>Rutinas vigentes de una clase, y cuántas con confianza baja.</summary>
  TCuentaPureza = record
    Clase: string;
    Cuenta: Integer;
    Dudosas: Integer;
  end;

  TPurezaRutinas = class sealed
  public const
    ClasePura = 'pura';
    ClaseLeeEstado = 'lee_estado';
    ClaseEfectos = 'efectos';
    MaxListado = 500;
  public
    class function ClaseValida(const AClase: string): Boolean; static;
    /// <summary>Guarda la clase de una rutina (o la sustituye si ya tenía en esa línea).</summary>
    class procedure Guardar(ATrabajoId: Integer; const ARuta, ARutina: string; ALinea: Integer; const AHash, AClase: string;
      AConfianza: Double; const AModelo: string); static;
    /// <summary>True si la rutina en esa línea ya está clasificada con ese mismo código.</summary>
    class function Clasificada(ATrabajoId: Integer; const ARuta, ARutina: string; ALinea: Integer;
      const AHash: string): Boolean; static;
    /// <summary>
    /// La clase que ya se puso a ese mismo código (misma ruta, rutina y hash), en cualquier línea: la de una rutina que solo
    /// se movió. False si no hay.
    /// </summary>
    class function BuscarPorHash(ATrabajoId: Integer; const ARuta, ARutina, AHash: string; out AClase: string;
      out AConfianza: Double; out AModelo: string): Boolean; static;
    /// <summary>
    /// Rutinas que siguen en el índice con su clase, por unidad y línea. AClase y AUnidad (nombre sin extensión) vacíos: todas.
    /// </summary>
    class function Listar(ATrabajoId: Integer; const AClase, AUnidad: string; ALimite: Integer): TArray<TPurezaRutina>; static;
    /// <summary>Rutinas vigentes por clase. Dudosas: confianza menor que AConfianzaMinima.</summary>
    class function Resumen(ATrabajoId: Integer; AConfianzaMinima: Double): TArray<TCuentaPureza>; static;
    /// <summary>Todas las clasificaciones guardadas del trabajo, vigentes o no, en una sola consulta.</summary>
    class function DelTrabajo(ATrabajoId: Integer): TArray<TPurezaRutina>; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

const
  // Solo las clasificaciones de rutinas que siguen en el índice, en la misma línea y con cuerpo (linea_fin > linea_inicio):
  // si una rutina se mueve, su declaración de la interfaz puede acabar en la línea vieja y no debe contar.
  DesdeVigentes = ' FROM pureza_rutinas p JOIN archivos a ON a.trabajo_id = p.trabajo_id AND a.ruta = p.ruta ' +
    'JOIN simbolos s ON s.archivo_id = a.id AND s.nombre = p.rutina AND s.linea_inicio = p.linea ' +
    'AND s.linea_fin > s.linea_inicio WHERE p.trabajo_id = ?';

function Ahora: string;
begin
  Result := FormatDateTime('yyyy-mm-dd hh:nn:ss', Now);
end;

class function TPurezaRutinas.ClaseValida(const AClase: string): Boolean;
begin
  Result := (AClase = ClasePura) or (AClase = ClaseLeeEstado) or (AClase = ClaseEfectos);
end;

class procedure TPurezaRutinas.Guardar(ATrabajoId: Integer; const ARuta, ARutina: string; ALinea: Integer;
  const AHash, AClase: string; AConfianza: Double; const AModelo: string);
begin
  if not ClaseValida(AClase) then
    raise EArgumentException.Create(TrF('Clase de pureza no válida: «%s».', [AClase]));
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL(
      'INSERT INTO pureza_rutinas (trabajo_id, ruta, rutina, linea, hash_codigo, clase, confianza, modelo, fecha) ' +
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT(trabajo_id, ruta, rutina, linea) DO UPDATE SET ' +
      'hash_codigo = excluded.hash_codigo, clase = excluded.clase, confianza = excluded.confianza, ' +
      'modelo = excluded.modelo, fecha = excluded.fecha',
      [ATrabajoId, ARuta, ARutina, ALinea, AHash, AClase, AConfianza, AModelo, Ahora]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TPurezaRutinas.Clasificada(ATrabajoId: Integer; const ARuta, ARutina: string; ALinea: Integer;
  const AHash: string): Boolean;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT COUNT(*) FROM pureza_rutinas WHERE trabajo_id = ? AND ruta = ? AND rutina = ? AND linea = ? ' +
        'AND hash_codigo = ?', [ATrabajoId, ARuta, ARutina, ALinea, AHash]);
      Result := LConsulta.Fields[0].AsInteger > 0;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;

class function TPurezaRutinas.BuscarPorHash(ATrabajoId: Integer; const ARuta, ARutina, AHash: string; out AClase: string;
  out AConfianza: Double; out AModelo: string): Boolean;
var
  LConsulta: TFDQuery;
begin
  Result := False;
  AClase := '';
  AConfianza := 0;
  AModelo := '';
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT clase, confianza, modelo FROM pureza_rutinas WHERE trabajo_id = ? AND ruta = ? AND rutina = ? ' +
        'AND hash_codigo = ? ORDER BY fecha DESC LIMIT 1', [ATrabajoId, ARuta, ARutina, AHash]);
      if not LConsulta.Eof then
      begin
        AClase := LConsulta.Fields[0].AsString;
        AConfianza := LConsulta.Fields[1].AsFloat;
        AModelo := LConsulta.Fields[2].AsString;
        Result := True;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;

class function TPurezaRutinas.Listar(ATrabajoId: Integer; const AClase, AUnidad: string;
  ALimite: Integer): TArray<TPurezaRutina>;
var
  LConsulta: TFDQuery;
  LLista: TList<TPurezaRutina>;
  LParametros: TList<Variant>;
  LFila: TPurezaRutina;
  LSql: string;
begin
  if (ALimite < 1) or (ALimite > MaxListado) then
    ALimite := MaxListado;
  LLista := TList<TPurezaRutina>.Create;
  LParametros := TList<Variant>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    LSql := 'SELECT p.ruta, p.rutina, p.linea, p.hash_codigo, p.clase, p.confianza, p.modelo, p.fecha' + DesdeVigentes;
    LParametros.Add(ATrabajoId);
    if AClase <> '' then
    begin
      LSql := LSql + ' AND p.clase = ?';
      LParametros.Add(AClase);
    end;
    if AUnidad <> '' then
    begin
      LSql := LSql + ' AND LOWER(a.nombre) = ?';
      LParametros.Add(LowerCase(AUnidad) + '.pas');
    end;
    LSql := LSql + ' ORDER BY a.ruta_minusculas, p.linea LIMIT ' + IntToStr(ALimite);
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open(LSql, LParametros.ToArray);
      while not LConsulta.Eof do
      begin
        LFila.Ruta := LConsulta.Fields[0].AsString;
        LFila.Rutina := LConsulta.Fields[1].AsString;
        LFila.Linea := LConsulta.Fields[2].AsInteger;
        LFila.HashCodigo := LConsulta.Fields[3].AsString;
        LFila.Clase := LConsulta.Fields[4].AsString;
        LFila.Confianza := LConsulta.Fields[5].AsFloat;
        LFila.Modelo := LConsulta.Fields[6].AsString;
        LFila.Fecha := LConsulta.Fields[7].AsString;
        LLista.Add(LFila);
        LConsulta.Next;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LParametros.Free;
    LLista.Free;
  end;
end;

class function TPurezaRutinas.Resumen(ATrabajoId: Integer; AConfianzaMinima: Double): TArray<TCuentaPureza>;
var
  LConsulta: TFDQuery;
  LLista: TList<TCuentaPureza>;
  LFila: TCuentaPureza;
begin
  LLista := TList<TCuentaPureza>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      // El primer ? es el de la confianza mínima; el de DesdeVigentes (trabajo) va después.
      LConsulta.Open('SELECT p.clase, COUNT(*), SUM(CASE WHEN p.confianza < ? THEN 1 ELSE 0 END)' + DesdeVigentes +
        ' GROUP BY p.clase ORDER BY CASE p.clase WHEN ''pura'' THEN 0 WHEN ''lee_estado'' THEN 1 ELSE 2 END',
        [AConfianzaMinima, ATrabajoId]);
      while not LConsulta.Eof do
      begin
        LFila.Clase := LConsulta.Fields[0].AsString;
        LFila.Cuenta := LConsulta.Fields[1].AsInteger;
        LFila.Dudosas := LConsulta.Fields[2].AsInteger;
        LLista.Add(LFila);
        LConsulta.Next;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TPurezaRutinas.DelTrabajo(ATrabajoId: Integer): TArray<TPurezaRutina>;
var
  LConsulta: TFDQuery;
  LLista: TList<TPurezaRutina>;
  LFila: TPurezaRutina;
begin
  LLista := TList<TPurezaRutina>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT ruta, rutina, linea, hash_codigo, clase, confianza, modelo, fecha FROM pureza_rutinas ' +
        'WHERE trabajo_id = ?', [ATrabajoId]);
      while not LConsulta.Eof do
      begin
        LFila.Ruta := LConsulta.Fields[0].AsString;
        LFila.Rutina := LConsulta.Fields[1].AsString;
        LFila.Linea := LConsulta.Fields[2].AsInteger;
        LFila.HashCodigo := LConsulta.Fields[3].AsString;
        LFila.Clase := LConsulta.Fields[4].AsString;
        LFila.Confianza := LConsulta.Fields[5].AsFloat;
        LFila.Modelo := LConsulta.Fields[6].AsString;
        LFila.Fecha := LConsulta.Fields[7].AsString;
        LLista.Add(LFila);
        LConsulta.Next;
      end;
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
