// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Busqueda;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsParserConsulta = class
  public
    [Test] procedure PalabrasSimples;
    [Test] procedure FraseExactaExclusionYExtension;
    [Test] procedure OrCreaUnGrupo;
    [Test] procedure PrefijoConAsterisco;
    [Test] procedure FiltroConRutaEntreComillas;
    [Test] procedure FiltrosDeNombreYSimbolos;
    [Test] procedure SoloFiltrosDeNombreAbrenArchivos;
  end;

  [TestFixture]
  TTestsBuscador = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    procedure Escribir(const ARuta, AContenido: string);
    function Crear(const ANombre, ARuta: string): Integer;
    procedure Indexar(AId: Integer);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure ContenidoEncuentraSubpalabrasSinDistinguirMayusculas;
    [Test] procedure UnaLineaMuyLargaNoRompeLaBusqueda;
    [Test] procedure ExcluirTerminoYFiltroDeExtension;
    [Test] procedure ArchivosPorNombreExactoPrefijoYSubcadena;
    [Test] procedure CarpetasPorNombreYFiltroCarpeta;
    [Test] procedure AmbitoRaizLimitaLosResultados;
    [Test] procedure DentroNoIncluyeCarpetasConPrefijoParecido;
    [Test] procedure ResaltaLasCoincidenciasEscapandoHtml;
    [Test] procedure EntradaMaliciosaNoRompeLaConsulta;
    [Test] procedure RutaSeLeeDeLaBaseNoDelCliente;
    [Test] procedure LaLineaIndicaLaRutinaQueLaContiene;
    [Test] procedure UnTrabajoOcultoSoloSaleSiSeNombra;
    [Test] procedure SinLineaConTodasLasPalabrasSeRespaldaConOr;
    [Test] procedure LasPalabrasVaciasNoImpidenQueLaFraseEncuentre;
    [Test] procedure ElNombreDelArchivoSubeEnElRanking;
    [Test] procedure LaBusquedaLocalDevuelveElTrabajoVisible;
    [Test] procedure LaConexionDeLecturaNoEscribe;
    [Test] procedure ConElCerrojoTomadoLaLecturaUsaLaCompartida;
    [Test] procedure UnLectorNoEsperaNiFallaMientrasOtroEscribe;
    [Test] procedure LasSugerenciasNoEsperanAlQueEscribe;
    [Test] procedure ElEscapadoConvierteTambienElApostrofo;
    [Test] procedure VariosLotesIndexanTodosLosArchivos;
    [Test] procedure UnArchivoQueNoSeLeeNoDeshaceSuLote;
    [Test] procedure PreguntasDeCambiosConRutaNoAscii;
    [Test] procedure UnaCarpetaConMayusculaAcentuadaSeEncuentra;
    [Test] procedure LasNotasDeUnaRutaConTildeSeEncuentran;
    [Test] procedure LaV66ArreglaLasRutasConTildeGuardadas;
  end;

implementation

uses
  System.Classes,
  System.Diagnostics,
  System.IOUtils,
  System.SyncObjs,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Clics,
  MiGuguel.Busqueda.Federada,
  MiGuguel.Busqueda.FichaIde,
  MiGuguel.Busqueda.Lectura,
  MiGuguel.Busqueda.Revision,
  MiGuguel.Busqueda.Consulta,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Coordinacion,
  MiGuguel.Datos.Decisiones,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Notas,
  MiGuguel.Datos.Ramas,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor,
  MiGuguel.Web.Plantillas;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;

{ TTestsParserConsulta }

procedure TTestsParserConsulta.PalabrasSimples;
var
  LConsulta: TConsulta;
begin
  LConsulta := TParserConsulta.Analizar('cliente vip');
  Assert.AreEqual(2, Integer(Length(LConsulta.Positivos)), 'dos elementos AND');
  Assert.AreEqual('cliente', LConsulta.Positivos[0][0].Texto);
  Assert.AreEqual('vip', LConsulta.Positivos[1][0].Texto);
end;

procedure TTestsParserConsulta.FraseExactaExclusionYExtension;
var
  LConsulta: TConsulta;
begin
  // El caso de aceptación: "inherited Create" -test ext:pas
  LConsulta := TParserConsulta.Analizar('"inherited Create" -test ext:pas');
  Assert.AreEqual(1, Integer(Length(LConsulta.Positivos)));
  Assert.AreEqual('inherited Create', LConsulta.Positivos[0][0].Texto);
  Assert.AreEqual(Ord(ttFrase), Ord(LConsulta.Positivos[0][0].Tipo));
  Assert.AreEqual(1, Integer(Length(LConsulta.Negativos)));
  Assert.AreEqual('test', LConsulta.Negativos[0].Texto);
  Assert.AreEqual('pas', LConsulta.Ext);
end;

procedure TTestsParserConsulta.OrCreaUnGrupo;
var
  LConsulta: TConsulta;
begin
  LConsulta := TParserConsulta.Analizar('cliente OR pedido');
  Assert.AreEqual(1, Integer(Length(LConsulta.Positivos)), 'un solo elemento: el grupo OR');
  Assert.AreEqual(2, Integer(Length(LConsulta.Positivos[0])));
end;

procedure TTestsParserConsulta.PrefijoConAsterisco;
var
  LConsulta: TConsulta;
begin
  LConsulta := TParserConsulta.Analizar('clien*');
  Assert.AreEqual(Ord(ttPrefijo), Ord(LConsulta.Positivos[0][0].Tipo));
  Assert.AreEqual('clien', LConsulta.Positivos[0][0].Texto);
end;

