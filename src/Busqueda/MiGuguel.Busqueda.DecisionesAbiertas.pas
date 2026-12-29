// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.DecisionesAbiertas;

interface

uses
  MiGuguel.Datos.Decisiones;

type
  /// <summary>Una decisión que sigue esperando a una persona.</summary>
  TDecisionAbierta = record
    Id: Integer;
    Ruta: string;
    /// <summary>El texto sin la marca «[abierta]».</summary>
    Texto: string;
    Autor: string;
    Creada: string;
    /// <summary>Días que lleva abierta.</summary>
    Dias: Integer;
    /// <summary>Archivos del trabajo que usan la unidad afectada (lo que depende de que se decida). -1: no se ha contado.</summary>
    Bloquea: Integer;
  end;

  /// <summary>
  /// Las decisiones que esperan a una persona, sin cambiar el esquema: usa la tabla de decisiones con un convenio en el texto.
  /// Una decisión es abierta si su texto empieza por «[abierta]» (o «[pendiente]»). Se cierra con otra decisión sobre el mismo
  /// archivo cuyo texto empiece por «[cerrada #id]», que cierra esa, o por «[cerrada]», que cierra todas las abiertas
  /// anteriores del archivo. «Qué bloquean» sale de las dependencias: cuántos archivos usan la unidad afectada.
  /// </summary>
  TDecisionesAbiertas = class sealed
  public
    /// <summary>True si el texto empieza por una marca de decisión abierta.</summary>
    class function EsAbierta(const ATexto: string): Boolean; static;
    /// <summary>El texto sin la marca de abierta.</summary>
    class function QuitarMarca(const ATexto: string): string; static;
    /// <summary>
    /// Si el texto cierra decisiones: AId es el id al que apunta («[cerrada #12]»), o 0 si cierra todas las anteriores del archivo.
    /// </summary>
    class function EsCierre(const ATexto: string; out AId: Integer): Boolean; static;
    /// <summary>
    /// Las que siguen abiertas, de la más antigua a la más reciente. ADecisiones puede venir en cualquier orden. Función pura:
    /// Bloquea queda en -1.
    /// </summary>
    class function Abiertas(const ADecisiones: TArray<TDecision>; AAhora: TDateTime): TArray<TDecisionAbierta>; static;
    /// <summary>Cuántos archivos de código del trabajo usan la unidad que define la ruta, sin contar los de tests\. ATrabajoId 0 cuenta en todos los trabajos. Consulta el índice.</summary>
    class function ContarDependientes(ATrabajoId: Integer; const ARuta: string): Integer; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.DateUtils,
  System.StrUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

const
  MarcasAbierta: array[0..1] of string = ('[abierta]', '[pendiente]');

class function TDecisionesAbiertas.EsAbierta(const ATexto: string): Boolean;
var
  I: Integer;
  LTexto: string;
begin
  LTexto := TrimLeft(ATexto);
  for I := Low(MarcasAbierta) to High(MarcasAbierta) do
    if StartsText(MarcasAbierta[I], LTexto) then
      Exit(True);
  Result := False;
end;

class function TDecisionesAbiertas.QuitarMarca(const ATexto: string): string;
var
  I: Integer;
  LTexto: string;
begin
  LTexto := TrimLeft(ATexto);
  for I := Low(MarcasAbierta) to High(MarcasAbierta) do
    if StartsText(MarcasAbierta[I], LTexto) then
      Exit(Trim(Copy(LTexto, Length(MarcasAbierta[I]) + 1, MaxInt)));
  Result := Trim(ATexto);
end;

class function TDecisionesAbiertas.EsCierre(const ATexto: string; out AId: Integer): Boolean;
var
  LTexto, LResto: string;
  P: Integer;
begin
  AId := 0;
  LTexto := TrimLeft(ATexto);
  Result := StartsText('[cerrada', LTexto);
  if not Result then
    Exit;
  P := Pos(']', LTexto);
  if P = 0 then
    Exit;
  // «[cerrada #12]»: lo que va entre «#» y «]».
  LResto := Copy(LTexto, Length('[cerrada') + 1, P - Length('[cerrada') - 1);
  LResto := Trim(LResto);
  if StartsStr('#', LResto) then
    AId := StrToIntDef(Trim(Copy(LResto, 2, MaxInt)), 0);
