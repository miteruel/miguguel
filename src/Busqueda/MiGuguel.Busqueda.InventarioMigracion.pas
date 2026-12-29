// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.InventarioMigracion;

// Inventario para migrar un trabajo a otro lenguaje o framework: cuántas unidades, clases, rutinas, formularios y pruebas
// tiene, y qué unidades externas usa, agrupadas, con una pista de lo que implica cada grupo al migrar. Las pistas son
// orientativas: lo que no tiene equivalente hay que decidir cómo reemplazarlo, no se traduce solo. Solo lee.

interface

uses
  MiGuguel.Datos.Trabajos;

type
  TInventarioMigracion = class sealed
  public
    /// <summary>Grupo y pista de una unidad externa, por su primer segmento (Vcl.Forms → interfaz gráfica). Función pura.</summary>
    class function Pista(const AUnidad: string; out AGrupo: string): string; static;
    /// <summary>Informe en Markdown: tamaño del trabajo y dependencias externas agrupadas.</summary>
    class function Informe(const ATrabajo: TTrabajo): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Nucleo.Idioma;

const
  // Orden de los grupos en el informe: primero lo que más cuesta migrar.
  OrdenGrupos: array[0..6] of string = ('Interfaz gráfica', 'Web', 'Acceso a datos', 'API de Windows',
    'Serialización', 'RTL', 'Otras');
  MaximoExternas = 300;

/// <summary>Nombre de un grupo de OrdenGrupos para el informe, en el idioma del hilo. El grupo en sí es una clave.</summary>
function TituloGrupo(const AGrupo: string): string;
begin
  if AGrupo = 'Interfaz gráfica' then
    Result := Tr('Interfaz gráfica')
  else if AGrupo = 'Acceso a datos' then
    Result := Tr('Acceso a datos')
  else if AGrupo = 'API de Windows' then
    Result := Tr('API de Windows')
  else if AGrupo = 'Serialización' then
    Result := Tr('Serialización')
  else if AGrupo = 'Otras' then
    Result := Tr('Otras')
  else
    Result := AGrupo;
end;

type
  TExterna = record
    Unidad: string;
    Archivos: Int64;
    Grupo: string;
    Pista: string;
  end;

/// <summary>Un número de una consulta de un solo valor, con el trabajo como único parámetro.</summary>
function Contar(const ASql: string; AId: Integer): Int64;
var
  LConsulta: TFDQuery;
begin
  Result := 0;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open(ASql, [AId]);
    if not LConsulta.Eof then
      Result := LConsulta.Fields[0].AsLargeInt;
    LConsulta.Close;
  finally
    TFabricaConexiones.DesbloquearLectura;
    LConsulta.Free;
  end;
end;

class function TInventarioMigracion.Pista(const AUnidad: string; out AGrupo: string): string;
var
  LRaiz: string;
  P: Integer;
begin
  LRaiz := LowerCase(AUnidad);
  P := Pos('.', LRaiz);
  if P > 0 then
    LRaiz := Copy(LRaiz, 1, P - 1);

  if (LRaiz = 'vcl') or (LRaiz = 'fmx') then
  begin
    AGrupo := 'Interfaz gráfica';
    Result := Tr('Rehacer las pantallas con el framework de destino. Los formularios .dfm no tienen equivalente ' +
        'directo.');
  end
  else if LRaiz = 'web' then
  begin
    AGrupo := 'Web';
    Result := Tr('WebBroker solo existe en Delphi: el servidor y las rutas hay que rehacerlos en el framework ' +
        'web de destino.');
  end
  else if (LRaiz = 'firedac') or (LRaiz = 'data') then
  begin
    AGrupo := 'Acceso a datos';
    Result := Tr('Hay que elegir el acceso a datos de destino y revisar el SQL específico de cada motor.');
  end
  else if (LRaiz = 'winapi') or (LRaiz = 'windows') then
  begin
    AGrupo := 'API de Windows';
    Result := Tr('Llamadas a la API de Windows: buscar equivalente en la plataforma de destino o encapsularlas.');
  end
  else if (LRaiz = 'xml') or (LRaiz = 'json') then
  begin
    AGrupo := 'Serialización';
    Result := Tr('Equivalente directo en casi todos los lenguajes; cambia la API, no la idea.');
  end
  else if LRaiz = 'system' then
  begin
    AGrupo := 'RTL';
    Result := Tr('Suele tener equivalente en la biblioteca estándar del lenguaje de destino.');
  end
  else
  begin
    AGrupo := 'Otras';
    Result := Tr('Revisar a mano: librería de terceros o unidad del proyecto sin clasificar.');
  end;
