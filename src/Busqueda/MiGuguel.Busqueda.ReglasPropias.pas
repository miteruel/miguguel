// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.ReglasPropias;

// Reglas de arquitectura que escribe cada proyecto en reglas-arquitectura.txt, en la raíz del trabajo: una por línea,
// «Desde -> Hacia». Las líneas que empiezan por # son comentarios. «Datos -> Web» prohíbe que una unidad de la capa Datos
// use una de Web. Sin punto, la regla compara con el segundo segmento del nombre (MiGuguel.Datos.X está en Datos); con
// punto, con el prefijo completo (MiGuguel.Nucleo.Datos). Solo lee.

interface

uses
  MiGuguel.Datos.Trabajos;

type
  /// <summary>Una regla del fichero, con su línea para poder señalarla.</summary>
  TReglaPropia = record
    Desde: string;
    Hacia: string;
    Linea: Integer;
  end;

  /// <summary>Una unidad que usa otra, tal como la registra el índice.</summary>
  TParUnidades = record
    Desde: string;
    Hacia: string;
  end;

  /// <summary>Un par de unidades que incumple una regla.</summary>
  TInfraccionPropia = record
    Regla: TReglaPropia;
    UnidadDesde: string;
    UnidadHacia: string;
  end;

  TReglasPropias = class sealed
  public
    /// <summary>Nombre del fichero de reglas, en la raíz del trabajo.</summary>
    class function NombreFichero: string; static;
    /// <summary>Lee las reglas de un texto. AErrores lista las líneas con formato incorrecto.</summary>
    class function Parsear(const ATexto: string; out AErrores: string): TArray<TReglaPropia>; static;
    /// <summary>True si la unidad está cubierta por la regla (sin punto: su capa; con punto: su prefijo).</summary>
    class function Coincide(const ARegla, AUnidad: string): Boolean; static;
    /// <summary>Pares de unidades que incumplen alguna regla. Función pura: no toca la base.</summary>
    class function Infracciones(const AReglas: TArray<TReglaPropia>;
      const APares: TArray<TParUnidades>): TArray<TInfraccionPropia>; static;
    /// <summary>Informe en Markdown del trabajo: reglas leídas e infracciones del índice.</summary>
    class function Informe(const ATrabajo: TTrabajo): string; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.IOUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

const
  MaximoLineasInforme = 200;

/// <summary>Segundo segmento de un nombre con puntos (la capa en MiGuguel); vacío si no lo tiene.</summary>
function SegundoSegmento(const AUnidad: string): string;
var
  LSegmentos: TArray<string>;
begin
  LSegmentos := AUnidad.Split(['.']);
  if Length(LSegmentos) >= 2 then
    Result := LSegmentos[1]
  else
    Result := '';
end;

/// <summary>Pares de unidades del trabajo: quién usa a quién, sin repetir.</summary>
function CargarPares(ATrabajoId: Integer): TArray<TParUnidades>;
var
  LConsulta: TFDQuery;
  LLista: TList<TParUnidades>;
  LPar: TParUnidades;
begin
  LLista := TList<TParUnidades>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT DISTINCT s.nombre, d.unidad FROM dependencias d ' +
      'JOIN archivos a ON a.id = d.archivo_id ' +
      'JOIN simbolos s ON s.archivo_id = d.archivo_id AND s.tipo = ''unit'' ' +
      'WHERE a.trabajo_id = ?', [ATrabajoId]);
    while not LConsulta.Eof do
    begin
      LPar.Desde := LConsulta.Fields[0].AsString;
      LPar.Hacia := LConsulta.Fields[1].AsString;
      LLista.Add(LPar);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    TFabricaConexiones.DesbloquearLectura;
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TReglasPropias.NombreFichero: string;
begin
  Result := 'reglas-arquitectura.txt';
end;

class function TReglasPropias.Parsear(const ATexto: string; out AErrores: string): TArray<TReglaPropia>;
var
  LLineas: TArray<string>;
  LLista: TList<TReglaPropia>;
  LErrores: TStringBuilder;
  LRegla: TReglaPropia;
  LLinea: string;
  I, P: Integer;
