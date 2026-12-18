import assert from 'node:assert/strict'
import test from 'node:test'

import {
  acknowledgeLaunchIntent,
  clearComments,
  closeApplication,
  copyFilePath,
  deleteComment,
  editComment,
  getConfiguration,
  getLaunchIntent,
  getFilesNotIgnored,
  listCommits,
  listOpenPullRequests,
  reloadReview,
  searchFileText,
  searchText,
} from './api.js'

test('file search sends the snapshot ID and query over both transports', async (t) => {
  const previousWindow = globalThis.window
  t.after(() => { globalThis.window = previousWindow })
  const request = { type: 'search_file_text', snapshotId: 42, query: 'find' }
  const result = { matches: [{ lineNumber: 4, side: 'old', spans: [{ start: 2, end: 6 }] }], count: 1 }
  globalThis.window = { webkit: { messageHandlers: { native: {
    postMessage: async (body) => { assert.deepEqual(body, request); return result },
  } } } }
  assert.deepEqual(await searchFileText(42, 'find'), result)
  globalThis.window = {}
  t.mock.method(globalThis, 'fetch', async (url, options) => {
    assert.equal(url, '/api/search/file')
    assert.equal(options.method, 'POST')
    assert.deepEqual(JSON.parse(options.body), request)
    return { ok: true, json: async () => result }
  })
  assert.deepEqual(await searchFileText(42, 'find'), result)
})

test('launch intent uses the shared read and acknowledgement routes on both transports', async () => {
  const previousWindow = globalThis.window
  const previousFetch = globalThis.fetch
  try {
    const requests = []
    globalThis.window = { webkit: { messageHandlers: { native: {
      postMessage: async (request) => { requests.push(request); return { openReviewSourcePicker: request.type === 'get_launch_intent' } },
    } } } }
    assert.deepEqual(await getLaunchIntent(), { openReviewSourcePicker: true })
    assert.deepEqual(await acknowledgeLaunchIntent(), { openReviewSourcePicker: false })
    assert.deepEqual(requests, [{ type: 'get_launch_intent' }, { type: 'acknowledge_launch_intent' }])
    globalThis.window = {}
    globalThis.fetch = async (url, options) => {
      const acknowledging = options.method === 'POST'
      assert.equal(url, acknowledging ? '/api/review/launch-intent/acknowledge' : '/api/review/launch-intent')
      if (acknowledging) {
        assert.equal(options.headers['Content-Type'], 'application/json')
        assert.deepEqual(JSON.parse(options.body), { type: 'acknowledge_launch_intent' })
      } else assert.equal(options.body, undefined)
      return { ok: true, json: async () => ({ openReviewSourcePicker: !acknowledging }) }
    }
    assert.deepEqual(await getLaunchIntent(), { openReviewSourcePicker: true })
    assert.deepEqual(await acknowledgeLaunchIntent(), { openReviewSourcePicker: false })
  } finally {
    globalThis.window = previousWindow
    globalThis.fetch = previousFetch
  }
})

for (const commits of [[], [
  { sha: 'b'.repeat(40), subject: 'Fix 雪', authorName: 'Test Author', commitDate: '2026-11-03T10:00:00-05:00' },
  { sha: 'a'.repeat(40), subject: 'Earlier commit', authorName: 'Other Author', commitDate: '2026-11-02T09:00:00-05:00' },
]]) {
  test(`commit listing preserves ${commits.length} results on native and HTTP transports`, async () => {
    const previousWindow = globalThis.window
    const previousFetch = globalThis.fetch
    const result = { commits }
    const requests = []
    try {
      globalThis.window = { webkit: { messageHandlers: { native: {
        postMessage: async (request) => { requests.push(request); return result },
      } } } }
      globalThis.fetch = () => assert.fail('Native commit listing used HTTP')
      assert.deepEqual(await listCommits(), result)
      assert.deepEqual(requests, [{ type: 'list_commits' }])

      globalThis.window = {}
      globalThis.fetch = async (url, options) => {
        assert.equal(url, '/api/repository/commits')
        assert.equal(options.method ?? 'GET', 'GET')
        assert.equal(options.headers.Accept, 'application/json')
        assert.equal(options.body, undefined)
        return { ok: true, status: 200, json: async () => result }
      }
      assert.deepEqual(await listCommits(), result)
    } finally {
      globalThis.window = previousWindow
      globalThis.fetch = previousFetch
    }
  })
}

