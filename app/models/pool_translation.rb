# frozen_string_literal: true

class PoolTranslation < ApplicationRecord
  belongs_to :pool
  belongs_to :creator, class_name: "User"
  has_many :pages, class_name: "PoolTranslationPage", dependent: :destroy

  before_validation do
    self.language = language.to_s.upcase
    self.translated_name = translated_name&.strip
  end
  validates :language, format: { with: /\A[A-Z]{2}\z/ }, uniqueness: { scope: :pool_id }
  validates :language, inclusion: { in: PoolTranslationLanguage::LANGUAGES.keys }
  validates :translated_name, length: { maximum: 250 }
  validates :translated_name, presence: true, if: :published_at?
  validate :publication_requirements, if: :published_at?

  scope :published, -> { where.not(published_at: nil) }

  def published?
    published_at.present?
  end

  def page_for(post_id)
    pages.find_by(post_id: post_id)
  end

  def text_tag_name
    PoolTranslationLanguage.text_tag(language)
  end

  def display_name
    translated_name.presence || pool.pretty_name
  end

  private

  def publication_requirements
    errors.add(:permission_reference, "is required before publication") if permission_reference.blank?
    missing_post_ids = pool.post_ids - pages.pluck(:post_id)
    errors.add(:base, "Translate every page before publication (missing: #{missing_post_ids.join(', ')})") if missing_post_ids.any?
  end
end
