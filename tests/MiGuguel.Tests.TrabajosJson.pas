// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.TrabajosJson;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client;

type
  /// <summary>Lógica pura: escribir y leer el JSON de trabajos, sin base de datos.</summary>
  [TestFixture]
  TTestsTrabajosJson = class
  public
    [Test] procedure IdaYVueltaConservaLaConfiguracion;
    [Test] procedure LaExportacionNoLlevaEstadoNiIds;
    [Test] procedure JsonRotoSeRechazaSinExcepcion;
    [Test] procedure FormatoYVersionDistintosSeRechazan;
    [Test] procedure TrabajosDebeSerUnaLista;
    [Test] procedure FaltanCamposSeOmiteElTrabajo;
    [Test] procedure TiposErroneosSeOmiteElTrabajo;
    [Test] procedure TamanoFueraDeRangoSeOmite;
    [Test] procedure RutaRelativaSeOmite;
    [Test] procedure ComaEnUnaExtensionSeOmite;
    [Test] procedure UnTrabajoMalo_NoImpideLosDemas;
    [Test] procedure CaracteresEspecialesSobreviven;
  end;

  /// <summary>Importación contra una base temporal: nombres repetidos, carpetas, solapamientos e ida y vuelta.</summary>
  [TestFixture]
  TTestsImportacionJson = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    function Contar: Integer;
    procedure CrearCarpeta(const ARuta: string);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure ExportarImportarRecreaUnTrabajoBorrado;
    [Test] procedure NombreDuplicadoSeOmiteSinDistinguirMayusculas;
    [Test] procedure CarpetaInexistenteSeOmite;
    [Test] procedure RaizSolapadaSeOmite;
    [Test] procedure ImportacionParcialCreaLosBuenos;
    [Test] procedure JsonRotoNoCreaNada;
    [Test] procedure NoIndexaNada;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Datos.TrabajosJson;

const
  RutaDllRelativa = '..\sqlite3.dll';
  Megabyte = 1024 * 1024;

function Trabajo(const ANombre, ARuta: string): TTrabajo;
begin
  Result.Nombre := ANombre;
  Result.RutaRaiz := ARuta;
  Result.Extensiones := ['pas', 'dfm'];
  Result.Exclusiones := ['__history'];
  Result.TamanoMax := 2 * Megabyte;
  Result.GenerarEmbeddings := True;
  Result.Vigilar := False;
end;

/// <summary>Envuelve los elementos (texto JSON separado por comas) en un documento de trabajos completo.</summary>
function Documento(const ATrabajos: string): string;
begin
  Result := '{"formato":"miguguel-trabajos","version":1,"trabajos":[' + ATrabajos + ']}';
end;

const
  ElementoValido = '{"nombre":"Demo","ruta_raiz":"C:\\Proyectos\\Demo","extensiones":["pas"],' +
    '"exclusiones":[],"tamano_max_mb":2,"generar_embeddings":true,"vigilar":false}';

{ TTestsTrabajosJson }

procedure TTestsTrabajosJson.IdaYVueltaConservaLaConfiguracion;
var
  LOrigen: TArray<TTrabajo>;
  LErrores: TArray<string>;
  LImportados: TArray<TTrabajoImportado>;
begin
  SetLength(LOrigen, 2);
  LOrigen[0] := Trabajo('Proyecto Ñandú', 'C:\Trabajo Ñandú\src');
  LOrigen[1] := Trabajo('Otro', 'D:\Código\"comillas"');
  LOrigen[1].Extensiones := ['pas'];
  LOrigen[1].Exclusiones := [];
  LOrigen[1].TamanoMax := 512 * Megabyte;
  LOrigen[1].GenerarEmbeddings := False;
  LOrigen[1].Vigilar := True;

  LImportados := JsonATrabajos(TrabajosAJson(LOrigen), LErrores);

  Assert.AreEqual(0, Integer(Length(LErrores)));
  Assert.AreEqual(2, Integer(Length(LImportados)));
  Assert.AreEqual('Proyecto Ñandú', LImportados[0].Nombre);
  Assert.AreEqual('C:\Trabajo Ñandú\src', LImportados[0].RutaRaiz);
  Assert.AreEqual(2, Integer(Length(LImportados[0].Extensiones)));
  Assert.AreEqual('dfm', LImportados[0].Extensiones[1]);
  Assert.AreEqual('__history', LImportados[0].Exclusiones[0]);
  Assert.AreEqual(2, LImportados[0].TamanoMB);
  Assert.IsTrue(LImportados[0].GenerarEmbeddings);
  Assert.IsFalse(LImportados[0].Vigilar);
  Assert.AreEqual('', LImportados[0].Error);

  Assert.AreEqual('D:\Código\"comillas"', LImportados[1].RutaRaiz);
  Assert.AreEqual(0, Integer(Length(LImportados[1].Exclusiones)));
  Assert.AreEqual(512, LImportados[1].TamanoMB);
  Assert.IsFalse(LImportados[1].GenerarEmbeddings);
  Assert.IsTrue(LImportados[1].Vigilar);
  Assert.AreEqual('', LImportados[1].Error);
