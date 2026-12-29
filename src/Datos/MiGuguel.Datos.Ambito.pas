// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Ambito;

// Qué parte del código miran los informes de calidad. Por defecto, las herramientas MCP de calidad dejan fuera lo que
// está bajo vendor\ (código de terceros que no se edita): sin esto, MakerAI llena los primeros puestos de cada ranking
// y no queda sitio para el código propio. El ámbito es por hilo: lo fija quien atiende la llamada MCP y las páginas
// web, que van en otros hilos, no lo notan.

interface

type
  TAmbito = class sealed
  public
    /// <summary>True si, en este hilo, las consultas de calidad dejan fuera vendor\. Por defecto False.</summary>
    class function ExcluirVendor: Boolean; static;
    class procedure FijarExcluirVendor(AValor: Boolean); static;
    /// <summary>
    /// Condición SQL para añadir a un WHERE con AND delante, o cadena vacía si no se excluye nada. AAlias es el alias de la
    /// tabla archivos en la consulta (vacío si no lleva alias).
    /// </summary>
    class function SqlSinVendor(const AAlias: string): string; static;
    /// <summary>
    /// Subconsulta SQL con los usos de un símbolo: las referencias a su nombre en su propio archivo y en los archivos
    /// del mismo trabajo que usan su unidad (cláusula uses). ASimbolo es el alias de simbolos y AArchivo el de archivos.
    /// El índice guarda nombres, no enlaces resueltos: contar todas las referencias al nombre sumaba las de rutinas
    /// homónimas de otras unidades y de otros trabajos («Analizar», 234 usos repartidos entre varias). Con esto solo
    /// quedan las que pueden verla; dos homónimas en unidades que un mismo archivo usa siguen sin distinguirse.
    /// </summary>
    class function UsosVisiblesSql(const ASimbolo, AArchivo: string): string; static;
    /// <summary>True si el texto es un sí: «true», «1», «si», «sí», «yes».</summary>
    class function EsAfirmativo(const ATexto: string): Boolean; static;
  end;

implementation

uses
  System.StrUtils,
  System.SysUtils;

threadvar
  GExcluirVendor: Boolean;

class function TAmbito.ExcluirVendor: Boolean;
begin
  Result := GExcluirVendor;
end;

class procedure TAmbito.FijarExcluirVendor(AValor: Boolean);
begin
  GExcluirVendor := AValor;
end;

class function TAmbito.SqlSinVendor(const AAlias: string): string;
begin
  if not GExcluirVendor then
    Exit('');
  if AAlias = '' then
    Result := ' AND INSTR(ruta_minusculas, ''\vendor\'') = 0'
  else
    Result := ' AND INSTR(' + AAlias + '.ruta_minusculas, ''\vendor\'') = 0';
end;

class function TAmbito.UsosVisiblesSql(const ASimbolo, AArchivo: string): string;
begin
  Result := '(SELECT COUNT(*) FROM referencias r JOIN archivos ra ON ra.id = r.archivo_id ' +
    'WHERE r.nombre = ' + ASimbolo + '.nombre_minusculas AND ra.trabajo_id = ' + AArchivo + '.trabajo_id ' +
    'AND (r.archivo_id = ' + AArchivo + '.id OR EXISTS (SELECT 1 FROM dependencias d ' +
    'JOIN simbolos u ON u.archivo_id = ' + AArchivo + '.id AND u.tipo = ''unit'' AND u.nombre_minusculas = d.unidad ' +
    'WHERE d.archivo_id = r.archivo_id)))';
end;

class function TAmbito.EsAfirmativo(const ATexto: string): Boolean;
begin
  Result := MatchText(Trim(ATexto), ['true', '1', 'si', 'sí', 'yes']);
end;

end.
