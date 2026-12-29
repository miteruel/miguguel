// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Encargos;

interface

uses
  System.JSON,
  MiGuguel.Datos.Encargos;

type
  /// <summary>
  /// Convierte los eventos de tools\hook-encargo.ps1 en encargos. Al llegar la petición hace una foto del repositorio (commit
  /// y firma de los archivos con cambios); al terminar la compara con lo que hay. Así salen todos los archivos que cambiaron,
  /// los edite como los edite el agente, sin pedirle nada. Solo mira los trabajos que la configuración autoriza, y a git
  /// se le da la raíz del trabajo que está en la base. Si la sesión está abierta en un repositorio que está dentro del trabajo
  /// (el de fuera no ve lo que cambia en él, y a menudo lo ignora), también la de ese: del evento solo vale una carpeta que
  /// exista dentro de un trabajo autorizado.
  /// Los avisos internos de Claude Code (acabó una tarea en segundo plano, contestó un subagente) llegan como si fueran
  /// peticiones: no abren un encargo, siguen el último de la sesión, que es lo que pidió la persona.
  /// </summary>
  TAnalisisEncargos = class sealed
  public const
    EventoPeticion = 'UserPromptSubmit';
    EventoFin = 'Stop';
    MaxArchivos = 5000;
    MaxCommits = 200;
    /// <summary>Lo que se guarda como mucho en cada foto de un trabajo, sin comprimir.</summary>
    MaxBytesFoto = 200 * 1024 * 1024;
    /// <summary>Los que no tenían cambios al empezar hay que pedírselos a git de uno en uno: de más archivos no se guarda el de antes.</summary>
    MaxContenidosGit = 300;
    /// <summary>Entradas de «tokens» que se miran en un evento.</summary>
    MaxEntradasTokens = 2000;
  public
    /// <summary>
    /// Atiende un evento: evento, sesion, carpeta, peticion_id, cliente, texto y, al terminar, tokens (AnotarTokens). AAutorizados son los nombres de trabajo de
    /// EncargosTrabajos, separados por comas; vacío, no se captura nada. Devuelve el id del encargo, o 0 con el motivo.
    /// </summary>
    /// <param name="ADiasFotos">
    /// Días que se conserva el contenido de los archivos de antes y de después (TFotosEncargo). 0: no se guarda, y lo que hubiera
    /// caduca con su encargo.
    /// </param>
    class function Evento(AEvento: TJSONObject; const AAutorizados: string; ADiasRetencion: Integer; out AMotivo: string;
      ADiasFotos: Integer = 0): Integer; static;
    /// <summary>La foto de un trabajo ahora. False si su raíz no está en un repositorio git. AGuardar: también los contenidos.</summary>
    class function Fotografiar(const ATrabajo, ARaiz: string; out AFoto: TFotoEncargo; AGuardar: Boolean = False): Boolean; static;
    /// <summary>
    /// Lo que ha cambiado desde la foto. AAviso explica lo que no se pudo mirar. AGuardar: también los contenidos de los que
    /// cambiaron.
    /// </summary>
    class procedure Comparar(const AFoto: TFotoEncargo; out AArchivos: TArray<TArchivoEncargo>;
      out ACommits: TArray<TCommitEncargo>; out AAviso: string; AGuardar: Boolean = False); static;
    /// <summary>Borra los contenidos que ya no son de ningún encargo. Si hay un evento en curso no espera: se hará en otro.</summary>
    class procedure LimpiarFotos(ADias: Integer); static;
  end;

implementation

uses
  System.Classes,
  System.DateUtils,
  System.Generics.Collections,
  System.Hash,
  System.IOUtils,
  System.Math,
  System.StrUtils,
  System.SyncObjs,
  System.SysUtils,
  MiGuguel.Nucleo.Git,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Tokens,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.EncargoTokens,
  MiGuguel.Datos.FotosEncargo,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Busqueda.Bitacora;

