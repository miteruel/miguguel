// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.CopiaAislada;

// copia_aislada: un MiGuguel de pruebas, en su propia carpeta, con su puerto y su base de datos, para probar en vivo sin
// tocar el servidor del usuario. Solo puede vivir dentro de datos\copias-prueba\<nombre>, usar un puerto del rango de
// pruebas (8100 a 8199) y tener su base dentro de su carpeta. El proceso se lanza en un job object: parar el job mata el
// árbol entero. El servidor de pruebas lee la entrada estándar: se mantiene viva con un «ping -t» que no escribe nada.

interface

uses
  System.SysUtils,
  Winapi.Windows;

type
  /// <summary>Una copia que este proceso ha creado o arrancado.</summary>
  TCopiaAislada = record
    Nombre: string;
    Carpeta: string;
    Puerto: Integer;
    Job: THandle;
    Proceso: THandle;
    Arranque: TDateTime;
    Activa: Boolean;
  end;

  TCopiasAisladas = class sealed
  public const
    PuertoMinimo = 8100;
    PuertoMaximo = 8199;
    CarpetaCopias = 'copias-prueba';
  public
    /// <summary>Solo letras minúsculas, cifras y guion, de 1 a 30 caracteres: el nombre se usa en una ruta.</summary>
    class function NombreValido(const ANombre: string): Boolean; static;
    /// <summary>
    /// Crea la copia: carpeta, ejecutable, DLL, plantillas y un .ini con puerto y base propios. No la arranca. Falla si ya
    /// existe la carpeta o si no hay puerto libre en el rango de pruebas.
    /// </summary>
    class function Crear(const ARutaBase, ANombre: string; out APuerto: Integer; out AMotivo: string): Boolean; static;
    /// <summary>Arranca una copia creada con Crear. No arranca dos veces la misma.</summary>
    class function Arrancar(const ARutaBase, ANombre: string; out AMotivo: string): Boolean; static;
    /// <summary>Para una copia arrancada por este proceso: mata su árbol de procesos.</summary>
    class function Parar(const ANombre: string; out AMotivo: string): Boolean; static;
    /// <summary>Estado de una copia: si su proceso sigue vivo y si responde en su puerto.</summary>
    class function Estado(const ANombre: string): string; static;
    /// <summary>Las copias que este proceso conoce, con su estado.</summary>
    class function Listar: TArray<TCopiaAislada>; static;
    /// <summary>Para todas las copias arrancadas. Se llama al cerrar el programa.</summary>
    class procedure PararTodas; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.Generics.Collections,
  System.IOUtils,
  System.Net.HttpClient,
  System.StrUtils,
  System.SyncObjs,
  MiGuguel.Nucleo.Comprobaciones;

var
  GCopias: TList<TCopiaAislada>;
  GCerrojo: TCriticalSection;

const
  /// <summary>Tiempo máximo para que una copia responda en /estado.</summary>
  TimeoutSeg = 5;

function Buscar(const ANombre: string; out ACopia: TCopiaAislada; out AIndice: Integer): Boolean;
var
  I: Integer;
begin
  Result := False;
  AIndice := -1;
  for I := 0 to Integer(GCopias.Count) - 1 do
    if SameText(GCopias[I].Nombre, ANombre) then
    begin
      ACopia := GCopias[I];
      AIndice := I;
      Exit(True);
    end;
end;

function PuertoLibre(out APuerto: Integer): Boolean;
var
  LCandidato: Integer;
  LUsado: Boolean;
  I: Integer;
begin
  Result := False;
  for LCandidato := TCopiasAisladas.PuertoMinimo to TCopiasAisladas.PuertoMaximo do
  begin
    LUsado := False;
    for I := 0 to Integer(GCopias.Count) - 1 do
      if GCopias[I].Puerto = LCandidato then
        LUsado := True;
    if not LUsado then
    begin
      APuerto := LCandidato;
      Exit(True);
    end;
  end;
end;

function EscribirIni(const ACarpeta: string; APuerto: Integer): string;
begin
  Result :=
    '[General]' + sLineBreak +
    'Puerto=' + IntToStr(APuerto) + sLineBreak +
    'GuguPuerto=0' + sLineBreak +
    'Bandeja=0' + sLineBreak +
    'RutaBaseDatos=' + TPath.Combine(TPath.Combine(ACarpeta, 'datos'), 'copia.db') + sLineBreak +
    'SemanticaActiva=0' + sLineBreak +
    'BuzonTokens=0' + sLineBreak +
    'ComprobacionTrabajos=' + sLineBreak +
    // Los proyectos de TuGuguel, dentro de la copia: sin esto iban a E:\proyectos-tuguguel, fuera de ella.
    'TuGuguelCarpeta=' + TPath.Combine(ACarpeta, 'tuguguel') + sLineBreak;
