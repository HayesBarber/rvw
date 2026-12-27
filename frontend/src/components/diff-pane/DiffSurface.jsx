import { REVIEW_THEME } from '../../review/highlighter-preload.js'
import { useMemo } from 'react'
import { DEFAULT_VIRTUAL_FILE_METRICS } from '@pierre/diffs'
import { File, FileDiff, Virtualizer } from '@pierre/diffs/react'

const diffCursorCSS = `
  [data-line][data-editor-active-line],
  [data-column-number][data-editor-active-line] {
    --diffs-editor-active-line-source-mix: 85%;
  }

  [data-line][data-editor-active-line] {
    box-shadow: inset 0 1px color-mix(in lab, var(--diffs-modified-base) 35%, transparent),
      inset 0 -1px color-mix(in lab, var(--diffs-modified-base) 35%, transparent);
  }

  [data-diffs-header] {
    min-height: 52px;
  }

  [data-header-content], [data-title] {
    min-width: 0;
  }

  [data-title] {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  [data-line] span[data-rvw-search-match] {
    position: absolute;
    pointer-events: none;
    background-color: rgb(255 193 69 / 34%);
    box-shadow: inset 0 0 0 1px rgb(255 193 69 / 88%);
    border-radius: 2px;
  }
`

const baseOptions = {
  theme: REVIEW_THEME,
  diffStyle: 'split',
  enableGutterUtility: true,
  enableLineSelection: true,
  lineHoverHighlight: 'line',
  stickyHeader: true,
  unsafeCSS: diffCursorCSS,
}

const metrics = {
  ...DEFAULT_VIRTUAL_FILE_METRICS,
  diffHeaderHeight: 52,
}

export default function DiffSurface({
  expandUnchanged = false,
  fileDiff,
  lineAnnotations,
  selectedLines,
  renderAnnotation,
  renderHeaderFilenameSuffix,
  renderHeaderMetadata,
  onBeginComment,
  onPostRender,
  onSelectLines,
  wrapLines = true,
  revealSearchContext = false,
}) {
  const options = useMemo(() => ({
    ...baseOptions,
    expandUnchanged,
    overflow: wrapLines ? 'wrap' : 'scroll',
    onGutterUtilityClick: onBeginComment,
    // onLineSelected also fires for controlled prop writes. Only pointer
    // lifecycle callbacks should replace a keyboard selection.
    onLineSelectionStart: onSelectLines,
    onLineSelectionChange: onSelectLines,
    onLineSelectionEnd: onSelectLines,
    onPostRender,
  }), [expandUnchanged, onBeginComment, onPostRender, onSelectLines, wrapLines])
  const parsedDiff = (revealSearchContext && fileDiff.searchContextDiff) || fileDiff.parsedDiff

  return (
    <Virtualizer className="diff-scroll">
      {fileDiff.content.kind === 'diff' ? (
        <FileDiff
          key={expandUnchanged ? 'expanded' : 'collapsed'}
          fileDiff={parsedDiff}
          lineAnnotations={lineAnnotations}
          metrics={metrics}
          selectedLines={selectedLines}
          renderAnnotation={renderAnnotation}
          renderHeaderFilenameSuffix={renderHeaderFilenameSuffix}
          renderHeaderMetadata={renderHeaderMetadata}
          options={options}
        />
      ) : (
        <File
          file={fileDiff.content.file}
          lineAnnotations={lineAnnotations}
          metrics={metrics}
          selectedLines={selectedLines}
          renderAnnotation={renderAnnotation}
          renderHeaderFilenameSuffix={renderHeaderFilenameSuffix}
          renderHeaderMetadata={renderHeaderMetadata}
          options={options}
        />
      )}
    </Virtualizer>
  )
}
