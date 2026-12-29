// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Semantica.ConsultasGrafo;

// Consulta por lotes orquestada con un grafo de MakerAI (TAIAgentManager) en tres pasos: preparar, procesar y
// consolidar. Los nodos son código normal y llaman al modelo a través de IProveedorChat, así que vale con cualquier
// proveedor. El estado durable es la propia carpeta: cada respuesta se guarda como .md y procesar salta las que ya
// existen, así que reanudar retoma sin repetir trabajo. El punto de control de MakerAI no se usa: el manager solo lo
// escribe al volver de todo el resto del grafo, y tras un fallo no llega a escribirse. Solo en el perfil completo: con
// -DSIN_MAKERAI, la unidad es un stub que no arrastra la biblioteca.

interface

uses
  System.SysUtils,
  MiGuguel.Semantica.Interfaces;

type
  TConsultaGrafo = class sealed
  public
    /// <summary>
    /// Lanza la consulta en un hilo y devuelve su carpeta dentro de consultas\. Con AReanudar (nombre de una carpeta
    /// de consulta-grafo anterior), retoma esa carpeta sin cambiar archivos ni prompt. Lanza EArgumentException si
    /// faltan datos o si el perfil no incluye el grafo.
    /// </summary>
    class function Lanzar(AChat: IProveedorChat; const ANombre, APrompt: string; const ARutas: TArray<string>;
      const AReanudar: string): string; static;
    /// <summary>True si este binario incluye el grafo de MakerAI.</summary>
    class function Disponible: Boolean; static;
  end;

implementation

{$IFNDEF SIN_MAKERAI}
uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.IOUtils,
  uMakerAi.Agents,
  MiGuguel.Indexador.Codificacion,
  MiGuguel.Semantica.Consultas;

type
  /// <summary>Pasos del grafo. Comparten el proveedor, el prompt, la carpeta y la lista de archivos.</summary>
  TPasosConsulta = class
  strict private
    FChat: IProveedorChat;
    FPrompt: string;
    FCarpeta: string;
    FRutas: TArray<string>;
    function NombreMd(AIndice: Integer): string;
    procedure Estado(const ATexto: string);
  public
    constructor Create(AChat: IProveedorChat; const APrompt, ACarpeta: string; const ARutas: TArray<string>);
    procedure Preparar(Node, BeforeNode: TAIAgentsNode; Link: TAIAgentsLink; Input: string; var Output: string);
    procedure Procesar(Node, BeforeNode: TAIAgentsNode; Link: TAIAgentsLink; Input: string; var Output: string);
    procedure Consolidar(Node, BeforeNode: TAIAgentsNode; Link: TAIAgentsLink; Input: string; var Output: string);
  end;

constructor TPasosConsulta.Create(AChat: IProveedorChat; const APrompt, ACarpeta: string; const ARutas: TArray<string>);
begin
  inherited Create;
  FChat := AChat;
  FPrompt := APrompt;
  FCarpeta := ACarpeta;
  FRutas := ARutas;
end;

function TPasosConsulta.NombreMd(AIndice: Integer): string;
begin
  Result := TPath.Combine(FCarpeta, Format('%.3d-%s.md', [AIndice + 1,
    TPath.GetFileNameWithoutExtension(FRutas[AIndice])]));
end;

procedure TPasosConsulta.Estado(const ATexto: string);
begin
  TConsultasLote.EscribirEstado(FCarpeta, ATexto);
end;

procedure TPasosConsulta.Preparar(Node, BeforeNode: TAIAgentsNode; Link: TAIAgentsLink; Input: string; var Output: string);
begin
  Estado('en curso: preparado');
  Output := 'preparado';
end;

procedure TPasosConsulta.Procesar(Node, BeforeNode: TAIAgentsNode; Link: TAIAgentsLink; Input: string; var Output: string);
var
  I: Integer;
  LTexto, LCuerpo, LRespuesta: string;
