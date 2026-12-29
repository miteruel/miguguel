// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.UsoMcp;

interface

type
  /// <summary>De dónde llega una llamada: un agente por MCP, una página web o A2A.</summary>
  TOrigenUso = (ouMcp, ouWeb, ouA2A);

  TUsoHerramienta = record
    Nombre: string;
    Llamadas: Integer;
    Ultimo: string;
  end;

  /// <summary>
  /// Cuántas veces se llama a cada herramienta MCP y cuándo por última vez. Sirve para saber qué herramientas se usan y
  /// cuáles no. Registrar nunca debe romper una llamada: cualquier error se ignora.
  /// </summary>
  TUsoMcp = class sealed
  public
    /// <summary>
    /// Cuenta una llamada. Las de un agente (ouMcp) van a uso_mcp, que es lo que miden /uso-mcp y uso_herramientas; las de
    /// la web y A2A, aparte, para que abrir una página no haga pasar por usada una herramienta que ningún agente pide.
    /// </summary>
    class procedure Registrar(const ANombre: string; AOrigen: TOrigenUso = ouMcp); static;
    /// <summary>Uso de los agentes por MCP, de la herramienta más usada a la menos.</summary>
    class function Listar: TArray<TUsoHerramienta>; static;
    /// <summary>Uso desde la web o A2A, de la más usada a la menos.</summary>
    class function ListarOrigen(AOrigen: TOrigenUso): TArray<TUsoHerramienta>; static;
    /// <summary>«mcp», «web» o «a2a».</summary>
    class function NombreOrigen(AOrigen: TOrigenUso): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

class function TUsoMcp.NombreOrigen(AOrigen: TOrigenUso): string;
begin
  case AOrigen of
    ouWeb: Result := 'web';
    ouA2A: Result := 'a2a';
  else
    Result := 'mcp';
  end;
end;

class procedure TUsoMcp.Registrar(const ANombre: string; AOrigen: TOrigenUso);
begin
  try
    TFabricaConexiones.Bloquear;
    try
      if AOrigen = ouMcp then
        TFabricaConexiones.Conexion.ExecSQL(
          'INSERT INTO uso_mcp (nombre, llamadas, ultimo) VALUES (?, 1, ?) ' +
          'ON CONFLICT(nombre) DO UPDATE SET llamadas = llamadas + 1, ultimo = excluded.ultimo',
          [ANombre, FormatDateTime('yyyy-mm-dd hh:nn:ss', Now)])
      else
        TFabricaConexiones.Conexion.ExecSQL(
          'INSERT INTO uso_otros_origenes (nombre, origen, llamadas, ultimo) VALUES (?, ?, 1, ?) ' +
          'ON CONFLICT(nombre, origen) DO UPDATE SET llamadas = llamadas + 1, ultimo = excluded.ultimo',
          [ANombre, NombreOrigen(AOrigen), FormatDateTime('yyyy-mm-dd hh:nn:ss', Now)]);
    finally
      TFabricaConexiones.Desbloquear;
    end;
  except
    // Medir el uso nunca debe impedir que la herramienta responda.
  end;
end;

class function TUsoMcp.ListarOrigen(AOrigen: TOrigenUso): TArray<TUsoHerramienta>;
var
  LConsulta: TFDQuery;
  LLista: TList<TUsoHerramienta>;
  LUso: TUsoHerramienta;
begin
  if AOrigen = ouMcp then
    Exit(Listar);
  LLista := TList<TUsoHerramienta>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT nombre, llamadas, ultimo FROM uso_otros_origenes WHERE origen = ? ' +
        'ORDER BY llamadas DESC, nombre', [NombreOrigen(AOrigen)]);
      while not LConsulta.Eof do
      begin
        LUso.Nombre := LConsulta.Fields[0].AsString;
        LUso.Llamadas := LConsulta.Fields[1].AsInteger;
        LUso.Ultimo := LConsulta.Fields[2].AsString;
        LLista.Add(LUso);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.Desbloquear;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TUsoMcp.Listar: TArray<TUsoHerramienta>;
var
  LConsulta: TFDQuery;
  LLista: TList<TUsoHerramienta>;
  LUso: TUsoHerramienta;
begin
  LLista := TList<TUsoHerramienta>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT nombre, llamadas, ultimo FROM uso_mcp ORDER BY llamadas DESC, nombre');
      while not LConsulta.Eof do
      begin
        LUso.Nombre := LConsulta.Fields[0].AsString;
        LUso.Llamadas := LConsulta.Fields[1].AsInteger;
        LUso.Ultimo := LConsulta.Fields[2].AsString;
        LLista.Add(LUso);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.Desbloquear;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

end.
