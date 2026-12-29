// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Relaciones;

// Relaciones entre clases por referencia: la clase C se relaciona con D si el cuerpo de C nombra a D. El cuerpo de C es
// su declaración y los métodos que implementa en su unidad. Es un grafo de «usa», aparte del de herencia: la cabecera de
// la declaración («TC = class(TD)») no cuenta, así que la herencia no se mezcla. Si C tiene un campo de tipo D (o un
// array de D), el vínculo es además de composición: C guarda instancias de D. Los campos con su tipo los guarda el
// analizador en campos_clase (esquema v55); un TList<D> o una interfaz ID quedan como referencia, igual que un tipo que
// no está en el índice. Sale de simbolos, referencias y campos_clase. Solo lee.
// Todas cuesta segundos en un trabajo grande (8 s en MiGuguel, más con la base ocupada) y retiene la lectura todo ese
// tiempo, así que se guarda por trabajo con el sello de su última indexación (TRepositorioTrabajos.SelloIndexacion) y
// solo se recalcula cuando el trabajo se vuelve a indexar.

interface

type
  /// <summary>Una clase del índice: nombre, archivo y línea de su declaración.</summary>
  TClaseRelacion = record
    Nombre: string;
    Ruta: string;
    Linea: Integer;
  end;

  /// <summary>Una relación con otra clase y cuántas veces la nombra.</summary>
  TVinculoClase = record
    Otra: TClaseRelacion;
    Veces: Integer;
    /// <summary>
    /// Los campos de la clase que contiene cuyo tipo es la contenida, por orden de línea («FHijo, FHijos[]»; [] es un
    /// array). Vacío si el vínculo es solo de referencia. En Usa la que contiene es la clase; en UsadaPor, la otra.
    /// </summary>
    Campos: string;
  end;

  /// <summary>Una clase con las clases que la nombran (UsadaPor) y las que nombra ella (Usa). Ordenadas de más a menos veces.</summary>
  TRelacionesPorReferencia = record
    Clase: TClaseRelacion;
    UsadaPor: TArray<TVinculoClase>;
    Usa: TArray<TVinculoClase>;
  end;

  TReferenciasClases = class sealed
  public
    /// <summary>
    /// Una entrada por clase del trabajo (sin vendor ni declaraciones adelantadas), por nombre. Lo calculado se guarda
    /// hasta que el trabajo vuelve a indexarse; mientras se indexa, se calcula cada vez y no se guarda. Quien la llama no
    /// debe cambiar el resultado: puede ser el guardado.
    /// </summary>
    class function Todas(ATrabajoId: Integer): TArray<TRelacionesPorReferencia>; static;
    /// <summary>Vacía lo guardado por Todas.</summary>
    class procedure Olvidar; static;
    /// <summary>La primera clase con ese nombre (sin distinguir mayúsculas). False si no hay ninguna.</summary>
    /// <summary>
    /// Líneas del cuerpo de ADonde (su declaración y los métodos que implementa en su unidad) donde aparece ANombrada.
    /// Con las mismas reglas que Todas. Vacío si la clase no está o no nombra nada. Solo lee.
    /// </summary>
    class function LineasQueNombran(ATrabajoId: Integer; const ADonde: TClaseRelacion;
      const ANombrada: string): TArray<Integer>; static;
    class function Buscar(const AClases: TArray<TRelacionesPorReferencia>; const ANombre: string;
      out ARelaciones: TRelacionesPorReferencia): Boolean; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.StrUtils,
  System.SyncObjs,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Ambito,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos;

type
  TRelacionesGuardadas = record
    Sello: string;
    Clases: TArray<TRelacionesPorReferencia>;
  end;

var
  GCerrojoRelaciones: TCriticalSection;
  GRelaciones: TDictionary<Integer, TRelacionesGuardadas>;

function Ordenar(AVinculos: TList<TVinculoClase>): TArray<TVinculoClase>;
begin
  AVinculos.Sort(TComparer<TVinculoClase>.Construct(
    function(const A, B: TVinculoClase): Integer
    begin
      Result := B.Veces - A.Veces;
      if Result = 0 then
        Result := CompareText(A.Otra.Nombre, B.Otra.Nombre);
    end));
  Result := AVinculos.ToArray;
end;

function Calcular(ATrabajoId: Integer): TArray<TRelacionesPorReferencia>; forward;

