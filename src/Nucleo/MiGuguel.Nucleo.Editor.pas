// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Editor;

interface

type
  /// <summary>
  /// Abre un archivo en el editor que el usuario ha configurado (clave EditorComando de MiGuguel.ini). El comando es una
  /// plantilla con los marcadores {archivo} (o su nombre {ruta}) y {linea}, por ejemplo:
  ///   "C:\Program Files\Microsoft VS Code\Code.exe" --goto "{archivo}:{linea}"
  ///   "C:\Program Files (x86)\Embarcadero\Studio\37.0\bin\bds.exe" -ns "{archivo}"
  /// El ejecutable es la primera palabra (entre comillas si lleva espacios) y el resto son sus argumentos. Se lanza con
  /// ShellExecute y no con una consola, así que no hay interpretación de tuberías ni de «&amp;». La ruta siempre sale de la
  /// base de datos (nunca del cliente) y el número de línea es un entero validado (LineaValida).
  /// Si el ejecutable es BDSLauncher.exe y los argumentos no llevan marcadores (la plantilla que da Plantilla sin
  /// EditorComando, la misma que registra RAD Studio para los .pas), el archivo no va en la línea de comandos: se le pide
  /// por DDE con «[open("ruta")]», como hace el Explorador al hacer doble clic, y así se abre en el Delphi que ya esté
  /// abierto en vez de arrancar otro. El número de línea no llega por esa vía.
  /// </summary>
  TEditorExterno = class sealed
  public
    /// <summary>
    /// Línea del cliente: solo dígitos, de 1 a 9999999. False si está vacía, tiene signos o espacios, o queda fuera.
    /// </summary>
    class function LineaValida(const ATexto: string; out ALinea: Integer): Boolean; static;
    /// <summary>
    /// Separa la plantilla en ejecutable y argumentos, sustituyendo {archivo}, {ruta} y {linea} en los argumentos. Si la
    /// plantilla no lleva ningún marcador de ruta, la ruta se añade entre comillas al final. La línea se acota a 1..9999999.
    /// False si la plantilla está vacía o la ruta tiene comillas (no válida en Windows y peligrosa en una línea de comandos).
    /// </summary>
    class function Preparar(const APlantilla, ARuta: string; ALinea: Integer; out AEjecutable, AArgumentos: string): Boolean; static;
    /// <summary>
    /// Lanza el editor. False si no hay plantilla válida o Windows no pudo ejecutarlo. Con BDSLauncher (UsaLanzador), por
    /// DDE: False también si el lanzador no respondió o no aceptó la orden.
    /// </summary>
    class function Abrir(const APlantilla, ARuta: string; ALinea: Integer): Boolean; static;
    /// <summary>
    /// True si la plantilla lanza BDSLauncher.exe sin marcadores en los argumentos: Abrir le pasa el archivo por DDE.
    /// </summary>
    class function UsaLanzador(const APlantilla: string): Boolean; static;
    /// <summary>BDSLauncher.exe de la carpeta de ABds (la de bds.exe), o vacío si no está.</summary>
    class function LanzadorDe(const ABds: string): string; static;
    /// <summary>True si ARuta es un archivo que se abre en Delphi (.pas, .dpr, .dpk, .dfm, .fmx, .dproj, .groupproj, .inc).</summary>
    class function EsDeDelphi(const ARuta: string): Boolean; static;
    /// <summary>
    /// bds.exe de la versión más alta de RAD Studio registrada (HKCU y HKLM, Software\Embarcadero\BDS\&lt;versión&gt;,
    /// valor RootDir) que exista en disco, o vacío si no hay ninguna.
    /// </summary>
    class function DelphiInstalado: string; static;
    /// <summary>
    /// Plantilla con la que abrir ARuta: AEditorComando si no está vacío; si lo está y el archivo es de Delphi, con
    /// ALanzador (BDSLauncher.exe) «"ALanzador" "ADelphi" /np», la que registra RAD Studio, que Abrir usa por DDE; sin
    /// lanzador, ADelphi (la ruta de bds.exe) con «-pDelphi "{archivo}"», que arranca otro Delphi; si no, vacío (no hay
    /// con qué abrirlo).
    /// </summary>
    class function PlantillaCon(const AEditorComando, ARuta, ADelphi: string; const ALanzador: string = ''): string; static;
    /// <summary>PlantillaCon con el Delphi instalado en este equipo y su BDSLauncher.</summary>
    class function Plantilla(const AEditorComando, ARuta: string): string; static;
    /// <summary>True si la plantilla lanza bds.exe o BDSLauncher.exe (Delphi / RAD Studio).</summary>
    class function AbreDelphi(const APlantilla: string): Boolean; static;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  System.Win.Registry,
  Winapi.DDEml,
  Winapi.ShellAPI,
  Winapi.Windows;

