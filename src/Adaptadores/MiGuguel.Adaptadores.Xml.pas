// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Adaptadores.Xml;

interface

type
  /// <summary>Un elemento XML: su etiqueta de apertura completa y lo que hay dentro.</summary>
  TElementoXml = record
    Etiqueta: string;
    Interior: string;
  end;

  /// <summary>
  /// Lector XML mínimo para los formatos OOXML. No interpreta DTD ni entidades externas: solo decodifica las
  /// entidades estándar y las referencias numéricas. Válido para elementos que no se anidan con el mismo nombre.
  /// </summary>
  TXmlMinimo = class sealed
  public
    /// <summary>Elementos con ese nombre (incluido prefijo, p. ej. w:p), en orden de aparición.</summary>
    class function Elementos(const AXml, ANombre: string): TArray<TElementoXml>; static;
    /// <summary>Valor de un atributo de una etiqueta de apertura; cadena vacía si no existe.</summary>
    class function Atributo(const AEtiqueta, ANombre: string): string; static;
    /// <summary>Texto decodificado de un fragmento XML (sin etiquetas).</summary>
    class function Decodificar(const ATexto: string): string; static;
  end;

implementation

uses
  System.StrUtils,
  System.SysUtils;

function EsNombreCompleto(const AXml: string; APosicion: Integer; const ANombre: string): Boolean;
var
  LSiguiente: Integer;
begin
  // <c y no <cols: tras el nombre tiene que venir un espacio, >, / o el final.
  LSiguiente := APosicion + Length(ANombre) + 1;
  if LSiguiente > Length(AXml) then
    Exit(True);
  Result := CharInSet(AXml[LSiguiente], [' ', #9, #10, #13, '>', '/']);
end;

class function TXmlMinimo.Decodificar(const ATexto: string): string;
var
  LPosicion, LFin: Integer;
  LEntidad: string;
  LCodigo: Integer;
begin
  Result := '';
  LPosicion := 1;
  while LPosicion <= Length(ATexto) do
  begin
    if ATexto[LPosicion] = '&' then
    begin
      LFin := LPosicion;
      while (LFin <= Length(ATexto)) and (ATexto[LFin] <> ';') and (LFin - LPosicion < 12) do
        Inc(LFin);
      if (LFin <= Length(ATexto)) and (ATexto[LFin] = ';') then
      begin
        LEntidad := Copy(ATexto, LPosicion + 1, LFin - LPosicion - 1);
        if LEntidad = 'amp' then Result := Result + '&'
        else if LEntidad = 'lt' then Result := Result + '<'
        else if LEntidad = 'gt' then Result := Result + '>'
        else if LEntidad = 'quot' then Result := Result + '"'
        else if LEntidad = 'apos' then Result := Result + ''''
        else if (Length(LEntidad) > 1) and (LEntidad[1] = '#') then
        begin
          if (Length(LEntidad) > 2) and (LEntidad[2] = 'x') then
            LCodigo := StrToIntDef('$' + Copy(LEntidad, 3, MaxInt), -1)
          else
            LCodigo := StrToIntDef(Copy(LEntidad, 2, MaxInt), -1);
          if (LCodigo >= 0) and (LCodigo <= $10FFFF) then
          begin
            if LCodigo <= $FFFF then
              Result := Result + Char(LCodigo)
            else
              // Fuera del plano básico: par sustituto UTF-16.
              Result := Result + Char($D800 + ((LCodigo - $10000) shr 10)) + Char($DC00 + ((LCodigo - $10000) and $3FF));
          end;
        end
        else
          Result := Result + Copy(ATexto, LPosicion, LFin - LPosicion + 1);
        LPosicion := LFin + 1;
        Continue;
      end;
    end;
    Result := Result + ATexto[LPosicion];
    Inc(LPosicion);
  end;
end;

class function TXmlMinimo.Atributo(const AEtiqueta, ANombre: string): string;
var
  LPosicion, LFin: Integer;
begin
  Result := '';
  LPosicion := Pos(' ' + ANombre + '="', AEtiqueta);
  if LPosicion = 0 then
    Exit;
  LPosicion := LPosicion + Length(ANombre) + 3;
  LFin := PosEx('"', AEtiqueta, LPosicion);
  if LFin = 0 then
    Exit;
  Result := Decodificar(Copy(AEtiqueta, LPosicion, LFin - LPosicion));
end;

class function TXmlMinimo.Elementos(const AXml, ANombre: string): TArray<TElementoXml>;
var
  LLista: TArray<TElementoXml>;
  LInicio, LFinEtiqueta, LCierre, LCuenta: Integer;
  LElemento: TElementoXml;
begin
  LLista := nil;
  LCuenta := 0;
  LInicio := 1;
  while True do
  begin
    LInicio := PosEx('<' + ANombre, AXml, LInicio);
    if LInicio = 0 then
      Break;
    if not EsNombreCompleto(AXml, LInicio, ANombre) then
    begin
      LInicio := LInicio + 1;
      Continue;
    end;
    LFinEtiqueta := PosEx('>', AXml, LInicio);
    if LFinEtiqueta = 0 then
      Break;
    LElemento.Etiqueta := Copy(AXml, LInicio, LFinEtiqueta - LInicio + 1);
    if AXml[LFinEtiqueta - 1] = '/' then
    begin
      LElemento.Interior := '';
      LInicio := LFinEtiqueta + 1;
    end
    else
    begin
      LCierre := PosEx('</' + ANombre + '>', AXml, LFinEtiqueta);
      if LCierre = 0 then
        Break;
      LElemento.Interior := Copy(AXml, LFinEtiqueta + 1, LCierre - LFinEtiqueta - 1);
      LInicio := LCierre + Length(ANombre) + 3;
    end;
    SetLength(LLista, LCuenta + 1);
    LLista[LCuenta] := LElemento;
    Inc(LCuenta);
  end;
  Result := LLista;
end;

end.