class function TReferenciasClases.Todas(ATrabajoId: Integer): TArray<TRelacionesPorReferencia>;
var
  LSello: string;
  LGuardadas: TRelacionesGuardadas;
begin
  LSello := TRepositorioTrabajos.SelloIndexacion(TFabricaConexiones.Conexion, ATrabajoId);
  if LSello <> '' then
  begin
    GCerrojoRelaciones.Enter;
    try
      if GRelaciones.TryGetValue(ATrabajoId, LGuardadas) and (LGuardadas.Sello = LSello) then
        Exit(LGuardadas.Clases);
    finally
      GCerrojoRelaciones.Leave;
    end;
  end;
  // El cálculo va fuera del cerrojo de la caché: dos peticiones a la vez pueden calcularlo dos veces, pero ninguna
  // espera a la otra por la caché.
  Result := Calcular(ATrabajoId);
  if LSello <> '' then
  begin
    LGuardadas.Sello := LSello;
    LGuardadas.Clases := Result;
    GCerrojoRelaciones.Enter;
    try
      GRelaciones.AddOrSetValue(ATrabajoId, LGuardadas);
    finally
      GCerrojoRelaciones.Leave;
    end;
  end;
end;

class procedure TReferenciasClases.Olvidar;
begin
  GCerrojoRelaciones.Enter;
  try
    GRelaciones.Clear;
  finally
    GCerrojoRelaciones.Leave;
  end;
end;

const
  /// <summary>
  /// Archivos por tanda en el cálculo de las aristas. Cada tanda es una sección de lectura propia: entre una y otra la
  /// conexión de lectura queda libre para el resto de la web (antes, una sola consulta la retenía 8 s o más).
  /// </summary>
  ArchivosPorTanda = 150;

/// <summary>
/// Las aristas de las clases declaradas en AArchivos (ids enteros), en una sección de lectura propia: por cada clase y
/// cada nombre que aparece en su cuerpo, cuántas veces. AFila recibe (id de la clase, nombre tal cual está en
/// referencias, veces).
/// </summary>
procedure LeerAristasDeArchivos(const AArchivos: TArray<Integer>; const AFila: TProc<Integer, string, Integer>);
var
  LLista: string;
  LId: Integer;
  LAristas: TFDQuery;
begin
  // Los ids son enteros sacados de la base, no texto del cliente: pueden ir literales en la consulta.
  LLista := '';
  for LId in AArchivos do
    LLista := LLista + IfThen(LLista = '', '', ',') + IntToStr(LId);
  TFabricaConexiones.BloquearLectura;
  try
    LAristas := TFDQuery.Create(nil);
    try
      LAristas.Connection := TFabricaConexiones.Conexion;
      // El cuerpo de una clase es su declaración (sin la cabecera con su padre) y los métodos que implementa en su
      // unidad (el padre del método es la clase).
      LAristas.Open('SELECT c.clase_id, c.nombre, COUNT(*) FROM (' +
        'SELECT o.id AS clase_id, r.nombre AS nombre FROM simbolos o ' +
        'JOIN referencias r ON r.archivo_id = o.archivo_id AND r.linea > o.linea_inicio AND r.linea <= o.linea_fin ' +
        'WHERE o.archivo_id IN (' + LLista + ') AND o.tipo = ''clase'' ' +
        'UNION ALL ' +
        'SELECT o.id, r.nombre FROM simbolos o ' +
        'JOIN simbolos m ON m.archivo_id = o.archivo_id AND m.tipo IN (''procedure'', ''function'', ''constructor'', ''destructor'') ' +
        'AND LOWER(m.padre) = o.nombre_minusculas AND m.linea_inicio > o.linea_fin ' +
        'JOIN referencias r ON r.archivo_id = o.archivo_id AND r.linea >= m.linea_inicio AND r.linea <= m.linea_fin ' +
        'WHERE o.archivo_id IN (' + LLista + ') AND o.tipo = ''clase'') c ' +
        'GROUP BY c.clase_id, c.nombre');
      while not LAristas.Eof do
      begin
        AFila(LAristas.Fields[0].AsInteger, LAristas.Fields[1].AsString, LAristas.Fields[2].AsInteger);
        LAristas.Next;
      end;
      LAristas.Close;
    finally
      LAristas.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

