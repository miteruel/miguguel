// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Llamadas;

// Página /llamadas: árbol de llamadas de una rutina dibujado como SVG en el servidor (sin JavaScript externo).
// Cada nodo es un enlace: pulsarlo vuelve a dibujar el árbol desde esa rutina. Solo lee.

interface

uses
  Web.HTTPApp;

type
  /// <summary>Unidad, rutina y listas que muestra la página, ya validadas contra el trabajo.</summary>
  TSeleccionLlamadas = record
    Unidad: string;
    Nombre: string;
    Unidades: TArray<string>;
    Rutinas: TArray<string>;
  end;

  /// <summary>Página /llamadas?trabajo=ID&amp;name=RUTINA&amp;depth=N.</summary>
  TControladorLlamadas = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>
    /// Elige la unidad y la rutina a mostrar. La unidad pedida manda: si la rutina pedida no está en ella, se toma la
    /// primera de esa unidad. Solo un enlace sin unidad (uno antiguo) se abre en la unidad que define la rutina.
    /// </summary>
    class function Seleccionar(ATrabajo: Integer; const AUnidadPedida, ANombrePedido: string): TSeleccionLlamadas; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Math,
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Secuencia,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Datos.Conexion,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Modulos,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  AnchoCaja = 230;
  AltoCaja = 30;
  Separacion = 14;
  Margen = 16;
  AnchoColumna = 290;
  // Espacio a la derecha de la última columna para su botón de pliegue (centro a 16 px de la caja, radio 9).
  AnchoBoton = 30;
  LongitudEtiqueta = 34;
  // Nivel hasta el que se cuenta el valor de cada rutina cuando la casilla «hasta nivel 8» está marcada.
  NivelCalculo = 8;
  // Largo de la etiqueta cuando la caja también lleva el valor a la derecha.
  LongitudConValor = 22;

/// <summary>
/// Enlace a dibujar el árbol desde una rutina. Lleva su unidad: sin ella la página elegiría la primera del trabajo y la
/// rutina no estaría en su lista (el nodo se dibujaba como «Activo», la primera rutina de esa unidad).
/// </summary>
function UrlRutina(ATrabajo: Integer; const ANombre, AUnidad: string; AProfundidad: Integer; const ASufijo: string): string;
begin
  Result := '/llamadas?trabajo=' + IntToStr(ATrabajo);
  if AUnidad <> '' then
    Result := Result + '&unidad=' + TNetEncoding.URL.Encode(AUnidad);
  Result := Result + '&name=' + TNetEncoding.URL.Encode(ANombre) + '&depth=' + IntToStr(AProfundidad) + ASufijo;
end;

/// <summary>Las dos casillas de la vista, como parámetros de la URL: así se conservan al pulsar un nodo o un botón.</summary>
function SufijoVista(AOcultar, AProf8: Boolean): string;
begin
  Result := '';
  if AOcultar then
    Result := Result + '&ocultar=1';
  if AProf8 then
    Result := Result + '&prof8=1';
end;


/// <summary>Etiqueta corta para la caja; el nombre completo va en el título del nodo.</summary>
function Recortada(const ATexto: string): string;
begin
  if Length(ATexto) > LongitudEtiqueta then
    Result := Copy(ATexto, 1, LongitudEtiqueta - 3) + '...'
  else
    Result := ATexto;
end;

/// <summary>Selector de trabajos con enlace a su árbol de llamadas (sin trabajo elegido).</summary>
function Selector: string;
var
  LTrabajo: TTrabajo;
  LTrabajos: TArray<TTrabajo>;
begin
  LTrabajos := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
  if Length(LTrabajos) = 0 then
    Exit('<p class="vacio">' + Tr('No hay trabajos indexados.') + '</p>');
  Result := '<p class="meta">' + TrF('Elige un trabajo y escribe una rutina (con clase si la tiene, por ejemplo %s).',
    ['<code>TColaTareas.Aprobar</code>']) + '</p><ul>';
  for LTrabajo in LTrabajos do
    Result := Result + '<li><a href="/llamadas?trabajo=' + IntToStr(LTrabajo.Id) + '">' +
      TPlantillas.Escapar(LTrabajo.Nombre) + '</a></li>';
  Result := Result + '</ul>';
end;

