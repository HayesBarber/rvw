import assert from 'node:assert/strict'
import test from 'node:test'
import {
  ActionGroup,
  ActionScope,
  APPLICATION_DISPATCH_COMMAND,
  ApplicationAction,
  DEFAULT_LEADER_KEY,
  LEADER_KEY,
  applicationActionCatalog,
  compileApplicationKeymap,
  defaultApplicationBindings,
  defaultNormalKeymap,
} from './application-actions.js'
import { VimController, VimMode } from '../vim/machine.js'

test('the action catalog is frozen, enumerable, and documented', () => {
  const actionIds = Object.values(ApplicationAction)

  assert.deepEqual(Object.keys(applicationActionCatalog), actionIds)
  assert(Object.isFrozen(ApplicationAction))
  assert(Object.isFrozen(applicationActionCatalog))

  for (const action of actionIds) {
    const definition = applicationActionCatalog[action]
    assert(Object.isFrozen(definition))
    assert.equal(definition.id, action)
    assert(!Object.hasOwn(definition, 'scope') || Object.values(ActionScope).includes(definition.scope))
    assert(Object.values(ActionGroup).includes(definition.group))
    assert.match(definition.description, /\S/)
  }
})

test('every default binding references a known action and compiles for its mode', () => {
  assert.deepEqual(
    Object.keys(defaultNormalKeymap),
    Object.values(ApplicationAction),
  )
  assert(Object.isFrozen(defaultNormalKeymap))
  assert(Object.isFrozen(defaultApplicationBindings))

  for (const binding of defaultApplicationBindings) {
    assert([VimMode.NORMAL, VimMode.VISUAL].includes(binding.mode))
    assert.equal(binding.command, APPLICATION_DISPATCH_COMMAND)
    assert(binding.args.actions.length > 0)
    for (const action of binding.args.actions) {
      assert(Object.hasOwn(applicationActionCatalog, action))
    }
    assert(Object.isFrozen(binding))
    assert(Object.isFrozen(binding.keys))
    assert(Object.isFrozen(binding.args))
    assert(Object.isFrozen(binding.args.actions))
  }

  assert.doesNotThrow(() => new VimController({
    bindings: defaultApplicationBindings,
  }))
})

test('the default keymap includes navigation, pane, mode, and global bindings', () => {
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.CLOSE_APPLICATION], [['q']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.RELOAD_REVIEW], [['<leader>', 'r']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.OPEN_REVIEW_SOURCE_PICKER], [['<leader>', 'i']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.OPEN_KEYMAP_REFERENCE], [['?']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.OVERLAY_SUBMIT], [['<S-Enter>']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.CURSOR_UP], [['k'], ['<Up>']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.CURSOR_DOWN], [['j'], ['<Down>']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.CURSOR_PAGE_UP], [['<C-u>']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.CURSOR_PAGE_DOWN], [['<C-d>']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.CURSOR_FIRST], [['g', 'g']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.CURSOR_LAST], [['G']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.DIFF_SWITCH_SIDE], [['<leader>', 's']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.CURSOR_CENTER], [['z', 'z']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.ITEM_ACTIVATE], [['<Enter>']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.TREE_COLLAPSE_OR_PARENT], [['h'], ['<Left>']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.TREE_EXPAND], [['l'], ['<Right>']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.TREE_SIZE_INCREASE], [['>']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.TREE_SIZE_DECREASE], [['<']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.FOCUS_FILE_TREE], [['<leader>', 'o']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.FOCUS_DIFF_PANE], [['<leader>', 'o']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.SHOW_CHANGES], [['c']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.SHOW_FILES], [['f']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.ITEM_NEXT], [[']', 'b']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.ITEM_PREVIOUS], [['[', 'b']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.OPEN_FILE_FINDER], [['<C-p>'], ['<D-p>'], ['<leader>', 'f']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.OPEN_FILE_FINDER_ALL], [['<leader>', 'F']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.OPEN_FILE_SEARCH], [['/'], ['<D-f>']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.FILE_SEARCH_NEXT], [['n']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.FILE_SEARCH_PREVIOUS], [['N']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.DIFF_EXPAND_TOGGLE], [['<leader>', 'e']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.DIFF_RELATIVE_LINE_NUMBERS_TOGGLE], [['<leader>', 'n']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.DIFF_WRAP_TOGGLE], [['<leader>', 'w']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.TOGGLE_FILE_VIEWED], [['r']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.COPY_FILE_PATH_RELATIVE], [['<leader>', 'y']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.COPY_FILE_PATH_ABSOLUTE], [['<leader>', 'Y']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.OPEN_COMMENTS], [['<leader>', 'c']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.ADD_REVIEW_COMMENT], [['c']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.COPY_COMMENTS], [['y']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.ADD_COMMENT], [['c']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.ADD_FILE_COMMENT], [['C']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.EDIT_COMMENT], [['e']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.DELETE_COMMENT], [['d', 'd']])
  assert.deepEqual(defaultNormalKeymap[ApplicationAction.CLEAR_COMMENTS], [['d', 'a']])
})

