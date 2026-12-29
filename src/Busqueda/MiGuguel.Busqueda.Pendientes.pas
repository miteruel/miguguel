// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Pendientes;

interface

uses
  System.SysUtils;

const
  /// <summary>Marcas reconocidas, en el orden en que se agrupan y se muestran.</summary>
  MarcasPendientes: array[0..4] of string = ('TODO', 'FIXME', 'HACK', 'XXX', 'BUG');
  TamanoPaginaPendientes = 50;
  /// <summary>Límite de líneas que se leen de FTS. Si se alcanza, la lista avisa de que está incompleta.</summary>
  LimiteFilasPendientes = 5000;

type
  /// <summary>Un comentario marcado dentro de una línea: marca en mayúsculas, texto y autor (si lo hay).</summary>
  TMarcaLinea = record
    Marca: string;
    Texto: string;
    Autor: string;
  end;

  /// <summary>Un pendiente localizado en el índice.</summary>
  TPendiente = record
    Marca: string;
    Texto: string;
    Autor: string;
    ArchivoId: Integer;
    /// <summary>Ruta completa del archivo, leída de la base.</summary>
    Ruta: string;
    /// <summary>Nombre del trabajo (raíz) que contiene el archivo.</summary>
    Raiz: string;
    /// <summary>Ruta de la raíz del trabajo.</summary>
    RutaRaiz: string;
    Linea: Integer;
    /// <summary>Rutina que contiene la línea ('TCliente.Guardar'), o vacío.</summary>
    Rutina: string;
  end;

  TFiltroPendientes = record
    /// <summary>Marca canónica (TODO, FIXME...) o vacío para todas.</summary>
    Marca: string;
    /// <summary>Nombre del trabajo, o vacío para todos.</summary>
    Raiz: string;
    /// <summary>Carpeta: ruta (con \ o /) o nombre de carpeta; vacío para todas.</summary>
    Carpeta: string;
    /// <summary>Si es False, solo cuentan las marcas escritas en mayúsculas.</summary>
    IncluirMinusculas: Boolean;
    /// <summary>Página desde 1.</summary>
    Pagina: Integer;
  end;

  TResultadoPendientes = record
    /// <summary>Pendientes de la página pedida, ordenados por marca, archivo y línea.</summary>
    Items: TArray<TPendiente>;
    /// <summary>Pendientes que cumplen el filtro completo (con la marca).</summary>
    Total: Integer;
    /// <summary>Recuento por cada entrada de MarcasPendientes, sin aplicar el filtro de marca.</summary>
    Recuentos: TArray<Integer>;
    /// <summary>True si se alcanzó LimiteFilasPendientes y la lista puede estar incompleta.</summary>
    Truncado: Boolean;
  end;

  /// <summary>
  /// Pendientes (TODO, FIXME, HACK, XXX, BUG) de los comentarios indexados. La consulta a FTS se acota por el ámbito;
  /// la detección de comentarios y marcas se hace en Pascal con ExtraerPendientes.
  /// </summary>
  TBuscadorPendientes = class sealed
  public
    class function Consultar(const AFiltro: TFiltroPendientes): TResultadoPendientes; static;
    /// <summary>Nombres de los trabajos, para el filtro de raíz.</summary>
    class function Raices: TArray<string>; static;
  end;

/// <summary>
/// Todas las marcas de los comentarios de una línea, en orden. Un comentario es el texto tras '//', lo que hay
/// entre '{ }' o '(* *)' en la misma línea, o la línea entera si empieza por '*'. Las cadenas '...' no cuentan.
/// Una marca es una palabra completa; sin AIncluirMinusculas solo cuenta la escrita en mayúsculas.
/// </summary>
function ExtraerPendientes(const ALinea: string; AIncluirMinusculas: Boolean): TArray<TMarcaLinea>;

