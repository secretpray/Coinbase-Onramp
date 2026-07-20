import { Controller } from "@hotwired/stimulus"

// shadcn-style dialog: open/close triggers, backdrop click and ESC to close.
export default class extends Controller {
  static targets = ["panel"]

  open() {
    this.panelTarget.classList.remove("hidden")
    document.body.classList.add("overflow-hidden")
  }

  close() {
    this.panelTarget.classList.add("hidden")
    document.body.classList.remove("overflow-hidden")
  }

  backdropClose(event) {
    if (event.target === this.panelTarget) this.close()
  }

  connect() {
    this.boundKeydown = this.keydown.bind(this)
    document.addEventListener("keydown", this.boundKeydown)
  }

  disconnect() {
    document.removeEventListener("keydown", this.boundKeydown)
  }

  keydown(event) {
    if (event.key === "Escape" && !this.panelTarget.classList.contains("hidden")) this.close()
  }
}
