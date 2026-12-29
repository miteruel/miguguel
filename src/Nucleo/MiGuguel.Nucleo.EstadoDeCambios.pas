// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.EstadoDeCambios;

// Si el MiGuguel en marcha está al día con lo que hay en disco: el ejecutable frente a los fuentes y al último movimiento
// de git, el ejecutable en disco frente al proceso que corre, y las claves de MiGuguel.ini que han cambiado desde el
// arranque (la configuración solo se lee al arrancar). Todo sale de archivos: sin base de datos, sin red y sin lanzar
// procesos (git no se ejecuta: se lee su registro de HEAD).

interface

uses
  System.SysUtils;

type
  TParIni = record
    Clave: string;
    Valor: string;
  end;

  TTipoCambioIni = (tciAnadida, tciQuitada, tciCambiada);

  /// <summary>Una clave de MiGuguel.ini que no vale lo mismo que cuando arrancó el programa.</summary>
  TCambioIni = record
    Clave: string;
    Tipo: TTipoCambioIni;
    Antes: string;
    Ahora: string;
  end;

  /// <summary>La última vez que se movió HEAD del repositorio (un commit, un checkout...).</summary>
  TEntradaGit = record
    Valida: Boolean;
    /// <summary>Los siete primeros caracteres del hash al que apunta HEAD.</summary>
    Hash: string;
    Fecha: TDateTime;
    /// <summary>Lo que anota git: «commit: texto», «checkout: moving from...».</summary>
    Mensaje: string;
  end;

  /// <summary>Lo que se ha averiguado, para decidir si el programa en marcha está al día.</summary>
  TDatosCambios = record
    EjecutableFecha: TDateTime;
    ProcesoInicio: TDateTime;
    Git: TEntradaGit;
    /// <summary>Los fuentes más nuevos que el ejecutable (los primeros, del más nuevo al más viejo).</summary>
    FuentesNuevos: TArray<string>;
    FuentesTotal: Integer;
    IniFecha: TDateTime;
    CambiosIni: TArray<TCambioIni>;
    /// <summary>False si no se tomó la instantánea del arranque: entonces no se puede comparar el .ini.</summary>
    HayInstantanea: Boolean;
  end;

  /// <summary>Si el árbol de trabajo de git tiene cambios sin commit (git status --porcelain).</summary>
  TArbolGit = record
    /// <summary>False si no hay repositorio o git no respondió: entonces no se sabe.</summary>
    Valido: Boolean;
    /// <summary>Cuántos archivos tienen cambios (modificados, nuevos sin seguir, borrados...).</summary>
    Total: Integer;
    /// <summary>Las primeras rutas, con barras de Windows.</summary>
    Primeros: TArray<string>;
  end;

  TEstadoDeCambios = class sealed
  strict private
    class var FInstantanea: TArray<TParIni>;
    class var FHayInstantanea: Boolean;
  public
    /// <summary>Guarda cómo está MiGuguel.ini ahora. Se llama al arrancar, antes de leer la configuración.</summary>
    class procedure MarcarArranque(const ARutaIni: string); static;
    class function HayInstantanea: Boolean; static;
    class function Instantanea: TArray<TParIni>; static;
    /// <summary>Las claves de la sección [General] de un .ini. Vacío si no existe.</summary>
    class function LeerIni(const ARutaIni: string): TArray<TParIni>; static;
    /// <summary>Qué claves son distintas entre dos lecturas del .ini (sin distinguir mayúsculas en los nombres).</summary>
    class function Diferencias(const AAntes, AAhora: TArray<TParIni>): TArray<TCambioIni>; static;
    /// <summary>
    /// Interpreta una línea del registro de HEAD de git: «anterior nuevo Nombre &lt;correo&gt; marca zona&lt;tab&gt;mensaje».
    /// No devuelve el nombre ni el correo.
    /// </summary>
    class function ParsearReflog(const ALinea: string; out AEntrada: TEntradaGit): Boolean; static;
    /// <summary>La última entrada de .git\logs\HEAD de ARaiz. False si no hay repositorio o no se puede leer.</summary>
    class function UltimaEntradaGit(const ARaiz: string; out AEntrada: TEntradaGit): Boolean; static;
    /// <summary>
    /// Los .pas de ARaiz\src y el MiGuguel.dpr modificados después de AFecha, del más nuevo al más viejo (como mucho
    /// AMaximo, con rutas relativas a ARaiz). ATotal es cuántos hay.
    /// </summary>
    class function FuentesMasNuevos(const ARaiz: string; const AFecha: TDateTime; AMaximo: Integer;
      out ATotal: Integer): TArray<string>; static;
    /// <summary>
    /// Interpreta la salida de git status --porcelain: cuántos archivos tienen cambios y los primeros AMaximo.
    /// </summary>
    class function ParsearArbolGit(const ASalida: string; AMaximo: Integer): TArbolGit; static;
    /// <summary>
    /// Si el árbol de git de ARaiz está limpio. Ejecuta git (con tiempo máximo propio): no lo llames con el cerrojo de la
    /// base tomado. Valido=False si no hay repositorio o git falla.
    /// </summary>
    class function ArbolGit(const ARaiz: string; AMaximo: Integer): TArbolGit; static;
    /// <summary>Cuándo arrancó este proceso (hora local).</summary>
    class function InicioDelProceso: TDateTime; static;
    /// <summary>Lo que no está al día, una frase por problema. Vacío: está al día.</summary>
    class function Problemas(const ADatos: TDatosCambios): TArray<string>; static;
    /// <summary>
    /// Reúne lo que hace falta para decidir si el programa en marcha está al día: ARaiz es la carpeta del ejecutable y
    /// ARutaIni su MiGuguel.ini. AMaxFuentes limita cuántos fuentes nuevos se nombran.
    /// </summary>
    class function Recoger(const ARaiz, ARutaIni: string; AMaxFuentes: Integer): TDatosCambios; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.DateUtils,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.IniFiles,
  System.IOUtils,
  System.StrUtils,
  Winapi.Windows,
  MiGuguel.Nucleo.Git;

