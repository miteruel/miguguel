// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.EditorIde;

interface

uses
  MiGuguel.Busqueda.CambiosEncargo,
  MiGuguel.Datos.Hallazgos;

type
  /// <summary>Una marca del margen del editor. Tipo: cambio, quitada (falta algo justo encima) o hallazgo.</summary>
  TMarcaLinea = record
    Linea: Integer;
    Tipo: string;
    /// <summary>La línea tal como está en el disco: el editor la compara con la suya para no marcar otra.</summary>
    Texto: string;
  end;

  /// <summary>Lo que cambió en un archivo, sacado de un git diff de todo el repositorio.</summary>
  TParteParche = record
    /// <summary>Relativa a la raíz del repositorio, con barras normales.</summary>
    Ruta: string;
    Parche: string;
  end;

  /// <summary>Una prueba que falló, tal como la nombra DUnitX, y su mensaje.</summary>
  TPruebaFallida = record
    Nombre: string;
    Mensaje: string;
  end;

  /// <summary>
  /// Lo que la extensión de Delphi pide de una línea, una rutina o el proyecto. Como TVistasIde: en JSON, la ruta del cliente
  /// solo se compara con el índice, y lo que lleva encargos no sale por MCP.
  /// </summary>
  TEditorIde = class sealed
  public const
    MaxArchivos = 100;
    MaxLineasArchivo = 60;
    MaxLlamadas = 30;
    MaxProyectos = 12;
    /// <summary>Con muchos trabajos, los ejemplos dejan de buscarse pasado este tiempo.</summary>
    MsEjemplos = 6000;
    MaxCasos = 5;
  public
    /// <summary>
    /// La línea del disco (desde 1) que dice lo mismo que ATexto y está más cerca de ALinea: lo que hay en el editor puede tener
    /// cambios sin guardar. 0 si no hay ninguna. Con ATexto en blanco, ALinea si existe.
    /// </summary>
    class function LineaEnDisco(const ALineas: TArray<string>; ALinea: Integer; const ATexto: string): Integer; static;
    /// <summary>Las marcas de un cambio, sin su Texto.</summary>
    class function MarcasDe(const ACambio: TCambioArchivo): TArray<TMarcaLinea>; static;
    /// <summary>Las partes de la salida de «git diff», una por archivo.</summary>
    class function Partir(const ASalida: string): TArray<TParteParche>; static;
    /// <summary>Las pruebas que fallaron, de la salida de DUnitX.</summary>
    class function Fallidas(const ASalida: string): TArray<TPruebaFallida>; static;
    /// <summary>Qué quiere decir un código del compilador (E2003), o vacío si no es de los corrientes.</summary>
    class function Significado(const ACodigo: string): string; static;

    /// <summary>La ficha de algo que no ha terminado: la extensión vuelve a preguntar en AUrl.</summary>
    class function EnMarcha(const ATitulo, ASubtitulo, AUrl: string): string; static;
    /// <summary>{"marcas": [{"linea", "tipo", "texto"}]}: líneas cambiadas desde el commit y hallazgos por mirar.</summary>
    class function Marcas(const ARuta: string; out AJson: string): Boolean; static;
    /// <summary>Quién cambió esa línea, en qué commit y qué se había pedido. AError si no se puede saber.</summary>
    class function PorQue(const ARuta: string; ALinea: Integer; const ATexto: string; out AJson, AError: string): Boolean; static;
    /// <summary>Todo lo cambiado y sin commit en el repositorio del archivo, con la huella de cada cambio.</summary>
    class function Revision(const ARuta: string; out AJson, AError: string): Boolean; static;
    /// <summary>Quién llama a la rutina de esa línea, a quién llama y qué se arriesga al cambiarla.</summary>
    class function Llamadas(const ARuta: string; ALinea: Integer; const ATexto: string; out AJson, AError: string): Boolean; static;
    /// <summary>Cómo se usa el nombre en los demás trabajos, con las líneas de alrededor.</summary>
    class function Ejemplos(const ANombre, ARuta: string; out AJson, AError: string): Boolean; static;
    /// <summary>Un mensaje del compilador: dónde es, qué quiere decir y si ya pasó.</summary>
    class function Error(const ATexto: string; out AJson, AError: string): Boolean; static;
    /// <summary>El código de la rutina de esa línea, leído del disco.</summary>
    class function Rutina(const ARuta: string; ALinea: Integer; const ATexto: string; out ANombre, ACodigo, AError: string): Boolean;
      static;
  end;

implementation

uses
  System.Classes,
  System.Hash,
  System.IOUtils,
  System.JSON,
  System.Math,
  System.RegularExpressions,
  System.StrUtils,
  System.SysUtils,
  Winapi.Windows,
  MiGuguel.Nucleo.Git,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Datos.Bitacora,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Encargos,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Consulta,
  MiGuguel.Busqueda.FichaIde,
  MiGuguel.Busqueda.Impacto,
  MiGuguel.Busqueda.Jornada,
  MiGuguel.Busqueda.Lectura,
  MiGuguel.Busqueda.Llegada,
  MiGuguel.Busqueda.Secuencia;

