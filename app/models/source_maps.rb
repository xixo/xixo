class SourceMaps
  DIGITS = [ *"A".."Z", *"a".."z", *"0".."9", "+", "/" ].each_with_index.to_h.freeze
  CONTINUES = 32
  BUILT = /\A[\w.-]+\.js\z/
  UP = %r{\A(?:\.\./)+}

  class << self
    def dir = Rails.root.join("source-maps")

    def resolve(stack)
      held = Hash.new { |maps, name| maps[name] = read(name) }

      Array(stack).map do |frame|
        found = held[File.basename(frame["file"].to_s)]&.find(frame["line"], frame["column"])
        found ? frame.merge(found) : frame
      end
    end

    private

      def read(name)
        path = dir.join("#{name}.map")
        new(JSON.parse(path.read)) if BUILT.match?(name) && path.file?
      rescue JSON::ParserError, SystemCallError
        nil
      end
  end

  def initialize(map)
    @sources = map["sources"].to_a
    @names = map["names"].to_a
    @lines = map["mappings"].to_s.split(";", -1)
  end

  def find(line, column)
    source, at, name = spot(line - 1, column)
    return if source.nil? || @sources[source].nil?

    { "file" => @sources[source].sub(UP, ""), "line" => at + 1, "column" => 0, "function" => name && @names[name] }.compact
  end

  private

    def spot(line, column)
      return if line.negative? || @lines[line].nil?

      source = at = name = 0
      @lines.first(line).each { |before| before.split(",") { |held| source, at, name = moved(decoded(held), source, at, name) } }

      generated = 0
      found = nil
      @lines[line].split(",") do |held|
        fields = decoded(held)
        generated += fields[0]
        break if generated > column && found

        source, at, name = moved(fields, source, at, name)
        found = [ source, at, fields[4] && name ] if fields.size > 1
      end
      found
    end

    def moved(fields, source, at, name)
      return [ source, at, name ] if fields.size == 1

      [ source + fields[1], at + fields[2], name + fields[4].to_i ]
    end

    def decoded(text)
      fields = []
      value = shift = 0
      text.each_char do |char|
        digit = DIGITS.fetch(char, 0)
        value |= (digit & (CONTINUES - 1)) << shift
        shift += 5
        next if digit >= CONTINUES

        fields << (value.odd? ? -(value >> 1) : value >> 1)
        value = shift = 0
      end
      fields
    end
end
