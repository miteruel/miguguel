// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.DiffSemantico;

interface

type
  TTipoCambioRutina = (tcrAnadida, tcrQuitada, tcrFirma, tcrCuerpo, tcrMovida, tcrRenombrada);

  /// <summary>Una rutina implementada, sacada del texto de una unidad.</summary>
  TRutinaFuente = record
    /// <summary>Nombre en minúsculas, con «#2», «#3»... si hay sobrecargas con el mismo nombre.</summary>
    Clave: string;
    Nombre: string;
    /// <summary>Cabecera con los espacios normalizados.</summary>
    Firma: string;
    /// <summary>Cuerpo sin espacios sobrantes ni líneas vacías, una línea por renglón.</summary>
    Cuerpo: string;
    Linea: Integer;
    LineasCuerpo: Integer;
    HashCuerpo: string;
  end;

  TCambioRutina = record
    Tipo: TTipoCambioRutina;
    Nombre: string;
    /// <summary>Firma antes y ahora, líneas del cuerpo que cambian, de dónde viene...</summary>
    Detalle: string;
    /// <summary>Línea de la rutina en la versión nueva (0 si se quitó).</summary>
    Linea: Integer;
    HashCuerpo: string;
    LineasCuerpo: Integer;
    /// <summary>Uso interno al enlazar movidas: la entrada ya está absorbida por otra.</summary>
    Descartar: Boolean;
  end;

  TDiffArchivo = record
    Ruta: string;
    /// <summary>modificado, nuevo o borrado.</summary>
    Estado: string;
    Cambios: TArray<TCambioRutina>;
  end;

  /// <summary>
  /// Resume un diff por rutina en vez de por línea: cuáles se añaden, se quitan, cambian de firma o de cuerpo, y cuáles solo
  /// se mueven de unidad o cambian de nombre. Solo Pascal y solo rutinas implementadas: asume el formato estándar de Delphi,
  /// en el que cada rutina empieza en la columna 0 con su palabra clave y acaba en una línea «end;» en la columna 0. Los
  /// cambios en declaraciones de tipos, constantes o cláusulas uses no se resumen.
  /// </summary>
  TDiffSemantico = class sealed
  public
    /// <summary>Las rutinas implementadas de un texto, en orden.</summary>
    class function Rutinas(const ATexto: string): TArray<TRutinaFuente>; static;
    /// <summary>Qué rutinas cambian entre dos versiones de la misma unidad. Función pura.</summary>
    class function CompararTextos(const AViejo, ANuevo: string): TArray<TCambioRutina>; static;
    /// <summary>
    /// Convierte «quitada aquí y añadida allí con el mismo cuerpo» en «movida», y la que cambia solo de nombre en
    /// «renombrada». Hace falta un cuerpo de tres líneas para mover y de seis para renombrar: uno más corto coincide por azar.
    /// </summary>
    class procedure EnlazarMovidas(var AArchivos: TArray<TDiffArchivo>); static;
    /// <summary>
    /// Los archivos .pas de ARaiz que cambian respecto a ABase (una revisión de git), con sus rutinas afectadas. Incluye los
    /// no seguidos. Si git falla, AError dice por qué y el resultado va vacío.
    /// </summary>
    class function DeGit(const ARaiz, ABase: string; out AError: string): TArray<TDiffArchivo>; static;
    class function NombreTipo(ATipo: TTipoCambioRutina): string; static;
    /// <summary>True si es un nombre de revisión que se puede pasar a git sin riesgo (sin opciones ni espacios).</summary>
    class function EsBaseValida(const ABase: string): Boolean; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.Hash,
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Diferencias,
  MiGuguel.Nucleo.Git;

const
  MinLineasParaMover = 3;
  MinLineasParaRenombrar = 6;

function LineasDe(const ATexto: string): TArray<string>;
begin
  Result := ATexto.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
end;

/// <summary>La línea con los espacios y tabuladores seguidos reducidos a uno y sin los de los extremos.</summary>
function Normalizar(const ALinea: string): string;
var
  I: Integer;
  LPendiente: Boolean;
