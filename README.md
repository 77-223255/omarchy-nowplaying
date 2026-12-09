# Hush

Now playing for the Omarchy bar, with a panel that is a sleeve you click.

<img src="assets/bar.png" width="460" alt="The bar label tinted by the album cover">

The label, its play glyph, and the panel's title and artist take the album's
colour. The panel is a horizontal record: the sleeve on the left, the title
and artist on the right. Left click plays and pauses, right click opens the
panel, a middle click skips.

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

## Sources

The bar follows the service's active-player rule — the same rule the built-in
media widget uses — so every MPRIS player is considered when choosing what to
show. The panel always shows that one player, never a list: what is on the bar
is what is in the panel.

## The surface

The sleeve is square and drawn at one source pixel per device pixel, so a
128 px MPRIS sleeve is not upscaled on a scaled display. The card is as wide
as the longer of the title and artist, so neither line is elided; the words
keep their size beside the sleeve, and the panel gets smaller without the
type turning into a caption. A larger sleeve is still capped at 128 device px.

The panel's background is the artwork itself, warped and layered until it is
light rather than a picture. The pipeline is [amlbg](https://github.com/nurislamaibekuly/amlbg)'s,
by nurislamaibekuly — the engine behind hush's NetEase skin:

- three quads at amlbg's own scales, offsets and spins — 1.40 at 120 s;
  0.70 translated (−0.25, 0.15) at 70 s; 0.70 translated (0.7, 0.7) as a
  child of the first, so it inherits 120 s of rotation on top of its own 90 s
  — each a step darker by amlbg's 0.0075, drawn back to front;
- its white scrim (0.1), its hue grade (reds and blues pulled back), its
  ordered dither (1/255), its brightness and hush's 1.35× clock;
- hush's full-screen tuning on top: `blackScrim = 0.28 + chroma·0.36`
  clamped to 0.62, saturation `2.4 × 1.9`.

What is not amlbg: amlbg renders into a quarter-resolution target, blurs it
with a 120–160 px gaussian, then warps the whole frame through a breathing
mesh. A Qt Quick `ShaderEffect` gets one fragment pass and no vertex arrays,
so the blur is stood in for by an 8×8 reduction of the sleeve plus the soft
edge on each inner quad, and the mesh by two fixed noise fields blended on
amlbg's 22 s clock and applied to the screen point before the quads are
sampled. The card is landscape like hush's full-screen player, so the port
keeps hush's full-screen saturation (4.56); the blur is sized for the card,
not for a 1440p screen. The pinch's 25 % opening zoom is not reproduced, and
the blur and mesh above are approximations rather than the exact passes.

`shaders/mesh.frag` is the port. It ships compiled; rebuild it with

```bash
/usr/lib/qt6/bin/qsb --glsl "100 es,120,150,330" --hlsl 50 --msl 12 \
  -o shaders/mesh.frag.qsb shaders/mesh.frag
```

(`qt6-shadertools` provides `qsb`, and the shell loads the `.qsb`, never the
`.frag`.)

The panel's words use the sleeve's extracted accent itself — the same accent
hush's progress bars use and the bar label is tinted from — as a solid fill,
with no outline or second colour.

## Differences from the built-in media widget

- Colour from the cover, on the bar and in the panel, eased together.
- Horizontal sleeve panel: cover left, title and artist right; no transport row.
- Reads MPRIS directly; `Service.qml` still owns the service the media keys
  and the OSD use, so those keep working.

## License

AGPL-3.0-only, because the shader is a derivative of amlbg. See
[LICENSE](LICENSE).
