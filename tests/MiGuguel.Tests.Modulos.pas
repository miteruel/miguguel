// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Modulos;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsModulos = class
  public
    [Test] procedure BasicoSiempreEstaActivo;
    [Test] procedure SinPerfilEsTodos;
{$IFDEF SIN_REVISION}
    [Ignore('Requiere el grupo revision (perfil completo).')]
{$ENDIF}
    [Test] procedure UnaListaActivaSoloSusGrupos;
    [Test] procedure GrupoDesconocidoEsError;
    [Test] procedure RutaSeAsignaAsuGrupo;
    [Test] procedure CadaRutaDeUnGrupoEstaEnSuLista;
    [Test] procedure HerramientaSeAsignaASuGrupo;
{$IFDEF SIN_DOCUMENTACION}
    [Ignore('Requiere el grupo documentacion (perfil completo).')]
{$ENDIF}
    [Test] procedure DocumentacionEsUnGrupoPropio;
{$IFDEF SIN_DOCUMENTACION}
    [Ignore('Requiere el grupo documentacion (perfil completo).')]
{$ENDIF}
    [Test] procedure CompiladoYGruposDeLaApi;
  end;

implementation

uses
  System.SysUtils,
  System.IOUtils,
  System.RegularExpressions,
  MiGuguel.Nucleo.Modulos;

procedure TTestsModulos.BasicoSiempreEstaActivo;
begin
  Assert.IsTrue(TModulos.Activo('basico', 'revision'), 'basico no se puede desactivar');
end;

procedure TTestsModulos.SinPerfilEsTodos;
begin
  Assert.IsTrue(TModulos.Activo('revision', ''));
  Assert.IsTrue(TModulos.Activo('calidad', 'todos'));
  Assert.AreEqual('', TModulos.ErrorConfiguracion('todos'));
end;

procedure TTestsModulos.UnaListaActivaSoloSusGrupos;
begin
  Assert.IsTrue(TModulos.Activo('revision', 'basico,revision'));
  Assert.IsFalse(TModulos.Activo('calidad', 'basico,revision'));
  Assert.AreEqual('', TModulos.ErrorConfiguracion('revision, calidad'), 'los espacios no cuentan');
end;

procedure TTestsModulos.GrupoDesconocidoEsError;
begin
  Assert.IsTrue(TModulos.ErrorConfiguracion('revision,inventado') <> '');
end;

procedure TTestsModulos.RutaSeAsignaAsuGrupo;
begin
  Assert.AreEqual('revision', TModulos.GrupoDeRuta('rwDecisiones'));
  Assert.AreEqual('equipo', TModulos.GrupoDeRuta('rwParejas'));
  Assert.AreEqual('basico', TModulos.GrupoDeRuta('rwInicio'), 'lo que no está en un grupo es básico');
  Assert.AreEqual('atlas', TModulos.GrupoDeRuta('rwAtlas'), 'la página del plugin Atlas es de su grupo');
  Assert.AreEqual('atlas', TModulos.GrupoDeRuta('rwAtlasRevisar'));
end;

procedure TTestsModulos.CadaRutaDeUnGrupoEstaEnSuLista;
var
  LWeb, LArchivo, LGrupo, LRuta, LMal: string;
  LCoincidencia: TMatch;
  LRutas: Integer;
begin
  // Una ruta de MiGuguel.Web.Rutas.<Grupo>.pas que falte en la lista de su grupo (TModulos) cuenta como básica: se sirve
  // aunque Modulos deje el grupo fuera. Pasó con /relaciones, /arbol-clases, /uso-mcp, /tareas y veinticuatro más.
  LWeb := TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), '..\src\Web'));
  Assert.IsTrue(TDirectory.Exists(LWeb), 'no encuentro src\Web junto a las pruebas: ' + LWeb);
  LMal := '';
  LRutas := 0;
  for LArchivo in TDirectory.GetFiles(LWeb, 'MiGuguel.Web.Rutas.*.pas') do
  begin
    LGrupo := LowerCase(Copy(TPath.GetFileNameWithoutExtension(LArchivo), Length('MiGuguel.Web.Rutas.') + 1, MaxInt));
    // TuGuguel no es un grupo de Modulos: sus páginas son del perfil básico.
    if (LGrupo = '') or (LGrupo = 'tuguguel') then
      Continue;
    for LCoincidencia in TRegEx.Matches(TFile.ReadAllText(LArchivo, TEncoding.UTF8), 'Definir\([^)]*?(rw\w+)\)') do
    begin
      Inc(LRutas);
      LRuta := LCoincidencia.Groups[1].Value;
      if TModulos.GrupoDeRuta(LRuta) <> LGrupo then
        LMal := LMal + ' ' + LRuta + ' (' + LGrupo + ', sale ' + TModulos.GrupoDeRuta(LRuta) + ')';
    end;
  end;
  Assert.IsTrue(LRutas > 100, 'se esperaban más de 100 rutas de grupos y salen ' + IntToStr(LRutas));
  Assert.AreEqual('', LMal, 'rutas que no están en la lista de su grupo');
end;

procedure TTestsModulos.HerramientaSeAsignaASuGrupo;
begin
  Assert.AreEqual('basico', TModulos.GrupoDeHerramienta('search_code'));
  Assert.AreEqual('calidad', TModulos.GrupoDeHerramienta('sin_prueba'));
  Assert.AreEqual('coordinacion', TModulos.GrupoDeHerramienta('enviar'));
  Assert.AreEqual('basico', TModulos.GrupoDeHerramienta('herramienta_nueva'));
end;

procedure TTestsModulos.DocumentacionEsUnGrupoPropio;
begin
  Assert.AreEqual('documentacion', TModulos.GrupoDeRuta('rwDocumentacion'));
  Assert.AreEqual('documentacion', TModulos.GrupoDeHerramienta('documentacion_huerfana'));
  Assert.IsFalse(TModulos.Activo('documentacion', 'calidad'), 'un grupo no activa a otro');
  Assert.IsTrue(TModulos.Activo('documentacion', 'documentacion'));
  Assert.AreEqual('', TModulos.ErrorConfiguracion('documentacion'), 'compilado en las pruebas: es valido');
end;

procedure TTestsModulos.CompiladoYGruposDeLaApi;
var
  LGrupos: TArray<string>;
begin
  Assert.IsTrue(TModulos.Compilado('basico'));
  Assert.IsTrue(TModulos.Compilado('documentacion'), 'las pruebas se compilan con todos los grupos');
  LGrupos := TModulos.Grupos;
  Assert.AreEqual('basico', LGrupos[0], 'basico va el primero');
  Assert.IsTrue(TModulos.Compilado('gugullm'), 'las pruebas se compilan con todos los grupos');
  Assert.IsTrue(TModulos.Compilado('pastree'), 'el plugin pastree también entra en las pruebas');
  Assert.IsTrue(TModulos.Compilado('makerai') = (TModulos.ErrorConfiguracion('makerai') = ''),
    'makerai: compilado si y solo si Modulos lo admite');
  Assert.IsTrue(TModulos.Compilado('atlas'), 'el plugin Atlas también entra en las pruebas');
  Assert.AreEqual(11, Integer(Length(LGrupos)), 'basico mas diez grupos');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsModulos);

end.
