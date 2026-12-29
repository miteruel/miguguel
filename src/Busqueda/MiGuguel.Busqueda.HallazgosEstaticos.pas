// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.HallazgosEstaticos;

// Productor estático del índice de hallazgos: recorre las unidades .pas de un trabajo y anota lo que los detectores sin IA
// ven en ellas (excepciones silenciadas, bloques de código comentado, llamadas con otro número de argumentos que la firma y
// cláusulas uses cuya unidad no se usa).
// No llama a ningún modelo ni a la red, y es barato: se puede lanzar al reindexar. Lo que anota son pistas, con su confianza
// (la de aridad es baja: tiene un historial de falsos positivos).

interface

uses
  System.SysUtils;

type
  /// <summary>Qué hizo una pasada.</summary>
  TResultadoEstatico = record
    Archivos: Integer;
    Hallazgos: Integer;
    /// <summary>Hallazgos estáticos vigentes antes y después de la pasada: la diferencia es lo que se arregló o apareció.</summary>
    VigentesAntes: Integer;
    VigentesDespues: Integer;
    Milisegundos: Integer;
    /// <summary>
    /// De Archivos, cuántos no hizo falta volver a analizar: mismo hash que la última vez y los mismos hallazgos de los
    /// detectores que miran todo el trabajo (aridad y uses sin usar).
    /// </summary>
    SinCambios: Integer;
    /// <summary>
    /// De Archivos, cuántos no se pudieron leer del disco (el error queda en el registro). No se guardan como analizados,
    /// así que la pasada siguiente vuelve a intentarlos.
    /// </summary>
    NoLeidos: Integer;
    /// <summary>True si la pasada se paró antes de terminar: lo que queda sin analizar sigue como estaba.</summary>
    Cancelado: Boolean;
  end;

  THallazgosEstaticos = class sealed
  public const
    /// <summary>Tope de llamadas descuadradas que se piden a aridad_llamadas de un trabajo.</summary>
    MaxAridad = 100000;
    /// <summary>Tope de cláusulas uses sin usar que se piden de un trabajo.</summary>
    MaxUsos = 100000;
    /// <summary>
    /// Marca con la que se anota cada unidad analizada. Una unidad con esta marca y el mismo hash no se vuelve a leer del
    /// disco. Súbela al cambiar o añadir un detector: así la siguiente pasada revisa todas las unidades otra vez.
    /// </summary>
    VersionDetectores = 'estatico 3';
  public
    /// <summary>
    /// Analiza las unidades .pas del trabajo (menos vendor) y deja el índice al día. Solo lee del disco las que han cambiado
    /// desde la última pasada o cuyos hallazgos de aridad o de uses sin usar son otros.
    /// </summary>
    class function Recalcular(ATrabajoId: Integer): TResultadoEstatico; static;
    /// <summary>
    /// Lee un .pas en líneas, como TFile.ReadAllLines, pero sin fallar con archivos mezclados. Si el contenido no es UTF-8
    /// válido (pasa con archivos en ANSI o con un byte suelto en otra codificación), se relee entero como ANSI. Quita la
    /// marca BOM. Los números de línea siguen siendo los del archivo.
    /// </summary>
    class function LeerLineas(const ARuta: string): TArray<string>; static;
    /// <summary>
    /// Igual que Recalcular, pero puede parar y avisar del avance. ACancelar se pregunta antes de cada unidad (nil: no para);
    /// AProgreso recibe las unidades hechas y el total antes de cada una. Si para, Cancelado queda a True y no se cierran los
    /// hallazgos de archivos que faltan: eso solo es seguro con el análisis completo.
    /// </summary>
    class function RecalcularCon(ATrabajoId: Integer; ACancelar: TFunc<Boolean>; AProgreso: TProc<Integer, Integer>): TResultadoEstatico; static;
    /// <summary>
    /// Texto de un hallazgo para enseñarlo, en el idioma actual. Los de la familia estatico se guardan en español (la
    /// pasada siguiente compara lo que calcula con lo guardado, y corre en segundo plano): aquí se reconoce su forma y
    /// se traduce con sus datos. Los de otras familias (el modelo, un SARIF) salen tal cual.
    /// </summary>
    class function TextoParaMostrar(const AFamilia, ATexto: string): string; static;
  end;

  /// <summary>Qué está haciendo el análisis estático en segundo plano.</summary>
  TEstadoAnalisisEstatico = record
    /// <summary>inactivo, en_marcha, terminado, parado o error.</summary>
    Estado: string;
    TrabajoId: Integer;
    /// <summary>Unidades ya revisadas y total previsto.</summary>
    Hechas: Integer;
    Total: Integer;
    Error: string;
  end;

  /// <summary>
  /// Análisis estático en segundo plano: la página no espera a que termine (en un proyecto grande tarda), muestra el avance y
  /// puede pararse. Parar conserva lo ya guardado: las unidades analizadas quedan al día.
  /// </summary>
  THallazgosEstaticosEnSegundoPlano = class sealed
  public
    /// <summary>False si ya hay un análisis en marcha.</summary>
    class function Iniciar(ATrabajoId: Integer): Boolean; static;
    /// <summary>
    /// Lanza el análisis del trabajo o, si ya hay uno en marcha, lo deja en espera para cuando acabe. Es lo que se llama al
    /// terminar de indexar: no espera al análisis ni lo hace en el hilo del trabajo.
    /// </summary>
    class procedure Encolar(ATrabajoId: Integer); static;
    /// <summary>Pide parar el análisis en marcha y descarta los que estaban en espera.</summary>
    class procedure Parar; static;
    /// <summary>Espera a que no haya análisis en marcha, como mucho AMilisegundos. False si se acabó el plazo.</summary>
    class function Esperar(AMilisegundos: Integer): Boolean; static;
    class function EnMarcha: Boolean; static;
    class function Estado: TEstadoAnalisisEstatico; static;
  end;

