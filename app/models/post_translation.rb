# frozen_string_literal: true

class PostTranslation < ApplicationRecord
  include FileMethods

  belongs_to :post
  belongs_to :creator, class_name: "User"
  attr_accessor :image

  before_validation { self.language = language.to_s.upcase }
  before_validation :read_image_properties, if: :image
  after_save :store_image, if: :image
  after_destroy_commit :delete_image

  validates :language, inclusion: { in: PoolTranslationLanguage::LANGUAGES.keys }, uniqueness: { scope: :post_id }
  validates :image, presence: true, on: :create
  validate :source_is_image
  validate :image_is_valid, if: :image
  validates :permission_reference, presence: true, if: :published_at?

  scope :published, -> { where.not(published_at: nil) }

  def published?
    published_at.present?
  end

  def text_tag_name
    PoolTranslationLanguage.text_tag(language)
  end

  def image_path
    Rails.root.join("storage", "translations", Rails.env, "post", "#{id}.#{file_ext}")
  end

  private

  def source_is_image
    errors.add(:post, "must be an image") if post && !post.is_image?
  end

  def read_image_properties
    self.file_ext = file_header_to_file_ext(image.path)
    self.file_size = File.size(image.path)
    self.image_width, self.image_height = calculate_dimensions(image.path) if is_image?
  rescue StandardError
    errors.add(:image, "could not be read")
  end

  def image_is_valid
    return if errors[:image].any?

    FileValidator.new(self, image.path).validate(
      max_file_sizes: { "jpg" => 20.megabytes, "png" => 20.megabytes, "webp" => 20.megabytes, "gif" => 20.megabytes },
      max_width: 10_000, max_height: 10_000, min_width: 1
    )
  end

  def store_image
    FileUtils.mkdir_p(image_path.dirname)
    temp_path = image_path.to_s + ".#{SecureRandom.hex(8)}.tmp"
    FileUtils.cp(image.path, temp_path)
    File.rename(temp_path, image_path)
    old_ext = file_ext_before_last_save
    FileUtils.rm_f(image_path.dirname.join("#{id}.#{old_ext}")) if old_ext.present? && old_ext != file_ext
  ensure
    FileUtils.rm_f(temp_path) if temp_path
  end

  def delete_image
    FileUtils.rm_f(image_path)
  end
end
