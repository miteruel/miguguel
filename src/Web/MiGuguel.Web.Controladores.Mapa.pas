// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Mapa;

interface

uses
  Web.HTTPApp;

type
  /// <summary>Mapa de capas de un trabajo (/mapa?id=N): unidades por capa, dependencias y ciclos en rojo.</summary>
  TControladorMapa = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

  /// <summary>Archivos que cambian juntos sin estar enlazados por uses (/cochange?id=N).</summary>
  TControladorCoCambios = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Generics.Collections,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.CoCambios,
  MiGuguel.Busqueda.Mapa,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorMapa = '<!--MAPA-->';
  AnchoNodo = 180;
  AltoNodo = 34;
  Separacion = 28;
  AltoCapa = 96;
  LongitudNombre = 24;

procedure Responder(AResponse: TWebResponse; const AHtml: string; ACodigo: Integer = 200);
begin
  AResponse.StatusCode := ACodigo;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := AHtml;
end;

function Esc(const ATexto: string): string;
begin
  Result := TBuscador.EscaparHtml(ATexto);
end;

function NombreCorto(const ANombre: string): string;
begin
  if Integer(Length(ANombre)) > LongitudNombre then
    Result := Copy(ANombre, 1, LongitudNombre - 1) + '…'
  else
    Result := ANombre;
end;

/// <summary>Dibuja el mapa como SVG: una fila por capa, las unidades de cada capa en columnas.</summary>
function Dibujar(const AMapa: TMapaCapas): string;
var
  LNodo: TNodoMapa;
  LArista: TAristaMapa;
  LIndice: TDictionary<string, Integer>;
  LCuenta: TArray<Integer>;
  LX, LY: TArray<Integer>;
  LCapaMaxima, LFilaMaxima, I, J, LAncho, LAlto, LAx, LAy, LBx, LBy: Integer;
  LSalida: TStringBuilder;
  LClase: string;
