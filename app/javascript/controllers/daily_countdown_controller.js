import { Controller } from "@hotwired/stimulus"

// Counts down to the next daily puzzle reset, then reloads the page.
export default class extends Controller {
  static values = { resetAt: String }

  connect() {
    this.resetAt = new Date(this.resetAtValue)
    this.tick()
    this.interval = setInterval(() => this.tick(), 1000)
  }

  disconnect() {
    clearInterval(this.interval)
  }

  tick() {
    const left = Math.floor((this.resetAt - Date.now()) / 1000)
    if (left <= 0) {
      clearInterval(this.interval)
      window.location.reload()
      return
    }
    const h = Math.floor(left / 3600)
    const m = String(Math.floor((left % 3600) / 60)).padStart(2, "0")
    const s = String(left % 60).padStart(2, "0")
    this.element.textContent = `${h}:${m}:${s}`
  }
}
