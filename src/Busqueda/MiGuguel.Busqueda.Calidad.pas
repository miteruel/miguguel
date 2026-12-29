// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Calidad;

interface

uses
  System.SysUtils;

type
  /// <summary>Una unidad con rutinas o clases y ningún test que las nombre.</summary>
  TSinPrueba = record
    Ruta: string;
    Simbolos: Integer;
  end;

  /// <summary>Un número o texto repetido en varias unidades, candidato a constante con nombre.</summary>
  TLiteralRepetido = record
    Valor: string;
    Apariciones: Integer;
    Unidades: Integer;
  end;

  /// <summary>
  /// Dos archivos de proyectos distintos con rutinas idénticas en forma (nombre, firma y longitud): cuántas son y
  /// los nombres de las primeras.
  /// </summary>
  TCopiaEntreProyectos = record
    Cantidad: Integer;
    Nombres: string;
    RutaA: string;
    RutaB: string;
  end;

  /// <summary>Un texto de búsqueda que llevó a un archivo, con cuántas veces se abrió.</summary>
  TAtajo = record
    Consulta: string;
    Ruta: string;
    Veces: Integer;
  end;

  /// <summary>
  /// Señales de calidad sobre el código indexado. Son pistas: «sin prueba» significa que ningún test nombra sus
  /// símbolos, no que la unidad no se pruebe de otra forma.
  /// </summary>
  TCalidad = class sealed
  public const
    MaxResultados = 40;
    MinimoApariciones = 3;
    MinimoUnidades = 2;
    MaxArchivosLiterales = 400;
    /// <summary>Cuántos nombres de rutina se muestran por cada par de archivos copiados.</summary>
    MaxNombresCopia = 5;
  public
    class function SinPrueba(ATrabajoId: Integer): TArray<TSinPrueba>; static;
    /// <summary>Números de dos o más cifras y textos de cuatro o más caracteres de una línea, sin comentarios.</summary>
    class function Literales(const ALinea: string): TArray<string>; static;
    class function Repetidos(ATrabajoId: Integer; const ARaiz: string): TArray<TLiteralRepetido>; static;
    /// <summary>Los ALimite pares de archivos con más rutinas idénticas, de más a menos. Solo lee.</summary>
    class function CopiasEntreProyectos(ALimite: Integer): TArray<TCopiaEntreProyectos>; static;
    class function Atajos(ALimite: Integer): TArray<TAtajo>; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.IOUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Ambito,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos;

const
  RutinasOClases = '(''procedure'', ''function'', ''clase'')';

class function TCalidad.SinPrueba(ATrabajoId: Integer): TArray<TSinPrueba>;
var
  LConsulta: TFDQuery;
  LLista: TList<TSinPrueba>;
  LRegistro: TSinPrueba;
  LProbados: Integer;
begin
  LLista := TList<TSinPrueba>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT a.ruta, ' +
        '(SELECT COUNT(*) FROM simbolos s WHERE s.archivo_id = a.id AND s.tipo IN ' + RutinasOClases + '), ' +
        '(SELECT COUNT(*) FROM simbolos s WHERE s.archivo_id = a.id AND s.tipo IN ' + RutinasOClases + ' AND EXISTS ' +
        '(SELECT 1 FROM referencias r JOIN archivos t ON t.id = r.archivo_id ' +
        'WHERE r.nombre = s.nombre_minusculas AND t.ruta_minusculas LIKE ''%\tests\%'')) ' +
        'FROM archivos a WHERE a.trabajo_id = ? AND LOWER(a.extension) = ''pas''' + TAmbito.SqlSinVendor('a') + ' ' +
        'AND a.ruta_minusculas NOT LIKE ''%\tests\%''', [ATrabajoId]);
      while not LConsulta.Eof do
      begin
        LProbados := Integer(LConsulta.Fields[2].AsLargeInt);
        if (LConsulta.Fields[1].AsLargeInt > 0) and (LProbados = 0) then
        begin
          LRegistro.Ruta := LConsulta.Fields[0].AsString;
          LRegistro.Simbolos := Integer(LConsulta.Fields[1].AsLargeInt);
          LLista.Add(LRegistro);
        end;
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.Desbloquear;
    end;
    LLista.Sort(TComparer<TSinPrueba>.Construct(
      function(const A, B: TSinPrueba): Integer
      begin
        Result := B.Simbolos - A.Simbolos;
        if Result = 0 then
          Result := CompareText(A.Ruta, B.Ruta);
      end));
    if LLista.Count > MaxResultados then
      LLista.Count := MaxResultados;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TCalidad.Literales(const ALinea: string): TArray<string>;
