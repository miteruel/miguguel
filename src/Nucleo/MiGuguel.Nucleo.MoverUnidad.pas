// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.MoverUnidad;

// Mover una unidad .pas a otra carpeta del mismo trabajo, actualizando las referencias de los proyectos .dpr, .dproj y
// .dpk que la usan. Antes de tocar nada se copian los proyectos a datos\copias-mover\. Si algo falla, se deshace.

interface

uses
  System.SysUtils;

type
  /// <summary>Lo que se va a hacer: el archivo, su destino y los proyectos cuyas referencias se actualizan.</summary>
  TPlanMovimiento = record
    ArchivoId: Integer;
    TrabajoId: Integer;
    Origen: string;
    Destino: string;
    CarpetaDestinoId: Integer;
    /// <summary>Rutas absolutas de los proyectos (.dpr, .dproj, .dpk) que mencionan la unidad.</summary>
    Proyectos: TArray<string>;
  end;

  TMoverUnidad = class sealed
  public
    /// <summary>
    /// Ruta de ARuta relativa a la carpeta ADesdeCarpeta, con barras invertidas (por ejemplo «..\src\Unidad.pas»).
    /// Ambas tienen que ser absolutas.
    /// </summary>
    class function RutaRelativa(const ADesdeCarpeta, ARuta: string): string; static;
    /// <summary>
    /// Cambia cada aparición de AAntiguo (sin distinguir mayúsculas en ASCII) por ANuevo, en los bytes del archivo tal
    /// como están: no cambia la codificación ni el BOM. Devuelve cuántas cambió en AVeces.
    /// </summary>
    class function ReemplazarBytes(const ABytes: TBytes; const AAntiguo, ANuevo: string; out AVeces: Integer): TBytes;
      static;
    /// <summary>
    /// Comprueba que el movimiento se puede hacer y calcula el plan. Si no, devuelve False y el motivo en AMotivo.
    /// </summary>
    class function Planificar(AArchivoId, ACarpetaDestinoId: Integer; out APlan: TPlanMovimiento;
      out AMotivo: string): Boolean; static;
    /// <summary>
    /// Hace el movimiento del plan. Si falla, deja los proyectos y el archivo como estaban y devuelve False.
    /// </summary>
    class function Ejecutar(const APlan: TPlanMovimiento; out AMotivo: string): Boolean; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.Generics.Collections,
  System.IOUtils,
  System.StrUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Nucleo.RutaLarga;

function SoloAscii(const ATexto: string): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 1 to Length(ATexto) do
    if Ord(ATexto[I]) > 127 then
      Exit(False);
end;

function MinusculasAscii(const ATexto: string): string;
var
  I: Integer;
begin
  Result := ATexto;
  for I := 1 to Length(Result) do
    if (Result[I] >= 'A') and (Result[I] <= 'Z') then
      Result[I] := Chr(Ord(Result[I]) + 32);
end;

class function TMoverUnidad.RutaRelativa(const ADesdeCarpeta, ARuta: string): string;
var
  LDesde, LDestino: TArray<string>;
  I, LComun: Integer;
