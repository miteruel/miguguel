// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Pastree;

// Cliente del plugin opcional pastree (https://github.com/oskliar83/pastree-mcp): un índice semántico de proyectos Delphi que se
// ejecuta como proceso aparte. MiGuguel no lo trae ni lo enlaza: lanza el ejecutable que el usuario ha puesto en PastreeExe, con
// pastree-mcp.exe --project <proyecto> --log <registro> --script <archivo>, donde el archivo lleva una línea «herramienta {json}».
// Se usa --script y no --call porque el análisis de parámetros de Delphi no entiende las comillas escapadas del JSON.
//
// Seguridad: el ejecutable y el proyecto salen de la configuración y de la base de datos, nunca de lo que mande el cliente; solo se
// admiten herramientas de lectura (HerramientasPermitidas: no compile, que ejecuta el compilador, ni format); cada llamada tiene un
// tiempo máximo tras el cual se corta el proceso; y todo lo que pastree escribe como registro va a la carpeta temporal.

interface

type
  TResultadoPastree = record
    Correcto: Boolean;
    /// <summary>La respuesta de la herramienta (sin la línea de cabecera), o el motivo si no fue correcto.</summary>
    Texto: string;
    /// <summary>Lo que pastree dice haber tardado; 0 si no lo dijo.</summary>
    Milisegundos: Integer;
  end;

  /// <summary>Una línea de la respuesta de references. La ruta es relativa a la carpeta del proyecto analizado.</summary>
  TUsoPastree = record
    Ruta: string;
    Linea: Integer;
    Texto: string;
    /// <summary>La rutina o el tipo en que está el uso (o el componente, en un formulario); vacío en los usos sin resolver.</summary>
    Rutina: string;
  end;

  /// <summary>La respuesta de la herramienta references de pastree, leída por LeerReferencias.</summary>
  TReferenciasPastree = record
    /// <summary>False si no es una lista de referencias (símbolo ambiguo o desconocido...); entonces Motivo lleva lo que dijo pastree.</summary>
    Correcto: Boolean;
    Motivo: string;
    /// <summary>La cabecera, por ejemplo «TBuzon.Leer (function) declared at src\Datos\X.pas:67 - 17 references in 5 files».</summary>
    Declaracion: string;
    /// <summary>Los usos resueltos por identidad, en el orden de pastree (agrupados por archivo).</summary>
    Usos: TArray<TUsoPastree>;
    /// <summary>
    /// «not counted above»: la palabra en archivos que el proyecto no compila (pruebas de otro .dproj, por ejemplo). pastree no los
    /// resuelve: pueden ser homónimos o comentarios.
    /// </summary>
    SinResolver: TArray<TUsoPastree>;
    /// <summary>Las demás líneas informativas: cuántas quedaron fuera por el límite, qué archivos no buscó...</summary>
    Notas: string;
  end;

  TPastree = class sealed
  public const
    /// <summary>
    /// Las herramientas de pastree que se pueden llamar desde MiGuguel: todas de solo lectura. Quedan fuera compile (ejecuta el
    /// compilador del IDE y escribe en el disco) y format.
    /// </summary>
    HerramientasPermitidas: array[0..17] of string = ('status', 'find', 'definition', 'source', 'members', 'references',
      'callers', 'callees', 'rename_plan', 'change_plan', 'impact', 'related', 'outline', 'form', 'diagnostics', 'unit_deps',
      'lint', 'metrics');
  strict private
    /// <summary>0 = vale lo que diga MiGuguel.ini; 1 = apagado desde /estado; 2 = encendido desde /estado.</summary>
    class var FInterruptor: Integer;
    /// <summary>El ejecutable elegido desde /estado; vacío = vale PastreeExe del .ini.</summary>
    class var FExe: string;
    /// <summary>Los trabajos elegidos desde /estado; solo valen si FTrabajosFijados.</summary>
    class var FTrabajos: string;
    class var FTrabajosFijados: Boolean;
  public const
    /// <summary>Proyectos como mucho en un grupo generado por ProyectoDeTrabajo.</summary>
    MaxProyectosGrupo = 20;
  public
    /// <summary>El único nombre de archivo que se acepta como ejecutable de pastree.</summary>
    const NombreEjecutable = 'pastree-mcp.exe';
    /// <summary>El ejecutable en uso: el elegido desde /estado si lo hay y, si no, el de PastreeExe del .ini.</summary>
    class function Exe(const AExeEnIni: string): string; static;
    /// <summary>Elige el ejecutable (debe existir y llamarse pastree-mcp.exe). False y el motivo si no vale; no cambia nada.</summary>
    class function FijarExe(const ARuta: string; out AMotivo: string): Boolean; static;
    /// <summary>Dónde hay un pastree-mcp.exe a la vista: la carpeta dada, sus subcarpetas directas y las del PATH.</summary>
    class function Candidatos(const ACarpeta: string): TArray<string>; static;
    /// <summary>True si el nombre está en la lista (separada por comas, sin distinguir mayúsculas; los nombres se recortan).</summary>
    class function EnLista(const ALista, ANombre: string): Boolean; static;
    /// <summary>Los trabajos autorizados en uso: los elegidos desde /estado si los hay y, si no, PastreeTrabajos del .ini.</summary>
    class function Trabajos(const ATrabajosEnIni: string): string; static;
    /// <summary>Elige los trabajos autorizados (aunque la lista quede vacía). Los nombres se recortan y se quitan los vacíos.</summary>
    class procedure FijarTrabajos(const ANombres: TArray<string>); static;
    /// <summary>True si pastree puede trabajar sobre ese trabajo, según Trabajos.</summary>
    class function TrabajoAutorizado(const ATrabajosEnIni, ATrabajo: string): Boolean; static;
    /// <summary>
    /// Si el plugin está activo ahora: el interruptor de /estado manda sobre PastreeActivo del .ini hasta que se reinicie MiGuguel
    /// (el .ini no se relee en marcha, y así el selector de /estado surte efecto al momento).
    /// </summary>
    class function Activo(AActivoEnIni: Boolean): Boolean; static;
    class procedure FijarActivo(AValor: Boolean); static;
    /// <summary>Vuelve a lo que diga MiGuguel.ini (lo usan las pruebas).</summary>
    class procedure RestablecerActivo; static;
    class function EsHerramientaPermitida(const ANombre: string): Boolean; static;
    /// <summary>
    /// Los proyectos de Delphi de una carpeta y de sus subcarpetas, como rutas relativas a ella («App.dproj»,
    /// «cliente\Cliente.dproj»): nivel a nivel desde la raíz y, en cada carpeta, primero los .groupproj y después los .dproj,
    /// por nombre (TProyectosDelphi.Buscar, con AExclusiones, las carpetas excluidas del trabajo). Vacío si no hay ninguno.
    /// </summary>
    class function ProyectosDe(const ACarpeta: string; const AExclusiones: TArray<string> = nil): TArray<string>; static;
    /// <summary>
    /// El proyecto que se analiza para un pedido del cliente, siempre sacado del disco y nunca de su texto: con APedido vacío, el
    /// del trabajo entero (ProyectoDeTrabajo); si no, uno de ProyectosDe elegido por su ruta relativa o por un nombre que no se
    /// repita (TProyectosDelphi.Elegir). AProyecto es la ruta completa y ADescripcion lo que se eligió. False, con el motivo en
    /// AMotivo, si no hay proyectos o el pedido no es ninguno de ellos.
    /// </summary>
    class function ProyectoPedido(const ARutaRaiz: string; const AExclusiones: TArray<string>; const ACarpetaGrupos,
      ANombreTrabajo, APedido: string; out AProyecto, ADescripcion, AMotivo: string): Boolean; static;
    /// <summary>Donde se guardan los .groupproj generados: la carpeta pastree junto a la base de datos.</summary>
    class function CarpetaGrupos(const ARutaBaseDatos: string): string; static;
    /// <summary>La versión que dice el ejecutable con --version (una línea). False si no se pudo ejecutar.</summary>
    class function Version(const AExe: string; out AVersion: string): Boolean; static;
    /// <summary>
    /// Llama a una herramienta de pastree sobre un proyecto. AArgumentosJson es un objeto JSON en una sola línea. Una herramienta
    /// que no está en HerramientasPermitidas se rechaza sin lanzar nada.
    /// </summary>
    /// <remarks>
    /// Con AVivoMin > 0 usa un pastree abierto (TPastreeVivo) y lo deja abierto AVivoMin minutos sin uso: la llamada siguiente no
    /// vuelve a analizar el proyecto. Con 0, un proceso por llamada (--script), que termina al responder.
    /// </remarks>
    class function Llamar(const AExe, AProyecto, AHerramienta, AArgumentosJson: string;
      ATiempoMaximoMs: Integer; AVivoMin: Integer = 0): TResultadoPastree; static;
    /// <summary>
    /// El proyecto que pastree analiza para un trabajo: un .groupproj de la raíz si lo hay (lo eligió la persona); si no, los .dproj
    /// del trabajo (la raíz y hasta tres niveles por debajo, sin las carpetas excluidas del trabajo ni las de terceros, historia o
    /// compilados, y sin repetir nombre de proyecto: manda el más cercano a la raíz). Uno solo: ese .dproj. Varios (como mucho
    /// MaxProyectosGrupo): un .groupproj generado en ACarpetaGrupos con sus rutas absolutas, que solo se reescribe si cambia; así
    /// pastree ve también las pruebas y los programas auxiliares. Vacío si no hay ninguno. ADescripcion dice qué se eligió.
    /// </summary>
    class function ProyectoDeTrabajo(const ARutaRaiz: string; const AExclusiones: TArray<string>;
      const ACarpetaGrupos, ANombreTrabajo: string; out ADescripcion: string): string; static;
    /// <summary>Quita la línea de cabecera «=== herramienta {json}  (N ms, ~M tokens)» de la salida de --script.</summary>
    class function QuitarCabecera(const ASalida: string; out AMilisegundos: Integer): string; static;
    /// <summary>
    /// Lee la respuesta de references (ya sin la cabecera de --script): una línea de declaración; luego cada archivo sin sangría,
    /// debajo la rutina con dos espacios y cada uso con cuatro y su número de línea; al final, tras «not counted above», los usos
    /// sin resolver como «ruta:línea  código». Lo que no encaja va a Notas.
    /// </summary>
    class function LeerReferencias(const ATexto: string): TReferenciasPastree; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.DateUtils,
  System.Generics.Collections,
  System.IOUtils,
  System.Math,
  System.RegularExpressions,
  System.StrUtils,
  System.SysUtils,
  Winapi.Windows,
  MiGuguel.Nucleo.Git,
  MiGuguel.Nucleo.PastreeVivo,
  MiGuguel.Nucleo.ProcesoExterno,
  MiGuguel.Nucleo.ProyectosDelphi;

