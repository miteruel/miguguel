// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.TuGuguel;

// TuGuguel: crea un proyecto nuevo con las unidades de MiGuguel que necesita (cierre de dependencias desde el índice),
// lo compila con dcc64 y deja el resultado en su carpeta. Las agrupaciones son las de MiGuguel.dpr (SIN_*).

interface

type
  TGrupoTuGuguel = record
    Nombre: string;
    Unidades: TArray<string>;
  end;

  TPlanTuGuguel = record
    Nombre: string;
    Destino: string;
    Origen: string;
    /// <summary>True: el proyecto apunta a las unidades originales en lugar de copiarlas.</summary>
    Enlazar: Boolean;
    /// <summary>True: versión web mínima (servidor propio en el puerto Puerto) en lugar de consola.</summary>
    Web: Boolean;
    Puerto: Integer;
    Grupos: TArray<string>;
    /// <summary>Nombre de cada unidad del proyecto (sin ruta ni extensión).</summary>
    Unidades: TArray<string>;
    /// <summary>Ruta relativa bajo src\ de cada unidad, en el mismo orden que Unidades.</summary>
    Archivos: TArray<string>;
  end;

  TTuGuguel = class sealed
  public
    /// <summary>
    /// Carpeta donde se crean los proyectos: la de FijarCarpeta si se fijó, si no la clave TuGuguelCarpeta del .ini y, si
    /// está vacía, E:\proyectos-tuguguel.
    /// </summary>
    class function Carpeta: string; static;
    /// <summary>Cambia la carpeta de proyectos (las pruebas la apuntan a una carpeta temporal).</summary>
    class procedure FijarCarpeta(const ARuta: string); static;
    /// <summary>Unidades raíz de un proyecto web custom: indexador, búsqueda y su configuración y arranque propios.</summary>
    class function ExtrasCustom: TArray<string>; static;
    /// <summary>
    /// Raíz de MiGuguel (la carpeta con MiGuguel.dpr) a partir de la raíz del trabajo «miguguel»: la misma carpeta, o su
    /// padre si el trabajo indexa solo src\. False si no está en ninguna de las dos.
    /// </summary>
    class function RaizDeProyecto(const ARaizTrabajo: string; out ARaiz: string): Boolean; static;
    /// <summary>Agrupaciones de MiGuguel.dpr (bloques {$IFNDEF SIN_...}).</summary>
    class function Grupos(const ARaiz: string): TArray<TGrupoTuGuguel>; static;
    /// <summary>
    /// Cierre de dependencias de la base y de los grupos elegidos, leyendo los uses de los archivos bajo ARaizOrigen
    /// (la raíz de MiGuguel). No lee la base de datos: quien llama decide de dónde sale la raíz.
    /// </summary>
    class function Planificar(const ARaizOrigen, ANombre: string; const AGrupos: TArray<string>;
      out APlan: TPlanTuGuguel; out AMotivo: string; AWeb: Boolean = False;
      AExtra: TArray<string> = nil): Boolean; static;
    /// <summary>Crea la carpeta del proyecto: copia las unidades, escribe el .dpr y compilar.cmd.</summary>
    class function Crear(const APlan: TPlanTuGuguel; out AMotivo: string): Boolean; static;
    /// <summary>Lanza la compilación en segundo plano. El resultado sale en salida\estado.txt y salida\compilacion.log.</summary>
    class function Compilar(const ANombre: string; out AMotivo: string): Boolean; static;
    /// <summary>Estado de la última compilación y las últimas líneas del log.</summary>
    class function Resultado(const ANombre: string): string; static;
    /// <summary>Nombres de los proyectos ya creados.</summary>
    class function Proyectos: TArray<string>; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.Generics.Collections,
  System.IOUtils,
  System.Math,
  System.RegularExpressions,
  System.SysUtils,
  Winapi.ShellAPI,
  Winapi.Windows,
  MiGuguel.Nucleo.Entorno;

