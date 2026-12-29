// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Semantica.HallazgosIA;

// Productor de IA del índice de hallazgos. Pide a un modelo de chat que revise cada unidad y anota lo que encuentra, pero
// con tres cautelas: (1) solo se analizan las unidades cuyo hash cambió desde la última vez, así que se puede parar y
// retomar sin repetir; (2) un hallazgo solo entra si su cita existe de verdad en el archivo (el modelo puede inventar);
// (3) la confianza que declare el modelo se recorta a «media»: un modelo no se da a sí mismo «alta». Corre en un hilo
// aparte, con topes de unidades y de tamaño, y se detiene (sin perder lo ya guardado) si el proveedor falla.

interface

uses
  System.SysUtils,
  MiGuguel.Datos.Hallazgos,
  MiGuguel.Semantica.Interfaces;

type
  /// <summary>Un hallazgo tal como lo dice el modelo, antes de comprobarlo contra el archivo.</summary>
  THallazgoDeModelo = record
    Linea: Integer;
    Tipo: string;
    Severidad: string;
    Confianza: string;
    Texto: string;
    Cita: string;
  end;

  TInfoProcesoHallazgosIA = record
    /// <summary>inactivo, en marcha, terminado, detenido (por error) o cancelado.</summary>
    Estado: string;
    TrabajoId: Integer;
    Trabajo: string;
    Modelo: string;
    /// <summary>Unidades que hay que analizar en esta pasada (con el tope ya aplicado).</summary>
    Previstas: Integer;
    Hechas: Integer;
    /// <summary>Unidades que se saltó (demasiado grandes o ilegibles).</summary>
    Omitidas: Integer;
    Guardados: Integer;
    /// <summary>Hallazgos del modelo que se descartaron porque su cita no está en el archivo.</summary>
    Descartados: Integer;
    Inicio: TDateTime;
    Fin: TDateTime;
    Error: string;
  end;

  /// <summary>Un tramo de una unidad que cabe en una llamada al modelo: sus líneas (desde 1) y el texto con cada línea numerada.</summary>
  TTrozoCodigo = record
    Inicio: Integer;
    Fin: Integer;
    Texto: string;
  end;

  THallazgosIA = class sealed
  public const
    /// <summary>Hallazgos que se aceptan de una unidad: el modelo que lista veinte cosas inventa.</summary>
    MaxPorUnidad = 8;
    /// <summary>Tramos como máximo por unidad (cada uno es una llamada al modelo). Una unidad más larga se omite.</summary>
    MaxTrozos = 6;
    /// <summary>La cita tiene que tener al menos tantos caracteres significativos para poder comprobarse.</summary>
    MinCita = 6;
  public
    /// <summary>Saca la lista de hallazgos de la respuesta de un modelo: un array JSON, con o sin vallas de código ni prosa alrededor.</summary>
    class function Parsear(const ARespuesta: string): TArray<THallazgoDeModelo>; static;
    /// <summary>
    /// Busca la cita en las líneas del archivo. Devuelve False si no está: el hallazgo se descarta. ALinea es la línea
    /// en que está de verdad (la más cercana a ALineaDicha si hay varias).
    /// </summary>
    class function LocalizarCita(const ALineas: TArray<string>; const ACita: string; ALineaDicha: Integer;
      out ALinea: Integer): Boolean; static;
    /// <summary>
    /// Parte las líneas en tramos consecutivos de como mucho AMaxCaracteres (con los números de línea), cortando siempre entre
    /// líneas. Así una unidad grande se revisa por partes en lugar de omitirse. Una línea más larga que el tope se recorta.
    /// </summary>
    class function Trocear(const ALineas: TArray<string>; AMaxCaracteres: Integer): TArray<TTrozoCodigo>; static;
    /// <summary>
    /// Analiza una unidad con el modelo y guarda lo que pasa las comprobaciones. Devuelve vacío si se analizó, o el motivo de
    /// que se omitiera. Una excepción del proveedor se propaga: quien llama decide.
    /// </summary>
    class function AnalizarUnidad(const AProveedor: IProveedorChat; ATrabajoId: Integer; const ARuta, AHash: string;
      AMaxCaracteres: Integer; out AGuardados, ADescartados: Integer): string; static;
    /// <summary>
    /// Lanza el análisis en segundo plano de las unidades de un trabajo que no se han analizado con su hash actual, hasta
    /// AMaxUnidades. False con el motivo si ya hay uno en marcha.
    /// </summary>
    class function Iniciar(ATrabajoId: Integer; const ANombreTrabajo: string; const AProveedor: IProveedorChat;
      AMaxUnidades, AMaxCaracteres: Integer; out AMotivo: string): Boolean; static;
    class function Info: TInfoProcesoHallazgosIA; static;
    class function EnMarcha: Boolean; static;
    /// <summary>Pide parar. El hilo termina al acabar la unidad en curso.</summary>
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
  System.JSON,
  System.StrUtils,
  System.SyncObjs,
  System.DateUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Ambito,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Errores,
  MiGuguel.Semantica.Prompts;