class function TPastree.Activo(AActivoEnIni: Boolean): Boolean;
begin
  case FInterruptor of
    1: Result := False;
    2: Result := True;
  else
    Result := AActivoEnIni;
  end;
end;

class procedure TPastree.FijarActivo(AValor: Boolean);
begin
  if AValor then
    FInterruptor := 2
  else
    FInterruptor := 1;
end;

class procedure TPastree.RestablecerActivo;
begin
  FInterruptor := 0;
  FExe := '';
  FTrabajos := '';
  FTrabajosFijados := False;
end;

class function TPastree.EnLista(const ALista, ANombre: string): Boolean;
var
  LNombre: string;
begin
  Result := False;
  for LNombre in ALista.Split([',']) do
    if (Trim(LNombre) <> '') and SameText(Trim(LNombre), Trim(ANombre)) then
      Exit(True);
end;

class function TPastree.Trabajos(const ATrabajosEnIni: string): string;
begin
  if FTrabajosFijados then
    Result := FTrabajos
  else
    Result := ATrabajosEnIni;
end;

class procedure TPastree.FijarTrabajos(const ANombres: TArray<string>);
var
  LNombre: string;
  LLimpios: TList<string>;
begin
  LLimpios := TList<string>.Create;
  try
    for LNombre in ANombres do
      if (Trim(LNombre) <> '') and not LLimpios.Contains(Trim(LNombre)) then
        LLimpios.Add(Trim(LNombre));
    FTrabajos := string.Join(',', LLimpios.ToArray);
    FTrabajosFijados := True;
  finally
    LLimpios.Free;
  end;
