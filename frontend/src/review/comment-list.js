import { orderedFilePaths } from '../actions/file-navigation-actions.js'

function compareLineTargets(left, right) {
  if (left.startLine !== right.startLine) return left.startLine - right.startLine
  if (left.endLine !== right.endLine) return left.endLine - right.endLine
  const sideOrder = { old: 0, new: 1 }
  return (sideOrder[left.side] ?? 0) - (sideOrder[right.side] ?? 0)
}

function compareCommentsInFile(left, right) {
  if (left.target.kind !== right.target.kind) {
    return left.target.kind === 'file' ? -1 : 1
  }
  if (left.target.kind === 'line' && right.target.kind === 'line') {
    return compareLineTargets(left.target, right.target)
  }
  return 0
}

/** Group all session comments by tree order, preserving review creation order. */
export function createCommentGroups(comments) {
  const reviewComments = []
  const files = new Map()

  for (const comment of comments) {
    if (comment.target.kind === 'review') {
      reviewComments.push(comment)
      continue
    }

    const path = comment.target.path
    if (!files.has(path)) files.set(path, [])
    files.get(path).push(comment)
  }

  const groups = []
  if (reviewComments.length > 0) {
    groups.push({ kind: 'review', comments: reviewComments })
  }

  // Use the same leaf order produced by the file tree.
  for (const path of orderedFilePaths([...files.keys()].map((path) => ({ path })))) {
    const fileComments = files.get(path)
    if (!fileComments) continue
    groups.push({ kind: 'file', path, comments: [...fileComments].sort(compareCommentsInFile) })
  }
  return groups
}
