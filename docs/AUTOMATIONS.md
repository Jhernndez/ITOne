# Automatizaciones de WhatsApp

## Puesta en marcha por empresa

1. Conecta el número en **Configuración → WhatsApp → Integración** mediante coexistencia.
2. Crea un flujo en **Automatizaciones**, conecta todas las salidas y guarda el borrador.
3. Usa **Probar automatización**: esta herramienta no envía mensajes ni llama APIs.
4. Publica una versión inmutable.
5. En **Configuración → WhatsApp → Respuestas automáticas**, selecciona número y versión y confirma la activación de respuestas reales.

Todos los bots empiezan desactivados. Publicar, desplegar o actualizar un flujo nunca activa un número. Cada número tiene una versión seleccionada; las conversaciones en curso conservan su versión hasta terminar o reiniciarse.

Las versiones antiguas marcadas `simulation` permanecen inmutables y requieren la misma activación explícita. Las nuevas versiones se marcan `published`.

## Respaldos y eliminación

En el constructor, **Exportar respaldo** descarga un JSON con el último borrador guardado y las versiones publicadas; no incluye cambios sin guardar, vínculos de números ni sesiones. El archivo puede contener datos sensibles de la configuración: guárdalo de forma segura.

**Restaurar respaldo** crea un flujo nuevo en la misma empresa de origen, con sus versiones, sin sobrescribir flujos ni activar bots. Los recursos API referenciados deben seguir disponibles y autorizados al activar una versión. El respaldo admite hasta 1000 versiones y 20 MB.

Un administrador puede eliminar un flujo completo o una versión tras confirmar. Se bloquea la eliminación si existe cualquier vínculo con un número (incluso desactivado) o una sesión de WhatsApp, para preservar la operación y el historial. No se eliminan vínculos ni sesiones automáticamente. Las versiones eliminadas no se reutilizan al publicar nuevamente. Un supervisor puede exportar y probar, pero no restaurar ni eliminar.

## Bloques

- Texto: envía un mensaje de hasta 4096 caracteres.
- Pregunta: guarda la siguiente respuesta en su variable.
- Opciones: acepta la etiqueta o su número, y sigue la salida correspondiente.
- Condición: compara la variable con el valor, sin distinguir mayúsculas.
- API: selecciona un recurso habilitado de la empresa; configura consulta/cuerpo como objetos JSON. Solo se admiten valores simples en la consulta. Usa `{{variable}}` en valores de texto. El resultado completo contiene `ok`, `status_code` y `body`; accede con `{{api_result.body.campo}}`. Para comparar un campo en Condición, configura el campo de respuesta opcional, por ejemplo `body.estado`, y guarda ese valor en la variable de resultado. Dejarlo vacío conserva la respuesta completa. Un campo ausente detiene la ejecución; los rechazos HTTP siguen la salida Error con la respuesta completa.
- Revisión: pausa hasta que un operador apruebe o deniegue desde la bandeja. Denegar requiere motivo, disponible en `motivo_denegacion`.
- Atención humana: pausa sin enviar mensajes adicionales.
- Fin: termina; el próximo mensaje inicia un recorrido nuevo.

Variables iniciales: `contact_name`, `contact_phone`, `last_message`. Las variables no existentes producen un error visible; no se sustituyen silenciosamente. Las llamadas API se autorizan según la configuración del recurso en el momento de ejecutarse. Las escrituras requieren consentimiento por recurso, además de habilitar su uso en automatizaciones.

El worker también establece `conversation_id` desde el trabajo autenticado, para
vincular una solicitud API con su conversación sin pedir ese identificador al
paciente. Un bloque Inicio puede incluir `audio_message`: responde a un audio
sin consumir la respuesta pendiente. No aplica durante una pausa humana, no
transcribe el audio ni reintenta un envío incierto.

## API externa y agenda