test('contextual bindings are inferred from action scopes', () => {
  const commentBinding = defaultApplicationBindings.find((binding) => (
    binding.keys.length === 1 && binding.keys[0] === 'c'
  ))
  assert.deepEqual(commentBinding, {
    mode: VimMode.NORMAL,
    keys: ['c'],
    command: APPLICATION_DISPATCH_COMMAND,
    args: {
      actions: [ApplicationAction.SHOW_CHANGES, ApplicationAction.ADD_REVIEW_COMMENT, ApplicationAction.ADD_COMMENT],
    },
  })
  const locationBinding = defaultApplicationBindings.find((binding) => (
    binding.mode === VimMode.NORMAL && binding.keys[0] === '<Enter>'
  ))
  assert.deepEqual(locationBinding.args.actions, [
    ApplicationAction.ITEM_ACTIVATE,
  ])
  assert.equal(Object.hasOwn(applicationActionCatalog[ApplicationAction.ITEM_ACTIVATE], 'scope'), false)
  assert.equal(
    applicationActionCatalog[ApplicationAction.SHOW_CHANGES].scope,
    ActionScope.FILE_TREE,
  )
  assert.equal(
    applicationActionCatalog[ApplicationAction.ADD_COMMENT].scope,
    ActionScope.DIFF_PANE,
  )
  assert.equal(
    applicationActionCatalog[ApplicationAction.FOCUS_FILE_TREE].scope,
    ActionScope.DIFF_PANE,
  )
  assert.equal(
    applicationActionCatalog[ApplicationAction.FOCUS_DIFF_PANE].scope,
    ActionScope.FILE_TREE,
  )
  assert.equal(
    applicationActionCatalog[ApplicationAction.DIFF_EXPAND_TOGGLE].scope,
    ActionScope.DIFF_PANE,
  )
  assert.equal(
    applicationActionCatalog[ApplicationAction.DIFF_WRAP_TOGGLE].scope,
    ActionScope.DIFF_PANE,
  )
  assert.equal(
    applicationActionCatalog[ApplicationAction.DIFF_RELATIVE_LINE_NUMBERS_TOGGLE].scope,
    ActionScope.DIFF_PANE,
  )
})

test('user-configured duplicate keys compile for disjoint surface scopes', () => {
  assert.deepEqual(compileApplicationKeymap({
    [ApplicationAction.TREE_COLLAPSE_OR_PARENT]: [['x']],
    [ApplicationAction.ADD_FILE_COMMENT]: [['x']],
    [ApplicationAction.ADD_REVIEW_COMMENT]: [['x']],
  }).filter((binding) => binding.mode === VimMode.NORMAL), [{
    mode: VimMode.NORMAL,
    keys: ['x'],
    command: APPLICATION_DISPATCH_COMMAND,
    args: {
      actions: [
        ApplicationAction.TREE_COLLAPSE_OR_PARENT,
        ApplicationAction.ADD_FILE_COMMENT,
        ApplicationAction.ADD_REVIEW_COMMENT,
      ],
    },
  }])
})

test('leader placeholders compile to a concrete key without mutating the keymap', () => {
  const keymap = {
    [ApplicationAction.COPY_COMMENTS]: [[LEADER_KEY, 'y']],
  }

  assert.equal(DEFAULT_LEADER_KEY, '<Space>')
  assert.deepEqual(compileApplicationKeymap(keymap).filter((binding) => binding.mode === VimMode.NORMAL), [{
    mode: VimMode.NORMAL,
    keys: ['<Space>', 'y'],
    command: APPLICATION_DISPATCH_COMMAND,
    args: { actions: [ApplicationAction.COPY_COMMENTS] },
  }])
  assert.deepEqual(compileApplicationKeymap(keymap, { leader: '\\' }).filter((binding) => binding.mode === VimMode.NORMAL), [{
    mode: VimMode.NORMAL,
    keys: ['\\', 'y'],
    command: APPLICATION_DISPATCH_COMMAND,
    args: { actions: [ApplicationAction.COPY_COMMENTS] },
  }])
  assert.deepEqual(keymap, {
    [ApplicationAction.COPY_COMMENTS]: [[LEADER_KEY, 'y']],
  })
})

