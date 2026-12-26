import { Controller } from "@hotwired/stimulus"
import { FetchRequest } from "@rails/request.js";

export default class extends Controller {
  static targets = ['cell', 'editToggle']
  // Daily puzzles post moves to their own endpoint; versus uses the default.
  static values = { checkUrl: { type: String, default: "/check_input" } }

  connect() {
    // When true, number presses write pencil-mark candidates into the
    // selected cell instead of committing a scored answer.
    this.editMode = false;

    let that = this;
    document.onkeydown = function (e) {
      // TODO: This can probably be broken up into methods on the CellController and delegated over using [Outlets](https://stimulus.hotwired.dev/reference/outlets)
      if (!['Digit1', 'Digit2', 'Digit3', 'Digit4', 'Digit5', 'Digit6', 'Digit7', 'Digit8', 'Digit9', 'Backspace',
        'Numpad1', 'Numpad2', 'Numpad3', 'Numpad4', 'Numpad5', 'Numpad6', 'Numpad7', 'Numpad8', 'Numpad9'].includes(e.code)) {
        return;
      }
      let selectedCell = that.selectedCell()
      if (selectedCell === undefined) { return }
      if (selectedCell.classList.contains("prefilledCell")) { return }

      if (e.code === 'Backspace') {
        that.clearCell(selectedCell)
        return;
      }

      // This feels hacky and there's probably a more native/correct way to do this
      // but I'm just trying to get it to work right now. I want to trigger the
      // button click event for the digit that was selected.
      document.getElementById(`select_${e.key}`).click()
    };
    this.restoreNotes();
    this.disableCompletedNumberSelection();
    this.updateEditToggle();
  }

  selectCell(event) {
    let targetCell = this.cellFromEvent(event)
    if (targetCell === null) { return }

    if (targetCell.classList.contains("selected")) {
      this.deselectCells()
      event.stopImmediatePropagation()
    } else {
      this.deselectCells()
      targetCell.classList.add("selected")
      this.highlightAlikeCells(targetCell)
    }
  }

  deselectCells() {
    for (const cell of this.cellTargets) {
      cell.classList.remove("selected")
      cell.classList.remove("highlighted")
    }
  }

  // Highlights every cell that shares the given cell's number, whether that
  // number is committed as a value or is just penciled in as a candidate.
  highlightAlikeCells(sourceCell) {
    const selectedNumber = this.getCellValue(sourceCell);
    if (selectedNumber === "") { return }
    this.highlightNumber(selectedNumber, sourceCell)
  }

  highlightNumber(number, sourceCell) {
    const wanted = String(number)
    this.cellTargets.forEach((cell) => {
      if (cell === sourceCell) { return }
      if (this.getCellValue(cell) === wanted || this.getCandidates(cell).includes(wanted)) {
        cell.classList.add("highlighted")
      }
    })
  }

  makeSelection(event) {
    // Get selected cell
    let selectedCell = this.selectedCell()
    if (selectedCell === undefined) { return }
    if (selectedCell.classList.contains("prefilledCell")) { return }
    if (selectedCell.classList.contains("correctSelection")) { return }
    if (event.target.classList.contains("disabled")) { return } // Do nothing for keyboard users for completed numbers

    const selectedNumber = event.target.innerText.trim();

    // In edit mode we just toggle a candidate. This never touches the server
    // so it can't count for or against the player's score.
    if (this.editMode) {
      this.toggleCandidate(selectedCell, selectedNumber)
      this.refreshHighlight(selectedCell, selectedNumber)
      this.saveNotes()
      return;
    }

    const cellIndex = selectedCell.id;

    const request = this.isSelectionCorrect(selectedNumber, cellIndex)

    request.then((response) => {
      if (response.ok) {
        const bodyPromise = response.json
        bodyPromise.then((body) => {
          const is_correct        = body.is_correct
          const is_game_over      = body.game_over

          if (is_game_over) {
            // Versus shows the game-over screen via a Turbo Stream broadcast.
            // Daily puzzles send the result page URL instead.
            this.forgetNotes()
            if (body.redirect_url) {
              Turbo.visit(body.redirect_url)
            } else {
              // If the broadcast doesn't arrive (the socket dropped), reload:
              // the server renders the results for a finished match.
              setTimeout(() => {
                if (document.getElementById("sudoku-board")) {
                  Turbo.visit(window.location.href, { action: "replace" })
                }
              }, 2000)
            }
          }
          else if (is_correct) {
            const remaining_numbers = Array.from(body.remaining_numbers)
            selectedCell.classList.remove("incorrectSelection")
            selectedCell.classList.add("correctSelection")
            // A confirmed answer rules this number out of every peer cell, so
            // tidy up any now-impossible pencil marks in the same row, column,
            // and box.
            this.removeCandidateFromPeers(selectedCell, selectedNumber)
            this.saveNotes()
            if (selectedCell.classList.contains("selected")) {
              this.refreshHighlight(selectedCell, selectedNumber)
            }
            if (!remaining_numbers.includes(parseInt(selectedNumber))) {
              // Hide the number from selection options since
              // it is no longer a remaining number (i.e. it has been
              // completed).
              this.markSelectionNumberDisabled(selectedNumber)
            }
          } else {
            selectedCell.classList.add("incorrectSelection")
          }
        })
      }
    })
    // Update it's value with the selection
    this.setCellValue(selectedCell, selectedNumber)
    this.saveNotes()

    this.deselectCells()
    this.highlightNumber(selectedNumber, selectedCell)
    selectedCell.classList.remove("highlighted")
    selectedCell.classList.add("selected")
  }