end;

/// <summary>Fecha de una decisión («aaaa-mm-dd hh:nn:ss»), o 0 si no se entiende.</summary>
function FechaDe(const ACreada: string): TDateTime;
begin
  try
    Result := EncodeDate(Word(StrToInt(Copy(ACreada, 1, 4))), Word(StrToInt(Copy(ACreada, 6, 2))),
      Word(StrToInt(Copy(ACreada, 9, 2))));
  except
    on Exception do
      Result := 0;
  end;
end;

class function TDecisionesAbiertas.Abiertas(const ADecisiones: TArray<TDecision>; AAhora: TDateTime): TArray<TDecisionAbierta>;
var
  LOrdenadas: TList<TDecision>;
  LCerradas: TList<Integer>;
  LResultado: TList<TDecisionAbierta>;
  LAbierta, LCierre: TDecision;
  LFila: TDecisionAbierta;
  LIdCerrado: Integer;
  LFecha: TDateTime;
begin
  LOrdenadas := TList<TDecision>.Create;
  LCerradas := TList<Integer>.Create;
  LResultado := TList<TDecisionAbierta>.Create;
  try
    LOrdenadas.AddRange(ADecisiones);
    LOrdenadas.Sort(TComparer<TDecision>.Construct(
      function(const A, B: TDecision): Integer
      begin
        Result := A.Id - B.Id;
      end));
    // Un cierre solo cierra lo que es anterior a él (menor id).
    for LCierre in LOrdenadas do
    begin
      if not EsCierre(LCierre.Texto, LIdCerrado) then
        Continue;
      for LAbierta in LOrdenadas do
      begin
        if (LAbierta.Id >= LCierre.Id) or (not EsAbierta(LAbierta.Texto)) then
          Continue;
        if ((LIdCerrado = 0) and SameText(LAbierta.Ruta, LCierre.Ruta)) or (LAbierta.Id = LIdCerrado) then
          if not LCerradas.Contains(LAbierta.Id) then
            LCerradas.Add(LAbierta.Id);
      end;
    end;
    for LAbierta in LOrdenadas do
    begin
      if (not EsAbierta(LAbierta.Texto)) or LCerradas.Contains(LAbierta.Id) then
        Continue;
      LFila := Default(TDecisionAbierta);
      LFila.Id := LAbierta.Id;
      LFila.Ruta := LAbierta.Ruta;
      LFila.Texto := QuitarMarca(LAbierta.Texto);
      LFila.Autor := LAbierta.Autor;
      LFila.Creada := LAbierta.Creada;
      LFecha := FechaDe(LAbierta.Creada);
      if LFecha > 0 then
        LFila.Dias := DaysBetween(AAhora, LFecha)
      else
        LFila.Dias := 0;
      LFila.Bloquea := -1;
      LResultado.Add(LFila);
    end;
    // De la más antigua a la más reciente.
    LResultado.Sort(TComparer<TDecisionAbierta>.Construct(
      function(const A, B: TDecisionAbierta): Integer
      begin
        Result := CompareStr(A.Creada, B.Creada);
        if Result = 0 then
          Result := A.Id - B.Id;
      end));
    Result := LResultado.ToArray;
  finally
    LResultado.Free;
    LCerradas.Free;
    LOrdenadas.Free;
  end;
end;

class function TDecisionesAbiertas.ContarDependientes(ATrabajoId: Integer; const ARuta: string): Integer;
var
  LConsulta: TFDQuery;
  LUnidad: string;
begin
  Result := 0;
  LUnidad := LowerCase(ChangeFileExt(ExtractFileName(ARuta), ''));
  if LUnidad = '' then
    Exit;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT COUNT(DISTINCT d.archivo_id) FROM dependencias d JOIN archivos a ON a.id = d.archivo_id ' +
        'WHERE (? = 0 OR a.trabajo_id = ?) AND lower(d.unidad) = ? AND lower(a.ruta) <> ? ' +
        'AND a.ruta_minusculas NOT LIKE ''%\tests\%''', [ATrabajoId, ATrabajoId, LUnidad, LowerCase(ARuta)]);
      Result := LConsulta.Fields[0].AsInteger;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;

end.