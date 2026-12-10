# GameShelf

Catálogo de videojuegos, pendientes por jugar, juegos al 100% y tu top.
Misma familia que ComicShelf (rojo) y Loop (verde), en negro y morado.

## Secciones

- **Catálogo**: información descargada de RAWG y guardada en el dispositivo
  (datos y portadas). Se explora sin internet, con búsqueda, plataforma,
  género y orden. Se llena buscando en RAWG o descargando el catálogo de una
  plataforma (Catálogo → Descargar; se pueden marcar varias y bajarlas de
  golpe). Filtro para ver solo los que están (o no) en Mis juegos.
- **Mis juegos**: tu colección, con estado (Pendiente, Jugando, Terminado,
  Abandonado, Sin plan), una o varias plataformas, formato (digital, físico o emulado),
  horas y notas. Se pueden marcar varios para editarlos o eliminarlos de
  golpe. Sus portadas se pueden bajar aparte, sin las del resto del
  catálogo (Ajustes → Portadas de Mis juegos).
- **Sagas** (Mis juegos → Crear saga / Por saga): agrupan tus juegos aunque
  sean de plataformas distintas, por fecha de salida.
- **Pendientes**: lo que estás jugando y tus pendientes, en el orden en que
  quieres jugarlos (arrastrar para acomodar). Se pueden revolver o sacar uno
  al azar.
- **100%**: juegos completados al 100% y los terminados que aún no lo están.
- **Top**: el super top (juegos de todas las plataformas) y un top por
  plataforma, cada uno acomodado a mano. Solo entran juegos terminados.

## RAWG

RAWG solo se usa para buscar y descargar. Necesita una API key gratuita
(rawg.io/apidocs) que se pega en Ajustes; cada dispositivo guarda la suya.

## Datos

- SQLite local (`gameshelf.db` en la carpeta de datos de la app). En Windows
  se puede mover todo a otra carpeta (Ajustes → Carpeta de datos); la
  ubicación queda anotada en `ubicacion.txt`, en la carpeta original.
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
