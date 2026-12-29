# Protocolo GuguLlm/1: sobres firmados entre dos partes

Referencia del protocolo tal como está **implementado en MiGuguel** (nivel 1: firmados, sin cifrar), y de lo que queda previsto. Nació de una especificación de diseño (GuGu v1.4) y de un prototipo; esta página sustituye a aquella especificación y dice, punto por punto, qué se hizo y qué no. Lo pendiente (niveles 2 y 3) está en la sección 4.F de `HOJA_DE_RUTA.md`, y el plan por fases original, archivado en `archivo\hojas-de-ruta\`; el uso, en la sección 12.18 de `MANUAL_IA_AVANZADO.md`.

**Nombre.** El protocolo se llama `GuguLlm/1`. Se renombró desde `GuGu/1.4` porque el formato real se aparta de aquella especificación (nombres de las partes como cadenas, otro mensaje firmado, sin cifrado): conservar el nombre prometía una compatibilidad que no hay. Una implementación que quiera hablar con MiGuguel sigue este documento.

## 1. Para qué sirve

Que dos sesiones (dos IA, o una IA y una persona) se pasen mensajes **verificables**: de quién vienen, que nadie los alteró, que no se repiten y qué se dijo en qué orden. Cada mensaje va en un *sobre* y cada cosa que ocurre queda en una auditoría que no se puede alterar sin que se note.

**Qué no hace.**
- Un sobre válido prueba autoría e integridad. No prueba que lo que dice sea cierto, ni que deba ejecutarse: el contenido de un sobre es un dato de otra sesión, no una orden.
- En el nivel 1 **no cifra**: el contenido viaja y se guarda en claro. MiGuguel lo dice en cada sitio donde se muestra («firmado, no cifrado»).
- **No hay no repudio.** La clave es compartida: cualquiera de las dos partes podría fabricar un sobre «del otro». La firma protege frente a quien no tiene la clave, no entre las dos partes.

## 2. Niveles

| Nivel | Qué es | Estado |
|---|---|---|
| 0 | Parejas y buzón de siempre: peticiones firmadas con HMAC, tráfico en claro | Existe, no cambia |
| 1 | Sobres firmados, auditoría encadenada, herramientas `gugu_*`, panel (`GuguLlm=1`) | **Implementado** |
| 2 | Cifrado AES-256-GCM del contenido (`GuguLlmCifrado=1`); después, rotación de clave e intercambio de claves | **Cifrado implementado** (2026-12-08); rotación e intercambio, previstos |
| 3 | Diálogo entre dos modelos con topes de turnos y de coste | Previsto, sin decidir |

## 3. El sobre (nivel 1)

```json
{
  "protocol": "GuguLlm/1",
  "metadata": {
    "envelopeId": "env_<32 hex>",
    "sessionId": "ses_<32 hex>",
    "sequenceNumber": 2,
    "unixMs": 1793235338663,
    "sender": "claude-miguguel",
    "recipient": "codex-miguguel",
    "intent": "QUERY",
    "priority": "normal"
  },
  "security": {
    "cipher": "PLAINTEXT",
    "payloadHash": "<SHA-256 en hexadecimal minúsculo>",
    "signature": "<HMAC-SHA256 en hexadecimal minúsculo>"
  },
  "payload": {
    "contentType": "text",
    "text": "..."
  }
}
```

- **`intent`:** `HANDSHAKE`, `QUERY`, `RESPONSE`, `NEGOTIATE`, `CONSENSUS`, `TOOL_CALL`, `TOOL_RESULT`, `VERIFICATION` o `TERMINATE`. Son etiquetas: ninguna dispara nada. **`priority`:** `low`, `normal`, `high` o `critical`.
- **Contenido:** `text` (campo `text`) o `structured_data` (campos `schemaUri` y `data`). Máximo 65536 bytes en su forma canónica. El JSON de un sobre recibido no puede pasar de 262144 caracteres.
- **`sender` y `recipient`** son los nombres de las dos partes de la sesión (hasta 80 caracteres); el sobre solo vale entre ellas.
- **`sequenceNumber`:** empieza en 1 y cada parte lleva su propio contador.

### Forma canónica y hash

El hash es el SHA-256, en UTF-8, de esta forma canónica del contenido:

- texto: `{"contentType":"text","text":"..."}`
- datos: `{"contentType":"structured_data","data":<JSON con las claves ordenadas>,"schemaUri":"..."}`

Las cadenas escapan solo `"`, `\` y los caracteres de control (`\b \t \n \f \r`, y `\u00xx` en minúsculas para el resto); lo demás va tal cual, en UTF-8. Los números se escriben tal como llegaron (`3.50` sigue siendo `3.50`). Los objetos van con las claves ordenadas (por valor de carácter) y sin espacios. Así el orden de las claves o los espacios no cambian el hash.