end;

procedure TTestsTrabajosJson.LaExportacionNoLlevaEstadoNiIds;
var
  LOrigen: TArray<TTrabajo>;
  LTexto: string;
begin
  LOrigen := [Trabajo('Demo', 'C:\Demo')];
  LOrigen[0].Id := 77;
  LOrigen[0].Estado := 'terminado';
  LOrigen[0].Progreso := 50;
  LOrigen[0].UltimoError := 'fallo secreto';
  LTexto := TrabajosAJson(LOrigen);

  Assert.IsTrue(LTexto.Contains('"formato":"miguguel-trabajos"'), 'cabecera de formato');
  Assert.IsTrue(LTexto.Contains('"version":1'), 'versión');
  Assert.IsTrue(LTexto.Contains('"tamano_max_mb":2'), 'tamaño en MB');
  Assert.IsFalse(LTexto.Contains('terminado'), 'estado');
  Assert.IsFalse(LTexto.Contains('fallo secreto'), 'error');
  Assert.IsFalse(LTexto.Contains('"id"'), 'id');
  Assert.IsFalse(LTexto.Contains('progreso'), 'progreso');
end;

procedure TTestsTrabajosJson.JsonRotoSeRechazaSinExcepcion;
var
  LErrores: TArray<string>;
  LImportados: TArray<TTrabajoImportado>;
begin
  LImportados := JsonATrabajos('{"formato": "miguguel-trabajos", "trabajos": [', LErrores);
  Assert.AreEqual(1, Integer(Length(LErrores)));
  Assert.IsTrue(LErrores[0].Contains('no es JSON válido'));
  Assert.AreEqual(0, Integer(Length(LImportados)));

  LImportados := JsonATrabajos('', LErrores);
  Assert.AreEqual(1, Integer(Length(LErrores)));
  Assert.AreEqual(0, Integer(Length(LImportados)));

  LImportados := JsonATrabajos('[1,2,3]', LErrores);
  Assert.AreEqual(1, Integer(Length(LErrores)), 'raíz que no es objeto');
  Assert.AreEqual(0, Integer(Length(LImportados)));
end;

procedure TTestsTrabajosJson.FormatoYVersionDistintosSeRechazan;
var
  LErrores: TArray<string>;
  LImportados: TArray<TTrabajoImportado>;
begin
  LImportados := JsonATrabajos('{"formato":"otra-cosa","version":1,"trabajos":[]}', LErrores);
  Assert.AreEqual(1, Integer(Length(LErrores)), 'formato');
  Assert.AreEqual(0, Integer(Length(LImportados)));

  LImportados := JsonATrabajos('{"formato":"miguguel-trabajos","version":2,"trabajos":[]}', LErrores);
  Assert.AreEqual(1, Integer(Length(LErrores)), 'versión 2');
  Assert.IsTrue(LErrores[0].Contains('no soportada'));

  LImportados := JsonATrabajos('{"formato":"miguguel-trabajos","trabajos":[]}', LErrores);
  Assert.AreEqual(1, Integer(Length(LErrores)), 'sin versión');
end;

procedure TTestsTrabajosJson.TrabajosDebeSerUnaLista;
var
  LErrores: TArray<string>;
  LImportados: TArray<TTrabajoImportado>;
