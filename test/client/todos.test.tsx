import { screen, within } from '@testing-library/react'
import userEvent from '@testing-library/user-event'
import { describe, expect, test } from 'vitest'
import { overdue, Todos } from '../../app/javascript/components/Todos'
import { fakeClient, show } from './support/screen'

const todo = (overrides: Record<string, unknown> = {}) => ({
  id: '1',
  text: 'Call the plumber',
  dueOn: null,
  done: false,
  madeBy: 'person',
  listId: '10',
  source: null,
  ...overrides,
})

const lists = () => [
  {
    id: '10',
    title: 'To do',
    inbox: true,
    openCount: 2,
    todos: [
      todo(),
      todo({
        id: '2',
        text: 'Renew the passport',
        dueOn: '2020-01-31',
        madeBy: 'xixo',
        source: { id: '77', key: 'memo.m4a', title: 'Morning memo' },
      }),
      todo({ id: '3', text: 'Book the dentist', done: true }),
    ],
  },
  {
    id: '11',
    title: 'Groceries',
    inbox: false,
    openCount: 1,
    todos: [todo({ id: '4', text: 'Milk', listId: '11', madeBy: 'xixo' })],
  },
]

describe('the To do page', () => {
  test('shows each list, where a found todo came from, and a late due date', async () => {
    const { client } = fakeClient({ TodoLists: () => ({ todoLists: lists() }) })

    show(<Todos />, client, '/todos')

    const inbox = await screen.findByRole('region', { name: 'To do' })
    expect(within(inbox).getByText('Call the plumber')).toBeTruthy()
    const found = within(inbox).getByRole('link', { name: /Morning memo/ })
    expect(found.getAttribute('href')).toBe('/items/77')
    expect(inbox.querySelector('[data-late="true"]')).toBeTruthy()

    const groceries = screen.getByRole('region', { name: 'Groceries' })
    expect(within(groceries).getByText('Milk')).toBeTruthy()
    expect(within(inbox).queryByText('Book the dentist')).toBeNull()

    await userEvent.click(screen.getByRole('button', { name: 'Done (1)' }))
    expect(screen.getByText('Book the dentist')).toBeTruthy()
  })

  test('adds a todo to a list, checks one off, and changes its due date', async () => {
    const { client, asked } = fakeClient({
      TodoLists: () => ({ todoLists: lists() }),
      AddTodo: (variables) => ({
        addTodo: {
          todo: todo({ id: '9', text: variables.text, listId: '11' }),
        },
      }),
      CheckTodo: (variables) => ({
        changeTodo: { todo: todo({ done: variables.done }) },
      }),
      ChangeTodo: (variables) => ({
        changeTodo: { todo: todo({ dueOn: variables.dueOn }) },
      }),
    })

    show(<Todos />, client, '/todos')

    const adding = await screen.findByRole('textbox', {
      name: 'Add a todo to Groceries',
    })
    await userEvent.type(adding, 'Eggs{Enter}')
    expect(asked.find((each) => each.name === 'AddTodo')?.variables).toEqual({
      text: 'Eggs',
      listId: '11',
    })

    await userEvent.click(
      screen.getByRole('checkbox', { name: 'Call the plumber, not done' }),
    )
    expect(asked.find((each) => each.name === 'CheckTodo')?.variables).toEqual({
      id: '1',
      done: true,
    })

    await userEvent.click(
      screen.getByRole('button', { name: 'Renew the passport' }),
    )
    const date = screen.getByLabelText('Due date')
    await userEvent.clear(date)
    await userEvent.click(screen.getByRole('button', { name: 'Save' }))
    expect(asked.find((each) => each.name === 'ChangeTodo')?.variables).toEqual(
      {
        id: '2',
        text: 'Renew the passport',
        dueOn: null,
        listId: null,
      },
    )
  })

  test('a todo is late only when it is open and its day has passed', () => {
    const today = new Date(2026, 11, 14, 18)

    expect(overdue(todo({ dueOn: '2026-12-13' }), today)).toBe(true)
    expect(overdue(todo({ dueOn: '2026-12-14' }), today)).toBe(false)
    expect(overdue(todo({ dueOn: '2026-12-13', done: true }), today)).toBe(
      false,
    )
    expect(overdue(todo(), today)).toBe(false)
  })
})
