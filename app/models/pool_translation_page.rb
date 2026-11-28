# frozen_string_literal: true

class PoolTranslationPage < ApplicationRecord
  include FileMethods

  belongs_to :pool_translation
  belongs_to :post
  attr_accessor :image

  validates :post_id, uniqueness: { scope: :pool_translation_id }
  validate :post_is_in_pool
  validate :within_pool_page_limit, on: :create
  validate :image_is_valid, if: :image
  validates :image, presence: true, on: :create

  before_validation :read_image_properties, if: :image
  after_save :store_image, if: :image
  after_destroy_commit :delete_image

  def image_path
    Rails.root.join("storage", "translations", Rails.env, "pool", "#{id}.#{file_ext}")
  end

  private

  def post_is_in_pool
    return if pool_translation.blank? || post_id.blank?

    errors.add(:post, "must belong to the source Pool") unless pool_translation.pool.post_ids.include?(post_id)
    errors.add(:post, "must be an image") if post && !post.is_image?
  end

  def within_pool_page_limit
    return if pool_translation.blank? || pool_translation.pool.blank?

    if pool_translation.pages.count >= pool_translation.pool.post_ids.size
      errors.add(:base, "cannot upload more translated pages than the source Pool contains")
    end
  end

  def read_image_properties
    self.file_ext = file_header_to_file_ext(image.path)
    self.file_size = File.size(image.path)
    return unless is_image?

    self.image_width, self.image_height = calculate_dimensions(image.path)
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
