import { Controller } from "@hotwired/stimulus"

// Keeps the figures of the Mitmachbox results tab fresh. The element is the
// live badge, and every answer of the server replaces it, so a survey that is
// no longer live stops the timer by replacing the element.
//
// - active: fetches url every interval and hands the Turbo Stream answer to
//   Turbo. Any other status and any network error is ignored, the timer goes on.
// - not active, startAt at most an hour ahead: one fetch at startAt.
// - a hidden tab skips the beat and fetches at once when it is shown again.
const MAX_LEAD_TIME = 60 * 60 * 1000
// A start time that is already past (the platform answered from its cache):
// ask again shortly. The server stops sending it a minute after the start.
const RETRY_AFTER = 10 * 1000

export default class extends Controller {
  static values = {
    url: String,
    interval: { type: Number, default: 60000 },
    active: Boolean,
    startAt: String
  }

  connect() {
    this.skipped = false
    this.connected = true
    document.addEventListener("visibilitychange", this.handleVisibilityChange)

    if (this.activeValue) {
      this.timer = setInterval(() => this.tick(), this.intervalValue)
    } else {
      this.scheduleStart()
    }
  }

  disconnect() {
    this.connected = false
    document.removeEventListener("visibilitychange", this.handleVisibilityChange)
    this.clearTimers()
    if (this.request) this.request.abort()
  }

  scheduleStart() {
    if (!this.startAtValue) return

    const startAt = Date.parse(this.startAtValue)
    if (Number.isNaN(startAt)) return

    const delay = startAt - Date.now()
    if (delay > MAX_LEAD_TIME) return

    this.startTimer = setTimeout(() => this.tick(), delay > 0 ? delay : RETRY_AFTER)
  }

  clearTimers() {
    if (this.timer) clearInterval(this.timer)
    if (this.startTimer) clearTimeout(this.startTimer)
    this.timer = null
    this.startTimer = null
  }

  tick() {
    if (document.hidden) {
      this.skipped = true
      return
    }

    this.refresh()
  }

  handleVisibilityChange = () => {
    if (document.hidden || !this.skipped) return

    this.skipped = false
    this.refresh()
  }

  refresh() {
    if (this.request) return

    this.request = new AbortController()

    fetch(this.urlValue, {
      headers: { Accept: "text/vnd.turbo-stream.html" },
      credentials: "same-origin",
      signal: this.request.signal
    })
      .then((response) => (response.status === 200 ? response.text() : null))
      .then((html) => {
        if (html && this.connected) Turbo.renderStreamMessage(html)
      })
      .catch(() => {})
      .finally(() => {
        this.request = null
      })
  }
}