/// <summary>
/// Formulario: unidad, rutina de esa unidad y niveles. Al cambiar la unidad se reenvía solo, y la página vuelve a
/// cargar las rutinas de la nueva unidad.
/// </summary>
function Formulario(ATrabajo, AProfundidad: Integer; const AUnidad, ANombre: string; const AUnidades,
  ARutinas: TArray<string>; AOcultar, AProf8: Boolean): string;
var
  LItem: string;
  LNivel: Integer;
begin
  Result := '<form method="get" action="/llamadas" class="ambito"><input type="hidden" name="trabajo" value="' +
    IntToStr(ATrabajo) + '"><label>' + Tr('Unidad') + ' <select name="unidad" onchange="this.form.submit()">';
  for LItem in AUnidades do
    Result := Result + '<option value="' + TPlantillas.Escapar(LItem) + '"' +
      IfThen(SameText(LItem, AUnidad), ' selected', '') + '>' + TPlantillas.Escapar(LItem) + '</option>';
  Result := Result + '</select></label> <label>' + Tr('Rutina') + ' <select name="name">';
  for LItem in ARutinas do
    Result := Result + '<option value="' + TPlantillas.Escapar(LItem) + '"' +
      IfThen(LItem = ANombre, ' selected', '') + '>' + TPlantillas.Escapar(LItem) + '</option>';
  Result := Result + '</select></label> <label>' + Tr('Niveles') + ' <select name="depth">';
  for LNivel := 1 to TSecuencia.MaxProfundidad do
    Result := Result + '<option value="' + IntToStr(LNivel) + '"' +
      IfThen(LNivel = AProfundidad, ' selected', '') + '>' + IntToStr(LNivel) + '</option>';
  Result := Result + '</select></label> <label class="casilla"><input type="checkbox" name="ocultar" value="1"' +
    IfThen(AOcultar, ' checked', '') + '> ' + Tr('Ocultar las rutinas sin llamadas') + '</label>' +
    ' <label class="casilla"><input type="checkbox" name="prof8" value="1"' + IfThen(AProf8, ' checked', '') +
    '> ' + TrF('Valor hasta el nivel %d', [NivelCalculo]) + '</label> <button type="submit">' + Tr('Dibujar') +
    '</button></form>';
end;

/// <summary>Niveles por distancia desde la raíz, en anchura. Cada nodo tiene un solo nivel (el primero que lo alcanza).</summary>
function NivelesDesde(const ARaiz: string; const AAristas: TArray<TArista>): TDictionary<string, Integer>;
var
  LCola: TQueue<string>;
  LActual: string;
  LArista: TArista;
begin
  Result := TDictionary<string, Integer>.Create;
  LCola := TQueue<string>.Create;
  try
    Result.Add(ARaiz, 0);
    LCola.Enqueue(ARaiz);
    while LCola.Count > 0 do
    begin
      LActual := LCola.Dequeue;
      for LArista in AAristas do
        if (LArista.Desde = LActual) and not Result.ContainsKey(LArista.Hacia) then
        begin
          Result.Add(LArista.Hacia, Result[LActual] + 1);
          LCola.Enqueue(LArista.Hacia);
        end;
    end;
  finally
    LCola.Free;
  end;
end;

/// <summary>SVG del árbol: una columna por nivel, las aristas de izquierda a derecha y cada nodo como enlace.</summary>
/// <summary>Enlace a la página del árbol con sus ramas plegadas (cerrados) y su raíz, sin tocar el resto de la vista.</summary>
function UrlPlegado(ATrabajo: Integer; const ARaiz, AUnidad: string; AProfundidad: Integer;
  const ACerradas: TArray<string>; const ASufijo: string): string;
begin
  Result := '/llamadas?trabajo=' + IntToStr(ATrabajo);
  if AUnidad <> '' then
    Result := Result + '&unidad=' + TNetEncoding.URL.Encode(AUnidad);
  Result := Result + '&name=' + TNetEncoding.URL.Encode(ARaiz) + '&depth=' + IntToStr(AProfundidad);
  if Length(ACerradas) > 0 then
    Result := Result + '&cerrados=' + TNetEncoding.URL.Encode(string.Join('|', ACerradas));
  Result := Result + ASufijo;
end;

/// <summary>La lista de ramas plegadas con ANodo añadido (ACerrar) o quitado (expandir).</summary>
function ConNodo(const ACerradas: TArray<string>; const ANodo: string; ACerrar: Boolean): TArray<string>;
var
  LLista: TList<string>;
  LItem: string;
