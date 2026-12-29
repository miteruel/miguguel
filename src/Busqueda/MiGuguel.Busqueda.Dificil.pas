// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Dificil;

interface

type
  /// <summary>Una rutina con su puntuación de dificultad y de dónde sale.</summary>
  TRutinaDificil = record
    Ruta: string;
    Nombre: string;
    Lineas: Integer;
    Usos: Integer;
    Notas: Integer;
    Puntuacion: Integer;
  end;

  /// <summary>
  /// Código difícil: rutinas largas, muy usadas y sin notas ni decisiones en su archivo. Son las que conviene
  /// entender antes de tocarlas. La puntuación es heurística y se explica en el informe.
  /// </summary>
  TCodigoDificil = class sealed
  public const
    MaxLineasSinPenalizar = 40;
  public
    class function Puntuar(ALineas, AUsos, ANotas: Integer): Integer; static;
    class function Ranking(ATrabajo, ALimite: Integer): TArray<TRutinaDificil>; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Rutas,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Math,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Ambito,
  MiGuguel.Datos.UsosVisibles,
  MiGuguel.Datos.Conexion;

const
  RutinasSql = '(''procedure'', ''function'', ''constructor'', ''destructor'')';


class function TCodigoDificil.Puntuar(ALineas, AUsos, ANotas: Integer): Integer;
begin
  // Longitud (hasta 10), uso (hasta 5) y una penalización de 5 si es larga y nadie la ha anotado.
  Result := EnsureRange(ALineas div 10, 0, 10) + EnsureRange(AUsos div 5, 0, 5);
  if (ANotas = 0) and (ALineas > MaxLineasSinPenalizar) then
    Inc(Result, 5);
end;

/// <summary>Nombres tan comunes que casan con cientos de rutinas de distintas clases: no dicen nada sobre una rutina concreta.</summary>
function EsNombreGenerico(const ANombre: string): Boolean;
const
  Genericos: array[0..11] of string = ('Create', 'Destroy', 'Free', 'Get', 'Set', 'Add', 'Clear', 'Count', 'Items',
    'Execute', 'ToString', 'Assign');
var
  I: Integer;
begin
  Result := False;
  for I := Low(Genericos) to High(Genericos) do
    if SameText(ANombre, Genericos[I]) then
      Exit(True);
end;

class function TCodigoDificil.Ranking(ATrabajo, ALimite: Integer): TArray<TRutinaDificil>;
var
  LConsulta: TFDQuery;
  LLista: TList<TRutinaDificil>;
  LRutina: TRutinaDificil;
  LUsos: TDictionary<Integer, Integer>;
begin
  LLista := TList<TRutinaDificil>.Create;
  LConsulta := TFDQuery.Create(nil);
  // Los usos visibles de cada rutina, de una pasada por trabajo: la subconsulta por rutina tardaba minutos con varios
  // trabajos grandes indexados (66 s el repositorio en una copia con 4,2 millones de referencias).
  LUsos := TUsosVisibles.DeTrabajo(ATrabajo, '''procedure'', ''function'', ''constructor'', ''destructor''');
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT a.ruta, s.nombre, s.linea_fin - s.linea_inicio + 1, s.id, ' +
        '(SELECT COUNT(*) FROM notas n WHERE n.ruta_minusculas = a.ruta_minusculas) + ' +
        '(SELECT COUNT(*) FROM decisiones d WHERE d.ruta_minusculas = a.ruta_minusculas) ' +
        'FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
        'WHERE a.trabajo_id = ? AND s.tipo IN ' + RutinasSql + TAmbito.SqlSinVendor('a'), [ATrabajo]);
      while not LConsulta.Eof do
      begin
        LRutina.Ruta := LConsulta.Fields[0].AsString;
        LRutina.Nombre := LConsulta.Fields[1].AsString;
        if not EsNombreGenerico(LRutina.Nombre) then
        begin
          LRutina.Lineas := LConsulta.Fields[2].AsInteger;
          if not LUsos.TryGetValue(LConsulta.Fields[3].AsInteger, LRutina.Usos) then
            LRutina.Usos := 0;
          LRutina.Notas := Integer(LConsulta.Fields[4].AsLargeInt);
          LRutina.Puntuacion := Puntuar(LRutina.Lineas, LRutina.Usos, LRutina.Notas);
          LLista.Add(LRutina);
        end;
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    LLista.Sort(TComparer<TRutinaDificil>.Construct(
      function(const A, B: TRutinaDificil): Integer
      begin
        Result := B.Puntuacion - A.Puntuacion;
        if Result = 0 then
          Result := CompareText(A.Nombre, B.Nombre);
      end));
    if LLista.Count > ALimite then
      LLista.Count := ALimite;
    Result := LLista.ToArray;
  finally
    LUsos.Free;
    LConsulta.Free;
    LLista.Free;
  end;
end;


end.
