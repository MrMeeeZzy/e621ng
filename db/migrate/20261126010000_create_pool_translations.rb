# frozen_string_literal: true

class CreatePoolTranslations < ActiveRecord::Migration[8.1]
  def change
    create_table :pool_translations do |t|
      t.references :pool, null: false, foreign_key: true
      t.string :language, null: false, limit: 2
      t.references :creator, null: false, foreign_key: { to_table: :users }
      t.text :permission_reference
      t.datetime :published_at
      t.timestamps
    end
    add_index :pool_translations, %i[pool_id language], unique: true

    create_table :pool_translation_pages do |t|
      t.references :pool_translation, null: false, foreign_key: true
      t.references :post, null: false, foreign_key: true
      t.string :file_ext, null: false
      t.integer :file_size, null: false
      t.integer :image_width, null: false
      t.integer :image_height, null: false
      t.timestamps
    end
    add_index :pool_translation_pages, %i[pool_translation_id post_id], unique: true, name: "index_pool_translation_pages_on_translation_and_post"
  end
end