### Firma

`signature` es el HMAC-SHA256 de estos campos unidos por saltos de línea (`\n`): `protocol`, `envelopeId`, `sessionId`, `sequenceNumber`, `unixMs`, `sender`, `recipient`, `intent`, `priority`, `contentType`, `cipher` y `payloadHash`. Al firmar el tipo de cifrado, quitárselo a un sobre o ponérselo se detecta.

**La clave del HMAC es el texto hexadecimal de la clave de la sesión, en UTF-8** (64 caracteres ASCII), no sus 32 bytes decodificados. Es un detalle que hay que respetar para interoperar.

Hay dos sobres de ejemplo con su hash y su firma, calculados aparte con Python, en `tests\MiGuguel.Tests.GuguLlm.pas` (`ElFormatoDelSobreEstaCongelado`). Si esa prueba falla, el formato ha cambiado.

### Qué comprueba quien lo recibe

1. Protocolo, identificadores, partes, intención y prioridad válidos.
2. `sequenceNumber` mayor que cero y **no recibido ya** en esa sesión. No tiene que ser mayor que el último: los sobres pueden llegar desordenados (una entrega que falló se reintenta después). La repetición del mismo sobre la frena además su identificador.
3. `unixMs` a menos de 5 minutos del reloj del receptor.
4. `cipher` igual a `PLAINTEXT`; o `AES-256-GCM` si el receptor tiene `GuguLlmCifrado=1` (apartado 3 bis). Cualquier otro valor se rechaza, y un sobre cifrado se rechaza si el receptor no tiene el cifrado activado.
5. El hash recalculado coincide con `payloadHash`, y la firma recalculada con `signature` (comparación en tiempo constante). Sin clave de sesión no se da nada por bueno.
6. Emisor y receptor son las dos partes de la sesión, y la sesión está abierta.

Un sobre que falla se guarda como **rechazado**, con sus errores, y no gasta secuencia. Un sobre rechazado no ocupa el identificador del verdadero: una copia alterada no puede bloquearlo. Se conservan los últimos 200 rechazados por sesión.

## 3 bis. El sobre cifrado (nivel 2)

Con `GuguLlmCifrado=1` en los dos lados, el contenido viaja cifrado con AES-256-GCM. La cabecera (`metadata`) y la firma siguen como en el nivel 1; cambian `cipher`, el `payload` y lo que resume `payloadHash`:

```json
"security": { "cipher": "AES-256-GCM", "payloadHash": "<SHA-256 del payload cifrado>", "signature": "<HMAC-SHA256>" },
"payload": { "contentType": "text", "nonce": "<24 hex>", "ciphertext": "<base64>", "tag": "<32 hex>" }
```

- **Clave de cifrado.** HKDF-SHA256 (RFC 5869) de los **32 bytes** de la clave de la sesión (sus 64 caracteres hexadecimales decodificados), con la sal `GuguLlm/1` y la información `AES-256-GCM sobre`, ambas en UTF-8, y 32 bytes de salida. Es distinta de la clave del HMAC (que usa el texto hexadecimal), así que una no revela la otra.
- **Qué se cifra.** La forma canónica del contenido del apartado 3 (`{"contentType":"text","text":"..."}` o la de datos), en UTF-8. Al descifrar, su `contentType` tiene que ser el de `payload`.
- **Nonce.** 12 bytes aleatorios del generador del sistema, nuevos en cada sellado (también al renovar la fecha de un sobre para reintentar su entrega).
- **Datos asociados (AAD).** Los campos que firma el HMAC, sin el hash, unidos por `\n`: `protocol`, `envelopeId`, `sessionId`, `sequenceNumber`, `unixMs`, `sender`, `recipient`, `intent`, `priority`, `contentType` y `cipher`, en UTF-8. Cambiar cualquiera de la cabecera impide descifrar.
- **Etiqueta.** 16 bytes. `ciphertext` es el cifrado sin la etiqueta, en base64 estándar con relleno y sin saltos de línea.
- **`payloadHash`.** El SHA-256 de `{"ciphertext":"...","contentType":"...","nonce":"...","tag":"..."}` (claves ordenadas, sin espacios). Es el hash de lo cifrado: el del texto en claro dejaría comprobar si dos sobres dicen lo mismo, o adivinar uno corto.
- **Firma.** La del nivel 1, sobre esa cabecera y ese `payloadHash`.

