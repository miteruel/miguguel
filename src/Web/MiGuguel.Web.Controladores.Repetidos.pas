// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Repetidos;

// Página /repetidos: tipos (clases, records, interfaces, type) con el mismo nombre en varias unidades, y opcionalmente con el
// mismo código. Filtros por tipo, longitud del nombre, número de apariciones y unidades. Solo lee.

interface

uses
  Web.HTTPApp;

type
  /// <summary>Página /repetidos?trabajo=ID&amp;tipos=...&amp;min_len=...&amp;max_len=...&amp;min=...&amp;unidades=1&amp;cuerpo=1.</summary>
  TControladorRepetidos = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.TiposRepetidos,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  // Grupos que se muestran como mucho; el total se dice aparte.
  MaximoGrupos = 300;

/// <summary>Lista de trabajos con un enlace a sus repetidos.</summary>
function Selector: string;
var
  LTrabajo: TTrabajo;
  LTrabajos: TArray<TTrabajo>;
begin
  LTrabajos := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
  if Length(LTrabajos) = 0 then
    Exit('<p class="vacio">' + Tr('No hay trabajos indexados.') + '</p>');
  Result := '<p class="meta">' + Tr('Elige un trabajo para ver sus tipos repetidos:') + '</p><ul>';
  for LTrabajo in LTrabajos do
    Result := Result + '<li><a href="/repetidos?trabajo=' + IntToStr(LTrabajo.Id) + '">' +
      TPlantillas.Escapar(LTrabajo.Nombre) + '</a></li>';
  Result := Result + '</ul>';
end;

/// <summary>Formulario con los filtros. Lo que se elige se conserva al enviar.</summary>
function Formulario(ATrabajo: Integer; const ACriterios: TCriteriosRepetidos; const ATiposTexto: string;
  ASoloUnidades, ASoloCuerpo: Boolean): string;
begin
  Result := '<form method="get" action="/repetidos" class="ambito"><input type="hidden" name="trabajo" value="' +
    IntToStr(ATrabajo) + '">' +
    '<label>' + Tr('Tipos') + ' <input type="text" name="tipos" value="' + TPlantillas.Escapar(ATiposTexto) +
    '" style="width:14em" placeholder="clase,record,interfaz,type"></label> ' +
    '<label>' + Tr('Nombre desde') + ' <input type="number" name="min_len" value="' + IntToStr(ACriterios.LongitudMinima) +
    '" min="0" style="width:5em"> ' + Tr('caracteres') + '</label> ' +
    '<label>' + Tr('hasta') + ' <input type="number" name="max_len" value="' + IntToStr(ACriterios.LongitudMaxima) +
    '" min="0" style="width:5em"> ' + Tr('(0 = sin límite)') + '</label> ' +
    '<label>' + Tr('Apariciones desde') + ' <input type="number" name="min" value="' +
    IntToStr(ACriterios.ApariccionesMinimas) + '" min="2" style="width:5em"></label> ' +
    '<label>' + Tr('hasta') + ' <input type="number" name="max_apariciones" value="' +
    IntToStr(ACriterios.ApariccionesMaximas) + '" min="0" style="width:5em"> ' + Tr('(0 = sin máximo)') + '</label> ' +
    '<label><input type="checkbox" name="unidades" value="1"' + IfThen(ASoloUnidades, ' checked', '') +
    '> ' + Tr('solo entre unidades distintas') + '</label> ' +
    '<label><input type="checkbox" name="cuerpo" value="1"' + IfThen(ASoloCuerpo, ' checked', '') +
    '> ' + Tr('solo con el mismo código') + '</label> ' +
    '<button type="submit">' + Tr('Buscar') + '</button></form>';
end;

/// <summary>Una tabla: cada grupo con sus apariciones (archivo y líneas).</summary>
function Tabla(const AGrupos: TArray<TGrupoRepetido>; ATotal: Integer; ASoloCuerpo: Boolean): string;
var
  LGrupo: TGrupoRepetido;
  LAparicion: TSimboloRepetido;
  LUbicaciones: string;
  LUnidades: Integer;
  LVistas: string;
