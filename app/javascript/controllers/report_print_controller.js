import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  connect() {
    this.fit = this.fit.bind(this)
    this.restore = this.restore.bind(this)
    window.addEventListener("beforeprint", this.fit)
    window.addEventListener("afterprint", this.restore)
  }

  disconnect() {
    window.removeEventListener("beforeprint", this.fit)
    window.removeEventListener("afterprint", this.restore)
    this.restore()
  }

  fit() {
    this.restore()
    const measure = document.createElement("div")
    measure.style.cssText = "position:absolute;height:277mm;width:190mm;visibility:hidden;pointer-events:none;"
    document.body.appendChild(measure)
    const availableHeight = measure.getBoundingClientRect().height - 4
    const availableWidth = measure.getBoundingClientRect().width - 1
    measure.remove()
    const bounds = this.element.getBoundingClientRect()
    const height = Math.max(bounds.height, this.element.scrollHeight)
    const width = Math.max(bounds.width, this.element.scrollWidth)
    this.element.style.zoom = Math.min(1, availableHeight / height, availableWidth / width)
  }

  restore() {
    this.element.style.removeProperty("zoom")
  }
}
