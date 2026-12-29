// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Asistencia;

interface

type
  /// <summary>Datos del riesgo de tocar un identificador, para quien los quiera estructurados.</summary>
  TDatosRiesgo = record
    /// <summary>False si el identificador no está indexado.</summary>
    Conocido: Boolean;
    Nivel: string;
    Motivos: TArray<string>;
    UsosCodigo: Integer;
    UsosTests: Integer;
    Definiciones: Integer;
  end;

  /// <summary>Símbolo de una unidad para el esqueleto de pruebas: tipo, nombre y clase padre (vacía si no tiene).</summary>
  TSimboloEsqueleto = record
    Tipo: string;
    Nombre: string;
    Padre: string;
  end;

  /// <summary>
  /// Análisis pensados para que un modelo entienda el código sin leerlo entero: tendencias de un trabajo, riesgo de
  /// tocar una unidad, cómo partir un módulo, esqueleto de pruebas, cambios pendientes y código reutilizable entre
  /// proyectos. Todos son de solo lectura y devuelven texto acotado y ordenado.
  /// </summary>
  TAsistencia = class sealed
  public const
    MaximoFotos = 20;
    MaximoCruces = 30;
    MaximoGrupos = 15;
    MaximoNombresGrupo = 10;
    MaximoRevisados = 2000;
    MaximoPendientes = 100;
    MaximoReutilizables = 15;
  public
    /// <summary>Cómo cambian archivos, unidades y rutinas entre las fotografías del trabajo.</summary>
    class function Tendencias(const ATrabajo: string): string; static;
    /// <summary>Nivel de riesgo de tocar una unidad o identificador, con los motivos.</summary>
    class function RiesgoCambio(const ANombre: string): string; overload; static;
    /// <summary>Lo mismo, y además deja en ADatos el nivel, los motivos y los recuentos.</summary>
    class function RiesgoCambio(const ANombre: string; out ADatos: TDatosRiesgo): string; overload; static;
    /// <summary>Grupos de unidades que se usan entre sí, y las dependencias que los cruzan.</summary>
    class function Particionar(const ATrabajo: string): string; static;
    /// <summary>Esqueleto de pruebas DUnitX para las rutinas y clases de una unidad indexada.</summary>
    class function EsqueletoTests(const AUnidad: string): string; static;
    /// <summary>Esqueleto de unittest de Python para un módulo: una prueba por cada función pública de nivel superior.</summary>
    class function EsqueletoPython(const AModulo: string; const ASimbolos: TArray<TSimboloEsqueleto>): string; static;
    /// <summary>Archivos del trabajo cuyo contenido en disco ya no coincide con el índice.</summary>
    class function CambiosPendientes(const ATrabajo: string): string; static;
    /// <summary>
    /// Todo lo que conviene comprobar antes de un commit, en una sola respuesta: archivos cambiados desde la última
    /// indexación, hallazgos de comprobar_cambio sobre ellos (errores y avisos) y .pas con acentos mal codificados.
    /// APasa es False si hay algún error o algún .pas mal codificado; los avisos y el índice atrasado no lo impiden.
    /// Solo lee: no ejecuta git, ni compila, ni corre pruebas.
    /// </summary>
    class function PuertaDeCommit(const ATrabajo: string; out APasa: Boolean): string; static;
    /// <summary>Carpetas parecidas entre proyectos distintos: candidatas a una librería común.</summary>
    class function Reutilizable: string; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Nucleo.EstadoDeCambios,
  MiGuguel.Busqueda.Bom,
  MiGuguel.Busqueda.Capas,
  MiGuguel.Busqueda.Dependencias,
  MiGuguel.Busqueda.Grafo,
  MiGuguel.Busqueda.Gemelas,
  MiGuguel.Busqueda.Impacto,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Fotos,
  MiGuguel.Datos.Decisiones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Busqueda.Cambio;

/// <summary>Id del trabajo con ese nombre (sin distinguir mayúsculas). False si no existe.</summary>
function BuscarTrabajo(const ANombre: string; out AId: Integer): Boolean;
var
  LTrabajo: TTrabajo;
begin
  AId := 0;
  Result := False;
  // Listar toma el lock por su cuenta.
  for LTrabajo in TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion) do
    if SameText(LTrabajo.Nombre, Trim(ANombre)) then
    begin
      AId := LTrabajo.Id;
      Exit(True);
    end;
