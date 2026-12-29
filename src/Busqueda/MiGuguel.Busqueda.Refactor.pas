// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Refactor;

interface

uses
  System.SysUtils;

type
  /// <summary>Una línea que cambia al renombrar, antes y después.</summary>
  TCambioDeLinea = record
    Linea: Integer;
    Antes: string;
    Despues: string;
  end;

  TResultadoRenombrar = record
    /// <summary>False si no se puede renombrar con seguridad; Motivo dice por qué.</summary>
    Posible: Boolean;
    Motivo: string;
    /// <summary>El texto completo ya renombrado (solo si Posible).</summary>
    Texto: string;
    Apariciones: Integer;
    Cambios: TArray<TCambioDeLinea>;
  end;

  /// <summary>
  /// Renombrar un símbolo privado de una unidad Pascal: todas las apariciones del identificador en la parte de implementación,
  /// salvo las que están dentro de comentarios, directivas o cadenas. Solo vale para lo que no sale de la unidad: si el nombre
  /// aparece en la interface se rechaza, porque otras unidades pueden usarlo y esta primera versión no las toca. Función pura:
  /// no lee ni escribe archivos.
  /// </summary>
  TRefactor = class sealed
  public
    /// <summary>True si es un identificador válido y no una palabra reservada ni Result o Self.</summary>
    class function EsIdentificadorValido(const ANombre: string): Boolean; static;
    class function Renombrar(const ATexto, AViejo, ANuevo: string): TResultadoRenombrar; static;
    /// <summary>
    /// Huella corta (12 hexadecimales de SHA-256) del contenido de un archivo. La vista previa de refactor_seguro la enseña y
    /// confirmar=1 con esa huella solo aplica el cambio si el archivo sigue igual: lo que se vio es lo que se cambia (la
    /// idea del encabezado «#hash» de hashline, de PasClaw).
    /// </summary>
    class function Huella(const ABytes: TBytes): string; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.Hash;

const
  PalabrasReservadas: array[0..65] of string = ('and', 'array', 'as', 'asm', 'begin', 'case', 'class', 'const', 'constructor',
    'destructor', 'div', 'do', 'downto', 'else', 'end', 'except', 'exports', 'file', 'finalization', 'finally', 'for', 'function',
    'goto', 'if', 'implementation', 'in', 'inherited', 'initialization', 'inline', 'interface', 'is', 'label', 'library', 'mod',
    'nil', 'not', 'object', 'of', 'or', 'out', 'packed', 'procedure', 'program', 'property', 'raise', 'record', 'repeat',
    'resourcestring', 'set', 'shl', 'shr', 'string', 'then', 'threadvar', 'to', 'try', 'type', 'unit', 'until', 'uses', 'var',
    'while', 'with', 'xor', 'result', 'self');

type
  TAparicion = record
    Inicio: Integer;
    Largo: Integer;
  end;

class function TRefactor.Huella(const ABytes: TBytes): string;
var
  LHash: THashSHA2;
begin
  LHash := THashSHA2.Create;
  LHash.Update(ABytes);
  Result := Copy(LowerCase(LHash.HashAsString), 1, 12);
end;

