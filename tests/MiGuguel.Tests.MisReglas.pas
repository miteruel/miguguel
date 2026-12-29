// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.MisReglas;

interface

uses
  DUnitX.TestFramework,
  MiGuguel.Nucleo.MisReglas;

type
  /// <summary>Las reglas de /mis-reglas: su forma, su almacén y qué archivos y encargos las cumplen.</summary>
  [TestFixture]
  TTestsMisReglas = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FTrabajoId: Integer;
    /// <summary>Un archivo del índice, con ALineas de rutina si no es 0. Devuelve el id.</summary>
    function Archivo(const ARuta, AModificado, AUsa, ANombra: string; ALineas: Integer = 0): Integer;
    /// <summary>Los nombres de los archivos que cumplen las condiciones, separados por comas.</summary>
    function Cumplen(const ACondiciones: string; const ADesde: string = ''; const ATrabajo: string = ''): string;
    function Encargo(const ARespuesta: string; const ARutas: TArray<string>): Integer;
    function Guardar(const ANombre, ADefinicion: string): Integer;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure LasPlantillasValenYVuelvenIguales;
    [Test]
    [TestCase('Rota', '{|No se entiende', '|')]
    [TestCase('Sin condiciones', '{"sobre":"codigo","condiciones":[]}|ninguna condición', '|')]
    [TestCase('Sobre otra cosa', '{"sobre":"todo","condiciones":[{"tipo":"ruta","valor":"a"}]}|No se entiende', '|')]
    [TestCase('Mezclada', '{"sobre":"codigo","condiciones":[{"tipo":"tokens","valor":"1"}]}|No se entiende', '|')]
    [TestCase('Sin dato', '{"sobre":"codigo","condiciones":[{"tipo":"ruta","valor":" "}]}|falta el dato', '|')]
    [TestCase('Numero malo', '{"sobre":"codigo","condiciones":[{"tipo":"rutina","valor":"1; DROP"}]}|número entero', '|')]
    [TestCase('Asterisco en medio', '{"sobre":"codigo","condiciones":[{"tipo":"usa","valor":"a*b"}]}|asterisco', '|')]
    [TestCase('Solo asterisco', '{"sobre":"codigo","condiciones":[{"tipo":"usa","valor":"*"}]}|asterisco', '|')]
    procedure LoQueNoValeSeRechazaConSuMotivo(const ADefinicion, AMotivo: string);
    [Test] procedure CadaCondicionDeCodigoYSuContraria;
    [Test] procedure LaRutaCuentaDesdeElTrabajoYSinVendor;
    [Test] procedure UnTrabajoOcultoNoSeMira;
    [Test] procedure UnEncargoSeMiraPorArchivosRutaYTrabajo;
    [Test] procedure SinDatosDeTokensNoSeAfirmaNada;
    [Test] procedure UnEncargoQueCumpleUnaReglaSaleEnAtencionAunqueNoPidaNada;
    [Test] procedure AtencionSoloEnsenaLoCambiadoHacePocoYSinVer;
    [Test] procedure CambiarLaCondicionOlvidaLoVistoYElNombreNo;
    [Test] procedure DosPestanasNoSePisanNiSeRepiteElNombre;
    [Test] procedure UnaReglaApagadaNoAvisa;
    [Test] procedure LaMigracionDesdeLaV62CreaLaTabla;
  end;

implementation

uses
  System.DateUtils,
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Tokens,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Encargos,
  MiGuguel.Datos.EncargoTokens,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.MisReglas,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Busqueda.Atencion,
  MiGuguel.Busqueda.MisReglas;

const
  RutaDllRelativa = '..\sqlite3.dll';
  Antiguo = '2020-01-01 10:00:00.000';

function HaceMinutos(AMinutos: Integer): string;
begin
  Result := FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', IncMinute(Now, -AMinutos));
end;

function ReglaDe(const ADefinicion: string): TReglaPersona;
var
  LError: string;
begin
  Assert.IsTrue(TReglasPersona.Leer(ADefinicion, Result, LError), LError);
end;

procedure TTestsMisReglas.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-reglas-' + TGUID.NewGuid.ToString);
  // «src» también está por encima del trabajo: no debe contar.
  FRaiz := TPath.Combine(FCarpeta, 'src\proyecto');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
  FTrabajoId := TRepositorioTrabajos.Crear(TFabricaConexiones.Conexion, 'uno', FRaiz, ['pas'], [], 1024 * 1024);
  TFabricaConexiones.Conexion.ExecSQL('INSERT INTO carpetas (id, trabajo_id, ruta, ruta_minusculas, nombre) VALUES (1, ?, ?, ?, ''uno'')',
    [FTrabajoId, FRaiz, FRaiz.ToLower]);
