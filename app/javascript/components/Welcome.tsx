import { Button, Code, CopyButton } from '@mantine/core'
import {
  IconBook,
  IconChevronRight,
  IconDatabase,
  IconDeviceDesktop,
  IconExternalLink,
  IconFilePlus,
  IconFolderPlus,
  IconLink,
  IconPlugConnected,
} from '@tabler/icons-react'
import { type ReactNode, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import { useAdd } from './Add'
import { useUploads } from './Uploads'
import '../styles/welcome.css'

const DOCS = 'https://docs.xixo.network/'
const GUIDE = 'https://docs.xixo.network/guides/connect-an-agent/'

export function Welcome() {
  const { add } = useUploads()
  const { open } = useAdd()
  const picker = useRef<HTMLInputElement>(null)
  const folders = useRef<HTMLInputElement>(null)
  const [connecting, setConnecting] = useState(false)
  const command = `claude mcp add --transport http xixo ${window.location.origin}/mcp`

  return (
    <section className="welcome" aria-labelledby="welcome-heading">
      <h1 id="welcome-heading">Welcome</h1>

      <input
        ref={picker}
        type="file"
        multiple
        hidden
        onChange={(event) => {
          if (event.currentTarget.files) add(event.currentTarget.files)
          event.currentTarget.value = ''
        }}
      />

      <input
        ref={folders}
        type="file"
        multiple
        hidden
        {...{ webkitdirectory: '' }}
        onChange={(event) => {
          if (event.currentTarget.files) add(event.currentTarget.files)
          event.currentTarget.value = ''
        }}
      />

      <div className="welcome-add">
        <Button
          color="brand"
          size="md"
          leftSection={<IconFilePlus size={18} />}
          onClick={() => picker.current?.click()}
        >
          Choose files
        </Button>
        <Button
          variant="default"
          size="md"
          leftSection={<IconFolderPlus size={18} />}
          onClick={() => folders.current?.click()}
        >
          Choose a folder
        </Button>
        <Button
          variant="default"
          size="md"
          leftSection={<IconLink size={18} />}
          onClick={() => open()}
        >
          Add a link or a note
        </Button>
      </div>

      <ul className="welcome-rows">
        <li>
          <Link className="welcome-row" to="/settings/resources?link">
            <IconDeviceDesktop size={20} aria-hidden="true" />
            Link up a machine
            <IconChevronRight size={18} aria-hidden="true" />
          </Link>
        </li>
        <li>
          <button
            type="button"
            className="welcome-row"
            aria-expanded={connecting}
            onClick={() => setConnecting(!connecting)}
          >
            <IconPlugConnected size={20} aria-hidden="true" />
            Connect an agent
            <IconChevronRight
              size={18}
              aria-hidden="true"
              data-turned={connecting}
            />
          </button>
          {connecting && (
            <Connect command={command}>
              <a href={GUIDE} target="_blank" rel="noreferrer">
                Other clients
              </a>
            </Connect>
          )}
        </li>
        <li>
          <Link className="welcome-row" to="/settings/resources?attach=1">
            <IconDatabase size={20} aria-hidden="true" />
            Add a resource
            <IconChevronRight size={18} aria-hidden="true" />
          </Link>
        </li>
        <li>
          <a
            className="welcome-row"
            href={DOCS}
            target="_blank"
            rel="noreferrer"
          >
            <IconBook size={20} aria-hidden="true" />
            Read the docs
            <IconExternalLink size={18} aria-hidden="true" />
          </a>
        </li>
      </ul>
    </section>
  )
}

function Connect({
  command,
  children,
}: {
  command: string
  children: ReactNode
}) {
  return (
    <div className="welcome-connect">
      <Code block>{command}</Code>
      <CopyButton value={command}>
        {({ copied, copy }) => (
          <Button size="compact-sm" variant="default" onClick={copy}>
            {copied ? 'Copied' : 'Copy'}
          </Button>
        )}
      </CopyButton>
      {children}
    </div>
  )
}
