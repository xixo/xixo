# frozen_string_literal: true

module Mutations
  class BaseMutation < GraphQL::Schema::RelayClassicMutation
    argument_class Types::BaseArgument
    field_class Types::BaseField
    input_object_class Types::BaseInputObject
    object_class Types::BaseObject

    private

      def slice_of(given)
        Feed::Slice.from(given, grant: context[:grant])
      rescue ArgumentError => e
        raise GraphQL::ExecutionError, e.message
      end

      def feed!(id)
        Feed.readable_by(context[:grant]).find_by(id: id) || raise(GraphQL::ExecutionError, "no feed with id #{id}")
      end

      def managed!(resource)
        resource.managed_by!(context[:grant])
      rescue Resource::Refused => e
        refused(e.message)
      end

      def administers!
        context[:grant].administer!("chooses what everyone uses by default")
      rescue Grant::Denied => e
        refused(e.message)
      end

      def resource!(id)
        Resource.visible_to(context[:grant]).find_by(id: id) ||
          raise(GraphQL::ExecutionError, "no resource with id #{id}")
      end

      def todo_list!(id)
        TodoList.visible_to(context[:grant]).find_by(id: id) || raise(GraphQL::ExecutionError, "no list with id #{id}")
      end

      def podcast!(id)
        Podcast.listed.find_by(id: id) || raise(GraphQL::ExecutionError, "no podcast with id #{id}")
      end

      def episode!(id)
        Episode.find_by(id: id) || raise(GraphQL::ExecutionError, "no episode with id #{id}")
      end

      def run!(id)
        Run.visible_to(context[:grant]).find_by(id: id) || raise(GraphQL::ExecutionError, "no run with id #{id}")
      end

      def refused(message)
        raise GraphQL::ExecutionError, Redaction.scrub(message.to_s)
      end
  end
end