const
  /// <summary>Servicio y tema DDE de BDSLauncher (HKCR\BDS.pas\shell\Open\ddeexec).</summary>
  ServicioLanzador = 'bdsLauncher';
  TemaLanzador = 'system';
  /// <summary>Lo que se espera a que un BDSLauncher recién lanzado atienda por DDE, y a que acepte la orden.</summary>
  EsperaLanzadorMs = 10000;
  /// <summary>Winapi.Windows no la declara.</summary>
  ProcesoSoloConsultaLimitada = $1000;

function QueryFullProcessImageNameW(AProceso: THandle; AFlags: DWORD; ANombre: PWideChar; var ATamano: DWORD): BOOL;
  stdcall; external kernel32 name 'QueryFullProcessImageNameW';

/// <summary>Separa la plantilla en ejecutable (sin comillas) y el resto. False si no hay ejecutable.</summary>
function SepararPlantilla(const APlantilla: string; out AEjecutable, AResto: string): Boolean;
var
  LPlantilla: string;
  LFin: Integer;
begin
  AEjecutable := '';
  AResto := '';
  LPlantilla := Trim(APlantilla);
  if LPlantilla = '' then
    Exit(False);
  if LPlantilla[1] = '"' then
  begin
    LFin := Pos('"', Copy(LPlantilla, 2, MaxInt));
    if LFin = 0 then
      Exit(False);
    AEjecutable := Copy(LPlantilla, 2, LFin - 1);
    AResto := Trim(Copy(LPlantilla, LFin + 2, MaxInt));
  end
  else
  begin
    LFin := Pos(' ', LPlantilla);
    if LFin = 0 then
      AEjecutable := LPlantilla
    else
    begin
      AEjecutable := Copy(LPlantilla, 1, LFin - 1);
      AResto := Trim(Copy(LPlantilla, LFin + 1, MaxInt));
    end;
  end;
  Result := AEjecutable <> '';
end;

function LlevaMarcadores(const AResto: string): Boolean;
begin
  Result := AResto.Contains('{archivo}') or AResto.Contains('{ruta}') or AResto.Contains('{linea}');
end;

/// <summary>Ruta completa del ejecutable del proceso, o vacío si no se puede saber.</summary>
function RutaDeProceso(AIdProceso: DWORD): string;
var
  LProceso: THandle;
  LTamano: DWORD;
begin
  Result := '';
  LProceso := OpenProcess(ProcesoSoloConsultaLimitada, False, AIdProceso);
  if LProceso = 0 then
    Exit;
  try
    SetLength(Result, 32768);
    LTamano := DWORD(Length(Result));
    if QueryFullProcessImageNameW(LProceso, 0, PWideChar(Result), LTamano) then
      SetLength(Result, LTamano)
    else
      Result := '';
  finally
    CloseHandle(LProceso);
  end;
end;

