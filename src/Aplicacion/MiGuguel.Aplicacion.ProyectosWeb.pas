// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Aplicacion.ProyectosWeb;

// Trae un proyecto de GitHub en segundo plano, uno cada vez: baja su zip, saca el código en ProyectosWebCarpeta y lo da de
// alta como trabajo. Lo que queda a medias se borra; nada de lo que ya hubiera en la carpeta se toca.

interface

type
  TFaseTraer = (ftNada, ftBajando, ftSacando, ftHecho, ftFallo, ftDejado);

  TEstadoTraer = record
    Nombre: string;
    Fase: TFaseTraer;
    Bytes: Int64;
    Archivos: Integer;
    Saltados: Integer;
    Error: string;
    function EnMarcha: Boolean;
  end;

  TProyectosTraidos = class sealed
  public
    /// <summary>ProyectosWebCarpeta, o vacío si está apagado.</summary>
    class function Carpeta: string; static;
    class function YaEsta(const ANombre: string): Boolean; static;
    /// <summary>Empieza a traerlo. EProyectosWeb o ETrabajoInvalido si no se puede.</summary>
    class procedure Iniciar(const ANombre: string); static;
    class function Estado: TEstadoTraer; static;
    class procedure Dejar; static;
    /// <summary>Al cerrar el programa: deja lo que esté en marcha y espera a que limpie.</summary>
    class procedure Detener; static;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.SyncObjs,
  System.SysUtils,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Busqueda.ProyectosWeb,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.ProyectosWeb,
  MiGuguel.Nucleo.Registro;

type
  THiloTraer = class(TThread)
  strict private
    FNombre, FCarpeta: string;
    procedure Traer;
  protected
    procedure Execute; override;
  public
    constructor Create(const ANombre, ACarpeta: string);
  end;

var
  /// <summary>GCerrojo guarda el estado; GMando, a GHilo (se toma antes, y el hilo nunca lo pide).</summary>
  GCerrojo, GMando: TCriticalSection;
  GHilo: THiloTraer;
  GEstado: TEstadoTraer;

procedure Fijar(const ACambio: TProc);
begin
  GCerrojo.Enter;
  try
    ACambio();
  finally
    GCerrojo.Leave;
  end;
end;

function TEstadoTraer.EnMarcha: Boolean;
begin
  Result := Fase in [ftBajando, ftSacando];
end;

constructor THiloTraer.Create(const ANombre, ACarpeta: string);
begin
  FNombre := ANombre;
  FCarpeta := ACarpeta;
  inherited Create(False);
end;

procedure THiloTraer.Execute;
begin
  // El idioma es de cada petición y este hilo no es de ninguna: los mensajes salen en el del servidor.
  try
    Traer;
  except
    on E: Exception do
    begin
      var LError := E.Message;
      TRegistro.Aviso('No se pudo traer ' + FNombre + ' de GitHub: ' + LError);
      Fijar(procedure
        begin
          GEstado.Fase := ftFallo;
          GEstado.Error := LError;
        end);
    end;
  end;
end;

procedure THiloTraer.Traer;
var
  LTemporal, LZip, LSaca, LDestino: string;
  LArchivos, LSaltados, LId: Integer;
  LMovido: Boolean;
