// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Orden;

interface

uses
  System.Generics.Collections;

type
  /// <summary>Criterio para ordenar los resultados de Contenido y Archivos.</summary>
  TOrdenResultados = (orRelevancia, orNombre, orFecha, orTamano);

  /// <summary>Datos de un archivo que necesita el orden (los que no son la relevancia).</summary>
  TMetadatoOrden = record
    Nombre: string;
    /// <summary>Fecha tal como está en la base ('yyyy-mm-dd hh:nn:ss.zzz'): se compara como texto.</summary>
    FechaModificacion: string;
    Tamano: Int64;
  end;

  TMetadatosOrden = TDictionary<Integer, TMetadatoOrden>;

/// <summary>
/// Orden a partir del valor del parámetro «orden» de la URL. Solo se aceptan 'nombre', 'fecha' y 'tamano';
/// cualquier otro valor (vacío, desconocido, mal escrito) da relevancia.
/// </summary>
function OrdenDeTexto(const AValor: string): TOrdenResultados;

/// <summary>Valor de URL de un orden: 'relevancia', 'nombre', 'fecha' o 'tamano'.</summary>
function TextoDeOrden(AOrden: TOrdenResultados): string;

/// <summary>
/// Ordena los ids según sus metadatos. Nombre: alfabético sin distinguir mayúsculas. Fecha: más reciente primero.
/// Tamaño: más grande primero. Los empates se resuelven por id, de menor a mayor, así el orden es estable.
/// Los ids sin metadatos van al final, por id. Con orRelevancia devuelve los ids en su mismo orden.
/// </summary>
function OrdenarIds(const AIds: TArray<Integer>; const AMetadatos: TMetadatosOrden;
  AOrden: TOrdenResultados): TArray<Integer>;

implementation

uses
  System.Generics.Defaults,
  System.Math,
  System.SysUtils;

function OrdenDeTexto(const AValor: string): TOrdenResultados;
begin
  if AValor = 'nombre' then
    Result := orNombre
  else if AValor = 'fecha' then
    Result := orFecha
  else if AValor = 'tamano' then
    Result := orTamano
  else
    Result := orRelevancia;
end;

function TextoDeOrden(AOrden: TOrdenResultados): string;
begin
  case AOrden of
    orNombre: Result := 'nombre';
    orFecha: Result := 'fecha';
    orTamano: Result := 'tamano';
  else
    Result := 'relevancia';
  end;
end;

/// <summary>Compara dos ids según el orden. Siempre total: al final se desempata por id.</summary>
function CompararIds(A, B: Integer; const AMetadatos: TMetadatosOrden; AOrden: TOrdenResultados): Integer;
var
  LA, LB: TMetadatoOrden;
  LTieneA, LTieneB: Boolean;
begin
  LTieneA := AMetadatos.TryGetValue(A, LA);
  LTieneB := AMetadatos.TryGetValue(B, LB);
  if LTieneA <> LTieneB then
  begin
    // Los que tienen metadatos primero.
    if LTieneA then
      Exit(-1);
    Exit(1);
  end;
  if not LTieneA then
    Exit(CompareValue(A, B));

  case AOrden of
    orNombre:
      Result := CompareStr(LowerCase(LA.Nombre), LowerCase(LB.Nombre));
    orFecha:
      // Descendente: el de fecha mayor (más reciente) va antes.
      Result := CompareStr(LB.FechaModificacion, LA.FechaModificacion);
    orTamano:
      Result := CompareValue(LB.Tamano, LA.Tamano);
  else
    Result := 0;
  end;
  if Result = 0 then
    Result := CompareValue(A, B);
end;

function OrdenarIds(const AIds: TArray<Integer>; const AMetadatos: TMetadatosOrden;
  AOrden: TOrdenResultados): TArray<Integer>;
var
  LLista: TList<Integer>;
  I: Integer;
begin
  Result := Copy(AIds);
  if AOrden = orRelevancia then
    Exit;

  LLista := TList<Integer>.Create;
  try
    for I := 0 to Integer(Length(AIds)) - 1 do
      LLista.Add(AIds[I]);
    LLista.Sort(TComparer<Integer>.Construct(
      function(const A, B: Integer): Integer
      begin
        Result := CompararIds(A, B, AMetadatos, AOrden);
      end));
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

end.