/// <summary>
/// De los servidores DDE bdsLauncher|system, la conversación con el que es ALanzador (otra versión de RAD Studio también
/// se llama bdsLauncher y abriría el archivo en su Delphi). AListas queda abierta si hay conversación: la cierra quien
/// llama con DdeDisconnectList. 0 si no hay ninguno de ALanzador.
/// </summary>
function ConversacionConLanzador(AInstancia: DWORD; AServicio, ATema: HSZ; const ALanzador: string;
  out ALista: HConvList): HConv;
var
  LInfo: TConvInfo;
  LIdProceso: DWORD;
begin
  Result := 0;
  ALista := DdeConnectList(AInstancia, AServicio, ATema, 0, nil);
  if ALista = 0 then
    Exit;
  Result := DdeQueryNextServer(ALista, 0);
  while Result <> 0 do
  begin
    FillChar(LInfo, SizeOf(LInfo), 0);
    LInfo.cb := SizeOf(LInfo);
    LIdProceso := 0;
    if (DdeQueryConvInfo(Result, QID_SYNC, @LInfo) <> 0) and (GetWindowThreadProcessId(LInfo.hwndPartner, LIdProceso) <> 0)
      and SameText(ExpandFileName(RutaDeProceso(LIdProceso)), ExpandFileName(ALanzador)) then
      Exit;
    Result := DdeQueryNextServer(ALista, Result);
  end;
  DdeDisconnectList(ALista);
  ALista := 0;
end;

/// <summary>
/// Pide a BDSLauncher que abra ARuta, como el Explorador: si ya atiende por DDE se le habla; si no, se lanza con
/// AArgumentos (sin el archivo) y se espera a que atienda. BDSLauncher se lo pasa al Delphi abierto o arranca uno.
/// </summary>
function AbrirConLanzador(const ALanzador, AArgumentos, ARuta: string): Boolean;
var
  LInstancia: Longint;
  LServicio, LTema: HSZ;
  LLista: HConvList;
  LConversacion: HConv;
  LEjecucion: TShellExecuteInfo;
  LLimite: UInt64;
  LOrden: string;
begin
  Result := False;
  LInstancia := 0;
  if DdeInitializeW(LInstancia, nil, APPCMD_CLIENTONLY, 0) <> DMLERR_NO_ERROR then
    Exit;
  try
    LServicio := DdeCreateStringHandleW(DWORD(LInstancia), ServicioLanzador, CP_WINUNICODE);
    LTema := DdeCreateStringHandleW(DWORD(LInstancia), TemaLanzador, CP_WINUNICODE);
    try
      LConversacion := ConversacionConLanzador(DWORD(LInstancia), LServicio, LTema, ALanzador, LLista);
      if LConversacion = 0 then
      begin
        FillChar(LEjecucion, SizeOf(LEjecucion), 0);
        LEjecucion.cbSize := SizeOf(LEjecucion);
        LEjecucion.fMask := SEE_MASK_NOCLOSEPROCESS or SEE_MASK_FLAG_NO_UI;
        LEjecucion.lpVerb := 'open';
        LEjecucion.lpFile := PChar(ALanzador);
        LEjecucion.lpParameters := PChar(AArgumentos);
        LEjecucion.lpDirectory := PChar(TPath.GetDirectoryName(ALanzador));
        LEjecucion.nShow := SW_SHOWNORMAL;
        if not ShellExecuteEx(@LEjecucion) then
          Exit;
        try
          if LEjecucion.hProcess <> 0 then
            WaitForInputIdle(LEjecucion.hProcess, EsperaLanzadorMs);
          LLimite := GetTickCount64 + EsperaLanzadorMs;
          repeat
            LConversacion := ConversacionConLanzador(DWORD(LInstancia), LServicio, LTema, ALanzador, LLista);
            if LConversacion <> 0 then
              Break;
            // Si el lanzador ya terminó sin atender, no hay a quién esperar.
            if (LEjecucion.hProcess <> 0) and (WaitForSingleObject(LEjecucion.hProcess, 0) = WAIT_OBJECT_0) then
              Break;
            Sleep(100);
          until GetTickCount64 > LLimite;
        finally
          if LEjecucion.hProcess <> 0 then
            CloseHandle(LEjecucion.hProcess);
        end;
      end;
      if LConversacion = 0 then
        Exit;
      try
        // La orden de HKCR\BDS.pas\shell\Open\ddeexec. La ruta no lleva comillas (lo comprueba Abrir).
        LOrden := '[open("' + ARuta + '")]';
        Result := DdeClientTransaction(PChar(LOrden), DWORD((Length(LOrden) + 1) * SizeOf(Char)), LConversacion, 0, 0,
          XTYP_EXECUTE, EsperaLanzadorMs, nil) <> 0;
      finally
        DdeDisconnectList(LLista);
      end;
    finally
      DdeFreeStringHandle(DWORD(LInstancia), LTema);
      DdeFreeStringHandle(DWORD(LInstancia), LServicio);
    end;
  finally
    DdeUninitialize(DWORD(LInstancia));
  end;
