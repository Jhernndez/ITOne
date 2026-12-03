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

## Demostración de citas ficticias

En Automatizaciones, **Crear demo de citas** instala una API separada para la empresa y prepara un borrador, sin publicarlo ni activar el bot. Usa únicamente `DEMO-001` o `DEMO-002` como identificaciones ficticias; nunca introduzcas datos de pacientes reales. Los horarios son simulados, están en hora de Bogotá y se muestran como máximo tres. La elección asigna o cambia la cita ficticia inmediatamente; si el paciente no existe, no hay cupos o ocurre un rechazo, el flujo deriva a atención humana. La reserva impide asignar el mismo horario a dos pacientes y conserva la anterior si el horario nuevo ya fue ocupado.

El botón **Probar automatización** no llama a la API ni reserva: usa respuestas ficticias configuradas en los bloques API. Para ejecutar la API de prueba, usa los recursos DEMO desde Integraciones o activa explícitamente el flujo en un número. La demostración no se conecta a ninguna IPS. Una integración real requiere las especificaciones de esa IPS, autenticación, verificación de identidad adicional a la cédula, autorización, tratamiento de datos y validación de disponibilidad y conflictos.

El bloque API ofrece **Configurar datos visualmente** para asociar nombres de parámetros con texto fijo o variables del flujo. El modo JSON sigue disponible para estructuras o tipos avanzados. Las opciones dinámicas seleccionan una lista de la respuesta, el campo a mostrar y el identificador que se guardará; sus salidas son **Siguiente** y **Sin opciones**. La lista y sus campos dependen del contrato de cada API y no se descubren automáticamente.

Tras instalar o reinstalar la demo, **Agenda** muestra los horarios ficticios y los pacientes asignados para esa empresa; el botón de actualización vuelve a consultar los datos. El flujo nuevo permite programar o reprogramar, y también cancelar. Los nombres de pacientes y profesionales son inventados y las identificaciones usan el prefijo `DEMO-`; la agenda no consulta ni modifica la plataforma de una IPS. Los flujos guardados anteriormente no cambian: crea un nuevo borrador de demo para utilizar la opción de cancelación.

## Proceso temporal de Sana basado en el documento de WhatsApp

**Crear flujo de Sana** amplía la integración temporal existente en el mismo
Supabase y guarda un borrador editable, sin publicar ni activar números.
No reemplaza borradores, versiones ni reservas de la demo simple anterior.
Usa pacientes ficticios compartidos con esa integración y tablas adicionales
para solicitudes, cupos y citas del proceso completo. No es una IPS ni una
historia clínica: no utilizar documentos, órdenes o datos personales reales.

El paciente indica su EPS (o Particular) y su documento. La búsqueda verifica
ambos dentro de la empresa; no se limita a Sanitas. La EPS, nombre y categoría
vienen del registro temporal, no se deducen del chat. Para una EPS distinta de
Sanitas o para particulares no se inventan tarifas/copagos.

Recorridos incluidos:

- Valoración: datos ficticios de contacto, foto vertical completa de la orden
  (no PDF) y validación humana. La API exige una imagen recibida en ese chat
  después de crear la solicitud; la legibilidad y el contenido los revisa el
  agente, no un OCR.
- Continuidad: consulta de la última sesión y derivación para renovar la orden
  cuando han pasado más de 30 días. Las órdenes domiciliarias y la UAP Sanitas
  diferente a Calle 80/Suba siguen las indicaciones del documento.
- Días/franjas: lunes a viernes o sábado; sábados solo 6–10 y 10–14.
  Valoración entre semana más terapias en sábado requiere aceptación explícita.
  La espera para valoración el sábado queda registrada y requiere seguimiento
  humano; no se envían mensajes proactivos sin una plantilla aprobada.
- Preagenda transaccional: toma todos los cupos de la programación o ninguno.
  El número de terapias procede del registro ficticio (`authorized_sessions`,
  cinco en los ejemplos), no de una decisión clínica del bot. Solo **Sí,
  confirmo todo** cambia las citas a Activa y actualiza la ficha.
- Rechazo de confirmación o ajuste: conserva la preagenda y pasa a validación
  humana. Si el paciente deja de responder a la confirmación, pasa a Validaciones
  tras 30 minutos acumulados de lunes a viernes de 7:00 a 17:00, hora de Bogotá.
  Noches y fines de semana no cuentan. El cron revisa cada minuto, respeta las
  pausas humanas y los trabajos pendientes, y reinicia el conteo con una nueva
  entrada del paciente. No envía mensajes ni confirma/cancela citas.
  Se aplica solo al nodo de confirmación con `inactivity_review=business_30m`
  y un `timeout_review_node` de tipo Revisión; no a cualquier pregunta del bot.
