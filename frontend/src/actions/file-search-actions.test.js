import assert from 'node:assert/strict'
import test from 'node:test'
import { ApplicationAction } from './application-actions.js'
import { createApplicationDispatcher } from './application-dispatch.js'
import { createFileSearchActionAdapter, handleFileSearchKey } from './file-search-actions.js'

test('file search opens from either pane and navigates only in the diff pane', () => {
  const calls = []
  let surface = 'file_tree'
  let overlay = null
  const adapter = createFileSearchActionAdapter({
    open: () => { calls.push('open'); return true },
    move: (direction, count) => { calls.push([direction, count]); return true },
  })
  const dispatch = createApplicationDispatcher({
    getActiveSurface: () => surface,
    getSurfaceActions: (name) => name === 'diff_pane' ? adapter : null,
    getOverlayActions: () => overlay,
    globalActions: { [ApplicationAction.OPEN_FILE_SEARCH]: adapter.openFileSearch },
  })
  assert.equal(dispatch(ApplicationAction.OPEN_FILE_SEARCH), true)
  assert.equal(dispatch(ApplicationAction.FILE_SEARCH_NEXT), false)
  surface = 'diff_pane'
  assert.equal(dispatch(ApplicationAction.OPEN_FILE_SEARCH), true)
  assert.equal(dispatch(ApplicationAction.FILE_SEARCH_NEXT, 3), true)
  assert.equal(dispatch(ApplicationAction.FILE_SEARCH_PREVIOUS), true)
  overlay = {}
  assert.equal(dispatch(ApplicationAction.OPEN_FILE_SEARCH), false)
  assert.equal(dispatch(ApplicationAction.FILE_SEARCH_NEXT), false)
  assert.deepEqual(calls, ['open', 'open', [1, 3], [-1, 1]])
})

test('input keys navigate or restore review focus only outside composition', () => {
  const calls = []
  const actions = createFileSearchActionAdapter({ move: (direction) => calls.push(direction) })
  const handlers = { editing: true, close: () => calls.push('focus diff'), actions }
  for (const keys of [
    { key: 'Enter' }, { key: 'Enter', shiftKey: true }, { key: 'Escape' },
    { key: 'Escape', repeat: true }, { key: 'Escape', nativeEvent: { isComposing: true } }, { key: 'n' },
  ]) {
    handleFileSearchKey({ nativeEvent: {}, preventDefault() {}, ...keys }, handlers)
  }
  assert.deepEqual(calls, [1, -1, 'focus diff'])
})
