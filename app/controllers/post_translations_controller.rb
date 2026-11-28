# frozen_string_literal: true

class PostTranslationsController < ApplicationController
  before_action :member_only, only: %i[new create manage replace_image]
  before_action :admin_only, only: %i[publish unpublish]

  def new
    @post = source_post!
    @translation = PostTranslation.new(post: @post)
  end

  def create
    @post = source_post!
    @translation = PostTranslation.new(
      post: @post, creator: CurrentUser.user, language: params[:language], image: params[:image]
    )
    if @translation.save
      redirect_to manage_post_translation_path(@translation), notice: "Translation draft created"
    else
      render :new, status: :unprocessable_content
    end
  end

  def manage
    @translation = manageable_translation!
    @post = @translation.post
  end

  def replace_image
    @translation = manageable_translation!
    return redirect_to manage_post_translation_path(@translation), alert: "Unpublish before changing the image" if @translation.published?

    if @translation.update(image: params.expect(:image))
      redirect_to manage_post_translation_path(@translation), notice: "Translated image saved"
    else
      redirect_to manage_post_translation_path(@translation), alert: @translation.errors.full_messages.join("; ")
    end
  end

  def publish
    @translation = PostTranslation.find(params.expect(:id))
    if params[:permission_confirmed] != "1"
      return redirect_to manage_post_translation_path(@translation), alert: "Confirm the original artist's permission first"
    end

    if @translation.update(permission_reference: params[:permission_reference], published_at: Time.current)
      redirect_to translated_post_path(post_id: @translation.post_id, language: @translation.language, standalone: 1), notice: "Translation published"
    else
      redirect_to manage_post_translation_path(@translation), alert: @translation.errors.full_messages.join("; ")
    end
  end

  def unpublish
    @translation = PostTranslation.find(params.expect(:id))
    @translation.update!(published_at: nil)
    redirect_to manage_post_translation_path(@translation), notice: "Translation unpublished"
  end

  def image
    @translation = PostTranslation.includes(:post).find(params.expect(:id))
    raise ActiveRecord::RecordNotFound unless @translation.published? || can_manage?(@translation)
    raise User::PrivilegeError, "Post unavailable" unless Security::Lockdown.post_visible?(@translation.post, CurrentUser.user)
    raise User::PrivilegeError, "Post unavailable" unless @translation.post.visible?
    raise ActiveRecord::RecordNotFound unless @translation.image_path.file?

    send_file @translation.image_path,
              type: { "jpg" => "image/jpeg", "png" => "image/png", "webp" => "image/webp", "gif" => "image/gif" }.fetch(@translation.file_ext),
              disposition: :inline
  end

  private

  def source_post!
    post = Post.find(params.expect(:post_id))
    raise User::PrivilegeError, "Post unavailable" unless Security::Lockdown.post_visible?(post, CurrentUser.user)
    raise ActiveRecord::RecordNotFound unless post.is_image? && post.visible?

    post
  end

  def manageable_translation!
    translation = PostTranslation.find(params.expect(:id))
    raise ActiveRecord::RecordNotFound unless can_manage?(translation)
    raise User::PrivilegeError, "Post unavailable" unless Security::Lockdown.post_visible?(translation.post, CurrentUser.user)

    translation
  end

  def can_manage?(translation)
    CurrentUser.is_admin? || translation.creator_id == CurrentUser.id
  end
end
