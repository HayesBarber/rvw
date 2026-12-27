import { parseDiffFromFile, processFile } from '@pierre/diffs'

import { getFile, getFileDiff } from './api.js'

export const FILE_CACHE_CAPACITY = 20
export const FILE_WARM_RADIUS = 2

function parseReviewedDiff(file, parseDiff) {
  const { oldFile, newFile, patchHunks } = file.content
  if (!patchHunks) return parseDiff(oldFile, newFile)

  // The response already provides the canonical paths, including any rename.
  const patch = processFile(`--- old\n+++ new\n${patchHunks}`, { oldFile, newFile, throwOnError: true })
  patch.name = newFile.name
  if (oldFile.name !== newFile.name) {
    patch.prevName = oldFile.name
    patch.type = 'rename-changed'
  } else {
    delete patch.prevName
  }
  if (newFile.lang) patch.lang = newFile.lang
  return patch
}

function prepareReviewedDiff(file, parseDiff) {
  const parsedDiff = parseReviewedDiff(file, parseDiff)
  const { oldFile, newFile } = file.content
  if (!oldFile?.contents || !newFile || parsedDiff.hunks.length) return { ...file, parsedDiff }

  // Pierre needs one context row to expand an otherwise empty rename.
  const firstLine = oldFile.contents.split('\n', 1)[0]
  const context = processFile(`--- old\n+++ new\n@@ -1 +1 @@\n ${firstLine}\n`, { oldFile, newFile, throwOnError: true })
  return { ...file, parsedDiff, searchContextDiff: { ...context, type: parsedDiff.type, name: parsedDiff.name, prevName: parsedDiff.prevName } }
}

// Match navigation order, nearest first, without wrapping at either end.
export function nearbyFilePaths(paths, selected) {
  const index = paths.indexOf(selected)
  if (index < 0) return []
  const nearby = []
  for (let distance = 1; distance <= FILE_WARM_RADIUS; distance++) {
    if (index + distance < paths.length) nearby.push(paths[index + distance])
    if (index - distance >= 0) nearby.push(paths[index - distance])
  }
  return nearby
}

function scheduleIdle(callback) {
  if (typeof requestIdleCallback === 'function') {
    const id = requestIdleCallback(callback)
    return () => cancelIdleCallback(id)
  }
  const id = setTimeout(callback, 50)
  return () => clearTimeout(id)
}

export function createReviewFileCache({
  capacity = FILE_CACHE_CAPACITY,
  fetchFile = getFile,
  fetchDiff = getFileDiff,
  parseDiff = parseDiffFromFile,
  schedule = scheduleIdle,
} = {}) {
  if (!Number.isInteger(capacity) || capacity < 1) throw new Error('Invalid file cache capacity')
  const entries = new Map()
  const pending = new Map()
  let snapshot = null
  let epoch = 0
  let selectedKey = null
  let wanted = new Set()
  let queue = []
  let cancelScheduled = null
  // Keep the physical slot occupied across invalidation until the request ends.
  let warming = false
  const keyFor = ({ changed, path }) => JSON.stringify([changed === true, path])

  function stopWarming() {
    cancelScheduled?.()
    cancelScheduled = null
    queue = []
    wanted = new Set()
  }

  function invalidate() {
    stopWarming()
    entries.clear()
    snapshot = null
    selectedKey = null
    epoch++
    for (const job of pending.values()) job.resume?.()
    pending.clear()
  }

  function ensureSnapshot({ diffId, generation = 0 }) {
    const next = JSON.stringify([diffId, generation])
    if (snapshot !== next) {
      invalidate()
      snapshot = next
    }
  }

  function pump() {
    if (warming || cancelScheduled || !queue.length || pending.has(selectedKey)) return
    cancelScheduled = schedule(() => {
      cancelScheduled = null
      if (pending.has(selectedKey)) return
      const input = queue.shift()
      if (!input) return
      const key = keyFor(input)
      if (entries.has(key) || pending.has(key)) { pump(); return }
      warming = true
      get(input, true).catch(() => {
        // Speculative failures are silent. An active selection can retry.
      }).finally(() => { warming = false; pump() })
    })
  }

  function warm(input, paths, changedPaths) {
    ensureSnapshot(input)
    stopWarming()
    queue = nearbyFilePaths(paths, input.path).slice(0, capacity - 1)
      .map((path) => ({ ...input, path, changed: changedPaths.has(path) }))
    wanted = new Set(queue.map(keyFor))
    pump()
  }

  async function get(input, speculative = false) {
    const key = keyFor(input)
    if (!speculative) selectedKey = key
    if (entries.has(key)) {
      const file = entries.get(key)
      entries.delete(key)
      entries.set(key, file)
      return { ...file }
    }
    let job = pending.get(key)
    if (job) {
      if (!speculative) { job.active = true; job.resume?.() }
    } else {
      const currentEpoch = epoch
      job = { active: !speculative, resume: null }
      const valid = () => epoch === currentEpoch && (job.active || wanted.has(key))
      job.promise = (async () => {
        const file = input.changed
          ? await fetchDiff(input.diffId, input.path)
          : await fetchFile(input.path)
        if (!valid()) return null
        if (!job.active && file.content.kind === 'diff') {
          await new Promise((resolve) => {
            const cancel = schedule(() => { job.resume = null; resolve() })
            job.resume = () => { cancel(); job.resume = null; resolve() }
          })
        }
        if (!valid()) return null
        const prepared = file.content.kind === 'diff'
          ? prepareReviewedDiff(file, parseDiff)
          : file
        if (file.content.kind !== 'unavailable') {
          entries.set(key, prepared)
          if (entries.size > capacity) {
            // The selected entry is protected even while another load finishes.
            const victim = [...entries.keys()].find((candidate) => candidate !== selectedKey)
            entries.delete(victim)
          }
        }
        return prepared
      })().finally(() => {
        if (pending.get(key) === job) pending.delete(key)
        pump()
      })
      pending.set(key, job)
    }
    const file = await job.promise
    return file ? { ...file } : null
  }

  function load(input) {
    ensureSnapshot(input)
    // Cancel old queued work immediately, before the warming effect runs.
    if (selectedKey !== keyFor(input)) stopWarming()
    return get(input)
  }

  return { load, warm, stopWarming, invalidate }
}