end;

procedure TTestsMisReglas.Limpiar;
begin
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsMisReglas.Archivo(const ARuta, AModificado, AUsa, ANombra: string; ALineas: Integer): Integer;
var
  LRuta: string;
begin
  LRuta := FRaiz + '\' + ARuta;
  TFabricaConexiones.Conexion.ExecSQL('INSERT INTO archivos (trabajo_id, carpeta_id, ruta, ruta_minusculas, nombre, extension, ' +
    'tamano, fecha_modificacion) VALUES (?, 1, ?, ?, ?, ''pas'', 1, ?)', [FTrabajoId, LRuta, LRuta.ToLower, ExtractFileName(LRuta),
    AModificado]);
  Result := Integer(TFabricaConexiones.Conexion.ExecSQLScalar('SELECT last_insert_rowid()'));
  TFabricaConexiones.Conexion.ExecSQL('INSERT INTO dependencias (archivo_id, unidad, nombre, seccion) VALUES (?, ?, ?, ''interface'')',
    [Result, AUsa.ToLower, AUsa]);
  TFabricaConexiones.Conexion.ExecSQL('INSERT INTO referencias (archivo_id, nombre, linea) VALUES (?, ?, 1)', [Result, ANombra.ToLower]);
  if ALineas > 0 then
    TFabricaConexiones.Conexion.ExecSQL('INSERT INTO simbolos (archivo_id, nombre, nombre_minusculas, tipo, linea_inicio, linea_fin) ' +
      'VALUES (?, ''Hacer'', ''hacer'', ''procedure'', 1, ?)', [Result, ALineas]);
end;

function TTestsMisReglas.Cumplen(const ACondiciones, ADesde, ATrabajo: string): string;
var
  LArchivo: TArchivoDeRegla;
  LTotal, LVistos: Integer;
begin
  Result := '';
  LVistos := 0;
  for LArchivo in TAlmacenMisReglas.Archivos(ReglaDe('{"sobre":"codigo","trabajo":"' + ATrabajo + '","condiciones":[' + ACondiciones +
    ']}'), ADesde, 100, LTotal) do
  begin
    if Result <> '' then
      Result := Result + ',';
    Result := Result + ChangeFileExt(ExtractFileName(LArchivo.Ruta), '');
    Inc(LVistos);
  end;
  Assert.AreEqual(LTotal, LVistos);
end;

function TTestsMisReglas.Encargo(const ARespuesta: string; const ARutas: TArray<string>): Integer;
var
  LEncargo: TEncargo;
  LArchivos: TArray<TArchivoEncargo>;
  LArchivo: TArchivoEncargo;
  LRuta: string;
begin
  LEncargo := Default(TEncargo);
  LEncargo.Sesion := 's';
  LEncargo.PeticionId := 'p';
  LEncargo.Peticion := 'Haz algo';
  LEncargo.Trabajos := 'uno'#10'dos';
  Result := TEncargos.Abrir(LEncargo, [], 0);
  LArchivos := nil;
  for LRuta in ARutas do
  begin
    LArchivo := Default(TArchivoEncargo);
    LArchivo.Trabajo := 'uno';
    LArchivo.Ruta := FRaiz + '\' + LRuta;
    LArchivo.Cambio := 'modificado';
    LArchivos := LArchivos + [LArchivo];
  end;
  TEncargos.Cerrar(Result, TEncargos.Cerrado, ARespuesta, '', LArchivos, []);
end;

function TTestsMisReglas.Guardar(const ANombre, ADefinicion: string): Integer;
var
  LRegla: TReglaGuardada;
  LError: string;
begin
  LRegla := Default(TReglaGuardada);
  LRegla.Nombre := ANombre;
  LRegla.Definicion := ADefinicion;
  LRegla.Activa := True;
  Assert.IsTrue(TAlmacenMisReglas.Guardar(LRegla, LError), LError);
  Result := LRegla.Id;
end;

procedure TTestsMisReglas.LasPlantillasValenYVuelvenIguales;
var
  LPlantilla: TPlantillaRegla;
  LDefinicion, LClaves: string;
