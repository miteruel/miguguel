// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Esquema;

// Página /esquema: registros de cada tabla, sus campos y sus relaciones (claves foráneas) en las dos direcciones.
// Solo lectura. Los datos salen de MiGuguel.Datos.MapaBD.

interface

uses
  Web.HTTPApp;

type
  /// <summary>Esquema de datos: estadísticas por tabla, campos y relaciones. Solo lectura.</summary>
  TControladorEsquema = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  FireDAC.Comp.Client,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.MapaBD,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MaximoBarras = 15;
  MarcadorContenido = '<!--CONTENIDO-->';
  MarcadorTitulo = '<!--TITULO-->';
  EstiloEsquema =
    '<style>' +
    '.esq-kpis{display:flex;flex-wrap:wrap;gap:12px;margin:8px 0 4px}' +
    '.esq-kpi{background:var(--superficie);border:1px solid var(--borde);border-radius:var(--radio);padding:12px 16px;flex:1 1 150px;min-width:0}' +
    '.esq-kpi b{display:block;font-size:22px;font-variant-numeric:tabular-nums}' +
    '.esq-kpi span{color:var(--secundario);font-size:12px}' +
    '.esq-barras{display:grid;gap:6px}' +
    '.esq-barra{display:grid;grid-template-columns:minmax(0,240px) 1fr auto;gap:10px;align-items:center;min-width:0}' +
    '.esq-barra code{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}' +
    '.esq-pista{height:10px;background:var(--borde);border-radius:5px}' +
    '.esq-relleno{height:10px;background:var(--acento);border-radius:5px}' +
    '.esq-num{text-align:right;font-variant-numeric:tabular-nums;color:var(--secundario)}' +
    '.esq-tabla{overflow-x:auto;background:var(--superficie);border:1px solid var(--borde);border-radius:var(--radio)}' +
    '.esq-tabla table{border-collapse:collapse;width:100%;font-size:13px}' +
    '.esq-tabla th,.esq-tabla td{text-align:left;padding:6px 10px;border-bottom:1px solid var(--borde);vertical-align:top}' +
    '.esq-tabla th{color:var(--secundario);font-size:12px;text-transform:uppercase;letter-spacing:.04em}' +
    '.esq-detalle{background:var(--superficie);border:1px solid var(--borde);border-radius:var(--radio);padding:6px 12px;margin:6px 0;min-width:0}' +
    '.esq-detalle summary{cursor:pointer;font-weight:600;overflow-wrap:anywhere}' +
    '.esq-detalle summary span{color:var(--secundario);font-weight:400}' +
    '.esq-campos{list-style:none;padding:0;margin:8px 0;font-size:13px}' +
    '.esq-campos li{display:flex;flex-wrap:wrap;gap:8px;align-items:baseline;padding:3px 0;border-bottom:1px dashed var(--borde)}' +
    '.esq-etiqueta{font-size:11px;border:1px solid var(--acento);color:var(--acento);border-radius:4px;padding:0 5px}' +
    '.esq-rel{color:var(--secundario);font-size:12px}' +
    '.esq-enlaces{font-size:13px;margin:4px 0}' +
    '</style>';

function Miles(AValor: Int64): string;
begin
  Result := FormatFloat('#,##0', AValor);
end;

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

function Registros(const ATabla: TTablaBD): string;
begin
  if ATabla.Registros < 0 then
    Result := '—'
  else
    Result := Miles(ATabla.Registros);
end;

/// <summary>Enlace a la tabla de esta misma página (su bloque de campos).</summary>
function EnlaceTabla(const ANombre: string): string;
begin
  Result := '<a href="#t-' + Esc(ANombre) + '"><code>' + Esc(ANombre) + '</code></a>';
end;

/// <summary>Campos de una tabla: clave primaria, claves foráneas y a dónde apuntan.</summary>
function CamposHtml(const ATabla: TTablaBD): string;
var
  LSb: TStringBuilder;
  LColumna: TColumnaBD;
  LRelacion: TRelacionBD;
  LEtiqueta, LDestino: string;
