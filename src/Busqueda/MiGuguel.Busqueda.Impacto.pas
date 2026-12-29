// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Impacto;

interface

type
  /// <summary>Qué pasa si se cambia un identificador: dónde se define, quién lo usa y si hay tests que lo cubran.</summary>
  TImpacto = record
    Nombre: string;
    /// <summary>Archivos que definen el identificador (rutinas, clases, constantes...).</summary>
    Definiciones: Integer;
    /// <summary>Archivos de código que lo usan, sin contar los tests.</summary>
    UsosCodigo: Integer;
    /// <summary>Archivos de tests que lo usan (ruta con \tests\).</summary>
    UsosTests: Integer;
    /// <summary>Rutas de hasta diez archivos de código que lo usan.</summary>
    EjemplosCodigo: TArray<string>;
    /// <summary>Hasta diez .dpr o .dproj que compilan algún archivo que define el identificador (rutas completas).</summary>
    Proyectos: TArray<string>;
    /// <summary>bajo, medio, alto, o desconocido si no está indexado.</summary>
    Riesgo: string;
    /// <summary>Explicación del riesgo en una frase.</summary>
    Motivo: string;
  end;

  TAnalisisImpacto = class sealed
  public
    /// <summary>Acepta un nombre simple o calificado (TFactura.Calcular busca «calcular»).</summary>
    class function Calcular(const ANombre: string): TImpacto; static;
    /// <summary>bajo, medio o alto según cuántos archivos de código lo usan, con la frase que lo explica.</summary>
    class function RiesgoPorUsos(AUsosCodigo: Integer; out AMotivo: string): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.StrUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Idioma;

const
  UmbralRiesgoMedio = 3;
  UmbralRiesgoAlto = 10;
  EjemplosMaximos = 10;

function NombreSimple(const ANombre: string): string;
var
  LPosicion: Integer;
begin
  Result := LowerCase(Trim(ANombre));
  LPosicion := LastDelimiter('.', Result);
  if LPosicion > 0 then
    Result := Copy(Result, LPosicion + 1, MaxInt);
end;

class function TAnalisisImpacto.RiesgoPorUsos(AUsosCodigo: Integer; out AMotivo: string): string;
begin
  if AUsosCodigo >= UmbralRiesgoAlto then
  begin
    Result := 'alto';
    AMotivo := TrF('Lo usan %d archivos de código.', [AUsosCodigo]);
  end
  else if AUsosCodigo >= UmbralRiesgoMedio then
  begin
    Result := 'medio';
    AMotivo := TrF('Lo usan %d archivos de código.', [AUsosCodigo]);
  end
  else
  begin
    Result := 'bajo';
    AMotivo := Tr('Lo usan pocos archivos de código.');
  end;
end;

class function TAnalisisImpacto.Calcular(const ANombre: string): TImpacto;
var
  LConsulta, LUsos: TFDQuery;
  LRutas: TList<string>;
  LRuta: string;
  LTests: Integer;
  LNombre: string;
  LDefinidores, LProyectos: TList<string>;
  LDefinicion, LProyecto: TFDQuery;
  LRutaDefinidora: string;
begin
  Result := Default(TImpacto);
  Result.Nombre := NombreSimple(ANombre);
  if Result.Nombre = '' then
    Exit;
  LDefinidores := TList<string>.Create;
  LProyectos := TList<string>.Create;
  LDefinicion := TFDQuery.Create(nil);
  LProyecto := TFDQuery.Create(nil);

  LTests := 0;
  LNombre := Result.Nombre;
  LRutas := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  LUsos := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LUsos.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT COUNT(DISTINCT s.archivo_id) FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
      'WHERE s.nombre_minusculas = ? AND ' + CondicionTrabajoVisible('a.trabajo_id'), [LNombre]);
    Result.Definiciones := LConsulta.Fields[0].AsInteger;
    LConsulta.Close;

    // Proyectos que compilan algún archivo que define el identificador: se miran las unidades definidoras y, para cada una,
    // los .dpr/.dproj que la registran (proyecto_miembros guarda la ruta completa en minúsculas).
    LDefinicion.Connection := TFabricaConexiones.Conexion;
    LDefinicion.Open('SELECT DISTINCT a.ruta_minusculas FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
      'WHERE s.nombre_minusculas = ? AND ' + CondicionTrabajoVisible('a.trabajo_id') + ' ORDER BY a.ruta_minusculas',
      [LNombre]);
    while not LDefinicion.Eof do
    begin
      LDefinidores.Add(LDefinicion.Fields[0].AsString);
      LDefinicion.Next;
    end;
    LDefinicion.Close;
    for LRutaDefinidora in LDefinidores do
    begin
      if LProyectos.Count >= EjemplosMaximos then
        Break;
      LProyecto.Connection := TFabricaConexiones.Conexion;
      LProyecto.Open('SELECT DISTINCT p.ruta FROM proyecto_miembros m JOIN archivos p ON p.id = m.archivo_id ' +
        'WHERE m.absoluta = ? AND ' + CondicionTrabajoVisible('p.trabajo_id') + ' ORDER BY p.ruta', [LRutaDefinidora]);
      while (not LProyecto.Eof) and (LProyectos.Count < EjemplosMaximos) do
      begin
        if not LProyectos.Contains(LProyecto.Fields[0].AsString) then
          LProyectos.Add(LProyecto.Fields[0].AsString);
        LProyecto.Next;
      end;
      LProyecto.Close;
    end;
    Result.Proyectos := LProyectos.ToArray;

    // Un TFDQuery por consulta con parámetros distintos (CLAUDE.md): reutilizarlo dejó la lista de parámetros vacía.
    // La ruta tal como está en disco (antes salía en minúsculas); el orden y el filtro de tests, sin distinguir.
    LUsos.Open('SELECT a.ruta FROM referencias r JOIN archivos a ON a.id = r.archivo_id ' +
      'WHERE r.nombre = ? AND ' + CondicionTrabajoVisible('a.trabajo_id') + ' GROUP BY a.id ORDER BY a.ruta_minusculas',
      [LNombre]);
    while not LUsos.Eof do
    begin
      LRuta := LUsos.Fields[0].AsString;
      if ContainsText(LRuta, '\tests\') then
        Inc(LTests)
      else
        LRutas.Add(LRuta);
      LUsos.Next;
    end;
    LUsos.Close;
    Result.UsosTests := LTests;
    Result.UsosCodigo := Integer(LRutas.Count);
    Result.EjemplosCodigo := LRutas.ToArray;
    if Length(Result.EjemplosCodigo) > EjemplosMaximos then
      SetLength(Result.EjemplosCodigo, EjemplosMaximos);
  finally
    TFabricaConexiones.Desbloquear;
    LProyecto.Free;
    LDefinicion.Free;
    LProyectos.Free;
    LDefinidores.Free;
    LUsos.Free;
    LConsulta.Free;
    LRutas.Free;
  end;

  if Result.Definiciones = 0 then
  begin
    Result.Riesgo := 'desconocido';
    Result.Motivo := Tr('No hay ninguna definición indexada con ese nombre: puede ser de la RTL o de una librería.');
  end
  else
    Result.Riesgo := RiesgoPorUsos(Result.UsosCodigo, Result.Motivo);
  if (Result.UsosTests = 0) and (Result.Riesgo <> 'bajo') and (Result.Riesgo <> 'desconocido') then
    Result.Motivo := Result.Motivo + ' ' + Tr('No hay tests indexados que lo usen.');
end;

end.
