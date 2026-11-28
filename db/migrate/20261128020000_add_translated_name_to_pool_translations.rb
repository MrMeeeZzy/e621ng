# frozen_string_literal: true

class AddTranslatedNameToPoolTranslations < ActiveRecord::Migration[8.1]
  def change
    add_column :pool_translations, :translated_name, :string, limit: 250
  end
end