procedure TTestsParserConsulta.FiltroConRutaEntreComillas;
var
  LConsulta: TConsulta;
begin
  LConsulta := TParserConsulta.Analizar('dentro:"C:\mis proyectos\tienda\src" raiz:tienda');
  Assert.AreEqual('C:\mis proyectos\tienda\src', LConsulta.Dentro);
  Assert.AreEqual('tienda', LConsulta.Raiz);
  Assert.AreEqual(0, Integer(Length(LConsulta.Positivos)), 'los filtros no son texto libre');
end;

procedure TTestsParserConsulta.FiltrosDeNombreYSimbolos;
var
  LConsulta: TConsulta;
begin
  LConsulta := TParserConsulta.Analizar('archivo:uCliente* carpeta:informes sym:Guardar tipo:procedure path:tienda');
  Assert.AreEqual('uCliente*', LConsulta.Archivo);
  Assert.AreEqual('informes', LConsulta.Carpeta);
  Assert.AreEqual('Guardar', LConsulta.Sym);
  Assert.AreEqual('procedure', LConsulta.Tipo);
  Assert.AreEqual('tienda', LConsulta.Path);
end;

procedure TTestsParserConsulta.SoloFiltrosDeNombreAbrenArchivos;
var
  LConsulta: TConsulta;
begin
  LConsulta := TParserConsulta.Analizar('archivo:uCliente*');
  Assert.IsTrue(LConsulta.SoloNombre, 'sin texto libre, solo filtros de nombre');
  LConsulta := TParserConsulta.Analizar('cliente archivo:uCliente*');
  Assert.IsFalse(LConsulta.SoloNombre);
end;

{ TTestsBuscador }

procedure TTestsBuscador.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-bus-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  // El motor y el buscador usan la conexión compartida: la base de la prueba es esa.
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsBuscador.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsBuscador.LaBusquedaLocalDevuelveElTrabajoVisible;
var
  LLocales: TArray<TArchivoFederado>;
  LId: Integer;
begin
  Escribir(TPath.Combine(FRaiz, 'uno\a.pas'), 'unit a; interface implementation procedure FederadaDato; end.');
  LId := Crear('uno', TPath.Combine(FRaiz, 'uno'));
  Indexar(LId);
  LLocales := TBusquedaFederada.Locales('FederadaDato');
  Assert.AreEqual(1, Integer(Length(LLocales)), 'el archivo del trabajo visible sale en la búsqueda local');
  Assert.AreEqual('uno', LLocales[0].Trabajo, 'con el nombre de su trabajo');
  Assert.AreEqual('a.pas', ExtractFileName(LLocales[0].Ruta));
end;

procedure TTestsBuscador.UnTrabajoOcultoSoloSaleSiSeNombra;
var
  LTotal: Integer;
  LResultados: TArray<TArchivoEncontrado>;
  LVisible, LOculto: Integer;
  LConsulta: TConsulta;
begin
  Escribir(TPath.Combine(FRaiz, 'uno\a.pas'), 'unit a; interface implementation procedure OcultoDato; end.');
  Escribir(TPath.Combine(FRaiz, 'dos\b.pas'), 'unit b; interface implementation procedure OcultoDato; end.');
  LVisible := Crear('uno', TPath.Combine(FRaiz, 'uno'));
  LOculto := Crear('dos', TPath.Combine(FRaiz, 'dos'));
  Indexar(LVisible);
  Indexar(LOculto);

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('OcultoDato'), 1, LTotal);
  Assert.AreEqual(2, LTotal, 'con los dos trabajos visibles');

  FConexion.ExecSQL('UPDATE trabajos SET visible = 0 WHERE id = ?', [LOculto]);

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('OcultoDato'), 1, LTotal);
  Assert.AreEqual(1, LTotal, 'el trabajo oculto no aparece');
  Assert.AreEqual('a.pas', LResultados[0].Nombre);
  Assert.IsFalse(TRepositorioTrabajos.Obtener(FConexion, LOculto).Visible, 'el repositorio lee visible = 0');

  // Nombrado por su raíz, sí: con raiz: en la consulta o con root (AplicarAmbito), en contenido y en nombres de archivo.
  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('OcultoDato raiz:dos'), 1, LTotal);
  Assert.AreEqual(1, LTotal, 'raiz: nombra el trabajo oculto');
  Assert.AreEqual('b.pas', LResultados[0].Nombre);
  LConsulta := TParserConsulta.Analizar('OcultoDato');
  LConsulta.AplicarAmbito('DOS', '');
  TBuscador.Contenido(LConsulta, 1, LTotal);
  Assert.AreEqual(1, LTotal, 'root también, sin distinguir mayúsculas');
  TBuscador.Archivos(TParserConsulta.Analizar('b raiz:dos'), 1, LTotal);
  Assert.AreEqual(1, LTotal, 'y en los nombres de archivo');
  TBuscador.Contenido(TParserConsulta.Analizar('OcultoDato raiz:uno'), 1, LTotal);
  Assert.AreEqual(1, LTotal, 'nombrar otro trabajo no trae el oculto');
end;

procedure TTestsBuscador.UnaLineaMuyLargaNoRompeLaBusqueda;
var
  LTotal: Integer;
  LResultados: TArray<TArchivoEncontrado>;
  LLargo: string;