const
  /// El árbol vacío de git: con él se compara un repositorio que al empezar no tenía ningún commit.
  ArbolVacio = '4b825dc642cb6eb9a060e54bf8d69288fbee4904';
  /// De un archivo más grande se compara el tamaño y la fecha, no el contenido.
  MaxBytesHuella = 4 * 1024 * 1024;
  FirmaBorrado = TFotosEncargo.Borrado;
  /// Cómo empiezan los avisos internos que Claude Code manda por UserPromptSubmit (vistos el 2026-12-23).
  AvisosInternos: array [0 .. 1] of string = ('<task-notification>', '<agent-message ');

var
  // Sesiones cuyo último encargo, ya cerrado, sigue por un aviso interno y todavía no ha vuelto a terminar.
  GSiguiendo: TList<string>;
  // Un evento a la vez: dos fotos seguidas de la misma sesión tienen que ir en orden.
  GCerrojo: TCriticalSection;
  GUltimaLimpieza: TDateTime;

function Cadena(AObjeto: TJSONObject; const ANombre: string): string;
var
  LValor: TJSONValue;
begin
  Result := '';
  LValor := AObjeto.GetValue(ANombre);
  if LValor is TJSONString then
    Result := TJSONString(LValor).Value;
end;

function EsAvisoInterno(const ATexto: string): Boolean;
var
  LInicio: string;
begin
  for LInicio in AvisosInternos do
    if ATexto.TrimLeft.StartsWith(LInicio) then
      Exit(True);
  Result := False;
end;

function EsMismaOEstaDentro(const ARuta, ARaiz: string): Boolean;
var
  LRuta, LRaiz: string;
