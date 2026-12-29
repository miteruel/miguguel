// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Semantica.Resumenes;

interface

uses
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Semantica.Interfaces;

const
  /// <summary>Marca del fragmento que guarda el resumen de una unidad (columna hash de fragmentos).</summary>
  HashFragmentoResumen = 'resumen';

type
  /// <summary>Un fragmento de código de la unidad con las líneas que cubre.</summary>
  TFragmentoResumen = record
    Texto: string;
    LineaDesde: Integer;
    LineaHasta: Integer;
  end;

  /// <summary>Las líneas de la unidad que cubre un tramo.</summary>
  TRangoTramo = record
    LineaDesde: Integer;
    LineaHasta: Integer;
  end;

  /// <summary>
  /// Pide al modelo de chat un resumen de una frase de cada unidad (.pas), módulo Python (.py), archivo JavaScript/TypeScript o archivo C# de un trabajo que aún no lo tiene.
  /// Cada resumen se guarda en la tabla resumenes y también como un fragmento más, para que la generación de
  /// embeddings lo convierta en vector: así la búsqueda semántica encuentra la unidad por lo que hace, no solo
  /// por las palabras de su código. Es incremental: reindexar un archivo borra su resumen y se rehace.
  /// Cada llamada al modelo deja una fila en resumenes_pasos (entrada, respuesta, prompt y líneas).
  /// </summary>
  TGeneradorResumenes = class sealed
  strict private
    class var FIncluirDocumentos: Boolean;
    class var FPorTramos: Boolean;
    class var FMaxTramos: Integer;
    class var FTamanoTramo: Integer;
    class var FMaxCaracteres: Integer;
  public
    /// <summary>
    /// Con True, además del código se resumen los documentos (.md, .markdown, .txt, .rst) con su propio prompt
    /// (resumen.documento). Por defecto no: son más archivos que pasar por el modelo. Lo fija ResumenesDocumentos.
    /// </summary>
    class procedure FijarIncluirDocumentos(AValor: Boolean); static;
    class function IncluyeDocumentos: Boolean; static;
    /// <summary>True si la extensión (sin punto) es la de un documento y no la de código.</summary>
    class function EsDocumento(const AExtension: string): Boolean; static;
    /// <summary>Mensaje de sistema que fija el estilo del resumen.</summary>
    class function Sistema: string; static;
    /// <summary>Mensaje de sistema de los tramos: el prompt de tramo más las reglas de estilo.</summary>
    class function SistemaTramo: string; static;
    /// <summary>Texto que se envía al modelo: nombre del archivo, símbolos y el comienzo del código.</summary>
    class function Peticion(const ANombreArchivo: string; const ASimbolos: TArray<string>;
      const ACodigo: string): string; static;
    /// <summary>Deja la respuesta del modelo en una sola línea y de longitud razonable.</summary>
    class function Limpiar(const ARespuesta: string): string; static;
    /// <summary>
    /// Resume las unidades pendientes del trabajo, de una en una, hasta que no queden o AContinuar devuelva False.
    /// AProgreso recibe (resumidas, total). AElemento recibe qué se está resumiendo justo antes de cada llamada al modelo: la
    /// unidad, y con tramos, «unidad · tramo 2 de 5 (líneas 120-260)» y «unidad · resumen final». No mantiene el lock mientras
    /// espera al modelo. Devuelve cuántos resúmenes ha guardado.
    /// </summary>
    class function Generar(AConexion: TFDConnection; AChat: IProveedorChat; ATrabajoId: Integer;
      AContinuar: TFunc<Boolean>; AProgreso: TProc<Integer, Integer> = nil; AElemento: TProc<string> = nil): Integer; static;
    /// <summary>
    /// Resumen por tramos (ResumenesPorTramos). Una unidad con más código que ATamano caracteres se parte en tramos, como mucho
    /// AMaxTramos; cada tramo se resume aparte y el resumen final sale de esos resúmenes parciales. Lo fija la configuración.
    /// Por defecto, apagado: una sola llamada con el principio de la unidad.
    /// </summary>
    class procedure FijarTramos(AActivo: Boolean; AMaxTramos, ATamano: Integer); static;
    class function PorTramos: Boolean; static;
    /// <summary>
    /// Longitud máxima, en caracteres, de los resúmenes de unidades y de carpetas (ResumenesMaxCaracteres). Por defecto, 400.
    /// </summary>
    class procedure FijarMaxCaracteres(AMax: Integer); static;
    /// <summary>
    /// Parte los fragmentos de una unidad en tramos de como mucho ATamano caracteres, en orden, sin cortar un fragmento salvo que
    /// él solo sea más grande. Devuelve como mucho AMaxTramos, con las líneas que cubre cada uno en ARangos; ATotal cuenta todos
    /// los tramos que habría.
    /// </summary>
    class function Tramos(const AFragmentos: TArray<TFragmentoResumen>; ATamano, AMaxTramos: Integer; out ATotal: Integer;
      out ARangos: TArray<TRangoTramo>): TArray<string>; static;
  end;

