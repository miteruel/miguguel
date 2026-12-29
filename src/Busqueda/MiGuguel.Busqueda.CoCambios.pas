// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.CoCambios;

interface

type
  /// <summary>Dos archivos que cambian en las mismas indexaciones, con cuántas veces y la última.</summary>
  TParCambio = record
    Ruta1: string;
    Ruta2: string;
    Veces: Integer;
    Ultima: string;
  end;

  /// <summary>
  /// Cambios juntos: archivos que se modifican en la misma indexación una y otra vez sin que una unidad use a la
  /// otra. Es la señal de un límite mal puesto: dos cosas que cambian juntas deberían estar en el mismo sitio o
  /// separarse con una interfaz. Usa el historial de cada indexación (cambios_historial) y el grafo de uses del trabajo.
  /// </summary>
  TCoCambios = class sealed
  public const
    /// <summary>Un par solo cuenta si ha cambiado junto al menos en tantas indexaciones.</summary>
    MinimoVeces = 2;
    MaxPares = 50;
    /// <summary>
    /// Una indexación que cambia más archivos que esto (la primera carga, un refactor masivo) no dice qué cambia junto,
    /// y emparejar sus archivos es cuadrático: con 4400 archivos son diez millones de pares. Se ignora.
    /// </summary>
    MaxArchivosPorCorrida = 200;
  public
    /// <summary>Parejas de un trabajo, por id (historial) y nombre (grafo de uses: mismo criterio que TGrafoUnidades.Cargar).</summary>
    class function Pares(ATrabajoId: Integer; const ANombreTrabajo: string): TArray<TParCambio>; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Busqueda.Grafo,
  MiGuguel.Datos.Conexion;

/// <summary>Nombre de la unidad de un archivo: su nombre sin extensión, en minúsculas.</summary>
function NombreUnidad(const ARuta: string): string;
begin
  Result := LowerCase(ChangeFileExt(ExtractFileName(ARuta), ''));
end;

/// <summary>
/// Condición SQL: solo cuentan los archivos de código (.pas y .dfm) fuera de tests\. Los ficheros de registro (MiGuguel.dpr,
/// las listas de herramientas, la documentación) cambian con casi cualquier función nueva y tapan los límites reales.
/// </summary>
function SqlCodigo(const AColumna: string): string;
begin
  Result := '(LOWER(' + AColumna + ') LIKE ''%.pas'' OR LOWER(' + AColumna + ') LIKE ''%.dfm'') AND LOWER(' + AColumna +
    ') NOT LIKE ''%\tests\%''';
end;
/// <summary>Clave de una pareja de unidades, independiente del orden.</summary>
function ClaveParejas(const A, B: string): string;
begin
  if A < B then
    Result := A + '|' + B
  else
    Result := B + '|' + A;
end;

class function TCoCambios.Pares(ATrabajoId: Integer; const ANombreTrabajo: string): TArray<TParCambio>;
var
  LConsulta: TFDQuery;
  LCandidatos: TList<TParCambio>;
  LResultado: TList<TParCambio>;
  LEnlazadas: TDictionary<string, Boolean>;
  LGrafo: TGrafoUnidades;
  LArista: TAristaUnidad;
  LPar: TParCambio;
begin
  LCandidatos := TList<TParCambio>.Create;
  LResultado := TList<TParCambio>.Create;
  LEnlazadas := TDictionary<string, Boolean>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open(
        'SELECT a.ruta, b.ruta, COUNT(*), MAX(a.fecha) FROM cambios_historial a ' +
        'JOIN cambios_historial b ON b.trabajo_id = a.trabajo_id AND b.corrida = a.corrida AND b.ruta > a.ruta ' +
        'WHERE a.trabajo_id = ? AND ' + SqlCodigo('a.ruta') + ' AND ' + SqlCodigo('b.ruta') + ' AND a.corrida IN (SELECT corrida FROM cambios_historial WHERE trabajo_id = ? ' +
        'GROUP BY corrida HAVING COUNT(*) <= ?) ' +
        'GROUP BY a.ruta, b.ruta HAVING COUNT(*) >= ? ' +
        'ORDER BY COUNT(*) DESC, a.ruta, b.ruta LIMIT ?',
        [ATrabajoId, ATrabajoId, MaxArchivosPorCorrida, MinimoVeces, MaxPares * 4]);
      while not LConsulta.Eof do
      begin
        LPar.Ruta1 := LConsulta.Fields[0].AsString;
        LPar.Ruta2 := LConsulta.Fields[1].AsString;
        LPar.Veces := LConsulta.Fields[2].AsInteger;
        LPar.Ultima := LConsulta.Fields[3].AsString;
        LCandidatos.Add(LPar);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.Desbloquear;
    end;

    // Las parejas enlazadas por uses (en cualquier sentido) no son sorpresas: se descartan.
    LGrafo := TGrafoUnidades.Cargar(ANombreTrabajo);
    try
      for LArista in LGrafo.Aristas do
        LEnlazadas.AddOrSetValue(ClaveParejas(LowerCase(LArista.Desde), LowerCase(LArista.Hacia)), True);
    finally
      LGrafo.Free;
    end;

    for LPar in LCandidatos do
    begin
      // Dos archivos de la misma unidad (.pas y .dfm, por ejemplo) no son un límite mal puesto.
      if NombreUnidad(LPar.Ruta1) = NombreUnidad(LPar.Ruta2) then
        Continue;
      if LEnlazadas.ContainsKey(ClaveParejas(NombreUnidad(LPar.Ruta1), NombreUnidad(LPar.Ruta2))) then
        Continue;
      LResultado.Add(LPar);
      if LResultado.Count >= MaxPares then
        Break;
    end;
    Result := LResultado.ToArray;
  finally
    LEnlazadas.Free;
    LResultado.Free;
    LCandidatos.Free;
    LConsulta.Free;
  end;
end;

end.