- Cancelación/reprogramación: lista todas las citas activas, fija su selección
  y cambia únicamente esa cita. Requiere al menos cuatro horas de anticipación,
  de lunes a viernes entre 7:00 y 17:00, hora de Bogotá. Reprogramar conserva
  la cita original hasta confirmar el reemplazo y vuelve a comprobar la regla.
  Una valoración no se mueve después de las terapias ya activas.

Las recomendaciones Sanitas reproducen las categorías del documento: titular/
exento, A, B (Local 203) y C ($16.850 por las primeras cinco terapias).
El importe de A/B no se inventa. Deben revisarse con Sana antes de cualquier
integración real. No se cancelan programas automáticamente por inasistencias:
la API temporal no recibe eventos de asistencia.

Casos disponibles:

| Documento ficticio | EPS/atención | Caso |
| --- | --- | --- |
| DEMO-001 | Sanitas | Titular |
| DEMO-002 | Sanitas | Categoría A |
| DEMO-003 | EPS Ejemplo | Otra EPS |
| DEMO-004 | Sanitas | Orden domiciliaria |
| DEMO-005 | Sanitas | Última sesión hace más de 30 días |
| DEMO-006 | Sanitas | Otra UAP |
| DEMO-007 | Particular | Tarifa pendiente de confirmar por el equipo |
| DEMO-008 | Sanitas | Categoría B |
| DEMO-009 | Sanitas | Categoría C |

La integración conserva su clave por empresa en el servidor. Los recursos
`POST /salud/consultar`, `crear`, `datos`, `validar-orden`, `citas`, `seleccionar`,
`preagendar`, `confirmar`, `cancelar`, `espera` y `observar` son operaciones
reales contra esas tablas temporales. Las escrituras tienen idempotencia por
empresa, acción y contenido. Un rechazo de negocio devuelve error HTTP; nunca
se confirma una reserva solo porque la solicitud llegó al servidor.

Desde Agenda se puede abrir el número y la conversación exactos de una solicitud,
respetando los permisos del usuario.

Despliegue: aplicar `20261203210000_health_appointments.sql` y
`20261203211000_health_confirmation_timeout.sql`, desplegar
`demo-appointments` y `whatsapp-bot-worker` conservando su autenticación y
publicar el frontend. Para sustituir esta agenda por el sistema de pacientes,
crear recursos con su contrato real y actualizar el borrador/mapeos; no activar
números ni migrar datos reales automáticamente.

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

Aplicar en orden las migraciones de flujos y recursos API, incluida `20261106193000_expand_automation_canvas.sql`, `20261125170000_whatsapp_automation_runtime.sql`, `20261125171000_whatsapp_automation_scheduler.sql`, `20261127170000_automation_flow_lifecycle.sql`, `20261127180000_bot_worker_read_permissions.sql`, `20261127181000_dynamic_automation_options.sql` y `20261127182000_demo_appointments.sql`. Desplegar `demo-appointments` sin verificación JWT del gateway: la instalación valida la sesión de administrador y la API de prueba autentica su clave por empresa; nunca exponer la clave de servicio.

Configurar un secreto aleatorio `WHATSAPP_BOT_WORKER_SECRET` en Edge Function Secrets y el mismo valor en Vault con nombre `itone_bot_worker_secret`. Guardar la URL absoluta de `/functions/v1/whatsapp-bot-worker` en Vault como `itone_bot_worker_url`. No guardar estos valores en Git ni exponerlos a Flutter.

Desplegar `whatsapp-bot-worker` sin verificación JWT (autentica exclusivamente su secreto de worker), `whatsapp-webhook` sin JWT (valida firma de Meta), `send-whatsapp-message` y `manage-internal-api`. No activar bots durante el despliegue. El diagnóstico de Platform solo indica si el secreto del worker está configurado, no revela su valor.

La conexión efectiva sigue dependiendo de la autorización y elegibilidad del número en Meta; desplegar este motor no resuelve restricciones de propiedad del portafolio.

## Pruebas

```powershell
deno test --no-lock --allow-read --allow-env supabase\functions\_shared\automation_runtime.test.ts supabase\functions\_shared\demo_appointments.test.ts supabase\tests\whatsapp_bot_test.ts supabase\tests\automation_flows_test.ts supabase\tests\automation_flow_lifecycle_test.ts supabase\tests\demo_appointments_test.ts
flutter test --no-pub test\bot_controls_test.dart test\flow_builder_test.dart test\flow_graph_test.dart test\api_mapping_dialog_test.dart
```
