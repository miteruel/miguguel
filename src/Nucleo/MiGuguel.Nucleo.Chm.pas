// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Chm;

// Lector de archivos de ayuda de Windows (.chm). Los abre el propio Windows (itss.dll) y cada página se lee en memoria, ya
// descomprimida: no se extrae nada al disco.
//
// Adaptado de Lsp.Chm, de delphi-ide-remote-mcp, con esta licencia:
//
//   MIT License. Copyright (c) 2026 Defontsoft (David Fontanet)
//   Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated
//   documentation files (the "Software"), to deal in the Software without restriction, including without limitation the
//   rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit
//   persons to whom the Software is furnished to do so, subject to the following conditions:
//   The above copyright notice and this permission notice shall be included in all copies or substantial portions of the
//   Software.
//   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE
//   WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
//   COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR
//   OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

interface

uses
  System.SysUtils;

type
  /// <summary>Windows no puede abrir el archivo de ayuda.</summary>
  EChm = class(Exception);

  /// <summary>Un .chm abierto para leer. Se crea, se usa y se libera en el mismo hilo (COM).</summary>
  TArchivoChm = class
  private
    FRaiz: IInterface;
    FComPropio: Boolean;
  public
    /// <summary>Lanza EChm si Windows no puede abrirlo.</summary>
    constructor Create(const ARuta: string);
    destructor Destroy; override;
    /// <summary>Un archivo de la raíz, entero. False si no está, si el nombre lleva carpetas o si no se puede leer.</summary>
    function Leer(const ANombre: string; out ABytes: TBytes): Boolean;
    /// <summary>True si el archivo está en la raíz.</summary>
    function Existe(const ANombre: string): Boolean;
    /// <summary>Pasa a AVisita el nombre de cada archivo de la raíz.</summary>
    procedure Recorrer(const AVisita: TProc<string>);
  end;

implementation

uses
  Winapi.ActiveX,
  Winapi.Windows;

const
  CLSID_ITStorage: TGUID = '{5D02926A-212E-11D0-9DF9-00A0C922E6EC}';

type
  /// <summary>La interfaz de itss.dll, hasta el último método que se llama: el orden tiene que coincidir.</summary>
  IITStorage = interface(IUnknown)
    ['{88CC31DE-27AB-11D0-9DF9-00A0C922E6EC}']
    function StgCreateDocfile(ANombre: PWideChar; AModo, AReservado: DWORD; out AAbierto: IStorage): HResult; stdcall;
    function StgCreateDocfileOnILockBytes(ABytes: ILockBytes; AModo, AReservado: DWORD;
      out AAbierto: IStorage): HResult; stdcall;
    function StgIsStorageFile(ANombre: PWideChar): HResult; stdcall;
    function StgIsStorageILockBytes(ABytes: ILockBytes): HResult; stdcall;
    function StgOpenStorage(ANombre: PWideChar; APrioridad: IStorage; AModo: DWORD; AExcluir: TSNB; AReservado: DWORD;
      out AAbierto: IStorage): HResult; stdcall;
  end;

constructor TArchivoChm.Create(const ARuta: string);
var
  LFabrica: IITStorage;
  LRaiz: IStorage;
  LResultado: HRESULT;
begin
  inherited Create;
  // S_FALSE (ya estaba) también hay que deshacerlo; RPC_E_CHANGED_MODE no es nuestro.
  FComPropio := Succeeded(CoInitializeEx(nil, COINIT_MULTITHREADED));
  LResultado := CoCreateInstance(CLSID_ITStorage, nil, CLSCTX_INPROC_SERVER, IITStorage, LFabrica);
  if Succeeded(LResultado) then
    LResultado := LFabrica.StgOpenStorage(PWideChar(ARuta), nil, STGM_READ or STGM_SHARE_DENY_WRITE, nil, 0, LRaiz);
  if Failed(LResultado) then
    raise EChm.CreateFmt('%s: %s', [ARuta, IntToHex(LResultado, 8)]);
  FRaiz := LRaiz;
end;

destructor TArchivoChm.Destroy;
begin
  FRaiz := nil;
  if FComPropio then
    CoUninitialize;
  inherited;
end;

function NombreSimple(const ANombre: string): Boolean;
begin
  Result := (ANombre <> '') and (ANombre <> '.') and (ANombre <> '..') and
    (ANombre.IndexOfAny(['\', '/', #0]) < 0);
end;

function TArchivoChm.Leer(const ANombre: string; out ABytes: TBytes): Boolean;
var
  LFlujo: IStream;
  LEstado: TStatStg;
  LTotal: Integer;
  LLeidos: FixedUInt;
begin
  ABytes := nil;
  Result := NombreSimple(ANombre) and Succeeded(IStorage(FRaiz).OpenStream(PWideChar(ANombre), nil,
    STGM_READ or STGM_SHARE_EXCLUSIVE, 0, LFlujo)) and Succeeded(LFlujo.Stat(LEstado, STATFLAG_NONAME)) and
    (LEstado.cbSize < MaxInt);
  if not Result then
    Exit;
  SetLength(ABytes, Integer(LEstado.cbSize));
  LTotal := 0;
  while LTotal < Length(ABytes) do
  begin
    if Failed(LFlujo.Read(@ABytes[LTotal], FixedUInt(Integer(Length(ABytes)) - LTotal), @LLeidos)) then
    begin
      ABytes := nil;
      Exit(False);
    end;
    if LLeidos = 0 then
      Break;
    Inc(LTotal, Integer(LLeidos));
  end;
  SetLength(ABytes, LTotal);
end;

function TArchivoChm.Existe(const ANombre: string): Boolean;
var
  LFlujo: IStream;
begin
  Result := NombreSimple(ANombre) and Succeeded(IStorage(FRaiz).OpenStream(PWideChar(ANombre), nil,
    STGM_READ or STGM_SHARE_EXCLUSIVE, 0, LFlujo));
end;

procedure TArchivoChm.Recorrer(const AVisita: TProc<string>);
var
  LEnumerador: IEnumStatStg;
  LEstado: TStatStg;
  LCuantos: Longint;
  LNombre: string;
begin
  if Failed(IStorage(FRaiz).EnumElements(0, nil, 0, LEnumerador)) then
    Exit;
  while LEnumerador.Next(1, LEstado, @LCuantos) = S_OK do
  begin
    LNombre := LEstado.pwcsName;
    CoTaskMemFree(LEstado.pwcsName);
    if LEstado.dwType = STGTY_STREAM then
      AVisita(LNombre);
  end;
end;

end.