begin
  // Una línea de 120 000 caracteres (un recurso incrustado, un JSON en una línea…). La columna texto de lineas_fts no
  // declara tipo y FireDAC la acotaba a 32767: la búsqueda fallaba con «Variable length column [texto] overflow».
  LLargo := 'const Incrustado = ''' + StringOfChar('x', 120000) + ''';';
  Escribir(TPath.Combine(FRaiz, 'uno\largo.pas'), 'unit largo;' + sLineBreak + 'interface' + sLineBreak +
    '// MarcaLarga' + sLineBreak + LLargo + ' // MarcaLarga' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  Indexar(Crear('uno', TPath.Combine(FRaiz, 'uno')));
  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('MarcaLarga'), 1, LTotal);
  Assert.AreEqual(1, LTotal);
  Assert.AreEqual(2, Integer(Length(LResultados[0].Lineas)), 'las dos líneas con la marca, también la larga');
end;

procedure TTestsBuscador.SinLineaConTodasLasPalabrasSeRespaldaConOr;
var
  LTotal: Integer;
  LResultados: TArray<TArchivoEncontrado>;
  LId: Integer;
begin
  // «Alfa» y «Beta» están en líneas distintas: con AND no sale nada, con OR salen los dos archivos.
  Escribir(TPath.Combine(FRaiz, 'uno\a.pas'), 'unit a;' + sLineBreak + 'procedure Alfa;' + sLineBreak + 'end.');
  Escribir(TPath.Combine(FRaiz, 'dos\b.pas'), 'unit b;' + sLineBreak + 'procedure Beta;' + sLineBreak + 'end.');
  LId := Crear('uno', TPath.Combine(FRaiz, 'uno'));
  Indexar(LId);
  LId := Crear('dos', TPath.Combine(FRaiz, 'dos'));
  Indexar(LId);

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('Alfa Beta'), 1, LTotal);
  Assert.AreEqual(2, LTotal, 'con OR salen los dos archivos');
  Assert.IsTrue(TBuscador.RespaldoOrUltimo, 'la página debe avisar de que se usó OR');

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('Alfa'), 1, LTotal);
  Assert.AreEqual(1, LTotal);
  Assert.IsFalse(TBuscador.RespaldoOrUltimo, 'una sola palabra no necesita OR');
end;

procedure TTestsBuscador.LasPalabrasVaciasNoImpidenQueLaFraseEncuentre;
var
  LTotal: Integer;
  LResultados: TArray<TArchivoEncontrado>;
  LId: Integer;
begin
  // «de» y «la» no están en la línea: sin filtrarlas, el AND no encontraría nada y se usaría OR.
  Escribir(TPath.Combine(FRaiz, 'uno\a.pas'), 'unit a;' + sLineBreak + 'procedure Alfa;' + sLineBreak + 'end.');
  LId := Crear('uno', TPath.Combine(FRaiz, 'uno'));
  Indexar(LId);

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('de la Alfa'), 1, LTotal);
  Assert.AreEqual(1, LTotal, 'encuentra el archivo con la palabra que cuenta');
  Assert.IsFalse(TBuscador.RespaldoOrUltimo, 'las palabras vacías no cuentan para el AND');
  Assert.AreEqual('a.pas', LResultados[0].Nombre);
end;

procedure TTestsBuscador.ElNombreDelArchivoSubeEnElRanking;
var
  LTotal: Integer;
  LResultados: TArray<TArchivoEncontrado>;
  LId: Integer;
begin
  // Mismo contenido en los dos: el que se llama como el término («Datos») debe quedar el primero.
  Escribir(TPath.Combine(FRaiz, 'uno\Otro.pas'), 'unit Otro;' + sLineBreak + 'procedure Alfa; // Datos' + sLineBreak + 'end.');
  Escribir(TPath.Combine(FRaiz, 'uno\Datos.pas'), 'unit Datos;' + sLineBreak + 'procedure Alfa; // Datos' + sLineBreak + 'end.');
  LId := Crear('uno', TPath.Combine(FRaiz, 'uno'));
  Indexar(LId);

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('Datos Alfa'), 1, LTotal);
  Assert.AreEqual(2, LTotal);
  Assert.AreEqual('Datos.pas', LResultados[0].Nombre, 'el nombre que coincide sale primero');
end;

procedure TTestsBuscador.LaConexionDeLecturaNoEscribe;
begin
  TFabricaConexiones.BloquearLectura;
  try
    Assert.AreNotSame(FConexion, TFabricaConexiones.Conexion,
      'en una sección de lectura, la conexión es otra. Error de lectura: ' + TFabricaConexiones.ErrorLectura);
    Assert.WillRaiseAny(
      procedure
      begin
        // Una escritura que solo puede fallar por query_only.
        TFabricaConexiones.Conexion.ExecSQL('CREATE TABLE prueba_lectura (x INTEGER)');
      end, 'la conexión de lectura tiene query_only');
    // Dentro de una lectura se puede escribir tomando el cerrojo: entonces vuelve la compartida.
    TFabricaConexiones.Bloquear;
    try
      Assert.AreSame(FConexion, TFabricaConexiones.Conexion, 'con el cerrojo, la compartida');
    finally
      TFabricaConexiones.Desbloquear;
    end;
    Assert.AreNotSame(FConexion, TFabricaConexiones.Conexion, 'al soltarlo, otra vez la de lectura');
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
  Assert.AreSame(FConexion, TFabricaConexiones.Conexion, 'fuera de la sección, la compartida');
end;

procedure TTestsBuscador.ConElCerrojoTomadoLaLecturaUsaLaCompartida;
var
  LId: Integer;
begin
  LId := Crear('cerrojo', FRaiz);
  // Quien ya tiene el cerrojo lee por la compartida: ve sus cambios sin confirmar y no espera al de lectura.
  TFabricaConexiones.Bloquear;
  try
    FConexion.StartTransaction;
    try
      FConexion.ExecSQL('INSERT INTO ignorados (trabajo_id, ruta, motivo, detalle, fecha) VALUES (?, ''sin_confirmar'', ''x'', '''', '''')', [LId]);
      TFabricaConexiones.BloquearLectura;
      try
        Assert.AreSame(FConexion, TFabricaConexiones.Conexion);
        Assert.AreEqual(1, Integer(TFabricaConexiones.Conexion.ExecSQLScalar(
          'SELECT COUNT(*) FROM ignorados WHERE ruta = ''sin_confirmar''')), 've lo que aún no ha confirmado');
      finally
        TFabricaConexiones.DesbloquearLectura;
      end;
    finally
      FConexion.Rollback;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

