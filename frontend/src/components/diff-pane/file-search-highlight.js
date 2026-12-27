// Zig returns UTF-16 offsets for the entire source line. The highlighter splits
// that line into syntax tokens. DOM ranges use offsets within each text node.
export function rangeForFileSearchSpan(line, { start, end }) {
  const document = line.ownerDocument
  const walker = document.createTreeWalker(line, document.defaultView.NodeFilter.SHOW_TEXT)
  const range = document.createRange()
  let offset = 0
  let started = false
  for (let node = walker.nextNode(); node; node = walker.nextNode()) {
    const limit = offset + node.length
    if (!started && start < limit) {
      range.setStart(node, start - offset)
      started = true
    }
    if (started && end <= limit) {
      range.setEnd(node, end - offset)
      return range
    }
    offset = limit
  }
  return null
}

function revealHorizontally(line, rect) {
  if (!line.closest('pre[data-overflow="scroll"]')) return
  const code = line.closest('[data-code]')
  if (!code) return
  const bounds = code.getBoundingClientRect()
  const gutter = code.querySelector('[data-gutter]')?.getBoundingClientRect()
  // The fixed gutter can cover the start of an unwrapped match.
  const left = Math.max(bounds.left, gutter?.right ?? bounds.left)
  if (rect.left < left || rect.right > bounds.right) {
    code.scrollLeft += rect.left - left - 8
  }
}

export function createFileSearchHighlight() {
  let marks = []
  return {
    clear() {
      for (const mark of marks) mark.remove()
      marks = []
    },
    paint(node, match, isDiff, reveal) {
      this.clear()
      if (!match || !node?.shadowRoot) return false
      // The same line number can refer to different text on each side of a split diff.
      const side = match.side === 'old' ? 'deletions' : 'additions'
      const row = `[data-line="${match.lineNumber}"]`
      const line = node.shadowRoot.querySelector(isDiff ? `[data-${side}] ${row}, [data-unified] ${row}` : row)
      if (!line) return false
      const range = rangeForFileSearchSpan(line, match.span)
      if (!range) return false
      if (reveal) {
        const first = Array.from(range.getClientRects()).find((rect) => rect.width > 0 && rect.height > 0)
        if (!first) return false
        revealHorizontally(line, first)
      }
      // A range can cross several tokens or wrapped rows. After scrolling,
      // convert each visible rectangle to a position relative to the source line.
      const bounds = line.getBoundingClientRect()
      const marksFragment = line.ownerDocument.createDocumentFragment()
      for (const rect of range.getClientRects()) {
        if (rect.width <= 0 || rect.height <= 0) continue
        const mark = line.ownerDocument.createElement('span')
        mark.setAttribute('data-rvw-search-match', '')
        mark.setAttribute('aria-hidden', 'true')
        mark.style.left = `${rect.left - bounds.left}px`
        mark.style.top = `${rect.top - bounds.top}px`
        mark.style.width = `${rect.width}px`
        mark.style.height = `${rect.height}px`
        marks.push(mark)
        marksFragment.append(mark)
      }
      if (!marks.length) return false
      line.append(marksFragment)
      return true
    },
  }
}
