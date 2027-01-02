import {
  Button,
  CopyButton,
  Modal,
  SegmentedControl,
  Switch,
  TextInput,
} from '@mantine/core'
import { IconCircleCheck } from '@tabler/icons-react'
import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import {
  ApproveLinkRequestDocument,
  DenyLinkRequestDocument,
  LinkRequestChangedDocument,
  LinkRequestsDocument,
  MachineChangedDocument,
} from 'xixo'
import { useMutation, useQuery, useSubscription } from 'xixo/react'
import {
  command,
  detected,
  FOLDERS,
  folderList,
  KEEP_CALLS,
  KEEP_MESSAGES,
  keeps,
  keepsVoiceMemos,
  SYSTEMS,
  sharing,
  systemOf,
  withKept,
  withVoiceMemos,
} from '../linkup'
import { LinkMark } from './Mark'

export interface LinkUpInfo {
  xixo: string
  systems: string[]
}

export interface LinkRequest {
  id: string
  code: string
  status: string
  hostname: string
  os?: string | null
  arch?: string | null
  folders: string[]
  writable: string[]
  remoteIp?: string | null
  expiresAt: string
  createdAt?: string
  user?: string | null
  system?: string | null
  model?: string | null
  kind?: string | null
  version?: string | null
  cpus?: number | null
  memory?: string | number | null
  disks?: {
    path: string
    total?: string | number | null
    free?: string | number | null
  }[]
  addresses?: string[]
  services?: { kind: string; port: number }[]
  battery?: boolean
  readers?: string[]
  gpus?: Gpu[]
  plan?: PlanLine[]
  sameAddress?: boolean | null
  linksAs?: string
  namedLike?: string | null
  machine?: {
    id: string
    key: string
    machine?: { connected: boolean } | null
  } | null
}

function plural(count: number, one: string, many = `${one}s`) {
  return `${count} ${count === 1 ? one : many}`
}

export function useLinkRequests(skip = false) {
  const { data, refetch } = useQuery(LinkRequestsDocument, {}, { skip })
  const changed = useSubscription(LinkRequestChangedDocument, {}, { skip })
  const machines = useSubscription(MachineChangedDocument, {}, { skip })

  useEffect(() => {
    if (changed.data || machines.data) refetch()
  }, [changed.data, machines.data, refetch])

  return {
    requests: (data?.linkRequests ?? []) as LinkRequest[],
    refetch,
  }
}

