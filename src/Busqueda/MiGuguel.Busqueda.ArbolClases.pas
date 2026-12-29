// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.ArbolClases;

// Árbol de herencia de las clases de un trabajo, leído del índice. Solo lee.

interface

type
  /// <summary>Una clase del índice. Padre: su nombre tal como se declara, sin unidad ('' si no tiene padre).</summary>
  TClaseIndice = record
    Nombre: string;
    Padre: string;
    Ruta: string;
    Linea: Integer;
  end;

  /// <summary>Una clase con su padre y las clases que heredan de ella.</summary>
  TRelacionesClase = record
    Clase: TClaseIndice;
    /// <summary>True si el padre está en el índice. Si no, Padre.Nombre dice cómo se llama y el resto está vacío.</summary>
    PadreIndexado: Boolean;
    Padre: TClaseIndice;
    Hijos: TArray<TClaseIndice>;
  end;

  TArbolClases = class sealed
  public
    /// <summary>
    /// Árbol de herencia en texto: cada clase con su archivo y su línea, sangrada bajo su padre. Una clase cuyo padre
    /// no está indexado sale como raíz, con «hereda de X». Como mucho AMaximoLineas líneas.
    /// </summary>
    /// Con AResumirSueltas, las clases sin padre indexado y sin hijos no se dibujan: se resumen al final agrupadas por
    /// el padre que declaran, solo con su nombre (la web las quiere todas; la herramienta MCP, la respuesta corta).
    class function Texto(ATrabajoId, AMaximoLineas: Integer; AResumirSueltas: Boolean = False): string; static;
    /// <summary>
    /// Padre de una clase a partir de su firma: el primer nombre, sin unidad. «TBase, IIntf» da «TBase». En los demás lenguajes
    /// la firma es la línea de la declaración: «class A extends B», «class A : B» o «class A(B)» dan «B», y «class A», nada.
    /// </summary>
    class function PadreDe(const AFirma: string): string; static;
    /// <summary>True si alguna unidad Pascal del trabajo se indexó con una versión anterior del analizador.</summary>
    class function IndiceAntiguo(ATrabajoId: Integer): Boolean; static;
    /// <summary>Todas las clases del trabajo, ordenadas por nombre.</summary>
    class function Clases(ATrabajoId: Integer): TArray<TClaseIndice>; static;
    /// <summary>Relaciones de una clase por su nombre. False si el trabajo no tiene ninguna clase con ese nombre.</summary>
    class function Relaciones(ATrabajoId: Integer; const ANombre: string; out ARelaciones: TRelacionesClase): Boolean; static;
    /// <summary>Lo mismo que Relaciones, sobre una lista ya leída. No toca la base: es la parte que se prueba.</summary>
    class function Resolver(const ANodos: TArray<TClaseIndice>; const ANombre: string;
      out ARelaciones: TRelacionesClase): Boolean; static;
    /// <summary>
    /// Clases del trabajo con entre AMinimoHijos y AMaximoHijos hijos (ambos incluidos), de más a menos hijos. AMaximoHijos
    /// = 0 significa sin máximo.
    /// </summary>
    class function Populares(ATrabajoId, AMinimoHijos, AMaximoHijos: Integer): TArray<TRelacionesClase>; static;
    /// <summary>Lo mismo que Populares, sobre una lista ya leída. Cada clase sale una sola vez, aunque se repita.</summary>
    class function ResolverPopulares(const ANodos: TArray<TClaseIndice>; AMinimoHijos, AMaximoHijos: Integer): TArray<TRelacionesClase>; static;
    /// <summary>
    /// Texto de cada clase para un grafo, en el mismo orden. Las que comparten nombre con otra de la lista (clases
    /// generadas que se repiten en varias unidades) llevan además su unidad, «Nombre · Unidad»; las demás, solo el nombre.
    /// Ninguno pasa de los 36 caracteres que caben en un nodo del grafo.
    /// </summary>
    class function Etiquetas(const AClases: TArray<TClaseIndice>): TArray<string>; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Math,
  System.RegularExpressions,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Ambito,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos;

