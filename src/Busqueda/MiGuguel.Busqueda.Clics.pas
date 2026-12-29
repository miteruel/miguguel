// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Clics;

interface

type
  /// <summary>Un archivo que ya se abrió con una consulta parecida.</summary>
  TSugerenciaClic = record
    ArchivoId: Integer;
    Ruta: string;
    Nombre: string;
    Veces: Integer;
  end;

  /// <summary>
  /// Memoria local de qué archivos se abren desde cada búsqueda. Solo se guarda en la base del índice; nada sale del equipo.
  /// </summary>
  TClics = class sealed
  public
    const
      /// <summary>Longitud máxima de una consulta guardada.</summary>
      LongitudMaximaConsulta = 200;
    /// <summary>Normaliza la consulta: sin espacios sobrantes, en minúsculas y con el tope de longitud.</summary>
    class function Normalizar(const AConsulta: string): string; static;
    /// <summary>Suma un clic del archivo para esa consulta. No hace nada si el archivo no existe.</summary>
    class procedure Registrar(const AConsulta: string; AArchivoId: Integer); static;
    /// <summary>Archivos visibles abiertos antes con esa consulta, del más usado al menos.</summary>
    class function Sugeridos(const AConsulta: string; ALimite: Integer): TArray<TSugerenciaClic>; static;
    /// <summary>Consulta de un Referer de la página de búsqueda (parámetro q), o cadena vacía.</summary>
    class function ConsultaDeReferer(const AReferer: string): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.NetEncoding,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos;

class function TClics.Normalizar(const AConsulta: string): string;
begin
  Result := LowerCase(Trim(AConsulta));
  if Length(Result) > LongitudMaximaConsulta then
    Result := Copy(Result, 1, LongitudMaximaConsulta);
end;

class procedure TClics.Registrar(const AConsulta: string; AArchivoId: Integer);
var
  LConsulta: string;
begin
  LConsulta := Normalizar(AConsulta);
  if (LConsulta = '') or (AArchivoId < 1) then
    Exit;
  TFabricaConexiones.Bloquear;
  try
    // El INSERT ... SELECT no inserta nada si el archivo ya no está: así no falla la clave foránea.
    TFabricaConexiones.Conexion.ExecSQL('INSERT INTO clics (consulta, archivo_id, veces, ultimo) ' +
      'SELECT ?, a.id, 1, datetime(''now'', ''localtime'') FROM archivos a WHERE a.id = ? ' +
      'ON CONFLICT(consulta, archivo_id) DO UPDATE SET veces = veces + 1, ultimo = excluded.ultimo',
      [LConsulta, AArchivoId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TClics.Sugeridos(const AConsulta: string; ALimite: Integer): TArray<TSugerenciaClic>;
var
  LConsulta: TFDQuery;
  LLista: TList<TSugerenciaClic>;
  LSugerencia: TSugerenciaClic;
  LTexto: string;
begin
  Result := nil;
  LTexto := Normalizar(AConsulta);
  if LTexto = '' then
    Exit;
  LLista := TList<TSugerenciaClic>.Create;
  LConsulta := TFDQuery.Create(nil);
  // Solo lee: con el cerrojo compartido, cada búsqueda esperaba al indexador.
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT c.archivo_id, a.ruta, a.nombre, c.veces FROM clics c JOIN archivos a ON a.id = c.archivo_id ' +
      'WHERE c.consulta = ? AND ' + CondicionTrabajoVisible('a.trabajo_id') +
      ' ORDER BY c.veces DESC, c.ultimo DESC LIMIT ' + IntToStr(ALimite), [LTexto]);
    while not LConsulta.Eof do
    begin
      LSugerencia.ArchivoId := LConsulta.Fields[0].AsInteger;
      LSugerencia.Ruta := LConsulta.Fields[1].AsString;
      LSugerencia.Nombre := LConsulta.Fields[2].AsString;
      LSugerencia.Veces := LConsulta.Fields[3].AsInteger;
      LLista.Add(LSugerencia);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    TFabricaConexiones.DesbloquearLectura;
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TClics.ConsultaDeReferer(const AReferer: string): string;
var
  LPosicion, LFin: Integer;
  LParametros, LParte: string;
  LPartes: TArray<string>;
begin
  Result := '';
  LPosicion := Pos('?', AReferer);
  if LPosicion = 0 then
    Exit;
  LParametros := Copy(AReferer, LPosicion + 1, MaxInt);
  LFin := Pos('#', LParametros);
  if LFin > 0 then
    LParametros := Copy(LParametros, 1, LFin - 1);
  LPartes := LParametros.Split(['&']);
  for LParte in LPartes do
    if LParte.StartsWith('q=') then
      Exit(Normalizar(TNetEncoding.URL.Decode(Copy(LParte, 3, MaxInt)).Replace('+', ' ')));
end;

end.
