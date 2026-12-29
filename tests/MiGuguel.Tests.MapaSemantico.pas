// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.MapaSemantico;

// Mapa semántico de archivos: el árbol separa grupos de archivos parecidos, los vecinos salen en orden, los pesos
// quitan los identificadores que no distinguen y los temas se nombran con lo que los distingue. Al final, un trabajo
// indexado de verdad (base temporal) con dos temas y un uses entre dos de sus unidades.

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Busqueda.MapaSemantico,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsMapaSemantico = class
  strict private
    FCarpeta: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    FTrabajo: Integer;
    procedure PrepararTrabajo;
    function Nombre(const AMapa: TMapaSemantico; I: Integer): string;
  public
    [TearDown] procedure Limpiar;

    [Test] procedure DosBloquesSeSeparanEnDosTemas;
    [Test] procedure UnConjuntoPequenoNoSeDivide;
    [Test] procedure LosVecinosVanDeMasAMenosParecidoYConTope;
    [Test] procedure PonderarQuitaLoQueNoDistingueYNormaliza;
    [Test] procedure LaSimilitudDispersaEsElProductoDeLosPesos;
    [Test] procedure ElTemaSeNombraConLoQueLoDistingue;
    [Test] procedure UnTrabajoIndexadoAgrupaPorTemaYMarcaLosUses;
    [Test] procedure ConEmbeddingsElVectorDeUnArchivoEsLaMediaDeSusFragmentos;
  end;

implementation

uses
  Data.DB,
  FireDAC.Stan.Param,
  System.IOUtils,
  System.Math,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;

/// <summary>Matriz con dos bloques: muy parecidos dentro de cada bloque, casi nada entre bloques.</summary>
function DosBloques(ATamano: Integer): TArray<TArray<Single>>;
var
  N, I, J: Integer;
begin
  N := 2 * ATamano;
  SetLength(Result, N);
  for I := 0 to N - 1 do
  begin
    SetLength(Result[I], N);
    for J := 0 to N - 1 do
      if I = J then
        Result[I][J] := 1
      else if (I < ATamano) = (J < ATamano) then
        Result[I][J] := 0.8 + 0.01 * ((I + J) mod 5)
      else
        Result[I][J] := 0.05;
  end;
end;

function Peso(ATermino: Integer; AValor: Single): TPesoTermino;
begin
  Result.Termino := ATermino;
  Result.Peso := AValor;
end;

procedure TTestsMapaSemantico.DosBloquesSeSeparanEnDosTemas;
var
  LTemas: TArray<TTemaMapa>;
  LHijo, LArchivo: Integer;
  LPrimero: Boolean;
begin
  LTemas := TMapasSemanticos.Agrupar(DosBloques(20));
  Assert.AreEqual(2, Integer(Length(LTemas[0].Hijos)), 'La raíz se reparte en los dos bloques.');
  Assert.AreEqual(40, Integer(Length(LTemas[0].Archivos)));
  for LHijo in LTemas[0].Hijos do
  begin
    Assert.AreEqual(20, Integer(Length(LTemas[LHijo].Archivos)), 'Cada tema es un bloque entero.');
    LPrimero := LTemas[LHijo].Archivos[0] < 20;
    for LArchivo in LTemas[LHijo].Archivos do
      Assert.AreEqual(LPrimero, LArchivo < 20, 'Un tema no mezcla archivos de los dos bloques.');
    Assert.AreEqual(0, LTemas[LHijo].Padre);
    Assert.AreEqual(1, LTemas[LHijo].Profundidad);
  end;
end;

procedure TTestsMapaSemantico.UnConjuntoPequenoNoSeDivide;
var
  LTemas: TArray<TTemaMapa>;
begin
  LTemas := TMapasSemanticos.Agrupar(DosBloques(TMapasSemanticos.HojaMaxima div 2));
  Assert.AreEqual(1, Integer(Length(LTemas)), 'Con pocos archivos solo está la raíz.');
  Assert.AreEqual(-1, LTemas[0].Padre);
end;

procedure TTestsMapaSemantico.LosVecinosVanDeMasAMenosParecidoYConTope;
var
  LSimilitud: TArray<TArray<Single>>;
  LVecinos: TArray<TArray<TVecinoMapa>>;
begin
  LSimilitud := [[1, 0.2, 0.9, 0.5], [0.2, 1, 0.1, 0], [0.9, 0.1, 1, 0.3], [0.5, 0, 0.3, 1]];
  LVecinos := TMapasSemanticos.CalcularVecinos(LSimilitud, 2);
  Assert.AreEqual(2, Integer(Length(LVecinos[0])), 'Se corta en el tope.');
  Assert.AreEqual(2, LVecinos[0][0].Indice);
  Assert.AreEqual(3, LVecinos[0][1].Indice);
  // Un parecido cero no es un vecino.
  Assert.AreEqual(2, Integer(Length(LVecinos[1])));
  Assert.AreEqual(0, LVecinos[1][0].Indice);
  Assert.AreEqual(2, LVecinos[1][1].Indice);