end;

class function TPastree.TrabajoAutorizado(const ATrabajosEnIni, ATrabajo: string): Boolean;
begin
  Result := EnLista(Trabajos(ATrabajosEnIni), ATrabajo);
end;

class function TPastree.Exe(const AExeEnIni: string): string;
begin
  if FExe <> '' then
    Result := FExe
  else
    Result := AExeEnIni;
end;

class function TPastree.FijarExe(const ARuta: string; out AMotivo: string): Boolean;
var
  LRuta: string;
begin
  LRuta := Trim(ARuta);
  Result := False;
  if LRuta = '' then
    AMotivo := Tr('Falta la ruta del ejecutable.')
  else if not SameText(ExtractFileName(LRuta), NombreEjecutable) then
    AMotivo := TrF('El ejecutable debe llamarse %s.', [NombreEjecutable])
  else if not TFile.Exists(LRuta) then
    AMotivo := Tr('No existe ese archivo.')
  else
  begin
    FExe := TPath.GetFullPath(LRuta);
    AMotivo := '';
    Result := True;
  end;
end;

class function TPastree.Candidatos(const ACarpeta: string): TArray<string>;
var
  LLista: TList<string>;
  LCarpetas: TList<string>;
  LCarpeta, LRuta: string;

  procedure Probar(const ADir: string);
  begin
    if ADir = '' then
      Exit;
    LRuta := TPath.Combine(ADir, NombreEjecutable);
    try
      if TFile.Exists(LRuta) and not LLista.Contains(LRuta) then
        LLista.Add(LRuta);
    except
      on Exception do; // una carpeta ilegible del PATH no impide ver las demás
    end;
  end;

