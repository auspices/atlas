# frozen_string_literal: true

module Types
  class CollectionType < Types::BaseObject
    include Shared::Timestamps
    include Shared::Metadata
    include Shared::ToString
    include Shared::Href

    field :id, Int, null: false

    field :counts, Types::CollectionCountsType, null: false

    field :contents, [Types::ContentType], null: false do
      argument :entity_type, Types::EntityTypes, required: false
      argument :metadata, GraphQL::Types::JSON, required: false
      argument :page, Int, required: false
      argument :per, Int, required: false
      argument :sort_by, Types::ContentsSortType, required: false
    end

    field :content, Types::ContentType, null: false do
      argument :id, ID, required: true
    end

    field :sample, [Types::ContentType], null: false do
      argument :amount, Int, required: false
    end

    field :collection, Types::CollectionType, null: false do
      argument :id, ID, required: true
    end

    field :within, [Types::CollectionType], null: false do
      argument :page, Int, required: false
      argument :per, Int, required: false
    end

    field :key, String, null: true
    field :name, String, null: false, method: :title
    field :schema, GraphQL::Types::JSON, null: true
    field :slug, String, null: false
    field :title, String, null: false

    field :schema_fields, [Types::SchemaFieldType], null: false do
      argument :name, String, required: false
    end

    def schema_fields(name: nil)
      fields = object.schema_fields
      return [] if fields.empty?

      fields.filter_map do |field_name, field_def|
        next if name.present? && field_name != name

        field_def.merge('name' => field_name)
      end
    end

    def counts
      object
    end

    def contents(page: nil, per: nil, metadata: nil, sort_by: nil, entity_type: nil)
      results = object.contents
      results = results.unscope(:order).order(sort_by) if sort_by.present?
      results = results.where('metadata @> ?', metadata.to_json) if metadata.present?
      results = results.where(entity_type: entity_type.to_s) if entity_type.present?
      results.page(page).per(per)
    end

    def content(id:)
      object.contents.find(id)
    end

    def sample(amount: 1)
      object.contents.unscope(:order).order('RANDOM()').limit(amount)
    end

    def collection(id:)
      # The shared homepage can request the root itself by slug.
      return object if object.slug == id

      direct = object.collections.friendly.find(id, allow_nil: true)
      return direct if direct

      target = Collection.find(id)
      return target if target == object || object.contains_collection?(target.id)

      Errors::NotFoundError.new("#{id} not contained within this collection")
    end

    def within(page: nil, per: nil)
      parent_ids = Content.where(entity: object).select(:collection_id)
      scope = context[:collection] ? context[:collection].published_tree : current_user.collections
      scope.where(id: parent_ids).page(page).per(per)
    end
  end
end
