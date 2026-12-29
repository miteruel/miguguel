// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Incorporacion;

// Documento para entrar en un proyecto ajeno: tamaño (archivos, unidades, clases, rutinas), puntos de entrada, capas y
// los pasos siguientes. Solo lee: usa consultas de solo lectura y las capas ya calculadas.

interface

uses
  MiGuguel.Datos.Trabajos;

type
  TIncorporacion = class sealed
  public
    /// <summary>Documento en Markdown para empezar en el trabajo: tamaño, por dónde empezar, capas y pasos siguientes.</summary>
    class function Documento(const ATrabajo: TTrabajo): string; static;
  end;

implementation

uses
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Busqueda.Capas,
  MiGuguel.Busqueda.Firmas,
  MiGuguel.Nucleo.Idioma;

const
  MaximoPuntos = 10;

/// <summary>Un número de una consulta de un solo valor, con el trabajo como único parámetro.</summary>
function Contar(const ASql: string; AId: Integer): Int64;
var
  LConsulta: TFDQuery;
begin
  Result := 0;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open(ASql, [AId]);
    if not LConsulta.Eof then
      Result := LConsulta.Fields[0].AsLargeInt;
    LConsulta.Close;
  finally
    TFabricaConexiones.DesbloquearLectura;
    LConsulta.Free;
  end;
end;

class function TIncorporacion.Documento(const ATrabajo: TTrabajo): string;
var
  LCapas: TResumenCapas;
  LPuntos: TArray<TPuntoEntrada>;
  LPunto: TPuntoEntrada;
  LTexto: TStringBuilder;
begin
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('# Incorporación: %s', [ATrabajo.Nombre]));
    LTexto.AppendLine;
    LTexto.AppendLine(TrF('Carpeta: `%s`', [ATrabajo.RutaRaiz]));
    LTexto.AppendLine;

    LTexto.AppendLine(Tr('## Tamaño'));
    LTexto.AppendLine(TrF('- Archivos .pas: %d', [Contar(
      'SELECT COUNT(*) FROM archivos WHERE trabajo_id = ? AND LOWER(extension) = ''pas''', ATrabajo.Id)]));
    LTexto.AppendLine(TrF('- Unidades: %d', [Contar(
      'SELECT COUNT(*) FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
      'WHERE a.trabajo_id = ? AND s.tipo = ''unit''', ATrabajo.Id)]));
    LTexto.AppendLine(TrF('- Clases: %d', [Contar(
      'SELECT COUNT(*) FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
      'WHERE a.trabajo_id = ? AND s.tipo = ''clase''', ATrabajo.Id)]));
    LTexto.AppendLine(TrF('- Rutinas: %d', [Contar(
      'SELECT COUNT(*) FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
      'WHERE a.trabajo_id = ? AND s.tipo IN (''procedure'', ''function'', ''constructor'', ''destructor'')', ATrabajo.Id)]));
    LTexto.AppendLine;

    LTexto.AppendLine(Tr('## Por dónde empezar'));
    LTexto.AppendLine(Tr('Rutinas públicas que ningún otro archivo usa. Son pistas: una rutina que llama una ruta ' +
        'web o un evento puede salir aquí aunque sí se use.'));
    LPuntos := TFirmas.PuntosEntrada(ATrabajo.Id, MaximoPuntos);
    if Length(LPuntos) = 0 then
      LTexto.AppendLine(Tr('- Ninguna todavía: prueba `contexto_inicial`.'))
    else
      for LPunto in LPuntos do
        LTexto.AppendLine('- `' + LPunto.Ruta + ':' + IntToStr(LPunto.Linea) + '` · ' + LPunto.Nombre);
    LTexto.AppendLine;

    LCapas := TCapas.Analizar(ATrabajo.Id);
    LTexto.AppendLine(Tr('## Capas'));
    LTexto.AppendLine(TrF('Orden, de arriba a abajo (cada capa puede usar las que están debajo): %s',
      [string.Join(' > ', LCapas.Orden)]));
    LTexto.AppendLine(TrF('Dependencias que van hacia arriba: %d. Con `reglas_propias` se pueden añadir reglas del ' +
        'proyecto.', [LCapas.TotalInfracciones]));
    LTexto.AppendLine;

    LTexto.AppendLine(Tr('## Pasos siguientes'));
    LTexto.AppendLine(Tr('- `contexto_inicial`: vocabulario, decisiones recientes y qué cambia junto.'));
    LTexto.AppendLine(Tr('- `recorrido`: recorrido guiado en cinco pasos.'));
    LTexto.AppendLine(Tr('- `glosario`: nombres de clases e interfaces que usa el equipo.'));
    LTexto.AppendLine(Tr('- `reglas_propias`: comprueba las reglas de `reglas-arquitectura.txt`, si el proyecto las ' +
        'tiene.'));

    Result := LTexto.ToString;
  finally
    LTexto.Free;
  end;
end;

end.