type
  TCandidata = record
    Ruta: string;
    Hash: string;
  end;

var
  GCerrojo: TCriticalSection;
  GInfo: TInfoProcesoHallazgosIA;
  GParar: Boolean;
  GHilo: TThread;

function Normalizar(const ATexto: string): string;
var
  LCaracter: Char;
  LEspacio: Boolean;
  LSalida: TStringBuilder;
begin
  LSalida := TStringBuilder.Create;
  try
    LEspacio := True;
    for LCaracter in LowerCase(ATexto) do
      if CharInSet(LCaracter, [' ', #9, #10, #13]) then
      begin
        if not LEspacio then
          LSalida.Append(' ');
        LEspacio := True;
      end
      else
      begin
        LSalida.Append(LCaracter);
        LEspacio := False;
      end;
    Result := Trim(LSalida.ToString);
  finally
    LSalida.Free;
  end;
end;

/// <summary>Slug en minúsculas con guion bajo (a-z, 0-9, _), hasta 40 caracteres; «otro» si no queda nada.</summary>
function Slug(const ATexto: string): string;
var
  LCaracter: Char;
  LSalida: TStringBuilder;
begin
  LSalida := TStringBuilder.Create;
  try
    for LCaracter in LowerCase(Trim(ATexto)) do
      if CharInSet(LCaracter, ['a'..'z', '0'..'9']) then
        LSalida.Append(LCaracter)
      else if (LCaracter = '_') or (LCaracter = ' ') or (LCaracter = '-') then
        LSalida.Append('_');
    Result := Copy(LSalida.ToString, 1, 40);
  finally
    LSalida.Free;
  end;
  if Result = '' then
    Result := 'otro';
end;

function CampoTexto(AObjeto: TJSONObject; const ANombre: string): string;
var
  LValor: TJSONValue;
begin
  Result := '';
  LValor := AObjeto.GetValue(ANombre);
  if LValor <> nil then
    Result := LValor.Value;
end;

class function THallazgosIA.Parsear(const ARespuesta: string): TArray<THallazgoDeModelo>;
var
  LTexto: string;
  LInicio, LFin, I: Integer;
  LValor: TJSONValue;
  LLista: TJSONArray;
  LItem: TJSONValue;
  LObjeto: TJSONObject;
  LDevueltos: TList<THallazgoDeModelo>;
  LHallazgo: THallazgoDeModelo;
begin
  Result := nil;
  LTexto := ARespuesta;
  // Un modelo suele envolver el JSON en una valla de código o en una frase: se toma desde el primer «[» hasta el último «]».
  LInicio := Pos('[', LTexto);
  LFin := LastDelimiter(']', LTexto);
  if (LInicio = 0) or (LFin <= LInicio) then
    Exit;
  LValor := nil;
  try
    try
      LValor := TJSONObject.ParseJSONValue(Copy(LTexto, LInicio, LFin - LInicio + 1));
    except
      LValor := nil;
    end;
    if not (LValor is TJSONArray) then
      Exit;
    LLista := TJSONArray(LValor);
    LDevueltos := TList<THallazgoDeModelo>.Create;
    try
      for I := 0 to LLista.Count - 1 do
      begin
        LItem := LLista.Items[I];
        if not (LItem is TJSONObject) then
          Continue;
        LObjeto := TJSONObject(LItem);
        LHallazgo := Default(THallazgoDeModelo);
        LHallazgo.Linea := StrToIntDef(CampoTexto(LObjeto, 'linea'), 0);
        LHallazgo.Tipo := CampoTexto(LObjeto, 'tipo');
        LHallazgo.Severidad := CampoTexto(LObjeto, 'severidad');
        LHallazgo.Confianza := CampoTexto(LObjeto, 'confianza');
        LHallazgo.Texto := Trim(CampoTexto(LObjeto, 'texto'));
        LHallazgo.Cita := Trim(CampoTexto(LObjeto, 'cita'));
        LDevueltos.Add(LHallazgo);
      end;
      Result := LDevueltos.ToArray;
    finally
      LDevueltos.Free;
    end;
  finally
    LValor.Free;
  end;
end;

class function THallazgosIA.LocalizarCita(const ALineas: TArray<string>; const ACita: string; ALineaDicha: Integer;
  out ALinea: Integer): Boolean;
var
  LCita, LTexto: string;
  I, LDistancia, LMejor: Integer;
begin
  Result := False;
  ALinea := 0;
  LCita := Normalizar(ACita);
  // Una cita demasiado corta («end;») está en todas partes y no prueba nada.
  if Length(LCita) < MinCita then
    Exit;
  LMejor := MaxInt;
  for I := 0 to Integer(High(ALineas)) do
  begin
    LTexto := Normalizar(ALineas[I]);
    if (LTexto <> '') and (Pos(LCita, LTexto) > 0) then
    begin
      LDistancia := Abs((I + 1) - ALineaDicha);
      if LDistancia < LMejor then
      begin
        LMejor := LDistancia;
        ALinea := I + 1;
        Result := True;
      end;
    end;
  end;
end;

class function THallazgosIA.Trocear(const ALineas: TArray<string>; AMaxCaracteres: Integer): TArray<TTrozoCodigo>;
var
  LTrozos: TList<TTrozoCodigo>;
  LTrozo: TTrozoCodigo;
  LSalida: TStringBuilder;
  LLinea: string;
  I: Integer;
begin
  LTrozos := TList<TTrozoCodigo>.Create;
  LSalida := TStringBuilder.Create;
  try
    LTrozo := Default(TTrozoCodigo);
    for I := 0 to Integer(High(ALineas)) do
    begin
      // Las líneas llevan su número para que el modelo pueda decir en cuál está lo que ve.
      LLinea := IntToStr(I + 1) + ': ' + ALineas[I] + sLineBreak;
      if Length(LLinea) > AMaxCaracteres then
        LLinea := Copy(LLinea, 1, AMaxCaracteres);
      if (LSalida.Length > 0) and (LSalida.Length + Length(LLinea) > AMaxCaracteres) then
      begin
        LTrozo.Texto := LSalida.ToString;
        LTrozos.Add(LTrozo);
        LSalida.Clear;
        LTrozo := Default(TTrozoCodigo);
      end;
      if LSalida.Length = 0 then
        LTrozo.Inicio := I + 1;
      LTrozo.Fin := I + 1;
      LSalida.Append(LLinea);
    end;
    if LSalida.Length > 0 then
    begin
      LTrozo.Texto := LSalida.ToString;
      LTrozos.Add(LTrozo);
    end;
    Result := LTrozos.ToArray;
  finally
    LSalida.Free;
    LTrozos.Free;
  end;
end;

class function THallazgosIA.AnalizarUnidad(const AProveedor: IProveedorChat; ATrabajoId: Integer; const ARuta, AHash: string;
  AMaxCaracteres: Integer; out AGuardados, ADescartados: Integer): string;
var
  LLineas: TArray<string>;
  LModelo: string;
  LTrozos: TArray<TTrozoCodigo>;
  LTrozo: TTrozoCodigo;
  LDelModelo: TList<THallazgoDeModelo>;
  LItem: THallazgoDeModelo;
  LNuevos: TList<THallazgoNuevo>;
  LNuevo: THallazgoNuevo;
  LLinea: Integer;
  LSeveridad, LConfianza: string;
begin
  AGuardados := 0;
  ADescartados := 0;
  Result := '';
  LModelo := AProveedor.NombreModelo;
  try
    LLineas := TFile.ReadAllLines(ARuta);
  except
    on E: Exception do
    begin
      Result := 'omitido: no se pudo leer (' + E.Message + ')';
      THallazgos.GuardarAnalisis(ATrabajoId, ARuta, THallazgos.FamiliaIa, AHash, LModelo, Result, nil);
      Exit;
    end;
  end;
  // Una unidad que no cabe en una llamada se revisa por tramos; solo se omite si harían falta demasiados.
  LTrozos := Trocear(LLineas, AMaxCaracteres);
  if Length(LTrozos) > MaxTrozos then
  begin
    Result := 'omitido: demasiado grande (' + IntToStr(Length(LLineas)) + ' líneas; harían falta ' + IntToStr(Length(LTrozos)) +
      ' tramos de ' + IntToStr(AMaxCaracteres) + ' caracteres y el tope es ' + IntToStr(MaxTrozos) + ')';
    THallazgos.GuardarAnalisis(ATrabajoId, ARuta, THallazgos.FamiliaIa, AHash, LModelo, Result, nil);
    Exit;
  end;
  LDelModelo := TList<THallazgoDeModelo>.Create;
  LNuevos := TList<THallazgoNuevo>.Create;
  try
    for LTrozo in LTrozos do
      // La llamada al modelo va sin ningún cerrojo de la base tomado: puede tardar.
      LDelModelo.AddRange(Parsear(AProveedor.Responder(TCatalogoPrompts.Texto(TCatalogoPrompts.HallazgosUnidad),
        'Unidad: ' + THallazgos.UnidadDe(ARuta) + IfThen(Length(LTrozos) > 1, ' (líneas ' + IntToStr(LTrozo.Inicio) + ' a ' +
        IntToStr(LTrozo.Fin) + ' de ' + IntToStr(Length(LLineas)) + '; solo este tramo)', '') + sLineBreak +
        'Código con el número de cada línea:' + sLineBreak + LTrozo.Texto)));
    for LItem in LDelModelo do
    begin
      if LNuevos.Count >= MaxPorUnidad then
      begin
        Inc(ADescartados);
        Continue;
      end;
      // La comprobación que importa: la cita tiene que estar en el archivo. Si no, el modelo se la inventó.
      if (LItem.Texto = '') or not LocalizarCita(LLineas, LItem.Cita, LItem.Linea, LLinea) then
      begin
        Inc(ADescartados);
        Continue;
      end;
      LSeveridad := LowerCase(Trim(LItem.Severidad));
      if (LSeveridad <> THallazgos.SeveridadInfo) and (LSeveridad <> THallazgos.SeveridadAviso) and
        (LSeveridad <> THallazgos.SeveridadGrave) then
        LSeveridad := THallazgos.SeveridadAviso;
      // Un modelo no se da a sí mismo «alta»: como mucho «media».
      LConfianza := LowerCase(Trim(LItem.Confianza));
      if LConfianza <> 'media' then
        LConfianza := 'baja';
      LNuevo.Fuente := 'ia:' + LModelo;
      LNuevo.Tipo := Slug(LItem.Tipo);
      LNuevo.Severidad := LSeveridad;
      LNuevo.Confianza := LConfianza;
      LNuevo.Linea := LLinea;
      LNuevo.Texto := LItem.Texto;
      LNuevo.Cita := Trim(LLineas[LLinea - 1]);
      LNuevos.Add(LNuevo);
    end;
    THallazgos.GuardarAnalisis(ATrabajoId, ARuta, THallazgos.FamiliaIa, AHash, LModelo, '', LNuevos.ToArray);
    AGuardados := Integer(LNuevos.Count);
  finally
    LNuevos.Free;
    LDelModelo.Free;
  end;
end;

/// <summary>Hash de un archivo para los que el índice no lo tiene.</summary>
function HashDeArchivo(const ARuta: string): string;
var
  LHash: THashSHA2;
begin
  LHash := THashSHA2.Create;
  LHash.Update(TFile.ReadAllBytes(ARuta));
  Result := LowerCase(LHash.HashAsString);
end;

/// <summary>Unidades .pas del trabajo cuyo último análisis de IA no es de su hash actual, hasta ALimite.</summary>
function Candidatas(ATrabajoId, ALimite: Integer): TArray<TCandidata>;
var
  LConsulta: TFDQuery;
  LTodas: TList<TCandidata>;
  LElegidas: TList<TCandidata>;
  LCandidata, LElegida: TCandidata;
  LHash: string;
begin
  LTodas := TList<TCandidata>.Create;
  LElegidas := TList<TCandidata>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT ruta, COALESCE(hash, '''') FROM archivos WHERE trabajo_id = ? AND LOWER(extension) = ''pas''' +
        TAmbito.SqlSinVendor('') + ' ORDER BY ruta', [ATrabajoId]);
      while not LConsulta.Eof do
      begin
        LCandidata.Ruta := LConsulta.Fields[0].AsString;
        LCandidata.Hash := LConsulta.Fields[1].AsString;
        LTodas.Add(LCandidata);
        LConsulta.Next;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    for LCandidata in LTodas do
    begin
      if not TFile.Exists(LCandidata.Ruta) then
        Continue;
      LHash := LCandidata.Hash;
      if LHash = '' then
        LHash := HashDeArchivo(LCandidata.Ruta);
      if THallazgos.AnalizadoCon(ATrabajoId, LCandidata.Ruta, THallazgos.FamiliaIa, LHash) then
        Continue;
      LElegida := LCandidata;
      LElegida.Hash := LHash;
      LElegidas.Add(LElegida);
      if LElegidas.Count >= ALimite then
        Break;
    end;
    Result := LElegidas.ToArray;
  finally
    LConsulta.Free;
    LElegidas.Free;
    LTodas.Free;
  end;
end;

class function THallazgosIA.EnMarcha: Boolean;
begin
  GCerrojo.Enter;
  try
    Result := GInfo.Estado = 'en marcha';
  finally
    GCerrojo.Leave;
  end;
end;

class function THallazgosIA.Info: TInfoProcesoHallazgosIA;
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

class procedure THallazgosIA.Parar;
begin
  GCerrojo.Enter;
  try
    GParar := True;
  finally
    GCerrojo.Leave;
  end;
end;

class function THallazgosIA.Esperar(AMilisegundos: Cardinal): Boolean;
var
  LHilo: TThread;
begin
  GCerrojo.Enter;
  try
    LHilo := GHilo;
  finally
    GCerrojo.Leave;
  end;
  if LHilo = nil then
    Exit(True);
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

class function THallazgosIA.Iniciar(ATrabajoId: Integer; const ANombreTrabajo: string; const AProveedor: IProveedorChat;
  AMaxUnidades, AMaxCaracteres: Integer; out AMotivo: string): Boolean;
var
  LLista: TArray<TCandidata>;
begin
  Result := False;
  AMotivo := '';
  if AProveedor = nil then
  begin
    AMotivo := Tr('No hay modelo de chat: activa SemanticaActiva=1 y configura el proveedor.');
    Exit;
  end;
  if EnMarcha then
  begin
    AMotivo := TrF('Ya hay un análisis de IA en marcha (%s).', [Info.Trabajo]);
    Exit;
  end;
  LLista := Candidatas(ATrabajoId, AMaxUnidades);
  GCerrojo.Enter;
  try
    GInfo := Default(TInfoProcesoHallazgosIA);
    GInfo.Estado := 'en marcha';
    GInfo.TrabajoId := ATrabajoId;
    GInfo.Trabajo := ANombreTrabajo;
    GInfo.Modelo := AProveedor.NombreModelo;
    GInfo.Previstas := Integer(Length(LLista));
    GInfo.Inicio := Now;
    GParar := False;
  finally
    GCerrojo.Leave;
  end;
  GHilo := TThread.CreateAnonymousThread(
    procedure
    var
      LCandidata: TCandidata;
      LGuardados, LDescartados: Integer;
      LResultado, LEstado, LError: string;
    begin
      LEstado := 'terminado';
      LError := '';
      try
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
          try
            LResultado := AnalizarUnidad(AProveedor, ATrabajoId, LCandidata.Ruta, LCandidata.Hash, AMaxCaracteres, LGuardados,
              LDescartados);
          except
            on E: Exception do
            begin
              // El proveedor falló: se para, y lo ya guardado se queda. Al volver a lanzarlo sigue por donde iba.
              LEstado := 'detenido';
              LError := THallazgos.UnidadDe(LCandidata.Ruta) + ': ' + E.Message;
              TErrores.Registrar('ollama', ATrabajoId, LCandidata.Ruta, 'Hallazgos IA: ' + E.Message);
              Break;
            end;
          end;
          GCerrojo.Enter;
          try
            Inc(GInfo.Hechas);
            if LResultado <> '' then
              Inc(GInfo.Omitidas);
            Inc(GInfo.Guardados, LGuardados);
            Inc(GInfo.Descartados, LDescartados);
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
  GHilo.FreeOnTerminate := True;
  GHilo.Start;
  Result := True;
end;

initialization
  GCerrojo := TCriticalSection.Create;

finalization
  GCerrojo.Free;

end.
