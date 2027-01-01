# frozen_string_literal: true

# == Schema Information
#
# Table name: collections
#
#  id             :integer          not null, primary key
#  title          :string
#  contents_count :integer          default(0)
#  user_id        :integer          not null
#  created_at     :datetime
#  updated_at     :datetime
#  slug           :string
#  metadata       :jsonb            not null
#  key            :uuid
#

class Collection < ApplicationRecord
  extend FriendlyId

  friendly_id :title, use: :scoped, scope: :user

  validates :title, presence: true
  validate :validate_schema_structure, if: -> { schema.present? }

  belongs_to :user, inverse_of: :collections
  has_many :contents, -> { order position: :asc }, dependent: :destroy, inverse_of: :collection

  has_many :attachments, through: :contents, source: :entity, source_type: 'Attachment'
  has_many :collections, through: :contents, source: :entity, source_type: 'Collection'
  has_many :images, through: :contents, source: :entity, source_type: 'Image'
  has_many :links, through: :contents, source: :entity, source_type: 'Link'
  has_many :texts, through: :contents, source: :entity, source_type: 'Text'

  include HasUrl

  has_url template: -> { { segments: ['xs', slug] } }

  VALID_SCHEMA_TYPES = %w[string number boolean].freeze
  BOOLEAN_VALUES = [true, false].freeze

  before_destroy do
    Content.where(entity_type: 'Collection', entity_id: id).destroy_all
  end

  def schema_fields
    schema&.dig('fields') || {}
  end

  def validate_content_metadata(metadata)
    return true if schema.blank?

    errors = []
    schema_fields.each do |field_name, field_def|
      value = metadata[field_name]

      if field_def['required'] && value.nil?
        errors << "#{field_name} is required"
        next
      end

      next if value.nil?

      case field_def['type']
      when 'string'
        errors << "#{field_name} must be a string" unless value.is_a?(String)
      when 'number'
        errors << "#{field_name} must be a number" unless value.is_a?(Numeric)
      when 'boolean'
        errors << "#{field_name} must be a boolean" unless BOOLEAN_VALUES.include?(value)
      end
    end

    errors
  end

  def to_s
    title
  end

  def published?
    key?
  end

  # Reverse links from a shared collection must stay inside the shared graph.
  def published_tree
    Collection.where(<<~SQL.squish, id)
      collections.id IN (
        WITH RECURSIVE reachable(id) AS (
          SELECT ?::bigint
          UNION
          SELECT contents.entity_id
          FROM contents JOIN reachable ON contents.collection_id = reachable.id
          WHERE contents.entity_type = 'Collection'
        )
        SELECT id FROM reachable
      )
    SQL
  end

  # Start at the target so a lookup only visits its parents, even in a wide tree.
  # UNION visits each parent once and terminates on cycles.
  def contains_collection?(target_collection_id)
    query = <<~SQL.squish
      WITH RECURSIVE parents(id) AS (
        SELECT collection_id FROM contents
        WHERE entity_type = 'Collection' AND entity_id = $1

        UNION

        SELECT c.collection_id FROM contents c
        JOIN parents ON c.entity_id = parents.id
        WHERE c.entity_type = 'Collection'
      )
      SELECT EXISTS (SELECT 1 FROM parents WHERE id = $2)
    SQL

    self.class.with_connection do |connection|
      connection.select_value(query, 'contains_collection?', [target_collection_id, id])
    end
  end

  private

  def validate_schema_structure
    return if valid_schema_structure?

    errors.add(:schema, 'must be a valid schema structure')
  end

  def valid_schema_structure?
    return false unless schema.is_a?(Hash)
    return false unless schema['fields'].is_a?(Hash)

    schema['fields'].all? do |_field_name, field_def|
      field_def.is_a?(Hash) &&
        VALID_SCHEMA_TYPES.include?(field_def['type']) &&
        BOOLEAN_VALUES.include?(field_def['required'])
    end
  end
end