const
  Seccion = 'General';
  /// <summary>Margen para no avisar por diferencias de segundos entre la fecha del ejecutable y la del arranque.</summary>
  MargenSeg = 2;
  /// <summary>Cuántos bytes del final del registro de HEAD se leen para hallar la última línea.</summary>
  BytesFinalReflog = 8192;

function Fecha(const ADato: TDateTime): string;
begin
  Result := FormatDateTime('yyyy-mm-dd hh:nn:ss', ADato);
end;

class procedure TEstadoDeCambios.MarcarArranque(const ARutaIni: string);
begin
  FInstantanea := LeerIni(ARutaIni);
  FHayInstantanea := True;
end;

class function TEstadoDeCambios.HayInstantanea: Boolean;
begin
  Result := FHayInstantanea;
end;

class function TEstadoDeCambios.Instantanea: TArray<TParIni>;
begin
  Result := FInstantanea;
end;

class function TEstadoDeCambios.LeerIni(const ARutaIni: string): TArray<TParIni>;
var
  LIni: TMemIniFile;
  LLineas: TStringList;
  LLista: TList<TParIni>;
  LPar: TParIni;
  I, LPosicion: Integer;
begin
  Result := nil;
  if not TFile.Exists(ARutaIni) then
    Exit;
  // TMemIniFile y no TIniFile: TIniFile no admite el BOM UTF-8, y así lee el archivo igual que la configuración.
  LIni := TMemIniFile.Create(ARutaIni, TEncoding.UTF8);
  LLineas := TStringList.Create;
  LLista := TList<TParIni>.Create;
  try
    LIni.ReadSectionValues(Seccion, LLineas);
    for I := 0 to LLineas.Count - 1 do
    begin
      LPosicion := Pos('=', LLineas[I]);
      if LPosicion < 2 then
        Continue;
      LPar.Clave := Trim(Copy(LLineas[I], 1, LPosicion - 1));
      LPar.Valor := Trim(Copy(LLineas[I], LPosicion + 1, MaxInt));
      LLista.Add(LPar);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
    LLineas.Free;
    LIni.Free;
  end;
end;

class function TEstadoDeCambios.Diferencias(const AAntes, AAhora: TArray<TParIni>): TArray<TCambioIni>;
var
  LAntes, LAhora, LOriginales: TDictionary<string, string>;
  LNombres: TList<string>;
  LLista: TList<TCambioIni>;
  LPar: TParIni;
  LCambio: TCambioIni;
  LClave, LValorAntes, LValorAhora: string;