begin
  for I := 0 to Integer(Length(FRutas)) - 1 do
  begin
    // Ya hecho en una ejecución anterior: se salta.
    if TFile.Exists(NombreMd(I)) then
      Continue;
    Estado(Format('en curso %d/%d: %s', [I + 1, Integer(Length(FRutas)), ExtractFileName(FRutas[I])]));
    TDetectorCodificacion.Detectar(TFile.ReadAllBytes(FRutas[I]), LTexto);
    if Length(LTexto) > TConsultasLote.MaxCaracteresArchivo then
      LTexto := Copy(LTexto, 1, TConsultasLote.MaxCaracteresArchivo);
    LCuerpo := 'Archivo: ' + ExtractFileName(FRutas[I]) + sLineBreak + LTexto;
    // Un fallo aquí para el grafo: no se escribe el .md, así que al reanudar se vuelve a intentar este archivo.
    LRespuesta := FChat.Responder(FPrompt, LCuerpo);
    TFile.WriteAllText(NombreMd(I), '# ' + ExtractFileName(FRutas[I]) + sLineBreak + sLineBreak + LRespuesta,
      TEncoding.UTF8);
  end;
  Output := IntToStr(Length(FRutas)) + ' archivos';
end;

procedure TPasosConsulta.Consolidar(Node, BeforeNode: TAIAgentsNode; Link: TAIAgentsLink; Input: string; var Output: string);
var
  I, LHechos: Integer;
  LTexto: TStringBuilder;
begin
  LTexto := TStringBuilder.Create;
  try
    LHechos := 0;
    LTexto.AppendLine('# Resumen de la consulta');
    LTexto.AppendLine;
    for I := 0 to Integer(Length(FRutas)) - 1 do
      if TFile.Exists(NombreMd(I)) then
      begin
        Inc(LHechos);
        LTexto.Append('- ').AppendLine(ExtractFileName(NombreMd(I)));
      end
      else
        LTexto.Append('- PENDIENTE: ').AppendLine(ExtractFileName(FRutas[I]));
    TFile.WriteAllText(TPath.Combine(FCarpeta, 'resumen.md'), LTexto.ToString, TEncoding.UTF8);
    Estado(Format('terminado %d/%d', [LHechos, Integer(Length(FRutas))]));
  finally
    LTexto.Free;
  end;
  Output := 'resumen escrito';
end;

/// <summary>Corre el grafo sobre la carpeta y deja en estado.txt cómo acabó.</summary>
procedure EjecutarGrafo(AChat: IProveedorChat; const APrompt, ACarpeta: string; const ARutas: TArray<string>);
var
  LGrafo: TAIAgentManager;
  LPasos: TPasosConsulta;
  LMotivo: string;
begin
  LPasos := TPasosConsulta.Create(AChat, APrompt, ACarpeta, ARutas);
  LGrafo := TAIAgentManager.Create(nil);
  try
    LGrafo.AddNode('preparar', LPasos.Preparar)
      .AddNode('procesar', LPasos.Procesar)
      .AddNode('consolidar', LPasos.Consolidar)
      .AddEdge('preparar', 'procesar')
      .AddEdge('procesar', 'consolidar');
    LGrafo.SetEntryPoint('preparar').SetFinishPoint('consolidar');
    // Síncrono: el hilo espera al grafo y el resultado se lee del blackboard al terminar.
    LGrafo.Asynchronous := False;
    try
      LGrafo.Run('consulta por lotes');
      // Un nodo que falla no lanza la excepción: el manager deja el error en el blackboard.
      if LGrafo.Blackboard.GetStatus = esCompleted then
        LMotivo := 'terminado'
      else
        LMotivo := 'detenido: ' + LGrafo.Blackboard.GetString('Execution.ErrorMessage');
    except
      on E: Exception do
        LMotivo := 'detenido: ' + E.Message;
    end;
    if LMotivo <> 'terminado' then
      LMotivo := LMotivo + ' · se puede reanudar con reanudar=' + ExtractFileName(ACarpeta);
    TConsultasLote.EscribirEstado(ACarpeta, LMotivo);
  finally
    LGrafo.Free;
    LPasos.Free;
  end;
end;

/// <summary>Nombre de carpeta seguro: sin caracteres inválidos ni espacios.</summary>
function NombreSeguro(const ANombre: string): string;
var
  I: Integer;
