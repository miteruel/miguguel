// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Glosario;

interface

type
  /// <summary>Un tipo (clase, record o interfaz) del código indexado, con cuántas veces se nombra.</summary>
  TTerminoGlosario = record
    Nombre: string;
    Ruta: string;
    Usos: Integer;
  end;

  /// <summary>
  /// Glosario del proyecto: los tipos del código ordenados por cuántas veces se usan, para que quien llega a un
  /// proyecto aprenda primero el vocabulario del equipo. Solo trabajos visibles.
  /// </summary>
  TGlosario = class sealed
  public const
    MaxResultados = 50;
  public
    /// <summary>Términos cuyo nombre contiene AFiltro (sin distinguir mayúsculas). Vacío: los más usados.</summary>
    class function Terminos(const AFiltro: string; const ARaiz: string = ''): TArray<TTerminoGlosario>; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.StrUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos;

/// <summary>Escapa % y _ para usarlos con LIKE ... ESCAPE '~'.</summary>
function EscaparLike(const ATexto: string): string;
begin
  Result := StringReplace(ATexto, '~', '~~', [rfReplaceAll]);
  Result := StringReplace(Result, '%', '~%', [rfReplaceAll]);
  Result := StringReplace(Result, '_', '~_', [rfReplaceAll]);
end;

class function TGlosario.Terminos(const AFiltro, ARaiz: string): TArray<TTerminoGlosario>;
var
  LConsulta: TFDQuery;
  LLista: TList<TTerminoGlosario>;
  LTermino: TTerminoGlosario;
  LFiltro: string;
  LSql: string;
begin
  LFiltro := LowerCase(Trim(AFiltro));
  // Sin vendor: el código de terceros no es vocabulario del equipo, y sus usos tampoco cuentan.
  // Con root, los usos se cuentan solo dentro de ese trabajo: si no, el mismo nombre en otro trabajo suma sus usos.
  LSql := 'SELECT s.nombre, a.ruta, (SELECT COUNT(*) FROM referencias r JOIN archivos ra ON ra.id = r.archivo_id ' +
    'WHERE r.nombre = s.nombre_minusculas AND ra.ruta_minusculas NOT LIKE ''%\vendor\%''' +
    IfThen(ARaiz <> '', ' AND ra.trabajo_id = a.trabajo_id', '') + ') AS usos ' +
    'FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
    'WHERE s.tipo IN (''clase'', ''record'', ''interfaz'') AND a.ruta_minusculas NOT LIKE ''%\vendor\%'' AND ' +
    CondicionTrabajoVisible('a.trabajo_id');
  if LFiltro <> '' then
    LSql := LSql + ' AND s.nombre_minusculas LIKE ? ESCAPE ''~''';
  // Con root, solo el vocabulario de ese trabajo: sin esto, un trabajo mezclaba los términos de los demás.
  if ARaiz <> '' then
    LSql := LSql + ' AND a.trabajo_id IN (SELECT id FROM trabajos WHERE nombre = ? COLLATE NOCASE)';
  // Un tipo declarado dos veces en la misma unidad (por ejemplo un adelanto de clase) es un solo término.
  LSql := LSql + ' GROUP BY s.nombre, a.ruta ORDER BY usos DESC, s.nombre LIMIT ' + IntToStr(MaxResultados);

  LLista := TList<TTerminoGlosario>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    if (LFiltro = '') and (ARaiz = '') then
      LConsulta.Open(LSql)
    else if ARaiz = '' then
      LConsulta.Open(LSql, ['%' + EscaparLike(LFiltro) + '%'])
    else if LFiltro = '' then
      LConsulta.Open(LSql, [ARaiz])
    else
      LConsulta.Open(LSql, ['%' + EscaparLike(LFiltro) + '%', ARaiz]);
    while not LConsulta.Eof do
    begin
      LTermino.Nombre := LConsulta.Fields[0].AsString;
      LTermino.Ruta := LConsulta.Fields[1].AsString;
      LTermino.Usos := Integer(LConsulta.Fields[2].AsLargeInt);
      LLista.Add(LTermino);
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
