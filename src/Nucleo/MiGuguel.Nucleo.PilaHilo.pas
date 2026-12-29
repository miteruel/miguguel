unit MiGuguel.Nucleo.PilaHilo;

// Copyright: Antonio Alcazar Ruiz 2026

/// <summary>
/// La pila de llamadas de otro hilo del proceso, para la caja negra de cuelgues: cuando un hilo retiene el cerrojo de la
/// base demasiado tiempo, saber en qué rutina está vale más que cualquier cifra. Win64: suspende el hilo, lee su
/// contexto y recorre la pila con las tablas de desenrollado del propio ejecutable (RtlLookupFunctionEntry y
/// RtlVirtualUnwind). Mientras el hilo está suspendido no se reserva memoria: podría tener tomado el gestor de memoria y
/// el proceso entero se quedaría esperando. Los nombres salen del .map que deja construir.cmd (-GD) junto al ejecutable;
/// sin él, se dan módulo y desplazamiento.
/// </summary>

interface

uses
  System.Generics.Collections;

type
  TPilaHilo = class
  public const
    MaxMarcos = 48;
  public
    /// <summary>
    /// Direcciones de retorno de la pila del hilo AHilo, la más reciente primero. Vacío si no se pudo (hilo que ya no
    /// existe, el propio hilo, o fuera de Win64).
    /// </summary>
    class function Capturar(AHilo: Cardinal): TArray<UInt64>; static;
    /// <summary>
    /// Cada dirección como «Unidad.Rutina + desplazamiento» según el .map (ARutaMap) del módulo que la contiene; si la
    /// dirección no es del ejecutable o no hay .map, «módulo+0xRVA».
    /// </summary>
    class function Simbolizar(const ADirecciones: TArray<UInt64>; const ARutaMap: string): TArray<string>; static;
    /// <summary>Lee la sección «Publics by Value» de un .map: (RVA, nombre), ordenada por RVA. Público para las pruebas.</summary>
    class function LeerMapa(const ARutaMap: string; ARvaCodigo: UInt64): TArray<TPair<UInt64, string>>; static;
  end;

implementation

uses
  System.Classes, System.Generics.Defaults, System.IOUtils, System.SysUtils,
  Winapi.Windows;

{$IFDEF WIN64}
type
  TRuntimeFunction = record
    BeginAddress, EndAddress, UnwindData: Cardinal;
  end;
  PRuntimeFunction = ^TRuntimeFunction;

function RtlLookupFunctionEntry(AControlPc: UInt64; out AImageBase: UInt64; AHistoryTable: Pointer): PRuntimeFunction;
  stdcall; external kernel32 name 'RtlLookupFunctionEntry';
function RtlVirtualUnwind(AHandlerType: Cardinal; AImageBase, AControlPc: UInt64; AFunctionEntry: PRuntimeFunction;
  var AContext: TContext; out AHandlerData: Pointer; out AEstablisherFrame: UInt64; AContextPointers: Pointer): Pointer;
  stdcall; external kernel32 name 'RtlVirtualUnwind';
{$ENDIF}

const
  GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS = $4;
  GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT = $2;

function OpenThread(ADesiredAccess: DWORD; AInheritHandle: BOOL; AThreadId: DWORD): THandle; stdcall;
  external kernel32 name 'OpenThread';
function GetModuleHandleEx(AFlags: DWORD; AModuleName: PWideChar; out AModule: HMODULE): BOOL; stdcall;
  external kernel32 name 'GetModuleHandleExW';

const
  THREAD_GET_CONTEXT = $0008;
  THREAD_SUSPEND_RESUME = $0002;
  THREAD_QUERY_INFORMATION = $0040;

class function TPilaHilo.Capturar(AHilo: Cardinal): TArray<UInt64>;
{$IFDEF WIN64}
var
  LManija: THandle;
  LBuffer: array[0..SizeOf(TContext) + 15] of Byte;
  LContexto: PContext;
  LMarcos: TArray<UInt64>;
  LCuantos: Integer;
  LBase, LMarco: UInt64;
  LFuncion: PRuntimeFunction;
  LDatos: Pointer;
begin
  Result := nil;
  if (AHilo = 0) or (AHilo = GetCurrentThreadId) then
    Exit;
  LManija := OpenThread(THREAD_GET_CONTEXT or THREAD_SUSPEND_RESUME or THREAD_QUERY_INFORMATION, False, AHilo);
  if LManija = 0 then
    Exit;
  try
    // Todo lo que necesita memoria, antes de suspender.
    SetLength(LMarcos, MaxMarcos);
    LCuantos := 0;
    // CONTEXT debe ir alineado a 16 bytes en Win64.
    LContexto := PContext((NativeUInt(@LBuffer[0]) + 15) and not NativeUInt(15));
    FillChar(LContexto^, SizeOf(TContext), 0);
    LContexto.ContextFlags := CONTEXT_FULL;
    if SuspendThread(LManija) = Cardinal(-1) then
      Exit;
    try
      if not GetThreadContext(LManija, LContexto^) then
        Exit;
      while (LCuantos < MaxMarcos) and (LContexto.Rip <> 0) do
      begin
        LMarcos[LCuantos] := LContexto.Rip;
        Inc(LCuantos);
        LFuncion := RtlLookupFunctionEntry(LContexto.Rip, LBase, nil);
        if LFuncion = nil then
        begin
          // Rutina hoja (sin datos de desenrollado): la dirección de retorno está en lo alto de la pila.
          if LContexto.Rsp = 0 then
            Break;
          LContexto.Rip := PUInt64(LContexto.Rsp)^;
          LContexto.Rsp := LContexto.Rsp + 8;
        end
        else
          RtlVirtualUnwind(0, LBase, LContexto.Rip, LFuncion, LContexto^, LDatos, LMarco, nil);
      end;
    finally
      ResumeThread(LManija);
    end;
    SetLength(LMarcos, LCuantos);
    Result := LMarcos;
  finally
    CloseHandle(LManija);
  end;