begin
  LAntes := TDictionary<string, string>.Create;
  LAhora := TDictionary<string, string>.Create;
  // Se compara sin distinguir mayúsculas, pero el nombre que se devuelve es el que escribió la persona.
  LOriginales := TDictionary<string, string>.Create;
  LNombres := TList<string>.Create;
  LLista := TList<TCambioIni>.Create;
  try
    for LPar in AAntes do
    begin
      LAntes.AddOrSetValue(LowerCase(LPar.Clave), LPar.Valor);
      LOriginales.AddOrSetValue(LowerCase(LPar.Clave), LPar.Clave);
    end;
    for LPar in AAhora do
    begin
      LAhora.AddOrSetValue(LowerCase(LPar.Clave), LPar.Valor);
      LOriginales.AddOrSetValue(LowerCase(LPar.Clave), LPar.Clave);
    end;
    for LClave in LAntes.Keys do
      LNombres.Add(LClave);
    for LClave in LAhora.Keys do
      if not LAntes.ContainsKey(LClave) then
        LNombres.Add(LClave);
    LNombres.Sort;
    for LClave in LNombres do
    begin
      LCambio.Clave := LOriginales[LClave];
      LCambio.Antes := '';
      LCambio.Ahora := '';
      if LAntes.TryGetValue(LClave, LValorAntes) and LAhora.TryGetValue(LClave, LValorAhora) then
      begin
        if LValorAntes = LValorAhora then
          Continue;
        LCambio.Tipo := tciCambiada;
        LCambio.Antes := LValorAntes;
        LCambio.Ahora := LValorAhora;
      end
      else if LAntes.TryGetValue(LClave, LValorAntes) then
      begin
        LCambio.Tipo := tciQuitada;
        LCambio.Antes := LValorAntes;
      end
      else
      begin
        LAhora.TryGetValue(LClave, LValorAhora);
        LCambio.Tipo := tciAnadida;
        LCambio.Ahora := LValorAhora;
      end;
      LLista.Add(LCambio);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
    LNombres.Free;
    LOriginales.Free;
    LAhora.Free;
    LAntes.Free;
  end;
end;

class function TEstadoDeCambios.ParsearReflog(const ALinea: string; out AEntrada: TEntradaGit): Boolean;
var
  LTabulador: Integer;
  LIzquierda, LMarca: string;
  LPartes: TArray<string>;
  LSegundos: Int64;