end;

procedure TTestsMapaSemantico.PonderarQuitaLoQueNoDistingueYNormaliza;
var
  LCuentas, LPesos: TArray<TArray<TPesoTermino>>;
  LPeso: TPesoTermino;
  LNorma: Double;
  I: Integer;
begin
  // Término 0: en los seis archivos (no distingue). Término 1: solo en el archivo 0. Términos 2 y 3: en dos archivos.
  LCuentas := [
    [Peso(0, 5), Peso(1, 3), Peso(2, 1)],
    [Peso(0, 1), Peso(2, 4)],
    [Peso(0, 1), Peso(3, 2)],
    [Peso(0, 1), Peso(3, 1)],
    [Peso(0, 1)],
    [Peso(0, 1)]];
  LPesos := TMapasSemanticos.Ponderar(LCuentas, 4);
  Assert.AreEqual(1, Integer(Length(LPesos[0])), 'Del archivo 0 solo queda el término que comparte con otro.');
  Assert.AreEqual(2, LPesos[0][0].Termino);
  Assert.AreEqual(0, Integer(Length(LPesos[4])), 'Un archivo con solo términos comunes queda vacío.');
  for I := 0 to 3 do
  begin
    LNorma := 0;
    for LPeso in LPesos[I] do
      LNorma := LNorma + Sqr(LPeso.Peso);
    Assert.AreEqual(1.0, LNorma, 0.0001, 'Los pesos de cada archivo quedan normalizados.');
  end;
end;

procedure TTestsMapaSemantico.LaSimilitudDispersaEsElProductoDeLosPesos;
var
  LSimilitud: TArray<TArray<Single>>;
begin
  LSimilitud := TMapasSemanticos.SimilitudDispersa([
    [Peso(0, 0.6), Peso(1, 0.8)],
    [Peso(1, 1)],
    [Peso(2, 1)]]);
  Assert.AreEqual(1.0, Double(LSimilitud[0][0]), 0.0001);
  Assert.AreEqual(0.8, Double(LSimilitud[0][1]), 0.0001);
  Assert.AreEqual(0.8, Double(LSimilitud[1][0]), 0.0001, 'La matriz es simétrica.');
  Assert.AreEqual(0.0, Double(LSimilitud[0][2]), 0.0001, 'Sin términos en común no se parecen.');
end;

procedure TTestsMapaSemantico.ElTemaSeNombraConLoQueLoDistingue;
var
  LTemas: TArray<TTemaMapa>;
  LPesos: TArray<TArray<TPesoTermino>>;
  LTema: Integer;
  I: Integer;
begin
  LTemas := TMapasSemanticos.Agrupar(DosBloques(10));
  // Los archivos del primer bloque nombran «Factura»; los del segundo, «Sensor»; todos, «Registro».
  SetLength(LPesos, 20);
  for I := 0 to 19 do
    if I < 10 then
      LPesos[I] := [Peso(0, 0.8), Peso(2, 0.6)]
    else
      LPesos[I] := [Peso(1, 0.8), Peso(2, 0.6)];
  TMapasSemanticos.Etiquetar(LTemas, LPesos, ['Factura', 'Sensor', 'Registro']);
  Assert.AreEqual(2, Integer(Length(LTemas[0].Hijos)));
  for LTema in LTemas[0].Hijos do
  begin
    Assert.AreEqual(1, Integer(Length(LTemas[LTema].Terminos)), 'Lo que tienen todos no distingue a ningún tema.');
    if LTemas[LTema].Archivos[0] < 10 then
      Assert.AreEqual('Factura', LTemas[LTema].Terminos[0])
    else
      Assert.AreEqual('Sensor', LTemas[LTema].Terminos[0]);
  end;
end;

procedure TTestsMapaSemantico.PrepararTrabajo;
var
  LRaiz: string;
  LMotor: TMotorIndexador;

  procedure Unidad(const ANombre, AUses, ADeclaraciones, ACuerpo: string);
  begin
    TFile.WriteAllText(TPath.Combine(LRaiz, ANombre + '.pas'),
      'unit ' + ANombre + ';' + sLineBreak + 'interface' + sLineBreak + AUses + ADeclaraciones + 'implementation' +
      sLineBreak +
      'procedure Hacer;' + sLineBreak + 'begin' + sLineBreak + ACuerpo + sLineBreak + 'end;' + sLineBreak + 'end.',
      TEncoding.UTF8);
  end;

begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-mapa-' + TGUID.NewGuid.ToString);
  LRaiz := TPath.Combine(FCarpeta, 'raiz');
  TDirectory.CreateDirectory(LRaiz);
  // Tres unidades de facturas (fa2 usa fa1) y tres de sensores, sin nada en común entre los dos grupos. Solo cuentan
  // los nombres que el trabajo declara: fa1 y se1 declaran los de su grupo.
  Unidad('fa1', '', 'const' + sLineBreak + '  Factura = 1;' + sLineBreak + '  ImporteTotal = 2;' + sLineBreak +
    '  ClienteFiscal = 3;' + sLineBreak + '  LineaFactura = 4;' + sLineBreak,
    '  X := Factura + ImporteTotal + ClienteFiscal + LineaFactura;');
  Unidad('fa2', 'uses fa1;' + sLineBreak, '', '  X := Factura + ImporteTotal + ClienteFiscal;');
  Unidad('fa3', '', '', '  X := LineaFactura + ImporteTotal + ClienteFiscal;');
  Unidad('se1', '', 'const' + sLineBreak + '  Sensor = 1;' + sLineBreak + '  Temperatura = 2;' + sLineBreak +
    '  Humedad = 3;' + sLineBreak + '  Lectura = 4;' + sLineBreak, '  X := Sensor + Temperatura + Humedad + Lectura;');
  Unidad('se2', '', '', '  X := Sensor + Temperatura + Humedad;');
  Unidad('se3', '', '', '  X := Lectura + Temperatura + Humedad;');

  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
  FTrabajo := TRepositorioTrabajos.Crear(FConexion, 'mapa', LRaiz, ['pas'], [], 8 * MegaByte);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, FTrabajo));
  finally
    LMotor.Free;
  end;
end;

procedure TTestsMapaSemantico.Limpiar;
begin
  TMapasSemanticos.Olvidar;
  if FCarpeta = '' then
    Exit;
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
  FCarpeta := '';
end;

function TTestsMapaSemantico.Nombre(const AMapa: TMapaSemantico; I: Integer): string;
begin
  Result := ChangeFileExt(ExtractFileName(AMapa.Archivos[I].Ruta), '');
end;

procedure TTestsMapaSemantico.UnTrabajoIndexadoAgrupaPorTemaYMarcaLosUses;
var
  LMapa, LOtraVez: TMapaSemantico;
  LFa1, LFa2, I: Integer;
  LPar: TParMapa;
begin
  PrepararTrabajo;
  LMapa := TMapasSemanticos.Obtener(FTrabajo, mmLexico, '');
  Assert.AreEqual(6, Integer(Length(LMapa.Archivos)), 'Entran las seis unidades.');
  Assert.AreEqual('fa1.pas', LMapa.RutaRelativa(0), 'Las rutas se muestran relativas a la raíz del trabajo.');
  LFa1 := 0;
  LFa2 := 1;
  Assert.AreEqual('fa1', Nombre(LMapa, LFa1), 'Los archivos van ordenados por ruta.');
  Assert.AreEqual('fa2', Nombre(LMapa, LFa2));
  // Los vecinos de una unidad de facturas son las otras dos de facturas.
  Assert.AreEqual(2, Integer(Length(LMapa.Vecinos[LFa1])));
  for I := 0 to 1 do
    Assert.StartsWith('fa', Nombre(LMapa, LMapa.Vecinos[LFa1][I].Indice));
  Assert.IsTrue(LMapa.UsaA(LFa2, LFa1), 'fa2 usa fa1.');
  Assert.IsFalse(LMapa.UsaA(LFa1, LFa2));
  Assert.IsTrue(LMapa.TieneUses);
  // Los nombres de los temas salen como se escriben en el código, no en las minúsculas del índice.
  Assert.AreEqual(1, Integer(Length(LMapa.Temas)), 'Seis archivos caben en un solo tema.');
  Assert.IsTrue(Length(LMapa.Temas[0].Terminos) > 0);
  Assert.IsTrue(MatchText(LMapa.Temas[0].Terminos[0], ['Factura', 'ImporteTotal', 'ClienteFiscal', 'LineaFactura',
    'Sensor', 'Temperatura', 'Humedad', 'Lectura']), LMapa.Temas[0].Terminos[0]);
  Assert.IsFalse(LowerCase(LMapa.Temas[0].Terminos[0]) = LMapa.Temas[0].Terminos[0], 'Conserva las mayúsculas.');
  Assert.AreEqual(1, Integer(Length(LMapa.Conectados[LFa1])), 'fa1 solo tiene uses con fa2.');
  // Los pares sin uses no incluyen fa1-fa2.
  Assert.IsTrue(Length(LMapa.Pares) > 0);
  for LPar in LMapa.Pares do
    Assert.IsFalse((Min(LPar.A, LPar.B) = LFa1) and (Max(LPar.A, LPar.B) = LFa2), 'fa1 y fa2 tienen uses.');
  // Sin cambios en el índice, la segunda vez sale de la caché.
  LOtraVez := TMapasSemanticos.Obtener(FTrabajo, mmLexico, '');
  Assert.IsTrue(Pointer(LMapa.Temas) = Pointer(LOtraVez.Temas), 'El segundo mapa es el mismo guardado.');
  TMapasSemanticos.Olvidar;
  LOtraVez := TMapasSemanticos.Obtener(FTrabajo, mmLexico, '');
  Assert.IsFalse(Pointer(LMapa.Temas) = Pointer(LOtraVez.Temas), 'Tras olvidar, se vuelve a calcular.');
