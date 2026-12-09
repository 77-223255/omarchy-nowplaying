# Hush

Now playing for the [Omarchy](https://omarchy.org) bar: a sleeve you click.

![license](https://img.shields.io/badge/license-AGPL--3.0-blue)
![version](https://img.shields.io/badge/version-1.3.0-brightgreen)
![Omarchy](https://img.shields.io/badge/Omarchy-plugin-6b4fbb)
![Qt Quick](https://img.shields.io/badge/Qt_Quick-6-41cd52)

<img src="assets/bar.png" width="460" alt="The bar label tinted by the album cover">

| playing | paused |
| :---: | :---: |
| <img src="assets/panel-playing.png" width="300" alt="The panel while playing"> | <img src="assets/panel-paused.png" width="300" alt="The panel while paused"> |

## Install

```bash
omarchy plugin add https://github.com/77-223255/hush-media.git --enable --section center --yes
omarchy-restart-shell
```

Left: play/pause · Right: panel · Middle: next track.

## Dependency

Nothing extra runs with the plugin: the shader ships compiled as
`shaders/mesh.frag.qsb`, and the shell loads that file.

`qt6-shadertools` is only a **build-time** dependency. It provides `qsb`,
Qt's shader compiler, which turns `shaders/mesh.frag` into the `.qsb` the
shell reads. Install it only when you edit the shader and need to rebuild:

```bash
sudo pacman -S qt6-shadertools
```

## License

AGPL-3.0-only. The shader is a derivative of
[amlbg](https://github.com/nurislamaibekuly/amlbg).
