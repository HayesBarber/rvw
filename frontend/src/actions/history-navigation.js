import { ApplicationAction } from './application-actions.js'

export function historyActionForButton(button) {
  if (button === 3) return ApplicationAction.FILE_HISTORY_BACK
  if (button === 4) return ApplicationAction.FILE_HISTORY_FORWARD
  return null
}

export function attachHistoryNavigationCapture({ target, dispatch }) {
  const onMouseUp = (event) => {
    const action = historyActionForButton(event.button)
    if (!action) return
    event.preventDefault()
    event.stopPropagation()
    dispatch(action)
  }

  target.addEventListener('mouseup', onMouseUp, { capture: true })
  return () => target.removeEventListener('mouseup', onMouseUp, { capture: true })
}
