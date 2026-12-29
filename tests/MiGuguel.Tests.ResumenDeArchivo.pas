// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.ResumenDeArchivo;

interface

uses
  DUnitX.TestFramework,
  MiGuguel.Tests.BaseIndice;

type
  /// <summary>El resumen de un archivo guardado en la fase de resúmenes.</summary>
  [TestFixture]
  TTestsResumenDeArchivo = class(TBaseIndice)
  strict private
    FArchivoId: Integer;
  protected
    procedure Montar; override;
  public
    [Test] procedure DevuelveElResumenGuardado;
    [Test] procedure UnArchivoSinResumenDevuelveVacio;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Datos.Resumenes,
  MiGuguel.Datos.Conexion;

procedure TTestsResumenDeArchivo.Montar;
begin
  Escribir(TPath.Combine(Raiz, 'proyecto\Uno.pas'), 'unit Uno;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  CrearEIndexar('intencion', TPath.Combine(Raiz, 'proyecto'), ['pas']);
  FArchivoId := Integer(TFabricaConexiones.Conexion.ExecSQLScalar('SELECT id FROM archivos LIMIT 1'));
  TFabricaConexiones.Conexion.ExecSQL('INSERT INTO resumenes (archivo_id, modelo, texto, hash, fecha) VALUES (?, ?, ?, ?, ?)',
    [FArchivoId, 'prueba', 'Una unidad vacía de ejemplo.', 'h', '2026-11-15']);
end;

procedure TTestsResumenDeArchivo.DevuelveElResumenGuardado;
begin
  Assert.AreEqual('Una unidad vacía de ejemplo.', TRepositorioResumenes.DeArchivo(FArchivoId), 'el texto guardado');
end;

procedure TTestsResumenDeArchivo.UnArchivoSinResumenDevuelveVacio;
begin
  Assert.AreEqual('', TRepositorioResumenes.DeArchivo(FArchivoId + 1000));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsResumenDeArchivo);

end.