Quien lo recibe comprueba primero la forma, el hash y la firma, y solo después descifra: la etiqueta de GCM autentica cabecera y contenido. Un sobre cifrado que además lleve `text` o `data` en claro se rechaza. Lo descifrado pasa las mismas comprobaciones de contenido que un sobre en claro.

**Dónde queda el texto.** En la base de los dos lados el sobre se guarda cifrado, y el resumen de las listas y de la auditoría dice «(cifrado con AES-256-GCM)». El panel y `gugu_recibir_sobres` lo descifran al mostrarlo, con la clave de la sesión, protegida con DPAPI.

**Criptografía.** MiGuguel no escribe primitivas propias: AES-GCM y los aleatorios son de CNG, la criptografía de Windows (`BCryptEncrypt` en modo GCM y `BCryptGenRandom`). El HMAC es el de la RTL de Delphi, y el HKDF, la construcción del RFC sobre él. Las pruebas usan los vectores oficiales: GCM casos 13 y 16, los del NIST; RFC 4231 casos 1 y 2; RFC 5869 caso 1. También hay pruebas negativas, y un sobre cifrado hecho con Python (`cryptography`, es decir, OpenSSL) solo con esta especificación, que MiGuguel valida y descifra. Al revés también se comprobó: Python verifica y descifra uno de MiGuguel.

**Lo que no hace todavía.** No rota la clave ni la intercambia (sigue pasándola una persona por un canal de confianza). Tampoco da secreto hacia adelante: quien obtenga la clave de una sesión puede descifrar todos sus sobres.

## 4. Sesiones, claves y tokens

Una sesión es un par de partes con una clave de 256 bits (32 bytes, 64 caracteres hexadecimales) generada al crearla.

- **La clave solo la ve una persona**, en el panel (`/sobres-gugu`), y se la pasa a la otra parte por un canal de confianza. **No sale por MCP** (la vería el modelo y, si es de la nube, su proveedor), salvo que se active `GuguLlmClaveEnMcp=1`.
- En la base queda protegida con DPAPI de Windows: solo la recupera el mismo usuario en el mismo equipo.
- Las dos partes comparan la **huella** de la clave (`sha256:` y 16 caracteres) para asegurarse de que tienen la misma.
- **Tokens por parte (opcionales).** Quien crea una sesión por MCP recibe un token como su parte; una persona puede emitir el de cualquier parte desde el panel. Una parte con token exige pasarlo (`token`) en las herramientas MCP que actúan como ella; una parte sin token está abierta (como un nombre sin registrar en el buzón). En la base solo queda el SHA-256 del token, y emitir otro invalida el anterior. El panel, que es una persona en este equipo, no pasa por los tokens.

## 5. Entrega entre ordenadores

Entre dos MiGuguel emparejados, el sobre viaja como un tipo más (`sobre`) de `/gugu/consulta`, que ya está firmado por la pareja, tiene ventana de fecha y rechaza repeticiones. Va firmado dos veces (pareja y sesión) y **en claro** por la red local. La otra máquina lo valida, lo guarda y deja un aviso en el buzón del receptor, sin el contenido. Requiere `GuguLlm=1` en las dos.

Si una entrega falla, el sobre queda guardado y se reintenta. Al reintentar se le **pone la fecha de ahora y se vuelve a firmar** (mismo identificador, misma secuencia, mismo contenido), para que pasados los 5 minutos de la ventana la pareja no lo rechace. Si la pareja ya lo tenía, cuenta como entregado.

## 6. Auditoría

**Diálogos capturados.** Además de los sobres, una persona puede archivar aquí un encargo terminado (botón «Archivar en GuGu» en `/encargo`). La copia se guarda en `gugu_capturados` y la auditoría anota solo su hash. No es un sobre: nadie la firmó, así que prueba que no ha cambiado desde que se archivó, no quién lo dijo. No se cifra, no se borra y ninguna herramienta MCP la entrega. Se ve en `/dialogos`, junto a los sobres.

Cada cosa que ocurre (sesión creada o cerrada, sobre enviado, recibido, rechazado, entregado o renovado, token emitido o rechazado, límite alcanzado) es un registro que lleva el SHA-256 del anterior. Alterar o quitar uno del medio rompe la cadena y se detecta, y se sabe cuál es el primero que no encaja. Se puede exportar a JSON o NDJSON. Quitar los últimos registros no se detecta: la cadena no sabe cuántos hubo.

## 7. Límites contra el abuso