class function TRefactor.EsIdentificadorValido(const ANombre: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  if (ANombre = '') or (Length(ANombre) > 100) then
    Exit;
  if not CharInSet(ANombre[1], ['A'..'Z', 'a'..'z', '_']) then
    Exit;
  for I := 2 to Length(ANombre) do
    if not CharInSet(ANombre[I], ['A'..'Z', 'a'..'z', '0'..'9', '_']) then
      Exit;
  for I := Low(PalabrasReservadas) to High(PalabrasReservadas) do
    if SameText(PalabrasReservadas[I], ANombre) then
      Exit;
  Result := True;
end;

/// <summary>
/// Los identificadores del texto con su posición, sin los que están en comentarios (//, { } y (* *)), directivas ({$...}) o
/// cadenas ('...'). La posición de «implementation» (la primera) se devuelve aparte.
/// </summary>
function Identificadores(const ATexto: string; out AInicioImplementacion: Integer): TList<TAparicion>;
var
  I, N, LInicio: Integer;
  LAparicion: TAparicion;
  LPalabra: string;
begin
  Result := TList<TAparicion>.Create;
  AInicioImplementacion := 0;
  N := Length(ATexto);
  I := 1;
  while I <= N do
  begin
    case ATexto[I] of
      '/':
        if (I < N) and (ATexto[I + 1] = '/') then
        begin
          while (I <= N) and (ATexto[I] <> #10) do
            Inc(I);
        end
        else
          Inc(I);
      '{':
        begin
          while (I <= N) and (ATexto[I] <> '}') do
            Inc(I);
          Inc(I);
        end;
      '(':
        if (I < N) and (ATexto[I + 1] = '*') then
        begin
          Inc(I, 2);
          while (I < N) and not ((ATexto[I] = '*') and (ATexto[I + 1] = ')')) do
            Inc(I);
          Inc(I, 2);
        end
        else
          Inc(I);
      '''':
        begin
          // Una cadena; dos comillas seguidas dentro son una comilla.
          Inc(I);
          while I <= N do
          begin
            if ATexto[I] = '''' then
            begin
              if (I < N) and (ATexto[I + 1] = '''') then
                Inc(I, 2)
              else
                Break;
            end
            else
              Inc(I);
          end;
          Inc(I);
        end;
      'A'..'Z', 'a'..'z', '_':
        begin
          LInicio := I;
          while (I <= N) and CharInSet(ATexto[I], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
            Inc(I);
          LAparicion.Inicio := LInicio;
          LAparicion.Largo := I - LInicio;
          LPalabra := Copy(ATexto, LInicio, I - LInicio);
          if (AInicioImplementacion = 0) and SameText(LPalabra, 'implementation') then
            AInicioImplementacion := LInicio;
          Result.Add(LAparicion);
        end;
      '0'..'9':
        // Un número como 1e10 o $FF no son identificadores: se salta entero.
        begin
          while (I <= N) and CharInSet(ATexto[I], ['0'..'9', 'A'..'F', 'a'..'f', '.', '_']) do
            Inc(I);
        end;
    else
      Inc(I);
    end;
  end;
end;

class function TRefactor.Renombrar(const ATexto, AViejo, ANuevo: string): TResultadoRenombrar;
var
  LTokens: TList<TAparicion>;
  LInicioImplementacion, I, LNumeroLinea, LHasta, LDesde: Integer;
  LAparicion: TAparicion;
  LSalida: TStringBuilder;
  LCoincidencias, LColision, LAntes: Integer;
  LPalabra: string;
  LLineasViejas, LLineasNuevas: TArray<string>;
  LCambios: TList<TCambioDeLinea>;
  LCambio: TCambioDeLinea;
  LLineasConCambio: TList<Integer>;
begin
  Result := Default(TResultadoRenombrar);
  if not EsIdentificadorValido(AViejo) then
  begin
    Result.Motivo := TrF('«%s» no es un identificador que se pueda renombrar.', [AViejo]);
    Exit;
  end;
  if not EsIdentificadorValido(ANuevo) then
  begin
    Result.Motivo := TrF('«%s» no es un identificador válido (letras, cifras y guion bajo, sin empezar por cifra, y que no sea una palabra reservada).', [ANuevo]);
    Exit;
  end;
  if SameText(AViejo, ANuevo) then
  begin
    Result.Motivo := Tr('El nombre nuevo es igual que el viejo.');
    Exit;
  end;

  LTokens := Identificadores(ATexto, LInicioImplementacion);
  LCambios := TList<TCambioDeLinea>.Create;
  LLineasConCambio := TList<Integer>.Create;
  LSalida := TStringBuilder.Create;
  try
    if LInicioImplementacion = 0 then
    begin
      Result.Motivo := Tr('El archivo no tiene sección implementation: no es una unidad que se pueda tocar con seguridad.');
      Exit;
    end;
    LCoincidencias := 0;
    LColision := 0;
    LAntes := 0;
    for LAparicion in LTokens do
    begin
      LPalabra := Copy(ATexto, LAparicion.Inicio, LAparicion.Largo);
      if SameText(LPalabra, ANuevo) then
        Inc(LColision);
      if SameText(LPalabra, AViejo) then
      begin
        Inc(LCoincidencias);
        if LAparicion.Inicio < LInicioImplementacion then
          Inc(LAntes);
      end;
    end;
    if LCoincidencias = 0 then
    begin
      Result.Motivo := TrF('No encuentro «%s» en el código de la unidad (fuera de comentarios y cadenas).', [AViejo]);
      Exit;
    end;
    if LAntes > 0 then
    begin
      Result.Motivo := TrF('«%s» aparece en la parte pública (interface) de la unidad: otras unidades pueden usarlo y ' +
        'esta versión solo renombra lo que no sale de la unidad.', [AViejo]);
      Exit;
    end;
    if LColision > 0 then
    begin
      Result.Motivo := TrF('«%s» ya existe en la unidad: renombrar fundiría dos símbolos.', [ANuevo]);
      Exit;
    end;

    // Se construye el texto nuevo sustituyendo cada aparición.
    LDesde := 1;
    for LAparicion in LTokens do
    begin
      LPalabra := Copy(ATexto, LAparicion.Inicio, LAparicion.Largo);
      if not SameText(LPalabra, AViejo) then
        Continue;
      LSalida.Append(Copy(ATexto, LDesde, LAparicion.Inicio - LDesde));
      LSalida.Append(ANuevo);
      LDesde := LAparicion.Inicio + LAparicion.Largo;
      // Línea de esta aparición, para el resumen.
      LNumeroLinea := 1;
      for I := 1 to LAparicion.Inicio - 1 do
        if ATexto[I] = #10 then
          Inc(LNumeroLinea);
      if not LLineasConCambio.Contains(LNumeroLinea) then
        LLineasConCambio.Add(LNumeroLinea);
    end;
    LSalida.Append(Copy(ATexto, LDesde, MaxInt));
    Result.Texto := LSalida.ToString;
    Result.Apariciones := LCoincidencias;
    Result.Posible := True;

    LLineasViejas := ATexto.Replace(#13#10, #10).Split([#10]);
    LLineasNuevas := Result.Texto.Replace(#13#10, #10).Split([#10]);
    for LHasta in LLineasConCambio do
    begin
      if (LHasta < 1) or (LHasta > Integer(Length(LLineasViejas))) or (LHasta > Integer(Length(LLineasNuevas))) then
        Continue;
      LCambio.Linea := LHasta;
      LCambio.Antes := Trim(LLineasViejas[LHasta - 1]);
      LCambio.Despues := Trim(LLineasNuevas[LHasta - 1]);
      LCambios.Add(LCambio);
    end;
    Result.Cambios := LCambios.ToArray;
  finally
    LSalida.Free;
    LLineasConCambio.Free;
    LCambios.Free;
    LTokens.Free;
  end;
end;

end.