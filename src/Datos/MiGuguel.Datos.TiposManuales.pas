// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.TiposManuales;

interface

type
  /// <summary>
  /// Tipo que el usuario asigna a mano a una carpeta (por ejemplo, «Juego»). Tiene prioridad sobre el tipo
  /// detectado en disco. Se guarda por ruta, igual que las notas, para sobrevivir a reindexar. Las rutas se
  /// comparan sin distinguir mayúsculas ni barra final. Cada método toma el lock de la conexión compartida.
  /// </summary>
  TTiposManuales = class sealed
  public
    /// <summary>Tipos que se pueden asignar: los del catálogo de programas.</summary>
    class function Lista: TArray<string>; static;
    class function EsValido(const ATipo: string): Boolean; static;
    /// <summary>Tipo asignado a la carpeta, o cadena vacía si no tiene.</summary>
    class function Obtener(const ARuta: string): string; static;
    /// <summary>Asigna el tipo a la carpeta. Con ATipo vacío quita la asignación. Lanza EArgumentException si no es válido.</summary>
    class procedure Fijar(const ARuta, ATipo: string); static;
  end;

implementation

uses
  MiGuguel.Nucleo.Rutas,
  MiGuguel.Nucleo.Idioma,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

const
  TiposDisponibles: array[0..12] of string = ('Aplicación web', 'Aplicación de escritorio', 'Juego', 'Educativo',
    'Herramienta', 'Plugin IDE', 'Librería', 'Framework', 'Lenguaje', 'Ejemplos', 'Especificación', 'Arquitectura',
    'Colección');

function Clave(const ARuta: string): string;
begin
  Result := TRutas.Minusculas(ExcludeTrailingPathDelimiter(ARuta));
end;

class function TTiposManuales.Lista: TArray<string>;
var
  I: Integer;
begin
  SetLength(Result, Length(TiposDisponibles));
  for I := 0 to Integer(High(TiposDisponibles)) do
    Result[I] := TiposDisponibles[I];
end;

class function TTiposManuales.EsValido(const ATipo: string): Boolean;
var
  LTipo: string;
begin
  Result := False;
  for LTipo in TiposDisponibles do
    if LTipo = ATipo then
      Exit(True);
end;

class function TTiposManuales.Obtener(const ARuta: string): string;
var
  LConsulta: TFDQuery;
begin
  Result := '';
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT tipo FROM tipos_manuales WHERE ruta_minusculas = ?', [Clave(ARuta)]);
    if not LConsulta.Eof then
      Result := LConsulta.Fields[0].AsString;
    LConsulta.Close;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
  end;
end;

class procedure TTiposManuales.Fijar(const ARuta, ATipo: string);
begin
  if (ATipo <> '') and (not EsValido(ATipo)) then
    raise EArgumentException.Create(TrF('Tipo no válido: %s', [ATipo]));
  TFabricaConexiones.Bloquear;
  try
    if ATipo = '' then
      TFabricaConexiones.Conexion.ExecSQL('DELETE FROM tipos_manuales WHERE ruta_minusculas = ?', [Clave(ARuta)])
    else
      TFabricaConexiones.Conexion.ExecSQL('INSERT OR REPLACE INTO tipos_manuales (ruta_minusculas, ruta, tipo) ' +
        'VALUES (?, ?, ?)', [Clave(ARuta), ExcludeTrailingPathDelimiter(ARuta), ATipo]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

end.
