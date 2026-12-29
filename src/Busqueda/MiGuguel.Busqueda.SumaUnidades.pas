// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.SumaUnidades;

// Valora si varias unidades (.pas) del mismo trabajo se pueden juntar en una sola sin que choquen. Lee solo el índice
// (símbolos de nivel superior, usos entre unidades y el registro de unidades): no toca ningún fichero ni compila.
// Lo que el índice no puede ver se dice en los avisos: es una valoración, no un sustituto de compilar la unidad fusionada.

interface

type
  /// <summary>Un problema de juntar el grupo. Tipo: entrada (el grupo no sirve), colision, ciclo o ambiguo.</summary>
  TProblemaSuma = record
    Tipo: string;
    Detalle: string;
  end;

  TValoracionSuma = record
    /// <summary>Nombres de unidad del grupo, en el orden en que se pidieron.</summary>
    Unidades: TArray<string>;
    Problemas: TArray<TProblemaSuma>;
    /// <summary>Rutas de unidades fuera del grupo que usan alguna de ellas: tendrán que cambiar su uses.</summary>
    Dependientes: TArray<string>;
    /// <summary>Lo que esta valoración no puede comprobar sin compilar.</summary>
    Avisos: TArray<string>;
    function Puede: Boolean;
  end;

  TSumaUnidades = class sealed
  public
    /// <summary>Valora juntar los archivos indexados AIds (ids de la tabla archivos). Solo lectura.</summary>
    class function Valorar(const AIds: TArray<Integer>): TValoracionSuma; static;
    /// <summary>Ids de las unidades de ese nombre en el trabajo (sin distinguir mayúsculas). Los nombres sin unidad indexada salen en ANoEncontradas.</summary>
    class function IdsDeNombres(ATrabajo: Integer; const ANombres: TArray<string>;
      out ANoEncontradas: TArray<string>): TArray<Integer>; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Nucleo.Idioma;

const
  /// <summary>Tope de unidades que se recorren al buscar un ciclo, por si el grafo de usos es muy grande.</summary>
  MaxVisitadas = 5000;

function Problema(const ATipo, ADetalle: string): TProblemaSuma;
begin
  Result.Tipo := ATipo;
  Result.Detalle := ADetalle;
end;

function Escalar(const ASql: string; const AValores: array of Variant): string;
var
  LConsulta: TFDQuery;
begin
  Result := '';
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open(ASql, AValores);
    if not LConsulta.Eof then
      Result := LConsulta.Fields[0].AsString;
    LConsulta.Close;
  finally
    LConsulta.Free;
  end;
end;

function Lista(const ASql: string; const AValores: array of Variant): TArray<string>;
var
  LConsulta: TFDQuery;
  LLista: TList<string>;
begin
  LLista := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open(ASql, AValores);
    while not LConsulta.Eof do
    begin
      LLista.Add(LConsulta.Fields[0].AsString);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

function Filas(const ASql: string; const AValores: array of Variant; AColumnas: Integer): TArray<TArray<string>>;
var
  LConsulta: TFDQuery;
  LLista: TList<TArray<string>>;
  LFila: TArray<string>;
  I: Integer;
begin
  LLista := TList<TArray<string>>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open(ASql, AValores);
    while not LConsulta.Eof do
    begin
      SetLength(LFila, AColumnas);
      for I := 0 to AColumnas - 1 do
        LFila[I] := LConsulta.Fields[I].AsString;
      LLista.Add(LFila);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

/// <summary>Id del archivo de la unidad con ese nombre (en minúsculas) en el trabajo, o 0 si no está indexada.</summary>
function IdDeUnidad(ATrabajo: Integer; const ANombreMinusculas: string): Integer;
begin
  Result := StrToIntDef(Escalar(
    'SELECT s.archivo_id FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
    'WHERE s.tipo = ''unit'' AND s.nombre_minusculas = ? AND a.trabajo_id = ? LIMIT 1',
    [ANombreMinusculas, ATrabajo]), 0);
end;

