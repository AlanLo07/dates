# dates

A new Flutter project.

## Presentacion de aniversario

La tarjeta **Nuestro aniversario** del inicio abre un album conectado a los
recuerdos del calendario. Cada foto genera un momento; los recuerdos sin foto
conservan su texto. Se ordenan por fecha y se pueden recargar desde la pantalla.
Los errores de red o fechas invalidas muestran un aviso y permiten reintentar.

- Incluye una linea del tiempo cronologica de recuerdos y eventos importantes,
  agrupada por ano y filtrable por tipo. Cada recuerdo aparece una sola vez,
  aunque tenga varias fotos. No incluye cartas ni citas. Marca los hitos de hoy
  y los futuros; alterna tarjetas en escritorio y usa un eje lateral en movil.
  La carga reutiliza la cache de eventos para obtener ambos tipos con un GET.
- El album en cuadricula permanece al final y muestra las fotos de los
  recuerdos del calendario; permite ampliarlas y muestra un estado vacio.
- La fecha compartida con el contador de inicio se configura en
  `lib/utils/anniversary_progress.dart` (`relationshipStartDate`).
- No se fija "3 anos": muestra anos y meses cumplidos, dias reales de calendario
  (incluye bisiestos) y el siguiente aniversario mensual. Se actualiza cada
  minuto y al volver a la app. Para dias 29/30/31, los meses cortos usan su
  ultimo dia sin modificar el dia original de los siguientes meses.
- `AnniversaryPresentation` recibe `startDate` y un `List<AnniversaryMoment>`
  dinamico con `date`, `title`, `description`, `imageUrl` y `emoji`.
  `AnniversaryMoment.fromRecuerdos` adapta los datos existentes y todas sus fotos.
  El parametro `timeline` recibe `List<AnniversaryTimelineEntry>`;
  `fromCalendar` combina solo recuerdos y eventos con fechas validas.
- Paleta configurable con `AnniversaryPalette`: fondo `#F6F1E9`, papel
  `#FFFCF7`, tinta `#342B27`, terracota `#92583F`, oliva `#58634B`.
- Incluye swipe tactil/mouse, flechas, parallax, fade-in y escala; respeta
  la preferencia del sistema para reducir animaciones. En pantallas anchas
  muestra foto y texto lado a lado; en movil los apila y el texto tiene scroll.
- Musica opcional: pasar `musicUrl` al widget con una URL HTTPS directa de audio
  autorizado (no un enlace de Spotify). No hay pista predeterminada ni autoplay.
  El boton inicia/pausa, repite la pista y el audio se detiene al salir; se
  pausa al pasar la app a segundo plano. En web el servidor de fotos/audio
  debe permitir el origen mediante CORS.

Validacion enfocada:

```cmd
flutter test test/anniversary_test.dart
flutter analyze lib/models/anniversary_moment.dart lib/models/anniversary_timeline_entry.dart lib/utils/anniversary_progress.dart lib/screens/anniversary lib/widgets/anniversary
```

## Regalos sorpresa

Desde **Nuestro aniversario**, el boton de regalo de la barra superior abre
el listado independiente de **Regalos sorpresa**. Ambos integrantes pueden
crear, editar, eliminar y abrir los regalos; la apertura se comparte.

- Base: `ApiConfig.baseUrl` + `/regalos-sorpresa`, sin duplicar barras.
  El cliente reutiliza el JWT y la renovacion de la sesion existentes.
  No envia identidad, IDs generados, campos de estado ni `type: carta`.
- GET recibe arrays directos y objetos directos. No se cachean ni persisten
  respuestas o borradores; el servidor debe responder `Cache-Control: no-store`.
  Al cerrar la sesion se limpia el estado y se cierran las pantallas de regalos.
- Se pueden guardar mensaje, imagen, instrucciones, enlace HTTPS y cancion
  (HTTPS o `spotify:track:ID`). El titulo y la pista son publicos.
- Las fechas se conservan como `dd-mm-yyyy`. Crear o reprogramar requiere un
  dia futuro en Ciudad de Mexico; el formulario usa UTC-6, sin horario de
  verano desde 2022, para esa validacion. El servidor sigue siendo la autoridad.
  Un regalo abierto no permite cambiar su fecha.