begin
  if Integer(Length(AMapa.Nodos)) = 0 then
    Exit('<p class="resumen">' + Tr('Este trabajo no tiene dependencias indexadas. Reindexa para generar el mapa.') +
      '</p>');

  LCapaMaxima := 0;
  for LNodo in AMapa.Nodos do
    if LNodo.Capa > LCapaMaxima then
      LCapaMaxima := LNodo.Capa;
  SetLength(LCuenta, LCapaMaxima + 1);
  SetLength(LX, Integer(Length(AMapa.Nodos)));
  SetLength(LY, Integer(Length(AMapa.Nodos)));
  LIndice := TDictionary<string, Integer>.Create;
  LSalida := TStringBuilder.Create;
  try
    // Posición de cada unidad: columna dentro de su capa, fila = capa.
    for I := 0 to Integer(High(AMapa.Nodos)) do
    begin
      LNodo := AMapa.Nodos[I];
      LIndice.Add(LNodo.Nombre, I);
      LX[I] := Separacion + LCuenta[LNodo.Capa] * (AnchoNodo + Separacion);
      LY[I] := Separacion + LNodo.Capa * AltoCapa;
      Inc(LCuenta[LNodo.Capa]);
    end;
    LFilaMaxima := 0;
    for I := 0 to Integer(High(LCuenta)) do
      if LCuenta[I] > LFilaMaxima then
        LFilaMaxima := LCuenta[I];
    LAncho := Separacion + LFilaMaxima * (AnchoNodo + Separacion);
    LAlto := Separacion + (LCapaMaxima + 1) * AltoCapa;

    LSalida.Append('<svg class="mapa" width="').Append(LAncho).Append('" height="').Append(LAlto)
      .Append('" viewBox="0 0 ').Append(LAncho).Append(' ').Append(LAlto).AppendLine('" role="img">');
    LSalida.AppendLine('<defs>' +
      '<marker id="flecha" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto">' +
      '<path d="M0,0 L10,5 L0,10 z" fill="#8a94a0"/></marker>' +
      '<marker id="flechaciclo" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto">' +
      '<path d="M0,0 L10,5 L0,10 z" fill="#c62828"/></marker></defs>');

    // Dependencias: de la unidad que usa (arriba) a la usada (abajo). Las de ciclo bajan en curva por debajo.
    for LArista in AMapa.Aristas do
    begin
      if not (LIndice.TryGetValue(LArista.Desde, I) and LIndice.TryGetValue(LArista.Hacia, J)) then
        Continue;
      LAx := LX[I] + AnchoNodo div 2;
      LBx := LX[J] + AnchoNodo div 2;
      if LArista.EnCiclo then
      begin
        LAy := LY[I] + AltoNodo;
        LBy := LY[J] + AltoNodo;
        LSalida.Append('<path d="M').Append(LAx).Append(',').Append(LAy).Append(' Q').Append((LAx + LBx) div 2)
          .Append(',').Append(LAy + 48).Append(' ').Append(LBx).Append(',').Append(LBy)
          .AppendLine('" class="arista-ciclo" marker-end="url(#flechaciclo)"/>');
      end
      else
      begin
        LAy := LY[I] + AltoNodo;
        LBy := LY[J];
        LSalida.Append('<line x1="').Append(LAx).Append('" y1="').Append(LAy).Append('" x2="').Append(LBx)
          .Append('" y2="').Append(LBy).AppendLine('" class="arista" marker-end="url(#flecha)"/>');
      end;
    end;

    for I := 0 to Integer(High(AMapa.Nodos)) do
    begin
      LNodo := AMapa.Nodos[I];
      if LNodo.EnCiclo then
        LClase := 'nodo nodo-ciclo'
      else
        LClase := 'nodo';
      LSalida.Append('<g class="').Append(LClase).Append('"><title>').Append(Esc(LNodo.Nombre))
        .Append(' · ').Append(TrF('capa %d · %d dependencias', [LNodo.Capa, LNodo.Grado])).Append('</title>')
        .Append('<rect x="').Append(LX[I]).Append('" y="').Append(LY[I]).Append('" width="').Append(AnchoNodo)
        .Append('" height="').Append(AltoNodo).AppendLine('" rx="6"/>')
        .Append('<text x="').Append(LX[I] + 8).Append('" y="').Append(LY[I] + 22).Append('">')
        .Append(Esc(NombreCorto(LNodo.Nombre))).AppendLine('</text></g>');
    end;
    LSalida.AppendLine('</svg>');
    Result := LSalida.ToString;
  finally
    LSalida.Free;
    LIndice.Free;
  end;
end;

class procedure TControladorMapa.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
  LTrabajo: TTrabajo;
  LMapa: TMapaCapas;
  LCuerpo: string;
begin
  LId := StrToIntDef(ParametroConsulta(ARequest, 'id'), 0);
  try
    LTrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, LId);
  except
    on E: ETrabajoInvalido do
    begin
      Responder(AResponse, TPlantillas.Renderizar('mapa.html').Replace(MarcadorMapa,
        '<p class="aviso">' + Tr('Ese trabajo no existe. Vuelve a <a href="/trabajos">Trabajos</a>.') + '</p>'),
        404);
      Exit;
    end;
  end;

  LMapa := TMapa.Construir(LTrabajo.Nombre);
  LCuerpo := '<h2>' + Esc(LTrabajo.Nombre) + '</h2><p class="resumen">' + TrF('%d unidades, %d dependencias, %d grupos ' +
    'en ciclo. Capas de arriba (las que nadie usa) a abajo. Las flechas van de quien usa a quien es usado; en rojo, las ' +
    'dependencias circulares.', [LMapa.TotalNodos, LMapa.TotalAristas, LMapa.Ciclos]) + '</p>';
  if Integer(Length(LMapa.Nodos)) < LMapa.TotalNodos then
    LCuerpo := LCuerpo + '<p class="aviso">' + TrF('Se muestran las %d unidades más acopladas de %d.',
      [Integer(Length(LMapa.Nodos)), LMapa.TotalNodos]) + '</p>';
  LCuerpo := LCuerpo + '<div class="mapa-envoltura">' + Dibujar(LMapa) + '</div>';
  Responder(AResponse, TPlantillas.Renderizar('mapa.html').Replace(MarcadorMapa, LCuerpo));