implementation

uses
  System.Classes,
  System.Diagnostics,
  System.Generics.Collections,
  System.IOUtils,
  System.StrUtils,
  System.SyncObjs,
  FireDAC.Comp.Client,
  MiGuguel.Busqueda.Aridad,
  MiGuguel.Busqueda.Estilo,
  MiGuguel.Busqueda.UsesSinUsar,
  MiGuguel.Datos.Ambito,
  MiGuguel.Datos.Bloqueos,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Hallazgos,
  MiGuguel.Nucleo.Registro;

type
  TArchivoFila = record
    Ruta: string;
    Hash: string;
  end;

/// <summary>Hallazgos estáticos vigentes de un trabajo.</summary>
function ContarVigentes(ATrabajoId: Integer): Integer;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT COUNT(*) FROM hallazgos WHERE trabajo_id = ? AND vigente = 1 AND familia = ?',
        [ATrabajoId, THallazgos.FamiliaEstatico]);
      Result := LConsulta.Fields[0].AsInteger;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;

/// <summary>La línea ALinea (1 a N) del archivo, sin sangría y recortada; vacía si no existe.</summary>
function LineaDe(const ALineas: TArray<string>; ALinea: Integer): string;
begin
  if (ALinea >= 1) and (ALinea <= Length(ALineas)) then
    Result := Copy(Trim(ALineas[ALinea - 1]), 1, THallazgos.MaxCita)
  else
    Result := '';
end;

/// <summary>Si el texto en APos (desde 1) con ALen caracteres es un nombre entero: sin letra, cifra, punto ni guion bajo pegados.</summary>
function EsNombreEntero(const ALinea: string; APos, ALen: Integer): Boolean;
begin
  // Anidado a propósito: no se lee un carácter fuera del texto aunque el compilador no cortocircuite el «or».
  Result := True;
  if APos > 1 then
    if CharInSet(ALinea[APos - 1], ['a'..'z', '0'..'9', '.', '_']) then
      Result := False;
  if APos + ALen <= Length(ALinea) then
    if CharInSet(ALinea[APos + ALen], ['a'..'z', '0'..'9', '.', '_']) then
      Result := False;
