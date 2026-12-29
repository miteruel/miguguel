// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Registro;

interface

uses
  System.SyncObjs,
  System.SysUtils;

type
  /// <summary>Nivel de una línea del registro. Se escribe como INFO, AVISO o ERROR.</summary>
  TNivelRegistro = (nrInfo, nrAviso, nrError);

  /// <summary>
  /// Registro de la aplicación en un archivo de texto UTF-8, una línea por evento:
  /// «AAAA-MM-DD hh:nn:ss.zzz [NIVEL] mensaje». Seguro entre hilos.
  /// Al superar el tamaño máximo el archivo pasa a miguguel.1.log y los anteriores se desplazan
  /// (.1 a .2, .2 a .3); se conservan tres copias. Nunca lanza excepciones: si no puede escribir, descarta la línea.
  /// </summary>
  TRegistro = class sealed
  public const
    TamanoMaximoDefecto = 1024 * 1024;
    LongitudMaximaConsulta = 200;
  strict private
    class var FCritica: TCriticalSection;
    class var FRuta: string;
    class var FTamanoMax: Int64;
    class procedure Rotar;
    class procedure Escribir(const ALinea: string);
  public
    class constructor Create;
    class destructor Destroy;
    /// <summary>
    /// Activa el registro en ARuta con un tamaño máximo por archivo. Con ARuta vacía queda desactivado.
    /// Sirve también para apuntar a otra ruta en los tests.
    /// </summary>
    class procedure Inicializar(const ARuta: string; ATamanoMax: Int64 = TamanoMaximoDefecto);
    class procedure Info(const AMensaje: string);
    class procedure Aviso(const AMensaje: string);
    class procedure Error(const AMensaje: string);
    /// <summary>
    /// Error para devolver a un cliente sin filtrar detalles internos: escribe la clase, el mensaje y el contexto en el registro
    /// y devuelve solo un código corto, el mismo que queda en el registro, para poder buscarlo.
    /// </summary>
    class function ErrorInterno(E: Exception; const AContexto: string): string;
    class procedure Registrar(ANivel: TNivelRegistro; const AMensaje: string);
    /// <summary>Texto sin caracteres de control (los saltos de línea pasan a espacio), truncado a AMaximo caracteres.</summary>
    class function Resumir(const ATexto: string; AMaximo: Integer): string;
    /// <summary>Ruta del archivo de registro activo, o cadena vacía si está desactivado.</summary>
    class function Ruta: string;
  end;

  /// <summary>Una consulta lenta guardada en memoria.</summary>
  TConsultaLenta = record
    Momento: TDateTime;
    Modo: string;
    Texto: string;
    Milisegundos: Int64;
  end;

  /// <summary>
  /// Contadores de búsquedas y lista circular con las últimas consultas lentas. Seguro entre hilos.
  /// Los contadores usan operaciones atómicas; la lista va protegida por una sección crítica.
  /// </summary>
  TMetricasBusqueda = class sealed
  public const
    TamanoListaLentas = 10;
  strict private
    class var FCritica: TCriticalSection;
    class var FBusquedas: Int64;
    class var FLentas: Int64;
    class var FTiempoTotalMs: Int64;
    class var FLista: TArray<TConsultaLenta>;
    class var FSiguiente: Integer;
    class var FGuardadas: Integer;
  public
    class constructor Create;
    class destructor Destroy;
    /// <summary>
    /// Registra una búsqueda. Si su duración supera AUmbralMs, es lenta: entra en la lista y se escribe un AVISO
    /// en el registro. AResultados negativo significa «no medido». Devuelve True si fue lenta.
    /// </summary>
    class function Registrar(const AModo, AConsulta: string; AMilisegundos, AUmbralMs: Int64;
      AResultados: Integer): Boolean;
    class function Busquedas: Int64;
    class function Lentas: Int64;
    /// <summary>Media de duración de las búsquedas registradas, en milisegundos (0 si no hay ninguna).</summary>
    class function TiempoMedioMs: Double;
    /// <summary>Las consultas lentas guardadas, de la más reciente a la más antigua.</summary>
    class function UltimasLentas: TArray<TConsultaLenta>;
    /// <summary>Pone a cero los contadores y la lista.</summary>
    class procedure Reiniciar;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.Math;

