# PET CONECTA — versión corregida

Aplicación Flutter + Supabase para mascotas, adopciones, avisos de mascotas perdidas/encontradas, NOVIO/A, comunidad, veterinarias, PET SHOP, servicios y administración en Argentina.

## Estructura
- `mobile/`: aplicación Flutter.
- `supabase/migrations/`: migraciones SQL del proyecto.
- `REVISION_Y_PUESTA_EN_MARCHA.txt`: alcance, límites de validación y orden de instalación.

## Cambios incluidos en esta revisión
- NOVIO/A: consulta una vista que no expone identificadores de propietarios, teléfonos ni direcciones; incorpora filtros por especie, sexo y texto, y oculta mascotas a las que ya se envió un "Me gusta".
- Veterinarias, PET SHOP y servicios: directorio propio de establecimientos aprobados; registro con provincia/localidad, contacto, horarios y servicios/productos individuales; edición y eliminación de registros aún pendientes o rechazados.
- Turnos veterinarios: la solicitud se guarda en Supabase y después permite continuar por WhatsApp; el establecimiento puede revisar y actualizar el estado.
- Adopciones: se mantienen publicación, edición y eliminación por el titular.
- Mascotas perdidas/encontradas: se incorporan edición, eliminación y marcado como resuelto por el titular.
- Seguridad: se restringe la lectura general de perfiles y mascotas; NOVIO/A consume una vista pública limitada.
- Panel: conteos mediante una función de servidor, sin descargar todas las filas.
- Errores visibles en castellano y versión `0.2.1+4`.

## Configuración
En PowerShell, dentro de `mobile`:

```powershell
$env:Path = "$env:USERPROFILE\Desktop\flutter\bin;$env:Path"
flutter pub get
flutter analyze
flutter test
flutter build apk --debug --dart-define="SUPABASE_URL=$env:SUPABASE_URL" --dart-define="SUPABASE_PUBLISHABLE_KEY=$env:SUPABASE_PUBLISHABLE_KEY"
```

No guardar `service_role` en la app. Usar únicamente la publishable/anon key del proyecto.

## Migración 006
La migración `006_seguridad_y_compatibilidad.sql` está preparada para el esquema inicial que contiene `profiles`, `pets`, `businesses`, `business_services`, `adoptions`, `lost_found_reports`, `community_posts` y `platform_admins`, con las migraciones 003, 004 y 005 aplicadas.

**No ejecutar a ciegas en una base cuyo esquema no fue verificado.** La migración incluye una comprobación previa de tablas y se cancela si falta alguna. Ejecutarla una sola vez desde Supabase → SQL Editor, luego de confirmar que las migraciones 003, 004 y 005 ya están aplicadas. Revisar el resultado completo antes de continuar.

## Alcance que requiere validación en el entorno real
Esta entrega contiene código fuente y SQL; no incluye un APK firmado para distribución. El entorno de trabajo usado para preparar esta revisión no dispone de Flutter/Dart ni de conexión a la base Supabase, por lo que `flutter analyze`, `flutter test`, compilación APK, políticas activas y operaciones reales de guardado no pudieron ejecutarse aquí. Deben validarse en el proyecto local antes de publicar.
