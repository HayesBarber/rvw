export default function FileHistoryButtons({
  canNavigateBack,
  canNavigateForward,
  onNavigateBack,
  onNavigateForward,
}) {
  return (
    <>
      <button
        className="file-history-button"
        type="button"
        title="Back"
        aria-label="Back"
        disabled={!canNavigateBack}
        onClick={onNavigateBack}
      >←</button>
      <button
        className="file-history-button"
        type="button"
        title="Forward"
        aria-label="Forward"
        disabled={!canNavigateForward}
        onClick={onNavigateForward}
      >→</button>
    </>
  )
}
