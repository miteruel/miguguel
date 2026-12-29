// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.McpContrato;

interface

uses
  DUnitX.TestFramework;

type
  /// <summary>
  /// Contrato de las herramientas MCP: cada una tiene nombre único, descripción útil y un esquema de argumentos
  /// coherente. Comprueba la lista que ve el cliente; no ejecuta las herramientas.
  /// </summary>
  [TestFixture]
  TTestsMcpContrato = class
  public
    [Test] procedure NombresUnicosEnMinusculas;
    [Test] procedure CadaHerramientaTieneDescripcionUtil;
    [Test] procedure ElEsquemaEsUnObjetoConSusPropiedades;
    [Test] procedure LosArgumentosObligatoriosEstanDeclarados;
    [Test] procedure CadaHerramientaTieneAnotaciones;
    [Test] procedure CadaFichaDelCatalogoEsUnaHerramientaListada;
    [Test] procedure CadaHerramientaListadaTieneSuFicha;
    [Test] procedure CadaFichaDeclaraRiesgoConfirmacionYPermisos;
    [Test] procedure ElEsquemaPideConfirmarSoloSiLaFichaLoDeclara;
    [Test] procedure LoAltoOCriticoSinConfirmacionEsUnaDeudaConocida;
    [Test] procedure ToolsListLlevaElGobiernoDeCadaHerramienta;
    [Test] procedure CadaHerramientaDeclaraSusCodigosDeError;
    [Test] procedure LosErroresSeClasificanPorSuTexto;
    [Test] procedure LosEsquemasDeSalidaSonObjetosConSusObligatorios;
  end;

implementation

uses
  System.Generics.Collections,
  System.JSON,
  System.SysUtils,
  MiGuguel.Nucleo.Herramientas,
  MiGuguel.Nucleo.ErroresMcp,
  MiGuguel.Web.Mcp;

/// <summary>Las herramientas de la lista, para recorrerlas en cada prueba.</summary>
function Herramientas(out ALista: TJSONObject): TJSONArray;
begin
  ALista := ListaHerramientas;
  Result := ALista.GetValue('tools') as TJSONArray;
  Assert.IsNotNull(Result, 'La lista debe tener un array «tools»');
  Assert.IsTrue(Result.Count > 0, 'Debe haber herramientas');
end;

/// <summary>True si el valor de la clave de las anotaciones existe y es un booleano.</summary>
function EsBooleano(AAnotaciones: TJSONObject; const AClave: string): Boolean;
begin
  Result := AAnotaciones.GetValue(AClave) is TJSONBool;
end;

procedure TTestsMcpContrato.NombresUnicosEnMinusculas;
var
  LLista: TJSONObject;
  LTools: TJSONArray;
  LTool: TJSONValue;
  LNombres: TDictionary<string, Boolean>;
  LNombre: string;
begin
  LTools := Herramientas(LLista);
  LNombres := TDictionary<string, Boolean>.Create;
  try
    for LTool in LTools do
    begin
      LNombre := (LTool as TJSONObject).GetValue('name').Value;
      Assert.IsTrue(LNombre <> '', 'Una herramienta no tiene nombre');
      Assert.IsTrue(LNombre = LowerCase(LNombre), LNombre + ': el nombre debe ir en minúsculas');
      Assert.IsFalse(LNombres.ContainsKey(LNombre), LNombre + ': nombre repetido');
      LNombres.Add(LNombre, True);
    end;
  finally
    LNombres.Free;
    LLista.Free;
  end;
end;

procedure TTestsMcpContrato.CadaHerramientaTieneDescripcionUtil;
var
  LLista: TJSONObject;
  LTools: TJSONArray;
  LTool: TJSONValue;
  LNombre, LDescripcion: string;
begin
  LTools := Herramientas(LLista);
  try
    for LTool in LTools do
    begin
      LNombre := (LTool as TJSONObject).GetValue('name').Value;
      LDescripcion := (LTool as TJSONObject).GetValue('description').Value;
      // Una descripción de pocas palabras no dice al cliente cuándo usar la herramienta.
      Assert.IsTrue(Length(LDescripcion) >= 30, LNombre + ': la descripción es demasiado corta');
    end;
  finally
    LLista.Free;
  end;
end;

