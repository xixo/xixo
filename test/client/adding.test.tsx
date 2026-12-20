import { fireEvent, screen, waitFor } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { describe, expect, test } from 'vitest'
import {
  AddPanel,
  AddProvider,
  useAdd,
} from '../../app/javascript/components/Add'
import { UploadsProvider } from '../../app/javascript/components/Uploads'
import { fakeClient, show } from './support/screen'

function Opened() {
  const { opened, open } = useAdd()

  return opened ? (
    <AddPanel />
  ) : (
    <button type="button" onClick={() => open()}>
      Open
    </button>
  )
}

async function adding(answers = {}) {
  const fake = fakeClient(answers)

  show(
    <UploadsProvider>
      <AddProvider>
        <Opened />
      </AddProvider>
    </UploadsProvider>,
    fake.client,
  )
  await userEvent.click(screen.getByRole('button', { name: 'Open' }))

  return fake
}

describe('Add', () => {
  test('lists one row for each thing to add, with a way to see what is there', async () => {
    await adding()

    for (const name of [
      'Ask xixo',
      'Add a todo',
      'Choose photos',
      'Choose files',
      'Choose a folder',
      'Add a note',
      'Keep a link',
      'Add a resource',
    ])
      expect(screen.getByRole('button', { name })).toBeTruthy()
    expect(
      screen.getByRole('link', { name: 'Open Notes' }).getAttribute('href'),
    ).toBe('/?type=note')
    expect(
      screen.getByRole('link', { name: 'Open Resources' }).getAttribute('href'),
    ).toBe('/settings/resources')
    expect(
      screen.getByRole('link', { name: 'Open Asks' }).getAttribute('href'),
    ).toBe('/asks')
  })

  test('a note is written in the same panel, and Back returns to the rows', async () => {
    const { asked } = await adding({
      AddNote: () => ({
        addNote: { feed: { id: '5', key: 'tea', title: 'Tea' } },
      }),
    })

    await userEvent.click(screen.getByRole('button', { name: 'Keep a link' }))
    expect(screen.getByRole('textbox', { name: 'Link' })).toBeTruthy()
    await userEvent.click(screen.getByRole('button', { name: 'Back' }))
    await userEvent.click(screen.getByRole('button', { name: 'Add a note' }))

    const keep = screen.getByRole('button', {
      name: 'Keep',
    }) as HTMLButtonElement
    expect(keep.disabled).toBe(true)
    fireEvent.change(screen.getByRole('textbox', { name: 'Note' }), {
      target: { value: 'Buy tea' },
    })
    await userEvent.click(keep)

    await waitFor(() =>
      expect(asked.map((ask) => ask.name)).toContain('AddNote'),
    )
    expect(await screen.findByText('Tea is kept.')).toBeTruthy()
  })

  test('a draft note is still there after looking at Keep a link', async () => {
    const { asked } = await adding({
      AddNote: () => ({
        addNote: { feed: { id: '5', key: 'tea', title: 'Tea' } },
      }),
    })
    const press = (name: string) =>
      userEvent.click(screen.getByRole('button', { name }))

    await press('Add a note')
    await userEvent.type(screen.getByRole('textbox', { name: 'Title' }), 'Tea')
    await userEvent.type(
      screen.getByRole('textbox', { name: 'Note' }),
      'Buy green tea',
    )
    expect(screen.getByText('3 words')).toBeTruthy()
    await press('Back')
    await press('Keep a link')
    expect(
      (screen.getByRole('textbox', { name: 'Link' }) as HTMLInputElement).value,
    ).toBe('')
    await press('Back')
    await press('Add a note')
    await press('Keep')

    await waitFor(() =>
      expect(
        asked.find((ask) => ask.name === 'AddNote')?.variables,
      ).toMatchObject({ title: 'Tea', body: 'Buy green tea' }),
    )
  })
})
