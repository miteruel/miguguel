// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.InformesReceta;

interface

type
  /// <summary>Una ejecución de una receta sobre un trabajo.</summary>
  TInformeReceta = record
    Id: Integer;
    RecetaId: Integer;
    TrabajoId: Integer;
    /// <summary>El nombre que tiene ahora el trabajo.</summary>
    Trabajo: string;
    /// <summary>Nombre y Definicion son los de la receta al ejecutarla: si cambia después, el informe no.</summary>
    Nombre: string;
    Definicion: string;
    /// <summary>El de los textos: solo se compara con otro del mismo.</summary>
    Idioma: string;
    Creado: string;
    /// <summary>Cuántos de sus pasos son herramientas.</summary>
    Total: Integer;
    /// <summary>Cuántos tienen ya su resultado.</summary>
    Hechos: Integer;
    function Completo: Boolean;
  end;

  TPasoInforme = record
    /// <summary>Su puesto en la definición, desde 0, contando los títulos.</summary>
    Paso: Integer;
    Herramienta: string;
    /// <summary>Los de la receta, en JSON: junto con Herramienta dice si dos pasos preguntan lo mismo.</summary>
    Argumentos: string;
    Texto: string;
    Fallo: Boolean;
    /// <summary>El id de resultado_pendiente si sigue en segundo plano, o 0.</summary>
    Pendiente: Integer;
  end;

  /// <summary>
  /// Los informes de las recetas (esquema v61) y qué receta se usa en «Mi día» con cada trabajo. Se van con su receta o con su
  /// trabajo. Cada método toma su cerrojo.
  /// </summary>
  TAlmacenInformes = class sealed
  public const
    /// <summary>Por receta y trabajo: al crear otro se borran los más antiguos.</summary>
    MaxGuardados = 20;
    MaxTexto = 1000000;
  public
    /// <summary>Usa RecetaId, TrabajoId, Nombre, Definicion, Idioma y Total; pone Id y Creado.</summary>
    class procedure Crear(var AInforme: TInformeReceta); static;
    class function Obtener(AId: Integer; out AInforme: TInformeReceta): Boolean; static;
    /// <summary>El último completo antes de AInforme, de la misma receta y trabajo y en el mismo idioma.</summary>
    class function Anterior(const AInforme: TInformeReceta; out AAnterior: TInformeReceta): Boolean; static;
    /// <summary>El más reciente primero. ARecetaId o ATrabajoId a 0: de cualquiera.</summary>
    class function Listar(ARecetaId, ATrabajoId, ALimite: Integer): TArray<TInformeReceta>; static;
    class function Pasos(AInformeId: Integer): TArray<TPasoInforme>; static;
    /// <summary>
    /// Guarda el resultado si el paso no lo tenía, o si esperaba justo por AEsperaba. False si otra pestaña llegó antes o si el
    /// informe ya no está: lo guardado no cambia.
    /// </summary>
    class function GuardarPaso(AInformeId: Integer; const APaso: TPasoInforme; AEsperaba: Integer = 0): Boolean; static;
    /// <summary>
    /// El paso de AEn que pregunta lo mismo que ADe[AIndice], o -1. Si se repite, el que va en el mismo orden: el segundo con el
    /// segundo.
    /// </summary>
    class function MismoPaso(const ADe: TArray<TPasoInforme>; AIndice: Integer; const AEn: TArray<TPasoInforme>): Integer; static;
    /// <summary>La receta elegida en «Mi día» para el trabajo, o 0.</summary>
    class function RecetaDelDia(ATrabajoId: Integer): Integer; static;
    class procedure FijarRecetaDelDia(ATrabajoId, ARecetaId: Integer); static;
  end;

implementation

uses
  System.SysUtils,
  FireDAC.Comp.Client,
  FireDAC.Stan.Param,
  MiGuguel.Datos.Conexion;

const
  Seleccion = 'SELECT i.id, i.receta_id, i.trabajo_id, t.nombre, i.nombre, i.definicion, i.idioma, i.creado, i.total, ' +
    '(SELECT COUNT(*) FROM recetas_pasos p WHERE p.informe_id = i.id AND p.pendiente = 0) AS hechos ' +
    'FROM recetas_informes i JOIN trabajos t ON t.id = i.trabajo_id';

function TInformeReceta.Completo: Boolean;
begin
  Result := Hechos >= Total;
