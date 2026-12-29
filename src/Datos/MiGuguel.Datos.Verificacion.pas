// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Verificacion;

interface

type
  /// <summary>
  /// Compara la base de datos real con la que producen las migraciones desde cero. Si hay una tabla o una columna que
  /// no coincide, una migración se ha saltado o se ha editado una versión ya publicada.
  /// </summary>
  TVerificacionEsquema = class sealed
  public
    /// <summary>«tabla» y «tabla.columna» de cada tabla de usuario, en minúsculas y ordenadas.</summary>
    class function Elementos(const ATablas: TArray<string>; const AColumnas: TArray<string>): TArray<string>; static;
    /// <summary>Lo que falta («falta: …») o sobra («sobra: …») en AReal respecto a AEsperado.</summary>
    class function Diferencias(const AEsperado, AReal: TArray<string>): TArray<string>; static;
    /// <summary>Diferencias entre la base abierta y la que crean las migraciones en memoria. Vacío si coinciden.</summary>
    class function Verificar: TArray<string>; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones;

/// <summary>Tablas de usuario de una conexión: sin las internas de SQLite, las de FTS5 y las de sqlite-vec.</summary>
procedure LeerEsquema(AConexion: TFDConnection; out ATablas, AColumnas: TArray<string>);
var
  LTablas: TList<string>;
  LColumnas: TList<string>;
  LConsulta: TFDQuery;
  LNombre: string;
begin
  LTablas := TList<string>.Create;
  LColumnas := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := AConexion;
    LConsulta.Open('SELECT name FROM sqlite_master WHERE type = ''table'' AND name NOT LIKE ''sqlite_%'' ' +
      'AND name NOT LIKE ''%_fts%'' AND name NOT LIKE ''vec_%''');
    while not LConsulta.Eof do
    begin
      LTablas.Add(LowerCase(LConsulta.Fields[0].AsString));
      LConsulta.Next;
    end;
    LConsulta.Close;
    for LNombre in LTablas do
    begin
      // Los nombres salen de sqlite_master, no del usuario: concatenarlos en PRAGMA es seguro.
      LConsulta.Open('PRAGMA table_info(' + LNombre + ')');
      while not LConsulta.Eof do
      begin
        LColumnas.Add(LNombre + '.' + LowerCase(LConsulta.Fields[1].AsString));
        LConsulta.Next;
      end;
      LConsulta.Close;
    end;
    ATablas := LTablas.ToArray;
    AColumnas := LColumnas.ToArray;
  finally
    LConsulta.Free;
    LColumnas.Free;
    LTablas.Free;
  end;
end;

class function TVerificacionEsquema.Elementos(const ATablas: TArray<string>; const AColumnas: TArray<string>): TArray<string>;
var
  LLista: TList<string>;
  LTabla, LColumna: string;
begin
  LLista := TList<string>.Create;
  try
    for LTabla in ATablas do
      LLista.Add(LowerCase(LTabla));
    for LColumna in AColumnas do
      LLista.Add(LowerCase(LColumna));
    LLista.Sort(TComparer<string>.Construct(
      function(const A, B: string): Integer
      begin
        Result := CompareStr(A, B);
      end));
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TVerificacionEsquema.Diferencias(const AEsperado, AReal: TArray<string>): TArray<string>;
var
  LConjuntoEsperado, LConjuntoReal: TDictionary<string, Boolean>;
  LLista: TList<string>;
  LElemento: string;
begin
  LConjuntoEsperado := TDictionary<string, Boolean>.Create;
  LConjuntoReal := TDictionary<string, Boolean>.Create;
  LLista := TList<string>.Create;
  try
    for LElemento in AEsperado do
      LConjuntoEsperado.AddOrSetValue(LowerCase(LElemento), True);
    for LElemento in AReal do
      LConjuntoReal.AddOrSetValue(LowerCase(LElemento), True);
    for LElemento in LConjuntoEsperado.Keys do
      if not LConjuntoReal.ContainsKey(LElemento) then
        LLista.Add('falta: ' + LElemento);
    for LElemento in LConjuntoReal.Keys do
      if not LConjuntoEsperado.ContainsKey(LElemento) then
        LLista.Add('sobra: ' + LElemento);
    LLista.Sort;
    Result := LLista.ToArray;
  finally
    LLista.Free;
    LConjuntoReal.Free;
    LConjuntoEsperado.Free;
  end;
end;

class function TVerificacionEsquema.Verificar: TArray<string>;
var
  LRealTablas, LRealColumnas: TArray<string>;
  LEsperadoTablas, LEsperadoColumnas: TArray<string>;
  LMemoria: TFDConnection;
begin
  TFabricaConexiones.Bloquear;
  try
    LeerEsquema(TFabricaConexiones.Conexion, LRealTablas, LRealColumnas);
  finally
    TFabricaConexiones.Desbloquear;
  end;

  // La referencia es una base nueva en memoria a la que se le aplican todas las migraciones.
  LMemoria := TFabricaConexiones.CrearConexion(':memory:');
  try
    TMigraciones.Aplicar(LMemoria);
    LeerEsquema(LMemoria, LEsperadoTablas, LEsperadoColumnas);
  finally
    LMemoria.Free;
  end;

  Result := Diferencias(Elementos(LEsperadoTablas, LEsperadoColumnas), Elementos(LRealTablas, LRealColumnas));
end;

end.
