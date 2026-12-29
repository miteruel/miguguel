// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.ArbolClases;

// Página /arbol-clases: herencia de las clases de un trabajo. Con ?clase=NOMBRE, el grafo de esa clase (de quién
// hereda y quién hereda de ella) y su árbol en texto. Solo lee.

interface

uses
  Web.HTTPApp;

type
  /// <summary>Página /arbol-clases?trabajo=ID&amp;clase=NOMBRE.</summary>
  TControladorArbolClases = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Math,
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.ArbolClases,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.GrafoDependencias,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  // El mismo límite que la herramienta MCP arbol_clases.
  MaximoLineas = 400;
  // Grafos que se dibujan en la vista de clases con más hijos: cada uno es un SVG aparte.
  MaximoGrafos = 30;

function UrlClase(ATrabajo: Integer; const ANombre: string): string;
begin
  Result := '/arbol-clases?trabajo=' + IntToStr(ATrabajo) + '&clase=' + TNetEncoding.URL.Encode(ANombre);
end;

function Nodo(const ATexto, AUrl: string; AExterno: Boolean): TNodoGrafo;
begin
  Result := Default(TNodoGrafo);
  Result.Texto := ATexto;
  Result.Url := AUrl;
  Result.Externo := AExterno;
end;

/// <summary>Lista de trabajos con un enlace a su árbol. Sin trabajo elegido, es lo primero que se ve.</summary>
function Selector: string;
var
  LTrabajo: TTrabajo;
  LTrabajos: TArray<TTrabajo>;
begin
  LTrabajos := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
  if Length(LTrabajos) = 0 then
    Exit('<p class="vacio">' + Tr('No hay trabajos indexados.') + '</p>');
  Result := '<p class="meta">' + Tr('Elige un trabajo para ver su árbol de clases:') + '</p><ul>';
  for LTrabajo in LTrabajos do
    Result := Result + '<li><a href="/arbol-clases?trabajo=' + IntToStr(LTrabajo.Id) + '">' +
      TPlantillas.Escapar(LTrabajo.Nombre) + '</a></li>';
  Result := Result + '</ul>';
end;

/// <summary>Formulario para elegir la clase del trabajo. La clase elegida aparece seleccionada.</summary>
function Formulario(ATrabajo: Integer; const AClase: string): string;
var
  LClase: TClaseIndice;
begin
  Result := '<form method="get" action="/arbol-clases" class="ambito"><input type="hidden" name="trabajo" value="' +
    IntToStr(ATrabajo) + '"><label>' + Tr('Clase') + ' <select name="clase">';
  for LClase in TArbolClases.Clases(ATrabajo) do
    Result := Result + '<option value="' + TPlantillas.Escapar(LClase.Nombre) + '"' +
      IfThen(SameText(LClase.Nombre, AClase), ' selected', '') + '>' + TPlantillas.Escapar(LClase.Nombre) +
      '</option>';
  Result := Result + '</select></label> <button type="submit">' + Tr('Ver grafo') + '</button></form>';
end;

/// <summary>Grafo de la clase: a la izquierda las que heredan de ella, a la derecha su padre.</summary>
function Grafo(ATrabajo: Integer; const ARelaciones: TRelacionesClase): string;
var
  LCentro: TNodoGrafo;
  LHijos, LPadres: TArray<TNodoGrafo>;
  LEtiquetas: TArray<string>;
  I: Integer;
begin
  LCentro := Nodo(ARelaciones.Clase.Nombre, '', False);
  // Las clases repetidas en varias unidades llevan la unidad en el texto para poder distinguirlas.
  LEtiquetas := TArbolClases.Etiquetas(ARelaciones.Hijos);
  SetLength(LHijos, Length(ARelaciones.Hijos));
  for I := 0 to Integer(High(ARelaciones.Hijos)) do
    LHijos[I] := Nodo(LEtiquetas[I], UrlClase(ATrabajo, ARelaciones.Hijos[I].Nombre), False);
  SetLength(LPadres, 0);
  if ARelaciones.PadreIndexado then
  begin
    SetLength(LPadres, 1);
    LPadres[0] := Nodo(ARelaciones.Padre.Nombre, UrlClase(ATrabajo, ARelaciones.Padre.Nombre), False);
  end
  else if ARelaciones.Padre.Nombre <> '' then
  begin
    // Padre fuera del índice (la RTL, una librería): se dibuja atenuado y sin enlace.
    SetLength(LPadres, 1);
    LPadres[0] := Nodo(ARelaciones.Padre.Nombre, '', True);
  end;
  Result := '<div class="grafo">' + GrafoSvg(LCentro, LHijos, LPadres, Tr('heredan de ella'),
    Tr('hereda de'), Tr('Grafo de herencia de')) + '</div>';
end;

/// <summary>Formulario para ver las clases con entre AMinimo y AMaximo hijos. Máximo 0 significa sin máximo.</summary>
function FormularioPopulares(ATrabajo, AMinimo, AMaximo: Integer): string;
var
  LMinimo: Integer;
