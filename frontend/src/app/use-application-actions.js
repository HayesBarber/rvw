import { useCallback, useEffect, useMemo, useRef, useState, useSyncExternalStore } from 'react'

import {
  APPLICATION_DISPATCH_COMMAND,
  ApplicationAction,
} from '../actions/application-actions.js'
import {
  createApplicationDispatcher,
  createSurfaceActionRegistry,
} from '../actions/application-dispatch.js'
import { openCodebaseSearch, openCodebaseSearchAll } from '../actions/codebase-search-actions.js'
import { openReviewSourcePicker } from '../actions/review-source-picker-actions.js'
import { attachHistoryNavigationCapture } from '../actions/history-navigation.js'
import { createCurrentFileLineNavigation } from '../actions/line-navigation.js'
import { createOverlayActionRegistry } from '../actions/overlay-actions.js'
import { closeApplication } from '../review/api.js'
import { ActiveSurface, TreeMode } from './workspace.js'

const noReplacement = () => false

export function useApplicationActions({
  workspace,
  dispatchWorkspace,
  vimController,
  reviewAvailable,
  worktreeReview,
  reloadReview,
  isReviewReplacing = noReplacement,
  changeTreeMode,
  copyComments,
  clearComments,
  navigateFile,
  toggleFileViewed,
  navigateHistory,
  openFileFinder,
  openFileFinderAll,
  openKeymapReference,
  commandLine,
  selectFile,
}) {
  const fileTreePaneRef = useRef(null)
  const diffPaneRef = useRef(null)
  const [surfaceActions] = useState(createSurfaceActionRegistry)
  const [overlayActions] = useState(createOverlayActionRegistry)
  const overlayOpen = useSyncExternalStore(overlayActions.subscribe, overlayActions.isOpen, overlayActions.isOpen)

  const activateSurface = useCallback((surface) => {
    dispatchWorkspace({ type: 'surface_activated', surface })
  }, [dispatchWorkspace])

  const focusSurface = useCallback((surface) => {
    const pane = surface === ActiveSurface.FILE_TREE
      ? fileTreePaneRef.current
      : diffPaneRef.current
    if (!pane) return false

    activateSurface(surface)
    pane.focus({ preventScroll: true })
    return true
  }, [activateSurface])

  const selectTreeFile = useCallback((path) => {
    selectFile(path)
    requestAnimationFrame(() => focusSurface(ActiveSurface.DIFF_PANE))
  }, [focusSurface, selectFile])

  const focusFileTree = useCallback(
    () => focusSurface(ActiveSurface.FILE_TREE),
    [focusSurface],
  )
  const focusDiffPane = useCallback(
    () => focusSurface(ActiveSurface.DIFF_PANE),
    [focusSurface],
  )
  const showChanges = useCallback(
    () => changeTreeMode(TreeMode.CHANGES),
    [changeTreeMode],
  )
  const showFiles = useCallback(
    () => changeTreeMode(TreeMode.FILES),
    [changeTreeMode],
  )

  const registerFileTreeActions = useCallback(
    (adapter) => surfaceActions.register(ActiveSurface.FILE_TREE, adapter),
    [surfaceActions],
  )
  const registerDiffPaneActions = useCallback(
    (adapter) => surfaceActions.register(ActiveSurface.DIFF_PANE, adapter),
    [surfaceActions],
  )
  const addFileComment = useCallback(() => {
    const action = surfaceActions
      .get(ActiveSurface.DIFF_PANE)?.[ApplicationAction.ADD_FILE_COMMENT]
    return typeof action === 'function' && action()
  }, [surfaceActions])

  const navigateToLine = useCallback((lineNumber) => createCurrentFileLineNavigation({
    getTarget: (lineNumber) => surfaceActions.get(ActiveSurface.DIFF_PANE)
      ?.getLineNavigationTarget?.(lineNumber),
    dispatchWorkspace,
    focusDiffPane,
  })(lineNumber), [surfaceActions, dispatchWorkspace, focusDiffPane])

  const globalActions = useMemo(() => ({
    [ApplicationAction.OPEN_COMMAND_LINE]: () => reviewAvailable && commandLine.open(),
    [ApplicationAction.CLOSE_APPLICATION]: closeApplication,
    [ApplicationAction.RELOAD_REVIEW]: () => reloadReview(),
    [ApplicationAction.OPEN_REVIEW_SOURCE_PICKER]: () => !isReviewReplacing() && openReviewSourcePicker(dispatchWorkspace, reviewAvailable),
    [ApplicationAction.TREE_SIZE_INCREASE]: (count) => {
      dispatchWorkspace({ type: 'file_tree_resized', steps: count })
      return true
    },
    [ApplicationAction.TREE_SIZE_DECREASE]: (count) => {
      dispatchWorkspace({ type: 'file_tree_resized', steps: -count })
      return true
    },
    [ApplicationAction.ITEM_NEXT]: (count) => navigateFile(1, count),
    [ApplicationAction.TOGGLE_FILE_VIEWED]: toggleFileViewed,
    [ApplicationAction.ITEM_PREVIOUS]: (count) => navigateFile(-1, count),
    [ApplicationAction.FILE_HISTORY_BACK]: (count) => navigateHistory(-1, count),
    [ApplicationAction.FILE_HISTORY_FORWARD]: (count) => navigateHistory(1, count),
    [ApplicationAction.OPEN_FILE_FINDER]: () => {
      if (!reviewAvailable) return false
      openFileFinder()
      return true
    },
    [ApplicationAction.OPEN_FILE_FINDER_ALL]: () => {
      if (!reviewAvailable) return false
      openFileFinderAll()
      return true
    },
    [ApplicationAction.OPEN_CODEBASE_SEARCH]: () => {
      if (!reviewAvailable || isReviewReplacing()) return false
      return openCodebaseSearch(dispatchWorkspace)
    },
    [ApplicationAction.OPEN_CODEBASE_SEARCH_ALL]: () => {
      if (!reviewAvailable || isReviewReplacing()) return false
      return openCodebaseSearchAll(dispatchWorkspace, worktreeReview)
    },
    [ApplicationAction.OPEN_FILE_SEARCH]: () => !isReviewReplacing() &&
      surfaceActions.get(ActiveSurface.DIFF_PANE)?.openFileSearch?.() === true,
    [ApplicationAction.OPEN_KEYMAP_REFERENCE]: () => {
      if (!reviewAvailable) return false
      openKeymapReference()
      return true
    },
    [ApplicationAction.COPY_COMMENTS]: copyComments,
    [ApplicationAction.OPEN_COMMENTS]: () => {
      if (!reviewAvailable) return false
      dispatchWorkspace({ type: 'comments_opened' })
      return true
    },
    [ApplicationAction.CLEAR_COMMENTS]: clearComments,
  }), [
    clearComments,
    commandLine,
    copyComments,
    dispatchWorkspace,
    navigateFile,
    toggleFileViewed,
    navigateHistory,
    openFileFinder,
    openFileFinderAll,
    openKeymapReference,
    reviewAvailable,
    worktreeReview,
    reloadReview,
    isReviewReplacing,
    surfaceActions,
  ])

  const dispatchApplicationAction = useMemo(() => createApplicationDispatcher({
    getActiveSurface: () => workspace.activeSurface,
    getSurfaceActions: surfaceActions.get,
    getOverlayActions: overlayActions.get,
    globalActions,
  }), [
    globalActions,
    overlayActions,
    surfaceActions,
    workspace.activeSurface,
  ])

  useEffect(() => {
    return vimController.subscribeCommands((command) => {
      if (command.command !== APPLICATION_DISPATCH_COMMAND) return false
      return dispatchApplicationAction(command.args.actions, command.count)
    })
  }, [dispatchApplicationAction, vimController])

  useEffect(() => {
    if (typeof window === 'undefined') return undefined
    return attachHistoryNavigationCapture({
      target: window,
      dispatch: dispatchApplicationAction,
    })
  }, [dispatchApplicationAction])

  return {
    overlayOpen,
    dispatchApplicationAction,
    activateSurface,
    addFileComment,
    navigateToLine,
    diffPaneRef,
    fileTreePaneRef,
    focusDiffPane,
    focusFileTree,
    registerDiffPaneActions,
    registerFileTreeActions,
    registerOverlayActions: overlayActions.register,
    selectTreeFile,
    showChanges,
    showFiles,
  }
}
