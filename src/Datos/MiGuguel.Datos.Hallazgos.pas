// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Hallazgos;

// Índice de hallazgos por unidad: lo que los detectores (estáticos y de IA) han visto en cada unidad, con su gravedad,
// su confianza, la cita literal del código, el hash del archivo en que se vio y un estado de triaje (pendiente, confirmado,
// falso positivo, arreglado) que sobrevive a los reanálisis. Un hallazgo se identifica por su huella (familia, tipo, ruta y
// cita, sin la línea): si el código se mueve, sigue siendo el mismo; si se arregla y ya no se detecta, deja de estar vigente.
// Son pistas para revisar, no veredictos.

interface

uses
  System.SysUtils;

type
  /// <summary>Lo que un detector ha visto en una línea. Lo demás (huella, estado, fechas) lo pone el índice.</summary>
  THallazgoNuevo = record
    /// <summary>Quién lo vio: «estatico:excepcion_vacia», «ia:llama3.2»...</summary>
    Fuente: string;
    /// <summary>Categoría corta en minúsculas con guion bajo: aridad, excepcion_vacia...</summary>
    Tipo: string;
    /// <summary>info, aviso o grave.</summary>
    Severidad: string;
    /// <summary>baja, media o alta: cuánto se fía el detector de sí mismo.</summary>
    Confianza: string;
    Linea: Integer;
    Texto: string;
    /// <summary>La línea de código a la que se refiere, tal como está en el archivo.</summary>
    Cita: string;
  end;

  THallazgoRegistro = record
    Id: Integer;
    TrabajoId: Integer;
    Ruta: string;
    Unidad: string;
    Familia: string;
    Fuente: string;
    Tipo: string;
    Severidad: string;
    Confianza: string;
    Linea: Integer;
    Texto: string;
    Cita: string;
    HashArchivo: string;
    Estado: string;
    /// <summary>False si el archivo se reanalizó y esto ya no se detecta.</summary>
    Vigente: Boolean;
    Huella: string;
    Nota: string;
    Detectado: string;
    Actualizado: string;
    /// <summary>Tipo de la tipología de MiGuguel que le puso un modelo de decisión. Vacío: sin clasificar.</summary>
    Categoria: string;
    /// <summary>Confianza del modelo de decisión en la categoría, de 0 a 1.</summary>
    CategoriaConfianza: Double;
    CategoriaModelo: string;
  end;

  /// <summary>Cuántos hallazgos vigentes hay de una categoría, y cuántos con confianza baja.</summary>
  TCuentaCategoria = record
    Categoria: string;
    Cuenta: Integer;
    Dudosos: Integer;
  end;

  /// <summary>Cuántos hallazgos tiene una unidad, por estado.</summary>
  TResumenUnidadHallazgos = record
    Unidad: string;
    Ruta: string;
    Pendientes: Integer;
    Confirmados: Integer;
    Graves: Integer;
    FalsosPositivos: Integer;
    Arreglados: Integer;
    SinDetectar: Integer;
  end;

  /// <summary>Lo que se ha analizado de un trabajo con una familia de detectores, aunque no haya salido nada.</summary>
  TResumenAnalisis = record
    /// <summary>Unidades analizadas (con o sin hallazgos).</summary>
    Unidades: Integer;
    /// <summary>De ellas, las que se omitieron (demasiado grandes o ilegibles).</summary>
    Omitidas: Integer;
    /// <summary>Fecha del análisis más reciente; vacío si nunca se ha analizado.</summary>
    Ultima: string;
    /// <summary>Modelo con que se hizo el análisis más reciente.</summary>
    Modelo: string;
  end;

  TFiltroHallazgos = record
    TrabajoId: Integer;
    /// <summary>Nombre de la unidad (sin distinguir mayúsculas). Vacío: todas.</summary>
    Unidad: string;
    Severidad: string;
    /// <summary>Estado exacto. Vacío: pendientes y confirmados (lo que hay que mirar).</summary>
    Estado: string;
    /// <summary>Familia: estatico, ia o la de un SARIF importado («sarif:atlas»). Vacío: todas.</summary>
    Familia: string;
    /// <summary>True: solo los que se siguen detectando.</summary>
    SoloVigentes: Boolean;
    /// <summary>Categoría exacta, o «sin_clasificar» para los que no tienen. Vacío: todas.</summary>
    Categoria: string;
    Limite: Integer;
    /// <summary>Filas que se saltan antes de devolver las de la página (paginación).</summary>
    Desde: Integer;
  end;

  THallazgos = class sealed
  public const
    EstadoPendiente = 'pendiente';
    EstadoConfirmado = 'confirmado';
    EstadoFalsoPositivo = 'falso_positivo';
    EstadoArreglado = 'arreglado';
    /// <summary>Nota de los hallazgos que el propio tipo marcó como falso positivo (para poder deshacerlo).</summary>
    NotaTipoDescartado = 'tipo descartado';
    FamiliaEstatico = 'estatico';
    FamiliaIa = 'ia';
    /// <summary>Las familias de los SARIF importados son este prefijo y el nombre de la herramienta: «sarif:atlas».</summary>
    PrefijoFamiliaSarif = 'sarif:';
    SeveridadInfo = 'info';
    SeveridadAviso = 'aviso';
    SeveridadGrave = 'grave';
    MaxCita = 300;
    MaxTexto = 400;
    MaxNota = 500;
    MaxListado = 500;
    /// <summary>Valor del filtro de categoría que pide los hallazgos aún sin clasificar.</summary>
    SinClasificar = 'sin_clasificar';
  public
    /// <summary>Nombre de la unidad de un archivo: su nombre sin extensión.</summary>
    class function UnidadDe(const ARuta: string): string; static;
    /// <summary>
    /// True si es una familia que se puede pedir en un filtro: estatico, ia o «sarif:» seguido de 1 a 40 minúsculas,
    /// cifras, puntos, guiones o guiones bajos.
    /// </summary>
    class function FamiliaValida(const AFamilia: string): Boolean; static;
    /// <summary>Familias que tienen hallazgos en el trabajo, por orden.</summary>
    class function FamiliasDelTrabajo(ATrabajoId: Integer): TArray<string>; static;
    /// <summary>
    /// Huella estable de un hallazgo: no depende de la línea ni de espacios ni de mayúsculas de la cita. AOcurrencia
    /// distingue dos hallazgos iguales en el mismo archivo (la segunda vez que sale el mismo tipo con la misma cita).
    /// </summary>
    class function Huella(const AFamilia, ATipo, ARuta, ACita: string; AOcurrencia: Integer): string; static;
    /// <summary>
    /// Guarda el resultado de analizar un archivo con una familia de detectores: añade los hallazgos nuevos, actualiza los
    /// que ya existían (conservando su estado de triaje) y deja como no vigentes los de esa familia que ya no salen.
    /// Anota también el hash con que se analizó. AResultado vacío es «analizado»; si no, el motivo de que se omitiera.
    /// </summary>
    class procedure GuardarAnalisis(ATrabajoId: Integer; const ARuta, AFamilia, AHashArchivo, AModelo, AResultado: string;
      const AHallazgos: TArray<THallazgoNuevo>); static;
    /// <summary>Hash y modelo con que se analizó por última vez un archivo con esa familia. False si nunca.</summary>
    class function UltimoAnalisis(ATrabajoId: Integer; const ARuta, AFamilia: string; out AHash, AModelo: string): Boolean; static;
    /// <summary>
    /// True si el archivo se analizó de verdad con ese hash: un análisis que se omitió (demasiado grande, ilegible) no cuenta,
    /// para que se reintente cuando cambie el tope o el modo de analizar.
    /// </summary>
    class function AnalizadoCon(ATrabajoId: Integer; const ARuta, AFamilia, AHash: string): Boolean; static;
    /// <summary>
    /// Olvida qué archivos se analizaron con esa familia en el trabajo (no borra los hallazgos ni su triaje): el siguiente análisis
    /// los revisa todos otra vez. Devuelve cuántos registros olvidó.
    /// </summary>
    class function OlvidarAnalisis(ATrabajoId: Integer; const AFamilia: string): Integer; static;
    /// <summary>Cuántas unidades se han analizado con esa familia, cuántas se omitieron y cuándo fue lo último.</summary>
    class function ResumenAnalisis(ATrabajoId: Integer; const AFamilia: string): TResumenAnalisis; static;
    /// <summary>Deja como no vigentes los hallazgos de archivos que ya no están en el índice del trabajo.</summary>
    class function CerrarDeArchivosQueFaltan(ATrabajoId: Integer): Integer; static;
    class function Listar(const AFiltro: TFiltroHallazgos): TArray<THallazgoRegistro>; static;
    /// <summary>Una fila por unidad que tenga hallazgos, de la que más tiene por mirar a la que menos.</summary>
    class function ResumenPorUnidad(ATrabajoId: Integer): TArray<TResumenUnidadHallazgos>; static;
    class function Obtener(AId: Integer; out ARegistro: THallazgoRegistro): Boolean; static;
    /// <summary>Cambia el estado de triaje y deja una nota. False con el motivo si el estado no es válido o no existe.</summary>
    class function Marcar(AId: Integer; const AEstado, ANota: string; out AError: string): Boolean; static;
    class function EstadoValido(const AEstado: string): Boolean; static;
    /// <summary>Tipos descartados como falso positivo, en minúsculas y por orden.</summary>
    class function TiposDescartados: TArray<string>; static;
    class function EstaDescartado(const ATipo: string): Boolean; static;
    /// <summary>
    /// Descarta un tipo: sus hallazgos pendientes pasan a falso positivo y los que se detecten después también. AAfectados:
    /// cuántos pendientes cambiaron. False si el nombre del tipo no es válido.
    /// </summary>
    class function DescartarTipo(const ATipo: string; out AAfectados: Integer): Boolean; static;
    /// <summary>Quita el descarte: vuelven a pendiente los hallazgos que el tipo marcó (no los que se marcaron a mano).</summary>
    class function RestaurarTipo(const ATipo: string; out AAfectados: Integer): Boolean; static;
    /// <summary>Tipos que tienen hallazgos en el trabajo, en minúsculas y por orden.</summary>
    class function TiposDelTrabajo(ATrabajoId: Integer): TArray<string>; static;
    /// <summary>
    /// Hallazgos vigentes del trabajo que aún no tienen categoría (nunca se clasificaron, o su texto cambió), los más antiguos
    /// primero, hasta ALimite.
    /// </summary>
    /// <summary>Hallazgos vigentes sin categoría. ATipo, si no está vacío, solo los de ese detector (tipo del hallazgo).</summary>
    class function PorClasificar(ATrabajoId, ALimite: Integer; const ATipo: string = ''): TArray<THallazgoRegistro>; static;
    /// <summary>Cuántos hallazgos vigentes del trabajo están sin categoría (y de ATipo, si no está vacío).</summary>
    class function CuantosPorClasificar(ATrabajoId: Integer; const ATipo: string = ''): Integer; static;
    /// <summary>Anota la categoría que puso un modelo de decisión. No toca el tipo, la huella ni el triaje.</summary>
    class function GuardarCategoria(AId: Integer; const ACategoria: string; AConfianza: Double; const AModelo: string): Boolean; static;
    /// <summary>
    /// Hallazgos vigentes por categoría (las clasificadas), de la que más tiene a la que menos. Dudosos: los que tienen una
    /// confianza menor que AConfianzaMinima.
    /// </summary>
    class function ResumenCategorias(ATrabajoId: Integer; AConfianzaMinima: Double): TArray<TCuentaCategoria>; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.Hash,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

