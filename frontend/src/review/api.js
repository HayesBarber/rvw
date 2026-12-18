import { reviewTransport } from './transport.js'

/** Shared review transport for native and development environments. */

/**
 * @typedef {'modified' | 'added' | 'deleted' | 'renamed' | 'unchanged'} FileStatus
 */

/**
 * @typedef {Object} FileSummary
 * @property {string} path Canonical repository-relative path.
 * @property {string | null} previousPath
 * @property {FileStatus} status
 * @property {number | null} additions
 * @property {number | null} deletions
 */

/**
 * @typedef {Object} DiffOverview
 * @property {string} id
 * @property {{ name: string }} repository
 * @property {{ kind: 'working-tree', base: string } | { kind: 'commit-range', base: string, head: string } | { kind: 'pull-request', number: number }} source
 * @property {string} sourceLabel
 * @property {string} compactSourceLabel
 * @property {FileSummary[]} files
 */

/**
 * @typedef {Object} FileContents
 * @property {string} name
 * @property {string} contents
 * @property {string} [lang]
 */

/**
 * @typedef {Object} FileDiff
 * @property {string} path
 * @property {string | null} previousPath
 * @property {FileStatus} status
 * @property {number | null} snapshotId
 * @property {{ kind: 'diff', oldFile: FileContents | null, newFile: FileContents | null, patchHunks?: string } | { kind: 'file', file: FileContents } | { kind: 'unavailable', reason: 'binary' | 'invalid-utf8' | 'too-large' | 'symlink' | 'submodule' }} content
 */

const requestJson = reviewTransport.request

/**
 * Requests normal application termination from the native host. Development
 * mode deliberately leaves the HTTP server running and reports the action as
 * unavailable instead of sending it an application-lifecycle request.
 * @returns {boolean} Whether a native host accepted the request.
 */
export function closeApplication() {
  const native = window.webkit?.messageHandlers?.native
  if (!native) return false

  try {
    Promise.resolve(native.postMessage({ type: 'application_close' })).catch(() => {
      // The native process may exit before WebKit settles the reply promise.
    })
    return true
  } catch {
    return false
  }
}

/**
 * @typedef {Object} ConfigurationDiagnostic
 * @property {'malformed_json' | 'invalid_schema' | 'file_read_failure'} code
 * @property {string} message
 * @property {string} path
 */

/**
 * Loads the startup snapshot of optional user configuration and its diagnostic.
 * @returns {Promise<{ configuration: Object, diagnostic: ConfigurationDiagnostic | null }>}
 */
export async function getConfiguration() {
  return requestJson('/api/configuration', { type: 'get_configuration' })
}

/**
 * Loads metadata and file summaries for the active diff.
 * @returns {Promise<DiffOverview>}
 */
export async function getDiffOverview() {
  return requestJson('/api/diffs/active', { type: 'get_diff_overview' })
}

/** Reads the pending launch instruction without consuming it. */
export async function getLaunchIntent() {
  return requestJson('/api/review/launch-intent', { type: 'get_launch_intent' })
}

/** Clears the launch instruction after the picker opens. */
export async function acknowledgeLaunchIntent() {
  const request = { type: 'acknowledge_launch_intent' }
  return requestJson('/api/review/launch-intent/acknowledge', request, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(request),
  })
}

/** Replaces the review session. The caller reloads the frontend document on success. */
export async function reloadReview(source) {
  const request = { type: 'reload_review', ...(source === undefined ? {} : { source }) }
  return requestJson('/api/review/reload', request, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(request),
  })
}

/**
 * Loads display content for one canonical file path.
 * @param {string} diffId
 * @param {string} path
 * @returns {Promise<FileDiff>}
 */
export async function getFileDiff(diffId, path) {
  return requestJson(
    `/api/diffs/${encodeURIComponent(diffId)}/files?path=${encodeURIComponent(path)}`,
    { type: 'get_file_diff', diffId, path },
  )
}

/**
 * Lists every file exposed by the repository FileProvider.
 * @returns {Promise<string[]>}
 */
export async function getFiles() {
  return requestJson('/api/files', { type: 'get_files' })
}

/**
 * Lists the git working set: tracked files plus untracked files git does not
 * ignore.
 * @returns {Promise<string[]>}
 */
export async function getFilesNotIgnored() {
  return requestJson('/api/files/not-ignored', { type: 'get_files_not_ignored' })
}

/**
 * @typedef {Object} Commit
 * @property {string} sha Full commit SHA.
 * @property {string} subject
 * @property {string} authorName
 * @property {string} commitDate
 */

/**
 * Lists recent commits in API order. The result contains only commits.
 * @returns {Promise<{ commits: Commit[] }>}
 */
export async function listCommits() {
  return requestJson('/api/repository/commits', { type: 'list_commits' })
}

/**
 * @typedef {Object} PullRequest
 * @property {number} number
 * @property {string} title
 * @property {string} authorLogin
 * @property {string} url
 * @property {boolean} isDraft
 * @property {string} baseRefName
 * @property {string} headRefName
 */

