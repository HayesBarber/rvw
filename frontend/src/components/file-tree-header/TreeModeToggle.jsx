import { TreeMode } from '../../app/workspace.js'

const treeModes = [
  { value: TreeMode.CHANGES, label: 'Changes' },
  { value: TreeMode.FILES, label: 'Files' },
]

export default function TreeModeToggle({ mode, onChange }) {
  return (
    <div className="tree-mode-toggle" role="group" aria-label="File tree mode">
      {treeModes.map(({ value, label }) => (
        <button
          key={value}
          type="button"
          aria-pressed={mode === value}
          onClick={() => onChange(value)}
        >
          {label}
        </button>
      ))}
    </div>
  )
}
