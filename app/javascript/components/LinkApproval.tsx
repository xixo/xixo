import { Button, Loader } from '@mantine/core'
import { type ReactNode, useEffect, useState } from 'react'
import { Link, useParams } from 'react-router-dom'
import {
  ApproveLinkRequestDocument,
  DenyLinkRequestDocument,
  LinkRequestChangedDocument,
  LinkRequestDocument,
  MachineChangedDocument,
} from 'xixo'
import { useMutation, useQuery, useSubscription } from 'xixo/react'
import { useTitle } from '../hooks/useTitle'
import { systemOf } from '../linkup'
import { sized } from '../plain'
import { ago } from '../when'
import { Failed } from './Failed'
import { type Gpu, type LinkRequest, nameOf, PlanLines } from './LinkUp'
import '../styles/approval.css'

const SERVICES: Record<string, string> = {
  ollama: 'Ollama',
  lmstudio: 'LM Studio',
}

export function gpuSaid(gpu: Gpu) {
  const named = gpu.model || `${gpu.maker} GPU`
  const size = sized(gpu.memory)
  const driver =
    gpu.driver === ''
      ? 'no driver'
      : gpu.driver === 'built in'
        ? null
        : `driver ${gpu.driver}`

  return [named, size, driver].filter(Boolean).join(', ')
}

export function titleFor(request: LinkRequest | null) {
  if (!request) return 'Approve a machine'

  const name = nameOf(request)
  if (request.status === 'linked') return `${name} is linked up`
  if (request.status === 'denied') return `${name} was denied`

  return `Approve ${name}`
}

export function LinkApproval() {
  const { code = '' } = useParams()
  const { data, loading, error, refetch } = useQuery(LinkRequestDocument, {
    code,
  })
  const administrator = data?.administrator ?? false
  const request = (data?.linkRequest ?? null) as LinkRequest | null
  const changed = useSubscription(
    LinkRequestChangedDocument,
    {},
    { skip: !administrator },
  )
  const machines = useSubscription(
    MachineChangedDocument,
    {},
    { skip: !administrator },
  )

  useTitle(titleFor(request))

  useEffect(() => {
    if (changed.data || machines.data) refetch()
  }, [changed.data, machines.data, refetch])

  const settling =
    !administrator &&
    request != null &&
    request.status !== 'denied' &&
    !request.machine?.machine?.connected

  useEffect(() => {
    if (!settling) return
    const timer = window.setInterval(() => refetch(), 3000)
    return () => window.clearInterval(timer)
  }, [settling, refetch])

  if (loading && !data) return <Loader size="sm" color="var(--accent)" />
  if (error) return <Failed error={error} retry={refetch} />

  return (
    <div className="approval">
      {request ? (
        <Approval request={request} onChanged={refetch} />
      ) : (
        <>
          <Heading title={titleFor(null)} />
          <p className="approval-said">
            No machine is asking with that code. The request may have run out.
            Run the command on the machine again.
          </p>
        </>
      )}
    </div>
  )
}

function Heading({ title, lead }: { title: string; lead?: string | null }) {
  return (
    <header>
      <h1>{title}</h1>
      {lead && <p className="approval-lead">{lead}</p>}
    </header>
  )
}

function sharing(request: LinkRequest) {
  if (request.folders.length === 0) return 'It shares no folders.'

  const writable = request.folders.filter((folder) =>
    request.writable.includes(folder),
  ).length
  const access =
    writable === 0
      ? 'read only'
      : writable === request.folders.length
        ? 'read and write'
        : `${writable} of them read and write`

  return `It shares ${request.folders.length === 1 ? '1 folder' : `${request.folders.length} folders`}, ${access}.`
}