end;

/// <summary>Sin trabajo elegido: la lista de trabajos, con un enlace a sus archivos que cambian juntos.</summary>
function SelectorCoCambios: string;
var
  LTrabajo: TTrabajo;
  LTrabajos: TArray<TTrabajo>;
begin
  LTrabajos := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
  if Length(LTrabajos) = 0 then
    Exit('<p class="vacio">' + Tr('No hay trabajos indexados.') + '</p>');
  Result := '<p class="meta">' + Tr('Elige un trabajo para ver sus archivos que cambian juntos:') + '</p><ul>';
  for LTrabajo in LTrabajos do
    Result := Result + '<li><a href="/cochange?id=' + IntToStr(LTrabajo.Id) + '">' + Esc(LTrabajo.Nombre) + '</a></li>';
  Result := Result + '</ul>';
end;

class procedure TControladorCoCambios.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LId: Integer;
  LTrabajo: TTrabajo;
  LPares: TArray<TParCambio>;
  LPar: TParCambio;
  LCuerpo: string;
begin
  LId := StrToIntDef(ParametroConsulta(ARequest, 'id'), 0);
  if LId = 0 then
  begin
    Responder(AResponse, TPlantillas.Renderizar('cochange.html').Replace('<!--COCAMBIOS-->', SelectorCoCambios), 200);
    Exit;
  end;
  try
    LTrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, LId);
  except
    on E: ETrabajoInvalido do
    begin
      Responder(AResponse, TPlantillas.Renderizar('cochange.html').Replace('<!--COCAMBIOS-->',
        '<p class="aviso">' + Tr('Ese trabajo no existe. Vuelve a <a href="/trabajos">Trabajos</a>.') + '</p>'),
        404);
      Exit;
    end;
  end;

  LPares := TCoCambios.Pares(LId, LTrabajo.Nombre);
  LCuerpo := '<h2>' + Esc(LTrabajo.Nombre) + '</h2><p class="resumen">' + Tr('Archivos que cambian en las mismas ' +
    'indexaciones sin que una unidad use a la otra. Cada pareja cuenta las indexaciones guardadas en las que cambiaron ' +
    'juntas. Solo cuentan los .pas y .dfm fuera de tests: el registro de unidades y la documentación cambian con casi ' +
    'todo y se dejan fuera. Suele indicar un límite mal puesto.') + '</p>';
  if Integer(Length(LPares)) = 0 then
    LCuerpo := LCuerpo + '<p class="resumen">' + TrF('Ninguna pareja ha cambiado junta al menos %d veces. Hacen falta ' +
      'varias indexaciones con cambios.', [TCoCambios.MinimoVeces]) + '</p>'
  else
  begin
    LCuerpo := LCuerpo + '<table class="tabla"><thead><tr><th>' + Tr('Archivo') + '</th><th>' + Tr('Archivo') +
      '</th><th>' + Tr('Veces') + '</th><th>' + Tr('Última vez') + '</th></tr></thead><tbody>';
    for LPar in LPares do
      LCuerpo := LCuerpo + '<tr><td class="ruta">' + Esc(LPar.Ruta1) + '</td><td class="ruta">' + Esc(LPar.Ruta2) +
        '</td><td>' + IntToStr(LPar.Veces) + '</td><td>' + Esc(LPar.Ultima) + '</td></tr>';
    LCuerpo := LCuerpo + '</tbody></table>';
  end;
  Responder(AResponse, TPlantillas.Renderizar('cochange.html').Replace('<!--COCAMBIOS-->', LCuerpo));
end;

end.
