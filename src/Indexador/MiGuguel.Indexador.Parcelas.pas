// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Indexador.Parcelas;

interface

uses
  System.Classes,
  System.Generics.Collections,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Trabajos;

type
  /// <summary>Resultado de indexar una parcela: lo recorrido y cuántos hashes se calcularon o se reutilizaron.</summary>
  TEstadisticasParcelas = record
    Carpetas: Integer;
    Archivos: Integer;
    HashesCalculados: Integer;
    HashesReutilizados: Integer;
    Errores: TArray<string>;
  end;

  /// <summary>
  /// Indexado de parcelas. No lee el contenido como texto: guarda el nombre, el tamaño, la fecha y un hash SHA-256
  /// del contenido binario de cada archivo. Cada carpeta recibe una firma calculada con sus archivos (nombre, tamaño
  /// y hash) y con las firmas de sus subcarpetas (nombre y firma). Dos carpetas con la misma firma tienen el mismo
  /// contenido aunque tengan otro nombre o estén en otra ruta, sin comparar archivo a archivo.
  /// La fecha de modificación no entra en la firma: una copia con otra fecha sigue siendo igual.
  /// Si el tamaño y la fecha de un archivo no cambian, se reutiliza su hash anterior.
  /// </summary>
  TMotorParcelas = class sealed
  strict private
    type
      TArchivoPrevio = record
        Tamano: Int64;
        Fecha: string;
        Hash: string;
      end;

      TArchivoParcela = record
        Nombre: string;
        Tamano: Int64;
        Fecha: string;
        Hash: string;
      end;
  strict private
    FConexion: TFDConnection;
    FTrabajo: TTrabajo;
    FContinuar: TFunc<Boolean>;
    FCorrida: string;
    FPrevios: TDictionary<string, TArchivoPrevio>;
    FErrores: TList<string>;
    FEstadisticas: TEstadisticasParcelas;
    FTotalArchivos: Integer;
    FVistos: Integer;
    FUltimoReporte: Cardinal;
    /// <summary>Hilo que cuenta los archivos mientras se recorre. Nil si no está en marcha.</summary>
    FContador: TThread;
    /// <summary>Total que ha contado el hilo; -1 mientras no ha terminado. Se lee y escribe con TInterlocked.</summary>
    FTotalContado: Integer;
    /// <summary>Archivos que había en la pasada anterior: total provisional hasta que el hilo termina.</summary>
    FEstimado: Integer;
    /// <summary>Lee el estado de la pasada anterior por páginas, soltando el cerrojo entre una y otra.</summary>
    procedure CargarPrevios;
    /// <summary>Arranca el hilo que cuenta los archivos que se van a recorrer, con los mismos filtros que Recorrer.</summary>
    procedure IniciarConteo;
    /// <summary>Para el hilo de conteo y espera a que termine. Se puede llamar sin hilo.</summary>
    procedure PararConteo;
    /// <summary>Total para el progreso: el contado, el de la pasada anterior mientras no lo sea, o 0 si no se sabe.</summary>
    function TotalParaProgreso: Integer;
    /// <summary>Marca el archivo que se va a procesar. Publica el progreso como mucho cada 250 ms.</summary>
    procedure Avanzar(const AElemento: string);
    /// <summary>Publica el progreso de la indexación: archivos vistos, total y el elemento actual.</summary>
    procedure Reportar(const AElemento: string);
    function PuedeContinuar: Boolean;
    function HashDe(const ARuta: string; ATamano: Int64; const AFecha: string): string;
    function Recorrer(const ARuta: string; out AFirma: string; out ATamano: Int64; out AArchivos: Integer): Boolean;
    procedure GuardarCarpeta(const ARuta, AFirma: string; AArchivos: Integer; ATamano: Int64;
      const AFilas: TArray<TArchivoParcela>);
    /// <summary>
    /// Borra lo que no se ha vuelto a ver en esta corrida. Solo se llama si el recorrido ha terminado. Va por lotes,
    /// cada uno en su transacción y con el cerrojo soltado entre uno y otro.
    /// </summary>
    procedure Limpiar;
    /// <summary>Borra por lotes las filas de una tabla de parcelas cuya corrida no es la actual.</summary>
    procedure BorrarObsoletas(const ATabla, ADescripcion: string; var ABorradas: Int64);
    /// <summary>Una corrida anterior de la tabla (sin recorrerla entera, con el índice por corrida) o '' si no queda.</summary>
    function CorridaObsoleta(const ATabla: string): string;
  public
    /// <summary>Filas que se leen de golpe al cargar el estado anterior. Solo las pruebas lo cambian.</summary>
    class var PaginaPrevios: Integer;
    /// <summary>Filas que borra cada lote de la limpieza final. Solo las pruebas lo cambian.</summary>
    class var LoteLimpieza: Integer;
    constructor Create(AConexion: TFDConnection);
    destructor Destroy; override;
    /// <summary>Recorre la raíz del trabajo. AContinuar se consulta entre carpetas: si devuelve False, se para.</summary>
    function Indexar(const ATrabajo: TTrabajo; AContinuar: TFunc<Boolean>): TEstadisticasParcelas;
    /// <summary>Firma de una carpeta a partir de sus entradas. Las entradas se ordenan antes de calcularla.</summary>
    class function FirmaDeEntradas(const AEntradas: TArray<string>): string; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Perfil,
  System.Hash,
  System.IOUtils,
  System.SyncObjs,
  Winapi.Windows,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Errores,
  MiGuguel.Datos.Fases,
  MiGuguel.Indexador.Exclusiones;

