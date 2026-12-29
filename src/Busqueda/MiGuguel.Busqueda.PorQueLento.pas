// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.PorQueLento;

interface

type
  TClaseLenta = (clPaso, clBloqueo, clConsulta, clPeticion);

  /// <summary>Algo lento que dejó una línea en el registro: un paso, un bloqueo de la base, una consulta o una petición de la API.</summary>
  TEventoLento = record
    /// <summary>Cuándo se escribió la línea: el final de lo que midió.</summary>
    Momento: TDateTime;
    Clase: TClaseLenta;
    Texto: string;
    /// <summary>Cuánto duró, si la línea lo dice; 0 si no.</summary>
    Milisegundos: Int64;
  end;

  /// <summary>Una petición lenta y lo que estaba pasando mientras tanto: los pasos, bloqueos y consultas que se solapan con ella.</summary>
  TCoincidencia = record
    Peticion: TEventoLento;
    Causas: TArray<TEventoLento>;
  end;

  /// <summary>Los pasos lentos de una misma clave, sumados.</summary>
  TGrupoPaso = record
    Clave: string;
    Veces: Integer;
    MaxMs: Int64;
    TotalMs: Int64;
  end;

  TAnalisisLentitud = record
    Desde: TDateTime;
    Hasta: TDateTime;
    LineasLeidas: Integer;
    /// <summary>Pasos, bloqueos y consultas lentas dentro de la ventana, por orden de hora.</summary>
    Eventos: TArray<TEventoLento>;
    /// <summary>Peticiones de la API que pasaron del umbral (y de la ruta pedida, si se pidió).</summary>
    Peticiones: TArray<TEventoLento>;
    Coincidencias: TArray<TCoincidencia>;
  end;

  /// <summary>
  /// Cruza el registro de MiGuguel (datos\miguguel.log) en una ventana de tiempo: qué pasos lentos, bloqueos de la base y
  /// consultas lentas coinciden con cada petición lenta. Solo cuenta con lo que el registro guarda: no están las peticiones
  /// web normales, solo las de la API, así que una página lenta que no deja ninguna línea no se puede atribuir. Solo lee.
  /// </summary>
  TPorQueLento = class sealed
  public
    /// <summary>Hora, nivel y mensaje de una línea «aaaa-mm-dd hh:nn:ss.zzz [NIVEL] mensaje». False si no tiene ese formato.</summary>
    class function ParsearLinea(const ALinea: string; out AMomento: TDateTime; out ANivel, AMensaje: string): Boolean; static;
    /// <summary>El primer «N ms» de un texto, o 0.</summary>
    class function PrimerMs(const ATexto: string): Int64; static;
    /// <summary>Qué clase de lentitud es un mensaje, y cuánto dura. False si el mensaje no habla de nada lento.</summary>
    class function Clasificar(AMomento: TDateTime; const AMensaje: string; out AEvento: TEventoLento): Boolean; static;
    /// <summary>Los pasos lentos agrupados por clave, de más a menos tiempo total.</summary>
    class function AgruparPasos(const AEventos: TArray<TEventoLento>): TArray<TGrupoPaso>; static;
    /// <summary>
    /// Analiza las líneas del registro entre ADesde y AHasta. ARuta, si no está vacía, deja solo las peticiones cuyo texto la
    /// contiene. AUmbralMs es lo que hace lenta a una petición de la API.
    /// </summary>
    class function Analizar(const ALineas: TArray<string>; ADesde, AHasta: TDateTime; const ARuta: string;
      AUmbralMs: Integer): TAnalisisLentitud; static;
  end;

implementation

uses
  System.DateUtils,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.StrUtils,
  System.SysUtils;

const
  MaxCausas = 3;

class function TPorQueLento.ParsearLinea(const ALinea: string; out AMomento: TDateTime; out ANivel, AMensaje: string): Boolean;
var
  LAnio, LMes, LDia, LHora, LMin, LSeg, LMs, P: Integer;
