// Copyright: Antonio Alcazar Ruiz 2026
program MiGuguel;

{$APPTYPE CONSOLE}

uses
  System.IOUtils,
  System.SyncObjs,
  System.SysUtils,
  Winapi.Windows,
  MiGuguel.Nucleo.Listas in 'src\Nucleo\MiGuguel.Nucleo.Listas.pas',
  MiGuguel.Nucleo.Formato in 'src\Nucleo\MiGuguel.Nucleo.Formato.pas',
  MiGuguel.Nucleo.Tokens in 'src\Nucleo\MiGuguel.Nucleo.Tokens.pas',
  MiGuguel.Nucleo.Bandeja in 'src\Nucleo\MiGuguel.Nucleo.Bandeja.pas',
  MiGuguel.Nucleo.Configuracion in 'src\Nucleo\MiGuguel.Nucleo.Configuracion.pas',
  MiGuguel.Nucleo.AsistenteConfig in 'src\Nucleo\MiGuguel.Nucleo.AsistenteConfig.pas',
  MiGuguel.Nucleo.ClavesIni in 'src\Nucleo\MiGuguel.Nucleo.ClavesIni.pas',
  MiGuguel.Aplicacion.AjustesIni in 'src\Aplicacion\MiGuguel.Aplicacion.AjustesIni.pas',
  MiGuguel.Aplicacion.Aplicacion in 'src\Aplicacion\MiGuguel.Aplicacion.Aplicacion.pas',
  MiGuguel.Aplicacion.Bases in 'src\Aplicacion\MiGuguel.Aplicacion.Bases.pas',
  MiGuguel.Nucleo.Publicar in 'src\Nucleo\MiGuguel.Nucleo.Publicar.pas',
  MiGuguel.Nucleo.Secretos in 'src\Nucleo\MiGuguel.Nucleo.Secretos.pas',
  MiGuguel.Nucleo.Registro in 'src\Nucleo\MiGuguel.Nucleo.Registro.pas',
  MiGuguel.Nucleo.PilaHilo in 'src\Nucleo\MiGuguel.Nucleo.PilaHilo.pas',
  MiGuguel.Nucleo.RegistroVuelo in 'src\Nucleo\MiGuguel.Nucleo.RegistroVuelo.pas',
  MiGuguel.Nucleo.Simbolos in 'src\Nucleo\MiGuguel.Nucleo.Simbolos.pas',
  MiGuguel.Aplicacion.Nocturna in 'src\Aplicacion\MiGuguel.Aplicacion.Nocturna.pas',
  MiGuguel.Aplicacion.CopiaDiaria in 'src\Aplicacion\MiGuguel.Aplicacion.CopiaDiaria.pas',
  MiGuguel.Aplicacion.ProyectosWeb in 'src\Aplicacion\MiGuguel.Aplicacion.ProyectosWeb.pas',
  MiGuguel.Nucleo.RegistroMcp in 'src\Nucleo\MiGuguel.Nucleo.RegistroMcp.pas',
  MiGuguel.Nucleo.Cancelacion in 'src\Nucleo\MiGuguel.Nucleo.Cancelacion.pas',
  MiGuguel.Nucleo.PerfilAnomalias in 'src\Nucleo\MiGuguel.Nucleo.PerfilAnomalias.pas',
  MiGuguel.Nucleo.Comprobaciones in 'src\Nucleo\MiGuguel.Nucleo.Comprobaciones.pas',
  MiGuguel.Nucleo.ScriptsProyecto in 'src\Nucleo\MiGuguel.Nucleo.ScriptsProyecto.pas',
  MiGuguel.Nucleo.Rafagas in 'src\Nucleo\MiGuguel.Nucleo.Rafagas.pas',
  MiGuguel.Nucleo.Rutas in 'src\Nucleo\MiGuguel.Nucleo.Rutas.pas',
  MiGuguel.Nucleo.Subpalabras in 'src\Nucleo\MiGuguel.Nucleo.Subpalabras.pas',
  MiGuguel.Datos.Ambito in 'src\Datos\MiGuguel.Datos.Ambito.pas',
  MiGuguel.Datos.UsosVisibles in 'src\Datos\MiGuguel.Datos.UsosVisibles.pas',
  MiGuguel.Datos.Conexion in 'src\Datos\MiGuguel.Datos.Conexion.pas',
  MiGuguel.Datos.Esquema in 'src\Datos\MiGuguel.Datos.Esquema.pas',
  MiGuguel.Datos.Migraciones in 'src\Datos\MiGuguel.Datos.Migraciones.pas',
  MiGuguel.Datos.Estadisticas in 'src\Datos\MiGuguel.Datos.Estadisticas.pas',
  MiGuguel.Datos.CambiosRecientes in 'src\Datos\MiGuguel.Datos.CambiosRecientes.pas',
  MiGuguel.Datos.Trabajos in 'src\Datos\MiGuguel.Datos.Trabajos.pas',
  MiGuguel.Datos.TrabajosJson in 'src\Datos\MiGuguel.Datos.TrabajosJson.pas',
  MiGuguel.Datos.Copias in 'src\Datos\MiGuguel.Datos.Copias.pas',
  MiGuguel.Datos.CopiaDatos in 'src\Datos\MiGuguel.Datos.CopiaDatos.pas',
  MiGuguel.Indexador.Codificacion in 'src\Indexador\MiGuguel.Indexador.Codificacion.pas',
  MiGuguel.Indexador.Exclusiones in 'src\Indexador\MiGuguel.Indexador.Exclusiones.pas',
  MiGuguel.Indexador.Motor in 'src\Indexador\MiGuguel.Indexador.Motor.pas',
  MiGuguel.Indexador.Gestor in 'src\Indexador\MiGuguel.Indexador.Gestor.pas',
  MiGuguel.Indexador.Parcelas in 'src\Indexador\MiGuguel.Indexador.Parcelas.pas',
  MiGuguel.Semantica.Interfaces in 'src\Semantica\MiGuguel.Semantica.Interfaces.pas',
  MiGuguel.Semantica.Ollama in 'src\Semantica\MiGuguel.Semantica.Ollama.pas',
  MiGuguel.Semantica.Generador in 'src\Semantica\MiGuguel.Semantica.Generador.pas',
  MiGuguel.Semantica.Buscador in 'src\Semantica\MiGuguel.Semantica.Buscador.pas',
  MiGuguel.Semantica.FueraDeLugar in 'src\Semantica\MiGuguel.Semantica.FueraDeLugar.pas',
  MiGuguel.Estructuras.Consulta in 'src\Estructuras\MiGuguel.Estructuras.Consulta.pas',
  MiGuguel.Estructuras.Preguntas in 'src\Estructuras\MiGuguel.Estructuras.Preguntas.pas',
  MiGuguel.Estructuras.Perfil in 'src\Estructuras\MiGuguel.Estructuras.Perfil.pas',
  MiGuguel.Estructuras.Cabeceras in 'src\Estructuras\MiGuguel.Estructuras.Cabeceras.pas',
  MiGuguel.Nucleo.Repositorios in 'src\Nucleo\MiGuguel.Nucleo.Repositorios.pas',
  MiGuguel.Nucleo.Docker in 'src\Nucleo\MiGuguel.Nucleo.Docker.pas',
  MiGuguel.Datos.TareasGugu in 'src\Datos\MiGuguel.Datos.TareasGugu.pas',
  MiGuguel.Datos.Hallazgos in 'src\Datos\MiGuguel.Datos.Hallazgos.pas',
  MiGuguel.Datos.Evaluaciones in 'src\Datos\MiGuguel.Datos.Evaluaciones.pas',
  MiGuguel.Datos.ResumenesPasos in 'src\Datos\MiGuguel.Datos.ResumenesPasos.pas',
  MiGuguel.Datos.AuditoriaMcp in 'src\Datos\MiGuguel.Datos.AuditoriaMcp.pas',
  MiGuguel.Nucleo.Redaccion in 'src\Nucleo\MiGuguel.Nucleo.Redaccion.pas',
  MiGuguel.Nucleo.TareasGugu in 'src\Nucleo\MiGuguel.Nucleo.TareasGugu.pas',
{$IFNDEF SIN_GUGULLM}
  MiGuguel.Nucleo.GuguLlmCifrado in 'src\Nucleo\MiGuguel.Nucleo.GuguLlmCifrado.pas',
  MiGuguel.Nucleo.GuguLlmSobre in 'src\Nucleo\MiGuguel.Nucleo.GuguLlmSobre.pas',
  MiGuguel.Nucleo.GuguLlmValidador in 'src\Nucleo\MiGuguel.Nucleo.GuguLlmValidador.pas',
  MiGuguel.Nucleo.Proteccion in 'src\Nucleo\MiGuguel.Nucleo.Proteccion.pas',
  MiGuguel.Datos.GuguLlm in 'src\Datos\MiGuguel.Datos.GuguLlm.pas',
{$ENDIF}
  MiGuguel.Nucleo.Tareas in 'src\Nucleo\MiGuguel.Nucleo.Tareas.pas',
  MiGuguel.Web.Controladores.Tareas in 'src\Web\MiGuguel.Web.Controladores.Tareas.pas',
  MiGuguel.Busqueda.ArbolClases in 'src\Busqueda\MiGuguel.Busqueda.ArbolClases.pas',
  MiGuguel.Busqueda.Relaciones in 'src\Busqueda\MiGuguel.Busqueda.Relaciones.pas',
  MiGuguel.Busqueda.TiposRepetidos in 'src\Busqueda\MiGuguel.Busqueda.TiposRepetidos.pas',
  MiGuguel.Busqueda.UsosCompilador in 'src\Busqueda\MiGuguel.Busqueda.UsosCompilador.pas',
  MiGuguel.Nucleo.Enlaces in 'src\Nucleo\MiGuguel.Nucleo.Enlaces.pas',
  MiGuguel.Nucleo.DireccionLocal in 'src\Nucleo\MiGuguel.Nucleo.DireccionLocal.pas',
  MiGuguel.Datos.Enlaces in 'src\Datos\MiGuguel.Datos.Enlaces.pas',
  MiGuguel.Busqueda.IndexadorEnlaces in 'src\Busqueda\MiGuguel.Busqueda.IndexadorEnlaces.pas',
  MiGuguel.Busqueda.ProyectosWeb in 'src\Busqueda\MiGuguel.Busqueda.ProyectosWeb.pas',
  MiGuguel.Nucleo.MoverUnidad in 'src\Nucleo\MiGuguel.Nucleo.MoverUnidad.pas',
  MiGuguel.Web.Controladores.Mover in 'src\Web\MiGuguel.Web.Controladores.Mover.pas',
  MiGuguel.Nucleo.TuGuguel in 'src\Nucleo\MiGuguel.Nucleo.TuGuguel.pas',
  MiGuguel.Web.Controladores.TuGuguel in 'src\Web\MiGuguel.Web.Controladores.TuGuguel.pas',
  MiGuguel.Web.Rutas.TuGuguel in 'src\Web\MiGuguel.Web.Rutas.TuGuguel.pas',
  MiGuguel.Web.Mcp.TuGuguel in 'src\Web\MiGuguel.Web.Mcp.TuGuguel.pas',
  MiGuguel.Nucleo.Contratos in 'src\Nucleo\MiGuguel.Nucleo.Contratos.pas',
  MiGuguel.Nucleo.Servicios in 'src\Nucleo\MiGuguel.Nucleo.Servicios.pas',
  MiGuguel.Web.Servicios in 'src\Web\MiGuguel.Web.Servicios.pas',
  MiGuguel.Web.Minimo.Servidor in 'src\Web\MiGuguel.Web.Minimo.Servidor.pas',
  MiGuguel.Web.Custom.Pagina in 'src\Web\MiGuguel.Web.Custom.Pagina.pas',
  MiGuguel.Web.Minimo.Enrutador in 'src\Web\MiGuguel.Web.Minimo.Enrutador.pas',
  MiGuguel.Web.Controladores.Consejos in 'src\Web\MiGuguel.Web.Controladores.Consejos.pas',
  MiGuguel.Semantica.Trozos in 'src\Semantica\MiGuguel.Semantica.Trozos.pas',
  MiGuguel.Semantica.Vectores in 'src\Semantica\MiGuguel.Semantica.Vectores.pas',
  MiGuguel.Semantica.OllamaChat in 'src\Semantica\MiGuguel.Semantica.OllamaChat.pas',
  MiGuguel.Semantica.Preguntas in 'src\Semantica\MiGuguel.Semantica.Preguntas.pas',
  MiGuguel.Busqueda.Dependencias in 'src\Busqueda\MiGuguel.Busqueda.Dependencias.pas',
  MiGuguel.Indexador.Vigilancia in 'src\Indexador\MiGuguel.Indexador.Vigilancia.pas',
  MiGuguel.Busqueda.Duplicados in 'src\Busqueda\MiGuguel.Busqueda.Duplicados.pas',
  MiGuguel.Busqueda.MapaSemantico in 'src\Busqueda\MiGuguel.Busqueda.MapaSemantico.pas',
  MiGuguel.Busqueda.Gemelas in 'src\Busqueda\MiGuguel.Busqueda.Gemelas.pas',
  MiGuguel.Busqueda.Diferencias in 'src\Busqueda\MiGuguel.Busqueda.Diferencias.pas',
  MiGuguel.Busqueda.Impacto in 'src\Busqueda\MiGuguel.Busqueda.Impacto.pas',
  MiGuguel.Busqueda.Reglas in 'src\Busqueda\MiGuguel.Busqueda.Reglas.pas',
  MiGuguel.Busqueda.Capas in 'src\Busqueda\MiGuguel.Busqueda.Capas.pas',
  MiGuguel.Busqueda.Incorporacion in 'src\Busqueda\MiGuguel.Busqueda.Incorporacion.pas',
  MiGuguel.Busqueda.ReglasPropias in 'src\Busqueda\MiGuguel.Busqueda.ReglasPropias.pas',
  MiGuguel.Busqueda.InventarioMigracion in 'src\Busqueda\MiGuguel.Busqueda.InventarioMigracion.pas',
  MiGuguel.Busqueda.Consenso in 'src\Busqueda\MiGuguel.Busqueda.Consenso.pas',
  MiGuguel.Busqueda.Secretos in 'src\Busqueda\MiGuguel.Busqueda.Secretos.pas',
  MiGuguel.Busqueda.PlantillaTest in 'src\Busqueda\MiGuguel.Busqueda.PlantillaTest.pas',
  MiGuguel.Busqueda.ExplicarRutina in 'src\Busqueda\MiGuguel.Busqueda.ExplicarRutina.pas',
  MiGuguel.Busqueda.SumaUnidades in 'src\Busqueda\MiGuguel.Busqueda.SumaUnidades.pas',
  MiGuguel.Busqueda.FusionUnidades in 'src\Busqueda\MiGuguel.Busqueda.FusionUnidades.pas',
  MiGuguel.Busqueda.MismosUsos in 'src\Busqueda\MiGuguel.Busqueda.MismosUsos.pas',
  MiGuguel.Web.Controladores.Suma in 'src\Web\MiGuguel.Web.Controladores.Suma.pas',
  MiGuguel.Busqueda.Clics in 'src\Busqueda\MiGuguel.Busqueda.Clics.pas',
  MiGuguel.Nucleo.Archivado in 'src\Nucleo\MiGuguel.Nucleo.Archivado.pas',
  MiGuguel.Datos.ListaRdc in 'src\Datos\MiGuguel.Datos.ListaRdc.pas',
  MiGuguel.Nucleo.ConexionPareja in 'src\Nucleo\MiGuguel.Nucleo.ConexionPareja.pas',
  MiGuguel.Nucleo.EscrituraSegura in 'src\Nucleo\MiGuguel.Nucleo.EscrituraSegura.pas',
  MiGuguel.Nucleo.RutaLarga in 'src\Nucleo\MiGuguel.Nucleo.RutaLarga.pas',
  MiGuguel.Nucleo.Idioma in 'src\Nucleo\MiGuguel.Nucleo.Idioma.pas',
  MiGuguel.Nucleo.Papelera in 'src\Nucleo\MiGuguel.Nucleo.Papelera.pas',
  MiGuguel.Nucleo.TipoProyecto in 'src\Nucleo\MiGuguel.Nucleo.TipoProyecto.pas',
  MiGuguel.Datos.TiposManuales in 'src\Datos\MiGuguel.Datos.TiposManuales.pas',
  MiGuguel.Nucleo.FichaProyecto in 'src\Nucleo\MiGuguel.Nucleo.FichaProyecto.pas',
  MiGuguel.Nucleo.Ejecucion in 'src\Nucleo\MiGuguel.Nucleo.Ejecucion.pas',
  MiGuguel.Busqueda.Cambio in 'src\Busqueda\MiGuguel.Busqueda.Cambio.pas',
  MiGuguel.Datos.Buzon in 'src\Datos\MiGuguel.Datos.Buzon.pas',
  MiGuguel.Busqueda.Vision in 'src\Busqueda\MiGuguel.Busqueda.Vision.pas',
  MiGuguel.Datos.Coordinacion in 'src\Datos\MiGuguel.Datos.Coordinacion.pas',
  MiGuguel.Busqueda.Asistencia in 'src\Busqueda\MiGuguel.Busqueda.Asistencia.pas',
  MiGuguel.Web.Controladores.Ficha in 'src\Web\MiGuguel.Web.Controladores.Ficha.pas',
  MiGuguel.Web.Controladores.Paquete in 'src\Web\MiGuguel.Web.Controladores.Paquete.pas',
{$IFNDEF SIN_EQUIPO}
  MiGuguel.Web.Controladores.Gugu in 'src\Web\MiGuguel.Web.Controladores.Gugu.pas',
{$ENDIF}
  MiGuguel.Datos.Parejas in 'src\Datos\MiGuguel.Datos.Parejas.pas',
  MiGuguel.Datos.Decisiones in 'src\Datos\MiGuguel.Datos.Decisiones.pas',
  MiGuguel.Datos.Fases in 'src\Datos\MiGuguel.Datos.Fases.pas',
  MiGuguel.Datos.Instantaneas in 'src\Datos\MiGuguel.Datos.Instantaneas.pas',
  MiGuguel.Datos.UsoMcp in 'src\Datos\MiGuguel.Datos.UsoMcp.pas',
  MiGuguel.Datos.Verificacion in 'src\Datos\MiGuguel.Datos.Verificacion.pas',
  MiGuguel.Semantica.Falso in 'src\Semantica\MiGuguel.Semantica.Falso.pas',
  MiGuguel.Nucleo.EnlaceRevision in 'src\Nucleo\MiGuguel.Nucleo.EnlaceRevision.pas',
  MiGuguel.Nucleo.Modulos in 'src\Nucleo\MiGuguel.Nucleo.Modulos.pas',
  MiGuguel.Nucleo.RutasPropias in 'src\Nucleo\MiGuguel.Nucleo.RutasPropias.pas',
  MiGuguel.Nucleo.Herramientas in 'src\Nucleo\MiGuguel.Nucleo.Herramientas.pas',
  MiGuguel.Nucleo.ErroresMcp in 'src\Nucleo\MiGuguel.Nucleo.ErroresMcp.pas',
  MiGuguel.Nucleo.ResultadosPendientes in 'src\Nucleo\MiGuguel.Nucleo.ResultadosPendientes.pas',
  MiGuguel.Nucleo.LlamadasCompartidas in 'src\Nucleo\MiGuguel.Nucleo.LlamadasCompartidas.pas',
  MiGuguel.Nucleo.LanzarProceso in 'src\Nucleo\MiGuguel.Nucleo.LanzarProceso.pas',
  MiGuguel.Datos.Bitacora in 'src\Datos\MiGuguel.Datos.Bitacora.pas',
  MiGuguel.Datos.Encargos in 'src\Datos\MiGuguel.Datos.Encargos.pas',
  MiGuguel.Datos.EncargoTokens in 'src\Datos\MiGuguel.Datos.EncargoTokens.pas',
  MiGuguel.Datos.FotosEncargo in 'src\Datos\MiGuguel.Datos.FotosEncargo.pas',
  MiGuguel.Busqueda.ComandoAgente in 'src\Busqueda\MiGuguel.Busqueda.ComandoAgente.pas',
  MiGuguel.Busqueda.Bitacora in 'src\Busqueda\MiGuguel.Busqueda.Bitacora.pas',
  MiGuguel.Web.Mcp.Bitacora in 'src\Web\MiGuguel.Web.Mcp.Bitacora.pas',
  MiGuguel.Busqueda.Encargos in 'src\Busqueda\MiGuguel.Busqueda.Encargos.pas',
  MiGuguel.Busqueda.CambiosEncargo in 'src\Busqueda\MiGuguel.Busqueda.CambiosEncargo.pas',
  MiGuguel.Busqueda.DeshacerEncargo in 'src\Busqueda\MiGuguel.Busqueda.DeshacerEncargo.pas',
  MiGuguel.Busqueda.Contraste in 'src\Busqueda\MiGuguel.Busqueda.Contraste.pas',
  MiGuguel.Busqueda.ConfianzaEncargo in 'src\Busqueda\MiGuguel.Busqueda.ConfianzaEncargo.pas',
  MiGuguel.Busqueda.Jornada in 'src\Busqueda\MiGuguel.Busqueda.Jornada.pas',
  MiGuguel.Busqueda.Repetidos in 'src\Busqueda\MiGuguel.Busqueda.Repetidos.pas',
  MiGuguel.Web.Controladores.Jornada in 'src\Web\MiGuguel.Web.Controladores.Jornada.pas',
  MiGuguel.Web.Controladores.Reincidencias in 'src\Web\MiGuguel.Web.Controladores.Reincidencias.pas',
  MiGuguel.Nucleo.MisReglas in 'src\Nucleo\MiGuguel.Nucleo.MisReglas.pas',
  MiGuguel.Datos.MisReglas in 'src\Datos\MiGuguel.Datos.MisReglas.pas',
  MiGuguel.Parsers.Pascal.SentenciasWith in 'src\Parsers\MiGuguel.Parsers.Pascal.SentenciasWith.pas',
  MiGuguel.Parsers.Pascal.Cadena in 'src\Parsers\MiGuguel.Parsers.Pascal.Cadena.pas',
  MiGuguel.Busqueda.SentenciasWith in 'src\Busqueda\MiGuguel.Busqueda.SentenciasWith.pas',
  MiGuguel.Busqueda.MisReglas in 'src\Busqueda\MiGuguel.Busqueda.MisReglas.pas',
  MiGuguel.Web.Controladores.MisReglas in 'src\Web\MiGuguel.Web.Controladores.MisReglas.pas',
  MiGuguel.Busqueda.Atencion in 'src\Busqueda\MiGuguel.Busqueda.Atencion.pas',
  MiGuguel.Web.Controladores.Atencion in 'src\Web\MiGuguel.Web.Controladores.Atencion.pas',
  MiGuguel.Web.Controladores.Encargos in 'src\Web\MiGuguel.Web.Controladores.Encargos.pas',
  MiGuguel.Web.Controladores.DeshacerEncargo in 'src\Web\MiGuguel.Web.Controladores.DeshacerEncargo.pas',
  MiGuguel.Busqueda.HooksAgentes in 'src\Busqueda\MiGuguel.Busqueda.HooksAgentes.pas',
  MiGuguel.Web.Controladores.RegistrarAgentes in 'src\Web\MiGuguel.Web.Controladores.RegistrarAgentes.pas',
  MiGuguel.Busqueda.Experimentos in 'src\Busqueda\MiGuguel.Busqueda.Experimentos.pas',
  MiGuguel.Busqueda.Llegada in 'src\Busqueda\MiGuguel.Busqueda.Llegada.pas',
  MiGuguel.Busqueda.FichaIde in 'src\Busqueda\MiGuguel.Busqueda.FichaIde.pas',
  MiGuguel.Busqueda.VistasIde in 'src\Busqueda\MiGuguel.Busqueda.VistasIde.pas',
  MiGuguel.Busqueda.EditorIde in 'src\Busqueda\MiGuguel.Busqueda.EditorIde.pas',
  MiGuguel.Busqueda.Todo in 'src\Busqueda\MiGuguel.Busqueda.Todo.pas',
  MiGuguel.Web.Controladores.Llegada in 'src\Web\MiGuguel.Web.Controladores.Llegada.pas',
  MiGuguel.Web.Controladores.Ide in 'src\Web\MiGuguel.Web.Controladores.Ide.pas',
  MiGuguel.Web.Controladores.IdeEditor in 'src\Web\MiGuguel.Web.Controladores.IdeEditor.pas',
  MiGuguel.Web.Controladores.BuscarTodo in 'src\Web\MiGuguel.Web.Controladores.BuscarTodo.pas',
  MiGuguel.Web.Controladores.Bitacora in 'src\Web\MiGuguel.Web.Controladores.Bitacora.pas',
  MiGuguel.Nucleo.Recetas in 'src\Nucleo\MiGuguel.Nucleo.Recetas.pas',
  MiGuguel.Nucleo.PerfilesTrabajo in 'src\Nucleo\MiGuguel.Nucleo.PerfilesTrabajo.pas',
  MiGuguel.Nucleo.Perfil in 'src\Nucleo\MiGuguel.Nucleo.Perfil.pas',
  MiGuguel.Nucleo.GuguAvisos in 'src\Nucleo\MiGuguel.Nucleo.GuguAvisos.pas',
{$IFNDEF SIN_REVISION}
  MiGuguel.Web.Controladores.Decisiones in 'src\Web\MiGuguel.Web.Controladores.Decisiones.pas',
  MiGuguel.Web.Controladores.Mapa in 'src\Web\MiGuguel.Web.Controladores.Mapa.pas',
{$ENDIF}
  MiGuguel.Web.Controladores.Progreso in 'src\Web\MiGuguel.Web.Controladores.Progreso.pas',
  MiGuguel.Nucleo.Gugu in 'src\Nucleo\MiGuguel.Nucleo.Gugu.pas',
  MiGuguel.Nucleo.GuguCliente in 'src\Nucleo\MiGuguel.Nucleo.GuguCliente.pas',
  MiGuguel.Datos.Ramas in 'src\Datos\MiGuguel.Datos.Ramas.pas',
  MiGuguel.Web.Controladores.Ramas in 'src\Web\MiGuguel.Web.Controladores.Ramas.pas',
  MiGuguel.Datos.MapaBD in 'src\Datos\MiGuguel.Datos.MapaBD.pas',
  MiGuguel.Datos.Tablas in 'src\Datos\MiGuguel.Datos.Tablas.pas',
  MiGuguel.Datos.Vaciado in 'src\Datos\MiGuguel.Datos.Vaciado.pas',
  MiGuguel.Web.Controladores.Publicar in 'src\Web\MiGuguel.Web.Controladores.Publicar.pas',
  MiGuguel.Web.Controladores.Csv in 'src\Web\MiGuguel.Web.Controladores.Csv.pas',
  MiGuguel.Web.Controladores.Esquema in 'src\Web\MiGuguel.Web.Controladores.Esquema.pas',
  MiGuguel.Web.Controladores.AnalisisTrabajo in 'src\Web\MiGuguel.Web.Controladores.AnalisisTrabajo.pas',
  MiGuguel.Web.Controladores.Diff in 'src\Web\MiGuguel.Web.Controladores.Diff.pas',
  MiGuguel.Web.Controladores.InformePdf in 'src\Web\MiGuguel.Web.Controladores.InformePdf.pas',
  MiGuguel.Web.Controladores.Paneles in 'src\Web\MiGuguel.Web.Controladores.Paneles.pas',
  MiGuguel.Web.Controladores.HerramientaWeb in 'src\Web\MiGuguel.Web.Controladores.HerramientaWeb.pas',
  MiGuguel.Web.Controladores.Tablas in 'src\Web\MiGuguel.Web.Controladores.Tablas.pas',
  MiGuguel.Web.Controladores.Bases in 'src\Web\MiGuguel.Web.Controladores.Bases.pas',
  MiGuguel.Web.Controladores.Proyecto in 'src\Web\MiGuguel.Web.Controladores.Proyecto.pas',
  MiGuguel.Web.Controladores.Comprobaciones in 'src\Web\MiGuguel.Web.Controladores.Comprobaciones.pas',
  MiGuguel.Busqueda.Proyecto in 'src\Busqueda\MiGuguel.Busqueda.Proyecto.pas',
  MiGuguel.Datos.Fotos in 'src\Datos\MiGuguel.Datos.Fotos.pas',
  MiGuguel.Adaptadores.Interfaz in 'src\Adaptadores\MiGuguel.Adaptadores.Interfaz.pas',
  MiGuguel.Adaptadores.Xml in 'src\Adaptadores\MiGuguel.Adaptadores.Xml.pas',
  MiGuguel.Adaptadores.Zip in 'src\Adaptadores\MiGuguel.Adaptadores.Zip.pas',
  MiGuguel.Adaptadores.Formatos in 'src\Adaptadores\MiGuguel.Adaptadores.Formatos.pas',
  MiGuguel.Adaptadores.Sqlite in 'src\Adaptadores\MiGuguel.Adaptadores.Sqlite.pas',
  MiGuguel.Adaptadores.Registro in 'src\Adaptadores\MiGuguel.Adaptadores.Registro.pas',
  MiGuguel.Busqueda.Calibracion in 'src\Busqueda\MiGuguel.Busqueda.Calibracion.pas',
  MiGuguel.Busqueda.Ejemplo in 'src\Busqueda\MiGuguel.Busqueda.Ejemplo.pas',
  MiGuguel.Datos.Notas in 'src\Datos\MiGuguel.Datos.Notas.pas',
  MiGuguel.Busqueda.Informes in 'src\Busqueda\MiGuguel.Busqueda.Informes.pas',
  MiGuguel.Nucleo.Editor in 'src\Nucleo\MiGuguel.Nucleo.Editor.pas',
  MiGuguel.Nucleo.ColaIde in 'src\Nucleo\MiGuguel.Nucleo.ColaIde.pas',
  MiGuguel.Busqueda.Pendientes in 'src\Busqueda\MiGuguel.Busqueda.Pendientes.pas',
  MiGuguel.Semantica.Conversaciones in 'src\Semantica\MiGuguel.Semantica.Conversaciones.pas',
  MiGuguel.Semantica.Saneador in 'src\Semantica\MiGuguel.Semantica.Saneador.pas',
  MiGuguel.Semantica.Resumenes in 'src\Semantica\MiGuguel.Semantica.Resumenes.pas',
  MiGuguel.Semantica.HallazgosIA in 'src\Semantica\MiGuguel.Semantica.HallazgosIA.pas',
  MiGuguel.Nucleo.TipologiaHallazgos in 'src\Nucleo\MiGuguel.Nucleo.TipologiaHallazgos.pas',
  MiGuguel.Semantica.Decision in 'src\Semantica\MiGuguel.Semantica.Decision.pas',
  MiGuguel.Semantica.ClasificadorHallazgos in 'src\Semantica\MiGuguel.Semantica.ClasificadorHallazgos.pas',
  MiGuguel.Datos.Pureza in 'src\Datos\MiGuguel.Datos.Pureza.pas',
  MiGuguel.Semantica.PurezaRutinas in 'src\Semantica\MiGuguel.Semantica.PurezaRutinas.pas',
  MiGuguel.Busqueda.UsesSinUsar in 'src\Busqueda\MiGuguel.Busqueda.UsesSinUsar.pas',
  MiGuguel.Semantica.EvaluadorModelos in 'src\Semantica\MiGuguel.Semantica.EvaluadorModelos.pas',
  MiGuguel.Semantica.Ultraresumen in 'src\Semantica\MiGuguel.Semantica.Ultraresumen.pas',
  MiGuguel.Semantica.CarpetasVectores in 'src\Semantica\MiGuguel.Semantica.CarpetasVectores.pas',
  MiGuguel.Semantica.Entidades in 'src\Semantica\MiGuguel.Semantica.Entidades.pas',
  MiGuguel.Busqueda.Grafo in 'src\Busqueda\MiGuguel.Busqueda.Grafo.pas',
  MiGuguel.Busqueda.GrafoExportacion in 'src\Busqueda\MiGuguel.Busqueda.GrafoExportacion.pas',
{$IFNDEF SIN_REVISION}
  MiGuguel.Busqueda.CoCambios in 'src\Busqueda\MiGuguel.Busqueda.CoCambios.pas',
{$ENDIF}
  MiGuguel.Busqueda.Federada in 'src\Busqueda\MiGuguel.Busqueda.Federada.pas',
  MiGuguel.Busqueda.Ruta in 'src\Busqueda\MiGuguel.Busqueda.Ruta.pas',
  MiGuguel.Busqueda.Boletin in 'src\Busqueda\MiGuguel.Busqueda.Boletin.pas',
  MiGuguel.Busqueda.Riesgo in 'src\Busqueda\MiGuguel.Busqueda.Riesgo.pas',
  MiGuguel.Busqueda.BorradorRevision in 'src\Busqueda\MiGuguel.Busqueda.BorradorRevision.pas',
{$IFNDEF SIN_REVISION}
  MiGuguel.Busqueda.Glosario in 'src\Busqueda\MiGuguel.Busqueda.Glosario.pas',
{$ENDIF}
  MiGuguel.Busqueda.Informe in 'src\Busqueda\MiGuguel.Busqueda.Informe.pas',
  MiGuguel.Busqueda.Intencion in 'src\Busqueda\MiGuguel.Busqueda.Intencion.pas',
  MiGuguel.Busqueda.Comparar in 'src\Busqueda\MiGuguel.Busqueda.Comparar.pas',
{$IFNDEF SIN_REVISION}
  MiGuguel.Busqueda.Conocimiento in 'src\Busqueda\MiGuguel.Busqueda.Conocimiento.pas',
{$ENDIF}
{$IFNDEF SIN_REVISION}
  MiGuguel.Busqueda.Capsula in 'src\Busqueda\MiGuguel.Busqueda.Capsula.pas',
{$ENDIF}
  MiGuguel.Busqueda.Aridad in 'src\Busqueda\MiGuguel.Busqueda.Aridad.pas',
  MiGuguel.Busqueda.AuditarSesion in 'src\Busqueda\MiGuguel.Busqueda.AuditarSesion.pas',
  MiGuguel.Busqueda.HallazgosEstaticos in 'src\Busqueda\MiGuguel.Busqueda.HallazgosEstaticos.pas',
  MiGuguel.Busqueda.Sarif in 'src\Busqueda\MiGuguel.Busqueda.Sarif.pas',
  MiGuguel.Busqueda.Auditor in 'src\Busqueda\MiGuguel.Busqueda.Auditor.pas',
  MiGuguel.Busqueda.TablasSql in 'src\Busqueda\MiGuguel.Busqueda.TablasSql.pas',
  MiGuguel.Busqueda.Calidad in 'src\Busqueda\MiGuguel.Busqueda.Calidad.pas',
  MiGuguel.Busqueda.UnidadesRepetidas in 'src\Busqueda\MiGuguel.Busqueda.UnidadesRepetidas.pas',
  MiGuguel.Busqueda.PruebasDe in 'src\Busqueda\MiGuguel.Busqueda.PruebasDe.pas',
  MiGuguel.Nucleo.EstadoDeCambios in 'src\Nucleo\MiGuguel.Nucleo.EstadoDeCambios.pas',
  MiGuguel.Nucleo.CopiaAislada in 'src\Nucleo\MiGuguel.Nucleo.CopiaAislada.pas',
  MiGuguel.Busqueda.ImpactoCambios in 'src\Busqueda\MiGuguel.Busqueda.ImpactoCambios.pas',
  MiGuguel.Busqueda.PlanArchivado in 'src\Busqueda\MiGuguel.Busqueda.PlanArchivado.pas',
  MiGuguel.Busqueda.Bom in 'src\Busqueda\MiGuguel.Busqueda.Bom.pas',
  MiGuguel.Busqueda.CodificacionDe in 'src\Busqueda\MiGuguel.Busqueda.CodificacionDe.pas',
  MiGuguel.Busqueda.PerfilesAfectados in 'src\Busqueda\MiGuguel.Busqueda.PerfilesAfectados.pas',
  MiGuguel.Busqueda.ContextoSesion in 'src\Busqueda\MiGuguel.Busqueda.ContextoSesion.pas',
  MiGuguel.Busqueda.Afirmaciones in 'src\Busqueda\MiGuguel.Busqueda.Afirmaciones.pas',
  MiGuguel.Busqueda.DondeVaEsto in 'src\Busqueda\MiGuguel.Busqueda.DondeVaEsto.pas',
  MiGuguel.Busqueda.DiffSemantico in 'src\Busqueda\MiGuguel.Busqueda.DiffSemantico.pas',
  MiGuguel.Busqueda.CoberturaDeCambio in 'src\Busqueda\MiGuguel.Busqueda.CoberturaDeCambio.pas',
  MiGuguel.Busqueda.BancoBusqueda in 'src\Busqueda\MiGuguel.Busqueda.BancoBusqueda.pas',
  MiGuguel.Busqueda.DecisionesAbiertas in 'src\Busqueda\MiGuguel.Busqueda.DecisionesAbiertas.pas',
  MiGuguel.Busqueda.PorQueLento in 'src\Busqueda\MiGuguel.Busqueda.PorQueLento.pas',
  MiGuguel.Busqueda.ReproducirLlamada in 'src\Busqueda\MiGuguel.Busqueda.ReproducirLlamada.pas',
  MiGuguel.Busqueda.PlanDeCambio in 'src\Busqueda\MiGuguel.Busqueda.PlanDeCambio.pas',
  MiGuguel.Busqueda.Refactor in 'src\Busqueda\MiGuguel.Busqueda.Refactor.pas',
  MiGuguel.Semantica.AsistenteLocal in 'src\Semantica\MiGuguel.Semantica.AsistenteLocal.pas',
  MiGuguel.Datos.Resumenes in 'src\Datos\MiGuguel.Datos.Resumenes.pas',
  MiGuguel.Datos.Archivos in 'src\Datos\MiGuguel.Datos.Archivos.pas',
  MiGuguel.Datos.Filas in 'src\Datos\MiGuguel.Datos.Filas.pas',
  MiGuguel.Busqueda.DatosRiesgo in 'src\Busqueda\MiGuguel.Busqueda.DatosRiesgo.pas',
  MiGuguel.Busqueda.DatosParcelas in 'src\Busqueda\MiGuguel.Busqueda.DatosParcelas.pas',
  MiGuguel.Busqueda.CarpetasCubiertas in 'src\Busqueda\MiGuguel.Busqueda.CarpetasCubiertas.pas',
  MiGuguel.Busqueda.DatosLectura in 'src\Busqueda\MiGuguel.Busqueda.DatosLectura.pas',
  MiGuguel.Datos.Suscripciones in 'src\Datos\MiGuguel.Datos.Suscripciones.pas',
  MiGuguel.Nucleo.Entorno in 'src\Nucleo\MiGuguel.Nucleo.Entorno.pas',
  MiGuguel.Nucleo.Avance in 'src\Nucleo\MiGuguel.Nucleo.Avance.pas',
  MiGuguel.Semantica.Proveedores in 'src\Semantica\MiGuguel.Semantica.Proveedores.pas',
  MiGuguel.Nucleo.ProyectosDelphi in 'src\Nucleo\MiGuguel.Nucleo.ProyectosDelphi.pas',
  {$IFNDEF SIN_PASTREE}
  MiGuguel.Nucleo.Pastree in 'src\Nucleo\MiGuguel.Nucleo.Pastree.pas',
  MiGuguel.Nucleo.PastreeVivo in 'src\Nucleo\MiGuguel.Nucleo.PastreeVivo.pas',
  MiGuguel.Web.Mcp.Pastree in 'src\Web\MiGuguel.Web.Mcp.Pastree.pas',
  MiGuguel.Web.Controladores.Pastree in 'src\Web\MiGuguel.Web.Controladores.Pastree.pas',
  MiGuguel.Web.Rutas.Pastree in 'src\Web\MiGuguel.Web.Rutas.Pastree.pas',
{$ENDIF}
  {$IFNDEF SIN_ATLAS}
  MiGuguel.Nucleo.Atlas in 'src\Nucleo\MiGuguel.Nucleo.Atlas.pas',
  MiGuguel.Web.Mcp.Atlas in 'src\Web\MiGuguel.Web.Mcp.Atlas.pas',
  MiGuguel.Web.Controladores.Atlas in 'src\Web\MiGuguel.Web.Controladores.Atlas.pas',
  MiGuguel.Web.Rutas.Atlas in 'src\Web\MiGuguel.Web.Rutas.Atlas.pas',
{$ENDIF}
  MiGuguel.Busqueda.FalsosPositivos in 'src\Busqueda\MiGuguel.Busqueda.FalsosPositivos.pas',
  MiGuguel.Busqueda.Estructura in 'src\Busqueda\MiGuguel.Busqueda.Estructura.pas',
  MiGuguel.Semantica.Prompts in 'src\Semantica\MiGuguel.Semantica.Prompts.pas',
  MiGuguel.Semantica.Consultas in 'src\Semantica\MiGuguel.Semantica.Consultas.pas',
  MiGuguel.Semantica.ConsultasGrafo in 'src\Semantica\MiGuguel.Semantica.ConsultasGrafo.pas',
  MiGuguel.Semantica.MakerAi in 'src\Semantica\MiGuguel.Semantica.MakerAi.pas',
  MiGuguel.Web.Controladores.Procesos in 'src\Web\MiGuguel.Web.Controladores.Procesos.pas',
  MiGuguel.Web.Controladores.Prompts in 'src\Web\MiGuguel.Web.Controladores.Prompts.pas',
  MiGuguel.Web.Controladores.A2A in 'src\Web\MiGuguel.Web.Controladores.A2A.pas',
  MiGuguel.Web.A2A in 'src\Web\MiGuguel.Web.A2A.pas',
  MiGuguel.Busqueda.Estilo in 'src\Busqueda\MiGuguel.Busqueda.Estilo.pas',
  MiGuguel.Busqueda.Etiquetas in 'src\Busqueda\MiGuguel.Busqueda.Etiquetas.pas',
  MiGuguel.Busqueda.Prediccion in 'src\Busqueda\MiGuguel.Busqueda.Prediccion.pas',
{$IFNDEF SIN_REVISION}
  MiGuguel.Busqueda.Carnet in 'src\Busqueda\MiGuguel.Busqueda.Carnet.pas',
{$ENDIF}
  MiGuguel.Busqueda.Pantallas in 'src\Busqueda\MiGuguel.Busqueda.Pantallas.pas',
{$IFNDEF SIN_REVISION}
  MiGuguel.Busqueda.Cuaderno in 'src\Busqueda\MiGuguel.Busqueda.Cuaderno.pas',
{$ENDIF}
  MiGuguel.Busqueda.Diagnostico in 'src\Busqueda\MiGuguel.Busqueda.Diagnostico.pas',
  MiGuguel.Busqueda.Firmas in 'src\Busqueda\MiGuguel.Busqueda.Firmas.pas',
  MiGuguel.Busqueda.Dificil in 'src\Busqueda\MiGuguel.Busqueda.Dificil.pas',
  MiGuguel.Busqueda.Confianza in 'src\Busqueda\MiGuguel.Busqueda.Confianza.pas',
  MiGuguel.Busqueda.Lectura in 'src\Busqueda\MiGuguel.Busqueda.Lectura.pas',
  MiGuguel.Datos.Red in 'src\Datos\MiGuguel.Datos.Red.pas',
  MiGuguel.Datos.Errores in 'src\Datos\MiGuguel.Datos.Errores.pas',
  MiGuguel.Datos.TareasPerfil in 'src\Datos\MiGuguel.Datos.TareasPerfil.pas',
  MiGuguel.Datos.Bloqueos in 'src\Datos\MiGuguel.Datos.Bloqueos.pas',
  MiGuguel.Datos.CentinelaSql in 'src\Datos\MiGuguel.Datos.CentinelaSql.pas',
  MiGuguel.Datos.Mantenimiento in 'src\Datos\MiGuguel.Datos.Mantenimiento.pas',
{$IFNDEF SIN_REVISION}
  MiGuguel.Busqueda.Recorrido in 'src\Busqueda\MiGuguel.Busqueda.Recorrido.pas',
{$ENDIF}
  MiGuguel.Busqueda.Revision in 'src\Busqueda\MiGuguel.Busqueda.Revision.pas',
  MiGuguel.Busqueda.Secuencia in 'src\Busqueda\MiGuguel.Busqueda.Secuencia.pas',
{$IFNDEF SIN_REVISION}
  MiGuguel.Busqueda.Mapa in 'src\Busqueda\MiGuguel.Busqueda.Mapa.pas',
{$ENDIF}
  MiGuguel.Busqueda.TiposArchivo in 'src\Busqueda\MiGuguel.Busqueda.TiposArchivo.pas',
  MiGuguel.Busqueda.Entidades in 'src\Busqueda\MiGuguel.Busqueda.Entidades.pas',
{$IFNDEF SIN_IA}
  MiGuguel.Web.Controladores.Entidades in 'src\Web\MiGuguel.Web.Controladores.Entidades.pas',
{$ENDIF}
  MiGuguel.Parsers.Interfaz in 'src\Parsers\MiGuguel.Parsers.Interfaz.pas',
  MiGuguel.Parsers.Pascal.Lexer in 'src\Parsers\MiGuguel.Parsers.Pascal.Lexer.pas',
  MiGuguel.Parsers.Formulario in 'src\Parsers\MiGuguel.Parsers.Formulario.pas',
  MiGuguel.Parsers.Proyecto in 'src\Parsers\MiGuguel.Parsers.Proyecto.pas',
  MiGuguel.Parsers.Pascal in 'src\Parsers\MiGuguel.Parsers.Pascal.pas',
  MiGuguel.Parsers.Pascal.Tipos in 'src\Parsers\MiGuguel.Parsers.Pascal.Tipos.pas',
  MiGuguel.Parsers.Texto in 'src\Parsers\MiGuguel.Parsers.Texto.pas',
  MiGuguel.Parsers.Lexico in 'src\Parsers\MiGuguel.Parsers.Lexico.pas',
  MiGuguel.Parsers.Python in 'src\Parsers\MiGuguel.Parsers.Python.pas',
  MiGuguel.Parsers.ActionScript in 'src\Parsers\MiGuguel.Parsers.ActionScript.pas',
  MiGuguel.Parsers.Mxml in 'src\Parsers\MiGuguel.Parsers.Mxml.pas',
  MiGuguel.Parsers.JavaScript in 'src\Parsers\MiGuguel.Parsers.JavaScript.pas',
  MiGuguel.Parsers.CSharp in 'src\Parsers\MiGuguel.Parsers.CSharp.pas',
  MiGuguel.Parsers.Registro in 'src\Parsers\MiGuguel.Parsers.Registro.pas',
  MiGuguel.Busqueda.FiltrosExtra in 'src\Busqueda\MiGuguel.Busqueda.FiltrosExtra.pas',
  MiGuguel.Busqueda.Consulta in 'src\Busqueda\MiGuguel.Busqueda.Consulta.pas',
  MiGuguel.Busqueda.Buscador in 'src\Busqueda\MiGuguel.Busqueda.Buscador.pas',
  MiGuguel.Busqueda.Fusion in 'src\Busqueda\MiGuguel.Busqueda.Fusion.pas',
  MiGuguel.Busqueda.Orden in 'src\Busqueda\MiGuguel.Busqueda.Orden.pas',
  MiGuguel.Busqueda.Exportacion in 'src\Busqueda\MiGuguel.Busqueda.Exportacion.pas',
  MiGuguel.Busqueda.Sugerencias in 'src\Busqueda\MiGuguel.Busqueda.Sugerencias.pas',
  MiGuguel.Busqueda.Arbol in 'src\Busqueda\MiGuguel.Busqueda.Arbol.pas',
  MiGuguel.Busqueda.Sugerir in 'src\Busqueda\MiGuguel.Busqueda.Sugerir.pas',
  MiGuguel.Web.Parametros in 'src\Web\MiGuguel.Web.Parametros.pas',
  MiGuguel.Web.Controladores.Buscar in 'src\Web\MiGuguel.Web.Controladores.Buscar.pas',
  MiGuguel.Web.Plantillas in 'src\Web\MiGuguel.Web.Plantillas.pas',
  MiGuguel.Web.Rutas in 'src\Web\MiGuguel.Web.Rutas.pas',
{$IFNDEF SIN_REVISION}
  MiGuguel.Web.Rutas.Revision in 'src\Web\MiGuguel.Web.Rutas.Revision.pas',
  MiGuguel.Web.Controladores.Revision in 'src\Web\MiGuguel.Web.Controladores.Revision.pas',
{$ENDIF}
{$IFNDEF SIN_CALIDAD}
  MiGuguel.Web.Rutas.Calidad in 'src\Web\MiGuguel.Web.Rutas.Calidad.pas',
{$ENDIF}
{$IFNDEF SIN_DOCUMENTACION}
  MiGuguel.Web.Rutas.Documentacion in 'src\Web\MiGuguel.Web.Rutas.Documentacion.pas',
{$ENDIF}
{$IFNDEF SIN_IA}
  MiGuguel.Web.Rutas.Ia in 'src\Web\MiGuguel.Web.Rutas.Ia.pas',
{$ENDIF}
{$IFNDEF SIN_EQUIPO}
  MiGuguel.Web.Rutas.Equipo in 'src\Web\MiGuguel.Web.Rutas.Equipo.pas',
{$ENDIF}
  MiGuguel.Web.Controladores.Inicio in 'src\Web\MiGuguel.Web.Controladores.Inicio.pas',
  MiGuguel.Web.Controladores.Mcp in 'src\Web\MiGuguel.Web.Controladores.Mcp.pas',
  MiGuguel.Web.Mcp in 'src\Web\MiGuguel.Web.Mcp.pas',
  MiGuguel.Web.Mcp.Basico in 'src\Web\MiGuguel.Web.Mcp.Basico.pas',
  MiGuguel.Web.Mcp.Catalogo in 'src\Web\MiGuguel.Web.Mcp.Catalogo.pas',
  MiGuguel.Web.Mcp.Flujo in 'src\Web\MiGuguel.Web.Mcp.Flujo.pas',
  MiGuguel.Web.Mcp.Comun in 'src\Web\MiGuguel.Web.Mcp.Comun.pas',
{$IFNDEF SIN_REVISION}
  MiGuguel.Web.Mcp.Revision in 'src\Web\MiGuguel.Web.Mcp.Revision.pas',
{$ENDIF}
{$IFNDEF SIN_CALIDAD}
  MiGuguel.Web.Mcp.Calidad in 'src\Web\MiGuguel.Web.Mcp.Calidad.pas',
  MiGuguel.Web.Mcp.Utilidades in 'src\Web\MiGuguel.Web.Mcp.Utilidades.pas',
{$ENDIF}
{$IFNDEF SIN_DOCUMENTACION}
  MiGuguel.Web.Mcp.Documentacion in 'src\Web\MiGuguel.Web.Mcp.Documentacion.pas',
  MiGuguel.Web.Mcp.Trazado in 'src\Web\MiGuguel.Web.Mcp.Trazado.pas',
{$ENDIF}
{$IFNDEF SIN_IA}
  MiGuguel.Web.Mcp.Ia in 'src\Web\MiGuguel.Web.Mcp.Ia.pas',
{$ENDIF}
{$IFNDEF SIN_COORDINACION}
  MiGuguel.Web.Mcp.Coordinacion in 'src\Web\MiGuguel.Web.Mcp.Coordinacion.pas',
{$ENDIF}
{$IFNDEF SIN_GUGULLM}
  MiGuguel.Web.Mcp.GuguLlm in 'src\Web\MiGuguel.Web.Mcp.GuguLlm.pas',
  MiGuguel.Datos.GuguLlmEntrega in 'src\Datos\MiGuguel.Datos.GuguLlmEntrega.pas',
  MiGuguel.Datos.GuguCapturados in 'src\Datos\MiGuguel.Datos.GuguCapturados.pas',
  MiGuguel.Web.Controladores.GuguLlm in 'src\Web\MiGuguel.Web.Controladores.GuguLlm.pas',
  MiGuguel.Web.Controladores.Dialogos in 'src\Web\MiGuguel.Web.Controladores.Dialogos.pas',
  MiGuguel.Web.Rutas.GuguLlm in 'src\Web\MiGuguel.Web.Rutas.GuguLlm.pas',
{$ENDIF}
{$IFNDEF SIN_EQUIPO}
  MiGuguel.Web.Mcp.Equipo in 'src\Web\MiGuguel.Web.Mcp.Equipo.pas',
{$ENDIF}
{$IFNDEF SIN_API}
  MiGuguel.Web.Api in 'src\Web\MiGuguel.Web.Api.pas',
  MiGuguel.Web.Controladores.Api in 'src\Web\MiGuguel.Web.Controladores.Api.pas',
{$ENDIF}
  MiGuguel.Web.Controladores.Dependencias in 'src\Web\MiGuguel.Web.Controladores.Dependencias.pas',
  MiGuguel.Web.GrafoDependencias in 'src\Web\MiGuguel.Web.GrafoDependencias.pas',
  MiGuguel.Web.Controladores.Duplicados in 'src\Web\MiGuguel.Web.Controladores.Duplicados.pas',
  MiGuguel.Web.Controladores.Gemelas in 'src\Web\MiGuguel.Web.Controladores.Gemelas.pas',
  MiGuguel.Web.Controladores.Hallazgos in 'src\Web\MiGuguel.Web.Controladores.Hallazgos.pas',
  MiGuguel.Web.Controladores.Evaluar in 'src\Web\MiGuguel.Web.Controladores.Evaluar.pas',
  MiGuguel.Web.Controladores.UsoMcp in 'src\Web\MiGuguel.Web.Controladores.UsoMcp.pas',
  MiGuguel.Web.Controladores.Reglas in 'src\Web\MiGuguel.Web.Controladores.Reglas.pas',
  MiGuguel.Web.Controladores.Capas in 'src\Web\MiGuguel.Web.Controladores.Capas.pas',
  MiGuguel.Web.Controladores.ArbolClases in 'src\Web\MiGuguel.Web.Controladores.ArbolClases.pas',
  MiGuguel.Web.Controladores.Relaciones in 'src\Web\MiGuguel.Web.Controladores.Relaciones.pas',
  MiGuguel.Web.Controladores.Semantica in 'src\Web\MiGuguel.Web.Controladores.Semantica.pas',
  MiGuguel.Web.Controladores.Repetidos in 'src\Web\MiGuguel.Web.Controladores.Repetidos.pas',
  MiGuguel.Web.Controladores.UsosCompilador in 'src\Web\MiGuguel.Web.Controladores.UsosCompilador.pas',
  MiGuguel.Web.Controladores.Enlaces in 'src\Web\MiGuguel.Web.Controladores.Enlaces.pas',
  MiGuguel.Web.Controladores.Llamadas in 'src\Web\MiGuguel.Web.Controladores.Llamadas.pas',
{$IFNDEF SIN_CALIDAD}
  MiGuguel.Web.Controladores.Parcelas in 'src\Web\MiGuguel.Web.Controladores.Parcelas.pas',
  MiGuguel.Web.Controladores.Asistentes in 'src\Web\MiGuguel.Web.Controladores.Asistentes.pas',
  MiGuguel.Web.Controladores.Ultraresumen in 'src\Web\MiGuguel.Web.Controladores.Ultraresumen.pas',
{$ENDIF}
  MiGuguel.Web.Controladores.Errores in 'src\Web\MiGuguel.Web.Controladores.Errores.pas',
  MiGuguel.Web.Controladores.Perfil in 'src\Web\MiGuguel.Web.Controladores.Perfil.pas',
  MiGuguel.Web.Controladores.Log in 'src\Web\MiGuguel.Web.Controladores.Log.pas',
  MiGuguel.Web.Controladores.Repos in 'src\Web\MiGuguel.Web.Controladores.Repos.pas',
  MiGuguel.Web.Controladores.ProyectosWeb in 'src\Web\MiGuguel.Web.Controladores.ProyectosWeb.pas',
  MiGuguel.Busqueda.Repos in 'src\Busqueda\MiGuguel.Busqueda.Repos.pas',
  MiGuguel.Nucleo.Git in 'src\Nucleo\MiGuguel.Nucleo.Git.pas',
  MiGuguel.Nucleo.ProcesoExterno in 'src\Nucleo\MiGuguel.Nucleo.ProcesoExterno.pas',
  MiGuguel.Nucleo.ProyectosWeb in 'src\Nucleo\MiGuguel.Nucleo.ProyectosWeb.pas',
  MiGuguel.Web.Controladores.Lectura in 'src\Web\MiGuguel.Web.Controladores.Lectura.pas',
  MiGuguel.Web.Controladores.RiesgoRevision in 'src\Web\MiGuguel.Web.Controladores.RiesgoRevision.pas',
  MiGuguel.Web.Controladores.Pendientes in 'src\Web\MiGuguel.Web.Controladores.Pendientes.pas',
  MiGuguel.Web.Controladores.Sugerir in 'src\Web\MiGuguel.Web.Controladores.Sugerir.pas',
{$IFNDEF SIN_IA}
  MiGuguel.Web.Controladores.Calibracion in 'src\Web\MiGuguel.Web.Controladores.Calibracion.pas',
{$ENDIF}
  MiGuguel.Web.Controladores.Notas in 'src\Web\MiGuguel.Web.Controladores.Notas.pas',
  MiGuguel.Web.Controladores.Informes in 'src\Web\MiGuguel.Web.Controladores.Informes.pas',
  MiGuguel.Web.Controladores.Ayuda in 'src\Web\MiGuguel.Web.Controladores.Ayuda.pas',
  MiGuguel.Web.Seguridad in 'src\Web\MiGuguel.Web.Seguridad.pas',
  MiGuguel.Web.CacheEstaticos in 'src\Web\MiGuguel.Web.CacheEstaticos.pas',
  MiGuguel.Web.Controladores.Copias in 'src\Web\MiGuguel.Web.Controladores.Copias.pas',
  MiGuguel.Nucleo.Libro in 'src\Nucleo\MiGuguel.Nucleo.Libro.pas',
  MiGuguel.Nucleo.Chm in 'src\Nucleo\MiGuguel.Nucleo.Chm.pas',
  MiGuguel.Nucleo.AyudaDelphi in 'src\Nucleo\MiGuguel.Nucleo.AyudaDelphi.pas',
  MiGuguel.Busqueda.AyudaDelphi in 'src\Busqueda\MiGuguel.Busqueda.AyudaDelphi.pas',
  MiGuguel.Web.Controladores.AyudaDelphi in 'src\Web\MiGuguel.Web.Controladores.AyudaDelphi.pas',
  MiGuguel.Web.Controladores.Manual in 'src\Web\MiGuguel.Web.Controladores.Manual.pas',
  MiGuguel.Nucleo.CompararTextos in 'src\Nucleo\MiGuguel.Nucleo.CompararTextos.pas',
  MiGuguel.Datos.Recetas in 'src\Datos\MiGuguel.Datos.Recetas.pas',
  MiGuguel.Datos.InformesReceta in 'src\Datos\MiGuguel.Datos.InformesReceta.pas',
  MiGuguel.Web.Controladores.Recetas in 'src\Web\MiGuguel.Web.Controladores.Recetas.pas',
  MiGuguel.Web.Controladores.AsistenteConfig in 'src\Web\MiGuguel.Web.Controladores.AsistenteConfig.pas',
  MiGuguel.Web.Controladores.Estado in 'src\Web\MiGuguel.Web.Controladores.Estado.pas',
  MiGuguel.Web.Controladores.Explorar in 'src\Web\MiGuguel.Web.Controladores.Explorar.pas',
{$IFNDEF SIN_CALIDAD}
  MiGuguel.Web.Controladores.Analisis in 'src\Web\MiGuguel.Web.Controladores.Analisis.pas',
{$ENDIF}
  MiGuguel.Busqueda.Analisis in 'src\Busqueda\MiGuguel.Busqueda.Analisis.pas',
  MiGuguel.Web.Markdown in 'src\Web\MiGuguel.Web.Markdown.pas',
  MiGuguel.Web.Controladores.Trabajos in 'src\Web\MiGuguel.Web.Controladores.Trabajos.pas',
  MiGuguel.Web.Controladores.Exportar in 'src\Web\MiGuguel.Web.Controladores.Exportar.pas',
  MiGuguel.Web.Controladores.Visor in 'src\Web\MiGuguel.Web.Controladores.Visor.pas',
  MiGuguel.Web.Controladores.Idioma in 'src\Web\MiGuguel.Web.Controladores.Idioma.pas',
  MiGuguel.Web.Controladores.Multimedia in 'src\Web\MiGuguel.Web.Controladores.Multimedia.pas',
  MiGuguel.Busqueda.Multimedia in 'src\Busqueda\MiGuguel.Busqueda.Multimedia.pas',
  MiGuguel.Web.ResaltadoPascal in 'src\Web\MiGuguel.Web.ResaltadoPascal.pas',
  MiGuguel.Web.Enrutador in 'src\Web\MiGuguel.Web.Enrutador.pas',
  MiGuguel.Web.WebModule in 'src\Web\MiGuguel.Web.WebModule.pas' {WebModuleMiGuguel: TWebModule},
  MiGuguel.Web.Servidor in 'src\Web\MiGuguel.Web.Servidor.pas';

