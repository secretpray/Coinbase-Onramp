import { Controller } from "@hotwired/stimulus"

// Custom listbox over a hidden native select. The select remains the form
// value carrier, while the visible control is fully themeable and keyboard
// accessible on every browser.
export default class extends Controller {
  static targets = ["button", "panel", "label", "option", "select"]
  static values = { placeholder: String }

  connect() {
    this.onDocumentClick = (event) => {
      if (!this.element.contains(event.target)) this.close()
    }
    this.onSelectChange = () => this.syncFromSelect()
    document.addEventListener("click", this.onDocumentClick)
    this.selectTarget?.addEventListener("change", this.onSelectChange)
    this.syncFromSelect()
  }

  disconnect() {
    document.removeEventListener("click", this.onDocumentClick)
    this.selectTarget?.removeEventListener("change", this.onSelectChange)
  }

  toggle(event) {
    event.preventDefault()
    this.expanded ? this.close() : this.open()
  }

  open() {
    this.panelTarget.classList.remove("hidden")
    this.buttonTarget.setAttribute("aria-expanded", "true")
    ;(this.selectedOption || this.optionTargets[0])?.focus()
  }

  close() {
    this.panelTarget.classList.add("hidden")
    this.buttonTarget.setAttribute("aria-expanded", "false")
  }

  select(event) {
    event.preventDefault()
    this.commit(event.currentTarget.dataset.value)
    this.close()
    this.buttonTarget.focus()
  }

  onButtonKeydown(event) {
    if (["ArrowDown", "ArrowUp", "Enter", " "].includes(event.key)) {
      event.preventDefault()
      this.open()
    }
  }

  onPanelKeydown(event) {
    switch (event.key) {
      case "Escape":
        event.preventDefault()
        this.close()
        this.buttonTarget.focus()
        break
      case "Enter":
      case " ":
        event.preventDefault()
        this.select({ preventDefault() {}, currentTarget: event.currentTarget })
        break
      case "ArrowDown":
        event.preventDefault()
        this.moveFocus(event.currentTarget, 1)
        break
      case "ArrowUp":
        event.preventDefault()
        this.moveFocus(event.currentTarget, -1)
        break
      case "Home":
        event.preventDefault()
        this.optionTargets[0]?.focus()
        break
      case "End":
        event.preventDefault()
        this.optionTargets.at(-1)?.focus()
        break
    }
  }

  commit(value) {
    if (this.selectTarget.value !== value) {
      this.selectTarget.value = value
      this.selectTarget.dispatchEvent(new Event("change", { bubbles: true }))
    }
    this.syncFromSelect()
  }

  syncFromSelect() {
    const value = this.selectTarget.value
    this.optionTargets.forEach((option) => {
      option.setAttribute("aria-selected", String(option.dataset.value === value))
    })
    const option = this.selectedOption
    this.labelTarget.textContent = option?.dataset.label || option?.textContent.trim() || this.placeholderValue
  }

  moveFocus(from, step) {
    const index = this.optionTargets.indexOf(from)
    if (index === -1) return

    this.optionTargets[Math.min(Math.max(index + step, 0), this.optionTargets.length - 1)]?.focus()
  }

  get expanded() {
    return this.buttonTarget.getAttribute("aria-expanded") === "true"
  }

  get selectedOption() {
    return this.optionTargets.find((option) => option.getAttribute("aria-selected") === "true")
  }
}
