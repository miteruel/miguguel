// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Semantica.PurezaRutinas;

// Etiqueta cada rutina de los .pas de un trabajo como pura, lee_estado o efectos con un modelo de decisión, que lee el código
// entero de la rutina (de su cabecera a su «end;»). En la prueba de evaluacion\decision, d1:3b acertó 30 de 32. Corre en un
// hilo aparte, de una en una: primero busca las rutinas que no están clasificadas con su código actual (las que solo se
// movieron reutilizan su clase sin llamar al modelo) y se detiene, sin perder lo hecho, si el modelo falla.

interface

uses
  System.SysUtils,
  MiGuguel.Semantica.Interfaces;

type
  /// <summary>Una rutina del índice con su código, lista para clasificar.</summary>
  TRutinaCandidata = record
    Ruta: string;
    Rutina: string;
    Linea: Integer;
    Codigo: string;
    Hash: string;
  end;

  TInfoPureza = record
    /// <summary>inactivo, buscando, en marcha, terminado, detenido (por error) o cancelado.</summary>
    Estado: string;
    TrabajoId: Integer;
    Trabajo: string;
    Modelo: string;
    /// <summary>Rutinas que hay que mandar al modelo en esta pasada.</summary>
    Previstas: Integer;
    Hechas: Integer;
    /// <summary>Rutinas que solo se movieron: se les puso la clase de antes sin llamar al modelo.</summary>
    Reutilizadas: Integer;
    /// <summary>Clasificadas con una confianza menor que la mínima.</summary>
    Dudosas: Integer;
    /// <summary>Rutinas saltadas: demasiado largas, archivo ilegible o respuesta que no es una de las tres clases.</summary>
    Omitidas: Integer;
    Inicio: TDateTime;
    Fin: TDateTime;
    Error: string;
  end;

  TClasificadorPureza = class sealed
  public const
    /// <summary>Una rutina más larga no se manda al modelo: no cabe bien en su contexto y su clase es casi siempre «efectos».</summary>
    MaxCaracteres = 8000;
  public
    /// <summary>Las tres clases como opciones de la elección, con la descripción que lee el modelo.</summary>
    class function Opciones: TArray<TOpcionDecision>; static;
    /// <summary>Texto que se da al modelo: el código de la rutina.</summary>
    class function Estado(const ACodigo: string): string; static;
    /// <summary>Hash del código de una rutina: cambia si cambia el texto, no si la rutina se mueve.</summary>
    class function HashCodigo(const ACodigo: string): string; static;
    /// <summary>
    /// Rutinas (procedure, function, constructor, destructor con cuerpo) de los .pas del trabajo, sin vendor, que no están
    /// clasificadas con su código actual, hasta ALimite. Las que solo se movieron se guardan con su clase de antes, sin modelo
    /// (AReutilizadas); las de más de MaxCaracteres o de archivos ilegibles se saltan (AOmitidas).
    /// </summary>
    class function Candidatas(ATrabajoId, ALimite: Integer; out AReutilizadas, AOmitidas: Integer): TArray<TRutinaCandidata>; static;
    /// <summary>
    /// Pregunta al modelo la clase de una rutina. Opcion vacía si responde algo que no es una de las tres. Una excepción del
    /// proveedor se propaga.
    /// </summary>
    class function Clasificar(const AProveedor: IProveedorDecision; const ACodigo: string): TEleccionDecision; static;
    /// <summary>
    /// Lanza en segundo plano la clasificación de hasta AMaximo rutinas del trabajo. False con el motivo si ya hay una en
    /// marcha o no hay modelo. Si no queda nada que clasificar, termina enseguida y lo dice su estado.
    /// </summary>
    class function Iniciar(ATrabajoId: Integer; const ANombreTrabajo: string; const AProveedor: IProveedorDecision;
      AMaximo: Integer; AConfianzaMinima: Double; out AMotivo: string): Boolean; static;
    class function Info: TInfoPureza; static;
    class function EnMarcha: Boolean; static;
    /// <summary>Pide parar. El hilo termina al acabar la rutina en curso.</summary>
    class procedure Parar; static;
    /// <summary>Espera a que acabe el hilo (para pruebas y para cerrar). True si acabó antes del plazo.</summary>
    class function Esperar(AMilisegundos: Cardinal): Boolean; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.Generics.Collections,
  System.Hash,
  System.IOUtils,
  System.SyncObjs,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Ambito,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Errores,
  MiGuguel.Datos.Pureza,
  MiGuguel.Semantica.Prompts;

