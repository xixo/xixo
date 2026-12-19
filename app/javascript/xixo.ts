import { createXixo, metaCSRFToken, ReportProblemsDocument } from 'xixo'
import { actionCableExchange } from 'xixo/actioncable'
import { cableChanged } from './connection'
import { session } from './hooks/useSession'
import { createReporter } from './report'

export const client = createXixo({
  url: '/graphql',
  csrfToken: metaCSRFToken,
  onUnauthorized: () => session.login(),
  onUnusable: (error, operation) => {
    const unusable = new Error(`${operation}: ${error.message}`)
    unusable.name = 'UnusableAnswer'
    unusable.stack = ''
    reporter.caught(unusable)
  },
  subscriptions: actionCableExchange({ onConnection: cableChanged }),
})

export const reporter = createReporter(async (reports) => {
  const answered = await client
    .mutation(
      ReportProblemsDocument,
      { reports },
      { outlivesPage: true, quiet: true },
    )
    .toPromise()

  return answered.data?.reportProblems?.taken ?? 0
})
