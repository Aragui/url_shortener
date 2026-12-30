# URL Shortener (Dart + Shelf)

Servicio acortador de URLs construido en **Dart** usando [`shelf`](https://pub.dev/packages/shelf) y [`shelf_router`](https://pub.dev/packages/shelf_router), estructurado bajo una **arquitectura en capas / hexagonal** para mantener desacoplado el dominio de la capa HTTP y la persistencia.

## Características

- **Códigos cortos seguros en Base62** (7 caracteres generados con `Random.secure()`) con reintentos ante colisiones.
- **Persistencia desacoplada** con adaptadores para **PostgreSQL** (`PostgresUrlRepository` con pool de conexiones y migraciones SQL) y almacenamiento **en memoria** (`InMemoryUrlRepository`).
- **Expiración opcional (TTL)** por enlace (`410 Gone` al expirar) y purga periódica de enlaces expirados con ventana de retención configurable.
- **Redirección `302 Found`** con `Cache-Control: no-store` para contabilizar clics y respetar expiraciones.
- **Estadísticas por enlace** (fecha de creación, expiración y contador de clics).
- **Validación de entrada, límites de payload y manejo centralizado de errores** en JSON.
- **Listo para Docker** mediante compilación AOT y cierre limpio (`SIGINT`/`SIGTERM`).

---

## Arquitectura y estructura del proyecto

Las dependencias apuntan hacia adentro: `http/` e `infrastructure/` dependen de `domain/`, nunca al revés.

```text
bin/
  server.dart                           # Composition root (env vars, DI y arranque HTTP)
lib/
  url_shortener.dart                    # Barrel con exportaciones del paquete
  src/
    domain/                             # Entidades puras, puertos y errores (sin shelf ni JSON)
      entities/
        short_url.dart
      errors/
        url_shortener_exception.dart
      repositories/
        url_repository.dart
      services/
        code_generator.dart
    application/                        # Casos de uso / lógica de aplicación
      url_shortener_service.dart
    infrastructure/                     # Adaptadores concretos
      generators/
        base62_code_generator.dart
      repositories/
        in_memory_url_repository.dart
        postgres_url_repository.dart
    http/                               # Capa web (Shelf)
      dtos/
        create_short_url_request.dart
        short_url_response.dart
      handlers/
        url_handlers.dart
      middlewares/
        error_handler_middleware.dart
      router.dart
migrations/                             # Migraciones SQL para PostgreSQL
  001_create_urls.up.sql
  001_create_urls.down.sql
test/
  infrastructure_and_domain_test.dart   # Pruebas de dominio, generador y repo en memoria
  postgres_url_repository_test.dart     # Pruebas unitarias y de integración de PostgresUrlRepository
  url_shortener_service_test.dart       # Pruebas unitarias de casos de uso
  server_test.dart                      # Pruebas de integración del pipeline HTTP
```

---

## Requisitos

- [Dart SDK](https://dart.dev/get-dart) `^3.14.2` (o Docker).
- [PostgreSQL](https://www.postgresql.org/) *(opcional, requerido si usas `PostgresUrlRepository`)*.

## Variables de entorno

| Variable | Por defecto | Descripción |
| :--- | :--- | :--- |
| `PORT` | `8080` | Puerto donde escucha el servidor HTTP (`1`–`65535`). |
| `BASE_URL` | *(derivada del request)* | URL pública base (`http`/`https`) usada para construir el campo `short_url` y prevenir bucles de redirección (ej. `https://sho.rt`). |
| `DATABASE_URL` | *(opcional — usa memoria)* | URL de conexión a PostgreSQL (`postgresql://user:pass@host:5432/db?sslmode=disable`). Si se define, el servidor usa `PostgresUrlRepository`; si se omite, usa `InMemoryUrlRepository`. |
| `CLEANUP_INTERVAL_SECONDS` | `600` | Intervalo en segundos (`>= 1`) para ejecutar la purga periódica de enlaces expirados. |
| `EXPIRED_RETENTION_SECONDS` | `3600` | Tiempo en segundos (`>= 0`) que se conserva un enlace expirado antes de purgarlo para seguir devolviendo `410 Gone`. |

---

## Ejecución

### Con Dart SDK

```bash
dart pub get
dart run bin/server.dart
```

Con variables de entorno personalizadas (y PostgreSQL):

```bash
PORT=3000 \
BASE_URL=https://sho.rt \
DATABASE_URL="postgresql://user:password@localhost:5432/url_shortener?sslmode=disable" \
  dart run bin/server.dart
```

### Con Docker

```bash
docker build -t url_shortener .
docker run --rm -p 8080:8080 -e BASE_URL=http://localhost:8080 url_shortener
```

---

## Referencia de la API

### 1. Estado del servicio

`GET /health`

```bash
curl http://localhost:8080/health
```

Respuesta (`200 OK`):

```json
{
  "status": "ok"
}
```

### 2. Acortar una URL

`POST /urls`

Cuerpo JSON (máximo `8 KB`):
- `url` *(string, obligatorio)*: URL destino con esquema `http` o `https` (máximo `2048` caracteres).
- `ttl_seconds` *(int, opcional)*: tiempo de vida en segundos (entero positivo).

```bash
curl -X POST http://localhost:8080/urls \
  -H "Content-Type: application/json" \
  -d '{"url": "https://dart.dev/guides", "ttl_seconds": 3600}'
```

Respuesta (`201 Created`):

```json
{
  "code": "aB3x9Kq",
  "short_url": "http://localhost:8080/aB3x9Kq",
  "original_url": "https://dart.dev/guides",
  "created_at": "2026-12-09T18:30:00.000Z",
  "expires_at": "2026-12-09T19:30:00.000Z",
  "clicks": 0
}
```

### 3. Redirigir a la URL original

`GET /<code>`

```bash
curl -i http://localhost:8080/aB3x9Kq
```

Respuesta (`302 Found`):

```http
HTTP/1.1 302 Found
location: https://dart.dev/guides
cache-control: no-store
```

### 4. Consultar estadísticas

`GET /urls/<code>/stats`

```bash
curl http://localhost:8080/urls/aB3x9Kq/stats
```

Respuesta (`200 OK`):

```json
{
  "code": "aB3x9Kq",
  "short_url": "http://localhost:8080/aB3x9Kq",
  "original_url": "https://dart.dev/guides",
  "created_at": "2026-12-09T18:30:00.000Z",
  "expires_at": "2026-12-09T19:30:00.000Z",
  "clicks": 1
}
```

### Códigos de error

Todas las respuestas de error devuelven JSON con la estructura `{"error": "<mensaje>"}`:

| Código HTTP | Causa |
| :--- | :--- |
| `400 Bad Request` | JSON inválido, campos faltantes, URL demasiado larga, esquema no permitido (`http`/`https`) o bucle al propio dominio. |
| `404 Not Found` | El código corto o la ruta solicitada no existe. |
| `410 Gone` | El enlace corto expiró según su TTL (dentro de la ventana de retención). |
| `413 Payload Too Large` | El cuerpo de la petición excede el tamaño máximo permitido (`8 KB`). |
| `503 Service Unavailable` | No fue posible generar un código único tras los reintentos configurados. |
| `500 Internal Server Error` | Error inesperado del servidor. |

---

## Persistencia y PostgreSQL

El proyecto implementa el puerto `UrlRepository` con dos adaptadores en `lib/src/infrastructure/repositories/`, seleccionados automáticamente en `bin/server.dart`:

- **`PostgresUrlRepository`**: se activa cuando se configura `DATABASE_URL`. Basado en [`postgres`](https://pub.dev/packages/postgres) con pool de conexiones (`Pool`), inserción atómica sin colisiones (`ON CONFLICT (code) DO NOTHING`), incremento atómico de clics (`UPDATE ... RETURNING`) y purga de enlaces expirados (`purgeExpired`).
- **`InMemoryUrlRepository`**: fallback automático cuando `DATABASE_URL` no está definida. Es útil para desarrollo rápido y pruebas, pero los enlaces se pierden al reiniciar el proceso.

### Migraciones SQL

El esquema de base de datos se gestiona mediante los archivos versionados en `migrations/`:

- `migrations/001_create_urls.up.sql`: crea la tabla `urls` (`code`, `original_url`, `created_at`, `expires_at`, `clicks`), sus restricciones `CHECK` y el índice parcial `idx_urls_expires_at`.
- `migrations/001_create_urls.down.sql`: elimina el índice y la tabla `urls`.

Aplicar o revertir migraciones con `psql`:

```bash
# Aplicar migración
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 --single-transaction -f migrations/001_create_urls.up.sql

# Revertir migración
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 --single-transaction -f migrations/001_create_urls.down.sql
```

Los archivos también siguen la convención `*.up.sql` / `*.down.sql` compatible con herramientas como [`golang-migrate`](https://github.com/golang-migrate/migrate).

#### ¿Cuándo ejecutar las migraciones?

- **Producción (recomendado):** ejecútalas como un paso explícito de despliegue (job pre-deploy) *antes* de arrancar la nueva versión de la aplicación. Así evitas condiciones de carrera entre múltiples réplicas y mantienes separados los permisos DDL del usuario de la app.
- **Desarrollo local con Docker:** puedes aplicarlas manualmente con `psql`, usar un servicio de migración en `docker-compose`, o montar `migrations/001_create_urls.up.sql` en `/docker-entrypoint-initdb.d/` del contenedor de PostgreSQL *(ten en cuenta que Docker solo ejecuta `initdb.d` la primera vez que se crea el volumen de datos)*.
- **Pruebas o instancia única:** `PostgresUrlRepository` expone `ensureSchema()` (y el parámetro `ensureSchema: true` en `connect` / `connectFromUrl`) para crear la tabla inicial de forma idempotente; para evoluciones futuras del esquema (`ALTER TABLE`), usa siempre migraciones versionadas.

### Uso de `PostgresUrlRepository`

Puedes conectar el repositorio por URL de conexión o mediante parámetros explícitos en `bin/server.dart`:

```dart
import 'package:postgres/postgres.dart';
import 'package:url_shortener/url_shortener.dart';

// Opción 1: desde una URL de conexión (recomendado en producción)
final repository = await PostgresUrlRepository.connectFromUrl(
  'postgresql://user:password@localhost:5432/url_shortener?sslmode=disable',
);

// Opción 2: con parámetros explícitos
final repository = await PostgresUrlRepository.connect(
  host: 'localhost',
  port: 5432,
  database: 'url_shortener',
  username: 'user',
  password: 'password',
  sslMode: SslMode.disable, // Usar SslMode.verifyFull en producción
  maxConnections: 10,
);
```

Al apagar el servidor (`SIGINT`/`SIGTERM`), cierra el pool con `await repository.close()`.

---

## Pruebas y calidad de código

```bash
# Formatear código
dart format bin lib test

# Análisis estático
dart analyze --fatal-infos

# Ejecutar pruebas
dart test
```
