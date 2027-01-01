# frozen_string_literal: true

module Types
  class BaseObject < GraphQL::Schema::Object
    def current_user
      context[:current_user].tap do |user|
        raise(Errors::UnauthorizedError, 'login to continue') if user.nil? || !user.persisted?
      end
    end

    # Each top-level mutation can change the list returned by the previous one.
    def mutation_scope
      context.current_path.first if context.query.mutation?
    end
  end
end