  clearButtonClick(event) {
    let selectedCell = this.selectedCell()
    this.clearCell(selectedCell)
  }

  clearCell(selectedCell) {
    if (selectedCell === undefined || selectedCell === null) { return }
    if (selectedCell.classList.contains("prefilledCell"))    { return }
    if (selectedCell.classList.contains("correctSelection")) { return }

    if (selectedCell.classList.contains("hasValue")) {
      // The cell holds a (necessarily incorrect) committed value: clear it
      // and let any candidates that were underneath it show through again.
      this.clearCellValue(selectedCell)
    } else {
      // Otherwise just wipe the pencil marks.
      this.clearCandidates(selectedCell)
    }
    this.saveNotes()

    this.cellTargets.forEach((cell) => cell.classList.remove("highlighted"))
  }

  toggleEditMode() {
    this.editMode = !this.editMode
    this.updateEditToggle()
  }

  updateEditToggle() {
    if (!this.hasEditToggleTarget) { return }
    const btn   = this.editToggleTarget
    const label = btn.querySelector(".editModeLabel")
    if (this.editMode) {
      btn.classList.remove("btn-outline-secondary")
      btn.classList.add("btn-warning", "active")
      if (label) { label.textContent = "Notes: On" }
    } else {
      btn.classList.remove("btn-warning", "active")
      btn.classList.add("btn-outline-secondary")
      if (label) { label.textContent = "Notes: Off" }
    }
  }

  disableCompletedNumberSelection() {
    // Get all the filled cells (given clues, plus correct answers restored
    // when a daily puzzle is resumed)
    let prefilled = document.querySelectorAll('.prefilledCell, .correctSelection')

    // Of the prefilled cells, find the numbers that have all 9 already filled
    let available_numbers = []
    for(let i = 0; i < prefilled.length; i++) {
      let cell = prefilled[i]
      available_numbers.push(cell.dataset.boardPrefilledValue)
    }
    const number_counts = available_numbers.reduce((acc, e) => acc.set(e, (acc.get(e) || 0) + 1), new Map());

    let filled_numbers = []
    for(let pair of number_counts) { if(pair[1] === 9) { filled_numbers.push(pair[0])} }

    // Of the already filled numbers, disable the selection button for it
    for(let number of filled_numbers) { this.markSelectionNumberDisabled(number) }
  }

  markSelectionNumberDisabled(selectedNumber) {
    document.getElementById(`select_${selectedNumber}`).classList.remove('btn-primary')
    document.getElementById(`select_${selectedNumber}`).classList.add('btn')
    document.getElementById(`select_${selectedNumber}`).classList.add('btn-outline-secondary')
    document.getElementById(`select_${selectedNumber}`).classList.add('disabled')
  }

  // --- Cell value / candidate helpers ---------------------------------------

  selectedCell() {
    return this.cellTargets.find(cell => cell.classList.contains("selected"))
  }

  cellFromEvent(event) {
    return event.target.closest('[data-board-target="cell"]')
  }

  getCellValue(cell) {
    const span = cell.querySelector(".cellValue")
    return span ? span.textContent.trim() : ""
  }

  setCellValue(cell, number) {
    const span = cell.querySelector(".cellValue")
    if (span) { span.textContent = number }
    cell.classList.add("hasValue")
  }

  clearCellValue(cell) {
    const span = cell.querySelector(".cellValue")
    if (span) { span.textContent = "" }
    cell.classList.remove("hasValue")
    cell.classList.remove("incorrectSelection")
  }

  // Candidates that are visible (i.e. the cell has no committed value).
  getCandidates(cell) {
    if (cell.classList.contains("hasValue")) { return [] }
    return Array.from(cell.querySelectorAll(".candidate"))
      .filter(span => span.textContent.trim() !== "")
      .map(span => span.dataset.candidate)
  }

  toggleCandidate(cell, number) {
    const span = cell.querySelector(`.candidate[data-candidate="${number}"]`)
    if (!span) { return }
    span.textContent = span.textContent.trim() === "" ? number : ""
  }

  clearCandidates(cell) {
    cell.querySelectorAll(".candidate").forEach(span => span.textContent = "")
  }

  removeCandidate(cell, number) {
    const span = cell.querySelector(`.candidate[data-candidate="${number}"]`)
    if (span) { span.textContent = "" }
  }

