import { Controller } from "@hotwired/stimulus"

// Copies data-clipboard-value (or a target element's text) to the clipboard
// and briefly swaps the icon to a check mark.
export default class extends Controller {
  static values = { value: String }
  static targets = ["icon"]

  copy() {
    const text = this.value
    if (!text) return

    navigator.clipboard.writeText(text).then(() => this.flash())
  }

  flash() {
    const icon = this.iconTarget
    const original = icon.innerHTML
    icon.innerHTML = '<path stroke-linecap="round" stroke-linejoin="round" d="m4.5 12.75 6 6 9-13.5" />'
    setTimeout(() => { icon.innerHTML = original }, 1500)
  }
}