end;

/// <summary>Primera columna de la primera fila, como texto. Toma el lock.</summary>
function Valor(const ASql: string; const AValores: array of Variant): string;
var
  LConsulta: TFDQuery;
begin
  Result := '';
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open(ASql, AValores);
    if not LConsulta.Eof then
      Result := LConsulta.Fields[0].AsString;
    LConsulta.Close;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
  end;
end;

function Signo(AValor: Integer): string;
begin
  if AValor > 0 then
    Result := '+' + IntToStr(AValor)
  else
    Result := IntToStr(AValor);
end;

/// <summary>Un nivel de riesgo más alto, sin pasar de alto.</summary>
function Subir(const ANivel: string): string;
begin
  if ANivel = 'bajo' then
    Result := 'medio'
  else
    Result := 'alto';
end;

class function TAsistencia.Tendencias(const ATrabajo: string): string;
var
  LId: Integer;
  LFotos: TArray<TFoto>;
  LPrimera, LUltima, LFoto: TFoto;
  LTexto: TStringBuilder;
  I: Integer;
begin
  if not BuscarTrabajo(ATrabajo, LId) then
    Exit(TrF('No hay un trabajo llamado «%s».', [ATrabajo]));

  TFabricaConexiones.Bloquear;
  try
    LFotos := TFotos.Historial(TFabricaConexiones.Conexion, LId);
  finally
    TFabricaConexiones.Desbloquear;
  end;
  if Length(LFotos) = 0 then
    Exit(TrF('Todavía no hay fotografías de «%s»: se toman al terminar cada indexación completa.', [ATrabajo]));

  LPrimera := LFotos[0];
  LUltima := LFotos[High(LFotos)];
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('Fotografías de «%s»: %d, de %s a %s.', [ATrabajo, Integer(Length(LFotos)), LPrimera.Fecha,
      LUltima.Fecha]));
    LTexto.AppendLine(TrF('Cambio desde la primera: archivos %s, unidades %s, rutinas %s.',
      [Signo(LUltima.Archivos - LPrimera.Archivos), Signo(LUltima.Unidades - LPrimera.Unidades),
      Signo(LUltima.Rutinas - LPrimera.Rutinas)]));
    LTexto.AppendLine(Tr('Últimas fotografías (fecha · archivos · unidades · rutinas):'));
    for I := Integer(Length(LFotos)) - 1 downto 0 do
    begin
      if Integer(Length(LFotos)) - I > MaximoFotos then
        Break;
      LFoto := LFotos[I];
      LTexto.AppendLine('- ' + LFoto.Fecha + ' · ' + IntToStr(LFoto.Archivos) + ' · ' + IntToStr(LFoto.Unidades) +
        ' · ' + IntToStr(LFoto.Rutinas));
    end;
    Result := LTexto.ToString;
  finally
    LTexto.Free;
  end;
end;

class function TAsistencia.RiesgoCambio(const ANombre: string): string;
var
  LDatos: TDatosRiesgo;
begin
  Result := RiesgoCambio(ANombre, LDatos);
end;

class function TAsistencia.RiesgoCambio(const ANombre: string; out ADatos: TDatosRiesgo): string;
var
  LImpacto: TImpacto;
  LNivel: string;
  LMotivos: TList<string>;
  LUsa, LUsadaPor: TArray<TRelacionUnidad>;
  LMutuas: TArray<string>;
  LResumen: TResumenCapas;
  LInfraccion: TInfraccionCapas;
  LInfraccionesUnidad: Integer;
  LTexto: TStringBuilder;
  LMotivo: string;
