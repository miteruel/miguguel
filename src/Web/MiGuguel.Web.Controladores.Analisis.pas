// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Analisis;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Página /analisis: métricas del código indexado (resumen por raíz, extensiones, rutinas y clases más grandes,
  /// archivos más grandes e histograma de tamaño de rutinas). Parámetros opcionales: raiz (nombre) y carpeta (ruta).
  /// </summary>
  TControladorAnalisis = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Diagnostics,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Analisis,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Nucleo.Formato,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorAnalisis = '<!--ANALISIS-->';
  LimiteTop = 20;

function Esc(const ATexto: string): string;
begin
  Result := TBuscador.EscaparHtml(ATexto);
end;

/// <summary>Número con separador de miles con punto (formato español).</summary>
function Num(AValor: Int64): string;
var
  LFormato: TFormatSettings;
begin
  LFormato := TFormatSettings.Invariant;
  LFormato.ThousandSeparator := '.';
  Result := FormatFloat('#,##0', AValor, LFormato);
end;

/// <summary>Quita las '\' finales de una ruta de carpeta.</summary>
function QuitarBarraFinal(const ARuta: string): string;
begin
  Result := ARuta;
  while (Result <> '') and (Result[Length(Result)] = '\') do
    Delete(Result, Length(Result), 1);
end;

/// <summary>Enlace al visor de un archivo, con ancla a una línea si se indica.</summary>
function UrlVisor(AArchivoId: Int64; ALinea: Int64): string;
begin
  if ALinea > 0 then
    Result := '/archivo/ver?id=' + IntToStr(AArchivoId) + '&linea=' + IntToStr(ALinea) + '#L' + IntToStr(ALinea)
  else
    Result := '/archivo/ver?id=' + IntToStr(AArchivoId);
end;

/// <summary>Celda de tabla. AHtml ya viene escapado (o es un enlace construido con Esc).</summary>
function Celda(const AEtiqueta, AHtml: string): string;
begin
  Result := '<td data-etiqueta="' + Esc(AEtiqueta) + '">' + AHtml + '</td>';
end;

/// <summary>Tabla con clase tabla dentro de un contenedor que permite desplazarla en horizontal.</summary>
function Tabla(const ACabeceras: array of string; const AFilas: TArray<string>): string;
var
  LCabecera, LFila: string;
begin
  if Length(AFilas) = 0 then
    Exit('<p class="vacio">' + Tr('Ninguno.') + '</p>');
  LCabecera := '';
  for LFila in ACabeceras do
    LCabecera := LCabecera + '<th>' + Esc(LFila) + '</th>';
  Result := '<div class="analisis-tabla"><table class="tabla"><thead><tr>' + LCabecera +
    '</tr></thead><tbody>';
  for LFila in AFilas do
    Result := Result + LFila;
  Result := Result + '</tbody></table></div>';
end;

function Seccion(const ATitulo, AIntro, AContenido: string): string;
begin
  Result := '<section class="analisis-seccion"><h2>' + Esc(ATitulo) + '</h2>';
  if AIntro <> '' then
    Result := Result + '<p class="resumen">' + Esc(AIntro) + '</p>';
  Result := Result + AContenido + '</section>';
end;

function Formulario(const AAmbito: TAmbitoAnalisis; const ARaices: TArray<string>): string;
var
  LRaiz: string;
  LOpciones: string;
begin
  LOpciones := '<option value="">' + Tr('Todas las raíces') + '</option>';
  for LRaiz in ARaices do
    LOpciones := LOpciones + '<option value="' + Esc(LRaiz) + '"' +
      IfThen(SameText(LRaiz, AAmbito.Raiz), ' selected', '') + '>' + Esc(LRaiz) + '</option>';

  Result := '<form class="analisis-filtro" method="get" action="/analisis">' +
    '<label>' + Tr('Raíz') + ' <select name="raiz">' + LOpciones + '</select></label>' +
    '<label>' + Tr('Carpeta') + ' <input type="text" name="carpeta" value="' + Esc(AAmbito.Carpeta) +
    '" placeholder="' + Tr('Ruta completa de una carpeta (opcional)') + '"></label>' +
    '<button type="submit">' + Tr('Aplicar') + '</button>';
  if (AAmbito.Raiz <> '') or (AAmbito.Carpeta <> '') then
    Result := Result + '<a class="quitar" href="/analisis">' + Tr('Quitar filtro') + '</a>';
  Result := Result + '</form>';
end;

function SeccionResumen(const ARaices: TArray<TResumenRaiz>): string;
var
  LFilas: TArray<string>;
  LRaiz: TResumenRaiz;
  I: Integer;
begin
  SetLength(LFilas, Integer(Length(ARaices)));
  for I := 0 to Integer(Length(ARaices)) - 1 do
  begin
    LRaiz := ARaices[I];
    LFilas[I] := '<tr>' + Celda(Tr('Raíz'), Esc(LRaiz.Nombre)) +
      Celda(Tr('Archivos'), Num(LRaiz.Archivos)) +
      Celda(Tr('Tamaño'), Esc(TFormato.Tamano(LRaiz.Tamano))) +
      Celda(Tr('Líneas no vacías'), Num(LRaiz.Lineas)) +
      Celda(Tr('Unidades'), Num(LRaiz.Unidades)) +
      Celda(Tr('Clases'), Num(LRaiz.Clases)) +
      Celda(Tr('Rutinas'), Num(LRaiz.Rutinas)) +
      Celda(Tr('Propiedades'), Num(LRaiz.Propiedades)) + '</tr>';
  end;
  Result := Seccion(Tr('Resumen por raíz'),
    Tr('Rutinas: function, procedure, constructor y destructor. Una rutina declarada en la interface y ' +
    'implementada después cuenta dos veces (declaración y cuerpo).'),
    Tabla([Tr('Raíz'), Tr('Archivos'), Tr('Tamaño'), Tr('Líneas no vacías'), Tr('Unidades'), Tr('Clases'), Tr('Rutinas'), Tr('Propiedades')],
      LFilas));
end;

function SeccionExtensiones(const AExtensiones: TArray<TResumenExtension>): string;
var
  LFilas: TArray<string>;
  LExtension: TResumenExtension;
  I: Integer;
  LEtiqueta: string;
begin
  SetLength(LFilas, Integer(Length(AExtensiones)));
  for I := 0 to Integer(Length(AExtensiones)) - 1 do
  begin
    LExtension := AExtensiones[I];
    LEtiqueta := LExtension.Extension;
    if LEtiqueta = '' then
      LEtiqueta := Tr('(sin extensión)');
    LFilas[I] := '<tr>' + Celda(Tr('Extensión'), Esc(LEtiqueta)) +
      Celda(Tr('Archivos'), Num(LExtension.Archivos)) +
      Celda(Tr('Tamaño'), Esc(TFormato.Tamano(LExtension.Tamano))) +
      Celda(Tr('Líneas no vacías'), Num(LExtension.Lineas)) + '</tr>';
  end;
  Result := Seccion(Tr('Por extensión'), '', Tabla([Tr('Extensión'), Tr('Archivos'), Tr('Tamaño'), Tr('Líneas no vacías')], LFilas));
end;

function SeccionRutinas(const ARutinas: TArray<TRutinaLarga>): string;
var
  LFilas: TArray<string>;
  LRutina: TRutinaLarga;
  I: Integer;
begin
  SetLength(LFilas, Integer(Length(ARutinas)));
  for I := 0 to Integer(Length(ARutinas)) - 1 do
  begin
    LRutina := ARutinas[I];
    LFilas[I] := '<tr>' + Celda(Tr('Rutina'), '<code>' + Esc(LRutina.Nombre) + '</code>') +
      Celda(Tr('Raíz'), Esc(LRutina.Raiz)) +
      Celda(Tr('Archivo'), '<span title="' + Esc(LRutina.Ruta) + '">' + Esc(LRutina.Archivo) + '</span>') +
      Celda(Tr('Líneas'), Num(LRutina.Lineas)) +
      Celda(Tr('Ver'), '<a href="' + Esc(UrlVisor(LRutina.ArchivoId, LRutina.LineaInicio)) + '">' + Tr('Ver') +
        '</a>') + '</tr>';
  end;
  Result := Seccion(TrF('Las %d rutinas más largas', [LimiteTop]), '',
    Tabla([Tr('Rutina'), Tr('Raíz'), Tr('Archivo'), Tr('Líneas'), Tr('Ver')], LFilas));
end;

function SeccionArchivos(const AArchivos: TArray<TArchivoGrande>): string;
var
  LFilas: TArray<string>;
  LArchivo: TArchivoGrande;
  I: Integer;
begin
  SetLength(LFilas, Integer(Length(AArchivos)));
  for I := 0 to Integer(Length(AArchivos)) - 1 do
  begin
    LArchivo := AArchivos[I];
    LFilas[I] := '<tr>' + Celda(Tr('Archivo'), '<a href="' + Esc(UrlVisor(LArchivo.Id, 0)) + '">' +
      Esc(LArchivo.Nombre) + '</a>') +
      Celda(Tr('Raíz'), Esc(LArchivo.Raiz)) +
      Celda(Tr('Tamaño'), Esc(TFormato.Tamano(LArchivo.Tamano))) +
      Celda(Tr('Ruta'), '<span class="ruta">' + Esc(LArchivo.Ruta) + '</span>') + '</tr>';
  end;
  Result := Seccion(TrF('Los %d archivos más grandes', [LimiteTop]), '',
    Tabla([Tr('Archivo'), Tr('Raíz'), Tr('Tamaño'), Tr('Ruta')], LFilas));
end;

function SeccionClases(const AClases: TArray<TClaseConMetodos>): string;
var
  LFilas: TArray<string>;
  LClase: TClaseConMetodos;
  I: Integer;
begin
  SetLength(LFilas, Integer(Length(AClases)));
  for I := 0 to Integer(Length(AClases)) - 1 do
  begin
    LClase := AClases[I];
    LFilas[I] := '<tr>' + Celda(Tr('Clase'), '<code>' + Esc(LClase.Nombre) + '</code>') +
      Celda(Tr('Raíz'), Esc(LClase.Raiz)) +
      Celda(Tr('Archivo'), '<a href="' + Esc(UrlVisor(LClase.ArchivoId, 0)) + '" title="' + Esc(LClase.Ruta) + '">' +
        Esc(ExtractFileName(LClase.Ruta)) + '</a>') +
      Celda(Tr('Métodos'), Num(LClase.Metodos)) + '</tr>';
  end;
  Result := Seccion(TrF('Las %d clases con más métodos', [LimiteTop]),
    Tr('Métodos distintos por clase (un método declarado y después implementado cuenta una vez).'),
    Tabla([Tr('Clase'), Tr('Raíz'), Tr('Archivo'), Tr('Métodos')], LFilas));
end;

function SeccionHistograma(const ARangos: TArray<TRangoRutina>): string;
var
  LMaximo: Int64;
  LRango: TRangoRutina;
  LPorcentaje: Integer;
  LCuerpo: string;
begin
  LMaximo := 0;
  for LRango in ARangos do
    if LRango.Rutinas > LMaximo then
      LMaximo := LRango.Rutinas;

  LCuerpo := '<div class="analisis-histograma" role="img" aria-label="' +
    Tr('Distribución de rutinas por líneas') + '">';
  for LRango in ARangos do
  begin
    if LMaximo = 0 then
      LPorcentaje := 0
    else
      LPorcentaje := Integer((LRango.Rutinas * 100) div LMaximo);
    LCuerpo := LCuerpo + '<div class="analisis-barra">' +
      '<span class="analisis-rango">' + TrF('%s líneas', [Esc(LRango.Etiqueta)]) + '</span>' +
      '<span class="analisis-pista"><span class="analisis-relleno" style="width: ' + IntToStr(LPorcentaje) +
      '%"></span></span>' +
      '<span class="analisis-cuenta">' + Num(LRango.Rutinas) + '</span></div>';
  end;
  LCuerpo := LCuerpo + '</div>';
  Result := Seccion(Tr('Distribución del tamaño de las rutinas'),
    Tr('Líneas de cada rutina, desde su cabecera hasta el end; cada barra es un rango.'), LCuerpo);
end;

class procedure TControladorAnalisis.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LCronometro: TStopwatch;
  LAmbito: TAmbitoAnalisis;
  LRaices: TArray<string>;
  LResumen: TArray<TResumenRaiz>;
  LExtensiones: TArray<TResumenExtension>;
  LRutinas: TArray<TRutinaLarga>;
  LArchivos: TArray<TArchivoGrande>;
  LClases: TArray<TClaseConMetodos>;
  LHistograma: TArray<TRangoRutina>;
  LEtiquetaAmbito, LCuerpo: string;
begin
  LCronometro := TStopwatch.StartNew;
  LAmbito.Raiz := Trim(ParametroConsulta(ARequest, 'raiz'));
  LAmbito.Carpeta := QuitarBarraFinal(Trim(ParametroConsulta(ARequest, 'carpeta')));

  // Cada método toma y suelta el lock de la conexión por su cuenta; no hay trabajo de red aquí.
  LRaices := TAnalisisCodigo.Raices;
  LResumen := TAnalisisCodigo.ResumenPorRaiz(LAmbito);
  LExtensiones := TAnalisisCodigo.PorExtension(LAmbito);
  LRutinas := TAnalisisCodigo.RutinasMasLargas(LAmbito, LimiteTop);
  LArchivos := TAnalisisCodigo.ArchivosMasGrandes(LAmbito, LimiteTop);
  LClases := TAnalisisCodigo.ClasesConMasMetodos(LAmbito, LimiteTop);
  LHistograma := TAnalisisCodigo.HistogramaRutinas(LAmbito);

  if (LAmbito.Raiz <> '') and (LAmbito.Carpeta <> '') then
    LEtiquetaAmbito := TrF('Ámbito: raíz %s, carpeta %s. Calculado en %d ms.', [LAmbito.Raiz, LAmbito.Carpeta,
      LCronometro.ElapsedMilliseconds])
  else if LAmbito.Raiz <> '' then
    LEtiquetaAmbito := TrF('Ámbito: raíz %s. Calculado en %d ms.', [LAmbito.Raiz, LCronometro.ElapsedMilliseconds])
  else if LAmbito.Carpeta <> '' then
    LEtiquetaAmbito := TrF('Ámbito: todas las raíces, carpeta %s. Calculado en %d ms.', [LAmbito.Carpeta,
      LCronometro.ElapsedMilliseconds])
  else
    LEtiquetaAmbito := TrF('Ámbito: todas las raíces. Calculado en %d ms.', [LCronometro.ElapsedMilliseconds]);

  LCuerpo := Formulario(LAmbito, LRaices) +
    '<p class="resumen analisis-ambito">' + Esc(LEtiquetaAmbito) + '</p>' +
    SeccionResumen(LResumen) +
    SeccionExtensiones(LExtensiones) +
    SeccionRutinas(LRutinas) +
    SeccionArchivos(LArchivos) +
    SeccionClases(LClases) +
    SeccionHistograma(LHistograma);

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('analisis.html').Replace(MarcadorAnalisis, LCuerpo);
end;

end.
