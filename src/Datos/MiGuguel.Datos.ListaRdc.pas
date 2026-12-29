// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.ListaRdc;

// La lista de parejas para RDCManagerX (https://github.com/mvanrijnen/RDCManagerX, MIT): un archivo .rdcx junto a la base de
// datos, con una entrada de Escritorio remoto y otra de SSH por pareja. No lleva contraseñas ni la clave de la pareja.
// RDCManagerX guarda en ese mismo archivo lo que la persona cambie, así que solo se rehace si está como se dejó.

interface

uses
  System.SysUtils,
  MiGuguel.Datos.Parejas;

type
  TParejaDeLista = record
    Nombre: string;
    Anfitrion: string;
    Ajustes: TAjustesConexion;
  end;

  TListaRdc = class sealed
  public
    /// <summary>El contenido del .rdcx (JSON, formatVersion 1).</summary>
    class function Contenido(const AParejas: TArray<TParejaDeLista>): string; static;
    /// <summary>Las parejas guardadas cuya dirección vale para conectar.</summary>
    class function Actuales: TArray<TParejaDeLista>; static;
    /// <summary>parejas-BASE.rdcx, en la carpeta de la base de datos.</summary>
    class function Ruta(const ARutaBaseDatos: string): string; static;
    /// <summary>
    /// Deja la lista al día. True si está al día; False si la persona la ha cambiado y no se ha tocado. Con ARehacer se hace
    /// de nuevo igualmente y la cambiada se conserva al lado, con la fecha en el nombre.
    /// </summary>
    class function Preparar(const ARuta: string; const AParejas: TArray<TParejaDeLista>; ARehacer: Boolean): Boolean; static;
  end;

implementation

uses
  System.Hash,
  System.IOUtils,
  System.JSON,
  MiGuguel.Datos.CopiaDatos,
  MiGuguel.Nucleo.ConexionPareja,
  MiGuguel.Nucleo.EscrituraSegura,
  MiGuguel.Nucleo.Idioma;

const
  /// <summary>Al lado de la lista: la huella de la última que escribió MiGuguel.</summary>
  SufijoHuella = '.huella';

function Seccion(const ACampos: array of string): TJSONObject;
var
  LIndice: Integer;
begin
  Result := TJSONObject.Create;
  Result.AddPair('inherit', TJSONBool.Create(False));
  LIndice := 0;
  while LIndice < High(ACampos) do
  begin
    Result.AddPair(ACampos[LIndice], ACampos[LIndice + 1]);
    Inc(LIndice, 2);
  end;
end;

function Nodo(const ATipo: string; const APropiedades: array of string): TJSONObject;
var
  LPropiedades: TJSONObject;
  LIndice: Integer;
begin
  LPropiedades := TJSONObject.Create;
  LIndice := 0;
  while LIndice < High(APropiedades) do
  begin
    LPropiedades.AddPair(APropiedades[LIndice], APropiedades[LIndice + 1]);
    Inc(LIndice, 2);
  end;
  Result := TJSONObject.Create;
  Result.AddPair('type', ATipo);
  Result.AddPair('properties', LPropiedades);
end;

/// <summary>Un grupo con las dos formas de entrar en esa pareja.</summary>
function GrupoDe(const APareja: TParejaDeLista): TJSONObject;
var
  LVentana, LConsola, LAjustes: TJSONObject;
  LHijos: TJSONArray;
begin
  LVentana := Nodo('server', ['displayName', TrF('%s (ventana)', [APareja.Nombre]), 'name', APareja.Anfitrion]);
  LAjustes := TJSONObject.Create;
  LAjustes.AddPair('connectionSettings', Seccion(['port', IntToStr(APareja.Ajustes.PuertoVentana)]));
  LVentana.AddPair('settings', LAjustes);

  LConsola := Nodo('server', ['displayName', TrF('%s (consola)', [APareja.Nombre]), 'name', APareja.Anfitrion]);
  LAjustes := TJSONObject.Create;
  LAjustes.AddPair('rdcmxProtocol', Seccion(['protocol', 'SSH']));
  LAjustes.AddPair('rdcmxSsh', Seccion(['port', IntToStr(APareja.Ajustes.PuertoConsola), 'userName', APareja.Ajustes.Usuario]));
  LConsola.AddPair('settings', LAjustes);

  LHijos := TJSONArray.Create;
  LHijos.AddElement(LVentana);
  LHijos.AddElement(LConsola);
  Result := Nodo('group', ['name', APareja.Nombre]);
  Result.AddPair('children', LHijos);
end;

class function TListaRdc.Contenido(const AParejas: TArray<TParejaDeLista>): string;
var
  LRaiz, LArchivo: TJSONObject;
  LHijos: TJSONArray;
  LPareja: TParejaDeLista;
begin
  LRaiz := TJSONObject.Create;
  try
    LRaiz.AddPair('formatVersion', TJSONNumber.Create(1));
    LArchivo := Nodo('file', ['name', Tr('Parejas de MiGuguel')]);
    LRaiz.AddPair('root', LArchivo);
    LHijos := TJSONArray.Create;
    LArchivo.AddPair('children', LHijos);
    for LPareja in AParejas do
      LHijos.AddElement(GrupoDe(LPareja));
    Result := LRaiz.Format(2);
  finally
    LRaiz.Free;
  end;
end;

class function TListaRdc.Actuales: TArray<TParejaDeLista>;
var
  LPareja: TPareja;
  LUna: TParejaDeLista;
begin
  Result := [];
  for LPareja in TParejas.Listar do
  begin
    try
      LUna.Anfitrion := TConexionPareja.Anfitrion(LPareja.Url);
    except
      on E: EConexionPareja do
        Continue;
    end;
    LUna.Nombre := LPareja.Nombre;
    LUna.Ajustes := TParejas.Ajustes(LPareja.Id);
    Result := Result + [LUna];
  end;
end;

class function TListaRdc.Ruta(const ARutaBaseDatos: string): string;
begin
  Result := TPath.Combine(TPath.GetDirectoryName(ARutaBaseDatos), 'parejas-' + TCopiaDeDatos.NombreBase(ARutaBaseDatos) + '.rdcx');
end;

class function TListaRdc.Preparar(const ARuta: string; const AParejas: TArray<TParejaDeLista>; ARehacer: Boolean): Boolean;
var
  LBytes: TBytes;
  LTocada: Boolean;
begin
  LTocada := TFile.Exists(ARuta) and not (TFile.Exists(ARuta + SufijoHuella) and
    (Trim(TFile.ReadAllText(ARuta + SufijoHuella)) = THashSHA2.GetHashStringFromFile(ARuta)));
  if LTocada and not ARehacer then
    Exit(False);
  if LTocada then
    TFile.Copy(ARuta, TPath.ChangeExtension(ARuta, FormatDateTime('yyyymmdd-hhnnsszzz', Now) + '.rdcx'), False);
  LBytes := TEncoding.UTF8.GetBytes(Contenido(AParejas));
  TEscrituraSegura.Bytes(ARuta, LBytes);
  TEscrituraSegura.Bytes(ARuta + SufijoHuella, TEncoding.ASCII.GetBytes(THashSHA2.GetHashStringFromFile(ARuta)));
  Result := True;
end;

end.
