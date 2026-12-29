// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Multimedia;

// Visor multimedia: clasificacion de extensiones, busqueda en la carpeta de un trabajo, validacion de las rutas que
// envia el cliente, interpretacion de la cabecera Range y las dos paginas (/multimedia y /multimedia/archivo).

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client;

type
  [TestFixture]
  TTestsMultimedia = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FVacia: string;
    FConexion: TFDConnection;
    FTrabajo: Integer;
    FTrabajoVacio: Integer;
    function Pedir(const ARuta, AConsulta, ARango: string; out AEstado: Integer; out ATamano: Int64;
      out ACabeceras: string; out AContenido: string): string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure LasExtensionesSeClasificanPorTipo;
    [Test] procedure ElTipoMimeSeAjustaALaExtension;
    [Test] procedure BuscarEncuentraSoloMultimediaOrdenadaPorTipo;
    [Test] procedure BuscarRespetaLasExclusionesDelTrabajo;
    [Test] procedure ResolverRutaAceptaUnFicheroMultimediaDeLaRaiz;
    [Test] procedure ResolverRutaRechazaLoQueSaleDeLaRaiz;
    [Test] procedure ResolverRutaRechazaLoQueNoEsMultimediaOLoExcluido;
    [Test] procedure RangoInterpretaLasFormasDeLaCabecera;
    [Test] procedure RangoIgnoraLoQueNoEntiende;

    [Test] procedure LaPaginaMuestraVideoSonidoEImagen;
    [Test] procedure LaPaginaDiceQueNoHayMultimedia;
    [Test] procedure ElArchivoSeSirveEnteroYAnunciaRangos;
    [Test] procedure ElArchivoConRangoDa206ConElTrozo;
    [Test] procedure ElArchivoConRangoFueraDeLimiteDa416;
    [Test] procedure UnaRutaPeligrosaDa404;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.NetEncoding,
  System.SysUtils,
  MiGuguel.Busqueda.Multimedia,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Tests.WebFalso,
  MiGuguel.Web.Controladores.Multimedia;

const
  RutaDllRelativa = '..\sqlite3.dll';
  TamanoVideo = 100;

procedure TTestsMultimedia.Preparar;
var
  LBytes: TBytes;
  I: Integer;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-multimedia-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'con');
  FVacia := TPath.Combine(FCarpeta, 'vacia');
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'sub'));
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'privado'));
  TDirectory.CreateDirectory(FVacia);
  // Un "video" de 100 bytes con valores distintos, para comprobar que un rango devuelve los bytes pedidos.
  SetLength(LBytes, TamanoVideo);
  for I := 0 to TamanoVideo - 1 do
    LBytes[I] := Byte(I);
  TFile.WriteAllBytes(TPath.Combine(FRaiz, 'v.mp4'), LBytes);
  TFile.WriteAllBytes(TPath.Combine(FRaiz, 'sub\a.mp3'), LBytes);
  TFile.WriteAllBytes(TPath.Combine(FRaiz, 'sub\i.PNG'), LBytes);
  TFile.WriteAllBytes(TPath.Combine(FRaiz, 'privado\secreto.mp4'), LBytes);
  TFile.WriteAllText(TPath.Combine(FRaiz, 'nota.txt'), 'no es multimedia');
  TFile.WriteAllText(TPath.Combine(FVacia, 'solo.pas'), 'unit solo; interface implementation end.');

  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FTrabajo := TRepositorioTrabajos.Crear(FConexion, 'con', FRaiz, ['pas'], ['privado'], 1024 * 1024);
  FTrabajoVacio := TRepositorioTrabajos.Crear(FConexion, 'vacia', FVacia, ['pas'], [], 1024 * 1024);
end;

procedure TTestsMultimedia.Limpiar;
begin
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

