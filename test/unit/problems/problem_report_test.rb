require "test_helper"
require_relative "../../support/problems"

class ProblemReportTest < ActiveSupport::TestCase
  include Problems

  setup { @tenant = Tenant.create!(subdomain: "told-#{SecureRandom.hex(4)}", name: "Told") }

  test "the same error raises a count, and another gets its own file" do
    with_problems do
      3.times { |index| ProblemReport.write(raised(RuntimeError.new("try #{index}"))) }
      ProblemReport.write(raised(ArgumentError.new("other")))

      assert_equal({ "RuntimeError" => 3, "ArgumentError" => 1 }, reports.to_h { |held| [ held["error_class"], held["times"] ] })
      assert_equal "try 2", reports.find { |held| held["times"] == 3 }["message"]
      assert_equal [ 0o600 ], Rails.configuration.xixo.problems.glob("*.json").map { |path| path.stat.mode & 0o777 }.uniq
    end
  end

  test "an error names the tenant it was raised in, once that tenant has been left" do
    with_problems do
      error = assert_raises(RuntimeError) { Tenant.switch(@tenant) { raise "inside" } }
      assert_nil Current.tenant
      Rails.error.report(error, handled: false)

      assert_equal [ @tenant.id ], reports.map { |held| held["tenant_id"] }
    end
  end

  test "a report holds no file's text, name, path, or credential" do
    said = {
      "PG::UntranslatableCharacter: ERROR: bad\nDETAIL: \\u0000\nCONTEXT: the secret diary" => "PG::UntranslatableCharacter: ERROR: bad",
      "unexpected token at 'dear diary, today" => "unexpected token at [left out]",
      "invalid input \"my tax return\" given" => "invalid input [left out] given",
      "undefined method 'status' for nil" => "undefined method 'status' for nil",
      "No such file @ rb_sysopen - /srv/data/Documents/diary.txt" => "No such file @ rb_sysopen - [path]",
      "GET https://jon:pw@example.com/x?token=abc failed" => "GET https://example.com/x?token=[redacted] failed",
      "box: 127.0.0.1 answered 500, and it doesn't say why" => "box: 127.0.0.1 answered 500, and it doesn't say why",
      "My Diary.pdf is too large" => "the file is too large"
    }

    said.each { |from, to| assert_equal to, ProblemReport.message_of(RuntimeError.new(from), names: [ "My Diary.pdf", nil, "" ]) }
  end

  test "the place is the first line of xixo's own code past the tenant switch" do
    error = RuntimeError.new("x")
    error.set_backtrace([ "/gems/pg/lib/pg.rb:1:in 'exec'", "#{Rails.root}/app/models/tenant.rb:194:in 'Tenant.switch'",
                          "#{Rails.root}/app/jobs/a_job.rb:7:in 'AJob#perform'" ])
    assert_equal "app/jobs/a_job.rb:7:in 'AJob#perform'", ProblemReport.place_of(error)

    error.set_backtrace([ "/gems/pg/lib/pg.rb:1:in 'exec'", "#{Rails.root}/lib/tenancy/job.rb:48:in 'perform_now'" ])
    assert_equal "/gems/pg/lib/pg.rb:1:in 'exec'", ProblemReport.place_of(error)
  end

  test "a message whose names cannot be read is left out" do
    with_problems do
      ProblemReport.write(raised(RuntimeError.new("Secret.pdf broke")), context: { names: -> { raise ActiveRecord::StatementInvalid, "aborted" } })
      ProblemReport.write(raised(ArgumentError.new("Secret.pdf broke")), context: { names: -> { [ "Secret.pdf" ] } })

      assert_equal({ "RuntimeError" => ProblemReport::UNKNOWN, "ArgumentError" => "the file broke" },
                   reports.to_h { |held| held.values_at("error_class", "message") })
    end
  end

  test "an analysis step that fails is reported once, with its ids" do
    with_problems do
      feed = Tenant.switch(@tenant) { Feed.create!(type: Feed::FILE, key: "Secret.txt", title: "Secret.txt") }
      Tenant.switch(@tenant) do
        analysis = Analysis.create!(feed: feed, cause: "sync", status: "running")
        error = assert_raises(RuntimeError) { Analyzer::Base.new(feed, analysis: analysis).step("read") { raise "Secret.txt broke" } }
        Rails.error.report(error, handled: false)

        assert_equal [ [ 1, "the file broke", { "feed_id" => feed.id, "analysis_id" => analysis.id } ] ],
                     reports.map { |held| held.values_at("times", "message", "ids") }
      end
    end
  end

  test "an agent tool that breaks is reported" do
    with_problems do
      MCP.configuration.exception_reporter.call(raised(RuntimeError.new("x")), {})

      assert_equal [ "mcp" ], reports.map { |held| held["source"] }
    end
  end

  test "every error xixo expects still exists" do
    ProblemReport::EXPECTED.each { |name| assert name.constantize <= StandardError, name }
  end

  test "what a person caused, or a machine that is away, is no problem" do
    with_problems do |dir|
      [ ActiveRecord::RecordNotFound.new("x"), ActionController::RoutingError.new("x"), Resource::Offline.new("x"),
        Analyzer::Failed.new("x"), Analyzer::Waiting.new("x", kind: nil, machine: nil) ].each { |error| ProblemReport.write(raised(error)) }

      assert_not dir.exist?
    end
  end

  test "a loop of new errors stops filling the folder" do
    with_problems do |dir|
      dir.mkpath
      ProblemReport::MOST_HELD.times { |index| dir.join("server-#{index}.json").write("{}") }
      ProblemReport.write(raised(RuntimeError.new("one too many")))

      assert_equal ProblemReport::MOST_HELD, dir.glob("*.json").size
    end
  end

  test "writers in several processes lose no count while the reports are taken" do
    with_problems do |dir|
      error = raised(RuntimeError.new("busy"))
      writers = 4.times.map do
        fork do
          50.times { ProblemReport.write(error) }
          exit!(0)
        end
      end
      taken = []
      until writers.empty?
        writers.reject! { |pid| Process.waitpid(pid, Process::WNOHANG) }
        ProblemReport.take!.each { |entry| taken << entry.held["times"] && entry.file.delete }
      end
      ProblemReport.take!.each { |entry| taken << entry.held["times"] && entry.file.delete }

      assert_equal 200, taken.sum
      assert_empty dir.glob("**/*.json")
    end
  end

  test "a folder that cannot be written raises nothing" do
    with_problems do |dir|
      dir.dirname.join("problems").write("a file where the folder belongs")

      assert_nil ProblemReport.write(raised(RuntimeError.new("x")))
    end
  end
end
