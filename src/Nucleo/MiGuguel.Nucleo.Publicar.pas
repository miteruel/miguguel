// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Publicar;

// Publica un repositorio nuevo y limpio de MiGuguel: copia solo las partes elegidas (carpetas y archivos de código y
// documentación), deja fuera los datos, la compilación, los binarios, la configuración personal y la copia de MakerAI,
// revisa los archivos copiados por si llevan claves, y escribe un script para crear el repositorio git. No toca el origen.

interface

uses
  System.SysUtils;

type
  /// <summary>Una parte que se puede elegir al publicar: su nombre técnico (clave del formulario) y lo que contiene.</summary>
  TParteRepo = record
    Nombre: string;
    Descripcion: string;
    /// <summary>Las obligatorias siempre se copian (el núcleo).</summary>
    Obligatoria: Boolean;
  end;

  /// <summary>Un archivo que se copiará: su ruta relativa al origen, su parte y su tamaño.</summary>
  TArchivoRepo = record
    Relativa: string;
    Origen: string;
    Parte: string;
    Tamano: Int64;
  end;

  TInformePublicacion = record
    Destino: string;
    Archivos: Integer;
    Bytes: Int64;
    /// <summary>Archivos que se quedaron fuera por exclusión o por no pertenecer a una parte elegida.</summary>
    Excluidos: Integer;
    /// <summary>Hallazgos de la revisión de secretos: ruta, línea y tipo. Nunca el valor encontrado.</summary>
    Sospechosos: TArray<string>;
  end;

  TPublicarRepo = class sealed
  public
    /// <summary>Las partes que se pueden elegir, en el orden en que se muestran.</summary>
    class function Partes: TArray<TParteRepo>; static;
    /// <summary>Nombre válido para la carpeta del repositorio: letras, números, guion y guion bajo; sin empezar por número.</summary>
    class function NombreValido(const ANombre: string): Boolean; static;
    /// <summary>Parte a la que pertenece una ruta relativa, o vacío si no pertenece a ninguna.</summary>
    class function ParteDeRuta(const ARelativa: string): string; static;
    /// <summary>True si una carpeta o archivo (ruta relativa) no se publica nunca, aunque esté en una parte elegida.</summary>
    class function EsExcluida(const ARelativa: string; AEsCarpeta: Boolean): Boolean; static;
    /// <summary>Archivos que se copiarían del origen para las partes elegidas. El núcleo siempre entra.</summary>
    class function Planificar(const ARaiz: string; const ASeleccion: TArray<string>; out AExcluidos: Integer): TArray<TArchivoRepo>; static;
    /// <summary>Revisa los archivos de texto copiados y devuelve los hallazgos (ruta:línea (tipo)), sin mostrar el valor.</summary>
    class function BuscarSecretos(const ARaizDestino: string; const AArchivos: TArray<TArchivoRepo>): TArray<string>; static;
    /// <summary>Carpeta donde se crean los repositorios publicados.</summary>
    class function Carpeta: string; static;
    /// <summary>Cambia la carpeta de destino (las pruebas la usan para no escribir en el disco real).</summary>
    class procedure FijarCarpeta(const ARuta: string); static;
    /// <summary>
    /// Crea la carpeta <Carpeta>\<ANombre> con las partes elegidas, el script iniciar-repo.cmd y PUBLICADO.md. False con
    /// AError si el nombre no vale, la carpeta ya existe o no hay nada que copiar.
    /// </summary>
    class function Crear(const ARaiz, ANombre: string; const ASeleccion: TArray<string>; out AInforme: TInformePublicacion;
      out AError: string): Boolean; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.Generics.Collections,
  System.IOUtils,
  System.RegularExpressions,
  System.StrUtils,
  MiGuguel.Nucleo.RutaLarga,
  MiGuguel.Nucleo.Secretos;

var
  GCarpeta: string = 'E:\proyectos-publicados';

const
  /// <summary>Tamaño máximo de un archivo de texto que se revisa por si lleva claves.</summary>
  MaximoBytesRevision = 2 * 1024 * 1024;
  /// <summary>Hallazgos que se devuelven como máximo.</summary>
  MaximoSospechosos = 200;


function Empieza(const ATexto, APrefijo: string): Boolean;
begin
  Result := ATexto.StartsWith(APrefijo);
