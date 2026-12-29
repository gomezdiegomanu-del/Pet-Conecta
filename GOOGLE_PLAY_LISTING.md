# Google Play — ficha y checklist de PET CONECTA

## Datos técnicos preparados

- Nombre de la aplicación: PET CONECTA
- Versión de preparación: 0.2.4 (versionCode 9)
- Paquete Android conservado para compatibilidad con instalaciones directas anteriores: `com.example.pet_conecta`
- **Decisión pendiente antes del primer envío a Play:** `com.example.pet_conecta` tiene formato de identificador de ejemplo. Conviene elegir un ID definitivo de marca antes del primer envío a Play; después de publicar, Google Play no permite cambiarlo como si fuera una actualización. Si lo cambiamos ahora, las instalaciones APK anteriores deberán instalar la nueva app por separado.
- Target API: 36 (Android 16)
- Archivo para Google Play: `app-release.aab` (firmado con la clave de carga)
- Archivo para descarga directa: `app-release.apk`
- Correo de contacto: petconecta7@gmail.com
- Política de privacidad: https://gomezdiegomanu-del.github.io/Pet-Conecta/privacy.html
- Solicitud web de eliminación de cuenta: https://gomezdiegomanu-del.github.io/Pet-Conecta/delete-account.html
- Términos y reglas de la comunidad: https://gomezdiegomanu-del.github.io/Pet-Conecta/terms.html

## Texto propuesto para la ficha

### Nombre
PET CONECTA

### Descripción breve
Conectá mascotas, familias, adopciones y servicios en Argentina.

### Descripción completa
PET CONECTA es una comunidad argentina creada para conectar mascotas, familias, organizaciones y personas que trabajan por el bienestar animal.

Desde una sola aplicación podés:
- Crear tu perfil y registrar a tus mascotas.
- Conocer publicaciones de adopción responsable.
- Compartir avisos de mascotas perdidas o encontradas.
- Explorar NOVIO/A, un espacio de conexiones entre mascotas.
- Participar en Comunidad y compartir experiencias.
- Encontrar veterinarias, PET SHOP y servicios para mascotas.
- Consultar anuncios de comercios y propuestas locales.

PET CONECTA ofrece herramientas para compartir información y facilitar conexiones. Las publicaciones son responsabilidad de sus autores. Verificá la información y las condiciones antes de concretar una adopción, contratar un servicio o contactar a un comercio.

La aplicación no reemplaza la consulta veterinaria profesional ni los servicios de emergencia.

Sumate a PET CONECTA. Un mundo para ellos.

## Resumen preliminar para Seguridad de los datos

Confirmar estas respuestas contra la compilación final antes de enviar el formulario:

- **Información personal:** correo electrónico y contraseña de acceso (gestionados por Supabase Auth), nombre, teléfono y ciudad/provincia cuando el usuario los proporciona.
- **Fotos y videos:** fotografías de mascotas y medios que el usuario adjunta a publicaciones o avisos.
- **Contenido generado por usuarios:** publicaciones de Comunidad, adopciones, avisos de mascotas perdidas/encontradas, fichas de mascotas y comercios.
- **Actividad en la aplicación:** impresiones y clics de campañas comerciales, con un identificador aleatorio de sesión; también denuncias y bloqueos que el usuario inicia.
- **Ubicación precisa del dispositivo:** la configuración Android actual no declara permisos de ubicación; se usan datos de ciudad/provincia escritos por el usuario y ubicaciones de establecimientos cuando se cargan.
- **Proveedores:** Supabase procesa autenticación, base de datos y almacenamiento; el proveedor de correo envía mensajes transaccionales. WhatsApp y otros sitios solo se abren si el usuario toca sus enlaces.
- **Publicidad:** la aplicación muestra anuncios de comercios gestionados por PET CONECTA y registra métricas internas; no se identificó un SDK de red publicitaria de terceros en las dependencias Flutter actuales.
- **Eliminación:** la cuenta puede eliminarse desde el perfil y existe una página web pública para iniciar la solicitud.

## Declaraciones que deben completarse en Play Console

- Contiene anuncios: **Sí** (la app muestra campañas y anuncios comerciales dentro de la aplicación).
- Acceso a la app: requiere cuenta; proporcionar a Google una cuenta de revisión funcional y sus instrucciones.
- Seguridad de los datos: declarar correo, nombre, teléfono, ciudad/provincia, contenido publicado, fotografías y actividad/interacciones de anuncios según el comportamiento real de la versión final.
- Eliminación de cuenta: indicar la URL pública de eliminación y verificar que la opción dentro de la app funcione.
- Clasificación de contenido: completar el cuestionario según todas las funciones reales.
- Público objetivo: confirmar la audiencia antes de completar la declaración.
- Permisos: explicar el acceso a fotografías cuando el usuario elige adjuntar una imagen.
- Política de privacidad: confirmar que la URL abre públicamente y coincide con el comportamiento de la aplicación.

## Material gráfico pendiente

Google Play requiere recursos gráficos de tienda, no solo el icono de Android:
- Icono de tienda de 512 × 512 px: preparado en `store_assets/play-store-icon-512.png`.
- Gráfico de funciones de 1024 × 500 px: pendiente.
- Capturas reales de teléfonos Android que muestren las funciones principales.
- Opcionalmente, capturas para tabletas si se decide admitir y promocionar ese formato.

No se deben usar capturas simuladas que no representen la versión publicada.

## Pruebas y publicación

- Ejecutar la compilación final y descargar el AAB desde GitHub Releases.
- Probar instalación, registro, confirmación de correo, recuperación de contraseña y eliminación de cuenta.
- Probar denuncias, bloqueo y desbloqueo de usuarios, y revisión de denuncias desde Administración.
- Probar módulos, navegación, carga de fotos y enlaces externos.
- Cargar el AAB en una pista de prueba de Play Console y resolver los avisos de revisión.
- Si la cuenta de desarrollador es personal y fue creada después del 13/11/2023, cumplir la prueba cerrada de al menos 12 testers durante 14 días continuos y solicitar acceso a producción.
- Completar la ficha, enviar a revisión y esperar aprobación de Google Play.

La publicación en producción requiere que el titular de la cuenta de Play Console complete los pasos y acepte las declaraciones que solo él puede confirmar.
