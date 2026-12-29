// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Parsers.Interfaz;

interface

type
  /// <summary>Una línea del archivo con sus subpalabras, lista para la tabla lineas_fts.</summary>
  TLineaAnalizada = record
    Numero: Integer;
    Texto: string;
    Subpalabras: string;
  end;

  /// <summary>Símbolo encontrado (unit, clase, rutina, propiedad, constante...).</summary>
  TSimboloAnalizado = record
    Nombre: string;
    Tipo: string;
    Padre: string;
    Firma: string;
    LineaInicio: Integer;
    LineaFin: Integer;
    /// <summary>True si el símbolo está en la sección interface del archivo (y por tanto es visible desde fuera).</summary>
    Publico: Boolean;
  end;

  /// <summary>
  /// Trozo de código para la búsqueda semántica futura. SimboloIndice apunta a
  /// TResultadoAnalisis.Simbolos, o es -1 si es código de sección (fuera de rutinas).
  /// </summary>
  TFragmentoAnalizado = record
    SimboloIndice: Integer;
    LineaInicio: Integer;
    LineaFin: Integer;
    Texto: string;
  end;

  /// <summary>Uso de un identificador en una línea (sirve para «quién llama a X»). Una por nombre, línea y tipo.</summary>
  TReferenciaAnalizada = record
    Nombre: string;
    Linea: Integer;
    /// <summary>
    /// En «Q.Nombre», el tipo de Q en minúsculas si el analizador lo sabe («tbuzon» en «LBuzon.Leer» con LBuzon: TBuzon); si
    /// no, vacío. Distingue métodos homónimos de clases distintas al contar usos (lo rellenan Pascal, C# y JavaScript).
    /// </summary>
    Tipo: string;
  end;

  /// <summary>
  /// Campo de una clase o un record («FBuzon: TBuzon»): de qué tipo es, para separar la composición (la clase guarda una
  /// instancia de otra) de la simple referencia. Tipo es el identificador principal en minúsculas, sin unidad ni genéricos
  /// («tbuzon»; en «TList<TBuzon>», «tlist»). Forma: «directo», o «array» si es un array de ese tipo («array of TBuzon»).
  /// Clase es el nombre del tipo que lo declara, como está escrito.
  /// </summary>
  TCampoAnalizado = record
    Clase: string;
    Nombre: string;
    Tipo: string;
    Forma: string;
    Linea: Integer;
  end;

  /// <summary>Unidad que usa el archivo en su cláusula uses. Seccion: interface, implementation o programa.</summary>
  TDependenciaAnalizada = record
    Nombre: string;
    Seccion: string;
  end;

  /// <summary>Unidad o proyecto que forma parte de un proyecto de Delphi, con la ruta tal como está escrita (relativa).</summary>
  TMiembroProyecto = record
    Ruta: string;
  end;

  TResultadoAnalisis = record
    Lineas: TArray<TLineaAnalizada>;
    Simbolos: TArray<TSimboloAnalizado>;
    Fragmentos: TArray<TFragmentoAnalizado>;
    Referencias: TArray<TReferenciaAnalizada>;
    Dependencias: TArray<TDependenciaAnalizada>;
    /// <summary>Los campos de las clases y records (solo Pascal).</summary>
    Campos: TArray<TCampoAnalizado>;
    /// <summary>Solo en archivos de proyecto (.dpr, .dpk, .dproj, .groupproj).</summary>
    Miembros: TArray<TMiembroProyecto>;
  end;

  /// <summary>Analizador de una familia de extensiones. Para añadir un lenguaje: implementarlo y registrarlo.</summary>
  IAnalizadorArchivo = interface
    ['{4D6E2B1A-9C3F-4A7E-8B5D-1F2E3D4C5B6A}']
    function Extensiones: TArray<string>;
    function Analizar(const ATexto: string): TResultadoAnalisis;
  end;

  /// <summary>
  /// Analizador de un lenguaje cuyos módulos se nombran por el archivo (Python): el motor le pasa la ruta para que
  /// añada el símbolo «unit» del módulo, que es lo que enlaza las dependencias con su archivo. Es opcional: el motor
  /// lo pregunta con Supports, y los analizadores que no lo implementan no cambian.
  /// </summary>
  IAnalizadorConModulo = interface
    ['{8A1C5E3F-2B7D-4F96-A0E4-6C3B9D1F7A25}']
    /// <summary>Añade a AResultado el símbolo «unit» del módulo que es ARuta. ARaiz es la raíz del trabajo (o vacía).</summary>
    procedure CompletarModulo(const ARuta, ARaiz: string; var AResultado: TResultadoAnalisis);
  end;

  TLineas = class sealed
  public
    /// <summary>Divide en líneas admitiendo CRLF, LF y CR. Un salto final no genera línea vacía.</summary>
    class function Dividir(const ATexto: string): TArray<string>; static;
    /// <summary>Construye las líneas numeradas (desde 1) con sus subpalabras.</summary>
    class function Construir(const ALineas: TArray<string>): TArray<TLineaAnalizada>; static;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Nucleo.Subpalabras;

class function TLineas.Dividir(const ATexto: string): TArray<string>;
var
  LLista: TArray<string>;
  LCuenta, I, N, Inicio: Integer;

  procedure Agregar(AFin: Integer);
  begin
    if LCuenta >= Length(LLista) then
      SetLength(LLista, Length(LLista) * 2 + 16);
    LLista[LCuenta] := Copy(ATexto, Inicio, AFin - Inicio + 1);
    Inc(LCuenta);
  end;

begin
  LCuenta := 0;
  N := Length(ATexto);
  Inicio := 1;
  I := 1;
  while I <= N do
  begin
    if ATexto[I] = #13 then
    begin
      Agregar(I - 1);
      if (I < N) and (ATexto[I + 1] = #10) then
        Inc(I);
      Inc(I);
      Inicio := I;
    end
    else if ATexto[I] = #10 then
    begin
      Agregar(I - 1);
      Inc(I);
      Inicio := I;
    end
    else
      Inc(I);
  end;
  if Inicio <= N then
    Agregar(N);
  SetLength(LLista, LCuenta);
  Result := LLista;
end;

class function TLineas.Construir(const ALineas: TArray<string>): TArray<TLineaAnalizada>;
var
  I: Integer;
begin
  SetLength(Result, Length(ALineas));
  for I := 0 to Integer(Length(ALineas)) - 1 do
  begin
    Result[I].Numero := I + 1;
    Result[I].Texto := ALineas[I];
    Result[I].Subpalabras := TSubpalabras.DeTexto(ALineas[I]);
  end;
end;

end.