type
  /// <summary>
  /// Cuenta los archivos de un árbol en un hilo aparte, sin tocar la base de datos. Aplica los mismos filtros que
  /// el recorrido (exclusiones y puntos de reanclaje) para que el total coincida con lo que se va a indexar.
  /// </summary>
  TContadorArchivos = class(TThread)
  strict private
    FRaiz: string;
    FExclusiones: TArray<string>;
    FAlTerminar: TProc<Integer>;
    function Contar(const ARuta: string): Integer;
  protected
    procedure Execute; override;
  public
    constructor Create(const ARaiz: string; const AExclusiones: TArray<string>; AAlTerminar: TProc<Integer>);
  end;

constructor TContadorArchivos.Create(const ARaiz: string; const AExclusiones: TArray<string>;
  AAlTerminar: TProc<Integer>);
begin
  inherited Create(True);
  FRaiz := ARaiz;
  FExclusiones := Copy(AExclusiones);
  FAlTerminar := AAlTerminar;
end;

function TContadorArchivos.Contar(const ARuta: string): Integer;
var
  LArchivos, LCarpetas: TArray<string>;
  LArchivo, LCarpeta: string;
begin
  Result := 0;
  if Terminated then
    Exit;
  try
    LArchivos := TDirectory.GetFiles(ARuta);
    LCarpetas := TDirectory.GetDirectories(ARuta);
  except
    on E: Exception do
      Exit(0);
  end;
  for LArchivo in LArchivos do
    if not TExclusiones.EsExcluido(ExtractFileName(LArchivo), FExclusiones) then
      Inc(Result);
  for LCarpeta in LCarpetas do
  begin
    if Terminated then
      Exit;
    if ((GetFileAttributes(PChar(LCarpeta)) and FILE_ATTRIBUTE_REPARSE_POINT) = 0) and
      not TExclusiones.EsExcluido(ExtractFileName(LCarpeta), FExclusiones) then
      Result := Result + Contar(LCarpeta);
  end;
end;

procedure TContadorArchivos.Execute;
var
  LTotal: Integer;
begin
  try
    LTotal := Contar(FRaiz);
    // Un conteo cortado a mitad no es un total: solo se publica si nadie lo ha parado.
    if not Terminated then
      FAlTerminar(LTotal);
  except
    // El conteo es solo informativo: si falla, el progreso sigue sin total.
  end;
end;

constructor TMotorParcelas.Create(AConexion: TFDConnection);
begin
  inherited Create;
  FConexion := AConexion;
  FPrevios := TDictionary<string, TArchivoPrevio>.Create;
  FErrores := TList<string>.Create;