end;

function Leer(AConsulta: TFDQuery): TInformeReceta;
begin
  Result.Id := AConsulta.Fields[0].AsInteger;
  Result.RecetaId := AConsulta.Fields[1].AsInteger;
  Result.TrabajoId := AConsulta.Fields[2].AsInteger;
  Result.Trabajo := AConsulta.Fields[3].AsString;
  Result.Nombre := AConsulta.Fields[4].AsString;
  Result.Definicion := AConsulta.Fields[5].AsString;
  Result.Idioma := AConsulta.Fields[6].AsString;
  Result.Creado := AConsulta.Fields[7].AsString;
  Result.Total := AConsulta.Fields[8].AsInteger;
  Result.Hechos := AConsulta.Fields[9].AsInteger;
end;

function LeerVarios(const AResto: string; const AParametros: array of Variant): TArray<TInformeReceta>;
var
  LConsulta: TFDQuery;
begin
  Result := nil;
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open(Seleccion + AResto, AParametros);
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

class procedure TAlmacenInformes.Crear(var AInforme: TInformeReceta);
var
  LConsulta: TFDQuery;
begin
  AInforme.Creado := FormatDateTime('yyyy-mm-dd hh:nn:ss', Now);
  TFabricaConexiones.Bloquear;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.SQL.Text := 'INSERT INTO recetas_informes (receta_id, trabajo_id, nombre, definicion, idioma, creado, total) ' +
        'VALUES (:receta, :trabajo, :nombre, :definicion, :idioma, :creado, :total)';
      LConsulta.ParamByName('receta').AsInteger := AInforme.RecetaId;
      LConsulta.ParamByName('trabajo').AsInteger := AInforme.TrabajoId;
      LConsulta.ParamByName('nombre').AsString := AInforme.Nombre;
      LConsulta.ParamByName('definicion').AsWideMemo := AInforme.Definicion;
      LConsulta.ParamByName('idioma').AsString := AInforme.Idioma;
      LConsulta.ParamByName('creado').AsString := AInforme.Creado;
      LConsulta.ParamByName('total').AsInteger := AInforme.Total;
      LConsulta.ExecSQL;
    finally
      LConsulta.Free;
    end;
    AInforme.Id := Integer(TFabricaConexiones.Conexion.ExecSQLScalar('SELECT last_insert_rowid()'));
    TFabricaConexiones.Conexion.ExecSQL('DELETE FROM recetas_informes WHERE receta_id = ? AND trabajo_id = ? AND id NOT IN (' +
      'SELECT id FROM recetas_informes WHERE receta_id = ? AND trabajo_id = ? ORDER BY id DESC LIMIT ' + IntToStr(MaxGuardados) + ')',
      [AInforme.RecetaId, AInforme.TrabajoId, AInforme.RecetaId, AInforme.TrabajoId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TAlmacenInformes.Obtener(AId: Integer; out AInforme: TInformeReceta): Boolean;
var
  LUno: TArray<TInformeReceta>;
begin
  AInforme := Default(TInformeReceta);
  LUno := LeerVarios(' WHERE i.id = ?', [AId]);
  Result := Length(LUno) > 0;
  if Result then
    AInforme := LUno[0];
end;

class function TAlmacenInformes.Anterior(const AInforme: TInformeReceta; out AAnterior: TInformeReceta): Boolean;
var
  LUno: TArray<TInformeReceta>;
begin
  AAnterior := Default(TInformeReceta);
  LUno := LeerVarios(' WHERE i.receta_id = ? AND i.trabajo_id = ? AND i.idioma = ? AND i.id < ? AND hechos >= i.total ' +
    'ORDER BY i.id DESC LIMIT 1', [AInforme.RecetaId, AInforme.TrabajoId, AInforme.Idioma, AInforme.Id]);
  Result := Length(LUno) > 0;
  if Result then
    AAnterior := LUno[0];
end;

class function TAlmacenInformes.Listar(ARecetaId, ATrabajoId, ALimite: Integer): TArray<TInformeReceta>;
begin
  Result := LeerVarios(' WHERE (? = 0 OR i.receta_id = ?) AND (? = 0 OR i.trabajo_id = ?) ORDER BY i.id DESC LIMIT ?',
    [ARecetaId, ARecetaId, ATrabajoId, ATrabajoId, ALimite]);
end;

class function TAlmacenInformes.Pasos(AInformeId: Integer): TArray<TPasoInforme>;
var
  LConsulta: TFDQuery;
  LPaso: TPasoInforme;
begin
  Result := nil;
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT paso, herramienta, argumentos, texto, fallo, pendiente FROM recetas_pasos WHERE informe_id = ? ' +
        'ORDER BY paso', [AInformeId]);
      while not LConsulta.Eof do
      begin
        LPaso.Paso := LConsulta.Fields[0].AsInteger;
        LPaso.Herramienta := LConsulta.Fields[1].AsString;
        LPaso.Argumentos := LConsulta.Fields[2].AsString;
        LPaso.Texto := LConsulta.Fields[3].AsString;
        LPaso.Fallo := LConsulta.Fields[4].AsInteger <> 0;
        LPaso.Pendiente := LConsulta.Fields[5].AsInteger;
        Result := Result + [LPaso];
        LConsulta.Next;
      end;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TAlmacenInformes.GuardarPaso(AInformeId: Integer; const APaso: TPasoInforme; AEsperaba: Integer): Boolean;
var
  LConsulta: TFDQuery;
begin
  TFabricaConexiones.Bloquear;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      if AEsperaba > 0 then
      begin
        LConsulta.SQL.Text := 'UPDATE recetas_pasos SET texto = :texto, fallo = :fallo, pendiente = :pendiente ' +
          'WHERE informe_id = :informe AND paso = :paso AND pendiente = :esperaba';
        LConsulta.ParamByName('esperaba').AsInteger := AEsperaba;
      end
      else
      begin
        // Con SELECT: si el informe se borró mientras se ejecutaba, no se guarda nada y no hay error de clave ajena.
        LConsulta.SQL.Text := 'INSERT OR IGNORE INTO recetas_pasos (informe_id, paso, herramienta, argumentos, texto, fallo, ' +
          'pendiente) SELECT id, :paso, :herramienta, :argumentos, :texto, :fallo, :pendiente FROM recetas_informes ' +
          'WHERE id = :informe';
        LConsulta.ParamByName('herramienta').AsString := APaso.Herramienta;
        LConsulta.ParamByName('argumentos').AsWideMemo := APaso.Argumentos;
      end;
      LConsulta.ParamByName('informe').AsInteger := AInformeId;
      LConsulta.ParamByName('paso').AsInteger := APaso.Paso;
      LConsulta.ParamByName('texto').AsWideMemo := Copy(APaso.Texto, 1, MaxTexto);
      LConsulta.ParamByName('fallo').AsInteger := Ord(APaso.Fallo);
      LConsulta.ParamByName('pendiente').AsInteger := APaso.Pendiente;
      LConsulta.ExecSQL;
      Result := LConsulta.RowsAffected > 0;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TAlmacenInformes.MismoPaso(const ADe: TArray<TPasoInforme>; AIndice: Integer;
  const AEn: TArray<TPasoInforme>): Integer;

  function Pregunta(const APaso: TPasoInforme): Boolean;
  begin
    Result := (APaso.Herramienta = ADe[AIndice].Herramienta) and (APaso.Argumentos = ADe[AIndice].Argumentos);
  end;

var
  I, LAntes: Integer;
begin
  LAntes := 0;
  for I := 0 to AIndice - 1 do
    if Pregunta(ADe[I]) then
      Inc(LAntes);
  for I := 0 to Integer(High(AEn)) do
    if Pregunta(AEn[I]) then
    begin
      if LAntes = 0 then
        Exit(I);
      Dec(LAntes);
    end;
  Result := -1;
end;

class function TAlmacenInformes.RecetaDelDia(ATrabajoId: Integer): Integer;
begin
  TFabricaConexiones.BloquearLectura;
  try
    Result := Integer(TFabricaConexiones.Conexion.ExecSQLScalar(
      'SELECT COALESCE((SELECT receta_id FROM recetas_dia WHERE trabajo_id = ?), 0)', [ATrabajoId]));
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class procedure TAlmacenInformes.FijarRecetaDelDia(ATrabajoId, ARecetaId: Integer);
begin
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL('INSERT OR REPLACE INTO recetas_dia (trabajo_id, receta_id) VALUES (?, ?)',
      [ATrabajoId, ARecetaId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

end.
