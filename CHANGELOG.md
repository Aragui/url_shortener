## 1.0.0

- Arquitectura en capas / hexagonal (`domain`, `application`, `infrastructure`, `http`).
- Generación de códigos cortos Base62 con `Random.secure()` y reintentos ante colisiones.
- Endpoints `GET /health`, `POST /urls`, `GET /<code>` (`302 Found` / `410 Gone`) y `GET /urls/<code>/stats`.
- Soporte de expiración opcional por TTL y conteo de clics.
- Manejo centralizado de errores en JSON y suite de pruebas unitarias y HTTP.