begin
  LLista := TList<TReglaPropia>.Create;
  LErrores := TStringBuilder.Create;
  try
    LLineas := ATexto.Replace(#13, '').Split([#10]);
    for I := 0 to Integer(High(LLineas)) do
    begin
      LLinea := Trim(LLineas[I]);
      if (LLinea = '') or LLinea.StartsWith('#') then
        Continue;
      P := Pos('->', LLinea);
      if P = 0 then
      begin
        LErrores.AppendLine(Format('línea %d: falta «->»', [I + 1]));
        Continue;
      end;
      LRegla.Desde := Trim(Copy(LLinea, 1, P - 1));
      LRegla.Hacia := Trim(Copy(LLinea, P + 2, MaxInt));
      LRegla.Linea := I + 1;
      if (LRegla.Desde = '') or (LRegla.Hacia = '') then
      begin
        LErrores.AppendLine(Format('línea %d: falta un lado de «->»', [I + 1]));
        Continue;
      end;
      LLista.Add(LRegla);
    end;
    Result := LLista.ToArray;
    AErrores := Trim(LErrores.ToString);
  finally
    LErrores.Free;
    LLista.Free;
  end;
end;

class function TReglasPropias.Coincide(const ARegla, AUnidad: string): Boolean;
begin
  if Pos('.', ARegla) > 0 then
    Result := SameText(AUnidad, ARegla) or SameText(Copy(AUnidad, 1, Length(ARegla) + 1), ARegla + '.')
  else
    Result := SameText(SegundoSegmento(AUnidad), ARegla);
end;

class function TReglasPropias.Infracciones(const AReglas: TArray<TReglaPropia>;
  const APares: TArray<TParUnidades>): TArray<TInfraccionPropia>;
var
  LLista: TList<TInfraccionPropia>;
  LInfraccion: TInfraccionPropia;
  LPar: TParUnidades;
  LRegla: TReglaPropia;
begin
  LLista := TList<TInfraccionPropia>.Create;
  try
    for LPar in APares do
      for LRegla in AReglas do
        if Coincide(LRegla.Desde, LPar.Desde) and Coincide(LRegla.Hacia, LPar.Hacia) then
        begin
          LInfraccion.Regla := LRegla;
          LInfraccion.UnidadDesde := LPar.Desde;
          LInfraccion.UnidadHacia := LPar.Hacia;
          LLista.Add(LInfraccion);
        end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TReglasPropias.Informe(const ATrabajo: TTrabajo): string;
var
  LRuta, LTexto, LErrores: string;
  LReglas: TArray<TReglaPropia>;
  LInfracciones: TArray<TInfraccionPropia>;
  LTextoInforme: TStringBuilder;
  I: Integer;
begin
  LRuta := IncludeTrailingPathDelimiter(ATrabajo.RutaRaiz) + NombreFichero;
  if not TFile.Exists(LRuta) then
    Exit(TrF('No hay reglas: crea `%s` en la raíz del trabajo, con líneas «Desde -> Hacia» (por ejemplo «Datos -> Web»). ' +
      'Las líneas que empiezan por # son comentarios.', [NombreFichero]));

  LTexto := TFile.ReadAllText(LRuta, TEncoding.UTF8);
  LReglas := Parsear(LTexto, LErrores);
  LInfracciones := Infracciones(LReglas, CargarPares(ATrabajo.Id));

  LTextoInforme := TStringBuilder.Create;
  try
    LTextoInforme.AppendLine('# Reglas de arquitectura: ' + ATrabajo.Nombre);
    LTextoInforme.AppendLine;
    LTextoInforme.AppendLine('Reglas leídas: ' + IntToStr(Length(LReglas)) + '. Infracciones: ' +
      IntToStr(Length(LInfracciones)) + '.');
    if LErrores <> '' then
    begin
      LTextoInforme.AppendLine;
      LTextoInforme.AppendLine('Líneas que no se han podido leer:');
      LTextoInforme.AppendLine(LErrores);
    end;
    if Length(LInfracciones) = 0 then
      LTextoInforme.AppendLine(sLineBreak + 'Ninguna unidad incumple las reglas.')
    else
    begin
      LTextoInforme.AppendLine;
      for I := 0 to Integer(High(LInfracciones)) do
      begin
        if I >= MaximoLineasInforme then
        begin
          LTextoInforme.AppendLine('… y ' + IntToStr(Length(LInfracciones) - MaximoLineasInforme) + ' más.');
          Break;
        end;
        LTextoInforme.AppendLine('- `' + LInfracciones[I].UnidadDesde + '` usa `' + LInfracciones[I].UnidadHacia +
          '` (regla «' + LInfracciones[I].Regla.Desde + ' -> ' + LInfracciones[I].Regla.Hacia +
          '», línea ' + IntToStr(LInfracciones[I].Regla.Linea) + ')');
      end;
    end;
    Result := LTextoInforme.ToString;
  finally
    LTextoInforme.Free;
  end;
end;

end.