begin
  Result := '';
  LPendiente := False;
  for I := 1 to Length(ALinea) do
    if CharInSet(ALinea[I], [' ', #9]) then
      LPendiente := Result <> ''
    else
    begin
      if LPendiente then
        Result := Result + ' ';
      LPendiente := False;
      Result := Result + ALinea[I];
    end;
end;

/// <summary>Palabra clave con la que empieza una rutina en la columna 0, o '' si la línea no empieza una rutina.</summary>
function InicioDeRutina(const ALinea: string): string;
var
  LTexto, LPalabra: string;
  I: Integer;
begin
  Result := '';
  if (ALinea = '') or CharInSet(ALinea[1], [' ', #9]) then
    Exit;
  LTexto := LowerCase(ALinea);
  if StartsText('class ', LTexto) then
    LTexto := Copy(LTexto, 7, MaxInt);
  LPalabra := '';
  for I := 1 to Length(LTexto) do
    if CharInSet(LTexto[I], ['a'..'z']) then
      LPalabra := LPalabra + LTexto[I]
    else
      Break;
  if (LPalabra = 'procedure') or (LPalabra = 'function') or (LPalabra = 'constructor') or (LPalabra = 'destructor') then
    Result := LPalabra;
end;

function Cuenta(const ATexto: string; ACaracter: Char): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to Length(ATexto) do
    if ATexto[I] = ACaracter then
      Inc(Result);
end;

class function TDiffSemantico.NombreTipo(ATipo: TTipoCambioRutina): string;
begin
  case ATipo of
    tcrAnadida: Result := 'nueva';
    tcrQuitada: Result := 'quitada';
    tcrFirma: Result := 'firma cambiada';
    tcrCuerpo: Result := 'cuerpo cambiado';
    tcrMovida: Result := 'movida';
  else
    Result := 'renombrada';
  end;
end;

class function TDiffSemantico.Rutinas(const ATexto: string): TArray<TRutinaFuente>;
var
  LLineas: TArray<string>;
  LLista: TList<TRutinaFuente>;
  LClaves: TDictionary<string, Integer>;
  LRutina: TRutinaFuente;
  LCabecera, LCuerpo, LPalabra, LResto, LClave: string;
  I, J, K, LFinCabecera, LFin, LBalance, LInicioImplementacion, LUltima, LVeces: Integer;
begin
  LLineas := LineasDe(ATexto);
  LUltima := Integer(Length(LLineas)) - 1;
  LInicioImplementacion := 0;
  for I := 0 to LUltima do
    if SameText(TrimRight(LLineas[I]), 'implementation') then
    begin
      LInicioImplementacion := I + 1;
      Break;
    end;
  LLista := TList<TRutinaFuente>.Create;
  LClaves := TDictionary<string, Integer>.Create;
  try
    I := LInicioImplementacion;
    while I <= LUltima do
    begin
      LPalabra := InicioDeRutina(LLineas[I]);
      if LPalabra = '' then
      begin
        Inc(I);
        Continue;
      end;
      // Cabecera: puede ocupar varias líneas hasta el «;» con los paréntesis cerrados.
      LCabecera := Trim(LLineas[I]);
      LFinCabecera := I;
      LBalance := Cuenta(LCabecera, '(') - Cuenta(LCabecera, ')');
      while (not (EndsText(';', TrimRight(LCabecera)) and (LBalance <= 0))) and (LFinCabecera < LUltima) and
        (LFinCabecera - I < 12) do
      begin
        Inc(LFinCabecera);
        LCabecera := LCabecera + ' ' + Trim(LLineas[LFinCabecera]);
        LBalance := Cuenta(LCabecera, '(') - Cuenta(LCabecera, ')');
      end;
      // «forward» y «external» no llevan cuerpo: en la propia cabecera o en la línea siguiente.
      if ContainsText(LCabecera, 'forward;') or ContainsText(LCabecera, ' external') then
      begin
        I := LFinCabecera + 1;
        Continue;
      end;
      J := LFinCabecera + 1;
      while (J <= LUltima) and (Trim(LLineas[J]) = '') do
        Inc(J);
      if (J <= LUltima) and (StartsText('forward;', Trim(LLineas[J])) or StartsText('external', Trim(LLineas[J]))) then
      begin
        I := J + 1;
        Continue;
      end;
      // Cuerpo: hasta «end;» en la columna 0, o hasta donde empieza la siguiente rutina.
      LFin := LUltima;
      for K := LFinCabecera + 1 to LUltima do
      begin
        if TrimRight(LLineas[K]) = 'end;' then
        begin
          LFin := K;
          Break;
        end;
        if InicioDeRutina(LLineas[K]) <> '' then
        begin
          LFin := K - 1;
          Break;
        end;
      end;
      LCuerpo := '';
      LRutina := Default(TRutinaFuente);
      for K := LFinCabecera + 1 to LFin do
        if Normalizar(LLineas[K]) <> '' then
        begin
          LCuerpo := LCuerpo + IfThen(LCuerpo <> '', #10, '') + Normalizar(LLineas[K]);
          Inc(LRutina.LineasCuerpo);
        end;
      // Nombre: lo que sigue a la palabra clave hasta un paréntesis, dos puntos, punto y coma o espacio.
      LResto := Trim(LCabecera);
      if StartsText('class ', LResto) then
        LResto := Trim(Copy(LResto, 7, MaxInt));
      LResto := Trim(Copy(LResto, Length(LPalabra) + 1, MaxInt));
      LRutina.Nombre := '';
      for K := 1 to Length(LResto) do
        if CharInSet(LResto[K], ['(', ':', ';', ' ', #9]) then
          Break
        else
          LRutina.Nombre := LRutina.Nombre + LResto[K];
      LClave := LowerCase(LRutina.Nombre);
      if LClaves.TryGetValue(LClave, LVeces) then
      begin
        LClaves[LClave] := LVeces + 1;
        LClave := LClave + '#' + IntToStr(LVeces + 1);
      end
      else
        LClaves.Add(LClave, 1);
      LRutina.Clave := LClave;
      LRutina.Firma := Normalizar(LCabecera);
      LRutina.Cuerpo := LCuerpo;
      LRutina.Linea := I + 1;
      LRutina.HashCuerpo := THashMD5.GetHashString(LCuerpo);
      LLista.Add(LRutina);
      I := LFin + 1;
    end;
    Result := LLista.ToArray;
  finally
    LClaves.Free;
    LLista.Free;
  end;
end;

class function TDiffSemantico.CompararTextos(const AViejo, ANuevo: string): TArray<TCambioRutina>;
var
  LViejas, LNuevas: TArray<TRutinaFuente>;
  LMapaViejas, LMapaNuevas: TDictionary<string, TRutinaFuente>;
  LLista: TList<TCambioRutina>;
  LRutina, LVieja: TRutinaFuente;
  LCambio: TCambioRutina;
  LDiferencias: TArray<TLineaDiff>;
  LLinea: TLineaDiff;
  LDemasiado: Boolean;
  LMas, LMenos: Integer;
begin
  LViejas := Rutinas(AViejo);
  LNuevas := Rutinas(ANuevo);
  LMapaViejas := TDictionary<string, TRutinaFuente>.Create;
  LMapaNuevas := TDictionary<string, TRutinaFuente>.Create;
  LLista := TList<TCambioRutina>.Create;
  try
    for LRutina in LViejas do
      LMapaViejas.Add(LRutina.Clave, LRutina);
    for LRutina in LNuevas do
      LMapaNuevas.Add(LRutina.Clave, LRutina);

    for LRutina in LNuevas do
    begin
      LCambio := Default(TCambioRutina);
      LCambio.Nombre := LRutina.Nombre;
      LCambio.Linea := LRutina.Linea;
      LCambio.HashCuerpo := LRutina.HashCuerpo;
      LCambio.LineasCuerpo := LRutina.LineasCuerpo;
      if not LMapaViejas.TryGetValue(LRutina.Clave, LVieja) then
      begin
        LCambio.Tipo := tcrAnadida;
        LLista.Add(LCambio);
      end
      else if LVieja.Firma <> LRutina.Firma then
      begin
        LCambio.Tipo := tcrFirma;
        LCambio.Detalle := TrF('antes: %s · ahora: %s', [LVieja.Firma, LRutina.Firma]);
        if LVieja.Cuerpo <> LRutina.Cuerpo then
          LCambio.Detalle := LCambio.Detalle + ' ' + Tr('· el cuerpo también cambia');
        LLista.Add(LCambio);
      end
      else if LVieja.Cuerpo <> LRutina.Cuerpo then
      begin
        LCambio.Tipo := tcrCuerpo;
        LDiferencias := TDiferencias.Comparar(LineasDe(LVieja.Cuerpo), LineasDe(LRutina.Cuerpo), LDemasiado);
        LMas := 0;
        LMenos := 0;
        for LLinea in LDiferencias do
          case LLinea.Tipo of
            tlAnadida: Inc(LMas);
            tlQuitada: Inc(LMenos);
          end;
        if LDemasiado then
          LCambio.Detalle := Tr('cuerpo muy largo para contar las líneas')
        else
          LCambio.Detalle := TrF('+%d −%d líneas', [LMas, LMenos]);
        LLista.Add(LCambio);
      end;
    end;
    for LRutina in LViejas do
      if not LMapaNuevas.ContainsKey(LRutina.Clave) then
      begin
        LCambio := Default(TCambioRutina);
        LCambio.Tipo := tcrQuitada;
        LCambio.Nombre := LRutina.Nombre;
        LCambio.HashCuerpo := LRutina.HashCuerpo;
        LCambio.LineasCuerpo := LRutina.LineasCuerpo;
        LCambio.Detalle := TrF('estaba en la línea %d', [LRutina.Linea]);
        LLista.Add(LCambio);
      end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
    LMapaNuevas.Free;
    LMapaViejas.Free;
  end;
end;

class procedure TDiffSemantico.EnlazarMovidas(var AArchivos: TArray<TDiffArchivo>);
var
  LArchivoQ, LIndiceQ, LArchivoA, LIndiceA, N: Integer;
  LQuitada, LAnadida: TCambioRutina;
  LNueva: TArray<TCambioRutina>;
  LCambio: TCambioRutina;
  LDonde: string;
begin
  for LArchivoQ := 0 to Integer(Length(AArchivos)) - 1 do
    for LIndiceQ := 0 to Integer(Length(AArchivos[LArchivoQ].Cambios)) - 1 do
    begin
      LQuitada := AArchivos[LArchivoQ].Cambios[LIndiceQ];
      if (LQuitada.Tipo <> tcrQuitada) or LQuitada.Descartar or (LQuitada.LineasCuerpo < MinLineasParaMover) then
        Continue;
      for LArchivoA := 0 to Integer(Length(AArchivos)) - 1 do
      begin
        for LIndiceA := 0 to Integer(Length(AArchivos[LArchivoA].Cambios)) - 1 do
        begin
          LAnadida := AArchivos[LArchivoA].Cambios[LIndiceA];
          if (LAnadida.Tipo <> tcrAnadida) or LAnadida.Descartar or (LAnadida.HashCuerpo <> LQuitada.HashCuerpo) then
            Continue;
          LDonde := IfThen(LArchivoA <> LArchivoQ, ' (en ' + AArchivos[LArchivoQ].Ruta + ')', '');
          if SameText(LAnadida.Nombre, LQuitada.Nombre) then
          begin
            if LArchivoA = LArchivoQ then
              Continue;
            AArchivos[LArchivoA].Cambios[LIndiceA].Tipo := tcrMovida;
            AArchivos[LArchivoA].Cambios[LIndiceA].Detalle := TrF('viene de %s, sin cambios',
              [AArchivos[LArchivoQ].Ruta]);
          end
          else if LQuitada.LineasCuerpo >= MinLineasParaRenombrar then
          begin
            AArchivos[LArchivoA].Cambios[LIndiceA].Tipo := tcrRenombrada;
            AArchivos[LArchivoA].Cambios[LIndiceA].Detalle := TrF('antes se llamaba %s%s', [LQuitada.Nombre, LDonde]);
          end
          else
            Continue;
          AArchivos[LArchivoQ].Cambios[LIndiceQ].Descartar := True;
          Break;
        end;
        if AArchivos[LArchivoQ].Cambios[LIndiceQ].Descartar then
          Break;
      end;
    end;
  // Las quitadas absorbidas por una movida o renombrada ya no se muestran.
  for LArchivoQ := 0 to Integer(Length(AArchivos)) - 1 do
  begin
    SetLength(LNueva, 0);
    N := 0;
    for LCambio in AArchivos[LArchivoQ].Cambios do
      if not LCambio.Descartar then
      begin
        SetLength(LNueva, N + 1);
        LNueva[N] := LCambio;
        Inc(N);
      end;
    AArchivos[LArchivoQ].Cambios := LNueva;
  end;
end;

class function TDiffSemantico.EsBaseValida(const ABase: string): Boolean;
var
  I: Integer;
begin
  Result := (ABase <> '') and (Length(ABase) <= 100) and (ABase[1] <> '-');
  if not Result then
    Exit;
  for I := 1 to Length(ABase) do
    if not CharInSet(ABase[I], ['A'..'Z', 'a'..'z', '0'..'9', '_', '.', '/', '~', '^', '@', '{', '}', '-']) then
      Exit(False);
end;

class function TDiffSemantico.DeGit(const ARaiz, ABase: string; out AError: string): TArray<TDiffArchivo>;
var
  LLista: TList<TDiffArchivo>;
  LDiff, LNoSeguidos, LViejo: TResultadoGit;
  LLinea: string;
  LPartes: TArray<string>;
  LArchivo: TDiffArchivo;
  LRutaVieja, LRutaNueva, LTextoViejo, LTextoNuevo, LCompleta: string;
  LEstado: Char;
  LYaVistos: TList<string>;

  procedure Procesar(const ARutaAntes, ARutaAhora: string; AEstado: Char);
  begin
    LArchivo := Default(TDiffArchivo);
    // Git devuelve rutas con «/»; en Windows se enseñan con «\» como el resto del programa.
    LArchivo.Ruta := ARutaAhora.Replace('/', '\');
    LTextoViejo := '';
    LTextoNuevo := '';
    if AEstado <> 'A' then
    begin
      LViejo := TGit.Ejecutar(ARaiz, ['show', ABase + ':./' + ARutaAntes]);
      if LViejo.Correcto then
        LTextoViejo := LViejo.Salida;
    end;
    LCompleta := TPath.Combine(ARaiz, ARutaAhora);
    if AEstado <> 'D' then
    begin
      if not TFile.Exists(LCompleta) then
        Exit;
      // La misma decodificación que usa TGit para la versión vieja: si no, un byte ANSI daría un cambio falso.
      LTextoNuevo := TGit.Texto(TFile.ReadAllBytes(LCompleta));
    end;
    case AEstado of
      'A': LArchivo.Estado := 'nuevo';
      'D': LArchivo.Estado := 'borrado';
    else
      LArchivo.Estado := 'modificado';
    end;
    LArchivo.Cambios := CompararTextos(LTextoViejo, LTextoNuevo);
    LLista.Add(LArchivo);
  end;

begin
  AError := '';
  Result := nil;
  LDiff := TGit.Ejecutar(ARaiz, ['-c', 'core.fsmonitor=false', 'diff', '--name-status', '--relative', ABase, '--', '*.pas']);
  if not LDiff.Correcto then
  begin
    AError := Trim(Copy(LDiff.Salida, 1, 300));
    if AError = '' then
      AError := TrF('git no pudo comparar con «%s».', [ABase]);
    Exit;
  end;
  LLista := TList<TDiffArchivo>.Create;
  LYaVistos := TList<string>.Create;
  try
    for LLinea in LineasDe(LDiff.Salida) do
    begin
      if Trim(LLinea) = '' then
        Continue;
      LPartes := LLinea.Split([#9]);
      if Integer(Length(LPartes)) < 2 then
        Continue;
      LEstado := LPartes[0][1];
      if (LEstado = 'R') and (Integer(Length(LPartes)) >= 3) then
      begin
        LRutaVieja := LPartes[1];
        LRutaNueva := LPartes[2];
      end
      else
      begin
        LRutaVieja := LPartes[1];
        LRutaNueva := LPartes[1];
      end;
      if (LEstado = 'C') then
        LEstado := 'A';
      LYaVistos.Add(LowerCase(LRutaNueva));
      Procesar(LRutaVieja, LRutaNueva, LEstado);
    end;
    // Los archivos que git aún no sigue.
    LNoSeguidos := TGit.Ejecutar(ARaiz, ['ls-files', '--others', '--exclude-standard', '--', '*.pas']);
    if LNoSeguidos.Correcto then
      for LLinea in LineasDe(LNoSeguidos.Salida) do
        if (Trim(LLinea) <> '') and (not LYaVistos.Contains(LowerCase(Trim(LLinea)))) then
          Procesar(Trim(LLinea), Trim(LLinea), 'A');
    Result := LLista.ToArray;
  finally
    LYaVistos.Free;
    LLista.Free;
  end;
  EnlazarMovidas(Result);
end;

end.
