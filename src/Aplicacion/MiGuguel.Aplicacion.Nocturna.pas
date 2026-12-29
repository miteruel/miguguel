// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Aplicacion.Nocturna;

// Comprobación nocturna: a la hora de ComprobacionNocturna (HH:MM), lanza la comprobación completa del primer trabajo
// de ComprobacionTrabajos, espera a su resultado y lo deja en el registro. Una vez al día. Si no pasa, sale como AVISO.

interface

type
  TComprobacionNocturna = class sealed
  public
    /// <summary>Arranca el vigilante de la comprobación nocturna. Si la clave está vacía, no hace nada.</summary>
    class procedure Iniciar;
    /// <summary>Para el vigilante; si hay una comprobación en marcha, no la cancela.</summary>
    class procedure Detener;
    /// <summary>Hora y minuto de una clave HH:MM. False si está vacía o no es válida.</summary>
    class function Hora(const ATexto: string; out AHora, AMinuto: Integer): Boolean; static;
  end;

implementation

uses
  System.Classes,
  System.DateUtils,
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Aplicacion.Bases,
  MiGuguel.Nucleo.Comprobaciones,
  MiGuguel.Nucleo.Registro;

const
  ArchivoUltimo = 'comprobacion-nocturna.txt';

type
  TVigia = class(TThread)
  protected
    procedure Execute; override;
  public
    /// <summary>Espera ASegundos en pasos de un segundo. True si el vigilante debe parar.</summary>
    function Pausar(ASegundos: Integer): Boolean;
  end;

var
  GVigia: TVigia;

function RutaUltimo: string;
begin
  Result := TPath.Combine(TPath.Combine(TAplicacion.RutaBase, 'datos'), ArchivoUltimo);
end;

function CarpetaLogs: string;
begin
  Result := TPath.Combine(TPath.Combine(TAplicacion.RutaBase, 'datos'), 'comprobaciones');
end;

function DiaUltimo: string;
begin
  Result := '';
  if TFile.Exists(RutaUltimo) then
    Result := Trim(TFile.ReadAllText(RutaUltimo));
end;

procedure MarcarDia(const ADia: string);
begin
  TFile.WriteAllText(RutaUltimo, ADia);
end;

/// <summary>Primer nombre de la lista ComprobacionTrabajos («a, b» da «a»).</summary>
function PrimerTrabajo(const ALista: string): string;
var
  LPartes: TArray<string>;
  LParte: string;
begin
  Result := '';
  LPartes := ALista.Split([',']);
  for LParte in LPartes do
    if Trim(LParte) <> '' then
    begin
      Result := Trim(LParte);
      Exit;
    end;
end;

function RaizDeTrabajo(const ANombre: string; out ARaiz: string): Boolean;
var
  LTrabajo: TTrabajo;
begin
  Result := False;
  for LTrabajo in TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion) do
    if SameText(LTrabajo.Nombre, ANombre) then
    begin
      ARaiz := LTrabajo.RutaRaiz;
      Exit(True);
    end;
end;

class function TComprobacionNocturna.Hora(const ATexto: string; out AHora, AMinuto: Integer): Boolean;
var
  LTexto: string;
begin
  LTexto := Trim(ATexto);
  AHora := -1;
  AMinuto := -1;
  Result := (Length(LTexto) = 5) and (LTexto[3] = ':');
  if Result then
  begin
    AHora := StrToIntDef(Copy(LTexto, 1, 2), -1);
    AMinuto := StrToIntDef(Copy(LTexto, 4, 2), -1);
    Result := (AHora >= 0) and (AHora <= 23) and (AMinuto >= 0) and (AMinuto <= 59);
  end;
end;

function TVigia.Pausar(ASegundos: Integer): Boolean;
var
  I: Integer;
begin
  for I := 1 to ASegundos do
  begin
    if Terminated then
      Exit(True);
    Sleep(1000);
  end;
  Result := Terminated;
end;

procedure TVigia.Execute;
var
  LHora, LMinuto: Integer;
  LAhora: TDateTime;
  LFecha, LNombre, LRaiz, LId, LMotivo, LMotivoOcupado: string;
  LInfo: TInfoComprobacion;
begin
  while not Terminated do
  begin
    if Pausar(30) then
      Break;
    if TAplicacion.Configuracion = nil then
      Continue;
    if not TComprobacionNocturna.Hora(TAplicacion.Configuracion.ComprobacionNocturna, LHora, LMinuto) then
      Continue;
    LAhora := Now;
    if (HourOf(LAhora) * 60 + MinuteOf(LAhora)) < (LHora * 60 + LMinuto) then
      Continue;
    LFecha := FormatDateTime('yyyy-mm-dd', LAhora);
    if DiaUltimo = LFecha then
      Continue;
    if TAplicacion.Configuracion.SoloLectura or TBases.OcupadoParaLanzar(LMotivoOcupado) or TComprobaciones.HayEnMarcha then
      Continue;
    LNombre := PrimerTrabajo(TAplicacion.Configuracion.ComprobacionTrabajos);
    if LNombre = '' then
      Continue;

    // Desde aquí, el día queda marcado aunque la comprobación no se lance: un aviso, no uno cada 30 segundos.
    if not RaizDeTrabajo(LNombre, LRaiz) then
    begin
      TRegistro.Aviso('Comprobación nocturna: no existe el trabajo «' + LNombre + '» (clave ComprobacionTrabajos).');
      MarcarDia(LFecha);
      Continue;
    end;
    if not TComprobaciones.Iniciar(LNombre, LRaiz, CarpetaLogs, 'nocturna', TAplicacion.Configuracion.ComprobacionMinutosMax,
      TAplicacion.Configuracion.ComprobacionEnfriamientoSeg, LId, LMotivo) then
    begin
      TRegistro.Aviso('Comprobación nocturna no lanzada: ' + LMotivo);
      MarcarDia(LFecha);
      Continue;
    end;
    MarcarDia(LFecha);
    TRegistro.Info('Comprobación nocturna de «' + LNombre + '» lanzada (id ' + LId + ').');

    // Espera al resultado y lo deja en el registro.
    repeat
      Pausar(5);
    until Terminated or not TComprobaciones.Estado(LId, LInfo) or (LInfo.Estado <> ecEnMarcha);
    if Terminated then
      Break;
    if not TComprobaciones.Estado(LId, LInfo) then
      Continue;
    if LInfo.Estado = ecOk then
      TRegistro.Info('Comprobación nocturna de «' + LNombre + '»: PASA (id ' + LId + ').')
    else
      TRegistro.Aviso('Comprobación nocturna de «' + LNombre + '»: ' + TComprobaciones.NombreEstado(LInfo.Estado) +
        ' (id ' + LId + '). Revisa /comprobaciones.');
  end;
end;

class procedure TComprobacionNocturna.Iniciar;
begin
  if (TAplicacion.Configuracion = nil) or (Trim(TAplicacion.Configuracion.ComprobacionNocturna) = '') then
    Exit;
  if GVigia <> nil then
    Exit;
  GVigia := TVigia.Create(False);
  GVigia.FreeOnTerminate := False;
end;

class procedure TComprobacionNocturna.Detener;
begin
  if GVigia = nil then
    Exit;
  GVigia.Terminate;
  GVigia.WaitFor;
  FreeAndNil(GVigia);
end;

end.
