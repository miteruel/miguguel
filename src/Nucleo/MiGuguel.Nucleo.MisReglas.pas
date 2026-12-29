// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.MisReglas;

// Reglas de la persona (/mis-reglas): «avísame si un archivo, o un encargo, cumple todo esto». Aquí está qué es una regla
// válida: su texto JSON, las condiciones que hay y las plantillas. No sabe de Blockly, que solo la dibuja, ni de la base.
//
// La definición es {"sobre":"codigo","trabajo":"","condiciones":[{"tipo":"ruta","valor":"src\\Web","no":false}]}. Se cumple
// si se cumplen todas las condiciones. Un trabajo vacío son todos.

interface

type
  TCondicionRegla = record
    /// <summary>Uno de TReglasPersona.Fichas.</summary>
    Tipo: string;
    Valor: string;
    /// <summary>True: la condición tiene que no cumplirse.</summary>
    No: Boolean;
  end;

  TReglaPersona = record
    /// <summary>False: mira los archivos Pascal del índice. True: los encargos terminados.</summary>
    DeEncargos: Boolean;
    /// <summary>Nombre del trabajo, o vacío para todos.</summary>
    Trabajo: string;
    Condiciones: TArray<TCondicionRegla>;
  end;

  TValorCondicion = (vcNinguno, vcTexto, vcNumero);

  /// <summary>Una condición posible y cómo se lee: «Si» o «No», el valor y el sufijo.</summary>
  TFichaCondicion = record
    Tipo: string;
    DeEncargos: Boolean;
    Valor: TValorCondicion;
    Si: string;
    No: string;
    Sufijo: string;
  end;

  TPlantillaRegla = record
    /// <summary>Lo que va en la dirección (?plantilla=).</summary>
    Clave: string;
    Nombre: string;
    Regla: TReglaPersona;
  end;

  TReglasPersona = class sealed
  public const
    MaxCondiciones = 10;
    MaxValor = 200;
    MaxNombre = 80;
    MaxNumero = 1000000;
    MaxDefinicion = 20000;
    SobreCodigo = 'codigo';
    SobreEncargos = 'encargos';
    // Condiciones sobre un archivo.
    Ruta = 'ruta';
    Usa = 'usa';
    Nombra = 'nombra';
    Rutina = 'rutina';
    // Condiciones sobre un encargo.
    Fallo = 'fallo';
    Archivos = 'archivos';
    Tokens = 'tokens';
    Toco = 'toco';
  public
    class function Fichas: TArray<TFichaCondicion>; static;
    /// <summary>Lee la definición y comprueba que la regla se puede usar. False, con el motivo, si no.</summary>
    class function Leer(const ADefinicion: string; out ARegla: TReglaPersona; out AError: string): Boolean; static;
    class function Definicion(const ARegla: TReglaPersona): string; static;
    /// <summary>La regla en una frase.</summary>
    class function Describir(const ARegla: TReglaPersona): string; static;
    class function Plantillas: TArray<TPlantillaRegla>; static;
  end;

implementation

uses
  System.JSON,
  System.SysUtils,
  MiGuguel.Nucleo.Idioma;

function Ficha(const ATipo: string; ADeEncargos: Boolean; AValor: TValorCondicion; const ASi, ANo, ASufijo: string): TFichaCondicion;
begin
  Result.Tipo := ATipo;
  Result.DeEncargos := ADeEncargos;
  Result.Valor := AValor;
  Result.Si := ASi;
  Result.No := ANo;
  Result.Sufijo := ASufijo;
end;

class function TReglasPersona.Fichas: TArray<TFichaCondicion>;
begin
  Result := [
    Ficha(Ruta, False, vcTexto, Tr('su ruta contiene'), Tr('su ruta no contiene'), ''),
    Ficha(Usa, False, vcTexto, Tr('usa la unidad'), Tr('no usa la unidad'), ''),
    Ficha(Nombra, False, vcTexto, Tr('nombra'), Tr('no nombra'), ''),
    Ficha(Rutina, False, vcNumero, Tr('tiene una rutina de más de'), Tr('no tiene ninguna rutina de más de'), Tr('líneas')),
    Ficha(Fallo, True, vcNinguno, Tr('acabó fallando'), Tr('no acabó fallando'), ''),
    Ficha(Archivos, True, vcNumero, Tr('cambió más de'), Tr('no cambió más de'), Tr('archivos')),
    Ficha(Tokens, True, vcNumero, Tr('gastó más de'), Tr('no gastó más de'), Tr('millones de tokens')),
    Ficha(Toco, True, vcTexto, Tr('tocó un archivo con esto en la ruta:'), Tr('no tocó ningún archivo con esto en la ruta:'), '')];
