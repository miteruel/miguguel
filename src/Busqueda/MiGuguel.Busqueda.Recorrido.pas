// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Recorrido;

interface

type
  /// <summary>Un paso del recorrido: qué se mira, qué dice el índice y qué pregunta conviene responder antes de seguir.</summary>
  TPasoRecorrido = record
    Titulo: string;
    Texto: string;
    Pregunta: string;
  end;

  /// <summary>
  /// Recorrido guiado de un proyecto en cinco pasos: forma general, puntos de entrada, núcleo, deuda y decisiones.
  /// Cada paso termina con una pregunta: el recorrido enseña a leer el código, no solo a resumirlo.
  /// </summary>
  TRecorrido = class sealed
  public const
    TotalPasos = 5;
  public
    class function Paso(ATrabajoId: Integer; const ANombre, ARaiz: string; ANumero: Integer): TPasoRecorrido; static;
    /// <summary>Unidades de prueba del trabajo (en una carpeta tests o test). Nadie las usa, pero no son puntos de entrada.</summary>
    class function UnidadesDePrueba(const ANombre: string): TArray<string>; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Busqueda.Glosario,
  MiGuguel.Busqueda.Mapa,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Decisiones,
  MiGuguel.Nucleo.Idioma;

function EnLista(const AValores: TArray<string>; const AValor: string): Boolean;
var
  LItem: string;
begin
  Result := False;
  for LItem in AValores do
    if SameText(LItem, AValor) then
      Exit(True);
end;

class function TRecorrido.UnidadesDePrueba(const ANombre: string): TArray<string>;
var
  LConsulta: TFDQuery;
  LLista: TList<string>;
begin
  LLista := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT DISTINCT s.nombre FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
        'WHERE s.tipo = ''unit'' AND (a.ruta_minusculas LIKE ''%\tests\%'' OR a.ruta_minusculas LIKE ''%\test\%'') ' +
        'AND a.trabajo_id IN (SELECT id FROM trabajos WHERE nombre = ? COLLATE NOCASE)', [ANombre]);
      while not LConsulta.Eof do
      begin
        LLista.Add(LConsulta.Fields[0].AsString);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TRecorrido.Paso(ATrabajoId: Integer; const ANombre, ARaiz: string; ANumero: Integer): TPasoRecorrido;
var
  LMapa: TMapaCapas;
  LNodo: TNodoMapa;
  LTermino: TTerminoGlosario;
  LDecisiones: TArray<TDecision>;
  LDecision: TDecision;
  LCapaMaxima, LCuenta: Integer;
  LTexto: string;
  LPruebas: TArray<string>;
begin
  LMapa := TMapa.Construir(ANombre);
  LPruebas := UnidadesDePrueba(ANombre);
  LCapaMaxima := 0;
  for LNodo in LMapa.Nodos do
    if LNodo.Capa > LCapaMaxima then
      LCapaMaxima := LNodo.Capa;

  case ANumero of
    1:
      begin
        Result.Titulo := Tr('Forma general');
        Result.Texto := TrF('%d unidades, %d dependencias y %d capas.', [LMapa.TotalNodos, LMapa.TotalAristas,
          LCapaMaxima + 1]);
        Result.Pregunta := Tr('Antes de leer nada: ¿qué unidad crees que arranca la aplicación?');
      end;
    2:
      begin
        LTexto := '';
        LCuenta := 0;
        for LNodo in LMapa.Nodos do
          if (LNodo.Capa = 0) and (LCuenta < 10) and not EnLista(LPruebas, LNodo.Nombre) then
          begin
            if LTexto <> '' then
              LTexto := LTexto + ', ';
            LTexto := LTexto + LNodo.Nombre;
            Inc(LCuenta);
          end;
        Result.Titulo := Tr('Puntos de entrada');
        if LTexto = '' then
          Result.Texto := Tr('Ninguna unidad queda en la capa superior: todo se usa desde algún sitio.')
        else
          Result.Texto := TrF('Nadie las usa, así que son el punto de partida: %s.', [LTexto]);
        Result.Pregunta := Tr('¿Cuál de estas unidades llama al resto, y cómo lo has deducido?');
      end;
    3:
      begin
        LTexto := '';
        LCuenta := 0;
        for LTermino in TGlosario.Terminos('', ANombre) do
        begin
          if LCuenta >= 10 then
            Break;
          LTexto := LTexto + sLineBreak + '- ' + TrF('%s · %s · usos: %d', [LTermino.Nombre, LTermino.Ruta,
            LTermino.Usos]);
          Inc(LCuenta);
        end;
        Result.Titulo := Tr('Núcleo del código');
        if LTexto = '' then
          Result.Texto := Tr('No hay clases ni registros indexados.')
        else
          Result.Texto := TrF('Los tipos más usados, que suelen cargar con la lógica principal:%s', [LTexto]);
        Result.Pregunta := Tr('¿Qué hace el tipo más usado, y qué diría de él su nombre?');
      end;
    4:
      begin
        LTexto := '';
        LCuenta := 0;
        for LNodo in LMapa.Nodos do
          if LNodo.EnCiclo and (LCuenta < 10) then
          begin
            if LTexto <> '' then
              LTexto := LTexto + ', ';
            LTexto := LTexto + LNodo.Nombre;
            Inc(LCuenta);
          end;
        Result.Titulo := Tr('Deuda estructural');
        if LMapa.Ciclos = 0 then
          Result.Texto := Tr('No hay dependencias circulares. Buena señal.')
        else
          Result.Texto := TrF('%d grupos en ciclo, entre ellos: %s.', [LMapa.Ciclos, LTexto]);
        Result.Pregunta := Tr('¿Qué ciclo romperías primero, y qué dependencia moverías para hacerlo?');
      end;
    5:
      begin
        LDecisiones := TDecisiones.DeRaiz(ARaiz, 5);
        LTexto := '';
        for LDecision in LDecisiones do
          LTexto := LTexto + sLineBreak + '- ' + LDecision.Creada + ' · ' + LDecision.Ruta + ': ' + LDecision.Texto;
        Result.Titulo := Tr('Decisiones previas');
        if LTexto = '' then
          Result.Texto := Tr('Todavía no hay decisiones registradas en este proyecto.')
        else
          Result.Texto := TrF('Lo último que se decidió:%s', [LTexto]);
        Result.Pregunta := Tr('¿Hay alguna decisión que no entiendas? Pregúntala antes de tocar ese código.');
      end;
  else
    Result.Titulo := Tr('Fin del recorrido');
    Result.Texto := Tr('Has visto la forma, la entrada, el núcleo, la deuda y las decisiones.');
    Result.Pregunta := Tr('Escribe en una frase qué hace este proyecto. Si no puedes, vuelve al paso 1.');
  end;
end;

end.
