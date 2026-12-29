// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Aplicacion.Bases;

interface

type
  /// <summary>Una base disponible. La clave es su ruta relativa a la carpeta del programa; es lo único que envía el cliente.</summary>
  TBaseDisponible = record
    Clave: string;
    Ruta: string;
    Activa: Boolean;
  end;

  /// <summary>
  /// Bases de datos del índice: la de MiGuguel.ini y las de datos\bases\. Permite cambiar de base sin reiniciar.
  /// La elegida se recuerda en datos\base-activa.txt; MiGuguel.ini no se modifica.
  /// </summary>
  TBases = class sealed
  public
    const
      CarpetaBases = 'datos\bases';
      FicheroActiva = 'datos\base-activa.txt';
    class function RutaBasesDir: string; static;
    /// <summary>Bases disponibles: la configurada y las de la carpeta de bases.</summary>
    class function Listar: TArray<TBaseDisponible>; static;
    /// <summary>Al arrancar: la recordada en datos\base-activa.txt si existe; si no, la de MiGuguel.ini.</summary>
    class procedure ElegirActiva; static;
    /// <summary>Letras, dígitos, guion y guion bajo; hasta 40 caracteres.</summary>
    class function NombreValido(const ANombre: string): Boolean; static;
    /// <summary>Crea una base vacía (con el esquema actual) en datos\bases\ y la pone activa.</summary>
    class function Crear(const ANombre: string; out AMensaje: string): Boolean; static;
    /// <summary>Cambia a la base con esa clave. Rechaza el cambio si hay indexaciones o vaciados en curso.</summary>
    class function Cambiar(const AClave: string; out AMensaje: string): Boolean; static;
    /// <summary>Crea el vigilante de carpetas de la base activa.</summary>
    class procedure CrearVigilancia; static;
    /// <summary>True si hay indexaciones en curso o vaciados: no se puede cambiar de base.</summary>
    class function HayTrabajosActivos: Boolean; static;
    /// <summary>
    /// Para lanzar una comprobación o un script: True si hay trabajos indexando (en cola o con su hilo en marcha) o
    /// vaciados, con el motivo, que nombra los trabajos. Un trabajo pausado no cuenta: no lee ni escribe nada hasta que
    /// se reanuda (por ejemplo, el que espera a que vuelva Ollama), y no debe bloquear las comprobaciones sin plazo.
    /// </summary>
    class function OcupadoParaLanzar(out AMotivo: string): Boolean; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Datos.TareasGugu,
  System.Classes,
  System.Generics.Collections,
  System.IOUtils,
  FireDAC.Comp.Client,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Datos.Vaciado,
  MiGuguel.Indexador.Gestor,
  MiGuguel.Indexador.Vigilancia,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.Registro;

const
  LongitudMaximaNombre = 40;

/// <summary>Activa la base: reabre la conexión compartida, migra, recupera interrumpidos y recrea la vigilancia.</summary>
procedure AplicarBase(const ARuta: string);
var
  LAnterior: string;
  LConexion: TFDConnection;
begin
  LAnterior := TAplicacion.RutaBaseDatos;
  FreeAndNil(TAplicacion.Vigilancia);
  try
    TFabricaConexiones.Inicializar(TAplicacion.Configuracion.RutaSQLite, ARuta);
    LConexion := TFabricaConexiones.Conexion;
    TMigraciones.Aplicar(LConexion);
    TRepositorioTrabajos.RecuperarInterrumpidos(LConexion);
    TTareasGugu.RecuperarInterrumpidas;
    TAplicacion.RutaBaseDatos := ARuta;
    TBases.CrearVigilancia;
  except
    on E: Exception do
    begin
      // Si la base nueva no se puede usar, se vuelve a la anterior para no dejar el programa a medias.
      TFabricaConexiones.Inicializar(TAplicacion.Configuracion.RutaSQLite, LAnterior);
      TAplicacion.RutaBaseDatos := LAnterior;
      TBases.CrearVigilancia;
      raise;
    end;
  end;
  ForceDirectories(ExtractFilePath(TPath.Combine(TAplicacion.RutaBase, TBases.FicheroActiva)));
  TFile.WriteAllText(TPath.Combine(TAplicacion.RutaBase, TBases.FicheroActiva), ARuta, TEncoding.UTF8);
  TRegistro.Info('Base de datos activa: ' + ARuta);
end;

class function TBases.RutaBasesDir: string;
begin
  Result := TPath.Combine(TAplicacion.RutaBase, CarpetaBases);
end;

class function TBases.Listar: TArray<TBaseDisponible>;
var
  LLista: TList<TBaseDisponible>;
  LArchivo: string;

  procedure Agregar(const ARuta: string);
  var
    LBase: TBaseDisponible;
    LRuta: string;
  begin
    LRuta := TPath.GetFullPath(ARuta);
    LBase.Ruta := LRuta;
    LBase.Clave := ExtractRelativePath(TAplicacion.RutaBase, LRuta);
    LBase.Activa := SameText(LRuta, TAplicacion.RutaBaseDatos);
    LLista.Add(LBase);
  end;

begin
  LLista := TList<TBaseDisponible>.Create;
  try
    Agregar(TAplicacion.Configuracion.RutaBaseDatos);
    if TDirectory.Exists(RutaBasesDir) then
      for LArchivo in TDirectory.GetFiles(RutaBasesDir, '*.db') do
        if not SameText(TPath.GetFullPath(LArchivo), TPath.GetFullPath(TAplicacion.Configuracion.RutaBaseDatos)) then
          Agregar(LArchivo);
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class procedure TBases.ElegirActiva;
var
  LRecordada: string;