begin
  Result := Trim(ANombre);
  if Result = '' then
    Result := 'consulta';
  for I := 1 to Length(Result) do
    if (Result[I] <= ' ') or (Pos(Result[I], '<>:"/\|?*') > 0) then
      Result[I] := '_';
end;

class function TConsultaGrafo.Disponible: Boolean;
begin
  Result := True;
end;

class function TConsultaGrafo.Lanzar(AChat: IProveedorChat; const ANombre, APrompt: string; const ARutas: TArray<string>;
  const AReanudar: string): string;
var
  LCarpeta, LPrompt: string;
  LRutas: TArray<string>;
  LLineas: TStringList;
  I: Integer;
begin
  LRutas := nil;
  LPrompt := APrompt;
  if AReanudar <> '' then
  begin
    // Solo el nombre de una carpeta de consultas\: nada de rutas.
    if ExtractFileName(AReanudar) <> AReanudar then
      raise EArgumentException.Create(Tr('reanudar debe ser el nombre de una carpeta de consultas, sin rutas.'));
    LCarpeta := TPath.Combine(TConsultasLote.Carpeta, AReanudar);
    if not TDirectory.Exists(LCarpeta) then
      raise EArgumentException.Create(TrF('No hay ninguna consulta llamada «%s».', [AReanudar]));
    LPrompt := TFile.ReadAllText(TPath.Combine(LCarpeta, 'prompt.txt'), TEncoding.UTF8);
    LLineas := TStringList.Create;
    try
      LLineas.LoadFromFile(TPath.Combine(LCarpeta, 'archivos.txt'), TEncoding.UTF8);
      SetLength(LRutas, LLineas.Count);
      for I := 0 to LLineas.Count - 1 do
        LRutas[I] := LLineas[I];
    finally
      LLineas.Free;
    end;
  end
  else
  begin
    if Length(ARutas) = 0 then
      raise EArgumentException.Create(Tr('La consulta necesita al menos un archivo.'));
    LRutas := ARutas;
    LCarpeta := TPath.Combine(TConsultasLote.Carpeta,
      FormatDateTime('yyyymmdd-hhnnss', Now) + '-grafo-' + NombreSeguro(ANombre));
    TDirectory.CreateDirectory(LCarpeta);
    TFile.WriteAllText(TPath.Combine(LCarpeta, 'prompt.txt'), APrompt, TEncoding.UTF8);
    TFile.WriteAllText(TPath.Combine(LCarpeta, 'archivos.txt'), string.Join(sLineBreak, LRutas), TEncoding.UTF8);
    TFile.WriteAllText(TPath.Combine(LCarpeta, 'procedencia.txt'),
      TConsultasLote.Procedencia(APrompt, AChat.NombreModelo, LRutas), TEncoding.UTF8);
    TFile.WriteAllText(TPath.Combine(LCarpeta, 'meta.txt'),
      'Consulta: ' + ANombre + sLineBreak +
      'Fecha: ' + FormatDateTime('yyyy-mm-dd hh:nn:ss', Now) + sLineBreak +
      'Modelo: ' + AChat.NombreModelo + sLineBreak +
      'Archivos: ' + IntToStr(Length(LRutas)) + sLineBreak +
      'Motor: grafo MakerAI (preparar, procesar, consolidar)' + sLineBreak,
      TEncoding.UTF8);
    TConsultasLote.EscribirEstado(LCarpeta, 'en curso: preparado');
  end;

  TThread.CreateAnonymousThread(
    procedure
    begin
      EjecutarGrafo(AChat, LPrompt, LCarpeta, LRutas);
    end).Start;

  Result := LCarpeta;
end;

{$ELSE}

uses
  MiGuguel.Nucleo.Idioma;

class function TConsultaGrafo.Disponible: Boolean;
begin
  Result := False;
end;

class function TConsultaGrafo.Lanzar(AChat: IProveedorChat; const ANombre, APrompt: string; const ARutas: TArray<string>;
  const AReanudar: string): string;
begin
  raise EArgumentException.Create(Tr('El grafo de MakerAI no está en este perfil. Compila sin «basico».'));
end;

{$ENDIF}

end.