- Solo `bloqueado && canOpen` muestra **Abrir regalo**. PATCH `/{id}/abrir`
  reemplaza el estado con la respuesta; llegar a la fecha no revela nada.
  Se consulta cada minuto mientras la pantalla esta activa, al volver a la app,
  al abrir el detalle y al regresar del formulario. Hay actualizacion manual.
- Editar un regalo bloqueado no precarga sus secretos ni los envia vacios:
  cada reemplazo/eliminacion de contenido requiere activarlo expresamente.
  PUT envia solo cambios y la ultima version consultada. Ante 409 se consulta
  el regalo y se conserva el formulario hasta una reconciliacion explicita,
  sin reenvio automatico.
- Guardar se deshabilita durante la solicitud. Si POST no tiene un resultado
  confirmado, exige consultar el listado antes de permitir un reintento
  explicito, porque el endpoint no tiene idempotencia.
- Eliminar pide confirmacion y solo retira el regalo tras un DELETE 200 valido.
  Errores HTTP (incluidos 403/404/409/503), de red y de contrato se muestran;
  un listado fallido no se convierte en una lista vacia.
- Subir imagen reutiliza `UploadService.pickAndUpload(sensitive: true)`, sin
  registrar nombres, URLs, cuerpos ni errores con detalles privados. Solicita
  la URL firmada con JWT y sube a S3 sin JWT; guarda solo la URL final.
  El bucket es publico: conocer la URL permite acceder al archivo aun si el
  regalo esta bloqueado. No usar para material confidencial.

El backend/SAM debe desplegar estas rutas y permitir por CORS los metodos
GET/POST/PUT/DELETE/PATCH y los headers Authorization/Content-Type. Esta
integracion no despliega AWS ni afirma disponibilidad del endpoint remoto.

Validacion enfocada:

```cmd
flutter test test/surprise_gifts_test.dart test/surprise_gifts_widget_test.dart
flutter analyze lib/models/surprise_gift.dart lib/services/surprise_gifts_service.dart lib/services/upload_service.dart lib/screens/anniversary
```

## Nuestro armario

El armario compartido se conecta a la API independiente `WardrobeApi`; su URL
se configura al compilar Flutter Web con
`--dart-define=WARDROBE_API_BASE_URL=https://<url-de-wardrobe-api>`.
No se reutiliza por defecto la URL de Citas. Sin esta variable, la pantalla
muestra un error de configuracion y no envia solicitudes.
La infraestructura también debe incluir el origen real de la app en
`WardrobeAllowedOrigins` y habilitar los headers API y CORS de S3 definidos
por el backend.

- El cliente reutiliza la sesion Dates para API Gateway. La subida directa a
  S3 se hace sin reenviar el JWT y solo con los headers del permiso temporal.
- Los metadatos de prendas se consultan por paginas; los filtros múltiples
  viajan como valores separados por comas. Las mutaciones incluyen
  `Idempotency-Key`; editar y eliminar incluyen `If-Match` con la version.
- Las imágenes se seleccionan como JPEG, PNG o WebP hasta 5 MiB. El backend
  valida y procesa la imagen. Flutter solicita URLs autorizadas al backend y
  no las guarda en almacenamiento persistente.
- Según la decisión del backend, las imágenes finales son públicas: cualquiera
  que conozca su URL puede conservar una copia y la eliminación no revoca
  copias externas.
- La generación aleatoria se ejecuta en Flutter y requiere superior, inferior
  y calzado, o prenda de una pieza y calzado. Abrigo y accesorios son opcionales;
  el generador no analiza compatibilidad estética ni guarda historial.

Validacion enfocada:

```cmd
flutter test test/wardrobe_test.dart
flutter analyze lib/models/wardrobe_item.dart lib/services/wardrobe_service.dart lib/utils/wardrobe_outfit_generator.dart lib/screens/wardrobe
```

## Checklists de las citas

Al crear o editar una cita en el calendario se puede seleccionar un checklist
existente, crear uno nuevo con titulo e items o dejarla sin checklist.
La creacion de la cita y su nueva lista se envia en una sola solicitud a
`POST /citas`; al editar se utiliza `PUT /citas/{id}`.

