// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Afirmaciones;

interface

type
  /// <summary>Las tres formas de afirmación que se saben comprobar.</summary>
  TFormaAfirmacion = (faNoEntendida, faLlama, faNoSeUsa, faEstaEn);

  TAfirmacion = record
    Forma: TFormaAfirmacion;
    /// <summary>De quién se habla: quien llama, lo que no se usa o lo que está en una unidad.</summary>
    X: string;
    /// <summary>La rutina llamada o la unidad. Vacío en «no se usa».</summary>
    Y: string;
  end;

  TVeredicto = (veSostenida, veNoSostenida, veNoSe);

  /// <summary>Una cita del índice: dónde se ve lo que se afirma o su contrario.</summary>
  TEvidencia = record
    Ruta: string;
    Linea: Integer;
    Nota: string;
  end;

  TResultadoAfirmacion = record
    Veredicto: TVeredicto;
    /// <summary>Qué se ha comprobado y qué se ha encontrado, en una frase.</summary>
    Explicacion: string;
    Evidencia: TArray<TEvidencia>;
    /// <summary>Lo que el índice no puede ver y podría cambiar la conclusión.</summary>
    Limites: string;
  end;

  /// <summary>
  /// Comprueba una frase sobre el código contra el índice. Solo entiende tres formas («X llama a Y», «X no se usa»,
  /// «X está en la unidad Y»); cualquier otra responde que no sabe. Nunca da «sostenida» sin una cita con ruta y línea.
  /// El índice guarda nombres, no enlaces resueltos: dos símbolos con el mismo nombre se mezclan.
  /// </summary>
  TAfirmaciones = class sealed
  public
    /// <summary>Qué forma tiene la frase y de quién habla. Función pura: no consulta nada.</summary>
    class function Interpretar(const ATexto: string): TAfirmacion; static;
    /// <summary>Texto corto de un veredicto para la salida de la herramienta.</summary>
    class function NombreVeredicto(AVeredicto: TVeredicto): string; static;
    /// <summary>Comprueba la afirmación en el trabajo.</summary>
    class function Verificar(ATrabajoId: Integer; const AAfirmacion: TAfirmacion): TResultadoAfirmacion; static;
    /// <summary>Las formas que se entienden, para el mensaje de «no sé».</summary>
    class function FormasEntendidas: string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.StrUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Nucleo.Idioma;

const
  MaxEvidencias = 10;
  PrefijosDeNombre: array[0..9] of string = ('la rutina ', 'el procedimiento ', 'la función ', 'la funcion ', 'el método ',
    'el metodo ', 'la clase ', 'el tipo ', 'la unidad ', 'el archivo ');

type
  TDefinicion = record
    ArchivoId: Integer;
    Ruta: string;
    Inicio: Integer;
    Fin: Integer;
    Tipo: string;
  end;

/// <summary>Un nombre de identificador (con puntos) sacado de un trozo de frase, o '' si no lo parece.</summary>
function Identificador(const ATrozo: string): string;
var
  LTexto, LBajo, LPrefijo: string;
  I, P: Integer;