end;

/// <summary>Línea (desde 1) del uses donde aparece la unidad AUnidad; 0 si no aparece. No cuentan las líneas de la cabecera unit.</summary>
function LineaDeUso(const ALineas: TArray<string>; const AUnidad: string): Integer;
var
  LIdx, LPos: Integer;
  LLinea, LBuscada: string;
begin
  Result := 0;
  LBuscada := LowerCase(AUnidad);
  for LIdx := 0 to Integer(High(ALineas)) do
  begin
    LLinea := LowerCase(ALineas[LIdx]);
    if Pos('unit ', Trim(LLinea)) = 1 then
      Continue;
    LPos := Pos(LBuscada, LLinea);
    while LPos > 0 do
    begin
      if EsNombreEntero(LLinea, LPos, Length(LBuscada)) then
        Exit(LIdx + 1);
      LPos := PosEx(LBuscada, LLinea, LPos + 1);
    end;
  end;
end;

function Nuevo(const ATipo, ASeveridad, AConfianza: string; ALinea: Integer; const ATexto, ACita: string): THallazgoNuevo;
begin
  Result.Fuente := 'estatico:' + ATipo;
  Result.Tipo := ATipo;
  Result.Severidad := ASeveridad;
  Result.Confianza := AConfianza;
  Result.Linea := ALinea;
  Result.Texto := ATexto;
  Result.Cita := ACita;
end;

var
  GCerrojoEstatico: TCriticalSection;
  GEstadoEstatico: TEstadoAnalisisEstatico;
  GCancelarEstatico: Boolean;
  /// <summary>Trabajos que esperan a que acabe el análisis en marcha, por orden de llegada.</summary>
  GPendientesEstatico: TList<Integer>;

/// <summary>
/// Analiza el trabajo ATrabajoId en el hilo de segundo plano y deja el resultado en GEstadoEstatico. Si al acabar hay otro
/// trabajo en espera y no se ha pedido parar, lo deja como el análisis en marcha, lo devuelve en ATrabajoId y responde True.
/// Las dos cosas se hacen con el cerrojo tomado, el mismo con el que Encolar mira si hay un análisis en marcha: entre un
/// trabajo y el siguiente no hay un instante en que parezca que no hay nada en marcha.
/// </summary>
function AnalizarEnSegundoPlano(var ATrabajoId: Integer): Boolean;
var
  LResultado: TResultadoEstatico;
  LError: string;
begin
  // El vigilante del cerrojo nombra al hilo por esta etiqueta si retiene la base más de la cuenta.
  TBloqueos.FijarEtiqueta('hallazgos estáticos del trabajo ' + IntToStr(ATrabajoId));
  LResultado := Default(TResultadoEstatico);
  LError := '';
  try
    LResultado := THallazgosEstaticos.RecalcularCon(ATrabajoId,
      function: Boolean
      begin
        GCerrojoEstatico.Enter;
        try
          Result := GCancelarEstatico;
        finally
          GCerrojoEstatico.Leave;
        end;
      end,
      procedure(AHechas, ATotal: Integer)
      begin
        GCerrojoEstatico.Enter;
        try
          GEstadoEstatico.Hechas := AHechas;
          GEstadoEstatico.Total := ATotal;
        finally
          GCerrojoEstatico.Leave;
        end;
      end);
  except
    on E: Exception do
      LError := E.Message;
  end;
  GCerrojoEstatico.Enter;
  try
    GEstadoEstatico.Error := LError;
    if LError <> '' then
      GEstadoEstatico.Estado := 'error'
    else if LResultado.Cancelado then
      GEstadoEstatico.Estado := 'parado'
    else
      GEstadoEstatico.Estado := 'terminado';
    GEstadoEstatico.Hechas := LResultado.Archivos;
    Result := (GPendientesEstatico.Count > 0) and not GCancelarEstatico;
    if Result then
    begin
      ATrabajoId := GPendientesEstatico[0];
      GPendientesEstatico.Delete(0);
      GEstadoEstatico := Default(TEstadoAnalisisEstatico);
      GEstadoEstatico.Estado := 'en_marcha';
      GEstadoEstatico.TrabajoId := ATrabajoId;
    end;
  finally
    GCerrojoEstatico.Leave;
  end;
