import { useHighlighterPreload } from './use-highlighter-preload.js'
import { createReviewFileCache } from './file-cache.js'
import { useCallback, useEffect, useMemo, useRef, useState } from 'react'

import { fileHistoryTarget, FinderMode, TreeMode } from '../app/workspace.js'
import { selectActivePath } from '../app/file-selection.js'
import { openFileCommentTarget } from '../actions/comment-actions.js'
import { createViewedFileChange } from '../actions/viewed-file-actions.js'
import {
  orderedFilePaths,
  relativeFilePath,
} from '../actions/file-navigation-actions.js'
import { useClearComments } from './comment-clear-request.js'
import { createCommentOperationGuard } from './comment-operation.js'
import { useCopyComments } from './comment-copy-request.js'
import { useReviewComments } from './comments-request.js'
import { useReviewOverview } from './overview-request.js'
import { useRepositoryFiles, useNotIgnoredFiles } from './repository-files-request.js'
import { RequestStatus } from './request-state.js'
import { useReloadReview } from './reload-request.js'
import { useReviewFile } from './selected-file-request.js'

export function createFilesModeEntries(overview, repositoryPaths, pathsReady = true) {
  if (!overview) return []
  const changedByPath = new Map(overview.files.map((file) => [file.path, file]))
  const paths = new Set(repositoryPaths)
  const source = overview.source?.kind
  const targetPathsReady = pathsReady && (source === 'commit-range' || source === 'pull-request')
  for (const file of overview.files) {
    if (!targetPathsReady || file.status === 'deleted') paths.add(file.path)
  }
  return [...paths]
    .sort((left, right) => left.localeCompare(right))
    .map((path) => changedByPath.get(path) ?? {
      path,
      previousPath: null,
      status: 'unchanged',
      additions: null,
      deletions: null,
    })
}

/** Keeps an explicitly selected path visible even before the full repo list loads. */
export function includeSelectedFile(entries, selectedPath) {
  if (!selectedPath || entries.some((file) => file.path === selectedPath)) {
    return entries
  }
  return [...entries, {
    path: selectedPath,
    previousPath: null,
    status: 'unchanged',
    additions: null,
    deletions: null,
  }]
}

export function selectVisibleFiles(overview, filesModeEntries, treeMode) {
  return treeMode === TreeMode.FILES
    ? filesModeEntries
    : (overview?.files ?? [])
}

export function selectEmptyReviewTreeMode(overview, treeMode) {
  if (overview && overview.files.length === 0) return TreeMode.FILES
  return treeMode
}

/** Changes use tree order; Files keep the first backend path as their default. */
export function selectDefaultReviewPath(overview, treeMode) {
  const files = overview?.files ?? []
  return treeMode === TreeMode.FILES
    ? files[0]?.path ?? null
    : orderedFilePaths(files)[0] ?? null
}

