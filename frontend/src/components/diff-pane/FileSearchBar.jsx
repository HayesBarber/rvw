import { useLayoutEffect, useRef } from 'react'
import { ApplicationAction } from '../../actions/application-actions.js'
import { handleFileSearchKey } from '../../actions/file-search-actions.js'

export default function FileSearchBar({ focusRequest, search, update, actions, close }) {
  const inputRef = useRef(null)
  const composing = useRef(false)
  const { query, status, count, index, error } = search
  useLayoutEffect(() => {
    if (focusRequest) inputRef.current?.focus({ preventScroll: true })
  }, [focusRequest])

  let message = ''
  if (status === 'loading') message = 'Searching…'
  if (status === 'success') message = count ? `${index + 1} of ${count}` : 'No matches'
  if (status === 'error') message = error

  const next = actions[ApplicationAction.FILE_SEARCH_NEXT]
  const previous = actions[ApplicationAction.FILE_SEARCH_PREVIOUS]
  return (
    <div className="file-search-bar" role="search" aria-label="Find in File" data-vim-ignore
      onKeyDown={(event) => handleFileSearchKey(event, {
        editing: event.target === inputRef.current, composing: composing.current, close, actions,
      })}
    >
      <input ref={inputRef} aria-label="Find in File" type="text" value={query}
        placeholder="Find in File" autoComplete="off" spellCheck={false}
        onCompositionStart={() => { composing.current = true }}
        onCompositionEnd={(event) => {
          composing.current = false
          update(event.currentTarget.value)
        }}
        onChange={(event) => update(event.currentTarget.value, composing.current)}
      />
      <span className="file-search-status" role="status" title={message}>{message}</span>
      <button type="button" disabled={!count} onClick={() => previous()} aria-label="Previous match">↑</button>
      <button type="button" disabled={!count} onClick={() => next()} aria-label="Next match">↓</button>
      <button type="button" onClick={close} aria-label="Close Find in File">×</button>
    </div>
  )
}
