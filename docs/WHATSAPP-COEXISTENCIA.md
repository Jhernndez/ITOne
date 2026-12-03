# WhatsApp Business con coexistencia

## Que cambia

ITONE conecta la cuenta existente de WhatsApp Business mediante Meta Embedded
Signup. El mismo numero puede utilizarse desde el celular y desde ITONE cuando
Meta confirma `is_on_biz_app=true` y `platform_type=CLOUD_API`.

- Solo el administrador de la empresa puede conectar su canal.
- El token de cada empresa se guarda en `whatsapp_accounts.access_token`, que no
  es legible por clientes autenticados. Nunca se envia al frontend.
- Los mensajes del celular llegan por `smb_message_echoes`.
- El historial autorizado llega por `history`, hasta 180 dias segun Meta.
- La solicitud de contactos e historial se inicia una vez, inmediatamente
  despues del onboarding. Actualizar estado no vuelve a solicitarla.
- La firma de todos los POST del webhook se verifica con `META_APP_SECRET`.
- Importar historial no genera notificaciones de mensajes nuevos. Los chunks
  se guardan en transacciones de hasta 200 mensajes; Meta recibe confirmacion
  solo despues de persistirlos. Los reintentos no duplican mensajes.

La conexion anterior de Cloud API permanece visible en Platform para diagnostico. No existe
una conversion automatica de un numero ya migrado, bloqueado o desconectado del
celular. Antes de intentar coexistencia con ese numero, consulta su elegibilidad
y el procedimiento de reincorporacion con Meta. No elimines la cuenta como prueba.

## Conexion de produccion y retiro de Prueba Meta

El onboarding de produccion se realiza desde **Configuracion > WhatsApp >
Integracion > Conectar WhatsApp Business**, mediante Embedded Signup. No se
requiere una segunda conexion manual. Coexistencia sigue usando Cloud API y
el webhook para enviar, recibir e importar mensajes.

El administrador tambien puede agregar un numero Cloud API desde **Configuracion >
WhatsApp > Integracion > Agregar numero Cloud API** proporcionando el Phone Number
ID, el ID de la cuenta de WhatsApp Business y un token de la aplicacion Meta de
ITONE. El servidor valida el token y la pertenencia del numero y solicita la
suscripcion al webhook. Esta opcion no conecta un numero del celular con
coexistencia ni reemplaza una conexion existente. Los tokens temporales caducan.
No compartas tokens por chat. Un numero de prueba de Meta esta sujeto a sus
restricciones de destinatarios y no garantiza que una cuenta real bloqueada pueda enviar.

Una empresa puede tener varios numeros. La bandeja permite seleccionar entre
los numeros autorizados. Un administrador tiene acceso a todos y, desde
**Usuarios y permisos**, asigna numeros a supervisores y operadores; estos no
ven conversaciones ni envian mensajes hasta tener una asignacion. Esta
restriccion tambien se aplica a los numeros ya existentes. La configuracion y
activacion de bots siguen reservadas al administrador. Cada bot requiere
activacion explicita en su numero.

### Separacion entre plataforma y empresas

El webhook debe suscribirse a `messages`, `smb_message_echoes`,
`smb_app_state_sync` e `history`. Platform muestra los eventos faltantes y
permite al propietario activarlos conservando los campos existentes. El
onboarding no comienza mientras estos eventos no esten activos. Suscribirse
despues no garantiza recuperar mensajes anteriores: no repitas solicitudes
de historial ya realizadas ni desregistres numeros para probar.

