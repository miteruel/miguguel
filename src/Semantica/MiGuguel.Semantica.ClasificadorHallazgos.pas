// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Semantica.ClasificadorHallazgos;

// Pone a cada hallazgo una categoría de la tipología de MiGuguel con un modelo de decisión. Al modelo le llega solo la
// descripción y la cita del hallazgo, no el código: clasificar ese texto es lo que hace bien (85 % de acierto con d1:3b en la
// prueba de evaluacion\decision), mientras que buscar errores en el código no. La categoría no cambia el tipo, la huella ni el
// triaje. Corre en un hilo aparte, de uno en uno, y se detiene (sin perder lo ya guardado) si el modelo falla.

interface

uses
  System.SysUtils,
  MiGuguel.Datos.Hallazgos,
  MiGuguel.Semantica.Interfaces;

type
  TInfoClasificacion = record
    /// <summary>inactivo, en marcha, terminado, detenido (por error) o cancelado.</summary>
    Estado: string;
    TrabajoId: Integer;
    Trabajo: string;
    Modelo: string;
    Previstos: Integer;
    Hechos: Integer;
    /// <summary>Clasificados con una confianza menor que la mínima.</summary>
    Dudosos: Integer;
    Inicio: TDateTime;
    Fin: TDateTime;
    Error: string;
  end;

  TClasificadorHallazgos = class sealed
  public
    /// <summary>Texto que se le da al modelo: la descripción y la cita del hallazgo, sin su etiqueta.</summary>
    class function Estado(const AHallazgo: THallazgoRegistro): string; static;
    /// <summary>Los tipos de la tipología como opciones de la elección.</summary>
    class function Opciones: TArray<TOpcionDecision>; static;
    /// <summary>
    /// Pregunta al modelo el tipo de un hallazgo. Si responde algo que no es de la tipología, devuelve «otro» con confianza 0.
    /// Una excepción del proveedor se propaga.
    /// </summary>
    class function Clasificar(const AProveedor: IProveedorDecision; const AHallazgo: THallazgoRegistro): TEleccionDecision; static;
    /// <summary>
    /// Lanza en segundo plano la clasificación de hasta AMaximo hallazgos vigentes del trabajo que no tienen categoría.
    /// False con el motivo si ya hay una en marcha o no hay nada que clasificar.
    /// </summary>
    class function Iniciar(ATrabajoId: Integer; const ANombreTrabajo: string; const AProveedor: IProveedorDecision;
      AMaximo: Integer; AConfianzaMinima: Double; out AMotivo: string): Boolean; static;
    /// <summary>
    /// Igual que Iniciar, pero solo clasifica los hallazgos de un detector (ATipo, p. ej. excepcion_vacia). Vacío: todos.
    /// </summary>
    class function IniciarPorDetector(ATrabajoId: Integer; const ANombreTrabajo: string; const AProveedor: IProveedorDecision;
      AMaximo: Integer; AConfianzaMinima: Double; const ATipo: string; out AMotivo: string): Boolean; static;
    class function Info: TInfoClasificacion; static;
    class function EnMarcha: Boolean; static;
    /// <summary>Pide parar. El hilo termina al acabar el hallazgo en curso.</summary>
    class procedure Parar; static;
    /// <summary>Espera a que acabe el hilo (para pruebas y para cerrar). True si acabó antes del plazo.</summary>
    class function Esperar(AMilisegundos: Cardinal): Boolean; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.SyncObjs,
  MiGuguel.Datos.Errores,
  MiGuguel.Nucleo.TipologiaHallazgos,
  MiGuguel.Semantica.Prompts;

var
  GCerrojo: TCriticalSection;
  GInfo: TInfoClasificacion;
  GParar: Boolean;

class function TClasificadorHallazgos.Estado(const AHallazgo: THallazgoRegistro): string;
begin
  Result := 'Hallazgo de un analizador sobre una unidad Pascal.' + sLineBreak + 'Descripción: ' + AHallazgo.Texto + sLineBreak +
    'Código señalado: ' + AHallazgo.Cita;
end;

class function TClasificadorHallazgos.Opciones: TArray<TOpcionDecision>;
var
  LTipos: TArray<TTipoHallazgo>;
  I: Integer;
begin
  LTipos := TTipologiaHallazgos.Todos;
  SetLength(Result, Length(LTipos));
  for I := 0 to Integer(High(LTipos)) do
  begin
    Result[I].Id := LTipos[I].Id;
    Result[I].Descripcion := LTipos[I].Descripcion;
  end;
end;

class function TClasificadorHallazgos.Clasificar(const AProveedor: IProveedorDecision;
  const AHallazgo: THallazgoRegistro): TEleccionDecision;
begin
  Result := AProveedor.Elegir(Estado(AHallazgo), TCatalogoPrompts.Texto(TCatalogoPrompts.DecisionTipoHallazgo), Opciones);
  Result.Opcion := LowerCase(Trim(Result.Opcion));
  if not TTipologiaHallazgos.Existe(Result.Opcion) then
  begin
    Result.Opcion := TTipologiaHallazgos.Otro;
    Result.Confianza := 0;
  end;
end;