export function LinkUpDialog({
  info,
  requests,
  onClose,
  onChanged,
}: {
  info: LinkUpInfo
  requests: LinkRequest[]
  onClose: () => void
  onChanged: () => void
}) {
  const [system, setSystem] = useState(() =>
    detected(info.systems, navigator.userAgent),
  )
  const [folders, setFolders] = useState<string[] | null>(null)
  const [editing, setEditing] = useState(false)
  const shared = folders ?? FOLDERS[system] ?? []
  const line = command(info.xixo, shared)
  const offered = info.systems.filter((held) => held in SYSTEMS)

  return (
    <Modal
      opened
      onClose={onClose}
      title="Link up a machine"
      size="lg"
      padding="var(--s5)"
    >
      <div className="linkup">
        <p className="linkup-lead">
          Run this on the machine, then approve it here.
        </p>

        {offered.length > 1 && (
          <SegmentedControl
            size="xs"
            className="linkup-system"
            value={system}
            onChange={(next) => {
              setSystem(next)
              setFolders(null)
              setEditing(false)
            }}
            data={offered.map((held) => ({
              value: held,
              label: SYSTEMS[held],
            }))}
          />
        )}

        {offered.length === 0 ? (
          <p className="linkup-quiet">
            This server holds no xixo link to hand out. The server image puts
            the builds in the folder XIXO_LINK_DIR names.
          </p>
        ) : (
          <div className="linkup-line">
            <code>{line}</code>
            <CopyButton value={line}>
              {({ copied, copy }) => (
                <Button size="compact-sm" color="brand" onClick={copy}>
                  {copied ? 'Copied' : 'Copy'}
                </Button>
              )}
            </CopyButton>
          </div>
        )}

        {offered.length > 0 &&
          (editing ? (
            <div className="linkup-sharing">
              <TextInput
                size="sm"
                label="Folders it shares"
                description="Separate them with spaces. End one with :rw to let xixo write into it."
                placeholder={system === 'darwin' ? '~/Documents' : '/srv/media'}
                spellCheck={false}
                autoFocus
                value={shared.join(' ')}
                onChange={(event) =>
                  setFolders(folderList(event.currentTarget.value))
                }
              />
              {system === 'darwin' && (
                <Switch
                  size="xs"
                  className="linkup-memos"
                  label="Keep my Voice Memos"
                  description="Shares the Voice Memos app's recordings on this Mac, iPhone memos included when iCloud syncs them. macOS asks for Full Disk Access."
                  checked={keepsVoiceMemos(shared)}
                  onChange={(event) =>
                    setFolders(
                      withVoiceMemos(shared, event.currentTarget.checked),
                    )
                  }
                />
              )}
              {system === 'darwin' && (
                <Switch
                  size="xs"
                  className="linkup-memos"
                  label="Keep my Messages"
                  description="Keeps the conversations in the Messages app on this Mac, iPhone texts included when iCloud syncs them. Only you see them. macOS asks for Full Disk Access."
                  checked={keeps(shared, KEEP_MESSAGES)}
                  onChange={(event) =>
                    setFolders(
                      withKept(
                        shared,
                        KEEP_MESSAGES,
                        event.currentTarget.checked,
                      ),
                    )
                  }
                />
              )}
              {system === 'darwin' && (
                <Switch
                  size="xs"
                  className="linkup-memos"
                  label="Keep my call history"
                  description="Keeps the list of phone and FaceTime calls on this Mac. Only you see it. macOS asks for Full Disk Access."
                  checked={keeps(shared, KEEP_CALLS)}
                  onChange={(event) =>
                    setFolders(
                      withKept(shared, KEEP_CALLS, event.currentTarget.checked),
                    )
                  }
                />
              )}
            </div>
          ) : (
            <p className="linkup-quiet">
              {sharing(shared)}{' '}
              <button
                type="button"
                className="linkup-change"
                onClick={() => setEditing(true)}
              >
                Change
              </button>
            </p>
          ))}

        <Requests requests={requests} onChanged={onChanged} />
      </div>
    </Modal>
  )
}

function Requests({
  requests,
  onChanged,
}: {
  requests: LinkRequest[]
  onChanged: () => void
}) {
  if (requests.length === 0)
    return (
      <div className="linkup-wait">
        <LinkMark size={18} state="apart" />
        Waiting for a machine to ask.
      </div>
    )

  return (
    <ul className="linkup-requests">
      {requests.map((request) => (
        <li key={request.id}>
          <RequestCard request={request} onChanged={onChanged} />
        </li>
      ))}
    </ul>
  )
}

export function shortName(hostname: string) {
  return hostname.split('.')[0] || hostname
}

export function folderNames(folders: string[], writable: string[] = []) {
  return folders.map((folder) => {
    const name = folder.split('/').filter(Boolean).pop() ?? folder

    return writable.includes(folder) ? `${name} (read and write)` : name
  })
}

export function nameOf(request: LinkRequest) {
  return request.machine?.key ?? shortName(request.hostname)
}

export function RequestCard({
  request,
  onChanged,
}: {
  request: LinkRequest
  onChanged: () => void
}) {
  const about = [
    request.system ?? systemOf(request.os, request.arch),
    request.folders.length > 0
      ? `shares ${folderNames(request.folders, request.writable).join(', ')}`
      : 'shares no folders',
    request.remoteIp ? `from ${request.remoteIp}` : null,
  ].filter(Boolean)

  return (
    <div className="linkup-request" data-status={request.status}>
      <div className="linkup-request-name">
        <strong>{nameOf(request)}</strong>
        <span>{about.join(' · ')}</span>
      </div>

      <Decide request={request} onChanged={onChanged} />
    </div>
  )
}

export interface Gpu {
  maker: string
  model: string
  memory?: string | number | null
  driver: string
}

