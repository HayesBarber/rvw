import { useCallback, useEffect, useLayoutEffect, useMemo, useState, useSyncExternalStore } from 'react'

import useVisualSelection from './diff-pane/useVisualSelection.js'
import { currentFileLineTarget } from '../actions/line-navigation.js'
import { ApplicationAction } from '../actions/application-actions.js'
import { createCommentActionAdapter, openFileCommentTarget } from '../actions/comment-actions.js'
import { createDiffCursorActionAdapter } from '../actions/diff-cursor-actions.js'
import { createFileSearchActionAdapter } from '../actions/file-search-actions.js'
import {
  createDiffFilePathActionAdapter,
  createDiffViewActionAdapter,
} from '../actions/diff-view-actions.js'
import DiffSurface from './diff-pane/DiffSurface.jsx'
import FileSearchBar from './diff-pane/FileSearchBar.jsx'
import useDiffComments from './diff-pane/useDiffComments.jsx'
import useDiffCursor from './diff-pane/useDiffCursor.js'
import PaneStatus from './PaneStatus.jsx'
import { searchFileText } from '../review/api.js'
import { activeFileMatch, createFileSearchRequest } from '../review/file-search-request.js'

const unavailableDescriptions = {
  binary: 'Binary file contents cannot be displayed.',
  'invalid-utf8': 'This file is not valid UTF-8 text.',
  'too-large': 'This file is larger than the 512 KiB review limit.',
  symlink: 'Symbolic link changes cannot be displayed.',
  submodule: 'Submodule changes cannot be displayed.',
}

function searchRow(instance, lineNumber, side) {
  return instance?.getLineIndex?.(lineNumber, side)?.[1] ?? lineNumber - 1
}