end;

class function TEditorExterno.LineaValida(const ATexto: string; out ALinea: Integer): Boolean;
var
  I: Integer;
begin
  ALinea := 0;
  Result := (ATexto <> '') and (Length(ATexto) <= 7);
  if not Result then
    Exit;
  for I := 1 to Length(ATexto) do
    if not CharInSet(ATexto[I], ['0'..'9']) then
      Exit(False);
  ALinea := StrToInt(ATexto);
  Result := (ALinea >= 1) and (ALinea <= 9999999);
end;

class function TEditorExterno.Preparar(const APlantilla, ARuta: string; ALinea: Integer; out AEjecutable,
  AArgumentos: string): Boolean;
var
  LResto: string;
begin
  AEjecutable := '';
  AArgumentos := '';
  Result := False;
  if (ARuta = '') or ARuta.Contains('"') then
    Exit;
  if ALinea < 1 then
    ALinea := 1;
  if ALinea > 9999999 then
    ALinea := 9999999;
  if not SepararPlantilla(APlantilla, AEjecutable, LResto) then
    Exit;

  // Los marcadores solo se sustituyen en los argumentos, nunca en el ejecutable. Las comillas que rodean el marcador
  // las pone la plantilla («"{archivo}"»). La ruta no puede llevar comillas (se rechaza arriba), así que no puede
  // salirse de ellas ni colar otra opción.
  if LResto.Contains('{ruta}') or LResto.Contains('{archivo}') then
    AArgumentos := StringReplace(StringReplace(LResto, '{ruta}', ARuta, [rfReplaceAll]), '{archivo}', ARuta, [rfReplaceAll])
  else
    AArgumentos := Trim(LResto + ' "' + ARuta + '"');
  AArgumentos := StringReplace(AArgumentos, '{linea}', IntToStr(ALinea), [rfReplaceAll]);
  Result := True;
end;

class function TEditorExterno.Abrir(const APlantilla, ARuta: string; ALinea: Integer): Boolean;
var
  LEjecutable, LArgumentos: string;
begin
  Result := False;
  if not Preparar(APlantilla, ARuta, ALinea, LEjecutable, LArgumentos) then
    Exit;
  if UsaLanzador(APlantilla) then
  begin
    SepararPlantilla(APlantilla, LEjecutable, LArgumentos);
    Exit(AbrirConLanzador(LEjecutable, LArgumentos, ARuta));
  end;
  Result := ShellExecute(0, 'open', PChar(LEjecutable), PChar(LArgumentos), PChar(TPath.GetDirectoryName(ARuta)),
    SW_SHOWNORMAL) > 32;
end;

class function TEditorExterno.UsaLanzador(const APlantilla: string): Boolean;
var
  LEjecutable, LResto: string;
begin
  Result := SepararPlantilla(APlantilla, LEjecutable, LResto) and SameText(ExtractFileName(LEjecutable), 'BDSLauncher.exe')
    and not LlevaMarcadores(LResto);
