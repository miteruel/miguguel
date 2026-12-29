// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Adaptadores.Interfaz;

interface

uses
  System.SysUtils;

type
  /// <summary>Un trozo de texto de un archivo, con su ubicación legible (hoja y celda, fila, párrafo, tabla...).</summary>
  TFragmentoExtraido = record
    Ubicacion: string;
    Texto: string;
  end;

  /// <summary>Error al extraer el contenido de un archivo: el archivo se registra como ignorado con este mensaje.</summary>
  EAdaptadorError = class(Exception);

  /// <summary>
  /// Convierte un formato que no es texto en fragmentos de texto con su ubicación. El motor lo indexa como texto
  /// plano, con la ubicación delante de cada línea. Las implementaciones no ejecutan nada del archivo.
  /// </summary>
  IAdaptadorFormato = interface
    ['{7A1C4E2B-5D3F-4B8A-9E6C-2F1D0B3A8C57}']
    function Extensiones: TArray<string>;
    /// <summary>Fragmentos del archivo. Lanza EAdaptadorError si el archivo no se puede leer o no cumple los límites.</summary>
    function Extraer(const ARuta: string): TArray<TFragmentoExtraido>;
  end;

implementation

end.
