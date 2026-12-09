# Hush

Now playing for the Omarchy bar, with a panel that is a sleeve you click.

<img src="assets/bar.png" width="460" alt="The bar label tinted by the album cover">

The label and its play glyph take the album's colour. Left click plays and
pauses, right click opens the panel, a middle click skips.

| playing | paused |
| :---: | :---: |
| <img src="assets/panel-playing.png" width="300" alt="The panel while playing"> | <img src="assets/panel-paused.png" width="300" alt="The panel while paused"> |

Paused, the cover steps back a ring and the surface stops moving, so the state
is the picture rather than a button.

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

No wheel, no transport buttons, no progress bar: two verbs and a picture.

## The surface

The panel's background is the artwork itself, warped and layered until it is
light rather than a picture. The pipeline is [amlbg](https://github.com/nurislamaibekuly/amlbg)'s,
by nurislamaibekuly — the engine behind hush's NetEase skin:

- three quads at amlbg's own scales and spins — 1.40 at 120 s, 0.70 turned
  −0.25 at 70 s, 0.70 turned 0.70 at 90 s over the first one's 120 s — each a
  step darker by amlbg's 0.0075, drawn back to front;
- its white scrim (0.1), its hue grade (reds and blues pulled back), its
  ordered dither (1/255) and its brightness;
- hush's full-screen tuning on top: `blackScrim = 0.28 + chroma·0.36`
  clamped to 0.62, saturation `2.4 × 1.9`.

What is not amlbg: the mesh warp is a vertex-shader job there, and a Qt Quick
`ShaderEffect` gets one fragment pass, so the displacement is a noise field of
the same size instead.

`shaders/mesh.frag` is the port. It ships compiled; rebuild it with

```bash
/usr/lib/qt6/bin/qsb --glsl "100 es,120,150,330" --hlsl 50 --msl 12 \
  -o shaders/mesh.frag.qsb shaders/mesh.frag
```

(`qt6-shadertools` provides `qsb`, and the shell loads the `.qsb`, never the
`.frag`.)

## Differences from the built-in media widget

- Colour from the cover, on the bar and in the panel, eased together.
- Cover-centred panel, no transport row.
- Reads MPRIS directly; `Service.qml` still owns the service the media keys
  and the OSD use, so those keep working.

## License

AGPL-3.0-only, because the shader is a derivative of amlbg. See
[LICENSE](LICENSE).
