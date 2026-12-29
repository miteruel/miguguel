unit MiGuguel.Datos.UsosVisibles;

// Copyright: Antonio Alcazar Ruiz 2026
// Usos de cada símbolo de un trabajo que pueden verlo: las referencias a su nombre en su propio archivo y en los
// archivos del trabajo que usan su unidad. Es lo mismo que la subconsulta TAmbito.UsosVisiblesSql, calculado de una
// pasada por trabajo: la subconsulta, una por símbolo, buscaba el nombre entre las referencias de todo el índice y con
// varios trabajos grandes tardaba minutos (66 s el repositorio y 417 s proyecto-c, con 4,2 millones de referencias; así,
// 0,6 s y 0,4 s, y los mismos números).

interface

uses
  System.Generics.Collections;

type
  /// <summary>
  /// La herencia del trabajo, por nombre de tipo en minúsculas (sin unidad ni genéricos), para saber a qué métodos puede llegar
  /// una llamada «X.Metodo» con X de tipo T: los de T, sus ancestros y sus descendientes (un override se ejecuta por T).
  /// </summary>
  THerencia = class sealed
  strict private
    FPadres: TObjectDictionary<string, TList<string>>;
    FHijos: TObjectDictionary<string, TList<string>>;
    FParientes: TObjectDictionary<string, TDictionary<string, Boolean>>;
    procedure Agregar(ADiccionario: TObjectDictionary<string, TList<string>>; const AClave, AValor: string);
    procedure Recorrer(ADiccionario: TObjectDictionary<string, TList<string>>; const ADesde: string;
      AVistos: TDictionary<string, Boolean>);
  public
    /// <summary>Tipos declarados en el trabajo (clases, records, interfaces).</summary>
    Tipos: TDictionary<string, Boolean>;
    constructor Create;
    destructor Destroy; override;
    procedure AgregarTipo(const ANombre, AFirma: string);
    /// <summary>T, sus ancestros y sus descendientes. El diccionario es de la herencia: no se libera.</summary>
    function Parientes(const ATipo: string): TDictionary<string, Boolean>;
    /// <summary>
    /// True si una referencia a un método con calificador de tipo ATipo (vacío: sin tipo) puede llegar a un método de la clase
    /// AClase: sin tipo, o con un tipo de fuera del trabajo, no se sabe y sí; con un tipo del trabajo, solo si es de su familia.
    /// </summary>
    function PuedeLlegar(const ATipo, AClase: string): Boolean;
    /// <summary>Los tipos del trabajo y su herencia. El llamador la libera.</summary>
    class function DeTrabajo(ATrabajoId: Integer): THerencia; static;
  end;

  TUsosVisibles = class sealed
  public
    /// <summary>
    /// Usos visibles de cada símbolo del trabajo cuyo tipo está en ATipos (lista SQL entre comillas: '''procedure'',
    /// ''function'''), por id de símbolo; los que no tienen ninguno están con 0. El llamador libera el diccionario. Lee
    /// por tandas de archivos con la conexión de lectura, soltándola entre una y otra.
    /// </summary>
    class function DeTrabajo(ATrabajoId: Integer; const ATipos: string): TDictionary<Integer, Integer>; static;
  end;

implementation

uses
  System.Math,
  System.RegularExpressions,
  System.StrUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Nucleo.Avance,
  MiGuguel.Datos.Conexion;

const
  /// <summary>Archivos por tanda al leer las referencias: un par de segundos como mucho con la lectura tomada.</summary>
  ArchivosPorTanda = 150;

type
  TSimboloVisible = record
    Id: Integer;
    Archivo: Integer;
    Unidad: string;
    /// <summary>La clase o el record del método, en minúsculas y sin calificar; vacío en una rutina suelta.</summary>
    Clase: string;
  end;


type
  TSimbolosPorClave = TObjectDictionary<string, TList<TSimboloVisible>>;

procedure Leer(const ASql: string; const AValores: array of Variant; const AFila: TProc<TFDQuery>);
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open(ASql, AValores);
      while not LConsulta.Eof do
      begin
        AFila(LConsulta);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
  finally
    LConsulta.Free;
  end;
end;

/// <summary>«Unidad.TFoo<T>» da «tfoo».</summary>
function NombreDeTipo(const ATexto: string): string;
begin
  Result := Trim(ATexto);
  if Pos('<', Result) > 0 then
    Result := Copy(Result, 1, Pos('<', Result) - 1);
  if LastDelimiter('.', Result) > 0 then
    Result := Copy(Result, LastDelimiter('.', Result) + 1, MaxInt);
  Result := LowerCase(Trim(Result));
end;

