# frozen_string_literal: true

class PostThumbnailComponent < ViewComponent::Base
  include IconHelper
  with_collection_parameter :post

  RIBBON_SIDE = %i[left right].freeze

  # Preload favorite/vote status for the whole collection up front so rendering
  # the thumbnails doesn't issue a query per post. Posts may be Draper-wrapped.
  def self.with_collection(collection, **kwargs)
    posts = Array.wrap(collection).map { |post| post.respond_to?(:object) ? post.object : post }
    Post.preload_stats!(posts)
    kwargs[:translated_post_ids] ||= published_translation_post_ids(posts)
    super
  end

  def self.published_translation_post_ids(posts)
    post_ids = posts.map(&:id).compact
    return {} if post_ids.empty?

    pool_ids = PoolTranslationPage.joins(:pool_translation).merge(PoolTranslation.published)
                       .where(post_id: post_ids).includes(pool_translation: :pool)
                       .each_with_object({}) do |page, ids|
      ids[page.post_id] = true if page.pool_translation.pool.post_ids.include?(page.post_id)
    end
    PostTranslation.published.where(post_id: post_ids).pluck(:post_id).each { |id| pool_ids[id] = true }
    pool_ids
  end

  def initialize(post:, post_counter: -1, **options)
    super()

    # Post may be wrapped in a Draper decorator, get the underlying object
    @post = post.respond_to?(:object) ? post.object : post
    @post_counter = post_counter
    @options = options
    @user = defined?(CurrentUser) ? CurrentUser.user : nil

    if options[:pool].present?
      @pool = options[:pool]
      options[:stats] = false
    end
  end

  def render?
    return false if @post.nil?
    return false if hidden_deleted_post?
    return false if @post.loginblocked? || @post.safeblocked? || @post.siteblocked?
    true
  end

  private

  attr_reader :post, :user, :pool, :options

  def hidden_deleted_post?
    !options[:show_deleted] &&
      @post.is_deleted? &&
      TagQuery.should_hide_deleted_posts?(options[:tags], at_any_level: true)
  end

  def should_render_image?
    !@post.is_deleted? || @user&.is_staff? || @user&.can_approve_posts?
  end

  ##############################
  ####  Article Attributes  ####
  ##############################

  def article_attributes
    data = post.thumbnail_attributes
    if options[:media_override]
      media = options[:media_override]
      data = data.merge(
        preview_url: media.fetch(:url), sample_url: media.fetch(:url), file_url: media.fetch(:url),
        file_ext: media.fetch(:file_ext), width: media.fetch(:width), height: media.fetch(:height),
        preview_width: media.fetch(:width), preview_height: media.fetch(:height),
        size: media.fetch(:size), tags: media.fetch(:tags)
      )
      data.delete(:preview_webp)
      data.delete(:md5)
    end
    {
      class: preview_classes.join(" "),
      data: data,
    }
  end

  def preview_classes
    klass = ["thumbnail"]
    klass << "pending" if post.is_pending?
    klass << "flagged" if post.is_flagged?
    klass << "deleted" if post.is_deleted?
    klass << "has-parent" if post.parent_id
    klass << "has-children" if post.has_visible_children?
    klass << "rating-safe" if post.rating == "s"
    klass << "rating-questionable" if post.rating == "q"
    klass << "rating-explicit" if post.rating == "e"
    klass << "blacklistable" unless options[:no_blacklist]
    klass << "no-stats" unless should_show_stats?
    klass << "native" if options[:native]
    klass
  end

  def ribbon_tooltip(side)
    content = []

    case side
    when :left
      content << "has child posts" if post.has_visible_children?
      content << "has a parent post" if post.parent_id.present?
    when :right
      content << "flagged for deletion" if post.is_flagged?
      content << "pending for approval" if post.is_pending?
    end

    content.join(" and ").capitalize << "."
  end

  def should_show_ribbon?(side)
    case side
    when :left
      post.has_visible_children? || post.parent_id.present?
    when :right
      post.is_flagged? || post.is_pending?
    end
  end

  ##############################
  #######  Link & Image  #######
  ##############################

  def link_target
    options[:link_target] || post
  end

  def link_path
    options[:link_path] || polymorphic_path(link_target, link_params)
  end

  def link_params
    params = {}
    params["q"] = options[:tags] if options[:tags].present?
    params["pool_id"] = options[:pool_id] if options[:pool_id]
    params["post_set_id"] = options[:post_set_id] if options[:post_set_id]
    params
  end

  def tooltip_text
    @tooltip_text ||= begin
      tooltip = "Rating: #{@post.rating}\nID: #{@post.id}\nDate: #{@post.created_at}\nStatus: #{@post.status}\nScore: #{@post.score}"

      if @user.present? && @user.is_staff?
        tooltip += "\nUploader: #{@post.uploader_name}"
        if @post.is_flagged? || @post.is_deleted?
          flag = @post.flags.order(id: :desc).first
          tooltip += "\nFlag Reason: #{flag&.reason}" if @post.is_flagged?
          tooltip += "\nDel Reason: #{flag&.reason}" if @post.is_deleted?
        end
      end

      tooltip += "\n\n#{@post.tag_string}"
      tooltip
    end
  end

  def preview_urls
    @preview_urls ||= if options[:media_override]
                        [nil, options[:media_override].fetch(:url)]
                      elsif options[:show_samples]
                        post.sample_url_pair
                      else
                        post.preview_file_url_pair
                      end
  end

  def alt_text
    options[:alt_text] || "post ##{post.id}"
  end

  def webp_enabled?
    !options[:media_override] && Danbooru.config.webp_previews_enabled?
  end

  def image_attributes
    attributes = {}
    if @post_counter >= 0
      attributes[:fetchpriority] = "high" if @post_counter < 5
      attributes[:loading] = "lazy" if @post_counter >= 5
    end
    attributes
  end

  # Formats the duration as m:ss, or h:mm:ss for longer videos.
  # Seconds are floored, but sub-second clips still read as 0:01.
  def duration_text
    return nil if post.duration.blank? || post.duration <= 0

    total = [post.duration.floor, 1].max
    hours, remainder = total.divmod(3600)
    minutes, seconds = remainder.divmod(60)
    return format("%<h>d:%<m>02d:%<s>02d", h: hours, m: minutes, s: seconds) if hours > 0
    format("%<m>d:%<s>02d", m: minutes, s: seconds)
  end

  ##############################
  ####  Post Stat Section  #####
  ##############################

  def should_show_stats?
    @should_show_stats ||= options.fetch(:stats) { @user&.show_post_statistics? }
  end

  def translation_available?
    return false if post.id.nil?

    translated_post_ids = options[:translated_post_ids] || self.class.published_translation_post_ids([post])
    translated_post_ids.key?(post.id)
  end

  def score_icon
    return :square_slash if post.score.nil? || post.score == 0
    post.score > 0 ? :arrow_up_dash : :arrow_down_dash
  end

  def score_class
    return "neutral" if post.score.nil? || post.score == 0
    post.score > 0 ? "positive" : "negative"
  end

  def shortened_value(value)
    return "0" if value.nil? || value == 0
    value = value.abs if value < 0
    return "#{(value / 1000.0).round(1)}k" if value >= 1000
    value.to_s
  end

  ##############################
  ###  IQDB Results Section  ###
  ##############################

  def should_show_similarity?
    options[:similarity].present?
  end

  def similarity_post_info
    text = []
    text << number_to_human_size(@post.file_size)
    text << @post.file_ext.upcase
    text << "(#{@post.image_width}x#{@post.image_height})"
    text.join(" ")
  end

  ##############################
  #####  Pool Cover Page  ######
  ##############################

  def should_show_pool?
    options[:pool].present?
  end

  def pool_name
    options[:pool]&.pretty_name&.truncate(80)
  end
end
