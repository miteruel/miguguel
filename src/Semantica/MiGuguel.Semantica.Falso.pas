// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Semantica.Falso;

interface

uses
  MiGuguel.Semantica.Interfaces;

type
  /// <summary>
  /// Proveedor de pruebas: vectores deterministas derivados del texto. No necesita ningún modelo,
  /// así que sirve para probar la capa de embeddings sin Ollama.
  /// </summary>
  TProveedorEmbeddingsFalso = class(TInterfacedObject, IProveedorEmbeddings)
  public
    function NombreModelo: string;
    function Dimension: Integer;
    function GenerarEmbeddings(const ATextos: TArray<string>): TArray<TArray<Single>>;
  end;

  /// <summary>
  /// Chat de pruebas: devuelve una respuesta fija y guarda lo que recibió, para comprobar el prompt sin un modelo.
  /// </summary>
  TProveedorChatFalso = class(TInterfacedObject, IProveedorChat)
  strict private
    FRespuesta: string;
    FLlamadas: Integer;
    FUltimoSistema: string;
    FUltimoUsuario: string;
  public
    constructor Create(const ARespuesta: string = 'Respuesta de prueba [1].');
    function NombreModelo: string;
    function Responder(const ASistema, APregunta: string): string;
    property Llamadas: Integer read FLlamadas;
    property UltimoSistema: string read FUltimoSistema;
    property UltimoUsuario: string read FUltimoUsuario;
  end;

implementation

const
  DimensionFalsa = 8;

constructor TProveedorChatFalso.Create(const ARespuesta: string);
begin
  inherited Create;
  FRespuesta := ARespuesta;
end;

function TProveedorChatFalso.NombreModelo: string;
begin
  Result := 'chat-falso';
end;

function TProveedorChatFalso.Responder(const ASistema, APregunta: string): string;
begin
  Inc(FLlamadas);
  FUltimoSistema := ASistema;
  FUltimoUsuario := APregunta;
  Result := FRespuesta;
end;

function TProveedorEmbeddingsFalso.NombreModelo: string;
begin
  Result := 'falso-determinista';
end;

function TProveedorEmbeddingsFalso.Dimension: Integer;
begin
  Result := DimensionFalsa;
end;

function TProveedorEmbeddingsFalso.GenerarEmbeddings(const ATextos: TArray<string>): TArray<TArray<Single>>;
var
  I, D, K: Integer;
  LSuma: Int64;
begin
  SetLength(Result, Integer(Length(ATextos)));
  for I := 0 to Integer(Length(ATextos)) - 1 do
  begin
    SetLength(Result[I], DimensionFalsa);
    for D := 0 to DimensionFalsa - 1 do
    begin
      // Suma ponderada de los códigos de los caracteres: igual texto, igual vector.
      LSuma := 0;
      for K := 1 to Length(ATextos[I]) do
        LSuma := (LSuma + Ord(ATextos[I][K]) * (D + 1)) mod 100003;
      Result[I][D] := (LSuma mod 1000) / 1000;
    end;
  end;
end;

end.
