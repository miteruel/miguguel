// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.DondeVaEsto;

// donde_va_esto: las palabras clave de la descripción (pura) y la propuesta de capa sobre un índice real.

interface

uses
  DUnitX.TestFramework,
  MiGuguel.Tests.BaseIndice;

type
  [TestFixture]
  TTestsPalabrasDeDescripcion = class
  public
    [Test] procedure QuitaAcentosVaciasYRecorta;
    [Test] procedure NoRepiteNiPasaDeOcho;
    [Test] procedure UnaDescripcionSoloDeVaciasNoTienePalabras;
    [Test] procedure ElVocabularioDeCapaUsaLasMismasRaices;
  end;

  [TestFixture]
  TTestsDondeVaEsto = class(TBaseIndice)
  strict private
    FTrabajo: Integer;
  protected
    procedure Montar; override;
  public
    [Test] procedure GuardarEnLaBaseVaEnDatos;
    [Test] procedure ResponderPeticionesVaEnWeb;
    [Test] procedure BuscarPorContenidoVaEnBusqueda;
    [Test] procedure ProponeLaUnidadParecida;
    [Test] procedure ElContenidoAyudaCuandoElNombreNoCasa;
    [Test] procedure LoQueNoSePareceNoProponeNada;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Busqueda.DondeVaEsto;

function Une(const APalabras: TArray<string>): string;
begin
  Result := string.Join(',', APalabras);
end;

{ TTestsPalabrasDeDescripcion }

procedure TTestsPalabrasDeDescripcion.QuitaAcentosVaciasYRecorta;
begin
  Assert.AreEqual('guard,halla,cache,base,datos',
    Une(TDondeVaEsto.Palabras('Guardar los hallazgos de la caché en la base de datos')));
end;

procedure TTestsPalabrasDeDescripcion.NoRepiteNiPasaDeOcho;
begin
  Assert.AreEqual('indic', Une(TDondeVaEsto.Palabras('Índice índice ÍNDICE')), 'sin repetir ni acentos');
  Assert.AreEqual(8, Integer(Length(TDondeVaEsto.Palabras('uno1 dos22 tres33 cuatro cinco seis77 siete88 ocho99 nueve00 diez11'))),
    'como mucho ocho');
end;

procedure TTestsPalabrasDeDescripcion.UnaDescripcionSoloDeVaciasNoTienePalabras;
begin
  Assert.AreEqual(0, Integer(Length(TDondeVaEsto.Palabras('crear una nueva rutina para el código'))));
end;

procedure TTestsPalabrasDeDescripcion.ElVocabularioDeCapaUsaLasMismasRaices;
var
  LPalabras: TArray<string>;
begin
  // Las raíces salen de Palabras: «pantalla» y «página» se recortan a cinco letras y sin acentos.
  LPalabras := TDondeVaEsto.Palabras('pantalla página formulario dfm guardar');
  Assert.AreEqual('Web', TDondeVaEsto.CapaDeLaPalabra(LPalabras[0]));
  Assert.AreEqual('Web', TDondeVaEsto.CapaDeLaPalabra(LPalabras[1]));
  Assert.AreEqual('', TDondeVaEsto.CapaDeLaPalabra(LPalabras[2]), 'formulario vale para Web y para Parsers: no es de ninguna');
  Assert.AreEqual('Parsers', TDondeVaEsto.CapaDeLaPalabra(LPalabras[3]));
  Assert.AreEqual('', TDondeVaEsto.CapaDeLaPalabra(LPalabras[4]), 'guardar vale para varias capas');
  Assert.AreEqual('Datos', TDondeVaEsto.CapaDeLaPalabra('base'));
  Assert.AreEqual('', TDondeVaEsto.CapaDeLaPalabra('bas'), 'una raíz tiene que coincidir entera');
end;

{ TTestsDondeVaEsto }

