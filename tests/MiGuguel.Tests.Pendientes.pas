// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Pendientes;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  /// <summary>Detección de marcas en una línea (función pura, sin base de datos).</summary>
  [TestFixture]
  TTestsExtraerPendiente = class
  public
    [Test] procedure ComentarioDeBarra;
    [Test] procedure SinDosPuntosYSinTexto;
    [Test] procedure AutorPegadoAlParentesis;
    [Test] procedure AutorConEspacioAntesDelParentesis;
    [Test] procedure ParentesisQueNoEsAutor;
    [Test] procedure ComentarioDeLlaves;
    [Test] procedure LlaveSinCerrarLlegaAlFinal;
    [Test] procedure ComentarioParentesisAsterisco;
    [Test] procedure LineaQueEmpiezaPorAsterisco;
    [Test] procedure MarcaEnCadenaNoCuenta;
    [Test] procedure BarraDentroDeCadenaNoAbreComentario;
    [Test] procedure ComillaDobleDentroDeCadena;
    [Test] procedure MarcaEnCodigoNoCuenta;
    [Test] procedure MinusculasSoloConLaCasilla;
    [Test] procedure MayusculaMixtaSoloConLaCasilla;
    [Test] procedure PalabraCompletaNoCuenta;
    [Test] procedure DosMarcasEnLaMismaLinea;
    [Test] procedure VariosComentariosEnLaLinea;
    [Test] procedure ComentarioConApostrofeNoRompe;
    [Test] procedure LineaVaciaOSinComentario;
    [Test] procedure EspaciosAlrededorSeRecortan;
    [Test] procedure ListaCompletaDeMarcas;
  end;

  /// <summary>Pendientes sobre la base de datos: indexa archivos con comentarios y consulta la lista.</summary>
  [TestFixture]
  TTestsPendientesBD = class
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

    [Test] procedure ListaAgrupadaYRecuentos;
    [Test] procedure CasillaIncluyeMinusculas;
    [Test] procedure FiltroDeMarcaNoCambiaRecuentos;
    [Test] procedure FiltroDeRaizYDeCarpeta;
    [Test] procedure Paginacion;
    [Test] procedure ComentariosDeCodigoYCadenasNoSalen;
    [Test] procedure AvisaSiSeAlcanzaElLimiteDeFilas;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Pendientes,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;

function Filtro(const AMarca, ARaiz, ACarpeta: string; AMinusculas: Boolean; APagina: Integer = 1): TFiltroPendientes;
begin
  Result := Default(TFiltroPendientes);
  Result.Marca := AMarca;
  Result.Raiz := ARaiz;
  Result.Carpeta := ACarpeta;
  Result.IncluirMinusculas := AMinusculas;
  Result.Pagina := APagina;
end;

{ TTestsExtraerPendiente }

procedure TTestsExtraerPendiente.ComentarioDeBarra;
var
  LMarca, LTexto, LAutor: string;
begin
  Assert.IsTrue(ExtraerPendiente('  // TODO: revisar esto', False, LMarca, LTexto, LAutor));
  Assert.AreEqual('TODO', LMarca);
  Assert.AreEqual('revisar esto', LTexto);
  Assert.AreEqual('', LAutor);
end;

procedure TTestsExtraerPendiente.SinDosPuntosYSinTexto;
var
  LMarca, LTexto, LAutor: string;
begin
  Assert.IsTrue(ExtraerPendiente('// FIXME revisar', False, LMarca, LTexto, LAutor));
  Assert.AreEqual('FIXME', LMarca);
  Assert.AreEqual('revisar', LTexto);
  Assert.IsTrue(ExtraerPendiente('// XXX:', False, LMarca, LTexto, LAutor));
  Assert.AreEqual('XXX', LMarca);
  Assert.AreEqual('', LTexto, 'sin texto tras la marca');
end;

procedure TTestsExtraerPendiente.AutorPegadoAlParentesis;
var
  LMarca, LTexto, LAutor: string;