end;

function BuscarFicha(const ATipo: string; out AFicha: TFichaCondicion): Boolean;
var
  LFicha: TFichaCondicion;
begin
  AFicha := Default(TFichaCondicion);
  for LFicha in TReglasPersona.Fichas do
    if LFicha.Tipo = ATipo then
    begin
      AFicha := LFicha;
      Exit(True);
    end;
  Result := False;
end;

function Texto(AObjeto: TJSONObject; const ANombre: string): string;
begin
  if AObjeto.GetValue(ANombre) is TJSONString then
    Result := Trim(AObjeto.GetValue(ANombre).Value)
  else
    Result := '';
end;

/// <summary>El motivo por el que el valor no vale, o vacío.</summary>
function ValorMalo(const AFicha: TFichaCondicion; const AValor: string): string;
var
  LNumero, LAsterisco: Integer;
begin
  Result := '';
  if AFicha.Valor = vcNinguno then
    Exit;
  if AValor = '' then
    Exit(TrF('A la condición «%s» le falta el dato.', [AFicha.Si]));
  if AFicha.Valor = vcNumero then
  begin
    if not TryStrToInt(AValor, LNumero) or (LNumero < 1) or (LNumero > TReglasPersona.MaxNumero) then
      Result := TrF('La condición «%s» necesita un número entero entre 1 y %d.', [AFicha.Si, TReglasPersona.MaxNumero]);
    Exit;
  end;
  if Length(AValor) > TReglasPersona.MaxValor then
    Exit(TrF('El dato de la condición «%s» es demasiado largo.', [AFicha.Si]));
  LAsterisco := Pos('*', AValor);
  if (AFicha.Tipo = TReglasPersona.Usa) and (LAsterisco > 0) and ((LAsterisco < Length(AValor)) or (LAsterisco = 1)) then
    Result := Tr('El asterisco solo puede ir al final del nombre de la unidad, como en «FireDAC.*».');
end;

class function TReglasPersona.Leer(const ADefinicion: string; out ARegla: TReglaPersona; out AError: string): Boolean;
var
  LRaiz, LUna: TJSONValue;
  LLista: TJSONArray;
  LCondicion: TCondicionRegla;
  LFicha: TFichaCondicion;
  LSobre: string;
begin
  ARegla := Default(TReglaPersona);
  AError := Tr('No se entiende la regla.');
  Result := False;
  if Length(ADefinicion) > MaxDefinicion then
    Exit;
  LRaiz := TJSONObject.ParseJSONValue(ADefinicion);
  try
    if not (LRaiz is TJSONObject) or not (TJSONObject(LRaiz).GetValue('condiciones') is TJSONArray) then
      Exit;
    LSobre := Texto(TJSONObject(LRaiz), 'sobre');
    if (LSobre <> SobreCodigo) and (LSobre <> SobreEncargos) then
      Exit;
    ARegla.DeEncargos := LSobre = SobreEncargos;
    ARegla.Trabajo := Texto(TJSONObject(LRaiz), 'trabajo');
    LLista := TJSONArray(TJSONObject(LRaiz).GetValue('condiciones'));
    for LUna in LLista do
    begin
      if not (LUna is TJSONObject) then
        Exit;
      LCondicion := Default(TCondicionRegla);
      LCondicion.Tipo := Texto(TJSONObject(LUna), 'tipo');
      if not BuscarFicha(LCondicion.Tipo, LFicha) or (LFicha.DeEncargos <> ARegla.DeEncargos) then
        Exit;
      if LFicha.Valor <> vcNinguno then
        LCondicion.Valor := Texto(TJSONObject(LUna), 'valor');
      LCondicion.No := (TJSONObject(LUna).GetValue('no') is TJSONBool) and
        TJSONBool(TJSONObject(LUna).GetValue('no')).AsBoolean;
      ARegla.Condiciones := ARegla.Condiciones + [LCondicion];
    end;
    // Se comprueba con todo leído: así el editor vuelve a enseñar lo que había aunque algo no valga.
    if Length(ARegla.Condiciones) = 0 then
    begin
      AError := Tr('La regla no tiene ninguna condición: engancha al menos un bloque.');
      Exit;
    end;
    if Length(ARegla.Condiciones) > MaxCondiciones then
    begin
      AError := TrF('Una regla admite %d condiciones como mucho.', [MaxCondiciones]);
      Exit;
    end;
    for LCondicion in ARegla.Condiciones do
    begin
      BuscarFicha(LCondicion.Tipo, LFicha);
      AError := ValorMalo(LFicha, LCondicion.Valor);
      if AError <> '' then
        Exit;
    end;
    Result := True;
  finally
    LRaiz.Free;
  end;
