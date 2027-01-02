import { Controller } from "@hotwired/stimulus"

// Downloads the archive PDF of a project. The document takes a few seconds, so the click opens
// a dialog that says what is happening and closes by itself with the download. Without
// JavaScript the link downloads the file directly.
export default class extends Controller {
  static targets = ["dialog", "working", "failed"]

  disconnect() {
    this.cancel()
  }

  async start(event) {
    event.preventDefault()
    if (this.request) return

    const request = new AbortController()
    this.request = request
    this.showWorking(true)
    this.dialogTarget.showModal()

    try {
      const response = await fetch(event.currentTarget.href, { credentials: "same-origin", signal: request.signal })
      // An expired session answers with the login page.
      const isPdf = (response.headers.get("Content-Type") || "").includes("application/pdf")
      if (!response.ok || !isPdf) throw new Error(`Server returned ${response.status}`)

      this.save(await response.blob(), this.filename(response))
      this.request = null
      this.dialogTarget.close()
    } catch (error) {
      if (request.signal.aborted) return

      console.error("[archive_pdf_download]", error)
      this.request = null
      this.showWorking(false)
    }
  }

  // Also runs when the dialog is closed with Escape or a click beside it.
  cancel() {
    this.request?.abort()
    this.request = null
  }

  close() {
    this.dialogTarget.close()
  }

  showWorking(working) {
    this.workingTarget.hidden = !working
    this.failedTarget.hidden = working
  }

  filename(response) {
    const match = (response.headers.get("Content-Disposition") || "").match(/filename="([^"]+)"/)

    return match ? match[1] : "archiv.pdf"
  }

  save(blob, filename) {
    const url = URL.createObjectURL(blob)
    const anchor = document.createElement("a")
    anchor.href = url
    anchor.download = filename
    anchor.click()
    setTimeout(() => URL.revokeObjectURL(url), 10000)
  }
}
