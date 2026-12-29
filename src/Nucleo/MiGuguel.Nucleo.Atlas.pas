// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Atlas;

// Cliente del plugin opcional Atlas (https://github.com/xKnockOut/Atlas-IDE-Expert, licencia MIT): su servidor AtlasServer.exe analiza
// un proyecto Delphi con 345 reglas. MiGuguel no lo trae ni lo enlaza: lanza el ejecutable que el usuario ha puesto en AtlasExe en modo
// linter (AtlasServer.exe --check <proyecto> --format json) y lee el JSON que deja en un archivo temporal.
//
// Solo se ofrecen las reglas que en la prueba sobre MiGuguel (2026-11-16) acertaron: el resto da mucho ruido (unresolved-identifier
// no ve FireDAC sin el IDE; security-sql-injection marca SQL compuesta con constantes). Ver ReglasFiables.
//
// Seguridad: el ejecutable y el proyecto salen de la configuración y de la base de datos, nunca de lo que mande el cliente; solo se
// admiten las reglas de ReglasFiables y nunca --fix (el análisis no escribe nada en el proyecto); el índice se guarda en la carpeta
// temporal; y cada llamada tiene un tiempo máximo tras el cual se corta el proceso.

interface

uses
  MiGuguel.Nucleo.ProyectosDelphi;

type
  TResultadoAtlas = record
    Correcto: Boolean;
    /// <summary>Los hallazgos (uno por línea, «archivo:línea [confianza] mensaje») o el motivo si no fue correcto.</summary>
    Texto: string;
    /// <summary>Cuántos hallazgos tenía el análisis (Texto puede traer menos si se cortó).</summary>
    Total: Integer;
  end;

  TAtlas = class sealed
  public const
    /// <summary>El único nombre de archivo que se acepta como ejecutable de Atlas.</summary>
    NombreEjecutable = 'AtlasServer.exe';
    /// <summary>
    /// Reglas con buena precisión sobre MiGuguel: unused-uses (43 de 43 confirmadas por el compilador), load-without-encoding,
    /// ifthen-side-effect y sql-write-without-where (reales; esta última a veces es intencionada).
    /// </summary>
    ReglasFiables: array[0..3] of string = ('unused-uses', 'load-without-encoding', 'ifthen-side-effect', 'sql-write-without-where');
    /// <summary>Niveles de subcarpetas por debajo de la raíz del trabajo en los que ProyectosDe busca .dproj.</summary>
    MaxNivelesProyectos = TProyectosDelphi.MaxNiveles;
  strict private
    /// <summary>0 = vale lo que diga MiGuguel.ini; 1 = apagado desde /estado; 2 = encendido desde /estado.</summary>
    class var FInterruptor: Integer;
    class var FExe: string;
    class var FTrabajos: string;
    class var FTrabajosFijados: Boolean;
  public
    /// <summary>Si el plugin está activo ahora: el interruptor de /estado manda sobre AtlasActivo del .ini hasta que se reinicie.</summary>
    class function Activo(AActivoEnIni: Boolean): Boolean; static;
    class procedure FijarActivo(AValor: Boolean); static;
    /// <summary>Vuelve a lo que diga MiGuguel.ini (lo usan las pruebas).</summary>
    class procedure Restablecer; static;
    /// <summary>El ejecutable en uso: el elegido desde /estado si lo hay y, si no, el de AtlasExe del .ini.</summary>
    class function Exe(const AExeEnIni: string): string; static;
    /// <summary>Elige el ejecutable (debe existir y llamarse AtlasServer.exe). False y el motivo si no vale; no cambia nada.</summary>
    class function FijarExe(const ARuta: string; out AMotivo: string): Boolean; static;
    /// <summary>Dónde hay un AtlasServer.exe a la vista: la carpeta dada, sus subcarpetas directas y las del PATH.</summary>
    class function Candidatos(const ACarpeta: string): TArray<string>; static;
    /// <summary>True si el nombre está en la lista (separada por comas, sin distinguir mayúsculas; los nombres se recortan).</summary>
    class function EnLista(const ALista, ANombre: string): Boolean; static;
    /// <summary>Los trabajos autorizados en uso: los elegidos desde /estado si los hay y, si no, AtlasTrabajos del .ini.</summary>
    class function Trabajos(const ATrabajosEnIni: string): string; static;
    /// <summary>Elige los trabajos autorizados (aunque la lista quede vacía).</summary>
    class procedure FijarTrabajos(const ANombres: TArray<string>); static;
    class function TrabajoAutorizado(const ATrabajosEnIni, ATrabajo: string): Boolean; static;
    class function EsReglaFiable(const ARegla: string): Boolean; static;
    /// <summary>
    /// Los .dproj de ACarpeta y de sus subcarpetas, como rutas relativas a ACarpeta («Proyecto.dproj»,
    /// «cliente\Cliente.dproj»): TProyectosDelphi.Buscar, con las exclusiones del trabajo.
    /// </summary>
    class function ProyectosDe(const ACarpeta: string; const AExclusiones: TArray<string> = nil): TArray<string>; static;
    /// <summary>El proyecto que se analiza, siempre uno de AProyectos (TProyectosDelphi.Elegir).</summary>
    class function ElegirProyecto(const AProyectos: TArray<string>; const APedido: string; out AElegido: string): Boolean; static;
    /// <summary>La versión que dice el ejecutable al arrancar («Atlas 2.1.0»). False si no se pudo ejecutar o no la dijo.</summary>
    class function Version(const AExe: string; out AVersion: string): Boolean; static;
    /// <summary>
    /// Analiza AProyecto (un .dproj) con una regla de ReglasFiables. AUnidad (vacía: todo el proyecto) es un nombre de unidad o un
    /// patrón con * y ?. AMaxLineas limita las líneas de la respuesta.
    /// </summary>
    class function Revisar(const AExe, AProyecto, ARegla, AUnidad: string; ATiempoMaximoMs, AMaxLineas: Integer): TResultadoAtlas; static;
    /// <summary>Lee el JSON de --check y lo deja como líneas «archivo:línea [confianza] mensaje», con un máximo de líneas.</summary>
    class function FormatearJson(const AJson: string; AMaxLineas: Integer; out ATotal: Integer): string; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.Generics.Collections,
  System.IOUtils,
  System.JSON,
  System.Math,
  System.RegularExpressions,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Git,
  MiGuguel.Nucleo.ProcesoExterno;

