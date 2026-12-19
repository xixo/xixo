import { Button, Loader } from '@mantine/core'
import { IconCheck, IconX } from '@tabler/icons-react'
import {
  type LinkUpdatesQuery,
  ServerBuildDocument,
  type ServerBuildQuery,
} from 'xixo'
import { useQuery } from 'xixo/react'
import { ago } from '../when'

const PLATFORMS: Record<string, string> = { linux: 'Linux', darwin: 'Mac' }

export type LinkUpdates = NonNullable<LinkUpdatesQuery['linkUpdates']>
export type Rollout = NonNullable<LinkUpdates['rollout']>

export interface Updatable {
  version?: string | null
  seenAt?: string | null
  updateState: string
  connected: boolean
  updatesItself: boolean
  lastUpdatedAt?: string | null
  lastRollback?: string | null
  lastRollbackAt?: string | null
}

const minutes = (seconds: number) => `${Math.round(seconds / 60)} minutes`

const since = (at: string) => {
  const passed = Math.round((Date.now() - new Date(at).getTime()) / 1000)
  if (passed < 60) return 'less than a minute'
  if (passed < 3600) return `${Math.floor(passed / 60)} minutes`
  if (passed < 86400) return `${Math.floor(passed / 3600)} hours`
  return `${Math.floor(passed / 86400)} days`
}

export function rolloutSaid(rollout: Rollout) {
  const version = rollout.version ?? 'the release'

  switch (rollout.phase) {
    case 'waiting_for_server':
      return `The server has run ${version} for ${since(rollout.startedAt)}. The first machines update once it has run for ${minutes(rollout.serverHealthyFor)} and its database and search answer.`
    case 'first':
      return rollout.firstMachines
        .map(({ os, resource, arrivedAt }) => {
          const platform = PLATFORMS[os] ?? os
          if (!resource) return `No ${platform} machine can go first.`
          if (arrivedAt)
            return `${resource.name} has been on ${version} for ${since(arrivedAt)}.`
          return `Waiting for ${resource.name} to update, the first ${platform}.`
        })
        .concat(
          `Everyone follows once the first machines have stayed connected for ${minutes(rollout.firstHealthyFor)}.`,
        )
        .join(' ')
    case 'everyone':
      return `Every machine is offered ${version}.`
    case 'done':
      return `Every machine is on ${version}.`
    case 'held':
      return `Stopped: ${rollout.heldReason ?? 'a first machine went back'}.`
    case 'paused':
      return 'Machine updates are paused.'
  }

  return ''
}

export function machineSaid(machine: Updatable, release?: string | null) {
  const running = machine.version ? `xixo link ${machine.version}` : 'xixo link'
  const target =
    release && release !== machine.version ? release : 'the release xixo ships'

  switch (machine.updateState) {
    case 'server':
      return `${running}, updated with the server`
    case 'offline':
      return machine.seenAt
        ? `${running}, offline since ${ago(machine.seenAt)}`
        : `${running}, offline`
    case 'manual':
      return `${running}. Run the link-up command again so it updates itself`
    case 'paused':
      return `${running}, updates paused`
    case 'ahead':
      return `${running}, newer than xixo allows, going back`
    case 'waiting_for_xixo':
      return `${running}, newer than xixo allows. Waiting for xixo to catch up`
    case 'current':
      return `${running}, up to date`
    case 'updating':
      return `${running}, updating to ${target}`
    case 'held':
      return `${running}, held at this version while the rollout is stopped`
    case 'waiting':
      return `${running}, waiting for the rollout`
  }

  return running
}

export function updateFact(machine: Updatable, release?: string | null) {
  if (!machine.version) return null

  const said = machineSaid(machine, release)
  return machine.lastUpdatedAt
    ? `${said}. Updated ${ago(machine.lastUpdatedAt)}`
    : said
}

