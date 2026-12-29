// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.CompararTextos;

// Qué cambia entre dos resultados de la misma herramienta, línea a línea y sin mirar el orden: el texto de una herramienta
// es una lista más o menos larga, y lo que importa es qué entra y qué sale. No entiende lo que dice cada línea.

interface

type
  TLineaCambiada = record
    Antes: string;
    Ahora: string;
  end;

  TDiferenciaTextos = record
    Nuevas: TArray<string>;
    /// <summary>Estaban y ya no salen. Puede ser que se arreglaran, o que la herramienta solo enseñe las primeras.</summary>
    YaNo: TArray<string>;
    /// <summary>La misma línea con otras cifras.</summary>
    Cifras: TArray<TLineaCambiada>;
    function Igual: Boolean;
  end;

  TComparadorTextos = class sealed
  public
    /// <summary>
    /// Una línea que solo cambia de sitio en el archivo («Uno.pas:12» → «Uno.pas:15») o en lo que tardó cuenta como igual.
    /// </summary>
    class function Comparar(const AAntes, AAhora: string): TDiferenciaTextos; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.RegularExpressions,
  System.SysUtils;

function TDiferenciaTextos.Igual: Boolean;
begin
  Result := (Length(Nuevas) = 0) and (Length(YaNo) = 0) and (Length(Cifras) = 0);
end;

type
  TNormalizar = reference to function(const ALinea: string): string;

function Lineas(const ATexto: string): TArray<string>;
var
  LLinea: string;
  LLista: TList<string>;
begin
  LLista := TList<string>.Create;
  try
    for LLinea in ATexto.Replace(#13, '').Split([#10]) do
      if Trim(LLinea) <> '' then
        LLista.Add(Trim(LLinea));
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

/// <summary>
/// Quita de las dos listas las líneas con la misma clave, una por una, y las da emparejadas. Una clave vacía no se empareja.
/// </summary>
function Emparejar(var AAntes, AAhora: TArray<string>; const AClave: TNormalizar): TArray<TLineaCambiada>;
var
  LPorClave: TObjectDictionary<string, TQueue<Integer>>;
  LCola: TQueue<Integer>;
  LUsadas: TArray<Boolean>;
  LParejas: TList<TLineaCambiada>;
  LSobran: TList<string>;
  LPareja: TLineaCambiada;
  LClave, LLinea: string;
  I: Integer;
begin
  SetLength(LUsadas, Length(AAntes));
  LPorClave := TObjectDictionary<string, TQueue<Integer>>.Create([doOwnsValues]);
  LParejas := TList<TLineaCambiada>.Create;
  LSobran := TList<string>.Create;
  try
    for I := 0 to Integer(High(AAntes)) do
    begin
      LClave := AClave(AAntes[I]);
      if LClave = '' then
        Continue;
      if not LPorClave.TryGetValue(LClave, LCola) then
      begin
        LCola := TQueue<Integer>.Create;
        LPorClave.Add(LClave, LCola);
      end;
      LCola.Enqueue(I);
    end;
    for LLinea in AAhora do
    begin
      LClave := AClave(LLinea);
      if (LClave <> '') and LPorClave.TryGetValue(LClave, LCola) and (LCola.Count > 0) then
      begin
        I := LCola.Dequeue;
        LUsadas[I] := True;
        LPareja.Antes := AAntes[I];
        LPareja.Ahora := LLinea;
        LParejas.Add(LPareja);
      end
      else
        LSobran.Add(LLinea);
    end;
    AAhora := LSobran.ToArray;
    LSobran.Clear;
    for I := 0 to Integer(High(AAntes)) do
      if not LUsadas[I] then
        LSobran.Add(AAntes[I]);
    AAntes := LSobran.ToArray;
    Result := LParejas.ToArray;
  finally
    LSobran.Free;
    LParejas.Free;
    LPorClave.Free;
  end;
end;

class function TComparadorTextos.Comparar(const AAntes, AAhora: string): TDiferenciaTextos;
var
  LAntes, LAhora: TArray<string>;
  LPosicion, LNumeroDeLinea, LDuracion, LCifra, LLetra: TRegEx;
begin
  LPosicion := TRegEx.Create('(\.[A-Za-z]\w{0,7}):\d+(:\d+)?');
  LNumeroDeLinea := TRegEx.Create('\b(l[ií]neas?|lines?) \d+( ?[-–] ?\d+)?', [roIgnoreCase]);
  LDuracion := TRegEx.Create('\b\d+([.,]\d+)? ?(ms|s|segundos|seconds)\b');
  LCifra := TRegEx.Create('\d+([.,]\d+)*');
  LLetra := TRegEx.Create('\p{L}');
  LAntes := Lineas(AAntes);
  LAhora := Lineas(AAhora);
  Emparejar(LAntes, LAhora,
    function(const ALinea: string): string
    begin
      Result := LDuracion.Replace(LNumeroDeLinea.Replace(LPosicion.Replace(ALinea, '$1:#'), '$1 #'), '# s');
    end);
  Result.Cifras := Emparejar(LAntes, LAhora,
    function(const ALinea: string): string
    begin
      // Sin letras, la línea es solo cifras y se parecería a cualquier otra.
      if LCifra.IsMatch(ALinea) and LLetra.IsMatch(ALinea) then
        Result := LCifra.Replace(ALinea, '#')
      else
        Result := '';
    end);
  Result.Nuevas := LAhora;
  Result.YaNo := LAntes;
end;

end.
