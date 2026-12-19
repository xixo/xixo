import { Loader } from '@mantine/core'
import { useState } from 'react'
import { ProblemsDocument, type ProblemsQuery } from 'xixo'
import { useQuery } from 'xixo/react'
import { useTitle } from '../hooks/useTitle'
import { ago, dated } from '../when'
import { Failed } from './Failed'
import { Intro } from './Settings'

type Problem = NonNullable<ProblemsQuery['problems']>[number]

const SHOWN = [
  { closed: false, label: 'Open' },
  { closed: true, label: 'Closed' },
]

export function Problems() {
  useTitle('Problems')

  const [closed, setClosed] = useState(false)
  const { data, error, loading, refetch } = useQuery(ProblemsDocument, {
    closed,
  })
  const problems = data?.problems ?? []

  return (
    <div className="settings-page">
      <Intro
        title="Problems"
        lead="What went wrong inside xixo. An error closes after a day without it, and a check closes once it passes."
      >
        <div className="switcher" data-wide="true">
          {SHOWN.map((held) => (
            <button
              key={held.label}
              type="button"
              data-on={closed === held.closed}
              aria-pressed={closed === held.closed}
              onClick={() => setClosed(held.closed)}
            >
              {held.label}
            </button>
          ))}
        </div>
      </Intro>

      {error && <Failed error={error} retry={refetch} />}
      {loading && !data && <Loader size="sm" color="var(--accent)" />}

      {data && !data.administrator && (
        <p className="setting-note">Only an administrator can see problems.</p>
      )}

      {data?.administrator && problems.length === 0 && (
        <p className="setting-note">
          {closed
            ? 'No problem has closed in the past 30 days.'
            : 'No open problems.'}
        </p>
      )}

      {problems.length > 0 && (
        <ul className="panel problems">
          {problems.map((problem) => (
            <Row key={problem.id} problem={problem} />
          ))}
        </ul>
      )}
    </div>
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
        <h2 className="setting-name">{problem.title}</h2>
        <span className="problem-when figure">
          {[times, when].filter(Boolean).join(' · ')}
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
