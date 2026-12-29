// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.BorradorRevision;

interface

type
  /// <summary>Un archivo cambiado en la última indexación, con su unidad y los resúmenes que la explican.</summary>
  TCambioRevision = record
    Ruta: string;
    Unidad: string;
    Resumen: string;
    CarpetaRuta: string;
    CarpetaResumen: string;
  end;

  /// <summary>Un archivo que no cambió pero usa una unidad que sí, y que conviene revisar.</summary>
  TDependienteRevision = record
    Ruta: string;
    Unidad: string;
  end;

  /// <summary>
  /// Borrador de revisión de un cambio, en Markdown: qué cambia, qué conviene revisar por depender de lo cambiado y el
  /// orden de lectura de las unidades cambiadas. Solo da forma al texto; los datos llegan ya calculados.
  /// </summary>
  TRevision = class sealed
  public
    class function Markdown(const ATrabajo: string; const ACambios: TArray<TCambioRevision>;
      const ADependientes: TArray<TDependienteRevision>; const AOrden: TArray<string>): string; static;
  end;

implementation

uses
  System.Classes,
  System.SysUtils,
  MiGuguel.Nucleo.Idioma;

class function TRevision.Markdown(const ATrabajo: string; const ACambios: TArray<TCambioRevision>;
  const ADependientes: TArray<TDependienteRevision>; const AOrden: TArray<string>): string;
var
  LTexto: TStringBuilder;
  LCarpeta: string;
  I: Integer;
begin
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('# Revisión sugerida: %s', [ATrabajo]));
    LTexto.AppendLine;
    if Length(ACambios) = 0 then
      LTexto.AppendLine(Tr('La última indexación no tiene unidades cambiadas.'))
    else
    begin
      LTexto.AppendLine(Tr('## Qué cambia'));
      LCarpeta := '';
      for I := 0 to Integer(High(ACambios)) do
      begin
        if ACambios[I].CarpetaRuta <> LCarpeta then
        begin
          LCarpeta := ACambios[I].CarpetaRuta;
          LTexto.AppendLine;
          LTexto.AppendLine('### ' + LCarpeta);
          if ACambios[I].CarpetaResumen <> '' then
            LTexto.AppendLine(ACambios[I].CarpetaResumen);
        end;
        LTexto.AppendLine('- `' + ACambios[I].Unidad + '` (' + ACambios[I].Ruta + ')');
        if ACambios[I].Resumen <> '' then
          LTexto.AppendLine('  ' + ACambios[I].Resumen);
      end;
    end;

    LTexto.AppendLine;
    LTexto.AppendLine(Tr('## Qué revisar'));
    if Length(ADependientes) = 0 then
      LTexto.AppendLine(Tr('Ningún archivo sin cambios usa las unidades cambiadas.'))
    else
      for I := 0 to Integer(High(ADependientes)) do
        LTexto.AppendLine('- ' + ADependientes[I].Ruta + ' usa `' + ADependientes[I].Unidad + '`');

    LTexto.AppendLine;
    LTexto.AppendLine(Tr('## Orden de lectura'));
    if Length(AOrden) = 0 then
      LTexto.AppendLine(Tr('Sin orden: no hay unidades cambiadas.'))
    else
      for I := 0 to Integer(High(AOrden)) do
        LTexto.AppendLine(IntToStr(I + 1) + '. `' + AOrden[I] + '`');

    Result := LTexto.ToString;
  finally
    LTexto.Free;
  end;
end;

end.