/// <summary>Nombre del padre sin su unidad: «System.Classes.TComponent» da «TComponent».</summary>
function NombreSinUnidad(const AFirma: string): string;
var
  LPosicion: Integer;
begin
  Result := Trim(AFirma);
  LPosicion := LastDelimiter('.', Result);
  if LPosicion > 0 then
    Result := Copy(Result, LPosicion + 1, MaxInt);
end;

class function TArbolClases.PadreDe(const AFirma: string): string;
var
  LComa: Integer;
  LCoincidencia: TMatch;
begin
  // JavaScript, TypeScript, ActionScript, C# y Python: la línea entera. En Pascal la palabra class no llega a la firma.
  if TRegEx.IsMatch(AFirma, '\bclass\b') then
  begin
    LCoincidencia := TRegEx.Match(AFirma, '\bextends\s+([\w$.]+)');
    if not LCoincidencia.Success then
      LCoincidencia := TRegEx.Match(AFirma, '\bclass\s+\w+\s*(?:<[^:]*>)?\s*(?:\([^)]*\))?\s*:\s*([\w.]+)');
    if not LCoincidencia.Success then
      LCoincidencia := TRegEx.Match(AFirma, '\bclass\s+\w+\s*\(\s*([\w.]+)\s*[,)]');
    if LCoincidencia.Success then
      Exit(NombreSinUnidad(LCoincidencia.Groups[1].Value));
    Exit('');
  end;
  // class(TBase, IIntf): la firma trae la lista entera; el padre es solo el primer nombre.
  LComa := Pos(',', AFirma);
  if LComa > 0 then
    Result := NombreSinUnidad(Copy(AFirma, 1, LComa - 1))
  else
    Result := NombreSinUnidad(AFirma);
end;

/// <summary>Todas las clases del trabajo, leídas de la base.</summary>
function CargarClases(ATrabajoId: Integer): TArray<TClaseIndice>;
var
  LConsulta: TFDQuery;
  LLista: TList<TClaseIndice>;
  LNodo: TClaseIndice;
begin
  LLista := TList<TClaseIndice>.Create;
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LConsulta.Open('SELECT s.nombre, COALESCE(s.firma, ''''), a.ruta, s.linea_inicio FROM simbolos s ' +
          'JOIN archivos a ON a.id = s.archivo_id WHERE a.trabajo_id = ? AND s.tipo = ''clase''' +
          // Una declaración adelantada («TX = class;») va antes que la clase completa del mismo archivo: se descarta.
          ' AND NOT EXISTS (SELECT 1 FROM simbolos t WHERE t.archivo_id = s.archivo_id AND t.tipo = ''clase'' ' +
          'AND t.nombre_minusculas = s.nombre_minusculas AND t.linea_inicio > s.linea_inicio)' +
          TAmbito.SqlSinVendor('a') + ' ORDER BY s.nombre_minusculas, a.ruta_minusculas', [ATrabajoId]);
        while not LConsulta.Eof do
        begin
          LNodo.Nombre := LConsulta.Fields[0].AsString;
          LNodo.Padre := TArbolClases.PadreDe(LConsulta.Fields[1].AsString);
          LNodo.Ruta := LConsulta.Fields[2].AsString;
          LNodo.Linea := LConsulta.Fields[3].AsInteger;
          LLista.Add(LNodo);
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.Desbloquear;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

procedure Dibujar(AIndice, AProfundidad: Integer; const ANodos: TArray<TClaseIndice>;
  const AHijos: TArray<TList<Integer>>; const AVisitados: TArray<Boolean>; ASalida: TStringBuilder;
  var AContador: Integer; AMaximo: Integer; const AEtiqueta: string);
var
  I: Integer;
begin
  if (AContador >= AMaximo) or AVisitados[AIndice] then
    Exit;
  AVisitados[AIndice] := True;
  Inc(AContador);
  ASalida.Append(StringOfChar(' ', AProfundidad * 2));
  if AProfundidad > 0 then
    ASalida.Append('└ ');
  ASalida.Append(ANodos[AIndice].Nombre).Append(' · ').Append(ANodos[AIndice].Ruta).Append(':')
    .Append(ANodos[AIndice].Linea);
  if AEtiqueta <> '' then
    ASalida.Append(' (' + AEtiqueta + ')');
  ASalida.AppendLine;
  for I := 0 to Integer(AHijos[AIndice].Count) - 1 do
    Dibujar(AHijos[AIndice][I], AProfundidad + 1, ANodos, AHijos, AVisitados, ASalida, AContador, AMaximo, '');