begin
  ADatos := Default(TDatosRiesgo);
  LImpacto := TAnalisisImpacto.Calcular(ANombre);
  ADatos.Nivel := LImpacto.Riesgo;
  if LImpacto.Riesgo = 'desconocido' then
    Exit(TrF('Riesgo: desconocido. «%s» no está indexado.', [ANombre]));

  LNivel := LImpacto.Riesgo;
  LMotivos := TList<string>.Create;
  LTexto := TStringBuilder.Create;
  try
    LMotivos.Add(LImpacto.Motivo);

    // Dependencias circulares directas que toca la unidad (solo si el nombre es una unidad).
    LUsa := TDependencias.Usa(ANombre, '');
    LUsadaPor := TDependencias.UsadaPor(ANombre, '');
    LMutuas := TDependencias.Mutuas(LUsa, LUsadaPor);
    if Length(LMutuas) > 0 then
    begin
      LMotivo := string.Join(', ', LMutuas);
      LMotivos.Add(TrF('Dependencia circular directa con %s.', [LMotivo]));
      LNivel := Subir(LNivel);
    end;

    // Infracciones de capas en las que aparece la unidad.
    LResumen := TCapas.Analizar;
    LInfraccionesUnidad := 0;
    for LInfraccion in LResumen.Infracciones do
      if SameText(LInfraccion.UnidadDesde, ANombre) or SameText(LInfraccion.UnidadHacia, ANombre) then
        Inc(LInfraccionesUnidad);
    if LInfraccionesUnidad > 0 then
    begin
      LMotivos.Add(TrF('Aparece en %d infracciones de capas.', [LInfraccionesUnidad]));
      LNivel := Subir(LNivel);
    end;

    // Código que la usa y ningún test.
    if (LImpacto.UsosTests = 0) and (LImpacto.UsosCodigo > 0) then
    begin
      LMotivos.Add(Tr('Ningún archivo de tests la usa: los cambios no tienen red de seguridad.'));
      LNivel := Subir(LNivel);
    end;

    LTexto.AppendLine(TrF('Riesgo: %s.', [LNivel]));
    for LMotivo in LMotivos do
      LTexto.AppendLine('- ' + LMotivo);
    LTexto.AppendLine(TrF('Usos: %d en código, %d en tests. Definiciones: %d.', [LImpacto.UsosCodigo,
      LImpacto.UsosTests, LImpacto.Definiciones]));
    ADatos.Conocido := True;
    ADatos.Nivel := LNivel;
    ADatos.Motivos := LMotivos.ToArray;
    ADatos.UsosCodigo := LImpacto.UsosCodigo;
    ADatos.UsosTests := LImpacto.UsosTests;
    ADatos.Definiciones := LImpacto.Definiciones;
    Result := LTexto.ToString;
  finally
    LTexto.Free;
    LMotivos.Free;
  end;
end;

class function TAsistencia.Particionar(const ATrabajo: string): string;
var
  LGrafo: TGrafoUnidades;
  LGrupos: TArray<TArray<string>>;
  LAristas: TArray<TAristaUnidad>;
  LArista: TAristaUnidad;
  LGrupoDe: TDictionary<string, Integer>;
  LCruces: TList<string>;
  LTexto: TStringBuilder;
  LGrupo: TArray<string>;
  LNombres: string;
  I, LA, LB: Integer;
begin
  LGrafo := TGrafoUnidades.Cargar(ATrabajo);
  LGrupoDe := TDictionary<string, Integer>.Create;
  LCruces := TList<string>.Create;
  LTexto := TStringBuilder.Create;
  try
    LGrupos := LGrafo.Comunidades;
    LAristas := LGrafo.Aristas;
    if Length(LGrupos) = 0 then
      Exit(TrF('No hay grupos de unidades en «%s»: hay pocas dependencias entre ellas.', [ATrabajo]));

    for I := 0 to Integer(High(LGrupos)) do
      for LNombres in LGrupos[I] do
        LGrupoDe.AddOrSetValue(LowerCase(LNombres), I);

    for LArista in LAristas do
      if LGrupoDe.TryGetValue(LowerCase(LArista.Desde), LA) and LGrupoDe.TryGetValue(LowerCase(LArista.Hacia), LB) and
        (LA <> LB) then
        LCruces.Add('- ' + TrF('%s → %s (grupo %d → grupo %d)', [LArista.Desde, LArista.Hacia, LA + 1, LB + 1]));

    LTexto.AppendLine(TrF('Grupos de unidades en «%s» (%d):', [ATrabajo, Integer(Length(LGrupos))]));
    for I := 0 to Integer(High(LGrupos)) do
    begin
      if I >= MaximoGrupos then
        Break;
      LGrupo := LGrupos[I];
      if Integer(Length(LGrupo)) > MaximoNombresGrupo then
        LNombres := string.Join(', ', Copy(LGrupo, 0, MaximoNombresGrupo))
      else
        LNombres := string.Join(', ', LGrupo);
      if Integer(Length(LGrupo)) > MaximoNombresGrupo then
        LNombres := LNombres + ' ' + TrF('y %d más', [Integer(Length(LGrupo)) - MaximoNombresGrupo]);
      LTexto.AppendLine(TrF('- Grupo %d (%d unidades): %s', [I + 1, Integer(Length(LGrupo)), LNombres]));
    end;

    LTexto.AppendLine(TrF('Dependencias que cruzan grupos: %d.', [LCruces.Count]));
    for I := 0 to Integer(LCruces.Count) - 1 do
    begin
      if I >= MaximoCruces then
        Break;
      LTexto.AppendLine(LCruces[I]);
    end;
    if LCruces.Count > MaximoCruces then
      LTexto.AppendLine(TrF('… y %d más.', [LCruces.Count - MaximoCruces]));
    LTexto.AppendLine(Tr('Los grupos son una propuesta: son candidatos a separar, no una decisión. Revísalos ' +
        'antes de mover nada.'));
    Result := LTexto.ToString;
  finally
    LTexto.Free;
    LCruces.Free;
    LGrupoDe.Free;
    LGrafo.Free;
  end;