implementation

uses
  MiGuguel.Semantica.Prompts,
  MiGuguel.Nucleo.Perfil,
  MiGuguel.Nucleo.Rafagas,
  MiGuguel.Datos.Ramas,
  MiGuguel.Datos.ResumenesPasos,
  System.Classes,
  System.Generics.Collections,
  System.Hash,
  System.StrUtils,
  MiGuguel.Datos.Conexion;

const
  MaxSimbolos = 40;
  /// <summary>Símbolos que recibe la llamada final (y la única, sin tramos): más que los tramos, para que vea el final del archivo.</summary>
  MaxSimbolosFinal = 120;
  MaxCodigo = 2500;
  MaxResumen = 400;

type
  TUnidadPendiente = record
    ArchivoId: Integer;
    Nombre: string;
    Extension: string;
  end;

/// <summary>Texto de una petición: archivo, símbolos y el código bajo su etiqueta. ACortar lo limita a MaxCodigo.</summary>
function Armar(const ANombreArchivo: string; const ASimbolos: TArray<string>; const ACodigo, AEtiqueta: string;
  ACortar: Boolean; AMaxSimbolos: Integer): string;
var
  LSalida: TStringBuilder;
  I: Integer;
begin
  LSalida := TStringBuilder.Create;
  try
    LSalida.Append('Archivo: ').AppendLine(ANombreArchivo);
    if Length(ASimbolos) > 0 then
    begin
      LSalida.AppendLine('Símbolos:');
      for I := 0 to Integer(Length(ASimbolos)) - 1 do
      begin
        if I >= AMaxSimbolos then
        begin
          LSalida.AppendLine('- ...');
          Break;
        end;
        LSalida.Append('- ').AppendLine(ASimbolos[I]);
      end;
    end;
    LSalida.AppendLine(AEtiqueta);
    if ACortar then
      LSalida.Append(Copy(ACodigo, 1, MaxCodigo))
    else
      LSalida.Append(ACodigo);
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

/// <summary>Líneas que cubren todos los fragmentos (la más baja y la más alta). Cero si no hay ninguno.</summary>
function RangoDe(const AFragmentos: TArray<TFragmentoResumen>): TRangoTramo;
var
  LFragmento: TFragmentoResumen;
begin
  Result := Default(TRangoTramo);
  for LFragmento in AFragmentos do
  begin
    if (Result.LineaHasta = 0) or (LFragmento.LineaDesde < Result.LineaDesde) then
      Result.LineaDesde := LFragmento.LineaDesde;
    if LFragmento.LineaHasta > Result.LineaHasta then
      Result.LineaHasta := LFragmento.LineaHasta;
  end;
end;

class procedure TGeneradorResumenes.FijarIncluirDocumentos(AValor: Boolean);
begin
  FIncluirDocumentos := AValor;
end;

class function TGeneradorResumenes.IncluyeDocumentos: Boolean;
begin
  Result := FIncluirDocumentos;
