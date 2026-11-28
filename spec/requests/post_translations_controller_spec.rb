# frozen_string_literal: true

require "rails_helper"

RSpec.describe PostTranslationsController do
  let(:admin) { create(:admin_user) }
  let(:source_post) { CurrentUser.scoped(admin) { create(:post) } }
  let(:image) { Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/sample.png"), "image/png") }

  after do
    PostTranslation.find_each { |version| FileUtils.rm_f(version.image_path) }
    PoolTranslationPage.find_each { |page| FileUtils.rm_f(page.image_path) }
  end

  it "creates, reviews, and displays a translation without a Pool or page order" do
    sign_in_as admin
    source_post.update_columns(source: "https://example.com/standalone-original")
    get post_path(source_post)
    expect(response.body).to include("Add independent translation", new_post_translation_path(post_id: source_post.id))

    get new_post_translation_path(post_id: source_post.id)
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.at_css("menu.nav-secondary a[href='#{posts_path}']").text).to eq("Listing")
    expect(response.parsed_body.at_css("menu.nav-secondary a[href='#{post_path(source_post)}']").text).to eq("Original Post")
    expect(response.body).to include("no comic page order", "Translation language")
    expect(response.parsed_body.at_css("#pool_translation_language_search[role='combobox']")).to be_present
    expect(response.parsed_body.at_css("#pool-language-suggestions[role='listbox']")).to be_present
    expect(response.body).to include("v_post-translations_new")

    post post_translations_path, params: { post_id: source_post.id, language: "RU", image: image }
    version = PostTranslation.sole
    expect(response).to redirect_to(manage_post_translation_path(version))
    expect(version.published?).to be(false)
    expect(Post.count).to eq(1)
    expect(source_post.reload.pool_ids).to eq([])

    get manage_post_translation_path(version)
    expect(response.parsed_body.at_css("menu.nav-secondary a[href='#{manage_post_translation_path(version)}']").text).to eq("Manage translation")
    expect(response.parsed_body.at_css("menu.nav-secondary a[href='#{post_path(source_post)}']").text).to eq("Original Post")

    get translated_post_path(post_id: source_post.id, language: "RU")
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Draft preview")
    expect(response.parsed_body.at_css("#post-information .source-link a[href='https://example.com/standalone-original']")).to be_present
    expect(response.parsed_body.at_css("#post-options").text).not_to include("Add to pool", "Edit")
    expect(response.parsed_body.at_css("#post-history")).to be_present
    expect(response.parsed_body.at_css("#post-related-images")).to be_present
    expect(response.parsed_body.css(".post-display .search .search-controls button").map { |button| button["id"] }).to eq(
      %w[toggle-fullscreen advanced-search-open layout-settings-open]
    )
    expect(response.parsed_body.at_css("menu.nav-secondary a[href='#{posts_path}']").text).to eq("Listing")
    expect(response.parsed_body.at_css("menu.nav-secondary a[href='#{new_upload_path}']").text).to eq("Upload")
    expect(response.body).to include(manage_post_translation_path(version))
    expect(response.parsed_body.at_css("nav.pool-nav")).to be_nil
    expect(response.parsed_body.at_css("menu.nav-secondary a[href='#{post_path(source_post)}']").text).to eq("Original Post")
    expect(response.parsed_body.at_css(".translation-toolbar #post-language-select option[selected]")).to be_present
    expect(response.parsed_body.at_css("#post-data[data-encoding='base64']")).to be_present
    expect(response.parsed_body.at_css(".translation-toolbar .ptbr-vote")).to be_present
    expect(response.parsed_body.at_css(".translation-toolbar .ptbr-favorite-button")).to be_present
    expect(response.parsed_body.at_css("#comments .comments-for-post[data-post-id='#{source_post.id}']")).to be_present
    expect(response.parsed_body.at_css(".translation-toolbar #post-edit-link")).to be_nil
    get post_translation_image_path(version)
    expect(response).to have_http_status(:ok)

    sign_in_as create(:user)
    get translated_post_path(post_id: source_post.id, language: "RU")
    expect(response).to have_http_status(:not_found)
    get post_translation_image_path(version)
    expect(response).to have_http_status(:not_found)
    get manage_post_translation_path(version)
    expect(response).to have_http_status(:not_found)

    sign_in_as admin
    post publish_post_translation_path(version), params: { permission_reference: "Local test" }
    expect(version.reload).not_to be_published
    post publish_post_translation_path(version), params: { permission_reference: "Artist approved", permission_confirmed: "1" }
    expect(version.reload).to be_published
    expect(Post.count).to eq(1)

    sign_in_as User.anonymous
    get translated_post_path(post_id: source_post.id, language: "RU")
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.at_css("#image-container img#image")["src"]).to eq(post_translation_image_path(version))
    expect(response.parsed_body.at_css("nav.pool-nav")).to be_nil
    get post_path(source_post)
    expect(response.parsed_body.at_css("#ptbr-wrapper #post-language-select option[value*='standalone=1']")).to be_present

    sign_in_as admin
    post unpublish_post_translation_path(version)
    sign_in_as User.anonymous
    get translated_post_path(post_id: source_post.id, language: "RU")
    expect(response).to have_http_status(:not_found)
  end

  it "offers a choice when a Post has both independent and Pool translations" do
    sign_in_as admin
    independent = PostTranslation.create!(post: source_post, creator: admin, language: "RU", image: image,
                                          permission_reference: "Test", published_at: Time.current)
    pool = CurrentUser.scoped(admin) { create(:pool, post_ids: [source_post.id]) }
    comic = PoolTranslation.create!(pool: pool, creator: admin, language: "RU", translated_name: "Translated comic title")
    comic.pages.create!(post: source_post, image: image)
    comic.update!(permission_reference: "Test", published_at: Time.current)

    get translated_post_path(post_id: source_post.id, language: "RU")
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Choose a translation", "Independent Post translation")
    expect(response.parsed_body.at_css("menu.nav-secondary a[href='#{posts_path}']").text).to eq("Listing")
    expect(response.parsed_body.at_css("menu.nav-secondary a[href='#{post_path(source_post)}']").text).to eq("Original Post")
    expect(response.body).to include(translated_post_path(post_id: source_post.id, language: "RU", pool_id: pool.id))

    get translated_post_path(post_id: source_post.id, language: "RU", standalone: 1)
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.at_css("nav.pool-nav")).to be_nil
    get translated_post_path(post_id: source_post.id, language: "RU", pool_id: pool.id)
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.at_css("nav.pool-nav")).to be_present
    expect(independent.image_path).to exist
  end
end