end;

class function THallazgosEstaticosEnSegundoPlano.Iniciar(ATrabajoId: Integer): Boolean;
begin
  Result := False;
  GCerrojoEstatico.Enter;
  try
    if GEstadoEstatico.Estado = 'en_marcha' then
      Exit;
    GCancelarEstatico := False;
    GEstadoEstatico := Default(TEstadoAnalisisEstatico);
    GEstadoEstatico.Estado := 'en_marcha';
    GEstadoEstatico.TrabajoId := ATrabajoId;
    TThread.CreateAnonymousThread(
      procedure
      var
        LTrabajo: Integer;
      begin
        // Como la indexación: no debe competir con la web ni con el resto del equipo.
        TThread.CurrentThread.Priority := tpLower;
        LTrabajo := ATrabajoId;
        while AnalizarEnSegundoPlano(LTrabajo) do
          ;
      end).Start;
    Result := True;
  finally
    GCerrojoEstatico.Leave;
  end;
end;

class procedure THallazgosEstaticosEnSegundoPlano.Encolar(ATrabajoId: Integer);
begin
  // El cerrojo es reentrante: Iniciar lo vuelve a tomar. Con él tomado, el hilo no puede acabar entre la pregunta y el apunte.
  GCerrojoEstatico.Enter;
  try
    if not Iniciar(ATrabajoId) then
      if not GPendientesEstatico.Contains(ATrabajoId) then
        GPendientesEstatico.Add(ATrabajoId);
  finally
    GCerrojoEstatico.Leave;
  end;
end;

class procedure THallazgosEstaticosEnSegundoPlano.Parar;
begin
  GCerrojoEstatico.Enter;
  try
    GCancelarEstatico := True;
    GPendientesEstatico.Clear;
  finally
    GCerrojoEstatico.Leave;
  end;
end;

class function THallazgosEstaticosEnSegundoPlano.Esperar(AMilisegundos: Integer): Boolean;
var
  LCronometro: TStopwatch;
begin
  LCronometro := TStopwatch.StartNew;
  while EnMarcha do
  begin
    if LCronometro.ElapsedMilliseconds >= AMilisegundos then
      Exit(False);
    TThread.Sleep(50);
  end;
  Result := True;
end;

class function THallazgosEstaticosEnSegundoPlano.EnMarcha: Boolean;
begin
  GCerrojoEstatico.Enter;
  try
    Result := GEstadoEstatico.Estado = 'en_marcha';
  finally
    GCerrojoEstatico.Leave;
  end;
end;

class function THallazgosEstaticosEnSegundoPlano.Estado: TEstadoAnalisisEstatico;
begin
  GCerrojoEstatico.Enter;
  try
    Result := GEstadoEstatico;
  finally
    GCerrojoEstatico.Leave;
  end;
end;

// Los textos se guardan en español (TrClave): la pasada siguiente los compara con lo que calcula, y un cambio de idioma
// no debe parecer un cambio del código. THallazgosEstaticos.TextoParaMostrar los traduce al enseñarlos por su formato.

function FormatoAridad: string;
begin
  Result := TrClave('Llamada a %s con %d argumentos; su firma pide %d. Pista: ya hubo falsos positivos con comas ' +
    'dentro de cadenas.');