begin
  AEntrada := Default(TEntradaGit);
  Result := False;
  LTabulador := Pos(#9, ALinea);
  if LTabulador > 0 then
  begin
    LIzquierda := Copy(ALinea, 1, LTabulador - 1);
    AEntrada.Mensaje := Trim(Copy(ALinea, LTabulador + 1, MaxInt));
  end
  else
    LIzquierda := ALinea;
  // «anterior(40) nuevo(40) Nombre <correo> marca zona»: se necesita el hash nuevo y los dos últimos campos.
  if Length(LIzquierda) < 82 then
    Exit;
  AEntrada.Hash := Copy(LIzquierda, 42, 7);
  LPartes := Trim(LIzquierda).Split([' ']);
  if Length(LPartes) < 4 then
    Exit;
  LMarca := LPartes[Length(LPartes) - 2];
  if not TryStrToInt64(LMarca, LSegundos) then
    Exit;
  AEntrada.Fecha := UnixToDateTime(LSegundos, False);
  AEntrada.Valida := True;
  Result := True;
end;

class function TEstadoDeCambios.UltimaEntradaGit(const ARaiz: string; out AEntrada: TEntradaGit): Boolean;
var
  LRuta, LTexto, LLinea, LUltima: string;
  LFlujo: TFileStream;
  LBytes: TBytes;
  LLeer, LFlujoTamano: Int64;
  LInicio: Integer;
begin
  AEntrada := Default(TEntradaGit);
  Result := False;
  LRuta := TPath.Combine(TPath.Combine(TPath.Combine(ARaiz, '.git'), 'logs'), 'HEAD');
  if not TFile.Exists(LRuta) then
    Exit;
  try
    LFlujo := TFileStream.Create(LRuta, fmOpenRead or fmShareDenyNone);
    try
      LFlujoTamano := LFlujo.Size;
      LLeer := LFlujo.Size;
      if LLeer > BytesFinalReflog then
        LLeer := BytesFinalReflog;
      SetLength(LBytes, Integer(LLeer));
      LFlujo.Position := LFlujo.Size - LLeer;
      if LLeer > 0 then
        LFlujo.ReadBuffer(LBytes[0], Integer(LLeer));
    finally
      LFlujo.Free;
    end;
  except
    on Exception do
      Exit;
  end;
  // Si se leyó solo el final del archivo, el primer byte puede caer en mitad de un carácter UTF-8 (los bytes 10xxxxxx son
  // continuaciones): se descartan, porque Delphi rechaza con EEncodingError el UTF-8 que empieza cortado.
  LInicio := 0;
  if LLeer < LFlujoTamano then
    while (LInicio < Length(LBytes)) and ((LBytes[LInicio] and $C0) = $80) do
      Inc(LInicio);
  try
    LTexto := TEncoding.UTF8.GetString(LBytes, LInicio, Integer(Length(LBytes)) - LInicio);
  except
    on EEncodingError do
      Exit;
  end;
  LUltima := '';
  for LLinea in LTexto.Replace(#13#10, #10).Split([#10]) do
    if Trim(LLinea) <> '' then
      LUltima := LLinea;
  if LUltima = '' then
    Exit;
  Result := ParsearReflog(LUltima, AEntrada);
end;

class function TEstadoDeCambios.FuentesMasNuevos(const ARaiz: string; const AFecha: TDateTime; AMaximo: Integer;
  out ATotal: Integer): TArray<string>;
type
  TFuente = record
    Ruta: string;
    Fecha: TDateTime;
  end;
var
  LLista: TList<TFuente>;
  LFuente: TFuente;
  LRuta, LRaizCompleta, LDpr: string;
  LSalida: TList<string>;
  I: Integer;
begin
  ATotal := 0;
  Result := nil;
  LRaizCompleta := IncludeTrailingPathDelimiter(TPath.GetFullPath(ARaiz));
  LLista := TList<TFuente>.Create;
  LSalida := TList<string>.Create;
  try
    if TDirectory.Exists(TPath.Combine(ARaiz, 'src')) then
      for LRuta in TDirectory.GetFiles(TPath.Combine(ARaiz, 'src'), '*.pas', TSearchOption.soAllDirectories) do
      begin
        LFuente.Fecha := TFile.GetLastWriteTime(LRuta);
        if LFuente.Fecha > AFecha then
        begin
          LFuente.Ruta := LRuta;
          LLista.Add(LFuente);
        end;
      end;
    for LDpr in TDirectory.GetFiles(ARaiz, 'MiGuguel.dpr', TSearchOption.soTopDirectoryOnly) do
    begin
      LFuente.Fecha := TFile.GetLastWriteTime(LDpr);
      if LFuente.Fecha > AFecha then
      begin
        LFuente.Ruta := LDpr;
        LLista.Add(LFuente);
      end;
    end;
    LLista.Sort(TComparer<TFuente>.Construct(
      function(const A, B: TFuente): Integer
      begin
        Result := CompareDateTime(B.Fecha, A.Fecha);
      end));
    ATotal := Integer(LLista.Count);
    for I := 0 to Integer(LLista.Count) - 1 do
    begin
      if (AMaximo > 0) and (LSalida.Count >= AMaximo) then
        Break;
      LRuta := TPath.GetFullPath(LLista[I].Ruta);
      if StartsText(LRaizCompleta, LRuta) then
        LRuta := Copy(LRuta, Length(LRaizCompleta) + 1, MaxInt);
      LSalida.Add(LRuta);
    end;
    Result := LSalida.ToArray;
  finally
    LSalida.Free;
    LLista.Free;
  end;
end;

class function TEstadoDeCambios.ParsearArbolGit(const ASalida: string; AMaximo: Integer): TArbolGit;
var
  LLinea, LRuta: string;
  LLista: TList<string>;
begin
  Result := Default(TArbolGit);
  Result.Valido := True;
  LLista := TList<string>.Create;
  try
    for LLinea in ASalida.Replace(#13#10, #10).Split([#10]) do
    begin
      // «XY ruta»: dos letras de estado, un espacio y la ruta (en un renombrado, «ruta -> nueva»).
      if Length(Trim(LLinea)) < 4 then
        Continue;
      Inc(Result.Total);
      if (AMaximo > 0) and (LLista.Count >= AMaximo) then
        Continue;
      LRuta := Copy(LLinea, 4, MaxInt).Trim.DeQuotedString('"');
      LLista.Add(LRuta.Replace('/', '\'));
    end;
    Result.Primeros := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TEstadoDeCambios.ArbolGit(const ARaiz: string; AMaximo: Integer): TArbolGit;
var
  LGit: TResultadoGit;
begin
  Result := Default(TArbolGit);
  if not TDirectory.Exists(TPath.Combine(ARaiz, '.git')) then
    Exit;
  LGit := TGit.Ejecutar(ARaiz, ['-c', 'core.fsmonitor=false', 'status', '--porcelain']);
  if LGit.Correcto then
    Result := ParsearArbolGit(LGit.Salida, AMaximo);
end;

class function TEstadoDeCambios.InicioDelProceso: TDateTime;
var
  LCreacion, LSalida, LNucleo, LUsuario, LLocal: TFileTime;
  LSistema: TSystemTime;
begin
  Result := Now;
  if not GetProcessTimes(GetCurrentProcess, LCreacion, LSalida, LNucleo, LUsuario) then
    Exit;
  if FileTimeToLocalFileTime(LCreacion, LLocal) and FileTimeToSystemTime(LLocal, LSistema) then
    Result := SystemTimeToDateTime(LSistema);
end;

class function TEstadoDeCambios.Recoger(const ARaiz, ARutaIni: string; AMaxFuentes: Integer): TDatosCambios;
begin
  Result := Default(TDatosCambios);
  Result.EjecutableFecha := TFile.GetLastWriteTime(ParamStr(0));
  Result.ProcesoInicio := InicioDelProceso;
  UltimaEntradaGit(ARaiz, Result.Git);
  Result.FuentesNuevos := FuentesMasNuevos(ARaiz, Result.EjecutableFecha, AMaxFuentes, Result.FuentesTotal);
  if TFile.Exists(ARutaIni) then
    Result.IniFecha := TFile.GetLastWriteTime(ARutaIni);
  Result.HayInstantanea := HayInstantanea;
  if Result.HayInstantanea then
    Result.CambiosIni := Diferencias(Instantanea, LeerIni(ARutaIni));
end;

class function TEstadoDeCambios.Problemas(const ADatos: TDatosCambios): TArray<string>;
var
  LLista: TList<string>;
  LCambio: TCambioIni;
  LClaves: string;
begin
  LLista := TList<string>.Create;
  try
    if SecondsBetween(ADatos.EjecutableFecha, ADatos.ProcesoInicio) > MargenSeg then
      if ADatos.EjecutableFecha > ADatos.ProcesoInicio then
        LLista.Add(TrF('El ejecutable en disco (compilado el %s) es más nuevo que el proceso en marcha (arrancó el %s): ' +
          'reinicia el servidor para usarlo.', [Fecha(ADatos.EjecutableFecha), Fecha(ADatos.ProcesoInicio)]));
    if ADatos.FuentesTotal > 0 then
      LLista.Add(TrF('Hay %d archivo(s) de src\ más nuevos que el ejecutable: sus cambios pueden no estar compilados en ' +
        'él (el más nuevo: %s).', [ADatos.FuentesTotal, ADatos.FuentesNuevos[0]]));
    if ADatos.Git.Valida and (ADatos.Git.Fecha > ADatos.EjecutableFecha) then
      LLista.Add(TrF('HEAD se movió el %s (%s: %s), después de compilar el ejecutable. Puede ser solo documentación: ' +
        'mira los fuentes de arriba.', [Fecha(ADatos.Git.Fecha), ADatos.Git.Hash, ADatos.Git.Mensaje]));
    if Length(ADatos.CambiosIni) > 0 then
    begin
      LClaves := '';
      for LCambio in ADatos.CambiosIni do
      begin
        if LClaves <> '' then
          LClaves := LClaves + ', ';
        LClaves := LClaves + LCambio.Clave;
      end;
      LLista.Add(TrF('MiGuguel.ini tiene claves distintas de cuando arrancó el programa (%s): la configuración solo se ' +
        'lee al arrancar, hay que reiniciar para que valgan.', [LClaves]));
    end
    else if ADatos.HayInstantanea and (ADatos.IniFecha > ADatos.ProcesoInicio) then
      LLista.Add(TrF('MiGuguel.ini se guardó después del arranque (%s) pero sin cambiar ningún valor.', [Fecha(ADatos.IniFecha)]));
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

end.