end;

class function TReglasPersona.Definicion(const ARegla: TReglaPersona): string;
var
  LRaiz, LUna: TJSONObject;
  LLista: TJSONArray;
  LCondicion: TCondicionRegla;
begin
  LRaiz := TJSONObject.Create;
  try
    if ARegla.DeEncargos then
      LRaiz.AddPair('sobre', SobreEncargos)
    else
      LRaiz.AddPair('sobre', SobreCodigo);
    LRaiz.AddPair('trabajo', ARegla.Trabajo);
    LLista := TJSONArray.Create;
    LRaiz.AddPair('condiciones', LLista);
    for LCondicion in ARegla.Condiciones do
    begin
      LUna := TJSONObject.Create;
      LLista.AddElement(LUna);
      LUna.AddPair('tipo', LCondicion.Tipo).AddPair('valor', LCondicion.Valor).AddPair('no', TJSONBool.Create(LCondicion.No));
    end;
    Result := LRaiz.ToJSON;
  finally
    LRaiz.Free;
  end;
end;

class function TReglasPersona.Describir(const ARegla: TReglaPersona): string;
var
  LCondicion: TCondicionRegla;
  LFicha: TFichaCondicion;
  LTodas, LUna: string;
begin
  LTodas := '';
  for LCondicion in ARegla.Condiciones do
  begin
    if not BuscarFicha(LCondicion.Tipo, LFicha) then
      Continue;
    if LCondicion.No then
      LUna := LFicha.No
    else
      LUna := LFicha.Si;
    case LFicha.Valor of
      vcTexto: LUna := LUna + ' «' + LCondicion.Valor + '»';
      vcNumero: LUna := LUna + ' ' + LCondicion.Valor + ' ' + LFicha.Sufijo;
    end;
    if LTodas <> '' then
      LTodas := LTodas + '; ';
    LTodas := LTodas + LUna;
  end;
  if ARegla.DeEncargos then
  begin
    if ARegla.Trabajo = '' then
      Result := TrF('Avisa si un encargo cumple todo esto: %s.', [LTodas])
    else
      Result := TrF('Avisa si un encargo de «%s» cumple todo esto: %s.', [ARegla.Trabajo, LTodas]);
  end
  else if ARegla.Trabajo = '' then
    Result := TrF('Avisa si un archivo Pascal cumple todo esto: %s.', [LTodas])
  else
    Result := TrF('Avisa si un archivo Pascal de «%s» cumple todo esto: %s.', [ARegla.Trabajo, LTodas]);
end;

function Condicion(const ATipo, AValor: string): TCondicionRegla;
begin
  Result := Default(TCondicionRegla);
  Result.Tipo := ATipo;
  Result.Valor := AValor;
end;

function Plantilla(const AClave, ANombre: string; ADeEncargos: Boolean; const ACondiciones: TArray<TCondicionRegla>): TPlantillaRegla;
begin
  Result := Default(TPlantillaRegla);
  Result.Clave := AClave;
  Result.Nombre := ANombre;
  Result.Regla.DeEncargos := ADeEncargos;
  Result.Regla.Condiciones := ACondiciones;
end;

class function TReglasPersona.Plantillas: TArray<TPlantillaRegla>;
begin
  Result := [
    Plantilla('largas', Tr('Rutinas demasiado largas'), False, [Condicion(Rutina, '150')]),
    Plantilla('mensajes', Tr('ShowMessage olvidado'), False, [Condicion(Nombra, 'ShowMessage')]),
    Plantilla('pantallas', Tr('Pantallas que hablan con la base de datos'), False, [Condicion(Ruta, '\ui\'),
      Condicion(Usa, 'FireDAC.*')]),
    Plantilla('caros', Tr('Encargos caros'), True, [Condicion(Tokens, '50')]),
    Plantilla('grandes', Tr('Encargos que cambian demasiado'), True, [Condicion(Archivos, '30')])];
end;

end.
