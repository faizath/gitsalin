import { Controller } from "@hotwired/stimulus"

// Copies the text of its `source` target to the clipboard. Uses the async
// Clipboard API in secure contexts and falls back to a hidden textarea +
// execCommand for plain-HTTP deployments, then flashes "Copied!" on the button.
export default class extends Controller {
  static targets = ["source"]

  copy(event) {
    event.preventDefault()
    const text = this.sourceTarget.textContent.trim()
    const done = () => {
      this.flash(event.currentTarget)
      this.toast("Webhook URL copied to clipboard")
    }
    if (navigator.clipboard && window.isSecureContext) {
      navigator.clipboard.writeText(text).then(done).catch(() => this.fallback(text, done))
    } else {
      this.fallback(text, done)
    }
  }

  // Floating success toast, styled with the app's existing .flash-notice classes.
  toast(message) {
    const el = document.createElement("div")
    el.className = "toast flash flash-notice"
    el.setAttribute("role", "status")
    el.textContent = message
    document.body.appendChild(el)
    requestAnimationFrame(() => el.classList.add("show"))
    setTimeout(() => {
      el.classList.remove("show")
      setTimeout(() => el.remove(), 200)
    }, 2000)
  }

  fallback(text, done) {
    const ta = document.createElement("textarea")
    ta.value = text
    ta.style.position = "fixed"
    ta.style.opacity = "0"
    document.body.appendChild(ta)
    ta.select()
    try { document.execCommand("copy") } catch (_) { /* no-op */ }
    document.body.removeChild(ta)
    done()
  }

  flash(btn) {
    const original = btn.textContent
    btn.textContent = "Copied!"
    setTimeout(() => { btn.textContent = original }, 1500)
  }
}
