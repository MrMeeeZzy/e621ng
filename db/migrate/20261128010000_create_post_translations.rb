# frozen_string_literal: true

class CreatePostTranslations < ActiveRecord::Migration[8.1]
  def change
    create_table :post_translations do |t|
      t.references :post, null: false, foreign_key: true
      t.string :language, null: false, limit: 2
      t.references :creator, null: false, foreign_key: { to_table: :users }
      t.string :file_ext, null: false
      t.integer :file_size, null: false
      t.integer :image_width, null: false
      t.integer :image_height, null: false
      t.text :permission_reference
      t.datetime :published_at
      t.timestamps
    end
    add_index :post_translations, %i[post_id language], unique: true
  end
end