begin
  // Sin mínimo elegido, el formulario propone 2 hijos.
  LMinimo := AMinimo;
  if LMinimo <= 0 then
    LMinimo := 2;
  Result := '<form method="get" action="/arbol-clases" class="ambito"><input type="hidden" name="trabajo" value="' +
    IntToStr(ATrabajo) + '"><label>' + Tr('Clases con desde') + ' <input type="number" name="min" value="' +
    IntToStr(LMinimo) + '" min="1" style="width:5em"> ' + Tr('hijos') + '</label> <label>' + Tr('hasta') +
    ' <input type="number" name="max" value="' + IntToStr(AMaximo) + '" min="0" style="width:5em"> ' +
    Tr('hijos (0 = sin máximo)') + '</label> ' +
    '<button type="submit">' + Tr('Mostrar') + '</button></form>';
end;

/// <summary>Un grafo por cada clase con entre AMinimo y AMaximo hijos (0 = sin máximo). Se dibujan como mucho MaximoGrafos.</summary>
function Populares(ATrabajo, AMinimo, AMaximo: Integer): string;
var
  LLista: TArray<TRelacionesClase>;
  LRelaciones: TRelacionesClase;
  I: Integer;
begin
  if (AMaximo > 0) and (AMaximo < AMinimo) then
    Exit('<p class="vacio">' + TrF('El máximo (%d) es menor que el mínimo (%d).', [AMaximo, AMinimo]) + '</p>');
  LLista := TArbolClases.Populares(ATrabajo, AMinimo, AMaximo);
  if AMaximo > 0 then
  begin
    if Length(LLista) = 0 then
      Exit('<p class="vacio">' + TrF('Ninguna clase tiene entre %d y %d hijos.', [AMinimo, AMaximo]) + '</p>');
    Result := '<h2>' + TrF('Clases con entre %d y %d hijos (%d)', [AMinimo, AMaximo, Length(LLista)]) + '</h2>';
  end
  else
  begin
    if Length(LLista) = 0 then
      Exit('<p class="vacio">' + TrF('Ninguna clase tiene %d o más hijos.', [AMinimo]) + '</p>');
    Result := '<h2>' + TrF('Clases con %d o más hijos (%d)', [AMinimo, Length(LLista)]) + '</h2>';
  end;
  for I := 0 to Integer(High(LLista)) do
  begin
    if I >= MaximoGrafos then
      Break;
    LRelaciones := LLista[I];
    Result := Result + '<h3><a href="' + UrlClase(ATrabajo, LRelaciones.Clase.Nombre) + '">' +
      TPlantillas.Escapar(LRelaciones.Clase.Nombre) + '</a> · ' + TrF('%d hijos', [Length(LRelaciones.Hijos)]) +
      '</h3>' +
      Grafo(ATrabajo, LRelaciones);
  end;
  if Length(LLista) > MaximoGrafos then
    Result := Result + '<p class="meta">' + TrF('Se dibujan las primeras %d. Sube el mínimo para ver menos.',
      [MaximoGrafos]) + '</p>';
end;

class procedure TControladorArbolClases.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo, LMinimo, LMaximo: Integer;
  LClase: string;
  LRelaciones: TRelacionesClase;
  LCuerpo: string;
begin
  LTrabajo := StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0);
  LClase := Trim(ParametroConsulta(ARequest, 'clase'));
  LMinimo := StrToIntDef(ParametroConsulta(ARequest, 'min'), 0);
  LMaximo := StrToIntDef(ParametroConsulta(ARequest, 'max'), 0);
  if LMaximo < 0 then
    LMaximo := 0;
  if LTrabajo <= 0 then
    LCuerpo := Selector
  else
  begin
    LCuerpo := '<p class="meta">' + TrF('Trabajo %d.', [LTrabajo]) + ' <a href="/arbol-clases">' +
      Tr('Ver todos los trabajos') + '</a>. ' + '<a href="/relaciones?trabajo=' + IntToStr(LTrabajo) + '">' +
      Tr('Relaciones por referencia (lo que nombra cada clase)') + '</a></p>' +
      Formulario(LTrabajo, LClase) + FormularioPopulares(LTrabajo, LMinimo, LMaximo);
    // Con solo máximo, el mínimo es 1: las clases sin hijos no tienen nada que mostrar.
    if (LMinimo > 0) or (LMaximo > 0) then
      LCuerpo := LCuerpo + Populares(LTrabajo, Max(1, LMinimo), LMaximo)
    else if LClase = '' then
      LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Elige una clase para ver su grafo.') + '</p>'
    else if TArbolClases.Relaciones(LTrabajo, LClase, LRelaciones) then
      LCuerpo := LCuerpo + Grafo(LTrabajo, LRelaciones)
    else
      LCuerpo := LCuerpo + '<p class="vacio">' + TrF('No hay ninguna clase llamada «%s» en este trabajo.',
        [TPlantillas.Escapar(LClase)]) + '</p>';
    LCuerpo := LCuerpo + '<details><summary>' + Tr('Árbol completo en texto') + '</summary><pre>' +
      TPlantillas.Escapar(TArbolClases.Texto(LTrabajo, MaximoLineas)) + '</pre></details>';
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Tr('Árbol de clases'))
    .Replace('<!--CONTENIDO-->', LCuerpo);
end;

end.