end;

class function TCopiasAisladas.NombreValido(const ANombre: string): Boolean;
var
  LCaracter: Char;
begin
  Result := (Length(ANombre) >= 1) and (Length(ANombre) <= 30);
  if not Result then
    Exit;
  for LCaracter in ANombre do
    if not CharInSet(LCaracter, ['a'..'z', '0'..'9', '-']) then
      Exit(False);
end;

class function TCopiasAisladas.Crear(const ARutaBase, ANombre: string; out APuerto: Integer; out AMotivo: string): Boolean;
var
  LCarpeta, LDatos, LOrigen: string;
  LCopia: TCopiaAislada;
  LIndice: Integer;
  LCarpetaRelativa: string;
begin
  Result := False;
  APuerto := 0;
  AMotivo := '';
  if not NombreValido(ANombre) then
  begin
    AMotivo := Tr('El nombre solo puede tener letras minúsculas, cifras y guion (1 a 30 caracteres).');
    Exit;
  end;
  if not TFile.Exists(TPath.Combine(ARutaBase, 'MiGuguel.exe')) then
  begin
    AMotivo := Tr('No hay MiGuguel.exe en la carpeta del programa: compílalo antes.');
    Exit;
  end;
  if not TFile.Exists(TPath.Combine(ARutaBase, 'sqlite3.dll')) then
  begin
    AMotivo := Tr('Falta sqlite3.dll junto al programa: sin ella la copia no arranca.');
    Exit;
  end;
  LCarpetaRelativa := TPath.Combine(CarpetaCopias, ANombre);
  LCarpeta := TPath.GetFullPath(TPath.Combine(ARutaBase, TPath.Combine('datos', LCarpetaRelativa)));
  // La carpeta tiene que quedar dentro de datos\copias-prueba: nunca en otro sitio, aunque el nombre pase la validación.
  if not StartsText(TPath.GetFullPath(TPath.Combine(ARutaBase, TPath.Combine('datos', CarpetaCopias))) + PathDelim, LCarpeta) then
  begin
    AMotivo := Tr('La carpeta de la copia saldría de datos\copias-prueba: no se crea.');
    Exit;
  end;
  if TDirectory.Exists(LCarpeta) then
  begin
    AMotivo := TrF('Ya existe la carpeta de la copia «%s». Usa otro nombre.', [ANombre]);
    Exit;
  end;

  GCerrojo.Enter;
  try
    if Buscar(ANombre, LCopia, LIndice) then
    begin
      AMotivo := TrF('Ya hay una copia llamada «%s» en este proceso.', [ANombre]);
      Exit;
    end;
    if not PuertoLibre(APuerto) then
    begin
      AMotivo := TrF('No quedan puertos libres en el rango de pruebas (%d-%d).', [PuertoMinimo, PuertoMaximo]);
      Exit;
    end;
    TDirectory.CreateDirectory(LCarpeta);
    LDatos := TPath.Combine(LCarpeta, 'datos');
    TDirectory.CreateDirectory(LDatos);
    TFile.Copy(TPath.Combine(ARutaBase, 'MiGuguel.exe'), TPath.Combine(LCarpeta, 'MiGuguel.exe'), True);
    TFile.Copy(TPath.Combine(ARutaBase, 'sqlite3.dll'), TPath.Combine(LCarpeta, 'sqlite3.dll'), True);
    LOrigen := TPath.Combine(ARutaBase, 'vec0.dll');
    if TFile.Exists(LOrigen) then
      TFile.Copy(LOrigen, TPath.Combine(LCarpeta, 'vec0.dll'), True);
    for LOrigen in ['plantillas', 'estaticos', 'consultas'] do
      if TDirectory.Exists(TPath.Combine(ARutaBase, LOrigen)) then
        TDirectory.Copy(TPath.Combine(ARutaBase, LOrigen), TPath.Combine(LCarpeta, LOrigen));
    TFile.WriteAllText(TPath.Combine(LCarpeta, 'MiGuguel.ini'), EscribirIni(LCarpeta, APuerto), TEncoding.UTF8);

    LCopia := Default(TCopiaAislada);
    LCopia.Nombre := ANombre;
    LCopia.Carpeta := LCarpeta;
    LCopia.Puerto := APuerto;
    GCopias.Add(LCopia);
  finally
    GCerrojo.Leave;
  end;
  Result := True;
end;

class function TCopiasAisladas.Arrancar(const ARutaBase, ANombre: string; out AMotivo: string): Boolean;
var
  LCopia: TCopiaAislada;
  LIndice: Integer;
  LLinea, LLog: string;
  LProceso, LJob: THandle;
