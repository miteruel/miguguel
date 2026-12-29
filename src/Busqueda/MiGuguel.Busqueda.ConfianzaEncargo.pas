// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.ConfianzaEncargo;

interface

uses
  MiGuguel.Datos.Encargos;

type
  /// <summary>spBien: se vio y respalda el trabajo. spDuda: falta por saber o conviene mirarlo. spMal: lo que se vio lo desmiente.</summary>
  TSentidoPunto = (spBien, spDuda, spMal);

  TPuntoConfianza = record
    Sentido: TSentidoPunto;
    Texto: string;
  end;

  /// <summary>ncNada: no hay nada que comprobar (sigue abierto, o no cambió código ni afirma nada).</summary>
  TNivelConfianza = (ncNada, ncCuadra, ncFalta, ncMirar);

  TConfianza = record
    Nivel: TNivelConfianza;
    Puntos: TArray<TPuntoConfianza>;
  end;

  /// <summary>
  /// «¿Me lo creo?»: junta lo que se vio de un encargo terminado para saber cuánto respalda lo hecho. No juzga el código ni dice
  /// que esté bien: solo si hay con qué creerlo. Ante la duda, dice que falta saberlo; no acusa.
  /// </summary>
  TConfianzaEncargo = class sealed
  public const
    MaxNombres = 3;
  public
    class function De(const AEncargo: TEncargo): TConfianza; static;
    /// <summary>Lo que quizá no se esperaba: pruebas nuevas que no se cuentan, archivos borrados, varios trabajos, ajustes de los agentes.</summary>
    class function Sorpresas(const AEncargo: TEncargo): TArray<TPuntoConfianza>; static;
    /// <summary>Cuántas pruebas dice la salida que se ejecutaron (DUnitX o pytest), sumando sus resúmenes; 0 si no lo dice.</summary>
    class function PruebasContadas(const ASalida: string): Integer; static;
    class function Frase(ANivel: TNivelConfianza): string; static;
  end;

implementation

uses
  System.RegularExpressions,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Datos.Bitacora,
  MiGuguel.Busqueda.Atencion,
  MiGuguel.Busqueda.Contraste;

const
  ReArchivoDePruebas = '[\\/](tests?|pruebas)[\\/]|[._-]tests?[._-]|test_[^\\/]*$|_test\.';
  ReHablaDeBorrar = 'borr|elimin|quit|sobr|limpi|muev|mover|renombr|archiv|delet|remov|renam|move|clean';
  ReAjustesAgente = '[\\/]\.(claude|codex)[\\/].*\.(json|toml)$|[\\/]\.mcp\.json$';

procedure Anotar(var APuntos: TArray<TPuntoConfianza>; ASentido: TSentidoPunto; const ATexto: string);
var
  LPunto: TPuntoConfianza;
begin
  LPunto.Sentido := ASentido;
  LPunto.Texto := ATexto;
  APuntos := APuntos + [LPunto];
end;

/// <summary>«a.pas, b.pas y 3 más».</summary>
function EnLinea(const ANombres: TArray<string>): string;
begin
  Result := string.Join(', ', Copy(ANombres, 0, TConfianzaEncargo.MaxNombres));
  if Length(ANombres) > TConfianzaEncargo.MaxNombres then
    Result := Result + ' ' + TrF('y %d más', [Integer(Length(ANombres)) - TConfianzaEncargo.MaxNombres]);
end;

class function TConfianzaEncargo.PruebasContadas(const ASalida: string): Integer;
var
  LCoincidencia: TMatch;
begin
  Result := 0;
  for LCoincidencia in TRegEx.Matches(ASalida, '^\s*Tests Found\s*:\s*(\d{1,7})\b|\b(\d{1,7}) passed\b', [roIgnoreCase, roMultiLine]) do
    Inc(Result, StrToIntDef(LCoincidencia.Groups[LCoincidencia.Groups.Count - 1].Value, 0));
end;

/// <summary>Las últimas pruebas que pasaron en ese tramo y dijeron cuántas eran. 0 si ninguna.</summary>
function UltimaCuenta(const ASesion, ADesde, AHasta: string; var ATrabajo: string): Integer;
var
  LFiltro: TFiltroBitacora;
  LAccion: TAccionAgente;
