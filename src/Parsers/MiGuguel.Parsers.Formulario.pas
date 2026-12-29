// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Parsers.Formulario;

interface

uses
  MiGuguel.Parsers.Interfaz;

type
  /// <summary>
  /// Analizador de formularios de Delphi en formato texto (.dfm de VCL y .fmx de FireMonkey). Los formularios
  /// binarios no se indexan (el detector de codificación los descarta). Los símbolos reutilizan los tipos que ya
  /// admite la base de datos:
  ///   - el objeto raíz es una «clase» con el nombre de su clase (TForm1);
  ///   - cada componente es una «property» de esa clase, con su clase como firma (Button1: TButton);
  ///   - cada evento (OnClick = Button1Click) es una «procedure» con el nombre del manejador, para que se enlace
  ///     con el código del .pas, y se guarda también como referencia para «Usos».
  /// Los datos binarios en hexadecimal (imágenes) no se indexan como texto.
  /// </summary>
  TAnalizadorFormulario = class(TInterfacedObject, IAnalizadorArchivo)
  public
    function Extensiones: TArray<string>;
    function Analizar(const ATexto: string): TResultadoAnalisis;
  end;

implementation

uses
  System.Character,
  System.Generics.Collections,
  System.StrUtils,
  System.SysUtils;

type
  /// <summary>Un bloque abierto: un objeto (Obj = True) o un elemento de colección («item»).</summary>
  TBloque = record
    Obj: Boolean;
    Simbolo: Integer;
    Nombre: string;
  end;

function TAnalizadorFormulario.Extensiones: TArray<string>;
begin
  Result := ['dfm', 'fmx'];
end;

function EsIdentificador(const ATexto: string): Boolean;
var
  I: Integer;
begin
  Result := ATexto <> '';
  if not Result then
    Exit;
  if not (ATexto[1].IsLetter or (ATexto[1] = '_')) then
    Exit(False);
  for I := 2 to Length(ATexto) do
    if not (ATexto[I].IsLetterOrDigit or (ATexto[I] = '_') or (ATexto[I] = '.')) then
      Exit(False);
end;

/// <summary>De «Button1: TButton [2]» saca el nombre y la clase.</summary>
procedure SepararObjeto(const ARestante: string; out ANombre, AClase: string);
var
  LPosicion: Integer;
begin
  LPosicion := Pos(':', ARestante);
  if LPosicion = 0 then
  begin
    ANombre := '';
    AClase := Trim(ARestante);
  end
  else
  begin
    ANombre := Trim(Copy(ARestante, 1, LPosicion - 1));
    AClase := Trim(Copy(ARestante, LPosicion + 1, MaxInt));
  end;
  // Los componentes de una colección llevan un índice: «TButton [2]».
  LPosicion := Pos(' ', AClase);
  if LPosicion > 0 then
    AClase := Copy(AClase, 1, LPosicion - 1);
  LPosicion := Pos('[', AClase);
  if LPosicion > 0 then
    AClase := Copy(AClase, 1, LPosicion - 1);
end;

function TAnalizadorFormulario.Analizar(const ATexto: string): TResultadoAnalisis;
var
  LLineas, LTextos: TArray<string>;
  LSimbolos: TList<TSimboloAnalizado>;
  LFragmentos: TList<TFragmentoAnalizado>;
  LReferencias: TList<TReferenciaAnalizada>;
  LVistas: THashSet<string>;
  LPila: TList<TBloque>;
  LBloque: TBloque;
  LSimbolo: TSimboloAnalizado;
  LFragmento: TFragmentoAnalizado;
  LReferencia: TReferenciaAnalizada;
  LClaseRaiz, LRaw, LT, LMinusculas, LResto, LNombre, LClase, LValor, LPropiedad, LDe: string;
  LNumero, LPosicion, I, J: Integer;
  LEnHex, LEnLista: Boolean;

  procedure AgregarReferencia(const ANombreRef: string; ALinea: Integer);
  var
    LClave: string;
  begin
    if Length(ANombreRef) < 2 then
      Exit;
    LClave := LowerCase(ANombreRef) + '|' + IntToStr(ALinea);
    if LVistas.Add(LClave) then
    begin
      LReferencia.Nombre := LowerCase(ANombreRef);
      LReferencia.Linea := ALinea;
      LReferencias.Add(LReferencia);
    end;
  end;

  procedure CerrarBloque(ALinea: Integer);
  var
    LTexto: TStringBuilder;
    K: Integer;
  begin
    if LPila.Count = 0 then
      Exit;
    LBloque := LPila[LPila.Count - 1];
    LPila.Delete(LPila.Count - 1);
    if LBloque.Simbolo < 0 then
      Exit;
    LSimbolo := LSimbolos[LBloque.Simbolo];
    LSimbolo.LineaFin := ALinea;
    LSimbolos[LBloque.Simbolo] := LSimbolo;
    // Un fragmento por formulario (el objeto raíz): su texto sin los datos hexadecimales.
    if LPila.Count = 0 then
    begin
      LTexto := TStringBuilder.Create;
      try
        for K := LSimbolo.LineaInicio to ALinea do
          if LTextos[K - 1] <> '' then
            LTexto.AppendLine(LTextos[K - 1]);
        LFragmento.SimboloIndice := LBloque.Simbolo;
        LFragmento.LineaInicio := LSimbolo.LineaInicio;
        LFragmento.LineaFin := ALinea;
        LFragmento.Texto := LTexto.ToString;
        LFragmentos.Add(LFragmento);
      finally
        LTexto.Free;
      end;
    end;
  end;

  /// <summary>Nombre del componente que contiene la línea actual (el objeto abierto más interno).</summary>
  function ObjetoActual: string;
  var
    K: Integer;
  begin
    Result := '';
    for K := Integer(LPila.Count) - 1 downto 0 do
      if LPila[K].Obj then
        Exit(LPila[K].Nombre);
  end;

