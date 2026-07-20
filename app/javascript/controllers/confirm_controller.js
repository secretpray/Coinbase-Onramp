import { Controller } from "@hotwired/stimulus"

// Replaces the browser's blocking confirm() for every link or submit control
// carrying data-confirm. The original action is replayed only after consent.
export default class extends Controller {
  static targets = ["panel", "title", "message", "accept"]

  connect() {
    this.onClick = this.interceptClick.bind(this)
    this.onSubmit = this.interceptSubmit.bind(this)
    this.onKeydown = this.closeOnEscape.bind(this)
    document.addEventListener("click", this.onClick, true)
    document.addEventListener("submit", this.onSubmit, true)
    document.addEventListener("keydown", this.onKeydown)
  }

  disconnect() {
    document.removeEventListener("click", this.onClick, true)
    document.removeEventListener("submit", this.onSubmit, true)
    document.removeEventListener("keydown", this.onKeydown)
  }

  interceptClick(event) {
    const trigger = event.target.closest("a[data-confirm], button[data-confirm], input[data-confirm]")
    if (!trigger || this.replayingTrigger === trigger) return

    event.preventDefault()
    event.stopImmediatePropagation()
    this.pendingTrigger = trigger
    this.pendingForm = trigger.form
    this.show(trigger)
  }

  interceptSubmit(event) {
    const trigger = event.submitter || event.target
    const message = trigger?.dataset?.confirm || event.target.dataset.confirm
    if (!message || this.replayingForm === event.target) return

    event.preventDefault()
    event.stopImmediatePropagation()
    this.pendingForm = event.target
    this.pendingTrigger = event.submitter
    this.show(trigger, message)
  }

  accept() {
    const trigger = this.pendingTrigger
    const form = this.pendingForm
    this.close()

    if (form) {
      this.replayingForm = form
      form.requestSubmit(trigger || undefined)
      this.replayingForm = null
    } else if (trigger) {
      this.replayingTrigger = trigger
      trigger.click()
      this.replayingTrigger = null
    }
  }

  close() {
    this.panelTarget.classList.add("hidden")
    document.body.classList.remove("overflow-hidden")
    this.pendingTrigger = null
    this.pendingForm = null
  }

  backdropClose(event) {
    if (event.target === this.panelTarget) this.close()
  }

  closeOnEscape(event) {
    if (event.key === "Escape" && !this.panelTarget.classList.contains("hidden")) {
      event.preventDefault()
      this.close()
    }
  }

  show(trigger, message = trigger?.dataset?.confirm) {
    this.messageTarget.textContent = message
    this.titleTarget.textContent = trigger?.dataset?.confirmTitle || "Confirm action"
    this.acceptTarget.textContent = trigger?.dataset?.confirmAccept || "Continue"
    this.panelTarget.classList.remove("hidden")
    document.body.classList.add("overflow-hidden")
    requestAnimationFrame(() => this.acceptTarget.focus())
  }
}
