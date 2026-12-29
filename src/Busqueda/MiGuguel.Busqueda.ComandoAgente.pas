// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.ComandoAgente;

interface

type
  /// <summary>
  /// Qué lanza de verdad una línea de comando (bash o PowerShell): se parte en órdenes y se mira el programa de cada una,
  /// no el texto entero. Así «grep probar.cmd docs» o un heredoc que nombra «git commit» son un comando cualquiera, y
  /// «cmd //c probar.cmd | tail» es una prueba. No interpreta el lenguaje: lo que no entiende queda como comando.
  /// </summary>
  TComandoAgente = class sealed
  public
    /// <summary>
    /// Las órdenes de la línea, cada una con sus palabras y sin comillas. Fuera quedan los comentarios y el cuerpo de los
    /// heredocs. Separan órdenes el salto de línea, «;», «|», «&» y los paréntesis que no estén entre comillas.
    /// </summary>
    class function Ordenes(const AComando: string): TArray<TArray<string>>; static;
    /// <summary>commit, prueba, compilacion o comando: lo más importante que ejecuta la línea, en ese orden.</summary>
    class function Tipo(const AComando: string): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.RegularExpressions,
  System.StrUtils,
  System.SysUtils;

const
  /// Un comando dentro de otro (cmd /c, bash -c, powershell -Command) se sigue hasta esta profundidad.
  MaxNivel = 4;
  Vacias: array[0..17] of string = ('do', 'then', 'else', 'if', 'elif', 'while', 'until', '!', '{', '}', 'time', 'nohup',
    'env', 'call', 'sudo', 'exec', 'try', 'finally');
  ReProgramaPrueba = '^(probar|probar[-_].*|probar\.(cmd|ps1|sh)|comprobar-todo(\..*)?|(.*[._-])?tests?|pytest|dunitx.*|' +
    'jest|vitest|ctest|phpunit|pruebas-humo.*)$';
  ReProgramaCompila = '^(dcc\w+|msbuild|construir\.cmd|distribuir\.cmd|resumen-compilacion.*|compilar-unidad.*|make|cmake)$';

