// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Instantaneas;

interface

uses
  FireDAC.Comp.Client,
  System.SysUtils;

type
  /// <summary>Cómo estaba una rutina en una indexación: su firma y cuántas llamadas la usan desde tests.</summary>
  TPuntoRastro = record
    Corrida: string;
    Firma: string;
    UsosTests: Integer;
  end;

  /// <summary>
  /// El rastro de una sola rutina: la del archivo Ruta y, si en ese archivo hay varias con el mismo nombre (métodos de
  /// clases distintas, sobrecargas), la Orden-ésima de ellas (empieza en 1).
  /// </summary>
  TRastroRutina = record
    Ruta: string;
    Orden: Integer;
    Puntos: TArray<TPuntoRastro>;
  end;

  /// <summary>Cuántas rutinas tenía un trabajo en una indexación y cuántas llamaba algún test.</summary>
  TPuntoCobertura = record
    Corrida: string;
    Total: Integer;
    ConTest: Integer;
  end;

  /// <summary>
  /// Foto de las rutinas de cada indexación. Permite ver cómo cambia la firma de una rutina con el tiempo y si la
  /// cobertura aproximada (llamadas desde tests) sube o baja. Se guardan las últimas MaxCorridas indexaciones.
  /// </summary>
  TInstantaneas = class sealed
  public const
    MaxCorridas = 30;
    /// <summary>Archivos por paso al guardar la foto: entre un paso y otro se suelta el lock.</summary>
    ArchivosPorPaso = 50;
  public
    /// <summary>
    /// Guarda la foto de la indexación ACorrida. Toma el lock por su cuenta en pasos cortos (usos en tests, luego
    /// las rutinas de ArchivosPorPaso archivos cada vez, luego el recorte de corridas antiguas), así que conviene
    /// llamarla sin el lock ni una transacción abiertos: con ellos funciona igual, pero no suelta nada entre pasos.
    /// Mientras se guarda, la corrida nueva puede verse a medias.
    /// </summary>
    class procedure Registrar(AConexion: TFDConnection; ATrabajo: Integer; const ACorrida: string); static;
    /// <summary>Firma y usos de una rutina (por su nombre, sin clase) en cada indexación guardada, de la más antigua.</summary>
    class function Rastro(ATrabajo: Integer; const ANombre: string): TArray<TPuntoRastro>; static;
    /// <summary>
    /// Como Rastro, pero separado por rutina: el nombre se guarda sin clase, y varias rutinas distintas pueden llamarse
    /// igual («Texto» en tres unidades). Juntas parecían una sola rutina que cambiaba de firma en cada indexación. Se
    /// separan por archivo y, dentro de un archivo, por el orden en que aparecen. Ordenado por ruta. La declaración de
    /// una rutina (en interface o en la clase, sin cuerpo) y su implementación son la misma rutina: en cada archivo e
    /// indexación se cuentan solo las que tienen cuerpo, salvo que haya más sin cuerpo que con él (abstractas, external).
    /// Los formularios (.dfm, .fmx) no cuentan: su «rutina» es la asignación de un evento.
    /// </summary>
    class function RastroPorSitio(ATrabajo: Integer; const ANombre: string): TArray<TRastroRutina>; static;
    /// <summary>Cobertura aproximada de las últimas AUltimas indexaciones, de la más antigua a la más reciente.</summary>
    class function Cobertura(ATrabajo, AUltimas: Integer): TArray<TPuntoCobertura>; static;
  end;

implementation

uses
  System.Generics.Collections,
  MiGuguel.Datos.Conexion;

class procedure TInstantaneas.Registrar(AConexion: TFDConnection; ATrabajo: Integer; const ACorrida: string);
var
  LTabla: string;
  LConsulta: TFDQuery;
  LIds, LIdsTests: TList<Integer>;
  I, J, LFin: Integer;
  LLista: string;