begin
  Result := False;
  AMomento := 0;
  ANivel := '';
  AMensaje := '';
  if (Length(ALinea) < 26) or (ALinea[5] <> '-') or (ALinea[8] <> '-') or (ALinea[11] <> ' ') or (ALinea[14] <> ':') or
    (ALinea[17] <> ':') or (ALinea[20] <> '.') or (ALinea[24] <> ' ') or (ALinea[25] <> '[') then
    Exit;
  LAnio := StrToIntDef(Copy(ALinea, 1, 4), -1);
  LMes := StrToIntDef(Copy(ALinea, 6, 2), -1);
  LDia := StrToIntDef(Copy(ALinea, 9, 2), -1);
  LHora := StrToIntDef(Copy(ALinea, 12, 2), -1);
  LMin := StrToIntDef(Copy(ALinea, 15, 2), -1);
  LSeg := StrToIntDef(Copy(ALinea, 18, 2), -1);
  LMs := StrToIntDef(Copy(ALinea, 21, 3), -1);
  if (LAnio < 1) or (LMes < 1) or (LMes > 12) or (LDia < 1) or (LDia > 31) or (LHora < 0) or (LHora > 23) or (LMin < 0) or
    (LMin > 59) or (LSeg < 0) or (LSeg > 59) or (LMs < 0) then
    Exit;
  P := PosEx(']', ALinea, 26);
  if P = 0 then
    Exit;
  if not TryEncodeDateTime(Word(LAnio), Word(LMes), Word(LDia), Word(LHora), Word(LMin), Word(LSeg), Word(LMs), AMomento) then
    Exit;
  ANivel := Copy(ALinea, 26, P - 26);
  AMensaje := Trim(Copy(ALinea, P + 1, MaxInt));
  Result := True;
end;

class function TPorQueLento.PrimerMs(const ATexto: string): Int64;
var
  P, I, Fin: Integer;
  LDigitos: string;
begin
  Result := 0;
  P := Pos(' ms', ATexto);
  while P > 0 do
  begin
    // Los dígitos (con coma o punto decimales) que preceden a « ms».
    Fin := P - 1;
    I := Fin;
    while (I >= 1) and CharInSet(ATexto[I], ['0'..'9', '.', ',']) do
      Dec(I);
    LDigitos := Copy(ATexto, I + 1, Fin - I);
    if (LDigitos <> '') and CharInSet(LDigitos[1], ['0'..'9']) then
    begin
      // Un decimal («86,4 ms») se redondea.
      LDigitos := LDigitos.Replace(',', '.');
      Result := Round(StrToFloatDef(LDigitos, 0, TFormatSettings.Invariant));
      Exit;
    end;
    P := PosEx(' ms', ATexto, P + 1);
  end;
end;

class function TPorQueLento.Clasificar(AMomento: TDateTime; const AMensaje: string; out AEvento: TEventoLento): Boolean;
begin
  Result := True;
  AEvento := Default(TEventoLento);
  AEvento.Momento := AMomento;
  AEvento.Texto := AMensaje;
  if StartsText('paso lento:', AMensaje) then
    AEvento.Clase := clPaso
  else if StartsText('bloqueo de la base:', AMensaje) then
    AEvento.Clase := clBloqueo
  else if StartsText('consulta lenta', AMensaje) then
    AEvento.Clase := clConsulta
  else if StartsText('API ', AMensaje) then
    AEvento.Clase := clPeticion
  else
    Exit(False);
  AEvento.Milisegundos := PrimerMs(AMensaje);
end;

class function TPorQueLento.AgruparPasos(const AEventos: TArray<TEventoLento>): TArray<TGrupoPaso>;
var
  LMapa: TDictionary<string, TGrupoPaso>;
  LEvento: TEventoLento;
  LGrupo: TGrupoPaso;
  LClave: string;
  LLista: TList<TGrupoPaso>;
  P: Integer;
