import assert from 'node:assert/strict'
import test from 'node:test'

import { initialWorkspaceState, TreeMode, workspaceReducer } from '../app/workspace.js'
import { selectActivePath } from '../app/file-selection.js'
import { fuzzyFind } from '../utils/fuzzy.js'
import { createReviewFileCache } from './file-cache.js'
import {
  createFilesModeEntries,
  includeSelectedFile,
  selectDefaultReviewPath,
  selectEmptyReviewTreeMode,
  selectVisibleFiles,
} from './review-session.js'

const changedFile = {
  path: 'src/changed.js',
  previousPath: null,
  status: 'modified',
  additions: 3,
  deletions: 1,
}
const overview = {
  files: [changedFile],
}

test('files mode merges changed and repository files without losing metadata', () => {
  const entries = createFilesModeEntries(overview, [
    'src/unchanged.js',
    changedFile.path,
  ])

  assert.deepEqual(entries, [
    changedFile,
    {
      path: 'src/unchanged.js',
      previousPath: null,
      status: 'unchanged',
      additions: null,
      deletions: null,
    },
  ])
  assert.equal(entries[0], changedFile)
})

test('commit-based finders include deletions and match renames by their new path', async () => {
  const deletion = { path: 'former/deleted.txt', status: 'deleted' }
  const rename = { path: 'current/renamed.txt', previousPath: 'old/original.txt', status: 'renamed' }
  const diff = { path: deletion.path, status: 'deleted', content: { kind: 'diff', newFile: null } }
  const cache = createReviewFileCache({
    fetchFile: () => assert.fail('A deletion must use the diff request'),
    fetchDiff: async (id, path) => {
      assert.equal(id, 'comparison')
      assert.equal(path, deletion.path)
      return diff
    },
    parseDiff: () => 'parsed deletion',
  })

  for (const kind of ['commit-range', 'pull-request']) {
    const overview = { id: 'comparison', source: { kind }, files: [deletion, rename] }
    const loading = createFilesModeEntries(overview, [], false)
    const ready = createFilesModeEntries(overview, ['current/renamed.txt', 'target-only.txt'])
    assert.deepEqual(loading.map(({ path }) => path), [rename.path, deletion.path])
    assert.deepEqual(ready.map(({ path }) => path), [rename.path, deletion.path, 'target-only.txt'])
    assert.deepEqual(fuzzyFind(ready.map(({ path }) => path), 'original'), [])
    assert.deepEqual(fuzzyFind(ready.map(({ path }) => path), 'current/renamed.txt'), [rename.path])

    const [path] = fuzzyFind(ready.map(({ path }) => path), 'former/deleted.txt')
    const changed = overview.files.some((file) => file.path === path)
    const state = workspaceReducer(initialWorkspaceState, { type: 'finder_file_opened', path, changed })
    assert.equal(state.selectedPath, deletion.path)
    assert.equal((await cache.load({ diffId: overview.id, path: state.selectedPath, changed })).parsedDiff, 'parsed deletion')
  }

  const reloaded = createFilesModeEntries({ source: { kind: 'commit-range' }, files: [] }, ['replacement.txt'])
  assert.deepEqual(reloaded.map(({ path }) => path), ['replacement.txt'])
})

test('tree mode authoritatively selects changed or repository-wide entries', () => {
  const filesModeEntries = createFilesModeEntries(overview, ['README.md'])

  assert.equal(
    selectVisibleFiles(overview, filesModeEntries, TreeMode.CHANGES),
    overview.files,
  )
  assert.equal(
    selectVisibleFiles(overview, filesModeEntries, TreeMode.FILES),
    filesModeEntries,
  )
})

test('explicit selections stay visible before the repository list loads', () => {
  const entries = [changedFile]

  assert.deepEqual(includeSelectedFile(entries, 'src/picked.js'), [
    changedFile,
    {
      path: 'src/picked.js',
      previousPath: null,
      status: 'unchanged',
      additions: null,
      deletions: null,
    },
  ])
  assert.equal(includeSelectedFile(entries, changedFile.path), entries)
  assert.equal(includeSelectedFile(entries, null), entries)
  assert.equal(includeSelectedFile(entries, ''), entries)
  assert.equal(includeSelectedFile([], 'src/picked.js')?.[0]?.path, 'src/picked.js')
})

test('empty reviews return FILES mode', () => {
  for (const mode of [TreeMode.CHANGES, TreeMode.FILES]) {
    assert.equal(
      selectEmptyReviewTreeMode({ files: [] }, mode),
      TreeMode.FILES,
    )
  }
})

test('reviews with changes never alter the tree mode', () => {
  assert.equal(
    selectEmptyReviewTreeMode(overview, TreeMode.CHANGES),
    TreeMode.CHANGES,
  )
  assert.equal(
    selectEmptyReviewTreeMode(overview, TreeMode.FILES),
    TreeMode.FILES,
  )
})

test('missing reviews leave the tree mode untouched', () => {
  for (const missing of [null, undefined]) {
    assert.equal(
      selectEmptyReviewTreeMode(missing, TreeMode.CHANGES),
      TreeMode.CHANGES,
    )
    assert.equal(
      selectEmptyReviewTreeMode(missing, TreeMode.FILES),
      TreeMode.FILES,
    )
  }
})

test('active paths retain valid selection and fall back deterministically', () => {
  const visibleFiles = [{ path: 'a.js' }, { path: 'b.js' }]

  assert.equal(selectActivePath(visibleFiles, 'b.js', 'a.js'), 'b.js')
  assert.equal(selectActivePath(visibleFiles, 'missing.js', 'a.js'), 'a.js')
  assert.equal(selectActivePath(visibleFiles, 'missing.js', 'missing-too.js'), 'a.js')
  assert.equal(selectActivePath([], 'a.js', 'a.js'), null)
})