begin
  // Tabla temporal propia del trabajo: dos trabajos que se indexan a la vez comparten la conexión.
  LTabla := 'temp.usos_tests_' + IntToStr(ATrabajo);
  LIds := TList<Integer>.Create;
  LIdsTests := TList<Integer>.Create;
  try
    TFabricaConexiones.Bloquear;
    try
      AConexion.ExecSQL('DROP TABLE IF EXISTS ' + LTabla);
      // Los usos en tests se cuentan una sola vez por nombre (antes eran una subconsulta por cada rutina, con LIKE
      // sobre cada referencia: mucho CPU dentro del cerrojo).
      AConexion.ExecSQL('CREATE TABLE ' + LTabla + ' (nombre TEXT PRIMARY KEY, usos INTEGER) WITHOUT ROWID');
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := AConexion;
        LConsulta.Open('SELECT id FROM archivos WHERE ruta_minusculas LIKE ''%\tests\%'' ORDER BY id');
        while not LConsulta.Eof do
        begin
          LIdsTests.Add(LConsulta.Fields[0].AsInteger);
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := AConexion;
        LConsulta.Open('SELECT id FROM archivos WHERE trabajo_id = ? ORDER BY id', [ATrabajo]);
        while not LConsulta.Eof do
        begin
          LIds.Add(LConsulta.Fields[0].AsInteger);
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.Desbloquear;
    end;

    try
      // Los usos se acumulan por trozos de archivos de test, soltando el cerrojo entre uno y otro.
      I := 0;
      while I < LIdsTests.Count do
      begin
        LFin := I + ArchivosPorPaso - 1;
        if LFin >= Integer(LIdsTests.Count) then
          LFin := Integer(LIdsTests.Count) - 1;
        LLista := '';
        for J := I to LFin do
        begin
          if J > I then
            LLista := LLista + ',';
          LLista := LLista + IntToStr(LIdsTests[J]);
        end;
        TFabricaConexiones.Bloquear;
        try
          AConexion.ExecSQL('INSERT INTO ' + LTabla + ' (nombre, usos) SELECT r.nombre, COUNT(*) FROM referencias r ' +
            'WHERE r.archivo_id IN (' + LLista + ') GROUP BY r.nombre ' +
            'ON CONFLICT(nombre) DO UPDATE SET usos = usos + excluded.usos');
        finally
          TFabricaConexiones.Desbloquear;
        end;
        I := LFin + 1;
      end;

      I := 0;
      while I < LIds.Count do
      begin
        LFin := I + ArchivosPorPaso - 1;
        if LFin >= Integer(LIds.Count) then
          LFin := Integer(LIds.Count) - 1;
        TFabricaConexiones.Bloquear;
        try
          // Rango de ids de este trabajo: los ids son crecientes, así que basta con el primero y el último del paso.
          AConexion.ExecSQL(
            'INSERT INTO instantaneas_rutinas (trabajo_id, corrida, ruta, nombre, nombre_minusculas, firma, lineas, usos_tests) ' +
            'SELECT ?, ?, a.ruta, CASE WHEN s.padre IS NULL OR s.padre = '''' THEN s.nombre ELSE s.padre || ''.'' || s.nombre END, ' +
            's.nombre_minusculas, COALESCE(s.firma, ''''), s.linea_fin - s.linea_inicio + 1, COALESCE(u.usos, 0) ' +
            'FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
            'LEFT JOIN ' + LTabla + ' u ON u.nombre = s.nombre_minusculas ' +
            'WHERE a.trabajo_id = ? AND a.id BETWEEN ? AND ? ' +
            'AND s.tipo IN (''procedure'', ''function'', ''constructor'', ''destructor'')',
            [ATrabajo, ACorrida, ATrabajo, LIds[I], LIds[LFin]]);
        finally
          TFabricaConexiones.Desbloquear;
        end;
        I := LFin + 1;
      end;

      TFabricaConexiones.Bloquear;
      try
        AConexion.ExecSQL(
          'DELETE FROM instantaneas_rutinas WHERE trabajo_id = ? AND corrida NOT IN ' +
          '(SELECT corrida FROM instantaneas_rutinas WHERE trabajo_id = ? GROUP BY corrida ORDER BY corrida DESC LIMIT ' +
          IntToStr(MaxCorridas) + ')',
          [ATrabajo, ATrabajo]);
      finally
        TFabricaConexiones.Desbloquear;
      end;
    finally
      TFabricaConexiones.Bloquear;
      try
        AConexion.ExecSQL('DROP TABLE IF EXISTS ' + LTabla);
      finally
        TFabricaConexiones.Desbloquear;
      end;
    end;
  finally
    LIdsTests.Free;
    LIds.Free;
  end;
