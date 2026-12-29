// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Recetas;

// Recetas de la persona (/recetas): una lista de herramientas de MiGuguel, en orden, que se ejecuta sobre un trabajo y da un
// informe. Aquí está qué es una receta válida: su texto JSON, qué herramientas admite y las plantillas de partida. No sabe
// de Blockly, que solo la dibuja, ni de la base (MiGuguel.Datos.Recetas).
//
// La definición es {"pasos":[{"nota":"Título"},{"herramienta":"sin_prueba","argumentos":{"incluir_vendor":"1"}}]}. El trabajo
// (root) no se guarda: se elige al ejecutarla.

interface

uses
  System.JSON,
  System.SysUtils;

type
  TArgumentoReceta = record
    Nombre: string;
    Valor: string;
  end;

  /// <summary>Un paso: una nota (un título en el informe) o una herramienta con sus argumentos, nunca las dos cosas.</summary>
  TPasoReceta = record
    Nota: string;
    Herramienta: string;
    Argumentos: TArray<TArgumentoReceta>;
  end;

  TPlantillaReceta = record
    /// <summary>Lo que va en la dirección (?plantilla=).</summary>
    Clave: string;
    Nombre: string;
    Descripcion: string;
    Pasos: TArray<TPasoReceta>;
  end;

  /// <summary>El inputSchema de una herramienta, o nil si no está disponible. No se libera.</summary>
  TEsquemaDeHerramienta = TFunc<string, TJSONObject>;

  TRecetas = class sealed
  public const
    MaxPasos = 40;
    MaxValor = 2000;
    MaxNombre = 80;
    MaxDescripcion = 500;
    MaxDefinicion = 200000;
    /// <summary>El argumento que pone MiGuguel al ejecutar, con el trabajo elegido.</summary>
    ArgumentoTrabajo = 'root';
  public
    /// <summary>
    /// True si la herramienta puede ir en una receta: está en el catálogo, solo lee y su resultado dice algo por sí solo.
    /// Se mira al guardar y otra vez al ejecutar.
    /// </summary>
    class function Admite(const AHerramienta: string): Boolean; static;
    /// <summary>Lee la definición. False, con el motivo, si no tiene la forma esperada. No mira si las herramientas existen.</summary>
    class function Leer(const ADefinicion: string; out APasos: TArray<TPasoReceta>; out AError: string): Boolean; static;
    /// <summary>Comprueba cada paso: herramienta admitida, argumentos que existen, obligatorios puestos y enteros que lo son.</summary>
    class function Comprobar(const APasos: TArray<TPasoReceta>; const AEsquemaDe: TEsquemaDeHerramienta;
      out AError: string): Boolean; static;
    class function Definicion(const APasos: TArray<TPasoReceta>): string; static;
    /// <summary>Los argumentos de la llamada, con el trabajo si la herramienta lo admite. El llamador libera.</summary>
    class function Argumentos(const APaso: TPasoReceta; AEsquema: TJSONObject; const ATrabajo: string): TJSONObject; static;
    /// <summary>Recetas de ejemplo para empezar. Son de solo lectura y no necesitan ningún modelo.</summary>
    class function Plantillas: TArray<TPlantillaReceta>; static;
  end;

implementation

uses
  System.StrUtils,
  MiGuguel.Nucleo.Herramientas,
  MiGuguel.Nucleo.Idioma;

const
  // Solo leen, pero no dicen nada en un informe: explican o listan otras herramientas, entregan un resultado una sola vez o
  // repiten una llamada guardada.
  SinSentido: array[0..5] of string = ('catalogo', 'ayuda_herramienta', 'perfil_de_trabajo', 'modulos_activos',
    'resultado_pendiente', 'reproducir_llamada');

function Texto(AObjeto: TJSONObject; const ANombre: string): string;
var
  LValor: TJSONValue;
begin
  LValor := AObjeto.GetValue(ANombre);
  if LValor is TJSONString then
    Result := Trim(LValor.Value)
  else
    Result := '';
end;

function PropiedadesDe(AEsquema: TJSONObject): TJSONObject;
begin
  if (AEsquema <> nil) and (AEsquema.GetValue('properties') is TJSONObject) then
    Result := TJSONObject(AEsquema.GetValue('properties'))
  else
    Result := nil;
end;

function TipoDe(APropiedades: TJSONObject; const ANombre: string): string;
begin
  Result := '';
  if (APropiedades <> nil) and (APropiedades.GetValue(ANombre) is TJSONObject) then
    Result := Texto(TJSONObject(APropiedades.GetValue(ANombre)), 'type');
end;

