import { Controller } from "@hotwired/stimulus"

// Keeps a versus screen up to date when it misses a live update.
//
// The server pushes changes (opponent joined, opponent's progress, game over,
// rematch asked or accepted) as Turbo Stream broadcasts over a WebSocket. Each
// broadcast is sent once. Phone browsers close that WebSocket while the browser
// is in the background, for example while the player answers a text, and any
// broadcast sent during that gap is lost for good. So while the page is
// visible, this asks GamesController#status every few seconds where the match
// stands, and checks at once when the page comes back into view. If the page
// is behind, it catches up.
//
// Each screen only acts on changes that happen after it was shown:
// - waiting: once the opponent has joined, reload to show the board.
// - playing: update both players' squares left; once the match ends, reload
//   to show the results.
// - results: once a rematch starts, go to it; if the opponent has asked for a
//   rematch and the request isn't on screen, reload to show it.
//
// Live broadcasts often replace the part of the page this element sits in.
// That disconnects this controller, and the new content brings its own.
const POLL_INTERVAL_MS = 5000

export default class extends Controller {
  static values = { screen: String, gameUuid: String, statusUrl: String }

  connect() {
    this.onVisibilityChange = () => this.syncPolling()
    // A page restored from the back/forward cache keeps this controller
    // connected, but may have missed updates while it was frozen.
    this.onPageShow = (event) => { if (event.persisted) this.syncPolling() }

    document.addEventListener("visibilitychange", this.onVisibilityChange)
    window.addEventListener("pageshow", this.onPageShow)
    this.syncPolling()
  }

  disconnect() {
    document.removeEventListener("visibilitychange", this.onVisibilityChange)
    window.removeEventListener("pageshow", this.onPageShow)
    this.stopPolling()
  }

  // Poll only while the page is visible: a hidden tab can't show anything
  // anyway, and this keeps idle tabs from loading the server.
  syncPolling() {
    if (document.visibilityState === "visible") {
      this.check()
      this.startPolling()
    } else {
      this.stopPolling()
    }
  }

  startPolling() {
    if (this.pollTimer) return
    this.pollTimer = setInterval(() => this.check(), POLL_INTERVAL_MS)
  }

  stopPolling() {
    clearInterval(this.pollTimer)
    this.pollTimer = null
  }

  async check() {
    if (this.checking || this.leaving) return
    this.checking = true

    try {
      const response = await fetch(this.statusUrlValue, {
        headers: { Accept: "application/json" },
        cache: "no-store",
      })
      if (!response.ok) return

      const status = await response.json()
      // A broadcast may have replaced this screen while the request was in
      // flight; if so, the new content is already up to date.
      if (this.element.isConnected) this.apply(status)
    } catch {
      // Offline or the connection dropped; the next check will try again.
    } finally {
      this.checking = false
    }
  }

  apply(status) {
    switch (this.screenValue) {
      case "waiting":
        if (status.started) this.reload()
        break

      case "playing":
        if (status.ended) { this.reload(); break }
        for (const [uuid, left] of Object.entries(status.squares_left)) {
          const counter = document.getElementById(`squares_left_${uuid}`)
          if (counter && counter.textContent !== String(left)) counter.textContent = left
        }
        break

      case "results":
        if (status.rematch_path) {
          this.go(status.rematch_path)
        } else if (status.rematch_requested && !document.getElementById(`accept_rematch_${this.gameUuidValue}`)) {
          this.reload()
        }
        break
    }
  }

  reload() {
    this.go(window.location.href)
  }

  go(url) {
    this.leaving = true
    this.stopPolling()
    Turbo.visit(url, { action: "replace" })
  }
}
