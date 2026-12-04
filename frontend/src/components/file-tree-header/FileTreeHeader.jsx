import FileHistoryButtons from './FileHistoryButtons.jsx'
import FindFileButton from './FindFileButton.jsx'
import TreeModeToggle from './TreeModeToggle.jsx'

export default function FileTreeHeader({
  canNavigateBack,
  canNavigateForward,
  treeMode,
  onNavigateBack,
  onNavigateForward,
  onChangeTreeMode,
  onOpenFileFinder,
}) {
  return (
    <header className="pane-header">
      <div className="tree-history-actions">
        <FileHistoryButtons
          canNavigateBack={canNavigateBack}
          canNavigateForward={canNavigateForward}
          onNavigateBack={onNavigateBack}
          onNavigateForward={onNavigateForward}
        />
      </div>
      <div className="tree-navigation-actions">
        <TreeModeToggle mode={treeMode} onChange={onChangeTreeMode} />
        <FindFileButton onClick={onOpenFileFinder} />
      </div>
    </header>
  )
}