export default function DiffPane({
  fileDiff,
  lineNavigation,
  isCursorVisible,
  visualSelectionEnabled,
  loading,
  error,
  comments,
  commentTypes,
  defaultCommentType,
  onCreateComment,
  onEditComment,
  onDeleteComment,
  onDraftStateChange,
  onCopyFilePath,
  onFocusFileTree,
  onFocusDiffPane,
  onToggleRelativeLineNumbers,
  onToggleWrapLines,
  registerActionAdapter,
  relativeLineNumbers,
  renderHeaderFilenameSuffix,
  renderHeaderMetadata,
  wrapLines,
  filePath,
}) {
  const [expandUnchanged, setExpandUnchanged] = useState(false)
  const [searchBar, setSearchBar] = useState(null)
  const cursor = useDiffCursor({
    comments,
    fileDiff,
    lineNavigation,
    isCursorVisible,
    relativeLineNumbers,
  })
  const commentReview = useDiffComments({
    comments,
    commentTypes,
    defaultCommentType,
    cursor,
    activeCommentId: cursor.activeCommentId,
    fileDiff,
    onCreateComment,
    onDeleteComment,
    onEditComment,
    onDraftStateChange,
  })
  const visual = useVisualSelection({
    cursor,
    selectLines: commentReview.setSelectedLines,
    onMouseSelect: commentReview.selectLines,
    enabled: visualSelectionEnabled && !loading && !error &&
      Boolean(fileDiff && fileDiff.content.kind !== 'unavailable'),
  })
  const toggleExpandUnchanged = useCallback(() => {
    setExpandUnchanged((expanded) => !expanded)
  }, [])

  const { getCursor, getInstance, setSearchMatch } = cursor
  const snapshotId = fileDiff?.snapshotId ?? null
  const searchAvailable = !loading && !error && snapshotId !== null
  const searchBarOpen = searchAvailable && searchBar?.snapshotId === snapshotId
  const searchRequest = useMemo(() => createFileSearchRequest({
    diff: fileDiff?.parsedDiff,
    search: (query) => searchFileText(snapshotId, query),
    position: ({ lineNumber, side }) => searchRow(getInstance(), lineNumber, side === 'old' ? 'deletions' : 'additions'),
  }), [snapshotId, getInstance, fileDiff?.parsedDiff])
  const search = useSyncExternalStore(searchRequest.subscribe, searchRequest.getSnapshot, searchRequest.getSnapshot)
  useLayoutEffect(() => {
    setSearchMatch(searchAvailable ? activeFileMatch(search) : null)
  }, [search, searchAvailable, setSearchMatch])
  useEffect(() => {
    searchRequest.resume()
    return searchRequest.cancel
  }, [searchRequest])
  const openFileSearch = useCallback(() => {
    if (!searchAvailable) return false
    setSearchBar({ snapshotId })
    return true
  }, [searchAvailable, snapshotId])
  const searchActions = useMemo(() => createFileSearchActionAdapter({
    open: openFileSearch,
    move: (direction, count) => searchAvailable && searchRequest.move(direction, count),
  }), [openFileSearch, searchAvailable, searchRequest])

  const updateSearch = (query, editing) => {
    const point = getCursor()
    const anchor = point ? searchRow(getInstance(), point.lineNumber, point.side) : -1
    searchRequest.update(query, anchor, editing)
  }
  const closeSearch = () => {
    setSearchBar(null)
    onFocusDiffPane?.()
  }
  const getLineNavigationTarget = useCallback((lineNumber) => (
    loading || error || !getInstance()
      ? null
      : currentFileLineTarget(fileDiff, getCursor(), lineNumber)
  ), [loading, error, getInstance, fileDiff, getCursor])

  useEffect(() => registerActionAdapter({
    getLineNavigationTarget,
    ...searchActions,
    [ApplicationAction.VISUAL_LINE]: visual.toggle,
    [ApplicationAction.FOCUS_FILE_TREE]: onFocusFileTree,
    ...createDiffFilePathActionAdapter({ filePath, copyFilePath: onCopyFilePath }),
    ...createDiffViewActionAdapter({
      contentKind: fileDiff?.content.kind,
      prepareLayoutChange: cursor.guardNextLayoutRender,
      toggleExpandUnchanged,
      toggleRelativeLineNumbers: onToggleRelativeLineNumbers,
      toggleWrapLines: onToggleWrapLines,
    }),
    ...createDiffCursorActionAdapter({
      getRows: visual.getRows,
      getPreferredSide: visual.getPreferredSide,
      getCursor: cursor.getCursor,
      getInstance: cursor.getInstance,
      activateCursor: visual.activateCursor,
      centerCursor: cursor.centerCursor,
    }),
    ...createCommentActionAdapter({
      getAddTarget: cursor.getAddTarget,
      beginAdd: commentReview.beginCursorComment,
      getAddFileTarget: () => openFileCommentTarget(fileDiff),
      beginAddFile: commentReview.beginFileComment,
      getComment: cursor.getActiveComment,
      beginEdit: commentReview.beginEditComment,
      deleteComment: commentReview.deleteCommentImmediately,
    }),
  }), [
    commentReview.beginCursorComment,
    commentReview.beginEditComment,
    commentReview.beginFileComment,
    commentReview.deleteCommentImmediately,
    visual.toggle,
    visual.getRows,
    visual.getPreferredSide,
    visual.activateCursor,
    cursor.centerCursor,
    cursor.getActiveComment,
    cursor.getAddTarget,
    cursor.getCursor,
    cursor.getInstance,
    cursor.guardNextLayoutRender,
    fileDiff,
    getLineNavigationTarget,
    filePath,
    onCopyFilePath,
    onFocusFileTree,
    onToggleRelativeLineNumbers,
    onToggleWrapLines,
    registerActionAdapter,
    searchActions,
    toggleExpandUnchanged,
  ])

  if (loading) return <PaneStatus>Loading file…</PaneStatus>
  if (error) return <PaneStatus>{error}</PaneStatus>
  if (!fileDiff) return <PaneStatus>Select a file to view it.</PaneStatus>

  if (fileDiff.content.kind === 'unavailable') {
    return <PaneStatus>{unavailableDescriptions[fileDiff.content.reason]}</PaneStatus>
  }

  return (
    <div className="diff-content">
      {searchBarOpen && (
        <FileSearchBar
          focusRequest={searchBar}
          search={search}
          actions={searchActions}
          update={updateSearch}
          close={closeSearch}
        />
      )}
      <DiffSurface
        expandUnchanged={expandUnchanged}
        fileDiff={fileDiff}
        lineAnnotations={commentReview.lineAnnotations}
        selectedLines={commentReview.selectedLines}
        renderAnnotation={commentReview.renderAnnotation}
        renderHeaderFilenameSuffix={renderHeaderFilenameSuffix}
        renderHeaderMetadata={renderHeaderMetadata}
        onBeginComment={commentReview.beginRangeComment}
        onPostRender={cursor.handlePostRender}
        onSelectLines={visual.selectMouseLines}
        wrapLines={wrapLines}
        revealSearchContext={search.hasMatched}
      />
    </div>
  )
}