procedure TTestsMcpContrato.ElEsquemaEsUnObjetoConSusPropiedades;
var
  LLista: TJSONObject;
  LTools: TJSONArray;
  LTool: TJSONValue;
  LNombre: string;
  LEsquema: TJSONObject;
begin
  LTools := Herramientas(LLista);
  try
    for LTool in LTools do
    begin
      LNombre := (LTool as TJSONObject).GetValue('name').Value;
      LEsquema := (LTool as TJSONObject).GetValue('inputSchema') as TJSONObject;
      Assert.IsNotNull(LEsquema, LNombre + ': falta inputSchema');
      Assert.AreEqual('object', LEsquema.GetValue('type').Value, LNombre + ': el esquema debe ser un objeto');
      Assert.IsNotNull(LEsquema.GetValue('properties') as TJSONObject, LNombre + ': faltan properties');
    end;
  finally
    LLista.Free;
  end;
end;

procedure TTestsMcpContrato.LosArgumentosObligatoriosEstanDeclarados;
var
  LLista: TJSONObject;
  LTools: TJSONArray;
  LTool: TJSONValue;
  LNombre: string;
  LEsquema: TJSONObject;
  LPropiedades: TJSONObject;
  LRequeridos: TJSONArray;
  LRequerido: TJSONValue;
begin
  LTools := Herramientas(LLista);
  try
    for LTool in LTools do
    begin
      LNombre := (LTool as TJSONObject).GetValue('name').Value;
      LEsquema := (LTool as TJSONObject).GetValue('inputSchema') as TJSONObject;
      LPropiedades := LEsquema.GetValue('properties') as TJSONObject;
      LRequeridos := LEsquema.GetValue('required') as TJSONArray;
      Assert.IsNotNull(LRequeridos, LNombre + ': falta la lista required');
      for LRequerido in LRequeridos do
        Assert.IsNotNull(LPropiedades.GetValue(LRequerido.Value),
          LNombre + ': el argumento obligatorio «' + LRequerido.Value + '» no está en properties');
    end;
  finally
    LLista.Free;
  end;
end;

procedure TTestsMcpContrato.CadaHerramientaTieneAnotaciones;
var
  LLista: TJSONObject;
  LTools: TJSONArray;
  LTool: TJSONValue;
  LNombre: string;
  LAnotaciones: TJSONObject;
begin
  LTools := Herramientas(LLista);
  try
    for LTool in LTools do
    begin
      LNombre := (LTool as TJSONObject).GetValue('name').Value;
      LAnotaciones := (LTool as TJSONObject).GetValue('annotations') as TJSONObject;
      Assert.IsNotNull(LAnotaciones, LNombre + ': falta annotations');
      Assert.IsTrue(EsBooleano(LAnotaciones, 'readOnlyHint'), LNombre + ': readOnlyHint debe ser booleano');
      Assert.IsTrue(EsBooleano(LAnotaciones, 'destructiveHint'), LNombre + ': destructiveHint debe ser booleano');
      Assert.IsTrue(EsBooleano(LAnotaciones, 'idempotentHint'), LNombre + ': idempotentHint debe ser booleano');
      Assert.IsTrue(EsBooleano(LAnotaciones, 'openWorldHint'), LNombre + ': openWorldHint debe ser booleano');
      // Una herramienta de solo lectura no puede ser destructiva.
      if (LAnotaciones.GetValue('readOnlyHint') as TJSONBool).AsBoolean then
        Assert.IsFalse((LAnotaciones.GetValue('destructiveHint') as TJSONBool).AsBoolean,
          LNombre + ': una herramienta de solo lectura no puede ser destructiva');
    end;
  finally
    LLista.Free;
  end;
end;

procedure TTestsMcpContrato.CadaFichaDelCatalogoEsUnaHerramientaListada;
var
  LLista: TJSONObject;
  LTools: TJSONArray;
  LTool: TJSONValue;
  LNombres: TDictionary<string, Boolean>;
  LFicha: TFichaHerramienta;
