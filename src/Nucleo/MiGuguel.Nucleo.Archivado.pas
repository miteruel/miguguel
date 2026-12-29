// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Archivado;

interface

const
  /// <summary>Nombre de la carpeta de archivo dentro de la raíz de cada trabajo. El indexador la ignora.</summary>
  NombreCarpetaArchivo = '_Archivados';

type
  /// <summary>
  /// Archivar archivos sin uso: se mueven a _Archivados, dentro de la raíz de su trabajo, conservando su ruta
  /// relativa (raiz\src\a.pas pasa a raiz\_Archivados\src\a.pas). Es recuperable: basta moverlos de vuelta.
  /// </summary>
  TArchivado = class sealed
  public
    /// <summary>Carpeta de archivo de un trabajo: ARutaRaiz\_Archivados.</summary>
    class function Carpeta(const ARutaRaiz: string): string; static;
    /// <summary>Destino de ARutaArchivo dentro de la carpeta de archivo. Vacío si el archivo no está bajo ARutaRaiz.</summary>
    class function Destino(const ARutaRaiz, ARutaArchivo: string): string; static;
    /// <summary>
    /// Mueve AOrigen a ADestino creando las carpetas. No sobrescribe: si ADestino existe, devuelve False. Vale con rutas
    /// de más de MAX_PATH (TRutaLarga).
    /// </summary>
    class function Mover(const AOrigen, ADestino: string; out AError: string): Boolean; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.SysUtils,
  MiGuguel.Nucleo.RutaLarga;

class function TArchivado.Carpeta(const ARutaRaiz: string): string;
begin
  Result := IncludeTrailingPathDelimiter(ARutaRaiz) + NombreCarpetaArchivo;
end;

class function TArchivado.Destino(const ARutaRaiz, ARutaArchivo: string): string;
var
  LRaiz: string;
begin
  Result := '';
  LRaiz := IncludeTrailingPathDelimiter(ARutaRaiz);
  if not SameText(Copy(ARutaArchivo, 1, Length(LRaiz)), LRaiz) then
    Exit;
  Result := Carpeta(ARutaRaiz) + PathDelim + Copy(ARutaArchivo, Length(LRaiz) + 1, MaxInt);
end;

class function TArchivado.Mover(const AOrigen, ADestino: string; out AError: string): Boolean;
begin
  AError := '';
  if not TRutaLarga.ExisteArchivo(AOrigen) then
  begin
    AError := Tr('El archivo ya no existe en el disco.');
    Exit(False);
  end;
  if TRutaLarga.Existe(ADestino) then
  begin
    AError := Tr('Ya hay un archivo en el destino.');
    Exit(False);
  end;
  try
    TRutaLarga.CrearCarpetas(ExtractFilePath(ADestino));
    TRutaLarga.Mover(AOrigen, ADestino);
    Result := True;
  except
    on E: Exception do
    begin
      AError := E.Message;
      Result := False;
    end;
  end;
end;

end.
