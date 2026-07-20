import { Controller } from "@hotwired/stimulus"

// Toggles dark/light theme on <html>, persists to localStorage and (for
// signed-in users) to the profile on the server (Cube keeps it on
// user_profiles.theme).
export default class extends Controller {
  static values = { preference: String }

  connect() {
    // A signed-in user's profile is the source of truth. Otherwise an old
    // localStorage value can silently override a theme chosen in Preferences.
    this.apply(this.initialPreference, { persistServer: false })
  }

  toggle() {
    const next = document.documentElement.classList.contains("dark") ? "light" : "dark"
    this.apply(next, { persistServer: true })
  }

  apply(preference, { persistServer }) {
    const dark = preference === "dark" || (preference === "system" && window.matchMedia("(prefers-color-scheme: dark)").matches)
    document.documentElement.classList.toggle("dark", dark)
    document.documentElement.dataset.theme = preference
    try { localStorage.setItem("theme", preference) } catch (e) {}
    if (persistServer && this.signedIn) this.persist(preference)
  }

  persist(preference) {
    fetch("/profile.json", {
      method: "PATCH",
      headers: {
        "Content-Type": "application/json",
        "X-CSRF-Token": document.querySelector("meta[name='csrf-token']")?.content
      },
      body: JSON.stringify({ user_profile: { theme: preference } }),
      credentials: "same-origin",
      keepalive: true
    })
  }

  get initialPreference() {
    if (this.signedIn) return this.preferenceValue || "system"

    return this.storedTheme || this.preferenceValue || "system"
  }

  get storedTheme() {
    try { return localStorage.getItem("theme") } catch (e) { return null }
  }

  get signedIn() {
    return document.querySelector("meta[name='signed-in']")?.content === "true"
  }
}
