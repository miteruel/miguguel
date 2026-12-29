// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Aplicacion.AjustesIni;

interface

uses
  MiGuguel.Nucleo.ClavesIni;

type
  /// <summary>
  /// Leer y escribir claves de MiGuguel.ini desde el panel (Estado y el asistente): valida cada valor, deja una copia en
  /// MiGuguel.ini.bak y solo toca lo que cambia. Los cambios valen al reiniciar.
  /// </summary>
  TAjustesIni = class sealed
  strict private
    class var FSinAplicar: Boolean;
  public
    class function Ruta: string; static;
    /// <summary>Lo que dice el archivo, o el valor por defecto si no tiene la clave. Puede no ser lo que usa el servidor.</summary>
    class function Valor(const AClave: TClaveIni): string; overload; static;
    class function Valor(const ANombre: string): string; overload; static;
    /// <summary>
    /// Escribe las que cambian y devuelve sus nombres. Si alguna no vale no escribe ninguna y lanza EArgumentException. Un
    /// secreto vacío es «no cambiar».
    /// </summary>
    class function Guardar(const AClaves: TArray<TClaveIni>; const AValores: TArray<string>): TArray<string>; static;
    /// <summary>Hay cambios guardados que el servidor en marcha no ha leído. Se borra solo al reiniciar.</summary>
    class property SinAplicar: Boolean read FSinAplicar write FSinAplicar;
  end;

implementation

uses
  System.Classes,
  System.IniFiles,
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.Configuracion;

class function TAjustesIni.Ruta: string;
begin
  Result := TAplicacion.RutaBase + TConfiguracion.NombreArchivoIni;
end;

class function TAjustesIni.Valor(const AClave: TClaveIni): string;
var
  LIni: TMemIniFile;
begin
  Result := AClave.Defecto;
  if not TFile.Exists(Ruta) then
    Exit;
  LIni := TMemIniFile.Create(Ruta, TEncoding.UTF8);
  try
    Result := LIni.ReadString('General', AClave.Nombre, AClave.Defecto);
  finally
    LIni.Free;
  end;
end;

class function TAjustesIni.Valor(const ANombre: string): string;
var
  LClave: TClaveIni;
begin
  Result := '';
  if TClavesIni.Buscar(ANombre, LClave) then
    Result := Trim(Valor(LClave));
end;

class function TAjustesIni.Guardar(const AClaves: TArray<TClaveIni>; const AValores: TArray<string>): TArray<string>;
var
  LErrores: TStringList;
  LValores: TArray<string>;
  LValor, LMotivo: string;
  I: Integer;
begin
  Result := nil;
  LValores := nil;
  LErrores := TStringList.Create;
  try
    for I := 0 to Integer(High(AClaves)) do
    begin
      LValor := AValores[I];
      if (AClaves[I].Tipo = tcSecreto) and (Trim(LValor) = '') then
        Continue;
      if not TClavesIni.Valido(AClaves[I], LValor, LMotivo) then
      begin
        LErrores.Add(AClaves[I].Nombre + ': ' + LMotivo);
        Continue;
      end;
      // Los valores se guardan sin espacios sobrantes; el token se compara tal cual.
      if AClaves[I].Tipo <> tcSecreto then
        LValor := Trim(LValor);
      if (AClaves[I].Tipo = tcSecreto) or (LValor <> Trim(Valor(AClaves[I]))) then
      begin
        Result := Result + [AClaves[I].Nombre];
        LValores := LValores + [LValor];
      end;
    end;
    if LErrores.Count > 0 then
      raise EArgumentException.Create(Trim(LErrores.Text));
  finally
    LErrores.Free;
  end;
  if Length(Result) = 0 then
    Exit;
  if TFile.Exists(Ruta) then
    TFile.Copy(Ruta, Ruta + '.bak', True);
  TConfiguracion.GuardarClaves(Ruta, Result, LValores);
  FSinAplicar := True;
end;

end.