end;

class function TGeneradorResumenes.EsDocumento(const AExtension: string): Boolean;
begin
  Result := MatchText(LowerCase(AExtension), ['md', 'markdown', 'txt', 'rst']);
end;

class function TGeneradorResumenes.Sistema: string;
begin
  Result := MiGuguel.Semantica.Prompts.TCatalogoPrompts.Texto(TCatalogoPrompts.ResumenUnidad) + sLineBreak + sLineBreak +
    TCatalogoPrompts.Texto(TCatalogoPrompts.ResumenReglas);
end;

class function TGeneradorResumenes.SistemaTramo: string;
begin
  Result := TCatalogoPrompts.Texto(TCatalogoPrompts.ResumenTramo) + sLineBreak + sLineBreak +
    TCatalogoPrompts.Texto(TCatalogoPrompts.ResumenReglas);
end;

class function TGeneradorResumenes.Peticion(const ANombreArchivo: string; const ASimbolos: TArray<string>;
  const ACodigo: string): string;
begin
  Result := Armar(ANombreArchivo, ASimbolos, ACodigo, 'Comienzo del código:', True, MaxSimbolosFinal);
end;

class function TGeneradorResumenes.Limpiar(const ARespuesta: string): string;
begin
  Result := Trim(ARespuesta);
  Result := StringReplace(Result, #13, ' ', [rfReplaceAll]);
  Result := StringReplace(Result, #10, ' ', [rfReplaceAll]);
  while Pos('  ', Result) > 0 do
    Result := StringReplace(Result, '  ', ' ', [rfReplaceAll]);
  if FMaxCaracteres < 1 then
    FMaxCaracteres := MaxResumen;
  if Length(Result) > FMaxCaracteres then
    Result := Trim(Copy(Result, 1, FMaxCaracteres - 1)) + '…';
end;

/// <summary>
/// Unidades del trabajo sin resumen: los .pas, los módulos Python (.py, .pyw), JavaScript/TypeScript (.js, .jsx, .mjs,
/// .ts, .tsx), los archivos C# (.cs) y los de ActionScript (.as, .mxml). Se llama con el lock tomado por el llamador.
/// </summary>
function LeerPendientes(AConexion: TFDConnection; ATrabajoId: Integer): TArray<TUnidadPendiente>;
var
  LConsulta: TFDQuery;
  LLista: TList<TUnidadPendiente>;
  LUnidad: TUnidadPendiente;
begin
  LLista := TList<TUnidadPendiente>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := AConexion;
    LConsulta.Open('SELECT a.id, a.nombre, a.extension FROM archivos a WHERE a.trabajo_id = ? AND a.extension IN ' +
      '(''pas'', ''py'', ''pyw'', ''js'', ''jsx'', ''mjs'', ''ts'', ''tsx'', ''cs'', ''as'', ''mxml''' +
      IfThen(TGeneradorResumenes.IncluyeDocumentos, ', ''md'', ''markdown'', ''txt'', ''rst''', '') + ') ' +
      'AND NOT EXISTS (SELECT 1 FROM resumenes r WHERE r.archivo_id = a.id) ORDER BY a.id', [ATrabajoId]);
    while not LConsulta.Eof do
    begin
      LUnidad.ArchivoId := LConsulta.Fields[0].AsInteger;
      LUnidad.Nombre := LConsulta.Fields[1].AsString;
      LUnidad.Extension := LConsulta.Fields[2].AsString;
      LLista.Add(LUnidad);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

/// <summary>
/// Símbolos de la unidad («tipo nombre firma») y sus fragmentos de código, en orden, hasta ALimite caracteres. El llamador tiene el lock.
/// </summary>
procedure LeerMaterial(AConexion: TFDConnection; AArchivoId, ALimite: Integer; out ASimbolos: TArray<string>;
  out AFragmentos: TArray<TFragmentoResumen>);
var
  LConsulta: TFDQuery;
  LLista: TList<string>;
  LFragmentos: TList<TFragmentoResumen>;
  LFragmento: TFragmentoResumen;
  LLongitud: Integer;
  LTexto: string;
begin
  LLista := TList<string>.Create;
  LFragmentos := TList<TFragmentoResumen>.Create;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := AConexion;
      LConsulta.Open('SELECT tipo, nombre, COALESCE(padre, ''''), COALESCE(firma, '''') FROM simbolos ' +
        'WHERE archivo_id = ? AND tipo <> ''unit'' ORDER BY linea_inicio LIMIT ' + IntToStr(MaxSimbolosFinal + 1),
        [AArchivoId]);
      while not LConsulta.Eof do
      begin
        LTexto := LConsulta.Fields[0].AsString + ' ';
        if LConsulta.Fields[2].AsString <> '' then
          LTexto := LTexto + LConsulta.Fields[2].AsString + '.';
        LTexto := LTexto + LConsulta.Fields[1].AsString;
        if LConsulta.Fields[3].AsString <> '' then
          LTexto := LTexto + ' ' + LConsulta.Fields[3].AsString;
        LLista.Add(LTexto);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;

    // Otra consulta: reutilizar el mismo TFDQuery con distinto número de parámetros da resultados vacíos.
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := AConexion;
      LConsulta.Open('SELECT texto, linea_inicio, linea_fin FROM fragmentos WHERE archivo_id = ? AND hash <> ? ORDER BY linea_inicio',
        [AArchivoId, HashFragmentoResumen]);
      LLongitud := 0;
      while (not LConsulta.Eof) and (LLongitud < ALimite) do
      begin
        LFragmento.Texto := LConsulta.Fields[0].AsString;
        LFragmento.LineaDesde := LConsulta.Fields[1].AsInteger;
        LFragmento.LineaHasta := LConsulta.Fields[2].AsInteger;
        LFragmentos.Add(LFragmento);
        Inc(LLongitud, Length(LFragmento.Texto) + Length(sLineBreak));
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;
    ASimbolos := LLista.ToArray;
    AFragmentos := LFragmentos.ToArray;
  finally
    LFragmentos.Free;
    LLista.Free;
  end;
end;

/// <summary>
/// Guarda el resumen y su fragmento (que la generación de embeddings vectorizará). El llamador tiene el lock. Devuelve False,
/// sin guardar nada, si el archivo se quitó del índice mientras el modelo respondía.
/// </summary>
function GuardarResumen(AConexion: TFDConnection; AArchivoId: Integer; const ANombre, AModelo, AResumen: string): Boolean;
var
  LFragmento: string;
begin
  Result := TRamas.SigueArchivo(AConexion, AArchivoId);
  if not Result then
    Exit;
  LFragmento := 'Resumen de la unidad ' + ANombre + ': ' + AResumen;
  AConexion.StartTransaction;
  try
    AConexion.ExecSQL('INSERT OR REPLACE INTO resumenes (archivo_id, modelo, texto, hash, fecha) VALUES (?, ?, ?, ?, ?)',
      [AArchivoId, AModelo, AResumen, THashSHA2.GetHashString(AResumen),
       FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now)]);
    AConexion.ExecSQL('DELETE FROM fragmentos WHERE archivo_id = ? AND hash = ?', [AArchivoId, HashFragmentoResumen]);
    AConexion.ExecSQL('INSERT INTO fragmentos (archivo_id, simbolo_id, linea_inicio, linea_fin, texto, hash) ' +
      'VALUES (?, NULL, 1, 1, ?, ?)', [AArchivoId, LFragmento, HashFragmentoResumen]);
    AConexion.Commit;
  except
    AConexion.Rollback;
    raise;
  end;
end;

/// <summary>
/// Resume una unidad por tramos. Si la unidad cabe en uno (o no tiene código), una sola llamada como siempre. Si no, un resumen
/// por tramo y, con ellos, el resumen final. Cada llamada deja su fila en resumenes_pasos. Devuelve False si se paró (cancelación
/// o ráfaga). Si no sale texto, ARespuesta queda vacía y la unidad se reintenta en la siguiente pasada.
/// </summary>
function ResumenDeTramos(AArchivoId: Integer; AChat: IProveedorChat; const ANombre: string;
  const ASimbolos, ATramos: TArray<string>; const ARangos: TArray<TRangoTramo>; ATotal: Integer;
  const ASistemaFinal, AIdFinal: string; AContinuar: TFunc<Boolean>; ARafaga: IRafaga; AElemento: TProc<string>;
  out ARespuesta: string): Boolean;
var
  LParciales: TStringBuilder;
  LParcial, LCodigo, LEntrada, LRaw: string;
  I, LN: Integer;
  LRango: TRangoTramo;
begin
  ARespuesta := '';
  LN := Integer(Length(ATramos));
  if ATotal <= 1 then
  begin
    if Assigned(AContinuar) and not AContinuar() then
      Exit(False);
    if not ARafaga.Turno then
      Exit(False);
    LCodigo := '';
    LRango := Default(TRangoTramo);
    if LN > 0 then
    begin
      LCodigo := ATramos[0];
      LRango := ARangos[0];
    end;
    LEntrada := Armar(ANombre, ASimbolos, LCodigo, 'Comienzo del código:', True, MaxSimbolosFinal);
    if Assigned(AElemento) then
      AElemento(ANombre);
    LRaw := AChat.Responder(ASistemaFinal, LEntrada);
    ARespuesta := TGeneradorResumenes.Limpiar(LRaw);
    TResumenesPasos.Guardar(AArchivoId, 0, 1, LRango.LineaDesde, LRango.LineaHasta, AChat.NombreModelo, AIdFinal, LEntrada, LRaw);
    Exit(True);
  end;

  LParciales := TStringBuilder.Create;
  try
    for I := 0 to LN - 1 do
    begin
      if Assigned(AContinuar) and not AContinuar() then
        Exit(False);
      if not ARafaga.Turno then
        Exit(False);
      LEntrada := Armar(ANombre, ASimbolos, ATramos[I], 'Tramo ' + IntToStr(I + 1) + ' de ' + IntToStr(LN) + ':', False,
        MaxSimbolos);
      if Assigned(AElemento) then
        AElemento(ANombre + ' · tramo ' + IntToStr(I + 1) + ' de ' + IntToStr(LN) + ' (líneas ' + IntToStr(ARangos[I].LineaDesde) +
          '-' + IntToStr(ARangos[I].LineaHasta) + ')');
      LRaw := AChat.Responder(TGeneradorResumenes.SistemaTramo, LEntrada);
      LParcial := TGeneradorResumenes.Limpiar(LRaw);
      TResumenesPasos.Guardar(AArchivoId, I + 1, ATotal, ARangos[I].LineaDesde, ARangos[I].LineaHasta, AChat.NombreModelo,
        TCatalogoPrompts.ResumenTramo, LEntrada, LRaw);
      if LParcial <> '' then
        LParciales.AppendLine('- Tramo ' + IntToStr(I + 1) + ': ' + LParcial);
    end;
    if LParciales.Length = 0 then
      Exit(True);
    LCodigo := LParciales.ToString;
    if ATotal > LN then
      LCodigo := LCodigo + 'La unidad tiene ' + IntToStr(ATotal) + ' tramos; solo se han resumido los ' + IntToStr(LN) +
        ' primeros.' + sLineBreak;
    LEntrada := Armar(ANombre, ASimbolos, LCodigo, 'Resúmenes parciales, en orden:', False, MaxSimbolosFinal);
    if Assigned(AElemento) then
      AElemento(ANombre + ' · resumen final');
    LRaw := AChat.Responder(ASistemaFinal, LEntrada);
    ARespuesta := TGeneradorResumenes.Limpiar(LRaw);
    TResumenesPasos.Guardar(AArchivoId, 0, ATotal, ARangos[0].LineaDesde, ARangos[LN - 1].LineaHasta, AChat.NombreModelo,
      AIdFinal, LEntrada, LRaw);
    Result := True;
  finally
    LParciales.Free;
  end;
end;

class function TGeneradorResumenes.Generar(AConexion: TFDConnection; AChat: IProveedorChat; ATrabajoId: Integer;
  AContinuar: TFunc<Boolean>; AProgreso: TProc<Integer, Integer>; AElemento: TProc<string>): Integer;
var
  LPendientes: TArray<TUnidadPendiente>;
  LUnidad: TUnidadPendiente;
  LSimbolos: TArray<string>;
  LFragmentos: TArray<TFragmentoResumen>;
  LFragmento: TFragmentoResumen;
  LTramos: TArray<string>;
  LRangos: TArray<TRangoTramo>;
  LCodigo, LRespuesta, LSistemaFinal, LIdFinal, LEntrada, LRaw: string;
  LRango: TRangoTramo;
  LHechas, LTotal: Integer;
  LTarea: ITarea;
  LRafaga: IRafaga;
begin
  LTarea := TPerfil.Tarea('resumenes.unidades', ATrabajoId);
  LRafaga := TRafagas.Chat(AContinuar);
  Result := 0;
  TFabricaConexiones.Bloquear;
  try
    LPendientes := LeerPendientes(AConexion, ATrabajoId);
  finally
    TFabricaConexiones.Desbloquear;
  end;
  if Assigned(AProgreso) then
    AProgreso(0, Integer(Length(LPendientes)));

  LHechas := 0;
  for LUnidad in LPendientes do
  begin
    if Assigned(AContinuar) and not AContinuar() then
      Break;
    LRespuesta := '';
    // Un documento se resume por de qué trata; el código, por lo que hace.
    if EsDocumento(LUnidad.Extension) then
    begin
      LSistemaFinal := MiGuguel.Semantica.Prompts.TCatalogoPrompts.Texto(TCatalogoPrompts.ResumenDocumento);
      LIdFinal := TCatalogoPrompts.ResumenDocumento;
    end
    else
    begin
      LSistemaFinal := Sistema;
      LIdFinal := TCatalogoPrompts.ResumenUnidad;
    end;
    TFabricaConexiones.Bloquear;
    try
      // Su rama se quitó del índice desde que se leyó la lista: no se gasta una llamada al modelo en él.
      if not TRamas.SigueArchivo(AConexion, LUnidad.ArchivoId) then
      begin
        Inc(LHechas);
        Continue;
      end;
      if FPorTramos then
        LeerMaterial(AConexion, LUnidad.ArchivoId, FTamanoTramo * FMaxTramos, LSimbolos, LFragmentos)
      else
        LeerMaterial(AConexion, LUnidad.ArchivoId, MaxCodigo, LSimbolos, LFragmentos);
    finally
      TFabricaConexiones.Desbloquear;
    end;
    // Los pasos que quedaran de una pasada anterior de esta unidad no sirven: se empieza de cero.
    TResumenesPasos.Borrar(LUnidad.ArchivoId);

    // La llamada al modelo puede tardar: se hace sin el lock. Entre ráfagas se descansa (ResumenesRafaga).
    if FPorTramos then
    begin
      LTramos := Tramos(LFragmentos, FTamanoTramo, FMaxTramos, LTotal, LRangos);
      if not ResumenDeTramos(LUnidad.ArchivoId, AChat, LUnidad.Nombre, LSimbolos, LTramos, LRangos, LTotal, LSistemaFinal,
        LIdFinal, AContinuar, LRafaga, AElemento, LRespuesta) then
        Break;
    end
    else
    begin
      if not LRafaga.Turno then
        Break;
      if Assigned(AElemento) then
        AElemento(LUnidad.Nombre);
      LCodigo := '';
      for LFragmento in LFragmentos do
        LCodigo := LCodigo + LFragmento.Texto + sLineBreak;
      LEntrada := Peticion(LUnidad.Nombre, LSimbolos, LCodigo);
      LRaw := AChat.Responder(LSistemaFinal, LEntrada);
      LRespuesta := Limpiar(LRaw);
      LRango := RangoDe(LFragmentos);
      TResumenesPasos.Guardar(LUnidad.ArchivoId, 0, 1, LRango.LineaDesde, LRango.LineaHasta, AChat.NombreModelo, LIdFinal,
        LEntrada, LRaw);
    end;

    if LRespuesta <> '' then
    begin
      TFabricaConexiones.Bloquear;
      try
        if GuardarResumen(AConexion, LUnidad.ArchivoId, LUnidad.Nombre, AChat.NombreModelo, LRespuesta) then
          Inc(Result);
      finally
        TFabricaConexiones.Desbloquear;
      end;
    end;
    Inc(LHechas);
    if Assigned(AProgreso) then
      AProgreso(LHechas, Integer(Length(LPendientes)));
  end;
end;

class procedure TGeneradorResumenes.FijarTramos(AActivo: Boolean; AMaxTramos, ATamano: Integer);
begin
  FPorTramos := AActivo;
  if AMaxTramos < 1 then
    AMaxTramos := 1;
  if ATamano < 1 then
    ATamano := 1;
  FMaxTramos := AMaxTramos;
  FTamanoTramo := ATamano;
end;

class function TGeneradorResumenes.PorTramos: Boolean;
begin
  Result := FPorTramos;
end;

class procedure TGeneradorResumenes.FijarMaxCaracteres(AMax: Integer);
begin
  if AMax < 1 then
    AMax := MaxResumen;
  FMaxCaracteres := AMax;
end;

class function TGeneradorResumenes.Tramos(const AFragmentos: TArray<TFragmentoResumen>; ATamano, AMaxTramos: Integer;
  out ATotal: Integer; out ARangos: TArray<TRangoTramo>): TArray<string>;
var
  LTextos: TList<string>;
  LRangos: TList<TRangoTramo>;
  LActual, LResto, LPedazo: string;
  LRango: TRangoTramo;
  LFragmento: TFragmentoResumen;
begin
  if ATamano < 1 then
    ATamano := 1;
  LTextos := TList<string>.Create;
  LRangos := TList<TRangoTramo>.Create;
  try
    LActual := '';
    LRango := Default(TRangoTramo);
    for LFragmento in AFragmentos do
    begin
      // Un fragmento se mete entero si cabe; si no, se parte a trozos del tamaño del tramo.
      LResto := LFragmento.Texto;
      while LResto <> '' do
      begin
        LPedazo := Copy(LResto, 1, ATamano);
        LResto := Copy(LResto, ATamano + 1, MaxInt);
        if (LActual <> '') and (Length(LActual) + Length(sLineBreak) + Length(LPedazo) > ATamano) then
        begin
          LTextos.Add(LActual);
          LRangos.Add(LRango);
          LActual := '';
        end;
        if LActual = '' then
        begin
          LRango.LineaDesde := LFragmento.LineaDesde;
          LRango.LineaHasta := LFragmento.LineaHasta;
        end
        else
        begin
          LActual := LActual + sLineBreak;
          if LFragmento.LineaDesde < LRango.LineaDesde then
            LRango.LineaDesde := LFragmento.LineaDesde;
          if LFragmento.LineaHasta > LRango.LineaHasta then
            LRango.LineaHasta := LFragmento.LineaHasta;
        end;
        LActual := LActual + LPedazo;
      end;
    end;
    if LActual <> '' then
    begin
      LTextos.Add(LActual);
      LRangos.Add(LRango);
    end;
    ATotal := Integer(LTextos.Count);
    if AMaxTramos < 0 then
      AMaxTramos := 0;
    while LTextos.Count > AMaxTramos do
    begin
      LTextos.Delete(LTextos.Count - 1);
      LRangos.Delete(LRangos.Count - 1);
    end;
    Result := LTextos.ToArray;
    ARangos := LRangos.ToArray;
  finally
    LRangos.Free;
    LTextos.Free;
  end;
end;

end.