/// <summary>
/// Los campos de las clases declaradas en AArchivos, en una sección de lectura propia. AFila recibe (archivo, clase en
/// minúsculas, tipo en minúsculas, campo tal como está escrito, con [] si es un array), por orden de línea.
/// </summary>
procedure LeerCamposDeArchivos(const AArchivos: TArray<Integer>; const AFila: TProc<Integer, string, string, string>);
var
  LLista: string;
  LId: Integer;
  LCampos: TFDQuery;
begin
  LLista := '';
  for LId in AArchivos do
    LLista := LLista + IfThen(LLista = '', '', ',') + IntToStr(LId);
  TFabricaConexiones.BloquearLectura;
  try
    LCampos := TFDQuery.Create(nil);
    try
      LCampos.Connection := TFabricaConexiones.Conexion;
      LCampos.Open('SELECT archivo_id, clase_minusculas, tipo, campo, forma FROM campos_clase ' +
        'WHERE archivo_id IN (' + LLista + ') ORDER BY archivo_id, linea');
      while not LCampos.Eof do
      begin
        AFila(LCampos.Fields[0].AsInteger, LCampos.Fields[1].AsString, LCampos.Fields[2].AsString,
          LCampos.Fields[3].AsString + IfThen(LCampos.Fields[4].AsString = 'array', '[]', ''));
        LCampos.Next;
      end;
      LCampos.Close;
    finally
      LCampos.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

function Calcular(ATrabajoId: Integer): TArray<TRelacionesPorReferencia>;
var
  LClases: TList<TClaseRelacion>;
  LIds: TList<Integer>;
  LIndice: TDictionary<Integer, Integer>;
  LPorNombre: TObjectDictionary<string, TList<Integer>>;
  LDelNombre: TList<Integer>;
  LArchivos: TList<Integer>;
  LVistos: TDictionary<Integer, Boolean>;
  // «archivo|clase» -> id de la clase; «id de la clase|tipo» -> sus campos de ese tipo.
  LDeArchivo: TDictionary<string, Integer>;
  LComposicion: TDictionary<string, string>;
  LUsa, LUsadaPor: TArray<TList<TVinculoClase>>;
  LConsulta: TFDQuery;
  LTodosArchivos: TArray<Integer>;
  LArchivo, I: Integer;
  LClase: TClaseRelacion;