test('history selections remain active while a missing file reports its error', () => {
  const files = [{ path: 'A' }, { path: 'C' }]
  assert.equal(selectActivePath(files, 'B', 'A', true), 'B')
  assert.equal(selectActivePath(files, null, 'A', true), 'A')
})

test('empty reviews prefer the first sorted root file without changing file order', () => {
  const entries = createFilesModeEntries({ files: [] }, [
    'z.txt', 'assets/a.txt', 'README.md', 'build.zig',
  ])
  const paths = entries.map((file) => file.path)
  assert.equal(paths[0], 'assets/a.txt')
  assert.equal(selectActivePath(entries, null, null, false, true), 'build.zig')
  assert.deepEqual(entries.map((file) => file.path), paths)
  assert.equal(selectActivePath(entries, null, null), 'assets/a.txt')
})

test('empty reviews keep hidden and ignored root files eligible', () => {
  for (const rootPath of ['.hidden', 'ignored.cache']) {
    const entries = createFilesModeEntries({ files: [] }, ['a/nested.txt', rootPath])
    assert.equal(selectActivePath(entries, null, null, false, true), rootPath)
  }
})

test('empty reviews fall back to the first nested file or no file', () => {
  const entries = createFilesModeEntries({ files: [] }, ['z/file.txt', 'a/file.txt'])
  assert.equal(selectActivePath(entries, null, null, false, true), 'a/file.txt')
  assert.equal(selectActivePath([], null, null, false, true), null)
})

test('root preference preserves selected, default, and history paths', () => {
  const entries = createFilesModeEntries({ files: [] }, ['a/file.txt', 'root.txt'])
  assert.equal(selectActivePath(entries, 'a/file.txt', null, false, true), 'a/file.txt')
  assert.equal(selectActivePath(entries, null, 'a/file.txt', false, true), 'a/file.txt')
  assert.equal(selectActivePath(entries, 'missing.txt', null, true, true), 'missing.txt')
  assert.equal(selectActivePath(entries, 'missing.txt', null, false, true), 'root.txt')
})

const selectionScenarios = [
  { paths: ['README.md', 'src/app.js'], expected: 'src/app.js' },
  { paths: ['README.md', 'src/app.js', 'src/lib/z.js', 'src/lib/deep/a.js'], expected: 'src/lib/deep/a.js' },
  { paths: ['Z.txt', 'a.txt'], expected: 'a.txt' },
  { paths: [], expected: null },
]

test('Changes startup selects the first tree file and records it in history', () => {
  for (const { paths, expected } of selectionScenarios) {
    const review = { files: paths.map((path) => ({ path })) }
    const defaultPath = selectDefaultReviewPath(review, TreeMode.CHANGES)
    const loaded = workspaceReducer(initialWorkspaceState, { type: 'review_loaded', defaultPath })
    assert.equal(loaded.selectedPath, expected)
    assert.deepEqual(loaded.fileHistory, expected ? [expected] : [])
    assert.equal(selectActivePath(review.files, null, defaultPath), expected)
  }
  assert.equal(selectDefaultReviewPath(null, TreeMode.CHANGES), null)
})

test('Changes fallback uses tree order when the selected file leaves the change set', () => {
  for (const { paths, expected } of selectionScenarios) {
    const review = { files: paths.map((path) => ({ path })) }
    const defaultPath = selectDefaultReviewPath(review, TreeMode.CHANGES)
    assert.equal(selectActivePath(review.files, 'removed.txt', defaultPath), expected)
    for (const path of paths) {
      assert.equal(selectActivePath(review.files, path, defaultPath), path)
    }
  }
})

test('switching to Changes preserves changed selections and uses tree order for other selections', () => {
  for (const { paths, expected } of selectionScenarios) {
    const review = { files: paths.map((path) => ({ path })) }
    const action = {
      type: 'tree_mode_changed', mode: TreeMode.CHANGES,
      visiblePaths: paths, defaultPath: selectDefaultReviewPath(review, TreeMode.CHANGES),
    }
    const filesState = { ...initialWorkspaceState, treeMode: TreeMode.FILES }
    const fallback = workspaceReducer({ ...filesState, selectedPath: 'unchanged.txt' }, action)
    assert.equal(fallback.selectedPath, expected)
    for (const path of paths) {
      const selected = { ...filesState, selectedPath: path }
      assert.equal(workspaceReducer(selected, action).selectedPath, path)
    }
  }
})

test('Files defaults retain backend path order and prefer changed files over repository files', () => {
  const review = { files: [{ path: 'README.md' }, { path: 'src/app.js' }] }
  const entries = createFilesModeEntries(review, ['a/unchanged.js', 'README.md', 'src/app.js'])
  const defaultPath = selectDefaultReviewPath(review, TreeMode.FILES)
  assert.equal(defaultPath, 'README.md')
  assert.equal(selectActivePath(entries, null, defaultPath), 'README.md')
  assert.equal(selectActivePath(entries, 'src/app.js', defaultPath), 'src/app.js')
  const switched = workspaceReducer(initialWorkspaceState, {
    type: 'tree_mode_changed', mode: TreeMode.FILES,
    visiblePaths: entries.map((file) => file.path), defaultPath,
  })
  assert.equal(switched.selectedPath, 'README.md')
  assert.equal(selectDefaultReviewPath({ files: [] }, TreeMode.FILES), null)
})
