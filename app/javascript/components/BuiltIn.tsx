import { Switch } from '@mantine/core'
import type { ReactNode } from 'react'
import { Link } from 'react-router-dom'
import { type SetupDefaultFragment, SwitchDefaultDocument } from 'xixo'
import { unraised } from '../shared'
import { glyphFor } from './attaching'
import { useAloud } from './Say'

export type BuiltInTool = SetupDefaultFragment

export function BuiltIn({
  tool,
  locked,
  more,
  onChanged,
}: {
  tool: BuiltInTool
  locked: boolean
  more?: ReactNode
  onChanged: () => void
}) {
  const change = useAloud(
    SwitchDefaultDocument,
    `${tool.name} could not be changed.`,
  )
  const Glyph = glyphFor(tool.key)
  const on = tool.state !== 'off'
  const failing = tool.state === 'failing'

  return (
    <li className="rrow builtin" data-off={!on} data-failing={failing}>
      <span className="rrow-icon">
        <Glyph size={17} />
      </span>
      <div className="rrow-main">
        <div className="rrow-name">
          <h3>{tool.name}</h3>
        </div>
        <div className="rrow-says">
          {tool.does} {tool.sends}
        </div>
      </div>
      <div className="rrow-acts">
        {more}
        <Switch
          size="sm"
          aria-label={tool.name}
          checked={on}
          disabled={locked || change.loading}
          onChange={async (event) => {
            const wanted = event.currentTarget.checked
            if (await change.execute({ key: tool.key, on: wanted })) onChanged()
          }}
        />
      </div>
      {failing && (
        <div className="rrow-error">
          <Link to={`/settings/resources/${tool.resourceId}`}>Not working</Link>
          {tool.checkError ? `: ${unraised(tool.checkError)}` : ''}
        </div>
      )}
    </li>
  )
}
