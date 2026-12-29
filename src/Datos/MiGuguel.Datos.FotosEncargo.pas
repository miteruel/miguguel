// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.FotosEncargo;

interface

uses
  System.SysUtils;

type
  /// <summary>
  /// El contenido de los archivos antes y después de cada encargo (EncargosFotosDias). Va comprimido en una carpeta junto a la
  /// base y con su mismo nombre, no dentro de ella, y nunca en el repositorio de la persona. Cada archivo se llama como el
  /// SHA-256 de lo que guarda, así que lo repetido ocupa una vez y al leer se comprueba que sigue siendo lo que era. Es código
  /// de la persona: ninguna herramienta MCP lo entrega.
  /// </summary>
  TFotosEncargo = class sealed
  public const
    /// <summary>Lo que se anota en lugar de la huella cuando el archivo no existe.</summary>
    Borrado = 'borrado';
  public
    class function Carpeta: string; static;
    /// <summary>La huella con la que se guarda ese contenido.</summary>
    class function Huella(const ABytes: TBytes): string; static;
    /// <summary>Guarda el contenido si no estaba. Si no puede (disco lleno, sin permiso) no falla: Tiene dirá que no.</summary>
    class function Guardar(const ABytes: TBytes): string; static;
    class function Tiene(const AHuella: string): Boolean; static;
    /// <summary>False si no está o lo guardado ya no da esa huella. Borrado da True y vacío.</summary>
    class function Leer(const AHuella: string; out ABytes: TBytes): Boolean; static;
    /// <summary>
    /// Olvida lo de los encargos que terminaron hace más de ADias y borra lo que ya no usa ninguno. No se puede llamar mientras
    /// otro hilo esté guardando: TAnalisisEncargos.LimpiarFotos lo asegura.
    /// </summary>
    class procedure Limpiar(ADias: Integer); static;
    /// <summary>Lo que ocupa todo, en bytes.</summary>
    class function Ocupa: Int64; static;
    /// <summary>
    /// ABytes con los fines de línea de AModelo, si los dos son texto y cada uno usa siempre el mismo; si no, tal cual. Git cambia
    /// los fines de línea al sacar un archivo, y eso no es un cambio de nadie.
    /// </summary>
    class function ConFinesDe(const ABytes, AModelo: TBytes): TBytes; static;
  end;

implementation

uses
  System.Classes,
  System.DateUtils,
  System.Generics.Collections,
  System.Hash,
  System.IOUtils,
  System.ZLib,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

const
  Extension = '.z';

type
  TFinDeLinea = (flNinguno, flUnix, flWindows, flMezclado);

function EsHuella(const ATexto: string): Boolean;
var
  LLetra: Char;
begin
  Result := Length(ATexto) = 64;
  for LLetra in ATexto do
    if not CharInSet(LLetra, ['0'..'9', 'a'..'f']) then
      Exit(False);
end;

function RutaDe(const AHuella: string): string;
begin
  Result := TPath.Combine(TPath.Combine(TFotosEncargo.Carpeta, Copy(AHuella, 1, 2)), AHuella + Extension);
end;

class function TFotosEncargo.Carpeta: string;
begin
  // Por base: dos bases en la misma carpeta no se borran lo suyo.
  Result := ChangeFileExt(TFabricaConexiones.RutaBaseDatos, '') + '-fotos';
end;

class function TFotosEncargo.Huella(const ABytes: TBytes): string;
var
  LResumen: THashSHA2;
begin
  LResumen := THashSHA2.Create;
  LResumen.Update(ABytes);
  Result := LResumen.HashAsString;
end;

class function TFotosEncargo.Guardar(const ABytes: TBytes): string;
var
  LRuta, LTemporal: string;
  LComprimido: TBytes;
begin
  Result := Huella(ABytes);
  LRuta := RutaDe(Result);
  if TFile.Exists(LRuta) then
    Exit;
  try
    TDirectory.CreateDirectory(ExtractFilePath(LRuta));
    ZCompress(ABytes, LComprimido);
    // Con otro nombre y luego el suyo: si se corta a medias, no queda uno a medio escribir.
    LTemporal := LRuta + '.tmp';
    TFile.WriteAllBytes(LTemporal, LComprimido);
    TFile.Move(LTemporal, LRuta);
  except
    on E: Exception do
      if not ((E is EInOutError) or (E is EStreamError) or (E is EOSError)) then
        raise;
  end;
end;

class function TFotosEncargo.Tiene(const AHuella: string): Boolean;
begin
  Result := EsHuella(AHuella) and TFile.Exists(RutaDe(AHuella));
end;

class function TFotosEncargo.Leer(const AHuella: string; out ABytes: TBytes): Boolean;
begin
  ABytes := nil;
  if AHuella = Borrado then
    Exit(True);
  if not Tiene(AHuella) then
    Exit(False);
  try
    ZDecompress(TFile.ReadAllBytes(RutaDe(AHuella)), ABytes);
    Result := Huella(ABytes) = AHuella;
  except
    on E: Exception do
      Result := False;
  end;
  if not Result then
    ABytes := nil;
end;

