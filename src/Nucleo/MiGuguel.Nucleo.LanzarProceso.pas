unit MiGuguel.Nucleo.LanzarProceso;

// Copyright: Antonio Alcazar Ruiz 2026

/// <summary>
/// Lanzar un proceso que hereda solo los handles que se le dan. Con CreateProcess y bInheritHandles=True, el hijo hereda
/// todos los handles heredables del proceso en ese instante, también los de otros hilos: un git lanzado por una sección
/// de la web se quedaba con el .tmp de salida de otro git que corría a la vez, y ese hilo ya no podía leer el suyo
/// (EInOutError «está siendo utilizado por otro proceso» en diff_semantico, con cuatro secciones lanzando git a la vez).
/// Un pastree que sigue abierto diez minutos se llevaba igual cualquier .tmp que hubiera abierto al lanzarlo. La lista de
/// handles (PROC_THREAD_ATTRIBUTE_HANDLE_LIST, Windows Vista o posterior) limita la herencia a los del propio hijo.
/// </summary>

interface

uses
  Winapi.Windows;

type
  TLanzarProceso = class
  public
    /// <summary>
    /// CreateProcessW con la línea ALinea (se copia: CreateProcessW puede escribir en ella), las banderas AFlags, el bloque
    /// de entorno AEntorno (nil: el del programa) y la carpeta ACarpeta (vacía: la actual). El hijo hereda solo los handles
    /// de AHeredar que sean válidos (los de AInfo con STARTF_USESTDHANDLES tienen que estar ahí, y ser heredables). Sin
    /// ninguno, no hereda nada. Devuelve False si no se pudo lanzar; GetLastError dice por qué.
    /// </summary>
    class function Crear(const ALinea: string; AFlags: DWORD; AEntorno: Pointer; const ACarpeta: string;
      const AInfo: TStartupInfoW; const AHeredar: array of THandle; out AProceso: TProcessInformation): Boolean; static;
  end;

implementation

const
  PROC_THREAD_ATTRIBUTE_HANDLE_LIST = $00020002;

type
  TStartupInfoExW = record
    StartupInfo: TStartupInfoW;
    lpAttributeList: PProcThreadAttributeList;
  end;

// La declaración de Winapi.Windows pide lpReturnSize como var, y la documentación dice que debe ser nil.
function ActualizarAtributo(lpAttributeList: PProcThreadAttributeList; dwFlags: DWORD; Attribute: NativeUInt;
  lpValue: Pointer; cbSize: NativeUInt; lpPreviousValue: Pointer; lpReturnSize: Pointer): BOOL; stdcall;
  external kernel32 name 'UpdateProcThreadAttribute';

class function TLanzarProceso.Crear(const ALinea: string; AFlags: DWORD; AEntorno: Pointer; const ACarpeta: string;
  const AInfo: TStartupInfoW; const AHeredar: array of THandle; out AProceso: TProcessInformation): Boolean;
var
  LLinea: string;
  LCarpeta: PChar;
  LHandles: TArray<THandle>;
  LHandle, LOtro: THandle;
  LRepetido: Boolean;
  LTamano: NativeUInt;
  LLista: PProcThreadAttributeList;
  LInfoEx: TStartupInfoExW;
  LError: DWORD;
begin
  FillChar(AProceso, SizeOf(AProceso), 0);
  LLinea := ALinea;
  UniqueString(LLinea);
  LCarpeta := nil;
  if ACarpeta <> '' then
    LCarpeta := PChar(ACarpeta);
  // Sin repetidos: la salida y los errores suelen ser el mismo handle.
  LHandles := nil;
  for LHandle in AHeredar do
  begin
    if (LHandle = 0) or (LHandle = INVALID_HANDLE_VALUE) then
      Continue;
    LRepetido := False;
    for LOtro in LHandles do
      if LOtro = LHandle then
        LRepetido := True;
    if not LRepetido then
      LHandles := LHandles + [LHandle];
  end;
  if Length(LHandles) = 0 then
    Exit(CreateProcessW(nil, PChar(LLinea), nil, nil, False, AFlags, AEntorno, LCarpeta, AInfo, AProceso));

  // La primera llamada falla a propósito y dice cuánto ocupa la lista.
  LTamano := 0;
  InitializeProcThreadAttributeList(nil, 1, 0, LTamano);
  if LTamano = 0 then
    Exit(False);
  GetMem(LLista, LTamano);
  try
    if not InitializeProcThreadAttributeList(LLista, 1, 0, LTamano) then
      Exit(False);
    try
      if not ActualizarAtributo(LLista, 0, PROC_THREAD_ATTRIBUTE_HANDLE_LIST, @LHandles[0],
        NativeUInt(Length(LHandles)) * SizeOf(THandle), nil, nil) then
        Exit(False);
      FillChar(LInfoEx, SizeOf(LInfoEx), 0);
      LInfoEx.StartupInfo := AInfo;
      LInfoEx.StartupInfo.cb := SizeOf(LInfoEx);
      LInfoEx.lpAttributeList := LLista;
      Result := CreateProcessW(nil, PChar(LLinea), nil, nil, True, AFlags or EXTENDED_STARTUPINFO_PRESENT, AEntorno,
        LCarpeta, LInfoEx.StartupInfo, AProceso);
    finally
      LError := GetLastError;
      DeleteProcThreadAttributeList(LLista);
      SetLastError(LError);
    end;
  finally
    LError := GetLastError;
    FreeMem(LLista);
    SetLastError(LError);
  end;
end;

end.
