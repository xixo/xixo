require "test_helper"

class SourceMapsTest < ActiveSupport::TestCase
  MAP = { "version" => 3, "sources" => [ "../../../app/javascript/a.tsx", "../../../app/javascript/b.tsx" ],
          "names" => [ "go" ], "mappings" => "AAAA,IAEI,ICDFA" }.freeze

  test "a frame of a built file becomes the file and line it came from" do
    with_map do
      assert_equal [ "app/javascript/a.tsx", 3 ], resolved("app-abc.js", 1, 5).values_at("file", "line")
      assert_equal [ "app/javascript/b.tsx", 2, "go" ], resolved("assets/app-abc.js", 1, 90).values_at("file", "line", "function")
    end
  end

  test "a frame without a map, or that asks for another file, stays as it came" do
    with_map do
      [ "other.js", "../../config/master.key", "app-abc.js.map", "" ].each do |file|
        assert_equal file, resolved(file, 1, 5)["file"]
      end
      assert_equal 900, resolved("app-abc.js", 900, 5)["line"]
      assert_equal 0, resolved("app-abc.js", 0, 5)["line"]
    end
  end

  private

    def resolved(file, line, column)
      SourceMaps.resolve([ { "file" => file, "line" => line, "column" => column, "function" => "x" } ]).sole
    end

    def with_map
      Dir.mktmpdir do |held|
        File.write(File.join(held, "app-abc.js.map"), MAP.to_json)
        before = SourceMaps.method(:dir)
        SourceMaps.define_singleton_method(:dir) { Pathname(held) }
        yield
      ensure
        SourceMaps.define_singleton_method(:dir, before)
      end
    end
end
