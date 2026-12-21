import { screen } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { describe, expect, test } from 'vitest'
import { Going } from '../../app/javascript/components/Audit'
import { fakeClient, show } from './support/screen'

const used = (days: number) => ({
  days,
  asks: days === 7 ? 12 : 40,
  asksFromCatalog: 9,
  asksElsewhere: 2,
  asksFailed: 1,
  answerSecondsMedian: 14.2,
  answerSecondsSlowest: 131,
  searches: 60,
  searchesEmpty: 6,
  toolCalls: 120,
  toolCallsRefused: 3,
  toolCallsFailed: 2,
  toolMedianMs: 320,
  toolSlowestMs: 31_000,
  plays: 48,
  secondsPlayed: 3 * 3600,
  added: 230,
  parked: 4,
  parkedOldestAt: '2026-11-20T10:00:00Z',
  unsummarized: 12,
})

describe('how it is going', () => {
  test('the past week is summed up in sentences, and the span switches to thirty days', async () => {
    const { client, asked } = fakeClient({
      Usage: ({ days }) => ({ usage: used(Number(days)) }),
    })

    show(<Going />, client)

    const going = await screen.findByRole('region', { name: 'How it is going' })
    expect(going.textContent).toContain('The past 7 days')
    expect(going.textContent).toContain('12')
    expect(going.textContent).toContain(
      '9 answered from the catalog, 2 found nothing here, 1 failed. A typical answer took 14 s, the slowest 2 min.',
    )
    expect(going.textContent).toContain('6 found nothing.')
    expect(going.textContent).toContain(
      '3 hours of listening and watching, by everyone here.',
    )
    expect(going.textContent).toContain(
      '3 refused, 2 failed. A typical call took 320 ms, the slowest 31.0 s.',
    )
    expect(going.textContent).toContain(
      '4 files wait for a machine or a model server, the longest since',
    )
    expect(going.textContent).toContain('12 files read but never summarized.')

    await userEvent.click(screen.getByRole('button', { name: '30 days' }))

    expect(
      (await screen.findByText('The past 30 days')).textContent,
    ).toBeTruthy()
    expect(going.textContent).toContain('40')
    expect(asked.map((held) => held.variables.days)).toEqual([7, 30])
  })

  test('an empty week says so without numbers that mean nothing', async () => {
    const { client } = fakeClient({
      Usage: () => ({
        usage: {
          ...used(7),
          asks: 0,
          searches: 0,
          toolCalls: 0,
          parked: 0,
          unsummarized: 0,
          answerSecondsMedian: null,
          answerSecondsSlowest: null,
          toolMedianMs: null,
          toolSlowestMs: null,
          parkedOldestAt: null,
        },
      }),
    })

    show(<Going />, client)

    const going = await screen.findByRole('region', { name: 'How it is going' })
    expect(going.textContent).toContain('None asked.')
    expect(going.textContent).toContain('None yet.')
    expect(going.textContent).toContain('No agent called.')
    expect(going.textContent).toContain(
      'Nothing waits for a machine or a model server. 0 files read but never summarized.',
    )
  })
})
