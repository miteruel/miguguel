// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.EnlaceRevision;

interface

type
  /// <summary>
  /// Enlaces de revisión: una URL que deja leer el informe de un trabajo a alguien sin acceso al panel. Va firmada con
  /// HMAC y caduca. La clave se genera la primera vez y se guarda en la base de datos (ajustes_internos).
  /// </summary>
  TEnlaceRevision = class sealed
  public const
    ClaveAjuste = 'secreto_revision';
    HorasMaximas = 168;
  public
    /// <summary>Clave que firma los enlaces. Se crea si no existe.</summary>
    class function Secreto: string; static;
    /// <summary>AVersion es la versión del trabajo al generar el enlace (su última indexación): si cambia, el enlace caduca.</summary>
    class function Firma(const AClave: string; AId: Integer; AHasta: Int64; const AVersion: string): string; static;
    /// <summary>True si la firma es correcta y AAhora no ha pasado de AHasta (ambos en segundos Unix).</summary>
    class function Valido(const AClave: string; AId: Integer; AHasta, AAhora: Int64; const AVersion, AFirma: string): Boolean; static;
    class function AhoraUnix: Int64; static;
    /// <summary>Ruta completa con id, caducidad, versión del trabajo y firma. ABase es el origen, por ejemplo http://192.168.1.20:8081.</summary>
    class function Url(const AClave: string; AId, AHoras: Integer; const ABase, AVersion: string): string; static;
  end;

implementation

uses
  System.DateUtils,
  System.NetEncoding,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Nucleo.Gugu;

class function TEnlaceRevision.Secreto: string;
var
  LConsulta: TFDQuery;
begin
  Result := '';
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT valor FROM ajustes_internos WHERE clave = ?', [ClaveAjuste]);
      if not LConsulta.Eof then
        Result := LConsulta.Fields[0].AsString;
      LConsulta.Close;
      if Result = '' then
      begin
        Result := TGugu.NuevoSecreto;
        TFabricaConexiones.Conexion.ExecSQL('INSERT INTO ajustes_internos (clave, valor) VALUES (?, ?)',
          [ClaveAjuste, Result]);
      end;
    finally
      TFabricaConexiones.Desbloquear;
    end;
  finally
    LConsulta.Free;
  end;
end;

class function TEnlaceRevision.Firma(const AClave: string; AId: Integer; AHasta: Int64; const AVersion: string): string;
begin
  Result := TGugu.HMAC(AClave, IntToStr(AId) + '|' + IntToStr(AHasta) + '|' + AVersion);
end;

class function TEnlaceRevision.Valido(const AClave: string; AId: Integer; AHasta, AAhora: Int64; const AVersion,
  AFirma: string): Boolean;
begin
  Result := (AAhora <= AHasta) and SameText(AFirma, Firma(AClave, AId, AHasta, AVersion));
end;

class function TEnlaceRevision.AhoraUnix: Int64;
begin
  Result := DateTimeToUnix(Now);
end;

class function TEnlaceRevision.Url(const AClave: string; AId, AHoras: Integer; const ABase, AVersion: string): string;
var
  LHasta: Int64;
  LHoras: Integer;
begin
  LHoras := AHoras;
  if LHoras < 1 then
    LHoras := 1;
  if LHoras > HorasMaximas then
    LHoras := HorasMaximas;
  LHasta := AhoraUnix + Int64(LHoras) * 3600;
  Result := ABase.TrimRight(['/']) + '/revision?id=' + IntToStr(AId) + '&hasta=' + IntToStr(LHasta) + '&ver=' +
    TNetEncoding.URL.Encode(AVersion) + '&firma=' + Firma(AClave, AId, LHasta, AVersion);
end;

end.
