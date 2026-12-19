## 1.1.0

- Guardado atómico con `UrlRepository.saveIfAbsent`, protección de códigos reservados (`health`, `urls`) y validación de `maxCodeAttempts > 0`.
- Prevención de bucles de redirección mejorada entre `http`/`https` en puertos estándar y con `baseUrl` derivada del request cuando no se configura `BASE_URL`.
- Límites de entrada en HTTP: cuerpo máximo de `8 KB` (`413 Payload Too Large`) y longitud máxima de `2048` caracteres para `url`.
- Respuestas `404` en JSON para rutas no encontradas y registro de errores `500` con callback opcional `onError`.
- Purga periódica de enlaces expirados en `InMemoryUrlRepository` con ventana de retención configurable (`CLEANUP_INTERVAL_SECONDS` y `EXPIRED_RETENTION_SECONDS`).
- Validación estricta de variables de entorno y cierre limpio (`SIGINT`/`SIGTERM`) en `bin/server.dart`.
- Ampliación de la suite de pruebas unitarias e integración HTTP.

## 1.0.0

- Arquitectura en capas / hexagonal (`domain`, `application`, `infrastructure`, `http`).
- Generación de códigos cortos Base62 con `Random.secure()` y reintentos ante colisiones.
- Endpoints `GET /health`, `POST /urls`, `GET /<code>` (`302 Found` / `410 Gone`) y `GET /urls/<code>/stats`.
- Soporte de expiración opcional por TTL y conteo de clics.
- Manejo centralizado de errores en JSON y suite de pruebas unitarias y HTTP.