test('commit listing reports native, HTTP, and invalid-response errors', async () => {
  const previousWindow = globalThis.window
  const previousFetch = globalThis.fetch
  try {
    globalThis.window = { webkit: { messageHandlers: { native: {
      postMessage: async () => { throw new Error('Repository unavailable') },
    } } } }
    await assert.rejects(listCommits(), /Repository unavailable/)
    globalThis.window = {}
    globalThis.fetch = async () => ({ ok: false, status: 503,
      json: async () => ({ error: { message: 'Git is unavailable' } }),
    })
    await assert.rejects(listCommits(), /Git is unavailable/)
    globalThis.fetch = async () => ({ ok: true, status: 200,
      json: async () => { throw new SyntaxError('Invalid JSON') },
    })
    await assert.rejects(listCommits(), /invalid response \(200\)/)
  } finally {
    globalThis.window = previousWindow
    globalThis.fetch = previousFetch
  }
})

for (const pullRequests of [[], [
  { number: 42, title: 'Fix 雪', authorLogin: 'author', url: 'https://github.com/owner/repo/pull/42',
    isDraft: true, baseRefName: 'main', headRefName: 'feature/雪' },
  { number: 7, title: 'Earlier PR', authorLogin: 'other', url: 'https://github.com/owner/repo/pull/7',
    isDraft: false, baseRefName: 'release', headRefName: 'fix' },
]]) {
  test(`open PR listing preserves ${pullRequests.length} results on native and HTTP transports`, async () => {
    const previousWindow = globalThis.window
    const previousFetch = globalThis.fetch
    const result = { pullRequests }
    const requests = []
    try {
      globalThis.window = { webkit: { messageHandlers: { native: {
        postMessage: async (request) => { requests.push(request); return result },
      } } } }
      globalThis.fetch = () => assert.fail('Native listing used HTTP')
      assert.deepEqual(await listOpenPullRequests(), result)
      assert.deepEqual(requests, [{ type: 'list_open_pull_requests' }])

      globalThis.window = {}
      globalThis.fetch = async (url, options) => {
        assert.equal(url, '/api/repository/pull-requests')
        assert.equal(options.method ?? 'GET', 'GET')
        assert.equal(options.headers.Accept, 'application/json')
        assert.equal(options.body, undefined)
        return { ok: true, status: 200, json: async () => result }
      }
      assert.deepEqual(await listOpenPullRequests(), result)
    } finally {
      globalThis.window = previousWindow
      globalThis.fetch = previousFetch
    }
  })
}

test('open PR listing reports native, HTTP, and invalid-response errors', async () => {
  const previousWindow = globalThis.window
  const previousFetch = globalThis.fetch
  try {
    globalThis.window = { webkit: { messageHandlers: { native: {
      postMessage: async () => { throw new Error('GitHub authentication failed') },
    } } } }
    await assert.rejects(listOpenPullRequests(), /GitHub authentication failed/)
    globalThis.window = {}
    globalThis.fetch = async () => ({ ok: false, status: 503,
      json: async () => ({ error: { message: 'GitHub CLI is unavailable' } }),
    })
    await assert.rejects(listOpenPullRequests(), /GitHub CLI is unavailable/)
    globalThis.fetch = async () => ({ ok: true, status: 200,
      json: async () => { throw new SyntaxError('Invalid JSON') },
    })
    await assert.rejects(listOpenPullRequests(), /invalid response \(200\)/)
  } finally {
    globalThis.window = previousWindow
    globalThis.fetch = previousFetch
  }
})

test('review reload uses equivalent native and HTTP requests', async () => {
  const nativeRequests = []
  globalThis.window = {
    webkit: { messageHandlers: { native: { postMessage(request) {
      nativeRequests.push(request)
      return Promise.resolve({ sessionId: 2 })
    } } } },
  }
  assert.deepEqual(await reloadReview(), { sessionId: 2 })
  assert.deepEqual(nativeRequests, [{ type: 'reload_review' }])

  const httpRequests = []
  globalThis.window = {}
  globalThis.fetch = async (url, options) => {
    httpRequests.push({ url, options })
    return { ok: true, status: 200, json: async () => ({ sessionId: 3 }) }
  }
  try {
    assert.deepEqual(await reloadReview(), { sessionId: 3 })
    assert.equal(httpRequests[0].url, '/api/review/reload')
    assert.equal(httpRequests[0].options.method, 'POST')
    assert.deepEqual(JSON.parse(httpRequests[0].options.body), { type: 'reload_review' })
  } finally {
    delete globalThis.fetch
    delete globalThis.window
  }
})

