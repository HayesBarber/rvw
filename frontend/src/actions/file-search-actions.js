import { ApplicationAction } from './application-actions.js'

export function createFileSearchActionAdapter({ open, move }) {
  return {
    openFileSearch: open,
    [ApplicationAction.FILE_SEARCH_NEXT]: (count) => move(1, count),
    [ApplicationAction.FILE_SEARCH_PREVIOUS]: (count) => move(-1, count),
  }
}
