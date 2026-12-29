// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Estilo;

interface

uses
  System.SysUtils;

type
  /// <summary>Un bloque de código dentro de un comentario { } o (* *): suele ser código apartado que nadie borró.</summary>
  TBloqueComentado = record
    Inicio: Integer;
    Fin: Integer;
    LineasCodigo: Integer;
  end;

  /// <summary>Un hallazgo en una línea de un archivo.</summary>
  THallazgo = record
    Ruta: string;
    Linea: Integer;
    Texto: string;
  end;

  /// <summary>Una rutina y lo profunda que es su indentación.</summary>
  TProfundidadRutina = record
    Ruta: string;
    Nombre: string;
    Profundidad: Integer;
    Lineas: Integer;
  end;

  /// <summary>Cuántas líneas de un archivo se indentan con tabuladores y cuántas con espacios.</summary>
  TMezclaIndentacion = record
    Ruta: string;
    Tabuladores: Integer;
    Espacios: Integer;
  end;

  TArchivoLineas = record
    Ruta: string;
    Lineas: TArray<string>;
  end;

  /// <summary>
  /// Señales de estilo y robustez sobre el texto de los archivos: comentarios con código, excepciones silenciadas,
  /// rutinas muy anidadas, tipos de cadena heredados e indentación mezclada. Son pistas para revisar, no fallos.
  /// </summary>
  TEstilo = class sealed
  public const
    /// <summary>Un bloque comentado solo se señala si tiene al menos tantas líneas con pinta de código.</summary>
    MinimoLineasCodigo = 3;
    /// <summary>Una rutina se señala si su indentación supera tantos niveles.</summary>
    NivelesAlerta = 5;
    MaxArchivos = 400;
    MaxResultados = 60;
  public
    class function BloquesComentados(const ALineas: TArray<string>): TArray<TBloqueComentado>; static;
    /// <summary>Número de línea (1 a N) de cada except que no hace nada o solo sale con Exit.</summary>
    class function ExceptVacios(const ALineas: TArray<string>): TArray<Integer>; static;
    class function UsaCadenaHeredada(const ALinea: string): Boolean; static;
    class function Mezcla(const ALineas: TArray<string>): TMezclaIndentacion; static;
    /// <summary>Niveles de indentación de una rutina que empieza en la línea AInicio (1 a N), desde su propia sangría.</summary>
    class function Profundidad(const ALineas: TArray<string>; AInicio, AFin: Integer): Integer; static;
    /// <summary>Lee los .pas de un trabajo (hasta MaxArchivos). Los que no se pueden leer se omiten.</summary>
    class function Archivos(ATrabajoId: Integer): TArray<TArchivoLineas>; static;
    class function Bloques(ATrabajoId: Integer): TArray<THallazgo>; static;
    class function Excepciones(ATrabajoId: Integer): TArray<THallazgo>; static;
    class function Heredadas(ATrabajoId: Integer): TArray<THallazgo>; static;
    class function Profundidades(ATrabajoId: Integer): TArray<TProfundidadRutina>; static;
    class function Mezclas(ATrabajoId: Integer): TArray<TMezclaIndentacion>; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.IOUtils,
  System.Math,
  System.StrUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Ambito,
  MiGuguel.Datos.Conexion,
  MiGuguel.Nucleo.Idioma;

const
  RutinasSql = '(''procedure'', ''function'', ''constructor'', ''destructor'')';

/// <summary>Parte de código de una línea: sin el comentario // del final.</summary>
type
  /// <summary>Una fila de la consulta de rutinas, copiada fuera del cerrojo para leer después los archivos.</summary>
  TFilaRutina = record
    Ruta: string;
    Nombre: string;
    Inicio: Integer;
    Fin: Integer;
  end;

function ParteCodigo(const ALinea: string): string;
var
  I: Integer;
begin
  Result := ALinea;
  I := Pos('//', Result);
  if I > 0 then
    Result := Copy(Result, 1, I - 1);
end;

/// <summary>
/// Parece código Pascal: acaba en punto y coma, asigna o es una sentencia típica. Un punto y coma a mitad de línea o un «if»
/// suelto salen también en un texto normal («funciona sin red; si falla, avisa»).
/// </summary>
function ParecCodigo(const ALinea: string): Boolean;
var
  LTexto: string;
begin
  LTexto := LowerCase(Trim(ParteCodigo(ALinea)));
  Result := LTexto.EndsWith(';') or (Pos(':=', LTexto) > 0) or MatchStr(LTexto, ['begin', 'end', 'end.']) or
    (LTexto.StartsWith('if ') and (Pos(' then', LTexto) > 0)) or
    (LTexto.StartsWith('for ') and (Pos(' do', LTexto) > 0)) or
    ((LTexto.StartsWith('procedure ') or LTexto.StartsWith('function ')) and (Pos('(', LTexto) > 0));
