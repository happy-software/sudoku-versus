import { Controller } from "@hotwired/stimulus"

// Shows the time since a game started (daily puzzle or versus race).
// Display only: the server's start and end times are what count.
export default class extends Controller {
  static values = { startedAt: String }

  connect() {
    this.startedAt = new Date(this.startedAtValue)
    this.tick()
    this.interval = setInterval(() => this.tick(), 1000)
  }

  disconnect() {
    clearInterval(this.interval)
  }

  tick() {
    const total   = Math.max(0, Math.floor((Date.now() - this.startedAt) / 1000))
    const hours   = Math.floor(total / 3600)
    const minutes = Math.floor((total % 3600) / 60)
    const seconds = String(total % 60).padStart(2, "0")
    const text    = hours > 0 ? `${hours}:${String(minutes).padStart(2, "0")}:${seconds}` : `${minutes}:${seconds}`
    this.element.textContent = `⏱ ${text}`
  }
}