begin
  LClaves := ',';
  for LPlantilla in TReglasPersona.Plantillas do
  begin
    LDefinicion := TReglasPersona.Definicion(LPlantilla.Regla);
    Assert.AreEqual(LDefinicion, TReglasPersona.Definicion(ReglaDe(LDefinicion)), LPlantilla.Clave);
    Assert.DoesNotContain(LClaves, ',' + LPlantilla.Clave + ',', 'la clave va en la dirección: no se repite');
    LClaves := LClaves + LPlantilla.Clave + ',';
  end;
  Assert.AreEqual('Avisa si un archivo Pascal de «uno» cumple todo esto: no usa la unidad «a.*»; tiene una rutina de más de 5 líneas.',
    TReglasPersona.Describir(ReglaDe('{"sobre":"codigo","trabajo":"uno","condiciones":[{"tipo":"usa","valor":"a.*","no":true},' +
    '{"tipo":"rutina","valor":"5"}]}')));
end;

procedure TTestsMisReglas.LoQueNoValeSeRechazaConSuMotivo(const ADefinicion, AMotivo: string);
var
  LRegla: TReglaPersona;
  LError: string;
begin
  Assert.IsFalse(TReglasPersona.Leer(ADefinicion, LRegla, LError));
  Assert.Contains(LError, AMotivo);
end;

procedure TTestsMisReglas.CadaCondicionDeCodigoYSuContraria;
begin
  Archivo('src\Web\Alfa.pas', HaceMinutos(1), 'FireDAC.Comp.Client', 'ShowMessage', 10);
  Archivo('src\Datos\Beta.pas', HaceMinutos(2), 'FireDAC', 'Otro', 11);
  Assert.AreEqual('Alfa', Cumplen('{"tipo":"ruta","valor":"SRC/web"}'));
  Assert.AreEqual('Beta', Cumplen('{"tipo":"ruta","valor":"src\\web","no":true}'));
  Assert.AreEqual('Alfa', Cumplen('{"tipo":"usa","valor":"firedac.*"}'));
  Assert.AreEqual('Beta', Cumplen('{"tipo":"usa","valor":"FireDAC"}'), 'sin asterisco, el nombre entero');
  Assert.AreEqual('Alfa,Beta', Cumplen('{"tipo":"usa","valor":"FireDAC*"}'), 'el cambiado más tarde primero');
  Assert.AreEqual('Alfa', Cumplen('{"tipo":"nombra","valor":"showmessage"}'));
  Assert.AreEqual('', Cumplen('{"tipo":"nombra","valor":"show"}'), 'el identificador entero');
  Assert.AreEqual('Beta', Cumplen('{"tipo":"rutina","valor":"10"}'));
  Assert.AreEqual('Alfa', Cumplen('{"tipo":"rutina","valor":"10","no":true}'));
  Assert.AreEqual('', Cumplen('{"tipo":"ruta","valor":"web"},{"tipo":"rutina","valor":"10"}'), 'se cumplen todas o nada');
  Assert.AreEqual('Alfa', Cumplen('{"tipo":"usa","valor":"FireDAC*"},{"tipo":"nombra","valor":"Otro","no":true}', '', 'UNO'));
  Assert.AreEqual('', Cumplen('{"tipo":"usa","valor":"FireDAC*"}', '', 'dos'));
end;

procedure TTestsMisReglas.LaRutaCuentaDesdeElTrabajoYSinVendor;
begin
  Archivo('Raiz.pas', HaceMinutos(1), 'A', 'B');
  Archivo('vendor\Ajeno.pas', HaceMinutos(1), 'A', 'B');
  Assert.AreEqual('', Cumplen('{"tipo":"ruta","valor":"src"}'));
  Assert.AreEqual('Raiz', Cumplen('{"tipo":"ruta","valor":"\\raiz"}'));
  Assert.AreEqual('Raiz', Cumplen('{"tipo":"usa","valor":"A"}'));
end;

procedure TTestsMisReglas.UnTrabajoOcultoNoSeMira;
begin
  Archivo('Raiz.pas', HaceMinutos(1), 'A', 'B');
  TFabricaConexiones.Conexion.ExecSQL('UPDATE trabajos SET visible = 0');
  Assert.AreEqual('', Cumplen('{"tipo":"usa","valor":"A"}'));
end;

procedure TTestsMisReglas.UnEncargoSeMiraPorArchivosRutaYTrabajo;
var
  LEncargo: TEncargo;

  function Cumple(const ACondicion: string; const ATrabajo: string = ''; AFallando: Boolean = False): Boolean;
  begin
    Result := TMisReglas.Cumple(ReglaDe('{"sobre":"encargos","trabajo":"' + ATrabajo + '","condiciones":[' + ACondicion + ']}'),
      LEncargo, AFallando);
  end;