test('file path copies use the same request through the native bridge', async () => {
  const requests = []
  globalThis.window = {
    webkit: { messageHandlers: { native: { postMessage(request) {
      requests.push(request)
      return Promise.resolve({ path: request.path, format: request.format })
    } } } },
  }

  try {
    assert.deepEqual(await copyFilePath('src/renamed ü.txt', 'absolute'), {
      path: 'src/renamed ü.txt',
      format: 'absolute',
    })
    assert.deepEqual(requests, [{
      type: 'copy_file_path',
      path: 'src/renamed ü.txt',
      format: 'absolute',
    }])
  } finally {
    delete globalThis.window
  }
})

test('file path copies use the dedicated HTTP endpoint', async () => {
  const requests = []
  globalThis.window = {}
  globalThis.fetch = async (url, options) => {
    requests.push({ url, options })
    return { ok: true, status: 200, json: async () => JSON.parse(options.body) }
  }

  try {
    await copyFilePath('deleted file.txt', 'relative')
    assert.equal(requests[0].url, '/api/files/copy-path')
    assert.equal(requests[0].options.method, 'POST')
    assert.deepEqual(JSON.parse(requests[0].options.body), {
      type: 'copy_file_path',
      path: 'deleted file.txt',
      format: 'relative',
    })
  } finally {
    delete globalThis.fetch
    delete globalThis.window
  }
})

test('application close is sent only through the native host boundary', async () => {
  const requests = []
  globalThis.window = {
    webkit: {
      messageHandlers: {
        native: {
          postMessage(request) {
            requests.push(request)
            return Promise.resolve({ closing: true })
          },
        },
      },
    },
  }

  try {
    assert.equal(closeApplication(), true)
    assert.deepEqual(requests, [{ type: 'application_close' }])
  } finally {
    delete globalThis.window
  }
})

test('application close is a safe no-op in HTTP development mode', () => {
  let fetchCalls = 0
  globalThis.window = {}
  globalThis.fetch = () => {
    fetchCalls += 1
    throw new Error('development server should not receive application close')
  }

  try {
    assert.equal(closeApplication(), false)
    assert.equal(fetchCalls, 0)
  } finally {
    delete globalThis.fetch
    delete globalThis.window
  }
})

test('application close does not throw when the native host is exiting', async () => {
  globalThis.window = {
    webkit: {
      messageHandlers: {
        native: {
          postMessage() {
            return Promise.reject(new Error('process exited'))
          },
        },
      },
    },
  }

  try {
    assert.equal(closeApplication(), true)
    await Promise.resolve()
  } finally {
    delete globalThis.window
  }
})

const configurationSnapshot = {
  configuration: {
    commandLine: { aliases: { clear: 'comments.clear' } },
    diff: { relativeLineNumbers: true },
    keybindings: {
      normal: {
        'focus.file_tree': [['g', 't']],
      },
    },
  },
  diagnostic: null,
}

test('configuration uses the native bridge request when available', async () => {
  const requests = []
  globalThis.window = {
    webkit: {
      messageHandlers: {
        native: {
          postMessage(request) {
            requests.push(request)
            return Promise.resolve(configurationSnapshot)
          },
        },
      },
    },
  }

  try {
    assert.deepEqual(await getConfiguration(), configurationSnapshot)
    assert.deepEqual(requests, [{ type: 'get_configuration' }])
  } finally {
    delete globalThis.window
  }
})

test('configuration uses the equivalent HTTP endpoint in development', async () => {
  const requests = []
  globalThis.window = {}
  globalThis.fetch = async (url, options) => {
    requests.push({ url, options })
    return {
      ok: true,
      status: 200,
      json: async () => configurationSnapshot,
    }
  }

  try {
    assert.deepEqual(await getConfiguration(), configurationSnapshot)
    assert.equal(requests.length, 1)
    assert.equal(requests[0].url, '/api/configuration')
    assert.equal(requests[0].options.headers.Accept, 'application/json')
  } finally {
    delete globalThis.fetch
    delete globalThis.window
  }
})