procedure TTestsBuscador.UnLectorNoEsperaNiFallaMientrasOtroEscribe;
var
  LId: Integer;
  LLector: TThread;
  LNombreLeido, LError: string;
  LTermino: Boolean;
  LReloj: TStopwatch;
  LPaso: string;
  LConsultaLector: TFDQuery;
begin
  LPaso := '0';
  LId := Crear('original', FRaiz);
  LNombreLeido := '';
  LError := '';
  TFabricaConexiones.Bloquear;
  try
    // Escritura sin confirmar sobre la misma tabla, con el cerrojo de escritura tomado por este hilo.
    FConexion.StartTransaction;
    try
      FConexion.ExecSQL('UPDATE trabajos SET nombre = ? WHERE id = ?', ['sin_confirmar', LId]);
      LLector := TThread.CreateAnonymousThread(
        procedure
        begin
          try
            LPaso := '1 antes de BloquearLectura';
            TFabricaConexiones.BloquearLectura;
            try
              LPaso := '2 dentro; abriendo consulta';
              LConsultaLector := TFDQuery.Create(nil);
              try
                LConsultaLector.Connection := TFabricaConexiones.Conexion;
                LConsultaLector.Open('SELECT nombre FROM trabajos WHERE id = ?', [LId]);
                LPaso := '3 consulta abierta';
                LNombreLeido := LConsultaLector.Fields[0].AsString;
                LConsultaLector.Close;
              finally
                LConsultaLector.Free;
              end;
            finally
              TFabricaConexiones.DesbloquearLectura;
            end;
            LPaso := '4 terminado';
          except
            on E: Exception do
              LError := E.Message;
          end;
        end);
      LLector.FreeOnTerminate := False;
      LLector.Start;
      // Si el lector esperara el cerrojo de escritura, no terminaría mientras este hilo lo tiene.
      LReloj := TStopwatch.StartNew;
      while (LPaso <> '4 terminado') and (LError = '') and (LReloj.ElapsedMilliseconds < 15000) do
        TThread.Sleep(20);
      LTermino := LPaso = '4 terminado';
    finally
      FConexion.Rollback;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
  // Con el escritor ya liberado, el hilo termina y se puede liberar.
  LReloj := TStopwatch.StartNew;
  while not LLector.Finished and (LReloj.ElapsedMilliseconds < 15000) do
    TThread.Sleep(20);
  Assert.IsTrue(LLector.Finished, 'el hilo lector acabó tras soltar el cerrojo. Paso: ' + LPaso);
  LLector.Free;
  Assert.IsTrue(LTermino, 'el lector terminó mientras el otro hilo escribía. Paso: ' + LPaso + '. Error: ' + LError);
  Assert.AreEqual('', LError, 'el lector no falla con table is locked');
  Assert.AreEqual('original', LNombreLeido, 'el lector ve lo confirmado, no lo que el otro aún escribe');
end;

procedure TTestsBuscador.VariosLotesIndexanTodosLosArchivos;
const
  NumArchivos = 130;
var
  LRaiz: string;
  LId, I: Integer;
  LMotor: TMotorIndexador;
  LEstadisticas: TEstadisticasIndexado;
begin
  // Más archivos que el tope de un lote: tienen que quedar todos, y el progreso debe llegar al total.
  LRaiz := TPath.Combine(FRaiz, 'lotes');
  for I := 1 to NumArchivos do
    Escribir(TPath.Combine(LRaiz, Format('u%d.pas', [I])), Format('unit u%d; interface implementation end.', [I]));
  LId := Crear('lotes', LRaiz);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LEstadisticas := LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, LId));
    Assert.AreEqual(NumArchivos, LEstadisticas.ArchivosNuevos, 'todos nuevos');
    Assert.AreEqual(NumArchivos, Integer(FConexion.ExecSQLScalar('SELECT COUNT(*) FROM archivos WHERE trabajo_id = ?', [LId])));
    Assert.AreEqual(NumArchivos, Integer(FConexion.ExecSQLScalar('SELECT archivos_procesados FROM trabajos WHERE id = ?', [LId])));

    Escribir(TPath.Combine(LRaiz, 'u7.pas'), 'unit u7; interface procedure Nueva; implementation procedure Nueva; begin end; end.');
    LEstadisticas := LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, LId));
    Assert.AreEqual(1, LEstadisticas.ArchivosModificados, 'solo u7 cambia');
    Assert.AreEqual(NumArchivos - 1, LEstadisticas.ArchivosSinCambios);
  finally
    LMotor.Free;
  end;
end;

procedure TTestsBuscador.UnArchivoQueNoSeLeeNoDeshaceSuLote;
var
  LRaiz, LBloqueado: string;
  LId: Integer;
  LMotor: TMotorIndexador;
  LEstadisticas: TEstadisticasIndexado;
  LCandado: TFileStream;