Las imagenes y stickers nuevos guardan el ID de media de Meta. El visor
descarga automaticamente al aparecer en la conversacion mediante `whatsapp-message-image`, con
autenticacion, permisos de empresa/cuenta, token exclusivo del servidor y
limite de 5 MB (JPEG/PNG/WebP). Las URLs y tokens no llegan al navegador. Los
archivos vencidos o ausentes en historial muestran un error explicito.
Tocar la imagen abre la vista ampliada; si la descarga falla, se ofrece reintento.
El chat omite la etiqueta generica de imagen recibida, conservando los captions reales.
El inbox ocupa el ancho y alto disponibles del espacio de la empresa, sin el
limite de ancho de los dashboards ni una altura fija. En movil conserva la
navegacion entre lista y conversacion.
Cada mensaje muestra su hora local y los salientes distinguen aceptado por Meta,
enviado, entregado, leido y fallido. Los eventos Realtime de insercion y
actualizacion se aplican directamente al chat, sin esperar consultas completas
consecutivas; la reconexion recarga los datos. Esto reduce demoras de UI, pero
no acelera ni elimina restricciones de entrega de Meta.

### Botones de respuesta del bot

Los bloques Opciones envian botones nativos de respuesta en WhatsApp cuando hay
entre una y tres opciones, cada titulo tiene hasta 20 caracteres sin formato ni
emoji y el mensaje tiene hasta 1024 caracteres. Para mas opciones, titulos largos
o mensajes mayores se conserva el menu numerado completo, sin truncar horarios.
Tambien se puede responder escribiendo el texto o numero de la opcion. No cambia
la version del flujo ni sus conexiones.

Las respuestas de botones se vinculan al menu concreto que las genero. Un boton
antiguo o de otro menu no puede completar una pregunta de documento ni elegir
una opcion actual por coincidencia de nombre; el bot vuelve a pedir la respuesta.
Si no hay una pregunta pendiente, el boton antiguo no inicia otro recorrido.
Una eleccion valida continua el flujo y completa la ficha igual que una respuesta
escrita. ITONE conserva una representacion legible del menu en su historial.
No se reintenta como texto un envio de botones rechazado o incierto.

Antes de desplegar webhook/worker, aplicar
`20261203185000_whatsapp_reply_buttons.sql`. Desplegar primero el webhook y
despues el worker para recibir las respuestas antes de empezar a enviar botones,
ambas funciones con
`--no-verify-jwt`, conservando la verificacion de firma de Meta y el secreto
interno del worker. La migracion no activa bots ni reenvia mensajes anteriores.

### Bandeja de salud y ficha del paciente

La bandeja incluye busqueda por nombre/telefono y filtros Todas, Bot, Humano y
Cerradas. Bot indica una sesion en ejecucion o esperando respuesta; Humano incluye
sesiones transferidas, pausadas, con error o sin bot activo. No representa IA,
sentimiento ni un indicador clinico. "En vivo" indica la conexion Realtime de ITONE,
no que el paciente este conectado.

Al pulsar el nombre o telefono del encabezado se abre la ficha. En pantallas
amplias aparece a la derecha; en movil reemplaza temporalmente el chat y puede
cerrarse para volver. Incluye documento, EPS, tipo de atencion (EPS/particular),
ultima cita programada, estado de cita, profesional y fecha del primer contacto.
No se infiere riesgo clinico ni estado de autorizacion.

- La ficha persiste por empresa, contacto y numero de WhatsApp, con los mismos
  permisos de acceso del chat. No es una historia clinica ni verifica identidad.
  Si el contacto escribe por un familiar, confirmar a quien pertenece cada dato.
- Preguntas/opciones del flujo permiten **Guardar respuesta en ficha**. El modo
  automatico reconoce `cedula`, `documento`, `eps`, `tipo_atencion`, `tipo`
  (solo EPS/Particular) y `nombre_paciente`. Se puede elegir **No guardar en ficha**
  para datos de acompanantes. Solo se capturan respuestas aceptadas, no saludos ni
  el numero de una opcion sin resolver su etiqueta.
- En bloques API, **Completar ficha del paciente** mapea rutas de la respuesta
  completa (`body.paciente`, `body.horario`, etc.). Se ejecuta solo en la salida de
  exito HTTP. La integracion debe convertir rechazos de negocio en respuestas
  de error; no mapear disponibilidad como cita confirmada. El estado fijo
  Programada/Cancelada se configura solo en la operacion que confirma esa accion.
