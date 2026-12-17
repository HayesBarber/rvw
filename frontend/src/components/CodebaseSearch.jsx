import { useEffect, useMemo, useRef, useState, useSyncExternalStore } from 'react'
import { ApplicationAction } from '../actions/application-actions.js'
import { createFileFinderActionAdapter } from '../actions/file-finder-actions.js'
import { OverlayKind } from '../actions/overlay-actions.js'
import { searchText } from '../review/api.js'
import { createTextSearchRequest } from '../review/text-search-request.js'
import SearchMatch from './SearchMatch.js'
import Overlay from './Overlay.jsx'

export default function CodebaseSearch({ initialMode, worktreeReview, onOpen, onClose, registerActionAdapter }) {
  const [request] = useState(() => createTextSearchRequest({ search: searchText, mode: initialMode }))
  const state = useSyncExternalStore(request.subscribe, request.getSnapshot)
  const { query, mode, status, error, matches: results, activeIndex, truncated } = state
  const selectedIndex = results.length ? activeIndex : -1
  const inputRef = useRef(null)
  const dialogRef = useRef(null)
  const listRef = useRef(null)
  const actionAdapter = useMemo(() => createFileFinderActionAdapter({
    getResults: () => results,
    getActiveIndex: () => selectedIndex,
    setActiveIndex: request.select,
    onOpen,
  }), [onOpen, request, results, selectedIndex])
  useEffect(() => {
    request.resume()
    return () => request.cancel()
  }, [request])

  useEffect(() => {
    if (selectedIndex < 0) return
    dialogRef.current
      ?.querySelector(`#text-search-option-${selectedIndex}`)
      ?.scrollIntoView({ block: 'nearest' })
  }, [selectedIndex, results])

  function handleInputKeyDown(event) {
    if (event.nativeEvent.isComposing) return
    if (event.key === 'ArrowDown') {
      event.preventDefault()
      actionAdapter[ApplicationAction.CURSOR_DOWN]()
    } else if (event.key === 'ArrowUp') {
      event.preventDefault()
      actionAdapter[ApplicationAction.CURSOR_UP]()
    } else if (event.key === 'Enter' && selectedIndex >= 0) {
      event.preventDefault()
      onOpen(results[selectedIndex])
    } else if (event.key === 'Escape') {
      event.preventDefault()
      event.stopPropagation()
      if (listRef.current) listRef.current.focus({ preventScroll: true })
      else dialogRef.current?.focus({ preventScroll: true })
    }
  }

  const activeDescendant = selectedIndex < 0 ? undefined : `text-search-option-${selectedIndex}`
  return (
    <Overlay
      kind={OverlayKind.CODEBASE_SEARCH}
      actions={actionAdapter}
      registerActionAdapter={registerActionAdapter}
      dialogRef={dialogRef}
      initialFocusRef={inputRef}
      navigationRef={listRef}
      onClose={onClose}
      labelledBy="text-search-title"
      className="file-finder-dialog"
      backdropClassName="file-finder-backdrop"
    >
      <header className="file-finder-header">
        <h2 id="text-search-title">
          {mode === 'all-files' ? 'Search codebase including ignored' : 'Search codebase'}
        </h2>
      </header>
      <label className="visually-hidden" htmlFor="text-search-input">Search text</label>
      <input ref={inputRef} id="text-search-input" className="file-finder-input"
        type="text" value={query} placeholder="Search text…" autoComplete="off"
        role="combobox" aria-autocomplete="list" aria-expanded="true"
        aria-controls="text-search-results" aria-activedescendant={activeDescendant}
        onChange={(event) => request.update(event.target.value)} onKeyDown={handleInputKeyDown} />
      <div className="file-finder-body">
        <div role="status" aria-live="polite">
          {status === 'idle' && <p className="file-finder-status">
            {worktreeReview ? 'Enter text to search the working tree.' : 'Enter text to search the target commit and removed lines.'}
          </p>}
          {status === 'loading' && <p className="file-finder-status">Searching…</p>}
          {status === 'success' && <p className="file-finder-status">
            {results.length ? `${results.length} matching lines.` : 'No matching lines.'}
            {truncated && ' Results are limited. Use a more specific query.'}
          </p>}
        </div>
        {status === 'error' && <div className="file-finder-error" role="alert">
          <span>Unable to search: {error}</span>
          <button data-vim-ignore type="button" onClick={() => request.update(query)}>Retry</button>
        </div>}
        <ul ref={listRef} id="text-search-results" className="file-finder-results text-search-results"
          role="listbox" aria-label="Matching lines" tabIndex={-1} aria-activedescendant={activeDescendant}>
          {results.map((match, index) => (
            <li id={`text-search-option-${index}`} key={`${match.path}:${match.lineNumber}:${index}`}
              role="option" aria-selected={index === selectedIndex}
              onMouseDown={(event) => event.preventDefault()}
              onMouseMove={() => request.select(index)}
              onClick={() => {
                request.select(index)
                onOpen(match)
              }}>
              <SearchMatch match={match} />
            </li>
          ))}
        </ul>
      </div>
    </Overlay>
  )
}