/// <summary>
/// Hace una peticion GET al controlador y devuelve el estado, el tamano del flujo (si lo hay), las cabeceras
/// personalizadas y el contenido del flujo como texto Latin-1 (para comparar bytes).
/// </summary>
function TTestsMultimedia.Pedir(const ARuta, AConsulta, ARango: string; out AEstado: Integer; out ATamano: Int64;
  out ACabeceras: string; out AContenido: string): string;
var
  LPeticion: TPeticionFalsa;
  LRespuesta: TRespuestaFalsa;
  LBytes: TBytes;
begin
  ATamano := -1;
  AContenido := '';
  LPeticion := TPeticionFalsa.Crear('GET', ARuta, AConsulta, '');
  LPeticion.Rango := ARango;
  LRespuesta := TRespuestaFalsa.Crear(LPeticion);
  try
    TControladorMultimedia.Archivo(LPeticion, LRespuesta);
    AEstado := LRespuesta.StatusCode;
    ACabeceras := LRespuesta.CustomHeaders.Text;
    Result := LRespuesta.Content;
    if LRespuesta.ContentStream <> nil then
    begin
      ATamano := LRespuesta.ContentStream.Size;
      SetLength(LBytes, ATamano);
      LRespuesta.ContentStream.Position := 0;
      if ATamano > 0 then
        LRespuesta.ContentStream.ReadBuffer(LBytes[0], ATamano);
      AContenido := TEncoding.ANSI.GetString(LBytes);
    end;
  finally
    LRespuesta.Free;
    LPeticion.Free;
  end;
end;

procedure TTestsMultimedia.LasExtensionesSeClasificanPorTipo;
var
  LTipo: TTipoMedia;
begin
  Assert.IsTrue(TMultimedia.TipoDe('mp4', LTipo) and (LTipo = tmVideo));
  Assert.IsTrue(TMultimedia.TipoDe('.WEBM', LTipo) and (LTipo = tmVideo), 'con punto y en mayusculas');
  Assert.IsTrue(TMultimedia.TipoDe('.mp3', LTipo) and (LTipo = tmAudio));
  Assert.IsTrue(TMultimedia.TipoDe('flac', LTipo) and (LTipo = tmAudio));
  Assert.IsTrue(TMultimedia.TipoDe('png', LTipo) and (LTipo = tmImagen));
  Assert.IsTrue(TMultimedia.TipoDe('SVG', LTipo) and (LTipo = tmImagen));
  Assert.IsFalse(TMultimedia.TipoDe('pas', LTipo));
  Assert.IsFalse(TMultimedia.TipoDe('exe', LTipo));
  Assert.IsFalse(TMultimedia.TipoDe('', LTipo));
end;

procedure TTestsMultimedia.ElTipoMimeSeAjustaALaExtension;
begin
  Assert.AreEqual('video/mp4', TMultimedia.TipoMime('.mp4'));
  Assert.AreEqual('audio/mpeg', TMultimedia.TipoMime('MP3'));
  Assert.AreEqual('image/svg+xml', TMultimedia.TipoMime('svg'));
  Assert.AreEqual('image/jpeg', TMultimedia.TipoMime('jpeg'));
  Assert.AreEqual('application/octet-stream', TMultimedia.TipoMime('xyz'));
end;

procedure TTestsMultimedia.BuscarEncuentraSoloMultimediaOrdenadaPorTipo;
var
  LMedios: TArray<TArchivoMedia>;
begin
  LMedios := TMultimedia.Buscar(FRaiz, []);
  // v.mp4, privado\secreto.mp4 (sin exclusiones se ve), sub\a.mp3 y sub\i.PNG; nota.txt no.
  Assert.AreEqual(4, Integer(Length(LMedios)));
  Assert.IsTrue(LMedios[0].Tipo = tmVideo, 'primero los videos');
  Assert.IsTrue(LMedios[2].Tipo = tmAudio, 'luego el sonido');
  Assert.IsTrue(LMedios[3].Tipo = tmImagen, 'y las imagenes');
  Assert.AreEqual('privado\secreto.mp4', LMedios[0].Ruta, 'ruta relativa a la raiz, ordenada');
  Assert.AreEqual('v.mp4', LMedios[1].Ruta);
  Assert.AreEqual('i.PNG', LMedios[3].Nombre);
  Assert.AreEqual(Int64(TamanoVideo), LMedios[1].Bytes);