end;

class function TArbolClases.Texto(ATrabajoId, AMaximoLineas: Integer; AResumirSueltas: Boolean): string;
var
  LNodos: TArray<TClaseIndice>;
  LIndicePorNombre: TDictionary<string, Integer>;
  LHijos: TArray<TList<Integer>>;
  LVisitados: TArray<Boolean>;
  LRaices: TList<Integer>;
  LSalida: TStringBuilder;
  LEtiqueta: string;
  I, LPadre, LContador, LConPadre: Integer;
  LSueltas: TObjectDictionary<string, TList<string>>;
  LGrupo: TList<string>;
  LGrupos: TArray<string>;
  LClave: string;
  J: Integer;
begin
  LNodos := CargarClases(ATrabajoId);
  if Length(LNodos) = 0 then
    Exit(Tr('No hay clases indexadas en este trabajo.'));
  LIndicePorNombre := TDictionary<string, Integer>.Create;
  LRaices := TList<Integer>.Create;
  LSalida := TStringBuilder.Create;
  LSueltas := TObjectDictionary<string, TList<string>>.Create([doOwnsValues]);
  try
    // Si una clase se repite en varias unidades, cuenta la primera (la de la ruta más corta).
    for I := 0 to Integer(High(LNodos)) do
      if not LIndicePorNombre.ContainsKey(LowerCase(LNodos[I].Nombre)) then
        LIndicePorNombre.Add(LowerCase(LNodos[I].Nombre), I);

    SetLength(LHijos, Length(LNodos));
    SetLength(LVisitados, Length(LNodos));
    LConPadre := 0;
    for I := 0 to Integer(High(LNodos)) do
    begin
      LHijos[I] := TList<Integer>.Create;
      if LNodos[I].Padre <> '' then
        Inc(LConPadre);
    end;
    for I := 0 to Integer(High(LNodos)) do
    begin
      LPadre := -1;
      if (LNodos[I].Padre <> '') and LIndicePorNombre.TryGetValue(LowerCase(LNodos[I].Padre), LPadre) and
        (LPadre <> I) then
        LHijos[LPadre].Add(I)
      else
        LRaices.Add(I);
    end;

    if IndiceAntiguo(ATrabajoId) then
      LSalida.AppendLine(Tr('Aviso: el índice se hizo con una versión anterior del analizador. Reindexa el ' +
          'trabajo para que la herencia de todas las clases esté completa.')).AppendLine;
    LSalida.AppendLine(TrF('Árbol de clases: %d clases, %d con padre indexado o declarado.', [Length(LNodos),
      LConPadre]));
    if LConPadre = 0 then
      LSalida.AppendLine(Tr('Ninguna clase tiene padre guardado en el índice. Recompila y reindexa el trabajo ' +
          'para que el analizador lo guarde.'));
    LSalida.AppendLine;

    LContador := 0;
    for I := 0 to Integer(LRaices.Count) - 1 do
    begin
      LEtiqueta := '';
      LPadre := -1;
      if (LNodos[LRaices[I]].Padre <> '') and not LIndicePorNombre.TryGetValue(LowerCase(LNodos[LRaices[I]].Padre), LPadre) then
        LEtiqueta := TrF('hereda de %s, fuera del índice', [LNodos[LRaices[I]].Padre]);
      if AResumirSueltas and (LHijos[LRaices[I]].Count = 0) then
      begin
        LVisitados[LRaices[I]] := True;
        LClave := LNodos[LRaices[I]].Padre;
        if LClave = '' then
          LClave := Tr('TObject, sin declararlo');
        if not LSueltas.TryGetValue(LClave, LGrupo) then
        begin
          LGrupo := TList<string>.Create;
          LSueltas.Add(LClave, LGrupo);
        end;
        LGrupo.Add(LNodos[LRaices[I]].Nombre);
        Continue;
      end;
      Dibujar(LRaices[I], 0, LNodos, LHijos, LVisitados, LSalida, LContador, AMaximoLineas, LEtiqueta);
    end;
    // Clases que solo se alcanzan desde un ciclo de herencia: se listan al final, para no perderlas.
    for I := 0 to Integer(High(LNodos)) do
      if not LVisitados[I] then
        Dibujar(I, 0, LNodos, LHijos, LVisitados, LSalida, LContador, AMaximoLineas, Tr('herencia circular'));

    if LContador >= AMaximoLineas then
      LSalida.AppendLine(TrF('... (se muestran %d líneas; el resto no cabe)', [AMaximoLineas]));
    if LSueltas.Count > 0 then
    begin
      // De más a menos clases; a igualdad, por nombre del padre.
      LGrupos := LSueltas.Keys.ToArray;
      TArray.Sort<string>(LGrupos, TComparer<string>.Construct(
        function(const A, B: string): Integer
        begin
          Result := Integer(LSueltas[B].Count - LSueltas[A].Count);
          if Result = 0 then
            Result := CompareText(A, B);
        end));
      J := 0;
      for LClave in LGrupos do
        Inc(J, LSueltas[LClave].Count);
      LSalida.AppendLine;
      LSalida.AppendLine(TrF('Clases sin padre en el índice y sin hijos (%d), por el padre que declaran. Su ' +
          'archivo y su línea: search_code con «sym:Nombre».', [J]));
      for LClave in LGrupos do
      begin
        LGrupo := LSueltas[LClave];
        LSalida.Append('- ' + LClave + ' (' + IntToStr(LGrupo.Count) + '): ');
        for J := 0 to Min(Integer(LGrupo.Count), 12) - 1 do
        begin
          if J > 0 then
            LSalida.Append(', ');
          LSalida.Append(LGrupo[J]);
        end;
        if LGrupo.Count > 12 then
          LSalida.Append(' ' + TrF('y %d más', [LGrupo.Count - 12]));
        LSalida.AppendLine;
      end;
    end;
    Result := LSalida.ToString;
  finally
    for I := 0 to Integer(High(LHijos)) do
      LHijos[I].Free;
    LSueltas.Free;
    LSalida.Free;
    LRaices.Free;
    LIndicePorNombre.Free;
  end;
