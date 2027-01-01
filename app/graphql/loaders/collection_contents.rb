# frozen_string_literal: true

module Loaders
  class CollectionContents
    def self.load(collection_id, options, mutation_scope)
      BatchLoader::GraphQL.for(collection_id).batch(key: [options, mutation_scope], default_value: []) do |ids, loader|
        rows = fetch(ids, page_scope(**options))
        rows.group_by(&:collection_id).each { |id, contents| loader.call(id, contents) }
      end
    end

    def self.page_scope(page: nil, per: nil, metadata: nil, sort_by: nil, entity_type: nil)
      scope = Content.order(sort_by.presence || { position: :asc })
      scope = scope.where('metadata @> ?', metadata.to_json) if metadata.present?
      scope = scope.where(entity_type: entity_type.to_s) if entity_type.present?
      scope.page(page).per(per)
    end

    # Apply the limit and offset independently for each collection in the grid.
    def self.fetch(ids, scope)
      return scope.where(collection_id: ids.first) if ids.one?

      page = scope.where('contents.collection_id = parents.id')
      source = Arel.sql(
        'unnest(ARRAY[?]::integer[]) AS parents(id) CROSS JOIN LATERAL (?) AS contents',
        ids, page.arel.ast
      )
      Content.from(source).order(*scope.order_values)
    end
  end
end