class function TRecetas.Admite(const AHerramienta: string): Boolean;
var
  LFicha: TFichaHerramienta;
begin
  Result := TCatalogoHerramientas.Buscar(AHerramienta, LFicha) and TCatalogoHerramientas.SoloLee(LFicha) and
    not MatchStr(AHerramienta, SinSentido);
end;

class function TRecetas.Leer(const ADefinicion: string; out APasos: TArray<TPasoReceta>; out AError: string): Boolean;
var
  LRaiz, LElemento: TJSONValue;
  LPar: TJSONPair;
  LPaso: TPasoReceta;
  LArgumento: TArgumentoReceta;
  LLista: TJSONArray;
begin
  APasos := nil;
  AError := '';
  if Length(ADefinicion) > MaxDefinicion then
  begin
    AError := Tr('La receta es demasiado grande.');
    Exit(False);
  end;
  LRaiz := TJSONObject.ParseJSONValue(ADefinicion);
  try
    if not (LRaiz is TJSONObject) or not (TJSONObject(LRaiz).GetValue('pasos') is TJSONArray) then
    begin
      AError := Tr('No se entiende la receta: falta la lista de pasos.');
      Exit(False);
    end;
    LLista := TJSONArray(TJSONObject(LRaiz).GetValue('pasos'));
    if LLista.Count > MaxPasos then
    begin
      AError := TrF('Una receta admite %d pasos como mucho.', [MaxPasos]);
      Exit(False);
    end;
    for LElemento in LLista do
    begin
      if not (LElemento is TJSONObject) then
      begin
        AError := Tr('No se entiende uno de los pasos.');
        Exit(False);
      end;
      LPaso := Default(TPasoReceta);
      LPaso.Nota := Texto(TJSONObject(LElemento), 'nota');
      LPaso.Herramienta := Texto(TJSONObject(LElemento), 'herramienta');
      if (LPaso.Nota <> '') and (LPaso.Herramienta <> '') then
      begin
        AError := Tr('No se entiende uno de los pasos.');
        Exit(False);
      end;
      // Un título sin texto no pinta nada en el informe: se quita sin más.
      if (LPaso.Nota = '') and (LPaso.Herramienta = '') then
        Continue;
      if TJSONObject(LElemento).GetValue('argumentos') is TJSONObject then
        for LPar in TJSONObject(TJSONObject(LElemento).GetValue('argumentos')) do
        begin
          LArgumento.Nombre := LPar.JsonString.Value;
          LArgumento.Valor := Trim(LPar.JsonValue.Value);
          if LArgumento.Valor <> '' then
            LPaso.Argumentos := LPaso.Argumentos + [LArgumento];
        end;
      APasos := APasos + [LPaso];
    end;
    Result := True;
  finally
    LRaiz.Free;
  end;
end;

class function TRecetas.Comprobar(const APasos: TArray<TPasoReceta>; const AEsquemaDe: TEsquemaDeHerramienta;
  out AError: string): Boolean;
var
  LPaso: TPasoReceta;
  LArgumento: TArgumentoReceta;
  LEsquema, LPropiedades: TJSONObject;
  LObligatorio: TJSONValue;
  LEntero: Int64;
  LEsta, LHayHerramienta: Boolean;
begin
  Result := False;
  AError := '';
  LHayHerramienta := False;
  for LPaso in APasos do
  begin
    if Length(LPaso.Nota) > MaxValor then
    begin
      AError := Tr('Uno de los títulos es demasiado largo.');
      Exit;
    end;
    if LPaso.Herramienta = '' then
      Continue;
    LHayHerramienta := True;
    if not Admite(LPaso.Herramienta) then
    begin
      AError := TrF('«%s» no puede ir en una receta: no existe o no es de solo lectura.', [LPaso.Herramienta]);
      Exit;
    end;
    LEsquema := AEsquemaDe(LPaso.Herramienta);
    if LEsquema = nil then
    begin
      AError := TrF('«%s» no está disponible en este MiGuguel (clave Modulos o perfil básico).', [LPaso.Herramienta]);
      Exit;
    end;
    LPropiedades := PropiedadesDe(LEsquema);
    for LArgumento in LPaso.Argumentos do
    begin
      if (LArgumento.Nombre = ArgumentoTrabajo) or (LPropiedades = nil) or (LPropiedades.GetValue(LArgumento.Nombre) = nil) then
      begin
        AError := TrF('«%s» no tiene el dato «%s».', [LPaso.Herramienta, LArgumento.Nombre]);
        Exit;
      end;
      if Length(LArgumento.Valor) > MaxValor then
      begin
        AError := TrF('El dato «%s» de «%s» es demasiado largo.', [LArgumento.Nombre, LPaso.Herramienta]);
        Exit;
      end;
      if (TipoDe(LPropiedades, LArgumento.Nombre) = 'integer') and not TryStrToInt64(LArgumento.Valor, LEntero) then
      begin
        AError := TrF('El dato «%s» de «%s» tiene que ser un número entero.', [LArgumento.Nombre, LPaso.Herramienta]);
        Exit;
      end;
    end;
    if LEsquema.GetValue('required') is TJSONArray then
      for LObligatorio in TJSONArray(LEsquema.GetValue('required')) do
      begin
        LEsta := LObligatorio.Value = ArgumentoTrabajo;
        for LArgumento in LPaso.Argumentos do
          LEsta := LEsta or (LArgumento.Nombre = LObligatorio.Value);
        if not LEsta then
        begin
          AError := TrF('A «%s» le falta el dato «%s».', [LPaso.Herramienta, LObligatorio.Value]);
          Exit;
        end;
      end;
  end;
  if not LHayHerramienta then
  begin
    AError := Tr('La receta no tiene ninguna herramienta: engancha al menos un bloque.');
    Exit;
  end;
  Result := True;