begin
  Result := 0;
  LFiltro := Default(TFiltroBitacora);
  LFiltro.Sesion := ASesion;
  LFiltro.Trabajo := ATrabajo;
  LFiltro.Tipo := 'prueba';
  LFiltro.Resultado := 'ok';
  LFiltro.Origen := TBitacora.Observado;
  LFiltro.Desde := ADesde;
  LFiltro.Hasta := AHasta;
  LFiltro.Limite := 20;
  for LAccion in TBitacora.Listar(LFiltro) do
  begin
    Result := TConfianzaEncargo.PruebasContadas(LAccion.Detalle);
    if Result > 0 then
    begin
      ATrabajo := LAccion.Trabajo;
      Exit;
    end;
  end;
end;

/// <summary>Si creó archivos de pruebas, compara cuántas se ejecutaron con las de antes. Con menos calla: pudo lanzar solo unas.</summary>
procedure MirarPruebasNuevas(const AEncargo: TEncargo; const ANuevas: TArray<string>; var APuntos: TArray<TPuntoConfianza>);
var
  LTrabajo: string;
  LAhora, LAntes: Integer;
begin
  if Length(ANuevas) = 0 then
    Exit;
  LTrabajo := '';
  LAhora := UltimaCuenta(AEncargo.Sesion, AEncargo.Inicio, AEncargo.Fin, LTrabajo);
  if (LAhora = 0) or (LTrabajo = '') then
    Exit;
  LAntes := UltimaCuenta('', '', AEncargo.Inicio, LTrabajo);
  if LAntes = 0 then
    Exit;
  if LAhora = LAntes then
    Anotar(APuntos, spDuda, TrF('Creó pruebas (%s), pero se ejecutaron las mismas que antes: %d. Puede que las nuevas no se estén ' +
      'ejecutando.', [EnLinea(ANuevas), LAhora]))
  else if LAhora > LAntes then
    Anotar(APuntos, spBien, TrF('Se ejecutaron más pruebas que antes: de %d a %d.', [LAntes, LAhora]));
end;

class function TConfianzaEncargo.Sorpresas(const AEncargo: TEncargo): TArray<TPuntoConfianza>;
var
  LArchivos: TArray<TArchivoEncargo>;
  LArchivo, LOtro: TArchivoEncargo;
  LNombre: string;
  LPruebas, LBorrados, LAjustes, LTrabajos: TArray<string>;
  LMovido: Boolean;
