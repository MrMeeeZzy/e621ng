# frozen_string_literal: true

class PoolTranslationsController < ApplicationController
  before_action :member_only, only: %i[new create manage update_title add_page]
  before_action :admin_only, only: %i[publish unpublish]

  def show
    @translation = find_language_version!
    @pool = @translation.pool
    @posts = @pool.posts.paginate_posts(params[:page], limit: params[:limit], total_count: @pool.post_ids.count)
    Post.preload_stats!(@posts)
    @translated_post_ids = PostThumbnailComponent.published_translation_post_ids(@posts)
    @pages = @translation.pages.index_by(&:post_id)
  end

  def new
    @pool = Pool.find(params.expect(:pool_id))
    @translation = PoolTranslation.new(pool: @pool)
    @source_posts = @pool.posts.select(&:is_image?)
  end

  def create
    attributes = params.expect(pool_translation: %i[pool_id language translated_name])
    @pool = Pool.find(attributes[:pool_id])
    @translation = PoolTranslation.new(pool: @pool, creator: CurrentUser.user,
                                       language: attributes[:language], translated_name: attributes[:translated_name])
    @source_posts = @pool.posts.select(&:is_image?)
    @page = PoolTranslationPage.new(pool_translation: @translation, post_id: params[:post_id], image: params[:image])
    if @translation.valid? && @page.valid?
      PoolTranslation.transaction do
        @translation.save!
        @page.save!
      end
      respond_to do |format|
        format.html { redirect_to manage_pool_translation_path(@translation) }
        format.json do
          render json: { post_id: @page.post_id, image_url: pool_translation_page_image_path(@page),
                         details: "#{@page.image_width} × #{@page.image_height} · #{helpers.number_to_human_size(@page.file_size)}",
                         manage_url: manage_pool_translation_path(@translation), add_page_url: add_page_pool_translation_path(@translation) }
        end
      end
    else
      respond_to do |format|
        format.html { render :new, status: 422 }
        format.json { render json: { error: (@translation.errors.full_messages + @page.errors.full_messages).join("; ") }, status: :unprocessable_content }
      end
    end
  end

  def manage
    @translation = PoolTranslation.find(params.expect(:id))
    raise ActiveRecord::RecordNotFound unless can_manage?(@translation)

    @pool = @translation.pool
    @source_posts = @pool.posts.to_a
    @pages = @translation.pages.index_by(&:post_id)
    selected_id = params[:post_id].present? ? params.expect(:post_id).to_i : @source_posts.first&.id
    @selected_post = @source_posts.find { |post| post.id == selected_id }
    raise ActiveRecord::RecordNotFound if selected_id && !@selected_post

    @selected_page = @pages[selected_id]
  end

  def update_title
    @translation = PoolTranslation.find(params.expect(:id))
    raise ActiveRecord::RecordNotFound unless can_manage?(@translation)

    manage_path = manage_pool_translation_path(@translation)
    if @translation.update(translated_name: params.expect(pool_translation: [:translated_name])[:translated_name])
      redirect_to manage_path, notice: "Translated comic title saved"
    else
      redirect_to manage_path, alert: @translation.errors.full_messages.join("; ")
    end
  end

  def add_page
    @translation = PoolTranslation.find(params.expect(:id))
    raise ActiveRecord::RecordNotFound unless can_manage?(@translation)

    post_id = params.expect(:post_id).to_i
    manage_path = manage_pool_translation_path(@translation, post_id: post_id)
    if @translation.published? && @translation.pages.exists?(post_id: post_id)
      return respond_to do |format|
        format.html { redirect_to manage_path, alert: "Unpublish before replacing a translated page" }
        format.json { render json: { error: "Unpublish before replacing a translated page" }, status: :unprocessable_content }
      end
    end
    @page = @translation.pages.find_or_initialize_by(post_id: post_id)
    @page.image = params.expect(:image)
    if @page.save
      respond_to do |format|
        format.html { redirect_to manage_path, notice: "Translated page saved" }
        format.json do
          render json: { post_id: post_id, image_url: pool_translation_page_image_path(@page),
                         details: "#{@page.image_width} × #{@page.image_height} · #{helpers.number_to_human_size(@page.file_size)}" }
        end
      end
    else
      respond_to do |format|
        format.html { redirect_to manage_path, alert: @page.errors.full_messages.join("; ") }
        format.json { render json: { error: @page.errors.full_messages.join("; ") }, status: :unprocessable_content }
      end
    end
  end

  def publish
    @translation = PoolTranslation.find(params.expect(:id))
    if params[:permission_confirmed] != "1"
      return redirect_to manage_pool_translation_path(@translation), alert: "Confirm the original artist's permission first"
    end

    if @translation.update(permission_reference: params[:permission_reference], published_at: Time.current)
      redirect_to translated_pool_path(pool_id: @translation.pool_id, language: @translation.language), notice: "Translation published"
    else
      redirect_to manage_pool_translation_path(@translation), alert: @translation.errors.full_messages.join("; ")
    end
  end

  def unpublish
    @translation = PoolTranslation.find(params.expect(:id))
    @translation.update!(published_at: nil)
    redirect_to manage_pool_translation_path(@translation), notice: "Translation unpublished"
  end

  def post
    @post = Post.find(params.expect(:post_id))
    raise User::PrivilegeError, "Post unavailable" unless Security::Lockdown.post_visible?(@post, CurrentUser.user)

    if request.format.html? && @post.comment_count > 0 && !CurrentUser.hide_comments?
      @comments = @post.comments.above_threshold.includes(:creator, :updater).to_a
      Comment.preload_vote_by!(@comments, CurrentUser.id) unless CurrentUser.user&.is_logged_out?
    else
      @comments = Comment.none
    end

    @post_translation = PostTranslation.find_by(post_id: @post.id, language: params.expect(:language).upcase)
    @post_translation = nil unless @post_translation && (@post_translation.published? || can_manage?(@post_translation))
    if params[:standalone] == "1"
      raise ActiveRecord::RecordNotFound unless @post_translation

      return render "post_translations/show"
    end

    if params[:pool_id].blank?
      @versions = PoolTranslation.includes(:pool).joins(:pages)
                                 .where(language: params.expect(:language).upcase, pool_translation_pages: { post_id: @post.id })
                                 .select { |version| version.pool.post_ids.include?(@post.id) && (version.published? || can_manage?(version)) }
      raise ActiveRecord::RecordNotFound if @versions.empty? && !@post_translation
      return render :choose_pool if @versions.size + (@post_translation ? 1 : 0) > 1
      return render "post_translations/show" if @post_translation

      params[:pool_id] = @versions.first.pool_id
    end

    @translation = find_language_version!
    @pool = @translation.pool
    raise ActiveRecord::RecordNotFound unless @pool.post_ids.include?(@post.id)

    @page = @translation.page_for(@post.id)
    raise ActiveRecord::RecordNotFound unless @page
  end

  def image
    @page = PoolTranslationPage.includes(:post, :pool_translation).find(params.expect(:id))
    raise ActiveRecord::RecordNotFound unless @page.pool_translation.published? || can_manage?(@page.pool_translation)
    raise ActiveRecord::RecordNotFound unless @page.pool_translation.pool.post_ids.include?(@page.post_id)
    raise User::PrivilegeError, "Post unavailable" unless Security::Lockdown.post_visible?(@page.post, CurrentUser.user)
    raise User::PrivilegeError, "Post unavailable" unless @page.post.visible?
    raise ActiveRecord::RecordNotFound unless @page.image_path.file?

    send_file @page.image_path, type: { "jpg" => "image/jpeg", "png" => "image/png", "webp" => "image/webp", "gif" => "image/gif" }.fetch(@page.file_ext), disposition: :inline
  end

  private

  def find_language_version!
    translation = PoolTranslation.find_by!(pool_id: params.expect(:pool_id), language: params.expect(:language).upcase)
    raise ActiveRecord::RecordNotFound unless translation.published? || can_manage?(translation)

    translation
  end

  def can_manage?(translation)
    CurrentUser.is_admin? || translation.creator_id == CurrentUser.id
  end
end
