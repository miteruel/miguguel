// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.TipologiaHallazgos;

// Tipología de hallazgos: los tipos de problema en que MiGuguel clasifica lo que ven los detectores, cada uno con la descripción
// que lee el modelo de decisión para elegir. Cada detector pone su propia etiqueta libre (columna tipo); la categoría es una de
// estas. La misma lista está en evaluacion\tipologia.json para los experimentos: una prueba comprueba que coinciden.
// Las descripciones van con TrClave: se quedan en español para el modelo y la web las traduce al enseñarlas.
// Funciones puras: no tocan disco ni red.

interface

type
  TTipoHallazgo = record
    Id: string;
    Descripcion: string;
  end;

  TTipologiaHallazgos = class sealed
  public const
    Otro = 'otro';
    Estilo = 'estilo';
  public
    /// <summary>Todos los tipos, en el orden en que se ofrecen al modelo.</summary>
    class function Todos: TArray<TTipoHallazgo>; static;
    /// <summary>True si AId es uno de los tipos (sin distinguir mayúsculas).</summary>
    class function Existe(const AId: string): Boolean; static;
    /// <summary>Descripción de un tipo; vacía si no existe.</summary>
    class function Descripcion(const AId: string): string; static;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Nucleo.Idioma;

function Tipo(const AId, ADescripcion: string): TTipoHallazgo;
begin
  Result.Id := AId;
  Result.Descripcion := ADescripcion;
end;

class function TTipologiaHallazgos.Todos: TArray<TTipoHallazgo>;
begin
  Result := TArray<TTipoHallazgo>.Create(
    Tipo('fuga_recurso',
      TrClave('Un objeto o recurso se crea y no se libera, o se libera sin try/finally y se pierde si hay una excepción.')),
    Tipo('nil_sin_comprobar', TrClave('Se usa un objeto o referencia que puede ser nil o no estar creado.')),
    Tipo('indice_fuera_rango',
      TrClave('Un índice, un Copy o un acceso a array o lista puede salirse del rango porque no se comprueba antes.')),
    Tipo('division_cero', TrClave('Se divide por un valor que puede valer cero.')),
    Tipo('sql_concatenado',
      TrClave('Una consulta SQL se arma concatenando valores, con riesgo de inyección o de SQL inválido.')),
    Tipo('excepcion_tragada', TrClave('Un except vacío o demasiado genérico oculta el error real.')),
    Tipo('logica', TrClave('Una condición mal agrupada o un cálculo incorrecto da un resultado erróneo.')),
    Tipo('desbordamiento', TrClave('Un entero se desborda o una conversión pierde datos.')),
    Tipo('concurrencia', TrClave('Un problema con cerrojos, hilos o acceso compartido a un recurso.')),
    Tipo('validacion_entrada', TrClave('Datos externos o del usuario se usan sin validarlos bien.')),
    Tipo('rendimiento', TrClave('Un coste innecesario, como un bucle cuadrático o trabajo repetido.')),
    Tipo(Estilo, TrClave('No es un error: legibilidad, un patrón mejorable o código frágil sin fallo concreto.')),
    Tipo(Otro, TrClave('Ninguno de los tipos anteriores.')));
end;

class function TTipologiaHallazgos.Existe(const AId: string): Boolean;
begin
  Result := Descripcion(AId) <> '';
end;

class function TTipologiaHallazgos.Descripcion(const AId: string): string;
var
  LTipo: TTipoHallazgo;
begin
  Result := '';
  for LTipo in Todos do
    if SameText(LTipo.Id, Trim(AId)) then
      Exit(LTipo.Descripcion);
end;

end.
