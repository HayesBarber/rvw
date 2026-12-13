import { useCallback, useEffect, useMemo, useRef } from 'react'
import {
  FileTree,
  useFileTree,
} from '@pierre/trees/react'
import {
  createFileTreeActionAdapter,
  fileTreeFocusCSS,
} from '../actions/file-tree-actions.js'
import { synchronizeFileTreeSelection } from './file-tree-selection.js'
import { fileViewedDecoration } from './file-viewed-decoration.js'
import { fileTreePaths } from '../utils/file-tree-paths.js'

export default function FileTreePane({
  files,
  viewedPaths,
  isCursorVisible,
  mode,
  onFocusDiffPane,
  onCopyFilePath,
  selectedPath,
  onSelectFile,
  onShowChanges,
  onShowFiles,
  registerActionAdapter,
}) {
  const rowsByPath = useMemo(() => fileTreePaths(files), [files])
  const pathsByRow = useMemo(
    () => new Map(Array.from(rowsByPath, ([path, row]) => [row, path])),
    [rowsByPath],
  )
  const rows = useMemo(() => [...pathsByRow.keys()], [pathsByRow])
  const selectedRow = rowsByPath.get(selectedPath)
  const gitStatus = useMemo(
    () =>
      files
        .filter((file) => file.status !== 'unchanged')
        .map((file) => ({ path: rowsByPath.get(file.path), status: file.status })),
    [files, rowsByPath],
  )
  const pathsByRowRef = useRef(pathsByRow)
  const onSelectFileRef = useRef(onSelectFile)
  const synchronizingSelectionRef = useRef(false)
  const viewedPathsRef = useRef(new Set(viewedPaths))

  useEffect(() => {
    pathsByRowRef.current = pathsByRow
    onSelectFileRef.current = onSelectFile
  }, [pathsByRow, onSelectFile])

  const selectRow = useCallback((row) => {
    const path = pathsByRowRef.current.get(row)
    if (path) onSelectFileRef.current(path)
  }, [])

  const handleSelectionChange = useCallback((selectedPaths) => {
    if (synchronizingSelectionRef.current) return
    const nextRow = selectedPaths.findLast(
      (row) => pathsByRowRef.current.has(row),
    )
    selectRow(nextRow)
  }, [selectRow])

  const { model } = useFileTree({
    paths: rows,
    gitStatus,
    initialExpansion: mode === 'changes' ? 'open' : 'closed',
    initialSelectedPaths: selectedRow ? [selectedRow] : [],
    onSelectionChange: handleSelectionChange,
    unsafeCSS: fileTreeFocusCSS,
    renderRowDecoration: ({ item }) => fileViewedDecoration(
      { kind: item.kind, path: pathsByRowRef.current.get(item.path) },
      viewedPathsRef.current,
    ),
  })

  useEffect(() => {
    viewedPathsRef.current = new Set(viewedPaths)
    // Refresh decorations through the public rendering API without resetting tree state.
    model.setComposition(model.getComposition())
  }, [model, viewedPaths])

  useEffect(
    () => registerActionAdapter(createFileTreeActionAdapter(
      model,
      selectRow,
      {
        focusDiffPane: onFocusDiffPane,
        copyFilePath: (row, mode) => onCopyFilePath(pathsByRow.get(row) ?? row, mode),
        showChanges: onShowChanges,
        showFiles: onShowFiles,
      },
    )),
    [
      model,
      onFocusDiffPane,
      onCopyFilePath,
      selectRow,
      onShowChanges,
      onShowFiles,
      pathsByRow,
      registerActionAdapter,
    ],
  )

  useEffect(() => {
    synchronizingSelectionRef.current = true
    try {
      synchronizeFileTreeSelection(model, pathsByRow, selectedRow)
    } finally {
      synchronizingSelectionRef.current = false
    }
  }, [pathsByRow, model, selectedRow])

  return (
    <FileTree
      model={model}
      className="file-tree"
      data-cursor-visible={isCursorVisible ? 'true' : undefined}
    />
  )
}