- La plantilla nueva de citas ficticias ya incluye esos mapeos; los flujos y
  versiones existentes no se alteran. Para ellos se debe editar y publicar una
  nueva version. El simulador no escribe fichas ni ejecuta APIs.
- El historial libre del chat solo propone documentos/EPS/tipo de atencion con
  patrones explicitos o contexto inmediato de pregunta/respuesta. No usa un
  proveedor externo de IA ni extrae fechas de citas de promesas del paciente.
  Una sugerencia no se guarda hasta **Confirmar dato**; se conserva el mensaje
  de origen. El visor de historial muestra esta conversacion, no otros numeros.
- Los datos personales corregidos o confirmados por el equipo no son reemplazados
  por el bot. Las citas si pueden actualizarse con una respuesta API posterior.
  Guardados concurrentes fallan explicitamente y requieren actualizar la ficha.
  Cada dato muestra si fue declarado al bot, obtenido de API, editado o confirmado.

Despliegue: aplicar solo `20261203170000_whatsapp_patient_profiles.sql` antes de
publicar la nueva bandeja y `whatsapp-bot-worker`. La migracion no activa bots,
no reenvia mensajes ni procesa retroactivamente sesiones antiguas.

Aplica `20261125234000_whatsapp_image_media.sql` antes de desplegar webhook y
visor; no es una importacion retroactiva de adjuntos perdidos.

Las respuestas manuales aceptan el telefono del contacto o, cuando Meta no lo
incluye, su `whatsapp_user_id`. Este ultimo solo se utiliza si pertenece a la
misma cuenta de WhatsApp de la conversacion; ambos casos requieren que el
contacto pertenezca a la empresa. Los envios manuales y del bot usan `to` para
telefonos y `recipient` para BSUID, como exige la API de Meta; no son campos
intercambiables. No se inventan telefonos ni se usa un token
global como sustituto de la autorizacion de coexistencia.

- **ITONE Platform > WhatsApp y Meta**: solo `platform_owner` puede consultar
  App ID, Config ID de Embedded Signup, version de Graph, URL del webhook y
  presencia de los secretos globales. **Editar configuracion de Meta** permite
  actualizar los IDs y enviar App Secret/verify token sin revelar los valores
  almacenados; los campos vacios conservan los secretos anteriores. Las
  actualizaciones se guardan en Vault mediante RPCs exclusivos de `service_role`.
  Si no hay actualizaciones, se usan los valores existentes de Edge Functions >
  Secrets. La version de Graph sigue en `META_GRAPH_VERSION`. La configuracion
  global no es un numero; nunca se muestran tokens de empresas.
- **Comprobar aplicacion de Meta** verifica App ID/App Secret y consulta la
  suscripcion del webhook. No certifica la modalidad del Config ID ni la
  elegibilidad de un numero. Cambiar el token de verificacion exige actualizarlo
  tambien en Meta; cambiar App ID exige ingresar el App Secret de la nueva app.
  Aplica primero `20261125195500_platform_meta_configuration.sql` y despues
  publica `platform-whatsapp-settings`, `connect-whatsapp-coexistence` y
  `whatsapp-webhook`. No cambies secretos solo para probar la conexion.
- En esa pantalla, el propietario selecciona una empresa para consultar sus
  cuentas, WABA, Phone Number ID y estado guardado. **Validar conexion con Meta**
  consulta restricciones y actualiza el estado de esa integracion. No incorpora,
  registra, elimina ni migra el numero. Se conserva el diagnostico de conexiones
  antiguas sin declararlas conexiones de coexistencia.
  El diagnostico muestra **WhatsApp sin conectar** cuando no hay cuenta ni
  integracion, e indica al administrador como autorizar desde su espacio.
  La modalidad se muestra con nombres legibles; los IDs de Meta quedan en
  secciones desplegables. Un registro antiguo nunca se etiqueta como coexistencia.