end;

class function TInstantaneas.Rastro(ATrabajo: Integer; const ANombre: string): TArray<TPuntoRastro>;
var
  LConsulta: TFDQuery;
  LLista: TList<TPuntoRastro>;
  LPunto: TPuntoRastro;
begin
  LLista := TList<TPuntoRastro>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT corrida, firma, usos_tests FROM instantaneas_rutinas ' +
      'WHERE trabajo_id = ? AND nombre_minusculas = ? ORDER BY corrida, id', [ATrabajo, LowerCase(ANombre)]);
    while not LConsulta.Eof do
    begin
      LPunto.Corrida := LConsulta.Fields[0].AsString;
      LPunto.Firma := LConsulta.Fields[1].AsString;
      LPunto.UsosTests := LConsulta.Fields[2].AsInteger;
      LLista.Add(LPunto);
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

type
  TFilaRastro = record
    Ruta: string;
    Punto: TPuntoRastro;
    ConCuerpo: Boolean;
  end;

/// <summary>
/// Quita de un tramo de filas (mismo archivo y misma indexación) las declaraciones sin cuerpo cuando hay al menos tantas
/// rutinas con cuerpo: son la otra mitad de esas mismas rutinas. Con más sin cuerpo que con él, se dejan todas.
/// </summary>
procedure AnadirTramo(const ATramo: TList<TFilaRastro>; const ADestino: TList<TFilaRastro>);
var
  LFila: TFilaRastro;
  LConCuerpo: Integer;
begin
  LConCuerpo := 0;
  for LFila in ATramo do
    if LFila.ConCuerpo then
      Inc(LConCuerpo);
  for LFila in ATramo do
    if LFila.ConCuerpo or (LConCuerpo = 0) or (LConCuerpo < Integer(ATramo.Count) - LConCuerpo) then
      ADestino.Add(LFila);
  ATramo.Clear;
end;

class function TInstantaneas.RastroPorSitio(ATrabajo: Integer; const ANombre: string): TArray<TRastroRutina>;
var
  LConsulta: TFDQuery;
  LFilas, LTramo: TList<TFilaRastro>;
  LFila: TFilaRastro;
  LGrupos: TDictionary<string, TList<TPuntoRastro>>;
  LClaves: TList<string>;
  LOrdenes: TDictionary<string, Integer>;
  LRutas: TDictionary<string, string>;
  LPunto: TPuntoRastro;
  LRuta, LCorrida, LCorridaAnterior, LRutaAnterior, LClave: string;
  LOrden: Integer;
  LLista: TList<TPuntoRastro>;
  LRastro: TRastroRutina;
  LResultado: TList<TRastroRutina>;
