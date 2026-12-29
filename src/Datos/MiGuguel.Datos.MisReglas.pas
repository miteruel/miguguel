// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.MisReglas;

interface

uses
  MiGuguel.Nucleo.MisReglas;

type
  TReglaGuardada = record
    /// <summary>0 si todavía no se ha guardado.</summary>
    Id: Integer;
    Nombre: string;
    /// <summary>El JSON de TReglasPersona (MiGuguel.Nucleo.MisReglas).</summary>
    Definicion: string;
    Activa: Boolean;
    /// <summary>Sube con cada cambio: dice si otra pestaña la guardó antes.</summary>
    Version: Integer;
    /// <summary>Los archivos cambiados hasta esta fecha ya no salen en Atención. Vacío: nadie ha dado nada por visto.</summary>
    Visto: string;
  end;

  TArchivoDeRegla = record
    Id: Integer;
    Trabajo: string;
    Ruta: string;
    /// <summary>yyyy-mm-dd hh:nn:ss.zzz, la del disco al indexarlo.</summary>
    Modificado: string;
  end;

  /// <summary>Las reglas de la persona (esquema v63) y qué archivos las cumplen. Cada método toma su cerrojo.</summary>
  TAlmacenMisReglas = class sealed
  public
    /// <summary>Por nombre.</summary>
    class function Listar: TArray<TReglaGuardada>; static;
    class function Obtener(AId: Integer; out ARegla: TReglaGuardada): Boolean; static;
    /// <summary>
    /// Crea la regla (Id = 0) o la cambia, y deja en ARegla su Id y su Version. Si cambia la definición, olvida lo visto. False,
    /// con el motivo, si el nombre ya está usado o si Version no es la guardada.
    /// </summary>
    class function Guardar(var ARegla: TReglaGuardada; out AError: string): Boolean; static;
    class procedure Borrar(AId: Integer); static;
    /// <summary>Nunca retrocede.</summary>
    class procedure DarPorVisto(AId: Integer; const AHasta: string); static;
    /// <summary>
    /// Los archivos Pascal del índice que cumplen una regla de código, el cambiado más tarde primero y como mucho ALimite;
    /// ATotal los cuenta todos. Solo trabajos visibles y fuera de vendor. Con ADesde, solo los cambiados después.
    /// </summary>
    class function Archivos(const ARegla: TReglaPersona; const ADesde: string; ALimite: Integer;
      out ATotal: Integer): TArray<TArchivoDeRegla>; static;
  end;

implementation

uses
  System.SysUtils,
  System.Variants,
  FireDAC.Comp.Client,
  FireDAC.Stan.Param,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Datos.Conexion;

const
  Seleccion = 'SELECT id, nombre, definicion, activa, version, visto FROM mis_reglas';

function Leer(AConsulta: TFDQuery): TReglaGuardada;
begin
  Result.Id := AConsulta.Fields[0].AsInteger;
  Result.Nombre := AConsulta.Fields[1].AsString;
  Result.Definicion := AConsulta.Fields[2].AsString;
  Result.Activa := AConsulta.Fields[3].AsInteger <> 0;
  Result.Version := AConsulta.Fields[4].AsInteger;
  Result.Visto := AConsulta.Fields[5].AsString;
end;

class function TAlmacenMisReglas.Listar: TArray<TReglaGuardada>;
var
  LConsulta: TFDQuery;
begin
  Result := nil;
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open(Seleccion + ' ORDER BY nombre');
      while not LConsulta.Eof do
      begin
        Result := Result + [Leer(LConsulta)];
        LConsulta.Next;
      end;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TAlmacenMisReglas.Obtener(AId: Integer; out ARegla: TReglaGuardada): Boolean;
var
  LConsulta: TFDQuery;
begin
  ARegla := Default(TReglaGuardada);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open(Seleccion + ' WHERE id = ?', [AId]);
      Result := not LConsulta.Eof;
      if Result then
        ARegla := Leer(LConsulta);
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TAlmacenMisReglas.Guardar(var ARegla: TReglaGuardada; out AError: string): Boolean;
var
  LConsulta: TFDQuery;
begin
  AError := '';
  TFabricaConexiones.Bloquear;
  try
    if Integer(TFabricaConexiones.Conexion.ExecSQLScalar('SELECT COUNT(*) FROM mis_reglas WHERE nombre = ? AND id <> ?',
      [ARegla.Nombre, ARegla.Id])) > 0 then
    begin
      AError := TrF('Ya hay otra regla llamada «%s».', [ARegla.Nombre]);
      Exit(False);
    end;
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      if ARegla.Id = 0 then
        LConsulta.SQL.Text := 'INSERT INTO mis_reglas (nombre, definicion, activa, version, visto) VALUES (:nombre, ' +
          ':definicion, :activa, 1, '''')'
      else
      begin
        LConsulta.SQL.Text := 'UPDATE mis_reglas SET visto = CASE WHEN definicion = :definicion THEN visto ELSE '''' END, ' +
          'nombre = :nombre, definicion = :definicion, activa = :activa, version = version + 1 ' +
          'WHERE id = :id AND version = :version';
        LConsulta.ParamByName('id').AsInteger := ARegla.Id;
        LConsulta.ParamByName('version').AsInteger := ARegla.Version;
      end;
      LConsulta.ParamByName('nombre').AsString := ARegla.Nombre;
      LConsulta.ParamByName('definicion').AsWideMemo := ARegla.Definicion;
      LConsulta.ParamByName('activa').AsInteger := Ord(ARegla.Activa);
      LConsulta.ExecSQL;
      if LConsulta.RowsAffected = 0 then
      begin
        AError := Tr('La regla se cambió o se borró en otra pestaña después de abrirla aquí. Vuelve a abrirla.');
        Exit(False);
      end;
      if ARegla.Id = 0 then
      begin
        ARegla.Id := Integer(TFabricaConexiones.Conexion.ExecSQLScalar('SELECT last_insert_rowid()'));
        ARegla.Version := 1;
      end
      else
        Inc(ARegla.Version);
      Result := True;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TAlmacenMisReglas.Borrar(AId: Integer);