class function TAtlas.Activo(AActivoEnIni: Boolean): Boolean;
begin
  case FInterruptor of
    1: Result := False;
    2: Result := True;
  else
    Result := AActivoEnIni;
  end;
end;

class procedure TAtlas.FijarActivo(AValor: Boolean);
begin
  if AValor then
    FInterruptor := 2
  else
    FInterruptor := 1;
end;

class procedure TAtlas.Restablecer;
begin
  FInterruptor := 0;
  FExe := '';
  FTrabajos := '';
  FTrabajosFijados := False;
end;

class function TAtlas.Exe(const AExeEnIni: string): string;
begin
  if FExe <> '' then
    Result := FExe
  else
    Result := AExeEnIni;
end;

class function TAtlas.FijarExe(const ARuta: string; out AMotivo: string): Boolean;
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

class function TAtlas.Candidatos(const ACarpeta: string): TArray<string>;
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

class function TAtlas.EnLista(const ALista, ANombre: string): Boolean;
var
  LNombre: string;
begin
  Result := False;
  for LNombre in ALista.Split([',']) do
    if (Trim(LNombre) <> '') and SameText(Trim(LNombre), Trim(ANombre)) then
      Exit(True);
end;

class function TAtlas.Trabajos(const ATrabajosEnIni: string): string;
begin
  if FTrabajosFijados then
    Result := FTrabajos
  else
    Result := ATrabajosEnIni;
end;

class procedure TAtlas.FijarTrabajos(const ANombres: TArray<string>);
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

class function TAtlas.TrabajoAutorizado(const ATrabajosEnIni, ATrabajo: string): Boolean;
begin
  Result := EnLista(Trabajos(ATrabajosEnIni), ATrabajo);
end;

class function TAtlas.EsReglaFiable(const ARegla: string): Boolean;
begin
  Result := MatchStr(ARegla, ReglasFiables);
end;

class function TAtlas.ProyectosDe(const ACarpeta: string; const AExclusiones: TArray<string>): TArray<string>;
begin
  Result := TProyectosDelphi.Buscar(ACarpeta, AExclusiones, ['*.dproj']);
