// Enter sends a message, so Shift+Enter is how you write more lines. In the editor it only broke the line inside the
// same paragraph, so markdown on the next line ("- ", "1. ", "> ", a ``` fence) never became a list, a quote or a code
// block. Make it start a new block, as Enter does in the editor's toolbar mode: lists continue (and Tab nests them),
// an empty item ends the list, a code block takes another line.
document.addEventListener("keydown", event => {
  if (event.key !== "Enter" || !event.shiftKey || event.metaKey || event.ctrlKey || event.altKey || event.isComposing) return
  if (!event.target.closest?.("lexxy-editor")) return
  if (document.querySelector(".lexxy-prompt-menu--visible")) return // Shift+Enter in the mention menu is the editor's

  event.preventDefault()
  event.stopPropagation()
  // The editor decides on its own keydown: replay it as an Enter without Shift. Flagged as composing so the composer,
  // which sends on a plain Enter, leaves it alone.
  event.target.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", code: "Enter", keyCode: 13, bubbles: true, cancelable: true, isComposing: true }))
}, true)
