// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.WebFalso;

// Petición y respuesta falsas para probar los controladores web sin servidor HTTP: la petición lleva el método, la
// ruta, la query y el cuerpo que se le den; la respuesta guarda lo que el controlador escriba.

interface

uses
  System.Classes,
  System.Generics.Collections,
  System.SysUtils,
  Web.HTTPApp;

type
  TPeticionFalsa = class(TWebRequest)
  strict private
    FMetodo: string;
    FRuta: string;
    FConsulta: string;
    FCuerpo: TBytes;
    FRango: string;
  protected
    function GetRawContent: TBytes; override;
    function GetStringVariable(Index: Integer): string; override;
    function GetDateVariable(Index: Integer): TDateTime; override;
    function GetIntegerVariable(Index: Integer): Int64; override;
  public
    /// <summary>ACuerpo es lo que enviaría un formulario: «clave=valor&amp;otra=valor».</summary>
    constructor Crear(const AMetodo, ARuta, AConsulta, ACuerpo: string);
    /// <summary>Valor de la cabecera Range que lleva la petición (vacío: ninguna).</summary>
    property Rango: string read FRango write FRango;
    function ReadClient(var Buffer; Count: Integer): Integer; override;
    function ReadString(Count: Integer): string; override;
    function TranslateURI(const URI: string): string; override;
    function WriteClient(var Buffer; Count: Integer): Integer; override;
    function WriteString(const AString: string): Boolean; override;
    function WriteHeaders(StatusCode: Integer; const ReasonString, Headers: string): Boolean; override;
    function GetFieldByName(const Name: string): string; override;
  end;

  TRespuestaFalsa = class(TWebResponse)
  strict private
    FCampos: TDictionary<Integer, string>;
    FContenido: string;
    FEstado: Integer;
    FRegistro: string;
  protected
    function GetStringVariable(Index: Integer): string; override;
    procedure SetStringVariable(Index: Integer; const Value: string); override;
    function GetDateVariable(Index: Integer): TDateTime; override;
    procedure SetDateVariable(Index: Integer; const Value: TDateTime); override;
    function GetIntegerVariable(Index: Integer): Int64; override;
    procedure SetIntegerVariable(Index: Integer; Value: Int64); override;
    function GetContent: string; override;
    procedure SetContent(const Value: string); override;
    function GetStatusCode: Integer; override;
    procedure SetStatusCode(Value: Integer); override;
    function GetLogMessage: string; override;
    procedure SetLogMessage(const Value: string); override;
  public
    constructor Crear(APeticion: TWebRequest);
    destructor Destroy; override;
    procedure SendResponse; override;
    procedure SendRedirect(const URI: string); override;
  end;

implementation

{ TPeticionFalsa }

constructor TPeticionFalsa.Crear(const AMetodo, ARuta, AConsulta, ACuerpo: string);
begin
  inherited Create;
  FMetodo := AMetodo;
  FRuta := ARuta;
  FConsulta := AConsulta;
  FCuerpo := TEncoding.UTF8.GetBytes(ACuerpo);
end;

function TPeticionFalsa.GetRawContent: TBytes;
begin
  Result := FCuerpo;
end;

function TPeticionFalsa.GetStringVariable(Index: Integer): string;
begin
  case Index of
    0: Result := FMetodo;
    3: Result := FConsulta;
    4: Result := FRuta;
    10: Result := '127.0.0.1:8080';
    15: Result := 'application/x-www-form-urlencoded; charset=utf-8';
    21: Result := '127.0.0.1';
  else
    Result := '';
  end;
end;

function TPeticionFalsa.GetDateVariable(Index: Integer): TDateTime;
begin
  Result := 0;
end;

function TPeticionFalsa.GetIntegerVariable(Index: Integer): Int64;
begin
  case Index of
    16: Result := Length(FCuerpo);
    24: Result := 8080;
  else
    Result := 0;
  end;
end;

function TPeticionFalsa.ReadClient(var Buffer; Count: Integer): Integer;
begin
  Result := 0;
end;

function TPeticionFalsa.ReadString(Count: Integer): string;
begin
  Result := '';
end;

function TPeticionFalsa.TranslateURI(const URI: string): string;
begin
  Result := URI;
end;

function TPeticionFalsa.WriteClient(var Buffer; Count: Integer): Integer;
begin
  Result := 0;
end;

function TPeticionFalsa.WriteString(const AString: string): Boolean;
begin
  Result := True;
end;

function TPeticionFalsa.WriteHeaders(StatusCode: Integer; const ReasonString, Headers: string): Boolean;
begin
  Result := True;
end;

function TPeticionFalsa.GetFieldByName(const Name: string): string;
begin
  if SameText(Name, 'Host') then
    Result := '127.0.0.1:8080'
  else if SameText(Name, 'Range') then
    Result := FRango
  else
    Result := '';
end;

{ TRespuestaFalsa }

constructor TRespuestaFalsa.Crear(APeticion: TWebRequest);
begin
  inherited Create(APeticion);
  FCampos := TDictionary<Integer, string>.Create;
  FEstado := 200;
end;

destructor TRespuestaFalsa.Destroy;
begin
  FCampos.Free;
  inherited Destroy;
end;

function TRespuestaFalsa.GetStringVariable(Index: Integer): string;
begin
  if not FCampos.TryGetValue(Index, Result) then
    Result := '';
end;

procedure TRespuestaFalsa.SetStringVariable(Index: Integer; const Value: string);
begin
  FCampos.AddOrSetValue(Index, Value);
end;

function TRespuestaFalsa.GetDateVariable(Index: Integer): TDateTime;
begin
  Result := 0;
end;

procedure TRespuestaFalsa.SetDateVariable(Index: Integer; const Value: TDateTime);
begin
end;

function TRespuestaFalsa.GetIntegerVariable(Index: Integer): Int64;
begin
  Result := 0;
end;

procedure TRespuestaFalsa.SetIntegerVariable(Index: Integer; Value: Int64);
begin
end;

function TRespuestaFalsa.GetContent: string;
begin
  Result := FContenido;
end;

procedure TRespuestaFalsa.SetContent(const Value: string);
begin
  FContenido := Value;
end;

function TRespuestaFalsa.GetStatusCode: Integer;
begin
  Result := FEstado;
end;

procedure TRespuestaFalsa.SetStatusCode(Value: Integer);
begin
  FEstado := Value;
end;

function TRespuestaFalsa.GetLogMessage: string;
begin
  Result := FRegistro;
end;

procedure TRespuestaFalsa.SetLogMessage(const Value: string);
begin
  FRegistro := Value;
end;

procedure TRespuestaFalsa.SendResponse;
begin
end;

procedure TRespuestaFalsa.SendRedirect(const URI: string);
begin
end;

end.