end;

class function TAtlas.ElegirProyecto(const AProyectos: TArray<string>; const APedido: string; out AElegido: string): Boolean;
begin
  Result := TProyectosDelphi.Elegir(AProyectos, APedido, AElegido);
end;

class function TAtlas.Version(const AExe: string; out AVersion: string): Boolean;
var
  LSalida, LErrores: string;
  LCoincidencia: TMatch;
begin
  AVersion := '';
  Result := False;
  if (AExe = '') or not TFile.Exists(AExe) then
    Exit;
  // AtlasServer no tiene --version: sin argumentos arranca como servidor de lenguaje, dice «Atlas x.y.z gestartet» y, con la entrada
  // cerrada (NUL), termina enseguida.
  TProcesoExterno.Ejecutar(AExe, '', '', 10000, LSalida, LErrores);
  LCoincidencia := TRegEx.Match(LSalida, 'Atlas (\d+(?:\.\d+)+)');
  if LCoincidencia.Success then
  begin
    AVersion := 'Atlas ' + LCoincidencia.Groups[1].Value;
    Result := True;
  end;
end;

class function TAtlas.FormatearJson(const AJson: string; AMaxLineas: Integer; out ATotal: Integer): string;
var
  LRaiz, LArchivo, LHallazgo, LRango, LInicio: TJSONValue;
  LFiles, LHallazgos: TJSONArray;
  LLineas: TStringList;
  LRuta, LConfianza, LMensaje: string;
  LLinea: Integer;
  I, J: Integer;
begin
  ATotal := 0;
  Result := '';
  LRaiz := TJSONObject.ParseJSONValue(AJson);
  if not (LRaiz is TJSONObject) then
  begin
    LRaiz.Free;
    Exit;
  end;
  LLineas := TStringList.Create;
  try
    LFiles := TJSONObject(LRaiz).GetValue('files') as TJSONArray;
    if LFiles <> nil then
      for I := 0 to LFiles.Count - 1 do
      begin
        LArchivo := LFiles.Items[I];
        LRuta := TJSONObject(LArchivo).GetValue<string>('path', '');
        LHallazgos := TJSONObject(LArchivo).GetValue('findings') as TJSONArray;
        if LHallazgos = nil then
          Continue;
        for J := 0 to LHallazgos.Count - 1 do
        begin
          LHallazgo := LHallazgos.Items[J];
          Inc(ATotal);
          if (AMaxLineas > 0) and (LLineas.Count >= AMaxLineas) then
            Continue;
          LConfianza := TJSONObject(LHallazgo).GetValue<string>('confidence', '');
          LMensaje := TJSONObject(LHallazgo).GetValue<string>('message', '');
          LLinea := 0;
          LRango := TJSONObject(LHallazgo).GetValue('range');
          if LRango is TJSONObject then
          begin
            LInicio := TJSONObject(LRango).GetValue('start');
            if LInicio is TJSONObject then
              LLinea := TJSONObject(LInicio).GetValue<Integer>('line', 0) + 1;
          end;
          LLineas.Add(LRuta + ':' + IntToStr(LLinea) + ' [' + LConfianza + '] ' + LMensaje);
        end;
      end;
    Result := LLineas.Text.TrimRight;
  finally
    LLineas.Free;
    LRaiz.Free;
  end;
end;

class function TAtlas.Revisar(const AExe, AProyecto, ARegla, AUnidad: string; ATiempoMaximoMs, AMaxLineas: Integer): TResultadoAtlas;
var
  LSalida, LErrores, LJson, LTexto, LArgumentos, LCache, LResultado: string;
  LCodigo, LTotal: Integer;