begin
  LTexto := Trim(ATrozo);
  LTexto := LTexto.Replace('`', '').Replace('"', '').Replace('''', '').Replace('«', '').Replace('»', '');
  LBajo := LowerCase(LTexto);
  for I := Low(PrefijosDeNombre) to High(PrefijosDeNombre) do
  begin
    LPrefijo := PrefijosDeNombre[I];
    if StartsText(LPrefijo, LBajo) then
    begin
      LTexto := Trim(Copy(LTexto, Length(LPrefijo) + 1, MaxInt));
      Break;
    end;
  end;
  // «Foo()» o «Foo(a, b)»: se queda con Foo.
  P := Pos('(', LTexto);
  if P > 0 then
    LTexto := Trim(Copy(LTexto, 1, P - 1));
  if EndsText('.pas', LTexto) then
    LTexto := Copy(LTexto, 1, Length(LTexto) - 4);
  Result := LTexto;
  if Result = '' then
    Exit;
  for I := 1 to Length(Result) do
    if not CharInSet(Result[I], ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) then
      Exit('');
end;

class function TAfirmaciones.Interpretar(const ATexto: string): TAfirmacion;
const
  SufijosNoSeUsa: array[0..4] of string = (' no se usa', ' no se utiliza', ' no se llama', ' no tiene usos',
    ' no se usa en ningún sitio');
  SeparadoresEstaEn: array[0..7] of string = (' está en la unidad ', ' esta en la unidad ', ' está en el archivo ',
    ' está en ', ' esta en ', ' vive en ', ' se define en ', ' se declara en ');
var
  LTexto, LBajo, LSeparador, LSufijo: string;
  P, I: Integer;
begin
  Result := Default(TAfirmacion);
  Result.Forma := faNoEntendida;
  LTexto := Trim(ATexto);
  while (LTexto <> '') and CharInSet(LTexto[Length(LTexto)], ['.', ';', '!', '?']) do
    Delete(LTexto, Length(LTexto), 1);
  LBajo := LowerCase(LTexto);
  if LBajo = '' then
    Exit;

  if StartsText('nadie usa ', LBajo) then
  begin
    Result.X := Identificador(Copy(LTexto, Length('nadie usa ') + 1, MaxInt));
    if Result.X <> '' then
      Result.Forma := faNoSeUsa;
    Exit;
  end;
  if StartsText('nadie llama a ', LBajo) then
  begin
    Result.X := Identificador(Copy(LTexto, Length('nadie llama a ') + 1, MaxInt));
    if Result.X <> '' then
      Result.Forma := faNoSeUsa;
    Exit;
  end;

  P := Pos(' llama a ', LBajo);
  if P > 0 then
  begin
    Result.X := Identificador(Copy(LTexto, 1, P - 1));
    Result.Y := Identificador(Copy(LTexto, P + Length(' llama a '), MaxInt));
    if (Result.X <> '') and (Result.Y <> '') then
      Result.Forma := faLlama
    else
      Result := Default(TAfirmacion);
    Exit;
  end;

  for I := Low(SufijosNoSeUsa) to High(SufijosNoSeUsa) do
  begin
    LSufijo := SufijosNoSeUsa[I];
    if EndsText(LSufijo, LBajo) then
    begin
      Result.X := Identificador(Copy(LTexto, 1, Length(LTexto) - Length(LSufijo)));
      if Result.X <> '' then
        Result.Forma := faNoSeUsa;
      Exit;
    end;
  end;

  for I := Low(SeparadoresEstaEn) to High(SeparadoresEstaEn) do
  begin
    LSeparador := SeparadoresEstaEn[I];
    P := Pos(LSeparador, LBajo);
    if P > 0 then
    begin
      Result.X := Identificador(Copy(LTexto, 1, P - 1));
      Result.Y := Identificador(Copy(LTexto, P + Length(LSeparador), MaxInt));
      if (Result.X <> '') and (Result.Y <> '') then
        Result.Forma := faEstaEn
      else
        Result := Default(TAfirmacion);
      Exit;
    end;
  end;
end;

class function TAfirmaciones.NombreVeredicto(AVeredicto: TVeredicto): string;
begin
  case AVeredicto of
    veSostenida: Result := 'SOSTENIDA';
    veNoSostenida: Result := 'NO SOSTENIDA';
  else
    Result := 'NO SÉ COMPROBARLO';
  end;
end;

class function TAfirmaciones.FormasEntendidas: string;
begin
  Result := Tr('«X llama a Y», «X no se usa» y «X está en la unidad Y».');
end;

/// <summary>Nombre simple y clase (en minúsculas) de un nombre calificado: TFoo.Bar da clase tfoo y nombre bar.</summary>
procedure Dividir(const ANombre: string; out AClase, ASimple: string);
var
  P: Integer;
begin
  P := LastDelimiter('.', ANombre);
  if P > 0 then
  begin
    AClase := LowerCase(Copy(ANombre, 1, P - 1));
    ASimple := LowerCase(Copy(ANombre, P + 1, MaxInt));
    // «MiGuguel.Busqueda.Buscador» no es clase.método: si lo que precede lleva puntos, no es una clase.
    if Pos('.', AClase) > 0 then
      AClase := '';
  end
  else
  begin
    AClase := '';
    ASimple := LowerCase(ANombre);
  end;
end;

/// <summary>
/// Definiciones indexadas de un nombre. El cerrojo de lectura ya debe estar tomado. Sin los formularios (.dfm, .fmx): su
/// símbolo de un evento («OnClick = BotonClick») es la asignación del manejador, un uso, no otra definición.
/// </summary>
function Definiciones(ATrabajoId: Integer; const AClase, ASimple: string): TArray<TDefinicion>;
var
  LConsulta: TFDQuery;
  LLista: TList<TDefinicion>;
  LDefinicion: TDefinicion;
begin
  LLista := TList<TDefinicion>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT s.archivo_id, a.ruta, s.linea_inicio, s.linea_fin, s.tipo FROM simbolos s ' +
      'JOIN archivos a ON a.id = s.archivo_id WHERE a.trabajo_id = ? AND s.nombre_minusculas = ? ' +
      'AND a.ruta_minusculas NOT LIKE ''%.dfm'' AND a.ruta_minusculas NOT LIKE ''%.fmx'' ' +
      'AND (? = '''' OR lower(coalesce(s.padre, '''')) = ?) ORDER BY a.ruta_minusculas, s.linea_inicio',
      [ATrabajoId, ASimple, AClase, AClase]);
    while not LConsulta.Eof do
    begin
      LDefinicion.ArchivoId := LConsulta.Fields[0].AsInteger;
      LDefinicion.Ruta := LConsulta.Fields[1].AsString;
      LDefinicion.Inicio := LConsulta.Fields[2].AsInteger;
      LDefinicion.Fin := LConsulta.Fields[3].AsInteger;
      LDefinicion.Tipo := LConsulta.Fields[4].AsString;
      LLista.Add(LDefinicion);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

function EsRutina(const ATipo: string): Boolean;
begin
  Result := (ATipo = 'procedure') or (ATipo = 'function') or (ATipo = 'constructor') or (ATipo = 'destructor');
end;

/// <summary>
/// Aviso para cuando el nombre se define en más de un archivo. El índice guarda nombres y no enlaces resueltos, así que la
/// cita puede ser de otro símbolo que el que la frase tenía en mente: una respuesta solo vale si habla del sujeto por el que
/// se preguntó (la idea de Mem.Guard, de memagent, contra la respuesta que toma el valor de otro sujeto). Vacío con una sola.
/// </summary>
function NotaAmbiguedad(const ANombre: string; const ADefs: TArray<TDefinicion>): string;
const
  MaxNombres = 3;
var
  LRutas: TList<string>;
  LDef: TDefinicion;
  I: Integer;
begin
  Result := '';
  LRutas := TList<string>.Create;
  try
    for LDef in ADefs do
      if not LRutas.Contains(LDef.Ruta) then
        LRutas.Add(LDef.Ruta);
    if LRutas.Count < 2 then
      Exit;
    for I := 0 to Integer(LRutas.Count) - 1 do
    begin
      if I >= MaxNombres then
      begin
        Result := Result + ', ...';
        Break;
      end;
      Result := Result + IfThen(I > 0, ', ', '') + ExtractFileName(LRutas[I]);
    end;
    Result := ' ' + TrF('OJO: «%s» se define en %d archivos (%s); el índice no distingue de cuál de ellos se habla.',
      [ANombre, Integer(LRutas.Count), Result]);
  finally
    LRutas.Free;
  end;
end;

procedure Anadir(var ALista: TArray<TEvidencia>; const ARuta: string; ALinea: Integer; const ANota: string);
var
  N: Integer;
begin
  N := Integer(Length(ALista));
  if N >= MaxEvidencias then
    Exit;
  SetLength(ALista, N + 1);
  ALista[N].Ruta := ARuta;
  ALista[N].Linea := ALinea;
  ALista[N].Nota := ANota;
end;

/// <summary>Líneas de un nombre dentro de un rango de un archivo. El cerrojo de lectura ya debe estar tomado.</summary>
function LineasDe(AArchivoId: Integer; const ANombre: string; ADesde, AHasta: Integer): TArray<Integer>;
var
  LConsulta: TFDQuery;
  LLista: TList<Integer>;
begin
  LLista := TList<Integer>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT linea FROM referencias WHERE archivo_id = ? AND nombre = ? AND linea BETWEEN ? AND ? ' +
      'ORDER BY linea', [AArchivoId, ANombre, ADesde, AHasta]);
    while not LConsulta.Eof do
    begin
      LLista.Add(LConsulta.Fields[0].AsInteger);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

function VerificarLlama(ATrabajoId: Integer; const AAfirmacion: TAfirmacion): TResultadoAfirmacion;
var
  LClaseX, LSimpleX, LClaseY, LSimpleY: string;
  LDefs: TArray<TDefinicion>;
  LDef: TDefinicion;
  LLineas: TArray<Integer>;
  LLinea: Integer;
  LConCuerpo: Integer;
begin
  Result := Default(TResultadoAfirmacion);
  Result.Veredicto := veNoSe;
  Result.Limites := Tr('El índice guarda nombres, no enlaces resueltos: no ve una llamada hecha a través de una ' +
      'variable de procedimiento, por RTTI o con inherited, y dos rutinas con el mismo nombre se mezclan.');
  Dividir(AAfirmacion.X, LClaseX, LSimpleX);
  Dividir(AAfirmacion.Y, LClaseY, LSimpleY);
  LDefs := Definiciones(ATrabajoId, LClaseX, LSimpleX);
  LConCuerpo := 0;
  for LDef in LDefs do
    if EsRutina(LDef.Tipo) and (LDef.Fin > LDef.Inicio) then
    begin
      Inc(LConCuerpo);
      LLineas := LineasDe(LDef.ArchivoId, LSimpleY, LDef.Inicio, LDef.Fin);
      for LLinea in LLineas do
        Anadir(Result.Evidencia, LDef.Ruta, LLinea, TrF('%s aparece dentro de %s', [AAfirmacion.Y, AAfirmacion.X]));
    end;
  if Integer(Length(LDefs)) = 0 then
  begin
    Result.Explicacion := TrF('No encuentro «%s» en el índice de este trabajo.', [AAfirmacion.X]);
    Exit;
  end;
  if LConCuerpo = 0 then
  begin
    Result.Explicacion := TrF('«%s» está en el índice, pero no como rutina con cuerpo: no puedo mirar qué llama.',
      [AAfirmacion.X]);
    Exit;
  end;
  if Integer(Length(Result.Evidencia)) > 0 then
  begin
    Result.Veredicto := veSostenida;
    Result.Explicacion := TrF('Dentro del cuerpo de «%s» aparece «%s».', [AAfirmacion.X, AAfirmacion.Y]);
  end
  else
  begin
    Result.Veredicto := veNoSostenida;
    Result.Explicacion := TrF('Dentro del cuerpo de «%s» no aparece «%s».', [AAfirmacion.X, AAfirmacion.Y]);
    for LDef in LDefs do
      if EsRutina(LDef.Tipo) and (LDef.Fin > LDef.Inicio) then
        Anadir(Result.Evidencia, LDef.Ruta, LDef.Inicio, TrF('cuerpo revisado de %s (hasta la línea %d)',
          [AAfirmacion.X, LDef.Fin]));
  end;
  Result.Explicacion := Result.Explicacion + NotaAmbiguedad(AAfirmacion.X, LDefs);
end;

function VerificarNoSeUsa(ATrabajoId: Integer; const AAfirmacion: TAfirmacion): TResultadoAfirmacion;
var
  LClase, LSimple: string;
  LDefs: TArray<TDefinicion>;
  LDef: TDefinicion;
  LConsulta: TFDQuery;
  LArchivoId, LLinea: Integer;
  LPropia: Boolean;
  LUsos: Integer;
begin
  Result := Default(TResultadoAfirmacion);
  Result.Veredicto := veNoSe;
  Result.Limites := Tr('El índice guarda nombres, no enlaces resueltos: no ve un uso desde RTTI o desde otro ' +
      'trabajo no indexado, y dos símbolos con el mismo nombre se mezclan. Un manejador asignado en un .dfm o ' +
      '.fmx sí cuenta como uso.');
  Dividir(AAfirmacion.X, LClase, LSimple);
  LDefs := Definiciones(ATrabajoId, LClase, LSimple);
  if Integer(Length(LDefs)) = 0 then
  begin
    Result.Explicacion := TrF('No encuentro «%s» en el índice de este trabajo.', [AAfirmacion.X]);
    Exit;
  end;
  LUsos := 0;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT r.archivo_id, a.ruta, r.linea FROM referencias r JOIN archivos a ON a.id = r.archivo_id ' +
      'WHERE a.trabajo_id = ? AND r.nombre = ? ORDER BY a.ruta_minusculas, r.linea', [ATrabajoId, LSimple]);
    while not LConsulta.Eof do
    begin
      LArchivoId := LConsulta.Fields[0].AsInteger;
      LLinea := LConsulta.Fields[2].AsInteger;
      // Una referencia dentro de la propia definición (su declaración o su cuerpo) no es un uso.
      LPropia := False;
      for LDef in LDefs do
        if (LDef.ArchivoId = LArchivoId) and (LLinea >= LDef.Inicio) and (LLinea <= LDef.Fin) then
        begin
          LPropia := True;
          Break;
        end;
      if not LPropia then
      begin
        Inc(LUsos);
        Anadir(Result.Evidencia, LConsulta.Fields[1].AsString, LLinea, TrF('uso de %s', [AAfirmacion.X]));
      end;
      LConsulta.Next;
    end;
    LConsulta.Close;
  finally
    LConsulta.Free;
  end;
  if LUsos = 0 then
  begin
    Result.Veredicto := veSostenida;
    Result.Explicacion := TrF('Fuera de su propia definición no aparece «%s» en el índice.', [AAfirmacion.X]);
    for LDef in LDefs do
      Anadir(Result.Evidencia, LDef.Ruta, LDef.Inicio, TrF('definición de %s (único sitio donde aparece)',
        [AAfirmacion.X]));
  end
  else
  begin
    Result.Veredicto := veNoSostenida;
    if LUsos > MaxEvidencias then
      Result.Explicacion := TrF('«%s» se usa fuera de su definición (%d referencias, se muestran las primeras %d).',
        [AAfirmacion.X, LUsos, MaxEvidencias])
    else
      Result.Explicacion := TrF('«%s» se usa fuera de su definición (%d referencias).', [AAfirmacion.X, LUsos]);
  end;
  Result.Explicacion := Result.Explicacion + NotaAmbiguedad(AAfirmacion.X, LDefs);
end;

function VerificarEstaEn(ATrabajoId: Integer; const AAfirmacion: TAfirmacion): TResultadoAfirmacion;
var
  LClase, LSimple, LUnidad, LNombreArchivo: string;
  LDefs: TArray<TDefinicion>;
  LDef: TDefinicion;
  LCoincide: Boolean;
begin
  Result := Default(TResultadoAfirmacion);
  Result.Veredicto := veNoSe;
  Result.Limites := Tr('La unidad se compara con el nombre del archivo; si el archivo y su cláusula unit se ' +
      'llaman distinto, dímelo con el nombre del archivo.');
  Dividir(AAfirmacion.X, LClase, LSimple);
  LDefs := Definiciones(ATrabajoId, LClase, LSimple);
  if Integer(Length(LDefs)) = 0 then
  begin
    Result.Explicacion := TrF('No encuentro «%s» en el índice de este trabajo.', [AAfirmacion.X]);
    Exit;
  end;
  LUnidad := LowerCase(AAfirmacion.Y);
  LCoincide := False;
  for LDef in LDefs do
  begin
    LNombreArchivo := LowerCase(ChangeFileExt(ExtractFileName(LDef.Ruta), ''));
    if (LNombreArchivo = LUnidad) or EndsText('.' + LNombreArchivo, LUnidad) or EndsText('.' + LUnidad, LNombreArchivo) then
    begin
      LCoincide := True;
      Anadir(Result.Evidencia, LDef.Ruta, LDef.Inicio, TrF('%s se define aquí', [AAfirmacion.X]));
    end;
  end;
  if LCoincide then
  begin
    Result.Veredicto := veSostenida;
    Result.Explicacion := TrF('«%s» está definido en «%s».', [AAfirmacion.X, AAfirmacion.Y]);
  end
  else
  begin
    Result.Veredicto := veNoSostenida;
    Result.Explicacion := TrF('«%s» no está definido en «%s»; está en otro sitio.', [AAfirmacion.X, AAfirmacion.Y]);
    for LDef in LDefs do
      Anadir(Result.Evidencia, LDef.Ruta, LDef.Inicio, TrF('%s se define aquí', [AAfirmacion.X]));
  end;
  Result.Explicacion := Result.Explicacion + NotaAmbiguedad(AAfirmacion.X, LDefs);
end;

class function TAfirmaciones.Verificar(ATrabajoId: Integer; const AAfirmacion: TAfirmacion): TResultadoAfirmacion;
begin
  Result := Default(TResultadoAfirmacion);
  Result.Veredicto := veNoSe;
  if AAfirmacion.Forma = faNoEntendida then
  begin
    Result.Explicacion := TrF('No sé comprobar esto. Entiendo %s', [FormasEntendidas]);
    Exit;
  end;
  TFabricaConexiones.BloquearLectura;
  try
    case AAfirmacion.Forma of
      faLlama: Result := VerificarLlama(ATrabajoId, AAfirmacion);
      faNoSeUsa: Result := VerificarNoSeUsa(ATrabajoId, AAfirmacion);
      faEstaEn: Result := VerificarEstaEn(ATrabajoId, AAfirmacion);
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
  // Nunca «sostenida» sin una cita.
  if (Result.Veredicto = veSostenida) and (Integer(Length(Result.Evidencia)) = 0) then
  begin
    Result.Veredicto := veNoSe;
    Result.Explicacion := Tr('Sin ninguna cita en el índice que lo respalde, no lo doy por sostenido.');
  end;
end;

end.