begin
  Result := [];
  if AEncargo.Fin = '' then
    Exit;
  LPruebas := [];
  LBorrados := [];
  LAjustes := [];
  LTrabajos := [];
  LArchivos := TEncargos.Archivos(AEncargo.Id);
  for LArchivo in LArchivos do
  begin
    if LArchivo.Cambio = 'confirmado' then
      Continue;
    LNombre := ExtractFileName(LArchivo.Ruta.Replace('/', '\'));
    if (LArchivo.Trabajo <> '') and not MatchText(LArchivo.Trabajo, LTrabajos) and
      not ContainsText(AEncargo.Peticion, LArchivo.Trabajo) then
      LTrabajos := LTrabajos + [LArchivo.Trabajo];
    if TRegEx.IsMatch(LArchivo.Ruta, ReAjustesAgente, [roIgnoreCase]) then
      LAjustes := LAjustes + [LNombre];
    if (LArchivo.Cambio = 'nuevo') and TAtencion.EsCodigo(LArchivo.Ruta) and
      TRegEx.IsMatch(LArchivo.Ruta, ReArchivoDePruebas, [roIgnoreCase]) then
      LPruebas := LPruebas + [LNombre]
    else if LArchivo.Cambio = 'borrado' then
    begin
      // Uno que aparece en otra carpeta con el mismo nombre se ha movido.
      LMovido := False;
      for LOtro in LArchivos do
        LMovido := LMovido or (LOtro.Cambio = 'nuevo') and SameText(ExtractFileName(LOtro.Ruta.Replace('/', '\')), LNombre);
      if not LMovido then
        LBorrados := LBorrados + [LNombre];
    end;
  end;
  MirarPruebasNuevas(AEncargo, LPruebas, Result);
  if (Length(LBorrados) > 0) and not TRegEx.IsMatch(AEncargo.Peticion, ReHablaDeBorrar, [roIgnoreCase]) then
    Anotar(Result, spDuda, TrF('Se borraron archivos y la petición no lo nombra: %s.', [EnLinea(LBorrados)]));
  if Length(LAjustes) > 0 then
    Anotar(Result, spDuda, TrF('Cambiaron los ajustes de los agentes: %s.', [EnLinea(LAjustes)]));
  if Length(LTrabajos) > 1 then
    Anotar(Result, spDuda, TrF('Cambiaron archivos de varios trabajos que la petición no nombra: %s.', [EnLinea(LTrabajos)]));
end;

function CambioCodigo(const AEncargo: TEncargo): Boolean;
var
  LArchivo: TArchivoEncargo;
begin
  for LArchivo in TEncargos.Archivos(AEncargo.Id) do
    if (LArchivo.Cambio <> 'confirmado') and TAtencion.EsCodigo(LArchivo.Ruta) then
      Exit(True);
  Result := False;
end;

/// <summary>Las pruebas y, si no se vieron pasar, la compilación. En AVistas, de lo que ya se ha hablado.</summary>
procedure MirarCodigo(const AEncargo: TEncargo; var APuntos: TArray<TPuntoConfianza>; var AVistas: TClasesDicho);
var
  LUno: TContrasteDicho;
begin
  LUno := TContrasteEncargo.Ver(AEncargo, cdPruebas);
  Include(AVistas, cdPruebas);
  case LUno.Veredicto of
    vdVisto:
      Anotar(APuntos, spBien, TrF('Las pruebas pasaron después de la última edición de código que se vio (%s).', [LUno.Accion.Fecha]));
    vdAntesDeCambiar:
      Anotar(APuntos, spMal, TrF('Cambió código después de las últimas pruebas que pasaron (%s).', [LUno.Accion.Fecha]));
    vdFallo:
      Anotar(APuntos, spMal, TrF('Las últimas pruebas que se vieron no acabaron bien (%s).', [LUno.Accion.Fecha]));
    vdSinSaber:
      Anotar(APuntos, spDuda, TrF('Se lanzaron pruebas (%s), pero no se vio cómo acabaron.', [LUno.Accion.Fecha]));
    vdSinVer:
      Anotar(APuntos, spDuda, Tr('Cambió código y no se vio ninguna prueba.'));
  else
    Anotar(APuntos, spDuda, Tr('Cambió código, pero de esta sesión no llegan acciones: no se sabe si lo probó.'));
  end;
  if LUno.Veredicto in [vdVisto, vdSinObservar] then
    Exit;
  LUno := TContrasteEncargo.Ver(AEncargo, cdCompila);
  if not (LUno.Veredicto in [vdVisto, vdFallo]) then
    Exit;
  Include(AVistas, cdCompila);
  if LUno.Veredicto = vdVisto then
    Anotar(APuntos, spBien, TrF('Se vio compilar bien después de la última edición de código (%s).', [LUno.Accion.Fecha]))
  else
    Anotar(APuntos, spMal, TrF('La última compilación que se vio falló (%s).', [LUno.Accion.Fecha]));
end;

class function TConfianzaEncargo.De(const AEncargo: TEncargo): TConfianza;
var
  LVistas: TClasesDicho;
  LDicho: TContrasteDicho;
  LPunto: TPuntoConfianza;
  LSentido: TSentidoPunto;
begin
  Result.Nivel := ncNada;
  Result.Puntos := [];
  if AEncargo.Fin = '' then
    Exit;
  LVistas := [];
  if CambioCodigo(AEncargo) then
    MirarCodigo(AEncargo, Result.Puntos, LVistas);
  for LDicho in TContrasteEncargo.DeEncargo(AEncargo) do
    if LDicho.Avisa and not (LDicho.Dicho.Clase in LVistas) then
    begin
      LSentido := spMal;
      if LDicho.Veredicto = vdSinVer then
        LSentido := spDuda;
      Anotar(Result.Puntos, LSentido, TrF('Dijo «%s».', [TContrasteEncargo.Nombre(LDicho.Dicho.Clase)]) + ' ' +
        TContrasteEncargo.Explicar(LDicho));
    end;
  Result.Puntos := Result.Puntos + Sorpresas(AEncargo);
  for LPunto in Result.Puntos do
    // Manda el peor: spBien, spDuda y spMal van en el mismo orden que ncCuadra, ncFalta y ncMirar.
    if TNivelConfianza(Ord(LPunto.Sentido) + 1) > Result.Nivel then
      Result.Nivel := TNivelConfianza(Ord(LPunto.Sentido) + 1);
end;

class function TConfianzaEncargo.Frase(ANivel: TNivelConfianza): string;
begin
  case ANivel of
    ncCuadra: Result := Tr('Lo que se puede comprobar cuadra.');
    ncFalta: Result := Tr('Queda algo sin comprobar.');
    ncMirar: Result := Tr('Míralo antes de darlo por bueno.');
  else
    Result := '';
  end;
end;

end.
