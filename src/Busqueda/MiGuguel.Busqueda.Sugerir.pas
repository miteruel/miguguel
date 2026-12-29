// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Sugerir;

interface

uses
  System.SysUtils;

type
  /// <summary>Un nombre de símbolo que se sugiere al escribir en el buscador, con su tipo tal cual está en simbolos.</summary>
  TSugerenciaSimbolo = record
    Nombre: string;
    Tipo: string;
  end;

  /// <summary>
  /// Sugerencias de nombres de símbolos por prefijo. Usa el índice ix_simbolos_nombre (rango sobre nombre_minusculas),
  /// nunca LIKE: así % y _ son caracteres literales y el índice sirve.
  /// </summary>
  TSugerirSimbolos = class sealed
  public const
    /// <summary>Sugerencias máximas que se devuelven.</summary>
    MaxSugerencias = 10;
    /// <summary>Prefijo mínimo: con menos letras no se sugiere nada.</summary>
    MinPrefijo = 2;
    /// <summary>Prefijo máximo: más largo no se sugiere nada.</summary>
    MaxPrefijo = 100;
  public
    /// <summary>
    /// Límite superior exclusivo del rango de un prefijo: el prefijo con su último carácter incrementado en uno.
    /// Si el prefijo acaba en caracteres U+FFFF, se descartan y se incrementa el anterior. Devuelve '' si no hay
    /// límite posible (prefijo de solo U+FFFF).
    /// </summary>
    class function LimiteSuperior(const APrefijo: string): string; static;
    /// <summary>
    /// Nombres de símbolos que empiezan por APrefijo (sin distinguir mayúsculas), sin repetidos y como máximo
    /// MaxSugerencias. Ordenados por usos (referencias de ese nombre) y, con empate, alfabéticamente. ARaiz, si no
    /// está vacía, limita a los símbolos de ese trabajo. Toma el lock de la conexión.
    /// </summary>
    class function Sugerir(const APrefijo, ARaiz: string): TArray<TSugerenciaSimbolo>; static;
  end;

implementation

uses
  System.Generics.Collections,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

const
  // Primero se toman los candidatos en orden de índice (alfabético) y solo después se cuentan sus usos. Contar los
  // usos de todo el rango obligaría a una subconsulta por cada fila: con 100.000 símbolos un prefijo corto tardaba
  // más de un segundo. Así el coste es el de 500 búsquedas por índice.
  // Se usa ? para los límites del rango y, opcionalmente, para el nombre del trabajo.
  SqlSugerir =
    'SELECT c.nombre, c.tipo, (SELECT COUNT(*) FROM referencias r WHERE r.nombre = c.nombre_minusculas) AS usos ' +
    'FROM (SELECT DISTINCT s.nombre_minusculas, s.nombre, s.tipo FROM simbolos s ' +
    'WHERE s.nombre_minusculas >= ? AND s.nombre_minusculas < ? ' +
    'AND s.archivo_id IN (SELECT a.id FROM archivos a WHERE a.trabajo_id IN (SELECT id FROM trabajos WHERE visible = 1))';
  CondicionRaiz =
    ' AND EXISTS (SELECT 1 FROM archivos a JOIN trabajos t ON t.id = a.trabajo_id ' +
    'WHERE a.id = s.archivo_id AND t.nombre = ? COLLATE NOCASE)';
  // Candidatos alfabéticos que se miran: con más nombres que este en el prefijo, los que tienen más usos
  // fuera de los primeros candidatos no entran (límite documentado).
  LimiteCandidatos = 500;

class function TSugerirSimbolos.LimiteSuperior(const APrefijo: string): string;
var
  LPosicion: Integer;
begin
  Result := APrefijo;
  LPosicion := Integer(Length(Result));
  while (LPosicion > 0) and (Ord(Result[LPosicion]) = $FFFF) do
    Dec(LPosicion);
  if LPosicion = 0 then
    Exit('');
  SetLength(Result, LPosicion);
  Result[LPosicion] := Char(Ord(Result[LPosicion]) + 1);
end;

class function TSugerirSimbolos.Sugerir(const APrefijo, ARaiz: string): TArray<TSugerenciaSimbolo>;
var
  LPrefijo, LTope, LSql, LClave: string;
  LConsulta: TFDQuery;
  LLista: TList<TSugerenciaSimbolo>;
  LVistos: TDictionary<string, Boolean>;
  LSugerencia: TSugerenciaSimbolo;
begin
  Result := nil;
  LPrefijo := LowerCase(Trim(APrefijo));
  if (Integer(Length(LPrefijo)) < MinPrefijo) or (Integer(Length(LPrefijo)) > MaxPrefijo) then
    Exit;
  LTope := LimiteSuperior(LPrefijo);
  if LTope = '' then
    Exit;

  LSql := SqlSugerir;
  if ARaiz <> '' then
    LSql := LSql + CondicionRaiz;
  LSql := LSql + ' ORDER BY s.nombre_minusculas LIMIT ' + IntToStr(LimiteCandidatos) +
    ') c ORDER BY usos DESC, c.nombre_minusculas';

  LLista := TList<TSugerenciaSimbolo>.Create;
  LVistos := TDictionary<string, Boolean>.Create;
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        if ARaiz <> '' then
          LConsulta.Open(LSql, [LPrefijo, LTope, ARaiz])
        else
          LConsulta.Open(LSql, [LPrefijo, LTope]);
        while not LConsulta.Eof do
        begin
          LSugerencia.Nombre := LConsulta.Fields[0].AsString;
          LSugerencia.Tipo := LConsulta.Fields[1].AsString;
          LClave := LowerCase(LSugerencia.Nombre);
          // Un mismo nombre puede aparecer con varios tipos: se queda el primero (el de más usos).
          if not LVistos.ContainsKey(LClave) then
          begin
            LVistos.Add(LClave, True);
            LLista.Add(LSugerencia);
          end;
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.Desbloquear;
    end;

    if Integer(LLista.Count) > MaxSugerencias then
      LLista.Count := MaxSugerencias;
    Result := LLista.ToArray;
  finally
    LVistos.Free;
    LLista.Free;
  end;
end;

end.
