// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.PerfilesAfectados;

interface

uses
  System.StrUtils,
  System.SysUtils,
  System.Generics.Collections;

type
  /// <summary>Si una declaración compila en el perfil básico.</summary>
  TEstadoPerfil = (epIncluido, epExcluido, epCondicional);

  /// <summary>Una declaración de rutina con el estado que tiene en el perfil básico.</summary>
  TDeclaracionPerfil = record
    Nombre: string;
    Linea: Integer;
    /// <summary>interface o implementation.</summary>
    Seccion: string;
    Estado: TEstadoPerfil;
    /// <summary>Las directivas condicionales que la envuelven, de fuera adentro, con su línea.</summary>
    Condiciones: string;
  end;

  /// <summary>
  /// Dice en qué perfiles compila cada rutina de una unidad. El perfil básico define todos los SIN_* (AGENTS.md): una
  /// condición sobre ellos se decide; cualquier otra (DEBUG, MSWINDOWS, {$IF expr}...) queda como condicional.
  /// Solo lee el texto: no compila nada.
  /// </summary>
  TPerfilesAfectados = class sealed
  public
    /// <summary>Todas las declaraciones de rutinas, o solo las de ARutina (sin distinguir mayúsculas; vacío = todas).</summary>
    class function Analizar(const ATexto, ARutina: string): TArray<TDeclaracionPerfil>; static;
    /// <summary>Texto del estado para la salida de la herramienta.</summary>
    class function Nombre(AEstado: TEstadoPerfil): string; static;
    /// <summary>True si el símbolo lo define el perfil básico (los SIN_*).</summary>
    class function DefinidoEnBasico(const ASimbolo: string): Boolean; static;
  end;

implementation

const
  SimbolosBasico: array[0..7] of string = ('SIN_REVISION', 'SIN_CALIDAD', 'SIN_EQUIPO', 'SIN_COORDINACION', 'SIN_IA',
    'SIN_DOCUMENTACION', 'SIN_GUGULLM', 'SIN_API');

type
  /// <summary>Una directiva abierta: su valor en el básico (0 falso, 1 verdadero, 2 desconocido).</summary>
  TCondicion = record
    Texto: string;
    Linea: Integer;
    Valor: Integer;
    Invertida: Boolean;
  end;

/// <summary>Negación en la lógica de tres valores: 0 ↔ 1, 2 se queda igual.</summary>
function Negar(AValor: Integer): Integer;
begin
  case AValor of
    0: Result := 1;
    1: Result := 0;
  else
    Result := 2;
  end;
end;

/// <summary>Primer identificador de una cadena (letras, cifras y guion bajo), en mayúsculas.</summary>
function PrimerIdentificador(const ATexto: string): string;
var
  I: Integer;
