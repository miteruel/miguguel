// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Jornada;

interface

uses
  MiGuguel.Nucleo.Tokens,
  MiGuguel.Datos.Encargos,
  MiGuguel.Busqueda.Contraste;

type
  TEncargoJornada = record
    Encargo: TEncargo;
    Commits: TArray<TCommitEncargo>;
    /// <summary>De lo que dijo, solo lo que conviene mirar (TContrasteDicho.Avisa).</summary>
    Dudas: TArray<TContrasteDicho>;
    /// <summary>Como TAtencion.QuedoFallando.</summary>
    Fallando: string;
    /// <summary>Sigue siendo lo último de su sesión y acaba preguntando.</summary>
    EsperaRespuesta: Boolean;
    /// <summary>Vacío: no se sabe, o van en ContadoEn.</summary>
    Tokens: TArray<TTokensModelo>;
    /// <summary>Como TEncargoTokens.ContadoEn.</summary>
    ContadoEn: Integer;
    /// <summary>Sin terminar, interrumpido, fallando o esperando una respuesta.</summary>
    function AMedias: Boolean;
  end;

  /// <summary>Lo de un trabajo, o de varios a la vez si un encargo los tocó juntos.</summary>
  TGrupoJornada = record
    Trabajo: string;
    /// <summary>Del más antiguo al más reciente: se lee como pasó.</summary>
    Encargos: TArray<TEncargoJornada>;
    /// <summary>Archivos distintos que cambiaron.</summary>
    Archivos: Integer;
    Tokens: TArray<TTokensModelo>;
  end;

  TJornada = record
    Grupos: TArray<TGrupoJornada>;
    TotalEncargos: Integer;
    TotalArchivos: Integer;
    TotalCommits: Integer;
    TotalAMedias: Integer;
    Tokens: TArray<TTokensModelo>;
    /// <summary>Encargos terminados de los que no se sabe: el total de Tokens se queda corto.</summary>
    SinTokens: Integer;
    /// <summary>Hay más encargos que los que se dan: faltan los más antiguos.</summary>
    HayMas: Boolean;
  end;

  /// <summary>
  /// «Mi día»: los encargos que empezaron entre dos fechas, por trabajo, con lo que cambió, lo que falló y lo que quedó a medias.
  /// Sin modelos: las palabras de la persona y lo observado. Solo lee la base.
  /// </summary>
  TJornadas = class sealed
  public
    /// <summary>De ADesde (incluida) a AHasta (sin incluir), yyyy-mm-dd hh:nn:ss. ATrabajo vacío: todos.</summary>
    class function Entre(const ADesde, AHasta, ATrabajo: string): TJornada; static;
    /// <summary>Para guardarlo o mandarlo. Con ASoloHecho, sin fallos, dudas ni lo que quedó a medias.</summary>
    class function Markdown(const AJornada: TJornada; const ATitulo: string; ASoloHecho: Boolean): string; static;
    /// <summary>La petición en una línea y recortada.</summary>
    class function EnCorto(const ATexto: string; AMaximo: Integer = 160): string; static;
    /// <summary>Por qué quedó a medias, o vacío.</summary>
    class function Pendiente(const AEncargo: TEncargoJornada): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Datos.EncargoTokens,
  MiGuguel.Busqueda.Atencion;

function TEncargoJornada.AMedias: Boolean;
begin
  Result := (Encargo.Estado <> TEncargos.Cerrado) or (Fallando <> '') or EsperaRespuesta;
end;