end;

class function TRecetas.Definicion(const APasos: TArray<TPasoReceta>): string;
var
  LRaiz, LUno, LArgumentos: TJSONObject;
  LLista: TJSONArray;
  LPaso: TPasoReceta;
  LArgumento: TArgumentoReceta;
begin
  LRaiz := TJSONObject.Create;
  try
    LLista := TJSONArray.Create;
    LRaiz.AddPair('pasos', LLista);
    for LPaso in APasos do
    begin
      LUno := TJSONObject.Create;
      LLista.AddElement(LUno);
      if LPaso.Herramienta = '' then
      begin
        LUno.AddPair('nota', LPaso.Nota);
        Continue;
      end;
      LUno.AddPair('herramienta', LPaso.Herramienta);
      LArgumentos := TJSONObject.Create;
      LUno.AddPair('argumentos', LArgumentos);
      for LArgumento in LPaso.Argumentos do
        LArgumentos.AddPair(LArgumento.Nombre, LArgumento.Valor);
    end;
    Result := LRaiz.ToJSON;
  finally
    LRaiz.Free;
  end;
end;

class function TRecetas.Argumentos(const APaso: TPasoReceta; AEsquema: TJSONObject; const ATrabajo: string): TJSONObject;
var
  LPropiedades: TJSONObject;
  LArgumento: TArgumentoReceta;
  LEntero: Int64;
begin
  Result := TJSONObject.Create;
  LPropiedades := PropiedadesDe(AEsquema);
  if LPropiedades = nil then
    Exit;
  if LPropiedades.GetValue(ArgumentoTrabajo) <> nil then
    Result.AddPair(ArgumentoTrabajo, ATrabajo);
  for LArgumento in APaso.Argumentos do
    if (TipoDe(LPropiedades, LArgumento.Nombre) = 'integer') and TryStrToInt64(LArgumento.Valor, LEntero) then
      Result.AddPair(LArgumento.Nombre, TJSONNumber.Create(LEntero))
    else
      Result.AddPair(LArgumento.Nombre, LArgumento.Valor);
end;

function Titulo(const ATexto: string): TPasoReceta;
begin
  Result := Default(TPasoReceta);
  Result.Nota := ATexto;
end;

function Paso(const AHerramienta: string; const ANombre: string = ''; const AValor: string = ''): TPasoReceta;
var
  LArgumento: TArgumentoReceta;
begin
  Result := Default(TPasoReceta);
  Result.Herramienta := AHerramienta;
  if ANombre = '' then
    Exit;
  LArgumento.Nombre := ANombre;
  LArgumento.Valor := AValor;
  Result.Argumentos := [LArgumento];
end;

function Plantilla(const AClave, ANombre, ADescripcion: string; const APasos: TArray<TPasoReceta>): TPlantillaReceta;
begin
  Result.Clave := AClave;
  Result.Nombre := ANombre;
  Result.Descripcion := ADescripcion;
  Result.Pasos := APasos;
end;

