// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Firmas;

interface

type
  /// <summary>Una rutina cuya firma contiene el texto buscado.</summary>
  TFirmaEncontrada = record
    Ruta: string;
    Linea: Integer;
    Nombre: string;
    Firma: string;
  end;

  /// <summary>Una rutina pública (declarada en la sección interface) que ningún otro archivo usa.</summary>
  TPuntoEntrada = record
    Ruta: string;
    Linea: Integer;
    Nombre: string;
  end;

  /// <summary>
  /// Consultas sobre las rutinas indexadas: buscar por parte de su firma (nombre, parámetros o tipo de retorno) y
  /// listar las rutinas públicas que ningún otro archivo usa. Son de solo lectura y cada una toma el lock de la
  /// conexión compartida. Las pistas de «punto de entrada» son heurísticas: una rutina llamada desde una ruta web,
  /// un evento de formulario o por reflexión aparece aunque sí se use.
  /// </summary>
  TFirmas = class sealed
  public const
    MaxResultados = 200;
    ResultadosPorDefecto = 20;
  public
    /// <summary>
    /// Rutinas del trabajo cuya firma contiene ATexto, sin distinguir mayúsculas. Un texto vacío no devuelve nada.
    /// ALimite se acota a 1..MaxResultados. ATipo vacío busca en rutinas (procedure, function, constructor, destructor);
    /// si no, solo en símbolos de ese tipo exacto (por ejemplo clase o record). APagina empieza en 1.
    /// </summary>
    class function Buscar(ATrabajoId: Integer; const ATexto: string; ALimite: Integer; const ATipo: string = '';
      APagina: Integer = 1): TArray<TFirmaEncontrada>; static;
    /// <summary>
    /// La firma sin los espacios de junto a «<», «>» y «,» (a los dos lados de la coma). El analizador guarda los genéricos separados
    /// («TArray < string >») y quien busca escribe «TArray<string>»: Buscar compara las dos formas así normalizadas.
    /// </summary>
    class function NormalizarFirma(const ATexto: string): string; static;
    /// <summary>
    /// Rutinas declaradas en interface de algún archivo del trabajo cuyo nombre no aparece en ningún otro archivo.
    /// </summary>
    class function PuntosEntrada(ATrabajoId: Integer; ALimite: Integer): TArray<TPuntoEntrada>; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Math,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

const
  RutinasSql = '(''procedure'', ''function'', ''constructor'', ''destructor'')';
  /// <summary>La columna firma normalizada como en TFirmas.NormalizarFirma (un espacio a cada lado, como la guarda el analizador).</summary>
  FirmaNormalizadaSql = 'REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(s.firma, '' <'', ''<''), ''< '', ''<''), '' >'', ''>''), '' ,'', '',''), '', '', '','')';

