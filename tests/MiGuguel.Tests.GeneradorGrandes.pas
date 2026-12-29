// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.GeneradorGrandes;

// Un fragmento enorme (un archivo de datos de 1,8 MB) no debe bloquear la generacion de embeddings: se vectorizan solo
// sus primeros trozos y ninguna peticion a Ollama lleva mas de MaxTrozosPorPeticion textos.

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro,
  MiGuguel.Semantica.Interfaces;

type
  /// <summary>Anota cuantos textos recibe cada peticion.</summary>
  TProveedorQueCuenta = class(TInterfacedObject, IProveedorEmbeddings)
  strict private
    FPeticiones: Integer;
    FMaximoPorPeticion: Integer;
  public
    function NombreModelo: string;
    function Dimension: Integer;
    function GenerarEmbeddings(const ATextos: TArray<string>): TArray<TArray<Single>>;
    property Peticiones: Integer read FPeticiones;
    property MaximoPorPeticion: Integer read FMaximoPorPeticion;
  end;

  [TestFixture]
  TTestsGeneradorGrandes = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    function IndexarUnidades(ACuantas, ACaracteres: Integer): Integer;
    function Contar(const ASql: string): Integer;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure UnFragmentoGiganteSoloVectorizaSusPrimerosTrozos;
    [Test] procedure UnLoteGrandeSeParteEnPeticionesPequenas;
    [Test] procedure UnTextoCortoSigueTeniendoUnSoloTrozo;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor,
  MiGuguel.Semantica.Generador;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;

{ TProveedorQueCuenta }

function TProveedorQueCuenta.NombreModelo: string;
begin
  Result := 'modelo-que-cuenta';
end;

function TProveedorQueCuenta.Dimension: Integer;
begin
  Result := 4;
end;

function TProveedorQueCuenta.GenerarEmbeddings(const ATextos: TArray<string>): TArray<TArray<Single>>;
var
  I, D: Integer;
begin
  Inc(FPeticiones);
  if Length(ATextos) > FMaximoPorPeticion then
    FMaximoPorPeticion := Integer(Length(ATextos));
  SetLength(Result, Length(ATextos));
  for I := 0 to Integer(Length(ATextos)) - 1 do
  begin
    SetLength(Result[I], 4);
    for D := 0 to 3 do
      Result[I][D] := I + D + 1;
  end;
end;

{ TTestsGeneradorGrandes }

procedure TTestsGeneradorGrandes.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-grandes-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raiz');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsGeneradorGrandes.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsGeneradorGrandes.Contar(const ASql: string): Integer;
begin
  Result := Integer(FConexion.ExecSQLScalar(ASql));
end;

/// <summary>Crea ACuantas unidades Pascal con unos ACaracteres de comentarios cada una, y las indexa.</summary>
function TTestsGeneradorGrandes.IndexarUnidades(ACuantas, ACaracteres: Integer): Integer;
var
  LMotor: TMotorIndexador;
  LCuerpo: TStringBuilder;
  I, L: Integer;
begin
  LCuerpo := TStringBuilder.Create;
  try
    for L := 1 to ACaracteres div 80 do
      LCuerpo.Append('// ').Append(StringOfChar('x', 76)).AppendLine;
    for I := 1 to ACuantas do
      TFile.WriteAllText(TPath.Combine(FRaiz, 'u' + IntToStr(I) + '.pas'),
        'unit u' + IntToStr(I) + ';' + sLineBreak + 'interface' + sLineBreak + LCuerpo.ToString +
        'implementation' + sLineBreak + 'end.', TEncoding.UTF8);
  finally
    LCuerpo.Free;
  end;
  Result := TRepositorioTrabajos.Crear(FConexion, 'g', FRaiz, ['pas'], [], 8 * MegaByte);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, Result));
  finally
    LMotor.Free;
  end;
end;

procedure TTestsGeneradorGrandes.UnFragmentoGiganteSoloVectorizaSusPrimerosTrozos;
var
  LProveedor: TProveedorQueCuenta;
  LIntf: IProveedorEmbeddings;
begin
  // Un archivo de mas de 60000 caracteres: unos 60 trozos si se vectorizara entero.
  IndexarUnidades(1, 60000);
  LProveedor := TProveedorQueCuenta.Create;
  LIntf := LProveedor;
  TGeneradorEmbeddings.Generar(FConexion, LIntf, 0, nil);
  Assert.IsTrue(Contar('SELECT MAX(LENGTH(texto)) FROM fragmentos') > 50000, 'el fragmento es gigante');
  Assert.AreEqual(MaxTrozosPorFragmento, Contar('SELECT COUNT(*) FROM embeddings WHERE fragmento_id = ' +
    '(SELECT id FROM fragmentos ORDER BY LENGTH(texto) DESC LIMIT 1)'), 'solo los primeros trozos');
  Assert.AreEqual(Contar('SELECT COUNT(*) FROM fragmentos'), Contar('SELECT COUNT(DISTINCT fragmento_id) FROM embeddings'),
    'todos los fragmentos tienen vector');
end;

procedure TTestsGeneradorGrandes.UnLoteGrandeSeParteEnPeticionesPequenas;
var
  LProveedor: TProveedorQueCuenta;
  LIntf: IProveedorEmbeddings;
begin
  // Veinte archivos grandes: un lote de 16 fragmentos llevaria 16 x MaxTrozosPorFragmento trozos en una sola peticion.
  IndexarUnidades(20, 40000);
  LProveedor := TProveedorQueCuenta.Create;
  LIntf := LProveedor;
  TGeneradorEmbeddings.Generar(FConexion, LIntf, 0, nil);
  Assert.IsTrue(LProveedor.MaximoPorPeticion <= MaxTrozosPorPeticion,
    'ninguna peticion pasa de ' + IntToStr(MaxTrozosPorPeticion) + ' trozos: ' + IntToStr(LProveedor.MaximoPorPeticion));
  Assert.IsTrue(LProveedor.Peticiones > 3, 'se hicieron varias peticiones: ' + IntToStr(LProveedor.Peticiones));
  Assert.AreEqual(Contar('SELECT COUNT(*) FROM fragmentos'), Contar('SELECT COUNT(DISTINCT fragmento_id) FROM embeddings'));
end;

procedure TTestsGeneradorGrandes.UnTextoCortoSigueTeniendoUnSoloTrozo;
var
  LProveedor: TProveedorQueCuenta;
  LIntf: IProveedorEmbeddings;
begin
  IndexarUnidades(3, 100);
  LProveedor := TProveedorQueCuenta.Create;
  LIntf := LProveedor;
  TGeneradorEmbeddings.Generar(FConexion, LIntf, 0, nil);
  Assert.AreEqual(Contar('SELECT COUNT(*) FROM embeddings'), Contar('SELECT COUNT(DISTINCT fragmento_id) FROM embeddings'),
    'un trozo por fragmento: los textos cortos no se tocan');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsGeneradorGrandes);

end.