/// <summary>
/// Primera marca de la línea. AMarca sale en mayúsculas, ATexto es lo que sigue a la marca (sin ':' ni autor),
/// y AAutor el '(autor)' inicial si lo hay. Devuelve False si la línea no tiene ningún pendiente.
/// </summary>
function ExtraerPendiente(const ALinea: string; AIncluirMinusculas: Boolean;
  out AMarca, ATexto, AAutor: string): Boolean;

/// <summary>Posición de la marca en MarcasPendientes, o -1 si no es una marca.</summary>
function IndiceMarca(const AMarca: string): Integer;

/// <summary>La marca canónica (en mayúsculas) de un texto cualquiera, o vacío si no es una marca.</summary>
function MarcaValida(const ATexto: string): string;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Math,
  System.StrUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Rutas;

const
  // Expresión FTS5: solo la columna del texto de la línea, las cinco marcas como alternativas.
  ExpresionMarcas = 'texto : (todo OR fixme OR hack OR xxx OR bug)';

type
  /// <summary>Aparición de una marca dentro de un segmento de comentario.</summary>
  TOcurrencia = record
    Marca: string;
    Inicio: Integer;
    Fin: Integer;
  end;

  /// <summary>Rango de líneas de una rutina, para saber qué rutina contiene una línea.</summary>
  TRutinaRango = record
    ArchivoId: Integer;
    Nombre: string;
    Inicio: Integer;
    Fin: Integer;
  end;

/// <summary>Caracteres que forman parte de una palabra (las marcas deben ir separadas de ellos).</summary>
function EsCaracterPalabra(C: Char): Boolean;
begin
  Result := CharInSet(C, ['A'..'Z', 'a'..'z', '0'..'9', '_']) or (Ord(C) > 127);
end;

/// <summary>Marca canónica de una palabra, con o sin distinguir mayúsculas según AIncluirMinusculas.</summary>
function MarcaCanonica(const APalabra: string; AIncluirMinusculas: Boolean; out AMarca: string): Boolean;
var
  I: Integer;
begin
  for I := Low(MarcasPendientes) to High(MarcasPendientes) do
    if (APalabra = MarcasPendientes[I]) or (AIncluirMinusculas and SameText(APalabra, MarcasPendientes[I])) then
    begin
      AMarca := MarcasPendientes[I];
      Exit(True);
    end;
  AMarca := '';
  Result := False;
end;

function IndiceMarca(const AMarca: string): Integer;
var
  I: Integer;
begin
  for I := Low(MarcasPendientes) to High(MarcasPendientes) do
    if AMarca = MarcasPendientes[I] then
      Exit(I);
  Result := -1;
end;

function MarcaValida(const ATexto: string): string;
begin
  if not MarcaCanonica(Trim(ATexto), True, Result) then
    Result := '';
end;

/// <summary>
/// Partes de comentario de una línea, sin sus delimitadores. Recorre la línea como el lexer de Pascal: las cadenas
/// '...' (con '' dentro) no son comentarios, y '//' o '{' dentro de una cadena no abren nada.
/// </summary>
function ComentariosDeLinea(const ALinea: string): TArray<string>;
var
  LLista: TList<string>;
  LInicio: string;
  I, N, LFin: Integer;