end;

class function TPublicarRepo.Partes: TArray<TParteRepo>;
begin
  SetLength(Result, 8);
  Result[0].Nombre := 'nucleo';
  Result[0].Descripcion := Tr('Código fuente, herramientas, proyectos y scripts de compilación. Obligatoria.');
  Result[0].Obligatoria := True;
  Result[1].Nombre := 'pruebas';
  Result[1].Descripcion := Tr('Pruebas DUnitX (carpeta tests).');
  Result[2].Nombre := 'documentacion';
  Result[2].Descripcion := Tr('Manuales de docs, README, AGENTS.md y CLAUDE.md.');
  Result[3].Nombre := 'web';
  Result[3].Descripcion := Tr('Páginas y estáticos de la web: estaticos y plantillas.');
  Result[4].Nombre := 'ejemplos';
  Result[4].Descripcion := Tr('Ejemplos de uso y material de evaluación de modelos.');
  Result[5].Nombre := 'docker';
  Result[5].Descripcion := Tr('Docker (carpeta docker y .dockerignore).');
  Result[6].Nombre := 'ia';
  Result[6].Descripcion := Tr('Configuración de Claude Code y del puente (.claude, .mcp.json, puente).');
  Result[7].Nombre := 'instalador';
  Result[7].Descripcion := Tr('Instalador de Inno Setup y scripts de instalar y desinstalar.');
end;

class function TPublicarRepo.NombreValido(const ANombre: string): Boolean;
begin
  Result := TRegEx.IsMatch(ANombre, '^[A-Za-z_][A-Za-z0-9_\-]{0,39}$');
end;

class function TPublicarRepo.ParteDeRuta(const ARelativa: string): string;
var
  L: string;
