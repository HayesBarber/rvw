import assert from 'node:assert/strict'
import test from 'node:test'
import { ApplicationAction, applicationActionCatalog } from './application-actions.js'
import { createApplicationDispatcher } from './application-dispatch.js'
import { openCodebaseSearch, openCodebaseSearchAll } from './codebase-search-actions.js'
import { resolveConfiguration } from '../app/configuration.js'
import { VimController } from '../vim/machine.js'

const search = ApplicationAction.OPEN_CODEBASE_SEARCH
const searchAll = ApplicationAction.OPEN_CODEBASE_SEARCH_ALL

test('both codebase search modes omit scope and have distinct default bindings', () => {
  assert.equal(search, 'codebase_search.open')
  assert.equal(searchAll, 'codebase_search.open.all')
  const result = resolveConfiguration({ configuration: {} })
  assert.equal(result.diagnostic, null)
  for (const [action, key] of [[search, '/'], [searchAll, '?']]) {
    assert.equal(Object.hasOwn(applicationActionCatalog[action], 'scope'), false)
    assert.deepEqual(result.keymap[action], [['<leader>', key]])
    const controller = new VimController({ bindings: result.bindings })
    assert.equal(controller.dispatch({ type: 'key', key: '<Space>' }).command, null)
    assert.deepEqual(controller.dispatch({ type: 'key', key }).command.args.actions, [action])
  }
})

test('configured keys dispatch each mode to its separate handler on either surface', (t) => {
  const result = resolveConfiguration({ configuration: {
    keybindings: { leader: ',', normal: {
      [search]: [['<leader>', 'g']],
      [searchAll]: [['<leader>', 'G']],
    } },
  } })
  assert.equal(result.diagnostic, null)
  const transitions = []
  const dispatchWorkspace = (action) => transitions.push(action)
  const ignoreAware = t.mock.fn(() => openCodebaseSearch(dispatchWorkspace))
  const allFiles = t.mock.fn(() => openCodebaseSearchAll(dispatchWorkspace, true))
  for (const surface of ['file_tree', 'diff_pane']) {
    const dispatch = createApplicationDispatcher({
      getActiveSurface: () => surface,
      getSurfaceActions: () => ({}),
      globalActions: { [search]: ignoreAware, [searchAll]: allFiles },
    })
    const controller = new VimController({ bindings: result.bindings })
    for (const [key, action] of [['g', search], ['G', searchAll]]) {
      assert.equal(controller.dispatch({ type: 'key', key: ',' }).command, null)
      const { command } = controller.dispatch({ type: 'key', key })
      assert.deepEqual(command.args.actions, [action])
      const before = [ignoreAware.mock.callCount(), allFiles.mock.callCount()]
      assert.equal(dispatch(command.args.actions, command.count), true)
      assert.deepEqual(transitions.at(-1), {
        type: 'search_opened', mode: action === search ? 'ignore-aware' : 'all-files',
      })
      assert.equal(ignoreAware.mock.callCount(), before[0] + (action === search ? 1 : 0))
      assert.equal(allFiles.mock.callCount(), before[1] + (action === searchAll ? 1 : 0))
    }
  }
})

test('both commit review actions open the default search overlay', () => {
  const transitions = []
  const dispatchWorkspace = (action) => transitions.push(action)
  openCodebaseSearch(dispatchWorkspace)
  openCodebaseSearchAll(dispatchWorkspace, false)
  assert.deepEqual(transitions, [
    { type: 'search_opened', mode: 'ignore-aware' },
    { type: 'search_opened', mode: 'ignore-aware' },
  ])
})

test('each search binding can be disabled without disabling the other mode', () => {
  for (const [disabled, enabled] of [[search, searchAll], [searchAll, search]]) {
    const result = resolveConfiguration({ configuration: { keybindings: { normal: {
      [disabled]: [], [enabled]: [['<leader>', 'g']],
    } } } })
    assert.equal(result.diagnostic, null)
    const normal = result.bindings.filter(({ mode }) => mode === 'normal')
    assert(!normal.some(({ args }) => args.actions.includes(disabled)))
    assert(normal.some(({ args }) => args.actions.includes(enabled)))
  }
})

test('overlays block both codebase search handlers', () => {
  const dispatch = createApplicationDispatcher({
    getActiveSurface: () => 'file_tree',
    getSurfaceActions: () => null,
    getOverlayActions: () => ({}),
    globalActions: {
      [search]: () => assert.fail('Ignore-aware search reached the workspace'),
      [searchAll]: () => assert.fail('All-files search reached the workspace'),
    },
  })
  assert.equal(dispatch(search), false)
  assert.equal(dispatch(searchAll), false)
})
