# URL Shortener (Dart + Shelf)

Servicio acortador de URLs construido en **Dart** usando [`shelf`](https://pub.dev/packages/shelf) y [`shelf_router`](https://pub.dev/packages/shelf_router), estructurado bajo una **arquitectura en capas / hexagonal** para mantener desacoplado el dominio de la capa HTTP y la persistencia.

## Características

- **Códigos cortos seguros en Base62** (7 caracteres generados con `Random.secure()`) con reintentos ante colisiones.
- **Expiración opcional (TTL)** por enlace (`410 Gone` al expirar) y purga periódica en memoria con ventana de retención configurable.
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
    http/                               # Capa web (Shelf)
      dtos/
        create_short_url_request.dart
        short_url_response.dart
      handlers/
        url_handlers.dart
      middlewares/
        error_handler_middleware.dart
      router.dart
test/
  url_shortener_service_test.dart       # Pruebas unitarias de casos de uso
  server_test.dart                      # Pruebas de integración del pipeline HTTP
```

---

## Requisitos

- [Dart SDK](https://dart.dev/get-dart) `^3.14.2` (o Docker).

## Variables de entorno

| Variable | Por defecto | Descripción |
| :--- | :--- | :--- |
| `PORT` | `8080` | Puerto donde escucha el servidor HTTP (`1`–`65535`). |
| `BASE_URL` | *(derivada del request)* | URL pública base (`http`/`https`) usada para construir el campo `short_url` y prevenir bucles de redirección (ej. `https://sho.rt`). |
| `CLEANUP_INTERVAL_SECONDS` | `600` | Intervalo en segundos (`>= 1`) para ejecutar la purga periódica de enlaces expirados en memoria. |
| `EXPIRED_RETENTION_SECONDS` | `3600` | Tiempo en segundos (`>= 0`) que se conserva un enlace expirado antes de purgarlo para seguir devolviendo `410 Gone`. |

---

## Ejecución

### Con Dart SDK

```bash
dart pub get
dart run bin/server.dart
```

Con variables de entorno personalizadas:

```bash
PORT=3000 BASE_URL=https://sho.rt dart run bin/server.dart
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

## Pruebas y calidad de código

```bash
# Formatear código
dart format bin lib test

# Análisis estático
dart analyze

# Ejecutar pruebas
dart test
```

> **Nota sobre persistencia:** Actualmente el servidor utiliza `InMemoryUrlRepository` (los enlaces se pierden al reiniciar el proceso). Para persistencia en disco o producción, implementa la interfaz `UrlRepository` en `lib/src/infrastructure/repositories/` y conéctala en `bin/server.dart`.
