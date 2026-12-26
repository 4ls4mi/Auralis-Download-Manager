# Auralis Download Manager

[English](README.md) · [العربية](README.ar.md) · [Español](README.es.md) · [Français](README.fr.md) · [Deutsch](README.de.md) · [Português](README.pt-BR.md) · [简体中文](README.zh-CN.md)

Auralis es un gestor de descargas gratuito para Windows x64 con interfaz de estilo cristal, controles detallados y extensión de navegador. Es una bifurcación independiente GPL-3.0 de [Mister Download Manager](https://github.com/anefzaoui/misterdownloadmanager), no una versión oficial.

[Descargar la última versión para Windows](https://github.com/4ls4mi/Auralis-Download-Manager/releases/latest) · [Extensiones de navegador](https://github.com/4ls4mi/Auralis-Download-Manager/releases/latest) · [Notas de las versiones](CHANGELOG.md)

## Capturas

![Auralis](docs/images/auralis/glass/library.webp)

El resaltado se desliza entre descargas, categorías, botones y ajustes en lugar de saltar.

![El resaltado se desliza entre descargas, categorías, botones y ajustes en lugar de saltar](docs/images/auralis/glass/gliding.gif)

El cristal está vivo: en Windows 11 sigue tu fondo de escritorio y las ventanas que hay detrás de Auralis, y sus bordes las curvan. Las versiones anteriores de Windows muestran el fondo.

![El cristal está vivo: en Windows 11 sigue tu fondo de escritorio y las ventanas que hay detrás de Auralis, y sus bordes las curvan](docs/images/auralis/glass/glass.gif)

Cada descarga muestra sus conexiones, su velocidad y cada parte llenándose.

![Cada descarga muestra sus conexiones, su velocidad y cada parte llenándose](docs/images/auralis/glass/transfer.gif)

Al abrir Auralis por primera vez, una guía de siete páginas con ejemplos animados te ayuda a elegir idioma, conectar el navegador y conocer la aplicación.

![Al abrir Auralis por primera vez, una guía de siete páginas con ejemplos animados te ayuda a elegir idioma, conectar el navegador y conocer la aplicación](docs/images/auralis/glass/guide.gif)

Todos los temas, salvo los clásicos, tienen las mismas opciones de cristal: una ventana entera o fragmentos separados.

![Todos los temas, salvo los clásicos, tienen las mismas opciones de cristal: una ventana entera o fragmentos separados](docs/images/auralis/glass/themes.gif)

Los ajustes indican cuándo una página contiene más secciones.

![Los ajustes indican cuándo una página contiene más secciones](docs/images/auralis/glass/settings.gif)

Pasa el cursor sobre la miniatura de un vídeo y pulsa el botón de Auralis para elegir la calidad, solo el audio o los subtítulos. La página de la imagen es una muestra.

![Pasa el cursor sobre la miniatura de un vídeo y pulsa el botón de Auralis para elegir la calidad, solo el audio o los subtítulos](docs/images/auralis/glass/extension.gif)

| Al iniciar una descarga | Vista compacta |
| --- | --- |
| ![Al iniciar una descarga](docs/images/auralis/glass/start-download.webp) | ![Vista compacta](docs/images/auralis/glass/compact.webp) |

## Funciones

- Descargas con varias conexiones, pausa y reanudación, colas, límites de velocidad y gráfica en directo.
- Extensión para enviar descargas y enlaces multimedia compatibles. Hay paquetes para Chromium y Firefox en los archivos de la versión; requieren instalación y permisos.
- Ventanas independientes de descarga, información, finalización y ajustes, con materiales, colores e indicadores configurables.
- Controles de bandeja, inicio opcional con Windows e icono separado para descargas ocultas.
- Consulta de calidades de vídeo y audio con yt-dlp, con sesión del navegador o archivo de cookies cuando el sitio lo permite.
- Avisos y actualizaciones en la aplicación, y copia y restauración de preferencias.
- El motor funciona dentro de Auralis; un pequeño asistente nativo comunica el navegador con la aplicación.
- Añade enlaces HTTP, HTTPS o FTP o envíalos desde el navegador; la ventana muestra velocidad, conexiones y tiempo restante. La reanudación depende del origen, y el vaciado del disco o la verificación pueden tardar.
- Se pueden usar sumas completas proporcionadas por el servidor. Añade un torrent o magnet, revisa archivos y destino, y vuelve a comprobar las piezas con sus hashes. Algunas combinaciones de audio y vídeo requieren FFmpeg.
- La exportación del tema incluye paleta, material, tipografía e indicadores, pero no los archivos de fondo. Consulta el [formato de temas](docs/auralis-theme-format.md).

La copia de preferencias excluye contraseñas, credenciales y cookies; puede ser necesario volver a iniciar sesión. Las restricciones del navegador y del sitio pueden afectar a la búsqueda de vídeo.

## Guías y recuperación

Consulta las [guías de uso](docs/auralis-guide-drafts/es.md), disponibles en varios idiomas y en proceso de actualización.

Las descargas ordinarias segmentadas escriben los bytes en sus posiciones dentro de un único archivo temporal. La comprobación detecta cambios en bloques con huellas guardadas; reparar requiere un servidor compatible y no puede forzar el soporte de rangos. Se puede comparar un torrent o magnet, o buscar en Internet Archive, para recuperar una descarga detenida. Las piezas coincidentes no prueban el resto; se necesitan pares y se conserva el archivo parcial original. La recuperación automática sigue en desarrollo.

Exporta e importa temas JSON editables con los indicadores. La copia de preferencias aún no incluye archivos descargados, parciales ni historial; se está desarrollando una copia completa.

## Instalación

Descarga y ejecuta el instalador de Windows x64 desde la [última versión](https://github.com/4ls4mi/Auralis-Download-Manager/releases/latest). Instala la extensión correspondiente y sigue **Configuración → Integración del navegador**.

## Licencia y atribución

Auralis se distribuye bajo [GNU GPL v3](LICENSE). Es una bifurcación de Mister Download Manager de Ahmed Nefzaoui y colaboradores; consulta [atribución](ATTRIBUTION.md) y el [proyecto original](https://github.com/anefzaoui/misterdownloadmanager).