/// <summary>Escapa % y _ (y la propia barra) para un LIKE con ESCAPE '\'.</summary>
function EscaparLike(const ATexto: string): string;
begin
  Result := StringReplace(ATexto, '\', '\\', [rfReplaceAll]);
  Result := StringReplace(Result, '%', '\%', [rfReplaceAll]);
  Result := StringReplace(Result, '_', '\_', [rfReplaceAll]);
end;

function LimiteAcotado(ALimite: Integer): Integer;
begin
  Result := ALimite;
  if Result < 1 then
    Result := 1;
  if Result > TFirmas.MaxResultados then
    Result := TFirmas.MaxResultados;
end;

class function TFirmas.NormalizarFirma(const ATexto: string): string;
var
  LAnterior: string;
begin
  Result := ATexto;
  repeat
    LAnterior := Result;
    Result := Result.Replace(' <', '<').Replace('< ', '<').Replace(' >', '>').Replace(' ,', ',').Replace(', ', ',');
  until Result = LAnterior;
end;

class function TFirmas.Buscar(ATrabajoId: Integer; const ATexto: string; ALimite: Integer; const ATipo: string;
  APagina: Integer): TArray<TFirmaEncontrada>;
var
  LConsulta: TFDQuery;
  LLista: TList<TFirmaEncontrada>;
  LRegistro: TFirmaEncontrada;
  LFiltroTipo: string;
  LDesplazamiento: Integer;
begin
  SetLength(Result, 0);
  if Trim(ATexto) = '' then
    Exit;
  // El tipo se pasa como parámetro, nunca concatenado; el desplazamiento es un entero acotado.
  if ATipo = '' then
    LFiltroTipo := 's.tipo IN ' + RutinasSql
  else
    LFiltroTipo := 's.tipo = ?';
  LDesplazamiento := (Max(APagina, 1) - 1) * LimiteAcotado(ALimite);
  LConsulta := TFDQuery.Create(nil);
  LLista := TList<TFirmaEncontrada>.Create;
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      if ATipo = '' then
        LConsulta.Open('SELECT a.ruta, s.linea_inicio, s.nombre, s.firma FROM simbolos s ' +
          'JOIN archivos a ON a.id = s.archivo_id ' +
          'WHERE a.trabajo_id = ? AND ' + LFiltroTipo + ' AND ' + FirmaNormalizadaSql + ' LIKE ? ESCAPE ''\'' ' +
          'ORDER BY a.ruta, s.linea_inicio LIMIT ' + IntToStr(LimiteAcotado(ALimite)) + ' OFFSET ' + IntToStr(LDesplazamiento),
          [ATrabajoId, '%' + EscaparLike(NormalizarFirma(Trim(ATexto))) + '%'])
      else
        LConsulta.Open('SELECT a.ruta, s.linea_inicio, s.nombre, s.firma FROM simbolos s ' +
          'JOIN archivos a ON a.id = s.archivo_id ' +
          'WHERE a.trabajo_id = ? AND ' + LFiltroTipo + ' AND ' + FirmaNormalizadaSql + ' LIKE ? ESCAPE ''\'' ' +
          'ORDER BY a.ruta, s.linea_inicio LIMIT ' + IntToStr(LimiteAcotado(ALimite)) + ' OFFSET ' + IntToStr(LDesplazamiento),
          [ATrabajoId, ATipo, '%' + EscaparLike(NormalizarFirma(Trim(ATexto))) + '%']);
      while not LConsulta.Eof do
      begin
        LRegistro.Ruta := LConsulta.Fields[0].AsString;
        LRegistro.Linea := LConsulta.Fields[1].AsInteger;
        LRegistro.Nombre := LConsulta.Fields[2].AsString;
        LRegistro.Firma := LConsulta.Fields[3].AsString;
        LLista.Add(LRegistro);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.Desbloquear;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
    LConsulta.Free;
  end;
end;

class function TFirmas.PuntosEntrada(ATrabajoId: Integer; ALimite: Integer): TArray<TPuntoEntrada>;
var
  LConsulta: TFDQuery;
  LLista: TList<TPuntoEntrada>;
  LRegistro: TPuntoEntrada;
begin
  LConsulta := TFDQuery.Create(nil);
  LLista := TList<TPuntoEntrada>.Create;
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT a.ruta, s.linea_inicio, s.nombre FROM simbolos s ' +
        'JOIN archivos a ON a.id = s.archivo_id ' +
        'WHERE a.trabajo_id = ? AND s.publico = 1 AND s.tipo IN ' + RutinasSql + ' ' +
        'AND NOT EXISTS (SELECT 1 FROM referencias r WHERE r.nombre = s.nombre_minusculas AND r.archivo_id <> s.archivo_id) ' +
        'ORDER BY a.ruta, s.linea_inicio LIMIT ?',
        [ATrabajoId, LimiteAcotado(ALimite)]);
      while not LConsulta.Eof do
      begin
        LRegistro.Ruta := LConsulta.Fields[0].AsString;
        LRegistro.Linea := LConsulta.Fields[1].AsInteger;
        LRegistro.Nombre := LConsulta.Fields[2].AsString;
        LLista.Add(LRegistro);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.Desbloquear;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
    LConsulta.Free;
  end;
end;

end.
