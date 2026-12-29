// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.GrafoDependencias;

interface

type
  /// <summary>Una unidad del grafo. Url vacía: no se puede abrir (unidad externa, no indexada).</summary>
  TNodoGrafo = record
    Texto: string;
    Url: string;
    /// <summary>Unidad no indexada (de la RTL, de una librería...): se dibuja atenuada.</summary>
    Externo: Boolean;
    /// <summary>Forma parte de una dependencia circular: se dibuja resaltada.</summary>
    Circular: Boolean;
  end;

const
  /// <summary>Unidades que se dibujan por lado; las demás se resumen en «… y N más».</summary>
  MaxNodosPorLado = 16;

/// <summary>
/// Grafo de una unidad en SVG: a la izquierda las unidades que la usan, en el centro ella y a la derecha las que
/// ella usa, con una flecha de la que usa a la usada. Todo el texto va escapado y los nodos con Url son enlaces.
/// AUsadaPor y AUsa pueden tener más elementos de los que caben: se dibujan los primeros y se avisa del resto.
/// Los rótulos de cada lado y la descripción accesible se pueden cambiar para otras relaciones, como la herencia.
/// </summary>
function GrafoSvg(const ACentro: TNodoGrafo; const AUsadaPor, AUsa: TArray<TNodoGrafo>;
  const ARotuloIzquierdo: string = 'la usan'; const ARotuloDerecho: string = 'usa';
  const ADescripcion: string = 'Grafo de dependencias de'): string;

implementation

uses
  System.Math,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador;

const
  Ancho = 960;
  AnchoNodo = 270;
  AnchoCentro = 250;
  AltoNodo = 28;
  Separacion = 8;
  Margen = 12;
  // Espacio superior para los rótulos «la usan» y «usa».
  Cabecera = 20;
  MaxCaracteres = 36;

function Acortar(const ATexto: string): string;
begin
  if Length(ATexto) <= MaxCaracteres then
    Result := ATexto
  else
    Result := Copy(ATexto, 1, MaxCaracteres - 1) + '…';
end;

function Num(AValor: Integer): string;
begin
  Result := IntToStr(AValor);
end;

/// <summary>Un rectángulo con su texto, como enlace si tiene Url.</summary>
function Nodo(const ANodo: TNodoGrafo; X, Y, AAncho: Integer; const AClaseExtra: string): string;
var
  LClase, LContenido: string;
begin
  LClase := 'nodo' + AClaseExtra;
  if ANodo.Externo then
    LClase := LClase + ' externo';
  if ANodo.Circular then
    LClase := LClase + ' circular';
  LContenido := '<rect class="' + LClase + '" x="' + Num(X) + '" y="' + Num(Y) + '" width="' + Num(AAncho) +
    '" height="' + Num(AltoNodo) + '" rx="6"/><text x="' + Num(X + AAncho div 2) + '" y="' + Num(Y + 18) +
    '" text-anchor="middle" class="' + LClase + '">' + TBuscador.EscaparHtml(Acortar(ANodo.Texto)) + '</text>' +
    '<title>' + TBuscador.EscaparHtml(ANodo.Texto) + '</title>';
  if ANodo.Url <> '' then
    Result := '<a href="' + TBuscador.EscaparHtml(ANodo.Url) + '">' + LContenido + '</a>'
  else
    Result := '<g>' + LContenido + '</g>';
end;

function Linea(X1, Y1, X2, Y2: Integer; ACircular: Boolean): string;
var
  LMedio: Integer;
begin
  LMedio := (X1 + X2) div 2;
  Result := '<path class="enlace' + IfThen(ACircular, ' circular', '') + '" d="M ' + Num(X1) + ' ' + Num(Y1) +
    ' C ' + Num(LMedio) + ' ' + Num(Y1) + ', ' + Num(LMedio) + ' ' + Num(Y2) + ', ' + Num(X2) + ' ' + Num(Y2) +
    '" marker-end="url(#flecha)"/>';
end;

function GrafoSvg(const ACentro: TNodoGrafo; const AUsadaPor, AUsa: TArray<TNodoGrafo>;
  const ARotuloIzquierdo, ARotuloDerecho, ADescripcion: string): string;