begin
  Assert.IsTrue(ExtraerPendiente('// TODO(juan): revisar', False, LMarca, LTexto, LAutor));
  Assert.AreEqual('TODO', LMarca);
  Assert.AreEqual('juan', LAutor);
  Assert.AreEqual('revisar', LTexto, 'el autor y los dos puntos no van en el texto');
end;

procedure TTestsExtraerPendiente.AutorConEspacioAntesDelParentesis;
var
  LMarca, LTexto, LAutor: string;
begin
  Assert.IsTrue(ExtraerPendiente('// BUG (ana): roto', False, LMarca, LTexto, LAutor));
  Assert.AreEqual('BUG', LMarca);
  Assert.AreEqual('ana', LAutor);
  Assert.AreEqual('roto', LTexto);
end;

procedure TTestsExtraerPendiente.ParentesisQueNoEsAutor;
var
  LMarca, LTexto, LAutor: string;
begin
  // Con espacio y varias palabras dentro, no es un autor: forma parte del texto.
  Assert.IsTrue(ExtraerPendiente('// TODO (ver issue 5): algo', False, LMarca, LTexto, LAutor));
  Assert.AreEqual('', LAutor);
  Assert.AreEqual('(ver issue 5): algo', LTexto);
end;

procedure TTestsExtraerPendiente.ComentarioDeLlaves;
var
  LMarca, LTexto, LAutor: string;
begin
  Assert.IsTrue(ExtraerPendiente('{ FIXME: arreglar } x := 1;', False, LMarca, LTexto, LAutor));
  Assert.AreEqual('FIXME', LMarca);
  Assert.AreEqual('arreglar', LTexto, 'el texto acaba en la llave de cierre');
end;

procedure TTestsExtraerPendiente.LlaveSinCerrarLlegaAlFinal;
var
  LMarca, LTexto, LAutor: string;
begin
  Assert.IsTrue(ExtraerPendiente('{ TODO: a b', False, LMarca, LTexto, LAutor));
  Assert.AreEqual('a b', LTexto);
end;

procedure TTestsExtraerPendiente.ComentarioParentesisAsterisco;
var
  LMarca, LTexto, LAutor: string;
begin
  Assert.IsTrue(ExtraerPendiente('(* HACK: sin dos puntos no *)', False, LMarca, LTexto, LAutor));
  Assert.AreEqual('HACK', LMarca);
  Assert.AreEqual('sin dos puntos no', LTexto);
  Assert.IsTrue(ExtraerPendiente('  (*TODO(maria): x*)', False, LMarca, LTexto, LAutor));
  Assert.AreEqual('maria', LAutor);
  Assert.AreEqual('x', LTexto);
end;

procedure TTestsExtraerPendiente.LineaQueEmpiezaPorAsterisco;
var
  LMarca, LTexto, LAutor: string;
begin
  // Continuación de un bloque (* ... *) de varias líneas.
  Assert.IsTrue(ExtraerPendiente('   * XXX continuacion del bloque', False, LMarca, LTexto, LAutor));
  Assert.AreEqual('XXX', LMarca);
  Assert.AreEqual('continuacion del bloque', LTexto);
end;

procedure TTestsExtraerPendiente.MarcaEnCadenaNoCuenta;
var
  LMarca, LTexto, LAutor: string;
begin
  Assert.IsFalse(ExtraerPendiente('  s := ''TODO en cadena'';', False, LMarca, LTexto, LAutor));
  Assert.IsFalse(ExtraerPendiente('  s := ''// TODO'';', False, LMarca, LTexto, LAutor));
end;

procedure TTestsExtraerPendiente.BarraDentroDeCadenaNoAbreComentario;
var
  LMarca, LTexto, LAutor: string;
begin
  Assert.IsFalse(ExtraerPendiente('  x := ''//''; TODO := 2;', False, LMarca, LTexto, LAutor),
    'la barra doble está en la cadena y TODO es código');
  Assert.IsTrue(ExtraerPendiente('  s := ''http://x''; // BUG: roto', False, LMarca, LTexto, LAutor));
  Assert.AreEqual('BUG', LMarca);
  Assert.AreEqual('roto', LTexto);
end;

procedure TTestsExtraerPendiente.ComillaDobleDentroDeCadena;
var
  LMarca, LTexto, LAutor: string;