test('not-ignored files use the native bridge request when available', async () => {
  const requests = []
  globalThis.window = {
    webkit: {
      messageHandlers: {
        native: {
          postMessage(request) {
            requests.push(request)
            return Promise.resolve(['README.md'])
          },
        },
      },
    },
  }

  try {
    assert.deepEqual(await getFilesNotIgnored(), ['README.md'])
    assert.deepEqual(requests, [{ type: 'get_files_not_ignored' }])
  } finally {
    delete globalThis.window
  }
})

test('not-ignored files use the dedicated HTTP endpoint in development', async () => {
  const requests = []
  globalThis.window = {}
  globalThis.fetch = async (url, options) => {
    requests.push({ url, options })
    return {
      ok: true,
      status: 200,
      json: async () => ['README.md'],
    }
  }

  try {
    assert.deepEqual(await getFilesNotIgnored(), ['README.md'])
    assert.equal(requests.length, 1)
    assert.equal(requests[0].url, '/api/files/not-ignored')
  } finally {
    delete globalThis.fetch
    delete globalThis.window
  }
})

test('comment mutations use equivalent native bridge requests', async () => {
  const requests = []
  globalThis.window = {
    webkit: {
      messageHandlers: {
        native: {
          postMessage(request) {
            requests.push(request)
            if (request.type === 'edit_comment') {
              return Promise.resolve({ id: request.commentId, body: request.body, target: { kind: 'file', path: 'README.md' } })
            }
            if (request.type === 'clear_comments') {
              return Promise.resolve({ commentCount: 2 })
            }
            return Promise.resolve({ commentId: request.commentId })
          },
        },
      },
    },
  }

  try {
    assert.equal((await editComment('comment-1', 'updated', 'QUESTION')).body, 'updated')
    assert.deepEqual(await deleteComment('comment-1'), { commentId: 'comment-1' })
    assert.deepEqual(await clearComments(), { commentCount: 2 })
    assert.deepEqual(requests, [
      { type: 'edit_comment', commentId: 'comment-1', body: 'updated', commentType: 'QUESTION' },
      { type: 'delete_comment', commentId: 'comment-1' },
      { type: 'clear_comments' },
    ])
  } finally {
    delete globalThis.window
  }
})

test('comment mutations use ID-addressed HTTP endpoints and methods', async () => {
  const requests = []
  globalThis.window = {}
  globalThis.fetch = async (url, options) => {
    requests.push({ url, options })
    const request = JSON.parse(options.body)
    if (request.type === 'edit_comment') {
      return {
        ok: true,
        status: 200,
        json: async () => ({ id: request.commentId, body: request.body, target: { kind: 'file', path: 'README.md' } }),
      }
    }
    return {
      ok: true,
      status: 200,
      json: async () => request.type === 'clear_comments'
        ? { commentCount: 2 }
        : { commentId: request.commentId },
    }
  }

  try {
    await editComment('comment/1', 'updated', null)
    await deleteComment('comment/1')
    await clearComments()
    assert.deepEqual(requests.map(({ url, options }) => [url, options.method]), [
      ['/api/comments/comment%2F1', 'PATCH'],
      ['/api/comments/comment%2F1', 'DELETE'],
      ['/api/comments', 'DELETE'],
    ])
    assert.deepEqual(JSON.parse(requests[0].options.body), {
      type: 'edit_comment',
      commentId: 'comment/1',
      body: 'updated',
      commentType: null,
    })
    assert.deepEqual(JSON.parse(requests[2].options.body), {
      type: 'clear_comments',
    })
  } finally {
    delete globalThis.fetch
    delete globalThis.window
  }
})

test('range comments preserve normalized old-side coordinates across native and HTTP transports', async () => {
  const { createComment } = await import('./api.js')
  const { normalizeCommentRange } = await import('../components/diff-pane/comment-annotations.js')
  const target = normalizeCommentRange('deleted.txt', {
    start: 20, end: 3, side: 'deletions', endSide: 'deletions',
  }, true).target
  const requests = []
  const previousFetch = globalThis.fetch
  try {
    globalThis.window = { webkit: { messageHandlers: { native: {
      postMessage: async (request) => { requests.push(request); return { id: 'native', target: request.target } },
    } } } }
    assert.deepEqual((await createComment('Range', null, target)).target, target)
    globalThis.window = {}
    globalThis.fetch = async (url, options) => {
      assert.equal(url, '/api/comments')
      assert.equal(options.method, 'POST')
      const request = JSON.parse(options.body)
      requests.push(request)
      return { ok: true, json: async () => ({ id: 'http', target: request.target }) }
    }
    assert.deepEqual((await createComment('Range', null, target)).target, target)
    assert.deepEqual(requests[0], requests[1])
    assert.deepEqual(target, { kind: 'line', path: 'deleted.txt', side: 'old', startLine: 3, endLine: 20 })
  } finally {
    globalThis.fetch = previousFetch
    delete globalThis.window
  }
})