begin
  Assert.IsTrue(TEncargos.Obtener(Encargo('Hecho.', ['src\Web\Alfa.pas', 'Beta.pas']), LEncargo));
  Assert.IsTrue(Cumple('{"tipo":"archivos","valor":"1"}'));
  Assert.IsFalse(Cumple('{"tipo":"archivos","valor":"2"}'));
  Assert.IsTrue(Cumple('{"tipo":"archivos","valor":"2","no":true}'));
  Assert.IsTrue(Cumple('{"tipo":"toco","valor":"SRC/WEB"}'));
  Assert.IsFalse(Cumple('{"tipo":"toco","valor":"src\\web","no":true}'));
  Assert.IsTrue(Cumple('{"tipo":"archivos","valor":"1"}', 'DOS'));
  Assert.IsFalse(Cumple('{"tipo":"archivos","valor":"1"}', 'tres'));
  Assert.IsTrue(Cumple('{"tipo":"fallo"}', '', True));
  Assert.IsFalse(Cumple('{"tipo":"fallo"}'));
end;

procedure TTestsMisReglas.SinDatosDeTokensNoSeAfirmaNada;
var
  LEncargo: TEncargo;
  LTokens: TTokensModelo;
  LMas, LNoMas: TReglaPersona;
begin
  Assert.IsTrue(TEncargos.Obtener(Encargo('Hecho.', []), LEncargo));
  LMas := ReglaDe('{"sobre":"encargos","condiciones":[{"tipo":"tokens","valor":"3"}]}');
  LNoMas := ReglaDe('{"sobre":"encargos","condiciones":[{"tipo":"tokens","valor":"3","no":true}]}');
  Assert.IsFalse(TMisReglas.Cumple(LMas, LEncargo, False));
  Assert.IsFalse(TMisReglas.Cumple(LNoMas, LEncargo, False));
  LTokens := Default(TTokensModelo);
  LTokens.Modelo := 'm';
  LTokens.Lectura := 3000000;
  TEncargoTokens.Guardar(LEncargo.Id, 'p', [LTokens]);
  Assert.IsTrue(TMisReglas.Cumple(LNoMas, LEncargo, False), 'justo tres millones no es más');
  LTokens.Salida := 1;
  TEncargoTokens.Guardar(LEncargo.Id, 'p', [LTokens]);
  Assert.IsTrue(TMisReglas.Cumple(LMas, LEncargo, False));
end;

procedure TTestsMisReglas.UnEncargoQueCumpleUnaReglaSaleEnAtencionAunqueNoPidaNada;
var
  LEncargos: TArray<TEncargoAtencion>;
  LId: Integer;
  LEncargo: TEncargo;
begin
  LId := Encargo('Hecho.', []);
  Assert.AreEqual(0, Integer(Length(TAtencion.Encargos)));
  Guardar('Pocos', '{"sobre":"encargos","condiciones":[{"tipo":"archivos","valor":"5","no":true}]}');
  LEncargos := TAtencion.Encargos;
  Assert.AreEqual(1, Integer(Length(LEncargos)));
  Assert.AreEqual('Pocos', LEncargos[0].Reglas[0]);
  Assert.IsTrue(TEncargos.Obtener(LId, LEncargo));
  TEncargos.Revisar(LId, LEncargo.Fin);
  Assert.AreEqual(0, Integer(Length(TAtencion.Encargos)), 'revisado, ya no avisa');
  Assert.AreEqual(1, Integer(Length(TAtencion.EncargosDeRegla(ReglaDe(
    '{"sobre":"encargos","condiciones":[{"tipo":"archivos","valor":"5","no":true}]}')))), 'pero la cumple igual');
end;

procedure TTestsMisReglas.AtencionSoloEnsenaLoCambiadoHacePocoYSinVer;
const
  Usa = '{"sobre":"codigo","condiciones":[{"tipo":"usa","valor":"A"}]}';
var
  LReglas: TArray<TReglaIncumplida>;
  LTotal, LId: Integer;
