// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Secretos;

// Busca secretos en los archivos de texto de un trabajo indexado (herramienta MCP secretos). Los patrones y la regla de
// cada línea están en MiGuguel.Nucleo.Secretos. Solo lee: nunca devuelve el valor de la clave, solo archivo, línea y tipo.

interface

uses
  MiGuguel.Datos.Trabajos;

type
  TBusquedaSecretos = class sealed
  public
    /// <summary>Hallazgos «ruta:linea (tipo)» de los archivos de texto del trabajo, como mucho AMaximo.</summary>
    class function Buscar(ATrabajoId, AMaximo: Integer): TArray<string>; static;
    /// <summary>Informe en Markdown de los secretos posibles del trabajo, sin mostrar sus valores.</summary>
    class function Informe(const ATrabajo: TTrabajo): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.IOUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Nucleo.Secretos,
  MiGuguel.Nucleo.Idioma;

const
  MaximoHallazgos = 100;
  MaximoBytesArchivo = 2 * 1024 * 1024;
  ExtensionesTexto: array[0..14] of string = ('pas', 'dpr', 'dproj', 'ini', 'md', 'cmd', 'ps1', 'json', 'txt',
    'yml', 'yaml', 'xml', 'html', 'env', 'config');

class function TBusquedaSecretos.Informe(const ATrabajo: TTrabajo): string;
var
  LHallazgos: TArray<string>;
  LTexto: TStringBuilder;
  I: Integer;
begin
  LHallazgos := Buscar(ATrabajo.Id, MaximoHallazgos);
  LTexto := TStringBuilder.Create;
  try
    LTexto.AppendLine(TrF('# Secretos posibles: %s', [ATrabajo.Nombre]));
    LTexto.AppendLine;
    if Length(LHallazgos) = 0 then
      LTexto.AppendLine(Tr('No se ha encontrado ninguna clave ni contraseña en los archivos de texto del trabajo.'))
    else
    begin
      for I := 0 to Integer(High(LHallazgos)) do
        LTexto.AppendLine('- ' + LHallazgos[I]);
      if Length(LHallazgos) >= MaximoHallazgos then
        LTexto.AppendLine(TrF('… se muestran los primeros %d.', [MaximoHallazgos]));
      LTexto.AppendLine;
      LTexto.AppendLine(Tr('Son pistas: un falso positivo es posible. El valor no se muestra; revisa la línea en el ' +
          'archivo.'));
    end;
    Result := LTexto.ToString;
  finally
    LTexto.Free;
  end;
end;

class function TBusquedaSecretos.Buscar(ATrabajoId, AMaximo: Integer): TArray<string>;
var
  LConsulta: TFDQuery;
  LRutas: TList<string>;
  LRuta, LExt, LTexto, LTipo: string;
  LLineas: TArray<string>;
  LLista: TList<string>;
  LEsTexto: Boolean;
  I, J: Integer;
begin
  LRutas := TList<string>.Create;
  LLista := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    // La lista de archivos se lee con el cerrojo; el contenido se lee después, sin cerrojo.
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT ruta, LOWER(extension), tamano FROM archivos WHERE trabajo_id = ? ORDER BY ruta', [ATrabajoId]);
      while not LConsulta.Eof do
      begin
        LExt := LConsulta.Fields[1].AsString;
        LEsTexto := False;
        for J := Low(ExtensionesTexto) to High(ExtensionesTexto) do
          if LExt = ExtensionesTexto[J] then
            LEsTexto := True;
        if LEsTexto and (LConsulta.Fields[2].AsLargeInt <= MaximoBytesArchivo) then
          LRutas.Add(LConsulta.Fields[0].AsString);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;

    for LRuta in LRutas do
    begin
      if LLista.Count >= AMaximo then
        Break;
      try
        LTexto := TFile.ReadAllText(LRuta, TEncoding.UTF8);
      except
        // Un archivo que no se puede leer ahora mismo no detiene la búsqueda.
        Continue;
      end;
      LLineas := LTexto.Replace(#13#10, #10).Split([#10]);
      for I := 0 to Integer(High(LLineas)) do
        if (LLista.Count < AMaximo) and TSecretos.Linea(LLineas[I], LTipo) then
          LLista.Add(LRuta + ':' + IntToStr(I + 1) + ' (' + LTipo + ')');
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
    LRutas.Free;
  end;
end;

end.