begin
  LLista := TList<string>.Create;
  LCarpetas := TList<string>.Create;
  try
    if ACarpeta <> '' then
    begin
      LCarpetas.Add(ACarpeta);
      try
        LCarpetas.AddRange(TDirectory.GetDirectories(ACarpeta));
      except
        on Exception do;
      end;
    end;
    LCarpetas.AddRange(GetEnvironmentVariable('PATH').Split([';'], TStringSplitOptions.ExcludeEmpty));
    for LCarpeta in LCarpetas do
      Probar(LCarpeta);
    Result := LLista.ToArray;
  finally
    LCarpetas.Free;
    LLista.Free;
  end;
end;

class function TPastree.EsHerramientaPermitida(const ANombre: string): Boolean;
begin
  Result := MatchStr(ANombre, HerramientasPermitidas);
end;

class function TPastree.ProyectosDe(const ACarpeta: string; const AExclusiones: TArray<string>): TArray<string>;
begin
  Result := TProyectosDelphi.Buscar(ACarpeta, AExclusiones, ['*.groupproj', '*.dproj']);
end;

class function TPastree.CarpetaGrupos(const ARutaBaseDatos: string): string;
begin
  Result := TPath.Combine(ExtractFilePath(ARutaBaseDatos), 'pastree');
end;

class function TPastree.ProyectoPedido(const ARutaRaiz: string; const AExclusiones: TArray<string>; const ACarpetaGrupos,
  ANombreTrabajo, APedido: string; out AProyecto, ADescripcion, AMotivo: string): Boolean;
const
  // Nombres que se enseñan como mucho en el motivo: un trabajo grande puede tener decenas de proyectos.
  MaxNombres = 20;
var
  LProyectos: TArray<string>;
  LElegido, LLista: string;
  I: Integer;
