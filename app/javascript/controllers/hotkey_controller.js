import { Controller } from "@hotwired/stimulus"

// Clicks its element when the hotkey fires (bound via data-action, e.g. keydown.meta+k@window->hotkey#click).
export default class extends Controller {
  click(event) {
    // With text selected in the editor, Cmd/Ctrl+K stays the editor's "make a link"
    if (event.target.isContentEditable && !getSelection().isCollapsed) return

    event.preventDefault()
    this.element.click()
  }
}