end;

destructor TMotorParcelas.Destroy;
begin
  PararConteo;
  FErrores.Free;
  FPrevios.Free;
  inherited;
end;

class function TMotorParcelas.FirmaDeEntradas(const AEntradas: TArray<string>): string;
var
  LOrdenadas: TArray<string>;
begin
  if Length(AEntradas) = 0 then
    Exit('');
  LOrdenadas := Copy(AEntradas);
  TArray.Sort<string>(LOrdenadas);
  Result := THashSHA2.GetHashString(string.Join(#10, LOrdenadas));
end;

procedure TMotorParcelas.CargarPrevios;
var
  TamanoPagina: Integer;
  LConsulta: TFDQuery;
  LPrevio: TArchivoPrevio;
  LUltimoId: Int64;
  LEnPagina: Integer;
begin
  FPrevios.Clear;
  LUltimoId := 0;
  TamanoPagina := PaginaPrevios;
  // Por páginas de id: el cerrojo se suelta entre una y otra (la web y otros trabajos no esperan a que se lean
  // millones de filas) y el progreso puede decir cuántas se llevan.
  repeat
    LEnPagina := 0;
    TFabricaConexiones.Bloquear;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := FConexion;
        // El tamaño va como texto (además de la regla de 64 bits de TFabricaConexiones): leído en 32 bits, un archivo de
        // más de 2 GB no coincidía nunca con el del disco y se volvía a leer entero para el hash en cada indexación.
        LConsulta.Open('SELECT id, carpeta, nombre, CAST(tamano AS TEXT) AS tamano, fecha_modificacion, hash FROM parcelas_archivos ' +
          'WHERE trabajo_id = ? AND id > ? ORDER BY id LIMIT ' + IntToStr(TamanoPagina), [FTrabajo.Id, LUltimoId]);
        while not LConsulta.Eof do
        begin
          LUltimoId := LConsulta.FieldByName('id').AsLargeInt;
          LPrevio.Tamano := StrToInt64Def(LConsulta.FieldByName('tamano').AsString, -1);
          LPrevio.Fecha := LConsulta.FieldByName('fecha_modificacion').AsString;
          LPrevio.Hash := LConsulta.FieldByName('hash').AsString;
          FPrevios.AddOrSetValue(LowerCase(LConsulta.FieldByName('carpeta').AsString + '\' +
            LConsulta.FieldByName('nombre').AsString), LPrevio);
          Inc(LEnPagina);
          LConsulta.Next;
        end;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.Desbloquear;
    end;
    Reportar(TrF('Leyendo el estado anterior: %d archivos', [Int64(FPrevios.Count)]));
  until (LEnPagina < TamanoPagina) or not PuedeContinuar;
end;

procedure TMotorParcelas.IniciarConteo;
begin
  TInterlocked.Exchange(FTotalContado, -1);
  FContador := TContadorArchivos.Create(FTrabajo.RutaRaiz, FTrabajo.Exclusiones,
    procedure(ATotal: Integer)
    begin
      TInterlocked.Exchange(FTotalContado, ATotal);
    end);
  FContador.Start;
end;

procedure TMotorParcelas.PararConteo;
begin
  if FContador = nil then
    Exit;
  FContador.Terminate;
  FContador.WaitFor;
  FreeAndNil(FContador);
end;

function TMotorParcelas.TotalParaProgreso: Integer;
begin
  Result := TInterlocked.Add(FTotalContado, 0);
  if Result >= 0 then
    Exit;
  // Sin conteo todavía: el de la pasada anterior mientras no se haya superado; si se supera o no hay, no se sabe.
  if (FEstimado > 0) and (FVistos <= FEstimado) then
    Result := FEstimado
  else
    Result := 0;
end;

function TMotorParcelas.PuedeContinuar: Boolean;
begin
  if Assigned(FContinuar) then
    Result := FContinuar()
  else
    Result := True;
end;

function TMotorParcelas.HashDe(const ARuta: string; ATamano: Int64; const AFecha: string): string;
var
  LPrevio: TArchivoPrevio;
begin
  if FPrevios.TryGetValue(LowerCase(ARuta), LPrevio) and (LPrevio.Tamano = ATamano) and (LPrevio.Fecha = AFecha) then
  begin
    Inc(FEstadisticas.HashesReutilizados);
    Exit(LPrevio.Hash);
  end;
  Inc(FEstadisticas.HashesCalculados);
  Result := THashSHA2.GetHashStringFromFile(ARuta);
end;

function TMotorParcelas.Recorrer(const ARuta: string; out AFirma: string; out ATamano: Int64;
  out AArchivos: Integer): Boolean;
var
  LArchivos, LCarpetas: TArray<string>;
  LArchivo, LCarpeta, LFirmaSub: string;
  LEntradas: TList<string>;
  LFilas: TList<TArchivoParcela>;
  LFila: TArchivoParcela;
  LTamanoSub: Int64;
  LArchivosSub: Integer;
begin
  AFirma := '';
  ATamano := 0;
  AArchivos := 0;
  Result := False;
  if not PuedeContinuar then
    Exit;

  LEntradas := TList<string>.Create;
  LFilas := TList<TArchivoParcela>.Create;
  try
    try
      LArchivos := TDirectory.GetFiles(ARuta);
      LCarpetas := TDirectory.GetDirectories(ARuta);
    except
      on E: Exception do
      begin
        // Una carpeta sin permiso de lectura no se guarda; su firma queda vacía en la carpeta de arriba.
        FErrores.Add(ARuta + ': ' + E.Message);
        TErrores.Registrar('parcelas', FTrabajo.Id, ARuta, E.Message);
        Exit(True);
      end;
    end;

    for LArchivo in LArchivos do
    begin
      if TExclusiones.EsExcluido(ExtractFileName(LArchivo), FTrabajo.Exclusiones) then
        Continue;
      Avanzar(LArchivo);
      try
        LFila.Nombre := ExtractFileName(LArchivo);
        LFila.Tamano := TFile.GetSize(LArchivo);
        LFila.Fecha := FormatDateTime('yyyy-mm-dd hh:nn:ss', TFile.GetLastWriteTime(LArchivo));
        LFila.Hash := HashDe(LArchivo, LFila.Tamano, LFila.Fecha);
      except
        on E: Exception do
        begin
          FErrores.Add(LArchivo + ': ' + E.Message);
          TErrores.Registrar('parcelas', FTrabajo.Id, LArchivo, E.Message);
          Continue;
        end;
      end;
      LFilas.Add(LFila);
      LEntradas.Add('f|' + LowerCase(LFila.Nombre) + '|' + IntToStr(LFila.Tamano) + '|' + LFila.Hash);
      ATamano := ATamano + LFila.Tamano;
      Inc(AArchivos);
      Inc(FEstadisticas.Archivos);
    end;
    // Las carpetas de este nivel ya están guardadas: el progreso de archivos se publica en Avanzar.

    for LCarpeta in LCarpetas do
    begin
      if not PuedeContinuar then
        Exit;
      // Un punto de reanclaje (enlace o unión) puede llevar a un bucle: no se sigue.
      if (GetFileAttributes(PChar(LCarpeta)) and FILE_ATTRIBUTE_REPARSE_POINT) <> 0 then
        Continue;
      if TExclusiones.EsExcluido(ExtractFileName(LCarpeta), FTrabajo.Exclusiones) then
        Continue;
      if not Recorrer(LCarpeta, LFirmaSub, LTamanoSub, LArchivosSub) then
        Exit;
      LEntradas.Add('d|' + LowerCase(ExtractFileName(LCarpeta)) + '|' + LFirmaSub);
      ATamano := ATamano + LTamanoSub;
      AArchivos := AArchivos + LArchivosSub;
    end;

    AFirma := FirmaDeEntradas(LEntradas.ToArray);
    GuardarCarpeta(ARuta, AFirma, AArchivos, ATamano, LFilas.ToArray);
    Inc(FEstadisticas.Carpetas);
    Result := True;
  finally
    LFilas.Free;
    LEntradas.Free;
  end;
end;

procedure TMotorParcelas.GuardarCarpeta(const ARuta, AFirma: string; AArchivos: Integer; ATamano: Int64;
  const AFilas: TArray<TArchivoParcela>);
var
  LFila: TArchivoParcela;
  LRepetidos: TArray<string>;
  LRepetido: string;
begin
  LRepetidos := nil;
  // Cada carpeta va en su transacción: la base queda consistente si el proceso se para a mitad.
  TFabricaConexiones.Bloquear;
  try
    FConexion.StartTransaction;
    try
      FConexion.ExecSQL('DELETE FROM parcelas_archivos WHERE trabajo_id = ? AND carpeta = ?', [FTrabajo.Id, ARuta]);
      // INSERT OR IGNORE: dos nombres distintos en disco (por ejemplo con caracteres UTF-16 inválidos) pueden
      // quedar iguales al guardarse como UTF-8. Si chocan, se anota el archivo y el índice sigue en vez de abortar.
      for LFila in AFilas do
        if FConexion.ExecSQL('INSERT OR IGNORE INTO parcelas_archivos (trabajo_id, carpeta, nombre, tamano, ' +
          'fecha_modificacion, hash, corrida) VALUES (?, ?, ?, ?, ?, ?, ?)',
          [FTrabajo.Id, ARuta, LFila.Nombre, LFila.Tamano, LFila.Fecha, LFila.Hash, FCorrida]) = 0 then
          LRepetidos := LRepetidos + [ARuta + '\' + LFila.Nombre];
      FConexion.ExecSQL('INSERT OR REPLACE INTO parcelas_carpetas (trabajo_id, ruta, firma, archivos, tamano, corrida) ' +
        'VALUES (?, ?, ?, ?, ?, ?)', [FTrabajo.Id, ARuta, AFirma, AArchivos, ATamano, FCorrida]);
      FConexion.Commit;
    except
      on E: Exception do
      begin
        FConexion.Rollback;
        // El error sube hasta el trabajo: sin la carpeta, el panel solo diría «UNIQUE constraint failed» o parecido.
        E.Message := TrF('Carpeta %s: %s', [ARuta, E.Message]);
        raise;
      end;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
  // Fuera del cerrojo y de la transacción: Registrar escribe por su cuenta.
  for LRepetido in LRepetidos do
  begin
    FErrores.Add(TrF('%s: el nombre coincide con otro de la carpeta al guardarlo (¿caracteres inválidos?)', [LRepetido]));
    TErrores.Registrar('parcelas', FTrabajo.Id, LRepetido, 'Nombre repetido al guardarlo en la base; no se indexó');
  end;
end;

procedure TMotorParcelas.Avanzar(const AElemento: string);
begin
  Inc(FVistos);
  if GetTickCount - FUltimoReporte >= 250 then
    Reportar(AElemento);
end;

procedure TMotorParcelas.Reportar(const AElemento: string);
begin
  FUltimoReporte := GetTickCount;
  FTotalArchivos := TotalParaProgreso;
  TFasesTrabajo.Progreso(FConexion, FTrabajo.Id, TFasesTrabajo.Indexado, AElemento, FVistos, FTotalArchivos);
  TFabricaConexiones.Bloquear;
  try
    FConexion.ExecSQL('UPDATE trabajos SET archivos_procesados = ?, archivos_totales = ? WHERE id = ?',
      [FVistos, FTotalArchivos, FTrabajo.Id]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

function TMotorParcelas.CorridaObsoleta(const ATabla: string): string;
var
  LOperador: string;
  LConsulta: TFDQuery;
begin
  Result := '';
  // Dos búsquedas por rango sobre el índice (trabajo_id, corrida): una por debajo y otra por encima de la actual.
  // Un «<>» no usaría el índice. Los nombres de tabla y los operadores son literales del código, no del cliente.
  for LOperador in ['<', '>'] do
  begin
    TFabricaConexiones.Bloquear;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := FConexion;
        LConsulta.Open('SELECT corrida FROM ' + ATabla + ' WHERE trabajo_id = ? AND corrida ' + LOperador +
          ' ? LIMIT 1', [FTrabajo.Id, FCorrida]);
        if not LConsulta.Eof then
          Result := LConsulta.Fields[0].AsString;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.Desbloquear;
    end;
    if Result <> '' then
      Exit;
  end;
end;

procedure TMotorParcelas.BorrarObsoletas(const ATabla, ADescripcion: string; var ABorradas: Int64);
var
  LCorrida: string;
  LLote: Integer;
begin
  while PuedeContinuar do
  begin
    LCorrida := CorridaObsoleta(ATabla);
    if LCorrida = '' then
      Exit;
    TFabricaConexiones.Bloquear;
    try
      FConexion.StartTransaction;
      try
        LLote := FConexion.ExecSQL('DELETE FROM ' + ATabla + ' WHERE rowid IN (SELECT rowid FROM ' + ATabla +
          ' WHERE trabajo_id = ? AND corrida = ? LIMIT ' + IntToStr(LoteLimpieza) + ')', [FTrabajo.Id, LCorrida]);
        FConexion.Commit;
      except
        on E: Exception do
        begin
          FConexion.Rollback;
          E.Message := TrF('Limpiando %s (corrida %s): %s', [ATabla, LCorrida, E.Message]);
          raise;
        end;
      end;
    finally
      TFabricaConexiones.Desbloquear;
    end;
    Inc(ABorradas, LLote);
    // El cerrojo ya está suelto: la web y otros trabajos pueden entrar antes del siguiente lote.
    if ADescripcion = 'archivos' then
      Reportar(TrF('Limpiando los archivos que ya no existen: %d filas borradas', [ABorradas]))
    else
      Reportar(TrF('Limpiando las carpetas que ya no existen: %d filas borradas', [ABorradas]));
    if LLote = 0 then
      Exit; // No debería pasar (había una corrida obsoleta), pero así nunca se queda en un bucle.
  end;
end;

procedure TMotorParcelas.Limpiar;
var
  LBorradas: Int64;
begin
  LBorradas := 0;
  BorrarObsoletas('parcelas_archivos', 'archivos', LBorradas);
  BorrarObsoletas('parcelas_carpetas', 'carpetas', LBorradas);
end;

function TMotorParcelas.Indexar(const ATrabajo: TTrabajo; AContinuar: TFunc<Boolean>): TEstadisticasParcelas;
var
  LFirma: string;
  LTamano: Int64;
  LArchivos: Integer;
  LCompleto: Boolean;
  LTarea: ITarea;
begin
  LTarea := TPerfil.Tarea('indexar.parcelas', ATrabajo.Id);
  FTrabajo := ATrabajo;
  FContinuar := AContinuar;
  FCorrida := TGUID.NewGuid.ToString;
  FEstadisticas := Default(TEstadisticasParcelas);
  FErrores.Clear;
  FVistos := 0;
  FUltimoReporte := 0;
  FEstimado := 0;
  FTotalArchivos := 0;
  FTotalContado := -1;
  Reportar(Tr('Leyendo el estado anterior...'));
  // El conteo va en un hilo aparte: el recorrido empieza sin esperarlo y el total aparece cuando está.
  IniciarConteo;
  try
    CargarPrevios;
    FEstimado := Integer(FPrevios.Count);
    Reportar('');
    LCompleto := Recorrer(ATrabajo.RutaRaiz, LFirma, LTamano, LArchivos);
  finally
    PararConteo;
  end;
  // Recorrido completo: lo visto es el total real, haya llegado o no el conteo.
  if LCompleto then
    TInterlocked.Exchange(FTotalContado, FVistos);
  // Si el recorrido se paró a mitad, las filas viejas que faltan no son borrados: se conservan.
  if LCompleto then
    Limpiar;
  FEstadisticas.Errores := FErrores.ToArray;
  Reportar(TrF('%d hashes calculados, %d reutilizados, %d con error', [FEstadisticas.HashesCalculados,
    FEstadisticas.HashesReutilizados, Length(FEstadisticas.Errores)]));
  Result := FEstadisticas;
end;

initialization
  TMotorParcelas.PaginaPrevios := 20000;
  TMotorParcelas.LoteLimpieza := 5000;

end.
