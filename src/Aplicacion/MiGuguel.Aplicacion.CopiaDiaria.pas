// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Aplicacion.CopiaDiaria;

// Copia diaria de los datos propios (TCopiaDeDatos) en CopiaDiariaCarpeta. Se hace sola la primera vez que MiGuguel está en
// marcha cada día; si falla, se reintenta cada hora y /atencion lo dice.

interface

uses
  MiGuguel.Datos.CopiaDatos;

type
  TCopiaDiaria = class sealed
  public const
    /// <summary>Días sin copia a partir de los que se avisa.</summary>
    DiasAviso = 2;
  public
    /// <summary>Arranca el vigilante. Con CopiaDiariaCarpeta vacía no hace nada.</summary>
    class procedure Iniciar; static;
    /// <summary>Para el vigilante; si hay una copia a medias, espera a que acabe (segundos).</summary>
    class procedure Detener; static;
    class function Carpeta: string; static;
    /// <summary>Las de la base activa, la más reciente primero.</summary>
    class function Listar: TArray<TCopiaDatos>; static;
    /// <summary>Hace una ahora y borra las que sobran. Si falla, lo recuerda en UltimoError y vuelve a lanzar el error.</summary>
    class function Hacer: TCopiaDatos; static;
    /// <summary>Por qué falló la última, o vacío si la última salió bien.</summary>
    class function UltimoError: string; static;
    /// <summary>Lo que la persona debería saber (falló, o lleva días sin hacerse), o vacío.</summary>
    class function Aviso: string; static;
  end;

implementation

uses
  System.Classes,
  System.SyncObjs,
  System.SysUtils,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Registro;

const
  SegundosPrimera = 30;
  SegundosEntreMiradas = 60;
  SegundosReintento = 3600;

type
  TVigiaCopia = class(TThread)
  strict private
    FParar: TEvent;
  protected
    procedure Execute; override;
    procedure TerminatedSet; override;
  public
    constructor Create;
    destructor Destroy; override;
  end;

var
  GVigia: TVigiaCopia;
  GCerrojo: TCriticalSection;
  GUltimoError: string;

procedure FijarError(const AError: string);
begin
  GCerrojo.Enter;
  try
    GUltimoError := AError;
  finally
    GCerrojo.Leave;
  end;
end;

constructor TVigiaCopia.Create;
begin
  FParar := TEvent.Create(nil, True, False, '');
  inherited Create(False);
end;

destructor TVigiaCopia.Destroy;
begin
  inherited;
  FParar.Free;
end;

procedure TVigiaCopia.TerminatedSet;
begin
  inherited;
  FParar.SetEvent;
end;

procedure TVigiaCopia.Execute;
var
  LEspera: Integer;
  LHecha, LAhora: string;
  LCopias: TArray<TCopiaDatos>;
begin
  LHecha := '';
  LEspera := SegundosPrimera;
  while FParar.WaitFor(Cardinal(LEspera) * 1000) = wrTimeout do
  begin
    LEspera := SegundosEntreMiradas;
    // La carpeta solo se mira cuando cambia el día o la base: puede ser un disco dormido.
    LAhora := FormatDateTime('yyyy-mm-dd', Date) + '|' + TAplicacion.RutaBaseDatos;
    if LAhora = LHecha then
      Continue;
    try
      LCopias := TCopiaDiaria.Listar;
      if (Length(LCopias) = 0) or (Trunc(LCopias[0].Fecha) < Date) then
        TRegistro.Info('Copia diaria de los datos hecha: ' + TCopiaDiaria.Hacer.Ruta);
      LHecha := LAhora;
    except
      on E: Exception do
      begin
        FijarError(E.Message);
        TRegistro.Aviso('La copia diaria de los datos ha fallado (se reintenta en una hora): ' + E.Message);
        LEspera := SegundosReintento;
      end;
    end;
  end;
end;

class function TCopiaDiaria.Carpeta: string;
begin
  Result := '';
  if TAplicacion.Configuracion <> nil then
    Result := TAplicacion.Configuracion.CopiaDiariaCarpeta;
end;

class procedure TCopiaDiaria.Iniciar;
begin
  if (Carpeta <> '') and (GVigia = nil) then
    GVigia := TVigiaCopia.Create;
end;

class procedure TCopiaDiaria.Detener;
begin
  if GVigia = nil then
    Exit;
  GVigia.Terminate;
  GVigia.WaitFor;
  FreeAndNil(GVigia);
end;

class function TCopiaDiaria.Listar: TArray<TCopiaDatos>;
begin
  Result := TCopiaDeDatos.Listar(Carpeta, TCopiaDeDatos.NombreBase(TAplicacion.RutaBaseDatos));
end;

class function TCopiaDiaria.Hacer: TCopiaDatos;
begin
  try
    Result := TCopiaDeDatos.Crear(TAplicacion.RutaBaseDatos, Carpeta, TAplicacion.Configuracion.CopiaDiariaDias);
    FijarError('');
  except
    on E: Exception do
    begin
      FijarError(E.Message);
      raise;
    end;
  end;
end;

class function TCopiaDiaria.UltimoError: string;
begin
  GCerrojo.Enter;
  try
    Result := GUltimoError;
  finally
    GCerrojo.Leave;
  end;
end;

class function TCopiaDiaria.Aviso: string;
var
  LCopias: TArray<TCopiaDatos>;
  LDias: Integer;
begin
  Result := '';
  if Carpeta = '' then
    Exit;
  Result := UltimoError;
  if Result <> '' then
    Exit(TrF('La última copia diaria de tus datos falló: %s', [Result]));
  LCopias := Listar;
  if Length(LCopias) = 0 then
    Exit;
  LDias := Integer(Trunc(Date) - Trunc(LCopias[0].Fecha));
  if LDias >= DiasAviso then
    Result := TrF('La última copia de tus datos es de hace %d días.', [LDias]);
end;

initialization
  GCerrojo := TCriticalSection.Create;

finalization
  GCerrojo.Free;

end.