La API y agenda temporales de demostración se retiraron. La eliminación no
modifica flujos, versiones ni activaciones existentes: los bloques que
referencian recursos eliminados requieren reconfiguración con la API externa, y
pueden detener el bot hasta publicar y activar una nueva versión. El
recordatorio por inactividad específico de la demo también se retiró.

### Vista Agenda

La Agenda siempre muestra un calendario con vistas Semana, Mes y Año, flechas de
navegación y botón «Hoy». El administrador elige el **origen de la agenda** de
la empresa (`tenant_agenda_settings`, una fila por empresa):

- **Sin origen**: el calendario se muestra vacío.
- **API externa**: el botón «Configurar API» abre un asistente visual que usa los
  recursos ya creados en Integraciones:
  1. *Citas* (GET, obligatorio): parámetros de rango (por ejemplo
     `?desde=2026-12-01&hasta=2026-12-31`, solo fecha o fecha y hora con zona),
     parámetro de filtro opcional y campos de cada cita (identificador, inicio,
     fin, título, doctor, estado, detalle). «Probar y detectar campos» ejecuta el
     recurso con el mes actual y sugiere la lista y los campos.
  2. *Filtro* (GET, opcional): por ejemplo `GET /doctores`; define el valor que
     se envía y el texto que se muestra. Aparece como selector en la Agenda.
  3. *Crear citas* (POST/PUT/PATCH, opcional): nombres de los campos del cuerpo
     JSON para inicio, fin, motivo, doctor y notas (fechas ISO con zona).
  4. *Cancelar citas* (POST/PATCH/DELETE, opcional): parámetro del identificador
     en la URL o en el cuerpo.
- **Outlook / Microsoft 365** y **Google Calendar**: aparecen como
  «próximamente». Requieren registrar una aplicación OAuth (Microsoft Entra ID o
  Google Cloud) y guardar sus secretos en el servidor; aún no están habilitados.

Todos los miembros activos de la empresa ven la agenda y pueden crear o cancelar
citas cuando el origen lo permite; solo el administrador cambia el origen y la
configuración. Las peticiones se ejecutan en la Edge Function `agenda`, que
reutiliza las protecciones de recursos API (HTTPS público, sin redirecciones,
10 s, 256 KB y credenciales solo en el servidor). Se muestran como máximo 500
citas por consulta y un rango de hasta 400 días. Crear y cancelar envían una
clave de idempotencia; si el resultado es incierto (tiempo de espera tras
enviar) la app no reintenta y pide revisar la agenda antes de repetir.

### Configurar un bloque Ejecutar API

**Configurar API** abre un editor en cinco pasos, sin escribir JSON:

1. **Conexión y operación**: integración y recurso (p. ej. «Consultar paciente —
   GET /pacientes»). Opcionalmente se importa la documentación OpenAPI 3.x o
   Swagger 2.0 (archivo JSON/YAML de hasta 2 MB o URL pública HTTPS de hasta
   256 KB, descargada por `manage-internal-api` sin credenciales). Se listan las
   operaciones y las autenticaciones compatibles (API key en encabezado, Bearer,
   Basic) o no soportadas (OAuth, API key en URL…). Las operaciones con
   parámetros en la ruta, formularios o encabezados propios obligatorios se
   muestran bloqueadas. Seleccionar una operación no la ejecuta; **Crear
   recurso** la registra habilitada para automatización y, si es una escritura,
   sin autorización hasta activarla en Integraciones. La documentación se guarda
   por integración en `tenant_api_documents`.
2. **Datos que se envían**: filas de parámetros de consulta y cuerpo (oculto en
   GET) con valor de variable del flujo, texto fijo o texto con variables.
3. **Probar consulta**: pide valores de ejemplo y ejecuta el recurso real desde
   el backend; los métodos distintos de GET piden confirmación. Muestra el
   código HTTP, si seguiría por Éxito o Error, y avisa cuando la respuesta exitosa
   llega vacía.