function Approval({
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
  const name = nameOf(request)
  const linked = request.machine
  const connected = Boolean(linked?.machine?.connected)
  const lead = [
    request.system ?? systemOf(request.os, null),
    request.model,
    request.arch,
  ]
    .filter(Boolean)
    .join(' · ')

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
      <Heading title={titleFor(request)} lead={lead} />

      {request.status === 'pending' && (
        <>
          <p className="approval-code">
            <span>{name} shows this code</span>
            <code>{request.code}</code>
          </p>
          <ul className="approval-folders">
            {request.folders.map((folder) => (
              <li key={folder}>
                <code>{folder}</code>
              </li>
            ))}
          </ul>
          <p className="approval-said">{sharing(request)}</p>

          {request.namedLike && (
            <p className="approval-said">
              A machine named {request.namedLike} is already linked. Approving
              adds this one as a second machine, {request.linksAs}.
            </p>
          )}

          <div className="approval-acts">
            <Button
              color="brand"
              size="md"
              fullWidth
              loading={approve.loading}
              onClick={() => decide(true)}
            >
              Approve
            </Button>
            <Button
              variant="subtle"
              color="gray"
              fullWidth
              loading={deny.loading}
              onClick={() => decide(false)}
            >
              Deny
            </Button>
          </div>
        </>
      )}

      {request.status === 'denied' && (
        <p className="approval-said">
          Denied. {name} cannot link up with this code.
        </p>
      )}

      {request.status !== 'pending' && request.status !== 'denied' && (
        <>
          <p className="approval-state" data-connected={connected}>
            <span className="linkup-dot" />
            {connected ? 'Connected' : linked ? 'Connecting' : 'Linking up'}
          </p>
          {linked && (
            <div className="approval-acts">
              <Button
                component={Link}
                to={`/settings/resources/${linked.id}`}
                color="brand"
                size="md"
                fullWidth
              >
                Open {name}
              </Button>
            </div>
          )}
        </>
      )}

      {refused && <p className="approval-refused">{refused}</p>}

      <div className="approval-more">
        {request.status === 'pending' && (request.plan ?? []).length > 0 && (
          <details>
            <summary>What it does</summary>
            <PlanLines lines={request.plan ?? []} off={off} onChange={toggle} />
          </details>
        )}
        <details>
          <summary>About this machine</summary>
          <Details request={request} />
        </details>
      </div>
    </>
  )
}

function useNow(every = 30_000) {
  const [now, setNow] = useState(() => Date.now())

  useEffect(() => {
    const timer = setInterval(() => setNow(Date.now()), every)
    return () => clearInterval(timer)
  }, [every])

  return now
}

function runsOut(expiresAt: string, now: number) {
  const minutes = Math.ceil((new Date(expiresAt).getTime() - now) / 60_000)
  if (minutes <= 0) return 'ran out'

  return `runs out in ${minutes} ${minutes === 1 ? 'minute' : 'minutes'}`
}

function Details({ request }: { request: LinkRequest }) {
  const now = useNow()
  const disks = request.disks ?? []
  const hardware = [
    request.cpus
      ? `${request.cpus} ${request.cpus === 1 ? 'core' : 'cores'}`
      : null,
    sized(request.memory) ? `${sized(request.memory)} memory` : null,
    request.battery ? 'a battery' : null,
  ].filter(Boolean)
  const gpus = (request.gpus ?? []).map(gpuSaid)
  const asked = [
    request.createdAt ? ago(request.createdAt) : null,
    request.status === 'pending' ? runsOut(request.expiresAt, now) : null,
  ].filter(Boolean)

  return (
    <dl className="linkup-details">
      <Row label="Shares">
        {request.folders.length === 0 ? (
          'No folders'
        ) : (
          <ul className="linkup-folders">
            {request.folders.map((folder) => {
              const disk = disks.find((held) => held.path === folder)
              const free = sized(disk?.free)
              const total = sized(disk?.total)

              return (
                <li key={folder}>
                  <code>{folder}</code>
                  <span>
                    {request.writable.includes(folder)
                      ? 'Read and write'
                      : 'Read only'}
                    {free && total ? ` · ${free} free of ${total}` : ''}
                  </span>
                </li>
              )
            })}
          </ul>
        )}
      </Row>

      {request.user && <Row label="Runs as">{request.user}</Row>}
      {hardware.length > 0 && (
        <Row label="Hardware">{hardware.join(' · ')}</Row>
      )}
      {gpus.length > 0 && <Row label="GPU">{gpus.join(' · ')}</Row>}
      {(request.readers ?? []).length > 0 && (
        <Row label="Reads">{(request.readers ?? []).join(', ')}</Row>
      )}
      {(request.addresses ?? []).length > 0 && (
        <Row label="Addresses">{(request.addresses ?? []).join(', ')}</Row>
      )}
      {request.remoteIp && (
        <Row label="Asked from">
          {request.remoteIp}
          {request.sameAddress != null && (
            <span
              className="linkup-details-hint"
              data-same={request.sameAddress}
            >
              {request.sameAddress
                ? 'Same address as this browser'
                : 'A different address than this browser'}
            </span>
          )}
        </Row>
      )}
      {(request.services ?? []).length > 0 && (
        <Row label="Found">
          {(request.services ?? [])
            .map(
              (service) =>
                `${SERVICES[service.kind] ?? service.kind} on port ${service.port}`,
            )
            .join(', ')}
        </Row>
      )}
      {request.version && <Row label="xixo link">{request.version}</Row>}
      {request.linksAs && <Row label="Links up as">{request.linksAs}</Row>}
      {asked.length > 0 && <Row label="Asked">{asked.join(' · ')}</Row>}
    </dl>
  )
}

function Row({ label, children }: { label: string; children: ReactNode }) {
  return (
    <div className="linkup-details-row">
      <dt>{label}</dt>
      <dd>{children}</dd>
    </div>
  )
}