begin
  LGrupos := TDictionary<string, TList<TPuntoRastro>>.Create;
  LRutas := TDictionary<string, string>.Create;
  LClaves := TList<string>.Create;
  LOrdenes := TDictionary<string, Integer>.Create;
  LResultado := TList<TRastroRutina>.Create;
  LFilas := TList<TFilaRastro>.Create;
  LTramo := TList<TFilaRastro>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT corrida, firma, usos_tests, ruta, lineas FROM instantaneas_rutinas ' +
        'WHERE trabajo_id = ? AND nombre_minusculas = ? AND lower(ruta) NOT LIKE ''%.dfm'' ' +
        'AND lower(ruta) NOT LIKE ''%.fmx'' ORDER BY ruta, corrida, id', [ATrabajo, LowerCase(ANombre)]);
      while not LConsulta.Eof do
      begin
        LFila.Punto.Corrida := LConsulta.Fields[0].AsString;
        LFila.Punto.Firma := LConsulta.Fields[1].AsString;
        LFila.Punto.UsosTests := LConsulta.Fields[2].AsInteger;
        LFila.Ruta := LConsulta.Fields[3].AsString;
        LFila.ConCuerpo := LConsulta.Fields[4].AsInteger > 1;
        if (LTramo.Count > 0) and not (SameText(LTramo[0].Ruta, LFila.Ruta) and
          (LTramo[0].Punto.Corrida = LFila.Punto.Corrida)) then
          AnadirTramo(LTramo, LFilas);
        LTramo.Add(LFila);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.Desbloquear;
    end;
    AnadirTramo(LTramo, LFilas);
    LRutaAnterior := '';
    LCorridaAnterior := '';
    LOrden := 0;
    for LFila in LFilas do
    begin
      LCorrida := LFila.Punto.Corrida;
      LRuta := LFila.Ruta;
      // Dentro de un archivo y una indexación, la primera rutina con ese nombre es la 1, la siguiente la 2...
      if SameText(LRuta, LRutaAnterior) and (LCorrida = LCorridaAnterior) then
        Inc(LOrden)
      else
        LOrden := 1;
      LRutaAnterior := LRuta;
      LCorridaAnterior := LCorrida;
      LPunto := LFila.Punto;
      LClave := LowerCase(LRuta) + '|' + IntToStr(LOrden);
      if not LGrupos.TryGetValue(LClave, LLista) then
      begin
        LLista := TList<TPuntoRastro>.Create;
        LGrupos.Add(LClave, LLista);
        LClaves.Add(LClave);
        LOrdenes.Add(LClave, LOrden);
        LRutas.Add(LClave, LRuta);
      end;
      LLista.Add(LPunto);
    end;
    for LClave in LClaves do
    begin
      LRastro.Ruta := LRutas[LClave];
      LRastro.Orden := LOrdenes[LClave];
      LRastro.Puntos := LGrupos[LClave].ToArray;
      LResultado.Add(LRastro);
    end;
    Result := LResultado.ToArray;
  finally
    LConsulta.Free;
    LTramo.Free;
    LFilas.Free;
    for LLista in LGrupos.Values do
      LLista.Free;
    LGrupos.Free;
    LClaves.Free;
    LOrdenes.Free;
    LRutas.Free;
    LResultado.Free;
  end;
end;

class function TInstantaneas.Cobertura(ATrabajo, AUltimas: Integer): TArray<TPuntoCobertura>;
var
  LConsulta: TFDQuery;
  LLista: TList<TPuntoCobertura>;
  LPunto: TPuntoCobertura;
  I: Integer;
begin
  LLista := TList<TPuntoCobertura>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    // Se piden las más recientes y se devuelven en orden cronológico.
    LConsulta.Open('SELECT corrida, COUNT(*), SUM(CASE WHEN usos_tests > 0 THEN 1 ELSE 0 END) ' +
      'FROM instantaneas_rutinas WHERE trabajo_id = ? GROUP BY corrida ORDER BY corrida DESC LIMIT ?',
      [ATrabajo, AUltimas]);
    while not LConsulta.Eof do
    begin
      LPunto.Corrida := LConsulta.Fields[0].AsString;
      LPunto.Total := Integer(LConsulta.Fields[1].AsLargeInt);
      LPunto.ConTest := Integer(LConsulta.Fields[2].AsLargeInt);
      LLista.Add(LPunto);
      LConsulta.Next;
    end;
    LConsulta.Close;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
  end;
  Result := LLista.ToArray;
  for I := 0 to (Integer(Length(Result)) div 2) - 1 do
  begin
    LPunto := Result[I];
    Result[I] := Result[High(Result) - I];
    Result[High(Result) - I] := LPunto;
  end;
  LLista.Free;
end;

end.
