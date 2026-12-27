# Droptty

[Español](README.es.md) | [English](README.md)

[![Release](https://img.shields.io/github/v/release/gnacho/droptty)](https://github.com/gnacho/droptty/releases/latest)
[![License: AGPL-3.0-or-later](https://img.shields.io/badge/license-AGPL--3.0--or--later-blue)](LICENSE)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/hero-es-dark.png">
  <source media="(prefers-color-scheme: light)" srcset="assets/hero-es-light.png">
  <img alt="Ghostty desplegado desde la parte superior de un escritorio GNOME, con la barra de pestañas en el borde inferior" src="assets/hero-es-light.png" width="800">
</picture>

Un terminal desplegable para [Ghostty](https://ghostty.org) en GNOME con Wayland. Es
mi fork de [abn/gnome-extension-ghostty-quick-terminal](https://github.com/abn/gnome-extension-ghostty-quick-terminal),
la extensión que consigue que Ghostty se despliegue en GNOME. El fork añade las
pestañas, los atajos y los ajustes que echaba de menos de ddterm.

Ghostty trae su propio terminal rápido, pero en Linux necesita el protocolo
`wlr-layer-shell`, y Mutter no lo implementa. Así que el shell coloca la ventana,
la mantiene encima y la desliza, y Ghostty hace todo lo propio de un terminal,
con tu configuración de siempre.

## Por qué este fork

Yo usaba ddterm. Dibuja el terminal con VTE, y en la versión que tenía
Mayús+Intro y Ctrl+Intro llegaban a mis programas como un Intro normal. Ghostty
los distingue. La extensión original ya resolvía lo difícil, pero yo quería
elegir el monitor, tener las pestañas abajo y cambiar el tamaño con el teclado,
así que [lo pedí en el proyecto original](https://github.com/abn/gnome-extension-ghostty-quick-terminal/issues/11)
y empecé a hacerlo aquí.

## Qué añade

Frente a la 0.2.1 original, cuyos ajustes son el atajo, el tamaño, el comando de
Ghostty y sus argumentos:

| | Original 0.2.1 | Este fork |
|---|---|---|
| Pestañas | Barra arriba, a partir de la segunda pestaña | Barra abajo, arriba u oculta, con botones de pestaña nueva, divisiones y pestañas abiertas |
| Menú de pestaña | Cambiar el título | También pestaña nueva, cerrar, copiar, pegar, paleta de comandos y preferencias |
| Monitor | El principal o el del puntero | También el que tiene el foco, o uno fijo por su nombre |
| Tamaño | En el eje por el que cae | También la anchura y la alineación, y maximizar |
| Teclado | Mostrar y ocultar | También tamaño, maximizar, opacidad y ocultar con Escape |
| Atajos de Ghostty | Los de tu configuración | Se pueden cambiar solo para el terminal desplegable |
| Atajos ocupados | No se comprueban | Avisa y dice qué acción de GNOME los tiene |
| Aspecto | El de tu configuración | Tema, opacidad, letra, márgenes y cursor propios |
| Animación | Una sola duración | Distinta al mostrar y al ocultar, deslizando o fundiendo |
| Icono en la barra | No tiene | Muestra y oculta el terminal, con un menú breve |
| Versiones nuevas | No avisa | Avisa cuando hay una y la instala, si lo activas |
| Idiomas | Inglés | Inglés y español |
| Desactivar otra extensión | Puede cerrar el terminal | Lo deja en marcha |

También cambian dos valores por defecto. El atajo es Ctrl+Escape, porque el
acento grave es una tecla muerta en el teclado español, y el terminal se abre al
80 por ciento de la pantalla.

## Capturas

**Posición, tamaño y comportamiento**

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/screenshot-prefs-es-dark.png">
  <source media="(prefers-color-scheme: light)" srcset="assets/screenshot-prefs-es-light.png">
  <img alt="Preferencias con filas de posición, pantalla, tamaño, anchura, maximizar y animación" src="assets/screenshot-prefs-es-light.png" width="500">
</picture>

**Atajos, los del shell y los de Ghostty**

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/screenshot-shortcuts-es-dark.png">
  <source media="(prefers-color-scheme: light)" srcset="assets/screenshot-shortcuts-es-light.png">
  <img alt="Página de atajos con filas para mostrar, maximizar, agrandar, encoger y cambiar la opacidad, y un interruptor para ocultar con Escape" src="assets/screenshot-shortcuts-es-light.png" width="500">
</picture>

## Instalación

Hace falta GNOME Shell 50 o 51 en Wayland, y Ghostty 1.3 o posterior en el PATH.
Yo la uso en GNOME 51 con Ghostty 1.4.

```sh
curl -fsSL https://raw.githubusercontent.com/gnacho/droptty/main/install.sh | sh
```

[El script](install.sh) descarga la última versión publicada, la compara con
el SHA-256 que GitHub publica de ella y la instala para tu usuario. No quita
ninguna otra extensión ni activa nada. `wget -qO-` vale en lugar de
`curl -fsSL`, y los mismos pasos a mano están en la
[página de instalación](docs/usage/installation.md#from-a-release-by-hand).

Si tienes la original, o este proyecto hasta la 0.2.5, quítala antes de cerrar
la sesión. Droptty copia tus ajustes de ella la primera vez que se activa:

```sh
gnome-extensions uninstall ghostty-quick-terminal@abn.is
```

Una compilación de `main` entre la 0.2.5 y el cambio de nombre a Droptty es
`ghostty-quick-terminal@gnacho.github.io`, y se quita igual. Los atajos que
pusieras ahí y los ajustes añadidos después de la 0.2.5 no se copian.

Cierra la sesión, vuelve a entrar y actívala:

```sh
gnome-extensions enable droptty@gnacho.github.io
```

Para actualizar, vuelve a ejecutar el comando de instalación, o activa la
comprobación diaria en la página Terminal de las preferencias. La actualización
se carga la próxima vez que entres. Para quitarla:

```sh
gnome-extensions uninstall droptty@gnacho.github.io
```

`main` puede ir por delante de la última versión publicada. Para compilarla tú:

```sh
git clone https://github.com/gnacho/droptty.git
cd droptty
make build
make install
```

## Uso

| Atajo | Qué hace |
|---|---|
| Ctrl+Escape | Muestra el terminal, le da el foco o lo oculta |
| Ctrl+Abajo, Ctrl+Arriba | Lo agrandan y lo encogen mientras tiene el teclado |
| Ctrl+Mayús+G | Abre la vista de pestañas |

Todos se pueden cambiar en las preferencias. Los demás atajos de Ghostty
funcionan como en cualquier otra ventana. El clic derecho en una pestaña abre su
menú, y dentro del terminal abre el de Ghostty.

Desde un script se puede mostrar y ocultar por D-Bus:

```sh
gdbus call --session --dest org.gnome.Shell \
  --object-path /org/gnome/Shell/Extensions/Droptty \
  --method io.github.gnacho.Droptty.Toggle
```

## Configuración

La posición, ocultarse al perder el foco, la animación y la pantalla salen de tu
configuración de Ghostty:

```
quick-terminal-position = bottom
quick-terminal-autohide = true
quick-terminal-animation-duration = 0.15
```

Las preferencias pueden cambiar esos valores, y ahí está casi todo lo demás. Lo
que toques solo afecta al terminal desplegable, y el resto de tus ventanas de
Ghostty sigue igual.

```sh
gnome-extensions prefs droptty@gnacho.github.io
```

Cada ajuste está explicado en la
[guía de configuración](docs/usage/configuration.md), en inglés.

## Límites

- Las pestañas no se recuperan al cerrar la sesión. Ghostty solo sabe guardar sus
  ventanas en macOS.
- El menú de pestaña necesita la herramienta `gresource`, del paquete de
  desarrollo de GLib. Sin ella el terminal funciona y el menú se queda como viene
  en Ghostty.
- No está en extensions.gnome.org.

## Cómo funciona

La extensión arranca un proceso de Ghostty propio y reconoce su ventana por el
identificador del proceso. Al ocultarla pide a Mutter que deje de mostrarla, de
modo que el shell y las demás extensiones la ven oculta, y nada se ejecuta
mientras no está, salvo la búsqueda diaria de versiones nuevas si la activaste.
Bloquear la pantalla conserva el proceso, y desactivar la extensión lo termina.

Las decisiones están en [docs/adr](docs/adr/index.md). El autor original contó
las primeras en
[A drop-down Ghostty on GNOME](https://abn.is/void/a-drop-down-ghostty-on-gnome/).

## Desarrollo

```sh
make check          # lint, esquema, metadatos, tests unitarios y el instalador
make test/headless  # prueba la extensión en un shell privado sin pantalla
make help           # todo lo demás
```

Los fallos y las ideas sobre este fork van en
[sus issues](https://github.com/gnacho/droptty/issues). La
[documentación](docs/index.md) explica el diseño, y [AGENTS.md](AGENTS.md) las
normas de trabajo.

## Créditos y licencia

La extensión original es de
[Arun Babu Neelicattu](https://github.com/abn/gnome-extension-ghostty-quick-terminal), con
aportaciones de Nikolas Honnef y vijay-prema. El fork incluye todo lo que trae la
0.2.1 original. ddterm sirvió de referencia para el comportamiento, y aquí no hay
código suyo.

Droptty no tiene relación con el proyecto Ghostty. Hasta la 0.2.5 se llamaba
Ghostty Quick Terminal, como la original.

Droptty se distribuye bajo [AGPL-3.0-or-later](LICENSE). Las partes que vienen
de la extensión original, incluidas las aportaciones de Nikolas Honnef y
vijay-prema, siguen bajo la [licencia MIT](LICENSE.MIT).