begin
  LTools := Herramientas(LLista);
  LNombres := TDictionary<string, Boolean>.Create;
  try
    for LTool in LTools do
      LNombres.AddOrSetValue((LTool as TJSONObject).GetValue('name').Value, True);
    // Un nombre mal escrito en el catálogo dejaría la herramienta real sin su grupo ni sus anotaciones.
    for LFicha in TCatalogoHerramientas.Todas do
      Assert.IsTrue(LNombres.ContainsKey(LFicha.Nombre), LFicha.Nombre + ': el catálogo nombra una herramienta que no existe');
  finally
    LNombres.Free;
    LLista.Free;
  end;
end;

procedure TTestsMcpContrato.CadaHerramientaListadaTieneSuFicha;
var
  LLista: TJSONObject;
  LTools: TJSONArray;
  LTool: TJSONValue;
  LNombre: string;
  LFicha: TFichaHerramienta;
begin
  LTools := Herramientas(LLista);
  try
    // Sin ficha, una herramienta nueva caería en el grupo basico y sería de solo lectura sin que nadie lo decidiera.
    for LTool in LTools do
    begin
      LNombre := (LTool as TJSONObject).GetValue('name').Value;
      Assert.IsTrue(TCatalogoHerramientas.Buscar(LNombre, LFicha),
        LNombre + ': falta su ficha en MiGuguel.Nucleo.Herramientas');
    end;
    Assert.AreEqual(Integer(Length(TCatalogoHerramientas.Todas)), Integer(LTools.Count),
      'el catálogo y la lista tienen las mismas herramientas');
  finally
    LLista.Free;
  end;
end;

procedure TTestsMcpContrato.CadaFichaDeclaraRiesgoConfirmacionYPermisos;
var
  LFicha: TFichaHerramienta;
begin
  for LFicha in TCatalogoHerramientas.Todas do
  begin
    Assert.IsTrue(LFicha.Permisos <> '', LFicha.Nombre + ': sin permisos declarados');
    // Una herramienta que no escribe es de riesgo bajo; la que escribe, como minimo medio.
    if rhEscribe in LFicha.Rasgos then
      Assert.IsTrue(LFicha.Riesgo >= rrMedium, LFicha.Nombre + ': escribe y declara riesgo bajo')
    else
      Assert.IsTrue(LFicha.Riesgo = rrLow, LFicha.Nombre + ': no escribe y declara riesgo mayor que bajo');
    // Alto y critico no deben ir sin confirmar; bajo y medio si pueden.
    Assert.AreEqual(LFicha.Riesgo in [rrLow, rrMedium], LFicha.Autonoma, LFicha.Nombre + ': autonoma no coincide con el riesgo');
    // restricted y forbidden: ninguna herramienta lo es hoy. Si una lo fuera, que lo decida alguien y se actualice esta prueba.
    Assert.IsFalse(LFicha.Riesgo in [rrRestricted, rrForbidden], LFicha.Nombre + ': riesgo restricted o forbidden');
    // Quien ejecuta codigo no es de riesgo bajo ni medio, salvo cancelar una comprobacion que ya corre y find_usages, que solo
    // lanza pastree (de solo lectura) con motor=pastree y confirmar=1, si la persona lo encendio y autorizo el trabajo.
    if (Pos('proceso:ejecutar', LFicha.Permisos) > 0) and (LFicha.Nombre <> 'cancelar_comprobacion') and
      (LFicha.Nombre <> 'find_usages') then
      Assert.IsTrue(LFicha.Riesgo >= rrHigh, LFicha.Nombre + ': ejecuta codigo y declara menos que riesgo alto');
  end;
end;

procedure TTestsMcpContrato.ElEsquemaPideConfirmarSoloSiLaFichaLoDeclara;
var
  LLista: TJSONObject;
  LTools: TJSONArray;
  LTool: TJSONValue;
  LNombre: string;
  LFicha: TFichaHerramienta;
  LPropiedades: TJSONObject;
  LTiene: Boolean;
begin
  LTools := Herramientas(LLista);
  try
    for LTool in LTools do
    begin
      LNombre := (LTool as TJSONObject).GetValue('name').Value;
      Assert.IsTrue(TCatalogoHerramientas.Buscar(LNombre, LFicha), LNombre);
      LPropiedades := ((LTool as TJSONObject).GetValue('inputSchema') as TJSONObject).GetValue('properties') as TJSONObject;
      LTiene := (LPropiedades <> nil) and (LPropiedades.GetValue('confirmar') <> nil);
      // La ficha dice cfParametro si y solo si el esquema tiene el argumento confirmar: asi no se declara una confirmacion que no existe.
      Assert.AreEqual(LFicha.Confirmacion = cfParametro, LTiene,
        LNombre + ': la confirmacion de la ficha y el argumento confirmar del esquema no coinciden');
    end;
  finally
    LLista.Free;
  end;
