import { Controller } from "@hotwired/stimulus"

const BACKDROP_WIDTH = 1600
const MIN_BACKDROP_WIDTH = 800
const BLUR_AT_FULL_WIDTH = 28
const JPEG_QUALITY = 0.82

// The photo behind the Tafel of a Mitmachbox phase. Wraps the image editor of
// the attribute and steps in before its upload: the chosen photo is scaled to
// at most 1600 px, blurred heavily and re-encoded as JPEG (no EXIF), and only
// that file is sent. No face and no number plate leaves the computer.
//
//   <div data-controller="adm--mitmachbox-backdrop"
//        data-action="change->adm--mitmachbox-backdrop#blur:capture"> … file input … </div>
export default class extends Controller {
  static values = { unreadable: String, tooSmall: String }

  blur(event) {
    const input = event.target
    if (input.type !== "file" || !input.files[0]) return
    if (this.passingOn) return

    event.stopImmediatePropagation()

    this.blurredFile(input.files[0])
      .then((file) => {
        const transfer = new DataTransfer()
        transfer.items.add(file)
        input.files = transfer.files

        // The image editor's own handler (preview, upload) now sees the blurred file.
        this.passingOn = true
        input.dispatchEvent(new Event("change", { bubbles: true }))
        this.passingOn = false
      })
      .catch((error) => {
        input.value = ""
        window.alert(error.shown ? error.message : this.unreadableValue)
      })
  }

  async blurredFile(file) {
    const image = await createImageBitmap(file, { imageOrientation: "from-image" })

    try {
      if (image.width < MIN_BACKDROP_WIDTH) throw this.shownError(this.tooSmallValue)

      const scale = Math.min(1, BACKDROP_WIDTH / image.width)
      const width = Math.round(image.width * scale)
      const height = Math.round(image.height * scale)
      const radius = Math.max(4, Math.round((BLUR_AT_FULL_WIDTH * width) / BACKDROP_WIDTH))
      const canvas = document.createElement("canvas")
      canvas.width = width
      canvas.height = height

      const context = canvas.getContext("2d")
      if (this.canBlur(context)) this.drawBlurred(context, image, width, height, radius)
      else this.drawSoftened(context, image, width, height, radius)

      const blob = await new Promise((resolve) => canvas.toBlob(resolve, "image/jpeg", JPEG_QUALITY))
      if (!blob) throw this.shownError(this.unreadableValue)

      return new File([blob], "hintergrund.jpg", { type: "image/jpeg" })
    } finally {
      image.close()
    }
  }

  shownError(message) {
    const error = new Error(message)
    error.shown = true
    return error
  }

  // Older Safari has no canvas filters.
  canBlur(context) {
    if (!("filter" in context)) return false

    context.filter = "blur(2px)"
    const supported = context.filter === "blur(2px)"
    context.filter = "none"
    return supported
  }

  // Drawn three radii larger on every side, so the blur near the edges mixes
  // in more of the photo instead of transparency (a dark frame).
  drawBlurred(context, image, width, height, radius) {
    const margin = radius * 3

    context.filter = `blur(${radius}px)`
    context.drawImage(image, -margin, -margin, width + 2 * margin, height + 2 * margin)
    context.filter = "none"
  }

  // Without canvas filters: down to a fraction of the size and back up.
  drawSoftened(context, image, width, height, radius) {
    let source = image
    let sourceWidth = image.width
    let sourceHeight = image.height

    for (const divisor of [radius, radius / 2, radius / 4]) {
      const step = document.createElement("canvas")
      step.width = Math.max(1, Math.round(width / divisor))
      step.height = Math.max(1, Math.round(height / divisor))

      const stepContext = step.getContext("2d")
      stepContext.imageSmoothingQuality = "high"
      stepContext.drawImage(source, 0, 0, sourceWidth, sourceHeight, 0, 0, step.width, step.height)
      source = step
      sourceWidth = step.width
      sourceHeight = step.height
    }

    context.imageSmoothingQuality = "high"
    context.drawImage(source, 0, 0, sourceWidth, sourceHeight, 0, 0, width, height)
  }
}