begin
  LRuta := ExcludeTrailingPathDelimiter(Trim(ARuta).Replace('/', '\')).ToLower;
  LRaiz := ExcludeTrailingPathDelimiter(Trim(ARaiz).Replace('/', '\')).ToLower;
  Result := (LRuta <> '') and (LRaiz <> '') and ((LRuta = LRaiz) or LRuta.StartsWith(LRaiz + '\'));
end;

/// <summary>
/// Los trabajos autorizados que toca una sesión abierta en ACarpeta: los que la contienen y los que cuelgan de ella (una
/// sesión puede abrirse en la carpeta que tiene varios proyectos).
/// </summary>
function TrabajosDe(const ACarpeta, AAutorizados: string): TArray<TTrabajo>;
var
  LTodos: TArray<TTrabajo>;
  LTrabajo: TTrabajo;
  LNombre: string;
begin
  Result := [];
  TFabricaConexiones.BloquearLectura;
  try
    LTodos := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
  for LTrabajo in LTodos do
    for LNombre in AAutorizados.Split([',']) do
      if SameText(Trim(LNombre), LTrabajo.Nombre) and
        (EsMismaOEstaDentro(ACarpeta, LTrabajo.RutaRaiz) or EsMismaOEstaDentro(LTrabajo.RutaRaiz, ACarpeta)) then
      begin
        Result := Result + [LTrabajo];
        Break;
      end;
end;

/// <summary>Raíz del repositorio con barras de Windows, o vacío.</summary>
function RaizGit(const ARaiz: string): string;
var
  LResultado: TResultadoGit;
begin
  Result := '';
  if not TDirectory.Exists(ARaiz) then
    Exit;
  LResultado := TGit.Ejecutar(ARaiz, ['rev-parse', '--show-toplevel']);
  if LResultado.Correcto then
    Result := Trim(LResultado.Salida).Replace('/', '\');
end;

/// <summary>La raíz del repositorio de la sesión si está dentro del trabajo y no es el del propio trabajo; si no, vacío.</summary>
function RepositorioDeDentro(const ACarpeta, ARaizTrabajo: string): string;
var
  LCarpeta: string;
begin
  Result := '';
  // Sin «..»: la comparación es de texto.
  if (Trim(ACarpeta) = '') or not TPath.HasValidPathChars(ACarpeta, False) then
    Exit;
  LCarpeta := TPath.GetFullPath(Trim(ACarpeta).Replace('/', '\'));
  if not EsMismaOEstaDentro(LCarpeta, ARaizTrabajo) then
    Exit;
  Result := RaizGit(LCarpeta);
  if SameText(Result, ExcludeTrailingPathDelimiter(ARaizTrabajo)) or not EsMismaOEstaDentro(Result, ARaizTrabajo) then
    Result := '';
end;

function CabezaGit(const ARaiz: string): string;
var
  LResultado: TResultadoGit;
begin
  Result := '';
  LResultado := TGit.Ejecutar(ARaiz, ['rev-parse', '--verify', '-q', 'HEAD']);
  if LResultado.Correcto then
    Result := Trim(LResultado.Salida);
end;

/// <summary>
/// Con qué se compara un archivo: su SHA-256, su tamaño y fecha si es grande, o «borrado». Mientras le quede sitio a ACupo (en
/// bytes), guarda también el contenido, que es justo el de esa huella.
/// </summary>
function Firma(const ARuta: string; var ACupo: Int64): string;
var
  LTamano: Int64;
begin
  if ARuta.EndsWith('\') then
    // Un repositorio dentro de otro: git lo da como carpeta y no se mira por dentro.
    Exit(IfThen(TDirectory.Exists(ARuta), 'carpeta', FirmaBorrado));
  // Un submódulo sale sin la barra final: es una carpeta, no un archivo borrado.
  if TDirectory.Exists(ARuta) then
    Exit('carpeta');
  if not TFile.Exists(ARuta) then
    Exit(FirmaBorrado);
  try
    LTamano := TFile.GetSize(ARuta);
    if (LTamano <= MaxBytesHuella) and (LTamano < ACupo) then
    begin
      Dec(ACupo, LTamano);
      Result := TFotosEncargo.Guardar(TFile.ReadAllBytes(ARuta));
    end
    else if LTamano <= MaxBytesHuella then
      Result := THashSHA2.GetHashStringFromFile(ARuta)
    else
      Result := IntToStr(LTamano) + '|' + FormatDateTime('yyyymmddhhnnss', TFile.GetLastWriteTime(ARuta));
  except
    // Lo tiene abierto otro programa: vale la fecha.
    on E: Exception do
      Result := 'fecha|' + FormatDateTime('yyyymmddhhnnss', TFile.GetLastWriteTime(ARuta));
  end;
end;

/// <summary>Los archivos con cambios sin confirmar bajo ARaiz (ruta relativa al repositorio) y su código de git.</summary>
function ConCambios(const ARaiz: string; ALista: TDictionary<string, string>): Boolean;
var
  LResultado: TResultadoGit;
  LEntrada: string;
begin
  // Sin cerrojos opcionales: no puede estorbar a un git del agente que corra a la vez.
  LResultado := TGit.Ejecutar(ARaiz, ['--no-optional-locks', 'status', '--porcelain=v1', '-z', '--untracked-files=all',
    '--no-renames', '--', '.']);
  Result := LResultado.Correcto;
  if Result then
    for LEntrada in LResultado.Salida.Split([#0]) do
      if (Length(LEntrada) > 3) and (LEntrada[3] = ' ') then
        ALista.AddOrSetValue(Copy(LEntrada, 4, MaxInt), Copy(LEntrada, 1, 2));
end;

function RutaCompleta(const ARaizGit, ARelativa: string): string;
begin
  Result := IncludeTrailingPathDelimiter(ARaizGit) + ARelativa.Replace('/', '\');
end;

class function TAnalisisEncargos.Fotografiar(const ATrabajo, ARaiz: string; out AFoto: TFotoEncargo; AGuardar: Boolean): Boolean;
var
  LRaizGit, LRuta: string;
  LCambios: TDictionary<string, string>;
  LTexto: TStringBuilder;
  LCupo: Int64;
begin
  LCupo := IfThen(AGuardar, MaxBytesFoto, 0);
  AFoto := Default(TFotoEncargo);
  AFoto.Trabajo := ATrabajo;
  AFoto.Raiz := ARaiz;
  LRaizGit := RaizGit(ARaiz);
  if LRaizGit = '' then
    Exit(False);
  AFoto.Cabeza := CabezaGit(ARaiz);
  LCambios := TDictionary<string, string>.Create;
  LTexto := TStringBuilder.Create;
  try
    Result := ConCambios(ARaiz, LCambios) and (LCambios.Count <= MaxArchivos);
    if Result then
      for LRuta in LCambios.Keys do
        LTexto.Append(Firma(RutaCompleta(LRaizGit, LRuta), LCupo)).Append(#9).Append(LRuta).Append(#10);
    AFoto.Archivos := LTexto.ToString;
  finally
    LTexto.Free;
    LCambios.Free;
  end;
end;

/// <summary>Los archivos que difieren entre dos commits, con su letra (A, M, D).</summary>
procedure Confirmados(const ARaiz, ADesde, AHasta: string; ALista: TDictionary<string, string>);
var
  LResultado: TResultadoGit;
  LPartes: TArray<string>;
  I: Integer;
begin
  LResultado := TGit.Ejecutar(ARaiz, ['diff', '--name-status', '--no-renames', '-z', IfThen(ADesde = '', ArbolVacio, ADesde),
    AHasta, '--', '.']);
  if not LResultado.Correcto then
    Exit;
  LPartes := LResultado.Salida.Split([#0]);
  I := 0;
  while I + 1 <= Integer(High(LPartes)) do
  begin
    if LPartes[I + 1] <> '' then
      ALista.AddOrSetValue(LPartes[I + 1], LPartes[I]);
    Inc(I, 2);
  end;
end;

function CommitsEntre(const ATrabajo, ARaiz, ADesde, AHasta: string): TArray<TCommitEncargo>;
var
  LResultado: TResultadoGit;
  LEntrada: string;
  LCommit: TCommitEncargo;
  LCorte: Integer;
begin
  Result := [];
  LResultado := TGit.Ejecutar(ARaiz, ['log', '--reverse', '-z', '-n', IntToStr(TAnalisisEncargos.MaxCommits),
    '--format=%H %s', IfThen(ADesde = '', AHasta, ADesde + '..' + AHasta), '--', '.']);
  if not LResultado.Correcto then
    Exit;
  for LEntrada in LResultado.Salida.Split([#0]) do
  begin
    LCorte := Pos(' ', LEntrada);
    if LCorte < 40 then
      Continue;
    LCommit.Trabajo := ATrabajo;
    LCommit.CommitGit := Copy(LEntrada, 1, LCorte - 1);
    LCommit.Asunto := TAnalisisBitacora.Redactar(Trim(Copy(LEntrada, LCorte + 1, MaxInt)));
    Result := Result + [LCommit];
  end;
end;

/// <summary>
/// La huella de lo que tenía el archivo al empezar, si estaba igual que en el commit: se le pide a git y se guarda. Git puede
/// cambiarle los fines de línea; se le ponen los que tiene ahora. Vacía si no se puede.
/// </summary>
function GuardarDelCommit(const ARaiz, ACommit, ARuta, ADespues: string): string;
var
  LAntes, LDespues: TBytes;
begin
  Result := '';
  if (ACommit = '') or (TGit.EjecutarBytes(ARaiz, ['cat-file', '--filters', ACommit + ':' + ARuta], LAntes) <> 0) or
    (Length(LAntes) > MaxBytesHuella) then
    Exit;
  if TFotosEncargo.Leer(ADespues, LDespues) then
    LAntes := TFotosEncargo.ConFinesDe(LAntes, LDespues);
  Result := TFotosEncargo.Guardar(LAntes);
end;

/// <summary>La huella, si su contenido está guardado o es que no existía; si no, vacía.</summary>
function SiEstaGuardada(const AFirma: string): string;
begin
  Result := AFirma;
  if (AFirma <> FirmaBorrado) and not TFotosEncargo.Tiene(AFirma) then
    Result := '';
end;

class procedure TAnalisisEncargos.Comparar(const AFoto: TFotoEncargo; out AArchivos: TArray<TArchivoEncargo>;
  out ACommits: TArray<TCommitEncargo>; out AAviso: string; AGuardar: Boolean);
var
  LRaizGit, LCabeza, LLinea, LRuta, LAntes, LAhora, LCambio: string;
  LFoto, LCambios, LConfirmados: TDictionary<string, string>;
  LRutas: TList<string>;
  LLista: TList<TArchivoEncargo>;
  LArchivo: TArchivoEncargo;
  LCorte, LDeGit: Integer;
  LCupo: Int64;
begin
  LCupo := IfThen(AGuardar, MaxBytesFoto, 0);
  LDeGit := 0;
  AArchivos := [];
  ACommits := [];
  AAviso := '';
  LRaizGit := RaizGit(AFoto.Raiz);
  LFoto := TDictionary<string, string>.Create;
  LCambios := TDictionary<string, string>.Create;
  LConfirmados := TDictionary<string, string>.Create;
  LRutas := TList<string>.Create;
  LLista := TList<TArchivoEncargo>.Create;
  try
    if (LRaizGit = '') or not ConCambios(AFoto.Raiz, LCambios) then
    begin
      AAviso := TrF('%s: git no respondió al terminar; no se sabe qué archivos cambiaron.', [AFoto.Trabajo]);
      Exit;
    end;
    for LLinea in AFoto.Archivos.Split([#10]) do
    begin
      LCorte := Pos(#9, LLinea);
      if LCorte > 1 then
        LFoto.AddOrSetValue(Copy(LLinea, LCorte + 1, MaxInt), Copy(LLinea, 1, LCorte - 1));
    end;
    LCabeza := CabezaGit(AFoto.Raiz);
    if (LCabeza <> '') and (LCabeza <> AFoto.Cabeza) then
    begin
      Confirmados(AFoto.Raiz, AFoto.Cabeza, LCabeza, LConfirmados);
      ACommits := CommitsEntre(AFoto.Trabajo, AFoto.Raiz, AFoto.Cabeza, LCabeza);
    end;

    LRutas.AddRange(LFoto.Keys);
    for LRuta in LCambios.Keys do
      if not LFoto.ContainsKey(LRuta) then
        LRutas.Add(LRuta);
    for LRuta in LConfirmados.Keys do
      if not LFoto.ContainsKey(LRuta) and not LCambios.ContainsKey(LRuta) then
        LRutas.Add(LRuta);
    LRutas.Sort;

    for LRuta in LRutas do
    begin
      LAhora := Firma(RutaCompleta(LRaizGit, LRuta), LCupo);
      LCambio := '';
      if LFoto.TryGetValue(LRuta, LAntes) then
      begin
        if LAntes <> LAhora then
          LCambio := IfThen(LAhora = FirmaBorrado, 'borrado', IfThen(LAntes = FirmaBorrado, 'nuevo', 'modificado'))
        else if LConfirmados.ContainsKey(LRuta) then
          LCambio := 'confirmado';
      end
      // Al empezar estaba igual que en el commit: si no existía allí, es nuevo.
      else if (LConfirmados.ContainsKey(LRuta) and LConfirmados[LRuta].StartsWith('A')) or
        (not LConfirmados.ContainsKey(LRuta) and MatchStr(LCambios[LRuta], ['??', 'A ', 'AM', ' A'])) then
        LCambio := IfThen(LAhora = FirmaBorrado, '', 'nuevo')
      else
        LCambio := IfThen(LAhora = FirmaBorrado, 'borrado', 'modificado');
      if LCambio = '' then
        Continue;
      if LLista.Count >= MaxArchivos then
      begin
        AAviso := TrF('%s: cambiaron más de %d archivos; solo se guardan los primeros.', [AFoto.Trabajo, MaxArchivos]);
        Break;
      end;
      LArchivo.Trabajo := AFoto.Trabajo;
      LArchivo.Ruta := RutaCompleta(LRaizGit, LRuta);
      LArchivo.Cambio := LCambio;
      LArchivo.SinConfirmar := LCambios.ContainsKey(LRuta);
      LArchivo.Antes := '';
      LArchivo.Despues := '';
      if AGuardar and (LCambio <> 'confirmado') then
      begin
        LArchivo.Despues := SiEstaGuardada(LAhora);
        if LFoto.ContainsKey(LRuta) then
          LArchivo.Antes := SiEstaGuardada(LFoto[LRuta])
        else if LCambio = 'nuevo' then
          LArchivo.Antes := FirmaBorrado
        else if LDeGit < MaxContenidosGit then
        begin
          Inc(LDeGit);
          LArchivo.Antes := SiEstaGuardada(GuardarDelCommit(AFoto.Raiz, AFoto.Cabeza, LRuta, LAhora));
        end;
      end;
      LLista.Add(LArchivo);
    end;
    AArchivos := LLista.ToArray;
  finally
    LLista.Free;
    LRutas.Free;
    LConfirmados.Free;
    LCambios.Free;
    LFoto.Free;
  end;
end;

/// <summary>Compara las fotos del encargo con lo que hay ahora y lo deja cerrado con ese estado y esa respuesta.</summary>
procedure CerrarCon(const AEncargo: TEncargo; const AEstado, ARespuesta: string; AGuardar: Boolean);
var
  LFotos: TArray<TFotoEncargo>;
  LFoto: TFotoEncargo;
  LArchivos, LSuyos: TArray<TArchivoEncargo>;
  LCommits, LSuyosCommits: TArray<TCommitEncargo>;
  LAvisos: TStringList;
  LAviso, LAvisoOtro: string;
begin
  LFotos := TEncargos.Fotos(AEncargo.Id);
  LAvisos := TStringList.Create;
  try
    LAvisos.LineBreak := #10;
    LAvisos.Text := AEncargo.Avisos;
    for LFoto in LFotos do
    begin
      TAnalisisEncargos.Comparar(LFoto, LSuyos, LSuyosCommits, LAviso, AGuardar);
      LArchivos := LArchivos + LSuyos;
      LCommits := LCommits + LSuyosCommits;
      if (LAviso <> '') and (LAvisos.IndexOf(LAviso) < 0) then
        LAvisos.Add(LAviso);
      if (Length(LSuyos) + Length(LSuyosCommits) > 0) and TEncargos.HuboOtroALaVez(AEncargo, LFoto.Trabajo) then
      begin
        LAvisoOtro := TrF('%s: otra sesión trabajaba a la vez; algunos de estos cambios pueden ser suyos.', [LFoto.Trabajo]);
        if LAvisos.IndexOf(LAvisoOtro) < 0 then
          LAvisos.Add(LAvisoOtro);
      end;
    end;
    TEncargos.Cerrar(AEncargo.Id, AEstado, ARespuesta, Trim(LAvisos.Text), LArchivos, LCommits);
  finally
    LAvisos.Free;
  end;
end;

function Empezar(AEvento: TJSONObject; const AInicio, AAutorizados: string; ADiasRetencion, ADiasFotos: Integer;
  out AMotivo: string): Integer;
var
  LTrabajos: TArray<TTrabajo>;
  LTrabajo: TTrabajo;
  LEncargo, LAnterior: TEncargo;
  LFotos: TArray<TFotoEncargo>;
  LFoto: TFotoEncargo;
  LDentro: string;
  LHayDentro: Boolean;
begin
  Result := 0;
  LEncargo := Default(TEncargo);
  LEncargo.Sesion := Copy(Trim(Cadena(AEvento, 'sesion')), 1, 120);
  LEncargo.PeticionId := Copy(Trim(Cadena(AEvento, 'peticion_id')), 1, 120);
  LEncargo.Cliente := Cadena(AEvento, 'cliente');
  LEncargo.Carpeta := Cadena(AEvento, 'carpeta');
  LEncargo.Inicio := AInicio;
  LEncargo.Peticion := TAnalisisBitacora.Redactar(Cadena(AEvento, 'texto'));

  if TEncargos.DeSesion(LEncargo.Sesion, '', LAnterior) then
  begin
    // No se reabre: si la sesión se cierra sin avisar, el encargo conserva el final que ya tenía.
    if EsAvisoInterno(LEncargo.Peticion) then
    begin
      if not GSiguiendo.Contains(LEncargo.Sesion) then
        GSiguiendo.Add(LEncargo.Sesion);
      Exit(LAnterior.Id);
    end;
    // Lo anterior de la sesión que se quedó a medias (la persona cortó la respuesta) termina aquí, con lo que llegó a cambiar.
    if (LAnterior.Estado = TEncargos.Abierto) or GSiguiendo.Contains(LEncargo.Sesion) then
      CerrarCon(LAnterior, TEncargos.Interrumpido, LAnterior.Respuesta, ADiasFotos > 0);
  end;
  GSiguiendo.Remove(LEncargo.Sesion);

  LTrabajos := TrabajosDe(LEncargo.Carpeta, AAutorizados);
  if Length(LTrabajos) = 0 then
  begin
    AMotivo := Tr('La carpeta de la sesión no es de ningún trabajo de EncargosTrabajos.');
    Exit;
  end;
  if MinutesBetween(Now, GUltimaLimpieza) >= 60 then
  begin
    TFotosEncargo.Limpiar(IfThen(ADiasFotos > 0, ADiasFotos, IfThen(ADiasRetencion > 0, ADiasRetencion, 36500)));
    GUltimaLimpieza := Now;
  end;
  for LTrabajo in LTrabajos do
  begin
    if LEncargo.Trabajos <> '' then
      LEncargo.Trabajos := LEncargo.Trabajos + #10;
    LEncargo.Trabajos := LEncargo.Trabajos + LTrabajo.Nombre;
    LDentro := RepositorioDeDentro(LEncargo.Carpeta, LTrabajo.RutaRaiz);
    LHayDentro := (LDentro <> '') and TAnalisisEncargos.Fotografiar(LTrabajo.Nombre, LDentro, LFoto, ADiasFotos > 0);
    if LHayDentro then
      LFotos := LFotos + [LFoto];
    if TAnalisisEncargos.Fotografiar(LTrabajo.Nombre, LTrabajo.RutaRaiz, LFoto, ADiasFotos > 0) then
      LFotos := LFotos + [LFoto]
    else if not LHayDentro then
      LEncargo.Avisos := Trim(LEncargo.Avisos + #10 +
        TrF('%s: sin git (o con demasiados cambios sin confirmar); no se sabe qué archivos cambiaron.', [LTrabajo.Nombre]));
  end;
  Result := TEncargos.Abrir(LEncargo, LFotos, ADiasRetencion);
end;

function Terminar(AEvento: TJSONObject; AGuardar: Boolean; out AMotivo: string): Integer;
var
  LEncargo: TEncargo;
  LSesion, LPeticionId, LRespuesta: string;
begin
  LSesion := Copy(Trim(Cadena(AEvento, 'sesion')), 1, 120);
  LPeticionId := Copy(Trim(Cadena(AEvento, 'peticion_id')), 1, 120);
  LRespuesta := Trim(TAnalisisBitacora.Redactar(Cadena(AEvento, 'texto')));
  if not TEncargos.DeSesion(LSesion, LPeticionId, LEncargo) then
  begin
    // El agente puede seguir él solo (acabó algo en segundo plano): se añade al último de la sesión y se dice.
    if (LPeticionId = '') or not TEncargos.DeSesion(LSesion, '', LEncargo) then
    begin
      AMotivo := Tr('Esta sesión no tiene ningún encargo registrado.');
      Exit(0);
    end;
    if LRespuesta <> '' then
      LRespuesta := Tr('[Siguió sin una petición nueva registrada]') + #10 + LRespuesta;
  end;
  if (LEncargo.Respuesta <> '') and (LRespuesta <> '') and (LRespuesta <> LEncargo.Respuesta) then
    LRespuesta := LEncargo.Respuesta + #10#10'———'#10#10 + LRespuesta
  else if LRespuesta = '' then
    LRespuesta := LEncargo.Respuesta;
  CerrarCon(LEncargo, TEncargos.Cerrado, LRespuesta, AGuardar);
  GSiguiendo.Remove(LSesion);
  Result := LEncargo.Id;
end;

/// <summary>
/// Reparte los tokens que el hook contó en la sesión. «tokens» lleva, en orden, las últimas peticiones: p (su id), i (es un aviso
/// interno), m (modelo; vacío si no gastó nada) y las cifras. Van todas y no solo la última, para que un encargo interrumpido,
/// que no tiene final, los reciba en el siguiente. Lo de un aviso interno es del encargo anterior; lo de una petición que no
/// está en la base (sin servidor, sin autorizar o ya borrada) no es de nadie.
/// </summary>
procedure AnotarTokens(AEvento: TJSONObject);
var
  LLista, LValor: TJSONValue;
  LEntrada: TJSONObject;
  LSesion, LPeticion, LAnterior: string;
  LEncargo: TEncargo;
  LTokens: TArray<TTokensModelo>;
  LUno: TTokensModelo;
  LId, LCuantas: Integer;

  function Cifra(const ANombre: string): Int64;
  begin
    Result := Max(0, LEntrada.GetValue<Int64>(ANombre, 0));
  end;

  procedure Guardar;
  begin
    if (LId > 0) and (Length(LTokens) > 0) then
      TEncargoTokens.Guardar(LId, LAnterior, LTokens);
    LTokens := nil;
  end;

begin
  LLista := AEvento.GetValue('tokens');
  if not (LLista is TJSONArray) then
    Exit;
  LSesion := Copy(Trim(Cadena(AEvento, 'sesion')), 1, 120);
  LAnterior := '';
  LId := 0;
  LCuantas := 0;
  for LValor in TJSONArray(LLista) do
  begin
    Inc(LCuantas);
    if LCuantas > TAnalisisEncargos.MaxEntradasTokens then
      Break;
    if not (LValor is TJSONObject) then
      Continue;
    LEntrada := TJSONObject(LValor);
    LPeticion := Copy(Trim(Cadena(LEntrada, 'p')), 1, 120);
    if LPeticion = '' then
      Continue;
    if LPeticion <> LAnterior then
    begin
      Guardar;
      LAnterior := LPeticion;
      if TEncargos.DeSesion(LSesion, LPeticion, LEncargo) then
        LId := LEncargo.Id
      else if not LEntrada.GetValue<Boolean>('i', False) then
        LId := 0;
    end;
    LUno.Modelo := Copy(Trim(Cadena(LEntrada, 'm')), 1, 100);
    LUno.Entrada := Cifra('e');
    LUno.Escritura5m := Cifra('c5');
    LUno.Escritura1h := Cifra('c1');
    LUno.Lectura := Cifra('l');
    LUno.Salida := Cifra('s');
    if LUno.Modelo <> '' then
      LTokens := LTokens + [LUno];
  end;
  Guardar;
end;

class procedure TAnalisisEncargos.LimpiarFotos(ADias: Integer);
begin
  if GCerrojo.TryEnter then
    try
      TFotosEncargo.Limpiar(ADias);
    finally
      GCerrojo.Leave;
    end;
end;

class function TAnalisisEncargos.Evento(AEvento: TJSONObject; const AAutorizados: string; ADiasRetencion: Integer;
  out AMotivo: string; ADiasFotos: Integer): Integer;
var
  LEvento, LMomento: string;
begin
  Result := 0;
  AMotivo := '';
  // Antes del cerrojo: mientras se indexa, otra sesión puede tenerlo minutos esperando a la base.
  LMomento := TAnalisisBitacora.MomentoDeHook(AEvento);
  if Trim(AAutorizados) = '' then
  begin
    AMotivo := Tr('La captura de encargos está apagada (EncargosTrabajos vacío).');
    Exit;
  end;
  if Trim(Cadena(AEvento, 'sesion')) = '' then
  begin
    AMotivo := Tr('Falta la sesión.');
    Exit;
  end;
  LEvento := Cadena(AEvento, 'evento');
  GCerrojo.Enter;
  try
    if LEvento = EventoPeticion then
      Result := Empezar(AEvento, LMomento, AAutorizados, ADiasRetencion, ADiasFotos, AMotivo)
    else if LEvento = EventoFin then
    begin
      Result := Terminar(AEvento, ADiasFotos > 0, AMotivo);
      if Result > 0 then
        AnotarTokens(AEvento);
    end
    else
      AMotivo := TrF('El evento «%s» no se anota.', [LEvento]);
  finally
    GCerrojo.Leave;
  end;
end;

initialization
  GCerrojo := TCriticalSection.Create;
  GSiguiendo := TList<string>.Create;

finalization
  GSiguiendo.Free;
  GCerrojo.Free;

end.
