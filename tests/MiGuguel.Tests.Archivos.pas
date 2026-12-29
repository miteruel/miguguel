// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Archivos;

interface

uses
  DUnitX.TestFramework,
  MiGuguel.Tests.BaseIndice;

type
  /// <summary>
  /// Las consultas sobre archivos indexados que antes llevaban los controladores web dentro: archivos de un trabajo, CSV, símbolos
  /// de un archivo y los resúmenes de unidades y carpetas.
  /// </summary>
  [TestFixture]
  TTestsArchivos = class(TBaseIndice)
  strict private
    FTrabajo: Integer;
    FUno: Integer;
  protected
    procedure Montar; override;
  public
    [Test] procedure ElFiltroDeRutaNoDistingueMayusculasNiTraeOtrosTipos;
    [Test] procedure PorIdsSoloDevuelveLosDeEseTrabajo;
    [Test] procedure UnCsvSeEncuentraPorIdYUnPasNo;
    [Test] procedure ListarCsvTraeSoloCsvYTsvConSuTrabajo;
    [Test] procedure LosSimbolosDeUnArchivoSalenEnOrden;
    [Test] procedure LosResumenesDeUnidadesYCarpetasSeLeen;
    [Test] procedure MarcarParaReanalizarVaciaLaFechaSoloDelCodigo;
    [Test] procedure ElHistorialRepetidoSeCuentaYSeBorra;
    [Test] procedure UnaSuscripcionSeAnadeUnaSolaVezYSeQuita;
    [Test] procedure ElArchivoDeUnErrorSeBuscaPorNombreYLaRutinaPorLinea;
  end;

implementation

uses
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.DatosLectura,
  MiGuguel.Busqueda.Lectura,
  MiGuguel.Datos.Archivos,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Resumenes,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Datos.Suscripciones;

