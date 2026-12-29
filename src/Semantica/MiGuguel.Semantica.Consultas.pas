// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Semantica.Consultas;

interface

uses
  System.SysUtils,
  MiGuguel.Semantica.Interfaces;

type
  /// <summary>Resumen de una consulta para el panel de procesos.</summary>
  TConsultaResumen = record
    Carpeta: string;
    Nombre: string;
    Estado: string;
    Respuestas: Integer;
  end;

  /// <summary>
  /// Consultas por lotes al modelo: un prompt aplicado a varios archivos, en segundo plano. Cada consulta tiene su
  /// carpeta dentro de consultas\ con el prompt y los datos de la ejecución (meta.txt, prompt.txt), un estado.txt que
  /// se va actualizando, y un .md con la respuesta de cada archivo. No toca la base ni el cerrojo: solo lee archivos
  /// y llama al modelo.
  /// </summary>
  TConsultasLote = class sealed
  public const
    /// <summary>Tope de caracteres de cada archivo que se envía al modelo. El resto se avisa en la salida.</summary>
    MaxCaracteresArchivo = 12000;
  strict private
    class var FCarpeta: string;
  public
    /// <summary>Carpeta de consultas. Por defecto, consultas\ junto al ejecutable. Las pruebas la cambian.</summary>
    class function Carpeta: string; static;
    class procedure FijarCarpeta(const ACarpeta: string); static;
    /// <summary>
    /// Crea la carpeta de la consulta y arranca el proceso en segundo plano. Devuelve la carpeta. APrompt es el texto
    /// que fija el comportamiento del modelo; ARutas, los archivos a tratar, uno a uno.
    /// </summary>
    class function Lanzar(AChat: IProveedorChat; const ANombre, APrompt: string; const ARutas: TArray<string>): string; static;
    /// <summary>Contenido de estado.txt de una consulta: en curso, terminado o error.</summary>
    /// <summary>
    /// Procedencia de una consulta: hash del prompt, modelo y hash de cada archivo tal como estaba. Sirve para saber si
    /// una respuesta sigue valiendo cuando cambian el prompt, el modelo o el código. Un archivo que ya no existe sale como ausente.
    /// </summary>
    class function Procedencia(const APrompt, AModelo: string; const ARutas: TArray<string>): string; static;
    /// <summary>
    /// Compara el procedencia.txt de una consulta con los archivos tal como están ahora. Devuelve una línea por archivo
    /// que ya no es el mismo («cambiado», «ya no existe» o «ahora existe»); vacío si todo coincide. ATiene es False si
    /// la consulta es anterior a procedencia.txt. No compara el prompt ni el modelo, que no se conocen aquí.
    /// </summary>
    class function Vigencia(const ACarpeta: string; out ATiene: Boolean): TArray<string>; static;
    class function Estado(const ACarpeta: string): string; static;
    /// <summary>
    /// Escribe estado.txt compartiendo el archivo, porque el panel puede estar leyéndolo a la vez, y reintenta si
    /// está ocupado. Un estado que no se llega a escribir no para la consulta.
    /// </summary>
    class procedure EscribirEstado(const ACarpeta, ATexto: string); static;
    /// <summary>Las consultas más recientes (carpetas de consultas\), de la más nueva a la más antigua.</summary>
    class function Listar(ALimite: Integer): TArray<TConsultaResumen>; static;
  end;

implementation


uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.Generics.Collections,
  System.Hash,
  System.IOUtils,
  MiGuguel.Indexador.Codificacion;

class function TConsultasLote.Carpeta: string;
begin
  if FCarpeta <> '' then
    Result := FCarpeta
  else
    Result := ExtractFilePath(ParamStr(0)) + 'consultas\';
end;