begin
  LDesde := ExcludeTrailingPathDelimiter(ADesdeCarpeta).Split(['\']);
  LDestino := ARuta.Split(['\']);
  LComun := 0;
  while (LComun < Length(LDesde)) and (LComun < Length(LDestino)) and
    SameText(LDesde[LComun], LDestino[LComun]) do
    Inc(LComun);
  Result := '';
  for I := LComun to Integer(High(LDesde)) do
    Result := Result + '..\';
  for I := LComun to Integer(High(LDestino)) do
  begin
    Result := Result + LDestino[I];
    if I < High(LDestino) then
      Result := Result + '\';
  end;
end;

class function TMoverUnidad.ReemplazarBytes(const ABytes: TBytes; const AAntiguo, ANuevo: string;
  out AVeces: Integer): TBytes;
var
  LTexto, LMinusculas, LPatron: string;
  LSalida: TStringBuilder;
  I, N: Integer;
  LCaracter: Char;
begin
  AVeces := 0;
  Result := ABytes;
  LPatron := MinusculasAscii(AAntiguo);
  if LPatron = '' then
    Exit;
  // Cada byte es un carácter de 0 a 255: así las posiciones coinciden y la codificación no cambia.
  SetLength(LTexto, Length(ABytes));
  for I := 0 to Integer(High(ABytes)) do
    LTexto[I + 1] := Chr(ABytes[I]);
  LMinusculas := MinusculasAscii(LTexto);
  N := Length(LPatron);
  LSalida := TStringBuilder.Create;
  try
    I := 1;
    while I <= Length(LTexto) do
    begin
      if (I + N - 1 <= Length(LTexto)) and (Copy(LMinusculas, I, N) = LPatron) then
      begin
        LSalida.Append(ANuevo);
        Inc(I, N);
        Inc(AVeces);
      end
      else
      begin
        LCaracter := LTexto[I];
        LSalida.Append(LCaracter);
        Inc(I);
      end;
    end;
    if AVeces = 0 then
      Exit;
    LTexto := LSalida.ToString;
  finally
    LSalida.Free;
  end;
  SetLength(Result, Length(LTexto));
  for I := 1 to Length(LTexto) do
    Result[I - 1] := Byte(Ord(LTexto[I]));
end;

class function TMoverUnidad.Planificar(AArchivoId, ACarpetaDestinoId: Integer; out APlan: TPlanMovimiento;
  out AMotivo: string): Boolean;
var
  LConsulta: TFDQuery;
  LTrabajoArchivo, LCarpetaTrabajo, LCarpetaActual, LRaiz, LExtension, LRutaProyecto: string;
  LUsados: TList<string>;
  LCarpetaDestino: string;
  LTrabajoId: Integer;
  LProyectos: TList<string>;
  LOrigenCarpeta: string;
  LBytes: TBytes;
  LVeces: Integer;
  LRelOrigen, LRelDestino, LNombre: string;
begin
  Result := False;
  AMotivo := '';
  APlan.Proyectos := nil;
  LProyectos := TList<string>.Create;
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LConsulta.Open('SELECT a.trabajo_id, a.ruta, LOWER(a.extension), t.ruta_raiz FROM archivos a ' +
          'JOIN trabajos t ON t.id = a.trabajo_id WHERE a.id = ?', [AArchivoId]);
        if LConsulta.Eof then
        begin
          AMotivo := Tr('La unidad ya no está en el índice.');
          Exit;
        end;
        LTrabajoId := LConsulta.Fields[0].AsInteger;
        APlan.Origen := LConsulta.Fields[1].AsString;
        LExtension := LConsulta.Fields[2].AsString;
        LRaiz := LConsulta.Fields[3].AsString;
        LConsulta.Close;
        LConsulta.Open('SELECT trabajo_id, ruta FROM carpetas WHERE id = ?', [ACarpetaDestinoId]);
        if LConsulta.Eof then
        begin
          AMotivo := Tr('La carpeta de destino ya no está en el índice.');
          Exit;
        end;
        LCarpetaTrabajo := LConsulta.Fields[0].AsString;
        LCarpetaDestino := LConsulta.Fields[1].AsString;
        LConsulta.Close;
        LConsulta.Open('SELECT ruta FROM archivos WHERE trabajo_id = ? AND LOWER(extension) IN (''dpr'', ''dproj'', ''dpk'')',
          [LTrabajoId]);
        while not LConsulta.Eof do
        begin
          LProyectos.Add(LConsulta.Fields[0].AsString);
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.Desbloquear;
    end;

    LTrabajoArchivo := IntToStr(LTrabajoId);
    LCarpetaActual := ExtractFilePath(APlan.Origen);
    LOrigenCarpeta := ExcludeTrailingPathDelimiter(LCarpetaActual);
    if LExtension <> 'pas' then
    begin
      AMotivo := Tr('Solo se mueven unidades .pas.');
      Exit;
    end;
    if LCarpetaTrabajo <> LTrabajoArchivo then
    begin
      AMotivo := Tr('La carpeta de destino es de otro trabajo.');
      Exit;
    end;
    if not StartsText(IncludeTrailingPathDelimiter(LRaiz), APlan.Origen) then
    begin
      AMotivo := Tr('La unidad está fuera de la raíz del trabajo.');
      Exit;
    end;
    if SameText(ExcludeTrailingPathDelimiter(LCarpetaDestino), LOrigenCarpeta) then
    begin
      AMotivo := Tr('La unidad ya está en esa carpeta.');
      Exit;
    end;
    if not TFile.Exists(APlan.Origen) then
    begin
      AMotivo := Tr('El archivo no existe en disco.');
      Exit;
    end;
    LNombre := ExtractFileName(APlan.Origen);
    APlan.Destino := IncludeTrailingPathDelimiter(LCarpetaDestino) + LNombre;
    if TFile.Exists(APlan.Destino) then
    begin
      AMotivo := Tr('Ya hay un archivo con ese nombre en la carpeta de destino.');
      Exit;
    end;

    // Solo entran los proyectos que mencionan la unidad, y con la ruta exacta que sabemos cambiar.
    LUsados := TList<string>.Create;
    try
      for LRutaProyecto in LProyectos do
      begin
        if not TFile.Exists(LRutaProyecto) then
          Continue;
        LRelOrigen := TMoverUnidad.RutaRelativa(ExtractFilePath(LRutaProyecto), APlan.Origen);
        LRelDestino := TMoverUnidad.RutaRelativa(ExtractFilePath(LRutaProyecto), APlan.Destino);
        if not SoloAscii(LRelOrigen) or not SoloAscii(LRelDestino) then
        begin
          AMotivo := TrF('La ruta de «%s» tiene caracteres que no se pueden cambiar en %s.', [LNombre, LRutaProyecto]);
          Exit;
        end;
        LBytes := TFile.ReadAllBytes(LRutaProyecto);
        ReemplazarBytes(LBytes, LRelOrigen, LRelDestino, LVeces);
        if LVeces > 0 then
        begin
          LUsados.Add(LRutaProyecto);
          Continue;
        end;
        // El nombre aparece pero no con la ruta que sabemos cambiar: no tocamos nada, lo revisa una persona.
        ReemplazarBytes(LBytes, LNombre, LNombre, LVeces);
        if LVeces > 0 then
        begin
          AMotivo := TrF('El proyecto %s menciona «%s» de otra forma; revísalo a mano.', [LRutaProyecto, LNombre]);
          Exit;
        end;
      end;
      APlan.ArchivoId := AArchivoId;
      APlan.TrabajoId := LTrabajoId;
      APlan.CarpetaDestinoId := ACarpetaDestinoId;
      APlan.Proyectos := LUsados.ToArray;
      Result := True;
    finally
      LUsados.Free;
    end;
  finally
    LProyectos.Free;
  end;
end;

class function TMoverUnidad.Ejecutar(const APlan: TPlanMovimiento; out AMotivo: string): Boolean;
var
  LCarpetaCopias, LRutaCopia: string;
  LOriginales: TArray<TBytes>;
  LNuevos: TArray<TBytes>;
  I, LVeces: Integer;
  LMovido: Boolean;
  LRelOrigen, LRelDestino: string;
begin
  Result := False;
  AMotivo := '';
  LMovido := False;
  LCarpetaCopias := ExtractFilePath(ParamStr(0)) + 'datos\copias-mover\' +
    FormatDateTime('yyyymmdd-hhnnss', Now) + '\';
  ForceDirectories(LCarpetaCopias);
  SetLength(LOriginales, Length(APlan.Proyectos));
  SetLength(LNuevos, Length(APlan.Proyectos));
  try
    // Copias de seguridad y contenido nuevo de cada proyecto, antes de tocar nada.
    for I := 0 to Integer(High(APlan.Proyectos)) do
    begin
      LOriginales[I] := TFile.ReadAllBytes(APlan.Proyectos[I]);
      LRutaCopia := LCarpetaCopias + IntToStr(I + 1) + '-' + ExtractFileName(APlan.Proyectos[I]);
      TFile.WriteAllBytes(LRutaCopia, LOriginales[I]);
      LRelOrigen := RutaRelativa(ExtractFilePath(APlan.Proyectos[I]), APlan.Origen);
      LRelDestino := RutaRelativa(ExtractFilePath(APlan.Proyectos[I]), APlan.Destino);
      LNuevos[I] := ReemplazarBytes(LOriginales[I], LRelOrigen, LRelDestino, LVeces);
    end;

    TRutaLarga.CrearCarpetas(ExtractFilePath(APlan.Destino));
    TRutaLarga.Mover(APlan.Origen, APlan.Destino);
    LMovido := True;
    for I := 0 to Integer(High(APlan.Proyectos)) do
      TFile.WriteAllBytes(APlan.Proyectos[I], LNuevos[I]);

    TFile.AppendAllText(ExtractFilePath(ParamStr(0)) + 'datos\movimientos-unidades.txt',
      FormatDateTime('yyyy-mm-dd hh:nn:ss', Now) + '|' + APlan.Origen + '|' + APlan.Destino + '|' +
      IntToStr(Length(APlan.Proyectos)) + ' proyectos' + sLineBreak, TEncoding.UTF8);
    Result := True;
  except
    on E: Exception do
    begin
      AMotivo := TrF('No se pudo completar el movimiento: %s. Se ha deshecho lo que se había cambiado.', [E.Message]);
      // Deshacer: restaurar los proyectos que se tocaron y devolver el archivo a su sitio.
      for I := 0 to Integer(High(APlan.Proyectos)) do
        if (I < Length(LOriginales)) and (LOriginales[I] <> nil) then
          TFile.WriteAllBytes(APlan.Proyectos[I], LOriginales[I]);
      if LMovido and TRutaLarga.ExisteArchivo(APlan.Destino) then
        TRutaLarga.Mover(APlan.Destino, APlan.Origen);
    end;
  end;
end;

end.
