// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Notas;

interface

uses
  System.SysUtils;

type
  /// <summary>Una nota del usuario sobre un archivo o una rutina de un archivo.</summary>
  TNota = record
    Id: Integer;
    Ruta: string;
    /// <summary>Nombre de la rutina o clase a la que se refiere, o vacío si la nota es del archivo entero.</summary>
    Simbolo: string;
    Texto: string;
    Etiquetas: TArray<string>;
    Creada: string;
    Modificada: string;
  end;

  TEtiquetaUso = record
    Nombre: string;
    Usos: Integer;
  end;

  /// <summary>
  /// Notas y etiquetas que el usuario pone al código: «revisar antes de la versión 2», «copiado de uFacturas»...
  /// Se anclan a la ruta del archivo y no a su id, así que sobreviven a vaciar y reindexar un trabajo (se pierden solo
  /// si el archivo desaparece del disco y el usuario las borra). Cada método toma el lock de la conexión compartida.
  /// </summary>
  TNotas = class sealed
  public const
    MaxTexto = 4000;
    MaxSimbolo = 200;
    MaxEtiquetas = 10;
    MaxLongitudEtiqueta = 30;
    PorPagina = 25;
    /// <summary>
    /// Etiquetas de un texto escrito por el usuario («revisar, urgente  Delphi»): separadas por comas o espacios, en
    /// minúsculas, sin caracteres raros ni repetidos, con un máximo de MaxEtiquetas.
    /// </summary>
    class function NormalizarEtiquetas(const ATexto: string): TArray<string>; static;
    /// <summary>Crea una nota. Lanza EArgumentException si el texto está vacío. Devuelve el id.</summary>
    class function Agregar(const ARuta, ASimbolo, ATexto, AEtiquetas: string): Integer; static;
    class procedure Eliminar(AId: Integer); static;
    class function DeArchivo(const ARuta: string): TArray<TNota>; static;
    /// <summary>Todas las notas, de la más reciente a la más antigua, filtradas por texto y por etiqueta (ambos opcionales).</summary>
    class function Buscar(const ATexto, AEtiqueta: string; APagina: Integer; out ATotal: Integer): TArray<TNota>; static;
    /// <summary>Id del archivo indexado con esa ruta, o 0 si ya no está en el índice.</summary>
    class function IdArchivo(const ARuta: string): Integer; static;
    /// <summary>Etiquetas en uso, las más frecuentes primero.</summary>
    class function Etiquetas: TArray<TEtiquetaUso>; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Rutas,
  MiGuguel.Nucleo.Idioma,
  System.Character,
  System.Generics.Collections,
  System.Generics.Defaults,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

function Ahora: string;
begin
  Result := FormatDateTime('yyyy-mm-dd hh:nn:ss', Now);
end;

class function TNotas.NormalizarEtiquetas(const ATexto: string): TArray<string>;
var
  LLista: TList<string>;
  LParte, LEtiqueta: string;
  C: Char;
