// Copyright: Antonio Alcazar Ruiz 2026
program ProbarClienteMakerAi;

// Conecta con un MiGuguel por el cliente MCP de MakerAI (TMCPClientHttp), el que usan los programas hechos con esa
// biblioteca, y llama a las herramientas que se le pasen. Lo compila y lo lanza tools\probar-recetas.ps1 -MakerAi.
// Uso: ProbarClienteMakerAi <url> <trabajo> <herramienta> [<herramienta>...]
// Escribe «TOTAL n», una línea «HERRAMIENTA nombre» por cada una anunciada y «LLAMADA nombre: principio de la respuesta».

{$APPTYPE CONSOLE}

uses
  System.Classes,
  System.JSON,
  System.SysUtils,
  uMakerAi.MCPClient.Core;

type
  TRegistro = class
    procedure Anotar(Sender: TObject; const AMensaje: string);
  end;

procedure TRegistro.Anotar(Sender: TObject; const AMensaje: string);
begin
  Writeln('REGISTRO ', Copy(AMensaje, 1, 300));
end;

procedure Ejecutar;
var
  LCliente: TMCPClientHttp;
  LLista, LRespuesta: TJSONObject;
  LArgumentos: TStringList;
  LTools: TJSONArray;
  LValor: TJSONValue;
  LRegistro: TRegistro;
  I: Integer;
begin
  LRegistro := TRegistro.Create;
  LCliente := TMCPClientHttp.Create(nil);
  try
    LCliente.OnLog := LRegistro.Anotar;
    LCliente.Name := 'MiGuguel';
    LCliente.URL := ParamStr(1);
    LCliente.Params.Values['URL'] := ParamStr(1);
    LCliente.Params.Values['Timeout'] := '20000';
    LCliente.Params.Values['RpcEndpointSuffix'] := '';
    LCliente.Enabled := True;
    LLista := LCliente.ListTools;
    try
      if (LLista = nil) or not LLista.TryGetValue<TJSONArray>('tools', LTools) then
        raise Exception.Create('sin lista de herramientas');
      Writeln('TOTAL ', LTools.Count);
      for LValor in LTools do
        Writeln('HERRAMIENTA ', LValor.GetValue<string>('name'));
    finally
      LLista.Free;
    end;
    for I := 3 to ParamCount do
    begin
      LArgumentos := TStringList.Create;
      try
        LArgumentos.Values['root'] := ParamStr(2);
        LRespuesta := LCliente.CallTool(ParamStr(I), LArgumentos, nil);
        try
          if LRespuesta = nil then
            Writeln('LLAMADA ', ParamStr(I), ': SIN RESPUESTA')
          else
            Writeln('LLAMADA ', ParamStr(I), ': ', Copy(LRespuesta.ToJSON, 1, 300));
        finally
          LRespuesta.Free;
        end;
      finally
        LArgumentos.Free;
      end;
    end;
  finally
    LCliente.Free;
    LRegistro.Free;
  end;
end;

begin
  try
    Ejecutar;
  except
    on E: Exception do
    begin
      Writeln('ERROR ', E.ClassName, ': ', E.Message);
      ExitCode := 1;
    end;
  end;
end.
