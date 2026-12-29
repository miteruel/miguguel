// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Copias;

interface

uses
  System.SysUtils;

type
  /// <summary>Error de una operación sobre copias de seguridad (nombre no válido, copia no encontrada, comprobación fallida).</summary>
  ECopiaError = class(Exception);

  /// <summary>No hay espacio libre suficiente en el disco de las copias para hacer una nueva.</summary>
  ECopiaEspacio = class(ECopiaError);

  /// <summary>Una copia de seguridad de la carpeta copias\ junto a la base de datos.</summary>
  TCopiaBD = record
    Nombre: string;
    Ruta: string;
    Fecha: TDateTime;
    Tamano: Int64;
  end;

  /// <summary>
  /// Copias de seguridad de la base de datos (sin HTML). Las copias se hacen con VACUUM INTO sobre la conexión
  /// compartida y se guardan en copias\ junto a la base. Los nombres que llegan del cliente se validan con
  /// NombreCopiaValido y se buscan en el listado de la carpeta: nunca se construye una ruta con ellos a ciegas.
  /// La restauración no es automática: se hace a mano (ver la página /copias).
  /// </summary>
  TGestorCopias = class sealed
  public
    /// <summary>
    /// True si ANombre es exactamente miguguel-AAAAMMDD-HHNNSS.db, con un sufijo opcional -N (1 a 4 dígitos)
    /// antes de .db. Sin rutas, barras, «..», letras de unidad, espacios ni caracteres extra.
    /// </summary>
    class function NombreCopiaValido(const ANombre: string): Boolean; static;
    /// <summary>Carpeta copias\ situada junto a la base de datos.</summary>
    class function CarpetaCopias(const ARutaBaseDatos: string): string; static;
    /// <summary>True si hay al menos ALibre &gt;= ATamano x 1,2 (margen del 20 %).</summary>
    class function EspacioSuficiente(ALibre, ATamano: Int64): Boolean; static;
    /// <summary>Nombre miguguel-AAAAMMDD-HHNNSS.db libre en ACarpeta; si ya existe, añade -2, -3...</summary>
    class function NombreDisponible(const ACarpeta: string; AMomento: TDateTime): string; static;
    /// <summary>Copias válidas de la carpeta, de la más reciente a la más antigua.</summary>
    class function Listar(const ARutaBaseDatos: string): TArray<TCopiaBD>; static;
    /// <summary>True y ARuta con la ruta si ANombre es válido y está en el listado de copias.</summary>
    class function RutaDeCopia(const ARutaBaseDatos, ANombre: string; out ARuta: string): Boolean; static;
    /// <summary>
    /// Crea una copia nueva con VACUUM INTO (con el lock de la conexión compartida) y la comprueba abriéndola con
    /// una conexión propia. Si la comprobación falla, borra la copia y lanza ECopiaError.
    /// </summary>
    class function Crear(const ARutaBaseDatos: string): TCopiaBD; static;
    /// <summary>Borra una copia del listado. Lanza ECopiaError si el nombre no es una copia de la carpeta.</summary>
    class procedure Eliminar(const ARutaBaseDatos, ANombre: string); static;
    /// <summary>Abre la copia con una conexión temporal y pide PRAGMA integrity_check. Devuelve '' si está bien.</summary>
    class function Comprobar(const ARutaCopia: string): string; static;
    /// <summary>Tamaño de la base y de su WAL, si lo hay.</summary>
    class function TamanoBaseDatos(const ARutaBaseDatos: string): Int64; static;
    /// <summary>Espacio libre (bytes) del disco que contiene ACarpeta.</summary>
    class function EspacioLibre(const ACarpeta: string): Int64; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.IOUtils,
  Data.DB,
  FireDAC.Comp.Client,
  Winapi.Windows,
  MiGuguel.Datos.Conexion;

const
  PrefijoCopia = 'miguguel-';
  ExtensionCopia = '.db';
  MaximoSufijo = 9999;

/// <summary>True si todos los caracteres son dígitos ASCII y hay al menos uno.</summary>
function SoloDigitos(const ATexto: string): Boolean;
var
  LCaracter: Char;
begin
  Result := ATexto <> '';
  for LCaracter in ATexto do
    if not CharInSet(LCaracter, ['0' .. '9']) then
      Exit(False);
end;

class function TGestorCopias.NombreCopiaValido(const ANombre: string): Boolean;
var
  LBase: string;
  LResto: string;