begin
  LDestino := TProyectosWeb.Ruta(FCarpeta, FNombre);
  LTemporal := TPath.Combine(FCarpeta, '.trayendo-' + TGUID.NewGuid.ToString.Trim(['{', '}']));
  LZip := TPath.Combine(LTemporal, 'proyecto.zip');
  LSaca := TPath.Combine(LTemporal, 'codigo');
  LMovido := False;
  LArchivos := 0;
  LSaltados := 0;
  try
    try
      ForceDirectories(LSaca);
      if TBuscadorProyectos.Bajar(FNombre, LZip,
        function(ABytes: Int64): Boolean
        begin
          Fijar(procedure begin GEstado.Bytes := ABytes; end);
          Result := not Terminated;
        end) then
      begin
        Fijar(procedure begin GEstado.Fase := ftSacando; end);
        LArchivos := TProyectosWeb.Extraer(LZip, LSaca, function: Boolean begin Result := Terminated; end, LSaltados);
      end;
      if Terminated then
      begin
        Fijar(procedure begin GEstado.Fase := ftDejado; end);
        Exit;
      end;
      if LArchivos = 0 then
        raise EProyectosWeb.Create(Tr('No tiene ningún archivo de código Pascal.'));

      if TDirectory.Exists(LDestino) then
        raise EProyectosWeb.Create(TrF('La carpeta ya existe: %s', [LDestino]));
      ForceDirectories(ExtractFilePath(LDestino));
      TDirectory.Move(LSaca, LDestino);
      LMovido := True;
      // Sin IA: es código de otros, y resumirlo o vectorizarlo puede tardar horas. Se activa editando el trabajo.
      LId := TRepositorioTrabajos.Crear(TFabricaConexiones.Conexion, FNombre, LDestino,
        ['pas', 'dpr', 'dpk', 'inc', 'pp', 'lpr', 'dfm', 'fmx', 'lfm'], TAplicacion.Configuracion.ExclusionesPorDefecto,
        Int64(TAplicacion.Configuracion.TamanoMaximoMB) * 1024 * 1024, False, False, True, False, False);
      LMovido := False;
      TAplicacion.Gestor.Encolar(LId);
      TRegistro.Info(Format('Traído %s de GitHub en %s (%d archivos de código).', [FNombre, LDestino, LArchivos]));
      Fijar(procedure
        begin
          GEstado.Fase := ftHecho;
          GEstado.Archivos := LArchivos;
          GEstado.Saltados := LSaltados;
        end);
    except
      // Solo se borra lo que acaba de poner este hilo: el destino no existía.
      if LMovido and TDirectory.Exists(LDestino) then
        TDirectory.Delete(LDestino, True);
      raise;
    end;
  finally
    if TDirectory.Exists(LTemporal) then
      TDirectory.Delete(LTemporal, True);
  end;
end;

class function TProyectosTraidos.Carpeta: string;
begin
  Result := '';
  if TAplicacion.Configuracion <> nil then
    Result := TAplicacion.Configuracion.ProyectosWebCarpeta;
end;

class function TProyectosTraidos.YaEsta(const ANombre: string): Boolean;
begin
  Result := (Carpeta <> '') and TProyectosWeb.NombreValido(ANombre) and
    TDirectory.Exists(TProyectosWeb.Ruta(Carpeta, ANombre));
end;

class procedure TProyectosTraidos.Iniciar(const ANombre: string);
var
  LRuta: string;
begin
  if Carpeta = '' then
    raise EProyectosWeb.Create(Tr('Está apagado: falta la carpeta donde guardar los proyectos.'));
  LRuta := TProyectosWeb.Ruta(Carpeta, ANombre);
  if TDirectory.Exists(LRuta) then
    raise EProyectosWeb.Create(TrF('La carpeta ya existe: %s', [LRuta]));
  // Antes de bajar nada: si la carpeta está dentro de otro trabajo, no se podría dar de alta.
  TRepositorioTrabajos.ValidarRaiz(TFabricaConexiones.Conexion, LRuta);
  GMando.Enter;
  try
    GCerrojo.Enter;
    try
      if GEstado.EnMarcha then
        raise EProyectosWeb.Create(TrF('Ya se está trayendo %s. Espera a que acabe.', [GEstado.Nombre]));
      GEstado := Default(TEstadoTraer);
      GEstado.Nombre := ANombre;
      GEstado.Fase := ftBajando;
    finally
      GCerrojo.Leave;
    end;
    // El anterior ya dijo que había acabado: como mucho está borrando su carpeta temporal.
    if GHilo <> nil then
    begin
      GHilo.WaitFor;
      FreeAndNil(GHilo);
    end;
    GHilo := THiloTraer.Create(ANombre, Carpeta);
  finally
    GMando.Leave;
  end;
end;

class function TProyectosTraidos.Estado: TEstadoTraer;
begin
  GCerrojo.Enter;
  try
    Result := GEstado;
  finally
    GCerrojo.Leave;
  end;
end;

class procedure TProyectosTraidos.Dejar;
begin
  GMando.Enter;
  try
    if (GHilo <> nil) and Estado.EnMarcha then
      GHilo.Terminate;
  finally
    GMando.Leave;
  end;
end;

class procedure TProyectosTraidos.Detener;
begin
  GMando.Enter;
  try
    if GHilo = nil then
      Exit;
    GHilo.Terminate;
    GHilo.WaitFor;
    FreeAndNil(GHilo);
  finally
    GMando.Leave;
  end;
end;

initialization
  GCerrojo := TCriticalSection.Create;
  GMando := TCriticalSection.Create;

finalization
  GMando.Free;
  GCerrojo.Free;

end.
