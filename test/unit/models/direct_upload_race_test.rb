require "test_helper"

class DirectUploadRaceTest < ActiveSupport::TestCase
  self.use_transactional_tests = false

  WAIT = 2

  module Gate
    mattr_accessor :barrier

    def reserved!(...)
      Gate.barrier&.wait(WAIT)
      super
    end
  end

  Intake.singleton_class.prepend(Gate)

  setup do
    @tenant = Tenant.create!(subdomain: "room-#{SecureRandom.hex(4)}", name: "Room")

    Tenant.switch(@tenant) do
      key = "room-#{SecureRandom.hex(4)}"
      FakeS3.store.create_bucket(bucket: key)

      @store = Resource::S3.create!(
        key: key, name: "Files", details: { "endpoint" => FakeS3::ENDPOINT, "prefix" => "files/", "direct" => true },
        credentials: { "access_key_id" => "k", "secret_access_key" => "s" }
      ).tap(&:make_default_storage!)

      @store.declaring = true
      @store.update!(byte_limit: 20)
    end
  end

  teardown do
    Gate.barrier = nil

    Tenant.switch(@tenant) { [ AuditEvent, DirectUpload, Resource ].each(&:delete_all) }

    @tenant.delete
  end

  test "two uploads that start together cannot both take the last of a storage limit" do
    Gate.barrier = Concurrent::CyclicBarrier.new(2)
    outcomes = Queue.new

    racers = %w[one.txt two.txt].map do |name|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          Tenant.switch(@tenant) { outcomes << Intake.open!(path: name, size: 15) }
        end
      rescue StandardError => e
        outcomes << e
      end
    end

    racers.each(&:join)

    seen = outcomes.size.times.map { outcomes.pop }
    opened, refused = seen.partition { |outcome| outcome.is_a?(DirectUpload) }

    assert_equal 1, opened.size, -> { seen.inspect }
    assert_match(/is full/, refused.sole.message)
    assert_instance_of Intake::Unusable, refused.sole

    Tenant.switch(@tenant) { assert_equal 15, DirectUpload.sum(:size) }
  end
end
