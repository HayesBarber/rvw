import assert from 'node:assert/strict'
import test from 'node:test'
import { parseDiffFromFile } from '@pierre/diffs'
import { activeFileMatch, createFileSearchRequest, orderFileMatches } from './file-search-request.js'

const result = {
  matches: [
    { lineNumber: 1, side: 'new', spans: [{ start: 0, end: 3 }] },
    { lineNumber: 4, side: 'old', spans: [{ start: 0, end: 3 }, { start: 4, end: 7 }] },
  ],
}

function fixture() {
  const pending = new Map()
  const request = createFileSearchRequest({
    search: (query) => new Promise((resolve) => pending.set(query, resolve)),
    position: (match) => match.lineNumber,
    delay: 0,
  })
  return {
    request,
    async finish(query, value = result) {
      while (!pending.has(query)) await new Promise((resolve) => setTimeout(resolve, 0))
      pending.get(query)(value)
      await Promise.resolve()
    },
  }
}

test('initial match follows the cursor and next and previous wrap by occurrence', async () => {
  const { request, finish } = fixture()
  request.update('find', 3)
  await finish('find')
  const active = () => activeFileMatch(request.getSnapshot())
  assert.equal(request.getSnapshot().count, 3)
  assert.deepEqual(active(), { lineNumber: 4, side: 'old', span: { start: 0, end: 3 } })
  assert.equal(request.move(1), true)
  assert.deepEqual(active(), { lineNumber: 4, side: 'old', span: { start: 4, end: 7 } })
  request.move(1)
  assert.equal(active().lineNumber, 1)
  request.move(-1, 4)
  assert.equal(active().span.start, 4)
  request.update('later', 8)
  await finish('later')
  assert.equal(active().lineNumber, 1)
})

test('empty queries, no matches, and edits still in composition cannot navigate', async () => {
  const { request, finish } = fixture()
  request.update('draft', 0, true)
  assert.equal(request.getSnapshot().status, 'idle')
  assert.equal(request.move(1), false)
  request.update('missing', 0)
  await finish('missing', { matches: [] })
  assert.equal(activeFileMatch(request.getSnapshot()), null)
  assert.equal(request.move(-1), false)
  request.update('', 0)
  assert.equal(request.getSnapshot().status, 'idle')
})

test('older queries and replies for a discarded file cannot change the active selection', async () => {
  const { request, finish } = fixture()
  request.update('old', 0)
  await new Promise((resolve) => setTimeout(resolve, 0))
  request.update('new', 0)
  await finish('new')
  const current = request.getSnapshot()
  await finish('old', { matches: [] })
  assert.equal(request.getSnapshot(), current)

  request.update('old file', 0)
  await new Promise((resolve) => setTimeout(resolve, 0))
  request.cancel()
  const replacement = fixture().request
  await finish('old file')
  assert.equal(request.getSnapshot().count, 0)
  assert.equal(replacement.getSnapshot().query, '')
})

test('viewer counts context once and interleaves uneven replacement rows', () => {
  const context = 'same\n'.repeat(12)
  const diff = parseDiffFromFile(
    { name: 'old', contents: context + 'old1\nold2\n' + context },
    { name: 'new', contents: context + 'new1\nnew2\nnew3\n' + context },
  )
  const lines = (side, numbers) => numbers.map((lineNumber) => ({ side, lineNumber }))
  const matches = [...lines('old', [1, 13, 14, 26]), ...lines('new', [1, 13, 14, 15, 27])]
  assert.deepEqual(orderFileMatches(matches, diff).map(({ side, lineNumber }) => side + lineNumber),
    ['new1', 'old13', 'new13', 'old14', 'new14', 'new15', 'new27'])
  assert.deepEqual(orderFileMatches(lines('old', [1, 14, 26]), diff), lines('old', [14]))
})

test('one-sided diffs preserve every matching source line', () => {
  const file = { name: 'file', contents: 'one\ntwo\n' }
  for (const side of ['old', 'new']) {
    const diff = side === 'old' ? parseDiffFromFile(file, null) : parseDiffFromFile(null, file)
    const matches = [{ side, lineNumber: 2 }]
    assert.deepEqual(orderFileMatches(matches, diff), matches)
  }
})
