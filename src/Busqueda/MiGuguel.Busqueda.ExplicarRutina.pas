// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.ExplicarRutina;

// Código de una rutina indexada, listo para que el modelo de chat lo explique (herramienta MCP explicar_rutina). Solo
// lee: el código sale del índice y del archivo. No llama al modelo; eso lo hace quien usa este texto.

interface

type
  TExplicarRutina = class sealed
  public
    /// <summary>Cabecera y código de la rutina ANombre (sin clase) del trabajo. False con AError si no existe.</summary>
    class function Fuente(ATrabajoId: Integer; const ANombre: string; out AFuente, AError: string): Boolean; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.IOUtils,
  System.Math,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

const
  // Lo que se manda al modelo: una rutina muy larga se corta, y se avisa.
  MaximoCaracteres = 6000;

class function TExplicarRutina.Fuente(ATrabajoId: Integer; const ANombre: string; out AFuente, AError: string): Boolean;
var
  LConsulta: TFDQuery;
  LPadre, LNombreRutina, LFirma, LRuta: string;
  LInicio, LFin, I: Integer;
  LEncontrada: Boolean;
  LLineas: TArray<string>;
  LCodigo: TStringBuilder;
begin
  Result := False;
  AFuente := '';
  AError := '';
  LEncontrada := False;
  LInicio := 0;
  LFin := 0;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT s.padre, s.nombre, s.firma, a.ruta, s.linea_inicio, s.linea_fin FROM simbolos s ' +
        'JOIN archivos a ON a.id = s.archivo_id ' +
        'WHERE a.trabajo_id = ? AND s.nombre_minusculas = ? AND s.tipo IN (''procedure'', ''function'', ''constructor'', ''destructor'') ' +
        'ORDER BY (s.linea_fin - s.linea_inicio) DESC, a.ruta_minusculas, s.linea_inicio LIMIT 1',
        [ATrabajoId, LowerCase(ANombre)]);
      if not LConsulta.Eof then
      begin
        LEncontrada := True;
        LPadre := LConsulta.Fields[0].AsString;
        LNombreRutina := LConsulta.Fields[1].AsString;
        LFirma := LConsulta.Fields[2].AsString;
        LRuta := LConsulta.Fields[3].AsString;
        LInicio := LConsulta.Fields[4].AsInteger;
        LFin := LConsulta.Fields[5].AsInteger;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;

  if not LEncontrada then
  begin
    AError := TrF('No hay ninguna rutina llamada «%s» en el trabajo.', [ANombre]);
    Exit;
  end;

  // El archivo se lee fuera del cerrojo.
  try
    LLineas := TFile.ReadAllLines(LRuta, TEncoding.UTF8);
  except
    AError := Tr('No se puede leer el archivo de la rutina ahora mismo.');
    Exit;
  end;

  LCodigo := TStringBuilder.Create;
  try
    for I := LInicio to Integer(Min(LFin, Integer(Length(LLineas)))) do
    begin
      if I < 1 then
        Continue;
      LCodigo.AppendLine(LLineas[I - 1]);
      if LCodigo.Length > MaximoCaracteres then
      begin
        LCodigo.AppendLine('… (rutina cortada: es más larga de lo que se manda al modelo)');
        Break;
      end;
    end;
    if LPadre <> '' then
      AFuente := 'Rutina ' + LPadre + '.' + LNombreRutina + ' (' + LFirma + ') en ' + ExtractFileName(LRuta) + ', línea ' +
        IntToStr(LInicio) + sLineBreak + sLineBreak + LCodigo.ToString
    else
      AFuente := 'Rutina ' + LNombreRutina + ' (' + LFirma + ') en ' + ExtractFileName(LRuta) + ', línea ' +
        IntToStr(LInicio) + sLineBreak + sLineBreak + LCodigo.ToString;
    Result := True;
  finally
    LCodigo.Free;
  end;
end;

end.
