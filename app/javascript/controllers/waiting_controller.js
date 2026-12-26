import { Controller } from "@hotwired/stimulus"

// Runs on player 1's "waiting for challenger" screen. It does two jobs:
//
// 1. Catches a start that the page missed. When the opponent joins, the server
//    swaps in the game board with a Turbo Stream broadcast over a WebSocket.
//    Phone browsers drop that WebSocket while the browser is in the background
//    (for example while player 1 pastes the link into a chat app), and a
//    broadcast sent during that gap is lost for good. So, whenever the page is
//    visible, we also ask the server every few seconds whether the match has
//    started, and check at once when the page comes back into view. If it has
//    started, we reload the page, and the server renders the game board.
//
// 2. Tracks when player 1 leaves before an opponent ever joins — our clearest
//    signal for the "created then abandoned" matches we're trying to
//    understand. We deliberately use `pagehide` rather than `visibilitychange`:
//    switching apps to share the link is the opposite of abandoning, and only
//    `pagehide` fires on real unload. Neither the Turbo Stream swap nor our own
//    Turbo reload fires `pagehide`, so neither is counted as an abandonment.
const POLL_INTERVAL_MS = 5000

export default class extends Controller {
  static values = { matchKey: String, statusUrl: String }

  connect() {
    this.reported = false
    this.onPageHide = () => this.reportAbandoned()
    this.onVisibilityChange = () => this.syncPolling()
    // A page restored from the back/forward cache keeps this controller
    // connected but may have missed the start while it was frozen.
    this.onPageShow = (event) => { if (event.persisted) this.syncPolling() }

    window.addEventListener("pagehide", this.onPageHide)
    window.addEventListener("pageshow", this.onPageShow)
    document.addEventListener("visibilitychange", this.onVisibilityChange)
    this.syncPolling()
  }

  disconnect() {
    window.removeEventListener("pagehide", this.onPageHide)
    window.removeEventListener("pageshow", this.onPageShow)
    document.removeEventListener("visibilitychange", this.onVisibilityChange)
    this.stopPolling()
  }

  // Poll only while the page is visible: a hidden tab can't show the board
  // anyway, and this keeps idle tabs from loading the server.
  syncPolling() {
    if (document.visibilityState === "visible") {
      this.checkStarted()
      this.startPolling()
    } else {
      this.stopPolling()
    }
  }

  startPolling() {
    if (this.pollTimer) return
    this.pollTimer = setInterval(() => this.checkStarted(), POLL_INTERVAL_MS)
  }

  stopPolling() {
    clearInterval(this.pollTimer)
    this.pollTimer = null
  }

  async checkStarted() {
    if (!this.hasStatusUrlValue || this.checking || this.reloading) return
    this.checking = true

    try {
      const response = await fetch(this.statusUrlValue, {
        headers: { Accept: "application/json" },
        cache: "no-store",
      })
      if (!response.ok) return

      const { started } = await response.json()
      // The broadcast may have arrived while the request was in flight and
      // already replaced this screen; don't reload a board that's on show.
      if (started && this.element.isConnected) this.reloadIntoGame()
    } catch {
      // Offline or the connection dropped; the next poll will try again.
    } finally {
      this.checking = false
    }
  }

  reloadIntoGame() {
    this.reloading = true
    this.stopPolling()
    Turbo.visit(window.location.href, { action: "replace" })
  }

  reportAbandoned() {
    if (this.reported) return
    this.reported = true

    const data = new URLSearchParams({
      name: "waiting_abandoned",
      match_key: this.matchKeyValue,
    })

    // sendBeacon is built for unload-time requests; fall back to keepalive
    // fetch on the rare browser without it.
    if (navigator.sendBeacon) {
      navigator.sendBeacon("/et", data)
    } else {
      fetch("/et", { method: "POST", body: data, keepalive: true }).catch(() => {})
    }
  }
}
