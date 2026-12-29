// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Parsers.Proyecto;

interface

uses
  MiGuguel.Parsers.Interfaz;

type
  /// <summary>
  /// Analizador de archivos de proyecto de Delphi: .dpr y .dpk (cláusulas uses y contains), .dproj (DCCReference) y
  /// .groupproj (Projects). Saca las unidades que forman el proyecto: las que llevan ruta («in 'src\u.pas'») o
  /// DCCReference se guardan como miembros del proyecto, y los nombres de unidad de un .dpr/.dpk como dependencias.
  /// No produce símbolos: el texto se indexa como líneas. De un .dpr/.dpk guarda también las referencias (cada
  /// identificador una vez por línea, como TAnalizadorPascal): el bloque principal de un programa llama a rutinas que
  /// find_usages no veía (tres usos de MiGuguel.dpr en la medida del 2026-11-30).
  /// </summary>
  TAnalizadorProyecto = class(TInterfacedObject, IAnalizadorArchivo)
  public
    function Extensiones: TArray<string>;
    function Analizar(const ATexto: string): TResultadoAnalisis;
  end;

/// <summary>Valores de los atributos Include="..." de las etiquetas con ese nombre (sin distinguir mayúsculas).</summary>
function IncluyeDeEtiqueta(const ATexto, AEtiqueta: string): TArray<string>;

implementation

uses
  System.Generics.Collections,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Parsers.Pascal.Lexer,
  MiGuguel.Parsers.Pascal.Tipos;

function TAnalizadorProyecto.Extensiones: TArray<string>;
begin
  Result := ['dpr', 'dpk', 'dproj', 'groupproj'];
end;

function IncluyeDeEtiqueta(const ATexto, AEtiqueta: string): TArray<string>;
var
  LLista: TList<string>;
  LMinusculas, LPatron: string;
  LPosicion, LInicio, LFin: Integer;
begin
  LLista := TList<string>.Create;
  try
    LMinusculas := LowerCase(ATexto);
    LPatron := '<' + LowerCase(AEtiqueta);
    LPosicion := Pos(LPatron, LMinusculas);
    while LPosicion > 0 do
    begin
      // El atributo está dentro de la misma etiqueta: hasta el siguiente '>'.
      LFin := PosEx('>', LMinusculas, LPosicion);
      if LFin = 0 then
        LFin := Length(LMinusculas);
      LInicio := PosEx('include="', LMinusculas, LPosicion);
      if (LInicio > 0) and (LInicio < LFin) then
      begin
        Inc(LInicio, Length('include="'));
        LFin := PosEx('"', ATexto, LInicio);
        if LFin > LInicio then
          LLista.Add(Copy(ATexto, LInicio, LFin - LInicio));
      end;
      LPosicion := PosEx(LPatron, LMinusculas, LPosicion + Length(LPatron));
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

