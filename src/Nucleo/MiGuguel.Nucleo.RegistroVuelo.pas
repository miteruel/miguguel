unit MiGuguel.Nucleo.RegistroVuelo;

// Copyright: Antonio Alcazar Ruiz 2026

/// <summary>
/// Registro de vuelo: si la sesión anterior se cerró limpia. Al arrancar (Despegar) deja una marca con el proceso y la
/// hora; al cerrar bien (Aterrizar) la borra. Si al arrancar la marca sigue ahí, la sesión anterior acabó mal (un cuelgue
/// que hubo que matar, un corte de luz, un cierre desde el Administrador de tareas) y /estado lo dice, con la última vez
/// que escribió en el registro, que es lo más cerca del momento del fallo que se puede saber sin ella. No usa la base de
/// datos: tiene que funcionar también cuando lo que falló fue la base.
/// </summary>

interface

type
  TRegistroVuelo = class
  strict private
    class var FMarca: string;
    class var FHayAnterior: Boolean;
    class var FProcesoAnterior, FInicioAnterior, FUltimaAnterior: string;
  public
    /// <summary>
    /// Mira si quedó la marca de la sesión anterior y deja la de esta. ARegistro es el archivo de registro, para dar su
    /// última escritura si la sesión anterior no se cerró limpia. Nunca lanza una excepción.
    /// </summary>
    class procedure Despegar(const AMarca, ARegistro: string); static;
    /// <summary>Cierre limpio: borra la marca. Nunca lanza una excepción.</summary>
    class procedure Aterrizar; static;
    /// <summary>Vacío si la sesión anterior se cerró limpia (o es la primera); si no, qué se sabe de ella.</summary>
    class function CierreAnterior: string; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes, System.DateUtils, System.IOUtils, System.SysUtils, Winapi.Windows;

class procedure TRegistroVuelo.Despegar(const AMarca, ARegistro: string);
var
  LLineas: TStringList;
  LUltima: string;
begin
  FMarca := AMarca;
  FHayAnterior := False;
  try
    if TFile.Exists(AMarca) then
    begin
      LLineas := TStringList.Create;
      try
        LLineas.LoadFromFile(AMarca, TEncoding.UTF8);
        // El aviso se arma al pedirlo (CierreAnterior), en el idioma de quien lo pide.
        LUltima := '';
        if (ARegistro <> '') and TFile.Exists(ARegistro) then
          LUltima := FormatDateTime('yyyy-mm-dd hh:nn:ss', TFile.GetLastWriteTime(ARegistro));
        FProcesoAnterior := LLineas.Values['proceso'];
        FInicioAnterior := LLineas.Values['inicio'];
        FUltimaAnterior := LUltima;
        FHayAnterior := True;
      finally
        LLineas.Free;
      end;
    end;
    ForceDirectories(ExtractFileDir(AMarca));
    TFile.WriteAllText(AMarca, 'proceso=' + IntToStr(GetCurrentProcessId) + sLineBreak + 'inicio=' +
      FormatDateTime('yyyy-mm-dd hh:nn:ss', Now) + sLineBreak, TEncoding.UTF8);
  except
    // Sin marca no hay registro de vuelo, pero el servidor arranca igual.
    on Exception do
      ;
  end;
end;

class procedure TRegistroVuelo.Aterrizar;
begin
  try
    if (FMarca <> '') and TFile.Exists(FMarca) then
      TFile.Delete(FMarca);
  except
    on Exception do
      ;
  end;
end;

class function TRegistroVuelo.CierreAnterior: string;
var
  LUltima: string;
begin
  if not FHayAnterior then
    Exit('');
  LUltima := FUltimaAnterior;
  if LUltima = '' then
    LUltima := Tr('desconocida');
  Result := TrF('La sesión anterior (proceso %s, iniciada el %s) no se cerró limpia: se colgó y hubo que matarla, se fue la ' +
    'luz o se cerró la ventana. Última escritura del registro: %s. Mira el final de datos\miguguel.log y /perfil.',
    [FProcesoAnterior, FInicioAnterior, LUltima]);
end;

end.
