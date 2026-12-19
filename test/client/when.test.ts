import { describe, expect, test } from 'vitest'
import { dayOf, spanOf } from '../../app/javascript/when'

function daysBack(days: number) {
  const now = new Date()

  return new Date(
    now.getFullYear(),
    now.getMonth(),
    now.getDate() - days,
    12,
  ).toISOString()
}

describe('day headings', () => {
  test('the list names each day', () => {
    expect(dayOf(daysBack(0))).toBe('Today')
    expect(dayOf(daysBack(1))).toBe('Yesterday')
    expect(dayOf(daysBack(3))).toBe(
      new Date(daysBack(3)).toLocaleDateString(undefined, { weekday: 'long' }),
    )
    expect(dayOf('2020-03-05T12:00:00')).toContain('2020')
  })

  test('the cards gather older days into a week, then months', () => {
    expect(spanOf(daysBack(1))).toBe('Yesterday')
    expect(spanOf(daysBack(2))).toBe('This week')
    expect(spanOf(daysBack(6))).toBe('This week')
    expect(spanOf('2020-03-05T12:00:00')).toBe('March 2020')
  })
})