begin
  // Línea de continuación de un comentario (* ... *) o de varias líneas: toda la línea cuenta.
  LInicio := TrimLeft(ALinea);
  if (LInicio <> '') and (LInicio[1] = '*') then
  begin
    SetLength(Result, 1);
    Result[0] := ALinea;
    Exit;
  end;

  LLista := TList<string>.Create;
  try
    N := Length(ALinea);
    I := 1;
    while I <= N do
    begin
      if ALinea[I] = '''' then
      begin
        // Cadena: se avanza hasta la comilla de cierre; '' es una comilla dentro de la cadena.
        Inc(I);
        while I <= N do
        begin
          if ALinea[I] = '''' then
          begin
            if (I < N) and (ALinea[I + 1] = '''') then
              Inc(I)
            else
              Break;
          end;
          Inc(I);
        end;
        Inc(I);
      end
      else if (ALinea[I] = '/') and (I < N) and (ALinea[I + 1] = '/') then
      begin
        LLista.Add(Copy(ALinea, I + 2, MaxInt));
        Break;
      end
      else if ALinea[I] = '{' then
      begin
        LFin := PosEx('}', ALinea, I + 1);
        if LFin = 0 then
          LFin := N + 1;
        LLista.Add(Copy(ALinea, I + 1, LFin - I - 1));
        I := LFin + 1;
      end
      else if (ALinea[I] = '(') and (I < N) and (ALinea[I + 1] = '*') then
      begin
        LFin := PosEx('*)', ALinea, I + 2);
        if LFin = 0 then
          LFin := N + 1;
        LLista.Add(Copy(ALinea, I + 2, LFin - I - 2));
        I := LFin + 2;
      end
      else
        Inc(I);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

/// <summary>Apariciones de marcas en un segmento de comentario, como palabras completas.</summary>
function Ocurrencias(const ASegmento: string; AIncluirMinusculas: Boolean): TArray<TOcurrencia>;
var
  LLista: TList<TOcurrencia>;
  LOcurrencia: TOcurrencia;
  LPalabra, LMarca: string;
  I, J, N: Integer;
begin
  LLista := TList<TOcurrencia>.Create;
  try
    N := Length(ASegmento);
    I := 1;
    while I <= N do
    begin
      if EsCaracterPalabra(ASegmento[I]) then
      begin
        J := I;
        while (J < N) and EsCaracterPalabra(ASegmento[J + 1]) do
          Inc(J);
        LPalabra := Copy(ASegmento, I, J - I + 1);
        if MarcaCanonica(LPalabra, AIncluirMinusculas, LMarca) then
        begin
          LOcurrencia.Marca := LMarca;
          LOcurrencia.Inicio := I;
          LOcurrencia.Fin := J;
          LLista.Add(LOcurrencia);
        end;
        I := J + 1;
      end
      else
        Inc(I);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

/// <summary>
/// Separa el texto que sigue a una marca en autor y texto. Un '(autor)' inicial es autor si va pegado a la marca
/// (TODO(juan)) o si no tiene espacios (TODO (juan)). Después se quita el ':' inicial.
/// </summary>
procedure AnalizarResto(const AResto: string; out AAutor, ATexto: string);
var
  LResto, LCandidato: string;
  LFin: Integer;
  LPegado: Boolean;
begin
  AAutor := '';
  LPegado := (AResto <> '') and (AResto[1] = '(');
  LResto := TrimLeft(AResto);
  if (LResto <> '') and (LResto[1] = '(') then
  begin
    LFin := Pos(')', LResto);
    if LFin > 0 then
    begin
      LCandidato := Trim(Copy(LResto, 2, LFin - 2));
      if (LCandidato <> '') and (LPegado or (Pos(' ', LCandidato) = 0)) then
      begin
        AAutor := LCandidato;
        LResto := Copy(LResto, LFin + 1, MaxInt);
      end;
    end;
  end;
  LResto := TrimLeft(LResto);
  if (LResto <> '') and (LResto[1] = ':') then
    LResto := Copy(LResto, 2, MaxInt);
  ATexto := Trim(LResto);
end;

function ExtraerPendientes(const ALinea: string; AIncluirMinusculas: Boolean): TArray<TMarcaLinea>;
var
  LLista: TList<TMarcaLinea>;
  LSegmentos: TArray<string>;
  LOcurrencias: TArray<TOcurrencia>;
  LSegmento, LResto: string;
  LMarca: TMarcaLinea;
  K, LSiguiente: Integer;
begin
  LLista := TList<TMarcaLinea>.Create;
  try
    LSegmentos := ComentariosDeLinea(ALinea);
    for LSegmento in LSegmentos do
    begin
      LOcurrencias := Ocurrencias(LSegmento, AIncluirMinusculas);
      for K := 0 to Integer(Length(LOcurrencias)) - 1 do
      begin
        // El texto de una marca llega hasta la siguiente marca del mismo comentario.
        if K + 1 < Integer(Length(LOcurrencias)) then
          LSiguiente := LOcurrencias[K + 1].Inicio
        else
          LSiguiente := Length(LSegmento) + 1;
        LResto := Copy(LSegmento, LOcurrencias[K].Fin + 1, LSiguiente - LOcurrencias[K].Fin - 1);
        LMarca.Marca := LOcurrencias[K].Marca;
        AnalizarResto(LResto, LMarca.Autor, LMarca.Texto);
        LLista.Add(LMarca);
      end;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

function ExtraerPendiente(const ALinea: string; AIncluirMinusculas: Boolean;
  out AMarca, ATexto, AAutor: string): Boolean;
var
  LLista: TArray<TMarcaLinea>;
begin
  LLista := ExtraerPendientes(ALinea, AIncluirMinusculas);
  Result := Length(LLista) > 0;
  if Result then
  begin
    AMarca := LLista[0].Marca;
    ATexto := LLista[0].Texto;
    AAutor := LLista[0].Autor;
  end
  else
  begin
    AMarca := '';
    ATexto := '';
    AAutor := '';
  end;
end;

/// <summary>
/// Añade a la consulta las condiciones de raíz y carpeta, con parámetros. La condición de carpeta sin separadores
/// (src) busca ese nombre en cualquier nivel de la ruta; con ruta (C:\x\src) busca esa carpeta y lo que hay debajo.
/// </summary>
procedure AgregarAmbito(const AFiltro: TFiltroPendientes; var ASql: string; AValores: TList<Variant>);
var
  LRuta, LEscapada: string;
begin
  // Los trabajos ocultos no salen en los pendientes.
  ASql := ASql + ' AND ' + CondicionTrabajoVisible('a.trabajo_id');
  if AFiltro.Raiz <> '' then
  begin
    ASql := ASql + ' AND a.trabajo_id IN (SELECT id FROM trabajos WHERE nombre = ? COLLATE NOCASE)';
    AValores.Add(AFiltro.Raiz);
  end;

  if AFiltro.Carpeta = '' then
    Exit;

  if (Pos('\', AFiltro.Carpeta) = 0) and (Pos('/', AFiltro.Carpeta) = 0) and (Pos(':', AFiltro.Carpeta) = 0) then
  begin
    // Nombre de carpeta: escapado para LIKE con el carácter '~'.
    LEscapada := TRutas.Minusculas(Trim(AFiltro.Carpeta));
    LEscapada := StringReplace(LEscapada, '~', '~~', [rfReplaceAll]);
    LEscapada := StringReplace(LEscapada, '%', '~%', [rfReplaceAll]);
    LEscapada := StringReplace(LEscapada, '_', '~_', [rfReplaceAll]);
    ASql := ASql + ' AND a.ruta_minusculas LIKE ? ESCAPE ''~''';
    AValores.Add('%\' + LEscapada + '\%');
    Exit;
  end;

  try
    LRuta := TRutas.Minusculas(TRutas.Normalizar(AFiltro.Carpeta));
  except
    LRuta := TRutas.Minusculas(AFiltro.Carpeta);
  end;
  if LRuta.EndsWith('\') and (Length(LRuta) > 3) then
    LRuta := LRuta.Substring(0, Length(LRuta) - 1);
  if LRuta.EndsWith('\') then
  begin
    ASql := ASql + ' AND substr(a.ruta_minusculas, 1, ?) = ?';
    AValores.Add(Integer(Length(LRuta)));
    AValores.Add(LRuta);
  end
  else
  begin
    ASql := ASql + ' AND (a.ruta_minusculas = ? OR substr(a.ruta_minusculas, 1, ?) = ?)';
    AValores.Add(LRuta);
    AValores.Add(Integer(Length(LRuta)) + 1);
    AValores.Add(LRuta + '\');
  end;
end;

/// <summary>Lee de FTS las líneas que contienen una marca, acotadas por el ámbito, y las convierte en pendientes.</summary>
procedure LeerLineas(const AFiltro: TFiltroPendientes; ATodos: TList<TPendiente>; out ATruncado: Boolean);
var
  LSql: string;
  LValores: TList<Variant>;
  LConsulta: TFDQuery;
  LLineas: TArray<TMarcaLinea>;
  LPendiente: TPendiente;
  LFilas, I: Integer;
begin
  ATruncado := False;
  LSql := 'SELECT lineas_fts.archivo_id, lineas_fts.num_linea, lineas_fts.texto, a.ruta, t.nombre, t.ruta_raiz ' +
    'FROM lineas_fts JOIN archivos a ON a.id = lineas_fts.archivo_id ' +
    'JOIN trabajos t ON t.id = a.trabajo_id WHERE lineas_fts MATCH ?';
  LValores := TList<Variant>.Create;
  try
    LValores.Add(ExpresionMarcas);
    AgregarAmbito(AFiltro, LSql, LValores);
    // El límite va literal: LIMIT con parámetro no se enlaza bien en esta combinación.
    LSql := LSql + ' LIMIT ' + IntToStr(LimiteFilasPendientes + 1);

    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open(LSql, LValores.ToArray);
      LFilas := 0;
      while not LConsulta.Eof do
      begin
        Inc(LFilas);
        if LFilas > LimiteFilasPendientes then
        begin
          ATruncado := True;
          Break;
        end;
        LLineas := ExtraerPendientes(LConsulta.Fields[2].AsString, AFiltro.IncluirMinusculas);
        for I := 0 to Integer(Length(LLineas)) - 1 do
        begin
          LPendiente := Default(TPendiente);
          LPendiente.Marca := LLineas[I].Marca;
          LPendiente.Texto := LLineas[I].Texto;
          LPendiente.Autor := LLineas[I].Autor;
          LPendiente.ArchivoId := LConsulta.Fields[0].AsInteger;
          LPendiente.Linea := LConsulta.Fields[1].AsInteger;
          LPendiente.Ruta := LConsulta.Fields[3].AsString;
          LPendiente.Raiz := LConsulta.Fields[4].AsString;
          LPendiente.RutaRaiz := LConsulta.Fields[5].AsString;
          ATodos.Add(LPendiente);
        end;
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;
  finally
    LValores.Free;
  end;
end;

/// <summary>Rellena la rutina de cada pendiente de la página: la rutina que empieza más tarde y contiene la línea.</summary>
procedure RellenarRutinas(var AItems: TArray<TPendiente>);
var
  LIds: string;
  LConsulta: TFDQuery;
  LRutinas: TList<TRutinaRango>;
  LRutina: TRutinaRango;
  LPadre: string;
  I, J: Integer;
  LEncontrada: Boolean;
begin
  if Length(AItems) = 0 then
    Exit;

  // Solo IDs enteros en la lista: nunca texto del usuario.
  LIds := '';
  for I := 0 to Integer(Length(AItems)) - 1 do
  begin
    if LIds <> '' then
      LIds := LIds + ',';
    LIds := LIds + IntToStr(AItems[I].ArchivoId);
  end;

  LRutinas := TList<TRutinaRango>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT archivo_id, nombre, padre, linea_inicio, linea_fin FROM simbolos ' +
      'WHERE archivo_id IN (' + LIds + ') ' +
      'AND tipo IN (''procedure'', ''function'', ''constructor'', ''destructor'') ORDER BY archivo_id, linea_inicio');
    while not LConsulta.Eof do
    begin
      LPadre := LConsulta.Fields[2].AsString;
      LRutina.ArchivoId := LConsulta.Fields[0].AsInteger;
      if LPadre <> '' then
        LRutina.Nombre := LPadre + '.' + LConsulta.Fields[1].AsString
      else
        LRutina.Nombre := LConsulta.Fields[1].AsString;
      LRutina.Inicio := LConsulta.Fields[3].AsInteger;
      LRutina.Fin := LConsulta.Fields[4].AsInteger;
      LRutinas.Add(LRutina);
      LConsulta.Next;
    end;
    LConsulta.Close;

    for I := 0 to Integer(Length(AItems)) - 1 do
    begin
      LEncontrada := False;
      for J := 0 to Integer(LRutinas.Count) - 1 do
      begin
        LRutina := LRutinas[J];
        if (LRutina.ArchivoId = AItems[I].ArchivoId) and (AItems[I].Linea >= LRutina.Inicio) and
          (AItems[I].Linea <= LRutina.Fin) then
        begin
          // Si hay varias, gana la que empieza más tarde (la más interna); la lista viene ordenada por inicio.
          AItems[I].Rutina := LRutina.Nombre;
          LEncontrada := True;
        end;
      end;
      if not LEncontrada then
        AItems[I].Rutina := '';
    end;
  finally
    LConsulta.Free;
    LRutinas.Free;
  end;
end;

{ TBuscadorPendientes }

class function TBuscadorPendientes.Consultar(const AFiltro: TFiltroPendientes): TResultadoPendientes;
var
  LFiltro: TFiltroPendientes;
  LTodos, LFiltrados: TList<TPendiente>;
  LPendiente: TPendiente;
  LInicio: Int64;
  LCuenta, I, J: Integer;
begin
  Result := Default(TResultadoPendientes);
  SetLength(Result.Recuentos, Integer(Length(MarcasPendientes)));
  LFiltro := AFiltro;
  if LFiltro.Pagina < 1 then
    LFiltro.Pagina := 1;

  LTodos := TList<TPendiente>.Create;
  LFiltrados := TList<TPendiente>.Create;
  try
    TFabricaConexiones.Bloquear;
    try
      LeerLineas(LFiltro, LTodos, Result.Truncado);
    finally
      TFabricaConexiones.Desbloquear;
    end;

    for I := 0 to Integer(LTodos.Count) - 1 do
    begin
      J := IndiceMarca(LTodos[I].Marca);
      if J >= 0 then
        Inc(Result.Recuentos[J]);
    end;

    for LPendiente in LTodos do
      if (LFiltro.Marca = '') or (LPendiente.Marca = LFiltro.Marca) then
        LFiltrados.Add(LPendiente);

    LFiltrados.Sort(TComparer<TPendiente>.Construct(
      function(const A, B: TPendiente): Integer
      begin
        Result := CompareValue(IndiceMarca(A.Marca), IndiceMarca(B.Marca));
        if Result = 0 then
          Result := CompareText(A.Ruta, B.Ruta);
        if Result = 0 then
          Result := CompareValue(A.Linea, B.Linea);
      end));

    Result.Total := Integer(LFiltrados.Count);
    LInicio := Int64(LFiltro.Pagina - 1) * TamanoPaginaPendientes;
    LCuenta := 0;
    if LInicio < LFiltrados.Count then
      LCuenta := Min(TamanoPaginaPendientes, Integer(LFiltrados.Count) - Integer(LInicio));
    SetLength(Result.Items, LCuenta);
    for I := 0 to LCuenta - 1 do
      Result.Items[I] := LFiltrados[Integer(LInicio) + I];

    TFabricaConexiones.Bloquear;
    try
      RellenarRutinas(Result.Items);
    finally
      TFabricaConexiones.Desbloquear;
    end;
  finally
    LFiltrados.Free;
    LTodos.Free;
  end;
end;

class function TBuscadorPendientes.Raices: TArray<string>;
var
  LConsulta: TFDQuery;
  LLista: TList<string>;
begin
  LLista := TList<string>.Create;
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LConsulta.Open('SELECT nombre FROM trabajos WHERE visible = 1 ORDER BY nombre COLLATE NOCASE');
        while not LConsulta.Eof do
        begin
          LLista.Add(LConsulta.Fields[0].AsString);
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.Desbloquear;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

end.
