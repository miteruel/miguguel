// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Libro;

// Los capítulos del libro (docs\libro) para leerlo en la web. El PDF lo hace tools\generar-libro.py, con las mismas partes.

interface

type
  TCapituloLibro = record
    /// <summary>Nombre del archivo sin extensión: 05-usos-y-firmas.</summary>
    Nombre: string;
    Ruta: string;
    Titulo: string;
    Parte: string;
  end;

  TLibro = class sealed
  public
    /// <summary>Los capítulos y después los apéndices, en su orden. Vacío si no está la carpeta.</summary>
    class function Capitulos(const ACarpeta: string): TArray<TCapituloLibro>; static;
    /// <summary>Parte del libro de un archivo, por su número o su letra. Vacía si no es de ninguna.</summary>
    class function ParteDe(const ANombre: string): string; static;
    /// <summary>Ruta de una imagen del libro, o vacía si el nombre no es válido o no existe.</summary>
    class function Imagen(const ACarpeta, ANombre: string): string; static;
  end;

implementation

uses
  System.Classes,
  System.Generics.Collections,
  System.IOUtils,
  System.RegularExpressions,
  System.SysUtils;

class function TLibro.ParteDe(const ANombre: string): string;
type
  TParte = record
    Hasta: Integer;
    Titulo: string;
  end;
const
  // El libro solo está en español: sus títulos no se traducen.
  Partes: array[0..8] of TParte = (
    (Hasta: 3; Titulo: 'Parte 1. Por qué existe MiGuguel'),
    (Hasta: 7; Titulo: 'Parte 2. Encontrar'),
    (Hasta: 11; Titulo: 'Parte 3. Entender'),
    (Hasta: 15; Titulo: 'Parte 4. Cambiar con seguridad'),
    (Hasta: 20; Titulo: 'Parte 5. Mantener limpio'),
    (Hasta: 25; Titulo: 'Parte 6. Seguir a tus agentes'),
    (Hasta: 28; Titulo: 'Parte 7. Trabajar en equipo'),
    (Hasta: 33; Titulo: 'Parte 8. Por dentro y por fuera'),
    (Hasta: 34; Titulo: 'Epílogo'));
var
  LNumero, I: Integer;
begin
  Result := '';
  if TRegEx.IsMatch(ANombre, '^[A-F]-') then
    Exit('Apéndices');
  LNumero := StrToIntDef(Copy(ANombre, 1, 2), 0);
  if LNumero > 0 then
    for I := Low(Partes) to High(Partes) do
      if LNumero <= Partes[I].Hasta then
        Exit(Partes[I].Titulo);
end;

/// <summary>El título: la primera línea, «# Título».</summary>
function TituloDe(const ARuta: string): string;
var
  LLector: TStreamReader;
begin
  LLector := TStreamReader.Create(ARuta, TEncoding.UTF8);
  try
    Result := Trim(LLector.ReadLine.TrimLeft(['#', ' ', #$FEFF])).Replace('`', '');
  finally
    LLector.Free;
  end;
end;

class function TLibro.Capitulos(const ACarpeta: string): TArray<TCapituloLibro>;
var
  LRutas: TArray<string>;
  LRuta: string;
  LCapitulo: TCapituloLibro;
begin
  Result := nil;
  if not TDirectory.Exists(ACarpeta) then
    Exit;
  LRutas := TDirectory.GetFiles(ACarpeta, '*.md');
  TArray.Sort<string>(LRutas); // Las cifras van antes que las letras.
  for LRuta in LRutas do
  begin
    LCapitulo.Nombre := TPath.GetFileNameWithoutExtension(LRuta);
    LCapitulo.Parte := ParteDe(LCapitulo.Nombre);
    if (LCapitulo.Parte = '') or not TRegEx.IsMatch(LCapitulo.Nombre, '^(\d\d|[A-F])-[a-z0-9-]+$') then
      Continue;
    LCapitulo.Ruta := LRuta;
    LCapitulo.Titulo := TituloDe(LRuta);
    Result := Result + [LCapitulo];
  end;
end;

class function TLibro.Imagen(const ACarpeta, ANombre: string): string;
var
  LCarpeta: string;
begin
  if TRegEx.IsMatch(ANombre, '\A[a-z0-9-]+\.(svg|png)\z') then
    for LCarpeta in TArray<string>.Create('imagenes', 'generado\paginas') do
    begin
      Result := TPath.Combine(TPath.Combine(ACarpeta, LCarpeta), ANombre);
      if TFile.Exists(Result) then
        Exit;
    end;
  Result := '';
end;

end.