export interface PlanLine {
  key: string
  says: string
  why?: string | null
  on: boolean
  possible: boolean
}

export function PlanLines({
  lines,
  off,
  busy,
  onChange,
}: {
  lines: PlanLine[]
  off?: Set<string>
  busy?: string | null
  onChange: (key: string, on: boolean) => void
}) {
  if (lines.length === 0) return null

  return (
    <ul className="plan-lines" aria-label="What xixo does with it">
      {lines.map((line) => (
        <li key={line.key} className="plan-line" data-possible={line.possible}>
          <Switch
            size="xs"
            label={line.says}
            description={line.why ?? undefined}
            checked={line.possible && line.on && !off?.has(line.key)}
            disabled={!line.possible || busy === line.key}
            onChange={(event) =>
              onChange(line.key, event.currentTarget.checked)
            }
          />
        </li>
      ))}
    </ul>
  )
}

export function Decide({
  request,
  onChanged,
}: {
  request: LinkRequest
  onChanged: () => void
}) {
  const approve = useMutation(ApproveLinkRequestDocument)
  const deny = useMutation(DenyLinkRequestDocument)
  const [refused, setRefused] = useState<string | null>(null)
  const [off, setOff] = useState<Set<string>>(() => new Set())
  const linked = request.machine
  const connected = Boolean(linked?.machine?.connected)
  const name = nameOf(request)

  const decide = async (approving: boolean) => {
    setRefused(null)
    const { error } = approving
      ? await approve.attempt({
          id: request.id,
          off: [...off],
          code: request.code,
        })
      : await deny.attempt({ id: request.id, code: request.code })

    if (error) setRefused(error.message)
    onChanged()
  }

  const toggle = (key: string, on: boolean) => {
    setOff((held) => {
      const next = new Set(held)
      if (on) next.delete(key)
      else next.add(key)
      return next
    })
  }

  return (
    <>
      {request.status === 'pending' && (
        <>
          <div className="linkup-request-code">
            <span>Check that {name} shows this code</span>
            <code>{request.code}</code>
          </div>
          <PlanLines lines={request.plan ?? []} off={off} onChange={toggle} />
          <div className="linkup-request-acts">
            <Button
              color="brand"
              loading={approve.loading}
              onClick={() => decide(true)}
            >
              Approve
            </Button>
            <Button
              variant="subtle"
              color="gray"
              loading={deny.loading}
              onClick={() => decide(false)}
            >
              Deny
            </Button>
          </div>
        </>
      )}

      {request.status === 'denied' && (
        <p className="linkup-request-said">
          Denied. {name} cannot link up with this code.
        </p>
      )}

      {request.status !== 'pending' && request.status !== 'denied' && (
        <ol className="linkup-steps">
          <Step done>Approved</Step>
          <Step done={Boolean(linked)}>Linked up</Step>
          <Step done={connected}>Connected</Step>
        </ol>
      )}

      {connected && linked && (
        <p className="linkup-request-said">
          {name} is ready. Change what xixo does with it on{' '}
          <Link to={`/settings/resources/${linked.id}`}>its card</Link>.
        </p>
      )}

      {refused && <div className="linkup-request-refused">{refused}</div>}
    </>
  )
}

function Step({
  done = false,
  children,
}: {
  done?: boolean
  children: string
}) {
  return (
    <li data-done={done}>
      {done ? <IconCircleCheck size={18} /> : <span className="linkup-dot" />}
      {children}
    </li>
  )
}

export function AskingLine({
  requests,
  onReview,
}: {
  requests: LinkRequest[]
  onReview: () => void
}) {
  const asking = requests.filter((request) => request.status === 'pending')
  if (asking.length === 0) return null

  const named =
    asking.length === 1
      ? `${shortName(asking[0].hostname)} is asking to link up.`
      : `${plural(asking.length, 'machine')} are asking to link up.`

  return (
    <p className="linkup-asking">
      <span className="linkup-dot" />
      <span>{named}</span>
      <button type="button" onClick={onReview}>
        Review
      </button>
    </p>
  )
}