begin
  LMapa := TDictionary<string, TGrupoPaso>.Create;
  LLista := TList<TGrupoPaso>.Create;
  try
    for LEvento in AEventos do
    begin
      if LEvento.Clase <> clPaso then
        Continue;
      // «paso lento: clave, 123 ms»: la clave es lo que va antes de la última coma.
      LClave := Trim(Copy(LEvento.Texto, Length('paso lento:') + 1, MaxInt));
      P := LastDelimiter(',', LClave);
      if P > 0 then
        LClave := Trim(Copy(LClave, 1, P - 1));
      if not LMapa.TryGetValue(LClave, LGrupo) then
      begin
        LGrupo := Default(TGrupoPaso);
        LGrupo.Clave := LClave;
      end;
      Inc(LGrupo.Veces);
      Inc(LGrupo.TotalMs, LEvento.Milisegundos);
      if LEvento.Milisegundos > LGrupo.MaxMs then
        LGrupo.MaxMs := LEvento.Milisegundos;
      LMapa.AddOrSetValue(LClave, LGrupo);
    end;
    for LGrupo in LMapa.Values do
      LLista.Add(LGrupo);
    LLista.Sort(TComparer<TGrupoPaso>.Construct(
      function(const A, B: TGrupoPaso): Integer
      begin
        if A.TotalMs > B.TotalMs then
          Result := -1
        else if A.TotalMs < B.TotalMs then
          Result := 1
        else
          Result := CompareText(A.Clave, B.Clave);
      end));
    Result := LLista.ToArray;
  finally
    LLista.Free;
    LMapa.Free;
  end;
end;

class function TPorQueLento.Analizar(const ALineas: TArray<string>; ADesde, AHasta: TDateTime; const ARuta: string;
  AUmbralMs: Integer): TAnalisisLentitud;
var
  LEventos, LPeticiones: TList<TEventoLento>;
  LCoincidencias: TList<TCoincidencia>;
  LLinea, LNivel, LMensaje: string;
  LMomento: TDateTime;
  LEvento, LPeticion, LCausa: TEventoLento;
  LCoincidencia: TCoincidencia;
  LCausas: TList<TEventoLento>;
  LInicioP, LInicioC: TDateTime;
begin
  Result := Default(TAnalisisLentitud);
  Result.Desde := ADesde;
  Result.Hasta := AHasta;
  LEventos := TList<TEventoLento>.Create;
  LPeticiones := TList<TEventoLento>.Create;
  LCoincidencias := TList<TCoincidencia>.Create;
  try
    for LLinea in ALineas do
    begin
      if not ParsearLinea(LLinea, LMomento, LNivel, LMensaje) then
        Continue;
      if (LMomento < ADesde) or (LMomento > AHasta) then
        Continue;
      Inc(Result.LineasLeidas);
      if not Clasificar(LMomento, LMensaje, LEvento) then
        Continue;
      if LEvento.Clase = clPeticion then
      begin
        if (LEvento.Milisegundos >= AUmbralMs) and ((ARuta = '') or ContainsText(LEvento.Texto, ARuta)) then
          LPeticiones.Add(LEvento);
      end
      else
        LEventos.Add(LEvento);
    end;

    // Cada petición lenta, con lo que estaba pasando mientras duró: [fin - duración, fin] frente al intervalo de cada evento.
    for LPeticion in LPeticiones do
    begin
      LInicioP := LPeticion.Momento - LPeticion.Milisegundos / MSecsPerDay;
      LCausas := TList<TEventoLento>.Create;
      try
        for LCausa in LEventos do
        begin
          LInicioC := LCausa.Momento - LCausa.Milisegundos / MSecsPerDay;
          if (LCausa.Momento >= LInicioP) and (LInicioC <= LPeticion.Momento) then
            LCausas.Add(LCausa);
        end;
        LCausas.Sort(TComparer<TEventoLento>.Construct(
          function(const A, B: TEventoLento): Integer
          begin
            if A.Milisegundos > B.Milisegundos then
              Result := -1
            else if A.Milisegundos < B.Milisegundos then
              Result := 1
            else
              Result := 0;
          end));
        LCoincidencia.Peticion := LPeticion;
        if Integer(LCausas.Count) > MaxCausas then
          LCausas.DeleteRange(MaxCausas, Integer(LCausas.Count) - MaxCausas);
        LCoincidencia.Causas := LCausas.ToArray;
        LCoincidencias.Add(LCoincidencia);
      finally
        LCausas.Free;
      end;
    end;
    Result.Eventos := LEventos.ToArray;
    Result.Peticiones := LPeticiones.ToArray;
    Result.Coincidencias := LCoincidencias.ToArray;
  finally
    LCoincidencias.Free;
    LPeticiones.Free;
    LEventos.Free;
  end;
end;

end.