begin
  LLista := TList<string>.Create;
  try
    for LItem in ACerradas do
      if not SameText(LItem, ANodo) then
        LLista.Add(LItem);
    if ACerrar then
      LLista.Add(ANodo);
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

/// <summary>Valores sin los vacíos ni los blancos (el parámetro cerrados viene con «|» al principio o al final).</summary>
function SinVacios(const AValores: TArray<string>): TArray<string>;
var
  LLista: TList<string>;
  LValor: string;
begin
  LLista := TList<string>.Create;
  try
    for LValor in AValores do
      if Trim(LValor) <> '' then
        LLista.Add(Trim(LValor));
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

/// <summary>Botón de un nodo (− o +) a la derecha de la caja: un enlace que pliega o despliega esa rama.</summary>
function BotonPliegue(ATrabajo: Integer; const ARaiz, AUnidad: string; AProfundidad: Integer;
  const ACerradas: TArray<string>; const ANodo: string; ACerrar: Boolean; AX, AY: Integer; const ASufijo: string): string;
var
  LCentroX, LCentroY: Integer;
  LSimbolo, LTitulo: string;
begin
  LCentroX := AX + AnchoCaja + 16;
  LCentroY := AY + AltoCaja div 2;
  if ACerrar then
  begin
    LSimbolo := '−';
    LTitulo := TrF('Plegar las llamadas de %s', [ANodo]);
  end
  else
  begin
    LSimbolo := '+';
    LTitulo := TrF('Desplegar las llamadas de %s', [ANodo]);
  end;
  Result := '<a href="' + TPlantillas.Escapar(UrlPlegado(ATrabajo, ARaiz, AUnidad, AProfundidad,
    ConNodo(ACerradas, ANodo, ACerrar), ASufijo)) + '"><title>' + TPlantillas.Escapar(LTitulo) + '</title><circle cx="' +
    IntToStr(LCentroX) + '" cy="' + IntToStr(LCentroY) + '" r="9" fill="#ffffff" stroke="#3b5bdb" stroke-width="1.5"/>' +
    '<text x="' + IntToStr(LCentroX) + '" y="' + IntToStr(LCentroY + 5) + '" text-anchor="middle" font-family="Consolas, ' +
    'monospace" font-size="14" fill="#3b5bdb">' + LSimbolo + '</text></a>';
end;

/// <summary>Las aristas de la derecha seguidas de las de la izquierda (sin usar TArray.Concat, que no está en todas las versiones).</summary>
function ConcatAristas(const AUno, AOtro: TArray<TArista>): TArray<TArista>;
var
  LIdx: Integer;
begin
  SetLength(Result, Length(AUno) + Length(AOtro));
  for LIdx := 0 to Integer(High(AUno)) do
    Result[LIdx] := AUno[LIdx];
  for LIdx := 0 to Integer(High(AOtro)) do
    Result[Length(AUno) + LIdx] := AOtro[LIdx];
end;

/// <summary>
/// True si el nodo se oculta: la casilla está marcada, es de la derecha (columna 0 o más) y no tiene llamadas en el dibujo.
/// La raíz nunca se oculta (la comprueba quien llama, porque ya va en el orden).
/// </summary>
function OcultaNodo(const ANombre: string; AOcultar: Boolean; ACol: TDictionary<string, Integer>;
  ASalientes: TDictionary<string, Boolean>): Boolean;
begin
  if not AOcultar then
    Exit(False);
  if not ACol.ContainsKey(ANombre) then
    Exit(False);
  if ACol[ANombre] < 0 then
    Exit(False);
  Result := not ASalientes.ContainsKey(ANombre);
end;

/// <summary>Una arista del dibujo: de la caja de quien llama, por su lado derecho, a la caja llamada, por su lado izquierdo.</summary>
function LineaArista(ALX, ALY: TDictionary<string, Integer>; const AArista: TArista; const AColor, AGrosor: string): string;
begin
  Result := '<line x1="' + IntToStr(ALX[AArista.Desde] + AnchoCaja) + '" y1="' + IntToStr(ALY[AArista.Desde] + AltoCaja div 2) +
    '" x2="' + IntToStr(ALX[AArista.Hacia]) + '" y2="' + IntToStr(ALY[AArista.Hacia] + AltoCaja div 2) +
    '" stroke="' + AColor + '" stroke-width="' + AGrosor + '"/>' + sLineBreak;
end;

