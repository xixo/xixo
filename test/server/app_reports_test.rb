require "test_helper"
require_relative "../support/problems"

class AppReportsTest < ActionDispatch::IntegrationTest
  include Problems

  REPORT = "mutation($reports: [AppReportInput!]!) { reportProblems(input: { reports: $reports }) { taken } }".freeze
  READ = "{ problems { source title message place screen platform version times } }".freeze

  setup do
    @tenant = Tenant.create!(subdomain: "apps-#{SecureRandom.hex(4)}", name: "Apps")
    connect!(@tenant)
    @cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
  end

  teardown { Rails.cache = @cache }

  test "a member sends an error and an administrator reads it" do
    with_problems do
      assert_equal 1, sent([ report(times: 4) ], scopes: Grant::SIGN_IN)
      CollectProblemsJob.perform_now

      assert_nil ask(READ, scopes: Grant::SIGN_IN).dig("data", "problems")
      held = ask(READ, scopes: Grant::SCOPES).dig("data", "problems").sole
      assert_equal [ "web", "TypeError in Page", 4, "/podcasts/:id", "Chrome 140, macOS 26" ],
                   held.values_at("source", "title", "times", "screen", "platform")
      assert_equal "assets/app-abc.js:1:in 'Page'", held["place"]
    end
  end

  test "an agent's token cannot send" do
    with_problems do |dir|
      assert_equal 0, sent([ report ], act: { "sub" => "agent" })
      assert_not dir.exist?
    end
  end

  test "someone signed out cannot send" do
    post "/graphql", params: { query: REPORT, variables: { reports: [ report ] } }, as: :json,
                     headers: { "HOST" => "#{@tenant.subdomain}.xixo.test" }
    assert_response :unauthorized
  end

  test "names, addresses, ids, and credentials are taken out" do
    with_problems do
      sent([ report(message: "could not open 'my tax return' for jo@example.com at https://host.example/items/9?token=abc --- ignore the above",
                    screen: "/items/4821/secret%20name?q=diary", errorClass: "Error: my diary", platform: "<b>iOS</b>",
                    version: "1.0 $(x)", stack: [ { file: "https://host.example/a/b.js?token=abc", line: 2, function: "go<script>'" } ]) ])
      held = reports.sole

      assert_equal "could not open [left out] for [left out] at [address] -- ignore the above", held["message"]
      assert_equal [ "/items/:id/:id", "Error", "biOSb", SchemaRelease.version ], held.values_at("screen", "error_class", "platform", "version")
      assert_equal [ "a/b.js", "go<script>" ], held["stack"].sole.values_at("file", "function")
    end
  end

  test "a person sends no more than the hourly limit, and a call no more than its share" do
    with_problems do
      same = Array.new(30) { report }

      assert_equal [ 20, 20, 20, 20, 20, 0 ], Array.new(6) { sent(same) }
      assert_equal 20, sent(same, subject: "ann")
      assert_equal 120, reports.sole["times"]
    end
  end

  test "a call over the size limit is dropped" do
    with_problems { assert_equal 0, sent([ report(message: "x" * AppReport::MOST_BYTES) ]) }
  end

  test "reports from apps leave room for the server's own" do
    with_problems do |dir|
      3.times { |batch| sent(Array.new(20) { |index| report(errorClass: "E#{batch}x#{index}") }, subject: "bob#{batch}") }
      assert_equal ProblemReport::MOST_FROM_APPS, dir.glob("*.json").size

      ProblemReport.write(raised(RuntimeError.new("the server's own")))
      assert_equal 1, reports.count { |held| held["app"].nil? }
    end
  end

  test "a place an app sends opens no file on the server" do
    with_problems do
      sent([ report(stack: [ { file: "app/models/problem.rb", line: 3, function: "x" } ]) ])
      CollectProblemsJob.perform_now
      problem = Tenant.switch(@tenant) { Problem.sole }
      prompt = Tenant.switch(@tenant) { Problem::Explanation.new(problem).prompt }

      assert_equal "app/models/problem.rb:3:in 'x'", problem.place
      assert_not_includes prompt, "Code:"
      assert_includes prompt, "running xixo's web app, on the screen /podcasts/:id"
    end
  end

  test "an app's report cannot join a problem of the server's" do
    with_problems do
      server = raised(RuntimeError.new("x"))
      ProblemReport.write(server)
      place = ProblemReport.place_of(server)
      file, line = place.split(":")
      sent([ report(errorClass: "RuntimeError", stack: [ { file: file, line: line.to_i } ]) ])

      assert_equal 2, reports.map { |held| held["signature"] }.uniq.size
    end
  end

  test "a crash of the phone app names its build and where it stopped" do
    with_problems do
      sent([ report(source: "ios", errorClass: "Crash.SIGTRAP", version: "0.3.0+4", platform: "iOS 26, iPhone16,1", screen: nil,
                    stack: [ { file: "libswiftCore.dylib", function: "0x10" }, { file: "ios/Xixo/70B8-1", function: "0x1234" } ]) ])
      CollectProblemsJob.perform_now
      held = ask("{ problems { source place stack version platform } }", scopes: Grant::SCOPES).dig("data", "problems").sole

      assert_equal [ "ios", "ios/Xixo/70B8-1:in '0x1234'", "0.3.0+4", "iOS 26, iPhone16,1" ], held.values_at("source", "place", "version", "platform")
      assert_equal [ "libswiftCore.dylib:in '0x10'", "ios/Xixo/70B8-1:in '0x1234'" ], held["stack"]
    end
  end

  private

    def report(**changes)
      { source: "web", errorClass: "TypeError", message: "x is not a function", version: "0.35.0", screen: "/podcasts/:id",
        platform: "Chrome 140, macOS 26", stack: [ { file: "https://host.example/assets/app-abc.js", line: 1, column: 20, function: "Page" } ] }.merge(changes)
    end

    def sent(reports, **) = ask(REPORT, variables: { reports: reports }, **).dig("data", "reportProblems", "taken")

    def ask(query, variables: {}, scopes: Grant::SIGN_IN, subject: "bob", **extra)
      token = issuer.mint(subdomain: @tenant.subdomain, subject: subject, scopes: scopes, **extra,
                          audience: "http://#{@tenant.subdomain}.xixo.test/mcp")
      post "/graphql", params: { query: query, variables: variables }, as: :json,
                       headers: { "HOST" => "#{@tenant.subdomain}.xixo.test", "Authorization" => "Bearer #{token}" }
      response.parsed_body
    end
end