const
  // Versión web mínima: su servidor y su enrutador, sin la base de consola.
  BaseWeb: array[0..2] of string = ('MiGuguel.Web.Minimo.Servidor', 'MiGuguel.Web.Minimo.Enrutador', 'MiGuguel.Web.Custom.Pagina');
  PuertoWebPorDefecto = 6969;
  // Grupo que no sale del .dpr: ver TTuGuguel.Grupos.
  GrupoMakerAi = 'makerai';

  // Carpeta de RAD Studio si no está definida la variable BDS (la misma que usa construir.cmd).
  BdsPorDefecto = 'C:\Program Files (x86)\Embarcadero\Studio\37.0';
  // Unidades de base: configuración, conexión y registro. Sin Aplicacion, que arrastra el indexador y la semántica.
  Base: array[0..2] of string = ('MiGuguel.Nucleo.Configuracion', 'MiGuguel.Datos.Conexion', 'MiGuguel.Nucleo.Registro');

function ValidoNombre(const ANombre: string): Boolean;
var
  I: Integer;
begin
  Result := (ANombre <> '') and (Length(ANombre) <= 40) and not CharInSet(ANombre[1], ['0'..'9']);
  if not Result then
    Exit;
  for I := 1 to Length(ANombre) do
    if not CharInSet(ANombre[I], ['a'..'z', 'A'..'Z', '0'..'9', '_']) then
      Exit(False);
end;

function ExtraerUses(const ATexto: string): TArray<string>;
var
  LLimpio: string;
  LCoincidencia: TMatch;
  LNombre: string;
  LLista: TList<string>;
begin
  // Quita comentarios y directivas para no leer nombres que no son uses.
  LLimpio := TRegEx.Replace(ATexto, '\(\*.*?\*\)', ' ', [roSingleLine]);
  LLimpio := TRegEx.Replace(LLimpio, '\{.*?\}', ' ', [roSingleLine]);
  LLimpio := TRegEx.Replace(LLimpio, '//[^\r\n]*', ' ');
  LLista := TList<string>.Create;
  try
    for LCoincidencia in TRegEx.Matches(LLimpio, '\buses\b([^;]*);', [roIgnoreCase]) do
      for LNombre in TRegEx.Split(LCoincidencia.Groups[1].Value, '[\s,]+') do
        if LNombre <> '' then
          LLista.Add(LowerCase(LNombre));
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

function MapaUnidades(const ARaizSrc: string): TDictionary<string, string>;
var
  LRuta: string;
begin
  // Nombre de unidad en minúsculas -> ruta del .pas. El nombre del archivo es el de la unidad.
  Result := TDictionary<string, string>.Create;
  for LRuta in TDirectory.GetFiles(ARaizSrc, '*.pas', TSearchOption.soAllDirectories) do
    Result.AddOrSetValue(LowerCase(ChangeFileExt(ExtractFileName(LRuta), '')), LRuta);
end;
const
  CarpetaPorDefecto = 'E:\proyectos-tuguguel';

var
  /// <summary>La que fija FijarCarpeta (las pruebas); vacía, manda la configuración.</summary>
  GCarpeta: string = '';

class function TTuGuguel.Carpeta: string;
begin
  // Antes era siempre E:\proyectos-tuguguel: una copia aislada de MiGuguel creaba sus proyectos fuera de su carpeta.
  if GCarpeta <> '' then
    Exit(GCarpeta);
  if (TEntorno.Configuracion <> nil) and (TEntorno.Configuracion.TuGuguelCarpeta <> '') then
    Exit(TEntorno.Configuracion.TuGuguelCarpeta);
  Result := CarpetaPorDefecto;
end;

class function TTuGuguel.ExtrasCustom: TArray<string>;
begin
  Result := ['MiGuguel.Indexador.Motor', 'MiGuguel.Busqueda.Buscador', 'MiGuguel.Nucleo.ConfiguracionMinima',
    'MiGuguel.Web.Custom.Arranque', 'MiGuguel.Web.Custom.Busqueda', 'MiGuguel.Web.Custom.Pagina', 'MiGuguel.Indexador.Gestor',
    'MiGuguel.Web.Custom.Utilidades', 'MiGuguel.Web.Custom.Codigo'];