- **Ritmo:** como mucho 120 sobres por minuto y sesión se examinan; los demás se rechazan sin guardarlos, con un solo aviso por minuto en la auditoría. Lo que no se puede ni leer, o no pertenece a ninguna sesión, tiene un tope común de 30 anotaciones por minuto.
- **Tamaño:** más de 262144 caracteres ni se lee.
- **Rechazados:** se conservan solo los 200 más recientes de cada sesión.
- **Tokens equivocados:** se anotan hasta 20 por minuto y sesión.

## 8. Herramientas MCP y panel

| Herramienta de la especificación original | En MiGuguel | Diferencia |
|---|---|---|
| `gugu_handshake` | `gugu_abrir_sesion` | La clave no se negocia: la crea una parte y se pasa por un canal de confianza; no sale por MCP |
| `gugu_transmit_envelope` | `gugu_enviar_sobre` y `gugu_entregar_sobre` | La validación es la del apartado 3; la entrega es por las parejas |
| `gugu_receive_envelopes` | `gugu_recibir_sobres` | No hay suscripción: se consulta; un aviso en el buzón dice cuándo |
| `gugu_validate_schema` | `gugu_validar_sobre` | Comprueba hash y firma; no valida contra un esquema JSON |
| `gugu_inspect_audit_trail` | `gugu_auditoria` | Además verifica la cadena y exporta |
| `gugu_rotate_keys` | — | Previsto en el nivel 2 |
| — | `gugu_sesiones`, `gugu_cerrar_sesion` | Añadidas |

El panel (`/sobres-gugu`) es la vía de una persona: crear sesiones y ver su clave, unirse a la de otra parte, enviar y leer, emitir tokens y cerrar. `/auditoria-gugu` muestra y exporta la auditoría.

## 9. Qué se hizo, qué está previsto y qué se descartó

| Idea de la especificación original | Estado |
|---|---|
| Sobre tipado con cabecera, seguridad y contenido | **Hecho**, simplificado (apartado 3) |
| Hash SHA-256 del contenido canónico | **Hecho** |
| Firma HMAC-SHA256 de la cabecera | **Hecho** (cubre más campos que en la especificación) |
| Secuencia estrictamente creciente | **Cambiado**: basta con que no se repita, para poder reintentar entregas atrasadas |
| Deriva de reloj | **Hecho** (5 minutos, no 10) |
| Contenido de texto y de datos estructurados | **Hecho** |
| Contenido multimedia | Previsto; no está en el nivel 1 |
| Validación de los datos contra un esquema JSON (Draft-07) | Previsto; hoy `schemaUri` es solo un identificador |
| Campos `validationStatus`, `constraintsPassed`, `language`, `sentiment`, `tokenCount` | No se hicieron |
| Traza de herramientas (`mcpTrace`) | No se hizo |
| Auditoría con hash encadenado, exportación JSON y NDJSON | **Hecho**; página `/auditoria-gugu` |
| Métricas de latencia y de «ataques bloqueados» en la auditoría | No se hicieron |
| Cifrado AES-256-GCM de extremo a extremo | **Hecho** (nivel 2, `GuguLlmCifrado=1`, apartado 3 bis), con CNG y vectores oficiales. Ninguna versión anterior lo tuvo de verdad: el prototipo hacía un XOR |
| Handshake efímero, rotación de clave, secreto hacia adelante | Previsto (nivel 2): con el canal ya cifrado, falta el intercambio (ECDH con CNG) y la rotación |
| Buffer local desconectado con persistencia cifrada | No se hizo: si la entrega falla, el sobre queda guardado y se reintenta a mano (con fecha renovada) |
| Diálogo autónomo entre dos modelos | Previsto (nivel 3) |
| Aplicación web de demostración (TypeScript) y motor criptográfico en WebCrypto | Descartado: se archivó fuera del repositorio |
| Tabla de modelos soportados (Claude, Gemini, Codex, DeepSeek, Ollama) | Informativa: MiGuguel no llama a ningún modelo en el nivel 1; solo mueve y verifica los mensajes entre sesiones |

## 10. Qué falta

- Rotación de la clave e intercambio de claves con secreto hacia adelante (lo que queda del nivel 2), y diálogo entre modelos (nivel 3).
- Acuse de recibo: quien envía no sabe si el otro lo ha leído.
- Cerrar una sesión no avisa a la otra parte.
- Reintento automático de las entregas fallidas.
- Borrar sesiones y sobres antiguos (hoy solo se cierran).
- Multimedia, validación por esquema y más de dos partes.
- No hay no repudio entre las dos partes (clave compartida).

---

Copyright: Antonio Alcazar Ruiz 2026