export function useReviewSession({ workspace, dispatchWorkspace }) {
  const [fileCache] = useState(createReviewFileCache)
  const [viewedFileChange] = useState(createViewedFileChange)
  const overviewRequest = useReviewOverview()
  const allFilesRequest = useRepositoryFiles()
  const notIgnoredFilesRequest = useNotIgnoredFiles()
  const commentsRequest = useReviewComments()
  const copyRequest = useCopyComments()
  const clearRequest = useClearComments()
  const [commentOperation] = useState(createCommentOperationGuard)
  const overview = overviewRequest.data
  const worktreeReview = overview?.source.kind === 'working-tree'
  const loadedReview = useRef(null)
  const sessionKey = overview ? JSON.stringify([overview.repository, overview.source]) : null

  const defaultPath = useMemo(
    () => selectDefaultReviewPath(overview, workspace.treeMode),
    [overview, workspace.treeMode],
  )

  useEffect(() => {
    if (!overview) return
    if (loadedReview.current === sessionKey) return
    loadedReview.current = sessionKey
    dispatchWorkspace({
      type: 'review_loaded',
      defaultPath,
    })
  }, [defaultPath, dispatchWorkspace, overview, sessionKey])

  const changedPaths = useMemo(
    () => new Set(overview?.files.map((file) => file.path) ?? []),
    [overview],
  )
  const allFilesFinderEntries = useMemo(
    () => createFilesModeEntries(overview, allFilesRequest.data, allFilesRequest.status === RequestStatus.SUCCESS),
    [allFilesRequest.data, allFilesRequest.status, overview],
  )
  const filesModeEntries = useMemo(
    () => allFilesRequest.status === RequestStatus.SUCCESS || !worktreeReview
      ? allFilesFinderEntries
      : includeSelectedFile(allFilesFinderEntries, workspace.selectedPath),
    [allFilesFinderEntries, allFilesRequest.status, workspace.selectedPath, worktreeReview],
  )
  const notIgnoredFilesEntries = useMemo(
    () => createFilesModeEntries(overview, notIgnoredFilesRequest.data, notIgnoredFilesRequest.status === RequestStatus.SUCCESS),
    [notIgnoredFilesRequest.data, notIgnoredFilesRequest.status, overview],
  )
  const visibleFiles = useMemo(
    () => selectVisibleFiles(overview, filesModeEntries, workspace.treeMode),
    [filesModeEntries, overview, workspace.treeMode],
  )
  const activePath = useMemo(
    () => selectActivePath(
      visibleFiles,
      workspace.selectedPath,
      defaultPath,
      workspace.treeMode === TreeMode.FILES && workspace.fileHistoryIndex >= 0,
      overview?.files.length === 0,
    ),
    [defaultPath, overview, visibleFiles, workspace.selectedPath, workspace.treeMode, workspace.fileHistoryIndex],
  )
  const visibleFilePaths = useMemo(
    () => orderedFilePaths(visibleFiles),
    [visibleFiles],
  )
  const fileRequest = useReviewFile({
    cache: fileCache,
    paths: visibleFilePaths,
    changedPaths,
    diffId: overview?.id ?? null,
    path: activePath,
    changed: changedPaths.has(activePath),
  })

  const preloadPaths = useMemo(() => [
    ...changedPaths, ...allFilesRequest.data, ...notIgnoredFilesRequest.data,
  ], [changedPaths, allFilesRequest.data, notIgnoredFilesRequest.data])
  useHighlighterPreload(preloadPaths, fileRequest.status === RequestStatus.LOADING)

  const reloadRequest = useReloadReview()

  const openFileFinder = useCallback(() => {
    dispatchWorkspace({
      type: 'finder_opened',
      mode: FinderMode.VISIBLE,
    })
    if (notIgnoredFilesRequest.status === RequestStatus.IDLE) {
      notIgnoredFilesRequest.load()
    }
  }, [dispatchWorkspace, notIgnoredFilesRequest])

  const openFileFinderAll = useCallback(() => {
    dispatchWorkspace({
      type: 'finder_opened',
      mode: FinderMode.ALL,
    })
    if (allFilesRequest.status === RequestStatus.IDLE) allFilesRequest.load()
  }, [allFilesRequest, dispatchWorkspace])

  const changeTreeMode = useCallback((nextMode) => {
    if (!overview) return false
    const nextFiles = nextMode === TreeMode.FILES
      ? filesModeEntries
      : overview.files
    dispatchWorkspace({
      type: 'tree_mode_changed',
      mode: nextMode,
      visiblePaths: nextFiles.map((file) => file.path),
      defaultPath: selectDefaultReviewPath(overview, nextMode),
      preferRootFile: nextMode === TreeMode.FILES && overview.files.length === 0,
    })
    if (
      nextMode === TreeMode.FILES &&
      allFilesRequest.status === RequestStatus.IDLE
    ) {
      allFilesRequest.load()
    }
    return true
  }, [allFilesRequest, dispatchWorkspace, filesModeEntries, overview])

  const selectFile = useCallback((path) => {
    dispatchWorkspace({ type: 'file_selected', path })
  }, [dispatchWorkspace])

  const navigateFile = useCallback((direction, count, options = {}) => {
    const listAvailable = Boolean(overview) && (
      options.paths !== undefined || workspace.treeMode === TreeMode.CHANGES ||
      allFilesRequest.status === RequestStatus.SUCCESS
    )
    if (!listAvailable) return false

    const path = relativeFilePath(
      options.paths ?? visibleFilePaths,
      activePath,
      direction,
      count,
      options,
    )
    if (!path) return false

    selectFile(path)
    return true
  }, [
    activePath,
    allFilesRequest.status,
    overview,
    selectFile,
    visibleFilePaths,
    workspace.treeMode,
  ])

  useEffect(() => () => viewedFileChange.cancel(), [activePath, viewedFileChange])

  const changeFileViewed = useCallback((viewed) => viewedFileChange.set({
    path: activePath,
    viewed,
    changedFiles: overview?.files ?? [],
    viewedPaths: workspace.viewedPaths,
    dispatchWorkspace,
    navigateFile,
  }), [activePath, dispatchWorkspace, navigateFile, overview, viewedFileChange, workspace.viewedPaths])

  const toggleFileViewed = useCallback(() => (
    changeFileViewed(!workspace.viewedPaths.includes(activePath))
  ), [activePath, changeFileViewed, workspace.viewedPaths])

  const availableHistoryPaths = allFilesRequest.status === RequestStatus.SUCCESS
    ? [...changedPaths, ...allFilesRequest.data]
    : null
  const canNavigateBack = Boolean(overview) && fileHistoryTarget(workspace, -1, 1, availableHistoryPaths) !== null
  const canNavigateForward = Boolean(overview) && fileHistoryTarget(workspace, 1, 1, availableHistoryPaths) !== null
  const navigateHistory = (direction, count) => {
    if (!overview || fileHistoryTarget(workspace, direction, count, availableHistoryPaths) === null) return false
    dispatchWorkspace({
      type: 'file_history_moved', direction, count,
      availablePaths: availableHistoryPaths,
      changedPaths: [...changedPaths],
    })
    if (allFilesRequest.status === RequestStatus.IDLE) allFilesRequest.load()
    return true
  }

  useEffect(() => {
    if (fileRequest.status === RequestStatus.ERROR && fileRequest.path) {
      dispatchWorkspace({ type: 'file_unavailable', path: fileRequest.path })
    }
  }, [dispatchWorkspace, fileRequest.path, fileRequest.status])

  const openFinderFile = useCallback((path, lineNumber, side) => {
    const changed = changedPaths.has(path)
    if (
      !changed &&
      allFilesRequest.status === RequestStatus.IDLE
    ) {
      allFilesRequest.load()
    }
    dispatchWorkspace({
      type: lineNumber === undefined ? 'finder_file_opened' : 'search_result_opened',
      lineNumber,
      side,
      path,
      changed,
    })
  }, [allFilesRequest, changedPaths, dispatchWorkspace])

  const closeFileFinder = useCallback(() => {
    dispatchWorkspace({ type: 'finder_closed' })
  }, [dispatchWorkspace])

  const openCommentLocation = useCallback((location) => {
    if (!overview || !location) return false
    const changed = changedPaths.has(location.path)
    if (!changed && allFilesRequest.status === RequestStatus.IDLE) allFilesRequest.load()
    dispatchWorkspace({ type: 'comment_location_opened', location, changed })
    return true
  }, [allFilesRequest, changedPaths, dispatchWorkspace, overview])

  const createReviewComment = useCallback(async (body, commentType, target, beforeCommit) => {
    const comment = await commentOperation.run(() => commentsRequest.create(body, commentType, target, beforeCommit))
    copyRequest.reset()
    clearRequest.reset()
    return comment
  }, [clearRequest, commentOperation, commentsRequest, copyRequest])

  const editReviewComment = useCallback(async (commentId, body, commentType, beforeCommit) => {
    const comment = await commentOperation.run(() => commentsRequest.edit(commentId, body, commentType, beforeCommit))
    copyRequest.reset()
    clearRequest.reset()
    return comment
  }, [clearRequest, commentOperation, commentsRequest, copyRequest])

  const deleteReviewComment = useCallback(async (commentId, beforeCommit) => {
    const result = await commentOperation.run(() => commentsRequest.remove(commentId, beforeCommit))
    copyRequest.reset()
    clearRequest.reset()
    return result
  }, [clearRequest, commentOperation, commentsRequest, copyRequest])

  const copyComments = useCallback(() => {
    if (
      commentsRequest.data.length === 0 ||
      commentOperation.isPending() ||
      copyRequest.status === RequestStatus.LOADING
    ) {
      return false
    }

    const fileOrder = orderedFilePaths(
      [...new Set(
        commentsRequest.data
          .filter((comment) => comment.target.kind !== 'review')
          .map((comment) => comment.target.path),
      )].map((path) => ({ path })),
    )
    commentOperation.run(() => copyRequest.copy(fileOrder)).catch(() => {
      // The request exposes its error for the existing status message.
    })
    return true
  }, [commentOperation, commentsRequest.data, copyRequest])

  const clearComments = useCallback((beforeCommit) => {
    if (
      commentsRequest.data.length === 0 ||
      commentOperation.isPending() ||
      clearRequest.status === RequestStatus.LOADING
    ) {
      return false
    }

    clearRequest.start()
    commentOperation.run(() => commentsRequest.clear(
      typeof beforeCommit === 'function' ? beforeCommit : undefined,
    )).then((result) => {
      clearRequest.succeed(result)
      copyRequest.reset()
    }).catch((error) => {
      clearRequest.fail(error)
    })
    return true
  }, [clearRequest, commentOperation, commentsRequest, copyRequest])

  const reviewedOverview = useRef(null)

  useEffect(() => {
    if (!overview || reviewedOverview.current === overview) return
    reviewedOverview.current = overview
    const nextMode = selectEmptyReviewTreeMode(overview, workspace.treeMode)
    if (nextMode !== workspace.treeMode) {
      changeTreeMode(nextMode)
    }
  }, [changeTreeMode, overview, workspace.treeMode])

  useEffect(() => {
    const listReady = workspace.treeMode === TreeMode.CHANGES
      ? Boolean(overview)
      : allFilesRequest.status === RequestStatus.SUCCESS
    if (listReady && workspace.selectedPath !== activePath) {
      dispatchWorkspace({ type: 'file_selected', path: activePath })
    }
  }, [
    activePath,
    allFilesRequest.status,
    dispatchWorkspace,
    overview,
    workspace.selectedPath,
    workspace.treeMode,
  ])

  return {
    activePath,
    allFilesFinderEntries,
    allFilesRequest,
    canNavigateBack,
    canNavigateForward,
    navigateHistory,
    canCommentOnFile: Boolean(openFileCommentTarget(fileRequest.data)),
    clearComments,
    clearRequest,
    closeFileFinder,
    comments: commentsRequest.data,
    commentsStatus: commentsRequest.status,
    commentsError: commentsRequest.error,
    copyComments,
    copyRequest,
    createReviewComment,
    deleteReviewComment,
    editReviewComment,
    fileError: fileRequest.status === RequestStatus.ERROR
      ? fileRequest.error
      : null,
    fileLoading: fileRequest.status === RequestStatus.LOADING,
    fileDiff: fileRequest.status === RequestStatus.SUCCESS
      ? fileRequest.data
      : null,
    navigateFile,
    notIgnoredFilesEntries,
    notIgnoredFilesRequest,
    openFileFinder,
    openFileFinderAll,
    openFinderFile,
    openCommentLocation,
    overview,
    overviewRequest,
    reloadRequest,
    selectFile,
    changeTreeMode,
    changeFileViewed,
    toggleFileViewed,
    visibleFiles,
  }
}
