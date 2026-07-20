import { Controller } from "@hotwired/stimulus"

// Opens the Coinbase-hosted Onramp widget in a popup (the widget cannot be
// iframed). data-popup-url-value holds the URL; auto: opens on connect.
export default class extends Controller {
  static values = { url: String, auto: { type: Boolean, default: false } }
  static targets = ["blocked"]

  connect() {
    if (this.autoValue) this.open()
  }

  open() {
    const popup = window.open(this.urlValue, "coinbase-onramp", "width=420,height=720")
    if (!popup && this.hasBlockedTarget) this.blockedTarget.classList.remove("hidden")
  }
}