class procedure TFotosEncargo.Limpiar(ADias: Integer);
var
  LUsadas: TDictionary<string, Boolean>;
  LConsulta: TFDQuery;
  LCorte, LRuta, LLinea: string;
  LTab: Integer;
begin
  if not TDirectory.Exists(Carpeta) then
    Exit;
  LCorte := FormatDateTime('yyyy-mm-dd hh:nn:ss', IncDay(Now, -ADias));
  LUsadas := TDictionary<string, Boolean>.Create;
  try
    TFabricaConexiones.Bloquear;
    try
      TFabricaConexiones.Conexion.ExecSQL('UPDATE encargo_archivos SET antes = '''', despues = '''' WHERE (antes <> '''' OR ' +
        'despues <> '''') AND encargo_id IN (SELECT id FROM encargos WHERE fin <> '''' AND fin < ?)', [LCorte]);
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LConsulta.Open('SELECT antes FROM encargo_archivos WHERE antes <> '''' UNION SELECT despues FROM encargo_archivos ' +
          'WHERE despues <> ''''');
        while not LConsulta.Eof do
        begin
          LUsadas.AddOrSetValue(LConsulta.Fields[0].AsString, True);
          LConsulta.Next;
        end;
        LConsulta.Close;
        // La foto del principio de los que aún pueden seguir.
        LConsulta.Open('SELECT f.archivos FROM encargo_fotos f JOIN encargos e ON e.id = f.encargo_id WHERE e.inicio >= ? OR ' +
          'e.fin >= ?', [LCorte, LCorte]);
        while not LConsulta.Eof do
        begin
          for LLinea in LConsulta.Fields[0].AsString.Split([#10]) do
          begin
            LTab := Pos(#9, LLinea);
            if LTab > 1 then
              LUsadas.AddOrSetValue(Copy(LLinea, 1, LTab - 1), True);
          end;
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.Desbloquear;
    end;
    // Solo lo que tiene la forma de lo que se guarda aquí: si alguien deja otra cosa en la carpeta, no se toca.
    for LRuta in TDirectory.GetFiles(Carpeta, '*' + Extension + '*', TSearchOption.soAllDirectories) do
      if EsHuella(Copy(ExtractFileName(LRuta), 1, 64)) and
        (LRuta.EndsWith(Extension + '.tmp') or not LUsadas.ContainsKey(Copy(ExtractFileName(LRuta), 1, 64))) then
        System.SysUtils.DeleteFile(LRuta);
  finally
    LUsadas.Free;
  end;
end;

class function TFotosEncargo.Ocupa: Int64;
var
  LBusca: TSearchRec;
  LCarpeta: string;
begin
  Result := 0;
  if not TDirectory.Exists(Carpeta) then
    Exit;
  for LCarpeta in TDirectory.GetDirectories(Carpeta) do
    if FindFirst(TPath.Combine(LCarpeta, '*' + Extension), faAnyFile, LBusca) = 0 then
      try
        repeat
          Inc(Result, LBusca.Size);
        until FindNext(LBusca) <> 0;
      finally
        FindClose(LBusca);
      end;
end;

function FinDeLinea(const ABytes: TBytes): TFinDeLinea;
var
  I: Integer;
  LUno: TFinDeLinea;
begin
  Result := flNinguno;
  for I := 0 to Integer(High(ABytes)) do
  begin
    // Un cero: no es texto (o es UTF-16), y ahí un 10 no es un fin de línea.
    if ABytes[I] = 0 then
      Exit(flMezclado);
    if ABytes[I] <> 10 then
      Continue;
    if (I > 0) and (ABytes[I - 1] = 13) then
      LUno := flWindows
    else
      LUno := flUnix;
    if Result = flNinguno then
      Result := LUno
    else if Result <> LUno then
      Result := flMezclado;
  end;
end;

class function TFotosEncargo.ConFinesDe(const ABytes, AModelo: TBytes): TBytes;
var
  LDe, LA: TFinDeLinea;
  I, LCuantos: Integer;
begin
  Result := ABytes;
  LDe := FinDeLinea(ABytes);
  LA := FinDeLinea(AModelo);
  if (LDe = LA) or not (LDe in [flUnix, flWindows]) or not (LA in [flUnix, flWindows]) then
    Exit;
  LCuantos := 0;
  Result := nil;
  if LA = flUnix then
  begin
    SetLength(Result, Length(ABytes));
    for I := 0 to Integer(High(ABytes)) do
      if (ABytes[I] <> 13) or (I = Integer(High(ABytes))) or (ABytes[I + 1] <> 10) then
      begin
        Result[LCuantos] := ABytes[I];
        Inc(LCuantos);
      end;
  end
  else
  begin
    SetLength(Result, Length(ABytes) * 2);
    for I := 0 to Integer(High(ABytes)) do
    begin
      if ABytes[I] = 10 then
      begin
        Result[LCuantos] := 13;
        Inc(LCuantos);
      end;
      Result[LCuantos] := ABytes[I];
      Inc(LCuantos);
    end;
  end;
  SetLength(Result, LCuantos);
end;

end.
