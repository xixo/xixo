import { readFileSync } from 'node:fs'
import { expect, test } from 'vitest'

test('the blur has no prefixed copy, which would make the build drop it in Chrome', () => {
  const styles = readFileSync('app/javascript/styles/xixo.css', 'utf8')

  expect(styles).toMatch(/^\s+backdrop-filter:/m)
  expect(styles).not.toContain('-webkit-backdrop-filter')
})