var
  LServidor: TServidorWeb;
  LBandeja: TBandeja;
  LSalir: TEvent;
  LUrl: string;
  LMensaje: string;
  LInterrumpidos: Integer;
begin
{$IFDEF DEBUG}
  ReportMemoryLeaksOnShutdown := True;
{$ENDIF}
  SetConsoleOutputCP(CP_UTF8);
  try
    TAplicacion.Inicializar;
    // Antes de abrir el registro: su última escritura es la de la sesión anterior, por si no se cerró limpia.
    TRegistroVuelo.Despegar(TPath.Combine(TAplicacion.RutaBase, 'datos\en-marcha.txt'),
      TPath.Combine(TAplicacion.RutaBase, 'datos\miguguel.log'));
    TRegistro.Inicializar(TPath.Combine(TAplicacion.RutaBase, 'datos\miguguel.log'));
    TRegistro.Info(Format('MiGuguel iniciado, puerto %d', [TAplicacion.Configuracion.Puerto]));
    if TRegistroVuelo.CierreAnterior <> '' then
      TRegistro.Aviso(TRegistroVuelo.CierreAnterior);
    // La sesión anterior queda en perfil-anterior.json para compararla en /perfil; la actual se guarda cada 5 min.
    TPerfil.RotarSesion(TPath.Combine(TAplicacion.RutaBase, 'datos\perfil-sesion.json'),
      TPath.Combine(TAplicacion.RutaBase, 'datos\perfil-anterior.json'));
    TPerfil.IniciarGuardado(TPath.Combine(TAplicacion.RutaBase, 'datos\perfil-sesion.json'));
    TLimiteOllama.Inicializar(TAplicacion.Configuracion.OllamaSimultaneas);
    TPerfil.FijarPresupuesto(TAplicacion.Configuracion.PresupuestoFaseSegundos);
    TMotorIndexador.ProfundidadMaxima := TAplicacion.Configuracion.ProfundidadMaxima;
    TBloqueos.Activar(TAplicacion.Configuracion.Trazado);
    FijarAvisoTrabajoTerminado(
      procedure(AId: Integer)
      begin
        NotificarBandeja('MiGuguel: indexación finalizada', 'Trabajo ' + IntToStr(AId) + ' (puede haber terminado, cancelado o fallado)');
      end);
    TBloqueos.FijarAvisoEstancado(
      procedure(ATexto: string)
      begin
        NotificarBandeja('MiGuguel: cerrojo de la base', ATexto);
      end);
    // Caja negra: con una retención de más de un minuto, la pila del hilo que retiene va a datos\caja-negra\.
    TBloqueos.CarpetaCajaNegra := TPath.Combine(TAplicacion.RutaBase, 'datos\caja-negra');
    TBloqueos.IniciarVigilancia;
    TBases.ElegirActiva;
    TFabricaConexiones.ConfigurarLectura(TAplicacion.Configuracion.LectoresParalelos,
      TAplicacion.Configuracion.LecturaPlazoSeg);
    TFabricaConexiones.Inicializar(TAplicacion.Configuracion.RutaSQLite,
      TAplicacion.RutaBaseDatos);

    if not TFabricaConexiones.ComprobarFTS5ConTrigram(LMensaje) then
      raise EDatosError.Create(LMensaje + sLineBreak +
        'Coloque una sqlite3.dll con FTS5 y trigram (SQLite 3.34 o superior) junto al .exe ' +
        'o ajuste RutaSQLite en MiGuguel.ini. Vea README.md.');
    Writeln(LMensaje);

    TMigraciones.Aplicar(TFabricaConexiones.Conexion);

    // Lo que quedó activo al cerrar la aplicación anterior ya no tiene hilo: pasa a interrumpido.
    LInterrumpidos := TRepositorioTrabajos.RecuperarInterrumpidos(TFabricaConexiones.Conexion);
    if LInterrumpidos > 0 then
      Writeln(Format('Trabajos marcados como interrumpidos: %d', [LInterrumpidos]));

    // Lo mismo con las evaluaciones de modelos que se quedaron «en marcha»: sin hilo, pasan a interrumpidas.
    if TEvaluaciones.CerrarInterrumpidas > 0 then
      Writeln('Evaluaciones de modelos marcadas como interrumpidas.');

    TAplicacion.Gestor := TGestorTrabajos.Create(TAplicacion.Configuracion.MaxTrabajosSimultaneos);
    TComprobacionNocturna.Iniciar;
    TCopiaDiaria.Iniciar;
    // El índice de hallazgos estáticos se pone al día al terminar de indexar los archivos (sin IA, sin red). Va en su
    // propio hilo, no en el del trabajo: así no retrasa los embeddings y se puede parar desde /hallazgos. Hecho en el hilo
    // del trabajo, en un proyecto de miles de unidades retuvo el cerrojo de lectura y paró la web.
    TAplicacion.Gestor.DespuesDeIndexar :=
      procedure(ATrabajoId: Integer)
      begin
        if TAplicacion.Configuracion.HallazgosAlIndexar then
          THallazgosEstaticosEnSegundoPlano.Encolar(ATrabajoId);
      end;
    if TAplicacion.Configuracion.SemanticaActiva then
    begin
      TAplicacion.Gestor.Proveedor := TAplicacion.Proveedor;
      Writeln(Format('Búsqueda semántica activa: %s en %s',
        [TAplicacion.Configuracion.OllamaModelo, TAplicacion.Configuracion.OllamaUrl]));
      if TAplicacion.Configuracion.ResumenesActivos then
      begin
        TAplicacion.Gestor.ProveedorChat := TAplicacion.ProveedorChat;
        Writeln(Format('Resúmenes de unidades activos con el modelo %s', [TAplicacion.Configuracion.OllamaModeloChat]));
      end;
      if TAplicacion.Configuracion.EntidadesActivas then
      begin
        TAplicacion.Gestor.ProveedorEntidades := TAplicacion.ProveedorChat;
        Writeln(Format('Entidades de documentos activas con el modelo %s', [TAplicacion.Configuracion.OllamaModeloChat]));
      end;
    end;

    // Carpetas vigiladas: al detectar cambios se reindexa el trabajo (solo se leen los archivos que cambiaron).
    TBases.CrearVigilancia;
    if TAplicacion.Vigilancia.Cantidad > 0 then
      Writeln(Format('Carpetas vigiladas: %d', [TAplicacion.Vigilancia.Cantidad]));

    LServidor := TServidorWeb.Create(TAplicacion.Configuracion.Puerto);
    try
      LServidor.Iniciar;
      LUrl := Format('http://127.0.0.1:%d', [LServidor.Puerto]);
      Writeln('MiGuguel escuchando en ' + LUrl);

      if TAplicacion.Configuracion.Bandeja then
      begin
        LSalir := TEvent.Create(nil, True, False, '');
        LBandeja := nil;
        try
          LBandeja := TBandeja.Create(LUrl, 'MiGuguel - ' + LUrl,
            TPath.Combine(TAplicacion.RutaEstaticos, 'logo.ico'),
            procedure
            begin
              LSalir.SetEvent;
            end);
          LBandeja.Iniciar;
          if LBandeja.Activa then
          begin
            Writeln('Icono en la bandeja del sistema: clic derecho y Salir para detener el servidor.');
            TBandeja.OcultarConsolaPropia;
            LSalir.WaitFor(INFINITE);
          end
          else
          begin
            Writeln('No se pudo crear el icono de la bandeja. Pulsa Intro para detener el servidor.');
            Readln;
          end;
        finally
          LBandeja.Free;
          LSalir.Free;
        end;
      end
      else
      begin
        Writeln('Pulsa Intro para detener el servidor.');
        Readln;
      end;
      LServidor.Detener;
    finally
      LServidor.Free;
    end;
  except
    on E: Exception do
    begin
      Writeln('Error: ' + E.Message);
      ExitCode := 1;
    end;
  end;
  // Libera el gestor (cancela y espera a los trabajos) antes que la configuración.
  TComprobacionNocturna.Detener;
  TCopiaDiaria.Detener;
  TProyectosTraidos.Detener;
  // Un análisis de hallazgos con modelo en curso usa el proveedor de chat: se para y se espera antes de liberarlo.
  THallazgosIA.Parar;
  THallazgosIA.Esperar(20000);
  // La clasificación por tipo usa el proveedor de decisión: igual.
  TClasificadorHallazgos.Parar;
  TClasificadorHallazgos.Esperar(20000);
  TClasificadorPureza.Parar;
  TClasificadorPureza.Esperar(20000);
  TEvaluadorModelos.Parar;
  TEvaluadorModelos.Esperar(20000);
  // El análisis estático lee y escribe la base: se para y se espera antes de cerrarla.
  THallazgosEstaticosEnSegundoPlano.Parar;
  THallazgosEstaticosEnSegundoPlano.Esperar(20000);
  TAplicacion.Finalizar;
  TPerfil.DetenerGuardado;
  TBloqueos.DetenerVigilancia;
  // Cierre limpio: sin marca, el próximo arranque no avisará.
  TRegistroVuelo.Aterrizar;
end.