- **Empresa > Configuracion > WhatsApp > Integracion**: el cliente ve su numero,
  estado sencillo, importacion y boton de autorizacion. No necesita ingresar
  tokens ni IDs. La vista de plantillas identifica las cuentas por nombre y
  numero, sin mostrar WABA.

La restriccion de diagnostico se aplica en el servidor, no solo en la navegacion:
`platform-whatsapp-settings` y `validate-whatsapp-integration` exigen un propietario
autenticado y no deshabilitado. Los administradores de empresas y los demas roles
de plataforma no tienen acceso a esos endpoints. La autorizacion de coexistencia
permanece disponible para el administrador de cada empresa; cada cuenta conserva
su propio token y webhook compartido con enrutamiento por numero/empresa.

Los IDs publicos de Meta que necesita el SDK siguen llegando al navegador durante
la autorizacion; no son secretos. Esto separa las pantallas administrativas, no
convierte los IDs de los activos propios en secretos ni cambia las politicas RLS
de lectura operativa ya existentes.

La separacion de configuracion no requiere SQL nuevo. Las nuevas respuestas
automaticas y recursos API si requieren sus migraciones: ver
[automatizaciones](AUTOMATIONS.md) y [APIs externas](EXTERNAL-API.md).
Desplegar las funciones junto con el frontend:

```powershell
supabase functions deploy platform-whatsapp-settings
supabase functions deploy validate-whatsapp-integration
supabase functions deploy manage-whatsapp-templates
```

GitHub/Cloudflare no despliega automaticamente las funciones. Publicar las
funciones y el frontend como un mismo cambio para evitar una interfaz antigua
que intente validar conexiones desde una empresa.

Pruebas de esta separacion:

```powershell
flutter test --no-pub test\platform_whatsapp_settings_test.dart test\whatsapp_connection_header_test.dart test\whatsapp_templates_panel_test.dart
npx --yes --package=deno deno test --no-lock --allow-env supabase\functions\_shared\platform_whatsapp.test.ts supabase\functions\_shared\whatsapp_templates.test.ts
```

El panel temporal **Prueba Meta** y su codigo de envio se retiraron. Para retirar
tambien el endpoint y los secretos de un servidor previamente configurado:

```powershell
supabase functions delete send-whatsapp-review
supabase secrets unset WHATSAPP_REVIEW_TENANT_ID WHATSAPP_REVIEW_PHONE_NUMBER_ID WHATSAPP_REVIEW_RECIPIENT WHATSAPP_REVIEW_ACCESS_TOKEN
```

No eliminar secretos `META_*`, el webhook ni las funciones de produccion. La
migracion historica de intentos de prueba se conserva para mantener la secuencia
de migraciones. La limpieza de una cuenta de prueba requiere identificar su
tenant, ID de cuenta, WABA y Phone Number ID exactos, revisar dependencias y
borrar solo esos datos en una transaccion. No borrar contactos compartidos,
cuentas de otras empresas ni conversaciones de produccion. Retirar un registro
de ITONE no elimina ni desvincula numeros en Meta o en el celular.

Para revisiones de permisos, conservar las evidencias ya grabadas. Si Meta pide
nueva evidencia antes de aprobar coexistencia, su API Setup permite demostrar
mensajeria de prueba sin reactivar este panel. La creacion de plantillas se
demuestra desde Plantillas o WhatsApp Manager. Meta decide la aceptacion.

## Plantillas de produccion por empresa

En **Configuracion > WhatsApp > Plantillas**, el administrador puede seleccionar
una cuenta de su empresa y listar, crear, editar o eliminar sus plantillas reales
en Meta. No utiliza los secretos `WHATSAPP_REVIEW_*`, no envia mensajes y no
modifica la conexion del numero ni su registro en el celular.
Configuracion ocupa el ancho y la altura disponibles junto al menu principal;
el listado de plantillas se desplaza dentro del panel, sin una altura fija de
500 pixeles.