begin
  LId := Guardar('Usa A', Usa);
  Archivo('Viejo.pas', Antiguo, 'A', 'B');
  Assert.AreEqual(0, Integer(Length(TAtencion.ReglasDeCodigo)), 'lo que ya estaba así no pide nada hoy');
  TAlmacenMisReglas.Archivos(ReglaDe(Usa), '', 10, LTotal);
  Assert.AreEqual(1, LTotal, 'pero está en la lista de la regla');
  Archivo('Nuevo.pas', HaceMinutos(5), 'A', 'B');
  LReglas := TAtencion.ReglasDeCodigo;
  Assert.AreEqual(1, Integer(Length(LReglas)));
  Assert.AreEqual(1, LReglas[0].Total);
  TAlmacenMisReglas.DarPorVisto(LId, LReglas[0].Muestra[0].Modificado);
  Assert.AreEqual(0, Integer(Length(TAtencion.ReglasDeCodigo)));
  Archivo('Despues.pas', HaceMinutos(1), 'A', 'B');
  LReglas := TAtencion.ReglasDeCodigo;
  Assert.AreEqual(1, LReglas[0].Total, 'lo que cambia después vuelve a salir');
  TAlmacenMisReglas.DarPorVisto(LId, Antiguo);
  Assert.AreEqual(1, TAtencion.ReglasDeCodigo[0].Total, 'lo visto no retrocede');
end;

procedure TTestsMisReglas.CambiarLaCondicionOlvidaLoVistoYElNombreNo;
var
  LRegla: TReglaGuardada;
  LError: string;
begin
  Assert.IsTrue(TAlmacenMisReglas.Obtener(Guardar('R', '{"a":1}'), LRegla));
  TAlmacenMisReglas.DarPorVisto(LRegla.Id, Antiguo);
  LRegla.Nombre := 'Otro nombre';
  Assert.IsTrue(TAlmacenMisReglas.Guardar(LRegla, LError), LError);
  Assert.IsTrue(TAlmacenMisReglas.Obtener(LRegla.Id, LRegla));
  Assert.AreEqual(Antiguo, LRegla.Visto);
  LRegla.Definicion := '{"a":2}';
  Assert.IsTrue(TAlmacenMisReglas.Guardar(LRegla, LError), LError);
  Assert.IsTrue(TAlmacenMisReglas.Obtener(LRegla.Id, LRegla));
  Assert.AreEqual('', LRegla.Visto);
end;

procedure TTestsMisReglas.DosPestanasNoSePisanNiSeRepiteElNombre;
var
  LUna, LOtra: TReglaGuardada;
  LError: string;
begin
  Assert.IsTrue(TAlmacenMisReglas.Obtener(Guardar('Mía', '{}'), LUna));
  LOtra := LUna;
  Assert.IsTrue(TAlmacenMisReglas.Guardar(LUna, LError), LError);
  Assert.IsFalse(TAlmacenMisReglas.Guardar(LOtra, LError));
  Assert.Contains(LError, 'otra pestaña');
  LOtra := Default(TReglaGuardada);
  LOtra.Nombre := 'Mía';
  Assert.IsFalse(TAlmacenMisReglas.Guardar(LOtra, LError));
  Assert.Contains(LError, 'Ya hay otra');
  TAlmacenMisReglas.Borrar(LUna.Id);
  Assert.AreEqual(0, Integer(Length(TAlmacenMisReglas.Listar)));
end;

procedure TTestsMisReglas.UnaReglaApagadaNoAvisa;
var
  LRegla: TReglaGuardada;
  LError: string;
begin
  Archivo('Nuevo.pas', HaceMinutos(5), 'A', 'B');
  Assert.IsTrue(TAlmacenMisReglas.Obtener(Guardar('Usa A', '{"sobre":"codigo","condiciones":[{"tipo":"usa","valor":"A"}]}'), LRegla));
  Assert.AreEqual(1, Integer(Length(TAtencion.ReglasDeCodigo)));
  LRegla.Activa := False;
  Assert.IsTrue(TAlmacenMisReglas.Guardar(LRegla, LError), LError);
  Assert.AreEqual(0, Integer(Length(TAtencion.ReglasDeCodigo)));
end;

procedure TTestsMisReglas.LaMigracionDesdeLaV62CreaLaTabla;
begin
  TFabricaConexiones.Conexion.ExecSQL('DROP TABLE mis_reglas');
  TFabricaConexiones.Conexion.ExecSQL('PRAGMA user_version = 62');
  TMigraciones.Aplicar(TFabricaConexiones.Conexion);
  Assert.AreEqual(0, Integer(Length(TAlmacenMisReglas.Listar)));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsMisReglas);

end.
