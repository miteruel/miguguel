// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.GuguAvisos;

interface

type
  /// <summary>
  /// Avisa a las parejas cuando termina la indexación de un trabajo visible. El envío va en un hilo aparte: una
  /// pareja apagada no retrasa el hilo de indexación, y el aviso se recupera después con avisos_parejas.
  /// </summary>
  TGuguAvisos = class sealed
  public
    /// <summary>Nombre con el que este ordenador se presenta a sus parejas (lo fija la configuración al arrancar).</summary>
    class var NombreLocal: string;
    class procedure TrabajoTerminado(ATrabajoId: Integer); static;
  end;

implementation

uses
  System.Classes,
  System.Generics.Collections,
  System.JSON,
  System.SysUtils,
  MiGuguel.Datos.Parejas,
  MiGuguel.Datos.Red,
  MiGuguel.Nucleo.GuguCliente;

class procedure TGuguAvisos.TrabajoTerminado(ATrabajoId: Integer);
var
  LNombre, LEstado, LCreado, LLocal: string;
  LParejas: TArray<TPareja>;
begin
  if not TRedEventos.RegistrarTrabajoOut(ATrabajoId, LNombre, LEstado, LCreado) then
    Exit;
  LParejas := TParejas.Listar;
  if Length(LParejas) = 0 then
    Exit;
  LLocal := NombreLocal;
  TThread.CreateAnonymousThread(
    procedure
    var
      LPareja: TPareja;
      LRespuesta: TJSONObject;
    begin
      for LPareja in LParejas do
      begin
        try
          LRespuesta := TGuguCliente.ConsultaJson(LPareja, LLocal, 'aviso',
            [TPair<string, string>.Create('trabajo', LNombre), TPair<string, string>.Create('estado', LEstado),
             TPair<string, string>.Create('creado', LCreado)]);
          LRespuesta.Free;
        except
          on E: Exception do
            ; // La pareja no responde: el aviso se recupera con avisos_parejas.
        end;
      end;
    end).Start;
end;

end.
