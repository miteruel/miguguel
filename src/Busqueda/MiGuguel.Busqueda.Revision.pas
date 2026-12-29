// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Revision;

interface

type
  /// <summary>Un sitio donde se llama a una rutina: archivo y línea. EnTest marca las llamadas desde tests.</summary>
  TEjemploUso = record
    Ruta: string;
    Linea: Integer;
    EnTest: Boolean;
  end;

  /// <summary>Preguntas concretas que conviene responder antes de dar por bueno un cambio, según la forma de la rutina.</summary>
  TPreguntasRevision = class sealed
  public
    class function Generar(const ANombre, AFirma: string; ALineas: Integer): TArray<string>; static;
    /// <summary>Preguntas de todas las rutinas de los archivos cambiados en la última indexación del trabajo.</summary>
    class function DeCambios(ATrabajo: Integer; ALimite: Integer): TArray<string>; static;
  end;

  /// <summary>Dónde se llama a una rutina: primero las llamadas desde tests, que muestran cómo se usa.</summary>
  TEjemplosUso = class sealed
  public
    class function Buscar(const ANombre: string; ALimite: Integer): TArray<TEjemploUso>; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Rutas,
  MiGuguel.Busqueda.Dificil,
  System.Generics.Collections,
  System.Math,
  System.StrUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Nucleo.Idioma;

const
  RutinasSql = '(''procedure'', ''function'', ''constructor'', ''destructor'')';

/// <summary>El tipo que devuelve la rutina, o vacío si no devuelve nada: lo que va tras los dos puntos, fuera de los parámetros.</summary>
function TipoDevuelto(const AFirma: string): string;
var
  LResto: string;
  I: Integer;
begin
  LResto := Copy(AFirma, LastDelimiter(')', AFirma) + 1, MaxInt);
  I := Pos(':', LResto);
  if I > 0 then
    Result := Trim(Copy(LResto, I + 1, MaxInt))
  else
    Result := '';
end;

class function TPreguntasRevision.Generar(const ANombre, AFirma: string; ALineas: Integer): TArray<string>;
var
  LLista: TList<string>;
  LFirma: string;
begin
  LFirma := LowerCase(AFirma);
  LLista := TList<string>.Create;
  try
    if ALineas > TCodigoDificil.MaxLineasSinPenalizar + 20 then
      LLista.Add(TrF('¿Conviene dividir «%s» (%d líneas)?', [ANombre, ALineas]));
    if ContainsText(LFirma, ' out ') or StartsText('out ', LFirma) or ContainsText(LFirma, '(out ') then
      LLista.Add(TrF('¿Todos los caminos de «%s» asignan sus parámetros out?', [ANombre]));
    // Un tipo de clase en el resultado (TAlgo) puede ser nil y tiene un dueño que lo libera.
    if StartsStr('T', TipoDevuelto(AFirma)) then
      LLista.Add(TrF('¿Puede devolver nil «%s»? ¿Quién libera el objeto que devuelve?', [ANombre]));
    if StartsText('Guardar', ANombre) or StartsText('Eliminar', ANombre) or StartsText('Borrar', ANombre) or
      StartsText('Actualizar', ANombre) then
      LLista.Add(TrF('¿Qué pasa si «%s» falla a mitad? ¿Hay transacción o try/finally?', [ANombre]));
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TPreguntasRevision.DeCambios(ATrabajo: Integer; ALimite: Integer): TArray<string>;
var
  LCambios, LSimbolos: TFDQuery;
  LRutas: TList<string>;
  LVistas: TDictionary<string, Boolean>;
  LLista: TList<string>;
  LRuta, LMinusculas, LNombre, LFirma: string;
  LLineas: Integer;
  LPregunta, LTexto: string;
begin
  LLista := TList<string>.Create;
  LRutas := TList<string>.Create;
  LVistas := TDictionary<string, Boolean>.Create;
  LCambios := TFDQuery.Create(nil);
  LSimbolos := TFDQuery.Create(nil);
  try
    // Antes era un JOIN por LOWER(ruta), que no usa índices: recorría todos los archivos por cada cambio, con el
    // lock tomado. Ahora cada ruta cambiada se busca por ruta_minusculas (con índice), pasada a minúsculas en
    // Pascal como al indexar (lower() de SQLite solo entiende ASCII). Solo lee: va por la conexión de lectura.
    TFabricaConexiones.BloquearLectura;
    try
      LCambios.Connection := TFabricaConexiones.Conexion;
      LCambios.Open('SELECT DISTINCT ruta FROM cambios WHERE trabajo_id = ?', [ATrabajo]);
      while not LCambios.Eof do
      begin
        LRuta := LCambios.Fields[0].AsString;
        LMinusculas := TRutas.Minusculas(LRuta);
        if not LVistas.ContainsKey(LMinusculas) then
        begin
          LVistas.Add(LMinusculas, True);
          LRutas.Add(LRuta);
        end;
        LCambios.Next;
      end;
      LCambios.Close;
      LRutas.Sort;

      LSimbolos.Connection := TFabricaConexiones.Conexion;
      for LRuta in LRutas do
      begin
        if LLista.Count >= ALimite then
          Break;
        LSimbolos.Open('SELECT DISTINCT a.ruta, s.nombre, COALESCE(s.firma, ''''), s.linea_fin - s.linea_inicio + 1 ' +
          'FROM archivos a JOIN simbolos s ON s.archivo_id = a.id ' +
          'WHERE a.ruta_minusculas = ? AND s.tipo IN ' + RutinasSql + ' ORDER BY s.nombre', [TRutas.Minusculas(LRuta)]);
        while not LSimbolos.Eof do
        begin
          LNombre := LSimbolos.Fields[1].AsString;
          LFirma := LSimbolos.Fields[2].AsString;
          LLineas := LSimbolos.Fields[3].AsInteger;
          for LPregunta in TPreguntasRevision.Generar(LNombre, LFirma, LLineas) do
          begin
            // Una rutina tiene dos símbolos, la declaración y la implementación: la misma pregunta se hace una vez.
            LTexto := LSimbolos.Fields[0].AsString + ': ' + LPregunta;
            if LVistas.TryAdd(LTexto, True) then
              LLista.Add(LTexto);
          end;
          LSimbolos.Next;
        end;
        LSimbolos.Close;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    if LLista.Count > ALimite then
      LLista.Count := ALimite;
    Result := LLista.ToArray;
  finally
    LSimbolos.Free;
    LCambios.Free;
    LVistas.Free;
    LRutas.Free;
    LLista.Free;
  end;
end;

class function TEjemplosUso.Buscar(const ANombre: string; ALimite: Integer): TArray<TEjemploUso>;
var
  LConsulta: TFDQuery;
  LLista: TList<TEjemploUso>;
  LEjemplo: TEjemploUso;
begin
  LLista := TList<TEjemploUso>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT a.ruta, r.linea, CASE WHEN a.ruta_minusculas LIKE ''%\tests\%'' THEN 1 ELSE 0 END AS en_test ' +
        'FROM referencias r JOIN archivos a ON a.id = r.archivo_id ' +
        'WHERE r.nombre = ? ORDER BY en_test DESC, a.ruta, r.linea LIMIT ?',
        [LowerCase(ANombre), ALimite]);
      while not LConsulta.Eof do
      begin
        LEjemplo.Ruta := LConsulta.Fields[0].AsString;
        LEjemplo.Linea := LConsulta.Fields[1].AsInteger;
        LEjemplo.EnTest := LConsulta.Fields[2].AsInteger = 1;
        LLista.Add(LEjemplo);
        LConsulta.Next;
      end;
      LConsulta.Close;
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
