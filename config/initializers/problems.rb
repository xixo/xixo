Rails.configuration.xixo.problems = Rails.env.test? ? nil : Rails.root.join("storage/problems")

module CaughtErrors
  def self.report(error, handled:, severity:, context:, source: nil)
    ProblemReport.write(error, source: source, context: context) unless severity == :info
  end
end

Rails.error.subscribe(CaughtErrors)

MCP.configure do |config|
  config.exception_reporter = ->(error, _context) { Rails.error.report(error, handled: true, source: "mcp") }
end
