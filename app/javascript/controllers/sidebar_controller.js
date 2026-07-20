import { Controller } from "@hotwired/stimulus"

// Cube-style app shell: the desktop sidebar can become an icon rail, while
// phones use a separate overlay instead of a cramped horizontal navigation.
export default class extends Controller {
  static targets = ["mobilePanel", "mobileBackdrop"]

  connect() {
    this.restoreDesktopState()
  }

  toggleDesktop() {
    const collapsed = !document.documentElement.hasAttribute("data-sidebar-collapsed")
    document.documentElement.toggleAttribute("data-sidebar-collapsed", collapsed)
    try { localStorage.setItem("sidebar_icon_only", String(collapsed)) } catch (_error) {}
  }

  openMobile() {
    this.mobilePanelTarget.classList.remove("hidden")
    this.mobileBackdropTarget.classList.remove("hidden")
    document.body.classList.add("overflow-hidden")
  }

  closeMobile() {
    this.mobilePanelTarget.classList.add("hidden")
    this.mobileBackdropTarget.classList.add("hidden")
    document.body.classList.remove("overflow-hidden")
  }

  restoreDesktopState() {
    try {
      document.documentElement.toggleAttribute("data-sidebar-collapsed", localStorage.getItem("sidebar_icon_only") === "true")
    } catch (_error) {}
  }
}