export function rollbackSaid(machine: Updatable) {
  if (!machine.lastRollback) return null

  return machine.lastRollbackAt
    ? `${machine.lastRollback}, ${ago(machine.lastRollbackAt)}`
    : machine.lastRollback
}

export function steerable(machine: Updatable) {
  return (
    machine.connected &&
    machine.updatesItself &&
    machine.updateState !== 'server' &&
    machine.updateState !== 'manual'
  )
}

export function canGoFirst(machine: Updatable, rollout?: Rollout | null) {
  return (
    steerable(machine) &&
    machine.updateState === 'waiting' &&
    (rollout?.phase === 'waiting_for_server' || rollout?.phase === 'first')
  )
}

export function canUpdateNow(machine: Updatable) {
  return (
    steerable(machine) &&
    ['waiting', 'held', 'updating'].includes(machine.updateState)
  )
}

export function Fleet({
  linked,
  busy,
  onSteer,
}: {
  linked: LinkUpdates
  busy: boolean
  onSteer: (action: string) => void
}) {
  const rollout = linked.rollout
  const paused = rollout?.phase === 'paused'

  return (
    <section className="fleet" aria-label="Machine updates">
      <div>
        <span className="fleet-name">
          {linked.release
            ? `xixo ships xixo link ${linked.release}`
            : 'xixo ships no xixo link'}
        </span>
        <span className="fleet-note">
          {rollout
            ? rolloutSaid(rollout)
            : 'This xixo carries no signed release description, so every machine is offered the build at once.'}
        </span>
      </div>
      {rollout && (
        <Button
          size="xs"
          radius="xl"
          variant="default"
          loading={busy}
          onClick={() => onSteer(paused ? 'resume' : 'pause')}
        >
          {paused ? 'Resume machine updates' : 'Pause machine updates'}
        </Button>
      )}
    </section>
  )
}

type Checked = NonNullable<
  NonNullable<ServerBuildQuery['serverBuild']>['checkedAfterUpdate']
>

function CheckedAfterUpdate({ checked }: { checked?: Checked | null }) {
  if (!checked) return null

  const failed = checked.checks.filter((line) => !line.ok).length
  const heading = !checked.finishedAt
    ? `Checking ${checked.version}`
    : failed > 0
      ? `${failed} of ${checked.checks.length} checks failed on ${checked.version}`
      : `Every check passed on ${checked.version}`

  return (
    <div className="setting">
      <div>
        <div className="setting-name">{heading}</div>
        <ul className="update-checks">
          {checked.checks.map((line) => (
            <li
              key={line.key}
              className={
                line.ok ? 'update-check' : 'update-check update-check-failed'
              }
            >
              {line.ok ? (
                <IconCheck
                  className="update-passed"
                  size={14}
                  stroke={2}
                  aria-label="Passed"
                />
              ) : (
                <IconX
                  className="update-failed"
                  size={14}
                  stroke={2}
                  aria-label="Failed"
                />
              )}
              <span>{line.says}</span>
            </li>
          ))}
        </ul>
      </div>
      <div className="setting-note">
        {ago(checked.finishedAt ?? checked.startedAt)}
      </div>
    </div>
  )
}

export function ServerBuild() {
  const { data, loading } = useQuery(ServerBuildDocument)
  const build = data?.serverBuild

  if (loading && !data) return <Loader size="sm" color="var(--accent)" />
  if (!build) return null

  return (
    <div className="machine-updates">
      <div className="setting">
        <div>
          <div className="setting-name">
            {build.version ? `xixo ${build.version}` : 'xixo'}
          </div>
          <div className="setting-note">
            Whoever runs this server chooses when it takes a new build. The
            self-hosting guide says how.
          </div>
          {build.migrationNote && (
            <div className="setting-note">{build.migrationNote}</div>
          )}
        </div>
      </div>
      <CheckedAfterUpdate checked={build.checkedAfterUpdate} />
    </div>
  )
}
