// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Ide.Plantillas;

// Los trozos de código que la persona inserta cuando quiere: unos de fábrica y los suyos, un archivo .pas por cada uno en
// %APPDATA%\MiGuguel\plantillas. Uno suyo con el mismo nombre tapa al de fábrica.

interface

type
  TPlantillaIde = record
    Nombre: string;
    Texto: string;
    Propia: Boolean;
  end;

  TPlantillasIde = class sealed
  public const
    MaxTexto = 100000;
  public
    class function Carpeta: string; static;
    /// <summary>Por nombre. ACarpeta: la de la persona, o la que den las pruebas.</summary>
    class function Listar(const ACarpeta: string): TArray<TPlantillaIde>; static;
    /// <summary>True si sirve como nombre de archivo, sin carpetas ni extensión.</summary>
    class function NombreValido(const ANombre: string): Boolean; static;
    class procedure Guardar(const ACarpeta, ANombre, ATexto: string); static;
    /// <summary>El texto con sus líneas a la altura del cursor. ADelante: lo que hay en la línea antes de él.</summary>
    class function ParaInsertar(const ATexto, ADelante: string): string; static;
    /// <summary>Quita la sangría que comparten todas las líneas: así se guarda un trozo sacado de en medio de una rutina.</summary>
    class function SinSangria(const ATexto: string): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Ide.Ajustes;

class function TPlantillasIde.Carpeta: string;
begin
  Result := TPath.Combine(ExtractFilePath(TAjustesIde.Archivo), 'plantillas');
end;

