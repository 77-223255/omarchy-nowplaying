# Hush

Now playing for the Omarchy bar, with a panel that is a sleeve you click.

<img src="assets/bar.png" width="460" alt="The bar label tinted by the album cover">

The label and its play glyph take the album's colour. Click the label for the
panel, click the cover to play or pause, middle-click anywhere to skip.

| playing | paused |
| :---: | :---: |
| <img src="assets/panel-playing.png" width="300" alt="The panel while playing"> | <img src="assets/panel-paused.png" width="300" alt="The panel while paused"> |

Paused, the cover steps back a ring and the backdrop stops moving, so the
state is the picture rather than a button.

## Install

```bash
omarchy plugin add https://github.com/77-223255/hush-media.git --enable --section center --yes
```

Restart the shell afterwards — a cloned plugin's bar widget keeps its compiled
copy until then:

```bash
omarchy-restart-shell
```

## Controls

| | bar | panel |
| :--- | :--- | :--- |
| left | play / pause | cover: play / pause |
| right | open the panel | |
| middle | next track | next track |

## The backdrop

The panel's surface is the artwork, warped and layered until it is light
rather than a picture. Colours, scrim, saturation and grade are
[amlbg](https://github.com/nurislamaibekuly/amlbg)'s pipeline, the engine
behind hush's NetEase skin: three quads at different scales and spins,
each a step darker, blurred, then hue-graded and dithered.

amlbg is AGPL-3.0-only, so this plugin is too. `shaders/mesh.frag` is the
port; rebuild it with:

```bash
qsb --glsl "100 es,120,150,330" --hlsl 50 --msl 12 \
  -o shaders/mesh.frag.qsb shaders/mesh.frag
```

## Differences from the built-in media widget

- Colour from the cover, on the bar and in the panel, eased together.
- Cover-centred panel, no transport buttons.
- Reads MPRIS directly; `Service.qml` still owns the service the media keys
  and the OSD use, so those keep working.

## License

AGPL-3.0-only. See [LICENSE](LICENSE).