end;

class procedure TTuGuguel.FijarCarpeta(const ARuta: string);
begin
  GCarpeta := ARuta;
end;

class function TTuGuguel.RaizDeProyecto(const ARaizTrabajo: string; out ARaiz: string): Boolean;
var
  LCandidata, LPadre: string;
begin
  ARaiz := '';
  LCandidata := ExcludeTrailingPathDelimiter(ARaizTrabajo);
  if LCandidata = '' then
    Exit(False);
  if TFile.Exists(TPath.Combine(LCandidata, 'MiGuguel.dpr')) then
  begin
    ARaiz := LCandidata;
    Exit(True);
  end;
  LPadre := ExtractFileDir(LCandidata);
  if (LPadre <> '') and (LPadre <> LCandidata) and TFile.Exists(TPath.Combine(LPadre, 'MiGuguel.dpr')) then
  begin
    ARaiz := LPadre;
    Exit(True);
  end;
  Result := False;
end;

class function TTuGuguel.Grupos(const ARaiz: string): TArray<TGrupoTuGuguel>;
var
  LLineas: TArray<string>;
  LPila: TStack<string>;
  LGrupos: TList<TGrupoTuGuguel>;
  LLinea, LNombre: string;
  LRegistro: TGrupoTuGuguel;
  LIndice, I: Integer;
begin
  // Cada bloque {$IFNDEF SIN_<GRUPO>} agrupa las unidades que tiene dentro (una por línea de uses con «in»).
  LGrupos := TList<TGrupoTuGuguel>.Create;
  LPila := TStack<string>.Create;
  try
    LLineas := TFile.ReadAllLines(TPath.Combine(ARaiz, 'MiGuguel.dpr'), TEncoding.UTF8);
    for LLinea in LLineas do
      if TRegEx.IsMatch(LLinea, '\{\$IFNDEF SIN_\w+\}') then
        LPila.Push(LowerCase(TRegEx.Match(LLinea, 'SIN_(\w+)').Groups[1].Value))
      else if TRegEx.IsMatch(LLinea, '\{\$ENDIF\}') then
      begin
        if LPila.Count > 0 then
          LPila.Pop;
      end
      else if (LPila.Count > 0) and TRegEx.IsMatch(LLinea, '^\s*MiGuguel\.[\w.]+ in ''') then
      begin
        LNombre := LPila.Peek;
        LIndice := -1;
        for I := 0 to Integer(LGrupos.Count) - 1 do
          if SameText(LGrupos[I].Nombre, LNombre) then
            LIndice := I;
        if LIndice < 0 then
        begin
          LRegistro := Default(TGrupoTuGuguel);
          LRegistro.Nombre := LNombre;
          LGrupos.Add(LRegistro);
          LIndice := Integer(LGrupos.Count) - 1;
        end;
        LRegistro := LGrupos[LIndice];
        SetLength(LRegistro.Unidades, Length(LRegistro.Unidades) + 1);
        LRegistro.Unidades[High(LRegistro.Unidades)] := LowerCase(Trim(TRegEx.Match(LLinea, 'MiGuguel\.[\w.]+').Value));
        LGrupos[LIndice] := LRegistro;
      end;
    // MakerAI no es un bloque del .dpr (su código está dentro de unidades con {$IFNDEF SIN_MAKERAI}), pero se ofrece como grupo
    // si el origen trae la unidad y la biblioteca de terceros: sin vendor\MakerAi-13 el proyecto no compilaría.
    if TFile.Exists(TPath.Combine(ARaiz, 'src\Semantica\MiGuguel.Semantica.MakerAi.pas')) and
      TDirectory.Exists(TPath.Combine(ARaiz, 'vendor\MakerAi-13\Source')) then
    begin
      LRegistro := Default(TGrupoTuGuguel);
      LRegistro.Nombre := GrupoMakerAi;
      LRegistro.Unidades := ['miguguel.semantica.makerai'];
      LGrupos.Add(LRegistro);
    end;
    Result := LGrupos.ToArray;
  finally
    LPila.Free;
    LGrupos.Free;
  end;