var
  LTexto, LValor: string;
  LLista: TList<string>;
  I, J: Integer;
  LEnComilla: Boolean;
begin
  LLista := TList<string>.Create;
  try
    // Se corta el comentario: lo que hay tras // no es código.
    LTexto := ALinea;
    I := Pos('//', LTexto);
    if I > 0 then
      LTexto := Copy(LTexto, 1, I - 1);

    I := 1;
    while I <= Length(LTexto) do
    begin
      if LTexto[I] = '''' then
      begin
        // Texto entre comillas simples; '' es una comilla dentro del texto.
        J := I + 1;
        LValor := '';
        LEnComilla := True;
        while (J <= Length(LTexto)) and LEnComilla do
        begin
          if LTexto[J] = '''' then
          begin
            if (J < Length(LTexto)) and (LTexto[J + 1] = '''') then
            begin
              LValor := LValor + '''';
              Inc(J, 2);
              Continue;
            end;
            // Se salta la comilla de cierre: si no, el bucle de fuera la tomaba por la apertura de otro texto y lo que
            // hay entre dos literales («' then Valor := '») contaba como un literal repetido en todo el código.
            Inc(J);
            LEnComilla := False;
          end
          else
          begin
            LValor := LValor + LTexto[J];
            Inc(J);
          end;
        end;
        if Length(LValor) >= 4 then
          LLista.Add('''' + LValor + '''');
        I := J;
      end
      else if CharInSet(LTexto[I], ['0'..'9']) and ((I = 1) or not CharInSet(LTexto[I - 1],
        ['A'..'Z', 'a'..'z', '0'..'9', '_', '$', '.'])) then
      begin
        J := I;
        while (J <= Length(LTexto)) and CharInSet(LTexto[J], ['0'..'9']) do
          Inc(J);
        LValor := Copy(LTexto, I, J - I);
        if (Length(LValor) >= 2) and not ((J <= Length(LTexto)) and CharInSet(LTexto[J], ['A'..'Z', 'a'..'z', '.'])) then
          LLista.Add(LValor);
        I := J;
      end
      else
        Inc(I);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TCalidad.Repetidos(ATrabajoId: Integer; const ARaiz: string): TArray<TLiteralRepetido>;
var
  LArchivos: TArray<string>;
  LRuta, LValor: string;
  LLineas: TArray<string>;
  LApariciones: TDictionary<string, Integer>;
  LUnidades: TDictionary<string, Integer>;
  LVistos: TDictionary<string, Boolean>;
  LConsulta: TFDQuery;
  LLista: TList<string>;
  LRegistros: TList<TLiteralRepetido>;
  LRegistro: TLiteralRepetido;
  I: Integer;
begin
  LLista := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  LApariciones := TDictionary<string, Integer>.Create;
  LUnidades := TDictionary<string, Integer>.Create;
  LVistos := TDictionary<string, Boolean>.Create;
  LRegistros := TList<TLiteralRepetido>.Create;
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT ruta FROM archivos WHERE trabajo_id = ? AND LOWER(extension) = ''pas'''
        + TAmbito.SqlSinVendor('') + ' ORDER BY ruta LIMIT ?',
        [ATrabajoId, MaxArchivosLiterales]);
      while not LConsulta.Eof do
      begin
        LLista.Add(LConsulta.Fields[0].AsString);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.Desbloquear;
    end;
    LArchivos := LLista.ToArray;

    for LRuta in LArchivos do
    begin
      if not TFile.Exists(LRuta) then
        Continue;
      try
        LLineas := TFile.ReadAllLines(LRuta);
      except
        Continue;
      end;
      for I := 0 to Integer(High(LLineas)) do
        for LValor in Literales(LLineas[I]) do
        begin
          if LApariciones.ContainsKey(LValor) then
            LApariciones[LValor] := LApariciones[LValor] + 1
          else
            LApariciones.Add(LValor, 1);
          // Cuenta cada unidad una sola vez por valor.
          if not LVistos.ContainsKey(LValor + '|' + LRuta) then
          begin
            LVistos.Add(LValor + '|' + LRuta, True);
            if LUnidades.ContainsKey(LValor) then
              LUnidades[LValor] := LUnidades[LValor] + 1
            else
              LUnidades.Add(LValor, 1);
          end;
        end;
    end;

    for LValor in LApariciones.Keys do
    begin
      if (LApariciones[LValor] >= MinimoApariciones) and (LUnidades[LValor] >= MinimoUnidades) then
      begin
        LRegistro.Valor := LValor;
        LRegistro.Apariciones := LApariciones[LValor];
        LRegistro.Unidades := LUnidades[LValor];
        LRegistros.Add(LRegistro);
      end;
    end;
    LRegistros.Sort(TComparer<TLiteralRepetido>.Construct(
      function(const A, B: TLiteralRepetido): Integer
      begin
        Result := B.Apariciones - A.Apariciones;
        if Result = 0 then
          Result := CompareStr(A.Valor, B.Valor);
      end));
    if LRegistros.Count > MaxResultados then
      LRegistros.Count := MaxResultados;
    Result := LRegistros.ToArray;
  finally
    LRegistros.Free;
    LVistos.Free;
    LUnidades.Free;
    LApariciones.Free;
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TCalidad.CopiasEntreProyectos(ALimite: Integer): TArray<TCopiaEntreProyectos>;
var
  LConsulta: TFDQuery;
  LLista: TList<TCopiaEntreProyectos>;
  LRegistro: TCopiaEntreProyectos;
  LNombres: TArray<string>;
begin
  LLista := TList<TCopiaEntreProyectos>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    // Solo lee y puede tardar (une los símbolos del índice consigo mismos): lectura, sin retener el lock de escritura.
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      // Agrupado por pares de archivos: una copia entera de un proyecto da cientos de rutinas iguales, que como lista
      // plana tapaban todo lo demás.
      LConsulta.Open('SELECT a1.ruta, a2.ruta, COUNT(DISTINCT s1.nombre_minusculas), GROUP_CONCAT(DISTINCT s1.nombre) ' +
        'FROM simbolos s1 JOIN archivos a1 ON a1.id = s1.archivo_id ' +
        'JOIN simbolos s2 ON s2.nombre_minusculas = s1.nombre_minusculas AND s2.tipo = s1.tipo ' +
        'AND COALESCE(s2.firma, '''') = COALESCE(s1.firma, '''') ' +
        'AND (s2.linea_fin - s2.linea_inicio) = (s1.linea_fin - s1.linea_inicio) ' +
        'JOIN archivos a2 ON a2.id = s2.archivo_id ' +
        'WHERE s1.tipo IN (''procedure'', ''function'') AND (s1.linea_fin - s1.linea_inicio) >= 8 ' +
        'AND a1.trabajo_id <> a2.trabajo_id AND a1.id < a2.id ' +
        'AND ' + CondicionTrabajoVisible('a1.trabajo_id') + ' AND ' + CondicionTrabajoVisible('a2.trabajo_id') +
        ' GROUP BY a1.ruta, a2.ruta ORDER BY 3 DESC, a1.ruta, a2.ruta LIMIT ?', [ALimite]);
      while not LConsulta.Eof do
      begin
        LRegistro.RutaA := LConsulta.Fields[0].AsString;
        LRegistro.RutaB := LConsulta.Fields[1].AsString;
        LRegistro.Cantidad := LConsulta.Fields[2].AsInteger;
        LNombres := LConsulta.Fields[3].AsString.Split([',']);
        if Length(LNombres) > MaxNombresCopia then
          SetLength(LNombres, MaxNombresCopia);
        LRegistro.Nombres := string.Join(', ', LNombres);
        LLista.Add(LRegistro);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TCalidad.Atajos(ALimite: Integer): TArray<TAtajo>;
var
  LConsulta: TFDQuery;
  LLista: TList<TAtajo>;
  LRegistro: TAtajo;
begin
  LLista := TList<TAtajo>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT c.consulta, a.ruta, c.veces FROM clics c JOIN archivos a ON a.id = c.archivo_id ' +
        'ORDER BY c.veces DESC, c.ultimo DESC LIMIT ?', [ALimite]);
      while not LConsulta.Eof do
      begin
        LRegistro.Consulta := LConsulta.Fields[0].AsString;
        LRegistro.Ruta := LConsulta.Fields[1].AsString;
        LRegistro.Veces := LConsulta.Fields[2].AsInteger;
        LLista.Add(LRegistro);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.Desbloquear;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

end.