function DeFabrica: TArray<TPlantillaIde>;

  function Una(const ANombre: string; const ALineas: array of string): TPlantillaIde;
  begin
    Result.Nombre := ANombre;
    Result.Texto := string.Join(#13#10, ALineas);
    Result.Propia := False;
  end;

begin
  Result := [
    Una(T('Crear y liberar (try finally)', 'Create and free (try finally)'), [
      'LLista := TStringList.Create;',
      'try',
      '  ',
      'finally',
      '  LLista.Free;',
      'end;']),
    Una(T('Capturar una excepción (try except)', 'Catch an exception (try except)'), [
      'try',
      '  ',
      'except',
      '  on E: Exception do',
      '    ShowMessage(E.Message);',
      'end;']),
    Una(T('Clase con constructor y destructor', 'Class with constructor and destructor'), [
      'type',
      '  TNombre = class',
      '  private',
      '    FLista: TStringList;',
      '  public',
      '    constructor Create;',
      '    destructor Destroy; override;',
      '  end;',
      '',
      'constructor TNombre.Create;',
      'begin',
      '  inherited Create;',
      '  FLista := TStringList.Create;',
      'end;',
      '',
      'destructor TNombre.Destroy;',
      'begin',
      '  FLista.Free;',
      '  inherited;',
      'end;']),
    Una(T('Consulta FireDAC con parámetros', 'FireDAC query with parameters'), [
      'LConsulta := TFDQuery.Create(nil);',
      'try',
      '  LConsulta.Connection := FConexion;',
      '  LConsulta.SQL.Text := ''SELECT id, nombre FROM tabla WHERE id = :id'';',
      '  LConsulta.ParamByName(''id'').AsInteger := AId;',
      '  LConsulta.Open;',
      '  while not LConsulta.Eof do',
      '  begin',
      '    ',
      '    LConsulta.Next;',
      '  end;',
      'finally',
      '  LConsulta.Free;',
      'end;']),
    Una(T('Pruebas DUnitX de una unidad', 'DUnitX tests for a unit'), [
      '[TestFixture]',
      'TPruebasDeNombre = class',
      'public',
      '  [Test]',
      '  procedure HaceLoQueDebe;',
      'end;',
      '',
      'procedure TPruebasDeNombre.HaceLoQueDebe;',
      'begin',
      '  Assert.AreEqual(4, 2 + 2);',
      'end;',
      '',
      'initialization',
      '  TDUnitX.RegisterTestFixture(TPruebasDeNombre);']),
    Una(T('Sección protegida (TCriticalSection)', 'Protected section (TCriticalSection)'), [
      'FCerrojo.Enter;',
      'try',
      '  ',
      'finally',
      '  FCerrojo.Leave;',
      'end;'])
  ];
end;

class function TPlantillasIde.Listar(const ACarpeta: string): TArray<TPlantillaIde>;
var
  LUna: TPlantillaIde;
  LRuta: string;
  LTodas: TArray<TPlantillaIde>;
  I: Integer;
  LTapada: Boolean;
begin
  LTodas := nil;
  if TDirectory.Exists(ACarpeta) then
    for LRuta in TDirectory.GetFiles(ACarpeta, '*.pas') do
      if TFile.GetSize(LRuta) <= MaxTexto then
        try
          LUna.Nombre := TPath.GetFileNameWithoutExtension(LRuta);
          LUna.Texto := TFile.ReadAllText(LRuta);
          LUna.Propia := True;
          LTodas := LTodas + [LUna];
        except
          // Una que no se puede leer no debe dejar sin las demás.
          on Exception do
            Continue;
        end;
  for LUna in DeFabrica do
  begin
    LTapada := False;
    for I := 0 to Integer(Length(LTodas)) - 1 do
      LTapada := LTapada or SameText(LTodas[I].Nombre, LUna.Nombre);
    if not LTapada then
      LTodas := LTodas + [LUna];
  end;
  TArray.Sort<TPlantillaIde>(LTodas, TComparer<TPlantillaIde>.Construct(
    function(const A, B: TPlantillaIde): Integer
    begin
      Result := AnsiCompareText(A.Nombre, B.Nombre);
    end));
  Result := LTodas;
end;

class function TPlantillasIde.NombreValido(const ANombre: string): Boolean;
begin
  Result := (Trim(ANombre) <> '') and (Length(ANombre) <= 80) and TPath.HasValidFileNameChars(ANombre, False) and
    not ANombre.StartsWith('.') and not ANombre.EndsWith('.');
end;

class procedure TPlantillasIde.Guardar(const ACarpeta, ANombre, ATexto: string);
begin
  ForceDirectories(ACarpeta);
  TFile.WriteAllText(TPath.Combine(ACarpeta, Trim(ANombre) + '.pas'), ATexto, TEncoding.UTF8);
end;

/// <summary>Los espacios y tabuladores del principio.</summary>
function Sangria(const ALinea: string): string;
var
  LLargo: Integer;
begin
  LLargo := 0;
  while (LLargo < Length(ALinea)) and CharInSet(ALinea[LLargo + 1], [' ', #9]) do
    Inc(LLargo);
  Result := Copy(ALinea, 1, LLargo);
end;

function EnLineas(const ATexto: string): TArray<string>;
begin
  Result := ATexto.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
end;

class function TPlantillasIde.ParaInsertar(const ATexto, ADelante: string): string;
var
  LLineas: TArray<string>;
  LSangria: string;
  I: Integer;
begin
  LLineas := EnLineas(ATexto);
  LSangria := Sangria(ADelante);
  for I := 1 to Integer(Length(LLineas)) - 1 do
    if LLineas[I] <> '' then
      LLineas[I] := LSangria + LLineas[I];
  Result := string.Join(#13#10, LLineas);
end;

class function TPlantillasIde.SinSangria(const ATexto: string): string;
var
  LLineas: TArray<string>;
  LLinea, LComun, LSuya: string;
  LHay: Boolean;
  I: Integer;
begin
  LLineas := EnLineas(ATexto);
  LComun := '';
  LHay := False;
  for LLinea in LLineas do
  begin
    if Trim(LLinea) = '' then
      Continue;
    LSuya := Sangria(LLinea);
    if not LHay then
      LComun := LSuya;
    LHay := True;
    while not LSuya.StartsWith(LComun) do
      SetLength(LComun, Length(LComun) - 1);
  end;
  for I := 0 to Integer(Length(LLineas)) - 1 do
    if LLineas[I].StartsWith(LComun) then
      LLineas[I] := Copy(LLineas[I], Length(LComun) + 1, MaxInt);
  Result := string.Join(#13#10, LLineas).TrimRight;
end;

end.
