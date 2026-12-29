// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.UsosCompilador;

// Lee el informe que escribe tools\comprobar-uses-compilador.ps1: una fila por cláusula uses, con su veredicto
// (sin_uso_compilador, usada, revisar_inicializacion, no_analizable), la unidad, la sección, la unidad usada y el archivo.
// Funciones puras: no toca la base ni ejecuta nada.

interface

type
  /// <summary>Una fila del informe. Ruta: el archivo de la unidad que tiene la cláusula.</summary>
  TFilaUsoCompilador = record
    Veredicto: string;
    Unidad: string;
    Seccion: string;
    Usa: string;
    Ruta: string;
  end;

  TUsosCompilador = class sealed
  public
    /// <summary>Filas del informe de ARuta. Vacío si el archivo no existe. Las líneas mal formadas se saltan.</summary>
    class function Leer(const ARuta: string): TArray<TFilaUsoCompilador>; static;
    /// <summary>Las filas que coinciden con el veredicto (vacío = todos) y con la unidad (contiene el texto, sin mayúsculas).</summary>
    class function Filtrar(const AFilas: TArray<TFilaUsoCompilador>; const AVeredicto, AUnidad: string): TArray<TFilaUsoCompilador>; static;
  end;

implementation

uses
  System.Classes,
  System.Generics.Collections,
  System.IOUtils,
  System.StrUtils,
  System.SysUtils;

class function TUsosCompilador.Leer(const ARuta: string): TArray<TFilaUsoCompilador>;
var
  LLineas: TArray<string>;
  LLinea: string;
  LCampos: TArray<string>;
  LLista: TList<TFilaUsoCompilador>;
  LFila: TFilaUsoCompilador;
begin
  Result := nil;
  if not TFile.Exists(ARuta) then
    Exit;
  LLineas := TFile.ReadAllLines(ARuta, TEncoding.UTF8);
  LLista := TList<TFilaUsoCompilador>.Create;
  try
    for LLinea in LLineas do
    begin
      LCampos := LLinea.Split([#9]);
      // Cinco campos: veredicto, unidad, sección, unidad usada y archivo.
      if Length(LCampos) <> 5 then
        Continue;
      LFila.Veredicto := LCampos[0];
      LFila.Unidad := LCampos[1];
      LFila.Seccion := LCampos[2];
      LFila.Usa := LCampos[3];
      LFila.Ruta := LCampos[4];
      LLista.Add(LFila);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TUsosCompilador.Filtrar(const AFilas: TArray<TFilaUsoCompilador>; const AVeredicto,
  AUnidad: string): TArray<TFilaUsoCompilador>;
var
  LFila: TFilaUsoCompilador;
  LLista: TList<TFilaUsoCompilador>;
begin
  LLista := TList<TFilaUsoCompilador>.Create;
  try
    for LFila in AFilas do
    begin
      if (AVeredicto <> '') and not SameText(LFila.Veredicto, AVeredicto) then
        Continue;
      if (AUnidad <> '') and not ContainsText(LFila.Unidad, AUnidad) then
        Continue;
      LLista.Add(LFila);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

end.