end;

function FormatoUso: string;
begin
  Result := TrClave('uses %s (%s): ningún símbolo público de esa unidad aparece en este archivo. Pista: puede servir ' +
    'igualmente por su initialization.');
end;

function FormatoBloque: string;
begin
  Result := TrClave('%d líneas de código dentro de un comentario (hasta la línea %d): ¿sobra, o es algo a medio hacer?');
end;

function TextoExcepcion: string;
begin
  Result := TrClave('except que no registra ni relanza el error: si falla, nadie se entera.');
end;

function TextoAridad(const ALlamada: TLlamadaDescuadrada): string;
begin
  Result := Format(FormatoAridad, [ALlamada.Nombre, ALlamada.Recibidos, ALlamada.Esperados]);
end;

function TextoUso(const AUso: TUsoSinUsar): string;
begin
  Result := Format(FormatoUso, [AUso.Unidad, AUso.Seccion]);
end;

class function THallazgosEstaticos.TextoParaMostrar(const AFamilia, ATexto: string): string;
begin
  if AFamilia <> THallazgos.FamiliaEstatico then
    Exit(ATexto);
  Result := TIdioma.TraducirSegunFormato(ATexto, [FormatoAridad, FormatoUso, FormatoBloque, TextoExcepcion]);
end;

// Los detectores de aridad y de uses sin usar miran todo el trabajo: una unidad que no ha cambiado puede ganar o perder uno
// de sus hallazgos porque cambió otra. Para saber si hay que volver a analizarla se compara lo que dicen ahora con lo que
// hay guardado, hallazgo a hallazgo. Estas dos funciones escriben igual un hallazgo calculado y uno guardado.

function RenglonAridad(ALinea: Integer; const ATexto: string): string;
begin
  Result := 'aridad|' + IntToStr(ALinea) + '|' + ATexto;
end;

function RenglonUso(const ATexto: string): string;
begin
  // Sin línea: la del uses sale del texto del archivo, que no se lee si no ha cambiado.
  Result := 'uses_sin_usar|' + ATexto;
end;

function NuevaListaDeRenglones: TStringList;
begin
  Result := TStringList.Create;
  Result.CaseSensitive := True;
end;

function FirmaDe(ARenglones: TStringList): string;
begin
  if ARenglones = nil then
    Exit('');
  ARenglones.Sort;
  Result := ARenglones.Text;
end;

