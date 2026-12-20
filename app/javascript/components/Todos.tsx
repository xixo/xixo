import { Button, Loader, Menu, Select, TextInput } from '@mantine/core'
import {
  IconCalendar,
  IconCheck,
  IconDots,
  IconListCheck,
  IconPlaylistAdd,
  IconPlus,
  IconSparkles,
} from '@tabler/icons-react'
import { type FormEvent, useEffect, useRef, useState } from 'react'
import { Link, useLocation } from 'react-router-dom'
import {
  AddTodoDocument,
  ChangeTodoDocument,
  CheckTodoDocument,
  RemoveTodoDocument,
  RemoveTodoListDocument,
  SaveTodoListDocument,
  type TodoFieldsFragment,
  TodoListsDocument,
} from 'xixo'
import { useMutation, useQuery } from 'xixo/react'
import { useTitle } from '../hooks/useTitle'
import { Failed } from './Failed'
import { Nothing } from './Grouped'
import { useSay } from './Say'

type Todo = TodoFieldsFragment
type List = { id: string; title: string; inbox: boolean; todos: Todo[] }

export function day(on: string) {
  const [year, month, date] = on.split('-').map(Number)

  return new Date(year, month - 1, date)
}

export function overdue(todo: Todo, today = new Date()) {
  if (!todo.dueOn || todo.done) return false

  const start = new Date(today.getFullYear(), today.getMonth(), today.getDate())

  return day(todo.dueOn) < start
}

function shown(on: string) {
  return day(on).toLocaleDateString(undefined, {
    weekday: 'short',
    month: 'short',
    day: 'numeric',
  })
}

export function Todos() {
  useTitle('To do')

  const { data, error, loading, refetch } = useQuery(TodoListsDocument)
  const [making, setMaking] = useState(false)
  const [showingDone, setShowingDone] = useState(false)
  const lists: List[] = (data?.todoLists ?? []).map((list) => ({
    ...list,
    todos: [...list.todos],
  }))
  const done = lists.flatMap((list) => list.todos.filter((todo) => todo.done))
  const lone = lists.length === 1 && lists[0].inbox

  return (
    <div className="todos">
      {error && <Failed error={error} retry={refetch} />}
      {loading && !data && <Loader size="sm" />}

      {data && lists.length === 0 && (
        <section className="todo-list" aria-label="To do">
          <Adding list={null} added={refetch} />
          <Nothing icon={IconListCheck} title="Nothing to do">
            xixo also adds the tasks it finds in your notes and voice memos.
          </Nothing>
        </section>
      )}

      {lists.map((list) => (
        <ListSection
          key={list.id}
          list={list}
          lists={lists}
          titled={!lone}
          changed={refetch}
        />
      ))}

      {done.length > 0 && (
        <section className="todo-done" aria-label="Done">
          <button
            type="button"
            className="todo-done-toggle"
            aria-expanded={showingDone}
            onClick={() => setShowingDone((was) => !was)}
          >
            Done ({done.length})
          </button>
          {showingDone && (
            <ul className="todo-rows">
              {done.map((todo) => (
                <Row
                  key={todo.id}
                  todo={todo}
                  lists={lists}
                  changed={refetch}
                />
              ))}
            </ul>
          )}
        </section>
      )}

      {making ? (
        <Naming
          label="New list"
          start=""
          done={() => setMaking(false)}
          saved={refetch}
        />
      ) : (
        <button
          type="button"
          className="token-act todos-make"
          onClick={() => setMaking(true)}
        >
          <IconPlaylistAdd size={20} />
          Make a list
        </button>
      )}
    </div>
  )
}

function ListSection({
  list,
  lists,
  titled,
  changed,
}: {
  list: List
  lists: List[]
  titled: boolean
  changed: () => void
}) {
  const say = useSay()
  const { attempt: remove } = useMutation(RemoveTodoListDocument)
  const [renaming, setRenaming] = useState(false)
  const open = list.todos.filter((todo) => !todo.done)
  const heading = `todo-list-${list.id}`

  return (
    <section className="todo-list" aria-labelledby={heading}>
      <div className="todo-list-head" data-hidden={!titled}>
        <h2 id={heading} className="todo-list-title">
          {list.title}
        </h2>
        {!list.inbox && (
          <Menu position="bottom-end" withinPortal>
            <Menu.Target>
              <button
                type="button"
                className="todo-list-menu"
                aria-label={`${list.title} options`}
              >
                <IconDots size={16} />
              </button>
            </Menu.Target>
            <Menu.Dropdown>
              <Menu.Item onClick={() => setRenaming(true)}>Rename</Menu.Item>
              <Menu.Item
                color="red"
                onClick={async () => {
                  const { error } = await remove({ id: list.id })
                  if (error) say({ text: error.message, wrong: true })
                  else say({ text: `${list.title} is deleted.` })
                  changed()
                }}
              >
                Delete the list
              </Menu.Item>
            </Menu.Dropdown>
          </Menu>
        )}
      </div>

      {renaming && (
        <Naming
          label="Title"
          id={list.id}
          start={list.title}
          done={() => setRenaming(false)}
          saved={changed}
        />
      )}

      <ul className="todo-rows">
        {open.map((todo) => (
          <Row key={todo.id} todo={todo} lists={lists} changed={changed} />
        ))}
      </ul>

      <Adding list={list} added={changed} />

      {list.inbox && open.length === 0 && (
        <Nothing icon={IconListCheck} title="Nothing to do">
          xixo also adds the tasks it finds in your notes and voice memos.
        </Nothing>
      )}
    </section>
  )
}

