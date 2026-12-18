import {
  useCallback,
  useEffect,
  useLayoutEffect,
  useMemo,
  useRef,
  useState,
} from 'react'

import {
  centerDiffCursor,
  captureDiffLayoutAnchor,
  createDiffCursorRows,
  reconcileDiffCursor,
  restoreDiffLayoutAnchor,
  scrollDiffCursorIntoView,
  syncDiffCursorPresentation,
  syncRelativeLineNumbers,
} from '../../actions/diff-cursor-actions.js'
import {
  commentAtCursor,
  commentTargetAtCursor,
} from '../../actions/comment-actions.js'
import { normalizeCommentRange } from './comment-annotations.js'
import { createInitialFilePosition, lineNavigationCursor } from './initial-file-position.js'
import { createFileSearchHighlight } from './file-search-highlight.js'

export default function useDiffCursor({
  comments,
  fileDiff,
  lineNavigation,
  isCursorVisible,
  relativeLineNumbers,
}) {
  const renderedFileRef = useRef(null)
  const renderInstanceRef = useRef(null)
  const cursorInstanceRef = useRef(null)
  const cursorRowsRef = useRef([])
  const cursorRef = useRef(null)
  const scrollGuardRef = useRef(null)
  const layoutAnchorRef = useRef(null)
  const gutterObserverRef = useRef(null)
  const [activeCommentId, setActiveCommentIdState] = useState(null)
  const activeCommentIdRef = useRef(null)
  const commentsRef = useRef(comments)
  const pathRef = useRef(fileDiff?.path ?? null)
  const cursorVisibleRef = useRef(isCursorVisible)
  const relativeLineNumbersRef = useRef(relativeLineNumbers)
  const [initialPosition] = useState(createInitialFilePosition)
  const [searchPosition] = useState(createInitialFilePosition)
  const [searchHighlight] = useState(createFileSearchHighlight)
  const searchMatchRef = useRef(null)
  const revealMatchRef = useRef(false)

  const updateActiveCommentId = useCallback((commentId) => {
    activeCommentIdRef.current = commentId
    setActiveCommentIdState((previous) => (
      previous === commentId ? previous : commentId
    ))
  }, [])

  useEffect(() => {
    commentsRef.current = comments
  }, [comments])

  useEffect(() => {
    pathRef.current = fileDiff?.path ?? null
    activeCommentIdRef.current = null
  }, [fileDiff?.path])

  const activateCursor = useCallback((cursor, scroll = true) => {
    const instance = renderInstanceRef.current
    const node = renderedFileRef.current
    if (!instance || !node || !cursor) return false

    cursorRef.current = cursor
    updateActiveCommentId(commentAtCursor(
      commentsRef.current,
      pathRef.current,
      cursor,
    )?.id ?? null)
    syncDiffCursorPresentation(instance, cursor, cursorVisibleRef.current)
    syncRelativeLineNumbers(
      node,
      cursorRowsRef.current,
      cursor,
      relativeLineNumbersRef.current,
    )
    if (scroll) scrollDiffCursorIntoView(instance, node, cursor)
    return true
  }, [updateActiveCommentId])

  useLayoutEffect(() => {
    cursorVisibleRef.current = isCursorVisible
    syncDiffCursorPresentation(
      renderInstanceRef.current,
      cursorRef.current,
      isCursorVisible,
    )
  }, [isCursorVisible])

  useLayoutEffect(() => {
    relativeLineNumbersRef.current = relativeLineNumbers
    syncRelativeLineNumbers(
      renderedFileRef.current,
      cursorRowsRef.current,
      cursorRef.current,
      relativeLineNumbers,
    )
  }, [relativeLineNumbers])

  const centerCursor = useCallback((cursor) => centerDiffCursor(
    renderInstanceRef.current,
    renderedFileRef.current,
    cursor,
  ), [])

  const finishScrollGuard = useCallback(() => {
    const guard = scrollGuardRef.current
    if (!guard) return

    // Force WebKit to resolve the rebuilt layout while the old height is
    // still pinned, then restore the exact viewport before releasing it.
    guard.pre.offsetHeight
    guard.scrollContainer.scrollLeft = guard.left
    guard.scrollContainer.scrollTop = guard.top
    guard.pre.style.minHeight = guard.previousMinHeight
    scrollGuardRef.current = null
  }, [])

  const navigateToLine = useCallback((target) => {
    cursorRowsRef.current = createDiffCursorRows(renderInstanceRef.current, {
      includeFileComment: commentsRef.current.some((comment) => (
        comment.target.kind === 'file' && comment.target.path === pathRef.current
      )),
    })
    const cursor = lineNavigationCursor(target, renderInstanceRef.current)
    const instance = renderInstanceRef.current
    activateCursor(cursor, false)
    centerCursor(cursor)
    // Scrolling virtual content can replace estimated heights with real heights.
    return () => {
      if (renderInstanceRef.current === instance && cursorRef.current === cursor) {
        centerCursor(cursor)
      }
    }
  }, [activateCursor, centerCursor])

  const paintSearchMatch = useCallback(() => {
    const painted = searchHighlight.paint(
      renderedFileRef.current,
      searchMatchRef.current,
      renderInstanceRef.current?.type === 'file-diff',
      revealMatchRef.current,
    )
    if (painted) revealMatchRef.current = false
  }, [searchHighlight])

  const navigateToMatch = useCallback((target) => {
    revealMatchRef.current = true
    const settle = navigateToLine(target)
    paintSearchMatch()
    return () => {
      settle()
      paintSearchMatch()
    }
  }, [navigateToLine, paintSearchMatch])

  const setSearchMatch = useCallback((target) => {
    searchMatchRef.current = target
    revealMatchRef.current = false
    const instance = renderInstanceRef.current
    if (target && instance) searchPosition.rendered(renderedFileRef.current, instance, target, navigateToMatch)
    else if (instance) searchPosition.unmounted(instance)
    paintSearchMatch()
  }, [navigateToMatch, paintSearchMatch, searchPosition])

  const handlePostRender = useCallback((node, instance, phase) => {
    if (phase === 'unmount') {
      initialPosition.unmounted(instance)
      searchPosition.unmounted(instance)
      if (renderInstanceRef.current !== instance) return
      searchHighlight.clear()
      gutterObserverRef.current?.disconnect()
      gutterObserverRef.current = null
      finishScrollGuard()
      renderedFileRef.current = null
      renderInstanceRef.current = null
      cursorRowsRef.current = []
      return
    }

    if (!initialPosition.rendered(
      node, instance,
      lineNavigation?.path === fileDiff?.path ? lineNavigation : null,
      navigateToLine,
    )) return
    if (cursorInstanceRef.current !== instance) {
      cursorRef.current = null
      cursorInstanceRef.current = instance
    }
    renderedFileRef.current = node
    renderInstanceRef.current = instance
    const includeFileComment = commentsRef.current.some((comment) => (
      comment.target.kind === 'file' &&
      comment.target.path === pathRef.current
    ))
    const rows = createDiffCursorRows(instance, { includeFileComment })
    const cursor = reconcileDiffCursor(rows, cursorRef.current)
    cursorRowsRef.current = rows
    cursorRef.current = cursor
    syncDiffCursorPresentation(instance, cursor, cursorVisibleRef.current)
    syncRelativeLineNumbers(
      node,
      rows,
      cursor,
      relativeLineNumbersRef.current,
    )
    if (!gutterObserverRef.current && node.shadowRoot) {
      const MutationObserver = node.ownerDocument?.defaultView?.MutationObserver
      if (MutationObserver) {
        gutterObserverRef.current = new MutationObserver(() => {
          syncRelativeLineNumbers(
            renderedFileRef.current,
            cursorRowsRef.current,
            cursorRef.current,
            relativeLineNumbersRef.current,
          )
        })
        gutterObserverRef.current.observe(node.shadowRoot, {
          childList: true,
          subtree: true,
        })
      }
    }
    restoreDiffLayoutAnchor(
      layoutAnchorRef.current,
      instance,
      node,
      cursor,
    )
    layoutAnchorRef.current = null
    finishScrollGuard()
    const match = searchMatchRef.current
    if (match) searchPosition.rendered(node, instance, match, navigateToMatch)
    paintSearchMatch()
  }, [
    fileDiff?.path, finishScrollGuard, initialPosition, lineNavigation, navigateToLine,
    navigateToMatch, paintSearchMatch, searchHighlight, searchPosition,
  ])

  useLayoutEffect(() => {
    const node = renderedFileRef.current
    const instance = renderInstanceRef.current
    if (node && instance) handlePostRender(node, instance)
  }, [handlePostRender])

  const guardNextLayoutRender = useCallback(() => {
    if (layoutAnchorRef.current) return
    layoutAnchorRef.current = captureDiffLayoutAnchor(
      renderInstanceRef.current,
      renderedFileRef.current,
      cursorRef.current,
    )
  }, [])

  const guardNextAnnotationRender = useCallback(() => {
    if (scrollGuardRef.current) return

    const node = renderedFileRef.current
    const pre = node?.shadowRoot?.querySelector('pre')
    const scrollContainer = node?.closest('.diff-scroll')
    const height = pre?.offsetHeight ?? 0
    if (!pre || !scrollContainer || height === 0) return

    scrollGuardRef.current = {
      left: scrollContainer.scrollLeft,
      top: scrollContainer.scrollTop,
      pre,
      previousMinHeight: pre.style.minHeight,
      scrollContainer,
    }
    pre.style.minHeight = `${height}px`
  }, [])

  const activateRangeCommentContext = useCallback((range) => {
    if (!fileDiff || !range) {
      updateActiveCommentId(null)
      return
    }

    const normalized = normalizeCommentRange(
      fileDiff.path,
      range,
      fileDiff.content.kind === 'diff',
    )
    const cursor = {
      lineNumber: normalized.target.endLine,
      side: normalized.annotationSide,
    }
    cursorRef.current = cursor
    updateActiveCommentId(commentAtCursor(
      commentsRef.current,
      fileDiff.path,
      cursor,
    )?.id ?? null)
  }, [fileDiff, updateActiveCommentId])

  const getActiveComment = useCallback(() => commentsRef.current.find(
    (comment) => comment.id === activeCommentIdRef.current,
  ) ?? null, [])

  const getAddTarget = useCallback(() => commentTargetAtCursor(
    pathRef.current,
    cursorRef.current,
    cursorRowsRef.current,
  ), [])

  const setActiveCommentId = useCallback((commentId) => {
    updateActiveCommentId(commentId)
  }, [updateActiveCommentId])

  const getCursor = useCallback(() => cursorRef.current, [])
  const getInstance = useCallback(() => renderInstanceRef.current, [])
  const getRows = useCallback(() => cursorRowsRef.current, [])

  return useMemo(() => ({
    activeCommentId,
    activateCursor,
    activateRangeCommentContext,
    centerCursor,
    getActiveComment,
    getAddTarget,
    getCursor,
    getInstance,
    getRows,
    guardNextLayoutRender,
    guardNextAnnotationRender,
    handlePostRender,
    setActiveCommentId,
    setSearchMatch,
  }), [
    activeCommentId,
    activateCursor,
    activateRangeCommentContext,
    centerCursor,
    getActiveComment,
    getAddTarget,
    getCursor,
    getInstance,
    getRows,
    guardNextLayoutRender,
    guardNextAnnotationRender,
    handlePostRender,
    setActiveCommentId,
    setSearchMatch,
  ])
}
