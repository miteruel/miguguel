// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Arbol;

interface

type
  /// <summary>Una carpeta indexada tal como la muestra el navegador (/explorar).</summary>
  TCarpetaArbol = record
    Id: Integer;
    Nombre: string;
    Ruta: string;
    /// <summary>Archivos que están directamente en la carpeta.</summary>
    Directos: Integer;
    /// <summary>Archivos de la carpeta y de todas sus subcarpetas.</summary>
    Total: Integer;
  end;

  /// <summary>Un trabajo (raíz) con su carpeta raíz indexada. Id = 0 si todavía no tiene carpetas.</summary>
  TRaizArbol = record
    TrabajoId: Integer;
    Nombre: string;
    RutaRaiz: string;
    Carpeta: TCarpetaArbol;
  end;

  /// <summary>Un archivo de una carpeta, para la lista del navegador.</summary>
  TArchivoArbol = record
    Id: Integer;
    Nombre: string;
    Tamano: Int64;
  end;

  /// <summary>
  /// Consultas del navegador de carpetas (/explorar). Cada método toma el lock de la conexión compartida
  /// y usa su propio TFDQuery. El total de una carpeta es la suma de carpetas.num_archivos de su subárbol
  /// (ruta_minusculas = ruta o empieza por ruta + '\'), así no hace falta recorrer la tabla archivos.
  /// </summary>
  TArbolExplorar = class sealed
  public
    /// <summary>Todos los trabajos, por nombre, con su carpeta raíz y su total.</summary>
    class function Raices: TArray<TRaizArbol>; static;
    /// <summary>Datos de una carpeta por id. False si no existe en el índice.</summary>
    class function Carpeta(AId: Integer; out ACarpeta: TCarpetaArbol): Boolean; static;
    /// <summary>Subcarpetas directas de AIdPadre, por nombre, con sus totales recursivos.</summary>
    class function Hijas(AIdPadre: Integer): TArray<TCarpetaArbol>; static;
    /// <summary>
    /// Archivos directos de la carpeta, por nombre. Devuelve como mucho ALimite; AHayMas indica si hay más.
    /// </summary>
    class function Archivos(AIdCarpeta, ALimite: Integer; out AHayMas: Boolean): TArray<TArchivoArbol>; static;
    /// <summary>Archivos de la carpeta y de todas sus subcarpetas. 0 si el id no existe.</summary>
    class function TotalRecursivo(AIdCarpeta: Integer): Integer; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

/// <summary>
/// Condición SQL: la carpeta AContada (alias) es ARaiz (alias) o está dentro de ella. Se usa en subconsultas
/// correlacionadas. No usa LIKE: ruta_minusculas tiene índice único y todas las rutas del subárbol de «P»
/// están entre «P\» (incluida) y «P]» (excluida), así que basta un rango sobre ese índice. Con LIKE, cada
/// subconsulta recorría toda la tabla carpetas (unos 700 ms para 25 hijas con 5.500 carpetas). Tampoco se
/// filtra por trabajo_id: ruta_minusculas es único en toda la tabla y el planificador elegía el índice de
/// trabajo_id (recorrido completo del trabajo, 166 ms) en vez del rango (2 ms).
/// </summary>
function CondicionSubarbol(const AContada, ARaiz: string): string;
begin
  Result := '(' + AContada + '.ruta_minusculas = ' + ARaiz + '.ruta_minusculas OR (' +
    AContada + '.ruta_minusculas >= ' + ARaiz + '.ruta_minusculas || ''\'' AND ' +
    AContada + '.ruta_minusculas < ' + ARaiz + '.ruta_minusculas || '']''))';
end;

class function TArbolExplorar.Raices: TArray<TRaizArbol>;
var
  LConsulta: TFDQuery;
  LLista: TList<TRaizArbol>;
  LRaiz: TRaizArbol;
  LCarpetaId: Integer;
  I: Integer;
begin
  LLista := TList<TRaizArbol>.Create;
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LConsulta.Open('SELECT t.id, t.nombre, t.ruta_raiz, ' +
          '(SELECT MIN(c.id) FROM carpetas c WHERE c.trabajo_id = t.id AND c.carpeta_padre_id IS NULL) ' +
          'FROM trabajos t WHERE t.visible = 1 ORDER BY t.nombre COLLATE NOCASE');
        while not LConsulta.Eof do
        begin
          LRaiz := Default(TRaizArbol);
          LRaiz.TrabajoId := LConsulta.Fields[0].AsInteger;
          LRaiz.Nombre := LConsulta.Fields[1].AsString;
          LRaiz.RutaRaiz := LConsulta.Fields[2].AsString;
          LCarpetaId := 0;
          if not LConsulta.Fields[3].IsNull then
            LCarpetaId := LConsulta.Fields[3].AsInteger;
          LRaiz.Carpeta.Id := LCarpetaId;
          LLista.Add(LRaiz);
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;

      // Con el lock tomado (es recursivo): la carpeta y su total de cada raíz.
      for I := 0 to Integer(LLista.Count) - 1 do
      begin
        LRaiz := LLista[I];
        if LRaiz.Carpeta.Id > 0 then
          Carpeta(LRaiz.Carpeta.Id, LRaiz.Carpeta);
        LLista[I] := LRaiz;
      end;
    finally
      TFabricaConexiones.Desbloquear;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TArbolExplorar.Carpeta(AId: Integer; out ACarpeta: TCarpetaArbol): Boolean;