begin
  Result.Correcto := False;
  Result.Total := 0;
  if not EsReglaFiable(ARegla) then
  begin
    Result.Texto := TrF('La regla «%s» no está permitida. Las que acertaron sobre MiGuguel: %s.',
      [ARegla, string.Join(', ', ReglasFiables)]);
    Exit;
  end;
  if (AUnidad <> '') and not TRegEx.IsMatch(AUnidad, '^[A-Za-z0-9_.*?]{1,120}$') then
  begin
    Result.Texto := Tr('unidad debe ser un nombre de unidad o un patrón con * y ? (letras, números, punto y guion bajo).');
    Exit;
  end;
  if (AExe = '') or not TFile.Exists(AExe) then
  begin
    Result.Texto := Tr('No existe el ejecutable de Atlas (AtlasExe en MiGuguel.ini o el campo de la tarjeta de /estado).');
    Exit;
  end;
  if not TFile.Exists(AProyecto) then
  begin
    Result.Texto := TrF('No existe el proyecto de Delphi que analizar: %s.', [ExtractFileName(AProyecto)]);
    Exit;
  end;
  // El índice se guarda aparte, en la carpeta temporal: así no se escribe en la de la persona que usa Atlas ni en el proyecto, y las
  // llamadas siguientes (de 40 s a unos 4 s para una unidad) lo reaprovechan.
  LCache := TPath.Combine(TPath.GetTempPath, 'miguguel-atlas-cache');
  TDirectory.CreateDirectory(LCache);
  LResultado := TPath.Combine(TPath.GetTempPath, 'miguguel-atlas-' + TGUID.NewGuid.ToString.Replace('{', '').Replace('}', '') + '.json');
  LArgumentos := '--check ' + TGit.Comilla(AProyecto) + ' --rules ' + ARegla + IfThen(AUnidad <> '', ' --units ' + AUnidad, '') +
    ' --format json --output ' + TGit.Comilla(LResultado) + ' --index-cache ' + TGit.Comilla(LCache) +
    ' --fail-on never --locale en';
  try
    LCodigo := TProcesoExterno.Ejecutar(AExe, LArgumentos, ExtractFilePath(AProyecto), ATiempoMaximoMs, LSalida, LErrores);
    if LCodigo = TProcesoExterno.TiempoAgotado then
    begin
      Result.Texto := TrF('Atlas no respondió en %d s y se cortó (AtlasTiempoMaxSeg). Pide una unidad concreta con unidad=: ' +
        'el proyecto entero tarda minutos la primera vez.', [ATiempoMaximoMs div 1000]);
      Exit;
    end;
    if LCodigo = TProcesoExterno.NoSeLanzo then
    begin
      Result.Texto := Tr('No se pudo lanzar Atlas.');
      Exit;
    end;
    if not TFile.Exists(LResultado) then
    begin
      if Trim(LErrores) <> '' then
        Result.Texto := TrF('Atlas terminó con código %d sin dejar resultado: %s.',
          [LCodigo, Copy(Trim(LErrores), Max(1, Length(Trim(LErrores)) - 400), 400)])
      else
        Result.Texto := TrF('Atlas terminó con código %d sin dejar resultado.', [LCodigo]);
      Exit;
    end;
    LJson := TFile.ReadAllText(LResultado, TEncoding.UTF8);
  finally
    if TFile.Exists(LResultado) then
      TFile.Delete(LResultado);
  end;
  LTexto := FormatearJson(LJson, AMaxLineas, LTotal);
  Result.Total := LTotal;
  if (LCodigo <> 0) and (LTotal = 0) then
  begin
    if Trim(LErrores) <> '' then
      Result.Texto := TrF('Atlas terminó con código %d: %s.', [LCodigo, Copy(Trim(LErrores), Max(1, Length(Trim(LErrores)) - 400), 400)])
    else
      Result.Texto := TrF('Atlas terminó con código %d.', [LCodigo]);
    Exit;
  end;
  if LTotal = 0 then
  begin
    if AUnidad <> '' then
      Result.Texto := TrF('Sin hallazgos de «%s» en %s.', [ARegla, AUnidad])
    else
      Result.Texto := TrF('Sin hallazgos de «%s».', [ARegla]);
  end
  else
  begin
    if AUnidad <> '' then
      Result.Texto := TrF('%d hallazgo(s) de «%s» en %s:', [LTotal, ARegla, AUnidad])
    else
      Result.Texto := TrF('%d hallazgo(s) de «%s»:', [LTotal, ARegla]);
    Result.Texto := Result.Texto + sLineBreak + LTexto;
    if LTotal > AMaxLineas then
      Result.Texto := Result.Texto + sLineBreak + TrF('… y %d más (se muestran %d): pide una unidad concreta.',
        [LTotal - AMaxLineas, AMaxLineas]);
  end;
  Result.Correcto := True;
end;

end.
