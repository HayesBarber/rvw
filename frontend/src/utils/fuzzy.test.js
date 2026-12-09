import assert from 'node:assert/strict'
import test from 'node:test'
import { fuzzyFind, fuzzyScore } from './fuzzy.js'

test('filename matches rank above matches found only in directories', () => {
  assert.deepEqual(fuzzyFind([
    'app/other.js',
    'src/a-long-paper.js',
  ], 'app'), [
    'src/a-long-paper.js',
    'app/other.js',
  ])
})

test('filename ranking prefers exact, prefix, substring, then separated characters', () => {
  assert.deepEqual(fuzzyFind([
    'src/a-long-paper.js',
    'src/my-app.js',
    'src/apple.js',
    'src/app',
  ], 'app'), [
    'src/app',
    'src/apple.js',
    'src/my-app.js',
    'src/a-long-paper.js',
  ])
})

test('matching ignores case and spaces around the query while preserving path case', () => {
  const paths = ['src/OTHER.js', 'src/APP.js', 'docs/App']

  assert.deepEqual(fuzzyFind(paths, ' \tApP\n'), ['docs/App', 'src/APP.js'])
  assert.equal(fuzzyScore(' \tApP\n', 'src/APP.js'), fuzzyScore('app', 'src/app.js'))
})

test('empty and whitespace queries return all paths in path order', () => {
  const paths = ['z/file.js', 'README.md', 'a/file.js']

  for (const query of ['', ' \t\n']) {
    assert.equal(fuzzyScore(query, 'README.md'), 0)
    assert.deepEqual(fuzzyFind(paths, query), ['README.md', 'a/file.js', 'z/file.js'])
  }
})

test('unmatched paths are excluded and query characters must occur in order', () => {
  assert.equal(fuzzyScore('xyz', 'src/app.js'), null)
  assert.equal(fuzzyScore('ppa', 'src/app.js'), null)
  assert.deepEqual(fuzzyFind(['src/app.js', 'docs/readme.md'], 'xyz'), [])
  assert.deepEqual(fuzzyFind(['src/app.js', 'docs/readme.md'], 'app'), ['src/app.js'])
})

test('equal scores use path order regardless of input order', () => {
  const paths = ['z/app.js', 'a/app.js', 'm/app.js']

  assert.equal(fuzzyScore('app', paths[0]), fuzzyScore('app', paths[1]))
  assert.deepEqual(fuzzyFind(paths, 'app'), ['a/app.js', 'm/app.js', 'z/app.js'])
  assert.deepEqual(fuzzyFind([...paths].reverse(), 'app'), ['a/app.js', 'm/app.js', 'z/app.js'])
})

test('empty path lists return no results', () => {
  assert.deepEqual(fuzzyFind([], ''), [])
  assert.deepEqual(fuzzyFind([], 'app'), [])
})

test('filtering and sorting preserve the input path list', () => {
  const paths = Object.freeze(['z/app.js', 'other.js', 'a/app.js'])

  assert.deepEqual(fuzzyFind(paths, 'app'), ['a/app.js', 'z/app.js'])
  assert.deepEqual(paths, ['z/app.js', 'other.js', 'a/app.js'])
})