begin
  LRaiz := TPath.Combine(FRaiz, 'candado');
  Escribir(TPath.Combine(LRaiz, 'a.pas'), 'unit a; interface implementation end.');
  LBloqueado := TPath.Combine(LRaiz, 'b.pas');
  Escribir(LBloqueado, 'unit b; interface implementation end.');
  Escribir(TPath.Combine(LRaiz, 'c.pas'), 'unit c; interface implementation end.');
  LId := Crear('candado', LRaiz);
  // Abierto en exclusiva: el motor no puede leerlo.
  LCandado := TFileStream.Create(LBloqueado, fmOpenReadWrite or fmShareExclusive);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LEstadisticas := LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, LId));
  finally
    LMotor.Free;
    LCandado.Free;
  end;
  Assert.AreEqual(2, LEstadisticas.ArchivosNuevos, 'a y c se indexan aunque b falle en el mismo lote');
  Assert.AreEqual(1, Integer(Length(LEstadisticas.Errores)), 'b queda como error');
  Assert.AreEqual(1, Integer(FConexion.ExecSQLScalar(
    'SELECT COUNT(*) FROM ignorados WHERE trabajo_id = ? AND motivo = ''error''', [LId])));
end;

procedure TTestsBuscador.PreguntasDeCambiosConRutaNoAscii;
var
  LRaiz: string;
  LId: Integer;
  LPreguntas: TArray<string>;
begin
  // Ruta con mayúsculas no ASCII: lower() de SQLite no las pasa a minúsculas, Pascal sí.
  LRaiz := TPath.Combine(FRaiz, 'ÑANDÚ');
  Escribir(TPath.Combine(LRaiz, 'Árbol.pas'),
    'unit Árbol; interface procedure GuardarTodo; implementation procedure GuardarTodo; begin end; end.');
  LId := Crear('nandu', LRaiz);
  Indexar(LId);
  LPreguntas := TPreguntasRevision.DeCambios(LId, 10);
  Assert.IsTrue(Length(LPreguntas) > 0, 'el archivo nuevo es un cambio y GuardarTodo da una pregunta');
  Assert.Contains(LPreguntas[0], 'GuardarTodo');
  Assert.AreEqual(1, Integer(Length(LPreguntas)), 'la declaración y la implementación dan una sola pregunta');
end;

procedure TTestsBuscador.UnaCarpetaConMayusculaAcentuadaSeEncuentra;
var
  LRaiz, LTrabajo, LFormaDeBuscar: string;
  LTotal, LId, LTrabajoId: Integer;
  LArchivo: TArchivoIndexado;
