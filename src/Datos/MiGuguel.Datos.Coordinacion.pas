// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Coordinacion;

interface

type
  /// <summary>
  /// Coordinación entre sesiones de IA. Una sesión se suscribe a unidades que le importan: cuando una indexación
  /// detecta que alguna ha cambiado, se le deja un mensaje en el buzón. También puede reclamar un archivo para
  /// avisar a las demás de que lo está editando; el reclamo caduca. Cada método toma el lock de la conexión compartida.
  /// </summary>
  TCoordinacion = class sealed
  public const
    /// <summary>Minutos que dura un reclamo sin renovarse.</summary>
    MinutosReclamo = 120;
  public
    class procedure Suscribir(const ASesion, AUnidad: string); static;
    class procedure Desuscribir(const ASesion, AUnidad: string); static;
    /// <summary>Unidades a las que está suscrita la sesión, en orden alfabético.</summary>
    class function Suscripciones(const ASesion: string): TArray<string>; static;
    /// <summary>Anota que la sesión está editando el archivo. Sustituye a un reclamo anterior del mismo archivo.</summary>
    class procedure Reclamar(const ASesion, ARuta: string); static;
    /// <summary>True si hay un reclamo vigente: ASesion es quien lo hizo y AMinutos hace cuánto.</summary>
    class function QuienEdita(const ARuta: string; out ASesion: string; out AMinutos: Integer): Boolean; static;
    /// <summary>
    /// Tras indexar un trabajo: envía un mensaje, desde «miguguel», a cada sesión suscrita a una unidad cuyo archivo
    /// se ha creado o modificado en esta indexación.
    /// </summary>
    class procedure AvisarCambios(ATrabajoId: Integer); static;
  end;

implementation

uses
  MiGuguel.Nucleo.Rutas,
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Buzon,
  MiGuguel.Datos.Conexion;

const
  RemitenteAvisos = 'miguguel';

function NombreUnidad(const AUnidad: string): string;
begin
  Result := LowerCase(Trim(AUnidad));
  if not TBuzon.NombreValido(Result) then
    raise EArgumentException.Create(Tr('Nombre de unidad no válido: usa letras sin acento, números, puntos, guiones o guiones bajos.'));
end;

function NombreSesion(const ASesion: string): string;
begin
  Result := TBuzon.Normalizar(ASesion);
  if not TBuzon.NombreValido(Result) then
    raise EArgumentException.Create(Tr('Nombre de sesión no válido: usa de 1 a 40 letras sin acento, números, guiones, puntos o guiones bajos.'));
end;

/// <summary>Primera columna de una consulta, como lista. Cada llamada usa su propio TFDQuery y toma el lock.</summary>
function Lista(const ASql: string; const AValores: array of Variant): TArray<string>;
var
  LConsulta: TFDQuery;
  LLista: TList<string>;
begin
  LLista := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open(ASql, AValores);
    while not LConsulta.Eof do
    begin
      LLista.Add(LConsulta.Fields[0].AsString);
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

class procedure TCoordinacion.Suscribir(const ASesion, AUnidad: string);
var
  LSesion, LUnidad: string;