type
  TRutinaIndice = record
    Ruta: string;
    Rutina: string;
    Inicio: Integer;
    Fin: Integer;
  end;

var
  GCerrojo: TCriticalSection;
  GInfo: TInfoPureza;
  GParar: Boolean;

function Opcion(const AId, ADescripcion: string): TOpcionDecision;
begin
  Result.Id := AId;
  Result.Descripcion := ADescripcion;
end;

class function TClasificadorPureza.Opciones: TArray<TOpcionDecision>;
begin
  // Las descripciones son las del experimento de evaluacion\decision (tools\experimento-pureza.ps1).
  Result := TArray<TOpcionDecision>.Create(
    Opcion(TPurezaRutinas.ClasePura, 'Solo usa sus parámetros y variables locales: no lee ni cambia nada de fuera de la función.'),
    Opcion(TPurezaRutinas.ClaseLeeEstado, 'Lee algo de fuera (campos del objeto, variables globales, el reloj, ficheros o la ' +
      'base de datos) pero no lo cambia.'),
    Opcion(TPurezaRutinas.ClaseEfectos, 'Cambia algo de fuera: campos del objeto, variables globales, ficheros, la base de ' +
      'datos o el estado de otro objeto.'));
end;

class function TClasificadorPureza.Estado(const ACodigo: string): string;
begin
  Result := 'Función de una unidad Pascal (Delphi):' + sLineBreak + sLineBreak + ACodigo;
end;

class function TClasificadorPureza.HashCodigo(const ACodigo: string): string;
var
  LHash: THashSHA2;
begin
  LHash := THashSHA2.Create;
  LHash.Update(TEncoding.UTF8.GetBytes(ACodigo));
  Result := LowerCase(LHash.HashAsString);
end;

class function TClasificadorPureza.Clasificar(const AProveedor: IProveedorDecision; const ACodigo: string): TEleccionDecision;
begin
  Result := AProveedor.Elegir(Estado(ACodigo), TCatalogoPrompts.Texto(TCatalogoPrompts.DecisionPureza), Opciones);
  Result.Opcion := LowerCase(Trim(Result.Opcion));
  if not TPurezaRutinas.ClaseValida(Result.Opcion) then
  begin
    Result.Opcion := '';
    Result.Confianza := 0;
  end;
end;

/// <summary>Rutinas con cuerpo de los .pas del trabajo, sin vendor, por archivo y línea.</summary>
function RutinasDelIndice(ATrabajoId: Integer): TArray<TRutinaIndice>;
var
  LConsulta: TFDQuery;
  LLista: TList<TRutinaIndice>;
  LRutina: TRutinaIndice;