begin
  // 'it''s TODO' es una sola cadena: el TODO de dentro no cuenta, pero el FIXME del comentario sí.
  Assert.IsTrue(ExtraerPendiente('  s := ''it''''s TODO''; // FIXME: y', False, LMarca, LTexto, LAutor));
  Assert.AreEqual('FIXME', LMarca);
  Assert.AreEqual('y', LTexto);
end;

procedure TTestsExtraerPendiente.MarcaEnCodigoNoCuenta;
var
  LMarca, LTexto, LAutor: string;
begin
  Assert.IsFalse(ExtraerPendiente('TODO := 1;', False, LMarca, LTexto, LAutor));
  Assert.IsFalse(ExtraerPendiente('  if BUG then Exit;', False, LMarca, LTexto, LAutor));
  Assert.IsFalse(ExtraerPendiente('', False, LMarca, LTexto, LAutor));
  Assert.IsFalse(ExtraerPendiente('  x := 1; // nada que ver', False, LMarca, LTexto, LAutor));
end;

procedure TTestsExtraerPendiente.MinusculasSoloConLaCasilla;
var
  LMarca, LTexto, LAutor: string;
begin
  Assert.IsFalse(ExtraerPendiente('// todo algo', False, LMarca, LTexto, LAutor));
  Assert.IsTrue(ExtraerPendiente('// todo algo', True, LMarca, LTexto, LAutor));
  Assert.AreEqual('TODO', LMarca, 'la marca sale en mayúsculas');
  Assert.AreEqual('algo', LTexto);
end;

procedure TTestsExtraerPendiente.MayusculaMixtaSoloConLaCasilla;
var
  LMarca, LTexto, LAutor: string;
begin
  Assert.IsFalse(ExtraerPendiente('// Todo algo', False, LMarca, LTexto, LAutor));
  Assert.IsTrue(ExtraerPendiente('// Fixme algo', True, LMarca, LTexto, LAutor));
  Assert.AreEqual('FIXME', LMarca);
end;

procedure TTestsExtraerPendiente.PalabraCompletaNoCuenta;
var
  LMarca, LTexto, LAutor: string;
begin
  Assert.IsFalse(ExtraerPendiente('// TODOS los clientes', False, LMarca, LTexto, LAutor));
  Assert.IsFalse(ExtraerPendiente('// NOTODO aqui', False, LMarca, LTexto, LAutor));
  Assert.IsFalse(ExtraerPendiente('// TODO_X', False, LMarca, LTexto, LAutor));
  Assert.IsFalse(ExtraerPendiente('// XXXL talla', False, LMarca, LTexto, LAutor));
  Assert.IsTrue(ExtraerPendiente('// BUG-123 roto', False, LMarca, LTexto, LAutor), 'el guion separa palabras');
  Assert.AreEqual('BUG', LMarca);
end;

procedure TTestsExtraerPendiente.DosMarcasEnLaMismaLinea;
var
  LLista: TArray<TMarcaLinea>;
begin
  LLista := ExtraerPendientes('// TODO: a FIXME: b', False);
  Assert.AreEqual(2, Integer(Length(LLista)));
  Assert.AreEqual('TODO', LLista[0].Marca);
  Assert.AreEqual('a', LLista[0].Texto, 'el texto de una marca llega hasta la siguiente');
  Assert.AreEqual('FIXME', LLista[1].Marca);
  Assert.AreEqual('b', LLista[1].Texto);
end;

procedure TTestsExtraerPendiente.VariosComentariosEnLaLinea;
var
  LLista: TArray<TMarcaLinea>;
begin
  LLista := ExtraerPendientes('{ TODO } x := 1; { FIXME: z }', False);
  Assert.AreEqual(2, Integer(Length(LLista)));
  Assert.AreEqual('TODO', LLista[0].Marca);
  Assert.AreEqual('', LLista[0].Texto);
  Assert.AreEqual('FIXME', LLista[1].Marca);
  Assert.AreEqual('z', LLista[1].Texto);
end;

procedure TTestsExtraerPendiente.ComentarioConApostrofeNoRompe;
var
  LMarca, LTexto, LAutor: string;
begin
  Assert.IsTrue(ExtraerPendiente('{ don''t TODO: y }', False, LMarca, LTexto, LAutor));
  Assert.AreEqual('y', LTexto);
  Assert.IsTrue(ExtraerPendiente('  // it''s a HACK: w', False, LMarca, LTexto, LAutor));
  Assert.AreEqual('HACK', LMarca);
  Assert.AreEqual('w', LTexto);
end;

procedure TTestsExtraerPendiente.LineaVaciaOSinComentario;
var
  LMarca, LTexto, LAutor: string;
begin
  Assert.IsFalse(ExtraerPendiente('   ', True, LMarca, LTexto, LAutor));
  Assert.AreEqual('', LMarca);
  Assert.AreEqual('', LTexto);
  Assert.AreEqual('', LAutor);
end;

procedure TTestsExtraerPendiente.EspaciosAlrededorSeRecortan;
var
  LMarca, LTexto, LAutor: string;
begin
  Assert.IsTrue(ExtraerPendiente('  //TODO:   texto   ', False, LMarca, LTexto, LAutor));
  Assert.AreEqual('texto', LTexto);
end;

procedure TTestsExtraerPendiente.ListaCompletaDeMarcas;
var
  LLista: TArray<TMarcaLinea>;
begin
  LLista := ExtraerPendientes('// TODO a, FIXME b, HACK c, XXX d, BUG e', False);
  Assert.AreEqual(5, Integer(Length(LLista)));
  Assert.AreEqual('TODO', LLista[0].Marca);
  Assert.AreEqual('FIXME', LLista[1].Marca);
  Assert.AreEqual('HACK', LLista[2].Marca);
  Assert.AreEqual('XXX', LLista[3].Marca);
  Assert.AreEqual('BUG', LLista[4].Marca);
  Assert.AreEqual(-1, IndiceMarca('todo'));
  Assert.AreEqual(2, IndiceMarca('HACK'));
  Assert.AreEqual('FIXME', MarcaValida('fixme'));
  Assert.AreEqual('', MarcaValida('NOTA'));
end;

{ TTestsPendientesBD }

procedure TTestsPendientesBD.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-pend-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsPendientesBD.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsPendientesBD.Escribir(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
end;

function TTestsPendientesBD.Crear(const ANombre, ARuta: string): Integer;
begin
  Result := TRepositorioTrabajos.Crear(FConexion, ANombre, ARuta, ['pas'], [], MegaByte);
end;

procedure TTestsPendientesBD.Indexar(AId: Integer);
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

procedure TTestsPendientesBD.ListaAgrupadaYRecuentos;
var
  LRaiz: string;
  LResultado: TResultadoPendientes;
begin
  LRaiz := TPath.Combine(FRaiz, 'pend');
  Escribir(TPath.Combine(LRaiz, 'pend.pas'),
    'unit pend;' + sLineBreak +
    'interface' + sLineBreak +
    'implementation' + sLineBreak +
    '// TODO: primero' + sLineBreak +
    'procedure X;' + sLineBreak +
    'begin' + sLineBreak +
    '  // FIXME(ana): segundo' + sLineBreak +
    '  s := ''TODO no'';' + sLineBreak +
    '  // todo minuscula' + sLineBreak +
    'end;' + sLineBreak +
    '{ HACK: tercero }' + sLineBreak +
    'end.');
  Indexar(Crear('pend', LRaiz));

  LResultado := TBuscadorPendientes.Consultar(Filtro('', '', '', False));
  Assert.AreEqual(3, LResultado.Total, 'TODO, FIXME y HACK; la minúscula y la cadena no cuentan');
  Assert.AreEqual(1, LResultado.Recuentos[0], 'TODO');
  Assert.AreEqual(1, LResultado.Recuentos[1], 'FIXME');
  Assert.AreEqual(1, LResultado.Recuentos[2], 'HACK');
  Assert.AreEqual(0, LResultado.Recuentos[3], 'XXX');
  Assert.AreEqual(3, Integer(Length(LResultado.Items)));
  Assert.AreEqual('TODO', LResultado.Items[0].Marca, 'agrupado por marca');
  Assert.AreEqual('FIXME', LResultado.Items[1].Marca);
  Assert.AreEqual('HACK', LResultado.Items[2].Marca);
  Assert.AreEqual(4, LResultado.Items[0].Linea);
  Assert.AreEqual('primero', LResultado.Items[0].Texto);
  Assert.AreEqual('', LResultado.Items[0].Rutina, 'fuera de rutina');
  Assert.AreEqual(7, LResultado.Items[1].Linea);
  Assert.AreEqual('ana', LResultado.Items[1].Autor);
  Assert.AreEqual('X', LResultado.Items[1].Rutina, 'la línea 7 está dentro de X');
  Assert.AreEqual('pend', LResultado.Items[1].Raiz);
  Assert.IsFalse(LResultado.Truncado);
end;

procedure TTestsPendientesBD.CasillaIncluyeMinusculas;
var
  LRaiz: string;
  LResultado: TResultadoPendientes;
begin
  LRaiz := TPath.Combine(FRaiz, 'min');
  Escribir(TPath.Combine(LRaiz, 'min.pas'),
    'unit min;' + sLineBreak +
    '// TODO: uno' + sLineBreak +
    '// todo: dos' + sLineBreak +
    'end.');
  Indexar(Crear('min', LRaiz));

  LResultado := TBuscadorPendientes.Consultar(Filtro('', '', '', True));
  Assert.AreEqual(2, LResultado.Total);
  Assert.AreEqual(2, LResultado.Recuentos[0]);
  Assert.AreEqual('TODO', LResultado.Items[1].Marca, 'la minúscula sale como TODO');
  Assert.AreEqual('dos', LResultado.Items[1].Texto);
  LResultado := TBuscadorPendientes.Consultar(Filtro('', '', '', False));
  Assert.AreEqual(1, LResultado.Total);
end;

procedure TTestsPendientesBD.FiltroDeMarcaNoCambiaRecuentos;
var
  LRaiz: string;
  LResultado: TResultadoPendientes;
begin
  LRaiz := TPath.Combine(FRaiz, 'marca');
  Escribir(TPath.Combine(LRaiz, 'm.pas'),
    'unit m;' + sLineBreak +
    '// TODO: a' + sLineBreak +
    '// FIXME(bea): b' + sLineBreak +
    'end.');
  Indexar(Crear('marca', LRaiz));

  LResultado := TBuscadorPendientes.Consultar(Filtro('FIXME', '', '', False));
  Assert.AreEqual(1, LResultado.Total);
  Assert.AreEqual(1, Integer(Length(LResultado.Items)));
  Assert.AreEqual('bea', LResultado.Items[0].Autor);
  Assert.AreEqual(1, LResultado.Recuentos[0], 'el recuento de TODO no depende del filtro');
  Assert.AreEqual(1, LResultado.Recuentos[1]);
end;

procedure TTestsPendientesBD.FiltroDeRaizYDeCarpeta;
var
  LUno, LDos: string;
  LResultado: TResultadoPendientes;
begin
  LUno := TPath.Combine(FRaiz, 'uno');
  LDos := TPath.Combine(FRaiz, 'dos');
  Escribir(TPath.Combine(LUno, 'a.pas'), 'unit a;' + sLineBreak + '// TODO: a' + sLineBreak + 'end.');
  Escribir(TPath.Combine(LUno, 'sub\b.pas'), 'unit b;' + sLineBreak + '// TODO: b' + sLineBreak + 'end.');
  Escribir(TPath.Combine(LDos, 'c.pas'), 'unit c;' + sLineBreak + '// TODO: c' + sLineBreak + 'end.');
  Indexar(Crear('uno', LUno));
  Indexar(Crear('dos', LDos));

  LResultado := TBuscadorPendientes.Consultar(Filtro('', 'dos', '', False));
  Assert.AreEqual(1, LResultado.Total, 'solo la raíz dos');
  Assert.AreEqual('c', LResultado.Items[0].Texto);

  LResultado := TBuscadorPendientes.Consultar(Filtro('', '', 'sub', False));
  Assert.AreEqual(1, LResultado.Total, 'carpeta por nombre');
  Assert.AreEqual('b', LResultado.Items[0].Texto);

  LResultado := TBuscadorPendientes.Consultar(Filtro('', '', TPath.Combine(LUno, 'sub'), False));
  Assert.AreEqual(1, LResultado.Total, 'carpeta por ruta completa');
  Assert.AreEqual('b', LResultado.Items[0].Texto);

  LResultado := TBuscadorPendientes.Consultar(Filtro('', '', TPath.Combine(LUno, 'su'), False));
  Assert.AreEqual(0, LResultado.Total, 'una carpeta no incluye a otra con el mismo prefijo');
end;

procedure TTestsPendientesBD.Paginacion;
var
  LRaiz: string;
  LContenido: TStringBuilder;
  I: Integer;
  LResultado: TResultadoPendientes;
begin
  LRaiz := TPath.Combine(FRaiz, 'pag');
  LContenido := TStringBuilder.Create;
  try
    for I := 1 to 60 do
      LContenido.Append('// TODO: pendiente ').Append(I).AppendLine;
    Escribir(TPath.Combine(LRaiz, 'p.pas'), LContenido.ToString);
  finally
    LContenido.Free;
  end;
  Indexar(Crear('pag', LRaiz));

  LResultado := TBuscadorPendientes.Consultar(Filtro('', '', '', False, 1));
  Assert.AreEqual(60, LResultado.Total);
  Assert.AreEqual(50, Integer(Length(LResultado.Items)), 'página de 50');
  Assert.AreEqual(1, LResultado.Items[0].Linea);

  LResultado := TBuscadorPendientes.Consultar(Filtro('', '', '', False, 2));
  Assert.AreEqual(60, LResultado.Total);
  Assert.AreEqual(10, Integer(Length(LResultado.Items)));
  Assert.AreEqual(51, LResultado.Items[0].Linea);

  LResultado := TBuscadorPendientes.Consultar(Filtro('', '', '', False, 3));
  Assert.AreEqual(0, Integer(Length(LResultado.Items)), 'página vacía');
end;

procedure TTestsPendientesBD.ComentariosDeCodigoYCadenasNoSalen;
var
  LRaiz: string;
  LResultado: TResultadoPendientes;
begin
  LRaiz := TPath.Combine(FRaiz, 'codigo');
  Escribir(TPath.Combine(LRaiz, 'c.pas'),
    'unit c;' + sLineBreak +
    's := ''TODO'';' + sLineBreak +
    'TODO := 1;' + sLineBreak +
    'x := 2; // nada' + sLineBreak +
    'end.');
  Indexar(Crear('codigo', LRaiz));

  // FTS encuentra las líneas con la palabra; el filtro en Pascal las descarta.
  LResultado := TBuscadorPendientes.Consultar(Filtro('', '', '', True));
  Assert.AreEqual(0, LResultado.Total);
  Assert.AreEqual(0, Integer(Length(LResultado.Items)));
  Assert.IsFalse(LResultado.Truncado);
end;

procedure TTestsPendientesBD.AvisaSiSeAlcanzaElLimiteDeFilas;
var
  LRaiz: string;
  LContenido: TStringBuilder;
  I: Integer;
  LResultado: TResultadoPendientes;
begin
  LRaiz := TPath.Combine(FRaiz, 'limite');
  LContenido := TStringBuilder.Create;
  try
    for I := 1 to LimiteFilasPendientes + 1 do
      LContenido.Append('// TODO: n').Append(I).AppendLine;
    Escribir(TPath.Combine(LRaiz, 'l.pas'), LContenido.ToString);
  finally
    LContenido.Free;
  end;
  Indexar(Crear('limite', LRaiz));

  LResultado := TBuscadorPendientes.Consultar(Filtro('', '', '', False));
  Assert.IsTrue(LResultado.Truncado, 'más líneas que el límite de FTS');
  Assert.AreEqual(LimiteFilasPendientes, LResultado.Total, 'se cuentan solo las filas leídas');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsExtraerPendiente);
  TDUnitX.RegisterTestFixture(TTestsPendientesBD);

end.
