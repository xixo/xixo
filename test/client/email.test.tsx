import { MantineProvider } from '@mantine/core'
import { render, screen } from '@testing-library/react'
import { MemoryRouter } from 'react-router-dom'
import { describe, expect, test } from 'vitest'
import { initialsOf } from '../../app/javascript/components/EmailRow'
import { type Row, Rows } from '../../app/javascript/components/Rows'
import { theme } from '../../app/javascript/theme'

const email = (over: Partial<NonNullable<Row['email']>> = {}) => ({
  sender: 'Ash Park',
  senderAddress: 'ash@example.invalid',
  subject: 'Roof',
  sentAt: '2026-03-17T10:00:00Z',
  opening: 'Thursday works.',
  attachments: 2,
  messages: 3,
  bulk: false,
  ...over,
})

const row = (over: Partial<Row> = {}): Row => ({
  id: '7',
  type: 'xixo:file',
  key: 'roof.eml',
  title: 'roof.eml',
  mime: 'message/rfc822',
  summary: null,
  thumbnailUrl: null,
  staged: false,
  analyzedAt: '2026-12-20T10:00:00Z',
  unsummarized: null,
  createdAt: '2026-12-20T10:00:00Z',
  parent: null,
  email: email(),
  ...over,
})

function shown(rows: Row[], view: 'list' | 'cards', sent = false) {
  render(
    <MantineProvider theme={theme} env="test">
      <MemoryRouter>
        <Rows rows={rows} view={view} days sent={sent} bundled={sent} />
      </MemoryRouter>
    </MantineProvider>,
  )
}

describe('email rows', () => {
  for (const view of ['list', 'cards'] as const) {
    test(`the ${view} shows who sent it, what about, and its first words`, () => {
      shown([row()], view)

      expect(screen.getByText('Ash Park')).toBeTruthy()
      expect(screen.getByText('Roof')).toBeTruthy()
      expect(screen.getByText('Thursday works.')).toBeTruthy()
      expect(screen.getByTitle('2 attachments')).toBeTruthy()
      expect(screen.getByTitle('3 messages in the thread')).toBeTruthy()
      expect(screen.queryByText('roof.eml')).toBeNull()
      expect(document.querySelector('time')?.getAttribute('dateTime')).toBe(
        '2026-03-17T10:00:00Z',
      )
    })
  }

  test('bulk mail from one sender is one line under the personal mail of its day', () => {
    const at = '2024-03-01T12:00:00Z'
    const news = (id: string, subject: string) =>
      row({
        id,
        email: email({
          sender: 'Shop',
          senderAddress: 'News@example.invalid',
          subject,
          sentAt: at,
          bulk: true,
        }),
      })
    shown(
      [
        news('1', 'Sale'),
        row({ id: '2', email: email({ sentAt: at }) }),
        news('3', 'Last day'),
      ],
      'list',
      true,
    )

    const links = screen.getAllByRole('link')
    expect(links).toHaveLength(2)
    expect(links[0].textContent).toContain('Ash Park')
    expect(links[1].getAttribute('href')).toBe('/email/news%40example.invalid')
    expect(links[1].textContent).toContain('Sale')
    expect(links[1].textContent).toContain('Last day')
    expect(links[1].textContent).toContain('2')
  })

  test('a list that is not bundled keeps each bulk message on its own line', () => {
    const bulk = (id: string) =>
      row({ id, email: email({ sentAt: '2024-03-01T12:00:00Z', bulk: true }) })

    render(
      <MantineProvider>
        <MemoryRouter>
          <Rows rows={[bulk('1'), bulk('2')]} view="list" days sent />
        </MemoryRouter>
      </MantineProvider>,
    )

    expect(screen.getAllByRole('link')).toHaveLength(2)
    expect(document.querySelector('.email-bundled')).toBeNull()
  })

  test('the last day stays unbundled while more mail is still to load', () => {
    const bulk = (id: string, at: string) =>
      row({ id, email: email({ sentAt: at, bulk: true }) })

    render(
      <MantineProvider>
        <MemoryRouter>
          <Rows
            rows={[
              bulk('1', '2024-03-02T12:00:00Z'),
              bulk('2', '2024-03-02T12:00:00Z'),
              bulk('3', '2024-03-01T12:00:00Z'),
              bulk('4', '2024-03-01T12:00:00Z'),
            ]}
            view="list"
            days
            sent
            bundled
            more
          />
        </MemoryRouter>
      </MantineProvider>,
    )

    expect(screen.getAllByRole('link')).toHaveLength(3)
    expect(document.querySelectorAll('.email-bundled')).toHaveLength(1)
  })

  test('email shown as cards gets an email card', () => {
    shown([row()], 'cards')

    expect(document.querySelector('.tile')).toBeNull()
    expect(document.querySelector('.mail-card')).toBeTruthy()
  })

  test('an email among cards has a card of its own kind, under the other cards', () => {
    shown([row(), row({ id: '8', email: null, mime: 'text/plain' })], 'cards')

    expect(document.querySelectorAll('.tile')).toHaveLength(1)
    expect(document.querySelectorAll('.mail-card')).toHaveLength(1)
    expect(document.querySelector('.mail-card')?.textContent).toContain(
      'Ash Park',
    )
  })

  test('a page of only email is grouped by the day each was sent', () => {
    const added = new Date().toISOString()
    shown(
      [
        row({
          id: '1',
          createdAt: added,
          email: email({ sentAt: '2024-03-01T12:00:00Z' }),
        }),
        row({
          id: '2',
          createdAt: added,
          email: email({ sentAt: '2024-02-01T12:00:00Z' }),
        }),
      ],
      'list',
      true,
    )

    expect(screen.queryByRole('heading', { name: 'Today' })).toBeNull()
    expect(screen.getAllByRole('heading')).toHaveLength(2)
  })

  test('a summary comes before the first words', () => {
    shown([row({ summary: 'Ash can do Thursday.' })], 'list')

    expect(screen.getByText('Ash can do Thursday.')).toBeTruthy()
    expect(screen.queryByText('Thursday works.')).toBeNull()
  })

  test('an email with no name, subject, or text is still clear', () => {
    shown(
      [
        row({
          email: email({
            sender: null,
            senderAddress: null,
            subject: null,
            opening: null,
            sentAt: null,
            attachments: 0,
            messages: 1,
          }),
        }),
      ],
      'list',
    )

    expect(screen.getByText('Unknown sender')).toBeTruthy()
    expect(screen.getByText('No subject')).toBeTruthy()
    expect(screen.getByText('?')).toBeTruthy()
    expect(screen.queryByTitle(/attachment/)).toBeNull()
  })

  test('initials come from the name, or from the address', () => {
    expect(initialsOf(email())).toBe('AP')
    expect(initialsOf(email({ sender: null }))).toBe('A')
    expect(
      initialsOf(
        email({ sender: null, senderAddress: 'bea.lin@example.invalid' }),
      ),
    ).toBe('BL')
  })

  test('other files keep their own row', () => {
    shown(
      [
        row({
          mime: 'application/pdf',
          key: 'lease.pdf',
          title: 'lease.pdf',
          email: null,
        }),
      ],
      'list',
    )

    expect(screen.getByText('lease.pdf')).toBeTruthy()
    expect(screen.queryByText('No subject')).toBeNull()
  })
})