function ArbolSvg(ATrabajo: Integer; const ARaiz, AUnidad: string; const AAristas, AIzquierda: TArray<TArista>;
  AProfundidad: Integer; const ACerradas, AExpandibles: TArray<string>; AOcultar: Boolean; ACalcular: Integer;
  const ASufijo: string): string;
var
  LNiveles, LIzquierda, LCol: TDictionary<string, Integer>;
  LSalientes: TDictionary<string, Boolean>;
  LValor: TDictionary<string, Int64>;
  LNombresF: TArray<string>;
  LValores: TArray<Int64>;
  LNumF, LIdxF: Integer;
  LAnterior: Boolean;
  LEtiqueta: string;
  LOrden: TList<string>;
  LVistos: TDictionary<string, Boolean>;
  LFilas: TArray<Integer>;
  LX, LY: TDictionary<string, Integer>;
  LArista: TArista;
  LInversas: TArray<TArista>;
  LNombre, LRaiz: string;
  LNivel, LMinCol, LMaxCol, LMaxFilas, LFila, LAncho, LAlto, LIdx: Integer;
  LConSalida: Boolean;
  LTexto: TStringBuilder;
begin
  LRaiz := ARaiz;
  // A la derecha, lo que llama la raíz. A la izquierda, quién la llama: sus aristas van al revés para medir la distancia.
  LNiveles := NivelesDesde(LRaiz, AAristas);
  SetLength(LInversas, Length(AIzquierda));
  for LIdx := 0 to Integer(High(AIzquierda)) do
  begin
    LInversas[LIdx].Desde := AIzquierda[LIdx].Hacia;
    LInversas[LIdx].Hacia := AIzquierda[LIdx].Desde;
  end;
  LIzquierda := NivelesDesde(LRaiz, LInversas);
  // Columna de cada nodo: la raíz es la 0, lo que llama es negativo y lo que llama la raíz es positivo. Un nodo que está
  // a los dos lados queda a la derecha.
  LCol := TDictionary<string, Integer>.Create;
  for LNombre in LNiveles.Keys do
    LCol.Add(LNombre, LNiveles[LNombre]);
  for LNombre in LIzquierda.Keys do
    if not LCol.ContainsKey(LNombre) then
      LCol.Add(LNombre, -LIzquierda[LNombre]);
  LMinCol := 0;
  LMaxCol := 0;
  for LNivel in LCol.Values do
  begin
    if LNivel < LMinCol then
      LMinCol := LNivel;
    if LNivel > LMaxCol then
      LMaxCol := LNivel;
  end;
  // Hojas: las rutinas de la derecha sin llamadas en el dibujo. Su valor y el de todas las de la derecha se calcula aquí, con
  // los niveles del dibujo y hasta ACalcular niveles desde la raíz.
  LSalientes := TDictionary<string, Boolean>.Create;
  for LArista in AAristas do
    LSalientes.AddOrSetValue(LArista.Desde, True);
  LNumF := 0;
  for LNivel in LCol.Values do
    if LNivel >= 0 then
      Inc(LNumF);
  SetLength(LNombresF, LNumF);
  LIdxF := 0;
  for LEtiqueta in LCol.Keys do
    if LCol[LEtiqueta] >= 0 then
    begin
      LNombresF[LIdxF] := LEtiqueta;
      Inc(LIdxF);
    end;
  LValores := TSecuencia.Valores(ATrabajo, ARaiz, LNombresF, ACalcular);
  LValor := TDictionary<string, Int64>.Create;
  for LIdxF := 0 to Integer(High(LNombresF)) do
    LValor.Add(LNombresF[LIdxF], LValores[LIdxF]);

  LOrden := TList<string>.Create;
  LVistos := TDictionary<string, Boolean>.Create;
  LX := TDictionary<string, Integer>.Create;
  LY := TDictionary<string, Integer>.Create;
  LTexto := TStringBuilder.Create;
  try
    // La raíz va siempre la primera, aunque esté plegada y no tenga aristas. Después, columna a columna y, dentro de cada una,
    // en el orden en que aparecen en las aristas (primero las de la derecha y luego las de la izquierda).
    LVistos.Add(LRaiz, True);
    LOrden.Add(LRaiz);
    for LNivel := LMinCol to LMaxCol do
    begin
      for LArista in ConcatAristas(AAristas, AIzquierda) do
        for LNombre in TArray<string>.Create(LArista.Desde, LArista.Hacia) do
          if LCol.ContainsKey(LNombre) and (LCol[LNombre] = LNivel) and not LVistos.ContainsKey(LNombre) and
            not OcultaNodo(LNombre, AOcultar, LCol, LSalientes) then
          begin
            LVistos.Add(LNombre, True);
            LOrden.Add(LNombre);
          end;
    end;

    // Posición: columna = nivel (desplazado para que la primera sea la 0), fila = orden dentro de la columna.
    SetLength(LFilas, LMaxCol - LMinCol + 1);
    LMaxFilas := 1;
    for LNombre in LOrden do
    begin
      LIdx := LCol[LNombre] - LMinCol;
      LFila := LFilas[LIdx];
      Inc(LFilas[LIdx]);
      if LFilas[LIdx] > LMaxFilas then
        LMaxFilas := LFilas[LIdx];
      LX.Add(LNombre, Margen + LIdx * AnchoColumna);
      LY.Add(LNombre, Margen + LFila * (AltoCaja + Separacion));
    end;
    LAncho := Margen * 2 + (LMaxCol - LMinCol) * AnchoColumna + AnchoCaja + AnchoBoton;
    LAlto := Margen * 2 + LMaxFilas * (AltoCaja + Separacion);

    LTexto.Append('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ').Append(LAncho).Append(' ').Append(LAlto)
      .Append('" width="').Append(LAncho).Append('" height="').Append(LAlto)
      .Append('" role="img" aria-label="').Append(TPlantillas.Escapar(TrF('Árbol de llamadas de %s', [LRaiz])))
      .AppendLine('" style="display:block">');
    // Aristas primero, para que las cajas queden encima. Una arista de la derecha que no baja de columna vuelve a una rutina
    // ya mostrada: va en rojo y no suma valor. Las de la izquierda (quién llama) van en gris.
    for LArista in AAristas do
      if LX.ContainsKey(LArista.Desde) and LX.ContainsKey(LArista.Hacia) and LCol.ContainsKey(LArista.Desde) and
        LCol.ContainsKey(LArista.Hacia) then
      begin
        LAnterior := LCol[LArista.Hacia] <= LCol[LArista.Desde];
        LTexto.Append(LineaArista(LX, LY, LArista, IfThen(LAnterior, '#d62828', '#8a94a6'), IfThen(LAnterior, '2.2', '1.5')));
      end;
    for LArista in AIzquierda do
      if LX.ContainsKey(LArista.Desde) and LX.ContainsKey(LArista.Hacia) then
        LTexto.Append(LineaArista(LX, LY, LArista, '#8a94a6', '1.5'));
    for LNombre in LOrden do
    begin
      // La unidad de cada nodo: el enlace debe abrir la rutina en la unidad que la define.
      LTexto.Append('<a href="').Append(TPlantillas.Escapar(UrlRutina(ATrabajo, LNombre,
        TSecuencia.UnidadDe(ATrabajo, LNombre), AProfundidad, ASufijo))).AppendLine('">');
      LTexto.Append('<title>').Append(TPlantillas.Escapar(LNombre)).AppendLine('</title>');
      LTexto.Append('<rect x="').Append(LX[LNombre]).Append('" y="').Append(LY[LNombre]).Append('" width="').Append(AnchoCaja)
        .Append('" height="').Append(AltoCaja).Append('" rx="6" fill="').Append(IfThen(LNombre = LRaiz, '#dbe4ff', '#eef2ff'))
        .AppendLine('" stroke="#3b5bdb"/>');
      // Con valor, la etiqueta se acorta para dejar sitio al número a la derecha de la caja.
      if LValor.ContainsKey(LNombre) and (Length(LNombre) > LongitudConValor) then
        LEtiqueta := Copy(LNombre, 1, LongitudConValor - 3) + '...'
      else if LValor.ContainsKey(LNombre) then
        LEtiqueta := LNombre
      else
        LEtiqueta := Recortada(LNombre);
      LTexto.Append('<text x="').Append(LX[LNombre] + 8).Append('" y="').Append(LY[LNombre] + 20)
        .Append('" font-family="Consolas, monospace" font-size="13" fill="#1f2933">')
        .Append(TPlantillas.Escapar(LEtiqueta)).AppendLine('</text>');
      if LValor.ContainsKey(LNombre) then
        LTexto.Append('<text x="').Append(LX[LNombre] + AnchoCaja - 8).Append('" y="').Append(LY[LNombre] + 20)
          .Append('" text-anchor="end" font-family="Consolas, monospace" font-size="12" font-weight="700" fill="#3b5bdb">')
          .Append(LValor[LNombre]).AppendLine('</text>');
      LTexto.AppendLine('</a>');
      // Botón de pliegue: «+» si la rama está plegada, «−» si está desplegada y tiene llamadas.
      if MatchText(LNombre, AExpandibles) then
        LTexto.Append(BotonPliegue(ATrabajo, LRaiz, AUnidad, AProfundidad, ACerradas, LNombre, False, LX[LNombre], LY[LNombre],
          ASufijo)).AppendLine
      else
      begin
        LConSalida := False;
        for LArista in AAristas do
          if LArista.Desde = LNombre then
          begin
            LConSalida := True;
            Break;
          end;
        if LConSalida then
          LTexto.Append(BotonPliegue(ATrabajo, LRaiz, AUnidad, AProfundidad, ACerradas, LNombre, True, LX[LNombre],
            LY[LNombre], ASufijo)).AppendLine;
      end;
    end;
    LTexto.AppendLine('</svg>');
    Result := LTexto.ToString;
  finally
    LTexto.Free;
    LY.Free;
    LX.Free;
    LVistos.Free;
    LOrden.Free;
    LValor.Free;
    LSalientes.Free;
    LCol.Free;
    LIzquierda.Free;
    LNiveles.Free;
  end;
