import { gql, type TypedDocumentNode } from '@urql/core'
import type { AppReportInput } from './generated/graphql.js'

export const ReportProblemsDocument: TypedDocumentNode<
  { reportProblems?: { taken: number } | null },
  { reports: AppReportInput[] }
> = gql`
  mutation ReportProblems($reports: [AppReportInput!]!) {
    reportProblems(input: { reports: $reports }) {
      taken
    }
  }
`
