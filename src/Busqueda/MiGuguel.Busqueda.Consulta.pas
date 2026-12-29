// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Consulta;

interface

uses
  System.SysUtils;

type
  TTipoTermino = (ttPalabra, ttFrase, ttPrefijo);

  /// <summary>Un término de búsqueda: palabra, frase exacta o prefijo (palabra*).</summary>
  TTermino = record
    Texto: string;
    Tipo: TTipoTermino;
  end;

  /// <summary>
  /// Consulta analizada. Positivos: cada elemento es un AND; si tiene varios términos es un grupo OR.
  /// Negativos: términos excluidos con '-'. Filtros: el último de cada clave gana.
  /// </summary>
  TConsulta = record
    Positivos: TArray<TArray<TTermino>>;
    Negativos: TArray<TTermino>;
    Raiz: string;
    Dentro: string;
    Path: string;
    Ext: string;
    Archivo: string;
    Carpeta: string;
    Sym: string;
    Tipo: string;
    /// <summary>Fecha mínima de modificación, en el formato de archivos.fecha_modificacion (inclusive). Vacío = sin límite.</summary>
    FechaDesde: string;
    /// <summary>Fecha de modificación estrictamente anterior a este texto (hasta: incluye ese día). Vacío = sin límite.</summary>
    FechaHastaExclusiva: string;
    /// <summary>Tamaño mínimo en bytes (inclusive). 0 = sin límite.</summary>
    TamanoMinimo: Int64;
    /// <summary>Tamaño máximo en bytes, excluido. 0 = sin límite.</summary>
    TamanoMaximoExclusivo: Int64;
    /// <summary>Filtros ignorados por tener un valor no válido, para mostrarlos como aviso.</summary>
    Avisos: TArray<string>;
    /// <summary>Todos los términos libres (positivos) en una lista plana, para resaltar y para nombres.</summary>
    function TerminosLibres: TArray<TTermino>;
    function TieneTextoLibre: Boolean;
    /// <summary>Hay filtros de fecha o de tamaño, que solo se aplican a archivos.</summary>
    function TieneFiltroArchivo: Boolean;
    /// <summary>Solo filtros de nombre: la búsqueda abre directamente Archivos o Carpetas.</summary>
    function SoloNombre: Boolean;
    /// <summary>Aplica el ámbito de la interfaz (raíz y carpeta) cuando la consulta no lo fija.</summary>
    procedure AplicarAmbito(const ARaiz, ACarpeta: string);
  end;

  /// <summary>
  /// Traduce la sintaxis tipo Google: palabras, "frase exacta", -excluir, OR, prefijo*,
  /// y filtros raiz:, dentro:, path:, ext:, archivo:, carpeta:, sym:, tipo:, desde:, hasta:, tam:.
  /// Solo produce datos: el SQL se construye después con parámetros, nunca concatenando texto.
  /// </summary>
  TParserConsulta = class sealed
  public
    class function Analizar(const ATexto: string): TConsulta; static;
    /// <summary>Igual que Analizar, con la fecha de referencia de desde:7d y similares pasada desde fuera.</summary>
    class function AnalizarEn(const ATexto: string; ANow: TDateTime): TConsulta; static;
  end;

implementation

uses
  System.DateUtils,
  System.Generics.Collections,
  MiGuguel.Busqueda.FiltrosExtra;

type
  TFiltro = (fNinguno, fRaiz, fDentro, fPath, fExt, fArchivo, fCarpeta, fSym, fTipo, fDesde, fHasta, fTam);

function TConsulta.TerminosLibres: TArray<TTermino>;
var
  LLista: TList<TTermino>;
  LGrupo: TArray<TTermino>;
  LTermino: TTermino;
begin
  LLista := TList<TTermino>.Create;
  try
    for LGrupo in Positivos do
      for LTermino in LGrupo do
        LLista.Add(LTermino);
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

function TConsulta.TieneTextoLibre: Boolean;
begin
  Result := Length(Positivos) > 0;
end;

function TConsulta.TieneFiltroArchivo: Boolean;
begin
  Result := (FechaDesde <> '') or (FechaHastaExclusiva <> '') or (TamanoMinimo > 0) or
    (TamanoMaximoExclusivo > 0);