4. **Datos que se guardan**: explorador de la respuesta (campos recibidos en la
   prueba y/o documentados) con tipo, ejemplo y ruta. **Guardar en variable**
   añade entradas a `output_map` (`variable → body.0.campo`, máx. 20). Si el
   campo falta, es nulo o la lista está vacía, la variable queda vacía; si la API
   falla, todas quedan vacías. La ficha del paciente se completa con campos
   elegidos de la misma lista.
5. **Continuación**: explica las salidas Éxito y Error.

**Indicar si se encontró el registro** (paso 4, opcional) guarda un resultado
derivado, por ejemplo `paciente_encontrado`, a partir de la lista de registros
(`body` por defecto; no se deduce solo del HTTP 200):

- Respuesta 2xx con exactamente un registro (objeto) → `"si"`, sigue por Éxito
  y guarda los datos de `output_map`.
- Respuesta 2xx con `[]` → `"no"`, sigue por Éxito y deja vacíos los datos de
  `output_map` (aunque tuvieran valores de una consulta anterior).
- Error HTTP, timeout o fallo de conexión de un recurso GET, varios registros o
  formato inesperado → todo vacío y sigue por Error. Sin esta opción, un timeout
  sigue pausando la conversación; las escrituras inciertas siempre se pausan.

Después de Éxito, un bloque Condición con variable `paciente_encontrado` y
«Es igual a» `si` (sin tilde) separa paciente encontrado de no encontrado.
Requiere `20261211120000_api_match_result.sql` y el worker actualizado.

**Avanzado** muestra el JSON sincronizado (`query`, `body`, `output_map`,
`result_path`, respuesta ficticia). Si contiene estructuras anidadas, esa parte
solo se edita ahí. Los flujos existentes siguen funcionando sin cambios.

Requiere aplicar `20261210120000_api_output_map_and_documents.sql` y desplegar
`whatsapp-bot-worker` (aplica `output_map`) y `manage-internal-api`
(`fetch_openapi`). Con un worker anterior, las variables de `output_map` no
existen y la conversación se pausa al usarlas.

Las opciones dinámicas dependen del contrato de cada API. Una integración real
requiere autenticación, verificación de identidad, autorización, protección de
datos y validación de disponibilidad.

## Control humano y límites

### Centro de validaciones

El botón **Validaciones**, junto a las notificaciones, muestra el total de
revisiones pendientes del bot en los números autorizados de la empresa activa.
Abre tarjetas con nombre, documento, EPS/tipo de atención, última cita disponible,
flujo, número de origen y un extracto de la conversación. Los datos no registrados
no se inventan; no se asigna prioridad clínica automáticamente.

La lista muestra primero las solicitudes más antiguas, con páginas de 20.
El tiempo de espera se conserva mientras sigue pendiente la misma revisión,
aunque cambien otros datos de la sesión. Para solicitudes anteriores a esta
actualización se toma su última actualización como inicio del contador.
Se actualiza al recibir cambios de sesión, al abrir y cada 30 segundos.

- **Aprobar** pide confirmación y continúa por la salida Aprobada.
- **Rechazar** exige un motivo y continúa por Denegada.
- **Abrir conversación** selecciona el número y chat exactos en WhatsApp Business,
  sin tomar la conversación ni enviar mensajes.

Resolver una revisión no confirma una cita por sí mismo: las siguientes acciones
dependen del flujo publicado. Una revisión ya resuelta o modificada por otro
agente se rechaza explícitamente; no se aplica la decisión a una revisión nueva.
La edición y las decisiones respetan los permisos por empresa y número.
Aplicar `20261203193000_whatsapp_validation_queue.sql` antes de publicar el frontend.
La migración no activa bots ni encola decisiones.

### Pausa y recuperación

Responder desde ITONE o WhatsApp Business móvil pausa la conversación. También puedes pulsar **Tomar conversación**. La pausa se conserva hasta **Reactivar bot**, que descarta el recorrido y espera un nuevo mensaje. Las respuestas móviles dependen de recibir el webhook de ecos de Meta.

Una acción externa ya enviada no se puede cancelar retroactivamente al tomar la conversación. No se inician nuevas acciones después de registrar la pausa.