begin
  LImportados := JsonATrabajos('{"formato":"miguguel-trabajos","version":1,"trabajos":{}}', LErrores);
  Assert.AreEqual(1, Integer(Length(LErrores)));
  Assert.AreEqual(0, Integer(Length(LImportados)));

  LImportados := JsonATrabajos('{"formato":"miguguel-trabajos","version":1,"trabajos":[]}', LErrores);
  Assert.AreEqual(0, Integer(Length(LErrores)), 'lista vacía es válida');
  Assert.AreEqual(0, Integer(Length(LImportados)));
end;

procedure TTestsTrabajosJson.FaltanCamposSeOmiteElTrabajo;
var
  LErrores: TArray<string>;
  LImportados: TArray<TTrabajoImportado>;
begin
  // Sin «vigilar».
  LImportados := JsonATrabajos(Documento(
    '{"nombre":"Demo","ruta_raiz":"C:\\Demo","extensiones":["pas"],"exclusiones":[],' +
    '"tamano_max_mb":2,"generar_embeddings":true}'), LErrores);
  Assert.AreEqual(0, Integer(Length(LErrores)));
  Assert.AreEqual(1, Integer(Length(LImportados)));
  Assert.IsTrue(LImportados[0].Error.Contains('vigilar'), LImportados[0].Error);

  // Sin nombre.
  LImportados := JsonATrabajos(Documento(
    '{"ruta_raiz":"C:\\Demo","extensiones":["pas"],"exclusiones":[],' +
    '"tamano_max_mb":2,"generar_embeddings":true,"vigilar":false}'), LErrores);
  Assert.IsTrue(LImportados[0].Error.Contains('nombre'), LImportados[0].Error);
  Assert.AreEqual('trabajo nº 1', LImportados[0].Nombre, 'nombre de respaldo para el informe');
end;

procedure TTestsTrabajosJson.TiposErroneosSeOmiteElTrabajo;
var
  LErrores: TArray<string>;
  LImportados: TArray<TTrabajoImportado>;
begin
  // tamano_max_mb como texto.
  LImportados := JsonATrabajos(Documento(
    '{"nombre":"A","ruta_raiz":"C:\\A","extensiones":["pas"],"exclusiones":[],' +
    '"tamano_max_mb":"2","generar_embeddings":true,"vigilar":false}'), LErrores);
  Assert.IsTrue(LImportados[0].Error.Contains('tamano_max_mb'), LImportados[0].Error);

  // Booleano como número.
  LImportados := JsonATrabajos(Documento(
    '{"nombre":"A","ruta_raiz":"C:\\A","extensiones":["pas"],"exclusiones":[],' +
    '"tamano_max_mb":2,"generar_embeddings":1,"vigilar":false}'), LErrores);
  Assert.IsTrue(LImportados[0].Error.Contains('generar_embeddings'), LImportados[0].Error);

  // Extensiones como texto y no como lista.
  LImportados := JsonATrabajos(Documento(
    '{"nombre":"A","ruta_raiz":"C:\\A","extensiones":"pas","exclusiones":[],' +
    '"tamano_max_mb":2,"generar_embeddings":true,"vigilar":false}'), LErrores);
  Assert.IsTrue(LImportados[0].Error.Contains('extensiones'), LImportados[0].Error);

  // Un número en la lista de exclusiones.
  LImportados := JsonATrabajos(Documento(
    '{"nombre":"A","ruta_raiz":"C:\\A","extensiones":["pas"],"exclusiones":[5],' +
    '"tamano_max_mb":2,"generar_embeddings":true,"vigilar":false}'), LErrores);
  Assert.IsTrue(LImportados[0].Error.Contains('exclusiones'), LImportados[0].Error);

  // Nombre que es null.
  LImportados := JsonATrabajos(Documento(
    '{"nombre":null,"ruta_raiz":"C:\\A","extensiones":["pas"],"exclusiones":[],' +
    '"tamano_max_mb":2,"generar_embeddings":true,"vigilar":false}'), LErrores);
  Assert.IsTrue(LImportados[0].Error.Contains('nombre'), LImportados[0].Error);
end;

procedure TTestsTrabajosJson.TamanoFueraDeRangoSeOmite;
var
  LErrores: TArray<string>;
  LImportados: TArray<TTrabajoImportado>;
  LTamano: string;