var
  LConsulta: TFDQuery;
begin
  ACarpeta := Default(TCarpetaArbol);
  Result := False;
  if AId <= 0 then
    Exit;
  TFabricaConexiones.Bloquear;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT id, nombre, ruta, num_archivos FROM carpetas WHERE id = ?', [AId]);
      if not LConsulta.Eof then
      begin
        ACarpeta.Id := LConsulta.Fields[0].AsInteger;
        ACarpeta.Nombre := LConsulta.Fields[1].AsString;
        ACarpeta.Ruta := LConsulta.Fields[2].AsString;
        ACarpeta.Directos := LConsulta.Fields[3].AsInteger;
        Result := True;
      end;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;
    if Result then
      ACarpeta.Total := TotalRecursivo(AId);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TArbolExplorar.Hijas(AIdPadre: Integer): TArray<TCarpetaArbol>;
var
  LConsulta: TFDQuery;
  LLista: TList<TCarpetaArbol>;
  LCarpeta: TCarpetaArbol;
begin
  LLista := TList<TCarpetaArbol>.Create;
  try
    if AIdPadre > 0 then
    begin
      TFabricaConexiones.Bloquear;
      try
        LConsulta := TFDQuery.Create(nil);
        try
          LConsulta.Connection := TFabricaConexiones.Conexion;
          LConsulta.Open(
            'SELECT h.id, h.nombre, h.ruta, h.num_archivos, ' +
            '(SELECT COALESCE(SUM(d.num_archivos), 0) FROM carpetas d ' +
            ' WHERE ' + CondicionSubarbol('d', 'h') + ') ' +
            'FROM carpetas h WHERE h.carpeta_padre_id = ? ORDER BY h.nombre COLLATE NOCASE',
            [AIdPadre]);
          while not LConsulta.Eof do
          begin
            LCarpeta := Default(TCarpetaArbol);
            LCarpeta.Id := LConsulta.Fields[0].AsInteger;
            LCarpeta.Nombre := LConsulta.Fields[1].AsString;
            LCarpeta.Ruta := LConsulta.Fields[2].AsString;
            LCarpeta.Directos := LConsulta.Fields[3].AsInteger;
            LCarpeta.Total := LConsulta.Fields[4].AsInteger;
            LLista.Add(LCarpeta);
            LConsulta.Next;
          end;
          LConsulta.Close;
        finally
          LConsulta.Free;
        end;
      finally
        TFabricaConexiones.Desbloquear;
      end;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TArbolExplorar.Archivos(AIdCarpeta, ALimite: Integer; out AHayMas: Boolean): TArray<TArchivoArbol>;
var
  LConsulta: TFDQuery;
  LLista: TList<TArchivoArbol>;
  LArchivo: TArchivoArbol;
begin
  AHayMas := False;
  LLista := TList<TArchivoArbol>.Create;
  try
    if (AIdCarpeta > 0) and (ALimite > 0) then
    begin
      TFabricaConexiones.Bloquear;
      try
        LConsulta := TFDQuery.Create(nil);
        try
          LConsulta.Connection := TFabricaConexiones.Conexion;
          // Se piden ALimite + 1 filas para saber si hay más. El límite es un entero literal.
          LConsulta.Open('SELECT id, nombre, tamano FROM archivos WHERE carpeta_id = ? ' +
            'ORDER BY nombre COLLATE NOCASE LIMIT ' + IntToStr(ALimite + 1), [AIdCarpeta]);
          while not LConsulta.Eof do
          begin
            if LLista.Count >= ALimite then
            begin
              AHayMas := True;
              Break;
            end;
            LArchivo.Id := LConsulta.Fields[0].AsInteger;
            LArchivo.Nombre := LConsulta.Fields[1].AsString;
            LArchivo.Tamano := LConsulta.Fields[2].AsLargeInt;
            LLista.Add(LArchivo);
            LConsulta.Next;
          end;
          LConsulta.Close;
        finally
          LConsulta.Free;
        end;
      finally
        TFabricaConexiones.Desbloquear;
      end;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TArbolExplorar.TotalRecursivo(AIdCarpeta: Integer): Integer;
var
  LConsulta: TFDQuery;
begin
  Result := 0;
  if AIdCarpeta <= 0 then
    Exit;
  TFabricaConexiones.Bloquear;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT COALESCE(SUM(d.num_archivos), 0) FROM carpetas p ' +
        'JOIN carpetas d ON ' + CondicionSubarbol('d', 'p') + ' ' +
        'WHERE p.id = ?', [AIdCarpeta]);
      if not LConsulta.Eof then
        Result := LConsulta.Fields[0].AsInteger;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

end.
