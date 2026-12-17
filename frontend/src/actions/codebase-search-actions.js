export function openCodebaseSearch(dispatchWorkspace) {
  dispatchWorkspace({ type: 'search_opened', mode: 'ignore-aware' })
  return true
}

export function openCodebaseSearchAll(dispatchWorkspace, worktreeReview) {
  if (!worktreeReview) return openCodebaseSearch(dispatchWorkspace)
  dispatchWorkspace({ type: 'search_opened', mode: 'all-files' })
  return true
}
