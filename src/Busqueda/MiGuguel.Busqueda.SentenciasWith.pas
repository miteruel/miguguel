// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.SentenciasWith;

// Las sentencias with de un trabajo (página /sentencias-with): lee del disco los archivos Delphi del índice, sin vendor\, y pone
// primero las que más cuesta leer. Solo lee. No guarda nada: cada petición mira los archivos como están.

interface

uses
  MiGuguel.Datos.Trabajos,
  MiGuguel.Parsers.Pascal.SentenciasWith;

type
  TWithEncontrado = record
    ArchivoId: Integer;
    Ruta: string;
    Sentencia: TSentenciaWith;
  end;

  TWithPorArchivo = record
    ArchivoId: Integer;
    Ruta: string;
    Cuantos: Integer;
    /// <summary>Los que están dentro de otro o abren varios objetos.</summary>
    Mezclan: Integer;
  end;

  TInformeWith = record
    /// <summary>Todas, primero las que más cuesta leer: más adentro, más objetos, más líneas.</summary>
    Sentencias: TArray<TWithEncontrado>;
    /// <summary>Un registro por archivo con alguna, de más a menos.</summary>
    Archivos: TArray<TWithPorArchivo>;
    Mezclan: Integer;
    /// <summary>Archivos del índice que no se han podido leer.</summary>
    SinLeer: Integer;
    /// <summary>Sentencias que no están en las listas por ser de una carpeta oculta.</summary>
    Ocultas: Integer;
  end;

  TSentenciasWith = class sealed
  public
    /// <summary>
    /// AArchivoId distinto de 0: solo ese archivo, que tiene que ser del trabajo. Lo que está en una carpeta de AOcultar no sale
    /// en las listas ni en los totales, pero se cuenta en Ocultas.
    /// </summary>
    class function DelTrabajo(const ATrabajo: TTrabajo; AArchivoId: Integer; const AOcultar: TArray<string>): TInformeWith; static;
    /// <summary>Las carpetas de un texto separado por comas: sin blancos, vacías ni barras en los extremos.</summary>
    class function Carpetas(const ATexto: string): TArray<string>; static;
    /// <summary>
    /// True si la ruta, relativa a la raíz del trabajo, pasa por alguna de las carpetas. Cada una es un nombre entero
    /// («libs») o varios seguidos («libs\terceros»), a cualquier altura y sin distinguir mayúsculas.
    /// </summary>
    class function EnCarpeta(const ARelativa: string; const ACarpetas: TArray<string>): Boolean; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Indexador.Codificacion,
  MiGuguel.Nucleo.RutaLarga;

function ArchivosDe(ATrabajoId, AArchivoId: Integer): TArray<TPair<Integer, string>>;
var
  LConsulta: TFDQuery;
  LLista: TList<TPair<Integer, string>>;
begin
  LLista := TList<TPair<Integer, string>>.Create;
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.ParaLeer(TFabricaConexiones.Conexion);
        LConsulta.Open('SELECT id, ruta FROM archivos WHERE trabajo_id = ? AND (? = 0 OR id = ?) ' +
          'AND LOWER(extension) IN (''pas'', ''dpr'', ''dpk'', ''inc'', ''pp'', ''lpr'') ' +
          'AND INSTR(ruta_minusculas, ''\vendor\'') = 0 ORDER BY ruta', [ATrabajoId, AArchivoId, AArchivoId]);
        while not LConsulta.Eof do
        begin
          LLista.Add(TPair<Integer, string>.Create(LConsulta.Fields[0].AsInteger, LConsulta.Fields[1].AsString));
          LConsulta.Next;
        end;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TSentenciasWith.Carpetas(const ATexto: string): TArray<string>;
var
  LParte, LCarpeta: string;