begin
  for LTamano in ['0', '1025', '2.5', '-3'] do
  begin
    LImportados := JsonATrabajos(Documento(
      '{"nombre":"A","ruta_raiz":"C:\\A","extensiones":["pas"],"exclusiones":[],' +
      '"tamano_max_mb":' + LTamano + ',"generar_embeddings":true,"vigilar":false}'), LErrores);
    Assert.IsTrue(LImportados[0].Error.Contains('tamano_max_mb'), 'tamaño ' + LTamano + ': ' + LImportados[0].Error);
  end;

  LImportados := JsonATrabajos(Documento(
    '{"nombre":"A","ruta_raiz":"C:\\A","extensiones":["pas"],"exclusiones":[],' +
    '"tamano_max_mb":1024,"generar_embeddings":true,"vigilar":false}'), LErrores);
  Assert.AreEqual('', LImportados[0].Error, 'el límite superior es válido');
  Assert.AreEqual(1024, LImportados[0].TamanoMB);
end;

procedure TTestsTrabajosJson.RutaRelativaSeOmite;
var
  LErrores: TArray<string>;
  LImportados: TArray<TTrabajoImportado>;
begin
  LImportados := JsonATrabajos(Documento(
    '{"nombre":"A","ruta_raiz":"carpeta\\relativa","extensiones":["pas"],"exclusiones":[],' +
    '"tamano_max_mb":2,"generar_embeddings":true,"vigilar":false}'), LErrores);
  Assert.IsTrue(LImportados[0].Error.Contains('absoluta'), LImportados[0].Error);
end;

procedure TTestsTrabajosJson.ComaEnUnaExtensionSeOmite;
var
  LErrores: TArray<string>;
  LImportados: TArray<TTrabajoImportado>;
begin
  LImportados := JsonATrabajos(Documento(
    '{"nombre":"A","ruta_raiz":"C:\\A","extensiones":["pas,dfm"],"exclusiones":[],' +
    '"tamano_max_mb":2,"generar_embeddings":true,"vigilar":false}'), LErrores);
  Assert.IsTrue(LImportados[0].Error.Contains('comas'), LImportados[0].Error);
end;

procedure TTestsTrabajosJson.UnTrabajoMalo_NoImpideLosDemas;
var
  LErrores: TArray<string>;
  LImportados: TArray<TTrabajoImportado>;
begin
  LImportados := JsonATrabajos(Documento(ElementoValido + ',' +
    '{"nombre":"Malo","ruta_raiz":"C:\\Malo","extensiones":["pas"],"exclusiones":[],' +
    '"tamano_max_mb":0,"generar_embeddings":true,"vigilar":false}' + ',' +
    ElementoValido), LErrores);
  Assert.AreEqual(0, Integer(Length(LErrores)));
  Assert.AreEqual(3, Integer(Length(LImportados)));
  Assert.AreEqual('', LImportados[0].Error);
  Assert.AreEqual('Malo', LImportados[1].Nombre);
  Assert.IsTrue(LImportados[1].Error <> '');
  Assert.AreEqual('', LImportados[2].Error);
end;

procedure TTestsTrabajosJson.CaracteresEspecialesSobreviven;
var
  LOrigen: TArray<TTrabajo>;
  LErrores: TArray<string>;
  LImportados: TArray<TTrabajoImportado>;
begin
  // Barras invertidas de Windows, comillas, barras normales y acentos en el nombre y la ruta.
  LOrigen := [Trabajo('Año "2026" \ prueba', 'C:\Users\José\Mis Documentos\proyecto/src')];
  LImportados := JsonATrabajos(TrabajosAJson(LOrigen), LErrores);
  Assert.AreEqual(0, Integer(Length(LErrores)));
  Assert.AreEqual('Año "2026" \ prueba', LImportados[0].Nombre);
  Assert.AreEqual('C:\Users\José\Mis Documentos\proyecto/src', LImportados[0].RutaRaiz);
end;

{ TTestsImportacionJson }