class function TClasificadorHallazgos.EnMarcha: Boolean;
begin
  GCerrojo.Enter;
  try
    Result := GInfo.Estado = 'en marcha';
  finally
    GCerrojo.Leave;
  end;
end;

class function TClasificadorHallazgos.Info: TInfoClasificacion;
begin
  GCerrojo.Enter;
  try
    Result := GInfo;
  finally
    GCerrojo.Leave;
  end;
  if Result.Estado = '' then
    Result.Estado := 'inactivo';
end;

class procedure TClasificadorHallazgos.Parar;
begin
  GCerrojo.Enter;
  try
    GParar := True;
  finally
    GCerrojo.Leave;
  end;
end;

class function TClasificadorHallazgos.Esperar(AMilisegundos: Cardinal): Boolean;
begin
  Result := not EnMarcha;
  while (not Result) and (AMilisegundos > 0) do
  begin
    Sleep(20);
    if AMilisegundos > 20 then
      Dec(AMilisegundos, 20)
    else
      AMilisegundos := 0;
    Result := not EnMarcha;
  end;
end;

class function TClasificadorHallazgos.Iniciar(ATrabajoId: Integer; const ANombreTrabajo: string;
  const AProveedor: IProveedorDecision; AMaximo: Integer; AConfianzaMinima: Double; out AMotivo: string): Boolean;
begin
  Result := IniciarPorDetector(ATrabajoId, ANombreTrabajo, AProveedor, AMaximo, AConfianzaMinima, '', AMotivo);
end;

class function TClasificadorHallazgos.IniciarPorDetector(ATrabajoId: Integer; const ANombreTrabajo: string;
  const AProveedor: IProveedorDecision; AMaximo: Integer; AConfianzaMinima: Double; const ATipo: string;
  out AMotivo: string): Boolean;
var
  LLista: TArray<THallazgoRegistro>;
  LHilo: TThread;
begin
  Result := False;
  AMotivo := '';
  if AProveedor = nil then
  begin
    AMotivo := Tr('No hay modelo de decisión: activa SemanticaActiva=1 y DecisionActiva=1.');
    Exit;
  end;
  if EnMarcha then
  begin
    AMotivo := TrF('Ya hay una clasificación en marcha (%s).', [Info.Trabajo]);
    Exit;
  end;
  LLista := THallazgos.PorClasificar(ATrabajoId, AMaximo, ATipo);
  if Length(LLista) = 0 then
  begin
    if ATipo = '' then
      AMotivo := TrF('No hay hallazgos vigentes sin clasificar en «%s».', [ANombreTrabajo])
    else
      AMotivo := TrF('No hay hallazgos vigentes sin clasificar de «%s» en «%s».', [ATipo, ANombreTrabajo]);
    Exit;
  end;
  GCerrojo.Enter;
  try
    GInfo := Default(TInfoClasificacion);
    GInfo.Estado := 'en marcha';
    GInfo.TrabajoId := ATrabajoId;
    GInfo.Trabajo := ANombreTrabajo;
    GInfo.Modelo := AProveedor.NombreModelo;
    GInfo.Previstos := Integer(Length(LLista));
    GInfo.Inicio := Now;
    GParar := False;
  finally
    GCerrojo.Leave;
  end;
  LHilo := TThread.CreateAnonymousThread(
    procedure
    var
      LHallazgo: THallazgoRegistro;
      LEleccion: TEleccionDecision;
      LEstado, LError: string;
    begin
      LEstado := 'terminado';
      LError := '';
      try
        for LHallazgo in LLista do
        begin
          GCerrojo.Enter;
          try
            if GParar then
            begin
              LEstado := 'cancelado';
              Break;
            end;
          finally
            GCerrojo.Leave;
          end;
          try
            // La llamada al modelo va sin ningún cerrojo de la base tomado.
            LEleccion := Clasificar(AProveedor, LHallazgo);
            THallazgos.GuardarCategoria(LHallazgo.Id, LEleccion.Opcion, LEleccion.Confianza, AProveedor.NombreModelo);
          except
            on E: Exception do
            begin
              // El modelo falló: se para, y lo ya clasificado se queda. Al volver a lanzarlo sigue con lo que falte.
              LEstado := 'detenido';
              LError := '#' + IntToStr(LHallazgo.Id) + ': ' + E.Message;
              TErrores.Registrar('ollama', ATrabajoId, LHallazgo.Ruta, 'Clasificar hallazgos: ' + E.Message);
              Break;
            end;
          end;
          GCerrojo.Enter;
          try
            Inc(GInfo.Hechos);
            if LEleccion.Confianza < AConfianzaMinima then
              Inc(GInfo.Dudosos);
          finally
            GCerrojo.Leave;
          end;
        end;
      finally
        GCerrojo.Enter;
        try
          GInfo.Estado := LEstado;
          GInfo.Error := LError;
          GInfo.Fin := Now;
        finally
          GCerrojo.Leave;
        end;
      end;
    end);
  LHilo.FreeOnTerminate := True;
  LHilo.Start;
  Result := True;
end;

initialization
  GCerrojo := TCriticalSection.Create;

finalization
  GCerrojo.Free;

end.
