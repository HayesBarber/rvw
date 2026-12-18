import { ApplicationAction } from './application-actions.js'

export function createFileSearchActionAdapter({ open, move }) {
  return {
    openFileSearch: open,
    [ApplicationAction.FILE_SEARCH_NEXT]: (count) => move(1, count),
    [ApplicationAction.FILE_SEARCH_PREVIOUS]: (count) => move(-1, count),
  }
}

export function handleFileSearchKey(event, { editing, composing, close, actions }) {
  if (event.nativeEvent.isComposing || composing || event.defaultPrevented) return
  if (event.key === 'Escape') {
    event.preventDefault()
    if (!event.repeat) close()
  } else if (event.key === 'Enter' && editing && !event.altKey && !event.ctrlKey && !event.metaKey) {
    event.preventDefault()
    const action = event.shiftKey ? ApplicationAction.FILE_SEARCH_PREVIOUS : ApplicationAction.FILE_SEARCH_NEXT
    actions[action]()
  }
}