end;

procedure TTestsMultimedia.BuscarRespetaLasExclusionesDelTrabajo;
var
  LMedios: TArray<TArchivoMedia>;
  LMedia: TArchivoMedia;
begin
  LMedios := TMultimedia.Buscar(FRaiz, ['privado']);
  Assert.AreEqual(3, Integer(Length(LMedios)));
  for LMedia in LMedios do
    Assert.IsFalse(LMedia.Ruta.Contains('privado'), LMedia.Ruta);
  Assert.AreEqual(0, Integer(Length(TMultimedia.Buscar(FVacia, []))), 'una carpeta sin multimedia');
  Assert.AreEqual(0, Integer(Length(TMultimedia.Buscar(TPath.Combine(FCarpeta, 'noexiste'), []))));
end;

procedure TTestsMultimedia.ResolverRutaAceptaUnFicheroMultimediaDeLaRaiz;
var
  LRuta: string;
begin
  Assert.IsTrue(TMultimedia.ResolverRuta(FRaiz, ['privado'], 'v.mp4', LRuta));
  Assert.AreEqual(TPath.Combine(FRaiz, 'v.mp4'), LRuta);
  Assert.IsTrue(TMultimedia.ResolverRuta(FRaiz, ['privado'], 'sub\i.PNG', LRuta));
  Assert.IsTrue(TMultimedia.ResolverRuta(FRaiz, ['privado'], 'sub/a.mp3', LRuta), 'con barra normal tambien');
end;

procedure TTestsMultimedia.ResolverRutaRechazaLoQueSaleDeLaRaiz;
var
  LRuta, LMala: string;
begin
  // Un fichero multimedia que existe fuera de la raiz: la validacion debe impedir llegar a el.
  TFile.WriteAllBytes(TPath.Combine(FCarpeta, 'fuera.mp4'), [1, 2, 3]);
  for LMala in ['..\fuera.mp4', 'sub\..\..\fuera.mp4', '../fuera.mp4', TPath.Combine(FCarpeta, 'fuera.mp4'),
    '\fuera.mp4', '\\servidor\recurso\fuera.mp4', 'C:fuera.mp4', 'v.mp4:flujo', '.\v.mp4', 'sub\\a.mp3', ''] do
    Assert.IsFalse(TMultimedia.ResolverRuta(FRaiz, [], LMala, LRuta), 'debe rechazar: ' + LMala);
  Assert.AreEqual('', LRuta, 'sin ruta cuando se rechaza');
end;

procedure TTestsMultimedia.ResolverRutaRechazaLoQueNoEsMultimediaOLoExcluido;
var
  LRuta: string;
begin
  Assert.IsFalse(TMultimedia.ResolverRuta(FRaiz, [], 'nota.txt', LRuta), 'no es multimedia');
  Assert.IsFalse(TMultimedia.ResolverRuta(FRaiz, [], 'noexiste.mp4', LRuta), 'no existe');
  Assert.IsFalse(TMultimedia.ResolverRuta(FRaiz, [], 'sub', LRuta), 'una carpeta');
  Assert.IsFalse(TMultimedia.ResolverRuta(FRaiz, ['privado'], 'privado\secreto.mp4', LRuta), 'carpeta excluida');
  Assert.IsTrue(TMultimedia.ResolverRuta(FRaiz, [], 'privado\secreto.mp4', LRuta), 'sin la exclusion si se sirve');
end;

procedure TTestsMultimedia.RangoInterpretaLasFormasDeLaCabecera;
var
  LInicio, LFin: Int64;