end;

class function TTuGuguel.Planificar(const ARaizOrigen, ANombre: string; const AGrupos: TArray<string>;
  out APlan: TPlanTuGuguel; out AMotivo: string; AWeb: Boolean; AExtra: TArray<string>): Boolean;
var
  LMapa: TDictionary<string, string>;
  LVistos: TDictionary<string, Boolean>;
  LCola: TQueue<string>;
  LCierre: TList<string>;
  LPartida: TList<string>;
  LGrupos: TArray<TGrupoTuGuguel>;
  LRaizSrc, LTexto, LActual, LUsada, LRuta, LRel: string;
  I, J: Integer;
  LEncontrado: Boolean;
begin
  Result := False;
  AMotivo := '';
  APlan := Default(TPlanTuGuguel);
  if not ValidoNombre(ANombre) then
  begin
    AMotivo := Tr('El nombre solo puede tener letras sin acento, números y guion bajo (hasta 40, sin empezar por número).');
    Exit;
  end;
  APlan.Nombre := ANombre;
  APlan.Destino := TPath.Combine(Carpeta, ANombre);
  APlan.Grupos := AGrupos;
  APlan.Web := AWeb;
  APlan.Puerto := PuertoWebPorDefecto;
  if AWeb and (Length(AGrupos) > 0) then
  begin
    AMotivo := Tr('Los proyectos web (mínima y custom) no llevan grupos: elige el tipo Consola o desmarca los grupos.');
    Exit;
  end;
  if TDirectory.Exists(APlan.Destino) then
  begin
    AMotivo := TrF('Ya existe un proyecto con ese nombre en %s.', [APlan.Destino]);
    Exit;
  end;

  // El cierre se lee de los archivos, no del índice: un índice desactualizado daba un cierre incompleto.
  APlan.Origen := ARaizOrigen;

  LRaizSrc := IncludeTrailingPathDelimiter(APlan.Origen) + 'src';
  if not TDirectory.Exists(LRaizSrc) then
  begin
    AMotivo := TrF('No existe la carpeta %s.', [LRaizSrc]);
    Exit;
  end;

  LGrupos := Grupos(APlan.Origen);
  LMapa := MapaUnidades(LRaizSrc);
  LPartida := TList<string>.Create;
  LVistos := TDictionary<string, Boolean>.Create;
  LCola := TQueue<string>.Create;
  LCierre := TList<string>.Create;
  try
    // Partida: la base y las unidades de los grupos elegidos.
    if AWeb then
      for I := 0 to Integer(High(BaseWeb)) do
        LPartida.Add(LowerCase(BaseWeb[I]))
    else
      for I := 0 to Integer(High(Base)) do
        LPartida.Add(LowerCase(Base[I]));
    // Unidades raíz adicionales (un proyecto custom que añade, por ejemplo, el indexador).
    for I := 0 to Integer(High(AExtra)) do
      LPartida.Add(LowerCase(AExtra[I]));
    for J := 0 to Integer(High(AGrupos)) do
    begin
      LEncontrado := False;
      for I := 0 to Integer(High(LGrupos)) do
        if SameText(LGrupos[I].Nombre, AGrupos[J]) then
        begin
          LEncontrado := True;
          for LUsada in LGrupos[I].Unidades do
            LPartida.Add(LUsada);
        end;
      if not LEncontrado then
      begin
        AMotivo := TrF('No hay ningún grupo llamado «%s».', [AGrupos[J]]);
        Exit;
      end;
    end;
    for LActual in LPartida do
      if not LVistos.ContainsKey(LActual) then
      begin
        LVistos.Add(LActual, True);
        LCola.Enqueue(LActual);
      end;

    // Cierre: los uses de cada archivo, leídos del disco, hasta que no aparezca nada nuevo.
    while LCola.Count > 0 do
    begin
      LActual := LCola.Dequeue;
      LCierre.Add(LActual);
      if not LMapa.TryGetValue(LActual, LRuta) then
        Continue;
      LTexto := TFile.ReadAllText(LRuta, TEncoding.UTF8);
      for LUsada in ExtraerUses(LTexto) do
        if LMapa.ContainsKey(LUsada) and not LVistos.ContainsKey(LUsada) then
        begin
          LVistos.Add(LUsada, True);
          LCola.Enqueue(LUsada);
        end;
    end;

    LCierre.Sort;
    SetLength(APlan.Unidades, 0);
    SetLength(APlan.Archivos, 0);
    for LActual in LCierre do
    begin
      if not LMapa.TryGetValue(LActual, LRuta) then
        Continue;
      LRel := Copy(LRuta, Length(LRaizSrc) + 2, MaxInt);
      SetLength(APlan.Unidades, Length(APlan.Unidades) + 1);
      SetLength(APlan.Archivos, Length(APlan.Archivos) + 1);
      APlan.Unidades[High(APlan.Unidades)] := ChangeFileExt(ExtractFileName(LRuta), '');
      APlan.Archivos[High(APlan.Archivos)] := LRel;
    end;
    Result := Length(APlan.Unidades) > 0;
    if not Result then
      AMotivo := Tr('No se encontró ninguna unidad para el proyecto.');
  finally
    LCierre.Free;
    LCola.Free;
    LVistos.Free;
    LPartida.Free;
    LMapa.Free;
  end;