constructor THerencia.Create;
begin
  inherited Create;
  FPadres := TObjectDictionary<string, TList<string>>.Create([doOwnsValues]);
  FHijos := TObjectDictionary<string, TList<string>>.Create([doOwnsValues]);
  FParientes := TObjectDictionary<string, TDictionary<string, Boolean>>.Create([doOwnsValues]);
  Tipos := TDictionary<string, Boolean>.Create;
end;

destructor THerencia.Destroy;
begin
  Tipos.Free;
  FParientes.Free;
  FHijos.Free;
  FPadres.Free;
  inherited;
end;

procedure THerencia.Agregar(ADiccionario: TObjectDictionary<string, TList<string>>; const AClave, AValor: string);
var
  LLista: TList<string>;
begin
  if not ADiccionario.TryGetValue(AClave, LLista) then
  begin
    LLista := TList<string>.Create;
    ADiccionario.Add(AClave, LLista);
  end;
  LLista.Add(AValor);
end;

procedure THerencia.AgregarTipo(const ANombre, AFirma: string);
var
  LPadre, LNombre, LPadres: string;
  LPosicion: Integer;
begin
  LNombre := NombreDeTipo(ANombre);
  Tipos.AddOrSetValue(LNombre, True);
  // La firma de una clase de Pascal es su lista de padres: «TBase,IIntf». En C# es la línea de la declaración, con los padres
  // tras «:» («public class Repo : Base, IRepo where T : new()»), y en JavaScript y TypeScript tras extends e implements.
  // Los genéricos, con sus comas, se quitan antes (también anidados).
  LPadres := AFirma;
  while TRegEx.IsMatch(LPadres, '<[^<>]*>') do
    LPadres := TRegEx.Replace(LPadres, '<[^<>]*>', '');
  LPosicion := Pos('{', LPadres);
  if LPosicion > 0 then
    LPadres := Copy(LPadres, 1, LPosicion - 1);
  if TRegEx.IsMatch(LPadres, '\b(extends|implements)\b') then
    LPadres := TRegEx.Replace(TRegEx.Replace(LPadres, '^.*?\b(extends|implements)\b', ''), '\bimplements\b', ',')
  else if Pos(':', LPadres) > 0 then
  begin
    LPadres := Copy(LPadres, Pos(':', LPadres) + 1, MaxInt);
    LPosicion := Pos(' where ', LPadres);
    if LPosicion > 0 then
      LPadres := Copy(LPadres, 1, LPosicion - 1);
  end;
  for LPadre in LPadres.Split([',']) do
    if NombreDeTipo(LPadre) <> '' then
    begin
      Agregar(FPadres, LNombre, NombreDeTipo(LPadre));
      Agregar(FHijos, NombreDeTipo(LPadre), LNombre);
    end;
end;

procedure THerencia.Recorrer(ADiccionario: TObjectDictionary<string, TList<string>>; const ADesde: string;
  AVistos: TDictionary<string, Boolean>);
var
  LPendientes: TList<string>;
  LActual, LSiguiente: string;
  LLista: TList<string>;
begin
  LPendientes := TList<string>.Create;
  try
    LPendientes.Add(ADesde);
    while LPendientes.Count > 0 do
    begin
      LActual := LPendientes.Last;
      LPendientes.Delete(LPendientes.Count - 1);
      if ADiccionario.TryGetValue(LActual, LLista) then
        for LSiguiente in LLista do
          if not AVistos.ContainsKey(LSiguiente) then
          begin
            AVistos.Add(LSiguiente, True);
            LPendientes.Add(LSiguiente);
          end;
    end;
  finally
    LPendientes.Free;
  end;
end;

function THerencia.PuedeLlegar(const ATipo, AClase: string): Boolean;
begin
  // «:unidad»: parte de un nombre de unidad (uses, cabecera), no llama a nada.
  if StartsStr(':', ATipo) then
    Exit(False);
  Result := (ATipo = '') or not Tipos.ContainsKey(ATipo) or Parientes(ATipo).ContainsKey(AClase);
end;

class function THerencia.DeTrabajo(ATrabajoId: Integer): THerencia;
var
  LHerencia: THerencia;
