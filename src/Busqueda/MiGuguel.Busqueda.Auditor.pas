// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Auditor;

interface

type
  /// <summary>Lo que dijo el modelo sobre una rutina cambiada. Se guarda también como decisión del archivo.</summary>
  TVeredicto = record
    Rutina: string;
    Ruta: string;
    Linea: Integer;
    Texto: string;
  end;

  /// <summary>
  /// Modo auditor: un modelo local revisa las rutinas cambiadas en la última indexación y señala riesgos concretos
  /// (nil sin comprobar, excepciones tragadas, SQL armado por concatenación...). Nunca se ejecuta solo: lo pide alguien.
  /// Cada veredicto se guarda en el diario de decisiones, firmado como «auditor (modelo)».
  /// </summary>
  TAuditor = class sealed
  public const
    MaxRutinas = 5;
    MaxLineas = 80;
    MaxCaracteres = 6000;
  public
    class function Sistema: string; static;
    class function Auditar(ATrabajoId: Integer): TArray<TVeredicto>; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Semantica.Prompts,
  System.Generics.Collections,
  System.IOUtils,
  System.Math,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Decisiones,
  MiGuguel.Semantica.Proveedores,
  MiGuguel.Semantica.Interfaces;

type
  TRutinaCambiada = record
    Ruta: string;
    Nombre: string;
    Inicio: Integer;
    Fin: Integer;
  end;

class function TAuditor.Sistema: string;
begin
  Result := MiGuguel.Semantica.Prompts.TCatalogoPrompts.Texto(TCatalogoPrompts.Auditor);
end;

class function TAuditor.Auditar(ATrabajoId: Integer): TArray<TVeredicto>;
var
  LChat: IProveedorChat;
  LConsulta: TFDQuery;
  LRutinas: TList<TRutinaCambiada>;
  LRutina: TRutinaCambiada;
  LCache: TDictionary<string, TArray<string>>;
  LLineas: TArray<string>;
  LLista: TList<TVeredicto>;
  LVeredicto: TVeredicto;
  LCuerpo, LPregunta, LRespuesta: string;
  I, LFinal: Integer;
  LCorrecto: Boolean;
begin
  LChat := TProveedoresActuales.Chat;
  if not Assigned(LChat) then
    raise EArgumentException.Create(Tr('El auditor necesita el modelo de chat: pon SemanticaActiva=1 y OllamaModeloChat ' +
      'en MiGuguel.ini.'));

  LRutinas := TList<TRutinaCambiada>.Create;
  LCache := TDictionary<string, TArray<string>>.Create;
  LLista := TList<TVeredicto>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT DISTINCT a.ruta, s.nombre, s.linea_inicio, s.linea_fin ' +
        'FROM cambios c JOIN archivos a ON LOWER(a.ruta) = LOWER(c.ruta) ' +
        'JOIN simbolos s ON s.archivo_id = a.id ' +
        'WHERE c.trabajo_id = ? AND s.tipo IN (''procedure'', ''function'', ''constructor'', ''destructor'') ' +
        'AND s.linea_fin > s.linea_inicio ORDER BY a.ruta, s.linea_inicio LIMIT ?',
        [ATrabajoId, MaxRutinas]);
      while not LConsulta.Eof do
      begin
        LRutina.Ruta := LConsulta.Fields[0].AsString;
        LRutina.Nombre := LConsulta.Fields[1].AsString;
        LRutina.Inicio := LConsulta.Fields[2].AsInteger;
        LRutina.Fin := LConsulta.Fields[3].AsInteger;
        LRutinas.Add(LRutina);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.Desbloquear;
    end;

    // La lectura de archivos y la llamada al modelo se hacen fuera del lock: el modelo puede tardar.
    for LRutina in LRutinas do
    begin
      if not LCache.TryGetValue(LRutina.Ruta, LLineas) then
      begin
        LLineas := nil;
        if TFile.Exists(LRutina.Ruta) then
          try
            LLineas := TFile.ReadAllLines(LRutina.Ruta);
          except
            LLineas := nil;
          end;
        LCache.Add(LRutina.Ruta, LLineas);
      end;
      if (LRutina.Inicio < 1) or (LRutina.Inicio > Integer(Length(LLineas))) then
        Continue;

      LFinal := Min(LRutina.Fin, LRutina.Inicio + MaxLineas - 1);
      LCuerpo := '';
      for I := LRutina.Inicio to Min(LFinal, Integer(Length(LLineas))) do
        LCuerpo := LCuerpo + LLineas[I - 1] + sLineBreak;
      LPregunta := 'Rutina ' + LRutina.Nombre + ' en ' + LRutina.Ruta + ':' + IntToStr(LRutina.Inicio) + sLineBreak +
        '```pascal' + sLineBreak + LCuerpo + '```';
      if Length(LPregunta) > MaxCaracteres then
        LPregunta := Copy(LPregunta, 1, MaxCaracteres);

      LCorrecto := False;
      try
        LRespuesta := LChat.Responder(Sistema, LPregunta);
        LCorrecto := True;
      except
        on E: Exception do
          LRespuesta := 'No se pudo consultar al modelo: ' + E.Message;
      end;

      LVeredicto.Rutina := LRutina.Nombre;
      LVeredicto.Ruta := LRutina.Ruta;
      LVeredicto.Linea := LRutina.Inicio;
      LVeredicto.Texto := LRespuesta;
      LLista.Add(LVeredicto);
      // Un fallo del modelo no es un veredicto: se devuelve, pero no se guarda en el diario de decisiones.
      if LCorrecto then
        TDecisiones.Agregar(LRutina.Ruta, '[auditoría] ' + LRutina.Nombre + ': ' + LRespuesta,
          'auditor (' + LChat.NombreModelo + ')');
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
    LCache.Free;
    LRutinas.Free;
  end;
end;

end.
