// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Conocimiento;

interface

type
  TResultadoImportar = record
    Notas: Integer;
    Decisiones: Integer;
    /// <summary>Entradas que ya existían con el mismo texto y no se duplicaron.</summary>
    Omitidas: Integer;
    /// <summary>Entradas que no se pudieron importar (ruta no válida, texto vacío).</summary>
    Errores: Integer;
  end;

  /// <summary>
  /// Notas y decisiones de un proyecto en un JSON portable. Las rutas se exportan relativas a la carpeta del trabajo,
  /// así que un equipo nuevo las importa contra su propia copia del proyecto. Importar no borra nada y no duplica lo que
  /// ya existe con el mismo texto.
  /// </summary>
  TConocimiento = class sealed
  public const
    Formato = 'miguguel-conocimiento';
    Version = 1;
  public
    class function Exportar(const ARaiz: string): string; static;
    class function Importar(const AJson, ARaiz: string): TResultadoImportar; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.JSON,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Datos.Decisiones,
  MiGuguel.Datos.Notas;

function Campo(AObjeto: TJSONObject; const AClave: string): string;
var
  LValor: TJSONValue;
begin
  LValor := AObjeto.GetValue(AClave);
  if Assigned(LValor) then
    Result := LValor.Value
  else
    Result := '';
end;

