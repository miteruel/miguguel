// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Repetidos;

interface

uses
  MiGuguel.Datos.Bitacora;

type
  /// <summary>Un error que ha salido más de una vez en un trabajo.</summary>
  TFalloRepetido = record
    Trabajo: string;
    /// <summary>El mensaje, sin rutas ni números de línea, que lo identifica.</summary>
    Firma: string;
    Veces: Integer;
    Sesiones: Integer;
    Primera: string;
    /// <summary>La última vez que falló así.</summary>
    Ultima: TAccionAgente;
    /// <summary>La última vez que, después de fallar así, se vio salir bien algo de lo mismo en esa sesión.</summary>
    Arreglado: Boolean;
    Buena: TAccionAgente;
    /// <summary>Lo que se hizo entre ese fallo y Buena, como mucho MaxEntremedias, del más antiguo al más reciente.</summary>
    Entremedias: TArray<TAccionAgente>;
  end;

  /// <summary>Un archivo al que los encargos vuelven una y otra vez.</summary>
  TArchivoConflictivo = record
    Trabajo: string;
    Ruta: string;
    /// <summary>Los encargos que lo cambiaron, del más antiguo al más reciente.</summary>
    Encargos: TArray<Integer>;
    /// <summary>En cuántos se vio fallar una compilación o unas pruebas.</summary>
    ConFallos: Integer;
    /// <summary>Cuántas veces un encargo lo dejó con todo bien y en el siguiente que lo cambió volvió a fallar algo.</summary>
    Recaidas: Integer;
    Ultimo: string;
  end;

  /// <summary>
  /// Lo que se repite en el trabajo de los agentes: los mismos errores y los mismos archivos. Son coincidencias, no causas.
  /// </summary>
  TRepetidos = class sealed
  public const
    MaxFallosLeidos = 3000;
    MaxFallos = 50;
    MaxArchivos = 100;
    MaxEntremedias = 8;
    /// <summary>Un archivo sale desde este número de encargos, o con una recaída.</summary>
    MinEncargos = 3;
  public
    /// <summary>Los que han salido dos o más veces desde ADesde, primero los de más sesiones.</summary>
    class function Fallos(const ADesde, ATrabajo: string): TArray<TFalloRepetido>; static;
    /// <summary>Primero los que más veces recayeron, luego los de más encargos. Sin ATodos, solo código.</summary>
    class function Archivos(const ADesde, ATrabajo: string; ATodos: Boolean): TArray<TArchivoConflictivo>; static;
    /// <summary>Lo que identifica el fallo de una acción, o vacío si no dice nada (un código de salida a secas).</summary>
    class function Firma(const AAccion: TAccionAgente): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Math,
  System.RegularExpressions,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Datos.Encargos,
  MiGuguel.Busqueda.Atencion,
  MiGuguel.Busqueda.ComandoAgente;

const
  MaxFirma = 160;
  /// Un intento de arreglo que tarda más pasos que esto ya no se sigue.
  MaxPasosHastaArreglo = 300;
  /// Un fallo se da por explicado con uno de los últimos intentos: buscar en todos sería caro y diría lo mismo.
  MaxIntentosBuscados = 5;

/// <summary>Lo que dijo el programa al fallar: en el detalle va detrás del comando, tras una línea en blanco de Windows.</summary>
function Salida(const ADetalle: string): string;
var
  LPos: Integer;
begin
  LPos := ADetalle.LastIndexOf(sLineBreak + sLineBreak);
  if LPos < 0 then
    Exit('');
  Result := ADetalle.Substring(LPos + 2 * Length(sLineBreak));
end;

function Normalizar(const ALinea: string): string;
begin
  // Las rutas primero: llevan números que no hay que tocar por separado.
  Result := TRegEx.Replace(ALinea, '(?i)(?:\b[a-z]:|(?<=\s|^|["''(]))[\\/](?:[^\s"''<>|:*?()]+[\\/])*', '');
  Result := TRegEx.Replace(Result, '\(\d+(,\d+)?\)|:\d+(:\d+)?\b', '');
  Result := TRegEx.Replace(Result, '\b0x[0-9a-fA-F]+\b|\b[0-9a-f]{8,}\b', '#');
  Result := TRegEx.Replace(Result, '(?<![\w#])\d+(?!\w)', '#');
  Result := Trim(TRegEx.Replace(Result, '\s+', ' '));
  if Length(Result) > MaxFirma then
    Result := Copy(Result, 1, MaxFirma - 1) + '…';
end;

