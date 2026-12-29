// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Estructuras.Preguntas;

// Preguntas en lenguaje natural sobre un CSV. El modelo traduce la pregunta a una consulta en JSON (validada y ejecutada
// por MiGuguel.Estructuras.Consulta) y después comenta la tabla de resultados. Las preguntas se responden en segundo plano:
// cada trabajo tiene un identificador y se consulta su estado hasta que termina.

interface

uses
  System.SysUtils,
  MiGuguel.Estructuras.Consulta,
  MiGuguel.Estructuras.Perfil,
  MiGuguel.Semantica.Interfaces;

type
  TRespuestaCsv = record
    Pregunta: string;
    /// <summary>Descripción legible de la consulta que se ejecutó.</summary>
    Consulta: string;
    Tabla: TTablaCsv;
    /// <summary>Comentario del modelo sobre la tabla. Vacío si el modelo no contestó.</summary>
    Narrativa: string;
    /// <summary>Motivo por el que no se pudo responder; vacío si la respuesta es válida.</summary>
    Error: string;
  end;

  TEstadoTrabajoCsv = (etNoExiste, etEnCurso, etTerminado);

  TPreguntasCsv = class sealed
  public
    /// <summary>Responde una pregunta, en el hilo que llama. Requiere un proveedor con respuesta JSON (Ollama).</summary>
    class function Responder(const AProveedor: IProveedorChat; const APerfil: TInformePerfil;
      const ACabecera: TArray<string>; const AFilas: TArray<TArray<string>>; const APregunta: string): TRespuestaCsv; static;
    /// <summary>Lanza la pregunta en segundo plano y devuelve su identificador.</summary>
    class function Lanzar(const AProveedor: IProveedorChat; const APerfil: TInformePerfil;
      const ACabecera: TArray<string>; const AFilas: TArray<TArray<string>>; const APregunta: string): string; static;
    /// <summary>Estado de un trabajo lanzado; si ha terminado, ARespuesta trae el resultado.</summary>
    class function Estado(const AId: string; out ARespuesta: TRespuestaCsv): TEstadoTrabajoCsv; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.DateUtils,
  System.Generics.Collections,
  System.SyncObjs;

const
  SistemaConsulta =
    'Traduces una pregunta sobre una tabla en una consulta. Responde solo con el JSON pedido. Usa los nombres de columna ' +
    'exactamente como aparecen en el perfil. operacion: contar (número de filas), sumar, media, minimo o maximo; estas ' +
    'tres últimas solo con columnas numéricas. Si no hay agrupación o filtro, deja la cadena vacía.';
  SistemaNarrativa =
    'Respondes en {idioma}, en como mucho tres frases, a partir de la tabla de resultados. No inventes cifras que no ' +
    'estén en la tabla.';
  MinutosConservados = 30;

type
  TTrabajoCsv = class
  public
    Estado: TEstadoTrabajoCsv;
    Respuesta: TRespuestaCsv;
    Creado: TDateTime;
  end;

var
  GTrabajos: TObjectDictionary<string, TTrabajoCsv>;
  GCerrojo: TCriticalSection;

class function TPreguntasCsv.Responder(const AProveedor: IProveedorChat; const APerfil: TInformePerfil;
  const ACabecera: TArray<string>; const AFilas: TArray<TArray<string>>; const APregunta: string): TRespuestaCsv;
var
  LJson: IProveedorChatJson;
  LTexto, LError, LPreguntaModelo, LTablaTexto: string;
  LConsulta: TConsultaCsv;
