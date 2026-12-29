# PET CONECTA — versión 0.2.4

Aplicación Android desarrollada con Flutter y Supabase para conectar familias, mascotas, organizaciones y prestadores de servicios en Argentina.

## Módulos

- Registro, inicio de sesión y recuperación de contraseña.
- Perfil personal y fichas de mascotas.
- Adopciones.
- Mascotas perdidas y encontradas.
- NOVIO/A (perfiles y conexiones entre mascotas).
- Comunidad, con herramientas para denunciar contenido y bloquear usuarios.
- Directorio de veterinarias, PET SHOP y servicios.
- Notificaciones internas de cuenta y solicitudes.
- Administración, moderación y campañas de anuncios.
- Métricas internas de campañas.

## Android

- Versión: `0.2.4+9`.
- Identificador de aplicación conservado para permitir actualizar instalaciones directas existentes: `com.example.pet_conecta`.
- Nivel de API objetivo: Android 16 / API 36.
- La compilación de GitHub Actions genera APK firmado para descarga directa y AAB firmado para Google Play.
- Firma de carga: keystore de publicación almacenado en GitHub Actions Secrets. No guardar el keystore ni contraseñas en el repositorio.

## Compilar localmente

Desde la carpeta `mobile`:

```powershell
flutter pub get
flutter analyze
flutter test
flutter build apk --release --dart-define="SUPABASE_URL=$env:SUPABASE_URL" --dart-define="SUPABASE_PUBLISHABLE_KEY=$env:SUPABASE_PUBLISHABLE_KEY"
flutter build appbundle --release --dart-define="SUPABASE_URL=$env:SUPABASE_URL" --dart-define="SUPABASE_PUBLISHABLE_KEY=$env:SUPABASE_PUBLISHABLE_KEY"
```

La aplicación debe recibir únicamente la clave pública `SUPABASE_PUBLISHABLE_KEY`. Nunca incluir `service_role`, claves secretas ni credenciales de administración en el cliente.

## Publicaciones automáticas

El workflow `.github/workflows/android-release.yml` valida dependencias, analiza código, ejecuta pruebas, verifica la firma, compila APK y AAB, y publica ambos archivos en GitHub Releases cuando el proceso termina correctamente.

## Información legal

- [Política de privacidad](privacy.html)
- [Términos y normas de la comunidad](terms.html)
- [Solicitud de eliminación de cuenta y datos](delete-account.html)

## Preparación para Google Play

Antes de enviar la aplicación a producción, completar en Play Console la ficha de tienda, capturas reales, icono y gráfico promocional, clasificación de contenido, público objetivo, declaración de anuncios, Seguridad de los datos, acceso para revisores y pruebas requeridas por el tipo de cuenta. Subir el archivo AAB generado por el workflow, no el APK.

La publicación y aprobación final dependen de la cuenta del desarrollador y de la revisión de Google Play.