end;

function TConsulta.SoloNombre: Boolean;
begin
  Result := (not TieneTextoLibre) and ((Archivo <> '') or (Carpeta <> '') or TieneFiltroArchivo);
end;

procedure TConsulta.AplicarAmbito(const ARaiz, ACarpeta: string);
begin
  if (Raiz = '') then
    Raiz := ARaiz;
  if (Dentro = '') then
    Dentro := ACarpeta;
end;

/// <summary>Reconoce la clave de un filtro al inicio de una palabra (raiz:, dentro:...).</summary>
function ClaveFiltro(const APalabra: string; out AFiltro: TFiltro; out AValor: string): Boolean;
var
  LPosicion: Integer;
  LClave: string;
begin
  Result := False;
  LPosicion := APalabra.IndexOf(':');
  if LPosicion <= 0 then
    Exit;
  LClave := LowerCase(APalabra.Substring(0, LPosicion));
  AValor := APalabra.Substring(LPosicion + 1);
  if LClave = 'raiz' then AFiltro := fRaiz
  else if LClave = 'dentro' then AFiltro := fDentro
  else if LClave = 'path' then AFiltro := fPath
  else if LClave = 'ext' then AFiltro := fExt
  else if LClave = 'archivo' then AFiltro := fArchivo
  else if LClave = 'carpeta' then AFiltro := fCarpeta
  else if LClave = 'sym' then AFiltro := fSym
  else if LClave = 'tipo' then AFiltro := fTipo
  else if LClave = 'desde' then AFiltro := fDesde
  else if LClave = 'hasta' then AFiltro := fHasta
  else if LClave = 'tam' then AFiltro := fTam
  else
    Exit;
  Result := True;
end;

class function TParserConsulta.Analizar(const ATexto: string): TConsulta;
begin
  Result := AnalizarEn(ATexto, Now);
end;

class function TParserConsulta.AnalizarEn(const ATexto: string; ANow: TDateTime): TConsulta;
var
  LPos, LN: Integer;
  LPositivos: TList<TArray<TTermino>>;
  LNegativos: TList<TTermino>;
  LAvisos: TList<string>;
  LNuevo: TTermino;
  LPendienteOr: Boolean;
  LNegar: Boolean;
  LPalabra, LValor: string;
  LFiltro: TFiltro;
  LFiltroValido: Boolean;
  LFechaInicio, LFechaFin: TDateTime;
  LRango: TRangoTamano;

  procedure Agregar(const ATermino: TTermino; ANegado: Boolean);
  var
    LUltimo: TArray<TTermino>;
  begin
    if ANegado then
    begin
      LNegativos.Add(ATermino);
      Exit;
    end;
    if LPendienteOr and (LPositivos.Count > 0) then
    begin
      // "a OR b": el último elemento y este forman un grupo OR.
      LUltimo := LPositivos[LPositivos.Count - 1];
      LPositivos[LPositivos.Count - 1] := LUltimo + [ATermino];
      LPendienteOr := False;
    end
    else
      LPositivos.Add([ATermino]);
  end;

  /// <summary>Un filtro con valor no válido se ignora y se avisa, en vez de romper la búsqueda.</summary>
  procedure Avisar(const APalabra, AAyuda: string);
  begin
    LAvisos.Add('Filtro ignorado: ' + APalabra + ' (' + AAyuda + ')');
  end;

  function LeerEntreComillas(var APos: Integer): string;
  // APos apunta a la comilla de apertura; deja APos después de la de cierre (o al final).
  var
    LFin: Integer;
  begin
    Inc(APos);
    LFin := APos;
    while (LFin <= LN) and (ATexto[LFin] <> '"') do
      Inc(LFin);
    Result := ATexto.Substring(APos - 1, LFin - APos);
    APos := LFin + 1;
  end;

  function LeerPalabra(var APos: Integer): string;
  // Dentro de comillas los espacios forman parte de la palabra: dentro:"C:\mi carpeta".
  var
    LFin: Integer;
    LEntreComillas: Boolean;
  begin
    LFin := APos;
    LEntreComillas := False;
    while (LFin <= LN) and (LEntreComillas or (ATexto[LFin] > ' ')) do
    begin
      if ATexto[LFin] = '"' then
        LEntreComillas := not LEntreComillas;
      Inc(LFin);
    end;
    Result := ATexto.Substring(APos - 1, LFin - APos);
    APos := LFin;
  end;