begin
  AProyecto := '';
  ADescripcion := '';
  AMotivo := '';
  if Trim(APedido) = '' then
  begin
    AProyecto := ProyectoDeTrabajo(ARutaRaiz, AExclusiones, ACarpetaGrupos, ANombreTrabajo, ADescripcion);
    if AProyecto = '' then
      AMotivo := TrF('No hay ningún .groupproj ni .dproj en «%s» ni en sus subcarpetas: pastree necesita un proyecto de ' +
        'Delphi que analizar.', [ANombreTrabajo]);
    Exit(AProyecto <> '');
  end;
  LProyectos := ProyectosDe(ARutaRaiz, AExclusiones);
  if not TProyectosDelphi.Elegir(LProyectos, APedido, LElegido) then
  begin
    if Length(LProyectos) = 0 then
      AMotivo := TrF('No hay ningún .groupproj ni .dproj en «%s» ni en sus subcarpetas: pastree necesita un proyecto de ' +
        'Delphi que analizar.', [ANombreTrabajo])
    else
    begin
      LLista := '';
      for I := 0 to Min(Integer(Length(LProyectos)), MaxNombres) - 1 do
        LLista := LLista + IfThen(LLista <> '', ', ', '') + LProyectos[I];
      if Length(LProyectos) > MaxNombres then
        LLista := LLista + ' ' + TrF('(y %d más)', [Integer(Length(LProyectos)) - MaxNombres]);
      AMotivo := TrF('El proyecto debe ser uno de los del trabajo (si dos se llaman igual, con su ruta relativa): %s. Sin ' +
        'proyecto, pastree analiza todos los del trabajo.', [LLista]);
    end;
    Exit(False);
  end;
  AProyecto := TPath.Combine(ARutaRaiz, LElegido);
  ADescripcion := LElegido;
  Result := True;
end;

class function TPastree.ProyectoDeTrabajo(const ARutaRaiz: string; const AExclusiones: TArray<string>;
  const ACarpetaGrupos, ANombreTrabajo: string; out ADescripcion: string): string;
var
  LProyectos: TList<string>;
  LNombres: TList<string>;
  LNivel, LSiguiente: TList<string>;
  LCarpeta, LSub, LArchivo, LNombreCarpeta, LGrupo, LTexto, LNombreGrupo: string;
  LProfundidad: Integer;
  LGrupos, LArchivos: TArray<string>;
  LCuerpo: TStringBuilder;

  function Excluida(const ANombre: string): Boolean;
  var
    LExcluida: string;
  begin
    if StartsStr('.', ANombre) or MatchText(ANombre, TProyectosDelphi.CarpetasSinProyectos) then
      Exit(True);
    for LExcluida in AExclusiones do
      if SameText(Trim(LExcluida), ANombre) then
        Exit(True);
    Result := False;
  end;