begin
  Result := nil;
  for LParte in ATexto.Split([',']) do
  begin
    LCarpeta := LParte.Trim.Replace('/', '\').Trim(['\', ' ']);
    if LCarpeta <> '' then
      Result := Result + [LCarpeta];
  end;
end;

class function TSentenciasWith.EnCarpeta(const ARelativa: string; const ACarpetas: TArray<string>): Boolean;
var
  LCarpeta: string;
begin
  Result := False;
  for LCarpeta in ACarpetas do
    if ('\' + ARelativa).ToLower.Contains('\' + LCarpeta.ToLower + '\') then
      Exit(True);
end;

class function TSentenciasWith.DelTrabajo(const ATrabajo: TTrabajo; AArchivoId: Integer;
  const AOcultar: TArray<string>): TInformeWith;
var
  LArchivo: TPair<Integer, string>;
  LTexto, LRaiz, LRelativa: string;
  LSentenciasDeArchivo: TArray<TSentenciaWith>;
  LSentencia: TSentenciaWith;
  LEncontrado: TWithEncontrado;
  LResumen: TWithPorArchivo;
  LSentencias: TList<TWithEncontrado>;
  LArchivos: TList<TWithPorArchivo>;
begin
  Result := Default(TInformeWith);
  LRaiz := IncludeTrailingPathDelimiter(ATrabajo.RutaRaiz);
  LSentencias := TList<TWithEncontrado>.Create;
  LArchivos := TList<TWithPorArchivo>.Create;
  try
    // El disco se lee fuera del cerrojo de la base.
    for LArchivo in ArchivosDe(ATrabajo.Id, AArchivoId) do
    begin
      try
        TDetectorCodificacion.DetectarParaLeer(TRutaLarga.LeerBytes(LArchivo.Value), LTexto);
      except
        // Borrado, movido o abierto por otro programa: se cuenta y se dice en la página.
        Inc(Result.SinLeer);
        Continue;
      end;
      LSentenciasDeArchivo := TDetectorWith.Buscar(LTexto);
      LRelativa := LArchivo.Value;
      if LRelativa.StartsWith(LRaiz, True) then
        LRelativa := LRelativa.Substring(Length(LRaiz));
      if EnCarpeta(LRelativa, AOcultar) then
      begin
        Inc(Result.Ocultas, Integer(Length(LSentenciasDeArchivo)));
        Continue;
      end;
      LResumen.ArchivoId := LArchivo.Key;
      LResumen.Ruta := LArchivo.Value;
      LResumen.Cuantos := 0;
      LResumen.Mezclan := 0;
      LEncontrado.ArchivoId := LArchivo.Key;
      LEncontrado.Ruta := LArchivo.Value;
      for LSentencia in LSentenciasDeArchivo do
      begin
        LEncontrado.Sentencia := LSentencia;
        LSentencias.Add(LEncontrado);
        Inc(LResumen.Cuantos);
        if LEncontrado.Sentencia.Mezcla then
          Inc(LResumen.Mezclan);
      end;
      if LResumen.Cuantos > 0 then
        LArchivos.Add(LResumen);
      Inc(Result.Mezclan, LResumen.Mezclan);
    end;
    LSentencias.Sort(TComparer<TWithEncontrado>.Construct(
      function(const A, B: TWithEncontrado): Integer
      begin
        Result := B.Sentencia.Nivel - A.Sentencia.Nivel;
        if Result = 0 then
          Result := B.Sentencia.Cuantos - A.Sentencia.Cuantos;
        if Result = 0 then
          Result := B.Sentencia.Lineas - A.Sentencia.Lineas;
        if Result = 0 then
          Result := CompareText(A.Ruta, B.Ruta);
        if Result = 0 then
          Result := A.Sentencia.Linea - B.Sentencia.Linea;
      end));
    LArchivos.Sort(TComparer<TWithPorArchivo>.Construct(
      function(const A, B: TWithPorArchivo): Integer
      begin
        Result := B.Cuantos - A.Cuantos;
        if Result = 0 then
          Result := CompareText(A.Ruta, B.Ruta);
      end));
    Result.Sentencias := LSentencias.ToArray;
    Result.Archivos := LArchivos.ToArray;
  finally
    LArchivos.Free;
    LSentencias.Free;
  end;
end;

end.