end;

/// <summary>Sangría de una línea en unidades: un tabulador vale dos espacios.</summary>
function Sangria(const ALinea: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 1 to Length(ALinea) do
    case ALinea[I] of
      ' ': Inc(Result);
      #9: Inc(Result, 2);
    else
      Break;
    end;
end;

class function TEstilo.BloquesComentados(const ALineas: TArray<string>): TArray<TBloqueComentado>;
var
  LLista: TList<TBloqueComentado>;
  LBloque: TBloqueComentado;
  I, J: Integer;
  LLinea: string;
  LEnBloque, LEsParentesis, LEnCabecera: Boolean;
  LCierre, LRecortada: string;
begin
  LLista := TList<TBloqueComentado>.Create;
  try
    LEnBloque := False;
    LEsParentesis := False;
    LCierre := '';
    // Lo comentado antes de «interface» (o de la primera línea de código) describe la unidad: es documentación, aunque
    // traiga un ejemplo de uso.
    LEnCabecera := True;
    LBloque.Inicio := 0;
    LBloque.LineasCodigo := 0;
    for I := 0 to Integer(High(ALineas)) do
    begin
      LLinea := ALineas[I];
      LRecortada := LowerCase(TrimLeft(LLinea));
      if LEnCabecera and not LEnBloque and (LRecortada <> '') and not LRecortada.StartsWith('unit ') and
        not CharInSet(LRecortada[1], ['{', '/']) and not LRecortada.StartsWith('(*') then
        LEnCabecera := False;
      J := 1;
      while J <= Length(LLinea) do
      begin
        if LEnBloque then
        begin
          if (LEsParentesis and (Copy(LLinea, J, 2) = '*)')) or (not LEsParentesis and (LLinea[J] = '}')) then
          begin
            LEnBloque := False;
            if not LEnCabecera and (LBloque.LineasCodigo >= MinimoLineasCodigo) then
            begin
              LBloque.Fin := I + 1;
              LLista.Add(LBloque);
            end;
            if LEsParentesis then
              Inc(J);
          end;
        end
        else if LLinea[J] = '''' then
        begin
          // Una cadena (un SQL con COUNT(*), un JSON con llaves) no abre comentarios: se salta hasta su comilla de cierre.
          // Una comilla doble ('') cierra y reabre, y así queda bien.
          Inc(J);
          while (J <= Length(LLinea)) and (LLinea[J] <> '''') do
            Inc(J);
        end
        else if (LLinea[J] = '{') and ((J = Length(LLinea)) or (LLinea[J + 1] <> '$')) then
        begin
          LEnBloque := True;
          LEsParentesis := False;
          LBloque.Inicio := I + 1;
          LBloque.LineasCodigo := 0;
        end
        else if Copy(LLinea, J, 2) = '(*' then
        begin
          LEnBloque := True;
          LEsParentesis := True;
          LBloque.Inicio := I + 1;
          LBloque.LineasCodigo := 0;
          Inc(J);
        end
        else if Copy(LLinea, J, 2) = '//' then
          Break;
        Inc(J);
      end;
      // Una línea de un bloque comentado cuenta si parece código y no es solo la marca de apertura o cierre.
      if LEnBloque and ParecCodigo(LLinea) then
        Inc(LBloque.LineasCodigo);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TEstilo.ExceptVacios(const ALineas: TArray<string>): TArray<Integer>;
var
  LLista: TList<Integer>;
  I, J: Integer;
  LSiguiente, LSiguiente2: string;
begin
  LLista := TList<Integer>.Create;
  try
    for I := 0 to Integer(High(ALineas)) do
      if SameText(Trim(ParteCodigo(ALineas[I])), 'except') then
      begin
        J := I + 1;
        while (J <= Integer(High(ALineas))) and (Trim(ALineas[J]) = '') do
          Inc(J);
        if J > Integer(High(ALineas)) then
          Continue;
        LSiguiente := LowerCase(Trim(ParteCodigo(ALineas[J])));
        LSiguiente2 := '';
        if (J + 1 <= Integer(High(ALineas))) then
          LSiguiente2 := LowerCase(Trim(ParteCodigo(ALineas[J + 1])));
        if StartsText('end', LSiguiente) then
          LLista.Add(I + 1)
        else if (LSiguiente = 'exit;') and StartsText('end', LSiguiente2) then
          LLista.Add(I + 1);
      end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TEstilo.UsaCadenaHeredada(const ALinea: string): Boolean;
var
  LCodigo: string;
begin
  LCodigo := ParteCodigo(ALinea);
  Result := ContainsText(LCodigo, 'AnsiString') or ContainsText(LCodigo, 'WideString') or
    ContainsText(LCodigo, 'AnsiChar');
end;

class function TEstilo.Mezcla(const ALineas: TArray<string>): TMezclaIndentacion;
var
  LLinea: string;
begin
  Result := Default(TMezclaIndentacion);
  for LLinea in ALineas do
    if Trim(LLinea) <> '' then
    begin
      if (LLinea <> '') and (LLinea[1] = #9) then
        Inc(Result.Tabuladores)
      else if (LLinea <> '') and (LLinea[1] = ' ') then
        Inc(Result.Espacios);
    end;
end;

class function TEstilo.Profundidad(const ALineas: TArray<string>; AInicio, AFin: Integer): Integer;
var
  I, LBase, LMaxima: Integer;
begin
  Result := 0;
  if (AInicio < 1) or (AInicio > Integer(Length(ALineas))) then
    Exit;
  LBase := Sangria(ALineas[AInicio - 1]);
  LMaxima := LBase;
  for I := AInicio to Integer(Min(AFin, Length(ALineas))) - 1 do
    if Trim(ALineas[I]) <> '' then
      LMaxima := Max(LMaxima, Sangria(ALineas[I]));
  Result := (LMaxima - LBase) div 2;
end;

class function TEstilo.Archivos(ATrabajoId: Integer): TArray<TArchivoLineas>;
var
  LConsulta: TFDQuery;
  LRutas: TList<string>;
  LLista: TList<TArchivoLineas>;
  LRegistro: TArchivoLineas;
  LRuta: string;
begin
  LRutas := TList<string>.Create;
  LLista := TList<TArchivoLineas>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT ruta FROM archivos WHERE trabajo_id = ? AND LOWER(extension) = ''pas'''
        + TAmbito.SqlSinVendor('') + ' ORDER BY ruta LIMIT ?',
        [ATrabajoId, MaxArchivos]);
      while not LConsulta.Eof do
      begin
        LRutas.Add(LConsulta.Fields[0].AsString);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.Desbloquear;
    end;
    for LRuta in LRutas do
    begin
      if not TFile.Exists(LRuta) then
        Continue;
      try
        LRegistro.Ruta := LRuta;
        LRegistro.Lineas := TFile.ReadAllLines(LRuta);
        LLista.Add(LRegistro);
      except
        // Archivo que no se puede leer ahora mismo: se omite.
      end;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
    LRutas.Free;
  end;
end;

class function TEstilo.Bloques(ATrabajoId: Integer): TArray<THallazgo>;
var
  LArchivos: TArray<TArchivoLineas>;
  LArchivo: TArchivoLineas;
  LBloque: TBloqueComentado;
  LLista: TList<THallazgo>;
  LHallazgo: THallazgo;
begin
  LLista := TList<THallazgo>.Create;
  try
    LArchivos := Archivos(ATrabajoId);
    for LArchivo in LArchivos do
      for LBloque in BloquesComentados(LArchivo.Lineas) do
      begin
        LHallazgo.Ruta := LArchivo.Ruta;
        LHallazgo.Linea := LBloque.Inicio;
        LHallazgo.Texto := TrF('%d líneas de código dentro de un comentario hasta la línea %d', [LBloque.LineasCodigo,
          LBloque.Fin]);
        LLista.Add(LHallazgo);
        if LLista.Count >= MaxResultados then
          Break;
      end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TEstilo.Excepciones(ATrabajoId: Integer): TArray<THallazgo>;
var
  LArchivos: TArray<TArchivoLineas>;
  LArchivo: TArchivoLineas;
  LLinea: Integer;
  LLista: TList<THallazgo>;
  LHallazgo: THallazgo;
begin
  LLista := TList<THallazgo>.Create;
  try
    LArchivos := Archivos(ATrabajoId);
    for LArchivo in LArchivos do
      for LLinea in ExceptVacios(LArchivo.Lineas) do
      begin
        LHallazgo.Ruta := LArchivo.Ruta;
        LHallazgo.Linea := LLinea;
        LHallazgo.Texto := Tr('except que no registra ni relanza el error');
        LLista.Add(LHallazgo);
        if LLista.Count >= MaxResultados then
          Break;
      end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TEstilo.Heredadas(ATrabajoId: Integer): TArray<THallazgo>;
var
  LArchivos: TArray<TArchivoLineas>;
  LArchivo: TArchivoLineas;
  I: Integer;
  LLista: TList<THallazgo>;
  LHallazgo: THallazgo;
begin
  LLista := TList<THallazgo>.Create;
  try
    LArchivos := Archivos(ATrabajoId);
    for LArchivo in LArchivos do
      for I := 0 to Integer(High(LArchivo.Lineas)) do
        if UsaCadenaHeredada(LArchivo.Lineas[I]) then
        begin
          LHallazgo.Ruta := LArchivo.Ruta;
          LHallazgo.Linea := I + 1;
          LHallazgo.Texto := Trim(LArchivo.Lineas[I]);
          LLista.Add(LHallazgo);
          if LLista.Count >= MaxResultados then
            Break;
        end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TEstilo.Profundidades(ATrabajoId: Integer): TArray<TProfundidadRutina>;
var
  LConsulta: TFDQuery;
  LCache: TDictionary<string, TArray<string>>;
  LLista: TList<TProfundidadRutina>;
  LFilas: TList<TFilaRutina>;
  LFila: TFilaRutina;
  LRegistro: TProfundidadRutina;
  LLineas: TArray<string>;
  LRuta: string;
begin
  LLista := TList<TProfundidadRutina>.Create;
  LCache := TDictionary<string, TArray<string>>.Create;
  LConsulta := TFDQuery.Create(nil);
  LFilas := TList<TFilaRutina>.Create;
  try
    // Primero se copian las filas con el cerrojo; leer los archivos del disco va después, sin retenerlo.
    TFabricaConexiones.Bloquear;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT a.ruta, s.nombre, s.linea_inicio, s.linea_fin FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
        'WHERE a.trabajo_id = ? AND s.tipo IN ' + RutinasSql + ' AND s.linea_fin > s.linea_inicio ' +
        'AND LOWER(a.extension) = ''pas''' + TAmbito.SqlSinVendor('a') + ' LIMIT 20000', [ATrabajoId]);
      while not LConsulta.Eof do
      begin
        LFila.Ruta := LConsulta.Fields[0].AsString;
        LFila.Nombre := LConsulta.Fields[1].AsString;
        LFila.Inicio := LConsulta.Fields[2].AsInteger;
        LFila.Fin := LConsulta.Fields[3].AsInteger;
        LFilas.Add(LFila);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.Desbloquear;
    end;

    for LFila in LFilas do
    begin
      LRuta := LFila.Ruta;
      if not LCache.TryGetValue(LRuta, LLineas) then
      begin
        if TFile.Exists(LRuta) then
          try
            LLineas := TFile.ReadAllLines(LRuta);
          except
            LLineas := nil;
          end
        else
          LLineas := nil;
        LCache.Add(LRuta, LLineas);
      end;
      if Length(LLineas) > 0 then
      begin
        LRegistro.Ruta := LRuta;
        LRegistro.Nombre := LFila.Nombre;
        LRegistro.Lineas := LFila.Fin - LFila.Inicio + 1;
        LRegistro.Profundidad := Profundidad(LLineas, LFila.Inicio, LFila.Fin);
        if LRegistro.Profundidad >= NivelesAlerta then
          LLista.Add(LRegistro);
      end;
    end;
    LLista.Sort(TComparer<TProfundidadRutina>.Construct(
      function(const A, B: TProfundidadRutina): Integer
      begin
        Result := B.Profundidad - A.Profundidad;
        if Result = 0 then
          Result := CompareText(A.Nombre, B.Nombre);
      end));
    if LLista.Count > MaxResultados then
      LLista.Count := MaxResultados;
    Result := LLista.ToArray;
  finally
    LFilas.Free;
    LConsulta.Free;
    LCache.Free;
    LLista.Free;
  end;
end;

class function TEstilo.Mezclas(ATrabajoId: Integer): TArray<TMezclaIndentacion>;
var
  LArchivos: TArray<TArchivoLineas>;
  LArchivo: TArchivoLineas;
  LMezcla: TMezclaIndentacion;
  LLista: TList<TMezclaIndentacion>;
begin
  LLista := TList<TMezclaIndentacion>.Create;
  try
    LArchivos := Archivos(ATrabajoId);
    for LArchivo in LArchivos do
    begin
      LMezcla := Mezcla(LArchivo.Lineas);
      if (LMezcla.Tabuladores > 0) and (LMezcla.Espacios > 0) then
      begin
        LMezcla.Ruta := LArchivo.Ruta;
        LLista.Add(LMezcla);
      end;
    end;
    LLista.Sort(TComparer<TMezclaIndentacion>.Construct(
      function(const A, B: TMezclaIndentacion): Integer
      begin
        Result := Min(B.Tabuladores, B.Espacios) - Min(A.Tabuladores, A.Espacios);
        if Result = 0 then
          Result := CompareText(A.Ruta, B.Ruta);
      end));
    if LLista.Count > MaxResultados then
      LLista.Count := MaxResultados;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

end.