begin
  LLista := TList<TRutinaIndice>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      // linea_fin > linea_inicio: la implementación, no la declaración de una línea en la interfaz.
      LConsulta.Open('SELECT a.ruta, s.nombre, s.linea_inicio, s.linea_fin FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
        'WHERE a.trabajo_id = ? AND LOWER(a.extension) = ''pas'' AND s.tipo IN (''procedure'', ''function'', ''constructor'', ' +
        '''destructor'') AND s.linea_fin > s.linea_inicio' + TAmbito.SqlSinVendor('a') + ' ORDER BY a.ruta, s.linea_inicio',
        [ATrabajoId]);
      while not LConsulta.Eof do
      begin
        LRutina.Ruta := LConsulta.Fields[0].AsString;
        LRutina.Rutina := LConsulta.Fields[1].AsString;
        LRutina.Inicio := LConsulta.Fields[2].AsInteger;
        LRutina.Fin := LConsulta.Fields[3].AsInteger;
        LLista.Add(LRutina);
        LConsulta.Next;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TClasificadorPureza.Candidatas(ATrabajoId, ALimite: Integer; out AReutilizadas,
  AOmitidas: Integer): TArray<TRutinaCandidata>;
var
  LRutinas: TArray<TRutinaIndice>;
  LRutina: TRutinaIndice;
  LGuardadas: TArray<TPurezaRutina>;
  LGuardada: TPurezaRutina;
  LPorLinea: TDictionary<string, string>;
  LPorHash: TDictionary<string, TPurezaRutina>;
  LElegidas: TList<TRutinaCandidata>;
  LCandidata: TRutinaCandidata;
  LRutaActual, LHashGuardado: string;
  LLineas: TArray<string>;
  LLegible: Boolean;
  I: Integer;
  LTexto: TStringBuilder;
begin
  AReutilizadas := 0;
  AOmitidas := 0;
  LRutinas := RutinasDelIndice(ATrabajoId);
  LGuardadas := TPurezaRutinas.DelTrabajo(ATrabajoId);
  LPorLinea := TDictionary<string, string>.Create;
  LPorHash := TDictionary<string, TPurezaRutina>.Create;
  LElegidas := TList<TRutinaCandidata>.Create;
  LTexto := TStringBuilder.Create;
  try
    // Lo ya clasificado, de una vez: por (ruta, rutina, línea) para saber si está al día, y por (ruta, rutina, hash) para
    // reutilizarlo si la rutina solo se movió.
    for LGuardada in LGuardadas do
    begin
      LPorLinea.AddOrSetValue(LowerCase(LGuardada.Ruta) + '|' + LGuardada.Rutina + '|' + IntToStr(LGuardada.Linea),
        LGuardada.HashCodigo);
      LPorHash.AddOrSetValue(LowerCase(LGuardada.Ruta) + '|' + LGuardada.Rutina + '|' + LGuardada.HashCodigo, LGuardada);
    end;
    LRutaActual := '';
    LLegible := False;
    for LRutina in LRutinas do
    begin
      if LElegidas.Count >= ALimite then
        Break;
      // Cada archivo se lee una vez; las rutinas vienen ordenadas por archivo.
      if not SameText(LRutina.Ruta, LRutaActual) then
      begin
        LRutaActual := LRutina.Ruta;
        try
          LLineas := TFile.ReadAllLines(LRutina.Ruta);
          LLegible := True;
        except
          LLineas := nil;
          LLegible := False;
        end;
      end;
      if (not LLegible) or (LRutina.Inicio < 1) or (LRutina.Fin > Length(LLineas)) then
      begin
        Inc(AOmitidas);
        Continue;
      end;
      LTexto.Clear;
      for I := LRutina.Inicio to LRutina.Fin do
      begin
        if I > LRutina.Inicio then
          LTexto.Append(sLineBreak);
        LTexto.Append(LLineas[I - 1]);
      end;
      if LTexto.Length > MaxCaracteres then
      begin
        Inc(AOmitidas);
        Continue;
      end;
      LCandidata.Ruta := LRutina.Ruta;
      LCandidata.Rutina := LRutina.Rutina;
      LCandidata.Linea := LRutina.Inicio;
      LCandidata.Codigo := LTexto.ToString;
      LCandidata.Hash := HashCodigo(LCandidata.Codigo);
      if LPorLinea.TryGetValue(LowerCase(LCandidata.Ruta) + '|' + LCandidata.Rutina + '|' + IntToStr(LCandidata.Linea),
        LHashGuardado) and (LHashGuardado = LCandidata.Hash) then
        Continue;
      if LPorHash.TryGetValue(LowerCase(LCandidata.Ruta) + '|' + LCandidata.Rutina + '|' + LCandidata.Hash, LGuardada) then
      begin
        // Mismo código en otra línea: la rutina se movió. Se reutiliza su clase sin llamar al modelo.
        TPurezaRutinas.Guardar(ATrabajoId, LCandidata.Ruta, LCandidata.Rutina, LCandidata.Linea, LCandidata.Hash,
          LGuardada.Clase, LGuardada.Confianza, LGuardada.Modelo);
        Inc(AReutilizadas);
        Continue;
      end;
      LElegidas.Add(LCandidata);
    end;
    Result := LElegidas.ToArray;
  finally
    LTexto.Free;
    LElegidas.Free;
    LPorHash.Free;
    LPorLinea.Free;
  end;
end;

class function TClasificadorPureza.EnMarcha: Boolean;
begin
  GCerrojo.Enter;
  try
    Result := (GInfo.Estado = 'en marcha') or (GInfo.Estado = 'buscando');
  finally
    GCerrojo.Leave;
  end;
end;

class function TClasificadorPureza.Info: TInfoPureza;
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

class procedure TClasificadorPureza.Parar;
begin
  GCerrojo.Enter;
  try
    GParar := True;
  finally
    GCerrojo.Leave;
  end;
end;

class function TClasificadorPureza.Esperar(AMilisegundos: Cardinal): Boolean;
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

class function TClasificadorPureza.Iniciar(ATrabajoId: Integer; const ANombreTrabajo: string;
  const AProveedor: IProveedorDecision; AMaximo: Integer; AConfianzaMinima: Double; out AMotivo: string): Boolean;
var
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
    AMotivo := TrF('Ya hay una clasificación de pureza en marcha (%s).', [Info.Trabajo]);
    Exit;
  end;
  GCerrojo.Enter;
  try
    GInfo := Default(TInfoPureza);
    GInfo.Estado := 'buscando';
    GInfo.TrabajoId := ATrabajoId;
    GInfo.Trabajo := ANombreTrabajo;
    GInfo.Modelo := AProveedor.NombreModelo;
    GInfo.Inicio := Now;
    GParar := False;
  finally
    GCerrojo.Leave;
  end;
  LHilo := TThread.CreateAnonymousThread(
    procedure
    var
      LLista: TArray<TRutinaCandidata>;
      LCandidata: TRutinaCandidata;
      LEleccion: TEleccionDecision;
      LReutilizadas, LOmitidas: Integer;
      LEstado, LError: string;
    begin
      LEstado := 'terminado';
      LError := '';
      try
        try
          // Buscar lo pendiente lee los archivos: se hace aquí, no en la petición que lo lanza.
          LLista := Candidatas(ATrabajoId, AMaximo, LReutilizadas, LOmitidas);
          GCerrojo.Enter;
          try
            GInfo.Estado := 'en marcha';
            GInfo.Previstas := Integer(Length(LLista));
            GInfo.Reutilizadas := LReutilizadas;
            GInfo.Omitidas := LOmitidas;
          finally
            GCerrojo.Leave;
          end;
          for LCandidata in LLista do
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
            // La llamada al modelo va sin ningún cerrojo de la base tomado.
            LEleccion := Clasificar(AProveedor, LCandidata.Codigo);
            if LEleccion.Opcion <> '' then
              TPurezaRutinas.Guardar(ATrabajoId, LCandidata.Ruta, LCandidata.Rutina, LCandidata.Linea, LCandidata.Hash,
                LEleccion.Opcion, LEleccion.Confianza, AProveedor.NombreModelo);
            GCerrojo.Enter;
            try
              if LEleccion.Opcion = '' then
                Inc(GInfo.Omitidas)
              else
              begin
                Inc(GInfo.Hechas);
                if LEleccion.Confianza < AConfianzaMinima then
                  Inc(GInfo.Dudosas);
              end;
            finally
              GCerrojo.Leave;
            end;
          end;
        except
          on E: Exception do
          begin
            // El modelo falló: se para, y lo ya clasificado se queda. Al volver a lanzarlo sigue con lo que falte.
            LEstado := 'detenido';
            LError := E.Message;
            TErrores.Registrar('ollama', ATrabajoId, '', 'Pureza de rutinas: ' + E.Message);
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