/// <summary>Hash con que se analizó cada unidad del trabajo con los detectores de esta versión (ruta -> hash).</summary>
procedure CargarAnalizados(ATrabajoId: Integer; AAnalizados: TDictionary<string, string>);
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT ruta, hash_archivo FROM hallazgos_analisis WHERE trabajo_id = ? AND familia = ? ' +
        'AND resultado = '''' AND modelo = ?', [ATrabajoId, THallazgos.FamiliaEstatico, THallazgosEstaticos.VersionDetectores]);
      while not LConsulta.Eof do
      begin
        AAnalizados.AddOrSetValue(LConsulta.Fields[0].AsString, LConsulta.Fields[1].AsString);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;

/// <summary>
/// Hallazgos estáticos vigentes del trabajo: cuántos tiene cada unidad (ACuentas) y, de los de aridad y uses sin usar, sus
/// renglones (ARenglones), para compararlos con los que salen ahora.
/// </summary>
procedure CargarGuardados(ATrabajoId: Integer; ARenglones: TObjectDictionary<string, TStringList>;
  ACuentas: TDictionary<string, Integer>);
var
  LConsulta: TFDQuery;
  LRuta, LTipo: string;
  LCuenta: Integer;
  LDeRuta: TStringList;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT ruta, tipo, linea, texto FROM hallazgos WHERE trabajo_id = ? AND familia = ? AND vigente = 1',
        [ATrabajoId, THallazgos.FamiliaEstatico]);
      while not LConsulta.Eof do
      begin
        LRuta := LConsulta.Fields[0].AsString;
        LTipo := LConsulta.Fields[1].AsString;
        if not ACuentas.TryGetValue(LRuta, LCuenta) then
          LCuenta := 0;
        ACuentas.AddOrSetValue(LRuta, LCuenta + 1);
        if (LTipo = 'aridad') or (LTipo = 'uses_sin_usar') then
        begin
          if not ARenglones.TryGetValue(LRuta, LDeRuta) then
          begin
            LDeRuta := NuevaListaDeRenglones;
            ARenglones.Add(LRuta, LDeRuta);
          end;
          if LTipo = 'aridad' then
            LDeRuta.Add(RenglonAridad(LConsulta.Fields[2].AsInteger, LConsulta.Fields[3].AsString))
          else
            LDeRuta.Add(RenglonUso(LConsulta.Fields[3].AsString));
        end;
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;

class function THallazgosEstaticos.LeerLineas(const ARuta: string): TArray<string>;
var
  LBytes: TBytes;
  LInicio: Integer;
  LTexto: string;
  LPartes: TArray<string>;
begin
  LBytes := TFile.ReadAllBytes(ARuta);
  LInicio := 0;
  if (Length(LBytes) >= 3) and (LBytes[0] = $EF) and (LBytes[1] = $BB) and (LBytes[2] = $BF) then
    LInicio := 3;
  try
    LTexto := TEncoding.UTF8.GetString(LBytes, LInicio, Integer(Length(LBytes)) - LInicio);
  except
    on EEncodingError do
      LTexto := #$FFFD;
  end;
  // Un byte que no es UTF-8 válido sale como U+FFFD: el archivo es ANSI o está mezclado, y se relee entero como ANSI.
  if Pos(#$FFFD, LTexto) > 0 then
    LTexto := TEncoding.ANSI.GetString(LBytes, LInicio, Integer(Length(LBytes)) - LInicio);
  LTexto := LTexto.Replace(#13#10, #10).Replace(#13, #10);
  LPartes := LTexto.Split([#10]);
  // Un salto final no abre una línea nueva (igual que ReadAllLines): el archivo vacío tampoco tiene líneas.
  if (Length(LPartes) > 0) and (LPartes[High(LPartes)] = '') then
    SetLength(LPartes, Length(LPartes) - 1);
  Result := LPartes;
end;

class function THallazgosEstaticos.Recalcular(ATrabajoId: Integer): TResultadoEstatico;
begin
  Result := RecalcularCon(ATrabajoId, nil, nil);
end;

class function THallazgosEstaticos.RecalcularCon(ATrabajoId: Integer; ACancelar: TFunc<Boolean>;
  AProgreso: TProc<Integer, Integer>): TResultadoEstatico;
var
  LCronometro: TStopwatch;
  LConsulta: TFDQuery;
  LArchivos: TList<TArchivoFila>;
  LArchivo: TArchivoFila;
  LAridad: TArray<TLlamadaDescuadrada>;
  LLlamada: TLlamadaDescuadrada;
  LPorRuta: TObjectDictionary<string, TList<TLlamadaDescuadrada>>;
  LDeArchivo: TList<TLlamadaDescuadrada>;
  LLineas: TArray<string>;
  LNuevos: TList<THallazgoNuevo>;
  LBloque: TBloqueComentado;
  LLinea, LCuenta: Integer;
  LUsos: TArray<TUsoSinUsar>;
  LUso: TUsoSinUsar;
  LUsosPorRuta: TObjectDictionary<string, TList<TUsoSinUsar>>;
  LUsosDeArchivo: TList<TUsoSinUsar>;
  LAnalizados: TDictionary<string, string>;
  LGuardados: TObjectDictionary<string, TStringList>;
  LCuentas: TDictionary<string, Integer>;
  LAhora, LDeRuta: TStringList;
  LHashAnterior: string;
  LIgual: Boolean;
begin
  Result := Default(TResultadoEstatico);
  Result.VigentesAntes := ContarVigentes(ATrabajoId);
  LCronometro := TStopwatch.StartNew;
  LArchivos := TList<TArchivoFila>.Create;
  LPorRuta := TObjectDictionary<string, TList<TLlamadaDescuadrada>>.Create([doOwnsValues]);
  LUsosPorRuta := TObjectDictionary<string, TList<TUsoSinUsar>>.Create([doOwnsValues]);
  LAnalizados := TDictionary<string, string>.Create;
  LGuardados := TObjectDictionary<string, TStringList>.Create([doOwnsValues]);
  LCuentas := TDictionary<string, Integer>.Create;
  LNuevos := TList<THallazgoNuevo>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT ruta, COALESCE(hash, '''') FROM archivos WHERE trabajo_id = ? AND LOWER(extension) = ''pas''' +
        TAmbito.SqlSinVendor('') + ' ORDER BY ruta', [ATrabajoId]);
      while not LConsulta.Eof do
      begin
        LArchivo.Ruta := LConsulta.Fields[0].AsString;
        LArchivo.Hash := LConsulta.Fields[1].AsString;
        LArchivos.Add(LArchivo);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    CargarAnalizados(ATrabajoId, LAnalizados);
    CargarGuardados(ATrabajoId, LGuardados, LCuentas);

    // Aridad mira todo el trabajo a la vez (una firma cambiada en un archivo descuadra llamadas en otros): se pide una vez.
    LAridad := TAridad.Descuadradas(ATrabajoId, MaxAridad);
    for LLlamada in LAridad do
    begin
      if not LPorRuta.TryGetValue(LLlamada.Ruta, LDeArchivo) then
      begin
        LDeArchivo := TList<TLlamadaDescuadrada>.Create;
        LPorRuta.Add(LLlamada.Ruta, LDeArchivo);
      end;
      LDeArchivo.Add(LLlamada);
    end;

    // Cláusulas uses cuya unidad no se usa: se piden una vez para todo el trabajo y se reparten por archivo.
    LUsos := TUsesSinUsar.Revisar(ATrabajoId, False, MaxUsos, ACancelar);
    for LUso in LUsos do
    begin
      if not LUsosPorRuta.TryGetValue(LUso.Ruta, LUsosDeArchivo) then
      begin
        LUsosDeArchivo := TList<TUsoSinUsar>.Create;
        LUsosPorRuta.Add(LUso.Ruta, LUsosDeArchivo);
      end;
      LUsosDeArchivo.Add(LUso);
    end;

    for LArchivo in LArchivos do
    begin
      if Assigned(ACancelar) and ACancelar() then
      begin
        Result.Cancelado := True;
        Break;
      end;
      if Assigned(AProgreso) then
        AProgreso(Result.Archivos, Integer(LArchivos.Count));
      if not LPorRuta.TryGetValue(LArchivo.Ruta, LDeArchivo) then
        LDeArchivo := nil;
      if not LUsosPorRuta.TryGetValue(LArchivo.Ruta, LUsosDeArchivo) then
        LUsosDeArchivo := nil;

      // Mismo contenido que la última vez y los mismos hallazgos de aridad y de uses: no hay nada que leer ni que escribir.
      if (LArchivo.Hash <> '') and LAnalizados.TryGetValue(LArchivo.Ruta, LHashAnterior) and
        (LHashAnterior = LArchivo.Hash) then
      begin
        LAhora := NuevaListaDeRenglones;
        try
          if LDeArchivo <> nil then
            for LLlamada in LDeArchivo do
              LAhora.Add(RenglonAridad(LLlamada.Linea, TextoAridad(LLlamada)));
          if LUsosDeArchivo <> nil then
            for LUso in LUsosDeArchivo do
              LAhora.Add(RenglonUso(TextoUso(LUso)));
          if not LGuardados.TryGetValue(LArchivo.Ruta, LDeRuta) then
            LDeRuta := nil;
          LIgual := FirmaDe(LAhora) = FirmaDe(LDeRuta);
        finally
          LAhora.Free;
        end;
        if LIgual then
        begin
          Inc(Result.Archivos);
          Inc(Result.SinCambios);
          if LCuentas.TryGetValue(LArchivo.Ruta, LCuenta) then
            Inc(Result.Hallazgos, LCuenta);
          Continue;
        end;
      end;

      if not TFile.Exists(LArchivo.Ruta) then
        Continue;
      try
        LLineas := LeerLineas(LArchivo.Ruta);
      except
        on E: Exception do
        begin
          // Antes se saltaba en silencio. Ahora queda en el registro y en el resultado, y no se marca como analizado.
          Inc(Result.NoLeidos);
          TRegistro.Aviso('hallazgos estáticos: no se pudo leer «' + LArchivo.Ruta + '»: ' + E.ClassName + ': ' + E.Message);
          Continue;
        end;
      end;
      LNuevos.Clear;
      for LLinea in TEstilo.ExceptVacios(LLineas) do
        LNuevos.Add(Nuevo('excepcion_vacia', THallazgos.SeveridadAviso, 'media', LLinea,
          TextoExcepcion, LineaDe(LLineas, LLinea)));
      for LBloque in TEstilo.BloquesComentados(LLineas) do
        LNuevos.Add(Nuevo('bloque_comentado', THallazgos.SeveridadInfo, 'alta', LBloque.Inicio,
          Format(FormatoBloque, [LBloque.LineasCodigo, LBloque.Fin]), LineaDe(LLineas, LBloque.Inicio)));
      if LDeArchivo <> nil then
        for LLlamada in LDeArchivo do
          LNuevos.Add(Nuevo('aridad', THallazgos.SeveridadAviso, 'baja', LLlamada.Linea, TextoAridad(LLlamada),
            LineaDe(LLineas, LLlamada.Linea)));
      if LUsosDeArchivo <> nil then
        for LUso in LUsosDeArchivo do
          LNuevos.Add(Nuevo('uses_sin_usar', THallazgos.SeveridadInfo, 'media', LineaDeUso(LLineas, LUso.Unidad),
            TextoUso(LUso), LineaDe(LLineas, LineaDeUso(LLineas, LUso.Unidad))));
      THallazgos.GuardarAnalisis(ATrabajoId, LArchivo.Ruta, THallazgos.FamiliaEstatico, LArchivo.Hash, VersionDetectores, '',
        LNuevos.ToArray);
      Inc(Result.Archivos);
      Inc(Result.Hallazgos, LNuevos.Count);
    end;
    if not Result.Cancelado then
      THallazgos.CerrarDeArchivosQueFaltan(ATrabajoId);

    Result.VigentesDespues := ContarVigentes(ATrabajoId);
    Result.Milisegundos := Integer(LCronometro.ElapsedMilliseconds);
  finally
    LConsulta.Free;
    LNuevos.Free;
    LCuentas.Free;
    LGuardados.Free;
    LAnalizados.Free;
    LUsosPorRuta.Free;
    LPorRuta.Free;
    LArchivos.Free;
  end;
end;

initialization
  GCerrojoEstatico := TCriticalSection.Create;
  GPendientesEstatico := TList<Integer>.Create;
finalization
  // Al cerrar la aplicación se pide parar y se espera un poco al hilo antes de liberar el cerrojo que usa.
  THallazgosEstaticosEnSegundoPlano.Parar;
  THallazgosEstaticosEnSegundoPlano.Esperar(10000);
  GPendientesEstatico.Free;
  GCerrojoEstatico.Free;

end.