begin
  Assert.IsTrue(TMultimedia.Rango('bytes=10-19', 100, LInicio, LFin) = rrValido);
  Assert.AreEqual(Int64(10), LInicio);
  Assert.AreEqual(Int64(19), LFin);

  Assert.IsTrue(TMultimedia.Rango('bytes=90-', 100, LInicio, LFin) = rrValido, 'abierto por el final');
  Assert.AreEqual(Int64(90), LInicio);
  Assert.AreEqual(Int64(99), LFin);

  Assert.IsTrue(TMultimedia.Rango('bytes=-10', 100, LInicio, LFin) = rrValido, 'los ultimos diez');
  Assert.AreEqual(Int64(90), LInicio);
  Assert.AreEqual(Int64(99), LFin);

  Assert.IsTrue(TMultimedia.Rango('bytes=-500', 100, LInicio, LFin) = rrValido, 'mas de lo que hay: todo');
  Assert.AreEqual(Int64(0), LInicio);

  Assert.IsTrue(TMultimedia.Rango('bytes=50-5000', 100, LInicio, LFin) = rrValido, 'el final se recorta');
  Assert.AreEqual(Int64(99), LFin);

  Assert.IsTrue(TMultimedia.Rango('BYTES=0-0', 100, LInicio, LFin) = rrValido, 'un solo byte');
  Assert.AreEqual(Int64(0), LFin);

  Assert.IsTrue(TMultimedia.Rango('bytes=100-', 100, LInicio, LFin) = rrNoSatisfacible, 'empieza donde acaba');
  Assert.IsTrue(TMultimedia.Rango('bytes=-0', 100, LInicio, LFin) = rrNoSatisfacible, 'cero ultimos bytes');
end;

procedure TTestsMultimedia.RangoIgnoraLoQueNoEntiende;
var
  LInicio, LFin: Int64;
begin
  Assert.IsTrue(TMultimedia.Rango('', 100, LInicio, LFin) = rrNinguno);
  Assert.IsTrue(TMultimedia.Rango('items=0-5', 100, LInicio, LFin) = rrNinguno, 'otra unidad');
  Assert.IsTrue(TMultimedia.Rango('bytes=0-5,10-20', 100, LInicio, LFin) = rrNinguno, 'varios rangos: se sirve entero');
  Assert.IsTrue(TMultimedia.Rango('bytes=20-10', 100, LInicio, LFin) = rrNinguno, 'final antes que el principio');
  Assert.IsTrue(TMultimedia.Rango('bytes=abc-', 100, LInicio, LFin) = rrNinguno);
  Assert.IsTrue(TMultimedia.Rango('bytes=5', 100, LInicio, LFin) = rrNinguno);
  Assert.IsTrue(TMultimedia.Rango('bytes=0-5', 0, LInicio, LFin) = rrNinguno, 'fichero vacio');
end;

procedure TTestsMultimedia.LaPaginaMuestraVideoSonidoEImagen;
var
  LHtml: string;
begin
  LHtml := TControladorMultimedia.Cuerpo(FTrabajo);
  Assert.IsTrue(LHtml.Contains('<video controls'), 'reproductor de video');
  Assert.IsTrue(LHtml.Contains('<audio controls'), 'reproductor de sonido');
  Assert.IsTrue(LHtml.Contains('<img loading="lazy"'), 'imagen');
  Assert.IsTrue(LHtml.Contains('/multimedia/archivo?trabajo=' + IntToStr(FTrabajo) + '&amp;ruta=v.mp4'), 'enlace al fichero');
  Assert.IsFalse(LHtml.Contains('secreto'), 'la carpeta excluida del trabajo no se muestra');
  Assert.IsFalse(LHtml.Contains('nota.txt'), 'solo multimedia');
end;

procedure TTestsMultimedia.LaPaginaDiceQueNoHayMultimedia;
var
  LHtml: string;
