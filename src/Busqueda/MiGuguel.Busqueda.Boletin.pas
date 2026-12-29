// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Boletin;

interface

type
  /// <summary>Un cambio de ultraresumen: la carpeta, cuándo se dejó la versión anterior y la frase de lo que cambió.</summary>
  TCambioCarpeta = record
    Ruta: string;
    Fecha: string;
    Cambio: string;
  end;

  /// <summary>
  /// Boletín de cambios en Markdown: por carpeta, qué ha cambiado en su ultraresumen desde una fecha. Solo da forma al
  /// texto; los datos llegan ya ordenados por carpeta y, dentro de cada una, de más reciente a más antiguo.
  /// </summary>
  TBoletin = class sealed
  public
    class function Markdown(const ATrabajo, ADesde: string; const ACambios: TArray<TCambioCarpeta>): string; static;
  end;

implementation

uses
  System.Classes,
  System.SysUtils;

class function TBoletin.Markdown(const ATrabajo, ADesde: string; const ACambios: TArray<TCambioCarpeta>): string;
var
  LTexto: TStringBuilder;
  LRuta: string;
  I: Integer;
begin
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine('# Boletín de cambios: ' + ATrabajo);
    LTexto.AppendLine;
    LTexto.AppendLine('Cambios de los ultraresúmenes desde ' + ADesde + '.');
    if Length(ACambios) = 0 then
    begin
      LTexto.AppendLine;
      LTexto.AppendLine('No hay cambios en el periodo.');
    end
    else
    begin
      LRuta := '';
      for I := 0 to Integer(High(ACambios)) do
      begin
        if ACambios[I].Ruta <> LRuta then
        begin
          LRuta := ACambios[I].Ruta;
          LTexto.AppendLine;
          LTexto.AppendLine('## ' + LRuta);
          LTexto.AppendLine;
        end;
        if ACambios[I].Cambio = '' then
          LTexto.AppendLine('- ' + ACambios[I].Fecha + ': resumen actualizado (sin frase de cambio).')
        else
          LTexto.AppendLine('- ' + ACambios[I].Fecha + ': ' + ACambios[I].Cambio);
      end;
    end;
    Result := LTexto.ToString;
  finally
    LTexto.Free;
  end;
end;

end.