class function TRepetidos.Firma(const AAccion: TAccionAgente): string;
const
  // De lo más preciso a lo más vago. El primero que encaje en alguna línea da la firma.
  Patrones: array[0..2] of string = (
    '\b[EF]\d{4}\b',
    '^\s*[\w.]*(Error|Exception|Exit)\b\s*:\s*\S',
    '(?i)\b(error|exception|fatal|denied|not found|no such file|not recognized|cannot|can''t|failed|denegado|no se puede|' +
      'no se encuentra|no se reconoce|no existe|fallo)\b|\bfalló');
var
  LLineas: TArray<string>;
  LLinea, LPatron: string;
begin
  LLineas := Salida(AAccion.Detalle).Replace(#13, '').Split([#10]);
  for LPatron in Patrones do
    for LLinea in LLineas do
      if TRegEx.IsMatch(LLinea, LPatron) and not TRegEx.IsMatch(LLinea, '(?i)^\s*(…\s*)?exit code:?\s*-?\d+\s*$') then
        Exit(Normalizar(LLinea));
  // Sin mensaje: una prueba o una compilación que falla dice algo por sí sola; una búsqueda sin resultados, no.
  if MatchStr(AAccion.Tipo, ['prueba', 'compilacion', 'commit']) then
    Result := Normalizar(AAccion.Resumen)
  else
    Result := '';
end;

/// <summary>Lo que hace que dos acciones sean «lo mismo»: el tipo o, en un comando cualquiera, el programa.</summary>
function Familia(const AAccion: TAccionAgente): string;
var
  LOrden: TArray<string>;
  LComando: string;
begin
  Result := AAccion.Tipo;
  if AAccion.Tipo <> 'comando' then
    Exit;
  LComando := AAccion.Detalle;
  if LComando.Contains(sLineBreak + sLineBreak) then
    LComando := LComando.Substring(0, LComando.LastIndexOf(sLineBreak + sLineBreak));
  for LOrden in TComandoAgente.Ordenes(LComando) do
    if (Length(LOrden) > 0) and not MatchText(LOrden[0], ['cd', 'set-location', 'export', 'set', 'echo']) and
      (Pos('=', LOrden[0]) = 0) then
      Exit('comando ' + ChangeFileExt(ExtractFileName(LOrden[0].Replace('/', '\')), '').ToLower);
end;

/// <summary>Busca, tras AFallo y en su sesión, lo primero de la misma familia que salió bien.</summary>
procedure BuscarArreglo(const AFallo: TAccionAgente; var ARepetido: TFalloRepetido);
var
  LFiltro: TFiltroBitacora;
  LAccion: TAccionAgente;
  LFamilia: string;
  LPasos: TArray<TAccionAgente>;
begin
  LFiltro := Default(TFiltroBitacora);
  LFiltro.Sesion := AFallo.Sesion;
  LFiltro.Origen := TBitacora.Observado;
  LFiltro.Desde := AFallo.Fecha;
  LFiltro.Ascendente := True;
  LFiltro.Limite := MaxPasosHastaArreglo;
  LFamilia := Familia(AFallo);
  LPasos := [];
  for LAccion in TBitacora.Listar(LFiltro) do
  begin
    // En el mismo segundo pueden salir las de antes.
    if (LAccion.Fecha = AFallo.Fecha) and (LAccion.Id <= AFallo.Id) then
      Continue;
    if (LAccion.Trabajo = AFallo.Trabajo) and (LAccion.Resultado = 'ok') and (Familia(LAccion) = LFamilia) then
    begin
      ARepetido.Arreglado := True;
      ARepetido.Buena := LAccion;
      ARepetido.Entremedias := Copy(LPasos, Max(0, Integer(Length(LPasos)) - TRepetidos.MaxEntremedias), TRepetidos.MaxEntremedias);
      Exit;
    end;
    LPasos := LPasos + [LAccion];
  end;
end;

class function TRepetidos.Fallos(const ADesde, ATrabajo: string): TArray<TFalloRepetido>;
var
  LFiltro: TFiltroBitacora;
  LTanda: TArray<TAccionAgente>;
  LAccion: TAccionAgente;
  LGrupos: TObjectDictionary<string, TList<TAccionAgente>>;
  LLista: TList<TAccionAgente>;
  LSesiones: TDictionary<string, Boolean>;
  LSalida: TList<TFalloRepetido>;
  LUno: TFalloRepetido;
  LFirma, LClave: string;
  I, J: Integer;
begin
  LGrupos := TObjectDictionary<string, TList<TAccionAgente>>.Create([doOwnsValues]);
  LSalida := TList<TFalloRepetido>.Create;
  LSesiones := TDictionary<string, Boolean>.Create;
  try
    LFiltro := Default(TFiltroBitacora);
    LFiltro.Trabajo := ATrabajo;
    LFiltro.Origen := TBitacora.Observado;
    LFiltro.Resultado := 'fallo';
    LFiltro.Desde := ADesde;
    repeat
      LTanda := TBitacora.Listar(LFiltro);
      for LAccion in LTanda do
      begin
        LFirma := Firma(LAccion);
        if LFirma = '' then
          Continue;
        LClave := LAccion.Trabajo.ToLower + #9 + LFirma.ToLower;
        if not LGrupos.TryGetValue(LClave, LLista) then
        begin
          LLista := TList<TAccionAgente>.Create;
          LGrupos.Add(LClave, LLista);
        end;
        LLista.Add(LAccion);
      end;
      Inc(LFiltro.Salto, Integer(Length(LTanda)));
    until (Length(LTanda) < TBitacora.MaxListado) or (LFiltro.Salto >= MaxFallosLeidos);

    for LLista in LGrupos.Values do
    begin
      if LLista.Count < 2 then
        Continue;
      LUno := Default(TFalloRepetido);
      // Vienen de la más reciente a la más antigua.
      LUno.Ultima := LLista[0];
      LUno.Trabajo := LUno.Ultima.Trabajo;
      LUno.Firma := Firma(LUno.Ultima);
      LUno.Primera := LLista.Last.Fecha;
      LUno.Veces := Integer(LLista.Count);
      LSesiones.Clear;
      for LAccion in LLista do
        LSesiones.AddOrSetValue(LAccion.Sesion, True);
      LUno.Sesiones := Integer(LSesiones.Count);
      LSalida.Add(LUno);
    end;
    LSalida.Sort(TComparer<TFalloRepetido>.Construct(
      function(const A, B: TFalloRepetido): Integer
      begin
        Result := B.Sesiones - A.Sesiones;
        if Result = 0 then
          Result := B.Veces - A.Veces;
        if Result = 0 then
          Result := CompareStr(B.Ultima.Fecha, A.Ultima.Fecha);
      end));
    if LSalida.Count > MaxFallos then
      LSalida.Count := MaxFallos;
    for I := 0 to Integer(LSalida.Count) - 1 do
    begin
      LUno := LSalida[I];
      LLista := LGrupos[LUno.Trabajo.ToLower + #9 + LUno.Firma.ToLower];
      for J := 0 to Min(MaxIntentosBuscados, Integer(LLista.Count)) - 1 do
        if not LUno.Arreglado then
          BuscarArreglo(LLista[J], LUno);
      LSalida[I] := LUno;
    end;
    Result := LSalida.ToArray;
  finally
    LSesiones.Free;
    LSalida.Free;
    LGrupos.Free;
  end;
end;

class function TRepetidos.Archivos(const ADesde, ATrabajo: string; ATodos: Boolean): TArray<TArchivoConflictivo>;
var
  LPasos: TArray<TPasoArchivo>;
  LPaso: TPasoArchivo;
  LSalida: TList<TArchivoConflictivo>;
  LUno: TArchivoConflictivo;
  LAnterior: string;

  procedure Cerrar;
  begin
    if (Length(LUno.Encargos) >= MinEncargos) or (LUno.Recaidas > 0) then
      LSalida.Add(LUno);
  end;

begin
  LPasos := TEncargos.PasosDeArchivos(ADesde, ATrabajo);
  LSalida := TList<TArchivoConflictivo>.Create;
  try
    LUno := Default(TArchivoConflictivo);
    LAnterior := '';
    for LPaso in LPasos do
    begin
      if not ATodos and not TAtencion.EsCodigo(LPaso.Ruta) then
        Continue;
      if not SameText(LPaso.Ruta, LUno.Ruta) then
      begin
        Cerrar;
        LUno := Default(TArchivoConflictivo);
        LUno.Trabajo := LPaso.Trabajo;
        LUno.Ruta := LPaso.Ruta;
        LAnterior := '';
      end;
      LUno.Encargos := LUno.Encargos + [LPaso.EncargoId];
      LUno.Ultimo := LPaso.Fin;
      if LPaso.HuboFallo then
      begin
        Inc(LUno.ConFallos);
        if LAnterior = 'ok' then
          Inc(LUno.Recaidas);
      end;
      // Un encargo sin pruebas a la vista no borra lo que se sabía.
      if LPaso.Acabo <> '' then
        LAnterior := LPaso.Acabo;
    end;
    Cerrar;
    LSalida.Sort(TComparer<TArchivoConflictivo>.Construct(
      function(const A, B: TArchivoConflictivo): Integer
      begin
        Result := B.Recaidas - A.Recaidas;
        if Result = 0 then
          Result := Integer(Length(B.Encargos)) - Integer(Length(A.Encargos));
        if Result = 0 then
          Result := CompareText(A.Ruta, B.Ruta);
      end));
    if LSalida.Count > MaxArchivos then
      LSalida.Count := MaxArchivos;
    Result := LSalida.ToArray;
  finally
    LSalida.Free;
  end;
end;

end.