const
  MaxBytes = 5 * 1024 * 1024;

function SinArchivo: string;
begin
  Result := Tr('Este archivo no está en ningún trabajo de MiGuguel.');
end;

/// <summary>Las líneas de un archivo del índice, leídas como las lee git. Vacío si no se puede.</summary>
function Lineas(const ARuta: string): TArray<string>;
begin
  Result := nil;
  try
    if TFile.Exists(ARuta) and (TFile.GetSize(ARuta) <= MaxBytes) then
      Result := TGit.Texto(TFile.ReadAllBytes(ARuta)).Replace(#13#10, #10).Split([#10]);
  except
    // Lo tiene abierto otro programa o acaba de desaparecer: se sigue sin sus líneas.
    on EInOutError do
      Result := nil;
    on EFOpenError do
      Result := nil;
  end;
end;

class function TEditorIde.LineaEnDisco(const ALineas: TArray<string>; ALinea: Integer; const ATexto: string): Integer;
var
  LTexto: string;
  I, LTotal: Integer;
begin
  LTexto := Trim(ATexto);
  LTotal := Integer(Length(ALineas));
  if LTexto = '' then
    Exit(IfThen((ALinea >= 1) and (ALinea <= LTotal), ALinea, 0));
  for I := 0 to LTotal + Abs(ALinea) do
  begin
    if (ALinea - I >= 1) and (ALinea - I <= LTotal) and (Trim(ALineas[ALinea - I - 1]) = LTexto) then
      Exit(ALinea - I);
    if (ALinea + I >= 1) and (ALinea + I <= LTotal) and (Trim(ALineas[ALinea + I - 1]) = LTexto) then
      Exit(ALinea + I);
  end;
  Result := 0;
end;

class function TEditorIde.MarcasDe(const ACambio: TCambioArchivo): TArray<TMarcaLinea>;
var
  LLinea: TLineaCambio;
  LSitio: Integer;
  LQuitadas: Boolean;
  LMarcas: TArray<TMarcaLinea>;

  procedure Poner(ALinea: Integer; const ATipo: string);
  var
    LMarca: TMarcaLinea;
  begin
    LMarca.Linea := Max(1, ALinea);
    LMarca.Tipo := ATipo;
    LMarca.Texto := '';
    LMarcas := LMarcas + [LMarca];
  end;

begin
  LMarcas := nil;
  LSitio := 1;
  LQuitadas := False;
  for LLinea in ACambio.Lineas do
  begin
    if LLinea.Tipo = tcQuitada then
    begin
      LQuitadas := True;
      Continue;
    end;
    // Con líneas nuevas en su lugar es una línea cambiada: basta con marcar las nuevas.
    if LQuitadas and (LLinea.Tipo <> tcAnadida) then
      Poner(IfThen(LLinea.Tipo = tcIgual, LLinea.Despues, LSitio), 'quitada');
    LQuitadas := False;
    if LLinea.Tipo = tcAnadida then
      Poner(LLinea.Despues, 'cambio');
    if LLinea.Despues > 0 then
      LSitio := LLinea.Despues;
  end;
  if LQuitadas then
    Poner(LSitio, 'quitada');
  Result := LMarcas;
end;

class function TEditorIde.EnMarcha(const ATitulo, ASubtitulo, AUrl: string): string;
var
  LSalida: TArmadorFicha;
begin
  LSalida := TArmadorFicha.Create(ATitulo, ASubtitulo, '');
  try
    LSalida.Seguir(AUrl);
    Result := LSalida.Json;
  finally
    LSalida.Free;
  end;
end;

class function TEditorIde.Marcas(const ARuta: string; out AJson: string): Boolean;
var
  LArchivo: TArchivoIndexado;
  LTrabajoId, LLinea: Integer;
  LTrabajo: string;
  LConGit: Boolean;
  LTextos: TArray<string>;
  LRaiz: TJSONObject;
  LLista: TJSONArray;
  LMarca: TMarcaLinea;
  LHallazgo: THallazgoRegistro;

  procedure Poner(ALinea: Integer; const ATipo: string);
  var
    LUna: TJSONObject;
  begin
    if (ALinea < 1) or (ALinea > Integer(Length(LTextos))) then
      Exit;
    LUna := TJSONObject.Create;
    LLista.AddElement(LUna);
    LUna.AddPair('linea', TJSONNumber.Create(ALinea));
    LUna.AddPair('tipo', ATipo);
    LUna.AddPair('texto', Copy(Trim(LTextos[ALinea - 1]), 1, 200));
  end;

begin
  AJson := '';
  Result := TFichasIde.Localizar(ARuta, LArchivo, LTrabajoId, LTrabajo);
  if not Result then
    Exit;
  LTextos := Lineas(LArchivo.Ruta);
  LRaiz := TJSONObject.Create;
  try
    LLista := TJSONArray.Create;
    LRaiz.AddPair('marcas', LLista);
    for LMarca in MarcasDe(TCambiosEncargo.DesdeElCommit(LArchivo.Ruta, LConGit)) do
      Poner(LMarca.Linea, LMarca.Tipo);
    for LHallazgo in TFichasIde.Hallazgos(LTrabajoId, LArchivo.Ruta) do
    begin
      // El hallazgo es de cuando se indexó: su línea puede haberse movido.
      LLinea := LHallazgo.Linea;
      if Trim(LHallazgo.Cita) <> '' then
        LLinea := LineaEnDisco(LTextos, LHallazgo.Linea, LHallazgo.Cita);
      Poner(LLinea, 'hallazgo');
    end;
    AJson := LRaiz.ToJSON;
  finally
    LRaiz.Free;
  end;
end;

function TextoDeLlegada(ALlegada: TLlegadaDeCommit; ASinConfirmar: Boolean; ACuantos: Integer): string;
begin
  if ALlegada = laEnMarcha then
    Result := Tr('Hay un encargo sin terminar: puede ser suya.')
  else if ACuantos = 0 then
    Result := Tr('Ningún encargo capturado la explica: pudo cambiarse a mano.')
  else if ASinConfirmar then
    Result := Tr('Pudo cambiarse a mano o en alguno de estos encargos:')
  else if ALlegada = laVarios then
    Result := Tr('Uno o varios de estos encargos:')
  else
    Result := Tr('Se cambió en este encargo:');
end;

class function TEditorIde.PorQue(const ARuta: string; ALinea: Integer; const ATexto: string; out AJson, AError: string): Boolean;
const
  MaxEncargos = 5;
var
  LArchivo: TArchivoIndexado;
  LTrabajoId, LLinea, I: Integer;
  LTrabajo, LHistoria: string;
  LDe: TLineaArchivo;
  LEncargo: TEncargo;
  LSalida: TArmadorFicha;
begin
  AJson := '';
  AError := SinArchivo;
  if not TFichasIde.Localizar(ARuta, LArchivo, LTrabajoId, LTrabajo) then
    Exit(False);
  LLinea := LineaEnDisco(Lineas(LArchivo.Ruta), ALinea, ATexto);
  if LLinea = 0 then
  begin
    AError := Tr('Esta línea todavía no está guardada en el disco: es de ahora mismo.');
    Exit(False);
  end;
  LDe := TLlegada.DeLinea(LArchivo.Ruta, LLinea);
  if not LDe.ConGit then
  begin
    AError := Tr('No está en un repositorio git: no se sabe quién cambió la línea.');
    Exit(False);
  end;
  AError := '';
  LHistoria := '/archivo/historia?id=' + IntToStr(LArchivo.Id);
  LSalida := TArmadorFicha.Create(TrF('Por qué está así la línea %d de %s', [LLinea, ExtractFileName(LArchivo.Ruta)]),
    TArmadorFicha.EnCorto(ATexto), '/archivo/ver?id=' + IntToStr(LArchivo.Id) + '&linea=' + IntToStr(LLinea) + '#L' + IntToStr(LLinea));
  try
    if LDe.SinConfirmar then
      LSalida.Grupo(Tr('Todavía no está en ningún commit'))
    else
    begin
      LSalida.Grupo(Tr('El último commit que la cambió'));
      LSalida.Poner(LDe.Commit.Asunto, LHistoria);
      LSalida.Poner(LDe.Commit.Fecha + ' · ' + LDe.Commit.Autor + ' · ' + Copy(LDe.Commit.CommitGit, 1, 10), LHistoria);
    end;
    LSalida.Grupo(TextoDeLlegada(LDe.Commit.Llegada, LDe.SinConfirmar, Integer(Length(LDe.Commit.Encargos))));
    for I := 0 to Integer(Length(LDe.Commit.Encargos)) - 1 do
      if (I < MaxEncargos) and TEncargos.Obtener(LDe.Commit.Encargos[I], LEncargo) then
      begin
        LSalida.Poner(Copy(LEncargo.Inicio, 1, 16) + ' · ' + Tr('pediste:') + ' ' + TJornadas.EnCorto(LEncargo.Peticion),
          '/encargo?id=' + IntToStr(LEncargo.Id));
        if LEncargo.Respuesta <> '' then
          LSalida.Poner('    ' + Tr('respondió:') + ' ' + TJornadas.EnCorto(LEncargo.Respuesta), '/encargo?id=' + IntToStr(LEncargo.Id));
      end;
    AJson := LSalida.Json;
    Result := True;
  finally
    LSalida.Free;
  end;
end;

class function TEditorIde.Partir(const ASalida: string): TArray<TParteParche>;
var
  LLinea: string;
  LUna: TParteParche;
  LTexto: TStringBuilder;
  LHay: Boolean;
  LLargo: Integer;
begin
  Result := nil;
  LUna := Default(TParteParche);
  LHay := False;
  LTexto := TStringBuilder.Create;
  try
    for LLinea in ASalida.Split([#10]) do
    begin
      if LLinea.StartsWith('diff --git ') then
      begin
        if LHay then
        begin
          LUna.Parche := LTexto.ToString;
          Result := Result + [LUna];
        end;
        LTexto.Clear;
        // «diff --git a/x b/x»: sin renombrados, las dos mitades son la misma ruta.
        LLargo := (Length(LLinea.TrimRight([#13])) - Length('diff --git a/ b/')) div 2;
        LUna.Ruta := Copy(LLinea, Length('diff --git a/') + 1, LLargo);
        LHay := LUna.Ruta <> '';
      end;
      LTexto.Append(LLinea).Append(#10);
    end;
    if LHay then
    begin
      LUna.Parche := LTexto.ToString;
      Result := Result + [LUna];
    end;
  finally
    LTexto.Free;
  end;
end;

/// <summary>El cambio de un archivo en la ficha, con sus primeras líneas.</summary>
procedure PonerCambio(ASalida: TArmadorFicha; const AEstado, ARelativa, ARuta: string; const AParche: string);
var
  LCambio: TCambioArchivo;
  LLinea: TLineaCambio;
  LAnadidas, LQuitadas, LSitio, LPuestas, LCorrimiento: Integer;
  LHuella: string;
begin
  LCambio := TCambiosEncargo.LeerParche(AParche);
  LAnadidas := 0;
  LQuitadas := 0;
  for LLinea in LCambio.Lineas do
    case LLinea.Tipo of
      tcAnadida: Inc(LAnadidas);
      tcQuitada: Inc(LQuitadas);
    end;
  LHuella := AParche;
  if LHuella = '' then
    // Uno nuevo que git aún no sigue: vale su contenido.
    try
      if TFile.Exists(ARuta) then
        if TFile.GetSize(ARuta) <= MaxBytes then
          LHuella := THashSHA2.GetHashStringFromFile(ARuta)
        else
          LHuella := IntToStr(TFile.GetSize(ARuta)) + DateTimeToStr(TFile.GetLastWriteTime(ARuta));
    except
      on Exception do
        LHuella := '?';
    end;
  ASalida.Archivo(AEstado + ' · ' + ARelativa + IfThen(AParche = '', '', Format(' (+%d −%d)', [LAnadidas, LQuitadas])), ARuta,
    Copy(THashSHA2.GetHashString(LHuella), 1, 16));
  if LCambio.Binario then
    ASalida.Poner(Tr('No es un archivo de texto: no hay líneas que enseñar.'), '')
  else if AParche = '' then
    ASalida.Poner(Tr('Es nuevo: ábrelo para verlo.'), TFichasIde.UrlDeVer(ARuta), ARuta);
  LPuestas := 0;
  LCorrimiento := 0;
  for LLinea in LCambio.Lineas do
  begin
    // El parche no trae las líneas de alrededor: el sitio de una quitada sale de su número de antes y lo cambiado por encima.
    case LLinea.Tipo of
      tcAnadida:
        begin
          LSitio := LLinea.Despues;
          Inc(LCorrimiento);
        end;
      tcQuitada:
        begin
          LSitio := Max(1, LLinea.Antes + LCorrimiento);
          Dec(LCorrimiento);
        end;
    else
      Continue;
    end;
    Inc(LPuestas);
    if LPuestas > TEditorIde.MaxLineasArchivo then
    begin
      ASalida.Poner(TrF('… y %d líneas más', [LAnadidas + LQuitadas - TEditorIde.MaxLineasArchivo]), '', ARuta, LSitio);
      Break;
    end;
    ASalida.Poner(IntToStr(LSitio) + IfThen(LLinea.Tipo = tcAnadida, ' + ', ' − ') + LLinea.Texto, '', ARuta, LSitio);
  end;
end;

class function TEditorIde.Revision(const ARuta: string; out AJson, AError: string): Boolean;
var
  LArchivo: TArchivoIndexado;
  LTrabajoId, LTotal: Integer;
  LTrabajo, LRaiz, LEntrada, LRelativa, LEstado: string;
  LResultado: TResultadoGit;
  LPartes: TArray<TParteParche>;
  LParte: TParteParche;
  LSalida: TArmadorFicha;
  LNuevos: TArray<string>;

  function Completa(const ARelativa: string): string;
  begin
    Result := IncludeTrailingPathDelimiter(LRaiz) + ARelativa.Replace('/', '\');
  end;

begin
  AJson := '';
  AError := SinArchivo;
  if not TFichasIde.Localizar(ARuta, LArchivo, LTrabajoId, LTrabajo) then
    Exit(False);
  AError := Tr('No está en un repositorio git: no se sabe qué ha cambiado.');
  LRaiz := ExtractFileDir(LArchivo.Ruta);
  if not TDirectory.Exists(LRaiz) then
    Exit(False);
  LResultado := TGit.Ejecutar(LRaiz, ['rev-parse', '--show-toplevel']);
  if not LResultado.Correcto then
    Exit(False);
  LRaiz := Trim(LResultado.Salida).Replace('/', '\');
  LResultado := TGit.Ejecutar(LRaiz, ['--no-optional-locks', 'ls-files', '--others', '--exclude-standard', '-z']);
  LNuevos := nil;
  if LResultado.Correcto then
    for LEntrada in LResultado.Salida.Split([#0]) do
      if Trim(LEntrada) <> '' then
        LNuevos := LNuevos + [LEntrada];
  // Sin ningún commit todavía no hay HEAD: solo salen los nuevos.
  LPartes := nil;
  LResultado := TGit.Ejecutar(LRaiz, ['--no-optional-locks', '-c', 'core.quotepath=off', '-c', 'core.safecrlf=false', 'diff', 'HEAD',
    '--no-color', '--no-ext-diff', '--no-textconv', '--no-renames', '--unified=0', '--src-prefix=a/', '--dst-prefix=b/']);
  if LResultado.Correcto then
    LPartes := Partir(LResultado.Salida);
  LTotal := Integer(Length(LPartes) + Length(LNuevos));
  LSalida := TArmadorFicha.Create(TrF('Por revisar antes del commit en %s', [ExtractFileName(LRaiz)]),
    IfThen(LTotal = 0, Tr('No hay cambios sin commit.'), IfThen(LTotal > MaxArchivos, TrF('Archivos: %d · solo salen los primeros %d',
    [LTotal, MaxArchivos]), TrF('Archivos: %d', [LTotal]))), '/atencion');
  try
    LTotal := 0;
    for LParte in LPartes do
    begin
      Inc(LTotal);
      if LTotal > MaxArchivos then
        Break;
      LEstado := Tr('modificado');
      if LParte.Parche.Contains(#10'deleted file mode ') then
        LEstado := Tr('borrado')
      else if LParte.Parche.Contains(#10'new file mode ') then
        LEstado := Tr('nuevo');
      PonerCambio(LSalida, LEstado, LParte.Ruta, Completa(LParte.Ruta), LParte.Parche);
    end;
    for LRelativa in LNuevos do
    begin
      Inc(LTotal);
      if LTotal > MaxArchivos then
        Break;
      PonerCambio(LSalida, Tr('nuevo'), LRelativa, Completa(LRelativa), '');
    end;
    AJson := LSalida.Json;
    AError := '';
    Result := True;
  finally
    LSalida.Free;
  end;
end;

/// <summary>La rutina que contiene la línea: la de dentro, si hay una anidada.</summary>
function RutinaDe(AArchivoId, ALinea: Integer; out ARutina: TSimboloArchivo): Boolean;
var
  LUno: TSimboloArchivo;
begin
  Result := False;
  for LUno in TLectura.SimbolosDeArchivo(AArchivoId) do
    if MatchText(LUno.Tipo, ['procedure', 'function', 'constructor', 'destructor']) and (LUno.LineaInicio <= ALinea) and
      (LUno.LineaFin >= ALinea) and (not Result or (LUno.LineaInicio >= ARutina.LineaInicio)) then
    begin
      ARutina := LUno;
      Result := True;
    end;
end;

function Etiqueta(const ARutina: TSimboloArchivo): string;
begin
  Result := IfThen(ARutina.Padre = '', '', ARutina.Padre + '.') + ARutina.Nombre;
end;

/// <summary>Dónde está implementada una rutina: la de su unidad que más líneas ocupa.</summary>
function Situada(ATrabajoId: Integer; const AEtiqueta: string; out ARutina: TRutinaRef): Boolean;
var
  LUnidad, LNombre: string;
  LUna: TRutinaRef;
begin
  Result := False;
  LNombre := Copy(AEtiqueta, LastDelimiter('.', AEtiqueta) + 1, MaxInt);
  LUnidad := TSecuencia.UnidadDe(ATrabajoId, AEtiqueta);
  for LUna in TLectura.Rutinas(ATrabajoId, LNombre) do
    if ((LUnidad = '') or SameText(ChangeFileExt(ExtractFileName(LUna.Ruta), ''), LUnidad) or
      SameText(ExtractFileName(LUna.Ruta), LUnidad)) and
      (not Result or (LUna.LineaFin - LUna.LineaInicio > ARutina.LineaFin - ARutina.LineaInicio)) then
    begin
      ARutina := LUna;
      Result := True;
    end;
end;

class function TEditorIde.Llamadas(const ARuta: string; ALinea: Integer; const ATexto: string; out AJson, AError: string): Boolean;
var
  LArchivo: TArchivoIndexado;
  LTrabajoId, LLinea: Integer;
  LTrabajo, LNombre: string;
  LRutina: TSimboloArchivo;
  LImpacto: TImpacto;
  LSalida: TArmadorFicha;

  procedure Lista(const ATitulo: string; const AAristas: TArray<TArista>; AQuienLlama: Boolean);
  var
    LArista: TArista;
    LUna, LVistas: string;
    LSitio: TRutinaRef;
    LPuestas: Integer;
  begin
    LSalida.Grupo(ATitulo);
    LVistas := '|';
    LPuestas := 0;
    for LArista in AAristas do
    begin
      LUna := IfThen(AQuienLlama, LArista.Desde, LArista.Hacia);
      if ContainsText(LVistas, '|' + LUna + '|') then
        Continue;
      LVistas := LVistas + LUna + '|';
      Inc(LPuestas);
      if LPuestas > MaxLlamadas then
        Break;
      if Situada(LTrabajoId, LUna, LSitio) then
        LSalida.Poner(LUna + ' · ' + ExtractFileName(LSitio.Ruta) + ':' + IntToStr(LSitio.LineaInicio), '', LSitio.Ruta,
          LSitio.LineaInicio)
      else
        LSalida.Poner(LUna, '');
    end;
    if LPuestas = 0 then
      LSalida.Poner(Tr('Ninguna en este trabajo.'), '');
  end;

begin
  AJson := '';
  AError := SinArchivo;
  if not TFichasIde.Localizar(ARuta, LArchivo, LTrabajoId, LTrabajo) then
    Exit(False);
  LLinea := LineaEnDisco(Lineas(LArchivo.Ruta), ALinea, ATexto);
  if (LLinea = 0) or not RutinaDe(LArchivo.Id, LLinea, LRutina) then
  begin
    AError := Tr('Pon el cursor dentro de una rutina que ya esté guardada e indexada.');
    Exit(False);
  end;
  AError := '';
  LNombre := Etiqueta(LRutina);
  LImpacto := TAnalisisImpacto.Calcular(LRutina.Nombre);
  LSalida := TArmadorFicha.Create(LNombre, TrF('Riesgo de cambiarla: %s. %s', [LImpacto.Riesgo, LImpacto.Motivo]),
    '/llamadas?trabajo=' + IntToStr(LTrabajoId) + '&name=' + TFichasIde.Codificar(LNombre));
  try
    Lista(Tr('Quién la llama'), TSecuencia.Llamadores(LTrabajoId, LNombre, 1), True);
    Lista(Tr('A quién llama'), TSecuencia.Arbol(LTrabajoId, LNombre, 1), False);
    LSalida.Grupo(Tr('Si la cambias'));
    LSalida.Poner(TrF('Archivos de código que la usan, en todos los trabajos: %d', [LImpacto.UsosCodigo]), '');
    if LImpacto.UsosTests = 0 then
      LSalida.Poner(Tr('Ninguna prueba la nombra.'), '')
    else
      LSalida.Poner(TrF('Archivos de pruebas que la nombran: %d', [LImpacto.UsosTests]), '');
    LSalida.Poner(Tr('Se busca por nombre: dos rutinas que se llamen igual se mezclan.'), '');
    AJson := LSalida.Json;
    Result := True;
  finally
    LSalida.Free;
  end;
end;

class function TEditorIde.Ejemplos(const ANombre, ARuta: string; out AJson, AError: string): Boolean;
const
  PorArchivo = 2;
  Alrededor = 2;
var
  LNombre, LSuyo: string;
  LArchivo: TArchivoIndexado;
  LTrabajoId, LTotal, LProyectos, I, J: Integer;
  LTrabajos: TArray<TTrabajo>;
  LTrabajo: TTrabajo;
  LConsulta: TConsulta;
  LUno: TArchivoEncontrado;
  LTextos: TArray<string>;
  LSalida: TArmadorFicha;
  LInicio: UInt64;
  LCortado: Boolean;
begin
  AJson := '';
  LNombre := Trim(ANombre);
  AError := Tr('Pon el cursor sobre el nombre de una rutina, una clase o una variable.');
  if (Length(LNombre) > 200) or not TRegEx.IsMatch(LNombre, '^[\p{L}_][\w]*(\.[\p{L}_][\w]*)*$') then
    Exit(False);
  AError := '';
  TFichasIde.Localizar(ARuta, LArchivo, LTrabajoId, LSuyo);
  TFabricaConexiones.BloquearLectura;
  try
    LTrabajos := TRepositorioTrabajos.ListarPorNombre(TFabricaConexiones.Conexion, True);
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
  LInicio := GetTickCount64;
  LProyectos := 0;
  LCortado := False;
  LSalida := TArmadorFicha.Create(TrF('Ejemplos de %s en tus otros proyectos', [LNombre]), '',
    '/buscar?q=' + TFichasIde.Codificar(LNombre) + '&modo=usos');
  try
    for LTrabajo in LTrabajos do
    begin
      if SameText(LTrabajo.Nombre, LSuyo) then
        Continue;
      LCortado := (LProyectos >= MaxProyectos) or (GetTickCount64 - LInicio > MsEjemplos);
      if LCortado then
        Break;
      LConsulta := TParserConsulta.Analizar('');
      LConsulta.Raiz := LTrabajo.Nombre;
      // Uno por proyecto: interesan formas distintas de usarlo, no todas las de uno.
      for LUno in TBuscador.PrimerosUsos(LNombre, LConsulta, 1, LTotal) do
      begin
        if Length(LUno.Lineas) = 0 then
          Continue;
        Inc(LProyectos);
        LSalida.Grupo(LTrabajo.Nombre + ' · ' + LUno.Nombre);
        LTextos := Lineas(LUno.Ruta);
        for I := 0 to Min(PorArchivo, Integer(Length(LUno.Lineas))) - 1 do
        begin
          if I > 0 then
            LSalida.Poner('…', '');
          for J := Max(1, LUno.Lineas[I].Numero - Alrededor) to Min(Integer(Length(LTextos)), LUno.Lineas[I].Numero + Alrededor) do
            LSalida.Poner(IntToStr(J) + '  ' + LTextos[J - 1], '', LUno.Ruta, J);
        end;
      end;
    end;
    if LProyectos = 0 then
      LSalida.Subtitulo(IfThen(LCortado, Tr('Son muchos proyectos: no ha dado tiempo a mirarlos todos.'),
        Tr('No se usa en ningún otro proyecto indexado.')))
    else
      LSalida.Subtitulo(TrF('Proyectos: %d', [LProyectos]) + IfThen(LCortado, ' · ' + Tr('puede haber más'), ''));
    AJson := LSalida.Json;
    Result := True;
  finally
    LSalida.Free;
  end;
end;

class function TEditorIde.Significado(const ACodigo: string): string;
begin
  case IndexText(ACodigo, ['E2003', 'E2010', 'E2029', 'F2613', 'F1026', 'F2051', 'E2250', 'E2033', 'E2035', 'E2034', 'E2065',
    'E2137', 'E2066', 'E2014', 'E2004', 'E2037', 'E2211', 'E2362', 'E2149', 'E2008']) of
    0: Result := Tr('El compilador no conoce ese nombre: está mal escrito o falta su unidad en el uses.');
    1: Result := Tr('Los tipos de los dos lados no casan.');
    2: Result := Tr('Falta un símbolo justo antes de ahí: mira también la línea anterior.');
    3: Result := Tr('No encuentra esa unidad: falta su carpeta en la ruta de búsqueda.');
    4: Result := Tr('No encuentra ese archivo: revisa la ruta.');
    5: Result := Tr('Hay un .dcu compilado con otra versión de esa unidad: recompila todo.');
    6: Result := Tr('Ninguna de las versiones de esa rutina admite esos parámetros.');
    7: Result := Tr('Un parámetro var u out exige una variable exactamente del mismo tipo.');
    8: Result := Tr('Faltan parámetros en la llamada.');
    9: Result := Tr('Sobran parámetros en la llamada.');
    10: Result := Tr('Está declarada, pero falta escribirla en implementation.');
    11: Result := Tr('El antepasado no tiene ese método: sobra override o cambió el nombre.');
    12: Result := Tr('Falta un operador o un punto y coma.');
    13: Result := Tr('Ahí se esperaba una instrucción, y eso es una expresión.');
    14: Result := Tr('Ese nombre ya está declarado.');
    15: Result := Tr('La declaración y la implementación no son iguales.');
    16: Result := Tr('La declaración no coincide con la de la interfaz.');
    17: Result := Tr('Es un miembro privado o protegido de otra unidad.');
    18: Result := Tr('Esa clase no tiene una propiedad por defecto.');
    19: Result := Tr('Los tipos no se pueden comparar u operar entre sí.');
  else
    Result := '';
  end;
end;

class function TEditorIde.Error(const ATexto: string; out AJson, AError: string): Boolean;
var
  LSitio, LCodigo, LNombre: TMatch;
  LRuta, LRutina, LSignifica, LBuscado: string;
  LLinea, LArchivoId, LCasos: Integer;
  LFiltro: TFiltroBitacora;
  LFallo: TAccionAgente;
  LArreglos: TArray<TAccionAgente>;
  LSalida: TArmadorFicha;
begin
  AJson := '';
  LSitio := TRegEx.Match(ATexto, '([A-Za-z]:\\[^(\r\n]*?\.(?:pas|dpr|inc)|[^\s(\r\n]+\.(?:pas|dpr|inc))\((\d+)(?:,\d+)?\)', [roIgnoreCase]);
  LCodigo := TRegEx.Match(ATexto, '\b[EFWH]\d{4}\b');
  if not LSitio.Success and not LCodigo.Success then
  begin
    AError := Tr('No parece un mensaje del compilador: cópialo entero, con su archivo y su código (E2003).');
    Exit(False);
  end;
  AError := '';
  LNombre := TRegEx.Match(ATexto, '''([^'']+)''');
  LSalida := TArmadorFicha.Create(IfThen(LCodigo.Success, TrF('Error %s', [LCodigo.Value]), Tr('Un error del compilador')), '', '/bitacora');
  try
    LSalida.Grupo(Tr('El mensaje'));
    LSalida.Poner(ATexto, '');
    if LSitio.Success then
    begin
      LLinea := StrToIntDef(LSitio.Groups[2].Value, 0);
      LArchivoId := 0;
      TLectura.ArchivoPorNombre(ExtractFileName(LSitio.Groups[1].Value), LSitio.Groups[1].Value, LArchivoId, LRuta);
      if LArchivoId > 0 then
      begin
        LRutina := TLectura.RutinaEnLinea(LArchivoId, LLinea);
        LSalida.Poner(TrF('Ir a %s', [ExtractFileName(LRuta) + ':' + IntToStr(LLinea)]) + IfThen(LRutina = '', '', ' · ' + LRutina), '',
          LRuta, LLinea);
      end;
    end;
    LSignifica := '';
    if LCodigo.Success then
      LSignifica := Significado(LCodigo.Value);
    if LSignifica <> '' then
    begin
      LSalida.Grupo(Tr('Qué quiere decir'));
      LSalida.Poner(LSignifica, '');
    end;
    LSalida.Grupo(Tr('Otras veces'));
    LCasos := 0;
    if LCodigo.Success then
    begin
      LFiltro := Default(TFiltroBitacora);
      LFiltro.Resultado := 'fallo';
      LFiltro.Limite := TBitacora.MaxListado;
      LBuscado := '';
      if LNombre.Success then
        LBuscado := LNombre.Groups[1].Value;
      for LFallo in TBitacora.Listar(LFiltro) do
      begin
        if not ContainsText(LFallo.Resumen + #10 + LFallo.Detalle, LCodigo.Value) then
          Continue;
        Inc(LCasos);
        LSalida.Poner(Copy(LFallo.Fecha, 1, 16) + ' · ' + LFallo.Resumen + IfThen((LBuscado <> '') and
          ContainsText(LFallo.Resumen + LFallo.Detalle, LBuscado), ' · ' + Tr('el mismo nombre'), ''), '/bitacora');
        // Lo siguiente que salió bien en esa sesión: es una pista, no una prueba.
        LFiltro := Default(TFiltroBitacora);
        LFiltro.Sesion := LFallo.Sesion;
        LFiltro.Trabajo := LFallo.Trabajo;
        LFiltro.Resultado := 'ok';
        LFiltro.Desde := LFallo.Fecha;
        LFiltro.Ascendente := True;
        LFiltro.Limite := 1;
        LArreglos := nil;
        if LFallo.Sesion <> '' then
          LArreglos := TBitacora.Listar(LFiltro);
        if Length(LArreglos) > 0 then
          LSalida.Poner('    ' + Tr('después salió bien:') + ' ' + LArreglos[0].Resumen, '/bitacora');
        if LCasos >= MaxCasos then
          Break;
      end;
    end;
    if LCasos = 0 then
      LSalida.Poner(Tr('La bitácora no tiene ningún fallo con ese código.'), '');
    AJson := LSalida.Json;
    Result := True;
  finally
    LSalida.Free;
  end;
end;

class function TEditorIde.Fallidas(const ASalida: string): TArray<TPruebaFallida>;
var
  LLinea, LLimpia: string;
  LUna: TPruebaFallida;
  LEnFallos: Boolean;
begin
  Result := nil;
  LEnFallos := False;
  for LLinea in ASalida.Replace(#13, '').Split([#10]) do
  begin
    LLimpia := Trim(LLinea);
    if (LLimpia = 'Failing Tests') or (LLimpia = 'Tests With Errors') then
      LEnFallos := True
    else if LEnFallos and LLimpia.StartsWith('Message:') then
    begin
      if Length(Result) > 0 then
        Result[High(Result)].Mensaje := Trim(Copy(LLimpia, 9, MaxInt));
    end
    else if LEnFallos and TRegEx.IsMatch(LLimpia, '^\w+(\.\w+){2,}(\(.*\))?$') then
    begin
      LUna.Nombre := LLimpia;
      LUna.Mensaje := '';
      Result := Result + [LUna];
    end;
  end;
end;

class function TEditorIde.Rutina(const ARuta: string; ALinea: Integer; const ATexto: string; out ANombre, ACodigo,
  AError: string): Boolean;
var
  LArchivo: TArchivoIndexado;
  LTrabajoId, LLinea: Integer;
  LTrabajo: string;
  LTextos: TArray<string>;
  LRutina: TSimboloArchivo;
begin
  ANombre := '';
  ACodigo := '';
  AError := SinArchivo;
  if not TFichasIde.Localizar(ARuta, LArchivo, LTrabajoId, LTrabajo) then
    Exit(False);
  LTextos := Lineas(LArchivo.Ruta);
  LLinea := LineaEnDisco(LTextos, ALinea, ATexto);
  Result := (LLinea > 0) and RutinaDe(LArchivo.Id, LLinea, LRutina);
  if not Result then
  begin
    AError := Tr('Pon el cursor dentro de una rutina que ya esté guardada e indexada.');
    Exit;
  end;
  AError := '';
  ANombre := Etiqueta(LRutina);
  ACodigo := string.Join(sLineBreak, Copy(LTextos, LRutina.LineaInicio - 1, LRutina.LineaFin - LRutina.LineaInicio + 1));
end;

end.
