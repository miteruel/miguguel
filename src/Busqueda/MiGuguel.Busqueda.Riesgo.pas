// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Riesgo;

interface

type
  /// <summary>Señales de una carpeta: cuántas unidades dependen de ella, cuántos cambios tuvo y cuántas derivas de significado.</summary>
  TSenalesCarpeta = record
    Ruta: string;
    Dependientes: Integer;
    Cambios: Integer;
    Derivas: Integer;
  end;

  /// <summary>
  /// Puntuación de riesgo de cambio de cada carpeta, de 0 a 100. Pondera las tres señales frente al máximo del trabajo:
  /// dependientes 40 %, cambios 30 % y derivas 30 %. Una señal que vale 0 en todo el trabajo no suma nada.
  /// </summary>
  TRiesgoCarpeta = class sealed
  public
    class function Puntuar(const ASenales, AMaximos: TSenalesCarpeta): Integer; static;
  end;

implementation

class function TRiesgoCarpeta.Puntuar(const ASenales, AMaximos: TSenalesCarpeta): Integer;

  function Parte(AValor, AMaximo: Integer; APeso: Double): Double;
  begin
    if AMaximo <= 0 then
      Result := 0
    else
      Result := APeso * AValor / AMaximo;
  end;

begin
  Result := Integer(Round(Parte(ASenales.Dependientes, AMaximos.Dependientes, 40) +
    Parte(ASenales.Cambios, AMaximos.Cambios, 30) + Parte(ASenales.Derivas, AMaximos.Derivas, 30)));
  if Result > 100 then
    Result := 100;
end;

end.