function QuitarComillas(const ATexto: string): string;
begin
  Result := ATexto;
  if (Length(Result) >= 2) and (Result[1] = '''') and (Result[Length(Result)] = '''') then
    Result := Copy(Result, 2, Length(Result) - 2);
  Result := StringReplace(Result, '''''', '''', [rfReplaceAll]);
end;

function TAnalizadorProyecto.Analizar(const ATexto: string): TResultadoAnalisis;
var
  LLineas: TArray<string>;
  LMiembros: TList<TMiembroProyecto>;
  LDependencias: TList<TDependenciaAnalizada>;
  LMiembro: TMiembroProyecto;
  LDependencia: TDependenciaAnalizada;
  LTokens, LCodigo: TArray<TToken>;
  LToken: TToken;
  LTipos: TArray<string>;
  LReferencias: TList<TReferenciaAnalizada>;
  LReferencia: TReferenciaAnalizada;
  LVistas: THashSet<string>;
  LRuta, LNombre: string;
  I, N: Integer;
begin
  Result := Default(TResultadoAnalisis);
  LLineas := TLineas.Dividir(ATexto);
  Result.Lineas := TLineas.Construir(LLineas);
  LMiembros := TList<TMiembroProyecto>.Create;
  LDependencias := TList<TDependenciaAnalizada>.Create;
  LReferencias := TList<TReferenciaAnalizada>.Create;
  LVistas := THashSet<string>.Create;
  try
    // .dproj y .groupproj son XML: se leen los Include de DCCReference y de Projects.
    for LRuta in IncluyeDeEtiqueta(ATexto, 'DCCReference') do
    begin
      LMiembro.Ruta := StringReplace(LRuta, '/', '\', [rfReplaceAll]);
      LMiembros.Add(LMiembro);
    end;
    for LRuta in IncluyeDeEtiqueta(ATexto, 'Projects') do
    begin
      LMiembro.Ruta := StringReplace(LRuta, '/', '\', [rfReplaceAll]);
      LMiembros.Add(LMiembro);
    end;

    // .dpr y .dpk: uses (y contains en los paquetes). Un XML no tiene «uses» como palabra suelta, así que no confunde.
    if (LMiembros.Count = 0) and not TrimLeft(ATexto).StartsWith('<') then
    begin
      LTokens := TLexerPascal.Tokenizar(ATexto);
      // Referencias, como en un .pas: cada identificador una vez por línea y tipo, con el tipo del calificador; los nombres
      // de unidad del uses llevan su marca («MiGuguel.Web.Exportar in '...'» no es una llamada a ningún Exportar).
      LCodigo := nil;
      for LToken in LTokens do
        if not (LToken.Tipo in [ttComentario, ttDirectiva]) then
          LCodigo := LCodigo + [LToken];
      LTipos := TTiposCalificador.Resolver(LCodigo);
      for I := 0 to Integer(High(LCodigo)) do
        if (LCodigo[I].Tipo = ttIdentificador) and (Length(LCodigo[I].Texto) >= 2) and
          LVistas.Add(LowerCase(LCodigo[I].Texto) + '|' + IntToStr(LCodigo[I].Linea) + '|' + LTipos[I]) then
        begin
          LReferencia.Nombre := LowerCase(LCodigo[I].Texto);
          LReferencia.Linea := LCodigo[I].Linea;
          LReferencia.Tipo := LTipos[I];
          LReferencias.Add(LReferencia);
        end;
      N := Integer(Length(LTokens));
      I := 0;
      while I < N do
      begin
        if (LTokens[I].Tipo in [ttPalabraReservada, ttIdentificador]) and
          (SameText(LTokens[I].Texto, 'uses') or SameText(LTokens[I].Texto, 'contains')) then
        begin
          Inc(I);
          while (I < N) and not ((LTokens[I].Tipo = ttSimbolo) and (LTokens[I].Texto = ';')) do
          begin
            if LTokens[I].Tipo = ttIdentificador then
            begin
              LNombre := LTokens[I].Texto;
              while (I + 2 < N) and (LTokens[I + 1].Tipo = ttSimbolo) and (LTokens[I + 1].Texto = '.') and
                (LTokens[I + 2].Tipo = ttIdentificador) do
              begin
                LNombre := LNombre + '.' + LTokens[I + 2].Texto;
                Inc(I, 2);
              end;
              LDependencia.Nombre := LNombre;
              LDependencia.Seccion := 'programa';
              LDependencias.Add(LDependencia);
              // «in 'ruta.pas'»
              if (I + 2 < N) and (LTokens[I + 1].Tipo = ttPalabraReservada) and SameText(LTokens[I + 1].Texto, 'in') and
                (LTokens[I + 2].Tipo = ttCadena) then
              begin
                LMiembro.Ruta := StringReplace(QuitarComillas(LTokens[I + 2].Texto), '/', '\', [rfReplaceAll]);
                LMiembros.Add(LMiembro);
                Inc(I, 2);
              end;
            end;
            Inc(I);
          end;
        end;
        Inc(I);
      end;
    end;

    Result.Miembros := LMiembros.ToArray;
    Result.Dependencias := LDependencias.ToArray;
    Result.Referencias := LReferencias.ToArray;
  finally
    LVistas.Free;
    LReferencias.Free;
    LDependencias.Free;
    LMiembros.Free;
  end;
end;

end.
