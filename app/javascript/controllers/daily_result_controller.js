import { Controller } from "@hotwired/stimulus"
import { post } from "@rails/request.js"

const STREAK_KEY = "sv_daily_streak"

// Result page for a daily puzzle: keeps a per-level streak in localStorage
// and builds the copyable share card (no digits, one square per 3x3 box).
export default class extends Controller {
  static targets = ["streak", "share", "copyButton"]
  static values  = {
    level: String, levelName: String, date: String, dateLabel: String,
    time: String, rank: String, boxMistakes: Array, url: String,
  }

  connect() {
    this.streak = this.updateStreak()
    if (this.streak) {
      this.streakTarget.textContent = `🔥 ${this.streak}-day ${this.levelNameValue.toLowerCase()} streak`
      this.streakTarget.classList.remove("d-none")
    }
    this.shareTarget.textContent = this.shareText()
  }

  // Streak dates are the server's puzzle dates (Eastern), not the browser's.
  updateStreak() {
    try {
      const all   = JSON.parse(window.localStorage.getItem(STREAK_KEY) || "{}") || {}
      const entry = all[this.levelValue] || {}
      if (entry.lastDate === this.dateValue) { return entry.count }
      if (entry.lastDate && entry.lastDate > this.dateValue) { return null } // older result page

      const count = entry.lastDate === previousDate(this.dateValue) ? (entry.count || 0) + 1 : 1
      all[this.levelValue] = { lastDate: this.dateValue, count: count }
      window.localStorage.setItem(STREAK_KEY, JSON.stringify(all))
      return count
    } catch (e) {
      return null
    }
  }

  shareText() {
    const stats = [`⏱ ${this.timeValue}`]
    if (this.rankValue) { stats.push(this.rankValue) }
    if (this.streak)    { stats.push(`🔥 ${this.streak}`) }

    const squares = this.boxMistakesValue.map((n) => n === 0 ? "🟩" : n <= 2 ? "🟨" : "🟥")
    const grid    = [0, 3, 6].map((i) => squares.slice(i, i + 3).join("")).join("\n")

    return [
      `Sudoku Versus daily · ${this.levelNameValue} · ${this.dateLabelValue}`,
      stats.join(" · "),
      grid,
      this.urlValue,
    ].join("\n")
  }

  copy() {
    navigator.clipboard.writeText(this.shareText()).then(() => {
      const button = this.copyButtonTarget
      button.textContent = "Copied!"
      setTimeout(() => { button.textContent = "Copy result" }, 2000)
    }).catch(() => {})
    post("/et", { body: { name: "daily_share_copied", level: this.levelValue } }).catch(() => {})
  }
}

// "2026-12-20" -> "2026-12-19", in UTC so the browser's zone cannot shift it.
function previousDate(isoDate) {
  const d = new Date(`${isoDate}T00:00:00Z`)
  d.setUTCDate(d.getUTCDate() - 1)
  return d.toISOString().slice(0, 10)
}