begin
  Result := Default(TConsulta);
  LPositivos := TList<TArray<TTermino>>.Create;
  LNegativos := TList<TTermino>.Create;
  LAvisos := TList<string>.Create;
  try
    LN := Length(ATexto);
    LPos := 1;
    LPendienteOr := False;
    while LPos <= LN do
    begin
      if ATexto[LPos] <= ' ' then
      begin
        Inc(LPos);
        Continue;
      end;

      LNegar := ATexto[LPos] = '-';
      if LNegar then
        Inc(LPos);
      if (LPos > LN) then
        Break;

      if ATexto[LPos] = '"' then
      begin
        LValor := LeerEntreComillas(LPos);
        if LValor <> '' then
        begin
          LNuevo.Texto := LValor;
          LNuevo.Tipo := ttFrase;
          Agregar(LNuevo, LNegar);
        end;
        Continue;
      end;

      LPalabra := LeerPalabra(LPos);

      // Filtro clave:valor, con el valor opcionalmente entre comillas (dentro:"C:\mi carpeta").
      LFiltroValido := ClaveFiltro(LPalabra, LFiltro, LValor);
      if LFiltroValido then
      begin
        if (LValor = '') and (LPos <= LN) and (ATexto[LPos] = '"') then
          LValor := LeerEntreComillas(LPos)
        else if LValor.StartsWith('"') then
          LValor := LValor.Substring(1).TrimRight(['"']);
        case LFiltro of
          fRaiz: Result.Raiz := LValor;
          fDentro: Result.Dentro := LValor;
          fPath: Result.Path := LValor;
          fExt: Result.Ext := LowerCase(LValor.TrimLeft(['.']));
          fArchivo: Result.Archivo := LValor;
          fCarpeta: Result.Carpeta := LValor;
          fSym: Result.Sym := LValor;
          fTipo: Result.Tipo := LValor;
          fDesde:
          begin
            if InterpretarFecha(LValor, ANow, LFechaInicio, LFechaFin) then
              Result.FechaDesde := FechaComoTexto(LFechaInicio)
            else
              Avisar(LPalabra, 'use AAAA-MM-DD, AAAA-MM o una relativa: 7d, 2w, 3m, 1y');
          end;
          fHasta:
          begin
            if InterpretarFecha(LValor, ANow, LFechaInicio, LFechaFin) then
              Result.FechaHastaExclusiva := FechaComoTexto(LFechaFin)
            else
              Avisar(LPalabra, 'use AAAA-MM-DD, AAAA-MM o una relativa: 7d, 2w, 3m, 1y');
          end;
          fTam:
          begin
            if InterpretarTamano(LValor, LRango) then
            begin
              if LRango.Minimo > 0 then
                Result.TamanoMinimo := LRango.Minimo;
              if LRango.MaximoExclusivo > 0 then
                Result.TamanoMaximoExclusivo := LRango.MaximoExclusivo;
            end
            else
              Avisar(LPalabra, 'use un número con k, m o g opcional, por ejemplo tam:>100k o tam:<2m');
          end;
        end;
        Continue;
      end;

      if LPalabra = 'OR' then
      begin
        LPendienteOr := True;
        Continue;
      end;
      if LPalabra = 'AND' then
        Continue;

      if LPalabra.EndsWith('*') and (Length(LPalabra) > 1) then
      begin
        LNuevo.Texto := LPalabra.Substring(0, Length(LPalabra) - 1);
        LNuevo.Tipo := ttPrefijo;
      end
      else
      begin
        LNuevo.Texto := LPalabra;
        LNuevo.Tipo := ttPalabra;
      end;
      Agregar(LNuevo, LNegar);
    end;

    Result.Positivos := LPositivos.ToArray;
    Result.Negativos := LNegativos.ToArray;
    Result.Avisos := LAvisos.ToArray;
  finally
    LAvisos.Free;
    LNegativos.Free;
    LPositivos.Free;
  end;
end;

end.