begin
  LHerencia := THerencia.Create;
  try
    Leer('SELECT s.nombre, COALESCE(s.firma, '''') FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
      'WHERE a.trabajo_id = ? AND s.tipo IN (''clase'', ''record'', ''interfaz'')', [ATrabajoId],
      procedure(AFila: TFDQuery)
      begin
        LHerencia.AgregarTipo(AFila.Fields[0].AsString, AFila.Fields[1].AsString);
      end);
  except
    LHerencia.Free;
    raise;
  end;
  Result := LHerencia;
end;

function THerencia.Parientes(const ATipo: string): TDictionary<string, Boolean>;
begin
  if FParientes.TryGetValue(ATipo, Result) then
    Exit;
  Result := TDictionary<string, Boolean>.Create;
  FParientes.Add(ATipo, Result);
  Result.Add(ATipo, True);
  Recorrer(FPadres, ATipo, Result);
  Recorrer(FHijos, ATipo, Result);
end;

procedure AgregarA(ADiccionario: TSimbolosPorClave; const AClave: string; const ASimbolo: TSimboloVisible);
var
  LLista: TList<TSimboloVisible>;
begin
  if not ADiccionario.TryGetValue(AClave, LLista) then
  begin
    LLista := TList<TSimboloVisible>.Create;
    ADiccionario.Add(AClave, LLista);
  end;
  LLista.Add(ASimbolo);
end;


class function TUsosVisibles.DeTrabajo(ATrabajoId: Integer; const ATipos: string): TDictionary<Integer, Integer>;
var
  LUnidades: TDictionary<Integer, string>;
  LUsa: TObjectDictionary<Integer, TDictionary<string, Boolean>>;
  // Los símbolos por (archivo, nombre) y por (unidad, nombre): cada grupo de referencias va directo a los que ve, sin
  // recorrer todos los que comparten nombre (con nombres como Cargar o Create eso era cuadrático en el tamaño del trabajo).
  LPorArchivo, LPorUnidad: TSimbolosPorClave;
  LNombres: TDictionary<string, Boolean>;
  LArchivos: TList<Integer>;
  LUsos: TDictionary<Integer, Integer>;
  LHerencia: THerencia;
  I: Integer;
begin
  LHerencia := THerencia.DeTrabajo(ATrabajoId);
  LUsos := TDictionary<Integer, Integer>.Create;
  LUnidades := TDictionary<Integer, string>.Create;
  LUsa := TObjectDictionary<Integer, TDictionary<string, Boolean>>.Create([doOwnsValues]);
  LPorArchivo := TSimbolosPorClave.Create([doOwnsValues]);
  LPorUnidad := TSimbolosPorClave.Create([doOwnsValues]);
  LNombres := TDictionary<string, Boolean>.Create;
  LArchivos := TList<Integer>.Create;
  try
    // La unidad que declara cada archivo y las que usa cada uno.
    Leer('SELECT s.archivo_id, s.nombre_minusculas FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
      'WHERE a.trabajo_id = ? AND s.tipo = ''unit''', [ATrabajoId],
      procedure(AFila: TFDQuery)
      begin
        LUnidades.AddOrSetValue(AFila.Fields[0].AsInteger, AFila.Fields[1].AsString);
      end);
    Leer('SELECT d.archivo_id, d.unidad FROM dependencias d JOIN archivos a ON a.id = d.archivo_id ' +
      'WHERE a.trabajo_id = ?', [ATrabajoId],
      procedure(AFila: TFDQuery)
      var
        LConjunto: TDictionary<string, Boolean>;
      begin
        if not LUsa.TryGetValue(AFila.Fields[0].AsInteger, LConjunto) then
        begin
          LConjunto := TDictionary<string, Boolean>.Create;
          LUsa.Add(AFila.Fields[0].AsInteger, LConjunto);
        end;
        LConjunto.AddOrSetValue(AFila.Fields[1].AsString, True);
      end);
    // Los símbolos, por nombre.
    Leer('SELECT s.id, s.archivo_id, s.nombre_minusculas, COALESCE(s.padre, '''') FROM simbolos s ' +
      'JOIN archivos a ON a.id = s.archivo_id WHERE a.trabajo_id = ? AND s.tipo IN (' + ATipos + ')', [ATrabajoId],
      procedure(AFila: TFDQuery)
      var
        LSimbolo: TSimboloVisible;
        LNombre: string;
      begin
        LSimbolo.Id := AFila.Fields[0].AsInteger;
        LSimbolo.Archivo := AFila.Fields[1].AsInteger;
        LSimbolo.Clase := NombreDeTipo(AFila.Fields[3].AsString);
        LNombre := AFila.Fields[2].AsString;
        if not LUnidades.TryGetValue(LSimbolo.Archivo, LSimbolo.Unidad) then
          LSimbolo.Unidad := '';
        AgregarA(LPorArchivo, IntToStr(LSimbolo.Archivo) + #1 + LNombre, LSimbolo);
        if LSimbolo.Unidad <> '' then
          AgregarA(LPorUnidad, LSimbolo.Unidad + #1 + LNombre, LSimbolo);
        LNombres.AddOrSetValue(LNombre, True);
        LUsos.AddOrSetValue(LSimbolo.Id, 0);
      end);
    Leer('SELECT id FROM archivos WHERE trabajo_id = ? ORDER BY id', [ATrabajoId],
      procedure(AFila: TFDQuery)
      begin
        LArchivos.Add(AFila.Fields[0].AsInteger);
      end);
    // Las referencias, contadas por archivo y nombre: cada grupo suma a los símbolos de ese nombre que el archivo ve
    // (porque es el suyo o porque usa su unidad).
    I := 0;
    while I < LArchivos.Count do
    begin
      // El paso largo: su avance llega al cliente MCP si lo pidió (TAvance; sin él no hace nada), y se puede cancelar aquí.
      TAvance.Informar(I, LArchivos.Count, 'referencias: archivo ' + IntToStr(I) + ' de ' + IntToStr(LArchivos.Count));
      TAvance.ComprobarCancelado;
      // Con JOIN, SQLite recorre solo los archivos de la tanda (ix_archivos_trabajo con el rango de rowid). La forma
      // anterior, «archivo_id IN (SELECT id FROM archivos WHERE trabajo_id = ?)», recorría la lista entera del trabajo y
      // leía en cada tanda las referencias de todos sus archivos: cuadrático (37 s con 20 000 unidades).
      Leer('SELECT r.archivo_id, r.nombre, COUNT(*), r.tipo FROM referencias r JOIN archivos ra ON ra.id = r.archivo_id ' +
        'WHERE ra.trabajo_id = ? AND ra.id BETWEEN ? AND ? GROUP BY r.archivo_id, r.nombre, r.tipo',
        [ATrabajoId, LArchivos[I], LArchivos[Min(I + ArchivosPorTanda, LArchivos.Count) - 1]],
        procedure(AFila: TFDQuery)
        var
          LVisibles: TList<TSimboloVisible>;
          LLista: TList<TSimboloVisible>;
          LSimbolo: TSimboloVisible;
          LConjunto: TDictionary<string, Boolean>;
          LFamilia: TDictionary<string, Boolean>;
          LArchivo, LCuenta: Integer;
          LNombre, LUnidad, LTipo: string;
          LDeLaFamilia: Boolean;
        begin
          LNombre := AFila.Fields[1].AsString;
          if not LNombres.ContainsKey(LNombre) then
            Exit;
          LArchivo := AFila.Fields[0].AsInteger;
          LCuenta := AFila.Fields[2].AsInteger;
          LTipo := AFila.Fields[3].AsString;
          // Una parte de un nombre de unidad («uses A.B.Leer») no es un uso de nada que se llame igual.
          if StartsStr(':', LTipo) then
            Exit;
          LVisibles := TList<TSimboloVisible>.Create;
          try
            // Lo que declara el propio archivo...
            if LPorArchivo.TryGetValue(IntToStr(LArchivo) + #1 + LNombre, LLista) then
              LVisibles.AddRange(LLista);
            // ...y lo que declaran las unidades que usa (el suyo, si usa su propia unidad, ya está contado).
            if LUsa.TryGetValue(LArchivo, LConjunto) then
              for LUnidad in LConjunto.Keys do
                if LPorUnidad.TryGetValue(LUnidad + #1 + LNombre, LLista) then
                  for LSimbolo in LLista do
                    if LSimbolo.Archivo <> LArchivo then
                      LVisibles.Add(LSimbolo);
            // Con el tipo de lo que va delante del punto, solo cuenta para los métodos de su familia (el tipo, sus ancestros y
            // sus descendientes). Si ninguno de los visibles es de la familia: un tipo del trabajo no llama a ninguno; uno de
            // fuera (una clase de la RTL, por ejemplo) no se sabe, y cuenta para todos, como sin tipo.
            if LTipo <> '' then
            begin
              LFamilia := LHerencia.Parientes(LTipo);
              LDeLaFamilia := False;
              for LSimbolo in LVisibles do
                if (LSimbolo.Clase <> '') and LFamilia.ContainsKey(LSimbolo.Clase) then
                  LDeLaFamilia := True;
              if LDeLaFamilia then
              begin
                for LSimbolo in LVisibles do
                  if (LSimbolo.Clase <> '') and LFamilia.ContainsKey(LSimbolo.Clase) then
                    LUsos[LSimbolo.Id] := LUsos[LSimbolo.Id] + LCuenta;
                Exit;
              end;
              if LHerencia.Tipos.ContainsKey(LTipo) then
                Exit;
            end;
            for LSimbolo in LVisibles do
              LUsos[LSimbolo.Id] := LUsos[LSimbolo.Id] + LCuenta;
          finally
            LVisibles.Free;
          end;
        end);
      Inc(I, ArchivosPorTanda);
    end;
    Result := LUsos;
    LUsos := nil;
  finally
    LHerencia.Free;
    LUsos.Free;
    LArchivos.Free;
    LNombres.Free;
    LPorUnidad.Free;
    LPorArchivo.Free;
    LUsa.Free;
    LUnidades.Free;
  end;
end;

end.