end;

/// <summary>Guarda un vector para cada fragmento de los archivos cuyo nombre empieza por APrefijo.</summary>
procedure GuardarVectores(AConexion: TFDConnection; const APrefijo: string; const AVector: TArray<Single>);
var
  LIds: TArray<Integer>;
  LConsulta, LInsertar: TFDQuery;
  LBytes: TBytes;
  LId: Integer;
begin
  SetLength(LBytes, Length(AVector) * SizeOf(Single));
  Move(AVector[0], LBytes[0], Length(LBytes));
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := AConexion;
    LConsulta.Open('SELECT f.id FROM fragmentos f JOIN archivos a ON a.id = f.archivo_id WHERE a.nombre LIKE ?',
      [APrefijo + '%']);
    while not LConsulta.Eof do
    begin
      LIds := LIds + [LConsulta.Fields[0].AsInteger];
      LConsulta.Next;
    end;
  finally
    LConsulta.Free;
  end;
  Assert.IsTrue(Length(LIds) > 0, 'Los archivos ' + APrefijo + ' tienen fragmentos.');
  for LId in LIds do
  begin
    LInsertar := TFDQuery.Create(nil);
    try
      LInsertar.Connection := AConexion;
      LInsertar.SQL.Text := 'INSERT INTO embeddings (fragmento_id, modelo, indice, dimension, vector, fecha) ' +
        'VALUES (:f, ''prueba'', 0, :d, :v, ''2026-01-01'')';
      LInsertar.ParamByName('f').AsInteger := LId;
      LInsertar.ParamByName('d').AsInteger := Integer(Length(AVector));
      LInsertar.ParamByName('v').DataType := ftBlob;
      LInsertar.ParamByName('v').Value := LBytes;
      LInsertar.ExecSQL;
    finally
      LInsertar.Free;
    end;
  end;
end;

procedure TTestsMapaSemantico.ConEmbeddingsElVectorDeUnArchivoEsLaMediaDeSusFragmentos;
var
  LMapa: TMapaSemantico;
  LVecino: TVecinoMapa;
  I: Integer;
begin
  PrepararTrabajo;
  Assert.IsFalse(TMapasSemanticos.HayEmbeddings(FTrabajo, 'prueba'));
  // Las facturas apuntan a un lado y los sensores a otro; se3 no tiene vectores y no entra.
  GuardarVectores(FConexion, 'fa', [1, 0, 0]);
  GuardarVectores(FConexion, 'se1', [0, 1, 0]);
  GuardarVectores(FConexion, 'se2', [0, 2, 0.1]);
  Assert.IsTrue(TMapasSemanticos.HayEmbeddings(FTrabajo, 'prueba'));
  Assert.IsFalse(TMapasSemanticos.HayEmbeddings(FTrabajo, 'otro'));
  LMapa := TMapasSemanticos.Obtener(FTrabajo, mmSemantico, 'prueba');
  Assert.AreEqual(5, Integer(Length(LMapa.Archivos)), 'Solo entran los archivos con vectores del modelo.');
  Assert.AreEqual('prueba', LMapa.Modelo);
  for I := 0 to 2 do
  begin
    Assert.StartsWith('fa', Nombre(LMapa, I));
    Assert.AreEqual(2, Integer(Length(LMapa.Vecinos[I])), 'Una factura solo se parece a las otras dos.');
    for LVecino in LMapa.Vecinos[I] do
    begin
      Assert.StartsWith('fa', Nombre(LMapa, LVecino.Indice));
      Assert.AreEqual(1.0, Double(LVecino.Similitud), 0.0001);
    end;
  end;
  Assert.AreEqual(1, Integer(Length(LMapa.Vecinos[3])));
  Assert.IsTrue(LMapa.Vecinos[3][0].Similitud > 0.99, 'Vectores normalizados: se1 y se2 casi coinciden.');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsMapaSemantico);

end.