begin
  LHtml := TControladorMultimedia.Cuerpo(FTrabajoVacio);
  Assert.IsTrue(LHtml.Contains('No hay im'), LHtml);
  Assert.IsFalse(LHtml.Contains('<video'), LHtml);
  // Sin trabajo, la lista de trabajos con su enlace; con uno que no existe, un aviso.
  LHtml := TControladorMultimedia.Cuerpo(0);
  Assert.IsTrue(LHtml.Contains('/multimedia?trabajo=' + IntToStr(FTrabajo)), LHtml);
  Assert.IsTrue(TControladorMultimedia.Cuerpo(9999).Contains('No hay ning'));
end;

procedure TTestsMultimedia.ElArchivoSeSirveEnteroYAnunciaRangos;
var
  LEstado: Integer;
  LTamano: Int64;
  LCabeceras, LContenido: string;
begin
  Pedir('/multimedia/archivo', 'trabajo=' + IntToStr(FTrabajo) + '&ruta=v.mp4', '', LEstado, LTamano, LCabeceras, LContenido);
  Assert.AreEqual(200, LEstado);
  Assert.AreEqual(Int64(TamanoVideo), LTamano);
  Assert.IsTrue(LCabeceras.Contains('Accept-Ranges=bytes'), LCabeceras);
  Assert.IsTrue(LCabeceras.Contains('nosniff'), LCabeceras);
end;

procedure TTestsMultimedia.ElArchivoConRangoDa206ConElTrozo;
var
  LEstado: Integer;
  LTamano: Int64;
  LCabeceras, LContenido: string;
begin
  Pedir('/multimedia/archivo', 'trabajo=' + IntToStr(FTrabajo) + '&ruta=v.mp4', 'bytes=10-19', LEstado, LTamano,
    LCabeceras, LContenido);
  Assert.AreEqual(206, LEstado);
  Assert.AreEqual(Int64(10), LTamano);
  Assert.IsTrue(LCabeceras.Contains('Content-Range=bytes 10-19/100'), LCabeceras);
  Assert.AreEqual(10, Integer(Ord(LContenido[1])), 'el primer byte del trozo es el 10 del fichero');
  Assert.AreEqual(19, Integer(Ord(LContenido[10])));
end;

procedure TTestsMultimedia.ElArchivoConRangoFueraDeLimiteDa416;
var
  LEstado: Integer;
  LTamano: Int64;
  LCabeceras, LContenido: string;
begin
  Pedir('/multimedia/archivo', 'trabajo=' + IntToStr(FTrabajo) + '&ruta=v.mp4', 'bytes=500-', LEstado, LTamano,
    LCabeceras, LContenido);
  Assert.AreEqual(416, LEstado);
  Assert.IsTrue(LCabeceras.Contains('Content-Range=bytes */100'), LCabeceras);
end;

procedure TTestsMultimedia.UnaRutaPeligrosaDa404;
var
  LEstado: Integer;
  LTamano: Int64;
  LCabeceras, LContenido, LMala: string;
begin
  TFile.WriteAllBytes(TPath.Combine(FCarpeta, 'fuera.mp4'), [1, 2, 3]);
  for LMala in ['..\fuera.mp4', 'nota.txt', 'noexiste.mp4', TPath.Combine(FCarpeta, 'fuera.mp4')] do
  begin
    Pedir('/multimedia/archivo', 'trabajo=' + IntToStr(FTrabajo) + '&ruta=' + TNetEncoding.URL.Encode(LMala), '', LEstado,
      LTamano, LCabeceras, LContenido);
    Assert.AreEqual(404, LEstado, LMala);
  end;
  Pedir('/multimedia/archivo', 'trabajo=9999&ruta=v.mp4', '', LEstado, LTamano, LCabeceras, LContenido);
  Assert.AreEqual(404, LEstado, 'un trabajo que no existe');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsMultimedia);

end.