const
  // Copias antiguas que se conservan: miguguel.1.log, .2.log y .3.log.
  NumeroCopias = 3;

class constructor TRegistro.Create;
begin
  FCritica := TCriticalSection.Create;
  FTamanoMax := TamanoMaximoDefecto;
  FRuta := '';
end;

class destructor TRegistro.Destroy;
begin
  FreeAndNil(FCritica);
end;

class procedure TRegistro.Inicializar(const ARuta: string; ATamanoMax: Int64);
begin
  FCritica.Enter;
  try
    FRuta := ARuta;
    if ATamanoMax < 1 then
      FTamanoMax := TamanoMaximoDefecto
    else
      FTamanoMax := ATamanoMax;
  finally
    FCritica.Leave;
  end;
end;

class function TRegistro.Ruta: string;
begin
  FCritica.Enter;
  try
    Result := FRuta;
  finally
    FCritica.Leave;
  end;
end;

class procedure TRegistro.Info(const AMensaje: string);
begin
  Registrar(nrInfo, AMensaje);
end;

class procedure TRegistro.Aviso(const AMensaje: string);
begin
  Registrar(nrAviso, AMensaje);
end;

class function TRegistro.ErrorInterno(E: Exception; const AContexto: string): string;
var
  LCodigo: string;
begin
  LCodigo := Copy(TGUID.NewGuid.ToString, 2, 8);
  Error(AContexto + ' (código ' + LCodigo + '): ' + E.ClassName + ': ' + E.Message);
  Result := 'error interno (código ' + LCodigo + ', detalle en el registro)';
end;

class procedure TRegistro.Error(const AMensaje: string);
begin
  Registrar(nrError, AMensaje);
end;

class function TRegistro.Resumir(const ATexto: string; AMaximo: Integer): string;
var
  LSalida: TStringBuilder;
  LCaracter: Char;
begin
  LSalida := TStringBuilder.Create;
  try
    for LCaracter in ATexto do
      if LCaracter < ' ' then
        LSalida.Append(' ')
      else
        LSalida.Append(LCaracter);
    Result := Trim(LSalida.ToString);
  finally
    LSalida.Free;
  end;
  if (AMaximo >= 3) and (Length(Result) > AMaximo) then
    Result := Copy(Result, 1, AMaximo - 3) + '...';
end;

class procedure TRegistro.Registrar(ANivel: TNivelRegistro; const AMensaje: string);
const
  NombresNivel: array[TNivelRegistro] of string = ('INFO', 'AVISO', 'ERROR');
var
  LLinea: string;
begin
  try
    LLinea := FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', Now, TFormatSettings.Invariant) +
      ' [' + NombresNivel[ANivel] + '] ' + Resumir(AMensaje, MaxInt);
  except
    // Un mensaje que no se puede formatear no debe romper quien lo registra.
    Exit;
  end;
  FCritica.Enter;
  try
    Escribir(LLinea);
  finally
    FCritica.Leave;
  end;
end;

// Llamado con la sección crítica tomada.
class procedure TRegistro.Rotar;
var
  LBase: string;
  I: Integer;
begin
  LBase := ChangeFileExt(FRuta, '');
  try
    if TFile.Exists(LBase + '.' + IntToStr(NumeroCopias) + '.log') then
      TFile.Delete(LBase + '.' + IntToStr(NumeroCopias) + '.log');
    for I := NumeroCopias - 1 downto 1 do
      if TFile.Exists(LBase + '.' + IntToStr(I) + '.log') then
        TFile.Move(LBase + '.' + IntToStr(I) + '.log', LBase + '.' + IntToStr(I + 1) + '.log');
    TFile.Move(FRuta, LBase + '.1.log');
  except
    // Si no se puede rotar, se sigue escribiendo en el archivo actual.
  end;
end;

// Llamado con la sección crítica tomada.
class procedure TRegistro.Escribir(const ALinea: string);
var
  LBytes: TBytes;
  LFlujo: TFileStream;
