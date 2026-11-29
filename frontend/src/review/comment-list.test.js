import assert from 'node:assert/strict'
import test from 'node:test'

import { createCommentGroups } from './comment-list.js'

function comment(id, target) {
  return { id, body: id, commentType: null, target }
}

test('review comments precede file groups and retain saved order', () => {
  const file = comment('file', { kind: 'file', path: 'README.md' })
  const first = comment('review-2', { kind: 'review' })
  const second = comment('review-1', { kind: 'review' })

  assert.deepEqual(createCommentGroups([file, first, second]), [
    { kind: 'review', comments: [first, second] },
    { kind: 'file', path: 'README.md', comments: [file] },
  ])
})

test('file and line comments follow tree order, file-before-line, and line order', () => {
  const line = comment('line', {
    kind: 'line', path: 'src/main.zig', side: 'old', startLine: 7, endLine: 9,
  })
  const readme = comment('readme', { kind: 'file', path: 'README.md' })
  const file = comment('file', { kind: 'file', path: 'src/main.zig' })
  const newLine = comment('new-line', {
    kind: 'line', path: 'src/main.zig', side: 'new', startLine: 2, endLine: 2,
  })

  assert.deepEqual(createCommentGroups([line, readme, file, newLine]), [
    { kind: 'file', path: 'src/main.zig', comments: [file, newLine, line] },
    { kind: 'file', path: 'README.md', comments: [readme] },
  ])
})

test('file group order is independent of input order and locale', () => {
  const paths = ['z.txt', 'a.txt', 'Z.txt', 'A.txt']
  const comments = paths.map((path) => comment(path, { kind: 'file', path }))
  const groupPaths = (input) => createCommentGroups(input).map((group) => group.path)

  assert.deepEqual(groupPaths(comments), ['A.txt', 'a.txt', 'Z.txt', 'z.txt'])
  assert.deepEqual(groupPaths(comments.toReversed()), groupPaths(comments))
})

test('empty sessions have no groups and review-only sessions need no file', () => {
  assert.deepEqual(createCommentGroups([]), [])
  const review = comment('review', { kind: 'review' })
  assert.deepEqual(createCommentGroups([review]), [
    { kind: 'review', comments: [review] },
  ])
})

test('grouping preserves saved data and does not change the source array', () => {
  const target = Object.freeze({ kind: 'file', path: 'src/main.zig' })
  const saved = Object.freeze({
    id: 'saved', body: 'Keep this text.\nAnd this line.', commentType: 'ISSUE', target,
  })
  const review = Object.freeze(comment('review', Object.freeze({ kind: 'review' })))
  const comments = Object.freeze([saved, review])
  const groups = createCommentGroups(comments)

  assert.equal(groups[0].comments[0], review)
  assert.equal(groups[1].comments[0], saved)
  groups[1].comments.pop()
  assert.deepEqual(comments, [saved, review])
  assert.equal(createCommentGroups(comments)[1].comments[0], saved)
})

test('comments overlay uses tree order and keeps review creation order', () => {
  const comments = [
    { id: 'line', body: 'Line', commentType: null, target: { kind: 'line', path: 'src/a-first.js', side: 'new', startLine: 3, endLine: 3 } },
    { id: 'root', body: 'Root', commentType: null, target: { kind: 'file', path: 'README.md' } },
    { id: 'review-z', body: 'Z review', commentType: null, target: { kind: 'review' } },
    { id: 'review-a', body: 'A review', commentType: null, target: { kind: 'review' } },
  ]

  assert.deepEqual(createCommentGroups(comments), [
    { kind: 'review', comments: [comments[2], comments[3]] },
    { kind: 'file', path: 'src/a-first.js', comments: [comments[0]] },
    { kind: 'file', path: 'README.md', comments: [comments[1]] },
  ])
})