begin
  Result := Default(TRespuestaCsv);
  Result.Pregunta := APregunta;
  if not Supports(AProveedor, IProveedorChatJson, LJson) then
  begin
    Result.Error := Tr('Las preguntas con IA requieren el proveedor Ollama (ProveedorChat=ollama).');
    Exit;
  end;

  // El perfil y la pregunta van en el mensaje del usuario, no en el sistema: así el saneador los envuelve como datos.
  LPreguntaModelo := 'Perfil de la tabla:' + sLineBreak + TConsultasCsv.DescribirPerfil(APerfil) + sLineBreak +
    'Pregunta: ' + APregunta;
  try
    LTexto := LJson.ResponderJson(SistemaConsulta, LPreguntaModelo, TConsultasCsv.EsquemaJson);
  except
    on E: Exception do
    begin
      Result.Error := TrF('El modelo no respondió: %s', [E.Message]);
      Exit;
    end;
  end;

  if not TConsultasCsv.Parsear(LTexto, APerfil, LConsulta, LError) then
  begin
    Result.Error := TrF('No pude convertir la pregunta en una consulta sobre estas columnas: %s.', [LError]);
    Exit;
  end;

  Result.Consulta := TConsultasCsv.Describir(LConsulta);
  Result.Tabla := TConsultasCsv.Ejecutar(ACabecera, AFilas, LConsulta);

  // El comentario es opcional: si el modelo falla, la tabla se muestra igualmente.
  LTablaTexto := TConsultasCsv.TablaComoTexto(Result.Tabla);
  try
    Result.Narrativa := Trim(AProveedor.Responder(TIdioma.ParaModelo(SistemaNarrativa), 'Pregunta: ' + APregunta + sLineBreak +
      'Tabla de resultados:' + sLineBreak + LTablaTexto));
  except
    on Exception do
      Result.Narrativa := '';
  end;
end;

class function TPreguntasCsv.Lanzar(const AProveedor: IProveedorChat; const APerfil: TInformePerfil;
  const ACabecera: TArray<string>; const AFilas: TArray<TArray<string>>; const APregunta: string): string;
var
  LId: string;
  LTrabajo: TTrabajoCsv;
  LHilo: TThread;
  LAhora: TDateTime;
  LCaducados: TList<string>;
  LClave: string;
begin
  LId := StringReplace(StringReplace(TGUID.NewGuid.ToString, '{', '', [rfReplaceAll]), '}', '', [rfReplaceAll]);
  LAhora := Now;
  LTrabajo := TTrabajoCsv.Create;
  LTrabajo.Estado := etEnCurso;
  LTrabajo.Creado := LAhora;
  GCerrojo.Enter;
  try
    // Se descartan los trabajos terminados hace más de un rato, para que el registro no crezca sin fin.
    LCaducados := TList<string>.Create;
    try
      for LClave in GTrabajos.Keys do
        if (GTrabajos[LClave].Estado = etTerminado) and (MinutesBetween(LAhora, GTrabajos[LClave].Creado) > MinutosConservados) then
          LCaducados.Add(LClave);
      for LClave in LCaducados do
        GTrabajos.Remove(LClave);
    finally
      LCaducados.Free;
    end;
    GTrabajos.Add(LId, LTrabajo);
  finally
    GCerrojo.Leave;
  end;

  LHilo := TThread.CreateAnonymousThread(
    procedure
    var
      LRespuesta: TRespuestaCsv;
    begin
      try
        LRespuesta := TPreguntasCsv.Responder(AProveedor, APerfil, ACabecera, AFilas, APregunta);
      except
        on E: Exception do
          LRespuesta.Error := TrF('Error inesperado: %s', [E.Message]);
      end;
      GCerrojo.Enter;
      try
        LTrabajo.Respuesta := LRespuesta;
        LTrabajo.Estado := etTerminado;
      finally
        GCerrojo.Leave;
      end;
    end);
  LHilo.FreeOnTerminate := True;
  LHilo.Start;
  Result := LId;
end;

class function TPreguntasCsv.Estado(const AId: string; out ARespuesta: TRespuestaCsv): TEstadoTrabajoCsv;
var
  LTrabajo: TTrabajoCsv;
begin
  ARespuesta := Default(TRespuestaCsv);
  Result := etNoExiste;
  GCerrojo.Enter;
  try
    if GTrabajos.TryGetValue(AId, LTrabajo) then
    begin
      Result := LTrabajo.Estado;
      ARespuesta := LTrabajo.Respuesta;
    end;
  finally
    GCerrojo.Leave;
  end;
end;

initialization
  GTrabajos := TObjectDictionary<string, TTrabajoCsv>.Create([doOwnsValues]);
  GCerrojo := TCriticalSection.Create;

finalization
  FreeAndNil(GTrabajos);
  GCerrojo.Free;

end.