class procedure TConsultasLote.FijarCarpeta(const ACarpeta: string);
begin
  FCarpeta := ACarpeta;
  if (FCarpeta <> '') and (FCarpeta[High(FCarpeta)] <> '\') then
    FCarpeta := FCarpeta + '\';
end;

/// <summary>Nombre seguro para una carpeta: letras, dígitos, guion y guion bajo; el resto, guion bajo.</summary>
function NombreSeguro(const ANombre: string): string;
var
  I: Integer;
  LChar: Char;
begin
  Result := '';
  for I := 1 to Length(ANombre) do
  begin
    LChar := ANombre[I];
    if CharInSet(LChar, ['a'..'z', 'A'..'Z', '0'..'9', '-', '_']) or (Ord(LChar) > 127) then
      Result := Result + LChar
    else
      Result := Result + '_';
  end;
  if Result = '' then
    Result := 'consulta';
end;

const
  /// <summary>Intentos de escribir estado.txt si otro lo tiene abierto sin compartir, con 20 ms entre uno y otro.</summary>
  IntentosEstado = 25;

/// <summary>SHA-256 en hexadecimal de unos bytes (el mismo hash que usa el indexador).</summary>
function HashBytes(const ABytes: TBytes): string;
var
  LHash: THashSHA2;
begin
  LHash := THashSHA2.Create;
  LHash.Update(ABytes);
  Result := LHash.HashAsString;
end;

class function TConsultasLote.Procedencia(const APrompt, AModelo: string; const ARutas: TArray<string>): string;
var
  LTexto: TStringBuilder;
  LRuta: string;
  LBytes: TBytes;
begin
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine('prompt: ' + HashBytes(TEncoding.UTF8.GetBytes(APrompt)));
    LTexto.AppendLine('modelo: ' + AModelo);
    LTexto.AppendLine('archivos (hash, bytes, ruta):');
    for LRuta in ARutas do
      if TFile.Exists(LRuta) then
      begin
        LBytes := TFile.ReadAllBytes(LRuta);
        LTexto.AppendLine(HashBytes(LBytes) + ' ' + IntToStr(Length(LBytes)) + ' ' + LRuta);
      end
      else
        LTexto.AppendLine('ausente ' + LRuta);
    Result := LTexto.ToString;
  finally
    LTexto.Free;
  end;
end;

class function TConsultasLote.Vigencia(const ACarpeta: string; out ATiene: Boolean): TArray<string>;
var
  LRuta: string;
  LLineas: TArray<string>;
  LLinea, LResto, LRutaArchivo: string;
  LCambios: TList<string>;
  LEnArchivos: Boolean;
  LPosicion: Integer;
begin
  LRuta := TPath.Combine(ACarpeta, 'procedencia.txt');
  ATiene := TFile.Exists(LRuta);
  if not ATiene then
    Exit(nil);
  LCambios := TList<string>.Create;
  try
    LEnArchivos := False;
    LLineas := TFile.ReadAllLines(LRuta, TEncoding.UTF8);
    for LLinea in LLineas do
    begin
      if LLinea.StartsWith('archivos') then
      begin
        LEnArchivos := True;
        Continue;
      end;
      if (not LEnArchivos) or (Trim(LLinea) = '') then
        Continue;
      if LLinea.StartsWith('ausente ') then
      begin
        LRutaArchivo := Copy(LLinea, 9, MaxInt);
        if TFile.Exists(LRutaArchivo) then
          LCambios.Add('ahora existe: ' + LRutaArchivo);
        Continue;
      end;
      // «hash bytes ruta»: la ruta es todo lo que sigue al segundo espacio (puede llevar espacios).
      LPosicion := Pos(' ', LLinea);
      if LPosicion = 0 then
        Continue;
      LResto := Copy(LLinea, LPosicion + 1, MaxInt);
      LPosicion := Pos(' ', LResto);
      if LPosicion = 0 then
        Continue;
      LRutaArchivo := Copy(LResto, LPosicion + 1, MaxInt);
      if not TFile.Exists(LRutaArchivo) then
        LCambios.Add('ya no existe: ' + LRutaArchivo)
      else if HashBytes(TFile.ReadAllBytes(LRutaArchivo)) <> Copy(LLinea, 1, Pos(' ', LLinea) - 1) then
        LCambios.Add('cambiado: ' + LRutaArchivo);
    end;
    Result := LCambios.ToArray;
  finally
    LCambios.Free;
  end;
end;

class function TConsultasLote.Estado(const ACarpeta: string): string;
var
  LRuta: string;
  LFlujo: TFileStream;
  LBytes: TBytes;
  LInicio: Integer;
begin
  LRuta := TPath.Combine(ACarpeta, 'estado.txt');
  if not TFile.Exists(LRuta) then
    Exit('sin estado');
  // Lectura compartida: TFile.ReadAllText no deja escribir mientras lee, y el hilo de la consulta moría al
  // no poder actualizar el estado.
  try
    LFlujo := TFileStream.Create(LRuta, fmOpenRead or fmShareDenyNone);
    try
      SetLength(LBytes, Integer(LFlujo.Size));
      if Length(LBytes) > 0 then
        LFlujo.ReadBuffer(LBytes[0], Length(LBytes));
    finally
      LFlujo.Free;
    end;
  except
    on E: EStreamError do
      Exit('en curso');
  end;
  LInicio := 0;
  if (Length(LBytes) >= 3) and (LBytes[0] = $EF) and (LBytes[1] = $BB) and (LBytes[2] = $BF) then
    LInicio := 3;
  Result := TEncoding.UTF8.GetString(LBytes, LInicio, Integer(Length(LBytes)) - LInicio);
end;

class procedure TConsultasLote.EscribirEstado(const ACarpeta, ATexto: string);
var
  LBytes: TBytes;
  LFlujo: TFileStream;
  I: Integer;
begin
  LBytes := TEncoding.UTF8.GetBytes(ATexto);
  for I := 1 to IntentosEstado do
    try
      LFlujo := TFileStream.Create(TPath.Combine(ACarpeta, 'estado.txt'), fmCreate or fmShareDenyNone);
      try
        if Length(LBytes) > 0 then
          LFlujo.WriteBuffer(LBytes[0], Length(LBytes));
      finally
        LFlujo.Free;
      end;
      Exit;
    except
      on E: EStreamError do
        Sleep(20);
    end;
end;

class function TConsultasLote.Listar(ALimite: Integer): TArray<TConsultaResumen>;
var
  LLista: TList<TConsultaResumen>;
  LCarpetas: TArray<string>;
  LCarpeta: string;
  LResumen: TConsultaResumen;
  I: Integer;
begin
  LLista := TList<TConsultaResumen>.Create;
  try
    if TDirectory.Exists(Carpeta) then
    begin
      LCarpetas := TDirectory.GetDirectories(Carpeta);
      // Los nombres empiezan por fecha-hora: ordenados por nombre, el último es el más reciente.
      TArray.Sort<string>(LCarpetas);
      for I := Integer(Length(LCarpetas)) - 1 downto 0 do
      begin
        if LLista.Count >= ALimite then
          Break;
        LCarpeta := LCarpetas[I];
        LResumen := Default(TConsultaResumen);
        LResumen.Carpeta := LCarpeta;
        LResumen.Nombre := ExtractFileName(LCarpeta);
        LResumen.Estado := Estado(LCarpeta);
        LResumen.Respuestas := Integer(Length(TDirectory.GetFiles(LCarpeta, '*.md')));
        LLista.Add(LResumen);
      end;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;
class function TConsultasLote.Lanzar(AChat: IProveedorChat; const ANombre, APrompt: string;
  const ARutas: TArray<string>): string;
var
  LCarpeta, LNombre: string;
  LRutas: TArray<string>;
  LChat: IProveedorChat;
  LPrompt: string;
  LTotal: Integer;
begin
  if Length(ARutas) = 0 then
    raise EArgumentException.Create(Tr('La consulta necesita al menos un archivo.'));
  LCarpeta := TPath.Combine(Carpeta, FormatDateTime('yyyymmdd-hhnnss', Now) + '-' + NombreSeguro(ANombre));
  TDirectory.CreateDirectory(LCarpeta);
  LNombre := ANombre;
  LRutas := ARutas;
  LChat := AChat;
  LPrompt := APrompt;
  LTotal := Integer(Length(LRutas));

  TFile.WriteAllText(TPath.Combine(LCarpeta, 'prompt.txt'), LPrompt, TEncoding.UTF8);
  TFile.WriteAllText(TPath.Combine(LCarpeta, 'procedencia.txt'), Procedencia(LPrompt, LChat.NombreModelo, LRutas),
    TEncoding.UTF8);
  TFile.WriteAllText(TPath.Combine(LCarpeta, 'meta.txt'),
    'Consulta: ' + LNombre + sLineBreak +
    'Fecha: ' + FormatDateTime('yyyy-mm-dd hh:nn:ss', Now) + sLineBreak +
    'Modelo: ' + LChat.NombreModelo + sLineBreak +
    'Archivos: ' + IntToStr(LTotal) + sLineBreak +
    'Máximo por archivo: ' + IntToStr(MaxCaracteresArchivo) + ' caracteres' + sLineBreak,
    TEncoding.UTF8);
  EscribirEstado(LCarpeta, 'en curso 0/' + IntToStr(LTotal));

  // El proceso no toma ningún cerrojo: lee archivos del disco y llama al modelo. Si el modelo no responde, el
  // archivo queda con el error y el lote sigue con el siguiente.
  TThread.CreateAnonymousThread(
    procedure
    var
      I: Integer;
      LBytes: TBytes;
      LTexto, LRespuesta, LCuerpo, LSalida: string;
    begin
      for I := 0 to LTotal - 1 do
      begin
        LSalida := TPath.Combine(LCarpeta, Format('%.3d-%s.md', [I + 1, TPath.GetFileNameWithoutExtension(LRutas[I])]));
        try
          LBytes := TFile.ReadAllBytes(LRutas[I]);
          TDetectorCodificacion.Detectar(LBytes, LTexto);
          if Length(LTexto) > TConsultasLote.MaxCaracteresArchivo then
          begin
            LTexto := Copy(LTexto, 1, TConsultasLote.MaxCaracteresArchivo);
            LCuerpo := 'Archivo: ' + ExtractFileName(LRutas[I]) + sLineBreak + '(texto recortado a ' +
              IntToStr(TConsultasLote.MaxCaracteresArchivo) + ' caracteres)' + sLineBreak + LTexto;
          end
          else
            LCuerpo := 'Archivo: ' + ExtractFileName(LRutas[I]) + sLineBreak + LTexto;
          LRespuesta := LChat.Responder(LPrompt, LCuerpo);
          TFile.WriteAllText(LSalida, '# ' + ExtractFileName(LRutas[I]) + sLineBreak + sLineBreak + LRespuesta,
            TEncoding.UTF8);
        except
          on E: Exception do
            TFile.WriteAllText(LSalida, '# ' + ExtractFileName(LRutas[I]) + sLineBreak + sLineBreak +
              '(error: ' + E.Message + ')', TEncoding.UTF8);
        end;
        TConsultasLote.EscribirEstado(LCarpeta, 'en curso ' + IntToStr(I + 1) + '/' + IntToStr(LTotal));
      end;
      TConsultasLote.EscribirEstado(LCarpeta, 'terminado ' + IntToStr(LTotal) + '/' + IntToStr(LTotal));
    end).Start;

  Result := LCarpeta;
end;

end.