end;

class function TControladorLlamadas.Seleccionar(ATrabajo: Integer; const AUnidadPedida, ANombrePedido: string): TSeleccionLlamadas;
var
  LDeRutina: string;
begin
  Result := Default(TSeleccionLlamadas);
  Result.Unidades := TSecuencia.Unidades(ATrabajo);
  Result.Unidad := AUnidadPedida;
  // La unidad elegida manda: si no existe en el trabajo, se usa la primera.
  // Un if y no IfThen: IfThen evalúa también la rama falsa, y con la lista vacía eso sería acceder a [0].
  if not MatchText(Result.Unidad, Result.Unidades) then
  begin
    if Length(Result.Unidades) > 0 then
      Result.Unidad := Result.Unidades[0]
    else
      Result.Unidad := '';
  end;
  Result.Rutinas := TSecuencia.Rutinas(ATrabajo, Result.Unidad);
  Result.Nombre := ANombrePedido;
  // Sin unidad en la petición (un enlace antiguo), se abre en la unidad que define la rutina. Con unidad, manda ella: la
  // rutina de la unidad anterior no existe en la elegida, y se toma la primera de la elegida.
  if (AUnidadPedida = '') and (Result.Nombre <> '') and not MatchText(Result.Nombre, Result.Rutinas) then
  begin
    LDeRutina := TSecuencia.UnidadDe(ATrabajo, Result.Nombre);
    if (LDeRutina <> '') and MatchText(LDeRutina, Result.Unidades) then
    begin
      Result.Unidad := LDeRutina;
      Result.Rutinas := TSecuencia.Rutinas(ATrabajo, Result.Unidad);
    end;
  end;
  if not MatchText(Result.Nombre, Result.Rutinas) then
  begin
    if Length(Result.Rutinas) > 0 then
      Result.Nombre := Result.Rutinas[0]
    else
      Result.Nombre := '';
  end;