test('compiled bindings preserve counts and multi-key sequences', () => {
  const controller = new VimController({ bindings: defaultApplicationBindings })

  assert.equal(controller.dispatch({ type: 'key', key: '2' }).command, null)
  assert.equal(controller.dispatch({ type: 'key', key: '0' }).command, null)
  assert.deepEqual(controller.dispatch({ type: 'key', key: 'j' }).command, {
    type: 'command',
    command: APPLICATION_DISPATCH_COMMAND,
    args: { actions: [ApplicationAction.CURSOR_DOWN] },
    count: 20,
    keys: ['j'],
    mode: VimMode.NORMAL,
  })

  assert.equal(controller.dispatch({ type: 'key', key: 'g' }).command, null)
  assert.deepEqual(controller.dispatch({ type: 'key', key: 'g' }).command, {
    type: 'command',
    command: APPLICATION_DISPATCH_COMMAND,
    args: { actions: [ApplicationAction.CURSOR_FIRST] },
    count: 1,
    keys: ['g', 'g'],
    mode: VimMode.NORMAL,
  })

  assert.equal(controller.dispatch({ type: 'key', key: '3' }).command, null)
  assert.equal(controller.dispatch({ type: 'key', key: ']' }).command, null)
  assert.deepEqual(controller.dispatch({ type: 'key', key: 'b' }).command, {
    type: 'command',
    command: APPLICATION_DISPATCH_COMMAND,
    args: { actions: [ApplicationAction.ITEM_NEXT] },
    count: 3,
    keys: [']', 'b'],
    mode: VimMode.NORMAL,
  })
})

test('unknown actions produce a deterministic error', () => {
  assert.throws(
    () => compileApplicationKeymap({ 'unknown.action': [['x']] }),
    { name: 'TypeError', message: 'Unknown application action: unknown.action' },
  )
})

test('duplicate bindings produce a deterministic error', () => {
  assert.throws(
    () => compileApplicationKeymap({
      [ApplicationAction.CURSOR_UP]: [['x']],
      [ApplicationAction.CURSOR_DOWN]: [['x']],
    }),
    { name: 'TypeError', message: 'Duplicate Vim binding for normal: x' },
  )
})

test('overlay submission bindings conflict with comments and shared actions', () => {
  assert.equal(applicationActionCatalog[ApplicationAction.OVERLAY_SUBMIT].scope, ActionScope.OVERLAY)
  assert.equal(applicationActionCatalog[ApplicationAction.ADD_REVIEW_COMMENT].scope, ActionScope.OVERLAY)
  for (const action of [ApplicationAction.ADD_REVIEW_COMMENT, ApplicationAction.ITEM_ACTIVATE, ApplicationAction.CURSOR_DOWN]) {
    assert.throws(() => compileApplicationKeymap({
      [ApplicationAction.OVERLAY_SUBMIT]: [['x']],
      [action]: [['x']],
    }), /Duplicate Vim binding/)
  }
})

test('bindings without a scope conflict with each binding surface', () => {
  for (const unrestricted of [ApplicationAction.CLOSE_APPLICATION, ApplicationAction.CURSOR_UP, ApplicationAction.ITEM_ACTIVATE]) {
    assert.equal(Object.hasOwn(applicationActionCatalog[unrestricted], 'scope'), false)
    for (const contextual of [ApplicationAction.SHOW_CHANGES, ApplicationAction.ADD_COMMENT, ApplicationAction.ADD_REVIEW_COMMENT, ApplicationAction.OVERLAY_SUBMIT]) {
      assert.throws(
        () => compileApplicationKeymap({
          [unrestricted]: [['x']],
          [contextual]: [['x']],
        }),
        { name: 'TypeError', message: 'Duplicate Vim binding for normal: x' },
      )
    }
  }
})

test('ambiguous binding prefixes produce a deterministic error', () => {
  assert.throws(
    () => compileApplicationKeymap({
      [ApplicationAction.CURSOR_UP]: [['g']],
      [ApplicationAction.CURSOR_DOWN]: [['g', 'g']],
    }),
    { name: 'TypeError', message: 'Ambiguous Vim binding prefix in normal' },
  )
})

test('history bindings dispatch configurable semantic actions', () => {
  for (const [action, key] of [
    [ApplicationAction.FILE_HISTORY_BACK, '<C-o>'],
    [ApplicationAction.FILE_HISTORY_FORWARD, '<C-i>'],
  ]) {
    assert.deepEqual(defaultNormalKeymap[action], [[key]])
    assert.equal(Object.hasOwn(applicationActionCatalog[action], 'scope'), false)
    const bindings = compileApplicationKeymap({ ...defaultNormalKeymap, [action]: [['<M-Left>']] })
    assert(bindings.some((binding) => binding.keys[0] === '<M-Left>' && binding.args.actions.includes(action)))
  }
})