end;

procedure TTestsMcpContrato.LoAltoOCriticoSinConfirmacionEsUnaDeudaConocida;
const
  // Herramientas de riesgo alto o critico que hoy no piden ninguna confirmacion. Es una deuda a la vista: quien le ponga
  // confirmacion a una la quita de aqui, y una nueva de riesgo alto o critico sin confirmacion hace fallar la prueba.
  Deuda: array[0..5] of string = ('enlace_revision', 'reindexar_en_pareja', 'recibir_repo', 'enviar',
    'gugu_enviar_sobre', 'gugu_entregar_sobre');
var
  LFicha: TFichaHerramienta;
  LNombre: string;
  LEnDeuda: Boolean;
begin
  for LFicha in TCatalogoHerramientas.Todas do
    if (LFicha.Riesgo >= rrHigh) and (LFicha.Confirmacion = cfNinguna) then
    begin
      LEnDeuda := False;
      for LNombre in Deuda do
        if LNombre = LFicha.Nombre then
          LEnDeuda := True;
      Assert.IsTrue(LEnDeuda, LFicha.Nombre + ': riesgo alto o critico sin confirmacion y fuera de la lista de deuda');
    end;
  for LNombre in Deuda do
  begin
    Assert.IsTrue(TCatalogoHerramientas.Buscar(LNombre, LFicha), LNombre + ': no existe');
    Assert.IsTrue((LFicha.Riesgo >= rrHigh) and (LFicha.Confirmacion = cfNinguna),
      LNombre + ': ya no es una deuda (tiene confirmacion o menos riesgo): quitala de la lista');
  end;
end;

procedure TTestsMcpContrato.ToolsListLlevaElGobiernoDeCadaHerramienta;
var
  LLista: TJSONObject;
  LTools: TJSONArray;
  LTool: TJSONValue;
  LNombre: string;
  LFicha: TFichaHerramienta;
  LMeta: TJSONObject;
begin
  LTools := Herramientas(LLista);
  try
    for LTool in LTools do
    begin
      LNombre := (LTool as TJSONObject).GetValue('name').Value;
      Assert.IsTrue(TCatalogoHerramientas.Buscar(LNombre, LFicha), LNombre);
      Assert.IsTrue((LTool as TJSONObject).GetValue('_meta') is TJSONObject, LNombre + ': falta _meta');
      LMeta := (LTool as TJSONObject).GetValue('_meta') as TJSONObject;
      Assert.AreEqual(TCatalogoHerramientas.NombreRiesgo(LFicha.Riesgo), LMeta.GetValue('miguguel/riesgo').Value, LNombre);
      Assert.AreEqual(TCatalogoHerramientas.NombreConfirmacion(LFicha.Confirmacion), LMeta.GetValue('miguguel/confirmacion').Value,
        LNombre);
      Assert.IsTrue(LMeta.GetValue('miguguel/autonoma') is TJSONBool, LNombre + ': autonoma no es booleano');
      Assert.AreEqual(LFicha.Autonoma, (LMeta.GetValue('miguguel/autonoma') as TJSONBool).AsBoolean, LNombre);
      Assert.IsTrue((LMeta.GetValue('miguguel/permisos') is TJSONArray) and
        ((LMeta.GetValue('miguguel/permisos') as TJSONArray).Count > 0), LNombre + ': sin permisos en _meta');
      Assert.AreEqual('mcp.tool_call', LMeta.GetValue('miguguel/evento_auditoria').Value, LNombre);
    end;
  finally
    LLista.Free;
  end;
end;

procedure TTestsMcpContrato.CadaHerramientaDeclaraSusCodigosDeError;
var
  LLista: TJSONObject;
  LTools: TJSONArray;
  LTool, LCodigo: TJSONValue;
  LNombre: string;
  LFicha: TFichaHerramienta;
  LErrores: TJSONArray;
  LTiene: TDictionary<string, Boolean>;