class function TRecetas.Plantillas: TArray<TPlantillaReceta>;
begin
  Result := [
    Plantilla('dia', Tr('Revisión del día'), Tr('Qué se ha hecho hoy, qué cambió en el código y qué falta antes del commit.'), [
      Titulo(Tr('Qué se ha hecho')), Paso('bitacora', 'horas', '24'),
      Titulo(Tr('Qué ha cambiado')), Paso('diff_semantico'), Paso('cobertura_de_cambio'),
      Titulo(Tr('Qué falta')), Paso('hallazgos', 'severidad', 'grave'), Paso('puerta_de_commit')]),
    Plantilla('commit', Tr('Antes de un commit'), Tr('Qué cambia por rutinas, qué se puede haber roto y si algo no debería subirse.'), [
      Titulo(Tr('Qué cambia')), Paso('diff_semantico'), Paso('cobertura_de_cambio'),
      Titulo(Tr('Qué puede haberse roto')), Paso('aridad_llamadas'), Paso('bom_revisar'),
      Titulo(Tr('Último vistazo')), Paso('secretos'), Paso('puerta_de_commit')]),
    Plantilla('semana', Tr('Repaso de la semana'), Tr('Qué se movió en siete días, quién lo hizo y hacia dónde va el código.'), [
      Titulo(Tr('Qué ha cambiado')), Paso('resumen_semanal'), Paso('bitacora', 'horas', '168'),
      Titulo(Tr('Hacia dónde va')), Paso('tendencias'), Paso('cambios_juntos')]),
    Plantilla('retomar', Tr('Volver a un proyecto'), Tr('Para seguir donde lo dejaste después de un tiempo.'), [
      Titulo(Tr('Cómo quedó')), Paso('traspaso'), Paso('bitacora', 'horas', '720'),
      Titulo(Tr('Por dónde seguir')), Paso('siguiente_paso'), Paso('preguntas_revision', 'limit', '10')]),
    Plantilla('salud', Tr('Salud del proyecto'), Tr('Dónde está la deuda y qué conviene mirar primero.'), [
      Titulo(Tr('Forma')), Paso('capas'), Paso('acoplamiento', 'limit', '10'), Paso('unidades_dios'),
      Titulo(Tr('Riesgos')), Paso('hallazgos', 'severidad', 'grave'), Paso('excepciones_vacias'), Paso('secretos'),
      Titulo(Tr('Pruebas y dificultad')), Paso('sin_prueba'), Paso('codigo_dificil', 'limit', '10')]),
    Plantilla('pruebas', Tr('Qué probar primero'), Tr('Qué parte nombran los tests, qué no toca ninguno y qué rutinas son más difíciles.'), [
      Titulo(Tr('Cuánto se prueba')), Paso('cobertura_tests', 'limit', '10'), Paso('sin_prueba'),
      Titulo(Tr('Dónde duele más')), Paso('codigo_dificil', 'limit', '15')]),
    Plantilla('limpieza', Tr('Limpieza'), Tr('Lo que quizá sobra o se repite. Son pistas: compruébalas antes de borrar nada.'), [
      Titulo(Tr('Lo que quizá sobra')), Paso('muertas_confianza'), Paso('bloques_comentados'), Paso('documentacion_huerfana', 'limit', '20'),
      Titulo(Tr('Lo que se repite')), Paso('unidades_repetidas'), Paso('constantes_repetidas'),
      Titulo(Tr('Lo que se entiende mal')), Paso('nombres_mejorables')]),
    Plantilla('antiguo', Tr('Código Delphi antiguo'), Tr('Qué mirar antes de modernizar o pasar a otra versión de Delphi.'), [
      Titulo(Tr('Textos y archivos')), Paso('cadenas_heredadas'), Paso('bom_revisar'), Paso('mezcla_indentacion'),
      Titulo(Tr('Código difícil de mover')), Paso('unidades_dios'), Paso('anidamiento'), Paso('excepciones_vacias')]),
    Plantilla('seguridad', Tr('Seguridad y base de datos'), Tr('Claves escritas en el código, SQL armado a mano y qué tablas se tocan.'), [
      Paso('secretos'), Paso('reglas'), Paso('tablas_sql')]),
    Plantilla('agentes', Tr('Qué hacen los agentes'), Tr('Lo que hicieron en este trabajo y cómo usan MiGuguel, que se cuenta para todos los ' +
      'trabajos juntos.'), [
      Titulo(Tr('En este trabajo')), Paso('bitacora', 'horas', '24'), Paso('errores_recientes', 'limit', '20'),
      Titulo(Tr('En todo MiGuguel')), Paso('auditar_sesion', 'horas', '24'), Paso('uso_herramientas', 'por', 'semana')]),
    Plantilla('conocer', Tr('Conocer un proyecto'), Tr('Para el primer día con un proyecto ajeno.'), [
      Paso('carnet_proyecto'), Paso('contexto_inicial'), Paso('puntos_entrada'), Paso('mapa_capas'), Paso('pantallas'),
      Paso('tablas_sql')])];
end;

end.