class function TJornadas.EnCorto(const ATexto: string; AMaximo: Integer): string;
begin
  Result := Trim(ATexto.Replace(#13, ' ').Replace(#10, ' '));
  if Result = '' then
    Result := Tr('(sin texto)')
  else if Length(Result) > AMaximo then
    Result := Copy(Result, 1, AMaximo - 1) + '…';
end;

class function TJornadas.Pendiente(const AEncargo: TEncargoJornada): string;
begin
  Result := '';
  if AEncargo.Encargo.Estado = TEncargos.Abierto then
    Result := Tr('sin terminar')
  else if AEncargo.Encargo.Estado = TEncargos.Interrumpido then
    Result := Tr('interrumpido');
  if AEncargo.Fallando <> '' then
    Result := Result + IfThen(Result = '', '', ' · ') + TrF('acabó fallando: %s', [AEncargo.Fallando]);
  if AEncargo.EsperaRespuesta then
    Result := Result + IfThen(Result = '', '', ' · ') + Tr('espera tu respuesta');
end;

function Leer(const AEncargo: TEncargo): TEncargoJornada;
var
  LDicho: TContrasteDicho;
  LUltimo: TEncargo;
begin
  Result := Default(TEncargoJornada);
  Result.Encargo := AEncargo;
  Result.Commits := TEncargos.Commits(AEncargo.Id);
  Result.Tokens := TEncargoTokens.DeEncargo(AEncargo.Id);
  if Length(Result.Tokens) = 0 then
    Result.ContadoEn := TEncargoTokens.ContadoEn(AEncargo.Id);
  if AEncargo.Fin = '' then
    Exit;
  if AEncargo.TotalFallos > 0 then
    Result.Fallando := TAtencion.QuedoFallando(AEncargo);
  Result.EsperaRespuesta := (AEncargo.Estado = TEncargos.Cerrado) and TAtencion.AcabaPreguntando(AEncargo.Respuesta) and
    TEncargos.DeSesion(AEncargo.Sesion, '', LUltimo) and (LUltimo.Id = AEncargo.Id);
  for LDicho in TContrasteEncargo.DeEncargo(AEncargo) do
    if LDicho.Avisa then
      Result.Dudas := Result.Dudas + [LDicho];
end;

class function TJornadas.Entre(const ADesde, AHasta, ATrabajo: string): TJornada;
var
  LFiltro: TFiltroEncargos;
  LEncargos: TArray<TEncargo>;
  LUno: TEncargoJornada;
  LArchivo: TArchivoEncargo;
  LTodos: TDictionary<string, Boolean>;
  LPorGrupo: TObjectDictionary<string, TDictionary<string, Boolean>>;
  LIndices: TDictionary<string, Integer>;
  LTrabajo: string;
  I, LGrupo: Integer;
begin
  Result := Default(TJornada);
  LFiltro := Default(TFiltroEncargos);
  LFiltro.Trabajo := ATrabajo;
  LFiltro.Desde := ADesde;
  LFiltro.Hasta := AHasta;
  LFiltro.Limite := TEncargos.MaxListado;
  LEncargos := TEncargos.Listar(LFiltro);
  Result.TotalEncargos := Integer(Length(LEncargos));
  Result.HayMas := Result.TotalEncargos = TEncargos.MaxListado;
  LTodos := TDictionary<string, Boolean>.Create;
  LPorGrupo := TObjectDictionary<string, TDictionary<string, Boolean>>.Create([doOwnsValues]);
  LIndices := TDictionary<string, Integer>.Create;
  try
    for I := Result.TotalEncargos - 1 downto 0 do
    begin
      LUno := Leer(LEncargos[I]);
      LTrabajo := LUno.Encargo.Trabajos.Replace(#13, '').Replace(#10, ', ');
      if not LIndices.TryGetValue(LTrabajo, LGrupo) then
      begin
        LGrupo := Integer(Length(Result.Grupos));
        LIndices.Add(LTrabajo, LGrupo);
        SetLength(Result.Grupos, LGrupo + 1);
        Result.Grupos[LGrupo].Trabajo := LTrabajo;
        LPorGrupo.Add(LTrabajo, TDictionary<string, Boolean>.Create);
      end;
      Result.Grupos[LGrupo].Encargos := Result.Grupos[LGrupo].Encargos + [LUno];
      Inc(Result.TotalCommits, Integer(Length(LUno.Commits)));
      if LUno.AMedias then
        Inc(Result.TotalAMedias);
      Result.Grupos[LGrupo].Tokens := TTokens.Sumar(Result.Grupos[LGrupo].Tokens, LUno.Tokens);
      Result.Tokens := TTokens.Sumar(Result.Tokens, LUno.Tokens);
      if (Length(LUno.Tokens) = 0) and (LUno.ContadoEn = 0) and (LUno.Encargo.Fin <> '') then
        Inc(Result.SinTokens);
      for LArchivo in TEncargos.Archivos(LUno.Encargo.Id) do
        if LArchivo.Cambio <> 'confirmado' then
        begin
          LTodos.AddOrSetValue(LArchivo.Ruta.ToLower, True);
          LPorGrupo[LTrabajo].AddOrSetValue(LArchivo.Ruta.ToLower, True);
        end;
    end;
    Result.TotalArchivos := Integer(LTodos.Count);
    for I := 0 to Integer(High(Result.Grupos)) do
      Result.Grupos[I].Archivos := Integer(LPorGrupo[Result.Grupos[I].Trabajo].Count);
  finally
    LIndices.Free;
    LPorGrupo.Free;
    LTodos.Free;
  end;
end;

/// <summary>Para que un texto ajeno no se convierta en formato, enlaces o HTML al abrir el Markdown.</summary>
function Literal(const ATexto: string): string;
const
  Especiales = '\`*_[]<>#|!';
var
  LCaracter: Char;
begin
  Result := '';
  for LCaracter in ATexto do
    if Pos(LCaracter, Especiales) > 0 then
      Result := Result + '\' + LCaracter
    else
      Result := Result + LCaracter;
end;

class function TJornadas.Markdown(const AJornada: TJornada; const ATitulo: string; ASoloHecho: Boolean): string;
var
  LTexto: TStringBuilder;
  LGrupo: TGrupoJornada;
  LUno: TEncargoJornada;
  LCommit: TCommitEncargo;
  LDuda: TContrasteDicho;
begin
  LTexto := TStringBuilder.Create;
  try
    LTexto.Append('# ').Append(Literal(ATitulo)).Append(#10#10);
    if AJornada.TotalEncargos = 0 then
      LTexto.Append(Tr('Ningún encargo en estas fechas.')).Append(#10)
    else
      LTexto.Append(TrF('Encargos: %d · Archivos cambiados: %d · Commits: %d', [AJornada.TotalEncargos, AJornada.TotalArchivos,
        AJornada.TotalCommits])).Append(#10);
    for LGrupo in AJornada.Grupos do
    begin
      LTexto.Append(#10'## ').Append(Literal(LGrupo.Trabajo)).Append(#10#10);
      for LUno in LGrupo.Encargos do
      begin
        LTexto.Append('- **').Append(Copy(LUno.Encargo.Inicio, 1, 16)).Append('** ')
          .Append(Literal(EnCorto(LUno.Encargo.Peticion, 300)));
        if LUno.Encargo.TotalArchivos > 0 then
          LTexto.Append(' — ').Append(TrF('archivos: %d', [LUno.Encargo.TotalArchivos]));
        LTexto.Append(#10);
        for LCommit in LUno.Commits do
          LTexto.Append('  - commit `').Append(Copy(LCommit.CommitGit, 1, 10)).Append('` ').Append(Literal(LCommit.Asunto)).Append(#10);
        if ASoloHecho then
          Continue;
        if LUno.AMedias then
          LTexto.Append('  - ').Append(Tr('A medias:')).Append(' ').Append(Literal(Pendiente(LUno))).Append(#10);
        for LDuda in LUno.Dudas do
          LTexto.Append('  - ').Append(TrF('Dijo «%s».', [Literal(TContrasteEncargo.Nombre(LDuda.Dicho.Clase))])).Append(' ')
            .Append(Literal(TContrasteEncargo.Explicar(LDuda))).Append(#10);
      end;
    end;
    if AJornada.HayMas then
      LTexto.Append(#10).Append(TrF('Solo los últimos %d encargos.', [TEncargos.MaxListado])).Append(#10);
    Result := LTexto.ToString;
  finally
    LTexto.Free;
  end;
end;

end.
