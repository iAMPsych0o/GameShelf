# GameShelf

Catálogo de videojuegos, pendientes por jugar, juegos al 100% y tu top.
Misma familia que ComicShelf (rojo) y Loop (verde), en negro y morado.

## Secciones

- **Catálogo**: información descargada de RAWG y guardada en el dispositivo
  (datos y portadas). Se explora sin internet, con búsqueda, plataforma,
  género y orden. Se llena buscando en RAWG o descargando el catálogo de una
  plataforma (Catálogo → Descargar).
- **Mis juegos**: tu colección, con estado (Pendiente, Jugando, Terminado,
  Abandonado, Sin plan), plataforma, horas y notas.
- **Pendientes**: lo que estás jugando y tus pendientes, en el orden en que
  quieres jugarlos (arrastrar para acomodar).
- **100%**: juegos completados al 100% y los terminados que aún no lo están.
- **Top**: tu ranking, acomodado a mano.

## RAWG

RAWG solo se usa para buscar y descargar. Necesita una API key gratuita
(rawg.io/apidocs) que se pega en Ajustes; cada dispositivo guarda la suya.

## Datos

- SQLite local (`gameshelf.db` en la carpeta de datos de la app).
- `games` se sincroniza entre dispositivos por Wi-Fi con PIN (mismo
  protocolo que Loop, puerto de descubrimiento 47340).
- `catalog` y `platforms` son locales: se pueden volver a descargar.
- Respaldo automático diario y respaldos manuales (Ajustes → Respaldos).

## Desarrollo

```
flutter pub get
flutter test
flutter run -d windows
```