for (const mode of ['ignore-aware', 'all-files']) {
  test(`text search preserves ${mode} requests and Unicode results on both transports`, async () => {
    const request = { type: 'search_text', query: '😀', mode }
    const result = { matches: [{ path: 'src/雪.txt', lineNumber: 12,
      lineText: 'a😀é', spans: [{ start: 1, end: 3 }] }], truncated: true }
    const originalFetch = globalThis.fetch
    try {
      globalThis.window = { webkit: { messageHandlers: { native: {
        postMessage(actual) {
          assert.deepEqual(actual, request)
          return Promise.resolve(result)
        },
      } } } }
      assert.deepEqual(await searchText(request.query, mode), result)
      globalThis.window = {}
      globalThis.fetch = async (url, options) => {
        assert.equal(url, '/api/search/text')
        assert.equal(options.method, 'POST')
        assert.equal(options.headers['Content-Type'], 'application/json')
        assert.deepEqual(JSON.parse(options.body), request)
        return { ok: true, json: async () => result }
      }
      const response = await searchText(request.query, mode)
      const match = response.matches[0]
      assert.equal(match.lineText.slice(match.spans[0].start, match.spans[0].end), request.query)
      assert.deepEqual(response, result)
      globalThis.fetch = async () => ({ ok: false, status: 503,
        json: async () => ({ error: { code: 'search_unavailable', message: 'Search is unavailable' } }),
      })
      await assert.rejects(searchText(request.query, mode), /Search is unavailable/)
      globalThis.window = { webkit: { messageHandlers: { native: {
        postMessage: async () => { throw new Error('Search is unavailable') },
      } } } }
      await assert.rejects(searchText(request.query, mode), /Search is unavailable/)
    } finally {
      globalThis.fetch = originalFetch
      delete globalThis.window
    }
  })
}

test('review comments have no location on native and HTTP transports', async () => {
  const { createComment } = await import('./api.js')
  const target = { kind: 'review' }
  const requests = []
  const previousFetch = globalThis.fetch
  const previousWindow = globalThis.window
  try {
    globalThis.window = { webkit: { messageHandlers: { native: {
      postMessage: async (request) => { requests.push(request); return { id: 'native', target: request.target } },
    } } } }
    assert.deepEqual((await createComment('Summary', 'CUSTOM', target)).target, target)
    globalThis.window = {}
    globalThis.fetch = async (url, options) => {
      assert.equal(url, '/api/comments')
      assert.equal(options.method, 'POST')
      const request = JSON.parse(options.body)
      requests.push(request)
      return { ok: true, json: async () => ({ id: 'http', target: request.target }) }
    }
    assert.deepEqual((await createComment('Summary', 'CUSTOM', target)).target, target)
    assert.deepEqual(requests[0], requests[1])
    assert.deepEqual(requests[0], { type: 'create_comment', body: 'Summary', commentType: 'CUSTOM', target })
  } finally {
    globalThis.fetch = previousFetch
    globalThis.window = previousWindow
  }
})

test('reload sends full selected sources through both transports', async () => {
  const originalWindow = globalThis.window
  const originalFetch = globalThis.fetch
  try {
    for (const source of [
      { kind: 'commit-range', base: 'a'.repeat(40), head: 'b'.repeat(40) },
      { kind: 'working-tree', base: 'a'.repeat(40) },
      { kind: 'pull-request', number: 123 },
    ]) {
      const request = { type: 'reload_review', source }
      globalThis.window = { webkit: { messageHandlers: { native: {
        postMessage: async (actual) => { assert.deepEqual(actual, request); return { sessionId: 2 } },
      } } } }
      assert.deepEqual(await reloadReview(source), { sessionId: 2 })
      globalThis.window = {}
      globalThis.fetch = async (url, options) => {
        assert.equal(url, '/api/review/reload')
        assert.deepEqual(JSON.parse(options.body), request)
        return { ok: true, json: async () => ({ sessionId: 3 }) }
      }
      assert.deepEqual(await reloadReview(source), { sessionId: 3 })
    }
  } finally {
    globalThis.window = originalWindow
    globalThis.fetch = originalFetch
  }
})
