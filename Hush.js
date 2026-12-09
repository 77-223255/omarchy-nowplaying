.pragma library

// Hush — colour maths.
//
// `trackRgb` is the sampler from the Hush NetEase skin: every pixel of a
// 24×24 reduction of the cover votes for a hue, weighted by how saturated
// and how far from white or black it is, and the votes are averaged on a
// circle so a red-and-cyan cover does not average to grey.
//
// A cover with no usable colour (black and white photography, a flat
// graphic) falls back towards the theme accent instead of going muddy.

function clamp(value, lo, hi) {
  return value < lo ? lo : value > hi ? hi : value
}

function rgbToHsl(r, g, b) {
  r /= 255
  g /= 255
  b /= 255
  var max = Math.max(r, g, b)
  var min = Math.min(r, g, b)
  var l = (max + min) / 2
  var h = 0
  var s = 0
  if (max !== min) {
    var d = max - min
    s = l > 0.5 ? d / (2 - max - min) : d / (max + min)
    if (max === r) h = (g - b) / d + (g < b ? 6 : 0)
    else if (max === g) h = (b - r) / d + 2
    else h = (r - g) / d + 4
    h *= 60
  }
  return { h: h, s: s, l: l }
}

function hslToRgb(h, s, l) {
  var t = (((h % 360) + 360) % 360) / 360
  var q = l < 0.5 ? l * (1 + s) : l + s - l * s
  var p = 2 * l - q
  var f = function(v) {
    var x = (v + 1) % 1
    if (x < 1 / 6) return p + (q - p) * 6 * x
    if (x < 1 / 2) return q
    if (x < 2 / 3) return p + (q - p) * (2 / 3 - x) * 6
    return p
  }
  return {
    r: Math.round(f(t + 1 / 3) * 255),
    g: Math.round(f(t) * 255),
    b: Math.round(f(t - 1 / 3) * 255)
  }
}

function hexToRgb(hex) {
  var s = String(hex || "").replace("#", "")
  // Qt hands colours back as #aarrggbb, so the last six digits are the colour.
  if (s.length === 8) s = s.substring(2)
  if (s.length === 3) s = s[0] + s[0] + s[1] + s[1] + s[2] + s[2]
  var n = parseInt(s.substring(0, 6), 16)
  if (!isFinite(n)) return { r: 128, g: 128, b: 128 }
  return { r: (n >> 16) & 255, g: (n >> 8) & 255, b: n & 255 }
}

function mix(a, b, amount) {
  return {
    r: Math.round(a.r + (b.r - a.r) * amount),
    g: Math.round(a.g + (b.g - a.g) * amount),
    b: Math.round(a.b + (b.b - a.b) * amount)
  }
}

function towardAccent(rgb, accent, amount) {
  return amount > 0 ? mix(rgb, accent, amount) : rgb
}

// The cover's own colour, as one readable hue.
function trackRgb(data, accent) {
  var hx = 0
  var hy = 0
  var satSum = 0
  var weightSum = 0
  var rSum = 0
  var gSum = 0
  var bSum = 0
  var count = 0

  for (var i = 0; i < data.length; i += 4) {
    if (data[i + 3] < 128) continue
    count++
    var r = data[i]
    var g = data[i + 1]
    var b = data[i + 2]
    rSum += r
    gSum += g
    bSum += b

    var hsl = rgbToHsl(r, g, b)
    // Near white and near black are the page around the picture, not its colour.
    if (hsl.l > 0.9 || hsl.l < 0.1) continue
    var weight = hsl.s * hsl.s * Math.pow(1 - Math.abs(2 * hsl.l - 1), 1.5)
    if (weight <= 0) continue

    var rad = (hsl.h * Math.PI) / 180
    hx += Math.cos(rad) * weight
    hy += Math.sin(rad) * weight
    satSum += hsl.s * weight
    weightSum += weight
  }

  if (!count) return accent

  // No usable colour at all: keep the shape of the cover and lend it the
  // theme's accent so a monochrome sleeve is still branded, not blank.
  if (weightSum < 0.05) {
    var avg = rgbToHsl(rSum / count, gSum / count, bSum / count)
    return towardAccent(hslToRgb(avg.h, Math.min(0.5, avg.s * 1.2), 0.6), accent, 0.55)
  }

  var hue = ((Math.atan2(hy, hx) * 180) / Math.PI + 360) % 360
  var meanSat = satSum / weightSum
  var sat = Math.min(0.78, meanSat * 1.2)
  var rgb = hslToRgb(hue, sat, 0.58)

  // A washed-out sleeve gives a colour that fights the theme; meet it halfway.
  return towardAccent(rgb, accent, meanSat < 0.25 ? 0.3 : 0)
}

// How bright and how busy the cover is. The backdrop's scrim and its motion
// come from here, so a white sleeve does not blind and a black one does not
// vanish.
function coverStats(data) {
  var lumSum = 0
  var chromaSum = 0
  var count = 0
  for (var i = 0; i < data.length; i += 4) {
    if (data[i + 3] < 128) continue
    var r = data[i]
    var g = data[i + 1]
    var b = data[i + 2]
    lumSum += (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255
    var max = Math.max(r, g, b)
    chromaSum += max ? (max - Math.min(r, g, b)) / max : 0
    count++
  }
  if (!count) return { lum: 0.5, chroma: 0.4 }
  return { lum: lumSum / count, chroma: chromaSum / count }
}

// Bar text: the cover's hue at the bar's own lightness, so the label reads
// as themed text that happens to change with the song rather than as paint
// fighting the theme. `strength` is how far it travels towards the cover.
//
// Above about 0.8 every hue renders as the same off-white, so a colourful
// cover pulls the lightness down to where its hue can still be seen, and a
// grey one is left exactly where the theme put it.
function textTint(foreground, accent, strength) {
  var f = rgbToHsl(foreground.r, foreground.g, foreground.b)
  var a = rgbToHsl(accent.r, accent.g, accent.b)
  var pull = clamp(a.s * 4, 0, 1)
  var l = f.l - Math.max(0, f.l - 0.8) * pull
  var tinted = hslToRgb(a.h, clamp(a.s * 1.1, 0, 0.9), l)
  return mix(foreground, tinted, strength)
}

// Panel text: the cover's hue, lifted to a lightness the scrim can carry.
function lift(accent, saturation, lightness) {
  var a = rgbToHsl(accent.r, accent.g, accent.b)
  return hslToRgb(a.h, clamp(a.s * saturation, 0, 1), lightness)
}

// Panel text: the sleeve's hue, carried at a lightness the surface can read.
// A bright sleeve gets a dark ink and a dark one gets a light ink; the hue is
// the cover's, not the theme's off-white, so the words change with the record.
// `role` is "title" or "sub"; the sub line is a touch less saturated and sits
// closer to the surface so it reads as a second voice, not a second headline.
function panelInk(accent, coverLum, role) {
  var a = rgbToHsl(accent.r, accent.g, accent.b)
  var dark = coverLum > 0.40
  if (role === "title")
    return hslToRgb(a.h, clamp(a.s * 0.95, 0, 0.95), dark ? 0.15 : 0.86)
  return hslToRgb(a.h, clamp(a.s * 0.70, 0, 0.9), dark ? 0.17 : 0.70)
}