end;

class function TEditorExterno.LanzadorDe(const ABds: string): string;
begin
  Result := '';
  if ABds <> '' then
  begin
    Result := TPath.Combine(ExtractFilePath(ABds), 'BDSLauncher.exe');
    if not TFile.Exists(Result) then
      Result := '';
  end;
end;

class function TEditorExterno.EsDeDelphi(const ARuta: string): Boolean;
begin
  Result := MatchText(ExtractFileExt(ARuta), ['.pas', '.dpr', '.dpk', '.dfm', '.fmx', '.dproj', '.groupproj', '.inc']);
end;

class function TEditorExterno.DelphiInstalado: string;
var
  LRegistro: TRegistry;
  LVersiones: TStringList;
  LVersion, LCandidato: string;
  LMejor, LNumero: Double;
  LRaiz: HKEY;
begin
  Result := '';
  LMejor := -1;
  LVersiones := TStringList.Create;
  try
    for LRaiz in [HKEY_CURRENT_USER, HKEY_LOCAL_MACHINE] do
    begin
      LRegistro := TRegistry.Create(KEY_READ or KEY_WOW64_32KEY);
      try
        LRegistro.RootKey := LRaiz;
        if not LRegistro.OpenKeyReadOnly('Software\Embarcadero\BDS') then
          Continue;
        LVersiones.Clear;
        LRegistro.GetKeyNames(LVersiones);
        LRegistro.CloseKey;
        for LVersion in LVersiones do
        begin
          // Las claves son versiones como «37.0»; se queda la más alta que tenga su bds.exe en disco.
          if not TryStrToFloat(LVersion, LNumero, TFormatSettings.Invariant) or (LNumero <= LMejor) then
            Continue;
          if not LRegistro.OpenKeyReadOnly('Software\Embarcadero\BDS\' + LVersion) then
            Continue;
          try
            if not LRegistro.ValueExists('RootDir') then
              Continue;
            LCandidato := TPath.Combine(TPath.Combine(LRegistro.ReadString('RootDir'), 'bin'), 'bds.exe');
          finally
            LRegistro.CloseKey;
          end;
          if TFile.Exists(LCandidato) then
          begin
            LMejor := LNumero;
            Result := LCandidato;
          end;
        end;
      finally
        LRegistro.Free;
      end;
    end;
  finally
    LVersiones.Free;
  end;
end;

class function TEditorExterno.PlantillaCon(const AEditorComando, ARuta, ADelphi, ALanzador: string): string;
begin
  Result := Trim(AEditorComando);
  if (Result <> '') or (ADelphi = '') or not EsDeDelphi(ARuta) or ADelphi.Contains('"') then
    Exit;
  if (ALanzador <> '') and not ALanzador.Contains('"') then
    Result := '"' + ALanzador + '" "' + ADelphi + '" /np'
  else
    Result := '"' + ADelphi + '" -pDelphi "{archivo}"';
end;

class function TEditorExterno.Plantilla(const AEditorComando, ARuta: string): string;
var
  LDelphi: string;
begin
  // El registro solo se mira si hace falta: con EditorComando definido, o con un archivo que no es de Delphi, no.
  if (Trim(AEditorComando) <> '') or not EsDeDelphi(ARuta) then
    Result := Trim(AEditorComando)
  else
  begin
    LDelphi := DelphiInstalado;
    Result := PlantillaCon('', ARuta, LDelphi, LanzadorDe(LDelphi));
  end;
end;

class function TEditorExterno.AbreDelphi(const APlantilla: string): Boolean;
var
  LEjecutable, LArgumentos: string;
begin
  Result := Preparar(APlantilla, 'x', 1, LEjecutable, LArgumentos) and
    MatchText(ExtractFileName(LEjecutable), ['bds.exe', 'BDSLauncher.exe']);
end;

end.
