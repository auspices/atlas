# frozen_string_literal: true

module Loaders
  class ContentNeighbor
    def self.load(content_id, direction, mutation_scope)
      BatchLoader::GraphQL.for(content_id).batch(key: [direction, mutation_scope]) do |ids, loader|
        neighbors(ids, direction).each { |row| loader.call(row.source_id, row) }
      end
    end

    # Look up the closest position in the same collection, even when positions have gaps.
    def self.neighbors(ids, direction)
      comparison, order = direction == :next ? %w[> ASC] : %w[< DESC]
      Content.find_by_sql([<<~SQL.squish, ids])
        SELECT source.id AS source_id, neighbor.*
        FROM contents source
        CROSS JOIN LATERAL (
          SELECT * FROM contents
          WHERE collection_id = source.collection_id AND position #{comparison} source.position
          ORDER BY position #{order}
          LIMIT 1
        ) neighbor
        WHERE source.id IN (?)
      SQL
    end
  end
end