function Row({
  todo,
  lists,
  changed,
}: {
  todo: Todo
  lists: List[]
  changed: () => void
}) {
  const say = useSay()
  const { attempt: check } = useMutation(CheckTodoDocument)
  const [editing, setEditing] = useState(false)
  const [checked, setChecked] = useState(todo.done)

  if (editing) {
    return (
      <li className="todo-row">
        <Editing
          todo={todo}
          lists={lists}
          done={() => setEditing(false)}
          saved={changed}
        />
      </li>
    )
  }

  return (
    <li className="todo-row" data-done={checked}>
      <span className="todo-check">
        <input
          type="checkbox"
          checked={checked}
          aria-label={`${todo.text}, ${checked ? 'done' : 'not done'}`}
          onChange={async () => {
            setChecked(!checked)
            const { error } = await check({ id: todo.id, done: !checked })
            if (error) {
              setChecked(checked)
              say({ text: error.message, wrong: true })
            }
            changed()
          }}
        />
        {checked && (
          <IconCheck
            className="todo-check-mark"
            size={13}
            stroke={3}
            aria-hidden
          />
        )}
      </span>

      <div className="todo-copy">
        <button
          type="button"
          className="todo-text"
          onClick={() => setEditing(true)}
        >
          {todo.text}
        </button>

        {(todo.dueOn || todo.source) && (
          <div className="todo-meta">
            {todo.dueOn && (
              <span className="todo-due" data-late={overdue(todo)}>
                <IconCalendar size={12} />
                {shown(todo.dueOn)}
              </span>
            )}
            {todo.source && (
              <Link to={`/items/${todo.source.id}`} className="todo-source">
                {todo.madeBy === 'xixo' && <IconSparkles size={12} />}
                {todo.source.title ?? todo.source.key}
              </Link>
            )}
          </div>
        )}
      </div>
    </li>
  )
}

function Adding({ list, added }: { list: List | null; added: () => void }) {
  const say = useSay()
  const { attempt } = useMutation(AddTodoDocument)
  const [text, setText] = useState('')
  const box = useRef<HTMLInputElement>(null)
  const { state } = useLocation()
  const wanted = (state as { adding?: number } | null)?.adding
  const first = !list || list.inbox

  useEffect(() => {
    if (wanted && first) box.current?.focus()
  }, [wanted, first])

  const add = async (event: FormEvent) => {
    event.preventDefault()
    const given = text.trim()
    if (!given) return

    setText('')
    const { error } = await attempt({ text: given, listId: list?.id ?? null })
    if (error) {
      setText(given)
      say({ text: error.message, wrong: true })
    }
    added()
  }

  return (
    <form className="todo-add" onSubmit={add}>
      <IconPlus size={16} />
      <input
        ref={box}
        value={text}
        onChange={(event) => setText(event.currentTarget.value)}
        placeholder="Add a todo"
        aria-label={list ? `Add a todo to ${list.title}` : 'Add a todo'}
      />
    </form>
  )
}

function Editing({
  todo,
  lists,
  done,
  saved,
}: {
  todo: Todo
  lists: List[]
  done: () => void
  saved: () => void
}) {
  const say = useSay()
  const { attempt: change, loading } = useMutation(ChangeTodoDocument)
  const { attempt: remove } = useMutation(RemoveTodoDocument)
  const [text, setText] = useState(todo.text)
  const [due, setDue] = useState(todo.dueOn ?? '')
  const [listId, setListId] = useState(todo.listId)

  const save = async (event: FormEvent) => {
    event.preventDefault()
    if (!text.trim()) return

    const { error } = await change({
      id: todo.id,
      text: text.trim(),
      dueOn: due || null,
      listId: listId === todo.listId ? null : listId,
    })
    if (error) {
      say({ text: error.message, wrong: true })
      return
    }
    done()
    saved()
  }

  return (
    <form className="todo-edit" onSubmit={save}>
      <TextInput
        label="What to do"
        value={text}
        onChange={(event) => setText(event.currentTarget.value)}
        autoFocus
      />
      <div className="todo-edit-line">
        <TextInput
          type="date"
          label="Due date"
          value={due}
          onChange={(event) => setDue(event.currentTarget.value)}
        />
        <Select
          label="List"
          value={listId}
          allowDeselect={false}
          onChange={(value) => value && setListId(value)}
          data={lists.map((list) => ({ value: list.id, label: list.title }))}
        />
      </div>
      <div className="todo-edit-actions">
        <Button type="submit" size="xs" loading={loading}>
          Save
        </Button>
        <Button size="xs" variant="default" onClick={done}>
          Cancel
        </Button>
        <Button
          size="xs"
          variant="subtle"
          color="red"
          ml="auto"
          onClick={async () => {
            const { error } = await remove({ id: todo.id })
            if (error) say({ text: error.message, wrong: true })
            done()
            saved()
          }}
        >
          Delete the todo
        </Button>
      </div>
    </form>
  )
}

function Naming({
  label,
  id,
  start,
  done,
  saved,
}: {
  label: string
  id?: string
  start: string
  done: () => void
  saved: () => void
}) {
  const say = useSay()
  const { attempt, loading } = useMutation(SaveTodoListDocument)
  const [title, setTitle] = useState(start)

  const save = async (event: FormEvent) => {
    event.preventDefault()
    if (!title.trim()) return

    const { error } = await attempt({ id: id ?? null, title: title.trim() })
    if (error) {
      say({ text: error.message, wrong: true })
      return
    }
    done()
    saved()
  }

  return (
    <form className="todo-naming" onSubmit={save}>
      <TextInput
        label={label}
        placeholder="Groceries"
        value={title}
        onChange={(event) => setTitle(event.currentTarget.value)}
        autoFocus
      />
      <Button type="submit" size="xs" loading={loading}>
        Save
      </Button>
      <Button size="xs" variant="default" onClick={done}>
        Cancel
      </Button>
    </form>
  )
}