end;

/// <summary>Símbolos de la unidad (clases y rutinas) con su clase padre. El llamador no tiene el lock.</summary>
function SimbolosDeUnidad(AArchivo: Integer): TArray<TSimboloEsqueleto>;
var
  LConsulta: TFDQuery;
  LLista: TList<TSimboloEsqueleto>;
  LSimbolo: TSimboloEsqueleto;
begin
  LLista := TList<TSimboloEsqueleto>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT tipo, nombre, COALESCE(padre, '''') FROM simbolos WHERE archivo_id = ? ' +
      'AND tipo IN (''clase'', ''procedure'', ''function'') ORDER BY linea_inicio', [AArchivo]);
    while not LConsulta.Eof do
    begin
      LSimbolo.Tipo := LConsulta.Fields[0].AsString;
      LSimbolo.Nombre := LConsulta.Fields[1].AsString;
      LSimbolo.Padre := LConsulta.Fields[2].AsString;
      LLista.Add(LSimbolo);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
    LLista.Free;
  end;
end;

/// <summary>Clase de prueba de un módulo Python: harness2.core.tree → TestHarness2CoreTree.</summary>
function ClasePruebaPython(const AModulo: string): string;
var
  LPartes: TArray<string>;
  LParte: string;
begin
  Result := 'Test';
  LPartes := AModulo.Split(['.']);
  for LParte in LPartes do
    if LParte <> '' then
      Result := Result + UpperCase(Copy(LParte, 1, 1)) + Copy(LParte, 2, MaxInt);
end;

class function TAsistencia.EsqueletoPython(const AModulo: string; const ASimbolos: TArray<TSimboloEsqueleto>): string;
var
  LPublicas: TList<string>;
  LSimbolo: TSimboloEsqueleto;
  LSalida: TStringBuilder;
  I: Integer;
begin
  LPublicas := TList<string>.Create;
  LSalida := TStringBuilder.Create;
  try
    // Solo funciones de nivel superior (sin clase padre) y no privadas («_» al principio).
    for LSimbolo in ASimbolos do
      if ((LSimbolo.Tipo = 'function') or (LSimbolo.Tipo = 'procedure')) and (LSimbolo.Padre = '') and
        not StartsStr('_', LSimbolo.Nombre) then
        LPublicas.Add(LSimbolo.Nombre);

    LSalida.AppendLine(TrF('# Esqueleto para «%s». Los nombres vienen de las rutinas indexadas, no de su ' +
        'comportamiento:', [AModulo]));
    LSalida.AppendLine(Tr('# escribe cada prueba antes de darla por buena.'));
    LSalida.AppendLine('import unittest');
    LSalida.AppendLine('');
    if LPublicas.Count > 0 then
    begin
      LSalida.AppendLine('from ' + AModulo + ' import ' + string.Join(', ', LPublicas.ToArray));
      LSalida.AppendLine('');
    end;
    LSalida.AppendLine('');
    LSalida.AppendLine('class ' + ClasePruebaPython(AModulo) + '(unittest.TestCase):');
    if LPublicas.Count = 0 then
    begin
      LSalida.AppendLine('    def test_modulo_importa(self):');
      LSalida.AppendLine('        self.skipTest("sin funciones públicas indexadas")');
    end
    else
      for I := 0 to Integer(LPublicas.Count) - 1 do
      begin
        // PEP 8: una línea en blanco entre métodos (no antes del primero ni después del último).
        if I > 0 then
          LSalida.AppendLine('');
        LSalida.AppendLine('    def test_' + LPublicas[I] + '(self):');
        LSalida.AppendLine('        self.fail("pendiente")');
      end;
    LSalida.AppendLine('');
    LSalida.AppendLine('');
    LSalida.AppendLine('if __name__ == "__main__":');
    LSalida.AppendLine('    unittest.main()');
    Result := LSalida.ToString;
  finally
    LSalida.Free;
    LPublicas.Free;
  end;
end;

class function TAsistencia.EsqueletoTests(const AUnidad: string): string;
var
  LArchivo: Integer;
  LSimbolos: TArray<TSimboloEsqueleto>;
  LSimbolo: TSimboloEsqueleto;
  LClaves: TList<string>;
  LRutinas: TDictionary<string, TList<string>>;
  LClave, LFixture, LTexto, LRuta: string;
  LSalida: TStringBuilder;
  LLista: TList<string>;
begin
  LArchivo := StrToIntDef(Valor('SELECT s.archivo_id FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
    'WHERE s.tipo = ''unit'' AND s.nombre_minusculas = ? AND ' + CondicionTrabajoVisible('a.trabajo_id') + ' LIMIT 1',
    [LowerCase(Trim(AUnidad))]), 0);
  if LArchivo = 0 then
    Exit(TrF('La unidad «%s» no está indexada.', [AUnidad]));

  LSimbolos := SimbolosDeUnidad(LArchivo);
  // Un módulo Python (.py/.pyw) no es Pascal: su esqueleto es de unittest. El nombre de la unidad es el del índice.
  LRuta := Valor('SELECT ruta FROM archivos WHERE id = ?', [LArchivo]);
  if SameText(ExtractFileExt(LRuta), '.py') or SameText(ExtractFileExt(LRuta), '.pyw') then
    Exit(EsqueletoPython(Valor('SELECT nombre FROM simbolos WHERE archivo_id = ? AND tipo = ''unit'' LIMIT 1',
      [LArchivo]), LSimbolos));

  LClaves := TList<string>.Create;
  LRutinas := TDictionary<string, TList<string>>.Create;
  LSalida := TStringBuilder.Create;
  try
    // Las rutinas se agrupan por su clase; las sueltas van a un fixture de la unidad.
    for LSimbolo in LSimbolos do
    begin
      if LSimbolo.Tipo = 'clase' then
        Continue;
      if LSimbolo.Padre <> '' then
        LClave := LSimbolo.Padre
      else
        LClave := '';
      if not LRutinas.ContainsKey(LClave) then
      begin
        LRutinas.Add(LClave, TList<string>.Create);
        LClaves.Add(LClave);
      end;
      // La declaración (interface o clase) y la definición (implementation) son la misma rutina: una prueba, no dos.
      if not LRutinas[LClave].Contains(LSimbolo.Nombre) then
        LRutinas[LClave].Add(LSimbolo.Nombre);
    end;
    if LClaves.Count = 0 then
      Exit(TrF('La unidad «%s» no tiene rutinas indexadas.', [AUnidad]));

    LSalida.AppendLine(TrF('// Esqueleto para «%s». Los nombres vienen de las rutinas indexadas, no de su ' +
        'comportamiento:', [AUnidad]));
    LSalida.AppendLine(Tr('// escribe cada prueba antes de darla por buena. Añade DUnitX.TestFramework a la ' +
        'cláusula uses.'));
    for LClave in LClaves do
    begin
      if LClave = '' then
        LFixture := 'TTests' + StringReplace(AUnidad, '.', '', [rfReplaceAll])
      else if (Length(LClave) > 1) and (LClave[1] = 'T') then
        LFixture := 'TTests' + Copy(LClave, 2, MaxInt)
      else
        LFixture := 'TTests' + LClave;

      LSalida.AppendLine('');
      LSalida.AppendLine('[TestFixture]');
      LSalida.AppendLine(LFixture + ' = class');
      LSalida.AppendLine('public');
      LLista := LRutinas[LClave];
      for LTexto in LLista do
        LSalida.AppendLine('  [Test] procedure Test_' + LTexto + ';');
      LSalida.AppendLine('end;');
    end;

    Result := LSalida.ToString;
  finally
    for LClave in LClaves do
      LRutinas[LClave].Free;
    LRutinas.Free;
    LClaves.Free;
    LSalida.Free;
  end;
end;

class function TAsistencia.CambiosPendientes(const ATrabajo: string): string;
var
  LId: Integer;
  LRutas: TArray<string>;
  LIds: TArray<Integer>;
  LFrescura: TFrescura;
  LRuta: string;
  LLineas: TList<string>;
  LTexto: TStringBuilder;
  I, LRevisados: Integer;
  LConsulta: TFDQuery;
  LLista: TList<string>;
  LUnidad: string;
begin
  if not BuscarTrabajo(ATrabajo, LId) then
    Exit(TrF('No hay un trabajo llamado «%s».', [ATrabajo]));

  // Los archivos se leen de la base con el lock; la comprobación de cada uno lee el disco y toma el lock por su cuenta.
  LLista := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT ruta FROM archivos WHERE trabajo_id = ? ORDER BY ruta_minusculas LIMIT ' +
      IntToStr(MaximoRevisados), [LId]);
    while not LConsulta.Eof do
    begin
      LLista.Add(LConsulta.Fields[0].AsString);
      LConsulta.Next;
    end;
    LConsulta.Close;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
  end;
  LRutas := LLista.ToArray;
  LLista.Free;

  LLineas := TList<string>.Create;
  LTexto := TStringBuilder.Create;
  try
    LRevisados := 0;
    for LRuta in LRutas do
    begin
      Inc(LRevisados);
      LFrescura := TComprobacionCambio.Frescura(LRuta);
      if not (LFrescura.Indexado and LFrescura.Cambiado) then
        Continue;
      LUnidad := Valor('SELECT nombre FROM simbolos WHERE archivo_id = ? AND tipo = ''unit'' LIMIT 1',
        [LFrescura.ArchivoId]);
      if LFrescura.Existe then
        LLineas.Add('- ' + LRuta + IfThen(LUnidad <> '', ' ' + TrF('(unidad %s)', [LUnidad]), ''))
      else
        LLineas.Add('- ' + TrF('%s (ya no existe en disco)', [LRuta]));
    end;
    SetLength(LIds, 0);

    LTexto.AppendLine(TrF('Archivos que cambiaron desde la última indexación de «%s»: %d (de %d revisados).',
      [ATrabajo, LLineas.Count, LRevisados]));
    for I := 0 to Integer(LLineas.Count) - 1 do
    begin
      if I >= MaximoPendientes then
        Break;
      LTexto.AppendLine(LLineas[I]);
    end;
    if LLineas.Count > MaximoPendientes then
      LTexto.AppendLine(TrF('… y %d más.', [LLineas.Count - MaximoPendientes]));
    LTexto.AppendLine(Tr('Se compara el contenido con el índice; no se ejecuta git. Reindexa el trabajo para ' +
        'actualizarlo.'));
    Result := LTexto.ToString;
  finally
    LTexto.Free;
    LLineas.Free;
  end;
end;

/// <summary>Rutas de los archivos del trabajo en el índice (hasta MaximoRevisados), leídas de la base con el lock.</summary>
function RutasIndexadas(ATrabajoId: Integer): TArray<string>;
var
  LConsulta: TFDQuery;
  LLista: TList<string>;
begin
  LLista := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT ruta FROM archivos WHERE trabajo_id = ? ORDER BY ruta_minusculas LIMIT ' +
      IntToStr(TAsistencia.MaximoRevisados), [ATrabajoId]);
    while not LConsulta.Eof do
    begin
      LLista.Add(LConsulta.Fields[0].AsString);
      LConsulta.Next;
    end;
    LConsulta.Close;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
  end;
  Result := LLista.ToArray;
  LLista.Free;
end;

class function TAsistencia.PuertaDeCommit(const ATrabajo: string; out APasa: Boolean): string;
const
  MaximoPorSeccion = 15;
var
  LId, LCambiados, LErrores, LAvisos: Integer;
  LRuta: string;
  LFrescura: TFrescura;
  LHallazgos: TArray<THallazgoCambio>;
  LHallazgo: THallazgoCambio;
  LBom: TArray<TEstadoBom>;
  LEstado: TEstadoBom;
  LTexto, LDetalle: TStringBuilder;
  LDetallados: Integer;
  LDecisiones: TArray<TDecision>;
  LRaiz, LRelativa, LAbsoluta: string;
  LArbol: TArbolGit;
  LRevisar: TDictionary<string, string>;
  LOrden: TList<string>;
  LSinIndexar: Integer;
  LLinea: string;
begin
  APasa := False;
  if not BuscarTrabajo(ATrabajo, LId) then
    Exit(TrF('No hay un trabajo llamado «%s».', [ATrabajo]));
  LRaiz := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, LId).RutaRaiz;
  LCambiados := 0;
  LErrores := 0;
  LAvisos := 0;
  LDetallados := 0;
  LSinIndexar := 0;
  LDetalle := TStringBuilder.Create;
  LTexto := TStringBuilder.Create;
  LRevisar := TDictionary<string, string>.Create;
  LOrden := TList<string>.Create;
  try
    // Qué se revisa: lo que cambió desde la última indexación y, si la raíz es un repositorio git, lo que entraría en
    // el commit. Antes solo lo primero: con el índice al día, la puerta daba PASA sin mirar los archivos sin commit.
    for LRuta in RutasIndexadas(LId) do
    begin
      LFrescura := TComprobacionCambio.Frescura(LRuta);
      if not (LFrescura.Indexado and LFrescura.Cambiado) then
        Continue;
      Inc(LCambiados);
      if LFrescura.Existe and not LRevisar.ContainsKey(LRuta.ToLower) then
      begin
        LRevisar.Add(LRuta.ToLower, LRuta);
        LOrden.Add(LRuta.ToLower);
      end;
    end;
    LArbol := TEstadoDeCambios.ArbolGit(LRaiz, 0);
    for LRelativa in LArbol.Primeros do
    begin
      LAbsoluta := TPath.Combine(LRaiz, LRelativa);
      if not MatchText(ExtractFileExt(LAbsoluta), ['.pas', '.dpr', '.dpk', '.inc']) or not TFile.Exists(LAbsoluta) or
        LRevisar.ContainsKey(LAbsoluta.ToLower) then
        Continue;
      if not TComprobacionCambio.Frescura(LAbsoluta).Indexado then
      begin
        // Nuevo y sin indexar: las comprobaciones necesitan el índice.
        Inc(LSinIndexar);
        Continue;
      end;
      LRevisar.Add(LAbsoluta.ToLower, LAbsoluta);
      LOrden.Add(LAbsoluta.ToLower);
    end;
    for LRuta in LOrden do
    begin
      LHallazgos := TComprobacionCambio.Comprobar(LRevisar[LRuta], LFrescura);
      for LHallazgo in LHallazgos do
      begin
        if LHallazgo.Severidad = 'error' then
          Inc(LErrores)
        else
          Inc(LAvisos);
        if LDetallados < MaximoPorSeccion then
        begin
          Inc(LDetallados);
          LDetalle.AppendLine('- [' + LHallazgo.Severidad + ' ' + LHallazgo.Codigo + '] ' + LRevisar[LRuta] +
            IfThen(LHallazgo.Linea > 0, ':' + IntToStr(LHallazgo.Linea), '') + ' · ' + LHallazgo.Detalle);
        end;
      end;
    end;
    LBom := TBomArchivos.Revisar(TBomArchivos.DelTrabajo(LId));
    APasa := (LErrores = 0) and (Length(LBom) = 0);

    LTexto.AppendLine(TrF('%s · puerta de commit de «%s»', [IfThen(APasa, 'PASA', 'NO PASA'), ATrabajo]));
    LTexto.AppendLine;
    if LArbol.Valido then
    begin
      LLinea := TrF('1. Archivos con cambios sin commit según git: %d', [LArbol.Total]);
      if LSinIndexar > 0 then
        LLinea := LLinea + ' ' + TrF('(%d .pas sin indexar todavía: no se han podido revisar, reindexa)', [LSinIndexar]);
      LLinea := LLinea + '. ' + TrF('Cambiados desde la última indexación: %d', [LCambiados]);
    end
    else
      LLinea := TrF('1. Sin repositorio git en la raíz del trabajo: solo se mira lo cambiado desde la última ' +
        'indexación, %d archivo(s)', [LCambiados]);
    if LCambiados > 0 then
      LLinea := LLinea + ' ' + Tr('(las relaciones de uso y el riesgo siguen el índice, reindexa para afinarlas)');
    LTexto.AppendLine(LLinea + '.');
    LTexto.AppendLine(TrF('2. Hallazgos en los %d archivo(s) revisados: %d error(es), %d aviso(s).', [LOrden.Count,
      LErrores, LAvisos]));
    if LDetalle.Length > 0 then
      LTexto.Append(LDetalle.ToString);
    if LErrores + LAvisos > LDetallados then
      LTexto.AppendLine(TrF('… y %d más (usa comprobar_cambio por archivo).', [LErrores + LAvisos - LDetallados]));
    LTexto.AppendLine(TrF('3. .pas con acentos que Delphi no lee bien: %d.', [Length(LBom)]));
    for LEstado in LBom do
    begin
      LTexto.AppendLine('- ' + LEstado.Ruta + ' · ' + LEstado.Estado);
      if LTexto.Length > 6000 then
        Break;
    end;
    LDecisiones := TDecisiones.DeRaiz(LRaiz, 1);
    if (Length(LDecisiones) > 0) and (Copy(LDecisiones[0].Creada, 1, 10) = FormatDateTime('yyyy-mm-dd', Now)) then
      LTexto.AppendLine(Tr('4. Decisiones: ya hay una registrada hoy en este trabajo.'))
    else
      LTexto.AppendLine(Tr('4. Decisiones: ninguna registrada hoy en este trabajo. Si el cambio tiene un porqué ' +
          'que no se ve en el código, guárdalo con registrar_decision.'));
    LTexto.AppendLine;
    LTexto.AppendLine(Tr('No se ha compilado ni corrido ninguna prueba: esta puerta solo mira el código y el ' +
        'índice. Compila y prueba antes de hacer commit.'));
    Result := LTexto.ToString;
  finally
    LOrden.Free;
    LRevisar.Free;
    LTexto.Free;
    LDetalle.Free;
  end;
end;

class function TAsistencia.Reutilizable: string;
var
  LCriterios: TCriteriosGemelas;
  LPares: TArray<TPareja>;
  LPareja: TPareja;
  LTotal: Integer;
  LTruncado: Boolean;
  LCuenta: Integer;
  LTexto: TStringBuilder;
begin
  LCriterios := Default(TCriteriosGemelas);
  LCriterios.Parecido := True;
  LCriterios.UmbralParecido := 80;
  LCriterios.MinimoPorcentaje := 30;
  LPares := TGemelas.Buscar(LCriterios, 500, LTotal, LTruncado);

  LTexto := TStringBuilder.Create;
  try
    LCuenta := 0;
    for LPareja in LPares do
      // Solo parejas entre proyectos distintos: dentro de uno ya se ve la duplicación.
      if (LPareja.TrabajoA <> LPareja.TrabajoB) and (not LPareja.PocaEvidencia) then
        Inc(LCuenta);
    if LCuenta = 0 then
      Exit(Tr('No hay carpetas parecidas entre proyectos distintos.'));

    LTexto.AppendLine(TrF('Carpetas parecidas entre proyectos distintos: %d.', [LCuenta]));
    LCuenta := 0;
    for LPareja in LPares do
    begin
      if (LPareja.TrabajoA = LPareja.TrabajoB) or LPareja.PocaEvidencia then
        Continue;
      if LCuenta >= MaximoReutilizables then
        Break;
      LTexto.AppendLine('- ' + TrF('%d%% · %s ↔ %s (trabajos «%s» y «%s», %d archivos en común, similitud media %d%%)',
        [LPareja.Porcentaje, LPareja.RutaA, LPareja.RutaB, LPareja.TrabajoA, LPareja.TrabajoB, LPareja.ArchivosComunes,
        LPareja.SimilitudMedia]));
      Inc(LCuenta);
    end;
    LTexto.AppendLine(Tr('Un parecido alto entre proyectos es candidato a una librería común. Revísalo antes de ' +
        'extraer nada.'));
    Result := LTexto.ToString;
  finally
    LTexto.Free;
  end;
end;

end.