begin
  LClases := TList<TClaseRelacion>.Create;
  LIds := TList<Integer>.Create;
  LIndice := TDictionary<Integer, Integer>.Create;
  LPorNombre := TObjectDictionary<string, TList<Integer>>.Create([doOwnsValues]);
  LArchivos := TList<Integer>.Create;
  LVistos := TDictionary<Integer, Boolean>.Create;
  LDeArchivo := TDictionary<string, Integer>.Create;
  LComposicion := TDictionary<string, string>.Create;
  try
    // Solo lee: por la conexión de lectura, con el cerrojo de lectura. Primero las clases, en una sección; después las
    // aristas por tandas de archivos, cada una en la suya.
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        // Las declaraciones adelantadas («TX = class;») se descartan, como en el árbol de clases.
        LConsulta.Open('SELECT s.id, s.nombre, a.ruta, s.linea_inicio, s.nombre_minusculas, s.archivo_id FROM simbolos s ' +
          'JOIN archivos a ON a.id = s.archivo_id WHERE a.trabajo_id = ? AND s.tipo = ''clase''' +
          ' AND NOT EXISTS (SELECT 1 FROM simbolos t WHERE t.archivo_id = s.archivo_id AND t.tipo = ''clase'' ' +
          'AND t.nombre_minusculas = s.nombre_minusculas AND t.linea_inicio > s.linea_inicio)' +
          TAmbito.SqlSinVendor('a') + ' ORDER BY s.nombre_minusculas, a.ruta_minusculas', [ATrabajoId]);
        while not LConsulta.Eof do
        begin
          LIndice.Add(LConsulta.Fields[0].AsInteger, Integer(LClases.Count));
          LIds.Add(LConsulta.Fields[0].AsInteger);
          LClase.Nombre := LConsulta.Fields[1].AsString;
          LClase.Ruta := LConsulta.Fields[2].AsString;
          LClase.Linea := LConsulta.Fields[3].AsInteger;
          LClases.Add(LClase);
          // Una referencia apunta a todas las clases de la lista con ese nombre en minúsculas (tal cual, como el JOIN
          // por nombre_minusculas que hacía la consulta única).
          if not LPorNombre.TryGetValue(LConsulta.Fields[4].AsString, LDelNombre) then
          begin
            LDelNombre := TList<Integer>.Create;
            LPorNombre.Add(LConsulta.Fields[4].AsString, LDelNombre);
          end;
          LDelNombre.Add(LConsulta.Fields[0].AsInteger);
          LArchivo := LConsulta.Fields[5].AsInteger;
          LDeArchivo.AddOrSetValue(IntToStr(LArchivo) + '|' + LConsulta.Fields[4].AsString, LConsulta.Fields[0].AsInteger);
          if not LVistos.ContainsKey(LArchivo) then
          begin
            LVistos.Add(LArchivo, True);
            LArchivos.Add(LArchivo);
          end;
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;

    SetLength(LUsa, LClases.Count);
    SetLength(LUsadaPor, LClases.Count);
    for I := 0 to Integer(LClases.Count) - 1 do
    begin
      LUsa[I] := TList<TVinculoClase>.Create;
      LUsadaPor[I] := TList<TVinculoClase>.Create;
    end;

    // Solo los archivos con alguna clase de la lista: las demás clases (adelantadas, vendor) no son origen de nada.
    LTodosArchivos := LArchivos.ToArray;
    I := 0;
    while I < Length(LTodosArchivos) do
    begin
      // Primero los campos de la tanda: las aristas los necesitan para saber cuáles son de composición.
      LeerCamposDeArchivos(Copy(LTodosArchivos, I, ArchivosPorTanda),
        procedure(AArchivo: Integer; AClase, ATipo, ACampo: string)
        var
          LOrigen: Integer;
          LClave, LPrevios: string;
        begin
          if not LDeArchivo.TryGetValue(IntToStr(AArchivo) + '|' + AClase, LOrigen) then
            Exit;
          LClave := IntToStr(LOrigen) + '|' + ATipo;
          if LComposicion.TryGetValue(LClave, LPrevios) then
            LComposicion[LClave] := LPrevios + ', ' + ACampo
          else
            LComposicion.Add(LClave, ACampo);
        end);
      LeerAristasDeArchivos(Copy(LTodosArchivos, I, ArchivosPorTanda),
        procedure(AOrigen: Integer; ANombre: string; AVeces: Integer)
        var
          LDestinos: TList<Integer>;
          LDestino: Integer;
          LVinculo: TVinculoClase;
        begin
          // Solo cuentan las clases de la lista, y una clase no cuenta consigo misma.
          if not LIndice.ContainsKey(AOrigen) or not LPorNombre.TryGetValue(ANombre, LDestinos) then
            Exit;
          if not LComposicion.TryGetValue(IntToStr(AOrigen) + '|' + ANombre, LVinculo.Campos) then
            LVinculo.Campos := '';
          for LDestino in LDestinos do
            if LDestino <> AOrigen then
            begin
              LVinculo.Otra := LClases[LIndice[LDestino]];
              LVinculo.Veces := AVeces;
              LUsa[LIndice[AOrigen]].Add(LVinculo);
              LVinculo.Otra := LClases[LIndice[AOrigen]];
              LUsadaPor[LIndice[LDestino]].Add(LVinculo);
            end;
        end);
      Inc(I, ArchivosPorTanda);
    end;

    SetLength(Result, LClases.Count);
    for I := 0 to Integer(LClases.Count) - 1 do
    begin
      Result[I].Clase := LClases[I];
      Result[I].Usa := Ordenar(LUsa[I]);
      Result[I].UsadaPor := Ordenar(LUsadaPor[I]);
      LUsa[I].Free;
      LUsa[I] := nil;
      LUsadaPor[I].Free;
      LUsadaPor[I] := nil;
    end;
  finally
    // Si algo falla antes, las listas que quedaron se liberan aquí (Free admite nil).
    for I := 0 to Integer(High(LUsa)) do
    begin
      LUsa[I].Free;
      LUsadaPor[I].Free;
    end;
    LComposicion.Free;
    LDeArchivo.Free;
    LVistos.Free;
    LArchivos.Free;
    LPorNombre.Free;
    LIndice.Free;
    LIds.Free;
    LClases.Free;
  end;
end;

class function TReferenciasClases.LineasQueNombran(ATrabajoId: Integer; const ADonde: TClaseRelacion;
  const ANombrada: string): TArray<Integer>;