begin
  LRaiz := TPath.Combine(FRaiz, 'acentos');
  Escribir(TPath.Combine(LRaiz, 'Índices\Árbol.pas'), 'unit Uno; interface implementation procedure MarcaUnica; begin end; end.');
  Escribir(TPath.Combine(LRaiz, 'otra\Dos.pas'), 'unit Dos; interface implementation procedure MarcaUnica; begin end; end.');
  LId := Crear('acentos', LRaiz);
  Indexar(LId);

  for LFormaDeBuscar in TArray<string>.Create('Índices', 'índices', 'ÍNDICES') do
  begin
    TBuscador.Contenido(TParserConsulta.Analizar('MarcaUnica dentro:"' + TPath.Combine(LRaiz, LFormaDeBuscar) + '"'), 1, LTotal);
    Assert.AreEqual(1, LTotal, 'dentro: ' + LFormaDeBuscar);
    TBuscador.Contenido(TParserConsulta.Analizar('MarcaUnica path:' + LFormaDeBuscar), 1, LTotal);
    Assert.AreEqual(1, LTotal, 'path: ' + LFormaDeBuscar);
    TBuscador.Archivos(TParserConsulta.Analizar('carpeta:' + LFormaDeBuscar), 1, LTotal);
    Assert.AreEqual(1, LTotal, 'carpeta: en archivos, ' + LFormaDeBuscar);
    TBuscador.Carpetas(TParserConsulta.Analizar('carpeta:' + LFormaDeBuscar), 1, LTotal);
    Assert.AreEqual(1, LTotal, 'carpeta: en carpetas, ' + LFormaDeBuscar);
  end;
  for LFormaDeBuscar in TArray<string>.Create('Árbol.pas', 'árbol.pas') do
  begin
    TBuscador.Archivos(TParserConsulta.Analizar('archivo:' + LFormaDeBuscar), 1, LTotal);
    Assert.AreEqual(1, LTotal, 'archivo: ' + LFormaDeBuscar);
    Assert.IsTrue(TFichasIde.Localizar(TPath.Combine(LRaiz, 'Índices\' + LFormaDeBuscar), LArchivo, LTrabajoId, LTrabajo),
      'la ficha del IDE: ' + LFormaDeBuscar);
  end;
end;

procedure TTestsBuscador.LasNotasDeUnaRutaConTildeSeEncuentran;
var
  LRaiz, LRuta, LSesion, LMensaje: string;
  LId, LMinutos, LCarpeta: Integer;
begin
  LRaiz := TPath.Combine(FRaiz, 'acentos');
  LRuta := TPath.Combine(LRaiz, 'Índices\Árbol.pas');
  Escribir(LRuta, 'unit Uno; interface implementation end.');
  Escribir(TPath.Combine(LRaiz, 'otra\Dos.pas'), 'unit Dos; interface implementation end.');
  LId := Crear('acentos', LRaiz);
  Indexar(LId);

  TNotas.Agregar(LRuta, '', 'una nota', '');
  TDecisiones.Agregar(LRuta, 'una decisión', 'persona');
  TCoordinacion.Reclamar('sesion', LRuta);
  Assert.IsTrue(TNotas.IdArchivo(LRuta) > 0, 'el archivo de la nota');
  Assert.AreEqual(1, Integer(FConexion.ExecSQLScalar(
    'SELECT COUNT(*) FROM notas n JOIN archivos a ON a.ruta_minusculas = n.ruta_minusculas')), 'la nota casa con su archivo');
  Assert.AreEqual(1, Integer(FConexion.ExecSQLScalar(
    'SELECT COUNT(*) FROM decisiones d JOIN archivos a ON a.ruta_minusculas = d.ruta_minusculas')), 'y la decisión');
  Assert.AreEqual(1, Integer(Length(TNotas.DeArchivo(LRuta.Replace('Árbol', 'árbol')))), 'la nota, con otra mayúscula');
  Assert.IsTrue(TCoordinacion.QuienEdita(LRuta.Replace('Índices', 'índices'), LSesion, LMinutos), 'el reclamo');

  // Una rama quitada no vuelve al reindexar.
  LCarpeta := Integer(FConexion.ExecSQLScalar('SELECT id FROM carpetas WHERE nombre = ''Índices'''));
  Assert.AreEqual(1, TRamas.Quitar(FConexion, LCarpeta, LMensaje), 'archivos de la rama');
  Indexar(LId);
  Assert.AreEqual(1, Integer(FConexion.ExecSQLScalar('SELECT COUNT(*) FROM archivos')), 'solo queda el de fuera');
end;

procedure TTestsBuscador.LaV66ArreglaLasRutasConTildeGuardadas;
const
  // Como las guardaba LowerCase: la «Í» se quedaba en mayúscula.
  Antigua = 'c:\Índices\a.pas';
begin
  FConexion.ExecSQL('INSERT INTO notas (ruta, ruta_minusculas, simbolo, texto, etiquetas, creada, modificada) ' +
    'VALUES (?, ?, '''', ''nota'', '''', ''2026'', ''2026'')', ['C:\Índices\a.pas', Antigua]);
  // La misma ruta con las dos formas: la clave es única, así que tiene que quedar una fila.
  FConexion.ExecSQL('INSERT INTO reclamos (ruta_minusculas, ruta, sesion, fecha) VALUES (?, ''x'', ''vieja'', 1)', [Antigua]);
  FConexion.ExecSQL('INSERT INTO reclamos (ruta_minusculas, ruta, sesion, fecha) VALUES (?, ''x'', ''nueva'', 2)',
    ['c:\índices\a.pas']);
  FConexion.ExecSQL('PRAGMA user_version = 65');
  TMigraciones.Aplicar(FConexion);
  Assert.AreEqual('c:\índices\a.pas', string(FConexion.ExecSQLScalar('SELECT ruta_minusculas FROM notas')));
  Assert.AreEqual('C:\Índices\a.pas', string(FConexion.ExecSQLScalar('SELECT ruta FROM notas')), 'la ruta que se enseña no cambia');
  Assert.AreEqual(1, Integer(Length(TNotas.DeArchivo('C:\Índices\a.pas'))), 'la nota se encuentra');
  Assert.AreEqual(1, Integer(FConexion.ExecSQLScalar('SELECT COUNT(*) FROM reclamos')), 'una sola fila por archivo');
end;

procedure TTestsBuscador.Escribir(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
end;

function TTestsBuscador.Crear(const ANombre, ARuta: string): Integer;
begin
  Result := TRepositorioTrabajos.Crear(FConexion, ANombre, ARuta, ['pas'], [], MegaByte);
end;

procedure TTestsBuscador.Indexar(AId: Integer);
var
  LMotor: TMotorIndexador;
begin
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, AId));
  finally
    LMotor.Free;
  end;
end;

procedure TTestsBuscador.ContenidoEncuentraSubpalabrasSinDistinguirMayusculas;
var
  LTotal: Integer;
  LResultados: TArray<TArchivoEncontrado>;
  LRaiz: string;
  LId: Integer;
begin
  LRaiz := TPath.Combine(FRaiz, 'tienda');
  Escribir(TPath.Combine(LRaiz, 'src\uCliente.pas'),
    'unit uCliente;' + sLineBreak + 'interface' + sLineBreak + 'type TClienteVIP = class' + sLineBreak +
    '  function GetCliente: string;' + sLineBreak + 'end;' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  LId := Crear('tienda', LRaiz);
  Indexar(LId);

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('cliente'), 1, LTotal);
  Assert.AreEqual(1, LTotal, 'un archivo');
  Assert.AreEqual('uCliente.pas', LResultados[0].Nombre);
  Assert.IsTrue(Length(LResultados[0].Lineas) >= 2, 'TClienteVIP y GetCliente');

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('CLIENTE'), 1, LTotal);
  Assert.AreEqual(1, LTotal, 'sin distinguir mayúsculas');
end;

procedure TTestsBuscador.ExcluirTerminoYFiltroDeExtension;
var
  LTotal: Integer;
  LResultados: TArray<TArchivoEncontrado>;
  LRaiz: string;
begin
  LRaiz := TPath.Combine(FRaiz, 'ext');
  Escribir(TPath.Combine(LRaiz, 'a.pas'), 'constructor TA.Create; inherited Create; end;');
  Escribir(TPath.Combine(LRaiz, 'b.pas'), 'constructor TB.Create; inherited Create; test; end;');
  Escribir(TPath.Combine(LRaiz, 'c.pas'), 'inherited Create;');
  Indexar(Crear('ext', LRaiz));

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('"inherited Create" -test ext:pas'), 1, LTotal);
  Assert.AreEqual(2, LTotal, 'a.pas y c.pas; b.pas se excluye por "test"');
  Assert.AreEqual(2, Integer(Length(LResultados)));

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('"inherited Create" ext:txt'), 1, LTotal);
  Assert.AreEqual(0, LTotal, 'extensión que no está indexada');