begin
  Result := False;
  AMotivo := '';
  GCerrojo.Enter;
  try
    if not Buscar(ANombre, LCopia, LIndice) then
    begin
      AMotivo := TrF('No hay una copia llamada «%s». Créala primero.', [ANombre]);
      Exit;
    end;
    if LCopia.Activa then
    begin
      AMotivo := TrF('La copia «%s» ya está arrancada.', [ANombre]);
      Exit;
    end;
    // ping -t no escribe nada: mantiene abierta la entrada del servidor, que se cierra si la ve terminar.
    LLinea := 'cmd.exe /c ping -t 127.0.0.1 > NUL | "' + TPath.Combine(LCopia.Carpeta, 'MiGuguel.exe') + '"';
    LLog := TPath.Combine(LCopia.Carpeta, 'salida.log');
    if not LanzarProceso(LLinea, LCopia.Carpeta, LLog, LProceso, LJob, AMotivo) then
      Exit;
    LCopia.Proceso := LProceso;
    LCopia.Job := LJob;
    LCopia.Arranque := Now;
    LCopia.Activa := True;
    GCopias[LIndice] := LCopia;
  finally
    GCerrojo.Leave;
  end;
  Result := True;
end;

class function TCopiasAisladas.Parar(const ANombre: string; out AMotivo: string): Boolean;
var
  LCopia: TCopiaAislada;
  LIndice: Integer;
begin
  Result := False;
  AMotivo := '';
  GCerrojo.Enter;
  try
    if not Buscar(ANombre, LCopia, LIndice) then
    begin
      AMotivo := TrF('No hay una copia llamada «%s».', [ANombre]);
      Exit;
    end;
    if not LCopia.Activa then
    begin
      AMotivo := TrF('La copia «%s» no está arrancada.', [ANombre]);
      Exit;
    end;
    // Cerrar el job mata todo su árbol (ver LanzarProceso).
    CloseHandle(LCopia.Job);
    CloseHandle(LCopia.Proceso);
    LCopia.Job := 0;
    LCopia.Proceso := 0;
    LCopia.Activa := False;
    GCopias[LIndice] := LCopia;
  finally
    GCerrojo.Leave;
  end;
  Result := True;
end;

class function TCopiasAisladas.Estado(const ANombre: string): string;
var
  LCopia: TCopiaAislada;
  LIndice: Integer;
  LCliente: THTTPClient;
  LRespuesta: IHTTPResponse;
begin
  GCerrojo.Enter;
  try
    if not Buscar(ANombre, LCopia, LIndice) then
      Exit(TrF('No hay una copia llamada «%s».', [ANombre]));
  finally
    GCerrojo.Leave;
  end;
  if not LCopia.Activa then
    Exit(TrF('Copia «%s» creada en %s, puerto %d: parada.', [ANombre, LCopia.Carpeta, LCopia.Puerto]));
  LCliente := THTTPClient.Create;
  try
    LCliente.ConnectionTimeout := TimeoutSeg * 1000;
    LCliente.ResponseTimeout := TimeoutSeg * 1000;
    try
      LRespuesta := LCliente.Get('http://127.0.0.1:' + IntToStr(LCopia.Puerto) + '/estado');
      Result := TrF('Copia «%s» arrancada desde %s: responde en el puerto %d (HTTP %d).', [ANombre,
        FormatDateTime('yyyy-mm-dd hh:nn:ss', LCopia.Arranque), LCopia.Puerto, LRespuesta.StatusCode]);
    except
      on Exception do
        Result := TrF('Copia «%s» arrancada desde %s: no responde en el puerto %d (todavía arrancando, o se ha caído).',
          [ANombre, FormatDateTime('yyyy-mm-dd hh:nn:ss', LCopia.Arranque), LCopia.Puerto]);
    end;
  finally
    LCliente.Free;
  end;
end;

class function TCopiasAisladas.Listar: TArray<TCopiaAislada>;
begin
  GCerrojo.Enter;
  try
    Result := GCopias.ToArray;
  finally
    GCerrojo.Leave;
  end;
end;

class procedure TCopiasAisladas.PararTodas;
var
  LCopia: TCopiaAislada;
  LMotivo: string;
begin
  for LCopia in Listar do
    if LCopia.Activa then
      Parar(LCopia.Nombre, LMotivo);
end;

initialization
  GCopias := TList<TCopiaAislada>.Create;
  GCerrojo := TCriticalSection.Create;

finalization
  TCopiasAisladas.PararTodas;
  GCerrojo.Free;
  GCopias.Free;

end.
