// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Consenso;

// Cruza dos listas de hallazgos de revisiones independientes. Dos hallazgos coinciden si son del mismo archivo y sus
// líneas distan como mucho ToleranciaLineas. Sirve para dar más peso a lo que dos revisores señalan a la vez. Función
// pura: no toca la base ni los archivos.

interface

type
  TConsenso = class sealed
  public
    /// <summary>
    /// Cada lista es un array JSON de {"ruta": "...", "linea": N}. Devuelve el informe en Markdown; si alguna lista no
    /// se puede leer, devuelve vacío y AError dice por qué.
    /// </summary>
    class function Comparar(const APrimera, ASegunda: string; out AError: string): string; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.JSON,
  System.SysUtils;

const
  ToleranciaLineas = 2;

type
  THallazgo = record
    Ruta: string;
    RutaOriginal: string;
    Linea: Integer;
  end;

/// <summary>Lee una lista JSON de hallazgos. False con AError si el formato no es el esperado.</summary>
function LeerLista(const ATexto: string; out ALista: TArray<THallazgo>; out AError: string): Boolean;
var
  LValor: TJSONValue;
  LArray: TJSONArray;
  LObjeto: TJSONObject;
  LRuta, LLinea: TJSONValue;
  LLista: TList<THallazgo>;
  LHallazgo: THallazgo;
  I: Integer;
begin
  Result := False;
  LValor := TJSONObject.ParseJSONValue(ATexto);
  try
    if (LValor = nil) or not (LValor is TJSONArray) then
    begin
      AError := Tr('Cada lista debe ser un array JSON de objetos {"ruta": "...", "linea": N}.');
      Exit;
    end;
    LArray := TJSONArray(LValor);
    LLista := TList<THallazgo>.Create;
    try
      for I := 0 to LArray.Count - 1 do
      begin
        if not (LArray.Items[I] is TJSONObject) then
        begin
          AError := TrF('El elemento %d no es un objeto.', [I + 1]);
          Exit;
        end;
        LObjeto := TJSONObject(LArray.Items[I]);
        LRuta := LObjeto.GetValue('ruta');
        LLinea := LObjeto.GetValue('linea');
        if (LRuta = nil) or (LLinea = nil) then
        begin
          AError := TrF('El elemento %d necesita «ruta» y «linea».', [I + 1]);
          Exit;
        end;
        LHallazgo.RutaOriginal := LRuta.Value;
        LHallazgo.Ruta := LowerCase(StringReplace(Trim(LRuta.Value), '/', '\', [rfReplaceAll]));
        LHallazgo.Linea := StrToIntDef(LLinea.Value, 0);
        if LHallazgo.Linea < 1 then
        begin
          AError := TrF('El elemento %d tiene una «linea» que no es un número positivo.', [I + 1]);
          Exit;
        end;
        LLista.Add(LHallazgo);
      end;
      ALista := LLista.ToArray;
      Result := True;
    finally
      LLista.Free;
    end;
  finally
    LValor.Free;
  end;
end;

class function TConsenso.Comparar(const APrimera, ASegunda: string; out AError: string): string;
var
  LA, LB: TArray<THallazgo>;
  LUsadoB: TArray<Boolean>;
  LCoinciden, LSoloA, LSoloB: TStringBuilder;
  LEncontrado: Boolean;
  NCoinciden, NSoloA, NSoloB: Integer;
  I, J: Integer;
  LTexto: TStringBuilder;
begin
  Result := '';
  AError := '';
  if not LeerLista(APrimera, LA, AError) then
    Exit;
  if not LeerLista(ASegunda, LB, AError) then
    Exit;

  SetLength(LUsadoB, Length(LB));
  for J := 0 to Integer(High(LUsadoB)) do
    LUsadoB[J] := False;

  LCoinciden := TStringBuilder.Create;
  LSoloA := TStringBuilder.Create;
  LSoloB := TStringBuilder.Create;
  LTexto := TStringBuilder.Create;
  try
    NCoinciden := 0;
    NSoloA := 0;
    NSoloB := 0;
    for I := 0 to Integer(High(LA)) do
    begin
      LEncontrado := False;
      for J := 0 to Integer(High(LB)) do
        if (not LUsadoB[J]) and (LA[I].Ruta = LB[J].Ruta) and (Abs(LA[I].Linea - LB[J].Linea) <= ToleranciaLineas) then
        begin
          LUsadoB[J] := True;
          LEncontrado := True;
          Break;
        end;
      if LEncontrado then
      begin
        Inc(NCoinciden);
        LCoinciden.AppendLine('- `' + LA[I].RutaOriginal + ':' + IntToStr(LA[I].Linea) + '`');
      end
      else
      begin
        Inc(NSoloA);
        LSoloA.AppendLine('- `' + LA[I].RutaOriginal + ':' + IntToStr(LA[I].Linea) + '`');
      end;
    end;
    for J := 0 to Integer(High(LB)) do
      if not LUsadoB[J] then
      begin
        Inc(NSoloB);
        LSoloB.AppendLine('- `' + LB[J].RutaOriginal + ':' + IntToStr(LB[J].Linea) + '`');
      end;

    LTexto.AppendLine('# Consenso de revisiones');
    LTexto.AppendLine;
    LTexto.AppendLine('Tolerancia de líneas: ' + IntToStr(ToleranciaLineas) + '. Hallazgos en la primera lista: ' +
      IntToStr(Length(LA)) + '; en la segunda: ' + IntToStr(Length(LB)) + '.');
    LTexto.AppendLine;
    LTexto.AppendLine('## Coinciden (' + IntToStr(NCoinciden) + ')');
    if NCoinciden = 0 then
      LTexto.AppendLine('Ninguno.')
    else
      LTexto.Append(LCoinciden.ToString);
    LTexto.AppendLine;
    LTexto.AppendLine('## Solo en la primera (' + IntToStr(NSoloA) + ')');
    if NSoloA = 0 then
      LTexto.AppendLine('Ninguno.')
    else
      LTexto.Append(LSoloA.ToString);
    LTexto.AppendLine;
    LTexto.AppendLine('## Solo en la segunda (' + IntToStr(NSoloB) + ')');
    if NSoloB = 0 then
      LTexto.AppendLine('Ninguno.')
    else
      LTexto.Append(LSoloB.ToString);

    Result := LTexto.ToString;
  finally
    LTexto.Free;
    LSoloB.Free;
    LSoloA.Free;
    LCoinciden.Free;
  end;
end;

end.