end;

procedure TTestsBuscador.ArchivosPorNombreExactoPrefijoYSubcadena;
var
  LTotal: Integer;
  LResultados: TArray<TArchivoEncontrado>;
  LRaiz: string;
begin
  LRaiz := TPath.Combine(FRaiz, 'nombres');
  Escribir(TPath.Combine(LRaiz, 'uClienteVIP.pas'), 'unit x; interface implementation end.');
  Escribir(TPath.Combine(LRaiz, 'uPedido.pas'), 'unit y; interface implementation end.');
  Indexar(Crear('nombres', LRaiz));

  LResultados := TBuscador.Archivos(TParserConsulta.Analizar('clientevip'), 1, LTotal);
  Assert.AreEqual(1, LTotal);
  Assert.AreEqual('uClienteVIP.pas', LResultados[0].Nombre);

  LResultados := TBuscador.Archivos(TParserConsulta.Analizar('archivo:uCliente*'), 1, LTotal);
  Assert.AreEqual(1, LTotal, 'filtro de nombre con comodín');

  LResultados := TBuscador.Archivos(TParserConsulta.Analizar('vip'), 1, LTotal);
  Assert.AreEqual(1, LTotal, 'subcadena de 3 letras con trigram');

  LResultados := TBuscador.Archivos(TParserConsulta.Analizar('vi'), 1, LTotal);
  Assert.AreEqual(1, LTotal, 'menos de 3 letras: LIKE');
end;

procedure TTestsBuscador.CarpetasPorNombreYFiltroCarpeta;
var
  LTotal: Integer;
  LCarpetas: TArray<TCarpetaEncontrada>;
  LRaiz: string;
begin
  LRaiz := TPath.Combine(FRaiz, 'carpetas');
  Escribir(TPath.Combine(LRaiz, 'Informes\x.pas'), 'unit x; interface implementation end.');
  Escribir(TPath.Combine(LRaiz, 'src\y.pas'), 'unit y; interface implementation end.');
  Indexar(Crear('carpetas', LRaiz));

  LCarpetas := TBuscador.Carpetas(TParserConsulta.Analizar('informes'), 1, LTotal);
  Assert.AreEqual(1, LTotal);
  Assert.AreEqual('Informes', LCarpetas[0].Nombre);
  Assert.AreEqual(1, LCarpetas[0].NumArchivos);

  LCarpetas := TBuscador.Carpetas(TParserConsulta.Analizar('carpeta:info*'), 1, LTotal);
  Assert.AreEqual(1, LTotal, 'carpeta:info* en la pestaña Carpetas');

  // En Archivos, carpeta: limita a archivos que tienen esa carpeta en la ruta.
  LTotal := 0;
  TBuscador.Archivos(TParserConsulta.Analizar('carpeta:informes'), 1, LTotal);
  Assert.AreEqual(1, LTotal);
end;

procedure TTestsBuscador.AmbitoRaizLimitaLosResultados;
var
  LTotal: Integer;
  LRaiz: string;
  LConsulta: TConsulta;
begin
  LRaiz := TPath.Combine(FRaiz, 'tienda');
  Escribir(TPath.Combine(LRaiz, 'a.pas'), 'cliente en tienda');
  Indexar(Crear('tienda', LRaiz));
  LRaiz := TPath.Combine(FRaiz, 'otro');
  Escribir(TPath.Combine(LRaiz, 'b.pas'), 'cliente en otro');
  Indexar(Crear('otro', LRaiz));

  TBuscador.Contenido(TParserConsulta.Analizar('cliente'), 1, LTotal);
  Assert.AreEqual(2, LTotal, 'sin ámbito, las dos raíces');

  TBuscador.Contenido(TParserConsulta.Analizar('cliente raiz:tienda'), 1, LTotal);
  Assert.AreEqual(1, LTotal, 'raiz:tienda');

  LConsulta := TParserConsulta.Analizar('cliente');
  LConsulta.AplicarAmbito('otro', '');
  TBuscador.Contenido(LConsulta, 1, LTotal);
  Assert.AreEqual(1, LTotal, 'el ámbito de la interfaz también filtra');
end;

procedure TTestsBuscador.DentroNoIncluyeCarpetasConPrefijoParecido;
var
  LTotal: Integer;
  LRaiz: string;
begin
  LRaiz := TPath.Combine(FRaiz, 'dentro');
  Escribir(TPath.Combine(LRaiz, 'a\b\c\x.pas'), 'marca dentro');
  Escribir(TPath.Combine(LRaiz, 'a\bb\x.pas'), 'marca fuera');
  Indexar(Crear('dentro', LRaiz));

  TBuscador.Contenido(TParserConsulta.Analizar('marca'), 1, LTotal);
  Assert.AreEqual(2, LTotal, 'sin ámbito aparecen los dos archivos');

  // 'a\bb' empieza igual que 'a\b' pero no está dentro de ella.
  TBuscador.Contenido(TParserConsulta.Analizar('marca dentro:"' + TPath.Combine(LRaiz, 'a\b') + '"'), 1, LTotal);
  Assert.AreEqual(1, LTotal, 'solo el archivo de a\b\c, no el de a\bb');
end;

procedure TTestsBuscador.ResaltaLasCoincidenciasEscapandoHtml;
var
  LTerminos: TArray<TTermino>;
  LHtml: string;
