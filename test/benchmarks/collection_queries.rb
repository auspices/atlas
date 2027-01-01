# frozen_string_literal: true

# RAILS_ENV=test bundle exec ruby test/benchmarks/collection_queries.rb
# Run the same file on each revision against an isolated test database.
require_relative '../../config/environment'

class CollectionQueries
  def run
    raise 'Use the test database' unless Rails.env.test?

    ActiveRecord::Base.transaction do
      @user = User.create!(username: 'bench_queries', email: 'queries@example.test', password: SecureRandom.hex)
      @session = ActionDispatch::Integration::Session.new(Rails.application)
      root, leaf = build_tree
      grid = build_grid
      # Autovacuum cannot see the uncommitted fixture rows.
      Content.with_connection { |db| db.execute('ANALYZE collections, contents, texts') }
      measure('Root by slug', root, %(collection(id: "#{root.slug}") { id }))
      measure('Nested leaf by slug', root, %(collection(id: "#{leaf.slug}") { id }))
      measure('50 previews', grid, <<~GRAPHQL)
        contents(per: 50) {
          id entity { ... on Collection {
            id title counts { contents }
            contents(per: 4) { id entity { ... on Text { body } } }
          } }
        }
      GRAPHQL
      measure('50 neighbors', grid, 'contents(per: 50) { id next { id } previous { id } }')
      raise ActiveRecord::Rollback
    end
  end

  private

  def build_tree
    tree = collections(10_000)
    connect(tree.drop(1).each_with_index.map { |child, i| [tree[i / 4], child, i % 4] })
    [tree.first, tree.last]
  end

  def build_grid
    grid, *tiles = collections(51)
    connect(tiles.each_with_index.map { |tile, i| [grid, tile, i] })
    fill_tiles(tiles)
    grid
  end

  # Bulk fixtures avoid list reordering and model callbacks during setup.
  # rubocop:disable Rails/SkipsModelValidations
  def collections(size)
    slug = SecureRandom.hex(4)
    rows = Array.new(size) do |i|
      { user_id: @user.id, title: "Item #{i}", slug: "#{slug}-#{i}", key: (SecureRandom.uuid if i.zero?) }
    end
    ids = Collection.insert_all!(rows, returning: %w[id]).rows.flatten
    Collection.where(id: ids).order(:id).to_a
  end

  def connect(edges)
    Content.insert_all!(edges.map do |parent, child, position|
      { collection_id: parent.id, entity_id: child.id, entity_type: 'Collection', user_id: @user.id, position: }
    end)
  end

  def fill_tiles(tiles)
    ids = Text.insert_all!(Array.new(500) { |i| { user_id: @user.id, body: "Text #{i}" } }, returning: %w[id]).rows.flatten
    tiles.each do |tile|
      Content.insert_all!(ids.each_with_index.map do |id, position|
        { collection_id: tile.id, entity_id: id, entity_type: 'Text', user_id: @user.id, position: }
      end)
    end
    Collection.where(id: tiles).update_all(contents_count: ids.size)
  end
  # rubocop:enable Rails/SkipsModelValidations

  def measure(label, root, fields)
    queries = 0
    counter = lambda do |*args|
      event = args.last
      queries += 1 if !event[:cached] && event[:name] != 'SCHEMA' && event[:sql].include?('SELECT')
    end
    samples = Array.new(13) do
      queries = 0
      start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      ActiveSupport::Notifications.subscribed(counter, 'sql.active_record') { request(root, fields) }
      Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
    end
    median = samples.sort[samples.length / 2] * 1000
    puts "#{label}: #{median.round(2)} ms median, SQL queries: #{queries}"
  end

  def request(root, fields)
    @session.post("/graph/#{root.key}", params: { query: "{ object { #{fields} } }" }, as: :json)
    response = @session.response
    raise response.body unless response.ok? && response.parsed_body.dig('data', 'object')
  end
end

CollectionQueries.new.run