var
  LConsulta: TFDQuery;
  LMetodos, LLineas: TList<Integer>;
  LEncontrada, LEnCuerpo: Boolean;
  LClaseInicio, LClaseFin, LLinea, I: Integer;
  LNombre: string;
begin
  LMetodos := TList<Integer>.Create;
  LLineas := TList<Integer>.Create;
  LNombre := LowerCase(ANombrada);
  LClaseInicio := 0;
  LClaseFin := 0;
  try
    TFabricaConexiones.BloquearLectura;
    try
      // La declaración de la clase, con las mismas reglas que la relación (ver Todas).
      LEncontrada := False;
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LConsulta.Open('SELECT s.linea_inicio, s.linea_fin FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
          'WHERE a.trabajo_id = ? AND a.ruta = ? AND s.tipo = ''clase'' AND s.nombre_minusculas = ? AND s.linea_inicio = ?',
          [ATrabajoId, ADonde.Ruta, LowerCase(ADonde.Nombre), ADonde.Linea]);
        if not LConsulta.Eof then
        begin
          LEncontrada := True;
          LClaseInicio := LConsulta.Fields[0].AsInteger;
          LClaseFin := LConsulta.Fields[1].AsInteger;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;

      if LEncontrada then
      begin
        // Las rutinas que implementa en su unidad, después de la declaración.
        LConsulta := TFDQuery.Create(nil);
        try
          LConsulta.Connection := TFabricaConexiones.Conexion;
          LConsulta.Open('SELECT m.linea_inicio, m.linea_fin FROM simbolos m JOIN archivos a ON a.id = m.archivo_id ' +
            'WHERE a.trabajo_id = ? AND a.ruta = ? AND m.tipo IN (''procedure'', ''function'', ''constructor'', ''destructor'') ' +
            'AND LOWER(m.padre) = ? AND m.linea_inicio > ?',
            [ATrabajoId, ADonde.Ruta, LowerCase(ADonde.Nombre), LClaseFin]);
          while not LConsulta.Eof do
          begin
            LMetodos.Add(LConsulta.Fields[0].AsInteger);
            LMetodos.Add(LConsulta.Fields[1].AsInteger);
            LConsulta.Next;
          end;
          LConsulta.Close;
        finally
          LConsulta.Free;
        end;

        // Las menciones del nombre en esa unidad; se quedan las que caen en el cuerpo.
        LConsulta := TFDQuery.Create(nil);
        try
          LConsulta.Connection := TFabricaConexiones.Conexion;
          LConsulta.Open('SELECT DISTINCT r.linea FROM referencias r JOIN archivos a ON a.id = r.archivo_id ' +
            'WHERE a.trabajo_id = ? AND a.ruta = ? AND r.nombre = ? ORDER BY r.linea',
            [ATrabajoId, ADonde.Ruta, LNombre]);
          while not LConsulta.Eof do
          begin
            LLinea := LConsulta.Fields[0].AsInteger;
            LEnCuerpo := (LLinea > LClaseInicio) and (LLinea <= LClaseFin);
            I := 0;
            while (not LEnCuerpo) and (I + 1 < LMetodos.Count) do
            begin
              LEnCuerpo := (LLinea >= LMetodos[I]) and (LLinea <= LMetodos[I + 1]);
              Inc(I, 2);
            end;
            if LEnCuerpo then
              LLineas.Add(LLinea);
            LConsulta.Next;
          end;
          LConsulta.Close;
        finally
          LConsulta.Free;
        end;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLineas.ToArray;
  finally
    LLineas.Free;
    LMetodos.Free;
  end;
end;

class function TReferenciasClases.Buscar(const AClases: TArray<TRelacionesPorReferencia>; const ANombre: string;
  out ARelaciones: TRelacionesPorReferencia): Boolean;
var
  LRelaciones: TRelacionesPorReferencia;
begin
  for LRelaciones in AClases do
    if SameText(LRelaciones.Clase.Nombre, ANombre) then
    begin
      ARelaciones := LRelaciones;
      Exit(True);
    end;
  ARelaciones := Default(TRelacionesPorReferencia);
  Result := False;
end;

initialization
  GCerrojoRelaciones := TCriticalSection.Create;
  GRelaciones := TDictionary<Integer, TRelacionesGuardadas>.Create;

finalization
  GRelaciones.Free;
  GCerrojoRelaciones.Free;

end.
