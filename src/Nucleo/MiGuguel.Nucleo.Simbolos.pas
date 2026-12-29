// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Simbolos;

// Traduce una dirección del ejecutable al símbolo público más cercano. Usa el mapa detallado que deja el enlazador
// (-GD, junto al .exe): sin mapa no traduce nada. Se carga la primera vez que hace falta, así que solo cuesta en un error.

interface

type
  /// <summary>Nombre del símbolo que contiene una dirección del ejecutable en marcha, leyendo el .map.</summary>
  TSimbolos = class sealed
  public
    /// <summary>«Nombre+0xDesplazamiento» del símbolo que contiene AOrigen, o '' si no hay mapa o no se encuentra.</summary>
    class function Nombre(AOrigen: NativeUInt): string; static;
  end;

implementation

uses
  System.Classes,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Math,
  System.SyncObjs,
  System.SysUtils,
  Winapi.Windows;

type
  TPublico = record
    Desplazamiento: Cardinal;
    Nombre: string;
  end;

var
  GPublicos: TArray<TPublico>;
  GCargado: Boolean;
  GCerrojo: TCriticalSection;

// RVA de la sección .text del ejecutable en marcha (en los ejecutables de Delphi, 0x1000). El mapa cuenta desde aquí.
function RvaTexto: Cardinal;
var
  LDos: PImageDosHeader;
  LNt: PImageNtHeaders;
  LSeccion: PImageSectionHeader;
  I: Integer;
  LEtiqueta: AnsiString;
begin
  // Comprimido con UPX no queda ninguna «.text», pero el código se descomprime en su sitio de siempre.
  Result := $1000;
  LDos := PImageDosHeader(GetModuleHandle(nil));
  LNt := PImageNtHeaders(NativeUInt(LDos) + Cardinal(LDos^._lfanew));
  LSeccion := PImageSectionHeader(NativeUInt(@LNt^.OptionalHeader) + LNt^.FileHeader.SizeOfOptionalHeader);
  for I := 1 to LNt^.FileHeader.NumberOfSections do
  begin
    SetString(LEtiqueta, PAnsiChar(@LSeccion^.Name[0]), 5);
    if LEtiqueta = '.text' then
      Exit(LSeccion^.VirtualAddress);
    Inc(LSeccion);
  end;
end;

procedure CargarMapa;
var
  LRuta, LLinea, LTexto, LCampo: string;
  LLector: TStreamReader;
  LLista: TList<TPublico>;
  LPublico: TPublico;
begin
  GCargado := True;
  LRuta := ChangeFileExt(ParamStr(0), '.map');
  if not FileExists(LRuta) then
    Exit;
  LLista := TList<TPublico>.Create;
  try
    LLector := TStreamReader.Create(LRuta, TEncoding.UTF8);
    try
      while not LLector.EndOfStream do
      begin
        LLinea := LLector.ReadLine;
        LTexto := TrimLeft(LLinea);
        // Línea pública: «0001:XXXXXXXX nombre». Las del cuadro de segmentos tienen espacios en el resto y se descartan.
        if (Length(LTexto) > 14) and (Copy(LTexto, 1, 5) = '0001:') and (LTexto[14] = ' ') then
        begin
          LCampo := Trim(Copy(LTexto, 15, MaxInt));
          if (LCampo <> '') and (Pos(' ', LCampo) = 0) then
          begin
            LPublico.Desplazamiento := Cardinal(StrToInt64('$' + Copy(LTexto, 6, 8)));
            LPublico.Nombre := LCampo;
            LLista.Add(LPublico);
          end;
        end;
      end;
    finally
      LLector.Free;
    end;
    LLista.Sort(TComparer<TPublico>.Construct(
      function(const A, B: TPublico): Integer
      begin
        Result := CompareValue(A.Desplazamiento, B.Desplazamiento);
      end));
    GPublicos := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TSimbolos.Nombre(AOrigen: NativeUInt): string;
var
  LBase, LRva: NativeUInt;
  LDesplazamiento: Cardinal;
  LBajo, LAlto, LMedio: Integer;
begin
  Result := '';
  GCerrojo.Enter;
  try
    if not GCargado then
      CargarMapa;
    if Length(GPublicos) = 0 then
      Exit;
    LBase := NativeUInt(GetModuleHandle(nil));
    LRva := RvaTexto;
    if (AOrigen < LBase + LRva) or (AOrigen - LBase - LRva > High(Cardinal)) then
      Exit;
    LDesplazamiento := Cardinal(AOrigen - LBase - LRva);
    if GPublicos[0].Desplazamiento > LDesplazamiento then
      Exit;
    // Búsqueda binaria: el último símbolo que empieza en o antes de la dirección.
    LBajo := 0;
    LAlto := Integer(High(GPublicos));
    while LBajo < LAlto do
    begin
      LMedio := (LBajo + LAlto + 1) div 2;
      if GPublicos[LMedio].Desplazamiento <= LDesplazamiento then
        LBajo := LMedio
      else
        LAlto := LMedio - 1;
    end;
    Result := GPublicos[LBajo].Nombre + '+0x' + IntToHex(LDesplazamiento - GPublicos[LBajo].Desplazamiento, 1);
  finally
    GCerrojo.Leave;
  end;
end;

initialization
  GCerrojo := TCriticalSection.Create;

finalization
  GCerrojo.Free;

end.