begin
  Result := False;
  if (Length(ANombre) < Length(PrefijoCopia) + 15 + Length(ExtensionCopia)) or
    (Length(ANombre) > 40) then
    Exit;
  if not ANombre.EndsWith(ExtensionCopia, False) then
    Exit;
  if not ANombre.StartsWith(PrefijoCopia, False) then
    Exit;

  // Lo que queda entre «miguguel-» y «.db»: AAAAMMDD-HHNNSS con sufijo opcional.
  LBase := Copy(ANombre, Length(PrefijoCopia) + 1, Length(ANombre) - Length(PrefijoCopia) - Length(ExtensionCopia));
  if Length(LBase) < 15 then
    Exit;
  if not SoloDigitos(Copy(LBase, 1, 8)) then
    Exit;
  if LBase[9] <> '-' then
    Exit;
  if not SoloDigitos(Copy(LBase, 10, 6)) then
    Exit;

  LResto := Copy(LBase, 16, MaxInt);
  if LResto = '' then
    Exit(True);
  if LResto[1] <> '-' then
    Exit;
  LResto := Copy(LResto, 2, MaxInt);
  Result := (Length(LResto) >= 1) and (Length(LResto) <= 4) and SoloDigitos(LResto);
end;

class function TGestorCopias.CarpetaCopias(const ARutaBaseDatos: string): string;
begin
  Result := TPath.Combine(ExtractFilePath(ARutaBaseDatos), 'copias');
end;

class function TGestorCopias.EspacioSuficiente(ALibre, ATamano: Int64): Boolean;
begin
  Result := ALibre >= (ATamano * 12) div 10;
end;

class function TGestorCopias.NombreDisponible(const ACarpeta: string; AMomento: TDateTime): string;
var
  LBase: string;
  LSufijo: Integer;
begin
  LBase := PrefijoCopia + FormatDateTime('yyyymmdd-hhnnss', AMomento, TFormatSettings.Invariant);
  Result := LBase + ExtensionCopia;
  LSufijo := 1;
  while TFile.Exists(TPath.Combine(ACarpeta, Result)) do
  begin
    Inc(LSufijo);
    if LSufijo > MaximoSufijo then
      raise ECopiaError.Create(Tr('Demasiadas copias en el mismo segundo.'));
    Result := LBase + '-' + IntToStr(LSufijo) + ExtensionCopia;
  end;
end;

class function TGestorCopias.Listar(const ARutaBaseDatos: string): TArray<TCopiaBD>;
var
  LCarpeta: string;
  LRutas: TArray<string>;
  LRuta: string;
  LCopia: TCopiaBD;
  LLista: TList<TCopiaBD>;
begin
  LCarpeta := CarpetaCopias(ARutaBaseDatos);
  SetLength(Result, 0);
  if not TDirectory.Exists(LCarpeta) then
    Exit;

  LRutas := TDirectory.GetFiles(LCarpeta, '*' + ExtensionCopia);
  LLista := TList<TCopiaBD>.Create;
  try
    for LRuta in LRutas do
    begin
      LCopia.Nombre := ExtractFileName(LRuta);
      if not NombreCopiaValido(LCopia.Nombre) then
        Continue;
      LCopia.Ruta := LRuta;
      LCopia.Fecha := TFile.GetLastWriteTime(LRuta);
      LCopia.Tamano := TFile.GetSize(LRuta);
      LLista.Add(LCopia);
    end;

    LLista.Sort(TComparer<TCopiaBD>.Construct(
      function(const A, B: TCopiaBD): Integer
      begin
        // Más reciente primero; a igual fecha, el nombre (que también contiene la fecha) en orden inverso.
        if B.Fecha < A.Fecha then
          Result := -1
        else if B.Fecha > A.Fecha then
          Result := 1
        else
          Result := 0;
        if Result = 0 then
          Result := CompareStr(B.Nombre, A.Nombre);
      end));

    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TGestorCopias.RutaDeCopia(const ARutaBaseDatos, ANombre: string; out ARuta: string): Boolean;
var
  LCopia: TCopiaBD;
begin
  ARuta := '';
  Result := False;
  if not NombreCopiaValido(ANombre) then
    Exit;
  for LCopia in Listar(ARutaBaseDatos) do
    if LCopia.Nombre = ANombre then
    begin
      ARuta := LCopia.Ruta;
      Exit(True);
    end;
end;

