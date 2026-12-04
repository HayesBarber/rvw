import assert from 'node:assert/strict'
import test from 'node:test'

import { ApplicationAction } from './application-actions.js'
import {
  attachHistoryNavigationCapture,
  historyActionForButton,
} from './history-navigation.js'

function mouseUpEvent(button) {
  return {
    button,
    preventDefaultCalls: 0,
    stopPropagationCalls: 0,
    preventDefault() {
      this.preventDefaultCalls += 1
    },
    stopPropagation() {
      this.stopPropagationCalls += 1
    },
  }
}

function createTarget() {
  let listener = null
  let options = null
  return {
    target: {
      addEventListener: (type, nextListener, nextOptions) => {
        assert.equal(type, 'mouseup')
        listener = nextListener
        options = nextOptions
      },
      removeEventListener: (type, previousListener, previousOptions) => {
        assert.equal(type, 'mouseup')
        assert.deepEqual(previousOptions, options)
        if (listener === previousListener) listener = null
      },
    },
    listener: () => listener,
  }
}

test('mouse buttons map to file history actions', () => {
  assert.equal(historyActionForButton(3), ApplicationAction.FILE_HISTORY_BACK)
  assert.equal(historyActionForButton(4), ApplicationAction.FILE_HISTORY_FORWARD)
  for (const button of [0, 1, 2, 5, -1, undefined, null]) {
    assert.equal(historyActionForButton(button), null)
  }
})

test('history mouse buttons dispatch actions and consume the event', () => {
  const target = createTarget()
  const dispatched = []
  const dispose = attachHistoryNavigationCapture({
    target: target.target,
    dispatch: (action) => dispatched.push(action),
  })

  const back = mouseUpEvent(3)
  target.listener()(back)
  const forward = mouseUpEvent(4)
  target.listener()(forward)

  assert.deepEqual(dispatched, [
    ApplicationAction.FILE_HISTORY_BACK,
    ApplicationAction.FILE_HISTORY_FORWARD,
  ])
  for (const event of [back, forward]) {
    assert.equal(event.preventDefaultCalls, 1)
    assert.equal(event.stopPropagationCalls, 1)
  }

  dispose()
  assert.equal(target.listener(), null)
})

test('other mouse buttons remain untouched', () => {
  const target = createTarget()
  const dispatched = []
  attachHistoryNavigationCapture({
    target: target.target,
    dispatch: (action) => dispatched.push(action),
  })

  for (const button of [0, 1, 2, 5]) {
    const event = mouseUpEvent(button)
    target.listener()(event)
    assert.equal(event.preventDefaultCalls, 0)
    assert.equal(event.stopPropagationCalls, 0)
  }
  assert.deepEqual(dispatched, [])
})

test('disposer only removes the installed listener', () => {
  const target = createTarget()
  const first = attachHistoryNavigationCapture({
    target: target.target,
    dispatch: () => {},
  })
  const firstListener = target.listener()
  const second = attachHistoryNavigationCapture({
    target: target.target,
    dispatch: () => {},
  })
  const secondListener = target.listener()
  assert.notEqual(firstListener, secondListener)

  first()
  assert.equal(target.listener(), secondListener)
  second()
  assert.equal(target.listener(), null)
})
