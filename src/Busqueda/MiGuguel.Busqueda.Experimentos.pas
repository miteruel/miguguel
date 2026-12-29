// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Experimentos;

interface

type
  /// <summary>Un apartado (##) del registro de experimentos fallidos de un proyecto.</summary>
  TExperimento = record
    Titulo: string;
    /// <summary>El Markdown del apartado, sin su título.</summary>
    Texto: string;
  end;

  /// <summary>
  /// Lee docs\EXPERIMENTOS_FALLIDOS.md de un proyecto: lo que se probó, no mejoró y se deshizo. El código no lo conserva, así
  /// que es el único sitio donde consta. Solo lectura.
  /// </summary>
  TExperimentos = class sealed
  public const
    Archivo = 'docs\EXPERIMENTOS_FALLIDOS.md';
    MaxBytes = 4 * 1024 * 1024;
  public
    /// <summary>Los apartados del registro de ese proyecto, por orden. Vacío si no lo tiene.</summary>
    class function Leer(const ARaiz: string): TArray<TExperimento>; static;
    /// <summary>
    /// True si el apartado nombra ese archivo: por su nombre o, si es un .pas, por el de la unidad, entera o sin el prefijo
    /// del proyecto («Indexador.Motor» por MiGuguel.Indexador.Motor.pas).
    /// </summary>
    class function Nombra(const AExperimento: TExperimento; const ARuta: string): Boolean; static;
  end;

implementation

uses
  System.IOUtils,
  System.RegularExpressions,
  System.SysUtils;

class function TExperimentos.Leer(const ARaiz: string): TArray<TExperimento>;
var
  LRuta, LLinea: string;
  LEnBloque: Boolean;
  LUltimo: Integer;
begin
  Result := [];
  if Trim(ARaiz) = '' then
    Exit;
  LRuta := TPath.Combine(ARaiz, Archivo);
  if not TFile.Exists(LRuta) or (TFile.GetSize(LRuta) > MaxBytes) then
    Exit;
  LEnBloque := False;
  for LLinea in TFile.ReadAllText(LRuta, TEncoding.UTF8).Replace(#13, '').Split([#10]) do
  begin
    // Un ## dentro de un bloque de código no es un título.
    if LLinea.StartsWith('```') then
      LEnBloque := not LEnBloque;
    if not LEnBloque and LLinea.StartsWith('## ') then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)].Titulo := Trim(Copy(LLinea, 4, MaxInt)).Replace('`', '');
    end
    else if Length(Result) > 0 then
    begin
      LUltimo := Integer(High(Result));
      Result[LUltimo].Texto := Result[LUltimo].Texto + LLinea + #10;
    end;
  end;
end;

class function TExperimentos.Nombra(const AExperimento: TExperimento; const ARuta: string): Boolean;
var
  LNombre, LTexto, LUno: string;
  LNombres: TArray<string>;
  LPunto: Integer;
begin
  LNombre := ExtractFileName(ARuta);
  LNombres := [LNombre];
  if SameText(ExtractFileExt(LNombre), '.pas') then
  begin
    LNombre := ChangeFileExt(LNombre, '');
    LPunto := Pos('.', LNombre);
    if LPunto > 0 then
    begin
      LNombres := LNombres + [LNombre];
      // Sin el prefijo solo si aún quedan dos partes: «Motor» a secas saldría en cualquier texto.
      LNombre := Copy(LNombre, LPunto + 1, MaxInt);
      if Pos('.', LNombre) > 0 then
        LNombres := LNombres + [LNombre];
    end;
  end;
  LTexto := AExperimento.Titulo + #10 + AExperimento.Texto;
  for LUno in LNombres do
    if TRegEx.IsMatch(LTexto, '(?<![\w])' + TRegEx.Escape(LUno) + '(?!\w|\.\w)', [roIgnoreCase]) then
      Exit(True);
  Result := False;
end;

end.