begin
  LTools := Herramientas(LLista);
  LTiene := TDictionary<string, Boolean>.Create;
  try
    for LTool in LTools do
    begin
      LNombre := (LTool as TJSONObject).GetValue('name').Value;
      LErrores := ((LTool as TJSONObject).GetValue('_meta') as TJSONObject).GetValue('miguguel/errores') as TJSONArray;
      Assert.IsNotNull(LErrores, LNombre + ': sin miguguel/errores');
      LTiene.Clear;
      for LCodigo in LErrores do
        LTiene.AddOrSetValue(LCodigo.Value, True);
      Assert.IsTrue(LTiene.ContainsKey(ErrorArgumentoInvalido) and LTiene.ContainsKey(ErrorInterno) and
        LTiene.ContainsKey(ErrorFallo), LNombre + ': faltan los códigos comunes');
      Assert.IsTrue(TCatalogoHerramientas.Buscar(LNombre, LFicha), LNombre);
      Assert.AreEqual(LFicha.Confirmacion <> cfNinguna, LTiene.ContainsKey(ErrorConfirmacionRequerida),
        LNombre + ': confirmacion_requerida debe ir si y solo si la ficha pide confirmación');
    end;
  finally
    LTiene.Free;
    LLista.Free;
  end;
end;

procedure TTestsMcpContrato.LosEsquemasDeSalidaSonObjetosConSusObligatorios;
var
  LLista: TJSONObject;
  LTools: TJSONArray;
  LTool, LRequerido: TJSONValue;
  LSalida, LPropiedades: TJSONObject;
  LNombre: string;
  LConEsquema: Integer;
begin
  LTools := Herramientas(LLista);
  try
    LConEsquema := 0;
    for LTool in LTools do
    begin
      LNombre := (LTool as TJSONObject).GetValue('name').Value;
      if not ((LTool as TJSONObject).GetValue('outputSchema') is TJSONObject) then
        Continue;
      Inc(LConEsquema);
      LSalida := (LTool as TJSONObject).GetValue('outputSchema') as TJSONObject;
      Assert.AreEqual('object', LSalida.GetValue('type').Value, LNombre + ': outputSchema debe ser un objeto');
      LPropiedades := LSalida.GetValue('properties') as TJSONObject;
      Assert.IsNotNull(LPropiedades, LNombre + ': sin properties');
      for LRequerido in (LSalida.GetValue('required') as TJSONArray) do
        Assert.IsNotNull(LPropiedades.GetValue(LRequerido.Value), LNombre + ': «' + LRequerido.Value +
          '» es obligatorio y no está en properties');
    end;
    Assert.IsTrue(LConEsquema >= 2, 'find_usages y unit_dependencies declaran outputSchema');
  finally
    LLista.Free;
  end;
end;

procedure TTestsMcpContrato.LosErroresSeClasificanPorSuTexto;
begin
  Assert.AreEqual(ErrorArgumentoInvalido, TErroresMcp.Clasificar('Falta el argumento «root».'));
  Assert.AreEqual(ErrorNoEncontrado, TErroresMcp.Clasificar('No hay ningún trabajo llamado «x».'));
  Assert.AreEqual(ErrorModuloApagado, TErroresMcp.Clasificar('La herramienta «x» no está incluida en el perfil de este MiGuguel.'));
  Assert.AreEqual(ErrorSoloLectura, TErroresMcp.Clasificar('MiGuguel está en modo solo lectura: «x» escribe.'));
  Assert.AreEqual(ErrorTiempoAgotado, TErroresMcp.Clasificar('«x» tarda más de 60 s: se dejó de esperar.'));
  Assert.AreEqual(ErrorOcupado, TErroresMcp.Clasificar('La base de datos está ocupada: 1 lectura(s) en curso.'));
  Assert.AreEqual(ErrorConfirmacionRequerida, TErroresMcp.Clasificar('Para aplicarlo, repite con confirmar=1.'));
  Assert.AreEqual(ErrorInterno, TErroresMcp.Clasificar('Error: error interno (código 1a2b3c4d, detalle en el registro)'));
  Assert.AreEqual(ErrorArgumentoInvalido, TErroresMcp.Clasificar('Error: limit fuera de rango'));
  Assert.AreEqual(ErrorFallo, TErroresMcp.Clasificar('Ollama no responde.'));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsMcpContrato);

end.