- Las citas guardan `checklistId`; el detalle se carga desde `/checklists/{id}`.
- Cambiar items o reiniciar una lista afecta a todas las citas vinculadas.
- Desvincular una lista o eliminar la cita no elimina el checklist.
- Una lista eliminada muestra un aviso y puede reemplazarse o desvincularse
  desde la edicion de la cita.
- Las listas antiguas se siguen mostrando y se conservan al editar otros
  campos. Elegir "Crear nuevo checklist" permite migrar sus items, convirtiendo
  `incluido` a `comprado` sin perder su estado.
- Si no se cambia el vinculo, el PUT omite ambos campos de checklist. La
  respuesta parcial del servidor se combina con los datos del evento y se
  conserva el `checklistId` confirmado, incluido `null`.

Comprobaciones locales:

```cmd
flutter test test/fecha_model_test.dart test/events_service_test.dart
flutter analyze lib/models/fecha.dart lib/services/events.dart lib/services/checklists_service.dart lib/screens/calendar lib/screens/checklist/checklist_detail_screen.dart
```

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Diagnostico: metas de ahorro y retos mensuales

### Metas de ahorro en web

La app envia `POST /finances/metas`, no `OPTIONS`. El navegador genera el
preflight `OPTIONS` por los headers `Authorization`, `Content-Type` (JSON) e
`Idempotency-Key`. No se debe quitar la autenticacion ni la idempotencia para
evitarlo. Ejemplo de body:

```json
{
  "name": "Viaje",
  "targetAmount": 15000,
  "priority": 1
}
```

`priority` y `bodaId` son opcionales. Se espera HTTP `201`.

Si solo aparece `OPTIONS 204` y nunca el `POST`, revisar en DevTools la consola
y los headers de respuesta del preflight. El `204` no basta para aprobar CORS.
La API debe permitir el origen real de la app y responder, como minimo:

```http
Access-Control-Allow-Origin: <origen real de la app>
Access-Control-Allow-Methods: POST, OPTIONS
Access-Control-Allow-Headers: Authorization, Content-Type, Idempotency-Key
```

Conservar tambien los otros metodos y headers que use la API. El preflight no
debe exigir bearer token. La respuesta al POST, incluidos los errores, tambien
debe incluir `Access-Control-Allow-Origin`. Para leer los identificadores AWS
desde los logs web, exponerlos con
`Access-Control-Expose-Headers: x-amzn-requestid, x-amz-apigw-id`.

### Propuesta personalizada del reto del mes

Solicitud usada para el ejemplo reportado:

```http
POST /monthly-challenges/current/proposals
Authorization: Bearer <token de sesion>
Content-Type: application/json; charset=UTF-8
```

```json
{
  "source": "custom",
  "title": "Cocinar algo nuevo",
  "description": "Vamos a probar una nueva receta para ver que tal sale",
  "category": "diversion"
}
```

Flujo:

1. El formulario recorta titulo y descripcion y valida que no esten vacios.
2. `MonthlyChallengesService.proposeCustom` serializa esos cuatro campos.
3. El cliente compartido obtiene el token, agrega `Authorization` y envia POST.
	Si recibe `401`, intenta renovar la sesion y reenvia una vez.
4. El servicio acepta `200` o `201`, interpreta `MonthlyChallengeState` y la
	pantalla actualiza su estado con la respuesta. Proponer no es votar ni
	completar el reto.
5. Ante error HTTP se propaga `MonthlyChallengesApiException`; un `409` provoca
	una recarga del estado en la pantalla. Una respuesta de error no JSON
	conserva el status HTTP en lugar de ocultarlo con un error de parseo.

Los logs usan semaforos: entrada, estructura/tipos/longitudes de campos,
autenticacion, envio, status HTTP, tiempo transcurrido, request ID de AWS
(si esta disponible) e interpretacion del estado. No imprimen tokens, valores
de headers, texto personal ni cuerpos de respuesta. Buscar las etiquetas
`[AuthenticatedHttpClient]` y `[MonthlyChallengesService]` en la consola.
Si no hay respuesta HTTP accesible en web, revisar CORS; ese log por si solo
no distingue CORS de una desconexion o un fallo de red.
