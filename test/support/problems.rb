module Problems
  def with_problems
    held = Rails.configuration.xixo.problems
    Dir.mktmpdir do |dir|
      Rails.configuration.xixo.problems = Pathname(dir).join("problems")
      yield Rails.configuration.xixo.problems
    ensure
      Rails.configuration.xixo.problems = held
    end
  end

  def raised(error)
    raise error
  rescue StandardError => e
    e
  end

  def reports
    Rails.configuration.xixo.problems.glob("*.json").map { |path| JSON.parse(path.read) }
  end
end
