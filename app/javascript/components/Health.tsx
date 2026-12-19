import { Loader } from '@mantine/core'
import { IconAlertTriangle, IconCircleCheck } from '@tabler/icons-react'
import { useState } from 'react'
import { HealthDocument, type HealthQuery, ProblemsDocument } from 'xixo'
import { useQuery } from 'xixo/react'
import { useTitle } from '../hooks/useTitle'
import { charted, modelsOf, SPANS } from '../measures'
import { ago, dated } from '../when'
import { Bars } from './Bars'
import { Failed } from './Failed'
import { Intro } from './Settings'

type Problem = NonNullable<HealthQuery['problems']>[number]
type Check = NonNullable<HealthQuery['health']>['checks'][number]

const CHECKS: Record<string, string> = {
  database: 'Database',
  search: 'Search',
  queue: 'Background work',
  worker: 'Worker',
  machines: 'Machines',
  models: 'Model servers',
}

const FROM: Record<string, string> = {
  server: 'Server',
  web: 'Web app',
  ios: 'Phone app',
}

export function Health() {
  useTitle('Health')

  const [days, setDays] = useState(1)
  const [closed, setClosed] = useState(false)
  const { data, error, loading, refetch } = useQuery(HealthDocument, { days })
  const problems = data?.problems ?? []
  const checks = data?.health?.checks ?? []

  if (data && !data.administrator) {
    return (
      <div className="settings-page">
        <Intro title="Health" lead="Whether xixo is working." />
        <p className="setting-note">Only an administrator can see this page.</p>
      </div>
    )
  }

  return (
    <div className="settings-page">
      <Intro
        title="Health"
        lead="Whether xixo is working now, what went wrong, and how it has done over time."
      />

      {error && <Failed error={error} retry={refetch} />}
      {loading && !data && <Loader size="sm" color="var(--accent)" />}

      {data && (
        <>
          <Now checks={checks} problems={problems.length} />

          {problems.length > 0 && (
            <section aria-label="Open problems">
              <h2 className="section-title">Open problems</h2>
              <Rows problems={problems} />
            </section>
          )}

          <section aria-label="Closed problems">
            <button
              type="button"
              className="health-link"
              aria-expanded={closed}
              onClick={() => setClosed(!closed)}
            >
              {closed ? 'Hide closed problems' : 'Show closed problems'}
            </button>
            {closed && <Closed />}
          </section>

          <section aria-label="Over time">
            <div className="health-over">
              <h2 className="section-title">Over time</h2>
              <div className="switcher" data-wide="true">
                {SPANS.map((span) => (
                  <button
                    key={span.days}
                    type="button"
                    data-on={days === span.days}
                    aria-pressed={days === span.days}
                    onClick={() => setDays(span.days)}
                  >
                    {span.label}
                  </button>
                ))}
              </div>
            </div>
            <OverTime measures={data.health?.measures ?? []} days={days} />
          </section>
        </>
      )}
    </div>
  )
}

function Now({ checks, problems }: { checks: Check[]; problems: number }) {
  const failing = checks.filter((check) => !check.passing)
  const well = failing.length === 0 && problems === 0
  const Icon = well ? IconCircleCheck : IconAlertTriangle
  const said = well
    ? 'Everything is working'
    : problems > 0
      ? `${problems.toLocaleString()} open ${problems === 1 ? 'problem' : 'problems'}`
      : `Not working: ${failing.map((check) => CHECKS[check.name] ?? check.name).join(', ')}`

  return (
    <section className="panel health-now" aria-label="Now">
      <h2 className="health-said" data-well={well}>
        <Icon size={24} aria-hidden />
        {said}
      </h2>

      <ul className="health-checks">
        {checks.map((check) => (
          <li key={check.name} data-passing={check.passing}>
            {check.passing ? (
              <IconCircleCheck size={16} aria-hidden />
            ) : (
              <IconAlertTriangle size={16} aria-hidden />
            )}
            <span>
              {CHECKS[check.name] ?? check.name}
              <span className="health-detail">
                {check.detail ?? (check.passing ? 'Working' : 'Not working')}
              </span>
            </span>
          </li>
        ))}
      </ul>
    </section>
  )
}

