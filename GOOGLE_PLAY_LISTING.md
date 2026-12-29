# Google Play — ficha y checklist de PET CONECTA

## Datos técnicos preparados

- Nombre de la aplicación: PET CONECTA
- Versión de preparación: 0.2.4 (versionCode 9)
- Paquete Android conservado para compatibilidad con instalaciones directas anteriores: `com.example.pet_conecta`
- Target API: 36 (Android 16)
- Archivo para Google Play: `app-release.aab` (firmado con la clave de carga)
- Archivo para descarga directa: `app-release.apk`
- Correo de contacto: petconecta7@gmail.com
- Política de privacidad: https://github.com/gomezdiegomanu-del/Pet-Conecta/blob/main/privacy.html
- Solicitud web de eliminación de cuenta: https://github.com/gomezdiegomanu-del/Pet-Conecta/blob/main/delete-account.html
- Términos y reglas de la comunidad: https://github.com/gomezdiegomanu-del/Pet-Conecta/blob/main/terms.html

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
- Icono de tienda de 512 × 512 px.
- Gráfico de funciones de 1024 × 500 px.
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
