# frozen_string_literal: true

class IndexContentsByCollectionAndPosition < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :contents, %i[collection_id position], algorithm: :concurrently
  end
end