begin
  TAplicacion.RutaBaseDatos := TAplicacion.Configuracion.RutaBaseDatos;
  if TFile.Exists(TPath.Combine(TAplicacion.RutaBase, FicheroActiva)) then
  begin
    LRecordada := Trim(TFile.ReadAllText(TPath.Combine(TAplicacion.RutaBase, FicheroActiva), TEncoding.UTF8));
    if (LRecordada <> '') and TFile.Exists(LRecordada) then
      TAplicacion.RutaBaseDatos := LRecordada;
  end;
end;

class function TBases.NombreValido(const ANombre: string): Boolean;
var
  LCaracter: Char;
begin
  Result := (ANombre <> '') and (Length(ANombre) <= LongitudMaximaNombre);
  if not Result then
    Exit;
  for LCaracter in ANombre do
    if not (CharInSet(LCaracter, ['a' .. 'z', 'A' .. 'Z', '0' .. '9', '-', '_'])) then
      Exit(False);
end;

class function TBases.HayTrabajosActivos: Boolean;
begin
  Result := (Assigned(TAplicacion.Gestor) and TAplicacion.Gestor.HayActivos) or TVaciados.HayActivos;
end;

/// <summary>Nombres de los trabajos, entre comillas y separados por comas; el id si no se puede leer el nombre.</summary>
function NombresDeTrabajos(const AIds: TArray<Integer>): string;
var
  LId: Integer;
  LNombre: string;
  LConLectura: Boolean;
begin
  Result := '';
  LConLectura := True;
  try
    TFabricaConexiones.BloquearLectura;
  except
    on E: Exception do
      LConLectura := False;
  end;
  try
    for LId in AIds do
    begin
      LNombre := TrF('el trabajo %d', [LId]);
      if LConLectura then
        try
          LNombre := '«' + TRepositorioTrabajos.Obtener(TFabricaConexiones.ParaLeer(TFabricaConexiones.Conexion), LId).Nombre + '»';
        except
          on E: Exception do
            ;
        end;
      if Result <> '' then
        Result := Result + ', ';
      Result := Result + LNombre;
    end;
  finally
    if LConLectura then
      TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TBases.OcupadoParaLanzar(out AMotivo: string): Boolean;
var
  LOcupados, LPausados: TArray<Integer>;
begin
  Result := False;
  AMotivo := '';
  if TVaciados.HayActivos then
  begin
    AMotivo := Tr('Hay un vaciado de trabajo en curso. Lánzalo cuando acabe.');
    Exit(True);
  end;
  if not Assigned(TAplicacion.Gestor) then
    Exit;
  LOcupados := TAplicacion.Gestor.Ocupados(LPausados);
  if Length(LOcupados) = 0 then
    Exit;
  AMotivo := TrF('Hay trabajos indexando (en cola o en marcha): %s. Lánzalo cuando acaben; su avance se ve en /trabajos.',
    [NombresDeTrabajos(LOcupados)]);
  Result := True;
end;

class function TBases.Cambiar(const AClave: string; out AMensaje: string): Boolean;
var
  LBases: TArray<TBaseDisponible>;
  LBase: TBaseDisponible;
  LEncontrada: Boolean;
begin
  Result := False;
  LEncontrada := False;
  LBases := Listar;
  for LBase in LBases do
    if SameText(LBase.Clave, AClave) then
    begin
      LEncontrada := True;
      Break;
    end;
  if not LEncontrada then
  begin
    AMensaje := Tr('Esa base no está disponible.');
    Exit;
  end;
  if LBase.Activa then
  begin
    AMensaje := Tr('Esa base ya es la activa.');
    Exit;
  end;
  if HayTrabajosActivos then
  begin
    AMensaje := Tr('Hay indexaciones o vaciados en curso. Páralos antes de cambiar de base.');
    Exit;
  end;
  AplicarBase(LBase.Ruta);
  AMensaje := TrF('Base activa: %s', [LBase.Clave]);
  Result := True;
end;

class function TBases.Crear(const ANombre: string; out AMensaje: string): Boolean;
var
  LRuta: string;
begin
  Result := False;
  if not NombreValido(ANombre) then
  begin
    AMensaje := Tr('Nombre no válido: usa letras, números, guion y guion bajo (máximo 40 caracteres).');
    Exit;
  end;
  LRuta := TPath.Combine(RutaBasesDir, ANombre + '.db');
  if TFile.Exists(LRuta) then
  begin
    AMensaje := Tr('Ya existe una base con ese nombre.');
    Exit;
  end;
  if HayTrabajosActivos then
  begin
    AMensaje := Tr('Hay indexaciones o vaciados en curso. Páralos antes de crear una base.');
    Exit;
  end;
  ForceDirectories(RutaBasesDir);
  AplicarBase(LRuta);
  AMensaje := TrF('Base nueva creada y activa: %s', [ANombre]);
  Result := True;
end;

class procedure TBases.CrearVigilancia;
begin
  TAplicacion.Vigilancia := TVigilancia.Create(TAplicacion.Configuracion.VigilanciaEsperaSegundos,
    function(ATrabajoId: Integer): Boolean
    begin
      try
        TAplicacion.Gestor.Encolar(ATrabajoId);
        Result := True;
      except
        // Ya está indexando (o en cola): el vigilante lo reintentará.
        on E: ETrabajoInvalido do
          Result := False;
      end;
    end);
  TAplicacion.Vigilancia.Sincronizar(TFabricaConexiones.Conexion, True);
end;

end.
