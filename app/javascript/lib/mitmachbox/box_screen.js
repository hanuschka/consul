import { W, H, Gfx, Firmware, loadFonts, prepareQuestion } from "./box_engine"

// The e-paper screen of the drawn Mitmachbox on a canvas: welcome, question
// and thank-you screens drawn by the box's firmware (box_engine), shown with
// the e-paper's refresh flashes. Used by the admin test run (Stimulus) and by
// the Tafel view of the citizen form (plain script), so both draw the same box.

const INK = [22, 22, 22]
const PAPER = [232, 231, 225]
const FULL_REFRESH_FRAME_MS = 150
const PARTIAL_REFRESH_FLASH_MS = 110
const KEY_COUNT = 5
// The drawn box's proportions and the screen's share of its width
// (.adm-mitmachbox-box and .adm-mitmachbox-box__screen in mitmachbox/_box.scss).
const BOX_ASPECT = 244 / 189
const SCREEN_SHARE = 0.66885
// A sharp screen may cost the box at most 15 % of its width.
const CRISP_SHRINK_LIMIT = 0.85

// The last frame on any box of the page: a new screen flashes over the old
// one, as the panel does, also when the test run swaps in a new canvas.
let lastShown = null
let edgeCurve = null

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms))
const reducedMotion = () => window.matchMedia?.("(prefers-reduced-motion: reduce)").matches

export class BoxScreen {
  // The width (CSS pixels) for the drawn box (.adm-mitmachbox-box) in the
  // room given: as large as fits, but a little smaller where that lays the
  // 800-pixel screen on a whole number of device pixels per screen pixel, so
  // the box's bitmap fonts show sharp. Shrinking a screen below its 800
  // pixels blurs it whatever the size, so a small box stays as large as it can.
  static crispWidth(maxWidth, maxHeight = Infinity, ratio = window.devicePixelRatio || 1) {
    const width = Math.min(maxWidth, maxHeight * BOX_ASPECT)
    const scale = Math.floor((width * SCREEN_SHARE * ratio) / W)
    if (scale < 1) return width

    const crisp = (scale * W) / ratio / SCREEN_SHARE
    return crisp >= width * CRISP_SHRINK_LIMIT ? crisp : width
  }

  // canvas: the screen element; fontsUrl: the u8g2 font file; language: the
  // code to draw in (German where it is not one of languages); uiTexts: the
  // platform's screen texts per language ({ lang: { key: text } }).
  constructor({ canvas, fontsUrl, language = "de", languages = null, uiTexts = {} }) {
    this.canvas = canvas
    this.lang = !languages || languages.includes(language) ? language : "de"
    this.uiTexts = uiTexts || {}
    this.firmware = new Firmware({ lang: this.lang, texts: this.uiTexts[this.lang] || {} })
    this.sequence = 0
    this.queue = Promise.resolve()
    this.selection = new Array(KEY_COUNT).fill(false)
    this.offscreen = document.createElement("canvas")
    this.offscreen.width = W
    this.offscreen.height = H
    this.offscreenContext = this.offscreen.getContext("2d")
    this.image = this.offscreenContext.createImageData(W, H)
    this.resizeObserver = new ResizeObserver(() => this.blit())
    this.resizeObserver.observe(canvas)
    this.fonts = loadFonts(fontsUrl)
  }

  destroy() {
    this.sequence++
    this.destroyed = true
    this.resizeObserver.disconnect()
  }

  // A question as the views hand it over: { prompt, prompts: { lang: text },
  // multiple, options: [{ label, labels }] }.
  prepare(question) {
    return prepareQuestion(question, this.lang, this.uiTexts[this.lang])
  }

  welcome() {
    this.screen = { kind: "welcome" }
    this.drawFull()
  }

  // sub: a line in place of the box's "Ihre Antworten sind gespeichert.".
  thanks(sub = null) {
    this.screen = { kind: "thanks", sub }
    this.drawFull()
  }

  // selection: one boolean per key; missing: the required hint above the cards.
  question({ question, step, total = 0, selection = [], missing = false }) {
    this.screen = { kind: "question", question: this.prepare(question), step, total }
    this.selection = this.normalize(selection)
    this.missing = missing
    this.drawFull()
  }

  // Redraws only the cards whose state changed, as the panel's partial
  // refresh does; choosing an answer also clears the required hint.
  select(selection) {
    const next = this.normalize(selection)
    const changed = next.map((on, i) => on !== this.selection[i])
    this.selection = next
    if (!this.shown || this.screen?.kind !== "question") return

    const { question } = this.screen
    const order = changed.map((_, i) => i).sort((a, b) => Number(next[a]) - Number(next[b]))
    order.filter((i) => changed[i]).forEach((i) => {
      this.showPartial(this.firmware.cardWindow(i, this.cardsTop), (g) => {
        this.firmware.drawCard(g, question, i, next[i], this.cardsTop)
      })
    })
    if (this.missing && next.some(Boolean)) this.hint(false)
  }

