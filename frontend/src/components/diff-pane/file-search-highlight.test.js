import assert from 'node:assert/strict'
import test from 'node:test'
import { rangeForFileSearchSpan } from './file-search-highlight.js'

test('an exact search range starts and ends inside syntax token text nodes', () => {
  const nodes = ['😀const', ' ', 'name', ' = ', 'name'].map((text) => ({ length: text.length }))
  function rangeFor(start, end) {
    const remaining = [...nodes]
    const points = []
    const line = { ownerDocument: {
      defaultView: { NodeFilter: { SHOW_TEXT: 4 } },
      createTreeWalker: () => ({ nextNode: () => remaining.shift() }),
      createRange: () => ({
        setStart: (node, offset) => points.push([nodes.indexOf(node), offset]),
        setEnd: (node, offset) => points.push([nodes.indexOf(node), offset]),
      }),
    } }
    return { range: rangeForFileSearchSpan(line, { start, end }), points }
  }
  assert.deepEqual(rangeFor(2, 12).points, [[0, 2], [2, 4]])
  assert.deepEqual(rangeFor(15, 19).points, [[4, 0], [4, 4]])
  assert.equal(rangeFor(0, 99).range, null)
})