begin
  SetLength(LTerminos, 1);
  LTerminos[0].Texto := 'cliente';
  LTerminos[0].Tipo := ttPalabra;
  LHtml := TBuscador.ResaltarHtml('TClienteVIP <b>', LTerminos);
  Assert.AreEqual('T<mark>Cliente</mark>VIP &lt;b&gt;', LHtml);
end;

procedure TTestsBuscador.ElEscapadoConvierteTambienElApostrofo;
const
  Texto = '<a title=''x'' id="y">&</a>';
begin
  Assert.AreEqual('&lt;a title=&#39;x&#39; id=&quot;y&quot;&gt;&amp;&lt;/a&gt;', TBuscador.EscaparHtml(Texto));
  Assert.AreEqual(TPlantillas.Escapar(Texto), TBuscador.EscaparHtml(Texto), 'las dos funciones de escapado hacen lo mismo');
end;

procedure TTestsBuscador.LasSugerenciasNoEsperanAlQueEscribe;
var
  LArchivoId: Integer;
  LLector: TThread;
  LError: string;
  LSugeridos: TArray<TSugerenciaClic>;
  LTerminado: TEvent;
  LATiempo: Boolean;
begin
  Escribir(TPath.Combine(FRaiz, 'uno\Alfa.pas'), 'unit Alfa;' + sLineBreak + 'end.');
  Indexar(Crear('uno', TPath.Combine(FRaiz, 'uno')));
  LArchivoId := FConexion.ExecSQLScalar('SELECT id FROM archivos WHERE nombre = ''Alfa.pas''');
  TClics.Registrar('alfa', LArchivoId);
  LError := '';
  LSugeridos := nil;
  LTerminado := TEvent.Create(nil, True, False, '');
  try
    LLector := TThread.CreateAnonymousThread(
      procedure
      begin
        try
          LSugeridos := TClics.Sugeridos('alfa', 5);
        except
          on E: Exception do
            LError := E.Message;
        end;
        LTerminado.SetEvent;
      end);
    LLector.FreeOnTerminate := False;
    try
      // Este hilo tiene el cerrojo de escritura, como el indexador a mitad de un lote.
      TFabricaConexiones.Bloquear;
      try
        LLector.Start;
        LATiempo := LTerminado.WaitFor(5000) = wrSignaled;
      finally
        TFabricaConexiones.Desbloquear;
      end;
      LLector.WaitFor;
    finally
      LLector.Free;
    end;
  finally
    LTerminado.Free;
  end;
  Assert.AreEqual('', LError);
  Assert.IsTrue(LATiempo, 'las sugerencias han esperado al cerrojo de escritura');
  Assert.AreEqual(1, Integer(Length(LSugeridos)));
  Assert.AreEqual('Alfa.pas', LSugeridos[0].Nombre);
end;

procedure TTestsBuscador.EntradaMaliciosaNoRompeLaConsulta;
var
  LTotal: Integer;
  LResultados: TArray<TArchivoEncontrado>;
begin
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'vacio'));
  Indexar(Crear('vacio', TPath.Combine(FRaiz, 'vacio')));
  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('a"b OR ''; DROP TABLE archivos; --'), 1, LTotal);
  Assert.AreEqual(0, LTotal);
  Assert.AreEqual(0, Integer(Length(LResultados)));
  Assert.AreEqual(Int64(1), TRepositorioTrabajos.Obtener(FConexion, 1).Id, 'la base sigue intacta');
end;

procedure TTestsBuscador.LaLineaIndicaLaRutinaQueLaContiene;
var
  LRaiz: string;
  LTotal: Integer;
  LResultados: TArray<TArchivoEncontrado>;
begin
  LRaiz := TPath.Combine(FRaiz, 'ctx');
  Escribir(TPath.Combine(LRaiz, 'u.pas'),
    'unit u;' + sLineBreak +
    'interface' + sLineBreak +
    'type' + sLineBreak +
    '  TAlfa = class' + sLineBreak +
    '  public' + sLineBreak +
    '    procedure Hacer;' + sLineBreak +
    '  end;' + sLineBreak +
    'implementation' + sLineBreak +
    'procedure TAlfa.Hacer;' + sLineBreak +
    'begin' + sLineBreak +
    '  marcadorunico := 1;' + sLineBreak +
    'end;' + sLineBreak +
    'end.');
  Indexar(Crear('ctx', LRaiz));

  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('marcadorunico'), 1, LTotal);
  Assert.AreEqual(1, LTotal);
  Assert.AreEqual(1, Integer(Length(LResultados[0].Lineas)));
  Assert.AreEqual('TAlfa.Hacer', LResultados[0].Lineas[0].Contexto, 'la línea está dentro de TAlfa.Hacer');
end;

procedure TTestsBuscador.RutaSeLeeDeLaBaseNoDelCliente;
var
  LRaiz, LRuta: string;
  LTotal: Integer;
  LResultados: TArray<TArchivoEncontrado>;
begin
  LRaiz := TPath.Combine(FRaiz, 'ruta');
  Escribir(TPath.Combine(LRaiz, 'z.pas'), 'unit z;');
  Indexar(Crear('ruta', LRaiz));
  LResultados := TBuscador.Archivos(TParserConsulta.Analizar('z'), 1, LTotal);
  Assert.AreEqual(1, LTotal);
  LRuta := TBuscador.RutaArchivo(LResultados[0].Id);
  Assert.AreEqual(TPath.Combine(LRaiz, 'z.pas').ToLower, LRuta.ToLower);
  Assert.AreEqual('', TBuscador.RutaArchivo(99999), 'id inexistente: sin ruta');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsParserConsulta);
  TDUnitX.RegisterTestFixture(TTestsBuscador);

end.
