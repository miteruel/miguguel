// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.ImpactoCambios;

interface

uses
  MiGuguel.Busqueda.Impacto;

type
  /// <summary>Una rutina de un archivo cambiado, con lo que el índice sabe de ella.</summary>
  TRutinaCambiada = record
    /// <summary>Nombre calificado (TFactura.Calcular) o simple si no tiene clase.</summary>
    Nombre: string;
    Archivo: string;
    Linea: Integer;
    /// <summary>Usos en código y en tests, según el último indexado. Definiciones = 0 si la rutina es nueva.</summary>
    Impacto: TImpacto;
    /// <summary>Rutas de los archivos de test que la nombran (hasta cinco).</summary>
    Tests: TArray<string>;
  end;

  /// <summary>
  /// Impacto de archivos editados que aún no están indexados. Lee cada .pas del disco, saca sus rutinas con el
  /// analizador de Pascal y cruza cada una con el índice: quién la usa y qué tests la nombran. El propio índice
  /// no se toca. Las cifras de uso vienen de la última indexación; las referencias del archivo editado pueden
  /// estar desfasadas hasta que se reindexe.
  /// </summary>
  TImpactoCambios = class sealed
  public const
    MaxRutinas = 200;
    MaxTestsPorRutina = 5;
  public
    /// <summary>ARutas: archivos .pas ya comprobados (dentro de la raíz del trabajo y existentes).</summary>
    class function Calcular(const ARutas: TArray<string>): TArray<TRutinaCambiada>; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.IOUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Indexador.Codificacion,
  MiGuguel.Parsers.Interfaz,
  MiGuguel.Parsers.Registro;

/// <summary>True si el símbolo es una rutina (procedure, function, constructor o destructor).</summary>
function EsRutina(const ASimbolo: TSimboloAnalizado): Boolean;
begin
  Result := SameText(ASimbolo.Tipo, 'procedure') or SameText(ASimbolo.Tipo, 'function') or
    SameText(ASimbolo.Tipo, 'constructor') or SameText(ASimbolo.Tipo, 'destructor');
end;

/// <summary>Nombre que se busca en el índice: calificado si la rutina tiene clase.</summary>
function NombreBuscado(const ASimbolo: TSimboloAnalizado): string;
begin
  if ASimbolo.Padre <> '' then
    Result := ASimbolo.Padre + '.' + ASimbolo.Nombre
  else
    Result := ASimbolo.Nombre;
end;

/// <summary>Líneas que ocupa el símbolo: una declaración ocupa 0, una implementación con cuerpo, más.</summary>
function Cuerpo(const ASimbolo: TSimboloAnalizado): Integer;
begin
  Result := ASimbolo.LineaFin - ASimbolo.LineaInicio;
end;

/// <summary>Hasta MaxTestsPorRutina archivos de test que nombran la rutina (solo lectura, con su propio TFDQuery).</summary>
function TestsQueLaNombran(const ANombre: string): TArray<string>;
var
  LConsulta: TFDQuery;
  LLista: TList<string>;
  LSimple: string;
  LPunto: Integer;
begin
  LLista := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    // referencias guarda el identificador sin clase: se busca el último tramo del nombre calificado.
    LSimple := LowerCase(ANombre);
    LPunto := LastDelimiter('.', LSimple);
    if LPunto > 0 then
      LSimple := Copy(LSimple, LPunto + 1, MaxInt);
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT DISTINCT a.ruta FROM referencias r JOIN archivos a ON a.id = r.archivo_id ' +
        'WHERE r.nombre = ? AND a.ruta_minusculas LIKE ''%\tests\%'' ORDER BY a.ruta LIMIT ?',
        [LSimple, TImpactoCambios.MaxTestsPorRutina]);
      while not LConsulta.Eof do
      begin
        LLista.Add(ExtractFileName(LConsulta.Fields[0].AsString));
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

class function TImpactoCambios.Calcular(const ARutas: TArray<string>): TArray<TRutinaCambiada>;
var
  LLista: TList<TRutinaCambiada>;
  LRegistro: TRegistroAnalizadores;
  LAnalizador: IAnalizadorArchivo;
  LAnalisis: TResultadoAnalisis;
  LRuta, LTexto, LClave: string;
  LBytes: TBytes;
  LRutina: TRutinaCambiada;
  LMejor: TDictionary<string, Integer>;
  I: Integer;
begin
  LLista := TList<TRutinaCambiada>.Create;
  try
    for LRuta in ARutas do
    begin
      // Leer y analizar fuera de cualquier cerrojo: es lo lento y no toca la base.
      LBytes := TFile.ReadAllBytes(LRuta);
      TDetectorCodificacion.Detectar(LBytes, LTexto);
      LRegistro := CrearRegistroPorDefecto;
      try
        LAnalizador := LRegistro.Obtener('pas');
        LAnalisis := LAnalizador.Analizar(LTexto);
      finally
        LRegistro.Free;
      end;

      // Una rutina aparece dos veces: su declaración (en interface) y su implementación. Se queda la que tiene
      // cuerpo, que es la que cambia de verdad. La clave incluye la firma para no fundir sobrecargas.
      LMejor := TDictionary<string, Integer>.Create;
      try
        for I := 0 to Integer(Length(LAnalisis.Simbolos)) - 1 do
        begin
          if not EsRutina(LAnalisis.Simbolos[I]) then
            Continue;
          LClave := LowerCase(NombreBuscado(LAnalisis.Simbolos[I]) + '|' + LAnalisis.Simbolos[I].Firma);
          if (not LMejor.ContainsKey(LClave)) or
            (Cuerpo(LAnalisis.Simbolos[I]) > Cuerpo(LAnalisis.Simbolos[LMejor[LClave]])) then
            LMejor.AddOrSetValue(LClave, I);
        end;

        for I := 0 to Integer(Length(LAnalisis.Simbolos)) - 1 do
        begin
          if not EsRutina(LAnalisis.Simbolos[I]) then
            Continue;
          if LLista.Count >= MaxRutinas then
            Break;
          LClave := LowerCase(NombreBuscado(LAnalisis.Simbolos[I]) + '|' + LAnalisis.Simbolos[I].Firma);
          if LMejor[LClave] <> I then
            Continue;

          LRutina := Default(TRutinaCambiada);
          LRutina.Nombre := NombreBuscado(LAnalisis.Simbolos[I]);
          LRutina.Archivo := LRuta;
          LRutina.Linea := LAnalisis.Simbolos[I].LineaInicio;
          // Si no hay definición en el índice, la rutina es nueva o el índice va por detrás: se marca como tal.
          LRutina.Impacto := TAnalisisImpacto.Calcular(LRutina.Nombre);
          LRutina.Tests := TestsQueLaNombran(LRutina.Nombre);
          LLista.Add(LRutina);
        end;
      finally
        LMejor.Free;
      end;
    end;

    // Primero las que más usos tienen: son las que hay que mirar antes.
    LLista.Sort(TComparer<TRutinaCambiada>.Construct(
      function(const A, B: TRutinaCambiada): Integer
      begin
        Result := (B.Impacto.UsosCodigo + B.Impacto.UsosTests) - (A.Impacto.UsosCodigo + A.Impacto.UsosTests);
      end));
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

end.