/// <summary>True si, partiendo de AInicio y siguiendo los usos del índice, se llega a una unidad de AGrupo.</summary>
function AlcanzaGrupo(AInicio, ATrabajo: Integer; AGrupo: TDictionary<Integer, Boolean>): Boolean;
var
  LCola: TQueue<Integer>;
  LVistos: TDictionary<Integer, Boolean>;
  LActual, LSiguiente: Integer;
  LNombre: string;
begin
  Result := False;
  LCola := TQueue<Integer>.Create;
  LVistos := TDictionary<Integer, Boolean>.Create;
  try
    LCola.Enqueue(AInicio);
    LVistos.Add(AInicio, True);
    while (LCola.Count > 0) and (LVistos.Count < MaxVisitadas) and (not Result) do
    begin
      LActual := LCola.Dequeue;
      for LNombre in Lista('SELECT DISTINCT LOWER(unidad) FROM dependencias WHERE archivo_id = ?', [LActual]) do
      begin
        LSiguiente := IdDeUnidad(ATrabajo, LNombre);
        if LSiguiente = 0 then
          Continue;
        if AGrupo.ContainsKey(LSiguiente) then
        begin
          Result := True;
          Break;
        end;
        if not LVistos.ContainsKey(LSiguiente) then
        begin
          LVistos.Add(LSiguiente, True);
          LCola.Enqueue(LSiguiente);
        end;
      end;
    end;
  finally
    LVistos.Free;
    LCola.Free;
  end;
end;

function SufijoSobrecarga(const ATipo: string): string;
begin
  if (ATipo = 'procedure') or (ATipo = 'function') then
    Result := ' ' + Tr('(si tienen firmas distintas, son sobrecargas y no chocan)')
  else
    Result := '';
end;

{ TValoracionSuma }

function TValoracionSuma.Puede: Boolean;
begin
  Result := Length(Problemas) = 0;
end;

{ TSumaUnidades }

class function TSumaUnidades.IdsDeNombres(ATrabajo: Integer; const ANombres: TArray<string>;
  out ANoEncontradas: TArray<string>): TArray<Integer>;
var
  LIds: TList<Integer>;
  LNoEncontradas: TList<string>;
  LNombre: string;
  LId: Integer;
begin
  LIds := TList<Integer>.Create;
  LNoEncontradas := TList<string>.Create;
  try
    TFabricaConexiones.BloquearLectura;
    try
      for LNombre in ANombres do
      begin
        if Trim(LNombre) = '' then
          Continue;
        LId := IdDeUnidad(ATrabajo, LowerCase(Trim(LNombre)));
        if LId = 0 then
          LNoEncontradas.Add(Trim(LNombre))
        else if not LIds.Contains(LId) then
          LIds.Add(LId);
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LIds.ToArray;
    ANoEncontradas := LNoEncontradas.ToArray;
  finally
    LIds.Free;
    LNoEncontradas.Free;
  end;
end;

class function TSumaUnidades.Valorar(const AIds: TArray<Integer>): TValoracionSuma;
var
  LProblemas: TList<TProblemaSuma>;
  LDependientes, LNombres, LMinusculas, LRutas: TList<string>;
  LMiembros: TList<Integer>;
  LEnGrupo, LXVistos, LCiclos: TDictionary<Integer, Boolean>;
  LSimbolos: TDictionary<string, Integer>;
  LOriginal, LReportados: TDictionary<string, string>;
  LId, LTrabajo, LTrabajoActual, K, K2, X, Y: Integer;
  LRuta, LNombre, LUsada, LTexto: string;
  LFila: TArray<string>;
  LUsos: TArray<string>;
  LAvisos: TArray<string>;
