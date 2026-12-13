import assert from 'node:assert/strict'
import test from 'node:test'
import { FileTree, preloadFileTree } from '@pierre/trees'
import { orderedFilePaths } from '../actions/file-navigation-actions.js'
import { TreeMode } from '../app/workspace.js'
import { createFilesModeEntries, includeSelectedFile, selectVisibleFiles } from '../review/review-session.js'
import { fileTreePaths } from '../utils/file-tree-paths.js'
import { synchronizeFileTreeSelection } from './file-tree-selection.js'

test('file selection preserves expanded folders and reveals closed ancestors', (t) => {
  const paths = ['alpha/a.js', 'alpha/other.js', 'beta/b.js', 'gamma/c.js', 'delta/d.js']
  const model = new FileTree({ paths, initialExpansion: 'closed' })
  t.after(() => model.cleanUp())
  for (const directory of ['alpha/', 'beta/', 'gamma/']) model.getItem(directory).expand()

  for (const path of ['alpha/a.js', 'beta/b.js', 'alpha/other.js', 'alpha/a.js', 'delta/d.js']) {
    // Files mode supplies a new path set on each selection.
    synchronizeFileTreeSelection(model, new Set(paths), path)
    assert.deepEqual(model.getSelectedPaths(), [path])
    assert.equal(model.getFocusedPath(), path)
    for (const directory of ['alpha/', 'beta/', 'gamma/']) {
      assert.equal(model.getItem(directory).isExpanded(), true, directory)
    }
  }
  assert.equal(model.getItem('delta/').isExpanded(), true)
})

test('selected paths remain visible when the repository list is unavailable', (t) => {
  const entries = [{ path: 'alpha/a.js', status: 'modified' }]
  const model = new FileTree({ paths: entries.map((file) => file.path), initialExpansion: 'closed' })
  t.after(() => model.cleanUp())
  model.getItem('alpha/').expand()

  for (const path of ['beta/b.js', 'gamma/c.js', 'beta/b.js']) {
    const files = includeSelectedFile(entries, path)
    synchronizeFileTreeSelection(model, new Set(files.map((file) => file.path)), path)
    assert.deepEqual(model.getSelectedPaths(), [path])
    assert.equal(model.getFocusedPath(), path)
    assert.equal(model.getItem(path.slice(0, path.indexOf('/') + 1)).isExpanded(), true)
    assert.equal(model.getItem('alpha/').isExpanded(), true)
  }
})

test('clearing selection preserves expanded folders and does not add unknown files', (t) => {
  const model = new FileTree({ paths: ['alpha/a.js'], initialExpansion: 'open' })
  t.after(() => model.cleanUp())
  const paths = new Set(['alpha/a.js'])
  synchronizeFileTreeSelection(model, paths, 'alpha/a.js')
  synchronizeFileTreeSelection(model, paths, null)
  assert.deepEqual(model.getSelectedPaths(), [])
  assert.equal(model.getItem('alpha/').isExpanded(), true)
  synchronizeFileTreeSelection(model, paths, 'missing.js')
  assert.equal(model.getItem('missing.js'), null)
})

test('Files and Changes keep deleted rows selectable across file and directory conflicts', (t) => {
  const overview = {
    source: { kind: 'commit-range' },
    files: [
      { path: 'config', status: 'deleted' },
      { path: 'config/defaults.json', status: 'added' },
      { path: 'src/item/settings.txt', status: 'deleted' },
      { path: 'src/item', status: 'added' },
      { path: 'former/folder/deleted.txt', status: 'deleted' },
      { path: 'src/new.txt', status: 'renamed', previousPath: 'former/old.txt' },
    ],
  }
  const files = createFilesModeEntries(overview, [
    'config/defaults.json', 'src/item', 'src/new.txt', 'config (file)', 'unchanged.txt',
  ])

  for (const mode of [TreeMode.FILES, TreeMode.CHANGES]) {
    const entries = selectVisibleFiles(overview, files, mode)
    const rowsByPath = fileTreePaths(entries)
    const pathsByRow = new Map(Array.from(rowsByPath, ([path, row]) => [row, path]))
    const model = new FileTree({ paths: [...pathsByRow.keys()], initialExpansion: 'closed' })
    t.after(() => model.cleanUp())
    assert.equal(model.getItem('config/').isDirectory(), true)
    assert.equal(model.getItem('config/defaults.json').isDirectory(), false)
    assert.equal(model.getItem('src/item').isDirectory(), false)
    assert.equal(model.getItem('former/old.txt'), null)
    assert.equal(rowsByPath.get('src/new.txt'), 'src/new.txt')
    const configRow = mode === TreeMode.FILES ? 'config (file 2)' : 'config (file)'
    assert.equal(rowsByPath.get('config'), configRow)
    assert.equal(rowsByPath.get('src/item/settings.txt'), 'src/item › settings.txt')
    assert.deepEqual(new Set(orderedFilePaths(entries)), new Set(entries.map(({ path }) => path)))

    const { shadowHtml } = preloadFileTree({
      paths: [...pathsByRow.keys()],
      gitStatus: [{ path: configRow, status: 'deleted' }],
    })
    const configTag = shadowHtml.match(/<button\b[^>]*>/g)
      .find((tag) => tag.includes(`data-item-path="${configRow}"`))
    assert.ok(configTag?.includes('data-item-git-status="deleted"'))

    for (const path of ['config', 'src/item/settings.txt', 'former/folder/deleted.txt']) {
      const row = rowsByPath.get(path)
      synchronizeFileTreeSelection(model, pathsByRow, row)
      assert.equal(pathsByRow.get(model.getFocusedPath()), path)
      assert.equal(entries.find((entry) => entry.path === path).status, 'deleted')
    }
    assert.equal(model.getItem('former/folder/').isExpanded(), true)
    assert.equal(model.getItem('former/folder/deleted.txt').isSelected(), true)
  }
})