end;

class procedure TControladorLlamadas.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTrabajo, LProfundidad: Integer;
  LUnidad, LNombre: string;
  LSeleccion: TSeleccionLlamadas;
  LUnidades, LRutinas: TArray<string>;
  LAristas: TArray<TArista>;
  LCuerpo: string;
  LCerradas, LExpandibles: TArray<string>;
  LIzquierda: TArray<TArista>;
  LOcultar, LProf8: Boolean;
  LSufijo: string;
begin
  LTrabajo := StrToIntDef(ParametroConsulta(ARequest, 'trabajo'), 0);
  LOcultar := ParametroConsulta(ARequest, 'ocultar') = '1';
  LProf8 := ParametroConsulta(ARequest, 'prof8') = '1';
  // Los valores se cuentan hasta el nivel 8 si se pide; si no, sobre los niveles que se dibujan.
  LSufijo := SufijoVista(LOcultar, LProf8);
  LUnidad := Trim(ParametroConsulta(ARequest, 'unidad'));
  LNombre := Trim(ParametroConsulta(ARequest, 'name'));
  LProfundidad := EnsureRange(StrToIntDef(ParametroConsulta(ARequest, 'depth'), 2), 1, TSecuencia.MaxProfundidad);
  if LTrabajo <= 0 then
    LCuerpo := Selector
  else
  begin
    LSeleccion := TControladorLlamadas.Seleccionar(LTrabajo, LUnidad, LNombre);
    LUnidades := LSeleccion.Unidades;
    LUnidad := LSeleccion.Unidad;
    LNombre := LSeleccion.Nombre;
    LRutinas := LSeleccion.Rutinas;
    LCuerpo := '<p class="meta">' + TrF('Trabajo %d.', [LTrabajo]) + ' <a href="/llamadas">' + Tr('Ver todos los trabajos') +
      '</a></p>' +
      Formulario(LTrabajo, LProfundidad, LUnidad, LNombre, LUnidades, LRutinas, LOcultar, LProf8);
    if LNombre <> '' then
    begin
      LCuerpo := LCuerpo + '<p><a href="/explicar?trabajo=' + IntToStr(LTrabajo) + '&name=' + TNetEncoding.URL.Encode(LNombre) +
        '">' + Tr('Explicar esta rutina con el modelo') + '</a>';
      // rastro_rutina busca por el nombre sin clase.
      if (TAplicacion.Configuracion <> nil) and TModulos.Disponible('calidad', TAplicacion.Configuracion.Modulos) then
        LCuerpo := LCuerpo + ' · <a href="/historia?trabajo=' + IntToStr(LTrabajo) + '&unidad=' + TNetEncoding.URL.Encode(LUnidad) +
          '&rutina=' + TNetEncoding.URL.Encode(Copy(LNombre, LastDelimiter('.', LNombre) + 1, MaxInt)) +
          '">' + Tr('Historia y pruebas') + '</a>';
      LCuerpo := LCuerpo + '</p>';
    end;
    if Length(LUnidades) = 0 then
      LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No hay unidades indexadas en este trabajo.') + '</p>'
    else if LNombre = '' then
      LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Escribe una rutina para dibujar sus llamadas.') + '</p>'
    else
    begin
      LCerradas := SinVacios(SplitString(ParametroConsulta(ARequest, 'cerrados'), '|'));
      LAristas := TSecuencia.ArbolPlegado(LTrabajo, LNombre, LProfundidad, LCerradas, LExpandibles);
      // Quién llama a la raíz, a la izquierda (sin plegar: el plegado es de lo que la raíz llama).
      LIzquierda := TSecuencia.Llamadores(LTrabajo, LNombre, LProfundidad);
      // Una raíz plegada no tiene aristas hacia la derecha, pero sí se dibuja (con su botón +).
      if (Length(LAristas) = 0) and (Length(LIzquierda) = 0) and not MatchText(LNombre, LExpandibles) then
        LCuerpo := LCuerpo + '<p class="aviso">' + TrF('«%s» no tiene llamadas ni llamadores indexados en este trabajo. ' +
          'Revisa el nombre (con clase si la tiene) o reindexa el trabajo.', [TPlantillas.Escapar(LNombre)]) + '</p>'
      else
        // El árbol va a su tamaño natural dentro de un contenedor con desplazamiento: un árbol de varios niveles no cabe
        // en el ancho de la página y antes se cortaba por la derecha.
        LCuerpo := LCuerpo + '<div class="grafo" style="overflow-x:auto;max-width:100%">' + ArbolSvg(LTrabajo, LNombre, LUnidad,
          LAristas, LIzquierda, LProfundidad, LCerradas, LExpandibles, LOcultar,
          IfThen(LProf8, NivelCalculo, LProfundidad), LSufijo) + '</div>' +
          '<p class="meta">' + Tr('A la izquierda, las rutinas que llaman a esta; a la derecha, las que llama. Las llamadas ' +
          'se resuelven por nombre: si dos clases tienen un método igual, se mezclan. Las flechas rojas vuelven a una rutina ' +
          'ya mostrada: no suman valor. Pulsa una rutina para dibujar su árbol. Con − y + pliegas y despliegas cada rama de ' +
          'la derecha.') + '</p>';
    end;
  end;
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Tr('Llamadas entre rutinas'))
    .Replace('<!--CONTENIDO-->', LCuerpo);
end;

end.