begin
  Result := '';
  I := 1;
  while (I <= Length(ATexto)) and CharInSet(ATexto[I], [' ', #9]) do
    Inc(I);
  while (I <= Length(ATexto)) and CharInSet(ATexto[I], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
  begin
    Result := Result + ATexto[I];
    Inc(I);
  end;
  Result := UpperCase(Result);
end;

/// <summary>Estado combinado de una pila: cualquier falsa excluye; cualquier desconocida deja condicional.</summary>
function EstadoDePila(APila: TList<TCondicion>): TEstadoPerfil;
var
  LCondicion: TCondicion;
  HayDesconocida: Boolean;
begin
  HayDesconocida := False;
  for LCondicion in APila do
  begin
    if LCondicion.Valor = 0 then
      Exit(epExcluido);
    if LCondicion.Valor = 2 then
      HayDesconocida := True;
  end;
  if HayDesconocida then
    Result := epCondicional
  else
    Result := epIncluido;
end;

class function TPerfilesAfectados.DefinidoEnBasico(const ASimbolo: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := Low(SimbolosBasico) to High(SimbolosBasico) do
    if SameText(SimbolosBasico[I], ASimbolo) then
      Exit(True);
end;

class function TPerfilesAfectados.Nombre(AEstado: TEstadoPerfil): string;
begin
  case AEstado of
    epIncluido: Result := 'compila en el perfil básico';
    epExcluido: Result := 'no compila en el perfil básico';
  else
    Result := 'depende de una condición que el perfil básico no fija';
  end;
end;

/// <summary>Nombre de una rutina en una línea de declaración, o '' si la línea no declara una rutina.</summary>
function NombreDeRutina(const ALinea: string): string;
var
  LTexto, LClave: string;
  I: Integer;
  LNombre: string;
begin
  Result := '';
  LTexto := Trim(ALinea);
  if SameText(Copy(LTexto, 1, 6), 'class ') then
    LTexto := Trim(Copy(LTexto, 7, MaxInt));
  LClave := LowerCase(PrimerIdentificador(LTexto));
  if not ((LClave = 'function') or (LClave = 'procedure') or (LClave = 'constructor') or (LClave = 'destructor')) then
    Exit;
  LTexto := Trim(Copy(LTexto, Length(LClave) + 1, MaxInt));
  LNombre := '';
  for I := 1 to Length(LTexto) do
  begin
    if CharInSet(LTexto[I], ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) then
      LNombre := LNombre + LTexto[I]
    else
      Break;
  end;
  // TFoo.Bar (implementación de un método): la rutina es lo que va después del último punto.
  if LastDelimiter('.', LNombre) > 0 then
    LNombre := Copy(LNombre, LastDelimiter('.', LNombre) + 1, MaxInt);
  Result := LNombre;
end;

/// <summary>
/// La línea sin cadenas ni comentarios: una directiva dentro de un comentario o de una cadena no cuenta. Las cadenas se
/// sustituyen por espacios; los comentarios {...} (que no son directivas {$...}) y los // se quitan.
/// </summary>
function SinComentariosNiCadenas(const ALinea: string): string;
var
  I: Integer;
  LEnCadena: Boolean;
begin
  Result := '';
  LEnCadena := False;
  I := 1;
  while I <= Length(ALinea) do
  begin
    if ALinea[I] = '''' then
    begin
      LEnCadena := not LEnCadena;
      Result := Result + ' ';
    end
    else if LEnCadena then
      Result := Result + ' '
    else if (ALinea[I] = '/') and (I < Length(ALinea)) and (ALinea[I + 1] = '/') then
      Break
    else if (ALinea[I] = '{') and ((I >= Length(ALinea)) or (ALinea[I + 1] <> '$')) then
    begin
      // Comentario de llaves: se salta hasta su cierre (o hasta el final de la línea).
      while (I <= Length(ALinea)) and (ALinea[I] <> '}') do
        Inc(I);
    end
    else
      Result := Result + ALinea[I];
    Inc(I);
  end;
end;
class function TPerfilesAfectados.Analizar(const ATexto, ARutina: string): TArray<TDeclaracionPerfil>;
var
  LLineas: TArray<string>;
  LLista: TList<TDeclaracionPerfil>;
  LPila: TList<TCondicion>;
  LSeccion, LLinea, LNombre, LDirectiva, LAccion, LArgumento: string;
  LDeclaracion: TDeclaracionPerfil;
  LCondicion: TCondicion;
  I, P, Fin, LNumero: Integer;
  LValor: Integer;
begin
  LLista := TList<TDeclaracionPerfil>.Create;
  LPila := TList<TCondicion>.Create;
  try
    LLineas := ATexto.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
    LSeccion := '';
    for I := 0 to Integer(High(LLineas)) do
    begin
      LNumero := I + 1;
      LLinea := SinComentariosNiCadenas(LLineas[I]);

      // Directivas de la línea, en orden. Una línea puede llevar varias.
      P := Pos('{$', LLinea);
      while P > 0 do
      begin
        Fin := PosEx('}', LLinea, P);
        if Fin = 0 then
          Break;
        LDirectiva := Trim(Copy(LLinea, P + 2, Fin - P - 2));
        LAccion := PrimerIdentificador(LDirectiva);
        LArgumento := PrimerIdentificador(Trim(Copy(LDirectiva, Length(LAccion) + 1, MaxInt)));
        if (LAccion = 'IFDEF') or (LAccion = 'IFNDEF') then
        begin
          LCondicion.Texto := LAccion + ' ' + LArgumento;
          LCondicion.Linea := LNumero;
          LCondicion.Invertida := False;
          LValor := 2;
          if DefinidoEnBasico(LArgumento) then
            LValor := 1;
          if LAccion = 'IFNDEF' then
            LValor := Negar(LValor);
          LCondicion.Valor := LValor;
          LPila.Add(LCondicion);
        end
        else if (LAccion = 'IF') then
        begin
          LCondicion.Texto := 'IF ' + Trim(Copy(LDirectiva, 3, MaxInt));
          LCondicion.Linea := LNumero;
          LCondicion.Invertida := False;
          LCondicion.Valor := 2;
          LPila.Add(LCondicion);
        end
        else if LAccion = 'ELSE' then
        begin
          if LPila.Count > 0 then
          begin
            LCondicion := LPila[LPila.Count - 1];
            LCondicion.Valor := Negar(LCondicion.Valor);
            LCondicion.Invertida := not LCondicion.Invertida;
            LPila[LPila.Count - 1] := LCondicion;
          end;
        end
        else if LAccion = 'ELSEIF' then
        begin
          // Tras un ELSEIF la rama depende de una expresión: se trata como desconocida.
          if LPila.Count > 0 then
          begin
            LCondicion := LPila[LPila.Count - 1];
            LCondicion.Valor := 2;
            LCondicion.Invertida := False;
            LPila[LPila.Count - 1] := LCondicion;
          end;
        end
        else if (LAccion = 'ENDIF') or (LAccion = 'IFEND') then
        begin
          if LPila.Count > 0 then
            LPila.Delete(LPila.Count - 1);
        end;
        P := PosEx('{$', LLinea, Fin + 1);
      end;

      // Sección: la palabra clave suelta al principio de la línea (sin comentarios de la misma línea).
      LNombre := LowerCase(PrimerIdentificador(LLinea));
      if (LNombre = 'interface') and (Trim(LLinea) <> '') and (Pos('//', LLinea) = 0) then
        LSeccion := 'interface'
      else if (LNombre = 'implementation') and (Pos('//', LLinea) = 0) then
        LSeccion := 'implementation';

      if LSeccion <> '' then
      begin
        LNombre := NombreDeRutina(LLinea);
        if (LNombre <> '') and ((ARutina = '') or SameText(LNombre, ARutina)) then
        begin
          LDeclaracion.Nombre := LNombre;
          LDeclaracion.Linea := LNumero;
          LDeclaracion.Seccion := LSeccion;
          LDeclaracion.Estado := EstadoDePila(LPila);
          LDeclaracion.Condiciones := '';
          for LCondicion in LPila do
          begin
            if LDeclaracion.Condiciones <> '' then
              LDeclaracion.Condiciones := LDeclaracion.Condiciones + ' > ';
            LDeclaracion.Condiciones := LDeclaracion.Condiciones + '{$' + LCondicion.Texto + '} (l.' +
              IntToStr(LCondicion.Linea) + ')';
            if LCondicion.Invertida then
              LDeclaracion.Condiciones := LDeclaracion.Condiciones + ' [rama ELSE]';
          end;
          LLista.Add(LDeclaracion);
        end;
      end;
    end;
    Result := LLista.ToArray;
  finally
    LPila.Free;
    LLista.Free;
  end;
end;

end.