begin
  Result := '';
  ADescripcion := '';
  if not TDirectory.Exists(ARutaRaiz) then
    Exit;
  LGrupos := TDirectory.GetFiles(ARutaRaiz, '*.groupproj', TSearchOption.soTopDirectoryOnly);
  if Length(LGrupos) > 0 then
  begin
    TArray.Sort<string>(LGrupos);
    ADescripcion := ExtractFileName(LGrupos[0]) + ' (el grupo de la raíz del trabajo)';
    Exit(LGrupos[0]);
  end;
  LProyectos := TList<string>.Create;
  LNombres := TList<string>.Create;
  LNivel := TList<string>.Create;
  LSiguiente := TList<string>.Create;
  try
    // Por niveles, de la raíz hacia abajo: con dos proyectos del mismo nombre (una copia en otra carpeta) se queda el de arriba.
    LNivel.Add(ARutaRaiz);
    for LProfundidad := 0 to 3 do
    begin
      LSiguiente.Clear;
      for LCarpeta in LNivel do
      begin
        LArchivos := TDirectory.GetFiles(LCarpeta, '*.dproj', TSearchOption.soTopDirectoryOnly);
        TArray.Sort<string>(LArchivos);
        for LArchivo in LArchivos do
          if (LProyectos.Count < MaxProyectosGrupo) and not LNombres.Contains(LowerCase(ExtractFileName(LArchivo))) then
          begin
            LProyectos.Add(LArchivo);
            LNombres.Add(LowerCase(ExtractFileName(LArchivo)));
          end;
        if LProfundidad < 3 then
          for LSub in TDirectory.GetDirectories(LCarpeta) do
          begin
            LNombreCarpeta := ExtractFileName(ExcludeTrailingPathDelimiter(LSub));
            if not Excluida(LNombreCarpeta) then
              LSiguiente.Add(LSub);
          end;
      end;
      LSiguiente.Sort;
      LNivel.Clear;
      LNivel.AddRange(LSiguiente);
    end;
    if LProyectos.Count = 0 then
      Exit;
    if LProyectos.Count = 1 then
    begin
      ADescripcion := ExtractFileName(LProyectos[0]);
      Exit(LProyectos[0]);
    end;
    // Varios: un grupo generado fuera del proyecto (nunca se escribe en la carpeta de la persona).
    LNombreGrupo := TRegEx.Replace(ANombreTrabajo, '[^A-Za-z0-9_.-]', '_');
    if LNombreGrupo = '' then
      LNombreGrupo := 'trabajo';
    LGrupo := TPath.Combine(ACarpetaGrupos, LNombreGrupo + '.groupproj');
    LCuerpo := TStringBuilder.Create;
    try
      LCuerpo.AppendLine('<Project xmlns="http://schemas.microsoft.com/developer/msbuild/2003">');
      LCuerpo.AppendLine('    <!-- Generado por MiGuguel para pastree: los proyectos del trabajo ' + LNombreGrupo +
        '. Se reescribe solo. -->');
      LCuerpo.AppendLine('    <ItemGroup>');
      for LArchivo in LProyectos do
        LCuerpo.AppendLine('        <Projects Include="' + StringReplace(StringReplace(LArchivo, '&', '&amp;', [rfReplaceAll]),
          '"', '&quot;', [rfReplaceAll]) + '"/>');
      LCuerpo.AppendLine('    </ItemGroup>');
      LCuerpo.AppendLine('</Project>');
      LTexto := LCuerpo.ToString;
    finally
      LCuerpo.Free;
    end;
    // Solo si cambia: pastree mira la fecha del grupo y un grupo reescrito igual le haría analizar otra vez.
    if not TFile.Exists(LGrupo) or (TFile.ReadAllText(LGrupo, TEncoding.UTF8) <> LTexto) then
    begin
      TDirectory.CreateDirectory(ACarpetaGrupos);
      TFile.WriteAllText(LGrupo, LTexto, TEncoding.UTF8);
    end;
    LTexto := '';
    for LArchivo in LProyectos do
      LTexto := LTexto + IfThen(LTexto <> '', ', ', '') + ExtractFileName(LArchivo);
    ADescripcion := 'grupo de ' + IntToStr(LProyectos.Count) + ' proyectos del trabajo (' + LTexto + ')';
    Result := LGrupo;
  finally
    LSiguiente.Free;
    LNivel.Free;
    LNombres.Free;
    LProyectos.Free;
  end;
end;

class function TPastree.QuitarCabecera(const ASalida: string; out AMilisegundos: Integer): string;
var
  LLineas: TArray<string>;
  LCoincidencia: TMatch;
  I: Integer;
