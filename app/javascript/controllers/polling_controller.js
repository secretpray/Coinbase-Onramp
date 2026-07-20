import { Controller } from "@hotwired/stimulus"

// Reloads the return page while a transaction is in progress. The page owns
// the session reference, so each refresh re-renders the correct Turbo frame.
export default class extends Controller {
  static values = { interval: { type: Number, default: 5000 } }

  connect() {
    this.timer = setInterval(() => this.reload(), this.intervalValue)
  }

  disconnect() {
    clearInterval(this.timer)
  }

  reload() {
    window.location.reload()
  }
}