procedure TTestsArchivos.Montar;
begin
  Escribir(TPath.Combine(Raiz, 'proyecto\Uno.pas'), 'unit Uno;' + sLineBreak + 'interface' + sLineBreak +
    'function Doble(A: Integer): Integer;' + sLineBreak + 'implementation' + sLineBreak +
    'function Doble(A: Integer): Integer;' + sLineBreak + 'begin' + sLineBreak + '  Result := A * 2;' + sLineBreak + 'end;' +
    sLineBreak + 'end.');
  Escribir(TPath.Combine(Raiz, 'proyecto\sub\DOS.pas'), 'unit Dos;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  Escribir(TPath.Combine(Raiz, 'proyecto\datos.csv'), 'a;b' + sLineBreak + '1;2');
  Escribir(TPath.Combine(Raiz, 'proyecto\otros.tsv'), 'a' + #9 + 'b' + sLineBreak + '1' + #9 + '2');
  FTrabajo := CrearEIndexar('archivos', TPath.Combine(Raiz, 'proyecto'), ['pas', 'csv', 'tsv']);
  FUno := Integer(TFabricaConexiones.Conexion.ExecSQLScalar('SELECT id FROM archivos WHERE nombre = ?', ['Uno.pas']));
end;

procedure TTestsArchivos.ElFiltroDeRutaNoDistingueMayusculasNiTraeOtrosTipos;
var
  LTodos, LDos: TArray<TArchivoRuta>;
begin
  LTodos := TRepositorioArchivos.PasDelTrabajo(FTrabajo, '', 10);
  Assert.AreEqual(2, Integer(Length(LTodos)), 'solo los .pas, no los CSV');
  LDos := TRepositorioArchivos.PasDelTrabajo(FTrabajo, 'dos', 10);
  Assert.AreEqual(1, Integer(Length(LDos)), 'DOS.pas se encuentra con «dos»');
  Assert.AreEqual(1, Integer(Length(TRepositorioArchivos.PasDelTrabajo(FTrabajo, '', 1))), 'el límite se respeta');
end;

procedure TTestsArchivos.PorIdsSoloDevuelveLosDeEseTrabajo;
var
  LArchivos: TArray<TArchivoRuta>;
begin
  LArchivos := TRepositorioArchivos.PorIds(FTrabajo, [FUno]);
  Assert.AreEqual(1, Integer(Length(LArchivos)));
  Assert.AreEqual(FUno, LArchivos[0].Id);
  Assert.AreEqual(0, Integer(Length(TRepositorioArchivos.PorIds(FTrabajo + 99, [FUno]))), 'con otro trabajo no sale');
  Assert.AreEqual(0, Integer(Length(TRepositorioArchivos.PorIds(FTrabajo, nil))), 'sin ids, nada');
end;

procedure TTestsArchivos.UnCsvSeEncuentraPorIdYUnPasNo;
var
  LRuta: string;
  LCsv: TArray<TArchivoCsv>;
begin
  Assert.IsFalse(TRepositorioArchivos.RutaDeCsv(FUno, LRuta), 'un .pas no es CSV');
  Assert.AreEqual('', LRuta);
  LCsv := TRepositorioArchivos.ListarCsv(10);
  Assert.IsTrue(TRepositorioArchivos.RutaDeCsv(LCsv[0].Id, LRuta));
  Assert.IsTrue(EndsText('.csv', LRuta) or EndsText('.tsv', LRuta));
end;

procedure TTestsArchivos.ListarCsvTraeSoloCsvYTsvConSuTrabajo;
var
  LCsv: TArray<TArchivoCsv>;
begin
  LCsv := TRepositorioArchivos.ListarCsv(10);
  Assert.AreEqual(2, Integer(Length(LCsv)), 'un CSV y un TSV');
  Assert.AreEqual('archivos', LCsv[0].Trabajo);
  Assert.IsTrue(LCsv[0].Ruta < LCsv[1].Ruta, 'por ruta dentro del trabajo');
  Assert.AreEqual(1, Integer(Length(TRepositorioArchivos.ListarCsv(1))), 'el límite se respeta');
end;

procedure TTestsArchivos.LosSimbolosDeUnArchivoSalenEnOrden;
var
  LSimbolos: TArray<TSimboloArchivo>;
  I: Integer;
begin
  LSimbolos := TLectura.SimbolosDeArchivo(FUno);
  Assert.IsTrue(Length(LSimbolos) >= 2, 'la unidad y la rutina');
  for I := 1 to Integer(Length(LSimbolos)) - 1 do
    Assert.IsTrue(LSimbolos[I].LineaInicio >= LSimbolos[I - 1].LineaInicio, 'por línea');
  Assert.AreEqual(0, Integer(Length(TLectura.SimbolosDeArchivo(FUno + 1000))), 'un id que no existe no tiene símbolos');
end;

procedure TTestsArchivos.LosResumenesDeUnidadesYCarpetasSeLeen;
var
  LUnidades: TArray<TUnidadConResumen>;
  LCarpetas: TArray<TUltraresumenCarpeta>;
  LRaiz: TUltraresumenCarpeta;
  LCarpetaRaiz: Integer;
begin
  Assert.IsFalse(TRepositorioResumenes.DeLaRaiz(FTrabajo, LRaiz), 'sin ultraresumen todavía');
  Assert.AreEqual(0, Integer(Length(TRepositorioResumenes.TrabajosConResumenes)), 'ningún trabajo con resúmenes todavía');
  TFabricaConexiones.Conexion.ExecSQL('INSERT INTO resumenes (archivo_id, modelo, texto, hash, fecha) VALUES (?, ?, ?, ?, ?)',
    [FUno, 'prueba', 'Duplica un número.', 'h', '2026-11-15']);
  // Con uno basta, y un trabajo con la opción marcada pero sin resúmenes no sale.
  TRepositorioTrabajos.Crear(TFabricaConexiones.Conexion, 'sin resúmenes', ExtractFilePath(ParamStr(0)), ['pas'], [], 1024);
  Assert.AreEqual(1, Integer(Length(TRepositorioResumenes.TrabajosConResumenes)));
  Assert.AreEqual(FTrabajo, TRepositorioResumenes.TrabajosConResumenes[0]);
  LUnidades := TRepositorioResumenes.DeLasUnidades(FTrabajo);
  Assert.AreEqual(1, Integer(Length(LUnidades)), 'solo las unidades con resumen');
  Assert.AreEqual('Uno.pas', LUnidades[0].Nombre);
  Assert.AreEqual('Duplica un número.', LUnidades[0].Texto);

  LCarpetaRaiz := Integer(TFabricaConexiones.Conexion.ExecSQLScalar(
    'SELECT id FROM carpetas WHERE trabajo_id = ? AND carpeta_padre_id IS NULL', [FTrabajo]));
  TFabricaConexiones.Conexion.ExecSQL(
    'INSERT INTO resumenes_carpetas (carpeta_id, trabajo_id, modelo, texto, entradas_hash, fecha) VALUES (?, ?, ?, ?, ?, ?)',
    [LCarpetaRaiz, FTrabajo, 'prueba', 'Proyecto de ejemplo.', 'h', '2026-11-15 10:00:00']);
  Assert.IsTrue(TRepositorioResumenes.DeLaRaiz(FTrabajo, LRaiz));
  Assert.AreEqual('Proyecto de ejemplo.', LRaiz.Texto);
  Assert.AreEqual('prueba', LRaiz.Modelo);
  LCarpetas := TRepositorioResumenes.DeLasCarpetas(FTrabajo);
  Assert.IsTrue(Length(LCarpetas) >= 2, 'la raíz y su subcarpeta');
  Assert.AreEqual('Proyecto de ejemplo.', LCarpetas[0].Texto, 'ordenadas por ruta: la raíz primero');
  Assert.AreEqual('', LCarpetas[High(LCarpetas)].Texto, 'las demás, sin texto');
end;

procedure TTestsArchivos.MarcarParaReanalizarVaciaLaFechaSoloDelCodigo;
var
  LMarcados, LCsvSinTocar: Integer;
begin
  LMarcados := TRepositorioArchivos.MarcarCodigoParaReanalizar(FTrabajo);
  Assert.AreEqual(2, LMarcados, 'los dos .pas; los CSV y TSV no son código');
  Assert.AreEqual(2, Integer(TFabricaConexiones.Conexion.ExecSQLScalar(
    'SELECT COUNT(*) FROM archivos WHERE trabajo_id = ? AND fecha_modificacion = ''''', [FTrabajo])), 'fecha vacía en los marcados');
  LCsvSinTocar := Integer(TFabricaConexiones.Conexion.ExecSQLScalar(
    'SELECT COUNT(*) FROM archivos WHERE trabajo_id = ? AND LOWER(extension) IN (''csv'', ''tsv'') AND fecha_modificacion <> ''''',
    [FTrabajo]));
  Assert.AreEqual(2, LCsvSinTocar, 'los CSV y TSV conservan su fecha');
  Assert.AreEqual(0, TRepositorioArchivos.MarcarCodigoParaReanalizar(FTrabajo + 99), 'otro trabajo: ninguno');
end;

procedure TTestsArchivos.ElHistorialRepetidoSeCuentaYSeBorra;
var
  LCarpeta: Integer;
begin
  LCarpeta := Integer(TFabricaConexiones.Conexion.ExecSQLScalar(
    'SELECT id FROM carpetas WHERE trabajo_id = ? AND carpeta_padre_id IS NULL', [FTrabajo]));
  // Tres versiones: A, B y otra vez A. La primera A queda repetida por la última; B y la última A se conservan.
  TFabricaConexiones.Conexion.ExecSQL(
    'INSERT INTO resumenes_carpetas_historial (carpeta_id, trabajo_id, texto, cambio, modelo, fecha) VALUES (?, ?, ?, ?, ?, ?)',
    [LCarpeta, FTrabajo, 'A', 'c1', 'prueba', '2026-11-01']);
  TFabricaConexiones.Conexion.ExecSQL(
    'INSERT INTO resumenes_carpetas_historial (carpeta_id, trabajo_id, texto, cambio, modelo, fecha) VALUES (?, ?, ?, ?, ?, ?)',
    [LCarpeta, FTrabajo, 'B', 'c2', 'prueba', '2026-11-02']);
  TFabricaConexiones.Conexion.ExecSQL(
    'INSERT INTO resumenes_carpetas_historial (carpeta_id, trabajo_id, texto, cambio, modelo, fecha) VALUES (?, ?, ?, ?, ?, ?)',
    [LCarpeta, FTrabajo, 'A', 'c3', 'prueba', '2026-11-03']);
  Assert.AreEqual(1, TRepositorioResumenes.ContarHistorialRepetido(FTrabajo), 'solo la primera A está repetida');
  Assert.AreEqual(1, TRepositorioResumenes.BorrarHistorialRepetido(FTrabajo));
  Assert.AreEqual(0, TRepositorioResumenes.ContarHistorialRepetido(FTrabajo), 'ya no queda nada repetido');
  Assert.AreEqual(2, Integer(TFabricaConexiones.Conexion.ExecSQLScalar(
    'SELECT COUNT(*) FROM resumenes_carpetas_historial WHERE trabajo_id = ?', [FTrabajo])), 'quedan B y la última A');
end;

procedure TTestsArchivos.ElArchivoDeUnErrorSeBuscaPorNombreYLaRutinaPorLinea;
var
  LId: Integer;
  LRuta: string;
begin
  Assert.IsTrue(TLectura.ArchivoPorNombre('UNO.PAS', '', LId, LRuta), 'sin distinguir mayúsculas');
  Assert.AreEqual(FUno, LId);
  Assert.IsTrue(EndsText('Uno.pas', LRuta), 'la ruta del índice');
  Assert.IsFalse(TLectura.ArchivoPorNombre('NoExiste.pas', 'C:\traza\NoExiste.pas', LId, LRuta));
  Assert.AreEqual(0, LId);
  // La rutina Doble ocupa las líneas de su implementación; una línea fuera de rutinas no da ninguna.
  Assert.AreEqual('Doble', TLectura.RutinaEnLinea(FUno, 6), 'dentro de Doble');
  Assert.AreEqual('', TLectura.RutinaEnLinea(FUno, 1), 'la cabecera de la unidad no es una rutina');
end;
procedure TTestsArchivos.UnaSuscripcionSeAnadeUnaSolaVezYSeQuita;
var
  LCarpeta: Integer;
begin
  LCarpeta := Integer(TFabricaConexiones.Conexion.ExecSQLScalar(
    'SELECT id FROM carpetas WHERE trabajo_id = ? AND carpeta_padre_id IS NULL', [FTrabajo]));
  TSuscripcionesCarpeta.Suscribir('claude-prueba', LCarpeta);
  TSuscripcionesCarpeta.Suscribir('claude-prueba', LCarpeta);
  Assert.AreEqual(1, Integer(Length(TDatosLectura.Suscriptores(LCarpeta))), 'suscribirse dos veces no duplica');
  Assert.AreEqual('claude-prueba', TDatosLectura.Suscriptores(LCarpeta)[0][0]);
  TSuscripcionesCarpeta.Desuscribir('otra-sesion', LCarpeta);
  Assert.AreEqual(1, Integer(Length(TDatosLectura.Suscriptores(LCarpeta))), 'quitar a otra sesión no afecta');
  TSuscripcionesCarpeta.Desuscribir('claude-prueba', LCarpeta);
  Assert.AreEqual(0, Integer(Length(TDatosLectura.Suscriptores(LCarpeta))));
end;
initialization
  TDUnitX.RegisterTestFixture(TTestsArchivos);

end.