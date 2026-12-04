import assert from 'node:assert/strict'
import test, { after, before } from 'node:test'
import { createElement } from 'react'
import { renderToStaticMarkup } from 'react-dom/server'
import { createServer } from 'vite'

let server
let FileTreeHeader
let FileHistoryButtons
let TreeModeToggle
let FindFileButton
before(async () => {
  server = await createServer({ configFile: false, server: { middlewareMode: true, hmr: false, watch: null } })
  FileTreeHeader = (await server.ssrLoadModule('/src/components/file-tree-header/FileTreeHeader.jsx')).default
  FileHistoryButtons = (await server.ssrLoadModule('/src/components/file-tree-header/FileHistoryButtons.jsx')).default
  TreeModeToggle = (await server.ssrLoadModule('/src/components/file-tree-header/TreeModeToggle.jsx')).default
  FindFileButton = (await server.ssrLoadModule('/src/components/file-tree-header/FindFileButton.jsx')).default
})
after(async () => { await server?.close() })

const noop = () => {}

function renderHeader(overrides = {}) {
  return renderToStaticMarkup(createElement(FileTreeHeader, {
    canNavigateBack: false,
    canNavigateForward: false,
    treeMode: 'changes',
    onNavigateBack: noop,
    onNavigateForward: noop,
    onChangeTreeMode: noop,
    onOpenFileFinder: noop,
    ...overrides,
  }))
}

test('renders the pane header with navigation, mode, and find controls', () => {
  const html = renderHeader()
  assert.match(html, /^<header class="pane-header"><div class="tree-history-actions">/)
  assert.match(html, /<\/div><div class="tree-navigation-actions">/)
  assert.match(html, /title="Back" aria-label="Back"/)
  assert.match(html, /title="Forward" aria-label="Forward"/)
  assert.match(html, /<div class="tree-mode-toggle" role="group" aria-label="File tree mode">/)
  assert.ok(html.includes('aria-keyshortcuts="Meta+P Control+P"'))
  assert.match(html, /title="Find file" aria-label="Find file"/)
})

test('history buttons reflect whether navigation is available', () => {
  assert.match(renderHeader(), /title="Back" aria-label="Back" disabled=""/)
  assert.match(renderHeader(), /title="Forward" aria-label="Forward" disabled=""/)

  const enabled = renderHeader({ canNavigateBack: true, canNavigateForward: true })
  assert.doesNotMatch(enabled, /disabled=""/)
})

test('history and find controls invoke their callbacks', () => {
  const calls = []
  const history = FileHistoryButtons({
    canNavigateBack: true,
    canNavigateForward: true,
    onNavigateBack: () => calls.push('back'),
    onNavigateForward: () => calls.push('forward'),
  })
  const [back, forward] = history.props.children
  back.props.onClick()
  forward.props.onClick()

  FindFileButton({ onClick: () => calls.push('find') }).props.onClick()

  assert.deepEqual(calls, ['back', 'forward', 'find'])
})

test('the mode toggle marks the active mode and reports changes', () => {
  const cases = [
    ['changes', 'Changes'],
    ['files', 'Files'],
  ]
  for (const [mode, label] of cases) {
    const html = renderToStaticMarkup(createElement(TreeModeToggle, { mode, onChange: noop }))
    assert.match(html, new RegExp(`<button type="button" aria-pressed="true">${label}</button>`))
    assert.equal(html.match(/aria-pressed="true"/g).length, 1)
  }

  const changes = []
  const toggle = TreeModeToggle({ mode: 'changes', onChange: (mode) => changes.push(mode) })
  const [changesButton, filesButton] = toggle.props.children
  changesButton.props.onClick()
  filesButton.props.onClick()

  assert.deepEqual(changes, ['changes', 'files'])
})