begin
  LProblemas := TList<TProblemaSuma>.Create;
  LDependientes := TList<string>.Create;
  LNombres := TList<string>.Create;
  LMinusculas := TList<string>.Create;
  LRutas := TList<string>.Create;
  LMiembros := TList<Integer>.Create;
  LEnGrupo := TDictionary<Integer, Boolean>.Create;
  LXVistos := TDictionary<Integer, Boolean>.Create;
  LCiclos := TDictionary<Integer, Boolean>.Create;
  LSimbolos := TDictionary<string, Integer>.Create;
  LOriginal := TDictionary<string, string>.Create;
  LReportados := TDictionary<string, string>.Create;
  try
    // 1. El grupo: cada archivo indexado, .pas, con su unidad, todo del mismo trabajo. Los ids repetidos cuentan una vez.
    LTrabajo := 0;
    TFabricaConexiones.BloquearLectura;
    try
      for LId in AIds do
      begin
        if LEnGrupo.ContainsKey(LId) then
          Continue;
        LEnGrupo.Add(LId, True);
        LRuta := Escalar('SELECT ruta FROM archivos WHERE id = ?', [LId]);
        if LRuta = '' then
        begin
          LProblemas.Add(Problema('entrada', TrF('El archivo %d no está en el índice.', [LId])));
          Continue;
        end;
        if not SameText(ExtractFileExt(LRuta), '.pas') then
        begin
          LProblemas.Add(Problema('entrada', TrF('%s no es una unidad .pas: solo se juntan unidades.',
            [ExtractFileName(LRuta)])));
          Continue;
        end;
        LNombre := Escalar('SELECT nombre FROM simbolos WHERE archivo_id = ? AND tipo = ''unit'' LIMIT 1', [LId]);
        if LNombre = '' then
        begin
          LProblemas.Add(Problema('entrada', TrF('%s no tiene unidad indexada (¿está al día el índice?).',
            [ExtractFileName(LRuta)])));
          Continue;
        end;
        LTrabajoActual := StrToIntDef(Escalar('SELECT trabajo_id FROM archivos WHERE id = ?', [LId]), 0);
        if LTrabajo = 0 then
          LTrabajo := LTrabajoActual
        else if LTrabajo <> LTrabajoActual then
          LProblemas.Add(Problema('entrada', TrF('%s es de otro trabajo: se juntan unidades de uno solo.',
            [ExtractFileName(LRuta)])));
        LMiembros.Add(LId);
        LNombres.Add(LNombre);
        LMinusculas.Add(LowerCase(LNombre));
        LRutas.Add(LRuta);
      end;

      if (LProblemas.Count = 0) and (LMiembros.Count < 2) then
        LProblemas.Add(Problema('entrada', Tr('Hacen falta al menos dos unidades para juntarlas.')));

      if LProblemas.Count = 0 then
      begin
        // 2. Colisiones: un mismo nombre de nivel superior en dos unidades del grupo. Al juntarlas, se declara dos veces.
        for K := 0 to Integer(LMiembros.Count) - 1 do
          for LFila in Filas(
            'SELECT nombre, nombre_minusculas, tipo FROM simbolos WHERE archivo_id = ? AND tipo <> ''unit'' ' +
            'AND (padre IS NULL OR padre = '''')', [LMiembros[K]], 3) do
          begin
            if LSimbolos.TryGetValue(LFila[1], K2) then
            begin
              if K2 <> K then
                LProblemas.Add(Problema('colision', TrF('%s se declara en %s y en %s. Al juntarlas habría dos ' +
                    'declaraciones con el mismo nombre%s.', [LFila[0], LNombres[K2], LNombres[K],
                  SufijoSobrecarga(LFila[2])])));
            end
            else
            begin
              LSimbolos.Add(LFila[1], K);
              LOriginal.Add(LFila[1], LFila[0]);
            end;
          end;

        // 3. Ciclos: una unidad del grupo usa otra de fuera que, directa o indirectamente, depende del grupo.
        for K := 0 to Integer(LMiembros.Count) - 1 do
        begin
          LUsos := Lista('SELECT DISTINCT LOWER(unidad) FROM dependencias WHERE archivo_id = ?', [LMiembros[K]]);
          for LUsada in LUsos do
          begin
            Y := IdDeUnidad(LTrabajo, LUsada);
            if (Y = 0) or LEnGrupo.ContainsKey(Y) or LCiclos.ContainsKey(Y) then
              Continue;
            if AlcanzaGrupo(Y, LTrabajo, LEnGrupo) then
            begin
              LCiclos.Add(Y, True);
              LProblemas.Add(Problema('ciclo', TrF('%s usa a %s, que depende del grupo. Al juntarlas, la unidad ' +
                  'quedaría usándose a sí misma (referencia circular).', [LNombres[K], LUsada])));
            end;
          end;
        end;

        // 4. Dependientes y ambigüedad. Un dependiente que usa a un miembro y a otra unidad que declara un nombre del
        // grupo: después de juntar, cambia cuál de las dos declaraciones se resuelve.
        for K := 0 to Integer(LMiembros.Count) - 1 do
          for LTexto in Lista(
            'SELECT DISTINCT d.archivo_id FROM dependencias d JOIN archivos a ON a.id = d.archivo_id ' +
            'WHERE LOWER(d.unidad) = ? AND a.trabajo_id = ?', [LMinusculas[K], LTrabajo]) do
          begin
            X := StrToIntDef(LTexto, 0);
            if (X = 0) or LEnGrupo.ContainsKey(X) or LXVistos.ContainsKey(X) then
              Continue;
            LXVistos.Add(X, True);
            LDependientes.Add(Escalar('SELECT ruta FROM archivos WHERE id = ?', [X]));
            for LUsada in Lista('SELECT DISTINCT LOWER(unidad) FROM dependencias WHERE archivo_id = ?', [X]) do
            begin
              Y := IdDeUnidad(LTrabajo, LUsada);
              if (Y = 0) or LEnGrupo.ContainsKey(Y) then
                Continue;
              for LFila in Filas('SELECT nombre_minusculas FROM simbolos WHERE archivo_id = ? AND tipo <> ''unit'' ' +
                'AND (padre IS NULL OR padre = '''')', [Y], 1) do
                if LSimbolos.TryGetValue(LFila[0], K2) and (not LReportados.ContainsKey(IntToStr(X) + '|' + LFila[0])) then
                begin
                  LReportados.Add(IntToStr(X) + '|' + LFila[0], LFila[0]);
                  LProblemas.Add(Problema('ambiguo', TrF('%s usa %s y %s, que declaran %s. Al juntar %s en el grupo, ' +
                    'puede cambiar cuál de las dos se resuelve.', [ExtractFileName(Escalar('SELECT ruta FROM archivos ' +
                    'WHERE id = ?', [X])), Escalar('SELECT nombre FROM simbolos WHERE archivo_id = ? AND tipo = ''unit'' ' +
                    'LIMIT 1', [Y]), LNombres[K2], LOriginal[LFila[0]], LNombres[K2]])));
                end;
            end;
          end;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;

    LAvisos := [
      Tr('Se compara el índice, no el código compilado: las directivas {$IFDEF} no se evalúan.'),
      Tr('Las secciones initialization y finalization no se comprueban: si varias unidades las tienen, hay que ' +
          'decidir cuál queda.'),
      Tr('Los .dpr, .dpk y .dproj que nombran estas unidades hay que cambiarlos a mano.'),
      Tr('Los dependientes tienen que cambiar su uses a la unidad fusionada: esta valoración no los modifica.'),
      Tr('Compila la unidad fusionada para confirmarlo: esto es una valoración del índice, no una compilación.')];

    Result.Unidades := LNombres.ToArray;
    Result.Problemas := LProblemas.ToArray;
    Result.Dependientes := LDependientes.ToArray;
    Result.Avisos := LAvisos;
  finally
    LReportados.Free;
    LOriginal.Free;
    LSimbolos.Free;
    LCiclos.Free;
    LXVistos.Free;
    LEnGrupo.Free;
    LMiembros.Free;
    LRutas.Free;
    LMinusculas.Free;
    LNombres.Free;
    LDependientes.Free;
    LProblemas.Free;
  end;
end;

end.
