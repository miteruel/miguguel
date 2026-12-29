// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Mcp.TuGuguel;

// Herramientas MCP de TuGuguel: listar, crear, compilar y ver el estado de los proyectos. Se registra sola al
// cargarse (MiGuguel.Web.Mcp.Comun, TRegistroMcp).

interface

uses
  System.JSON;

procedure RegistrarHerramientasTuGuguel(ALista: TJSONArray);
function DespacharTuGuguel(const ANombre: string; AArgumentos: TJSONObject): TJSONObject;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.SysUtils,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.TuGuguel,
  MiGuguel.Web.Mcp.Comun;

procedure RegistrarHerramientasTuGuguel(ALista: TJSONArray);
begin
  ALista.AddElement(Herramienta('tuguguel_proyectos',
    Tr('Lista los proyectos que TuGuguel ha creado. Solo lectura.'),
    Esquema([], [])));
  ALista.AddElement(Herramienta('tuguguel_crear',
    Tr('Crea un proyecto mínimo con las unidades de MiGuguel que necesita (cierre de dependencias). La base siempre entra; ' +
    'grupos es opcional y son nombres separados por comas (revision, calidad, ia, documentacion, equipo, coordinacion). ' +
    'No compila: usa tuguguel_compilar.'),
    Esquema([
      'nombre|string|' + Tr('Nombre del proyecto: letras sin acento, números y guion bajo (hasta 40, sin empezar por número).'),
      'grupos|string|' + Tr('Grupos opcionales separados por comas.'),
      'modo|string|' + Tr('copia (por defecto) o enlace: enlace apunta a las unidades originales sin copiarlas.'),
      'tipo|string|' + Tr('consola (por defecto), web (servidor mínimo en el puerto 6969) o custom (indexador y búsqueda propios); web y custom no admiten grupos.')], ['nombre'])));
  ALista.AddElement(Herramienta('tuguguel_compilar',
    Tr('Compila un proyecto creado con tuguguel_crear con dcc64. Lanza un proceso: sin confirmar=1 solo dice qué ' +
    'compilaría. Es asíncrono: después consulta tuguguel_estado.'),
    Esquema([
      'nombre|string|' + Tr('Nombre del proyecto.'),
      'confirmar|string|' + Tr('Pon 1 para compilar de verdad; sin él, solo vista previa.')], ['nombre'])));
  ALista.AddElement(Herramienta('tuguguel_estado',
    Tr('Estado de la última compilación de un proyecto de TuGuguel y las últimas líneas del log. Solo lectura.'),
    Esquema([
      'nombre|string|' + Tr('Nombre del proyecto.')], ['nombre'])));
end;

function DespacharTuGuguel(const ANombre: string; AArgumentos: TJSONObject): TJSONObject;
var
  LRaiz, LMotivo, LTexto, LTipo: string;
  LExtra: TArray<string>;
  LTrabajo: TTrabajo;
  LPlan: TPlanTuGuguel;
  LGrupos: TArray<string>;
  LProyectos: TArray<string>;
  LLinea: string;
  I: Integer;
begin
  Result := nil;
  if (ANombre <> 'tuguguel_proyectos') and (ANombre <> 'tuguguel_crear') and (ANombre <> 'tuguguel_compilar') and
    (ANombre <> 'tuguguel_estado') then
    Exit;

  if not TrabajoPorNombre('miguguel', LTrabajo) then
    Exit(ResultadoTexto(Tr('No hay un trabajo «miguguel» indexado: sin él no hay de dónde copiar las unidades.'), True));
  if not TTuGuguel.RaizDeProyecto(LTrabajo.RutaRaiz, LRaiz) then
    Exit(ResultadoTexto(TrF('El trabajo «miguguel» apunta a %s, y ni esa carpeta ni la de encima tienen ' +
        'MiGuguel.dpr.', [LTrabajo.RutaRaiz]), True));

  if ANombre = 'tuguguel_proyectos' then
  begin
    LProyectos := TTuGuguel.Proyectos;
    LTexto := '';
    for LLinea in LProyectos do
      LTexto := LTexto + LLinea + sLineBreak;
    if LTexto = '' then
      LTexto := Tr('Ningún proyecto todavía.');
    Result := ResultadoTexto(LTexto, False);
  end
  else if ANombre = 'tuguguel_crear' then
  begin
    LGrupos := ArgumentoTexto(AArgumentos, 'grupos').Split([','], TStringSplitOptions.ExcludeEmpty);
    for I := 0 to Integer(High(LGrupos)) do
      LGrupos[I] := Trim(LGrupos[I]);
    LTipo := ArgumentoTexto(AArgumentos, 'tipo');
    LExtra := nil;
    if LTipo = 'custom' then
      LExtra := TTuGuguel.ExtrasCustom;
    if not TTuGuguel.Planificar(LRaiz, ArgumentoTexto(AArgumentos, 'nombre'), LGrupos, LPlan, LMotivo,
        (LTipo = 'web') or (LTipo = 'custom'), LExtra) then
      Result := ResultadoTexto(LMotivo, True)
    else
    begin
      LPlan.Enlazar := ArgumentoTexto(AArgumentos, 'modo') = 'enlace';
      if not TTuGuguel.Crear(LPlan, LMotivo) then
        Result := ResultadoTexto(LMotivo, True)
      else
        Result := ResultadoTexto(TrF('Proyecto «%s» creado con %d unidades en %s. Compílalo con ' +
            'tuguguel_compilar.', [LPlan.Nombre, Integer(Length(LPlan.Unidades)), LPlan.Destino]), False);
    end;
  end
  else if ANombre = 'tuguguel_compilar' then
  begin
    // Ejecuta dcc64: como compilar_unidad, pide confirmar=1 (estaba en la deuda de R19 de la prueba de contrato).
    if ArgumentoEnteroEntre(AArgumentos, 'confirmar', 0, 0, 1) <> 1 then
      Exit(ResultadoTexto(TrF('Vista previa, no se ha compilado nada. Con confirmar=1 se compila con dcc64 el ' +
          'proyecto «%s» de %s (su compilar.cmd), en segundo plano.', [ArgumentoTexto(AArgumentos, 'nombre'),
        TTuGuguel.Carpeta]), False));
    if TTuGuguel.Compilar(ArgumentoTexto(AArgumentos, 'nombre'), LMotivo) then
      Result := ResultadoTexto(Tr('Compilación lanzada. Consulta el resultado con tuguguel_estado.'), False)
    else
      Result := ResultadoTexto(LMotivo, True);
  end
  else
    Result := ResultadoTexto(TTuGuguel.Resultado(ArgumentoTexto(AArgumentos, 'nombre')), False);
end;

initialization
  TRegistroMcp.Registrar(RegistrarHerramientasTuGuguel, DespacharTuGuguel);

end.