  // Strips the given candidate from every cell sharing a row, column, or 3x3
  // box with the source cell. Cell ids are the row-major index (0..80).
  removeCandidateFromPeers(cell, number) {
    const id  = parseInt(cell.id, 10)
    const row = Math.floor(id / 9)
    const col = id % 9

    this.cellTargets.forEach((peer) => {
      if (peer === cell) { return }
      const peerId  = parseInt(peer.id, 10)
      const peerRow = Math.floor(peerId / 9)
      const peerCol = peerId % 9

      const sameRow = peerRow === row
      const sameCol = peerCol === col
      const sameBox = Math.floor(peerRow / 3) === Math.floor(row / 3) &&
                      Math.floor(peerCol / 3) === Math.floor(col / 3)

      if (sameRow || sameCol || sameBox) {
        this.removeCandidate(peer, number)
      }
    })
  }

  // After toggling a candidate, refresh the board highlight so matching
  // values and candidates light up for the number just touched.
  refreshHighlight(selectedCell, number) {
    this.cellTargets.forEach((cell) => cell.classList.remove("highlighted"))
    this.highlightNumber(number, selectedCell)
  }

  // --- Saving notes across reloads ------------------------------------------
  //
  // Right answers are kept on the server and drawn into the board on reload.
  // Pencil marks and wrong answers never reach the server, so they are kept in
  // this browser's localStorage, one entry per game.

  static STORAGE_PREFIX = "sudoku-board-notes:"
  static STORAGE_MAX_AGE_MS = 7 * 24 * 60 * 60 * 1000

  storageKey() {
    const gameId = document.getElementById("game-id")?.innerText.trim()
    return gameId ? this.constructor.STORAGE_PREFIX + gameId : null
  }

  // Cells the player can still change (not clues, not right answers).
  openCells() {
    return this.cellTargets.filter(cell =>
      !cell.classList.contains("prefilledCell") && !cell.classList.contains("correctSelection"))
  }

  saveNotes() {
    const key = this.storageKey()
    if (!key) { return }

    const cells = {}
    this.openCells().forEach((cell) => {
      const candidates = Array.from(cell.querySelectorAll(".candidate"))
        .filter(span => span.textContent.trim() !== "")
        .map(span => span.dataset.candidate)
      const value = cell.classList.contains("hasValue") ? this.getCellValue(cell) : ""
      if (candidates.length === 0 && value === "") { return }
      cells[cell.id] = { candidates, value }
    })

    try {
      if (Object.keys(cells).length === 0) {
        localStorage.removeItem(key)
      } else {
        localStorage.setItem(key, JSON.stringify({ savedAt: Date.now(), cells }))
      }
    } catch (_error) {
      // Storage can be full or blocked (e.g. private browsing). Notes are a
      // convenience, so the game carries on without them.
    }
  }

  restoreNotes() {
    this.pruneOldNotes()
    const key = this.storageKey()
    if (!key) { return }

    let saved
    try { saved = JSON.parse(localStorage.getItem(key)) } catch (_error) { return }
    if (!saved || !saved.cells) { return }

    this.openCells().forEach((cell) => {
      const entry = saved.cells[cell.id]
      if (!entry) { return }
      (entry.candidates || []).forEach((number) => {
        const span = cell.querySelector(`.candidate[data-candidate="${number}"]`)
        if (span) { span.textContent = number }
      })
      // Any value the server did not restore as a right answer was wrong.
      if (entry.value) {
        this.setCellValue(cell, entry.value)
        cell.classList.add("incorrectSelection")
      }
    })
  }

  forgetNotes() {
    const key = this.storageKey()
    if (!key) { return }
    try { localStorage.removeItem(key) } catch (_error) { /* nothing to do */ }
  }

  // Drops notes for games not touched in a week, so storage doesn't fill up
  // with finished or abandoned games.
  pruneOldNotes() {
    try {
      const prefix = this.constructor.STORAGE_PREFIX
      const cutoff = Date.now() - this.constructor.STORAGE_MAX_AGE_MS
      Object.keys(localStorage)
        .filter(key => key.startsWith(prefix))
        .forEach((key) => {
          let saved
          try { saved = JSON.parse(localStorage.getItem(key)) } catch (_error) { saved = null }
          if (!saved || !(saved.savedAt > cutoff)) { localStorage.removeItem(key) }
        })
    } catch (_error) {
      // Storage unavailable: nothing to prune.
    }
  }

  async isSelectionCorrect(selectedNumber, cellIndex) {
    const requestData = {
      body: {
        game_id: document.getElementById("game-id").innerText,
        match_id: document.getElementById("match-id").innerText,
        selected_cell: cellIndex,
        selected_value: selectedNumber
      }
    }

    let url        = window.location.origin + this.checkUrlValue
    const request  = new FetchRequest('post', url, requestData)
    const response = await request.perform()

    return response
  }
}