end;

class function TInventarioMigracion.Informe(const ATrabajo: TTrabajo): string;
var
  LPropias: TDictionary<string, Boolean>;
  LConsulta: TFDQuery;
  LExternas: TList<TExterna>;
  LExterna: TExterna;
  LTexto: TStringBuilder;
  LPista: string;
  LNombre: string;
  LOrden: string;
  I: Integer;
  LEncontradas: Boolean;
begin
  LPropias := TDictionary<string, Boolean>.Create;
  LExternas := TList<TExterna>.Create;
  LTexto := TStringBuilder.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    // Unidades del propio trabajo: lo que no esté aquí es externo.
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT DISTINCT s.nombre_minusculas FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
        'WHERE a.trabajo_id = ' + IntToStr(ATrabajo.Id) + ' AND s.tipo = ''unit''');
      while not LConsulta.Eof do
      begin
        LPropias.AddOrSetValue(LConsulta.Fields[0].AsString, True);
        LConsulta.Next;
      end;
      LConsulta.Close;

      LConsulta.Open('SELECT d.unidad, COUNT(DISTINCT d.archivo_id) FROM dependencias d ' +
        'JOIN archivos a ON a.id = d.archivo_id WHERE a.trabajo_id = ' + IntToStr(ATrabajo.Id) + ' ' +
        'GROUP BY d.unidad ORDER BY COUNT(DISTINCT d.archivo_id) DESC LIMIT ' + IntToStr(MaximoExternas));
      while not LConsulta.Eof do
      begin
        LNombre := LConsulta.Fields[0].AsString;
        if not LPropias.ContainsKey(LowerCase(LNombre)) then
        begin
          LExterna.Unidad := LNombre;
          LExterna.Archivos := LConsulta.Fields[1].AsLargeInt;
          LExterna.Pista := TInventarioMigracion.Pista(LNombre, LExterna.Grupo);
          LExternas.Add(LExterna);
        end;
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;

    LTexto.AppendLine(TrF('# Inventario de migración: %s', [ATrabajo.Nombre]));
    LTexto.AppendLine;
    LTexto.AppendLine(Tr('## Tamaño del código propio'));
    LTexto.AppendLine(TrF('- Unidades: %d', [LPropias.Count]));
    LTexto.AppendLine(TrF('- Clases: %d', [Contar(
      'SELECT COUNT(*) FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
      'WHERE a.trabajo_id = ? AND s.tipo = ''clase''', ATrabajo.Id)]));
    LTexto.AppendLine(TrF('- Rutinas: %d', [Contar(
      'SELECT COUNT(*) FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
      'WHERE a.trabajo_id = ? AND s.tipo IN (''procedure'', ''function'', ''constructor'', ''destructor'')', ATrabajo.Id)]));
    LTexto.AppendLine(TrF('- Formularios (.dfm/.fmx): %d', [Contar(
      'SELECT COUNT(*) FROM archivos WHERE trabajo_id = ? AND LOWER(extension) IN (''dfm'', ''fmx'')', ATrabajo.Id)]));
    LTexto.AppendLine(TrF('- Unidades de prueba (nombre con «test»): %d', [Contar(
      'SELECT COUNT(DISTINCT s.nombre_minusculas) FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
      'WHERE a.trabajo_id = ? AND s.tipo = ''unit'' AND s.nombre_minusculas LIKE ''%test%''', ATrabajo.Id)]));
    LTexto.AppendLine;

    LTexto.AppendLine(Tr('## Dependencias externas por grupo'));
    if LExternas.Count = 0 then
      LTexto.AppendLine(Tr('No usa unidades externas que el índice conozca.'))
    else
      for LOrden in OrdenGrupos do
      begin
        LEncontradas := False;
        for I := 0 to Integer(LExternas.Count) - 1 do
        begin
          LExterna := LExternas[I];
          if LExterna.Grupo <> LOrden then
            Continue;
          if not LEncontradas then
          begin
            LEncontradas := True;
            LPista := LExterna.Pista;
            LTexto.AppendLine;
            LTexto.AppendLine('### ' + TituloGrupo(LOrden));
            LTexto.AppendLine(LPista);
          end;
          LTexto.AppendLine(TrF('- `%s` (en %d archivos)', [LExterna.Unidad, LExterna.Archivos]));
        end;
      end;

    Result := LTexto.ToString;
  finally
    LConsulta.Free;
    LTexto.Free;
    LExternas.Free;
    LPropias.Free;
  end;
end;

end.