function Closed() {
  const { data, error, loading, refetch } = useQuery(ProblemsDocument, {
    closed: true,
  })
  const problems = data?.problems ?? []

  if (error) return <Failed error={error} retry={refetch} />
  if (loading && !data) return <Loader size="sm" color="var(--accent)" />
  if (problems.length === 0) {
    return (
      <p className="setting-note">No problem has closed in the past 30 days.</p>
    )
  }

  return <Rows problems={problems} />
}

function OverTime({
  measures,
  days,
}: {
  measures: NonNullable<HealthQuery['health']>['measures']
  days: number
}) {
  const charts = charted(measures, days)
  const models = modelsOf(measures)

  if (measures.length === 0) {
    return (
      <p className="setting-note">
        xixo counts its work each hour. The first counts show within the hour.
      </p>
    )
  }

  return (
    <>
      <div className="health-charts">
        {charts.map((chart) => (
          <Bars key={chart.title} chart={chart} />
        ))}
      </div>

      {models.length > 0 && (
        <table className="health-models">
          <caption className="offscreen">Calls to each model</caption>
          <thead>
            <tr>
              <th scope="col">Model</th>
              <th scope="col">Calls</th>
              <th scope="col">Failed</th>
              <th scope="col">Time for each call</th>
            </tr>
          </thead>
          <tbody>
            {models.map((model) => (
              <tr key={model.name}>
                <th scope="row">{model.name}</th>
                <td>{model.calls}</td>
                <td>{model.failed}</td>
                <td>{model.time}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </>
  )
}

function Rows({ problems }: { problems: readonly Problem[] }) {
  return (
    <ul className="panel problems">
      {problems.map((problem) => (
        <Row key={problem.id} problem={problem} />
      ))}
    </ul>
  )
}

function Row({ problem }: { problem: Problem }) {
  const when = problem.closedAt
    ? `Closed ${dated(problem.closedAt)}`
    : problem.kind === 'check'
      ? `Since ${ago(problem.firstAt)}`
      : ago(problem.lastAt)
  const times =
    problem.kind === 'error' && problem.times > 1
      ? `${problem.times.toLocaleString()} times`
      : null

  return (
    <li className="problem">
      <div className="problem-head">
        <h3 className="setting-name">{problem.title}</h3>
        <span className="problem-when figure">
          {[FROM[problem.source], times, when].filter(Boolean).join(' · ')}
        </span>
      </div>

      {problem.cause && <p className="problem-said">{problem.cause}</p>}
      {problem.advice && <p className="problem-said">{problem.advice}</p>}

      {problem.kind === 'error' && (
        <details className="problem-more">
          <summary>Details</summary>
          <dl>
            <dt>Error</dt>
            <dd>{problem.errorClass}</dd>
            <dt>Message</dt>
            <dd>{problem.message}</dd>
            <dt>Place</dt>
            <dd>{problem.place}</dd>
            {problem.screen && (
              <>
                <dt>Screen</dt>
                <dd>{problem.screen}</dd>
              </>
            )}
            {problem.platform && (
              <>
                <dt>Used</dt>
                <dd>{problem.platform}</dd>
              </>
            )}
            {problem.stack.length > 1 && (
              <>
                <dt>Code</dt>
                <dd className="problem-stack">{problem.stack.join('\n')}</dd>
              </>
            )}
            <dt>First seen</dt>
            <dd>{new Date(problem.firstAt).toLocaleString()}</dd>
            <dt>Last seen</dt>
            <dd>
              {new Date(problem.lastAt).toLocaleString()}
              {problem.version && `, on xixo ${problem.version}`}
            </dd>
            {problem.explainedBy && (
              <>
                <dt>Explained by</dt>
                <dd>{problem.explainedBy}, which can be wrong</dd>
              </>
            )}
          </dl>
        </details>
      )}
    </li>
  )
}