begin
  AMilisegundos := 0;
  LLineas := StringReplace(ASalida, #13#10, #10, [rfReplaceAll]).Split([#10]);
  if (Length(LLineas) > 0) and StartsStr('=== ', LLineas[0]) then
  begin
    LCoincidencia := TRegEx.Match(LLineas[0], '\((\d+) ms');
    if LCoincidencia.Success then
      AMilisegundos := StrToIntDef(LCoincidencia.Groups[1].Value, 0);
    Result := '';
    for I := 1 to Integer(Length(LLineas)) - 1 do
      Result := Result + IfThen(I = 1, '', sLineBreak) + LLineas[I];
    Result := Trim(Result);
  end
  else
    Result := Trim(ASalida);
end;

class function TPastree.LeerReferencias(const ATexto: string): TReferenciasPastree;
var
  LLineas: TArray<string>;
  LLinea, LArchivo, LRutina: string;
  LCoincidencia: TMatch;
  LUso: TUsoPastree;
  LUsos, LSinResolver: TList<TUsoPastree>;
  LNotas: TStringBuilder;
  LFueraDelIndice: Boolean;
  I, LPrimera: Integer;
begin
  Result.Correcto := False;
  Result.Motivo := '';
  Result.Declaracion := '';
  Result.Usos := nil;
  Result.SinResolver := nil;
  Result.Notas := '';
  LLineas := StringReplace(ATexto, #13#10, #10, [rfReplaceAll]).Split([#10]);
  LPrimera := 0;
  while (LPrimera < Integer(Length(LLineas))) and (Trim(LLineas[LPrimera]) = '') do
    Inc(LPrimera);
  // Sin la línea de declaración no es una lista de referencias: un nombre ambiguo, uno que no existe, un error...
  if (LPrimera >= Integer(Length(LLineas))) or
    not TRegEx.IsMatch(LLineas[LPrimera], '\sdeclared at\s.+\s-\s\d+ references? in \d+ files?') then
  begin
    Result.Motivo := Trim(ATexto);
    if Result.Motivo = '' then
      Result.Motivo := Tr('pastree no devolvió nada.');
    Exit;
  end;
  Result.Declaracion := Trim(LLineas[LPrimera]);
  LUsos := TList<TUsoPastree>.Create;
  LSinResolver := TList<TUsoPastree>.Create;
  LNotas := TStringBuilder.Create;
  try
    LArchivo := '';
    LRutina := '';
    LFueraDelIndice := False;
    for I := LPrimera + 1 to Integer(Length(LLineas)) - 1 do
    begin
      LLinea := TrimRight(LLineas[I]);
      if Trim(LLinea) = '' then
        Continue;
      if StartsText('not counted above', LLinea) then
      begin
        LFueraDelIndice := True;
        LNotas.AppendLine(LLinea);
        Continue;
      end;
      if LFueraDelIndice then
      begin
        LCoincidencia := TRegEx.Match(LLinea, '^\s+(\S.*?):(\d+)\s\s(.*)$');
        if LCoincidencia.Success then
        begin
          LUso.Ruta := LCoincidencia.Groups[1].Value;
          LUso.Linea := StrToIntDef(LCoincidencia.Groups[2].Value, 0);
          LUso.Texto := Trim(LCoincidencia.Groups[3].Value);
          LUso.Rutina := '';
          LSinResolver.Add(LUso);
        end
        else
          LNotas.AppendLine(Trim(LLinea));
        Continue;
      end;
      if not CharInSet(LLinea[1], [' ', #9]) then
      begin
        // Un archivo, o una nota («... 21 more», «(122 of 188 files...»).
        if TRegEx.IsMatch(LLinea, '^[^\s(.].*\.(pas|dpr|dpk|inc|dfm|fmx|lfm)$', [roIgnoreCase]) then
        begin
          LArchivo := Trim(LLinea);
          LRutina := '';
        end
        else
          LNotas.AppendLine(Trim(LLinea));
        Continue;
      end;
      LCoincidencia := TRegEx.Match(LLinea, '^\s{3,}(\d+)\s+(.*)$');
      if LCoincidencia.Success and (LArchivo <> '') then
      begin
        LUso.Ruta := LArchivo;
        LUso.Linea := StrToIntDef(LCoincidencia.Groups[1].Value, 0);
        LUso.Texto := Trim(LCoincidencia.Groups[2].Value);
        LUso.Rutina := LRutina;
        LUsos.Add(LUso);
      end
      else if LArchivo <> '' then
        LRutina := Trim(LLinea)
      else
        LNotas.AppendLine(Trim(LLinea));
    end;
    Result.Usos := LUsos.ToArray;
    Result.SinResolver := LSinResolver.ToArray;
    Result.Notas := Trim(LNotas.ToString);
    Result.Correcto := True;
  finally
    LNotas.Free;
    LSinResolver.Free;
    LUsos.Free;
  end;
end;

class function TPastree.Version(const AExe: string; out AVersion: string): Boolean;
var
  LSalida, LErrores: string;
  LCodigo: Integer;
begin
  AVersion := '';
  if (AExe = '') or not TFile.Exists(AExe) then
    Exit(False);
  LCodigo := TProcesoExterno.Ejecutar(AExe, '--version', '', 10000, LSalida, LErrores);
  Result := LCodigo = 0;
  if Result then
    AVersion := Trim(LSalida);
end;

class function TPastree.Llamar(const AExe, AProyecto, AHerramienta, AArgumentosJson: string;
  ATiempoMaximoMs: Integer; AVivoMin: Integer): TResultadoPastree;
var
  LScript, LRegistro, LSalida, LErrores: string;
  LCodigo, LMs: Integer;
  LVivo: TRespuestaPastreeVivo;
  LInicio: TDateTime;
begin
  Result.Correcto := False;
  Result.Milisegundos := 0;
  if not EsHerramientaPermitida(AHerramienta) then
  begin
    Result.Texto := TrF('La herramienta «%s» no está permitida: solo las de lectura (%s).',
      [AHerramienta, string.Join(', ', HerramientasPermitidas)]);
    Exit;
  end;
  if (AExe = '') or not TFile.Exists(AExe) then
  begin
    Result.Texto := Tr('No existe el ejecutable de pastree (PastreeExe en MiGuguel.ini).');
    Exit;
  end;
  if not TFile.Exists(AProyecto) then
  begin
    Result.Texto := TrF('No existe el proyecto de Delphi que analizar: %s.', [ExtractFileName(AProyecto)]);
    Exit;
  end;
  if AVivoMin > 0 then
  begin
    LInicio := Now;
    LVivo := TPastreeVivo.Llamar(AExe, AProyecto, AHerramienta, AArgumentosJson, ATiempoMaximoMs, AVivoMin);
    Result.Texto := LVivo.Texto;
    Result.Milisegundos := Integer(MilliSecondsBetween(Now, LInicio));
    // Un error de la herramienta (un nombre ambiguo, uno que no existe) no es un fallo del proceso, pero se marca: quien llama
    // lo dice como error.
    Result.Correcto := LVivo.Respondio and not LVivo.EsError;
    if not LVivo.Respondio and (Result.Texto = '') then
      Result.Texto := Tr('pastree no respondió.');
    Exit;
  end;
  // El JSON viaja en un archivo, no en la línea de comandos. Una línea: «herramienta {json}».
  LScript := TPath.GetTempFileName;
  LRegistro := TPath.Combine(TPath.GetTempPath, 'miguguel-pastree.log');
  try
    // Sin BOM: pastree leería «<BOM>references» como el nombre de la herramienta.
    TFile.WriteAllBytes(LScript, TEncoding.UTF8.GetBytes(AHerramienta + ' ' + AArgumentosJson + sLineBreak));
    LCodigo := TProcesoExterno.Ejecutar(AExe, '--project ' + TGit.Comilla(AProyecto) + ' --log ' + TGit.Comilla(LRegistro) +
      ' --script ' + TGit.Comilla(LScript), ExtractFilePath(AProyecto), ATiempoMaximoMs, LSalida, LErrores);
  finally
    if TFile.Exists(LScript) then
      TFile.Delete(LScript);
  end;
  if LCodigo = -2 then
  begin
    Result.Texto := TrF('pastree no respondió en %d s y se cortó (PastreeTiempoMaxSeg).', [ATiempoMaximoMs div 1000]);
    Exit;
  end;
  if LCodigo = -1 then
  begin
    Result.Texto := Tr('No se pudo lanzar pastree.');
    Exit;
  end;
  Result.Texto := QuitarCabecera(LSalida, LMs);
  Result.Milisegundos := LMs;
  if (LCodigo <> 0) or (Result.Texto = '') then
  begin
    if Trim(LErrores) <> '' then
      LErrores := TrF('pastree terminó con código %d: %s', [LCodigo, Copy(Trim(LErrores), Max(1, Length(Trim(LErrores)) - 400), 400)])
    else
      LErrores := TrF('pastree terminó con código %d', [LCodigo]);
    Result.Texto := LErrores + IfThen(Result.Texto <> '', sLineBreak + Result.Texto, '');
    Exit;
  end;
  Result.Correcto := True;
end;

end.