describe('the email page', () => {
  const senders = [
    ['Ash Park', 'ash@example.invalid', 12],
    ['Bea Lund', 'bea@example.invalid', 3],
    [null, 'cy@example.invalid', 1],
  ].map(([name, address, messages]) => ({
    name,
    address,
    messages,
    latestAt: '2026-12-20T10:00:00Z',
  }))

  test('people who wrote last lead to their own page, and senders can be listed', async () => {
    const { Mail, SenderPage, useSenders } = await import(
      '../../app/javascript/components/Email'
    )
    const Shelf = () => <Mail senders={useSenders(true)} />
    const { fakeClient, page, show } = await import('./support/screen')
    const { Route, Routes } = await import('react-router-dom')
    const { fireEvent, waitFor } = await import('@testing-library/react')
    const { client, asked } = fakeClient({
      Senders: () => ({ senders }),
      FromSender: () => ({ feeds: page([row()]) }),
    })

    show(
      <Routes>
        <Route path="/" element={<Shelf />} />
        <Route path="/email/:address" element={<SenderPage />} />
      </Routes>,
      client,
    )

    expect(await screen.findByRole('heading', { name: 'People' })).toBeTruthy()
    expect(screen.queryByText('bea@example.invalid')).toBeNull()

    fireEvent.click(screen.getByRole('button', { name: 'Senders' }))
    expect(screen.getByText('bea@example.invalid')).toBeTruthy()
    expect(screen.getByText('12')).toBeTruthy()

    fireEvent.click(screen.getAllByRole('link', { name: /Ash Park/ })[0])
    expect(
      await screen.findByRole('heading', { name: 'Ash Park', level: 1 }),
    ).toBeTruthy()
    expect(screen.getByText('1 message')).toBeTruthy()
    await waitFor(() =>
      expect(asked.at(-1)).toMatchObject({
        name: 'FromSender',
        variables: { sender: 'ash@example.invalid' },
      }),
    )
  })

  test('one address always gets the same color', async () => {
    const { shadeOf } = await import('../../app/javascript/components/EmailRow')

    expect(shadeOf('Ash@Example.invalid')).toBe(shadeOf('ash@example.invalid'))
    expect(shadeOf('ash@example.invalid')).toBeLessThan(10)
  })
})