begin
  if Length(AGrupos) = 0 then
    Exit('<p class="vacio">' + Tr('No hay tipos repetidos con estos filtros.') + '</p>');
  Result := '<p class="meta">' + IfThen(ATotal > MaximoGrupos, TrF('%d grupos, se muestran los %d.', [ATotal,
    MaximoGrupos]), TrF('%d grupos.', [ATotal])) + '</p>' +
    '<table><thead><tr><th>' + Tr('Nombre') + '</th><th>' + Tr('Tipo') + '</th><th>' + Tr('Apariciones') + '</th><th>' +
    Tr('Unidades') + '</th>' + IfThen(ASoloCuerpo, '<th>' + Tr('Código') + '</th>', '') + '<th>' + Tr('Dónde') +
    '</th></tr></thead><tbody>';
  for LGrupo in AGrupos do
  begin
    LUbicaciones := '';
    LVistas := '';
    LUnidades := 0;
    for LAparicion in LGrupo.Apariciones do
    begin
      LUbicaciones := LUbicaciones + TPlantillas.Escapar(LAparicion.Ruta) + ':' + IntToStr(LAparicion.Linea) + '<br>';
      if not ContainsText(LVistas, '|' + LowerCase(LAparicion.Ruta) + '|') then
      begin
        LVistas := LVistas + '|' + LowerCase(LAparicion.Ruta) + '|';
        Inc(LUnidades);
      end;
    end;
    Result := Result + '<tr><td>' + TPlantillas.Escapar(LGrupo.Nombre) + '</td><td>' + TPlantillas.Escapar(LGrupo.Tipo) +
      '</td><td>' + IntToStr(Length(LGrupo.Apariciones)) + '</td><td>' + IntToStr(LUnidades) + '</td>' +
      IfThen(ASoloCuerpo, '<td>' + Tr('igual') + '</td>', '') + '<td>' + LUbicaciones + '</td></tr>';
  end;
  Result := Result + '</tbody></table>';
end;

class procedure TControladorRepetidos.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo: Integer;
  LTiposTexto: string;
  LCriterios: TCriteriosRepetidos;
  LSoloUnidades, LSoloCuerpo: Boolean;
  LGrupos: TArray<TGrupoRepetido>;
  LTotal: Integer;
  LCuerpo: string;
  LTipos: TArray<string>;
  LTexto: string;
begin
  LTrabajo := StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0);
  LTiposTexto := Trim(ParametroConsulta(ARequest, 'tipos'));
  LSoloUnidades := ParametroConsulta(ARequest, 'unidades') = '1';
  LSoloCuerpo := ParametroConsulta(ARequest, 'cuerpo') = '1';

  // Los tipos llegan separados por comas: los que no son de la lista blanca se ignoran al normalizar.
  LTipos := nil;
  for LTexto in SplitString(LTiposTexto, ',') do
  begin
    SetLength(LTipos, Length(LTipos) + 1);
    LTipos[High(LTipos)] := Trim(LTexto);
  end;
  LCriterios := Default(TCriteriosRepetidos);
  LCriterios.Tipos := LTipos;
  LCriterios.LongitudMinima := StrToIntDef(ParametroConsulta(ARequest, 'min_len'), 0);
  LCriterios.LongitudMaxima := StrToIntDef(ParametroConsulta(ARequest, 'max_len'), 0);
  LCriterios.ApariccionesMinimas := StrToIntDef(ParametroConsulta(ARequest, 'min'), 2);
  LCriterios.ApariccionesMaximas := StrToIntDef(ParametroConsulta(ARequest, 'max_apariciones'), 0);
  LCriterios.SoloUnidadesDistintas := LSoloUnidades;
  LCriterios.SoloCuerpoIgual := LSoloCuerpo;
  // La página muestra los valores que se aplicaron, no los que se escribieron.
  LCriterios := TTiposRepetidos.Normalizar(LCriterios);

  if LTrabajo <= 0 then
    LCuerpo := Selector
  else
  begin
    LCuerpo := '<p class="meta">' + TrF('Trabajo %d.', [LTrabajo]) + ' <a href="/repetidos">' +
      Tr('Ver todos los trabajos') + '</a>. ' + Tr('Tipos con el mismo nombre en varias unidades. Sin «solo con el mismo ' +
      'código», cuenta solo el nombre.') + '</p>' +
      Formulario(LTrabajo, LCriterios, LTiposTexto, LSoloUnidades, LSoloCuerpo);
    if (LCriterios.ApariccionesMaximas > 0) and (LCriterios.ApariccionesMaximas < LCriterios.ApariccionesMinimas) then
      LCuerpo := LCuerpo + '<p class="vacio">' + TrF('El máximo de apariciones (%d) es menor que el mínimo (%d).',
        [LCriterios.ApariccionesMaximas, LCriterios.ApariccionesMinimas]) + '</p>'
    else
    begin
      LGrupos := TTiposRepetidos.Buscar(LTrabajo, LCriterios, MaximoGrupos, LTotal);
      LCuerpo := LCuerpo + Tabla(LGrupos, LTotal, LSoloCuerpo);
    end;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Tr('Tipos repetidos'))
    .Replace('<!--CONTENIDO-->', LCuerpo);
end;

end.