Solo los mensajes nuevos de entrada activan el bot. Historial, ediciones, estados y ecos no generan respuestas. Las respuestas a botones del bot continúan la opción pendiente; los demás mensajes no textuales pasan a atención humana. La recepción duplicada del mismo identificador no crea otra ejecución.

Los textos automáticos y manuales requieren una entrada de cliente dentro de las últimas 24 horas. Fuera de esa ventana se requiere una plantilla aprobada o una nueva entrada del cliente; el bot no intenta eludir la política de Meta.

Límites: 30 pasos automáticos, 6 acciones externas consecutivas por evento, 1000 pasos acumulados y 100 KB de estado. Los errores aparecen en la bandeja y en Respuestas automáticas. Los envíos aceptados por Meta se registran en la conversación; los webhooks actualizan su entrega.

## Persistencia y recuperación

El trigger de mensajes encola trabajo transaccionalmente. El worker reclama una conversación por vez con un lease y comprueba la pausa antes de cada efecto. Un registro persistente identifica cada envío/llamada por trabajo y paso.

Las ejecuciones interrumpidas o con resultado externo incierto **no se reintentan automáticamente**: se detienen para revisión humana. Esto evita repetir una compra, actualización o mensaje cuyo resultado no se pudo confirmar. No se promete entrega exactamente una vez en servicios externos.

El webhook despierta al worker al recibir un mensaje; al aprobar o denegar una
revisión, un trigger solicita inmediatamente el despertar mediante `pg_net`.
La solicitud solo se envía al confirmar la transacción. Si no se puede solicitar,
se registra una advertencia y el trabajo queda pendiente para `pg_cron`, que lo
recupera cada minuto. Esto no reintenta acciones externas de resultado incierto.
Supervisar los trabajos fallidos, el historial de cron y los logs sigue siendo
necesario. Aplicar `20261203220000_whatsapp_review_dispatch.sql` para habilitar
el despertar inmediato.

## Despliegue

Aplicar en orden las migraciones de flujos y recursos API, incluida `20261106193000_expand_automation_canvas.sql`, `20261125170000_whatsapp_automation_runtime.sql`, `20261125171000_whatsapp_automation_scheduler.sql`, `20261127170000_automation_flow_lifecycle.sql`, `20261127180000_bot_worker_read_permissions.sql`, `20261127181000_dynamic_automation_options.sql` y `20261204170000_remove_demo_appointments.sql`. Las migraciones anteriores de la demo se mantienen como historial. La Agenda requiere `20261212120000_agenda_sources.sql`.

Configurar un secreto aleatorio `WHATSAPP_BOT_WORKER_SECRET` en Edge Function Secrets y el mismo valor en Vault con nombre `itone_bot_worker_secret`. Guardar la URL absoluta de `/functions/v1/whatsapp-bot-worker` en Vault como `itone_bot_worker_url`. No guardar estos valores en Git ni exponerlos a Flutter.

Desplegar `whatsapp-bot-worker` sin verificación JWT (autentica exclusivamente su secreto de worker), `whatsapp-webhook` sin JWT (valida firma de Meta), `send-whatsapp-message`, `manage-internal-api` y `agenda`. No activar bots durante el despliegue. El diagnóstico de Platform solo indica si el secreto del worker está configurado, no revela su valor.

La conexión efectiva sigue dependiendo de la autorización y elegibilidad del número en Meta; desplegar este motor no resuelve restricciones de propiedad del portafolio.

## Pruebas

```powershell
deno test --no-lock --allow-read --allow-env supabase\functions\_shared\automation_runtime.test.ts supabase\tests\whatsapp_bot_test.ts supabase\tests\automation_flows_test.ts supabase\tests\automation_flow_lifecycle_test.ts supabase\tests\demo_appointments_test.ts
flutter test --no-pub test\bot_controls_test.dart test\flow_builder_test.dart test\flow_graph_test.dart test\api_block_config_test.dart
```