begin
  LSb := TStringBuilder.Create;
  try
    LSb.Append('<ul class="esq-campos">');
    for LColumna in ATabla.Columnas do
    begin
      LEtiqueta := '';
      LDestino := '';
      if LColumna.EsClavePrimaria then
        LEtiqueta := LEtiqueta + '<span class="esq-etiqueta">PK</span> ';
      for LRelacion in ATabla.Salientes do
        if SameText(LRelacion.ColumnaOrigen, LColumna.Nombre) then
        begin
          LEtiqueta := LEtiqueta + '<span class="esq-etiqueta">FK</span> ';
          LDestino := '<span class="esq-rel">→ ' + Esc(LRelacion.TablaDestino) + '.' + Esc(LRelacion.ColumnaDestino) + '</span>';
        end;
      LSb.Append('<li><code>' + Esc(LColumna.Nombre) + '</code><span class="esq-num">' + Esc(LColumna.Tipo) + '</span>' +
        LEtiqueta + LDestino + '</li>');
    end;
    LSb.Append('</ul>');
    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

/// <summary>Lista de relaciones de una dirección: las que salen de la tabla o las que llegan a ella.</summary>
function RelacionesHtml(const ATitulo: string; const ARelaciones: TArray<TRelacionBD>; ASaliente: Boolean): string;
var
  LSb: TStringBuilder;
  LRelacion: TRelacionBD;
begin
  if Length(ARelaciones) = 0 then
    Exit('');
  LSb := TStringBuilder.Create;
  try
    LSb.Append('<p class="esq-enlaces"><strong>' + ATitulo + '</strong> ');
    for LRelacion in ARelaciones do
      if ASaliente then
        LSb.Append('<span class="esq-rel"><code>' + Esc(LRelacion.ColumnaOrigen) + '</code> → ' +
          EnlaceTabla(LRelacion.TablaDestino) + '.<code>' + Esc(LRelacion.ColumnaDestino) + '</code></span> ')
      else
        LSb.Append('<span class="esq-rel">' + EnlaceTabla(LRelacion.TablaDestino) + '.<code>' +
          Esc(LRelacion.ColumnaOrigen) + '</code> → <code>' + Esc(LRelacion.ColumnaDestino) + '</code></span> ');
    LSb.Append('</p>');
    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

class procedure TControladorEsquema.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LConexion: TFDConnection;
  LTablas: TArray<TTablaBD>;
  LTabla: TTablaBD;
  LSb: TStringBuilder;
  LDatos: TList<TTablaBD>;
  LTodas: TList<TTablaBD>;
  LInternas, LRelaciones, LRegistrosDatos, LMaximo: Int64;
  LPorcentaje: Double;
  LContador: Integer;
  LCuerpo: string;