begin
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL('DELETE FROM mis_reglas WHERE id = ?', [AId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TAlmacenMisReglas.DarPorVisto(AId: Integer; const AHasta: string);
begin
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL('UPDATE mis_reglas SET visto = ? WHERE id = ? AND visto < ?', [AHasta, AId, AHasta]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

/// <summary>La condición en SQL sobre el archivo «a» del trabajo «t»; sus datos van a AParametros.</summary>
function EnSql(const ACondicion: TCondicionRegla; var AParametros: TArray<Variant>): string;
const
  // Desde la raíz del trabajo: una carpeta de más arriba no cuenta.
  RutaRelativa = 'substr(a.ruta_minusculas, length(rtrim(t.ruta_raiz, ''\'')) + 1)';
var
  LValor: string;
begin
  LValor := ACondicion.Valor.ToLower;
  if ACondicion.Tipo = TReglasPersona.Ruta then
  begin
    Result := 'instr(' + RutaRelativa + ', ?) > 0';
    AParametros := AParametros + [LValor.Replace('/', '\')];
  end
  else if ACondicion.Tipo = TReglasPersona.Usa then
  begin
    if LValor.EndsWith('*') then
    begin
      SetLength(LValor, Length(LValor) - 1);
      Result := Format('a.id IN (SELECT archivo_id FROM dependencias WHERE substr(unidad, 1, %d) = ?)', [Length(LValor)]);
    end
    else
      Result := 'a.id IN (SELECT archivo_id FROM dependencias WHERE unidad = ?)';
    AParametros := AParametros + [LValor];
  end
  else if ACondicion.Tipo = TReglasPersona.Nombra then
  begin
    Result := 'a.id IN (SELECT archivo_id FROM referencias WHERE nombre = ?)';
    AParametros := AParametros + [LValor];
  end
  else if ACondicion.Tipo = TReglasPersona.Rutina then
    Result := Format('EXISTS (SELECT 1 FROM simbolos s WHERE s.archivo_id = a.id AND s.tipo IN (''procedure'', ''function'', ' +
      '''constructor'', ''destructor'') AND s.linea_fin - s.linea_inicio + 1 > %d)', [StrToInt(LValor)])
  else
    raise EArgumentException.Create('Condición de código desconocida: ' + ACondicion.Tipo);
  if ACondicion.No then
    Result := 'NOT (' + Result + ')';
end;

class function TAlmacenMisReglas.Archivos(const ARegla: TReglaPersona; const ADesde: string; ALimite: Integer;
  out ATotal: Integer): TArray<TArchivoDeRegla>;
var
  LConsulta: TFDQuery;
  LParametros: TArray<Variant>;
  LCondicion: TCondicionRegla;
  LSql: string;
  LUno: TArchivoDeRegla;
begin
  Result := nil;
  LParametros := nil;
  LSql := ' FROM archivos a JOIN trabajos t ON t.id = a.trabajo_id WHERE t.visible = 1 AND t.tipo = ''codigo'' AND ' +
    'a.extension IN (''pas'', ''dpr'', ''dpk'', ''inc'', ''pp'', ''lpr'') AND ' +
    'instr(substr(a.ruta_minusculas, length(rtrim(t.ruta_raiz, ''\'')) + 1), ''\vendor\'') = 0';
  if ARegla.Trabajo <> '' then
  begin
    LSql := LSql + ' AND t.nombre = ?';
    LParametros := LParametros + [ARegla.Trabajo];
  end;
  if ADesde <> '' then
  begin
    LSql := LSql + ' AND a.fecha_modificacion > ?';
    LParametros := LParametros + [ADesde];
  end;
  for LCondicion in ARegla.Condiciones do
    LSql := LSql + ' AND ' + EnSql(LCondicion, LParametros);
  TFabricaConexiones.BloquearLectura;
  try
    ATotal := Integer(TFabricaConexiones.Conexion.ExecSQLScalar('SELECT COUNT(*)' + LSql, LParametros));
    if ATotal = 0 then
      Exit;
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT a.id, t.nombre, a.ruta, a.fecha_modificacion' + LSql + ' ORDER BY a.fecha_modificacion DESC, a.ruta ' +
        'LIMIT ' + IntToStr(ALimite), LParametros);
      while not LConsulta.Eof do
      begin
        LUno.Id := LConsulta.Fields[0].AsInteger;
        LUno.Trabajo := LConsulta.Fields[1].AsString;
        LUno.Ruta := LConsulta.Fields[2].AsString;
        LUno.Modificado := LConsulta.Fields[3].AsString;
        Result := Result + [LUno];
        LConsulta.Next;
      end;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

end.
