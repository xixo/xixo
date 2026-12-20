class Resource
  class Attaching
    attr_reader :klass

    def initialize(type, grant:)
      @klass = Resource.attachable.find { |held| held.sti_name == type.to_s } ||
               raise(Refused, "#{type} is not a type that can be attached")
      raise Refused, "a machine links itself up with the command on the Resources page" if @klass == Resource::Machine

      @grant = grant
    end

    def attach!(key: nil, name: nil, settings: {}, via: nil, personal: false)
      unless personal || @grant&.administers?
        raise Refused, "only an administrator attaches a place everyone shares. Attach it as only yours, " \
                       "or #{Grant::ADMINISTERING.downcase_first}"
      end

      named = key.to_s.strip.presence || free_key
      called = name.presence&.strip || (key.present? ? named : klass.attaching[:label].sub(/\AAn? /, "").upcase_first)
      resource = klass.new(key: named, name: called,
                           owner_subject: personal ? @grant&.speaks_for : nil)

      resource.details, resource.credentials = Settings.for(klass, settings || {})
      resource.via = Resource.transport!(via, @grant) if via.present?
      Resource::Machine.carried_for!(resource, @grant)

      raise Refused, resource.errors.full_messages.to_sentence unless resource.save

      resource.check unless resource.delegated?
      resource
    rescue Settings::Missing => e
      raise Refused, e.message
    end

    def free_key
      raise Refused, "#{klass.attaching[:names]} is needed" if klass.attaching[:keyed]

      base = klass.sti_name
      taken = klass.where("resources.key LIKE ?", "#{Resource.sanitize_sql_like(base)}%").pluck(:key).to_set
      return base unless taken.include?(base)

      (2..).lazy.map { |count| "#{base}-#{count}" }.find { |named| taken.exclude?(named) }
    end

    def always_needed
      klass.attaching[:fields].select { |field| field[:required] && field[:shown_when].nil? }.map { |field| field[:name] }
    end

    def credentials = klass.credential_fields
  end
end