procedure TTestsImportacionJson.Preparar;
begin
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), ':memory:');
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-json-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  FConexion := TFabricaConexiones.CrearConexion(TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(FConexion);
end;

procedure TTestsImportacionJson.Limpiar;
begin
  FreeAndNil(FConexion);
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsImportacionJson.Contar: Integer;
begin
  Result := Integer(Length(TRepositorioTrabajos.Listar(FConexion)));
end;

procedure TTestsImportacionJson.CrearCarpeta(const ARuta: string);
begin
  TDirectory.CreateDirectory(ARuta);
end;

procedure TTestsImportacionJson.ExportarImportarRecreaUnTrabajoBorrado;
var
  LCarpeta: string;
  LInforme: TInformeImportacion;
  LTrabajos: TArray<TTrabajo>;
  LId: Integer;
  LJson: string;
begin
  LCarpeta := TPath.Combine(FRaiz, 'uno');
  CrearCarpeta(LCarpeta);
  LId := TRepositorioTrabajos.Crear(FConexion, 'Uno', LCarpeta, ['pas', 'dfm'], ['__history'], 3 * Megabyte, False, True);
  LJson := TrabajosAJson(TRepositorioTrabajos.Listar(FConexion));

  TRepositorioTrabajos.Eliminar(FConexion, LId);
  Assert.AreEqual(0, Contar, 'borrado');

  LInforme := ImportarTrabajosJson(FConexion, LJson);
  Assert.AreEqual('', LInforme.ErrorGeneral);
  Assert.AreEqual(1, Integer(Length(LInforme.Importados)));
  Assert.AreEqual(0, Integer(Length(LInforme.Omitidos)));

  LTrabajos := TRepositorioTrabajos.Listar(FConexion);
  Assert.AreEqual(1, Integer(Length(LTrabajos)));
  Assert.AreEqual('Uno', LTrabajos[0].Nombre);
  Assert.AreEqual(LCarpeta, LTrabajos[0].RutaRaiz);
  Assert.AreEqual(2, Integer(Length(LTrabajos[0].Extensiones)));
  Assert.AreEqual('__history', LTrabajos[0].Exclusiones[0]);
  Assert.AreEqual(Int64(3 * Megabyte), LTrabajos[0].TamanoMax);
  Assert.IsFalse(LTrabajos[0].GenerarEmbeddings);
  Assert.IsTrue(LTrabajos[0].Vigilar);
end;

procedure TTestsImportacionJson.NombreDuplicadoSeOmiteSinDistinguirMayusculas;
var
  LInforme: TInformeImportacion;
begin
  CrearCarpeta(TPath.Combine(FRaiz, 'a'));
  TRepositorioTrabajos.Crear(FConexion, 'Proyecto', TPath.Combine(FRaiz, 'a'), ['pas'], [], Megabyte, True, False);

  LInforme := ImportarTrabajosJson(FConexion, Documento(
    '{"nombre":"PROYECTO","ruta_raiz":"' + StringReplace(TPath.Combine(FRaiz, 'b'), '\', '\\', [rfReplaceAll]) +
    '","extensiones":["pas"],"exclusiones":[],"tamano_max_mb":1,"generar_embeddings":true,"vigilar":false}'));
  Assert.AreEqual(0, Integer(Length(LInforme.Importados)));
  Assert.AreEqual(1, Integer(Length(LInforme.Omitidos)));
  Assert.IsTrue(LInforme.Omitidos[0].Motivo.Contains('ya existe'), LInforme.Omitidos[0].Motivo);
  Assert.AreEqual(1, Contar);
end;

procedure TTestsImportacionJson.CarpetaInexistenteSeOmite;
var
  LInforme: TInformeImportacion;
begin
  LInforme := ImportarTrabajosJson(FConexion, Documento(
    '{"nombre":"Fantasma","ruta_raiz":"C:\\no\\existe\\en\\este\\equipo\\xyz",' +
    '"extensiones":["pas"],"exclusiones":[],"tamano_max_mb":1,"generar_embeddings":true,"vigilar":false}'));
  Assert.AreEqual(0, Integer(Length(LInforme.Importados)));
  Assert.AreEqual(1, Integer(Length(LInforme.Omitidos)));
  Assert.IsTrue(LInforme.Omitidos[0].Motivo.Contains('no existe'), LInforme.Omitidos[0].Motivo);
  Assert.AreEqual(0, Contar);
end;

procedure TTestsImportacionJson.RaizSolapadaSeOmite;
var
  LInforme: TInformeImportacion;
  LExistente: string;
begin
  LExistente := TPath.Combine(FRaiz, 'grande');
  CrearCarpeta(TPath.Combine(LExistente, 'sub'));
  TRepositorioTrabajos.Crear(FConexion, 'Grande', LExistente, ['pas'], [], Megabyte, True, False);

  // La carpeta de dentro del trabajo existente se solapa con él.
  LInforme := ImportarTrabajosJson(FConexion, Documento(
    '{"nombre":"Dentro","ruta_raiz":"' + StringReplace(TPath.Combine(LExistente, 'sub'), '\', '\\', [rfReplaceAll]) +
    '","extensiones":["pas"],"exclusiones":[],"tamano_max_mb":1,"generar_embeddings":true,"vigilar":false}'));
  Assert.AreEqual(1, Integer(Length(LInforme.Omitidos)));
  Assert.IsTrue(LInforme.Omitidos[0].Motivo.Contains('solapa'), LInforme.Omitidos[0].Motivo);
  Assert.AreEqual(1, Contar);
end;

procedure TTestsImportacionJson.ImportacionParcialCreaLosBuenos;
var
  LInforme: TInformeImportacion;
  LBuena1, LBuena2: string;
begin
  LBuena1 := TPath.Combine(FRaiz, 'buena1');
  LBuena2 := TPath.Combine(FRaiz, 'buena2');
  CrearCarpeta(LBuena1);
  CrearCarpeta(LBuena2);
  LInforme := ImportarTrabajosJson(FConexion, Documento(
    '{"nombre":"Buena 1","ruta_raiz":"' + StringReplace(LBuena1, '\', '\\', [rfReplaceAll]) +
    '","extensiones":["pas"],"exclusiones":[],"tamano_max_mb":1,"generar_embeddings":true,"vigilar":false},' +
    '{"nombre":"Mala","ruta_raiz":"' + StringReplace(LBuena1, '\', '\\', [rfReplaceAll]) +
    '","extensiones":["pas"],"exclusiones":[],"tamano_max_mb":5000,"generar_embeddings":true,"vigilar":false},' +
    '{"nombre":"Buena 2","ruta_raiz":"' + StringReplace(LBuena2, '\', '\\', [rfReplaceAll]) +
    '","extensiones":["pas"],"exclusiones":[],"tamano_max_mb":1,"generar_embeddings":false,"vigilar":false}'));

  Assert.AreEqual('', LInforme.ErrorGeneral);
  Assert.AreEqual(2, Integer(Length(LInforme.Importados)));
  Assert.AreEqual(1, Integer(Length(LInforme.Omitidos)));
  Assert.AreEqual('Mala', LInforme.Omitidos[0].Nombre);
  Assert.AreEqual(2, Contar);
end;

procedure TTestsImportacionJson.JsonRotoNoCreaNada;
var
  LInforme: TInformeImportacion;
begin
  LInforme := ImportarTrabajosJson(FConexion, '{"formato":"miguguel-trabajos","version":1,"trabajos":[{');
  Assert.IsTrue(LInforme.ErrorGeneral <> '', 'debe haber un error general');
  Assert.AreEqual(0, Integer(Length(LInforme.Importados)));
  Assert.AreEqual(0, Integer(Length(LInforme.Omitidos)));
  Assert.AreEqual(0, Contar);
end;

procedure TTestsImportacionJson.NoIndexaNada;
var
  LCarpeta: string;
  LInforme: TInformeImportacion;
  LTrabajos: TArray<TTrabajo>;
begin
  LCarpeta := TPath.Combine(FRaiz, 'sin-indexar');
  CrearCarpeta(LCarpeta);
  LInforme := ImportarTrabajosJson(FConexion, Documento(
    '{"nombre":"Nuevo","ruta_raiz":"' + StringReplace(LCarpeta, '\', '\\', [rfReplaceAll]) +
    '","extensiones":["pas"],"exclusiones":[],"tamano_max_mb":1,"generar_embeddings":true,"vigilar":false}'));
  Assert.AreEqual(1, Integer(Length(LInforme.Importados)));
  LTrabajos := TRepositorioTrabajos.Listar(FConexion);
  Assert.AreEqual('inactivo', LTrabajos[0].Estado, 'se crea inactivo, sin indexar');
  Assert.AreEqual('', LTrabajos[0].FechaInicio);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsTrabajosJson);
  TDUnitX.RegisterTestFixture(TTestsImportacionJson);
end.