begin
  LSesion := NombreSesion(ASesion);
  LUnidad := NombreUnidad(AUnidad);
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL('INSERT OR IGNORE INTO suscripciones (sesion, unidad) VALUES (?, ?)',
      [LSesion, LUnidad]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TCoordinacion.Desuscribir(const ASesion, AUnidad: string);
var
  LSesion, LUnidad: string;
begin
  LSesion := NombreSesion(ASesion);
  LUnidad := NombreUnidad(AUnidad);
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL('DELETE FROM suscripciones WHERE sesion = ? AND unidad = ?', [LSesion, LUnidad]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TCoordinacion.Suscripciones(const ASesion: string): TArray<string>;
begin
  Result := Lista('SELECT unidad FROM suscripciones WHERE sesion = ? ORDER BY unidad', [NombreSesion(ASesion)]);
end;

class procedure TCoordinacion.Reclamar(const ASesion, ARuta: string);
var
  LUnidades, LSesiones: TArray<string>;
  LUnidad, LSesion, LQuien: string;
begin
  if Trim(ARuta) = '' then
    raise EArgumentException.Create(Tr('Falta la ruta del archivo.'));
  LQuien := NombreSesion(ASesion);
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL('INSERT OR REPLACE INTO reclamos (ruta_minusculas, ruta, sesion, fecha) ' +
      'VALUES (?, ?, ?, ?)', [TRutas.Minusculas(Trim(ARuta)), Trim(ARuta), LQuien, Double(Now)]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
  // Quien está suscrito a la unidad de ese archivo se entera de que alguien lo está editando (salvo quien lo reclama).
  LUnidades := Lista('SELECT s.nombre_minusculas FROM archivos a JOIN simbolos s ON s.archivo_id = a.id ' +
    'AND s.tipo = ''unit'' WHERE a.ruta_minusculas = ?', [TRutas.Minusculas(Trim(ARuta))]);
  for LUnidad in LUnidades do
  begin
    LSesiones := Lista('SELECT sesion FROM suscripciones WHERE unidad = ? ORDER BY sesion', [LUnidad]);
    for LSesion in LSesiones do
      if LSesion <> LQuien then
        TBuzon.Enviar(RemitenteAvisos, LSesion, LQuien + ' ha reclamado ' + Trim(ARuta) + ' para editarlo (unidad ' +
          LUnidad + ').');
  end;
end;

class function TCoordinacion.QuienEdita(const ARuta: string; out ASesion: string; out AMinutos: Integer): Boolean;
var
  LConsulta: TFDQuery;
begin
  Result := False;
  ASesion := '';
  AMinutos := 0;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT sesion, fecha FROM reclamos WHERE ruta_minusculas = ?', [TRutas.Minusculas(Trim(ARuta))]);
    if not LConsulta.Eof then
    begin
      AMinutos := Integer(Round((Now - LConsulta.Fields[1].AsFloat) * 1440));
      // Un reclamo caducado no cuenta: el archivo ya no se considera en edición.
      if AMinutos <= MinutosReclamo then
      begin
        ASesion := LConsulta.Fields[0].AsString;
        Result := True;
      end;
    end;
    LConsulta.Close;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
  end;
end;

class procedure TCoordinacion.AvisarCambios(ATrabajoId: Integer);
var
  LNombres, LUnidades, LSesiones: TArray<string>;
  LTrabajo: string;
  LUnidad, LSesion: string;
begin
  LNombres := Lista('SELECT nombre FROM trabajos WHERE id = ?', [ATrabajoId]);
  if Length(LNombres) = 0 then
    Exit;
  LTrabajo := LNombres[0];

  LUnidades := Lista('SELECT DISTINCT s.nombre_minusculas FROM cambios c ' +
    'JOIN archivos a ON a.ruta = c.ruta AND a.trabajo_id = c.trabajo_id ' +
    'JOIN simbolos s ON s.archivo_id = a.id AND s.tipo = ''unit'' ' +
    'WHERE c.trabajo_id = ? AND c.tipo IN (''nuevo'', ''modificado'') ORDER BY 1', [ATrabajoId]);

  for LUnidad in LUnidades do
  begin
    LSesiones := Lista('SELECT sesion FROM suscripciones WHERE unidad = ? ORDER BY sesion', [LUnidad]);
    for LSesion in LSesiones do
      TBuzon.Enviar(RemitenteAvisos, LSesion, 'La unidad ' + LUnidad + ' ha cambiado en el trabajo «' + LTrabajo +
        '» (última indexación del ' + FormatDateTime('yyyy-mm-dd hh:nn', Now) + '). Si tu trabajo depende de ella, ' +
        'revísalo antes de seguir.');
  end;
end;

end.