Requisitos y despliegue:

1. La cuenta debe tener su WABA y token propio guardados por el servidor en
   `whatsapp_accounts`. El token necesita `whatsapp_business_management` y acceso
   a ese WABA. Si falta o caduco, configurar las credenciales por el procedimiento
   seguro del servidor; no hay respaldo con un token global o de Prueba Meta.
2. Desplegar la funcion con autenticacion JWT habilitada:

   ```powershell
   supabase functions deploy manage-whatsapp-templates
   ```

3. Publicar el frontend. Este modulo no requiere nuevas migraciones SQL.
   GitHub / Cloudflare no despliega automaticamente la funcion.

El servidor vuelve a comprobar usuario, rol y empresa en cada peticion, carga
solo las cuentas de ese tenant y verifica que la plantilla pertenece al WABA
seleccionado antes de editar o eliminar. El token nunca se devuelve al cliente.
Meta es la fuente de las plantillas y sus estados, sin copias locales en SQL.

Contenido compatible con este editor:

- Categorias **UTILITY** y **MARKETING**.
- Idiomas `es`, `es_ES`, `es_MX`, `en_US`, `pt_BR`.
- Encabezado de texto opcional (60 caracteres), cuerpo (1024) y pie opcional
  sin variables (60).
- Variables numericas consecutivas `{{1}}`, `{{2}}`, etc., con un ejemplo
  ficticio por variable. El encabezado admite solo `{{1}}`.
- Hasta tres botones: respuestas rapidas, o hasta dos URL HTTPS fijas y un
  telefono internacional. No mezclar respuestas rapidas con enlaces/telefono.
- Vista previa del contenido antes de enviarlo.

Crear envia la plantilla a revision; el ID y estado mostrados son los de Meta,
no una aprobacion local. Editar conserva nombre, idioma y categoria. Las
plantillas multimedia, de autenticacion, con variables con nombre o botones
avanzados se consultan aqui pero deben editarse en WhatsApp Manager para no
perder componentes. Eliminar requiere confirmacion y apunta al ID e idioma
seleccionados, no a todas las traducciones del mismo nombre.

Meta decide aprobacion, recategorizacion, estados editables y limites de cambios.
Los errores se muestran en pantalla; las mutaciones no se reintentan
automaticamente. Si hay una respuesta ambigua, actualizar el listado antes de
reintentar. Una plantilla aprobada en otro WABA no se transfiere a esta cuenta.
No se garantiza que una plantilla nueva este aprobada o lista para enviar.

Pruebas locales:

```powershell
flutter test --no-pub test\whatsapp_templates_panel_test.dart
npx --yes --package=deno deno test --no-lock --allow-env supabase\functions\_shared\whatsapp_templates.test.ts
```

## 1. Preparar la app en Meta

