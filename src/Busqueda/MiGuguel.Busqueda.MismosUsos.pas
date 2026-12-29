// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.MismosUsos;

// Unidades (.pas) de un trabajo que tienen exactamente los mismos usos: la misma lista de unidades, cada una en la misma
// sección (interface o implementation). Lee solo el índice (tabla dependencias). Las que no usan nada no entran: todas
// «coincidirían» sin significar nada.

interface

type
  /// <summary>Un grupo de unidades con los mismos usos. Usos: «unidad (sección)», en orden.</summary>
  TGrupoMismosUsos = record
    Usos: TArray<string>;
    Unidades: TArray<string>;
    Rutas: TArray<string>;
  end;

  TMismosUsos = class sealed
  public
    /// <summary>
    /// Grupos de dos o más unidades con los mismos usos, del trabajo ATrabajo. Solo cuentan las unidades que usan al menos
    /// AMinimoUsos unidades. Ordenados de más a menos unidades, con ALimite grupos como máximo.
    /// </summary>
    class function Buscar(ATrabajo, AMinimoUsos, ALimite: Integer): TArray<TGrupoMismosUsos>; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

type
  /// <summary>Una unidad del trabajo con sus usos ya en forma de firma.</summary>
  TUnidadUsos = record
    Id: Integer;
    Ruta: string;
    Nombre: string;
    Usos: TArray<string>;
    Firma: string;
  end;

function UnidadesDelTrabajo(ATrabajo: Integer): TArray<TUnidadUsos>;
var
  LConsulta: TFDQuery;
  LLista: TList<TUnidadUsos>;
  LUnidad: TUnidadUsos;
  LUsos: TList<string>;
  LId, LIdAnterior: Integer;
  LRuta: string;
begin
  LUnidad := Default(TUnidadUsos);
  LLista := TList<TUnidadUsos>.Create;
  LUsos := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    // Una pasada: las filas vienen ordenadas por archivo, así que cada grupo de filas es el uso de una unidad.
    LConsulta.Open(
      'SELECT d.archivo_id, LOWER(d.unidad), d.seccion, a.ruta, ' +
      '(SELECT s.nombre FROM simbolos s WHERE s.archivo_id = a.id AND s.tipo = ''unit'' LIMIT 1) ' +
      'FROM dependencias d JOIN archivos a ON a.id = d.archivo_id ' +
      'WHERE a.trabajo_id = ? AND LOWER(a.ruta) LIKE ''%.pas'' ' +
      'ORDER BY d.archivo_id, LOWER(d.unidad), d.seccion', [ATrabajo]);
    LIdAnterior := -1;
    while not LConsulta.Eof do
    begin
      LId := LConsulta.Fields[0].AsInteger;
      if LId <> LIdAnterior then
      begin
        if LIdAnterior >= 0 then
        begin
          LUnidad.Usos := LUsos.ToArray;
          LLista.Add(LUnidad);
        end;
        LUsos.Clear;
        LIdAnterior := LId;
        LRuta := LConsulta.Fields[3].AsString;
        LUnidad := Default(TUnidadUsos);
        LUnidad.Id := LId;
        LUnidad.Ruta := LRuta;
        LUnidad.Nombre := LConsulta.Fields[4].AsString;
      end;
      LUsos.Add(LConsulta.Fields[1].AsString + ' (' + LConsulta.Fields[2].AsString + ')');
      LConsulta.Next;
    end;
    LConsulta.Close;
    if LIdAnterior >= 0 then
    begin
      LUnidad.Usos := LUsos.ToArray;
      LLista.Add(LUnidad);
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LUsos.Free;
    LLista.Free;
  end;
end;

function Firma(const AUsos: TArray<string>): string;
begin
  Result := string.Join('; ', AUsos);
end;

class function TMismosUsos.Buscar(ATrabajo, AMinimoUsos, ALimite: Integer): TArray<TGrupoMismosUsos>;
var
  LUnidades: TArray<TUnidadUsos>;
  LPorFirma: TDictionary<string, TList<Integer>>;
  LIndices: TList<Integer>;
  LFirma: string;
  LGrupos: TList<TGrupoMismosUsos>;
  LGrupo: TGrupoMismosUsos;
  LUnidad: TUnidadUsos;
  I, J: Integer;
  LSalida: TArray<TGrupoMismosUsos>;
begin
  Result := nil;
  LUnidades := UnidadesDelTrabajo(ATrabajo);
  LPorFirma := TDictionary<string, TList<Integer>>.Create;
  LGrupos := TList<TGrupoMismosUsos>.Create;
  try
    for I := 0 to Integer(High(LUnidades)) do
    begin
      if Length(LUnidades[I].Usos) < AMinimoUsos then
        Continue;
      LFirma := Firma(LUnidades[I].Usos);
      if not LPorFirma.TryGetValue(LFirma, LIndices) then
      begin
        LIndices := TList<Integer>.Create;
        LPorFirma.Add(LFirma, LIndices);
      end;
      LIndices.Add(I);
    end;

    for LFirma in LPorFirma.Keys do
    begin
      LIndices := LPorFirma[LFirma];
      if LIndices.Count < 2 then
        Continue;
      LGrupo := Default(TGrupoMismosUsos);
      LGrupo.Usos := LUnidades[LIndices[0]].Usos;
      SetLength(LGrupo.Unidades, LIndices.Count);
      SetLength(LGrupo.Rutas, LIndices.Count);
      for J := 0 to Integer(LIndices.Count) - 1 do
      begin
        LUnidad := LUnidades[LIndices[J]];
        LGrupo.Unidades[J] := LUnidad.Nombre;
        LGrupo.Rutas[J] := LUnidad.Ruta;
      end;
      LGrupos.Add(LGrupo);
    end;

    // Más unidades primero; a igualdad, por nombre del primer usado, para que el orden sea estable.
    LGrupos.Sort(TComparer<TGrupoMismosUsos>.Construct(
      function(const A, B: TGrupoMismosUsos): Integer
      begin
        Result := Integer(Length(B.Unidades)) - Integer(Length(A.Unidades));
        if Result = 0 then
          Result := CompareText(Firma(A.Usos), Firma(B.Usos));
      end));

    if (ALimite > 0) and (LGrupos.Count > ALimite) then
      LGrupos.Count := ALimite;
    LSalida := LGrupos.ToArray;
    Result := LSalida;
  finally
    for LFirma in LPorFirma.Keys do
      LPorFirma[LFirma].Free;
    LPorFirma.Free;
    LGrupos.Free;
  end;
end;

end.
