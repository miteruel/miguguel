// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Parsers.Texto;

interface

uses
  MiGuguel.Parsers.Interfaz;

type
  /// <summary>
  /// Analizador genérico para extensiones sin analizador propio: líneas y subpalabras,
  /// sin símbolos. Todo el texto es un único fragmento de sección.
  /// </summary>
  TAnalizadorTextoPlano = class(TInterfacedObject, IAnalizadorArchivo)
  public
    function Extensiones: TArray<string>;
    function Analizar(const ATexto: string): TResultadoAnalisis;
  end;

implementation

function TAnalizadorTextoPlano.Extensiones: TArray<string>;
begin
  Result := nil;
end;

function TAnalizadorTextoPlano.Analizar(const ATexto: string): TResultadoAnalisis;
var
  LLineas: TArray<string>;
  LFragmento: TFragmentoAnalizado;
begin
  LLineas := TLineas.Dividir(ATexto);
  Result.Lineas := TLineas.Construir(LLineas);
  Result.Simbolos := nil;
  Result.Fragmentos := nil;
  if ATexto <> '' then
  begin
    LFragmento.SimboloIndice := -1;
    LFragmento.LineaInicio := 1;
    LFragmento.LineaFin := Integer(Length(LLineas));
    LFragmento.Texto := ATexto;
    Result.Fragmentos := [LFragmento];
  end;
end;

end.