/**
 * Lists open pull requests, including drafts, in the API response order.
 * @returns {Promise<{ pullRequests: PullRequest[] }>}
 */
export async function listOpenPullRequests() {
  return requestJson('/api/repository/pull-requests', { type: 'list_open_pull_requests' })
}

/**
 * Loads one unchanged repository file in the same display shape as a diff.
 * @param {string} path
 * @returns {Promise<FileDiff>}
 */
export async function getFile(path) {
  return requestJson(
    `/api/files/content?path=${encodeURIComponent(path)}`,
    { type: 'get_file', path },
  )
}

/**
 * @typedef {Object} Comment
 * @property {string} id
 * @property {string} body
 * @property {string | null} [commentType]
 * @property {{ kind: 'review' } | { kind: 'file', path: string } | { kind: 'line', path: string, side: 'old' | 'new', startLine: number, endLine: number }} target
 */

/**
 * Loads every comment for the active review.
 * @returns {Promise<Comment[]>}
 */
export async function getComments() {
  return requestJson('/api/comments', { type: 'get_comments' })
}

/**
 * Creates a comment for the active review.
 * @param {string} body
 * @param {Comment['target']} target
 * @returns {Promise<Comment>}
 */
export async function createComment(body, commentType, target) {
  const request = { type: 'create_comment', body, commentType, target }
  return requestJson('/api/comments', request, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(request),
  })
}

/**
 * Replaces only the body of an existing comment.
 * @param {string} commentId
 * @param {string} body
 * @returns {Promise<Comment>}
 */
export async function editComment(commentId, body, commentType) {
  const request = { type: 'edit_comment', commentId, body, commentType }
  return requestJson(`/api/comments/${encodeURIComponent(commentId)}`, request, {
    method: 'PATCH',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(request),
  })
}

/**
 * Permanently deletes an existing comment.
 * @param {string} commentId
 * @returns {Promise<{ commentId: string }>}
 */
export async function deleteComment(commentId) {
  const request = { type: 'delete_comment', commentId }
  return requestJson(`/api/comments/${encodeURIComponent(commentId)}`, request, {
    method: 'DELETE',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(request),
  })
}

/**
 * Permanently clears every comment for the active review.
 * @returns {Promise<{ commentCount: number }>}
 */
export async function clearComments() {
  const request = { type: 'clear_comments' }
  return requestJson('/api/comments', request, {
    method: 'DELETE',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(request),
  })
}

/**
 * Copies every current review comment as structured Markdown.
 * @param {string[]} [fileOrder]
 * @returns {Promise<{ commentCount: number }>}
 */
export async function copyCommentsAsMarkdown(fileOrder = []) {
  const request = { type: 'copy_comments_as_markdown', fileOrder }
  return requestJson('/api/comments/copy-markdown', request, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(request),
  })
}

/**
 * Copies a canonical repository-relative path in the requested format.
 * @param {string} path
 * @param {'relative' | 'absolute'} format
 * @returns {Promise<{ path: string, format: 'relative' | 'absolute' }>}
 */
export async function copyFilePath(path, format) {
  const request = { type: 'copy_file_path', path, format }
  return requestJson('/api/files/copy-path', request, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(request),
  })
}

/** Fire-and-forget logging; failures must not interrupt application work. */
export function sendLogEvent(event) {
  try {
    const body = JSON.stringify({ ...event, type: 'log' })
    requestJson('/api/log', JSON.parse(body), {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body,
    }).catch(() => {})
  } catch { /* Ignore serialization failures. */ }
}

/**
 * @typedef {'ignore-aware' | 'all-files'} TextSearchMode
 * @typedef {{ start: number, end: number }} TextSearchSpan
 * @typedef {Object} TextSearchMatch
 * @property {string} path Canonical path relative to the opened review directory.
 * @property {number} lineNumber One-based line number on the matching side.
 * @property {'old' | 'new'} side The old side identifies a removed line.
 * @property {string} lineText Line text without its LF or CRLF terminator.
 * @property {TextSearchSpan[]} spans Zero-based UTF-16 offsets; end is exclusive.
 * @typedef {{ matches: TextSearchMatch[], truncated: boolean }} TextSearchResult
 */

/**
 * Searches the active review for a case-sensitive literal query.
 * Working tree search uses ripgrep. Commit search uses Git. Results can be truncated.
 * @param {string} query A single line, without NUL characters.
 * @param {TextSearchMode} mode
 * @returns {Promise<TextSearchResult>}
 */
export async function searchText(query, mode) {
  const request = { type: 'search_text', query, mode }
  return requestJson('/api/search/text', request, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(request),
  })
}

/** Find literal occurrences in a file snapshot from the current review. */
export async function searchFileText(snapshotId, query) {
  const request = { type: 'search_file_text', snapshotId, query }
  return requestJson('/api/search/file', request, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(request),
  })
}