begin
  LLista := TList<string>.Create;
  try
    for LParte in ATexto.Split([',', ' ', ';', #9, #10, #13]) do
    begin
      LEtiqueta := '';
      for C in LowerCase(Trim(LParte)) do
        if C.IsLetterOrDigit or (C = '_') or (C = '-') then
          LEtiqueta := LEtiqueta + C;
      if Length(LEtiqueta) > MaxLongitudEtiqueta then
        LEtiqueta := Copy(LEtiqueta, 1, MaxLongitudEtiqueta);
      if (LEtiqueta <> '') and not LLista.Contains(LEtiqueta) and (LLista.Count < MaxEtiquetas) then
        LLista.Add(LEtiqueta);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

function UnirEtiquetas(const AEtiquetas: TArray<string>): string;
begin
  // Entre comas y con comas en los extremos: «,a,b,» permite buscar una etiqueta exacta con LIKE '%,a,%'.
  if Length(AEtiquetas) = 0 then
    Result := ''
  else
    Result := ',' + string.Join(',', AEtiquetas) + ',';
end;

function PartirEtiquetas(const ATexto: string): TArray<string>;
var
  LLista: TList<string>;
  LParte: string;
begin
  LLista := TList<string>.Create;
  try
    for LParte in ATexto.Split([',']) do
      if LParte <> '' then
        LLista.Add(LParte);
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

function EscaparLike(const ATexto: string): string;
begin
  Result := StringReplace(ATexto, '~', '~~', [rfReplaceAll]);
  Result := StringReplace(Result, '%', '~%', [rfReplaceAll]);
  Result := StringReplace(Result, '_', '~_', [rfReplaceAll]);
end;

function LeerNota(AConsulta: TFDQuery): TNota;
begin
  Result.Id := AConsulta.Fields[0].AsInteger;
  Result.Ruta := AConsulta.Fields[1].AsString;
  Result.Simbolo := AConsulta.Fields[2].AsString;
  Result.Texto := AConsulta.Fields[3].AsString;
  Result.Etiquetas := PartirEtiquetas(AConsulta.Fields[4].AsString);
  Result.Creada := AConsulta.Fields[5].AsString;
  Result.Modificada := AConsulta.Fields[6].AsString;
end;

const
  CamposNota = 'id, ruta, simbolo, texto, etiquetas, creada, modificada';

class function TNotas.Agregar(const ARuta, ASimbolo, ATexto, AEtiquetas: string): Integer;
var
  LTexto, LSimbolo: string;
  LConsulta: TFDQuery;
begin
  LTexto := Trim(ATexto);
  if LTexto = '' then
    raise EArgumentException.Create(Tr('La nota está vacía.'));
  if Length(LTexto) > MaxTexto then
    LTexto := Copy(LTexto, 1, MaxTexto);
  LSimbolo := Trim(ASimbolo);
  if Length(LSimbolo) > MaxSimbolo then
    LSimbolo := Copy(LSimbolo, 1, MaxSimbolo);

  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL(
      'INSERT INTO notas (ruta, ruta_minusculas, simbolo, texto, etiquetas, creada, modificada) ' +
      'VALUES (?, ?, ?, ?, ?, ?, ?)',
      [ARuta, TRutas.Minusculas(ARuta), LSimbolo, LTexto, UnirEtiquetas(NormalizarEtiquetas(AEtiquetas)), Ahora, Ahora]);
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT last_insert_rowid()');
      Result := LConsulta.Fields[0].AsInteger;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TNotas.Eliminar(AId: Integer);
begin
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL('DELETE FROM notas WHERE id = ?', [AId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TNotas.DeArchivo(const ARuta: string): TArray<TNota>;
var
  LConsulta: TFDQuery;
  LLista: TList<TNota>;
begin
  LLista := TList<TNota>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT ' + CamposNota + ' FROM notas WHERE ruta_minusculas = ? ORDER BY id', [TRutas.Minusculas(ARuta)]);
    while not LConsulta.Eof do
    begin
      LLista.Add(LeerNota(LConsulta));
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TNotas.Buscar(const ATexto, AEtiqueta: string; APagina: Integer; out ATotal: Integer): TArray<TNota>;
var
  LConsulta: TFDQuery;
  LLista: TList<TNota>;
  LCondiciones: string;
  LValores: TList<Variant>;
  LEtiqueta: TArray<string>;
begin
  ATotal := 0;
  if APagina < 1 then
    APagina := 1;
  LLista := TList<TNota>.Create;
  LValores := TList<Variant>.Create;
  TFabricaConexiones.Bloquear;
  try
    LCondiciones := ' WHERE 1 = 1';
    if Trim(ATexto) <> '' then
    begin
      LCondiciones := LCondiciones + ' AND (texto LIKE ? ESCAPE ''~'' OR simbolo LIKE ? ESCAPE ''~'' OR ruta LIKE ? ESCAPE ''~'')';
      LValores.Add('%' + EscaparLike(Trim(ATexto)) + '%');
      LValores.Add('%' + EscaparLike(Trim(ATexto)) + '%');
      LValores.Add('%' + EscaparLike(Trim(ATexto)) + '%');
    end;
    LEtiqueta := NormalizarEtiquetas(AEtiqueta);
    if Length(LEtiqueta) > 0 then
    begin
      LCondiciones := LCondiciones + ' AND etiquetas LIKE ? ESCAPE ''~''';
      LValores.Add('%,' + EscaparLike(LEtiqueta[0]) + ',%');
    end;

    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT COUNT(*) FROM notas' + LCondiciones, LValores.ToArray);
      ATotal := Integer(LConsulta.Fields[0].AsLargeInt);
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;

    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT ' + CamposNota + ' FROM notas' + LCondiciones + ' ORDER BY id DESC LIMIT ' +
        IntToStr(PorPagina) + ' OFFSET ' + IntToStr((APagina - 1) * PorPagina), LValores.ToArray);
      while not LConsulta.Eof do
      begin
        LLista.Add(LeerNota(LConsulta));
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;
    Result := LLista.ToArray;
  finally
    TFabricaConexiones.Desbloquear;
    LValores.Free;
    LLista.Free;
  end;
end;

class function TNotas.IdArchivo(const ARuta: string): Integer;
var
  LConsulta: TFDQuery;
begin
  Result := 0;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT id FROM archivos WHERE ruta_minusculas = ?', [TRutas.Minusculas(ARuta)]);
    if not LConsulta.Eof then
      Result := LConsulta.Fields[0].AsInteger;
    LConsulta.Close;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
  end;
end;

class function TNotas.Etiquetas: TArray<TEtiquetaUso>;
var
  LConsulta: TFDQuery;
  LCuentas: TDictionary<string, Integer>;
  LLista: TList<TEtiquetaUso>;
  LEtiqueta: string;
  LUso: TEtiquetaUso;
  LPar: TPair<string, Integer>;
begin
  LCuentas := TDictionary<string, Integer>.Create;
  LLista := TList<TEtiquetaUso>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT etiquetas FROM notas WHERE etiquetas <> ''''');
    while not LConsulta.Eof do
    begin
      for LEtiqueta in PartirEtiquetas(LConsulta.Fields[0].AsString) do
        if LCuentas.ContainsKey(LEtiqueta) then
          LCuentas[LEtiqueta] := LCuentas[LEtiqueta] + 1
        else
          LCuentas.Add(LEtiqueta, 1);
      LConsulta.Next;
    end;
    LConsulta.Close;
    for LPar in LCuentas do
    begin
      LUso.Nombre := LPar.Key;
      LUso.Usos := LPar.Value;
      LLista.Add(LUso);
    end;
    LLista.Sort(TComparer<TEtiquetaUso>.Construct(
      function(const A, B: TEtiquetaUso): Integer
      begin
        Result := B.Usos - A.Usos;
        if Result = 0 then
          Result := CompareStr(A.Nombre, B.Nombre);
      end));
    Result := LLista.ToArray;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
    LLista.Free;
    LCuentas.Free;
  end;
end;

end.