procedure TTestsDondeVaEsto.Montar;
begin
  Escribir(Raiz + '\proy\MiGuguel.Datos.Hallazgos.pas', 'unit MiGuguel.Datos.Hallazgos;' + sLineBreak + 'interface' + sLineBreak +
    'procedure GuardarHallazgo;' + sLineBreak + 'implementation' + sLineBreak + 'procedure GuardarHallazgo;' + sLineBreak +
    'begin' + sLineBreak + 'end;' + sLineBreak + 'end.');
  Escribir(Raiz + '\proy\MiGuguel.Web.Rutas.pas', 'unit MiGuguel.Web.Rutas;' + sLineBreak + 'interface' + sLineBreak +
    'procedure EnrutarPeticion;' + sLineBreak + 'implementation' + sLineBreak + 'procedure EnrutarPeticion;' + sLineBreak +
    'begin' + sLineBreak + 'end;' + sLineBreak + 'end.');
  Escribir(Raiz + '\proy\MiGuguel.Busqueda.Buscador.pas', 'unit MiGuguel.Busqueda.Buscador;' + sLineBreak + 'interface' + sLineBreak +
    'procedure BuscarPorContenido;' + sLineBreak + 'implementation' + sLineBreak + 'procedure BuscarPorContenido;' + sLineBreak +
    'begin' + sLineBreak + 'end;' + sLineBreak + 'end.');
  // Ni su nombre ni sus símbolos dicen «reclamar»: solo su comentario.
  Escribir(Raiz + '\proy\MiGuguel.Datos.Coordinacion.pas', 'unit MiGuguel.Datos.Coordinacion;' + sLineBreak + 'interface' + sLineBreak +
    '// Quien ha reclamado un archivo para editarlo' + sLineBreak + 'procedure Marcar;' + sLineBreak + 'implementation' + sLineBreak +
    'procedure Marcar;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + 'end.');
  FTrabajo := CrearEIndexar('proy', Raiz + '\proy', ['pas']);
end;

procedure TTestsDondeVaEsto.GuardarEnLaBaseVaEnDatos;
var
  LPropuesta: TPropuestaSitio;
begin
  LPropuesta := TDondeVaEsto.Proponer(FTrabajo, 'guardar los hallazgos en la base');
  Assert.IsTrue(Integer(Length(LPropuesta.Capas)) >= 1, 'hay alguna capa');
  Assert.AreEqual('Datos', LPropuesta.Capas[0].Capa);
end;

procedure TTestsDondeVaEsto.ResponderPeticionesVaEnWeb;
var
  LPropuesta: TPropuestaSitio;
begin
  LPropuesta := TDondeVaEsto.Proponer(FTrabajo, 'enrutar las peticiones web');
  Assert.IsTrue(Integer(Length(LPropuesta.Capas)) >= 1, 'hay alguna capa');
  Assert.AreEqual('Web', LPropuesta.Capas[0].Capa);
end;

procedure TTestsDondeVaEsto.BuscarPorContenidoVaEnBusqueda;
var
  LPropuesta: TPropuestaSitio;
begin
  LPropuesta := TDondeVaEsto.Proponer(FTrabajo, 'buscar un texto por contenido');
  Assert.IsTrue(Integer(Length(LPropuesta.Capas)) >= 1, 'hay alguna capa');
  Assert.AreEqual('Busqueda', LPropuesta.Capas[0].Capa);
end;

procedure TTestsDondeVaEsto.ProponeLaUnidadParecida;
var
  LPropuesta: TPropuestaSitio;
begin
  LPropuesta := TDondeVaEsto.Proponer(FTrabajo, 'guardar hallazgos');
  Assert.IsTrue(Integer(Length(LPropuesta.Unidades)) >= 1);
  Assert.AreEqual('MiGuguel.Datos.Hallazgos', LPropuesta.Unidades[0].Unidad);
  Assert.IsTrue(Pos('halla', LPropuesta.Unidades[0].Palabras) > 0, 'dice qué palabra casó');
end;

procedure TTestsDondeVaEsto.ElContenidoAyudaCuandoElNombreNoCasa;
var
  LPropuesta: TPropuestaSitio;
begin
  LPropuesta := TDondeVaEsto.Proponer(FTrabajo, 'quién reclamó el archivo');
  Assert.IsTrue(Integer(Length(LPropuesta.Unidades)) >= 1);
  Assert.AreEqual('MiGuguel.Datos.Coordinacion', LPropuesta.Unidades[0].Unidad, 'la encuentra por su comentario');
end;

procedure TTestsDondeVaEsto.LoQueNoSePareceNoProponeNada;
var
  LPropuesta: TPropuestaSitio;
begin
  LPropuesta := TDondeVaEsto.Proponer(FTrabajo, 'zzzqqq xyzzy');
  Assert.AreEqual(0, Integer(Length(LPropuesta.Capas)));
  Assert.AreEqual(0, Integer(Length(LPropuesta.Unidades)));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsPalabrasDeDescripcion);
  TDUnitX.RegisterTestFixture(TTestsDondeVaEsto);

end.