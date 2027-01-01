# frozen_string_literal: true

module Types
  class ObjectQueryType < Types::BaseObject
    field :object, Types::CollectionType, null: false, resolver_method: :published_collection

    def published_collection
      context[:collection]
    end
  end
end