begin
  LConexion := TFabricaConexiones.Conexion;
  LTablas := TMapaBD.Leer(LConexion);

  LDatos := TList<TTablaBD>.Create;
  LTodas := TList<TTablaBD>.Create;
  try
    LInternas := 0;
    LRelaciones := 0;
    LRegistrosDatos := 0;
    LMaximo := 1;
    for LTabla in LTablas do
    begin
      LRelaciones := LRelaciones + Length(LTabla.Salientes);
      LTodas.Add(LTabla);
      if LTabla.Interna then
        Inc(LInternas)
      else
      begin
        LDatos.Add(LTabla);
        if LTabla.Registros > 0 then
          LRegistrosDatos := LRegistrosDatos + LTabla.Registros;
        if LTabla.Registros > LMaximo then
          LMaximo := LTabla.Registros;
      end;
    end;

    // Las tablas de datos, de más a menos registros (a igualdad, por nombre).
    LDatos.Sort(TComparer<TTablaBD>.Construct(
      function(const A, B: TTablaBD): Integer
      begin
        if A.Registros > B.Registros then
          Result := -1
        else if A.Registros < B.Registros then
          Result := 1
        else
          Result := CompareText(A.Nombre, B.Nombre);
      end));

    LSb := TStringBuilder.Create;
    try
      LSb.Append(EstiloEsquema);
      LSb.Append('<p class="esq-enlaces">' + Tr('Estadísticas de la base de datos, en solo lectura. Pulsa el nombre de ' +
        'una tabla para ver sus campos y relaciones, o «Ver registros» para abrirla en el editor de tablas.') + '</p>');

      LSb.Append('<div class="esq-kpis">');
      LSb.Append('<div class="esq-kpi"><b>' + Miles(LDatos.Count) + '</b><span>' + Tr('tablas de datos') +
        '</span></div>');
      LSb.Append('<div class="esq-kpi"><b>' + Miles(LRegistrosDatos) + '</b><span>' + Tr('registros en tablas de datos') +
        '</span></div>');
      LSb.Append('<div class="esq-kpi"><b>' + Miles(LRelaciones) + '</b><span>' + Tr('relaciones (claves foráneas)') +
        '</span></div>');
      LSb.Append('<div class="esq-kpi"><b>' + Miles(LInternas) + '</b><span>' + Tr('tablas internas (FTS5 y vectores)') +
        '</span></div>');
      LSb.Append('</div>');

      LSb.Append('<h2>' + Tr('Tablas de datos con más registros') + '</h2><div class="esq-barras">');
      LContador := 0;
      for LTabla in LDatos do
      begin
        if (LTabla.Registros <= 0) or (LContador >= MaximoBarras) then
          Break;
        LPorcentaje := 100 * LTabla.Registros / LMaximo;
        LSb.Append('<div class="esq-barra"><a href="/tablas?t=' + Esc(LTabla.Nombre) + '"><code>' + Esc(LTabla.Nombre) +
          '</code></a><div class="esq-pista"><div class="esq-relleno" style="width:' +
          FormatFloat('0.##', LPorcentaje, TFormatSettings.Create('en-US')) + '%"></div></div>' +
          '<span class="esq-num">' + Miles(LTabla.Registros) + '</span></div>');
        Inc(LContador);
      end;
      LSb.Append('</div>');

      LSb.Append('<h2>' + Tr('Todas las tablas') + '</h2><div class="esq-tabla"><table><thead><tr>' +
        '<th>' + Tr('Tabla') + '</th><th>' + Tr('Tipo') + '</th><th>' + Tr('Registros') + '</th><th>' + Tr('Campos') +
        '</th><th>' + Tr('Apunta a') + '</th><th>' + Tr('Apuntada por') + '</th></tr></thead><tbody>');
      for LTabla in LTodas do
        LSb.Append('<tr><td>' + EnlaceTabla(LTabla.Nombre) + '</td><td>' +
          IfThen(LTabla.Interna, Tr('interna'), Tr('datos')) + '</td><td class="esq-num">' + Registros(LTabla) +
          '</td><td class="esq-num">' + IntToStr(Length(LTabla.Columnas)) + '</td><td class="esq-num">' +
          IntToStr(Length(LTabla.Salientes)) + '</td><td class="esq-num">' + IntToStr(Length(LTabla.Entrantes)) +
          '</td></tr>');
      LSb.Append('</tbody></table></div>');

      LSb.Append('<h2>' + Tr('Campos y relaciones de cada tabla') + '</h2>');
      for LTabla in LTodas do
      begin
        LSb.Append('<details class="esq-detalle" id="t-' + Esc(LTabla.Nombre) + '"><summary><code>' + Esc(LTabla.Nombre) +
          '</code> <span>— ' + TrF('%d campos, %s registros, %s', [Length(LTabla.Columnas), Registros(LTabla),
          IfThen(LTabla.Interna, Tr('interna'), Tr('datos'))]) + '</span></summary>');
        LSb.Append('<p class="esq-enlaces"><a href="/tablas?t=' + Esc(LTabla.Nombre) + '">' + Tr('Ver registros') +
          '</a></p>');
        LSb.Append(CamposHtml(LTabla));
        LSb.Append(RelacionesHtml(Tr('Apunta a:'), LTabla.Salientes, True));
        LSb.Append(RelacionesHtml(Tr('Apuntada por:'), LTabla.Entrantes, False));
        LSb.Append('</details>');
      end;

      LCuerpo := LSb.ToString;
    finally
      LSb.Free;
    end;

    AResponse.StatusCode := 200;
    AResponse.ContentType := TipoHtml;
    AResponse.Content := TPlantillas.Renderizar('informe.html').Replace(MarcadorTitulo, Tr('Esquema de datos'))
      .Replace(MarcadorContenido, LCuerpo);
  finally
    LTodas.Free;
    LDatos.Free;
  end;
end;

end.