var
  LSalida: TStringBuilder;
  LIzq, LDer, LAlto, LCentroY, LXIzq, LXDer, LXCentro, I, Y, LCuenta: Integer;

  function YDe(AIndice, ACantidad: Integer): Integer;
  begin
    // Los nodos de un lado se centran verticalmente respecto al alto total.
    Result := Cabecera + Margen + (LAlto - Cabecera - 2 * Margen - ACantidad * (AltoNodo + Separacion) + Separacion) div 2 +
      AIndice * (AltoNodo + Separacion);
  end;

  procedure Resto(AX, AY, AAncho, ARestantes: Integer);
  begin
    LSalida.Append('<text class="mas" x="').Append(Num(AX + AAncho div 2)).Append('" y="').Append(Num(AY + 18))
      .Append('" text-anchor="middle">… y ').Append(Num(ARestantes)).Append(' más</text>');
  end;

begin
  LIzq := Min(Integer(Length(AUsadaPor)), MaxNodosPorLado);
  LDer := Min(Integer(Length(AUsa)), MaxNodosPorLado);
  // Una fila extra por lado cuando hay más unidades de las que se dibujan.
  if Integer(Length(AUsadaPor)) > MaxNodosPorLado then
    Inc(LIzq);
  if Integer(Length(AUsa)) > MaxNodosPorLado then
    Inc(LDer);
  LAlto := Max(Max(LIzq, LDer), 1) * (AltoNodo + Separacion) + 2 * Margen + Cabecera;
  LCentroY := Cabecera + (LAlto - Cabecera) div 2 - AltoNodo div 2;
  LXIzq := Margen;
  LXDer := Ancho - Margen - AnchoNodo;
  LXCentro := (Ancho - AnchoCentro) div 2;

  LSalida := TStringBuilder.Create;
  try
    LSalida.Append('<svg class="grafo" viewBox="0 0 ').Append(Num(Ancho)).Append(' ').Append(Num(LAlto))
      .Append('" role="img" aria-label="').Append(TBuscador.EscaparHtml(ADescripcion)).Append(' ')
      .Append(TBuscador.EscaparHtml(ACentro.Texto))
      .Append('"><defs><marker id="flecha" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" ')
      .Append('orient="auto-start-reverse"><path d="M 0 0 L 10 5 L 0 10 z" class="punta"/></marker></defs>');

    // Primero las líneas y después los nodos, para que los nodos queden encima.
    LCuenta := Min(Integer(Length(AUsadaPor)), MaxNodosPorLado);
    for I := 0 to LCuenta - 1 do
    begin
      Y := YDe(I, LIzq);
      LSalida.Append(Linea(LXIzq + AnchoNodo, Y + AltoNodo div 2, LXCentro, LCentroY + AltoNodo div 2,
        AUsadaPor[I].Circular));
    end;
    LCuenta := Min(Integer(Length(AUsa)), MaxNodosPorLado);
    for I := 0 to LCuenta - 1 do
    begin
      Y := YDe(I, LDer);
      LSalida.Append(Linea(LXCentro + AnchoCentro, LCentroY + AltoNodo div 2, LXDer, Y + AltoNodo div 2,
        AUsa[I].Circular));
    end;

    LCuenta := Min(Integer(Length(AUsadaPor)), MaxNodosPorLado);
    for I := 0 to LCuenta - 1 do
      LSalida.Append(Nodo(AUsadaPor[I], LXIzq, YDe(I, LIzq), AnchoNodo, ''));
    if Integer(Length(AUsadaPor)) > MaxNodosPorLado then
      Resto(LXIzq, YDe(LCuenta, LIzq), AnchoNodo, Integer(Length(AUsadaPor)) - MaxNodosPorLado);

    LCuenta := Min(Integer(Length(AUsa)), MaxNodosPorLado);
    for I := 0 to LCuenta - 1 do
      LSalida.Append(Nodo(AUsa[I], LXDer, YDe(I, LDer), AnchoNodo, ''));
    if Integer(Length(AUsa)) > MaxNodosPorLado then
      Resto(LXDer, YDe(LCuenta, LDer), AnchoNodo, Integer(Length(AUsa)) - MaxNodosPorLado);

    LSalida.Append(Nodo(ACentro, LXCentro, LCentroY, AnchoCentro, ' centro'));
    LSalida.Append('<text class="rotulo" x="').Append(Num(LXIzq + AnchoNodo div 2)).Append('" y="12" ')
      .Append('text-anchor="middle">').Append(TBuscador.EscaparHtml(ARotuloIzquierdo))
      .Append('</text><text class="rotulo" x="').Append(Num(LXDer + AnchoNodo div 2))
      .Append('" y="12" text-anchor="middle">').Append(TBuscador.EscaparHtml(ARotuloDerecho)).Append('</text></svg>');
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

end.