end;

class function TArbolClases.IndiceAntiguo(ATrabajoId: Integer): Boolean;
begin
  Result := TRepositorioTrabajos.PascalAntiguo(TFabricaConexiones.Conexion, ATrabajoId);
end;

class function TArbolClases.Clases(ATrabajoId: Integer): TArray<TClaseIndice>;
begin
  Result := CargarClases(ATrabajoId);
end;

class function TArbolClases.Relaciones(ATrabajoId: Integer; const ANombre: string;
  out ARelaciones: TRelacionesClase): Boolean;
begin
  Result := Resolver(CargarClases(ATrabajoId), ANombre, ARelaciones);
end;

class function TArbolClases.Resolver(const ANodos: TArray<TClaseIndice>; const ANombre: string;
  out ARelaciones: TRelacionesClase): Boolean;
var
  I: Integer;
  LNombre, LPadre: string;
  LHijos: TList<TClaseIndice>;
begin
  ARelaciones := Default(TRelacionesClase);
  Result := False;
  LNombre := LowerCase(ANombre);
  for I := 0 to Integer(High(ANodos)) do
    if LowerCase(ANodos[I].Nombre) = LNombre then
    begin
      ARelaciones.Clase := ANodos[I];
      Result := True;
      Break;
    end;
  if not Result then
    Exit;

  LPadre := ARelaciones.Clase.Padre;
  if LPadre <> '' then
  begin
    ARelaciones.Padre.Nombre := LPadre;
    for I := 0 to Integer(High(ANodos)) do
      if LowerCase(ANodos[I].Nombre) = LowerCase(LPadre) then
      begin
        ARelaciones.Padre := ANodos[I];
        ARelaciones.PadreIndexado := True;
        Break;
      end;
  end;

  LHijos := TList<TClaseIndice>.Create;
  try
    for I := 0 to Integer(High(ANodos)) do
      if (ANodos[I].Padre <> '') and SameText(ANodos[I].Padre, ARelaciones.Clase.Nombre) and
        not SameText(ANodos[I].Nombre, ARelaciones.Clase.Nombre) then
        LHijos.Add(ANodos[I]);
    ARelaciones.Hijos := LHijos.ToArray;
  finally
    LHijos.Free;
  end;