/// <summary>Ruta relativa válida: sin raíz, sin «..» y sin barra inicial. Vacía si no lo es.</summary>
function RutaRelativaValida(const ARelativa: string): Boolean;
begin
  Result := (ARelativa <> '') and (Pos('..', ARelativa) = 0) and not CharInSet(ARelativa[1], ['\', '/']);
end;

class function TConocimiento.Exportar(const ARaiz: string): string;
var
  LBase: string;
  LNotas, LDecisiones: TJSONArray;
  LObjeto, LEntrada: TJSONObject;
  LLote: TArray<TNota>;
  LNota: TNota;
  LDecision: TDecision;
  LPagina, LTotal: Integer;
  LEtiquetas: string;
begin
  LBase := IncludeTrailingPathDelimiter(ARaiz);
  LNotas := TJSONArray.Create;
  LDecisiones := TJSONArray.Create;
  LObjeto := TJSONObject.Create;
  try
    LPagina := 1;
    repeat
      LLote := TNotas.Buscar('', '', LPagina, LTotal);
      for LNota in LLote do
        if StartsText(LBase, LNota.Ruta) then
        begin
          LEtiquetas := string.Join(',', LNota.Etiquetas);
          LEntrada := TJSONObject.Create;
          LEntrada.AddPair('ruta', Copy(LNota.Ruta, Length(LBase) + 1, MaxInt));
          LEntrada.AddPair('simbolo', LNota.Simbolo);
          LEntrada.AddPair('texto', LNota.Texto);
          LEntrada.AddPair('etiquetas', LEtiquetas);
          LNotas.AddElement(LEntrada);
        end;
      Inc(LPagina);
    until (Length(LLote) = 0) or ((LPagina - 1) * TNotas.PorPagina >= LTotal);

    for LDecision in TDecisiones.Todas do
      if StartsText(LBase, LDecision.Ruta) then
      begin
        LEntrada := TJSONObject.Create;
        LEntrada.AddPair('ruta', Copy(LDecision.Ruta, Length(LBase) + 1, MaxInt));
        LEntrada.AddPair('texto', LDecision.Texto);
        LEntrada.AddPair('autor', LDecision.Autor);
        LEntrada.AddPair('creada', LDecision.Creada);
        LDecisiones.AddElement(LEntrada);
      end;

    LObjeto.AddPair('formato', TConocimiento.Formato);
    LObjeto.AddPair('version', TJSONNumber.Create(TConocimiento.Version));
    LObjeto.AddPair('notas', LNotas);
    LObjeto.AddPair('decisiones', LDecisiones);
    Result := LObjeto.ToString;
  finally
    LObjeto.Free;
  end;
end;

class function TConocimiento.Importar(const AJson, ARaiz: string): TResultadoImportar;
var
  LValor: TJSONValue;
  LRaiz: TJSONObject;
  LNotas, LDecisiones: TJSONArray;
  LItem: TJSONValue;
  LEntrada: TJSONObject;
  LBase, LRuta, LTexto, LSimbolo: string;
  LExistentes: TArray<TNota>;
  LExistente: TNota;
  LDecisionesExistentes: TArray<TDecision>;
  LDecisionExistente: TDecision;
  LDuplicada: Boolean;
  I: Integer;
begin
  Result := Default(TResultadoImportar);
  LValor := TJSONObject.ParseJSONValue(AJson);
  try
    if not (LValor is TJSONObject) then
      raise EArgumentException.Create(Tr('El texto no es un conocimiento de MiGuguel válido.'));
    LRaiz := TJSONObject(LValor);
    if Campo(LRaiz, 'formato') <> Formato then
      raise EArgumentException.Create(TrF('El formato no es «%s».', [Formato]));
    if not (LRaiz.GetValue('notas') is TJSONArray) or not (LRaiz.GetValue('decisiones') is TJSONArray) then
      raise EArgumentException.Create(Tr('Faltan las listas «notas» o «decisiones».'));
    LNotas := TJSONArray(LRaiz.GetValue('notas'));
    LDecisiones := TJSONArray(LRaiz.GetValue('decisiones'));
    LBase := IncludeTrailingPathDelimiter(ARaiz);

    for I := 0 to LNotas.Count - 1 do
    begin
      LItem := LNotas.Items[I];
      if not (LItem is TJSONObject) then
      begin
        Inc(Result.Errores);
        Continue;
      end;
      LEntrada := TJSONObject(LItem);
      LRuta := Campo(LEntrada, 'ruta');
      LTexto := Campo(LEntrada, 'texto');
      LSimbolo := Campo(LEntrada, 'simbolo');
      if not RutaRelativaValida(LRuta) or (Trim(LTexto) = '') then
      begin
        Inc(Result.Errores);
        Continue;
      end;
      LRuta := LBase + LRuta;
      LDuplicada := False;
      LExistentes := TNotas.DeArchivo(LRuta);
      for LExistente in LExistentes do
        if (LExistente.Texto = LTexto) and (LExistente.Simbolo = LSimbolo) then
          LDuplicada := True;
      if LDuplicada then
      begin
        Inc(Result.Omitidas);
        Continue;
      end;
      try
        TNotas.Agregar(LRuta, LSimbolo, LTexto, Campo(LEntrada, 'etiquetas'));
        Inc(Result.Notas);
      except
        on E: EArgumentException do
          Inc(Result.Errores);
      end;
    end;

    for I := 0 to LDecisiones.Count - 1 do
    begin
      LItem := LDecisiones.Items[I];
      if not (LItem is TJSONObject) then
      begin
        Inc(Result.Errores);
        Continue;
      end;
      LEntrada := TJSONObject(LItem);
      LRuta := Campo(LEntrada, 'ruta');
      LTexto := Campo(LEntrada, 'texto');
      if not RutaRelativaValida(LRuta) or (Trim(LTexto) = '') then
      begin
        Inc(Result.Errores);
        Continue;
      end;
      LRuta := LBase + LRuta;
      LDuplicada := False;
      LDecisionesExistentes := TDecisiones.DeArchivo(LRuta);
      for LDecisionExistente in LDecisionesExistentes do
        if LDecisionExistente.Texto = LTexto then
          LDuplicada := True;
      if LDuplicada then
      begin
        Inc(Result.Omitidas);
        Continue;
      end;
      try
        TDecisiones.Agregar(LRuta, LTexto, Campo(LEntrada, 'autor'));
        Inc(Result.Decisiones);
      except
        on E: EArgumentException do
          Inc(Result.Errores);
      end;
    end;
  finally
    LValor.Free;
  end;
end;

end.