begin
  try
    if FRuta = '' then
      Exit;
    LBytes := TEncoding.UTF8.GetBytes(ALinea + sLineBreak);
    if TFile.Exists(FRuta) and (TFile.GetSize(FRuta) + Length(LBytes) > FTamanoMax) then
      Rotar;
    if not TFile.Exists(FRuta) then
    begin
      // La carpeta «datos» se crea al primer escribir si no existe.
      ForceDirectories(ExtractFilePath(FRuta));
      TFile.Create(FRuta).Free;
    end;
    LFlujo := TFileStream.Create(FRuta, fmOpenWrite or fmShareDenyNone);
    try
      LFlujo.Seek(0, soEnd);
      LFlujo.WriteBuffer(LBytes[0], Integer(Length(LBytes)));
    finally
      LFlujo.Free;
    end;
  except
    // Sin permisos, ruta imposible o disco lleno: la línea se pierde y la aplicación sigue.
  end;
end;

{ TMetricasBusqueda }

class constructor TMetricasBusqueda.Create;
begin
  FCritica := TCriticalSection.Create;
  SetLength(FLista, TamanoListaLentas);
end;

class destructor TMetricasBusqueda.Destroy;
begin
  FreeAndNil(FCritica);
end;

class function TMetricasBusqueda.Registrar(const AModo, AConsulta: string; AMilisegundos, AUmbralMs: Int64;
  AResultados: Integer): Boolean;
var
  LTexto, LResultados: string;
begin
  TInterlocked.Increment(FBusquedas);
  TInterlocked.Add(FTiempoTotalMs, AMilisegundos);
  Result := AMilisegundos > AUmbralMs;
  if not Result then
    Exit;

  TInterlocked.Increment(FLentas);
  LTexto := TRegistro.Resumir(AConsulta, TRegistro.LongitudMaximaConsulta);
  FCritica.Enter;
  try
    FLista[FSiguiente].Momento := Now;
    FLista[FSiguiente].Modo := AModo;
    FLista[FSiguiente].Texto := LTexto;
    FLista[FSiguiente].Milisegundos := AMilisegundos;
    FSiguiente := (FSiguiente + 1) mod TamanoListaLentas;
    if FGuardadas < TamanoListaLentas then
      Inc(FGuardadas);
  finally
    FCritica.Leave;
  end;

  if AResultados < 0 then
    LResultados := 'n/d'
  else
    LResultados := IntToStr(AResultados);
  TRegistro.Aviso(Format('consulta lenta (%d ms) modo=%s q="%s" resultados=%s',
    [AMilisegundos, AModo, LTexto, LResultados]));
end;

class function TMetricasBusqueda.Busquedas: Int64;
begin
  // Sumar 0 devuelve el valor actual de forma atómica.
  Result := TInterlocked.Add(FBusquedas, 0);
end;

class function TMetricasBusqueda.Lentas: Int64;
begin
  Result := TInterlocked.Add(FLentas, 0);
end;

class function TMetricasBusqueda.TiempoMedioMs: Double;
var
  LBusquedas, LTotal: Int64;
begin
  LBusquedas := Busquedas;
  LTotal := TInterlocked.Add(FTiempoTotalMs, 0);
  if LBusquedas = 0 then
    Result := 0
  else
    Result := LTotal / LBusquedas;
end;

class function TMetricasBusqueda.UltimasLentas: TArray<TConsultaLenta>;
var
  I, LIndice: Integer;
begin
  FCritica.Enter;
  try
    SetLength(Result, FGuardadas);
    for I := 0 to FGuardadas - 1 do
    begin
      // La posición FSiguiente - 1 es la última escrita; se recorre hacia atrás dando la vuelta.
      LIndice := ((FSiguiente - 1 - I) mod TamanoListaLentas + TamanoListaLentas) mod TamanoListaLentas;
      Result[I] := FLista[LIndice];
    end;
  finally
    FCritica.Leave;
  end;
end;

class procedure TMetricasBusqueda.Reiniciar;
var
  I: Integer;
begin
  FCritica.Enter;
  try
    TInterlocked.Exchange(FBusquedas, 0);
    TInterlocked.Exchange(FLentas, 0);
    TInterlocked.Exchange(FTiempoTotalMs, 0);
    for I := 0 to Integer(Length(FLista)) - 1 do
      FLista[I] := Default(TConsultaLenta);
    FSiguiente := 0;
    FGuardadas := 0;
  finally
    FCritica.Leave;
  end;
end;

end.