  // Shows or clears the required hint in the line above the cards.
  hint(missing) {
    if (this.screen?.kind !== "question" || this.missing === missing) return

    this.missing = missing
    if (!this.shown) return

    const { step, total } = this.screen
    this.showPartial(this.firmware.metaRightWindow(this.cardsTop), (g) => {
      this.firmware.drawMetaRight(g, step, total, missing, this.cardsTop)
    })
  }

  normalize(selection) {
    const normalized = new Array(KEY_COUNT).fill(false)
    Array.from(selection || []).slice(0, KEY_COUNT).forEach((on, i) => { normalized[i] = !!on })
    return normalized
  }

  drawFull() {
    const current = ++this.sequence
    this.fonts.then(() => {
      if (!this.destroyed && current === this.sequence) this.showFull()
    })
  }

  render() {
    const g = new Gfx()
    const screen = this.screen
    if (screen.kind === "welcome") {
      this.firmware.drawWelcome(g)
    } else if (screen.kind === "thanks") {
      this.firmware.drawThanks(g, screen.sub)
    } else {
      this.cardsTop = this.firmware.drawQuestion(g, screen.question, screen.step, screen.total, this.selection)
      if (this.missing) {
        g.setPartialWindow(this.firmware.metaRightWindow(this.cardsTop))
        g.firstPage()
        this.firmware.drawMetaRight(g, screen.step, screen.total, true, this.cardsTop)
        g.setFullWindow()
      }
    }
    return g.fb
  }

  showFull() {
    const previous = lastShown
    const next = this.render()
    if (previous) this.show(previous, next, null)
    else {
      this.shown = next
      lastShown = next
      this.paint(next)
    }
  }

  showPartial(rect, draw) {
    const g = new Gfx()
    const win = g.setPartialWindow(rect)
    g.firstPage()
    draw(g)
    const next = this.shown.slice()
    for (let y = win.y; y < win.y + win.h; y++) {
      next.set(g.fb.subarray(y * W + win.x, y * W + win.x + win.w), y * W + win.x)
    }
    this.show(this.shown, next, win)
  }

  show(previous, next, win) {
    this.shown = next
    lastShown = next
    const current = ++this.sequence

    if (reducedMotion()) {
      this.paint(next)
      return
    }

    this.queue = this.queue.then(async () => {
      const live = () => current === this.sequence
      if (!live()) return

      if (win) {
        const flash = previous.slice()
        for (let y = win.y; y < win.y + win.h; y++) {
          for (let x = win.x; x < win.x + win.w; x++) flash[y * W + x] = next[y * W + x] ? 0 : 1
        }
        this.paint(flash)
        await sleep(PARTIAL_REFRESH_FLASH_MS)
      } else {
        const frames = [previous.map((p) => (p ? 0 : 1)), new Uint8Array(W * H).fill(1), new Uint8Array(W * H)]
        for (const frame of frames) {
          if (!live()) return
          this.paint(frame)
          await sleep(FULL_REFRESH_FRAME_MS)
        }
      }

      if (!live()) return
      this.paint(this.shown)
    })
  }

  paint(fb) {
    const data = this.image.data
    for (let k = 0, p = 0; k < W * H; k++, p += 4) {
      const color = fb[k] ? INK : PAPER
      data[p] = color[0]
      data[p + 1] = color[1]
      data[p + 2] = color[2]
      data[p + 3] = 255
    }
    this.offscreenContext.putImageData(this.image, 0, 0)
    this.painted = true
    this.blit()
  }

  blit() {
    if (!this.painted) return

    const canvas = this.canvas
    const rect = canvas.getBoundingClientRect()
    const ratio = window.devicePixelRatio || 1
    const w = Math.max(1, Math.round(rect.width * ratio))
    const h = Math.max(1, Math.round(rect.height * ratio))
    if (canvas.width !== w || canvas.height !== h) {
      canvas.width = w
      canvas.height = h
    }

    const context = canvas.getContext("2d")
    const scale = w / W
    const exact = scale >= 1 && Math.abs(scale - Math.round(scale)) < 0.005
    context.imageSmoothingEnabled = !exact
    context.imageSmoothingQuality = "high"
    context.drawImage(this.offscreen, 0, 0, w, h)
    if (exact) return

    if (!edgeCurve) {
      edgeCurve = new Uint8ClampedArray(256)
      for (let v = 0; v < 256; v++) {
        const t = (v - 22) / 210
        edgeCurve[v] = Math.round(Math.min(1, Math.max(0, (t - 0.5) * 2.4 + 0.5)) * 255)
      }
    }
    const image = context.getImageData(0, 0, w, h)
    const pixels = image.data
    for (let k = 0; k < pixels.length; k += 4) {
      const t = edgeCurve[pixels[k]] / 255
      pixels[k] = 22 + t * 210
      pixels[k + 1] = 22 + t * 209
      pixels[k + 2] = 22 + t * 203
    }
    context.putImageData(image, 0, 0)
  }
}