end;
class function TTuGuguel.Crear(const APlan: TPlanTuGuguel; out AMotivo: string): Boolean;
var
  LDpr, LCmd, LRutas: TStringBuilder;
  LDirs: TDictionary<string, Boolean>;
  LDir, LRuta, LOrigen, LDestino, LVendor, LIncluir, LRecurso, LManual: string;
  I: Integer;

  procedure Agregar(const ACarpeta: string);
  begin
    if not LDirs.ContainsKey(ACarpeta) then
    begin
      LDirs.Add(ACarpeta, True);
      if LRutas.Length > 0 then
        LRutas.Append(';');
      LRutas.Append(ACarpeta);
    end;
  end;

begin
  Result := False;
  AMotivo := '';
  if TDirectory.Exists(APlan.Destino) then
  begin
    AMotivo := TrF('Ya existe %s.', [APlan.Destino]);
    Exit;
  end;
  TDirectory.CreateDirectory(APlan.Destino);
  TDirectory.CreateDirectory(TPath.Combine(APlan.Destino, 'salida'));
  TDirectory.CreateDirectory(TPath.Combine(APlan.Destino, 'dcu'));

  LDirs := TDictionary<string, Boolean>.Create;
  LRutas := TStringBuilder.Create;
  LDpr := TStringBuilder.Create;
  // Documentación básica de TuGuguel: el proyecto la lleva para quien lo use.
  if TFile.Exists(TPath.Combine(APlan.Origen, 'docs\TUGUGUEL_BASICO.md')) then
    TFile.Copy(TPath.Combine(APlan.Origen, 'docs\TUGUGUEL_BASICO.md'), TPath.Combine(APlan.Destino, 'LEEME.md'), True);
  // Manuales de MiGuguel, en docs\ junto al proyecto.
  for LManual in ['MANUAL_USUARIO.md', 'MANUAL_PROGRAMADOR.md', 'MANUAL_IA_AVANZADO.md'] do
    if TFile.Exists(TPath.Combine(TPath.Combine(APlan.Origen, 'docs'), LManual)) then
    begin
      TDirectory.CreateDirectory(TPath.Combine(APlan.Destino, 'docs'));
      TFile.Copy(TPath.Combine(TPath.Combine(APlan.Origen, 'docs'), LManual), TPath.Combine(TPath.Combine(APlan.Destino, 'docs'), LManual), True);
    end;

  // Versión web: el ejecutable necesita sqlite3.dll junto a él para abrir la base de datos.
  if APlan.Web and TFile.Exists(TPath.Combine(APlan.Origen, 'sqlite3.dll')) then
    TFile.Copy(TPath.Combine(APlan.Origen, 'sqlite3.dll'), TPath.Combine(APlan.Destino, 'sqlite3.dll'), True);

  // Versión web: la página usa estos recursos, que el ejecutable busca en estaticos\ junto a él.
  if APlan.Web then
    for LRecurso in ['app.css', 'tema.css', 'minimo.css', 'logo.svg'] do
      if TFile.Exists(TPath.Combine(TPath.Combine(APlan.Origen, 'estaticos'), LRecurso)) then
      begin
        TDirectory.CreateDirectory(TPath.Combine(APlan.Destino, 'estaticos'));
        TFile.Copy(TPath.Combine(TPath.Combine(APlan.Origen, 'estaticos'), LRecurso),
          TPath.Combine(TPath.Combine(APlan.Destino, 'estaticos'), LRecurso), True);
      end;

  LCmd := TStringBuilder.Create;
  try
    // Modo copia: cada unidad se copia byte a byte. Modo enlace: el proyecto usa las unidades originales.
    for I := 0 to Integer(High(APlan.Archivos)) do
      if not APlan.Enlazar then
      begin
        LOrigen := TPath.Combine(IncludeTrailingPathDelimiter(APlan.Origen) + 'src', APlan.Archivos[I]);
        LDestino := TPath.Combine(TPath.Combine(APlan.Destino, 'src'), APlan.Archivos[I]);
        TDirectory.CreateDirectory(ExtractFilePath(LDestino));
        TFile.Copy(LOrigen, LDestino, True);
        // Si la unidad tiene formulario (.dfm), va con ella: el compilador lo busca junto al .pas.
        if TFile.Exists(ChangeFileExt(LOrigen, '.dfm')) then
          TFile.Copy(ChangeFileExt(LOrigen, '.dfm'), ChangeFileExt(LDestino, '.dfm'), True);
      end;

    // Carpetas de búsqueda: relativas al proyecto en modo copia, originales en modo enlace.
    for I := 0 to Integer(High(APlan.Archivos)) do
      if APlan.Enlazar then
        Agregar(IncludeTrailingPathDelimiter(APlan.Origen) + 'src\' + ExcludeTrailingPathDelimiter(ExtractFilePath(APlan.Archivos[I])))
      else
        Agregar(ExcludeTrailingPathDelimiter('src\' + ExtractFilePath(APlan.Archivos[I])));

    // MakerAI (vendor) siempre se busca en el origen: algunos grupos lo usan.
    LVendor := TPath.Combine(APlan.Origen, 'vendor\MakerAi-13\Source');
    LIncluir := '';
    // MakerAI 4.1 incluye uMakerAi.Version.inc (en Source\Core) desde unidades de otras carpetas: hace falta -I.
    if TDirectory.Exists(TPath.Combine(LVendor, 'Core')) then
      LIncluir := ' -I' + TPath.Combine(LVendor, 'Core');
    if TDirectory.Exists(LVendor) then
      for LDir in ['Agents', 'Chat', 'Core', 'Design', 'Embeddings', 'MCPClient', 'MCPServer', 'Memory', 'RAG', 'Tools', 'Utils'] do
        if TDirectory.Exists(TPath.Combine(LVendor, LDir)) then
          Agregar(TPath.Combine(LVendor, LDir));

    LDpr.AppendLine('program ' + APlan.Nombre + ';');
    LDpr.AppendLine;
    LDpr.AppendLine('{$APPTYPE CONSOLE}');
    LDpr.AppendLine;
    LDpr.AppendLine('uses');
    for I := 0 to Integer(High(APlan.Unidades)) do
    begin
      if APlan.Enlazar then
        LRuta := TPath.Combine(IncludeTrailingPathDelimiter(APlan.Origen) + 'src', APlan.Archivos[I])
      else
        LRuta := 'src\' + APlan.Archivos[I];
      LDpr.Append('  ').Append(APlan.Unidades[I]).Append(' in ''').Append(LRuta).Append('''');
      if (I < Integer(High(APlan.Unidades))) or APlan.Web then
        LDpr.AppendLine(',')
      else
        LDpr.AppendLine(';');
    end;
    if APlan.Web then
      LDpr.AppendLine('  Winapi.Windows;');
    LDpr.AppendLine;
    if APlan.Web then
    begin
      LDpr.AppendLine('var');
      LDpr.AppendLine('  LServidor: TServidorMinimo;');
      LDpr.AppendLine('begin');
      LDpr.AppendLine('  LServidor := TServidorMinimo.Create(' + IntToStr(APlan.Puerto) + ');');
      LDpr.AppendLine('  try');
      LDpr.AppendLine('    LServidor.Iniciar;');
      LDpr.AppendLine('    Writeln(''' + APlan.Nombre + ' escuchando en http://127.0.0.1:' + IntToStr(APlan.Puerto) +
        ' (Ctrl+C para parar).'');');
      LDpr.AppendLine('    while True do Winapi.Windows.Sleep(1000);');
      LDpr.AppendLine('  finally');
      LDpr.AppendLine('    LServidor.Detener;');
      LDpr.AppendLine('    LServidor.Free;');
      LDpr.AppendLine('  end;');
      LDpr.AppendLine('end.');
    end
    else
    begin
      LDpr.AppendLine('begin');
      LDpr.AppendLine('  Writeln(''' + APlan.Nombre + ' generado con TuGuguel: ' + IntToStr(Integer(Length(APlan.Unidades))) +
        ' unidades de MiGuguel.'');');
      LDpr.AppendLine('end.');
    end;    TFile.WriteAllText(TPath.Combine(APlan.Destino, APlan.Nombre + '.dpr'), LDpr.ToString, TEncoding.UTF8);

    LCmd.AppendLine('@echo off');
    LCmd.AppendLine('cd /d "%~dp0"');
    LCmd.AppendLine('echo en curso > salida\estado.txt');
    // Como construir.cmd: manda la variable BDS y, si allí no está RAD Studio, se dice en el log.
    LCmd.AppendLine('if not defined BDS set "BDS=' + BdsPorDefecto + '"');
    LCmd.AppendLine('if not exist "%BDS%\bin\rsvars.bat" (');
    LCmd.AppendLine('  echo No se encuentra RAD Studio en "%BDS%". Define la variable BDS con su carpeta.> salida\compilacion.log');
    LCmd.AppendLine('  echo fallo > salida\estado.txt');
    LCmd.AppendLine('  exit /b 1');
    LCmd.AppendLine(')');
    LCmd.AppendLine('call "%BDS%\bin\rsvars.bat" >nul');
    LCmd.AppendLine('dcc64 -B -Q -W -H -NUdcu -E.' + LIncluir + ' -U' + LRutas.ToString + ' ' + APlan.Nombre +
      '.dpr > salida\compilacion.log 2>&1');
    LCmd.AppendLine('if errorlevel 1 (echo fallo > salida\estado.txt) else (echo ok > salida\estado.txt)');
    TFile.WriteAllText(TPath.Combine(APlan.Destino, 'compilar.cmd'), LCmd.ToString, TEncoding.ANSI);
  finally
    LCmd.Free;
    LDpr.Free;
    LRutas.Free;
    LDirs.Free;
  end;
  Result := True;
end;
class function TTuGuguel.Compilar(const ANombre: string; out AMotivo: string): Boolean;
var
  LCarpeta, LArgs: string;
  LResultado: NativeUInt;
begin
  Result := False;
  AMotivo := '';
  if not ValidoNombre(ANombre) then
  begin
    AMotivo := Tr('Nombre no válido.');
    Exit;
  end;
  LCarpeta := TPath.Combine(Carpeta, ANombre);
  if not TFile.Exists(TPath.Combine(LCarpeta, 'compilar.cmd')) then
  begin
    AMotivo := TrF('No existe el proyecto «%s».', [ANombre]);
    Exit;
  end;
  LArgs := '/c "' + TPath.Combine(LCarpeta, 'compilar.cmd') + '"';
  LResultado := ShellExecute(0, 'open', 'cmd.exe', PChar(LArgs), PChar(LCarpeta), SW_HIDE);
  Result := LResultado > 32;
  if not Result then
    AMotivo := TrF('No se pudo lanzar el compilador (código %d).', [Integer(LResultado)]);
end;

/// <summary>
/// Lee un archivo que el compilador puede estar escribiendo (la redirección de cmd): con acceso compartido, para que
/// la lectura no choque con esa escritura.
/// </summary>
function LeerCompartido(const ARuta: string): string;
var
  LFlujo: TFileStream;
  LBytes: TBytes;
  LIntento: Integer;
begin
  // El compilador escribe estos ficheros mientras se leen: si el fichero está bloqueado o cambia de tamaño a mitad,
  // se reintenta un par de veces. Si sigue fallando, la excepción sale al que lee, que da un aviso y no se cae.
  LBytes := nil;
  for LIntento := 1 to 3 do
  begin
    try
      LFlujo := TFileStream.Create(ARuta, fmOpenRead or fmShareDenyNone);
      try
        SetLength(LBytes, LFlujo.Size);
        if LFlujo.Size > 0 then
          LFlujo.ReadBuffer(LBytes[0], LFlujo.Size);
      finally
        LFlujo.Free;
      end;
      Break;
    except
      on E: EStreamError do
      begin
        if LIntento = 3 then
          raise;
        Sleep(100);
      end;
    end;
  end;
  Result := TEncoding.ANSI.GetString(LBytes);
end;

class function TTuGuguel.Resultado(const ANombre: string): string;
var
  LCarpeta, LLog: string;
  LLineas: TArray<string>;
  I, LDesde: Integer;
begin
  if not ValidoNombre(ANombre) then
    Exit(Tr('Nombre no válido.'));
  LCarpeta := TPath.Combine(Carpeta, ANombre);
  if not TDirectory.Exists(LCarpeta) then
    Exit(TrF('No existe el proyecto «%s».', [ANombre]));
  if TFile.Exists(TPath.Combine(LCarpeta, 'salida\estado.txt')) then
  begin
    try
      Result := TrF('Estado: %s', [Trim(LeerCompartido(TPath.Combine(LCarpeta, 'salida\estado.txt')))]);
    except
      on E: EStreamError do
        Result := Tr('Estado: en uso (la compilación lo está escribiendo). Vuelve a cargar la página en unos segundos.');
    end;
  end
  else
    Result := Tr('Estado: sin compilar');
  LLog := TPath.Combine(LCarpeta, 'salida\compilacion.log');
  if TFile.Exists(LLog) then
  begin
    try
      LLineas := LeerCompartido(LLog).Replace(#13#10, #10).Split([#10]);
    except
      on E: Exception do
      begin
        // El compilador tiene el log abierto y no se puede leer ahora: se avisa y se vuelve a intentar al recargar.
        Exit(Result + sLineBreak + Tr('El log de compilación está en uso. Vuelve a cargar la página en unos segundos.'));
      end;
    end;
    Result := Result + sLineBreak + Tr('Últimas líneas del log:') + sLineBreak;
    LDesde := Integer(Length(LLineas)) - 60;
    if LDesde < 0 then
      LDesde := 0;
    for I := LDesde to Integer(High(LLineas)) do
      Result := Result + LLineas[I] + sLineBreak;
  end;
end;

class function TTuGuguel.Proyectos: TArray<string>;
var
  LLista: TList<string>;
  LRuta: string;
begin
  LLista := TList<string>.Create;
  try
    if TDirectory.Exists(Carpeta) then
      for LRuta in TDirectory.GetDirectories(Carpeta) do
        if TFile.Exists(TPath.Combine(LRuta, 'compilar.cmd')) then
          LLista.Add(ExtractFileName(LRuta));
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

end.
