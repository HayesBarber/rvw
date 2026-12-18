import { normalizedCount } from '../utils/normalized-count.js'

function lowerBound(length, before) {
  let low = 0
  let high = length
  while (low < high) {
    const middle = Math.floor((low + high) / 2)
    if (before(middle)) low = middle + 1
    else high = middle
  }
  return low
}

export function activeFileMatch({ groups, index }) {
  if (index < 0) return null
  const group = groups[lowerBound(groups.length, (i) => groups[i].endIndex <= index)]
  if (!group) return null
  return { lineNumber: group.lineNumber, side: group.side, span: group.spans[index - group.firstIndex] }
}

export function createFileSearchRequest({ search, position, delay = 120 }) {
  let state = { query: '', status: 'idle', groups: [], count: 0, index: -1, hasMatched: false }
  let generation = 0
  let timer
  const listeners = new Set()
  const publish = (next) => {
    state = next
    for (const listener of listeners) listener()
  }
  const cancel = () => {
    generation++
    clearTimeout(timer)
  }

  function update(query, anchor, editing = false) {
    cancel()
    const request = generation
    publish({ ...state, query, anchor, status: query && !editing ? 'loading' : 'idle', groups: [], count: 0, index: -1 })
    if (!query || editing) return
    timer = setTimeout(async () => {
      try {
        const { matches, count } = await search(query)
        if (request !== generation) return
        let endIndex = 0
        const groups = matches.map((match) => {
          const firstIndex = endIndex
          endIndex += match.spans.length
          return { ...match, firstIndex, endIndex }
        })
        const first = lowerBound(groups.length, (i) => position(groups[i]) < anchor)
        const index = (groups[first] ?? groups[0])?.firstIndex ?? -1
        publish({ ...state, status: 'success', groups, count, index, hasMatched: state.hasMatched || count > 0 })
      } catch (error) {
        if (request !== generation) return
        publish({ ...state, status: 'error', error: error.message })
      }
    }, delay)
  }

  return {
    getSnapshot: () => state,
    subscribe: (listener) => {
      listeners.add(listener)
      return () => listeners.delete(listener)
    },
    update,
    cancel,
    resume: () => {
      if (state.status === 'loading') update(state.query, state.anchor)
    },
    move(direction, count) {
      if (state.index < 0) return false
      const step = normalizedCount(count) % state.count
      const index = (state.index + direction * step + state.count) % state.count
      publish({ ...state, index })
      return true
    },
  }
}