end;
{$ELSE}
begin
  Result := nil;
end;
{$ENDIF}

class function TPilaHilo.LeerMapa(const ARutaMap: string; ARvaCodigo: UInt64): TArray<TPair<UInt64, string>>;
var
  LLineas: TStringList;
  LLinea, LDireccion: string;
  LEnPublicos: Boolean;
  LLista: TList<TPair<UInt64, string>>;
  LPartes: TArray<string>;
  LSegmento, LDesplazamiento: Int64;
  I: Integer;
begin
  Result := nil;
  if not TFile.Exists(ARutaMap) then
    Exit;
  LLineas := TStringList.Create;
  LLista := TList<TPair<UInt64, string>>.Create;
  try
    LLineas.LoadFromFile(ARutaMap);
    LEnPublicos := False;
    for I := 0 to LLineas.Count - 1 do
    begin
      LLinea := Trim(LLineas[I]);
      if LLinea.Contains('Publics by Value') then
      begin
        LEnPublicos := True;
        Continue;
      end;
      if not LEnPublicos or (LLinea = '') then
        Continue;
      if LLinea.StartsWith('Line numbers') or LLinea.StartsWith('Bound resource') then
        Break;
      // « 0001:00012345       MiGuguel.Datos.Conexion.TFabricaConexiones.Bloquear»: solo el segmento de código (0001).
      LPartes := LLinea.Split([' '], TStringSplitOptions.ExcludeEmpty);
      if (Length(LPartes) < 2) or (Length(LPartes[0]) <> 13) or (LPartes[0][5] <> ':') then
        Continue;
      LDireccion := LPartes[0];
      if not TryStrToInt64('$' + Copy(LDireccion, 1, 4), LSegmento) or (LSegmento <> 1) then
        Continue;
      if not TryStrToInt64('$' + Copy(LDireccion, 6, 8), LDesplazamiento) then
        Continue;
      LLista.Add(TPair<UInt64, string>.Create(ARvaCodigo + UInt64(LDesplazamiento), LPartes[High(LPartes)]));
    end;
    LLista.Sort(TComparer<TPair<UInt64, string>>.Construct(
      function(const A, B: TPair<UInt64, string>): Integer
      begin
        if A.Key < B.Key then
          Result := -1
        else if A.Key > B.Key then
          Result := 1
        else
          Result := 0;
      end));
    Result := LLista.ToArray;
  finally
    LLista.Free;
    LLineas.Free;
  end;
end;

/// <summary>RVA de la sección de código (.text) del módulo cargado en ABase.</summary>
function RvaCodigo(ABase: UInt64): UInt64;
var
  LDos: PImageDosHeader;
  LNt: PImageNtHeaders;
  LSeccion: PImageSectionHeader;
  I: Integer;
begin
  Result := $1000;
  LDos := PImageDosHeader(ABase);
  if LDos.e_magic <> IMAGE_DOS_SIGNATURE then
    Exit;
  LNt := PImageNtHeaders(ABase + UInt64(LDos._lfanew));
  LSeccion := PImageSectionHeader(NativeUInt(@LNt.OptionalHeader) + LNt.FileHeader.SizeOfOptionalHeader);
  for I := 0 to LNt.FileHeader.NumberOfSections - 1 do
  begin
    if (LSeccion.Characteristics and IMAGE_SCN_CNT_CODE) <> 0 then
      Exit(LSeccion.VirtualAddress);
    Inc(LSeccion);
  end;
end;

class function TPilaHilo.Simbolizar(const ADirecciones: TArray<UInt64>; const ARutaMap: string): TArray<string>;
var
  LPrincipal: UInt64;
  LMapa: TArray<TPair<UInt64, string>>;
  LModulo: HMODULE;
  LNombre: array[0..MAX_PATH] of Char;
  I, LBajo, LAlto, LMedio: Integer;
  LRva: UInt64;
begin
  LPrincipal := UInt64(HInstance);
  LMapa := LeerMapa(ARutaMap, RvaCodigo(LPrincipal));
  SetLength(Result, Length(ADirecciones));
  for I := 0 to Integer(High(ADirecciones)) do
  begin
    LModulo := 0;
    GetModuleHandleEx(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS or GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
      PChar(ADirecciones[I]), LModulo);
    if LModulo = 0 then
    begin
      Result[I] := '0x' + IntToHex(ADirecciones[I], 16);
      Continue;
    end;
    LRva := ADirecciones[I] - UInt64(LModulo);
    if (UInt64(LModulo) = LPrincipal) and (Length(LMapa) > 0) then
    begin
      // La última entrada del mapa cuya RVA no pasa de la dirección.
      LBajo := 0;
      LAlto := Integer(High(LMapa));
      while LBajo < LAlto do
      begin
        LMedio := (LBajo + LAlto + 1) div 2;
        if LMapa[LMedio].Key <= LRva then
          LBajo := LMedio
        else
          LAlto := LMedio - 1;
      end;
      if LMapa[LBajo].Key <= LRva then
      begin
        Result[I] := LMapa[LBajo].Value + ' + 0x' + IntToHex(LRva - LMapa[LBajo].Key, 1);
        Continue;
      end;
    end;
    GetModuleFileName(LModulo, LNombre, MAX_PATH);
    Result[I] := ExtractFileName(LNombre) + '+0x' + IntToHex(LRva, 1);
  end;
end;

end.