begin
  L := LowerCase(ARelativa);
  // Las licencias van siempre: sin ellas no se puede repartir ni lo propio ni lo ajeno.
  if (L = 'license') or (L = 'licencias-terceros.md') or (L = 'miguguel.dpr') or (L = 'miguguel.dproj') or (L = 'construir.cmd') or (L = 'probar.cmd') or
    (L = 'probar-tuguguel.cmd') or (L = 'empaquetar.cmd') or (L = 'empaquetar.ps1') or (L = 'distribuir.cmd') or (L = '.gitignore') or
    (L = '.gitattributes') or (L = 'miguguel.ini.ejemplo') or Empieza(L, 'src\') or Empieza(L, 'tools\') or
    Empieza(L, 'idioma\') or Empieza(L, 'consola\') or Empieza(L, 'ide\') then
    Result := 'nucleo'
  else if Empieza(L, 'tests\') then
    Result := 'pruebas'
  else if Empieza(L, 'docs\') or Empieza(L, 'imagen\') or (L = 'miguguel-lupa-512px.png') or (L = 'readme.md') or (L = 'readme.en.md') or (L = 'agents.md') or (L = 'claude.md') then
    Result := 'documentacion'
  else if Empieza(L, 'estaticos\') or Empieza(L, 'plantillas\') then
    Result := 'web'
  else if Empieza(L, 'ejemplos\') or Empieza(L, 'evaluacion\') then
    Result := 'ejemplos'
  else if Empieza(L, 'instalador\') then
    Result := 'instalador'
  else if Empieza(L, 'docker\') or (L = '.dockerignore') then
    Result := 'docker'
  else if Empieza(L, '.claude\') or (L = '.mcp.json') or Empieza(L, 'puente\') then
    Result := 'ia'
  else
    Result := '';
end;

class function TPublicarRepo.EsExcluida(const ARelativa: string; AEsCarpeta: Boolean): Boolean;
const
  Prefijos: array[0..27] of string = ('datos\', 'dcu\', 'dist\', 'paquete\', 'descargas\', 'salida\', 'salida-instalador\',
    'salida-minimo\', 'agentes\', 'vendor\', 'prueba\', 'consultas\', 'prompts\', '_archivados\', '__history\',
    '__recovery\', '.git\', 'analizotodo\', 'docs\videos\', 'docs\revista\', 'docs\libro\salida\', 'tests\datos\', 'puente\bin\',
    'ide\salida\', 'evaluacion\resultados\', 'evaluacion\decision\resultados\', 'docs\hallazgos.csv',
    'evaluacion\tareas-agente-2.json'); // el último pregunta por un proyecto privado del autor
  NombresExactos: array[0..7] of string = ('miguguel.ini', 'miguguel.ini.bak', 'ejemploremotoini.ini', 'salida-servidor.txt',
    'miguguel.dproj.local', 'miguguel.identcache', 'miguguel.res', 'miguguel.map');
  Extensiones: array[0..11] of string = ('.map', '.dcu', '.exe', '.dll', '.rsm', '.res', '.stat', '.identcache',
    '.local', '.bpl', '.dcp', '.bak');
var
  L, Nombre, Ext: string;
  I: Integer;
begin
  L := LowerCase(ARelativa);
  // Una carpeta cuenta con su barra final para comparar con los prefijos de carpeta.
  if AEsCarpeta then
    L := L + '\';
  for I := Low(Prefijos) to High(Prefijos) do
    if Empieza(L, Prefijos[I]) then
      Exit(True);
  // Las copias que deja el IDE salen junto a cada archivo, no solo en la raíz.
  if ContainsStr('\' + L, '\__history\') or ContainsStr('\' + L, '\__recovery\') then
    Exit(True);
  if AEsCarpeta then
    Exit(False);
  Nombre := LowerCase(ExtractFileName(ARelativa));
  for I := Low(NombresExactos) to High(NombresExactos) do
    if Nombre = NombresExactos[I] then
      Exit(True);
  Ext := LowerCase(ExtractFileExt(ARelativa));
  for I := Low(Extensiones) to High(Extensiones) do
    if Ext = Extensiones[I] then
      Exit(True);
  Result := False;
end;

/// <summary>Recorre una carpeta del origen: entra solo en las carpetas que pertenecen a una parte elegida.</summary>
procedure RecorrerPlan(const ARaiz, ADir: string; const ASeleccion: TArray<string>; AResultado: TList<TArchivoRepo>;
  var AExcluidos: Integer);
var
  LArchivo, LSubdir, LRelativa, LParte: string;
  LRegistro: TArchivoRepo;
  LElegida: Boolean;
begin
  for LArchivo in TDirectory.GetFiles(ADir) do
  begin
    LRelativa := Copy(LArchivo, Length(ARaiz) + 1, MaxInt);
    LParte := TPublicarRepo.ParteDeRuta(LRelativa);
    LElegida := (LParte <> '') and MatchText(LParte, ASeleccion);
    if (not LElegida) or TPublicarRepo.EsExcluida(LRelativa, False) then
    begin
      Inc(AExcluidos);
      Continue;
    end;
    LRegistro.Relativa := LRelativa;
    LRegistro.Origen := LArchivo;
    LRegistro.Parte := LParte;
    LRegistro.Tamano := TFile.GetSize(LArchivo);
    AResultado.Add(LRegistro);
  end;
  for LSubdir in TDirectory.GetDirectories(ADir) do
  begin
    LRelativa := Copy(LSubdir, Length(ARaiz) + 1, MaxInt);
    if TPublicarRepo.EsExcluida(LRelativa, True) then
    begin
      Inc(AExcluidos);
      Continue;
    end;
    RecorrerPlan(ARaiz, LSubdir, ASeleccion, AResultado, AExcluidos);
  end;
end;

class function TPublicarRepo.Planificar(const ARaiz: string; const ASeleccion: TArray<string>;
  out AExcluidos: Integer): TArray<TArchivoRepo>;
var
  LRaiz: string;
  LSeleccion: TArray<string>;
  LResultado: TList<TArchivoRepo>;
  LParte: TParteRepo;
  LLista: TList<string>;
begin
  AExcluidos := 0;
  LRaiz := IncludeTrailingPathDelimiter(ARaiz);
  // El núcleo siempre entra: se añade aunque la selección no lo nombre.
  LLista := TList<string>.Create;
  try
    for LParte in Partes do
      if LParte.Obligatoria or MatchText(LParte.Nombre, ASeleccion) then
        LLista.Add(LParte.Nombre);
    LSeleccion := LLista.ToArray;
  finally
    LLista.Free;
  end;
  LResultado := TList<TArchivoRepo>.Create;
  try
    if TDirectory.Exists(LRaiz) then
      RecorrerPlan(LRaiz, ExcludeTrailingPathDelimiter(LRaiz), LSeleccion, LResultado, AExcluidos);
    Result := LResultado.ToArray;
  finally
    LResultado.Free;
  end;
end;

class function TPublicarRepo.BuscarSecretos(const ARaizDestino: string; const AArchivos: TArray<TArchivoRepo>): TArray<string>;
const
  ExtensionesTexto: array[0..12] of string = ('.pas', '.dpr', '.dproj', '.ini', '.md', '.cmd', '.ps1', '.json', '.txt',
    '.yml', '.yaml', '.xml', '.html');
var
  LLista: TList<string>;
  LArchivo: TArchivoRepo;
  LLineas: TArray<string>;
  LTexto, LExt: string;
  I, J: Integer;
  LEsTexto: Boolean;
  LRuta, LTipo: string;
begin
  LLista := TList<string>.Create;
  try
    for LArchivo in AArchivos do
    begin
      if LLista.Count >= MaximoSospechosos then
        Break;
      LExt := LowerCase(ExtractFileExt(LArchivo.Relativa));
      LEsTexto := False;
      for J := Low(ExtensionesTexto) to High(ExtensionesTexto) do
        if LExt = ExtensionesTexto[J] then
          LEsTexto := True;
      if (not LEsTexto) or (LArchivo.Tamano > MaximoBytesRevision) then
        Continue;
      LRuta := TPath.Combine(ARaizDestino, LArchivo.Relativa);
      try
        LTexto := TFile.ReadAllText(LRuta, TEncoding.UTF8);
      except
        on E: Exception do
          Continue; // un archivo que no se puede leer no detiene la publicacion
      end;
      LLineas := LTexto.Replace(#13#10, #10).Split([#10]);
      for I := 0 to Integer(High(LLineas)) do
        if (LLista.Count < MaximoSospechosos) and TSecretos.Linea(LLineas[I], LTipo) then
          LLista.Add(LArchivo.Relativa + ':' + IntToStr(I + 1) + ' (' + LTipo + ')');
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TPublicarRepo.Carpeta: string;
begin
  Result := GCarpeta;
end;

class procedure TPublicarRepo.FijarCarpeta(const ARuta: string);
begin
  GCarpeta := ARuta;
end;

/// <summary>
/// Deja el README copiado sin enlaces rotos: quita las líneas que enlazan la revista, que no se publica, y lleva los de
/// salida-instalador\ (que no está en git) a la entrega «v<versión>» de GitHub, que la persona tiene que crear con esos
/// archivos. Conserva el BOM y los finales de línea.
/// </summary>
procedure ArreglarEnlacesDelLeeme(const ARuta: string);
var
  LBytes, LMarca: TBytes;
  LLineas: TArray<string>;
  LQuedan: TStringBuilder;
  LTexto: string;
  I: Integer;
begin
  LBytes := TFile.ReadAllBytes(ARuta);
  LMarca := nil;
  if (Length(LBytes) >= 3) and (LBytes[0] = $EF) and (LBytes[1] = $BB) and (LBytes[2] = $BF) then
    LMarca := TEncoding.UTF8.GetPreamble;
  LLineas := TEncoding.UTF8.GetString(LBytes, Integer(Length(LMarca)), Integer(Length(LBytes) - Length(LMarca))).Split([#10]);
  LQuedan := TStringBuilder.Create;
  try
    for I := 0 to Integer(High(LLineas)) do
      if not ContainsStr(LLineas[I], 'docs/revista/') then
      begin
        LQuedan.Append(LLineas[I]);
        if I < Integer(High(LLineas)) then
          LQuedan.Append(#10);
      end;
    // Relativo a la página del repositorio en GitHub: así no hace falta saber su dirección.
    LTexto := TRegEx.Replace(LQuedan.ToString, '\]\(salida-instalador/([^)]*?-(\d+\.\d+\.\d+)\.[^)]*)\)',
      '](../../releases/download/v$2/$1)');
    TFile.WriteAllBytes(ARuta, LMarca + TEncoding.UTF8.GetBytes(LTexto));
  finally
    LQuedan.Free;
  end;
end;

class function TPublicarRepo.Crear(const ARaiz, ANombre: string; const ASeleccion: TArray<string>;
  out AInforme: TInformePublicacion; out AError: string): Boolean;
var
  LArchivos: TArray<TArchivoRepo>;
  LExcluidos, I: Integer;
  LDestino, LRaizDestino, LScript, LLeeme: string;
  LSeleccionadas: TStringBuilder;
  LParte: TParteRepo;
  LBytes: Int64;
begin
  Result := False;
  AInforme := Default(TInformePublicacion);
  AError := '';
  if not NombreValido(ANombre) then
  begin
    AError := Tr('Nombre no válido: usa letras, números, guion y guion bajo, sin empezar por número.');
    Exit;
  end;
  LDestino := TPath.Combine(Carpeta, ANombre);
  if TDirectory.Exists(LDestino) then
  begin
    AError := TrF('Ya existe una carpeta con ese nombre: %s', [LDestino]);
    Exit;
  end;

  LArchivos := Planificar(ARaiz, ASeleccion, LExcluidos);
  if Length(LArchivos) = 0 then
  begin
    AError := Tr('No hay archivos que copiar con esas partes.');
    Exit;
  end;

  LRaizDestino := LDestino;
  TDirectory.CreateDirectory(LRaizDestino);
  LBytes := 0;
  for I := 0 to Integer(High(LArchivos)) do
  begin
    TRutaLarga.CrearCarpetas(ExtractFilePath(TPath.Combine(LRaizDestino, LArchivos[I].Relativa)));
    TRutaLarga.Copiar(LArchivos[I].Origen, TPath.Combine(LRaizDestino, LArchivos[I].Relativa), True);
    if MatchText(LArchivos[I].Relativa, ['README.md', 'README.en.md']) then
      ArreglarEnlacesDelLeeme(TPath.Combine(LRaizDestino, LArchivos[I].Relativa));
    LBytes := LBytes + LArchivos[I].Tamano;
  end;

  LSeleccionadas := TStringBuilder.Create;
  try
    for LParte in Partes do
      if LParte.Obligatoria or MatchText(LParte.Nombre, ASeleccion) then
        LSeleccionadas.Append('- ' + LParte.Nombre + ': ' + LParte.Descripcion + sLineBreak);
    LLeeme := '# Repositorio publicado desde MiGuguel' + sLineBreak + sLineBreak +
      'Partes incluidas:' + sLineBreak + LSeleccionadas.ToString + sLineBreak +
      'No se incluyen: datos del usuario, compilación (dcu, dist, paquete), binarios, la configuración personal ' +
      '(MiGuguel.ini), la revista (docs\revista), la carpeta vendor (MakerAI, de terceros) ni sqlite3.dll.' + sLineBreak + sLineBreak +
      'Para compilar hace falta copiar aparte vendor\MakerAi-13 y sqlite3.dll. Después, ejecuta iniciar-repo.cmd para ' +
      'crear el repositorio git con su primer commit.' + sLineBreak + sLineBreak +
      'Los enlaces de descarga del README van a la entrega (release) de GitHub con la etiqueta v<versión>: créala y sube ' +
      'a ella el instalador, el zip y el .sha256.txt de salida-instalador.' + sLineBreak;
  finally
    LSeleccionadas.Free;
  end;
  TFile.WriteAllText(TPath.Combine(LRaizDestino, 'PUBLICADO.md'), LLeeme, TEncoding.UTF8);

  LScript := '@echo off' + sLineBreak +
    'cd /d "%~dp0"' + sLineBreak +
    'git init -q' + sLineBreak +
    'git add -A' + sLineBreak +
    'git commit -q -m "Version inicial publicada desde MiGuguel"' + sLineBreak +
    'echo Repositorio creado en %cd%' + sLineBreak;
  TFile.WriteAllText(TPath.Combine(LRaizDestino, 'iniciar-repo.cmd'), LScript, TEncoding.ASCII);

  AInforme.Destino := LDestino;
  AInforme.Archivos := Integer(Length(LArchivos));
  AInforme.Bytes := LBytes;
  AInforme.Excluidos := LExcluidos;
  AInforme.Sospechosos := BuscarSecretos(LRaizDestino, LArchivos);
  Result := True;
end;

end.