begin
  LLineas := TLineas.Dividir(ATexto);
  SetLength(LTextos, Length(LLineas));
  for I := 0 to Integer(Length(LLineas)) - 1 do
    LTextos[I] := LLineas[I];

  LSimbolos := TList<TSimboloAnalizado>.Create;
  LFragmentos := TList<TFragmentoAnalizado>.Create;
  LReferencias := TList<TReferenciaAnalizada>.Create;
  LVistas := THashSet<string>.Create;
  LPila := TList<TBloque>.Create;
  try
    LEnHex := False;
    LEnLista := False;
    LClaseRaiz := '';
    for I := 0 to Integer(Length(LLineas)) - 1 do
    begin
      LNumero := I + 1;
      LRaw := LLineas[I];
      LT := Trim(LRaw);

      // Datos binarios en hexadecimal: no son texto buscable.
      if LEnHex then
      begin
        LTextos[I] := '';
        if LT.EndsWith('}') then
          LEnHex := False;
        Continue;
      end;
      // Listas de cadenas entre paréntesis: no contienen objetos ni eventos.
      if LEnLista then
      begin
        if LT.EndsWith(')') then
          LEnLista := False;
        Continue;
      end;
      if LT = '' then
        Continue;
      // Continuación de una cadena larga o de una expresión.
      if CharInSet(LT[1], ['''', '+', '#']) then
        Continue;

      LMinusculas := LowerCase(LT);
      if LMinusculas.StartsWith('object ') or LMinusculas.StartsWith('inherited ') or
        LMinusculas.StartsWith('inline ') then
      begin
        LResto := Trim(Copy(LT, Pos(' ', LT) + 1, MaxInt));
        SepararObjeto(LResto, LNombre, LClase);
        LSimbolo := Default(TSimboloAnalizado);
        LSimbolo.LineaInicio := LNumero;
        LSimbolo.LineaFin := LNumero;
        if LPila.Count = 0 then
        begin
          LClaseRaiz := LClase;
          LSimbolo.Tipo := 'clase';
          LSimbolo.Nombre := LClase;
          LSimbolo.Firma := Trim(LResto);
        end
        else
        begin
          LSimbolo.Tipo := 'property';
          LSimbolo.Nombre := LNombre;
          LSimbolo.Padre := LClaseRaiz;
          LSimbolo.Firma := LClase;
        end;
        if LSimbolo.Nombre <> '' then
        begin
          LSimbolos.Add(LSimbolo);
          LBloque.Simbolo := Integer(LSimbolos.Count) - 1;
        end
        else
          LBloque.Simbolo := -1;
        LBloque.Obj := True;
        LBloque.Nombre := LNombre;
        LPila.Add(LBloque);
        AgregarReferencia(LNombre, LNumero);
        AgregarReferencia(LClase, LNumero);
        Continue;
      end;

      if LMinusculas = 'item' then
      begin
        LBloque.Obj := False;
        LBloque.Simbolo := -1;
        LBloque.Nombre := '';
        LPila.Add(LBloque);
        Continue;
      end;

      if (LMinusculas = 'end') or LMinusculas.StartsWith('end>') then
      begin
        CerrarBloque(LNumero);
        Continue;
      end;

      LPosicion := Pos(' = ', LT);
      if LPosicion = 0 then
        Continue;
      LPropiedad := Trim(Copy(LT, 1, LPosicion - 1));
      LValor := Trim(Copy(LT, LPosicion + 3, MaxInt));
      if LValor = '' then
        Continue;

      if (LValor[1] = '(') and not LValor.EndsWith(')') then
        LEnLista := True
      else if (LValor[1] = '{') and not LValor.EndsWith('}') then
        LEnHex := True
      else if (LPropiedad.Length > 2) and LPropiedad.StartsWith('On', True) and EsIdentificador(LValor) and
        (LowerCase(LValor) <> 'nil') and (LPila.Count > 0) then
      begin
        // Evento: el manejador es un método de la clase del formulario.
        LDe := ObjetoActual;
        LSimbolo := Default(TSimboloAnalizado);
        LSimbolo.Tipo := 'procedure';
        LSimbolo.Nombre := LValor;
        LSimbolo.Padre := LClaseRaiz;
        LSimbolo.Firma := LPropiedad + IfThen(LDe <> '', ' de ' + LDe, '');
        LSimbolo.LineaInicio := LNumero;
        LSimbolo.LineaFin := LNumero;
        LSimbolos.Add(LSimbolo);
        AgregarReferencia(LValor, LNumero);
      end;
    end;

    // Un formulario truncado (sin «end» final): se cierran los bloques abiertos al final del archivo.
    J := Integer(Length(LLineas));
    while LPila.Count > 0 do
      CerrarBloque(J);

    Result.Lineas := TLineas.Construir(LTextos);
    Result.Simbolos := LSimbolos.ToArray;
    Result.Fragmentos := LFragmentos.ToArray;
    Result.Referencias := LReferencias.ToArray;
    Result.Dependencias := nil;
  finally
    LPila.Free;
    LVistas.Free;
    LReferencias.Free;
    LFragmentos.Free;
    LSimbolos.Free;
  end;
end;

end.
