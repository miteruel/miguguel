// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Recetas;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// /recetas: informes que monta la persona encadenando herramientas de solo lectura con bloques (Blockly, en
  /// estaticos\blockly). El informe pide los pasos de uno en uno, cada uno con LlamarHerramientaAuditada, así que cuentan
  /// en la auditoría y respetan el límite de tiempo. Cada resultado se guarda (MiGuguel.Datos.InformesReceta) y se compara con
  /// el del informe anterior. Qué es una receta válida lo dice MiGuguel.Nucleo.Recetas, y se mira al guardar y al ejecutar.
  /// Nada de esto va por MCP.
  /// </summary>
  TControladorRecetas = class sealed
  public
    /// <summary>GET /recetas: las guardadas, para ejecutarlas, y las plantillas.</summary>
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>GET /recetas/editar?id=N, ?plantilla=X o sin nada para una vacía.</summary>
    class procedure Editar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Guardar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Borrar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>
    /// POST /recetas/ejecutar (id, trabajo): empieza un informe y lleva a él. Con dia=1, recuerda la receta para ese trabajo en
    /// «Mi día».
    /// </summary>
    class procedure Ejecutar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>
    /// GET /recetas/informe?informe=N: lo que ya tiene, y el hueco que pide el primer paso que falte. Recargar no repite nada.
    /// </summary>
    class procedure Informe(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>
    /// POST /recetas/paso?informe=N&amp;paso=N: ejecuta el paso si falta, lo guarda y devuelve su resultado y el hueco del
    /// siguiente. Con solo=1, solo el suyo: es la espera de uno que sigue en segundo plano.
    /// </summary>
    class procedure Paso(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>
    /// Para «Mi día»: los trabajos de ATrabajos, y los que ya tienen receta elegida, con su receta, el botón de ejecutarla y lo
    /// que cambió en el último informe. AFiltro, si no está vacío, deja solo ese trabajo.
    /// </summary>
    class function BloqueDelDia(const ATrabajos: TArray<string>; const AFiltro: string): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.JSON,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.InformesReceta,
  MiGuguel.Datos.Recetas,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.CompararTextos,
  MiGuguel.Nucleo.Herramientas,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Recetas,
  MiGuguel.Nucleo.ResultadosPendientes,
  MiGuguel.Web.Controladores.Paneles,
  MiGuguel.Web.Mcp,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MaxListados = 10;
  /// <summary>Por grupo (nuevas, ya no, cifras) y paso: el resto está en el resultado completo.</summary>
  MaxLineasDeCambio = 60;

type
  /// <summary>Lo que tools/list dice de cada herramienta disponible en este MiGuguel.</summary>
  THerramientasDisponibles = class
  strict private
    FLista: TJSONObject;
    FPorNombre: TDictionary<string, TJSONObject>;
  public
    constructor Create;
    destructor Destroy; override;
    function Esquema(ANombre: string): TJSONObject;
    /// <summary>
    /// Los pasos que se pueden guardar aquí: en el perfil básico, o con módulos apagados, faltan herramientas. Nada si no
    /// queda ninguna.
    /// </summary>
    function LosQueHay(const APasos: TArray<TPasoReceta>): TArray<TPasoReceta>;
    /// <summary>La primera frase de su descripción, o vacío.</summary>
    function Frase(const ANombre: string): string;
    /// <summary>Las que admite una receta, como las espera estaticos\recetas.js.</summary>
    function Catalogo: string;
  end;

constructor THerramientasDisponibles.Create;
var
  LValor: TJSONValue;
begin
  inherited Create;
  FPorNombre := TDictionary<string, TJSONObject>.Create;
  FLista := ListaHerramientas;
  for LValor in FLista.GetValue('tools') as TJSONArray do
    FPorNombre.AddOrSetValue((LValor as TJSONObject).GetValue('name').Value, TJSONObject(LValor));
end;

destructor THerramientasDisponibles.Destroy;
begin
  FPorNombre.Free;
  FLista.Free;
  inherited Destroy;
end;

function THerramientasDisponibles.Esquema(ANombre: string): TJSONObject;
var
  LHerramienta: TJSONObject;
begin
  Result := nil;
  if FPorNombre.TryGetValue(ANombre, LHerramienta) and (LHerramienta.GetValue('inputSchema') is TJSONObject) then
    Result := TJSONObject(LHerramienta.GetValue('inputSchema'));
end;

function THerramientasDisponibles.LosQueHay(const APasos: TArray<TPasoReceta>): TArray<TPasoReceta>;
var
  LPaso: TPasoReceta;
  LAlguna: Boolean;
begin
  Result := nil;
  LAlguna := False;
  for LPaso in APasos do
    if (LPaso.Herramienta = '') or (Esquema(LPaso.Herramienta) <> nil) then
    begin
      Result := Result + [LPaso];
      LAlguna := LAlguna or (LPaso.Herramienta <> '');
    end;
  if not LAlguna then
    Result := nil;
end;

function THerramientasDisponibles.Frase(const ANombre: string): string;
var
  LHerramienta: TJSONObject;
  LPunto: Integer;
begin
  Result := '';
  if not FPorNombre.TryGetValue(ANombre, LHerramienta) then
    Exit;
  Result := LHerramienta.GetValue('description').Value;
  LPunto := Pos('. ', Result);
  if LPunto > 0 then
    Result := Copy(Result, 1, LPunto);
end;

function THerramientasDisponibles.Catalogo: string;
var
  LSalida: TJSONArray;
  LUna: TJSONObject;
  LFicha: TFichaHerramienta;
begin
  LSalida := TJSONArray.Create;
  try
    for LFicha in TCatalogoHerramientas.Todas do
      if TRecetas.Admite(LFicha.Nombre) and (Esquema(LFicha.Nombre) <> nil) then
      begin
        LUna := TJSONObject.Create;
        LSalida.AddElement(LUna);
        LUna.AddPair('nombre', LFicha.Nombre).AddPair('grupo', LFicha.Grupo).AddPair('frase', Frase(LFicha.Nombre))
          .AddPair('esquema', Esquema(LFicha.Nombre).Clone as TJSONObject);
      end;
    Result := LSalida.ToJSON;
  finally
    LSalida.Free;
  end;
end;

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

procedure Responder(AResponse: TWebResponse; ACodigo: Integer; const ATitulo, ACuerpo: string);
begin
  AResponse.StatusCode := ACodigo;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Esc(ATitulo))
    .Replace('<!--CONTENIDO-->', '<link rel="stylesheet" href="/estaticos/recetas.css"><div class="recetas">' + ACuerpo + '</div>');
end;

procedure Redirigir(AResponse: TWebResponse; const ARuta: string);
begin
  AResponse.StatusCode := 303;
  AResponse.ContentType := 'text/plain; charset=utf-8';
  AResponse.SetCustomHeader('Location', ARuta);
  AResponse.Content := '';
end;

function SoloLectura: Boolean;
begin
  Result := (TAplicacion.Configuracion <> nil) and TAplicacion.Configuracion.SoloLectura;
end;

function AvisoSoloLectura: string;
begin
  Result := '<p class="aviso">' + Tr('MiGuguel está en modo de solo lectura (clave SoloLectura): puedes ejecutar recetas y ver ' +
    'sus informes, pero no guardarlas ni borrarlas.') + '</p>';
end;

function Trabajos: TArray<TTrabajo>;
var
  LTrabajo: TTrabajo;
  LTodos: TArray<TTrabajo>;
begin
  TFabricaConexiones.BloquearLectura;
  try
    LTodos := TRepositorioTrabajos.ListarPorNombre(TFabricaConexiones.Conexion, False);
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
  Result := nil;
  for LTrabajo in LTodos do
    if LTrabajo.Tipo <> TipoTrabajoParcelas then
      Result := Result + [LTrabajo];
end;

function SelectorTrabajo(const ATrabajos: TArray<TTrabajo>; AElegido: Integer): string;
var
  LTrabajo: TTrabajo;
begin
  Result := '<label>' + Tr('Trabajo') + ' <select name="trabajo">';
  for LTrabajo in ATrabajos do
    Result := Result + Format('<option value="%d"%s>%s</option>', [LTrabajo.Id, IfThen(LTrabajo.Id = AElegido, ' selected', ''),
      Esc(LTrabajo.Nombre)]);
  Result := Result + '</select></label>';
end;

/// <summary>Los pasos en una línea, para reconocer la receta sin abrirla.</summary>
function ResumenPasos(const APasos: TArray<TPasoReceta>): string;
var
  LPaso: TPasoReceta;
begin
  Result := '';
  for LPaso in APasos do
    if LPaso.Herramienta <> '' then
      Result := Result + IfThen(Result = '', '', ' → ') + '<code>' + Esc(LPaso.Herramienta) + '</code>';
end;

function FormularioEjecutar(ARecetaId: Integer; const AResto: string): string;
begin
  Result := Format('<form method="post" action="/recetas/ejecutar"><input type="hidden" name="id" value="%d">', [ARecetaId]) +
    AResto + '</form>';
end;

function EnlaceInforme(const AInforme: TInformeReceta; const ATexto: string): string;
begin
  Result := Format('<a href="/recetas/informe?informe=%d">', [AInforme.Id]) + Esc(ATexto) + '</a>';
end;

/// <summary>Los informes guardados, plegados, o vacío si no hay.</summary>
function ListaInformes(const AInformes: TArray<TInformeReceta>; const ATitulo: string; AConTrabajo: Boolean): string;
var
  LInforme: TInformeReceta;
begin
  if Length(AInformes) = 0 then
    Exit('');
  Result := '<details class="receta-anteriores no-imprimir"><summary>' + ATitulo + '</summary><ul>';
  for LInforme in AInformes do
    Result := Result + '<li>' + EnlaceInforme(LInforme, Copy(LInforme.Creado, 1, 16)) +
      IfThen(AConTrabajo, ' · ' + Esc(LInforme.Trabajo), '') + IfThen(LInforme.Completo, '', ' · ' + Tr('sin terminar')) + '</li>';
  Result := Result + '</ul></details>';
end;

class procedure TControladorRecetas.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LCuerpo, LError: string;
  LReceta: TReceta;
  LRecetas: TArray<TReceta>;
  LPlantilla: TPlantillaReceta;
  LPasos: TArray<TPasoReceta>;
  LTrabajos: TArray<TTrabajo>;
  LDisponibles: THerramientasDisponibles;
  LFaltan: Boolean;
begin
  LTrabajos := Trabajos;
  LRecetas := TAlmacenRecetas.Listar;
  LCuerpo := '<p class="resumen">' + Tr('Monta tus propios informes: encadena herramientas de MiGuguel con bloques, guárdalas y ' +
    'ejecútalas sobre el trabajo que quieras. Solo se usan herramientas que leen: una receta no cambia tu código.') + '</p>';
  if SoloLectura then
    LCuerpo := LCuerpo + AvisoSoloLectura;
  LCuerpo := LCuerpo + '<h2>' + Tr('Tus recetas') + '</h2>';
  if Length(LRecetas) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Todavía no tienes ninguna. Empieza por una plantilla de abajo o por una vacía.') + '</p>';
  if Length(LTrabajos) = 0 then
    LCuerpo := LCuerpo + '<p class="aviso">' + Tr('Para ejecutar una receta hace falta un trabajo: créalo en <a href="/trabajos">' +
      'Trabajos</a>.') + '</p>';
  for LReceta in LRecetas do
  begin
    TRecetas.Leer(LReceta.Definicion, LPasos, LError);
    LCuerpo := LCuerpo + '<section class="receta"><h3>' + Esc(LReceta.Nombre) + '</h3>' +
      IfThen(LReceta.Descripcion = '', '', '<p>' + Esc(LReceta.Descripcion) + '</p>') + '<p class="meta">' + ResumenPasos(LPasos) + '</p>' +
      '<div class="receta-acciones">';
    if Length(LTrabajos) > 0 then
      LCuerpo := LCuerpo + FormularioEjecutar(LReceta.Id, SelectorTrabajo(LTrabajos, 0) + ' <button type="submit">' +
        Tr('Ejecutar') + '</button>');
    LCuerpo := LCuerpo + Format('<a href="/recetas/editar?id=%d">', [LReceta.Id]) + Tr('Editar') + '</a>';
    if not SoloLectura then
      LCuerpo := LCuerpo + '<form method="post" action="/recetas/borrar" onsubmit="return confirm(this.dataset.pregunta)" data-pregunta="' +
        Esc(TrF('¿Borrar la receta «%s» y sus informes guardados? No se puede deshacer.', [LReceta.Nombre])) + Format('"><input type="hidden" name="id" value="%d">',
        [LReceta.Id]) + '<button type="submit" class="secundario">' + Tr('Borrar') + '</button></form>';
    LCuerpo := LCuerpo + '</div>' + ListaInformes(TAlmacenInformes.Listar(LReceta.Id, 0, MaxListados), Tr('Últimos informes'),
      True) + '</section>';
  end;
  LCuerpo := LCuerpo + '<h2>' + Tr('Empezar una nueva') + '</h2><div class="tarjetas">';
  LFaltan := False;
  LDisponibles := THerramientasDisponibles.Create;
  try
    for LPlantilla in TRecetas.Plantillas do
      if LDisponibles.LosQueHay(LPlantilla.Pasos) = nil then
        LFaltan := True
      else
        LCuerpo := LCuerpo + '<a class="tarjeta" href="/recetas/editar?plantilla=' + LPlantilla.Clave + '"><strong>' +
          Esc(LPlantilla.Nombre) + '</strong><span>' + Esc(LPlantilla.Descripcion) + '</span></a>';
  finally
    LDisponibles.Free;
  end;
  LCuerpo := LCuerpo + '<a class="tarjeta" href="/recetas/editar"><strong>' + Tr('Receta vacía') + '</strong><span>' +
    Tr('Elige tú cada herramienta.') + '</span></a></div>';
  if LFaltan then
    LCuerpo := LCuerpo + '<p class="meta">' + Tr('Hay plantillas que no se ofrecen: sus herramientas no están en este MiGuguel ' +
      '(clave Modulos o perfil básico).') + '</p>';
  Responder(AResponse, 200, Tr('Recetas'), LCuerpo);
end;

/// <summary>Un JSON dentro de una etiqueta script: sin «&lt;», ningún texto puede cerrarla.</summary>
function JsonEnPagina(const AId, AJson: string): string;
begin
  Result := '<script type="application/json" id="' + AId + '">' + AJson.Replace('<', '\u003c') + '</script>';
end;

procedure ResponderEditor(AResponse: TWebResponse; ACodigo: Integer; const AReceta: TReceta; const AAviso: string);
var
  LCuerpo, LIdioma: string;
  LDisponibles: THerramientasDisponibles;
begin
  LIdioma := IfThen(TIdioma.Actual = 'en', 'en', 'es');
  LCuerpo := '<p><a href="/recetas">← ' + Tr('Recetas') + '</a></p>' + AAviso;
  if SoloLectura then
    LCuerpo := LCuerpo + AvisoSoloLectura;
  LCuerpo := LCuerpo + '<noscript><p class="aviso">' + Tr('El editor de bloques necesita JavaScript.') + '</p></noscript>' +
    '<form method="post" action="/recetas/guardar" id="receta-formulario">' +
    Format('<input type="hidden" name="id" value="%d"><input type="hidden" name="version" value="%d">', [AReceta.Id, AReceta.Version]) +
    '<input type="hidden" name="definicion" id="receta-definicion" value="' + Esc(AReceta.Definicion) + '">' +
    '<div class="receta-datos"><label>' + Tr('Nombre') + Format(' <input type="text" name="nombre" required maxlength="%d" value="',
    [TRecetas.MaxNombre]) + Esc(AReceta.Nombre) + '"></label><label>' + Tr('Para qué sirve') +
    Format(' <input type="text" name="descripcion" maxlength="%d" value="', [TRecetas.MaxDescripcion]) + Esc(AReceta.Descripcion) +
    '"></label>' + IfThen(SoloLectura, '', '<button type="submit">' + Tr('Guardar') + '</button>') + '</div></form>' +
    '<p class="meta">' + Tr('Arrastra bloques de la izquierda y engánchalos debajo de «Al ejecutar la receta». Se ejecutan de arriba ' +
    'abajo, y el trabajo se elige al ejecutar.') + '</p>' +
    '<div class="receta-buscador"><label>' + Tr('Buscar herramienta') + ' <input type="search" id="receta-buscar" autocomplete="off" ' +
    'placeholder="' + Esc(Tr('Por ejemplo: pruebas')) + '"></label> <button type="button" class="secundario" id="receta-anadir">' +
    Tr('Añadir la primera') + '</button> <span id="receta-estado" role="status"></span></div>' +
    '<div class="receta-editor"><div id="receta-lienzo"></div><aside id="receta-panel" aria-live="polite"></aside></div>';
  LDisponibles := THerramientasDisponibles.Create;
  try
    LCuerpo := LCuerpo + JsonEnPagina('receta-catalogo', LDisponibles.Catalogo);
  finally
    LDisponibles.Free;
  end;
  LCuerpo := LCuerpo + '<script src="/estaticos/blockly/blockly_compressed.js"></script>' +
    '<script src="/estaticos/blockly/msg/' + LIdioma + '.js"></script><script src="/estaticos/recetas.js"></script>';
  Responder(AResponse, ACodigo, IfThen(AReceta.Id = 0, Tr('Receta nueva'), Tr('Editar receta')), LCuerpo);
end;

procedure NoExiste(AResponse: TWebResponse);
begin
  Responder(AResponse, 404, Tr('Recetas'), '<p class="vacio">' + Tr('Esa receta no existe o ya se borró.') + ' <a href="/recetas">' +
    Tr('Ver todas') + '</a></p>');
end;

class procedure TControladorRecetas.Editar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LReceta: TReceta;
  LPlantilla: TPlantillaReceta;
  LPasos: TArray<TPasoReceta>;
  LAviso: string;
  LId: Integer;
  LDisponibles: THerramientasDisponibles;
begin
  LReceta := Default(TReceta);
  LReceta.Definicion := '{"pasos":[]}';
  LAviso := '';
  LId := StrToIntDef(ParametroConsulta(ARequest, 'id'), 0);
  if LId > 0 then
  begin
    if not TAlmacenRecetas.Obtener(LId, LReceta) then
    begin
      NoExiste(AResponse);
      Exit;
    end;
    if ParametroConsulta(ARequest, 'guardada') = '1' then
      LAviso := '<p class="ok">' + Tr('Receta guardada.') + ' <a href="/recetas">' + Tr('Ejecutarla') + '</a></p>';
  end
  else
    for LPlantilla in TRecetas.Plantillas do
      if SameText(LPlantilla.Clave, ParametroConsulta(ARequest, 'plantilla')) then
      begin
        LReceta.Nombre := LPlantilla.Nombre;
        LReceta.Descripcion := LPlantilla.Descripcion;
        LDisponibles := THerramientasDisponibles.Create;
        try
          LPasos := LDisponibles.LosQueHay(LPlantilla.Pasos);
        finally
          LDisponibles.Free;
        end;
        LReceta.Definicion := TRecetas.Definicion(LPasos);
      end;
  ResponderEditor(AResponse, 200, LReceta, LAviso);
end;

class procedure TControladorRecetas.Guardar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LReceta: TReceta;
  LPasos: TArray<TPasoReceta>;
  LError: string;
  LDisponibles: THerramientasDisponibles;
  LBien: Boolean;
begin
  if SoloLectura then
  begin
    Responder(AResponse, 403, Tr('Recetas'), AvisoSoloLectura);
    Exit;
  end;
  LReceta := Default(TReceta);
  LReceta.Id := StrToIntDef(ParametroCuerpo(ARequest, 'id'), 0);
  LReceta.Version := StrToIntDef(ParametroCuerpo(ARequest, 'version'), 0);
  LReceta.Nombre := Trim(ParametroCuerpo(ARequest, 'nombre'));
  LReceta.Descripcion := Trim(ParametroCuerpo(ARequest, 'descripcion'));
  LReceta.Definicion := ParametroCuerpo(ARequest, 'definicion');
  LBien := False;
  if (LReceta.Nombre = '') or (Length(LReceta.Nombre) > TRecetas.MaxNombre) or
    (Length(LReceta.Descripcion) > TRecetas.MaxDescripcion) then
    LError := TrF('Ponle un nombre (hasta %d caracteres) y, si quieres, una descripción (hasta %d).', [TRecetas.MaxNombre,
      TRecetas.MaxDescripcion])
  else if TRecetas.Leer(LReceta.Definicion, LPasos, LError) then
  begin
    LDisponibles := THerramientasDisponibles.Create;
    try
      LBien := TRecetas.Comprobar(LPasos, LDisponibles.Esquema, LError);
    finally
      LDisponibles.Free;
    end;
    if LBien then
    begin
      // Se guarda lo que se ha entendido, no el texto que llegó.
      LReceta.Definicion := TRecetas.Definicion(LPasos);
      LBien := TAlmacenRecetas.Guardar(LReceta, LError);
    end;
  end
  else
    LReceta.Definicion := '{"pasos":[]}';
  if LBien then
    Redirigir(AResponse, Format('/recetas/editar?id=%d&guardada=1', [LReceta.Id]))
  else
    ResponderEditor(AResponse, 400, LReceta, '<p class="aviso">' + Tr('No se ha guardado.') + ' ' + Esc(LError) + '</p>');
end;

class procedure TControladorRecetas.Borrar(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  if SoloLectura then
  begin
    Responder(AResponse, 403, Tr('Recetas'), AvisoSoloLectura);
    Exit;
  end;
  TAlmacenRecetas.Borrar(StrToIntDef(ParametroCuerpo(ARequest, 'id'), 0));
  Redirigir(AResponse, '/recetas');
end;

type
  /// <summary>Un informe con sus pasos y los del anterior, para no leerlos de la base en cada paso que se pinta.</summary>
  TVistaInforme = record
    Informe: TInformeReceta;
    /// <summary>Los de la definición, con los títulos.</summary>
    Definicion: TArray<TPasoReceta>;
    Pasos: TArray<TPasoInforme>;
    HayAnterior: Boolean;
    Anterior: TInformeReceta;
    PasosAnterior: TArray<TPasoInforme>;
    class function Cargar(AId: Integer; out AVista: TVistaInforme): Boolean; static;
    /// <summary>El resultado guardado del paso APaso de la definición, o -1.</summary>
    function Indice(APaso: Integer): Integer;
    /// <summary>
    /// Qué cambió en Pasos[AIndice]. False si no se puede comparar: no estaba en el anterior, falló alguno de los dos o sigue en
    /// marcha.
    /// </summary>
    function Comparar(AIndice: Integer; out ADiferencia: TDiferenciaTextos): Boolean;
    /// <summary>El recuento en una línea, sin decir frente a qué. Vacío si no hay anterior o no ha acabado ningún paso.</summary>
    function EnCorto: string;
  end;

class function TVistaInforme.Cargar(AId: Integer; out AVista: TVistaInforme): Boolean;
var
  LError: string;
begin
  AVista := Default(TVistaInforme);
  Result := TAlmacenInformes.Obtener(AId, AVista.Informe) and TRecetas.Leer(AVista.Informe.Definicion, AVista.Definicion, LError);
  if not Result then
    Exit;
  AVista.Pasos := TAlmacenInformes.Pasos(AId);
  AVista.HayAnterior := TAlmacenInformes.Anterior(AVista.Informe, AVista.Anterior);
  if AVista.HayAnterior then
    AVista.PasosAnterior := TAlmacenInformes.Pasos(AVista.Anterior.Id);
end;

function TVistaInforme.Indice(APaso: Integer): Integer;
var
  I: Integer;
begin
  for I := 0 to Integer(High(Pasos)) do
    if Pasos[I].Paso = APaso then
      Exit(I);
  Result := -1;
end;

function TVistaInforme.Comparar(AIndice: Integer; out ADiferencia: TDiferenciaTextos): Boolean;
var
  LOtro: Integer;
begin
  ADiferencia := Default(TDiferenciaTextos);
  LOtro := TAlmacenInformes.MismoPaso(Pasos, AIndice, PasosAnterior);
  Result := (LOtro >= 0) and not Pasos[AIndice].Fallo and (Pasos[AIndice].Pendiente = 0) and not PasosAnterior[LOtro].Fallo;
  if Result then
    ADiferencia := TComparadorTextos.Comparar(PasosAnterior[LOtro].Texto, Pasos[AIndice].Texto);
end;

function TVistaInforme.EnCorto: string;
var
  I, LNuevas, LYaNo, LCifras, LIguales, LSinComparar: Integer;
  LDiferencia: TDiferenciaTextos;
begin
  if not HayAnterior or (Informe.Hechos = 0) then
    Exit('');
  LNuevas := 0;
  LYaNo := 0;
  LCifras := 0;
  LIguales := 0;
  LSinComparar := 0;
  for I := 0 to Integer(High(Pasos)) do
    if Comparar(I, LDiferencia) then
    begin
      Inc(LNuevas, Length(LDiferencia.Nuevas));
      Inc(LYaNo, Length(LDiferencia.YaNo));
      Inc(LCifras, Length(LDiferencia.Cifras));
      Inc(LIguales, Ord(LDiferencia.Igual));
    end
    else if Pasos[I].Pendiente = 0 then
      Inc(LSinComparar);
  if LIguales = Informe.Total then
    Exit(Tr('todo igual'));
  Result := IfThen(LNuevas = 0, '', TrF('líneas nuevas: %d', [LNuevas]) + ' · ') + IfThen(LYaNo = 0, '', TrF('ya no salen: %d',
    [LYaNo]) + ' · ') + IfThen(LCifras = 0, '', TrF('con otras cifras: %d', [LCifras]) + ' · ') + TrF('pasos iguales: %d de %d',
    [LIguales, Informe.Total]);
  if LSinComparar > 0 then
    Result := Result + ' · ' + TrF('sin comparar: %d', [LSinComparar]);
end;

/// <summary>El recuadro de arriba. Con AFuera, para que htmx lo cambie desde la respuesta de un paso.</summary>
function Resumen(const AVista: TVistaInforme; AFuera: Boolean): string;
var
  LFaltan: Integer;
begin
  Result := '<div id="receta-resumen" class="resumen"' + IfThen(AFuera, ' hx-swap-oob="true"', '') + '>';
  if not AVista.HayAnterior then
    Result := Result + Tr('No hay otro informe completo de esta receta con este trabajo en este idioma: el próximo dirá qué ha ' +
      'cambiado desde este.')
  else
    Result := Result + TrF('Frente al informe del %s:', [EnlaceInforme(AVista.Anterior, Copy(AVista.Anterior.Creado, 1, 16))]) + ' ' +
      IfThen(AVista.EnCorto = '', Tr('esperando el primer resultado'), '<strong>' + Esc(AVista.EnCorto) + '</strong>') + '.';
  LFaltan := AVista.Informe.Total - AVista.Informe.Hechos;
  if LFaltan > 0 then
    Result := Result + ' ' + TrF('Faltan pasos por acabar: %d.', [LFaltan]);
  Result := Result + '</div>';
end;

/// <summary>Las líneas de un grupo de cambios, con su signo.</summary>
function LineasDeCambio(const ALineas: TArray<string>; const ATitulo, AClase, ASigno: string): string;
var
  I: Integer;
begin
  if Length(ALineas) = 0 then
    Exit('');
  Result := '<h4>' + ATitulo + Format(' (%d)</h4><ul class="receta-cambio ', [Length(ALineas)]) + AClase + '">';
  for I := 0 to Integer(High(ALineas)) do
  begin
    if I = MaxLineasDeCambio then
    begin
      Result := Result + '<li class="meta">' + TrF('... y %d más.', [Length(ALineas) - MaxLineasDeCambio]) + '</li>';
      Break;
    end;
    Result := Result + '<li>' + ASigno + ' ' + TControladorPaneles.TextoConEnlaces(ALineas[I]) + '</li>';
  end;
  Result := Result + '</ul>';
end;

/// <summary>Qué cambió en un paso, o por qué no se sabe. Vacío si no hay informe anterior.</summary>
function CambiosDelPaso(const AVista: TVistaInforme; AIndice: Integer; out AComparado: Boolean): string;
var
  LDiferencia: TDiferenciaTextos;
  LCifras: TArray<string>;
  LUna: TLineaCambiada;
begin
  AComparado := False;
  if not AVista.HayAnterior then
    Exit('');
  AComparado := AVista.Comparar(AIndice, LDiferencia);
  if not AComparado then
    Exit('<p class="meta">' + Tr('Sin comparar: este paso no estaba en el informe anterior, o falló en alguno de los dos.') + '</p>');
  if LDiferencia.Igual then
    Exit('<p class="ok">' + Tr('Igual que la vez anterior.') + '</p>');
  LCifras := nil;
  for LUna in LDiferencia.Cifras do
    LCifras := LCifras + [LUna.Antes + '  →  ' + LUna.Ahora];
  Result := '<div class="receta-cambios">' + LineasDeCambio(LDiferencia.Nuevas, Tr('Nuevas'), 'anadida', '+') +
    LineasDeCambio(LDiferencia.YaNo, Tr('Ya no salen'), 'quitada', '−') +
    LineasDeCambio(LCifras, Tr('Con otras cifras'), 'cifras', '·') + '</div>';
end;

function RutaPaso(AInforme, APaso: Integer; ASolo: Boolean): string;
begin
  Result := Format('/recetas/paso?informe=%d&amp;paso=%d', [AInforme, APaso]) + IfThen(ASolo, '&amp;solo=1', '');
end;

/// <summary>El resultado de un paso ya ejecutado, con lo que cambió, o su espera si sigue en segundo plano.</summary>
function PasoHecho(const AVista: TVistaInforme; AIndice: Integer; const ADisponibles: THerramientasDisponibles): string;
var
  LPaso: TPasoInforme;
  LArgumento: TArgumentoReceta;
  LDatos, LTexto: string;
  LNumero, I: Integer;
  LComparado: Boolean;
begin
  LPaso := AVista.Pasos[AIndice];
  LNumero := 0;
  for I := 0 to LPaso.Paso do
    if AVista.Definicion[I].Herramienta <> '' then
      Inc(LNumero);
  LDatos := '';
  for LArgumento in AVista.Definicion[LPaso.Paso].Argumentos do
    LDatos := LDatos + ' · ' + LArgumento.Nombre + ': ' + LArgumento.Valor;
  Result := '<section class="receta-paso"';
  if LPaso.Pendiente > 0 then
    Result := Result + Format(' hx-post="%s" hx-trigger="every %ds" hx-swap="outerHTML"', [RutaPaso(AVista.Informe.Id, LPaso.Paso, True),
      TControladorPaneles.SegundosEspera]);
  Result := Result + Format('><h3>%d. ', [LNumero]) + Esc(LPaso.Herramienta) + '</h3><p class="meta">' +
    Esc(ADisponibles.Frase(LPaso.Herramienta) + LDatos) + '</p>';
  if LPaso.Pendiente > 0 then
    Exit(Result + '<p class="receta-hueco">' + Tr('Sigue en segundo plano: el resultado aparecerá aquí solo en cuanto acabe.') +
      '</p></section>');
  Result := Result + CambiosDelPaso(AVista, AIndice, LComparado);
  LTexto := '<pre class="hw-texto' + IfThen(LPaso.Fallo, ' hw-error', '') + '">' +
    TControladorPaneles.TextoConEnlaces(IfThen(Trim(LPaso.Texto) = '', Tr('(sin resultado)'), LPaso.Texto)) + '</pre>';
  // Con la comparación delante, el resultado entero queda a un clic.
  if LComparado then
    LTexto := '<details><summary>' + Tr('Ver el resultado completo') + '</summary>' + LTexto + '</details>';
  Result := Result + LTexto + '</section>';
end;

/// <summary>
/// El informe desde el paso APaso: títulos y resultados que ya hay, hasta el primer paso que falte, que se pide solo al
/// aparecer. Si no falta ninguno, la línea del final.
/// </summary>
function Seguir(const AVista: TVistaInforme; APaso: Integer; const ADisponibles: THerramientasDisponibles): string;
var
  I, LIndice: Integer;
begin
  Result := '';
  for I := APaso to Integer(High(AVista.Definicion)) do
  begin
    if AVista.Definicion[I].Herramienta = '' then
    begin
      Result := Result + '<h2>' + Esc(AVista.Definicion[I].Nota) + '</h2>';
      Continue;
    end;
    LIndice := AVista.Indice(I);
    if LIndice < 0 then
      Exit(Result + '<div class="receta-hueco" hx-post="' + RutaPaso(AVista.Informe.Id, I, False) +
        '" hx-trigger="load" hx-swap="outerHTML">' + TrF('Ejecutando %s…', ['<code>' + Esc(AVista.Definicion[I].Herramienta) +
        '</code>']) + '</div>');
    Result := Result + PasoHecho(AVista, LIndice, ADisponibles);
  end;
  Result := Result + '<p class="meta" id="receta-fin">' + Tr('Fin del informe.') + '</p>';
end;

class procedure TControladorRecetas.Ejecutar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LReceta: TReceta;
  LInforme: TInformeReceta;
  LPasos: TArray<TPasoReceta>;
  LPaso: TPasoReceta;
  LTrabajo: TTrabajo;
  LError: string;
begin
  if not TAlmacenRecetas.Obtener(StrToIntDef(ParametroCuerpo(ARequest, 'id'), 0), LReceta) then
  begin
    NoExiste(AResponse);
    Exit;
  end;
  LInforme := Default(TInformeReceta);
  for LTrabajo in Trabajos do
    if LTrabajo.Id = StrToIntDef(ParametroCuerpo(ARequest, 'trabajo'), 0) then
      LInforme.TrabajoId := LTrabajo.Id;
  LError := '';
  if LInforme.TrabajoId = 0 then
    LError := Tr('Elige sobre qué trabajo ejecutarla en <a href="/recetas">Recetas</a>.')
  else if not TRecetas.Leer(LReceta.Definicion, LPasos, LError) then
    LError := Esc(LError);
  if LError <> '' then
  begin
    Responder(AResponse, 400, LReceta.Nombre, '<p class="aviso">' + LError + '</p>');
    Exit;
  end;
  LInforme.RecetaId := LReceta.Id;
  LInforme.Nombre := LReceta.Nombre;
  LInforme.Definicion := LReceta.Definicion;
  LInforme.Idioma := TIdioma.Actual;
  for LPaso in LPasos do
    Inc(LInforme.Total, Ord(LPaso.Herramienta <> ''));
  TAlmacenInformes.Crear(LInforme);
  if ParametroCuerpo(ARequest, 'dia') = '1' then
    TAlmacenInformes.FijarRecetaDelDia(LInforme.TrabajoId, LReceta.Id);
  Redirigir(AResponse, Format('/recetas/informe?informe=%d', [LInforme.Id]));
end;

class procedure TControladorRecetas.Informe(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LVista: TVistaInforme;
  LCuerpo: string;
  LDisponibles: THerramientasDisponibles;
begin
  if not TVistaInforme.Cargar(StrToIntDef(ParametroConsulta(ARequest, 'informe'), 0), LVista) then
  begin
    Responder(AResponse, 404, Tr('Recetas'), '<p class="vacio">' + TrF('Ese informe no existe o ya se borró: se guardan los %d ' +
      'últimos de cada receta y trabajo.', [TAlmacenInformes.MaxGuardados]) + ' <a href="/recetas">' + Tr('Recetas') + '</a></p>');
    Exit;
  end;
  LCuerpo := '<p class="no-imprimir"><a href="/recetas">← ' + Tr('Recetas') + '</a> · ' +
    Format('<a href="/recetas/editar?id=%d">', [LVista.Informe.RecetaId]) + Tr('Editar la receta') + '</a></p>' +
    '<div class="receta-acciones no-imprimir">' + FormularioEjecutar(LVista.Informe.RecetaId,
    Format('<input type="hidden" name="trabajo" value="%d"><button type="submit">', [LVista.Informe.TrabajoId]) +
    Tr('Volver a ejecutar') + '</button>') + '<button type="button" class="secundario" id="receta-descargar">' +
    Tr('Descargar informe') + '</button><button type="button" class="secundario" onclick="window.print()">' + Tr('Imprimir') +
    '</button></div>' + ListaInformes(TAlmacenInformes.Listar(LVista.Informe.RecetaId, LVista.Informe.TrabajoId,
    TAlmacenInformes.MaxGuardados), Tr('Informes guardados de esta receta con este trabajo'), False) +
    '<article id="receta-informe" data-nombre="' + Esc(LVista.Informe.Nombre) + '"><p class="meta">' +
    Esc(TrF('Trabajo: %s · %s', [LVista.Informe.Trabajo, Copy(LVista.Informe.Creado, 1, 16)])) + '</p>' + Resumen(LVista, False);
  if LVista.HayAnterior then
    LCuerpo := LCuerpo + '<p class="meta">' + Tr('Que una línea ya no salga no siempre quiere decir que se arreglara: algunas ' +
      'herramientas solo enseñan las primeras. Lo que solo cambió de línea en su archivo no cuenta.') + '</p>';
  LDisponibles := THerramientasDisponibles.Create;
  try
    LCuerpo := LCuerpo + Seguir(LVista, 0, LDisponibles);
  finally
    LDisponibles.Free;
  end;
  Responder(AResponse, 200, LVista.Informe.Nombre, LCuerpo + '</article><script src="/estaticos/recetas-informe.js" defer></script>');
end;

procedure ResponderFragmento(AResponse: TWebResponse; const AHtml: string);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := AHtml;
end;

/// <summary>Ejecuta un paso de la definición, o recoge el que seguía en segundo plano (AEsperaba), y lo guarda.</summary>
procedure EjecutarPaso(const AVista: TVistaInforme; APaso, AEsperaba: Integer; const ADisponibles: THerramientasDisponibles);
var
  LUno: TArray<TPasoReceta>;
  LPaso: TPasoInforme;
  LArgumentos: TJSONObject;
  LEsquema: TJSONObject;
begin
  LUno := [AVista.Definicion[APaso]];
  LPaso := Default(TPasoInforme);
  LPaso.Paso := APaso;
  LPaso.Herramienta := LUno[0].Herramienta;
  LPaso.Argumentos := TRecetas.Definicion(LUno);
  LPaso.Fallo := True;
  if AEsperaba > 0 then
  begin
    LArgumentos := TJSONObject.Create;
    try
      LArgumentos.AddPair('id', TJSONNumber.Create(AEsperaba));
      LPaso.Texto := TControladorPaneles.TextoDe('resultado_pendiente', LArgumentos, LPaso.Fallo);
    finally
      LArgumentos.Free;
    end;
    // Como en TControladorPaneles.Pendiente: si sigue apuntado, no se ha entregado.
    if not LPaso.Fallo and TResultadosPendientes.Apuntado(AEsperaba) then
      Exit;
  end
  // Otra vez, aunque se comprobó al guardar: la herramienta puede haber dejado de ser de solo lectura o estar apagada.
  else if TRecetas.Comprobar(LUno, ADisponibles.Esquema, LPaso.Texto) then
  begin
    LEsquema := ADisponibles.Esquema(LPaso.Herramienta);
    LArgumentos := TRecetas.Argumentos(LUno[0], LEsquema, AVista.Informe.Trabajo);
    try
      LPaso.Texto := TControladorPaneles.TextoDeUnaVez(LPaso.Herramienta, LArgumentos, LPaso.Fallo);
    finally
      LArgumentos.Free;
    end;
    if LPaso.Fallo then
      LPaso.Pendiente := TControladorPaneles.IdPendiente(LPaso.Texto);
  end;
  TAlmacenInformes.GuardarPaso(AVista.Informe.Id, LPaso, AEsperaba);
end;

class procedure TControladorRecetas.Paso(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LVista: TVistaInforme;
  LId, LPaso, LIndice: Integer;
  LDisponibles: THerramientasDisponibles;
  LHtml: string;
  LHay: Boolean;
begin
  LId := StrToIntDef(ParametroConsulta(ARequest, 'informe'), 0);
  LPaso := StrToIntDef(ParametroConsulta(ARequest, 'paso'), -1);
  LHay := TVistaInforme.Cargar(LId, LVista) and (LPaso >= 0) and (LPaso <= Integer(High(LVista.Definicion))) and
    (LVista.Definicion[LPaso].Herramienta <> '');
  LHtml := '';
  if LHay then
  begin
    LDisponibles := THerramientasDisponibles.Create;
    try
      LIndice := LVista.Indice(LPaso);
      if LIndice < 0 then
        EjecutarPaso(LVista, LPaso, 0, LDisponibles)
      else if LVista.Pasos[LIndice].Pendiente > 0 then
        EjecutarPaso(LVista, LPaso, LVista.Pasos[LIndice].Pendiente, LDisponibles);
      // Se pinta lo guardado, que puede ser de otra pestaña que llegó antes.
      LHay := TVistaInforme.Cargar(LId, LVista) and (LVista.Indice(LPaso) >= 0);
      if LHay and (ParametroConsulta(ARequest, 'solo') = '1') then
        LHtml := PasoHecho(LVista, LVista.Indice(LPaso), LDisponibles)
      else if LHay then
        LHtml := Seguir(LVista, LPaso, LDisponibles);
    finally
      LDisponibles.Free;
    end;
  end;
  // Un paso que falla no corta los demás: el informe lo enseña y sigue.
  if LHay then
    ResponderFragmento(AResponse, LHtml + Resumen(LVista, True))
  else
    ResponderFragmento(AResponse, '<p class="aviso">' + Tr('Este informe ya no está. Vuelve a ejecutar la receta.') + '</p>');
end;

class function TControladorRecetas.BloqueDelDia(const ATrabajos: TArray<string>; const AFiltro: string): string;
var
  LRecetas: TArray<TReceta>;
  LReceta: TReceta;
  LTrabajo: TTrabajo;
  LElegida: Integer;
  LUltimo: TArray<TInformeReceta>;
  LVista: TVistaInforme;
  LFilas, LOpciones: string;
begin
  LRecetas := TAlmacenRecetas.Listar;
  LFilas := '';
  for LTrabajo in Trabajos do
  begin
    if (AFiltro <> '') and not SameText(AFiltro, LTrabajo.Nombre) then
      Continue;
    LElegida := TAlmacenInformes.RecetaDelDia(LTrabajo.Id);
    if (LElegida = 0) and not MatchText(LTrabajo.Nombre, ATrabajos) then
      Continue;
    LOpciones := '';
    for LReceta in LRecetas do
      LOpciones := LOpciones + Format('<option value="%d"%s>', [LReceta.Id, IfThen(LReceta.Id = LElegida, ' selected', '')]) +
        Esc(LReceta.Nombre) + '</option>';
    LFilas := LFilas + '<tr><td>' + Esc(LTrabajo.Nombre) + '</td><td><form method="post" action="/recetas/ejecutar" class="en-linea receta-dia">' +
      Format('<input type="hidden" name="dia" value="1"><input type="hidden" name="trabajo" value="%d"><select name="id" aria-label="',
      [LTrabajo.Id]) + Esc(TrF('Receta para %s', [LTrabajo.Nombre])) + '">' + LOpciones + '</select> <button type="submit">' +
      Tr('Ejecutar') + '</button></form></td><td>';
    LUltimo := nil;
    if LElegida > 0 then
      LUltimo := TAlmacenInformes.Listar(LElegida, LTrabajo.Id, 1);
    if (Length(LUltimo) > 0) and TVistaInforme.Cargar(LUltimo[0].Id, LVista) then
      LFilas := LFilas + EnlaceInforme(LVista.Informe, Copy(LVista.Informe.Creado, 1, 16)) + IfThen(LVista.Informe.Completo, '',
        ' · ' + Tr('sin terminar')) + IfThen(LVista.EnCorto = '', '', '<div class="meta">' + Esc(LVista.EnCorto) + '</div>')
    else
      LFilas := LFilas + '<span class="meta">' + Tr('ninguno') + '</span>';
    LFilas := LFilas + '</td></tr>';
  end;
  // Sin trabajos que enseñar no hay nada que ofrecer.
  if LFilas = '' then
    Exit('');
  if Length(LRecetas) = 0 then
    Exit('<p class="meta">' + Tr('¿Quieres un informe de cada trabajo sin salir de aquí? Crea una <a href="/recetas">receta</a>.') + '</p>');
  Result := '<h3>' + Tr('Tus informes') + '</h3><p class="meta">' + Tr('Elige la receta de cada trabajo: se recuerda al ejecutarla. ' +
    'El informe dice qué ha cambiado desde el anterior.') + '</p><div class="tabla-ancha"><table class="tabla"><thead><tr><th>' +
    Tr('Trabajo') + '</th><th>' + Tr('Receta') + '</th><th>' + Tr('Último informe') + '</th></tr></thead><tbody>' + LFilas +
    '</tbody></table></div>';
end;

end.
