import { Switch } from '@mantine/core'
import { type SetupDefaultFragment, SwitchDefaultDocument } from 'xixo'
import { humane } from '../plain'
import { glyphFor } from './attaching'
import { useAloud } from './Say'

export type BuiltInTool = SetupDefaultFragment

export function BuiltIn({
  tool,
  locked,
  whole,
  onOpen,
  onChanged,
}: {
  tool: BuiltInTool
  locked: boolean
  whole?: boolean
  onOpen?: () => void
  onChanged: () => void
}) {
  const change = useAloud(
    SwitchDefaultDocument,
    `${tool.name} could not be changed.`,
  )
  const Glyph = glyphFor(tool.key)
  const on = tool.state !== 'off'
  const failing = tool.state === 'failing'
  const says = failing
    ? humane(tool.checkError ?? '')
    : on && !whole
      ? tool.does
      : `${tool.does} ${tool.sends}`
  const inside = (
    <>
      <span className="line-icon">
        <Glyph size={20} />
      </span>
      <span className="line-main">
        <span className="line-name">{tool.name}</span>
        <span className="line-says">{says}</span>
      </span>
    </>
  )

  return (
    <div className="line line-tool" data-trouble={failing}>
      {onOpen ? (
        <button
          type="button"
          className="line-open"
          aria-label={`Open ${tool.name}`}
          onClick={onOpen}
        >
          {inside}
        </button>
      ) : (
        <span className="line-open">{inside}</span>
      )}
      <Switch
        aria-label={tool.name}
        checked={on}
        disabled={locked || change.loading}
        onChange={async (event) => {
          const wanted = event.currentTarget.checked
          if (await change.execute({ key: tool.key, on: wanted })) onChanged()
        }}
      />
    </div>
  )
}