class function TComandoAgente.Ordenes(const AComando: string): TArray<TArray<string>>;
var
  LOrdenes: TList<TArray<string>>;
  LPalabras, LHeredocs: TList<string>;
  LTexto, LPalabra, LFin: string;
  LHay: Boolean;
  I, LLargo: Integer;
  C: Char;

  procedure CerrarPalabra;
  begin
    if LHay then
      LPalabras.Add(LPalabra);
    LPalabra := '';
    LHay := False;
  end;

  procedure CerrarOrden;
  begin
    CerrarPalabra;
    if LPalabras.Count > 0 then
      LOrdenes.Add(LPalabras.ToArray);
    LPalabras.Clear;
  end;

  function LeerLinea: string;
  var
    LDesde: Integer;
  begin
    LDesde := I;
    while (I <= LLargo) and (LTexto[I] <> #10) do
      Inc(I);
    Result := Copy(LTexto, LDesde, I - LDesde);
    Inc(I);
  end;

  /// En I está el primer «<»: lee «<<FIN», «<<-FIN» o «<<'FIN'» y lo deja pendiente hasta el salto de línea.
  procedure LeerHeredoc;
  var
    LDelimitador: string;
  begin
    Inc(I, 2);
    if (I <= LLargo) and (LTexto[I] = '-') then
      Inc(I);
    while (I <= LLargo) and (LTexto[I] = ' ') do
      Inc(I);
    LDelimitador := '';
    while (I <= LLargo) and (CharInSet(LTexto[I], ['A'..'Z', 'a'..'z', '0'..'9', '_', '''', '"', '\'])) do
    begin
      if not CharInSet(LTexto[I], ['''', '"', '\']) then
        LDelimitador := LDelimitador + LTexto[I];
      Inc(I);
    end;
    if LDelimitador <> '' then
      LHeredocs.Add(LDelimitador);
  end;

begin
  LTexto := AComando.Replace(#13#10, #10);
  LLargo := Length(LTexto);
  LPalabra := '';
  LHay := False;
  LOrdenes := TList<TArray<string>>.Create;
  LPalabras := TList<string>.Create;
  LHeredocs := TList<string>.Create;
  try
    I := 1;
    while I <= LLargo do
    begin
      C := LTexto[I];
      case C of
        '''', '"':
          begin
            LHay := True;
            Inc(I);
            while (I <= LLargo) and (LTexto[I] <> C) do
            begin
              if (C = '"') and CharInSet(LTexto[I], ['\', '`']) and (I < LLargo) and (LTexto[I + 1] = '"') then
                Inc(I);
              LPalabra := LPalabra + LTexto[I];
              Inc(I);
            end;
            Inc(I);
          end;
        ' ', #9:
          begin
            CerrarPalabra;
            Inc(I);
          end;
        #10:
          begin
            CerrarOrden;
            Inc(I);
            for LFin in LHeredocs do
              while (I <= LLargo) and (Trim(LeerLinea) <> LFin) do;
            LHeredocs.Clear;
          end;
        '\', '`':
          // Al final de la línea, la orden sigue en la siguiente.
          if (I < LLargo) and (LTexto[I + 1] = #10) then
            Inc(I, 2)
          else
          begin
            LPalabra := LPalabra + C;
            LHay := True;
            Inc(I);
          end;
        '#':
          if LHay then
          begin
            LPalabra := LPalabra + C;
            Inc(I);
          end
          else
            while (I <= LLargo) and (LTexto[I] <> #10) do
              Inc(I);
        ';', '|', '(', ')':
          begin
            CerrarOrden;
            Inc(I);
          end;
        '&':
          // «2>&1» y «&>archivo» son redirecciones, no el final de una orden.
          if ((I > 1) and (LTexto[I - 1] = '>')) or ((I < LLargo) and (LTexto[I + 1] = '>')) then
          begin
            LPalabra := LPalabra + C;
            LHay := True;
            Inc(I);
          end
          else
          begin
            CerrarOrden;
            Inc(I);
          end;
        '<':
          if (Copy(LTexto, I, 2) = '<<') and (Copy(LTexto, I, 3) <> '<<<') then
          begin
            CerrarPalabra;
            LeerHeredoc;
          end
          else
          begin
            // «<<<» entero: si se avanzara de uno en uno, sus dos últimos parecerían un heredoc.
            CerrarPalabra;
            while (I <= LLargo) and (LTexto[I] = '<') do
              Inc(I);
          end;
      else
        LPalabra := LPalabra + C;
        LHay := True;
        Inc(I);
      end;
    end;
    CerrarOrden;
    Result := LOrdenes.ToArray;
  finally
    LHeredocs.Free;
    LPalabras.Free;
    LOrdenes.Free;
  end;
end;

/// <summary>El nombre del programa: sin carpeta, en minúsculas y sin «.exe».</summary>
function Programa(const APalabra: string): string;
begin
  Result := ExtractFileName(APalabra.Replace('/', '\')).ToLower;
  if Result.EndsWith('.exe') then
    Result := Copy(Result, 1, Length(Result) - 4);
end;

function Peso(const ATipo: string): Integer;
begin
  Result := IndexStr(ATipo, ['comando', 'compilacion', 'prueba', 'commit']);
end;

function TipoDeTexto(const AComando: string; ANivel: Integer): string; forward;

function TipoDeOrden(const APalabras: TArray<string>; ANivel: Integer): string;
var
  I, LTotal: Integer;
  LPrograma, LArgumento: string;

  function Palabra(AIndice: Integer): string;
  begin
    Result := '';
    if AIndice < LTotal then
      Result := APalabras[AIndice];
  end;

  function Resto(ADesde: Integer): TArray<string>;
  begin
    Result := Copy(APalabras, ADesde, MaxInt);
  end;

  /// Salta lo que no es el programa: asignaciones, palabras del lenguaje y timeout con su tiempo.
  procedure SaltarPrefijos;
  begin
    while I < LTotal do
      if MatchText(APalabras[I], Vacias) or TRegEx.IsMatch(APalabras[I], '^\w+=') then
        Inc(I)
      else if APalabras[I].StartsWith('$') and (Palabra(I + 1) = '=') then
        Inc(I, 2)
      else if Programa(APalabras[I]) = 'timeout' then
      begin
        Inc(I);
        while (I < LTotal) and TRegEx.IsMatch(APalabras[I], '^(-.*|\d+(\.\d+)?[smhd]?)$') do
          Inc(I);
      end
      else
        Break;
  end;

begin
  Result := 'comando';
  LTotal := Integer(Length(APalabras));
  I := 0;
  SaltarPrefijos;
  if (I >= LTotal) or (ANivel > MaxNivel) then
    Exit;
  LPrograma := Programa(APalabras[I]);
  Inc(I);

  if LPrograma = 'git' then
  begin
    while (I < LTotal) and APalabras[I].StartsWith('-') do
      if (APalabras[I] = '-C') or (APalabras[I] = '-c') then
        Inc(I, 2)
      else
        Inc(I);
    if Palabra(I) = 'commit' then
      Result := 'commit';
  end
  else if LPrograma = 'cmd' then
  begin
    while (I < LTotal) and APalabras[I].StartsWith('/') do
      Inc(I);
    Result := TipoDeTexto(string.Join(' ', Resto(I)), ANivel + 1);
  end
  else if MatchStr(LPrograma, ['bash', 'sh', 'zsh']) then
  begin
    if TRegEx.IsMatch(Palabra(I), '^-\w*c$') then
      Result := TipoDeTexto(Palabra(I + 1), ANivel + 1)
    else
    begin
      while (I < LTotal) and APalabras[I].StartsWith('-') do
        Inc(I);
      Result := TipoDeOrden(Resto(I), ANivel + 1);
    end;
  end
  else if MatchStr(LPrograma, ['powershell', 'pwsh']) then
  begin
    while I < LTotal do
    begin
      LArgumento := APalabras[I].ToLower;
      if (LArgumento = '-file') or (LArgumento = '-f') then
        Exit(TipoDeOrden(Resto(I + 1), ANivel + 1));
      if (LArgumento = '-command') or (LArgumento = '-c') then
        Exit(TipoDeTexto(string.Join(' ', Resto(I + 1)), ANivel + 1));
      if MatchStr(LArgumento, ['-executionpolicy', '-ep', '-version', '-workingdirectory', '-windowstyle']) then
        Inc(I, 2)
      else if LArgumento.StartsWith('-') then
        Inc(I)
      else
        Exit(TipoDeTexto(string.Join(' ', Resto(I)), ANivel + 1));
    end;
  end
  else if TRegEx.IsMatch(LPrograma, '^(python[\d.]*|py|node)$') then
  begin
    while (I < LTotal) and APalabras[I].StartsWith('-') and not MatchStr(APalabras[I], ['-m', '-c', '-', '-e']) do
      Inc(I);
    if Palabra(I) = '-m' then
      Result := TipoDeOrden(Resto(I + 1), ANivel + 1)
    else if (Palabra(I) <> '') and not Palabra(I).StartsWith('-') then
      Result := TipoDeOrden(Resto(I), ANivel + 1);
  end
  else if MatchStr(LPrograma, ['npm', 'pnpm', 'yarn', 'dotnet', 'go', 'cargo', 'mvn', 'gradle', 'gradlew']) then
  begin
    if Palabra(I) = 'run' then
      Inc(I);
    if TRegEx.IsMatch(Palabra(I), '^test\b') then
      Result := 'prueba'
    else if TRegEx.IsMatch(Palabra(I), '^(build|compile|package)\b') then
      Result := 'compilacion';
  end
  else if TRegEx.IsMatch(LPrograma, ReProgramaPrueba) then
  begin
    // «test -f x» y «[ ... ]» son condiciones de la shell, no pruebas.
    if LPrograma <> 'test' then
      Result := 'prueba';
  end
  else if TRegEx.IsMatch(LPrograma, ReProgramaCompila) then
    Result := 'compilacion';
end;

function TipoDeTexto(const AComando: string; ANivel: Integer): string;
var
  LOrden: TArray<string>;
  LTipo: string;
begin
  Result := 'comando';
  if ANivel > MaxNivel then
    Exit;
  for LOrden in TComandoAgente.Ordenes(AComando) do
  begin
    LTipo := TipoDeOrden(LOrden, ANivel);
    if Peso(LTipo) > Peso(Result) then
      Result := LTipo;
  end;
end;

class function TComandoAgente.Tipo(const AComando: string): string;
begin
  Result := TipoDeTexto(AComando, 0);
end;

end.