end;

class function TArbolClases.Populares(ATrabajoId, AMinimoHijos, AMaximoHijos: Integer): TArray<TRelacionesClase>;
begin
  Result := ResolverPopulares(CargarClases(ATrabajoId), AMinimoHijos, AMaximoHijos);
end;

class function TArbolClases.ResolverPopulares(const ANodos: TArray<TClaseIndice>;
  AMinimoHijos, AMaximoHijos: Integer): TArray<TRelacionesClase>;
var
  I: Integer;
  LRelaciones: TRelacionesClase;
  LLista: TList<TRelacionesClase>;
  LVistas: TDictionary<string, Boolean>;
begin
  LLista := TList<TRelacionesClase>.Create;
  LVistas := TDictionary<string, Boolean>.Create;
  try
    for I := 0 to Integer(High(ANodos)) do
    begin
      // Una clase repetida en varias unidades cuenta una sola vez, como en el árbol de texto.
      if LVistas.ContainsKey(LowerCase(ANodos[I].Nombre)) then
        Continue;
      LVistas.Add(LowerCase(ANodos[I].Nombre), True);
      if not Resolver(ANodos, ANodos[I].Nombre, LRelaciones) then
        Continue;
      if (Integer(Length(LRelaciones.Hijos)) >= AMinimoHijos) and
        ((AMaximoHijos <= 0) or (Integer(Length(LRelaciones.Hijos)) <= AMaximoHijos)) then
        LLista.Add(LRelaciones);
    end;
    LLista.Sort(TComparer<TRelacionesClase>.Construct(
      function(const A, B: TRelacionesClase): Integer
      begin
        Result := Integer(Length(B.Hijos)) - Integer(Length(A.Hijos));
        if Result = 0 then
          Result := CompareText(A.Clase.Nombre, B.Clase.Nombre);
      end));
    Result := LLista.ToArray;
  finally
    LVistas.Free;
    LLista.Free;
  end;
end;

class function TArbolClases.Etiquetas(const AClases: TArray<TClaseIndice>): TArray<string>;
const
  MaxCaracteres = 36;
  MaxUnidad = 18;
  Separador = ' · ';
var
  LCuenta: TDictionary<string, Integer>;
  LClase: TClaseIndice;
  LUnidad, LNombre, LClave: string;
  I, LHueco, LVeces: Integer;
begin
  SetLength(Result, Length(AClases));
  LCuenta := TDictionary<string, Integer>.Create;
  try
    for LClase in AClases do
    begin
      LClave := LowerCase(LClase.Nombre);
      if not LCuenta.TryGetValue(LClave, LVeces) then
        LVeces := 0;
      LCuenta.AddOrSetValue(LClave, LVeces + 1);
    end;
    for I := 0 to Integer(High(AClases)) do
    begin
      LClase := AClases[I];
      if (LCuenta[LowerCase(LClase.Nombre)] < 2) or (LClase.Ruta = '') then
      begin
        Result[I] := LClase.Nombre;
        Continue;
      end;
      // Se recorta el nombre antes que la unidad: la unidad es lo que distingue a las repetidas.
      LUnidad := ChangeFileExt(ExtractFileName(LClase.Ruta), '');
      if Length(LUnidad) > MaxUnidad then
        LUnidad := '…' + Copy(LUnidad, Length(LUnidad) - MaxUnidad + 2, MaxUnidad - 1).TrimLeft(['.']);
      LHueco := MaxCaracteres - Length(Separador) - Length(LUnidad);
      LNombre := LClase.Nombre;
      if Length(LNombre) > LHueco then
        LNombre := Copy(LNombre, 1, LHueco - 1) + '…';
      Result[I] := LNombre + Separador + LUnidad;
    end;
  finally
    LCuenta.Free;
  end;
end;

end.