const
  Campos = 'id, trabajo_id, ruta, unidad, familia, fuente, tipo, severidad, confianza, linea, texto, cita, hash_archivo, ' +
    'estado, vigente, huella, nota, detectado, actualizado, categoria, categoria_confianza, categoria_modelo';

function Ahora: string;
begin
  Result := FormatDateTime('yyyy-mm-dd hh:nn:ss', Now);
end;

/// <summary>Texto sin saltos ni espacios repetidos, en minúsculas: lo que se compara para decir «es la misma cita».</summary>
function Normalizada(const ATexto: string): string;
var
  LCaracter: Char;
  LUltimoEspacio: Boolean;
  LSalida: TStringBuilder;
begin
  LSalida := TStringBuilder.Create;
  try
    LUltimoEspacio := True;
    for LCaracter in LowerCase(ATexto) do
      if CharInSet(LCaracter, [' ', #9, #10, #13]) then
      begin
        if not LUltimoEspacio then
          LSalida.Append(' ');
        LUltimoEspacio := True;
      end
      else
      begin
        LSalida.Append(LCaracter);
        LUltimoEspacio := False;
      end;
    Result := Trim(LSalida.ToString);
  finally
    LSalida.Free;
  end;
end;

function Recortar(const ATexto: string; AMax: Integer): string;
begin
  Result := ATexto;
  if Length(Result) > AMax then
    Result := Copy(Result, 1, AMax);
end;

function Limpio(const AValor: string; const AValidos: array of string; const APorDefecto: string): string;
var
  LValido: string;
begin
  Result := LowerCase(Trim(AValor));
  for LValido in AValidos do
    if Result = LValido then
      Exit;
  Result := APorDefecto;
end;

/// <summary>Nombre de tipo válido: 1 a 60 caracteres, en minúsculas, cifras y guion bajo (sin espacios ni comillas).</summary>
function TipoValido(const ATipo: string): Boolean;
var
  LCaracter: Char;
begin
  Result := (Length(ATipo) >= 1) and (Length(ATipo) <= 60);
  if not Result then
    Exit;
  for LCaracter in ATipo do
    if not CharInSet(LCaracter, ['a'..'z', '0'..'9', '_']) then
      Exit(False);
end;

function LeerRegistro(AConsulta: TFDQuery): THallazgoRegistro;
begin
  Result.Id := AConsulta.Fields[0].AsInteger;
  Result.TrabajoId := AConsulta.Fields[1].AsInteger;
  Result.Ruta := AConsulta.Fields[2].AsString;
  Result.Unidad := AConsulta.Fields[3].AsString;
  Result.Familia := AConsulta.Fields[4].AsString;
  Result.Fuente := AConsulta.Fields[5].AsString;
  Result.Tipo := AConsulta.Fields[6].AsString;
  Result.Severidad := AConsulta.Fields[7].AsString;
  Result.Confianza := AConsulta.Fields[8].AsString;
  Result.Linea := AConsulta.Fields[9].AsInteger;
  Result.Texto := AConsulta.Fields[10].AsString;
  Result.Cita := AConsulta.Fields[11].AsString;
  Result.HashArchivo := AConsulta.Fields[12].AsString;
  Result.Estado := AConsulta.Fields[13].AsString;
  Result.Vigente := AConsulta.Fields[14].AsInteger <> 0;
  Result.Huella := AConsulta.Fields[15].AsString;
  Result.Nota := AConsulta.Fields[16].AsString;
  Result.Detectado := AConsulta.Fields[17].AsString;
  Result.Actualizado := AConsulta.Fields[18].AsString;
  Result.Categoria := AConsulta.Fields[19].AsString;
  Result.CategoriaConfianza := AConsulta.Fields[20].AsFloat;
  Result.CategoriaModelo := AConsulta.Fields[21].AsString;
end;

class function THallazgos.UnidadDe(const ARuta: string): string;
begin
  Result := ChangeFileExt(ExtractFileName(ARuta), '');
end;

class function THallazgos.Huella(const AFamilia, ATipo, ARuta, ACita: string; AOcurrencia: Integer): string;
var
  LHash: THashSHA2;
begin
  LHash := THashSHA2.Create;
  LHash.Update(TEncoding.UTF8.GetBytes(string.Join('|', [AFamilia, ATipo, LowerCase(ARuta), Normalizada(ACita),
    IntToStr(AOcurrencia)])));
  Result := LowerCase(LHash.HashAsString);
end;

class function THallazgos.EstadoValido(const AEstado: string): Boolean;
begin
  Result := (AEstado = EstadoPendiente) or (AEstado = EstadoConfirmado) or (AEstado = EstadoFalsoPositivo) or
    (AEstado = EstadoArreglado);
end;

class function THallazgos.TiposDescartados: TArray<string>;
var
  LConsulta: TFDQuery;
  LLista: TList<string>;
begin
  LLista := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT tipo FROM tipos_hallazgo_descartados ORDER BY tipo');
      while not LConsulta.Eof do
      begin
        LLista.Add(LConsulta.Fields[0].AsString);
        LConsulta.Next;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function THallazgos.EstaDescartado(const ATipo: string): Boolean;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT COUNT(*) FROM tipos_hallazgo_descartados WHERE tipo = ?', [LowerCase(Trim(ATipo))]);
      Result := LConsulta.Fields[0].AsInteger > 0;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;

class function THallazgos.DescartarTipo(const ATipo: string; out AAfectados: Integer): Boolean;
var
  LTipo: string;
begin
  AAfectados := 0;
  LTipo := LowerCase(Trim(ATipo));
  if not TipoValido(LTipo) then
    Exit(False);
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.StartTransaction;
    try
      TFabricaConexiones.Conexion.ExecSQL('INSERT OR REPLACE INTO tipos_hallazgo_descartados (tipo, fecha) VALUES (?, ?)',
        [LTipo, Ahora]);
      AAfectados := TFabricaConexiones.Conexion.ExecSQL(
        'UPDATE hallazgos SET estado = ?, nota = ?, actualizado = ? WHERE LOWER(tipo) = ? AND estado = ?',
        [EstadoFalsoPositivo, NotaTipoDescartado, Ahora, LTipo, EstadoPendiente]);
      TFabricaConexiones.Conexion.Commit;
    except
      TFabricaConexiones.Conexion.Rollback;
      raise;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
  Result := True;
end;

class function THallazgos.RestaurarTipo(const ATipo: string; out AAfectados: Integer): Boolean;
var
  LTipo: string;
begin
  AAfectados := 0;
  LTipo := LowerCase(Trim(ATipo));
  if not TipoValido(LTipo) then
    Exit(False);
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.StartTransaction;
    try
      TFabricaConexiones.Conexion.ExecSQL('DELETE FROM tipos_hallazgo_descartados WHERE tipo = ?', [LTipo]);
      // Solo vuelven a pendiente los que marcó el tipo: los que se marcaron a mano llevan otra nota.
      AAfectados := TFabricaConexiones.Conexion.ExecSQL(
        'UPDATE hallazgos SET estado = ?, nota = ?, actualizado = ? WHERE LOWER(tipo) = ? AND estado = ? AND nota = ?',
        [EstadoPendiente, '', Ahora, LTipo, EstadoFalsoPositivo, NotaTipoDescartado]);
      TFabricaConexiones.Conexion.Commit;
    except
      TFabricaConexiones.Conexion.Rollback;
      raise;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
  Result := True;
end;

class function THallazgos.TiposDelTrabajo(ATrabajoId: Integer): TArray<string>;
var
  LConsulta: TFDQuery;
  LLista: TList<string>;
begin
  LLista := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT DISTINCT LOWER(tipo) FROM hallazgos WHERE trabajo_id = ? ORDER BY 1', [ATrabajoId]);
      while not LConsulta.Eof do
      begin
        LLista.Add(LConsulta.Fields[0].AsString);
        LConsulta.Next;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function THallazgos.FamiliaValida(const AFamilia: string): Boolean;
var
  LNombre: string;
  LCaracter: Char;
begin
  if (AFamilia = FamiliaEstatico) or (AFamilia = FamiliaIa) then
    Exit(True);
  if not AFamilia.StartsWith(PrefijoFamiliaSarif) then
    Exit(False);
  LNombre := Copy(AFamilia, Length(PrefijoFamiliaSarif) + 1, MaxInt);
  Result := (Length(LNombre) >= 1) and (Length(LNombre) <= 40);
  if Result then
    for LCaracter in LNombre do
      if not CharInSet(LCaracter, ['a'..'z', '0'..'9', '.', '-', '_']) then
        Exit(False);
end;

class function THallazgos.FamiliasDelTrabajo(ATrabajoId: Integer): TArray<string>;
var
  LConsulta: TFDQuery;
  LLista: TList<string>;
begin
  LLista := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT DISTINCT familia FROM hallazgos WHERE trabajo_id = ? ORDER BY 1', [ATrabajoId]);
      while not LConsulta.Eof do
      begin
        LLista.Add(LConsulta.Fields[0].AsString);
        LConsulta.Next;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

class procedure THallazgos.GuardarAnalisis(ATrabajoId: Integer; const ARuta, AFamilia, AHashArchivo, AModelo,
  AResultado: string; const AHallazgos: TArray<THallazgoNuevo>);
var
  LConsulta: TFDQuery;
  LNuevo: THallazgoNuevo;
  LVistas: TDictionary<string, Integer>;
  LOcurrencias: TDictionary<string, Integer>;
  LExistentes: TDictionary<string, Integer>;
  LDescartados: TDictionary<string, Boolean>;
  LConsultaTipos: TFDQuery;
  LClave, LHuella, LTipo, LFuente, LTexto, LEstadoNuevo, LNota: string;
  LOcurrencia, LId: Integer;
  LPar: TPair<string, Integer>;
begin
  LVistas := TDictionary<string, Integer>.Create;
  LOcurrencias := TDictionary<string, Integer>.Create;
  LExistentes := TDictionary<string, Integer>.Create;
  LDescartados := TDictionary<string, Boolean>.Create;
  LConsulta := TFDQuery.Create(nil);
  LConsultaTipos := TFDQuery.Create(nil);
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      // Lo que ya había de esta familia en este archivo: huella -> id.
      LConsulta.Open('SELECT huella, id FROM hallazgos WHERE trabajo_id = ? AND ruta = ? AND familia = ?',
        [ATrabajoId, ARuta, AFamilia]);
      while not LConsulta.Eof do
      begin
        LExistentes.AddOrSetValue(LConsulta.Fields[0].AsString, LConsulta.Fields[1].AsInteger);
        LConsulta.Next;
      end;
      LConsulta.Close;
      // Tipos descartados: sus hallazgos nuevos entran ya como falso positivo.
      LConsultaTipos.Connection := TFabricaConexiones.Conexion;
      LConsultaTipos.Open('SELECT tipo FROM tipos_hallazgo_descartados');
      while not LConsultaTipos.Eof do
      begin
        LDescartados.AddOrSetValue(LConsultaTipos.Fields[0].AsString, True);
        LConsultaTipos.Next;
      end;
      LConsultaTipos.Close;

      TFabricaConexiones.Conexion.StartTransaction;
      try
        for LNuevo in AHallazgos do
        begin
          LTipo := LowerCase(Trim(LNuevo.Tipo));
          if LTipo = '' then
            LTipo := 'otro';
          LFuente := Trim(LNuevo.Fuente);
          if LFuente = '' then
            LFuente := AFamilia;
          // Dos hallazgos del mismo tipo con la misma cita en un archivo son dos: se numeran por orden de aparición.
          LClave := LTipo + '|' + Normalizada(LNuevo.Cita);
          if not LOcurrencias.TryGetValue(LClave, LOcurrencia) then
            LOcurrencia := 0;
          Inc(LOcurrencia);
          LOcurrencias.AddOrSetValue(LClave, LOcurrencia);
          LHuella := Huella(AFamilia, LTipo, ARuta, LNuevo.Cita, LOcurrencia);
          LVistas.AddOrSetValue(LHuella, 1);
          LTexto := Recortar(LNuevo.Texto, MaxTexto);
          if LDescartados.ContainsKey(LTipo) then
          begin
            LEstadoNuevo := EstadoFalsoPositivo;
            LNota := NotaTipoDescartado;
          end
          else
          begin
            LEstadoNuevo := EstadoPendiente;
            LNota := '';
          end;
          if LExistentes.TryGetValue(LHuella, LId) then
            // La categoría se puso leyendo el texto: si el texto cambia, se borra para que se vuelva a clasificar. En un UPDATE
            // de SQLite todas las expresiones ven los valores de antes, así que «texto = ?» compara con el texto anterior.
            TFabricaConexiones.Conexion.ExecSQL(
              'UPDATE hallazgos SET fuente = ?, severidad = ?, confianza = ?, linea = ?, ' +
              'categoria = CASE WHEN texto = ? THEN categoria ELSE '''' END, ' +
              'categoria_confianza = CASE WHEN texto = ? THEN categoria_confianza ELSE 0 END, ' +
              'categoria_modelo = CASE WHEN texto = ? THEN categoria_modelo ELSE '''' END, ' +
              'texto = ?, hash_archivo = ?, vigente = 1, actualizado = ? WHERE id = ?',
              [LFuente, Limpio(LNuevo.Severidad, [SeveridadInfo, SeveridadAviso, SeveridadGrave], SeveridadAviso),
               Limpio(LNuevo.Confianza, ['baja', 'media', 'alta'], 'media'), LNuevo.Linea,
               LTexto, LTexto, LTexto, LTexto, AHashArchivo, Ahora, LId])
          else
            TFabricaConexiones.Conexion.ExecSQL(
              'INSERT OR IGNORE INTO hallazgos (trabajo_id, ruta, unidad, familia, fuente, tipo, severidad, confianza, linea, ' +
              'texto, cita, hash_archivo, estado, vigente, huella, nota, detectado, actualizado) ' +
              'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1, ?, ?, ?, ?)',
              [ATrabajoId, ARuta, UnidadDe(ARuta), AFamilia, LFuente, LTipo,
               Limpio(LNuevo.Severidad, [SeveridadInfo, SeveridadAviso, SeveridadGrave], SeveridadAviso),
               Limpio(LNuevo.Confianza, ['baja', 'media', 'alta'], 'media'), LNuevo.Linea, LTexto,
               Recortar(Trim(LNuevo.Cita), MaxCita), AHashArchivo, LEstadoNuevo, LHuella, LNota, Ahora, Ahora]);
        end;
        // Los que había y esta vez no salen: ya no se detectan (el código cambió). Siguen ahí, con su triaje, pero no vigentes.
        for LPar in LExistentes do
          if not LVistas.ContainsKey(LPar.Key) then
            TFabricaConexiones.Conexion.ExecSQL('UPDATE hallazgos SET vigente = 0, actualizado = ? WHERE id = ? AND vigente = 1',
              [Ahora, LPar.Value]);
        TFabricaConexiones.Conexion.ExecSQL(
          'INSERT INTO hallazgos_analisis (trabajo_id, ruta, familia, hash_archivo, modelo, resultado, fecha) ' +
          'VALUES (?, ?, ?, ?, ?, ?, ?) ON CONFLICT(trabajo_id, ruta, familia) DO UPDATE SET hash_archivo = excluded.hash_archivo, ' +
          'modelo = excluded.modelo, resultado = excluded.resultado, fecha = excluded.fecha',
          [ATrabajoId, ARuta, AFamilia, AHashArchivo, AModelo, AResultado, Ahora]);
        TFabricaConexiones.Conexion.Commit;
      except
        TFabricaConexiones.Conexion.Rollback;
        raise;
      end;
    finally
      TFabricaConexiones.Desbloquear;
    end;
  finally
    LConsultaTipos.Free;
    LConsulta.Free;
    LDescartados.Free;
    LExistentes.Free;
    LOcurrencias.Free;
    LVistas.Free;
  end;
end;

class function THallazgos.UltimoAnalisis(ATrabajoId: Integer; const ARuta, AFamilia: string; out AHash, AModelo: string): Boolean;
var
  LConsulta: TFDQuery;
begin
  Result := False;
  AHash := '';
  AModelo := '';
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT hash_archivo, modelo FROM hallazgos_analisis WHERE trabajo_id = ? AND ruta = ? AND familia = ?',
        [ATrabajoId, ARuta, AFamilia]);
      if not LConsulta.Eof then
      begin
        AHash := LConsulta.Fields[0].AsString;
        AModelo := LConsulta.Fields[1].AsString;
        Result := True;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;

class function THallazgos.AnalizadoCon(ATrabajoId: Integer; const ARuta, AFamilia, AHash: string): Boolean;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT COUNT(*) FROM hallazgos_analisis WHERE trabajo_id = ? AND ruta = ? AND familia = ? ' +
        'AND hash_archivo = ? AND resultado = ''''', [ATrabajoId, ARuta, AFamilia, AHash]);
      Result := LConsulta.Fields[0].AsInteger > 0;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;

class function THallazgos.OlvidarAnalisis(ATrabajoId: Integer; const AFamilia: string): Integer;
begin
  TFabricaConexiones.Bloquear;
  try
    Result := TFabricaConexiones.Conexion.ExecSQL('DELETE FROM hallazgos_analisis WHERE trabajo_id = ? AND familia = ?',
      [ATrabajoId, AFamilia]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function THallazgos.ResumenAnalisis(ATrabajoId: Integer; const AFamilia: string): TResumenAnalisis;
var
  LConsulta: TFDQuery;
begin
  Result := Default(TResumenAnalisis);
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT COUNT(*), COALESCE(SUM(CASE WHEN resultado <> '''' THEN 1 ELSE 0 END), 0), ' +
        'COALESCE(MAX(fecha), '''') ' +
        'FROM hallazgos_analisis WHERE trabajo_id = ? AND familia = ?', [ATrabajoId, AFamilia]);
      if not LConsulta.Eof then
      begin
        Result.Unidades := LConsulta.Fields[0].AsInteger;
        Result.Omitidas := LConsulta.Fields[1].AsInteger;
        Result.Ultima := LConsulta.Fields[2].AsString;
      end;
      LConsulta.Close;
      // El modelo es el de la última unidad analizada: una consulta aparte (un TFDQuery por consulta).
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
  if Result.Unidades = 0 then
    Exit;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT modelo FROM hallazgos_analisis WHERE trabajo_id = ? AND familia = ? ORDER BY fecha DESC LIMIT 1',
        [ATrabajoId, AFamilia]);
      if not LConsulta.Eof then
        Result.Modelo := LConsulta.Fields[0].AsString;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;

class function THallazgos.CerrarDeArchivosQueFaltan(ATrabajoId: Integer): Integer;
begin
  TFabricaConexiones.Bloquear;
  try
    Result := TFabricaConexiones.Conexion.ExecSQL(
      'UPDATE hallazgos SET vigente = 0, actualizado = ? WHERE trabajo_id = ? AND vigente = 1 AND ruta NOT IN ' +
      '(SELECT ruta FROM archivos WHERE trabajo_id = ?)', [Ahora, ATrabajoId, ATrabajoId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function THallazgos.Listar(const AFiltro: TFiltroHallazgos): TArray<THallazgoRegistro>;
var
  LConsulta: TFDQuery;
  LLista: TList<THallazgoRegistro>;
  LSql: string;
  LParametros: TList<Variant>;
  LLimite: Integer;
begin
  LLimite := AFiltro.Limite;
  if (LLimite < 1) or (LLimite > MaxListado) then
    LLimite := MaxListado;
  LLista := TList<THallazgoRegistro>.Create;
  LParametros := TList<Variant>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    LSql := 'SELECT ' + Campos + ' FROM hallazgos WHERE trabajo_id = ?';
    LParametros.Add(AFiltro.TrabajoId);
    if AFiltro.Unidad <> '' then
    begin
      LSql := LSql + ' AND LOWER(unidad) = ?';
      LParametros.Add(LowerCase(AFiltro.Unidad));
    end;
    if AFiltro.Severidad <> '' then
    begin
      LSql := LSql + ' AND severidad = ?';
      LParametros.Add(AFiltro.Severidad);
    end;
    if AFiltro.Estado <> '' then
    begin
      LSql := LSql + ' AND estado = ?';
      LParametros.Add(AFiltro.Estado);
    end
    else
      LSql := LSql + ' AND estado IN (''pendiente'', ''confirmado'')';
    if AFiltro.Familia <> '' then
    begin
      LSql := LSql + ' AND familia = ?';
      LParametros.Add(AFiltro.Familia);
    end;
    if AFiltro.SoloVigentes then
      LSql := LSql + ' AND vigente = 1';
    if AFiltro.Categoria = SinClasificar then
      LSql := LSql + ' AND categoria = '''''
    else if AFiltro.Categoria <> '' then
    begin
      LSql := LSql + ' AND categoria = ?';
      LParametros.Add(AFiltro.Categoria);
    end;
    LSql := LSql + ' ORDER BY CASE severidad WHEN ''grave'' THEN 0 WHEN ''aviso'' THEN 1 ELSE 2 END, unidad, linea, id LIMIT ' +
      IntToStr(LLimite) + ' OFFSET ' + IntToStr(AFiltro.Desde);
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open(LSql, LParametros.ToArray);
      while not LConsulta.Eof do
      begin
        LLista.Add(LeerRegistro(LConsulta));
        LConsulta.Next;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LParametros.Free;
    LLista.Free;
  end;
end;

class function THallazgos.ResumenPorUnidad(ATrabajoId: Integer): TArray<TResumenUnidadHallazgos>;
var
  LConsulta: TFDQuery;
  LLista: TList<TResumenUnidadHallazgos>;
  LFila: TResumenUnidadHallazgos;
begin
  LLista := TList<TResumenUnidadHallazgos>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open(
        'SELECT unidad, MIN(ruta), ' +
        'SUM(CASE WHEN estado = ''pendiente'' AND vigente = 1 THEN 1 ELSE 0 END), ' +
        'SUM(CASE WHEN estado = ''confirmado'' AND vigente = 1 THEN 1 ELSE 0 END), ' +
        'SUM(CASE WHEN estado IN (''pendiente'', ''confirmado'') AND vigente = 1 AND severidad = ''grave'' THEN 1 ELSE 0 END), ' +
        'SUM(CASE WHEN estado = ''falso_positivo'' THEN 1 ELSE 0 END), ' +
        'SUM(CASE WHEN estado = ''arreglado'' THEN 1 ELSE 0 END), ' +
        'SUM(CASE WHEN vigente = 0 THEN 1 ELSE 0 END) ' +
        'FROM hallazgos WHERE trabajo_id = ? GROUP BY unidad ' +
        'ORDER BY 5 DESC, (3 + 4) DESC, unidad LIMIT 1000', [ATrabajoId]);
      while not LConsulta.Eof do
      begin
        LFila.Unidad := LConsulta.Fields[0].AsString;
        LFila.Ruta := LConsulta.Fields[1].AsString;
        LFila.Pendientes := LConsulta.Fields[2].AsInteger;
        LFila.Confirmados := LConsulta.Fields[3].AsInteger;
        LFila.Graves := LConsulta.Fields[4].AsInteger;
        LFila.FalsosPositivos := LConsulta.Fields[5].AsInteger;
        LFila.Arreglados := LConsulta.Fields[6].AsInteger;
        LFila.SinDetectar := LConsulta.Fields[7].AsInteger;
        LLista.Add(LFila);
        LConsulta.Next;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function THallazgos.Obtener(AId: Integer; out ARegistro: THallazgoRegistro): Boolean;
var
  LConsulta: TFDQuery;
begin
  Result := False;
  ARegistro := Default(THallazgoRegistro);
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT ' + Campos + ' FROM hallazgos WHERE id = ?', [AId]);
      if not LConsulta.Eof then
      begin
        ARegistro := LeerRegistro(LConsulta);
        Result := True;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;

class function THallazgos.Marcar(AId: Integer; const AEstado, ANota: string; out AError: string): Boolean;
var
  LEstado: string;
  LFilas: Integer;
begin
  Result := False;
  AError := '';
  LEstado := LowerCase(Trim(AEstado));
  if not EstadoValido(LEstado) then
  begin
    AError := TrF('Estado «%s» no válido: usa pendiente, confirmado, falso_positivo o arreglado.', [AEstado]);
    Exit;
  end;
  TFabricaConexiones.Bloquear;
  try
    LFilas := TFabricaConexiones.Conexion.ExecSQL('UPDATE hallazgos SET estado = ?, nota = ?, actualizado = ? WHERE id = ?',
      [LEstado, Recortar(Trim(ANota), MaxNota), Ahora, AId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
  if LFilas = 0 then
  begin
    AError := TrF('No hay ningún hallazgo con id %d.', [AId]);
    Exit;
  end;
  Result := True;
end;

class function THallazgos.PorClasificar(ATrabajoId, ALimite: Integer; const ATipo: string): TArray<THallazgoRegistro>;
var
  LConsulta: TFDQuery;
  LLista: TList<THallazgoRegistro>;
  LSql: string;
begin
  if (ALimite < 1) or (ALimite > MaxListado) then
    ALimite := MaxListado;
  LLista := TList<THallazgoRegistro>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LSql := 'SELECT ' + Campos + ' FROM hallazgos WHERE trabajo_id = ? AND vigente = 1 AND categoria = '''' ';
      if ATipo <> '' then
        LSql := LSql + 'AND tipo = ? ';
      LSql := LSql + 'ORDER BY id LIMIT ' + IntToStr(ALimite);
      if ATipo <> '' then
        LConsulta.Open(LSql, [ATrabajoId, ATipo])
      else
        LConsulta.Open(LSql, [ATrabajoId]);
      while not LConsulta.Eof do
      begin
        LLista.Add(LeerRegistro(LConsulta));
        LConsulta.Next;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function THallazgos.CuantosPorClasificar(ATrabajoId: Integer; const ATipo: string): Integer;
var
  LConsulta: TFDQuery;
  LSql: string;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LSql := 'SELECT COUNT(*) FROM hallazgos WHERE trabajo_id = ? AND vigente = 1 AND categoria = '''' ';
      if ATipo <> '' then
        LConsulta.Open(LSql + 'AND tipo = ?', [ATrabajoId, ATipo])
      else
        LConsulta.Open(LSql, [ATrabajoId]);
      Result := LConsulta.Fields[0].AsInteger;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;

class function THallazgos.GuardarCategoria(AId: Integer; const ACategoria: string; AConfianza: Double;
  const AModelo: string): Boolean;
begin
  TFabricaConexiones.Bloquear;
  try
    // No cambia «actualizado»: esa fecha es la del detector, no la de la clasificación.
    Result := TFabricaConexiones.Conexion.ExecSQL(
      'UPDATE hallazgos SET categoria = ?, categoria_confianza = ?, categoria_modelo = ? WHERE id = ?',
      [LowerCase(Trim(ACategoria)), AConfianza, Trim(AModelo), AId]) > 0;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function THallazgos.ResumenCategorias(ATrabajoId: Integer; AConfianzaMinima: Double): TArray<TCuentaCategoria>;
var
  LConsulta: TFDQuery;
  LLista: TList<TCuentaCategoria>;
  LFila: TCuentaCategoria;
begin
  LLista := TList<TCuentaCategoria>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT categoria, COUNT(*), SUM(CASE WHEN categoria_confianza < ? THEN 1 ELSE 0 END) ' +
        'FROM hallazgos WHERE trabajo_id = ? AND vigente = 1 AND categoria <> '''' ' +
        'GROUP BY categoria ORDER BY 2 DESC, categoria', [AConfianzaMinima, ATrabajoId]);
      while not LConsulta.Eof do
      begin
        LFila.Categoria := LConsulta.Fields[0].AsString;
        LFila.Cuenta := LConsulta.Fields[1].AsInteger;
        LFila.Dudosos := LConsulta.Fields[2].AsInteger;
        LLista.Add(LFila);
        LConsulta.Next;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

end.
