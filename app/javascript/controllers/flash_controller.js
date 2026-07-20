import { Controller } from "@hotwired/stimulus"

// Cube-style toast lifecycle: enter from the lower right, pause-free timeout,
// then leave before removal so a stack never jumps abruptly.
export default class extends Controller {
  static values = { duration: { type: Number, default: 5000 } }

  connect() {
    requestAnimationFrame(() => this.element.classList.add("cube-toast--visible"))
    this.timer = setTimeout(() => this.dismiss(), this.durationValue)
  }

  disconnect() {
    clearTimeout(this.timer)
  }

  dismiss() {
    if (this.closing) return

    this.closing = true
    clearTimeout(this.timer)
    this.element.classList.remove("cube-toast--visible")
    this.element.classList.add("cube-toast--leaving")
    this.element.addEventListener("animationend", () => this.element.remove(), { once: true })
  }
}
