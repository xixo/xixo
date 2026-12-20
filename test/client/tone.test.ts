import { describe, expect, it } from 'vitest'
import { PLAIN, toneOfPixels } from '../../app/javascript/tone'

describe('toneOfPixels', () => {
  it('keeps a bright cover dark enough for white text', () => {
    expect(toneOfPixels([255, 0, 0, 255])).toBe('rgb(107 0 0)')
  })

  it('lifts a very dark cover', () => {
    expect(toneOfPixels([0, 10, 0, 255])).toBe('rgb(0 56 0)')
  })

  it('lets a colorful part count for more than a gray one', () => {
    const mixed = toneOfPixels([128, 128, 128, 255, 0, 0, 255, 255])
    const [red, , blue] = (mixed.match(/\d+/g) ?? []).map(Number)

    expect(blue).toBeGreaterThan(red * 5)
  })

  it('falls back to gray for a black cover', () => {
    expect(toneOfPixels([0, 0, 0, 255])).toBe(PLAIN)
  })
})