1. Abre [Meta Developers](https://developers.facebook.com/apps/) y selecciona tu
   app empresarial, asociada a tu portafolio empresarial.
2. Completa los requisitos para operar como
   [Tech Provider](https://developers.facebook.com/documentation/business-messaging/whatsapp/solution-providers/get-started-for-tech-providers).
   Tener una app con un numero propio conectado no equivale a tener aprobado
   el onboarding de numeros de otras empresas. Completa la verificacion
   empresarial y las revisiones que Meta solicite.
3. En **App settings > Basic**, configura dominio de la app, URL publica de
   privacidad y procedimiento/URL de eliminacion de datos. Copia el **App ID**.
   El **App Secret** se guarda solo en Supabase.
4. Agrega **Facebook Login for Business**. En **Settings**, activa el login
   mediante SDK JavaScript y configura los dominios permitidos del SDK, incluido
   el dominio HTTPS de produccion de Cloudflare. Configura tambien las URLs OAuth
   que Meta solicite para ese dominio. No uses comodines abiertos.
5. En **Facebook Login for Business > Configurations > Create configuration**,
   selecciona **Embedded Signup** y el producto **WhatsApp Cloud API**.
   Utiliza una configuracion de Embedded Signup **v4**. La version del flujo es
   distinta de la version de Graph API. Este cliente usa
   `featureType=whatsapp_business_app_onboarding` y `sessionInfoVersion=3`.
6. Selecciona los activos y permisos requeridos por el producto. Para Cloud API,
   Meta documenta **Advanced Access** para `whatsapp_business_management` y
   `whatsapp_business_messaging`. Solicita la revision de los permisos
   seleccionados y conserva el **Configuration ID**.
7. Para incorporar empresas ajenas a los roles de prueba de tu app, completa
   las aprobaciones de Meta y publica la app en **Live**. Los nombres y ubicaciones
   del dashboard pueden variar; sigue los requisitos que muestre tu app.

Referencia: [configuracion Embedded Signup v4](https://developers.facebook.com/documentation/business-messaging/whatsapp/embedded-signup/version-4).

## 2. Configurar Supabase antes de publicar el nuevo webhook

Aplica la migracion [20261106123000_whatsapp_coexistence.sql](../supabase/migrations/20261106123000_whatsapp_coexistence.sql)
sobre la base que ya tenga las migraciones anteriores de ITONE.

En **Supabase > Edge Functions > Secrets**, configura:

| Secreto | Valor |
| --- | --- |
| `META_APP_ID` | App ID de la app de Meta |
| `META_APP_SECRET` | App Secret de esa misma app |
| `META_WHATSAPP_CONFIG_ID` | Configuration ID de Embedded Signup |
| `META_GRAPH_VERSION` | Version vigente de Graph API para tu app; por defecto `v23.0` |
| `WHATSAPP_VERIFY_TOKEN` | Valor privado elegido para verificar el callback en Meta |

Los secretos de Supabase habituales (`SUPABASE_URL`, claves de backend) siguen
siendo necesarios. No pongas el App Secret, tokens de empresas ni service-role
en GitHub, Cloudflare, Flutter, `--dart-define` o metadata publica.

Despliega las funciones:

```powershell
supabase functions deploy connect-whatsapp-coexistence
supabase functions deploy send-whatsapp-message
supabase functions deploy validate-whatsapp-integration
supabase functions deploy register-whatsapp-number
supabase functions deploy whatsapp-webhook --no-verify-jwt
```

El webhook no puede exigir JWT de Supabase porque lo llama Meta; exige la firma
HMAC de Meta. Las otras funciones autentican al usuario dentro del handler.
Si tu proyecto utiliza claves JWT asimetricas y el gateway no las acepta,
configura `verify_jwt=false` para esas funciones siguiendo la documentacion de
Supabase: no elimines la autenticacion `auth.getUser()` del handler.

`WHATSAPP_ACCESS_TOKEN` se conserva solo como compatibilidad con integraciones
anteriores de Cloud API. Las cuentas de coexistencia no utilizan ese fallback.

## 3. Configurar los webhooks en Meta

1. Abre **WhatsApp > Configuration** o el producto **Webhooks** de tu app.
2. Configura el callback:
   `https://<PROJECT_REF>.supabase.co/functions/v1/whatsapp-webhook`.
3. Introduce el mismo valor de `WHATSAPP_VERIFY_TOKEN` y verifica el callback.
4. En el objeto **whatsapp_business_account**, suscribe estos campos:
   - `messages`
   - `smb_message_echoes`
   - `smb_app_state_sync`
   - `history`
5. Las suscripciones a campos se configuran en Meta. ITONE realiza ademas
   `POST /<WABA_ID>/subscribed_apps` al completar cada onboarding.

No uses un token de verificacion como App Secret: sirven para cosas distintas.
El nuevo webhook rechazara POST sin firma o firmados por otra app.

## 4. Conectar cada empresa

1. Entra a ITONE web con el rol **tenant_admin** de la empresa.
2. Abre **Configuracion > WhatsApp > Integracion**.
3. Pulsa **Conectar WhatsApp Business**. Si aparece que falta configuracion,
   revisa los secretos y aprobaciones anteriores. Permite la ventana emergente.
4. En Meta, selecciona la cuenta **existente de WhatsApp Business** que sigue
   funcionando en el celular. No elijas crear un numero exclusivo de Cloud API.
5. Completa los pasos de verificacion/conexion que indique Meta en el celular.
6. Autoriza compartir el historial si quieres importarlo. ITONE muestra el
   resultado y progreso; Meta puede rechazar el historial con `2593109` cuando
   la empresa no lo autoriza.
7. Mantente disponible mientras se sincroniza y pulsa **Actualizar estado** para
   consultar el avance. Meta exige iniciar la sincronizacion dentro de las
   primeras 24 horas del onboarding. No repitas solicitudes a ciegas si fallan:
   guarda los request IDs y revisa Meta; repetir el onboarding puede requerir
   desconectar primero desde WhatsApp Business.
8. Comprueba un texto entrante nuevo, una respuesta desde ITONE y un mensaje
   enviado desde el celular. Este ultimo debe aparecer con **Desde el celular**.

ITONE omite `POST /<PHONE_NUMBER_ID>/register`: Meta indica que los numeros
incorporados con coexistencia ya estan registrados.

## Limites y diagnostico

- Coexistencia no desbloquea `131031`. Revisa **Business Support Home** y el
  estado de salud del numero. Puede existir una restriccion o un problema con
  los datos de registro; el codigo por si solo no identifica la causa.
- La ventana de 24 horas aplica a mensajes libres enviados por API, no al
  envio manual desde WhatsApp Business. El envio actual de ITONE es texto:
  el envio de plantillas fuera de esa ventana no esta implementado aqui.
- El historial excluye grupos. Meta limita los IDs de adjuntos historicos a
  mensajes de los ultimos 14 dias. ITONE importa textos, captions y marcadores
  de medios; no descarga ni reproduce esos adjuntos.
- Los contactos sin telefono se conservan por el ID de usuario de Meta
  (BSUID), scoped a la cuenta empresarial. El envio actual requiere que Meta
  comparta el telefono del destinatario; no se inventa un numero.
- Las credenciales estan protegidas por permisos de columnas y se usan solo
  en backend. No se ha agregado un sistema de rotacion o cifrado aplicativo.
- Si la empresa desconecta la plataforma desde WhatsApp Business, usa
  **Validar conexion con Meta** para detectar que Meta ya no confirma
  coexistencia. No se ha agregado procesamiento de `account_update`.

## Publicar la web

El workflow [deploy.yml](../.github/workflows/deploy.yml) compila Flutter y
publica en Cloudflare Pages al hacer push a `main`. Sus secretos de GitHub son
`SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `CLOUDFLARE_API_TOKEN` y
`CLOUDFLARE_ACCOUNT_ID`. El proyecto de Pages configurado es `itone-frontend`.

Publicar en Cloudflare no ejecuta migraciones ni despliega Edge Functions.
Completa los pasos de Supabase por separado para activar la nueva conexion.

## Validacion local

```powershell
flutter analyze
flutter test
flutter build web --release
node --experimental-strip-types --test supabase\functions\_shared\whatsapp_webhook.test.ts test\whatsapp_signup_test.js
deno check supabase\functions\connect-whatsapp-coexistence\index.ts supabase\functions\whatsapp-webhook\index.ts supabase\functions\send-whatsapp-message\index.ts supabase\functions\validate-whatsapp-integration\index.ts
deno test --no-lock --allow-read --allow-env supabase\tests\whatsapp_coexistence_test.ts
```

La prueba SQL utiliza PostgreSQL en memoria (PGlite), sin tocar Supabase remoto.
La conexion real, permisos y entrega se deben probar con una app de Meta aprobada
y un numero elegible; las pruebas locales no sustituyen esa verificacion.