class function TGestorCopias.TamanoBaseDatos(const ARutaBaseDatos: string): Int64;
begin
  Result := 0;
  if TFile.Exists(ARutaBaseDatos) then
    Result := TFile.GetSize(ARutaBaseDatos);
  if TFile.Exists(ARutaBaseDatos + '-wal') then
    Result := Result + TFile.GetSize(ARutaBaseDatos + '-wal');
end;

class function TGestorCopias.EspacioLibre(const ACarpeta: string): Int64;
var
  LLibre: Int64;
  LTotal: Int64;
  LLibreTotal: Int64;
begin
  if not GetDiskFreeSpaceEx(PChar(ACarpeta), LLibre, LTotal, @LLibreTotal) then
    raise ECopiaError.Create(TrF('No se pudo consultar el espacio libre de %s.', [ACarpeta]));
  Result := LLibre;
end;

/// <summary>Borra un archivo de copia y sus restos WAL/SHM si existen.</summary>
procedure BorrarArchivosCopia(const ARuta: string);
begin
  if TFile.Exists(ARuta) then
    TFile.Delete(ARuta);
  if TFile.Exists(ARuta + '-wal') then
    TFile.Delete(ARuta + '-wal');
  if TFile.Exists(ARuta + '-shm') then
    TFile.Delete(ARuta + '-shm');
end;

class function TGestorCopias.Crear(const ARutaBaseDatos: string): TCopiaBD;
var
  LCarpeta: string;
  LNombre: string;
  LRuta: string;
  LTamano: Int64;
  LError: string;
begin
  LCarpeta := CarpetaCopias(ARutaBaseDatos);
  ForceDirectories(LCarpeta);

  LTamano := TamanoBaseDatos(ARutaBaseDatos);
  if not EspacioSuficiente(EspacioLibre(LCarpeta), LTamano) then
    raise ECopiaEspacio.Create(Tr('No hay espacio libre suficiente en el disco de las copias. ' +
      'Hace falta al menos un 20 % más que el tamaño actual de la base.'));

  LNombre := NombreDisponible(LCarpeta, Now);
  LRuta := TPath.Combine(LCarpeta, LNombre);

  // VACUUM INTO hace una copia consistente con la conexión compartida. Mientras dura, el lock la tiene tomada.
  TFabricaConexiones.Bloquear;
  try
    try
      TFabricaConexiones.Conexion.ExecSQL('VACUUM INTO ?', [LRuta]);
    except
      on E: Exception do
      begin
        BorrarArchivosCopia(LRuta);
        raise;
      end;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;

  // La comprobación se hace fuera del lock: abre la copia con su propia conexión temporal.
  LError := Comprobar(LRuta);
  if LError <> '' then
  begin
    BorrarArchivosCopia(LRuta);
    raise ECopiaError.Create(TrF('La copia no supera la comprobación de integridad y se ha borrado: %s', [LError]));
  end;

  Result.Nombre := LNombre;
  Result.Ruta := LRuta;
  Result.Fecha := TFile.GetLastWriteTime(LRuta);
  Result.Tamano := TFile.GetSize(LRuta);
end;

class procedure TGestorCopias.Eliminar(const ARutaBaseDatos, ANombre: string);
var
  LRuta: string;
begin
  if not RutaDeCopia(ARutaBaseDatos, ANombre, LRuta) then
    raise ECopiaError.Create(Tr('No existe una copia de seguridad con ese nombre.'));
  BorrarArchivosCopia(LRuta);
end;

class function TGestorCopias.Comprobar(const ARutaCopia: string): string;
var
  LConexion: TFDConnection;
  LConsulta: TFDQuery;
begin
  Result := '';
  LConexion := nil;
  try
    try
      // Conexión propia y temporal (nunca la compartida), con el mismo driver y sqlite3.dll.
      LConexion := TFabricaConexiones.CrearConexion(ARutaCopia);
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := LConexion;
        LConsulta.Open('PRAGMA integrity_check');
        if LConsulta.IsEmpty then
          Result := 'PRAGMA integrity_check no devolvió nada'
        else if not SameText(LConsulta.Fields[0].AsString, 'ok') then
          Result := 'PRAGMA integrity_check devuelve «' + LConsulta.Fields[0].AsString + '»';
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
    except
      on E: Exception do
        Result := E.Message;
    end;
  finally
    if LConexion <> nil then
    begin
      LConexion.Close;
      LConexion.Free;
    end;
  end;
end;

end.
